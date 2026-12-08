-- CODEX Phase 1 security regression tests.
-- Run only against a disposable/staging Supabase project after the reviewed
-- non-delegable-users.manage migration has been applied. This test rolls back fixtures.
begin;

do $$
declare
  v_table_count integer;
  v_rls_count integer;
begin
  select count(*) into v_table_count
  from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relkind='r';
  select count(*) into v_rls_count
  from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relkind='r' and c.relrowsecurity;
  if v_table_count <> v_rls_count then
    raise exception 'Every public table must have RLS enabled (% of %)',v_rls_count,v_table_count;
  end if;
  if has_function_privilege('anon','public.set_codex_user_permission(text,text,boolean)','EXECUTE') then
    raise exception 'anon must not execute permission mutation RPC';
  end if;
end $$;

insert into public.app_users(firebase_uid,full_name,role,is_active) values
 ('45000000-0000-4000-8000-000000000001','Phase 1 Security Owner','owner',true),
 ('45000000-0000-4000-8000-000000000002','Phase 1 Security Member','member',true)
on conflict(firebase_uid) do update set role=excluded.role,is_active=true;

do $$
begin
  perform set_config('request.jwt.claims','{"sub":"45000000-0000-4000-8000-000000000001","role":"authenticated"}',true);

  begin
    perform public.set_codex_user_permission(
      '45000000-0000-4000-8000-000000000002','users.manage',true
    );
    raise exception 'Owner unexpectedly delegated users.manage';
  exception when insufficient_privilege then
    null;
  end;

  perform public.set_codex_user_permission(
    '45000000-0000-4000-8000-000000000002','clients.manage',true
  );

  perform set_config('request.jwt.claims','{"sub":"45000000-0000-4000-8000-000000000002","role":"authenticated"}',true);
  if public.has_codex_permission('users.manage') then
    raise exception 'Member must never inherit users.manage from an override';
  end if;
  if not public.has_codex_permission('clients.manage') then
    raise exception 'A normal delegated permission must still work';
  end if;
end $$;

rollback;
