-- Phase 41.1 regression checks. Run only in a disposable Supabase project after both migrations.
-- Uses simulated authenticated JWT claims and rolls all fixture rows back.
begin;
insert into public.app_users(firebase_uid,full_name,role,is_active) values
 ('41100000-0000-4000-8000-000000000001','Phase 41.1 Admin','admin',true),
 ('41100000-0000-4000-8000-000000000002','Phase 41.1 Member A','member',true),
 ('41100000-0000-4000-8000-000000000003','Phase 41.1 Member B','member',true),
 ('41100000-0000-4000-8000-000000000004','Phase 41.1 Disabled','member',false)
on conflict(firebase_uid) do update set role=excluded.role,is_active=excluded.is_active;
insert into public.clients(id,full_name,assigned_to_user_id,created_by_user_id)
values
 ('41111111-1111-4111-8111-111111111111','Assigned A','41100000-0000-4000-8000-000000000002','41100000-0000-4000-8000-000000000001'),
 ('41111111-1111-4111-8111-111111111112','Assigned B','41100000-0000-4000-8000-000000000003','41100000-0000-4000-8000-000000000001')
on conflict(id) do update set assigned_to_user_id=excluded.assigned_to_user_id;
insert into public.client_import_batches(id,file_name,storage_path,uploaded_by)
values ('41111111-1111-4111-8111-111111111113','fixture.xlsx','41100000-0000-4000-8000-000000000001/fixture.xlsx','41100000-0000-4000-8000-000000000001');
insert into public.app_settings(setting_key,setting_value,updated_by_uid)
values ('phase411_fixture','{\"visible\":true}'::jsonb,'41100000-0000-4000-8000-000000000001');

set local role authenticated;
select set_config('request.jwt.claims','{"sub":"41100000-0000-4000-8000-000000000002","role":"authenticated"}',true);
do $$ declare n integer; begin
  select count(*) into n from public.clients;
  if n <> 1 then raise exception 'Employee A should see one client; saw %',n; end if;
  begin
    update public.clients set assigned_to_user_id='41100000-0000-4000-8000-000000000003'
      where id='41111111-1111-4111-8111-111111111111';
    raise exception 'Employee unexpectedly changed assigned_to_user_id';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.data_export_logs(exported_by_uid,export_type,row_count)
    values ('41100000-0000-4000-8000-000000000002','assigned_clients',999999);
    raise exception 'Employee unexpectedly forged export log';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.client_import_rows(batch_id,row_number,raw_data)
    select id,1,'{}'::jsonb from public.client_import_batches where id='41111111-1111-4111-8111-111111111113';
    raise exception 'Employee unexpectedly wrote import staging rows';
  exception when insufficient_privilege then null;
  end;
end $$;

select set_config('request.jwt.claims','{"sub":"41100000-0000-4000-8000-000000000004","role":"authenticated"}',true);
do $$ declare n integer; begin
  select count(*) into n from public.clients;
  if n <> 0 then raise exception 'Disabled account must see zero clients; saw %',n; end if;
  if public.current_firebase_uid() is not null then raise exception 'Disabled account must resolve to NULL UID'; end if;
end $$;

select set_config('request.jwt.claims','{"sub":"41100000-0000-4000-8000-000000000002","role":"authenticated"}',true);
do $$ declare n integer; begin
  select count(*) into n from public.app_settings;
  if n <> 0 then raise exception 'Employee must not read admin settings'; end if;
end $$;

select set_config('request.jwt.claims','{"sub":"41100000-0000-4000-8000-000000000001","role":"authenticated"}',true);
do $$ declare n integer; begin
  select count(*) into n from public.clients;
  if n <> 2 then raise exception 'Admin should see both fixture clients; saw %',n; end if;
end $$;
rollback;
