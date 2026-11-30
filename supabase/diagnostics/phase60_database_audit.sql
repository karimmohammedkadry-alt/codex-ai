-- CODEX Phase 60 — read-only database audit
-- Safe to run against Production: SELECT statements only. This script does not
-- create, alter, grant, revoke, insert, update, delete, or schedule anything.
-- Target: Supabase project CODEX SYSTEM (oogqvkespiaevnmuvozb).

with
expected_tables(name) as (
  values
    ('hr_employee_profiles'),
    ('hr_admin_employee_assignments'),
    ('hr_work_schedule_versions'),
    ('hr_attendance_events'),
    ('hr_attendance_correction_requests'),
    ('hr_attendance_event_corrections'),
    ('hr_leave_types'),
    ('hr_leave_requests'),
    ('hr_workday_deficit_notification_log')
),
expected_views(name) as (
  values ('hr_attendance_effective_events'), ('hr_attendance_periods')
),
expected_functions(name) as (
  values
    ('hr_is_valid_weekly_minutes'),
    ('hr_can_view_employee'),
    ('hr_assert_owner'),
    ('hr_assert_member'),
    ('hr_enroll_employee'),
    ('hr_archive_employee'),
    ('hr_get_employees'),
    ('hr_get_admin_assignments'),
    ('hr_get_attendance_events'),
    ('hr_get_attendance_periods'),
    ('hr_get_attendance_correction_queue'),
    ('hr_get_leave_types'),
    ('hr_get_leave_history'),
    ('hr_assign_employee_to_admin'),
    ('hr_revoke_admin_employee_assignment'),
    ('hr_get_work_schedule'),
    ('hr_save_work_schedule'),
    ('hr_record_attendance_event'),
    ('hr_submit_attendance_correction'),
    ('hr_review_attendance_correction'),
    ('hr_get_attendance_workday_summaries'),
    ('hr_save_leave_type'),
    ('hr_submit_leave_request'),
    ('hr_review_leave_request'),
    ('hr_emit_workday_deficit_notifications')
),
expected_policies(name) as (
  values
    ('hr_employee_profiles_read_scoped'),
    ('hr_assignments_read_owner_or_assigned_admin'),
    ('hr_schedules_read_scoped'),
    ('hr_attendance_read_scoped'),
    ('hr_correction_requests_read_management'),
    ('hr_applied_corrections_read_management'),
    ('hr_leave_types_read_active'),
    ('hr_leave_requests_read_scoped')
),
table_checks as (
  select 'TABLE'::text as category, e.name as object_name,
    case when to_regclass('public.' || e.name) is null then 'MISSING' else 'OK' end as status
  from expected_tables e
),
rls_checks as (
  select 'RLS'::text, e.name,
    case
      when c.oid is null then 'BLOCKED: TABLE MISSING'
      when c.relrowsecurity then 'OK'
      else 'MISSING: RLS DISABLED'
    end
  from expected_tables e
  left join pg_class c on c.oid = to_regclass('public.' || e.name)
),
view_checks as (
  select 'VIEW'::text, e.name,
    case when to_regclass('public.' || e.name) is null then 'MISSING' else 'OK' end
  from expected_views e
),
function_checks as (
  select 'FUNCTION'::text, e.name,
    case when exists (
      select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
      where n.nspname='public' and p.proname=e.name
    ) then 'OK' else 'MISSING' end
  from expected_functions e
),
policy_checks as (
  select 'POLICY'::text, e.name,
    case when exists (
      select 1 from pg_policies p
      where p.schemaname='public' and p.policyname=e.name
    ) then 'OK' else 'MISSING' end
  from expected_policies e
),
privilege_checks as (
  select 'CLIENT_PRIVILEGE'::text, e.name || ' [' || r.role_name || ']' as object_name,
    case
      when to_regclass('public.' || e.name) is null then 'BLOCKED: TABLE MISSING'
      when has_table_privilege(r.role_name, to_regclass('public.' || e.name), 'SELECT')
        or has_table_privilege(r.role_name, to_regclass('public.' || e.name), 'INSERT')
        or has_table_privilege(r.role_name, to_regclass('public.' || e.name), 'UPDATE')
        or has_table_privilege(r.role_name, to_regclass('public.' || e.name), 'DELETE')
        or has_table_privilege(r.role_name, to_regclass('public.' || e.name), 'TRUNCATE')
        or has_table_privilege(r.role_name, to_regclass('public.' || e.name), 'REFERENCES')
        or has_table_privilege(r.role_name, to_regclass('public.' || e.name), 'TRIGGER')
      then 'REVIEW: CLIENT ROLE HAS DIRECT PRIVILEGE'
      else 'OK: NO DIRECT PRIVILEGES'
    end
  from expected_tables e
  cross join (values ('anon'::text), ('authenticated'::text)) r(role_name)
),
extension_check as (
  select 'EXTENSION'::text, 'pg_cron'::text,
    case when exists(select 1 from pg_extension where extname='pg_cron')
      then 'OK' else 'MISSING' end
),
cron_check as (
  select 'CRON_JOB'::text, 'hr-workday-deficit-notifications'::text,
    case
      when not exists (
        select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace
        where n.nspname='cron' and c.relname='job' and c.relkind in ('r','v')
      ) then 'BLOCKED: cron.job NOT AVAILABLE'
      else 'REQUIRES CRON JOB DETAIL CHECK'
    end
),
ledger_check as (
  select 'MIGRATION_LEDGER'::text, 'supabase_migrations.schema_migrations'::text,
    case when to_regclass('supabase_migrations.schema_migrations') is null
      then 'NOT FOUND: VERIFY VIA SUPABASE MIGRATIONS API'
      else 'PRESENT: CHECK VERSION ROW SEPARATELY'
    end
)
select * from (
  select * from table_checks
  union all select * from rls_checks
  union all select * from view_checks
  union all select * from function_checks
  union all select * from policy_checks
  union all select * from privilege_checks
  union all select * from extension_check
  union all select * from cron_check
  union all select * from ledger_check
) audit
order by category, object_name;
