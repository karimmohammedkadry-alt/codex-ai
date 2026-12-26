-- Capture actual task start times so start-based dependencies do not rely on planned dates.
begin;

alter table public.tasks
  add column if not exists started_at timestamptz;

-- Existing rows cannot be reconstructed perfectly. Use the latest known safe
-- timestamp so historical dependencies do not become eligible earlier.
update public.tasks
set started_at = case
  when status = 'done' then coalesce(completed_at, updated_at)
  when status = 'in_progress' then updated_at
  else null
end
where status in ('in_progress', 'done')
  and started_at is null;

create or replace function private.capture_task_started_at()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if tg_op = 'INSERT' then
    if new.status = 'in_progress' and new.started_at is null then
      new.started_at := pg_catalog.clock_timestamp();
    elsif new.status = 'done' and new.started_at is null then
      new.started_at := coalesce(new.completed_at, pg_catalog.clock_timestamp());
    end if;
    return new;
  end if;

  if new.status = 'in_progress'
     and old.status is distinct from 'in_progress' then
    new.started_at := pg_catalog.clock_timestamp();
  elsif new.status = 'done' and new.started_at is null then
    new.started_at := coalesce(new.completed_at, pg_catalog.clock_timestamp());
  end if;

  return new;
end;
$function$;

drop trigger if exists trg_tasks_capture_started_at on public.tasks;
create trigger trg_tasks_capture_started_at
before insert or update of status on public.tasks
for each row execute function private.capture_task_started_at();

create or replace function public.guard_task_dependency_transition()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_now timestamptz := pg_catalog.clock_timestamp();
  v_dependency record;
  v_predecessor public.tasks%rowtype;
  v_reference timestamptz;
begin
  if old.status is not distinct from new.status
     or new.status not in ('in_progress', 'done') then
    return new;
  end if;

  if new.start_at is null then
    new.start_at := v_now;
  end if;
  if new.status = 'done' and new.completed_at is null then
    new.completed_at := v_now;
  end if;

  for v_dependency in
    select dependency_type, lag_minutes, depends_on_task_id
      from public.task_dependencies
     where task_id = new.id
     order by depends_on_task_id
  loop
    if v_dependency.dependency_type in ('finish_to_finish', 'start_to_finish')
       and new.status <> 'done' then
      continue;
    end if;

    select * into v_predecessor
      from public.tasks
     where id = v_dependency.depends_on_task_id;

    if not found then
      raise exception 'A required predecessor task no longer exists'
        using errcode = '23503';
    end if;

    if v_dependency.dependency_type in ('finish_to_start', 'finish_to_finish') then
      if v_predecessor.status <> 'done' then
        raise exception 'A predecessor task must be completed before this task can advance'
          using errcode = '23514';
      end if;
      v_reference := coalesce(v_predecessor.completed_at, v_predecessor.updated_at);
    else
      if v_predecessor.status not in ('in_progress', 'done') then
        raise exception 'A predecessor task must have started before this task can advance'
          using errcode = '23514';
      end if;
      v_reference := v_predecessor.started_at;
    end if;

    if v_reference is null
       or v_now < v_reference + pg_catalog.make_interval(mins => v_dependency.lag_minutes) then
      raise exception 'A task dependency or its lag period has not been satisfied'
        using errcode = '23514';
    end if;
  end loop;

  return new;
end;
$function$;

commit;
