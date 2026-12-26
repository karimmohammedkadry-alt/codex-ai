-- Static regression coverage for finance audit-field column privileges.
begin;

do $$
begin
  if pg_catalog.has_column_privilege(
       'authenticated', 'public.operational_expenses', 'created_by_uid', 'UPDATE'
     )
     or pg_catalog.has_column_privilege(
       'authenticated', 'public.operational_expenses', 'created_at', 'UPDATE'
     ) then
    raise exception 'Operational expense audit fields remain directly updateable';
  end if;

  if pg_catalog.has_column_privilege(
       'authenticated', 'public.project_financials', 'created_at', 'UPDATE'
     )
     or pg_catalog.has_column_privilege(
       'authenticated', 'public.project_financials', 'updated_by_uid', 'UPDATE'
     ) then
    raise exception 'Project financial audit fields remain directly updateable';
  end if;

  if not pg_catalog.has_column_privilege(
       'authenticated', 'public.operational_expenses', 'amount', 'UPDATE'
     )
     or not pg_catalog.has_column_privilege(
       'authenticated', 'public.project_financials', 'actual_cost', 'UPDATE'
     ) then
    raise exception 'Expected finance business-field update grants are missing';
  end if;
end;
$$;

rollback;
