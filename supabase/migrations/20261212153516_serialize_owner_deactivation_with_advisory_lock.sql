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
begin
  if not p_is_active then
    perform pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended('codex_active_owner_guard', 0)
    );
  end if;

  if public.current_codex_role_key() <> 'owner' then
    raise exception 'Only Owner can activate or deactivate users' using errcode = '42501';
  end if;

  if p_target_uid is null or p_target_uid = public.current_firebase_uid() then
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
     set is_active = p_is_active, updated_at = now()
   where firebase_uid = p_target_uid;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (public.current_firebase_uid(), 'user.active.changed', 'app_user', p_target_uid,
    jsonb_build_object('is_active',v_old_active), jsonb_build_object('is_active',p_is_active));
end
$function$;

revoke all on function public.set_codex_user_active(text, boolean) from public, anon;
grant execute on function public.set_codex_user_active(text, boolean) to authenticated, service_role;
