-- Read-only catalog regression for project-attributed operational expenses.
-- No business rows are inserted or modified.
begin;
select plan(5);

select ok(
  exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'operational_expenses'
      and column_name = 'project_id'
      and is_nullable = 'YES'
      and data_type = 'uuid'
  ),
  'operational expenses expose an optional project UUID'
);

select ok(
  exists (
    select 1
    from pg_constraint
    where conrelid = 'public.operational_expenses'::regclass
      and conname = 'operational_expenses_project_id_fkey'
      and contype = 'f'
      and confdeltype = 'r'
  ),
  'project attribution references projects and prevents deleting linked projects'
);

select ok(
  exists (
    select 1
    from pg_indexes
    where schemaname = 'public'
      and tablename = 'operational_expenses'
      and indexname = 'idx_operational_expenses_project_expense_date'
  ),
  'project expense lookups have a supporting index'
);

select ok(
  (select relrowsecurity from pg_class where oid = 'public.operational_expenses'::regclass),
  'operational expense RLS remains enabled'
);

select ok(
  exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename = 'operational_expenses'
      and policyname = 'operational_expenses_insert'
      and cmd = 'INSERT'
      and with_check like '%finance.manage%'
  ),
  'expense insertion remains protected by finance.manage'
);

select * from finish();
rollback;
