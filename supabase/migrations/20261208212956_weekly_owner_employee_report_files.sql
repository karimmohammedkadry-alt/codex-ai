-- Separate employee performance PDFs and the Owner's consolidated summary.
create table if not exists public.weekly_owner_report_files (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.weekly_owner_reports(id) on delete cascade,
  employee_uid text references public.app_users(firebase_uid) on delete set null,
  file_type text not null check(file_type in ('employee','aggregate')),
  storage_path text not null unique,
  pdf_status text not null default 'pending' check(pdf_status in ('pending','generated','failed')),
  generated_at timestamptz not null default now(),
  check((file_type='employee' and employee_uid is not null) or (file_type='aggregate' and employee_uid is null))
);
create unique index if not exists weekly_owner_report_employee_unique
on public.weekly_owner_report_files(report_id,employee_uid) where employee_uid is not null;
create unique index if not exists weekly_owner_report_aggregate_unique
on public.weekly_owner_report_files(report_id) where employee_uid is null;
alter table public.weekly_owner_report_files enable row level security;
drop policy if exists weekly_owner_report_files_owner_select on public.weekly_owner_report_files;
create policy weekly_owner_report_files_owner_select on public.weekly_owner_report_files
for select to authenticated using (
  exists (select 1 from public.app_users u
    where u.firebase_uid=public.current_firebase_uid()
      and u.role='owner' and u.is_active=true)
);
revoke all on public.weekly_owner_report_files from anon,authenticated;
grant select on public.weekly_owner_report_files to authenticated;
grant all on public.weekly_owner_report_files to service_role;
