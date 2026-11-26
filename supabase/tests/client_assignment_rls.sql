-- Manual integration test. Run after the migration in a disposable Supabase project.
-- Expected: Member A sees only client A; Member B sees only client B; admin sees both.
begin;
insert into public.app_users(firebase_uid,full_name,role,is_active) values
 ('cccccccc-cccc-4ccc-8ccc-cccccccccccc','Test Admin','admin',true),
 ('dddddddd-dddd-4ddd-8ddd-dddddddddddd','Member A','member',true),
 ('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','Member B','member',true)
on conflict(firebase_uid) do update set role=excluded.role,is_active=true;
insert into public.clients(id,full_name,assigned_to_user_id,created_by_user_id)
values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Client A','dddddddd-dddd-4ddd-8ddd-dddddddddddd','cccccccc-cccc-4ccc-8ccc-cccccccccccc'),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','Client B','eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','cccccccc-cccc-4ccc-8ccc-cccccccccccc')
on conflict(id) do update set assigned_to_user_id=excluded.assigned_to_user_id;

set local role authenticated;
select set_config('request.jwt.claims','{"sub":"dddddddd-dddd-4ddd-8ddd-dddddddddddd","role":"authenticated"}',true);
do $$ declare n integer; begin
  select count(*) into n from public.clients;
  if n <> 1 then raise exception 'Member A should see exactly one assigned client; saw %',n; end if;
  select count(*) into n from public.clients where id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  if n <> 0 then raise exception 'Member A must not see Member B client'; end if;
end $$;
do $$ begin
  begin
    update public.clients set assigned_to_user_id='eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee' where id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    raise exception 'Employee reassignment unexpectedly succeeded';
  exception when others then
    if sqlerrm = 'Employee reassignment unexpectedly succeeded' then raise; end if;
  end;
end $$;

select set_config('request.jwt.claims','{"sub":"eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee","role":"authenticated"}',true);
do $$ declare n integer; begin
  select count(*) into n from public.clients;
  if n <> 1 then raise exception 'Member B should see exactly one assigned client; saw %',n; end if;
end $$;

select set_config('request.jwt.claims','{"sub":"cccccccc-cccc-4ccc-8ccc-cccccccccccc","role":"authenticated"}',true);
do $$ declare n integer; begin
  select count(*) into n from public.clients;
  if n <> 2 then raise exception 'Admin should see both test clients; saw %',n; end if;
end $$;
rollback;
