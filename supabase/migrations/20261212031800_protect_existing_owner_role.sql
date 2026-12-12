create or replace function public.set_codex_user_role(p_target_uid text, p_role_key text)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_old_role text;
begin
  if public.current_codex_role_key() <> 'owner' then
    raise exception 'Only Owner can change user roles' using errcode = '42501';
  end if;

  if p_target_uid is null or p_target_uid = public.current_firebase_uid() then
    raise exception 'Owner cannot change their own role';
  end if;

  if p_role_key not in ('admin','member') then
    raise exception 'The Super Admin role is unique and cannot be assigned';
  end if;

  select role into v_old_role
    from public.app_users
   where firebase_uid = p_target_uid
   for update;

  if not found then
    raise exception 'Target user does not exist';
  end if;

  if v_old_role = 'owner' then
    raise exception 'An existing Owner role cannot be changed';
  end if;

  update public.app_users
     set role = p_role_key, updated_at = now()
   where firebase_uid = p_target_uid;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (public.current_firebase_uid(), 'user.role.changed', 'app_user', p_target_uid,
    jsonb_build_object('role',v_old_role), jsonb_build_object('role',p_role_key));
end
$function$;
