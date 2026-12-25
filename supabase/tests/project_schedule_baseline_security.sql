-- Catalog-only regression for the project schedule baseline snapshot.
-- No task or project records are created or changed.
begin;
select plan(5);

select ok(
  exists (select 1 from information_schema.columns where table_schema='public' and table_name='tasks' and column_name='baseline_start_at')
  and exists (select 1 from information_schema.columns where table_schema='public' and table_name='tasks' and column_name='baseline_due_at')
  and exists (select 1 from information_schema.columns where table_schema='public' and table_name='tasks' and column_name='baseline_captured_at')
  and exists (select 1 from information_schema.columns where table_schema='public' and table_name='tasks' and column_name='baseline_captured_by_uid'),
  'task baseline snapshot columns exist'
);

select ok(
  exists (select 1 from pg_trigger where tgrelid='public.tasks'::regclass and tgname='task_schedule_baseline_guard' and not tgisinternal),
  'task baseline columns are guarded against direct client writes'
);

select ok(
  has_function_privilege('authenticated','public.capture_project_schedule_baseline(uuid,boolean)','EXECUTE'),
  'authenticated users can call the project baseline RPC'
);

select ok(
  not has_function_privilege('anon','public.capture_project_schedule_baseline(uuid,boolean)','EXECUTE'),
  'anonymous users cannot capture project baselines'
);

select ok(
  exists (
    select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public' and p.proname='capture_project_schedule_baseline'
      and coalesce(array_to_string(p.proconfig,','),'') like '%search_path=%'
  ),
  'baseline RPC has an explicit search path'
);

select * from finish();
rollback;
