-- Regression guard for immutable weekly owner PDF history.
-- Run in the Stage 5 database regression suite after applying migrations.

do $test$
declare
  v_definition text;
begin
  if to_regclass('public.weekly_owner_report_file_versions') is null then
    raise exception 'Weekly owner report version history table is missing';
  end if;

  if has_table_privilege('authenticated','public.weekly_owner_report_file_versions','INSERT')
     or has_table_privilege('authenticated','public.weekly_owner_report_file_versions','UPDATE')
     or has_table_privilege('authenticated','public.weekly_owner_report_file_versions','DELETE') then
    raise exception 'Authenticated users must not mutate archived report versions';
  end if;

  if not has_table_privilege('authenticated','public.weekly_owner_report_file_versions','SELECT') then
    raise exception 'Owner UI cannot read archived report versions';
  end if;

  select pg_get_functiondef(
    'public.replace_weekly_owner_report_files(uuid,jsonb,text)'::regprocedure
  ) into v_definition;

  if position('insert into public.weekly_owner_report_file_versions' in lower(v_definition)) = 0
     or position('delete from public.weekly_owner_report_files' in lower(v_definition)) = 0
     or position('insert into public.weekly_owner_report_file_versions' in lower(v_definition))
        > position('delete from public.weekly_owner_report_files' in lower(v_definition)) then
    raise exception 'Current report files must be archived before replacing their active metadata';
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid='public.weekly_owner_report_file_versions'::regclass
      and contype='f' and confdeltype='r'
  ) then
    raise exception 'Archived report versions must prevent parent report deletion';
  end if;
end;
$test$;
