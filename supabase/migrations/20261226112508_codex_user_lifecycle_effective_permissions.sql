-- Reconciled source for the already-applied Production migration
-- 20261226112508_codex_user_lifecycle_effective_permissions.
-- Function bodies are captured from the live PostgreSQL catalog so a fresh
-- database receives the same permission resolution and user lifecycle guards.
-- This migration does not alter or rewrite user data.

BEGIN;

CREATE OR REPLACE FUNCTION private.has_codex_user_permission(p_firebase_uid text, p_permission_key text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_role text;
  v_department text;
  v_override boolean;
  v_template_allowed boolean;
  v_default boolean;
begin
  if p_firebase_uid is null or btrim(p_firebase_uid) = ''
     or p_permission_key is null or btrim(p_permission_key) = '' then
    return false;
  end if;

  select u.role, u.department
    into v_role, v_department
    from public.app_users as u
   where u.firebase_uid = p_firebase_uid
     and u.is_active = true;

  if not found or v_role = 'disabled' then
    return false;
  end if;

  if p_permission_key = 'users.manage' then
    return v_role = 'owner';
  end if;

  if v_role = 'owner' then
    return true;
  end if;

  select o.is_allowed
    into v_override
    from public.user_permission_overrides as o
   where o.firebase_uid = p_firebase_uid
     and o.permission_key = p_permission_key;

  if found then
    return v_override;
  end if;

  select i.is_allowed
    into v_template_allowed
    from public.user_permission_template_assignments as a
    join public.permission_templates as t
      on t.id = a.template_id
     and t.is_active = true
    join public.permission_template_items as i
      on i.template_id = t.id
   where a.firebase_uid = p_firebase_uid
     and i.permission_key = p_permission_key
     and (
       t.department_key is null
       or t.department_key is not distinct from v_department
     );

  if found then
    return v_template_allowed;
  end if;

  if v_role = 'member' and v_department in ('sales', 'marketing', 'social') then
    select dp.is_allowed
      into v_default
      from public.department_permissions as dp
     where dp.department_key = v_department
       and dp.permission_key = p_permission_key;

    if found then
      return v_default;
    end if;
  end if;

  select rp.is_allowed
    into v_default
    from public.role_permissions as rp
   where rp.role_key = v_role
     and rp.permission_key = p_permission_key;

  return coalesce(v_default, false);
end;
$function$


CREATE OR REPLACE FUNCTION public.get_codex_effective_permissions()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$


CREATE OR REPLACE FUNCTION public.is_codex_user_authorized(p_firebase_uid text, p_permission_key text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select private.has_codex_user_permission(p_firebase_uid, p_permission_key);
$function$


CREATE OR REPLACE FUNCTION public.set_codex_user_active(p_target_uid text, p_is_active boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$


CREATE OR REPLACE FUNCTION public.set_codex_user_department(p_target_uid text, p_department text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_old_department text;
  v_actor_uid text := private.current_firebase_uid();
begin
  if v_actor_uid is null
     or private.current_codex_role_key() is distinct from 'owner' then
    raise exception 'Only an active Owner can change employee departments'
      using errcode = '42501';
  end if;

  if p_target_uid is null or p_target_uid = v_actor_uid then
    raise exception 'Invalid department target' using errcode = '22023';
  end if;

  if p_department is null or p_department not in ('sales','marketing','social') then
    raise exception 'Department must be sales, marketing, or social'
      using errcode = '22023';
  end if;

  -- Lock and validate atomically against set_codex_user_role and
  -- set_codex_user_active, which update this same app_users row.
  select department
    into v_old_department
    from public.app_users
   where firebase_uid = p_target_uid
     and role = 'member'
     and is_active = true
   for update;

  if not found then
    raise exception 'Target must be an active Member account'
      using errcode = '22023';
  end if;

  update public.app_users
     set department = p_department,
         updated_at = pg_catalog.now()
   where firebase_uid = p_target_uid;

  insert into public.audit_logs(
    actor_uid, action, entity_type, entity_id, before_data, after_data
  )
  values (
    v_actor_uid,
    'user.department.changed',
    'app_user',
    p_target_uid,
    jsonb_build_object('department', v_old_department),
    jsonb_build_object('department', p_department)
  );
end;
$function$


CREATE OR REPLACE FUNCTION public.set_codex_user_role(p_target_uid text, p_role_key text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_old_role text;
  v_old_department text;
  v_new_department text;
BEGIN
  IF private.current_codex_role_key() IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Only Owner can change user roles' USING errcode = '42501';
  END IF;
  IF p_target_uid IS NULL OR p_target_uid = private.current_firebase_uid() THEN
    RAISE EXCEPTION 'Owner cannot change their own role';
  END IF;
  IF p_role_key IS NULL OR p_role_key NOT IN ('admin', 'member') THEN
    RAISE EXCEPTION 'The role must be admin or member; Owner cannot be assigned';
  END IF;

  SELECT role, department INTO v_old_role, v_old_department
    FROM public.app_users
   WHERE firebase_uid = p_target_uid
   FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Target user does not exist'; END IF;
  IF v_old_role = 'owner' THEN RAISE EXCEPTION 'An existing Owner role cannot be changed'; END IF;

  DELETE FROM public.user_permission_template_assignments
   WHERE firebase_uid = p_target_uid;

  v_new_department := CASE
    WHEN p_role_key = 'admin' THEN NULL
    WHEN v_old_department IN ('sales', 'marketing', 'social') THEN v_old_department
    ELSE NULL
  END;

  UPDATE public.app_users
     SET role = p_role_key,
         department = v_new_department,
         updated_at = pg_catalog.now()
   WHERE firebase_uid = p_target_uid;

  INSERT INTO public.audit_logs(
    actor_uid, action, entity_type, entity_id, before_data, after_data
  )
  VALUES (
    private.current_firebase_uid(),
    'user.role.changed',
    'app_user',
    p_target_uid,
    jsonb_build_object('role', v_old_role, 'department', v_old_department),
    jsonb_build_object('role', p_role_key, 'department', v_new_department)
  );
END
$function$



REVOKE ALL ON FUNCTION private.has_codex_user_permission(text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.has_codex_user_permission(text, text) TO service_role;

REVOKE ALL ON FUNCTION public.is_codex_user_authorized(text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.is_codex_user_authorized(text, text) TO service_role;

REVOKE ALL ON FUNCTION public.get_codex_effective_permissions() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_codex_effective_permissions() TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.set_codex_user_active(text, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_codex_user_active(text, boolean) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.set_codex_user_department(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_codex_user_department(text, text) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.set_codex_user_role(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_codex_user_role(text, text) TO authenticated, service_role;


COMMIT;
