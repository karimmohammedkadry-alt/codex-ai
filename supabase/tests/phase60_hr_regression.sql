-- Phase 60 HR regression suite.
-- Run only in a disposable database after 202611280009_phase60_hr_schema_and_rpcs.sql.
-- Fixtures are transactional and rolled back. This file has NOT been executed yet.

begin;

insert into public.app_users(firebase_uid,full_name,email,role,is_active) values
 ('60000000-0000-4000-8000-000000000001','HR Test Owner','hr-owner@example.invalid','owner',true),
 ('60000000-0000-4000-8000-000000000002','HR Test Admin A','hr-admin-a@example.invalid','admin',true),
 ('60000000-0000-4000-8000-000000000003','HR Test Admin B','hr-admin-b@example.invalid','admin',true),
 ('60000000-0000-4000-8000-000000000004','HR Test Member A','hr-member-a@example.invalid','member',true),
 ('60000000-0000-4000-8000-000000000005','HR Test Member B','hr-member-b@example.invalid','member',true),
 ('60000000-0000-4000-8000-000000000006','HR Test Member C','hr-member-c@example.invalid','member',true)
on conflict(firebase_uid) do update set role=excluded.role,is_active=true,full_name=excluded.full_name;

set local role authenticated;
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000001","role":"authenticated"}',true);

select public.hr_enroll_employee('60000000-0000-4000-8000-000000000004');
select public.hr_enroll_employee('60000000-0000-4000-8000-000000000005');
select public.hr_enroll_employee('60000000-0000-4000-8000-000000000006');

-- Owner/Admin login roles are never eligible as HR employee identities.
do $test$
begin
  begin
    perform public.hr_enroll_employee('60000000-0000-4000-8000-000000000001');
    raise exception 'Owner account was unexpectedly enrolled as an HR employee';
  exception when sqlstate '22023' then
    null;
  end;
  begin
    perform public.hr_enroll_employee('60000000-0000-4000-8000-000000000002');
    raise exception 'Admin account was unexpectedly enrolled as an HR employee';
  exception when sqlstate '22023' then
    null;
  end;
  if exists(select 1 from public.hr_employee_profiles
    where employee_uid in ('60000000-0000-4000-8000-000000000001','60000000-0000-4000-8000-000000000002')) then
    raise exception 'Owner/Admin identity unexpectedly has an HR employee profile';
  end if;
end
$test$;
select public.hr_assign_employee_to_admin('60000000-0000-4000-8000-000000000002','60000000-0000-4000-8000-000000000004');
select public.hr_assign_employee_to_admin('60000000-0000-4000-8000-000000000003','60000000-0000-4000-8000-000000000004');

select public.hr_save_work_schedule(
 '60000000-0000-4000-8000-000000000004',
 (now() at time zone 'Africa/Cairo')::date,
 '{"monday":480,"tuesday":480,"wednesday":480,"thursday":480,"friday":480,"saturday":480,"sunday":480}'::jsonb
);
select public.hr_save_work_schedule(
 '60000000-0000-4000-8000-000000000005',
 (now() at time zone 'Africa/Cairo')::date,
 '{"monday":360,"tuesday":360,"wednesday":360,"thursday":360,"friday":null,"saturday":null,"sunday":360}'::jsonb
);
select public.hr_save_leave_type(null,'HR Regression Leave','temporary test type',true);

-- Same-day schedule updates are allowed and the newest version is effective.
select public.hr_save_work_schedule(
 '60000000-0000-4000-8000-000000000004',
 (now() at time zone 'Africa/Cairo')::date,
 '{"monday":420,"tuesday":420,"wednesday":420,"thursday":420,"friday":null,"saturday":null,"sunday":420}'::jsonb
);

do $test$
declare v_schedule record;
begin
  select * into v_schedule from public.hr_get_work_schedule('60000000-0000-4000-8000-000000000004');
  if v_schedule.required_minutes_by_weekday->>'monday' <> '420' then
    raise exception 'Latest same-day schedule version did not become effective';
  end if;
  begin
    perform public.hr_save_work_schedule(
      '60000000-0000-4000-8000-000000000004',
      (now() at time zone 'Africa/Cairo')::date - 1,
      '{"monday":300,"tuesday":300,"wednesday":300,"thursday":300,"friday":null,"saturday":null,"sunday":300}'::jsonb
    );
    raise exception 'Backdated schedule version was accepted';
  exception when sqlstate '22023' then
    null;
  end;
end
$test$;

-- Revoking one assignment must not remove another Admin's independent access.
select public.hr_revoke_admin_employee_assignment(
  (select id from public.hr_admin_employee_assignments
   where admin_uid='60000000-0000-4000-8000-000000000002'
     and employee_uid='60000000-0000-4000-8000-000000000004' and revoked_at is null)
);
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000002","role":"authenticated"}',true);
do $test$
begin
  if public.hr_can_view_employee('60000000-0000-4000-8000-000000000004') then
    raise exception 'Revoked Admin retained employee visibility';
  end if;
end
$test$;
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000003","role":"authenticated"}',true);
do $test$
begin
  if not public.hr_can_view_employee('60000000-0000-4000-8000-000000000004') then
    raise exception 'Revoking another Admin assignment removed independent Admin visibility';
  end if;
end
$test$;
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select public.hr_assign_employee_to_admin('60000000-0000-4000-8000-000000000002','60000000-0000-4000-8000-000000000004');

-- Admin A and Admin B both see Member A; neither sees unassigned Member B.
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000002","role":"authenticated"}',true);
do $test$
begin
  if not public.hr_can_view_employee('60000000-0000-4000-8000-000000000004') then
    raise exception 'Assigned Admin cannot see assigned employee';
  end if;
  if public.hr_can_view_employee('60000000-0000-4000-8000-000000000005') then
    raise exception 'Admin can see an unassigned employee';
  end if;
  if (select count(*) from public.hr_get_employees()) <> 1 then
    raise exception 'Admin employee directory is not assignment-scoped';
  end if;
  begin
    perform public.hr_review_leave_request(
      '60000000-0000-4000-8000-000000000099','approved','Admin must not approve leave'
    );
    raise exception 'Admin unexpectedly has leave approval authority';
  exception when insufficient_privilege then
    null;
  end;
end
$test$;

-- Member A records an alternating attendance pair; a consecutive checkout is rejected.
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000004","role":"authenticated"}',true);
-- A first event cannot be a checkout.
do $test$
begin
  begin
    perform public.hr_record_attendance_event('check_out');
    raise exception 'Initial checkout was accepted';
  exception when check_violation then
    null;
  end;
end
$test$;

create temporary table hr_test_events(event_id uuid primary key,event_type text);
insert into hr_test_events
select (public.hr_record_attendance_event('check_in')->>'id')::uuid,'check_in';
insert into hr_test_events
select (public.hr_record_attendance_event('check_out')->>'id')::uuid,'check_out';
do $test$
begin
  begin
    perform public.hr_record_attendance_event('check_out');
    raise exception 'Consecutive check-out was accepted';
  exception when check_violation then
    null;
  end;
end
$test$;

-- Admin read RPCs include assigned employees only, including workday summaries.
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000002","role":"authenticated"}',true);
do $test$
begin
  if (select count(*) from public.hr_get_attendance_events()) <> 2 then
    raise exception 'Admin attendance read RPC did not return the assigned employee events';
  end if;
  if exists(select 1 from public.hr_get_attendance_events()
    where employee_uid='60000000-0000-4000-8000-000000000005') then
    raise exception 'Admin attendance RPC returned an unassigned employee';
  end if;
  if (select count(*) from public.hr_get_attendance_workday_summaries()) <> 1 then
    raise exception 'Admin workday summary RPC did not return the assigned employee summary';
  end if;
end
$test$;
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000004","role":"authenticated"}',true);

-- Future correction timestamps are not accepted.
do $test$
begin
  begin
    perform public.hr_submit_attendance_correction(
      (select event_id from hr_test_events where event_type='check_out'),
      'check_out',now()+interval '1 hour','Future timestamp is invalid'
    );
    raise exception 'Future correction timestamp was accepted';
  exception when invalid_parameter_value then
    null;
  end;
end
$test$;

-- Employee may submit a correction but cannot read the request record/status.
select public.hr_submit_attendance_correction(
  (select event_id from hr_test_events where event_type='check_out'),
  'check_in',
  now() - interval '1 hour',
  'Regression correction request'
);
do $test$
begin
  if has_table_privilege('authenticated','public.hr_attendance_correction_requests','SELECT') then
    raise exception 'Member has direct access to correction request details/status';
  end if;
end
$test$;

-- Owner can see the pending request, but an invalid approval is rejected.
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
create temporary table hr_test_correction(request_id uuid primary key);
insert into hr_test_correction
select id from public.hr_get_attendance_correction_queue()
where employee_uid='60000000-0000-4000-8000-000000000004';
do $test$
declare v_request uuid;
begin
  select request_id into v_request from hr_test_correction;
  begin
    perform public.hr_review_attendance_correction(v_request,'approved','Attempt invalid timeline approval');
    raise exception 'Correction that breaks event order was approved';
  exception when check_violation then
    null;
  end;
  perform public.hr_review_attendance_correction(v_request,'revision_requested',
    'Please submit a corrected event time/type');
end
$test$;

-- A revision-requested item is closed without changing the event; the employee can submit a fresh request.
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000004","role":"authenticated"}',true);
select public.hr_submit_attendance_correction(
  (select event_id from hr_test_events where event_type='check_out'),
  'check_out',clock_timestamp(),'Corrected follow-up request'
);
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
do $test$
begin
  if (select count(*) from public.hr_get_attendance_correction_queue()
      where employee_uid='60000000-0000-4000-8000-000000000004') <> 1 then
    raise exception 'Employee could not submit a fresh correction after revision was requested';
  end if;
end
$test$;
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000004","role":"authenticated"}',true);

-- Pending/approved requests block mixed full-day/hourly overlaps; rejected do not.
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000004","role":"authenticated"}',true);
select public.hr_submit_leave_request(
  (select id from public.hr_get_leave_types(false) where name='HR Regression Leave'),
  'full_days',date '2026-12-10',date '2026-12-11',null,null,'Regression leave request'
);
do $test$
begin
  begin
    perform public.hr_submit_leave_request(
      (select id from public.hr_get_leave_types(false) where name='HR Regression Leave'),
      'hourly',date '2026-12-11',date '2026-12-11',600,660,'Overlapping hourly request'
    );
    raise exception 'Overlapping hourly leave was accepted';
  exception when exclusion_violation then
    null;
  end;
end
$test$;

-- No client role may directly read or mutate HR base tables or effective views.
do $test$
declare
  v_relation text;
  v_privilege text;
begin
  foreach v_relation in array array[
    'hr_employee_profiles','hr_admin_employee_assignments','hr_work_schedule_versions',
    'hr_attendance_events','hr_attendance_correction_requests',
    'hr_attendance_event_corrections','hr_leave_types','hr_leave_requests',
    'hr_attendance_effective_events','hr_attendance_periods',
    'hr_workday_deficit_notification_log'
  ] loop
    foreach v_privilege in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
      if has_table_privilege('authenticated','public.'||v_relation,v_privilege) then
        raise exception 'Authenticated role has direct % privilege on public.%',v_privilege,v_relation;
      end if;
      if has_table_privilege('anon','public.'||v_relation,v_privilege) then
        raise exception 'Anon role has direct % privilege on public.%',v_privilege,v_relation;
      end if;
    end loop;
  end loop;
end
$test$;

reset role;

-- When pg_cron is enabled, the migration must install exactly one named daily job.
do $test$
begin
  if to_regclass('cron.job') is not null and
     (select count(*) from cron.job where jobname='hr-workday-deficit-notifications') <> 1 then
    raise exception 'Daily HR deficit cron job was not configured exactly once';
  end if;
end
$test$;

-- An open period is not treated as zero completed time for deficit alerts.
-- A separate closed short period verifies alert delivery and idempotency.
reset role;
do $test$
declare
  v_date date;
  v_open_start timestamptz;
  v_short_start timestamptz;
begin
  v_date := (now() at time zone 'Africa/Cairo')::date - 1;
  v_open_start := (v_date + time '08:00') at time zone 'Africa/Cairo';
  v_short_start := (v_date + time '09:00') at time zone 'Africa/Cairo';

  insert into public.hr_work_schedule_versions(
    employee_uid,effective_from,required_minutes_by_weekday,created_by_uid
  ) values
  ('60000000-0000-4000-8000-000000000005',v_date,
    '{"monday":480,"tuesday":480,"wednesday":480,"thursday":480,"friday":480,"saturday":480,"sunday":480}'::jsonb,
    '60000000-0000-4000-8000-000000000001'),
  ('60000000-0000-4000-8000-000000000006',v_date,
    '{"monday":480,"tuesday":480,"wednesday":480,"thursday":480,"friday":480,"saturday":480,"sunday":480}'::jsonb,
    '60000000-0000-4000-8000-000000000001');

  insert into public.hr_attendance_events(employee_uid,event_type,occurred_at,created_by_uid)
  values
  ('60000000-0000-4000-8000-000000000005','check_in',v_open_start,
    '60000000-0000-4000-8000-000000000005'),
  ('60000000-0000-4000-8000-000000000006','check_in',v_short_start,
    '60000000-0000-4000-8000-000000000006'),
  ('60000000-0000-4000-8000-000000000006','check_out',v_short_start+interval '30 minutes',
    '60000000-0000-4000-8000-000000000006');
end
$test$;

select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
set local role authenticated;
do $test$
begin
  if not exists(select 1 from public.hr_get_attendance_periods()
    where employee_uid='60000000-0000-4000-8000-000000000005'
      and is_open and needs_management_review and check_out_at is null) then
    raise exception 'Open attendance period was not flagged after 12 elapsed hours';
  end if;
end
$test$;

reset role;
set local role service_role;
do $test$
declare
  v_date date;
  v_first integer;
  v_second integer;
begin
  v_date := (now() at time zone 'Africa/Cairo')::date - 1;
  v_first := public.hr_emit_workday_deficit_notifications(v_date);
  v_second := public.hr_emit_workday_deficit_notifications(v_date);
  if v_first <> 2 or v_second <> 0 then
    raise exception 'Deficit dispatch must skip open periods and notify employee/Owner once for a closed deficit';
  end if;
  if exists(select 1 from public.hr_workday_deficit_notification_log
    where employee_uid='60000000-0000-4000-8000-000000000005' and work_date=v_date) then
    raise exception 'Open attendance period was incorrectly treated as a zero-duration deficit';
  end if;
end
$test$;

reset role;
set local role authenticated;

-- Owner can archive an HR employee without deleting the CODEX login or HR history.
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select public.hr_archive_employee(
  '60000000-0000-4000-8000-000000000005',
  'Regression archive lifecycle'
);
do $test$
begin
  if exists(select 1 from public.hr_get_employees()
    where firebase_uid='60000000-0000-4000-8000-000000000005') then
    raise exception 'Archived employee still appears in active HR directory';
  end if;
  if not exists(select 1 from public.app_users
    where firebase_uid='60000000-0000-4000-8000-000000000005') then
    raise exception 'Archiving HR profile deleted the CODEX login';
  end if;
end
$test$;


rollback;
