alter table public.tasks
  add column if not exists baseline_start_at timestamptz,
  add column if not exists baseline_due_at timestamptz,
  add column if not exists baseline_captured_at timestamptz,
  add column if not exists baseline_captured_by_uid text;

create or replace function public.guard_task_schedule_baseline_columns()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_baseline_rpc boolean :=
    coalesce(pg_catalog.current_setting('codex.project_schedule_baseline_rpc', true), 'off') = 'on';
begin
  if v_baseline_rpc then return new; end if;
  if tg_op = 'INSERT' then
    if new.baseline_start_at is not null
       or new.baseline_due_at is not null
       or new.baseline_captured_at is not null
       or new.baseline_captured_by_uid is not null then
      raise exception 'Task schedule baselines must be captured through the project baseline RPC';
    end if;
    return new;
  end if;
  if old.baseline_start_at is distinct from new.baseline_start_at
     or old.baseline_due_at is distinct from new.baseline_due_at
     or old.baseline_captured_at is distinct from new.baseline_captured_at
     or old.baseline_captured_by_uid is distinct from new.baseline_captured_by_uid then
    raise exception 'Task schedule baselines must be changed through the project baseline RPC';
  end if;
  return new;
end;
$$;

drop trigger if exists task_schedule_baseline_guard on public.tasks;
create trigger task_schedule_baseline_guard
before insert or update on public.tasks
for each row execute function public.guard_task_schedule_baseline_columns();

create or replace function public.capture_project_schedule_baseline(
  p_project_id uuid,
  p_replace_existing boolean default false
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid text := private.current_firebase_uid();
  v_project_id uuid;
  v_count integer := 0;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('projects.manage')
     or not private.has_codex_permission('tasks.manage_team') then
    raise exception 'Project and team task management permissions are required'
      using errcode = '42501';
  end if;
  if p_project_id is null then
    raise exception 'Project ID is required' using errcode = '22023';
  end if;
  select id into v_project_id from public.projects where id = p_project_id for update;
  if v_project_id is null then
    raise exception 'Project was not found' using errcode = 'P0002';
  end if;
  if not coalesce(p_replace_existing, false)
     and exists (
       select 1 from public.tasks
       where project_id = p_project_id and baseline_captured_at is not null
     ) then
    raise exception 'A schedule baseline already exists; explicit replacement is required'
      using errcode = '23505';
  end if;
  perform pg_catalog.set_config('codex.project_schedule_baseline_rpc', 'on', true);
  update public.tasks
     set baseline_start_at = start_at,
         baseline_due_at = due_at,
         baseline_captured_at = pg_catalog.clock_timestamp(),
         baseline_captured_by_uid = v_uid
   where project_id = p_project_id;
  get diagnostics v_count = row_count;
  perform pg_catalog.set_config('codex.project_schedule_baseline_rpc', 'off', true);
  return v_count;
end;
$$;

revoke all on function public.capture_project_schedule_baseline(uuid, boolean) from public, anon;
grant execute on function public.capture_project_schedule_baseline(uuid, boolean) to authenticated;

comment on column public.tasks.baseline_start_at is 'Start date captured in the project schedule baseline.';
comment on column public.tasks.baseline_due_at is 'Due date captured in the project schedule baseline.';
comment on column public.tasks.baseline_captured_at is 'Timestamp when this task was included in the current project baseline.';
comment on column public.tasks.baseline_captured_by_uid is 'User who captured the current project schedule baseline.';
