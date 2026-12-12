-- Manual integration test. Run after 20261212153358_allow_client_assigners_to_read_directory.sql
-- in a disposable Supabase project. Verifies that client assignment permission
-- grants access only to the employee directory, independently of chat.view.
begin;

insert into public.app_users(firebase_uid,full_name,role,is_active) values
 ('11111111-1111-4111-8111-111111111111','Assignment Directory Test','member',true),
 ('22222222-2222-4222-8222-222222222222','No Directory Permission Test','member',true)
on conflict(firebase_uid) do update
set full_name=excluded.full_name,role=excluded.role,is_active=true;

insert into public.user_permission_overrides(firebase_uid,permission_key,is_allowed) values
 ('11111111-1111-4111-8111-111111111111','clients.assign',true),
 ('11111111-1111-4111-8111-111111111111','chat.view',false),
 ('22222222-2222-4222-8222-222222222222','clients.assign',false),
 ('22222222-2222-4222-8222-222222222222','chat.view',false)
on conflict(firebase_uid,permission_key) do update
set is_allowed=excluded.is_allowed;

set local role authenticated;
select set_config('request.jwt.claims',
 '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}',true);

do $$
declare n integer;
begin
  if public.has_codex_permission('chat.view') then
    raise exception 'Test setup error: chat.view should be denied';
  end if;
  if not public.has_codex_permission('clients.assign') then
    raise exception 'Test setup error: clients.assign should be allowed';
  end if;
  select count(*) into n from public.chat_contacts;
  if n < 1 then
    raise exception 'Client assigner should read the employee directory without chat.view';
  end if;
end $$;

select set_config('request.jwt.claims',
 '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}',true);

do $$
declare n integer;
begin
  select count(*) into n from public.chat_contacts;
  if n <> 0 then
    raise exception 'User without chat.view or clients.assign must not read the directory';
  end if;
end $$;

rollback;
