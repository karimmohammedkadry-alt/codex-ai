-- Run after migrations 001, 002, and 202611240001 in a disposable Supabase project.
-- The second transaction creates isolated identities and rolls them back.
do $$
declare
  v_roles text[];
begin
  select array_agg(role_key order by role_key) into v_roles from public.roles;
  if v_roles <> array['admin','member','owner'] then
    raise exception 'Unexpected role catalogue: %', v_roles;
  end if;
  if not exists(select 1 from public.role_permissions where role_key='owner' and permission_key='users.manage' and is_allowed) then
    raise exception 'Owner must have users.manage';
  end if;
  if not exists(select 1 from public.role_permissions where role_key='admin' and permission_key='clients.assign' and is_allowed) then
    raise exception 'Admin must have clients.assign by default';
  end if;
  if exists(select 1 from public.role_permissions where role_key='member' and permission_key='users.manage' and is_allowed) then
    raise exception 'Member must not manage users by default';
  end if;
  if has_function_privilege('anon', 'public.set_codex_user_permission(text,text,boolean)', 'EXECUTE') then
    raise exception 'anon must not execute permission mutation RPC';
  end if;
  if has_function_privilege('anon', 'public.set_codex_user_role(text,text)', 'EXECUTE') then
    raise exception 'anon must not execute role mutation RPC';
  end if;
  if has_function_privilege('anon', 'public.set_codex_user_active(text,boolean)', 'EXECUTE') then
    raise exception 'anon must not execute user activation RPC';
  end if;
end $$;

begin;
insert into public.app_users(firebase_uid, full_name, email, role, is_active) values
 ('41200000-0000-4000-8000-000000000001','Phase 41.2 Owner','41200000-0000-4000-8000-000000000001@example.invalid','owner',true),
 ('41200000-0000-4000-8000-000000000002','Phase 41.2 Admin','41200000-0000-4000-8000-000000000002@example.invalid','admin',true),
 ('41200000-0000-4000-8000-000000000003','Phase 41.2 Member','41200000-0000-4000-8000-000000000003@example.invalid','member',true)
on conflict(firebase_uid) do update set role=excluded.role, is_active=true;

do $$
begin
  perform set_config('request.jwt.claims', '{"sub":"41200000-0000-4000-8000-000000000001","role":"authenticated"}', true);
  if not public.has_codex_permission('users.manage') then
    raise exception 'Owner must have users.manage';
  end if;
  perform public.set_codex_user_permission('41200000-0000-4000-8000-000000000003','clients.manage',true);
  perform public.set_codex_user_permission('41200000-0000-4000-8000-000000000003','reports.view',false);

  perform set_config('request.jwt.claims', '{"sub":"41200000-0000-4000-8000-000000000003","role":"authenticated"}', true);
  if not public.has_codex_permission('clients.manage') then
    raise exception 'Member allow override was not applied';
  end if;
  if public.has_codex_permission('reports.view') then
    raise exception 'Member deny override was not applied';
  end if;
  if public.has_codex_permission('clients.assign') then
    raise exception 'Member unexpectedly has clients.assign';
  end if;

  perform set_config('request.jwt.claims', '{"sub":"41200000-0000-4000-8000-000000000002","role":"authenticated"}', true);
  if not public.has_codex_permission('clients.assign') then
    raise exception 'Admin must have clients.assign by default';
  end if;
  if public.has_codex_permission('users.manage') then
    raise exception 'Admin must not have users.manage';
  end if;
  begin
    perform public.set_codex_user_permission('41200000-0000-4000-8000-000000000003','clients.manage',false);
    raise exception 'Admin unexpectedly changed a permission override';
  exception when insufficient_privilege then
    null;
  end;
end $$;
rollback;

-- Additional negative cases for a dedicated authenticated-session test:
-- Owner cannot edit their own overrides or demote their own role.
-- Last active Owner cannot be demoted/deactivated or deleted.
-- Unknown permission keys and inactive targets are rejected.
