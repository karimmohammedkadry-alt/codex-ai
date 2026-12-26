-- Stage 1: effective permission resolution and safe user removal.
-- User removal is a soft delete: preserve financial, client and task history.
begin;

alter table public.app_users
  add column if not exists deleted_at timestamptz,
  add column if not exists deleted_by_uid text;

create index if not exists app_users_directory_idx
  on public.app_users (full_name, firebase_uid)
  where deleted_at is null;

create or replace function public.get_codex_effective_permissions()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_role text;
  v_department text;
  v_permissions jsonb;
begin
  if v_uid is null then
    raise exception 'An active CODEX session is required' using errcode = '42501';
  end if;

  select u.role, u.department
    into v_role, v_department
    from public.app_users u
   where u.firebase_uid = v_uid
     and u.is_active = true;

  if not found then
    raise exception 'An active CODEX account is required' using errcode = '42501';
  end if;

  -- Resolve all 76 permission keys in one set-based query. Calling
  -- has_codex_permission once per key caused repeated table lookups and made
  -- every route change unnecessarily expensive.
  select coalesce(
    jsonb_object_agg(keys.permission_key,
      case
        when v_role = 'owner' then true
        when keys.permission_key = 'users.manage' then false
        when user_override.firebase_uid is not null then user_override.is_allowed
        when template_permission.permission_key is not null then template_permission.is_allowed
        when department_permission.permission_key is not null then department_permission.is_allowed
        else coalesce(role_permission.is_allowed, false)
      end
    ),
    '{}'::jsonb
  )
  into v_permissions
  from (
    select p.permission_key from public.permissions p
    union
    select 'users.manage'
  ) as keys
  left join public.user_permission_overrides user_override
    on user_override.firebase_uid = v_uid
   and user_override.permission_key = keys.permission_key
  left join lateral (
    select item.permission_key, item.is_allowed
      from public.user_permission_template_assignments assignment
      join public.permission_templates template
        on template.id = assignment.template_id
       and template.is_active = true
      join public.permission_template_items item
        on item.template_id = template.id
       and item.permission_key = keys.permission_key
     where assignment.firebase_uid = v_uid
       and (
         template.department_key is null
         or template.department_key is not distinct from v_department
       )
     limit 1
  ) template_permission on true
  left join public.department_permissions department_permission
    on v_role = 'member'
   and v_department in ('sales', 'marketing', 'social')
   and department_permission.department_key = v_department
   and department_permission.permission_key = keys.permission_key
  left join public.role_permissions role_permission
    on role_permission.role_key = v_role
   and role_permission.permission_key = keys.permission_key;

  return v_permissions;
end;
$function$;

revoke all on function public.get_codex_effective_permissions() from public, anon;
grant execute on function public.get_codex_effective_permissions() to authenticated;

create or replace function public.delete_codex_user(p_target_uid text)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
  v_target_role text;
  v_old_active boolean;
  v_deleted_at timestamptz;
  v_sessions_revoked integer := 0;
begin
  if v_actor_uid is null or private.current_codex_role_key() is distinct from 'owner' then
    raise exception 'Only an active Owner can delete user accounts' using errcode = '42501';
  end if;

  if p_target_uid is null or p_target_uid = v_actor_uid then
    raise exception 'Owner cannot delete their own account';
  end if;

  select role, is_active, deleted_at
    into v_target_role, v_old_active, v_deleted_at
    from public.app_users
   where firebase_uid = p_target_uid
   for update;

  if not found then
    raise exception 'Target user does not exist';
  end if;

  if v_target_role = 'owner' then
    raise exception 'Owner accounts are protected from deletion';
  end if;

  if v_deleted_at is not null then
    return;
  end if;

  update public.app_users
     set is_active = false,
         deleted_at = pg_catalog.now(),
         deleted_by_uid = v_actor_uid,
         updated_at = pg_catalog.now()
   where firebase_uid = p_target_uid;

  delete from auth.sessions
   where user_id = p_target_uid::uuid;
  get diagnostics v_sessions_revoked = row_count;

  insert into public.audit_logs(
    actor_uid, action, entity_type, entity_id, before_data, after_data
  )
  values (
    v_actor_uid,
    'user.deleted',
    'app_user',
    p_target_uid,
    jsonb_build_object('is_active', v_old_active, 'role', v_target_role),
    jsonb_build_object(
      'is_active', false,
      'deleted_at', pg_catalog.now(),
      'sessions_revoked', v_sessions_revoked,
      'deletion_mode', 'soft_delete'
    )
  );
end;
$function$;

revoke all on function public.delete_codex_user(text) from public, anon;
grant execute on function public.delete_codex_user(text) to authenticated;

-- Deleted accounts cannot be reactivated through the existing activation RPC.
create or replace function public.set_codex_user_active(
  p_target_uid text,
  p_is_active boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_owner_count integer;
  v_target_role text;
  v_old_active boolean;
  v_deleted_at timestamptz;
  v_sessions_revoked integer := 0;
  v_actor_uid text := private.current_firebase_uid();
begin
  if p_is_active is null then
    raise exception 'Active status is required' using errcode = '22023';
  end if;

  if v_actor_uid is null or private.current_codex_role_key() is distinct from 'owner' then
    raise exception 'Only an active Owner can activate or deactivate users' using errcode = '42501';
  end if;

  if not p_is_active then
    perform pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended('codex_active_owner_guard', 0)
    );
  end if;

  if p_target_uid is null or p_target_uid = v_actor_uid then
    raise exception 'Owner cannot change their own active status';
  end if;

  select role, is_active, deleted_at
    into v_target_role, v_old_active, v_deleted_at
    from public.app_users
   where firebase_uid = p_target_uid
   for update;

  if not found then
    raise exception 'Target user does not exist';
  end if;

  if v_deleted_at is not null then
    raise exception 'Deleted accounts cannot be reactivated';
  end if;

  if v_target_role = 'owner' and not p_is_active then
    select count(*) into v_owner_count
      from public.app_users
     where role = 'owner' and is_active
       and deleted_at is null
       and firebase_uid <> p_target_uid;

    if v_owner_count = 0 then
      raise exception 'Cannot deactivate the last active Owner';
    end if;
  end if;

  if v_old_active is not distinct from p_is_active then
    return;
  end if;

  update public.app_users
     set is_active = p_is_active,
         updated_at = pg_catalog.now()
   where firebase_uid = p_target_uid;

  if not p_is_active then
    delete from auth.sessions where user_id = p_target_uid::uuid;
    get diagnostics v_sessions_revoked = row_count;
  end if;

  insert into public.audit_logs(
    actor_uid, action, entity_type, entity_id, before_data, after_data
  )
  values (
    v_actor_uid,
    'user.active.changed',
    'app_user',
    p_target_uid,
    jsonb_build_object('is_active', v_old_active),
    jsonb_build_object('is_active', p_is_active, 'sessions_revoked', v_sessions_revoked)
  );
end;
$function$;

revoke all on function public.set_codex_user_active(text, boolean) from public, anon;
grant execute on function public.set_codex_user_active(text, boolean) to authenticated, service_role;

commit;
