create or replace function private.current_firebase_uid()
returns text
language sql
stable
security definer
set search_path to ''
as $function$
  select case
    when auth.uid() is not null
      and exists (
        select 1
          from auth.sessions s
         where s.id = nullif(auth.jwt()->>'session_id', '')::uuid
           and s.user_id = auth.uid()
      )
      and exists (
        select 1
          from public.app_users u
         where u.firebase_uid = auth.uid()::text
           and u.is_active = true
      )
    then auth.uid()::text
    else null
  end
$function$;

create or replace function public.set_codex_user_active(
  p_target_uid text,
  p_is_active boolean
)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_owner_count integer;
  v_target_role text;
  v_old_active boolean;
  v_sessions_revoked integer := 0;
begin
  if not p_is_active then
    perform pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended('codex_active_owner_guard', 0)
    );
  end if;

  if private.current_codex_role_key() <> 'owner' then
    raise exception 'Only Owner can activate or deactivate users' using errcode = '42501';
  end if;

  if p_target_uid is null or p_target_uid = private.current_firebase_uid() then
    raise exception 'Owner cannot change their own active status';
  end if;

  select role, is_active
    into v_target_role, v_old_active
    from public.app_users
   where firebase_uid = p_target_uid
   for update;

  if not found then
    raise exception 'Target user does not exist';
  end if;

  if v_target_role = 'owner' and not p_is_active then
    select count(*) into v_owner_count
      from public.app_users
     where role = 'owner' and is_active
       and firebase_uid <> p_target_uid;

    if v_owner_count = 0 then
      raise exception 'Cannot deactivate the last active Owner';
    end if;
  end if;

  if v_old_active is not distinct from p_is_active then
    return;
  end if;

  update public.app_users
     set is_active = p_is_active, updated_at = pg_catalog.now()
   where firebase_uid = p_target_uid;

  if not p_is_active then
    delete from auth.sessions
     where user_id = p_target_uid::uuid;
    get diagnostics v_sessions_revoked = row_count;
  end if;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (
    private.current_firebase_uid(),
    'user.active.changed',
    'app_user',
    p_target_uid,
    jsonb_build_object('is_active', v_old_active),
    jsonb_build_object('is_active', p_is_active, 'sessions_revoked', v_sessions_revoked)
  );
end
$function$;
