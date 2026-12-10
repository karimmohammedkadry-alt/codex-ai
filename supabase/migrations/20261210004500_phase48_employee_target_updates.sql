alter table public.employee_targets
  add column if not exists department_key text not null default 'general',
  add column if not exists notes text;

alter table public.employee_targets drop constraint if exists employee_targets_department_key_check;
alter table public.employee_targets add constraint employee_targets_department_key_check
  check (department_key in ('marketing','sales','page_management','management','general'));
alter table public.employee_targets drop constraint if exists employee_targets_period_type_check;
alter table public.employee_targets add constraint employee_targets_period_type_check
  check (period_type in ('weekly','monthly','quarterly','custom'));
alter table public.employee_targets drop constraint if exists employee_targets_period_check;
alter table public.employee_targets add constraint employee_targets_period_check
  check (period_end >= period_start);
alter table public.employee_targets drop constraint if exists employee_targets_target_value_check;
alter table public.employee_targets add constraint employee_targets_target_value_check
  check (target_value > 0 and actual_value >= 0);

create unique index if not exists employee_targets_employee_metric_period_uq
  on public.employee_targets(employee_uid, metric_key, period_start);
create index if not exists employee_targets_period_employee_idx
  on public.employee_targets(employee_uid, period_start desc, period_end desc);

create table if not exists public.employee_target_updates (
  id uuid primary key default gen_random_uuid(),
  target_id uuid not null references public.employee_targets(id) on delete cascade,
  employee_uid text not null references public.app_users(firebase_uid) on delete restrict,
  submitted_by_uid text not null references public.app_users(firebase_uid) on delete restrict,
  progress_value numeric not null check (progress_value > 0),
  note text,
  evidence_url text,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  reviewed_by_uid text references public.app_users(firebase_uid) on delete set null,
  reviewed_at timestamptz,
  review_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint employee_target_updates_review_state_check
    check ((status = 'pending' and reviewed_by_uid is null and reviewed_at is null)
      or (status in ('approved','rejected') and reviewed_by_uid is not null and reviewed_at is not null))
);

create index if not exists employee_target_updates_target_idx
  on public.employee_target_updates(target_id, created_at desc);
create index if not exists employee_target_updates_employee_idx
  on public.employee_target_updates(employee_uid, created_at desc);
create index if not exists employee_target_updates_review_queue_idx
  on public.employee_target_updates(status, created_at desc) where status = 'pending';

alter table public.employee_target_updates enable row level security;
revoke all on public.employee_target_updates from anon;
grant select, insert, update on public.employee_target_updates to authenticated;

drop policy if exists employee_target_updates_read on public.employee_target_updates;
create policy employee_target_updates_read on public.employee_target_updates for select to authenticated
using (public.is_active_codex_user() and (
  employee_uid = public.current_firebase_uid()
  or public.has_codex_permission('targets.manage')
  or public.has_codex_permission('reports.view_all')
));

drop policy if exists employee_target_updates_submit on public.employee_target_updates;
create policy employee_target_updates_submit on public.employee_target_updates for insert to authenticated
with check (
  public.is_active_codex_user()
  and employee_uid = public.current_firebase_uid()
  and submitted_by_uid = public.current_firebase_uid()
  and status = 'pending'
  and reviewed_by_uid is null and reviewed_at is null
  and exists (select 1 from public.employee_targets t where t.id = target_id and t.employee_uid = employee_target_updates.employee_uid)
);

drop policy if exists employee_target_updates_review on public.employee_target_updates;
create policy employee_target_updates_review on public.employee_target_updates for update to authenticated
using (public.is_active_codex_user() and public.has_codex_permission('targets.manage'))
with check (
  public.is_active_codex_user()
  and public.has_codex_permission('targets.manage')
  and status in ('approved','rejected')
  and reviewed_by_uid = public.current_firebase_uid()
  and reviewed_at is not null
);

create or replace function public.sync_employee_target_actual_value()
returns trigger language plpgsql set search_path = public as $$
declare v_target_id uuid;
begin
  if tg_op = 'DELETE' then v_target_id := old.target_id; else v_target_id := new.target_id; end if;
  update public.employee_targets t
     set actual_value = coalesce((select sum(u.progress_value) from public.employee_target_updates u
       where u.target_id = v_target_id and u.status = 'approved'), 0), updated_at = now()
   where t.id = v_target_id;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

drop trigger if exists employee_target_updates_sync_actual on public.employee_target_updates;
create trigger employee_target_updates_sync_actual after insert or update or delete
on public.employee_target_updates for each row execute function public.sync_employee_target_actual_value();

drop trigger if exists codex_audit_employee_target_updates on public.employee_target_updates;
create trigger codex_audit_employee_target_updates after insert or update or delete
on public.employee_target_updates for each row execute function public.capture_codex_audit_log();
