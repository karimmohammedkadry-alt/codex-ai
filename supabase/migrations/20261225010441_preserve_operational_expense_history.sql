begin;

-- Operational expenses are financial evidence. The current UI has no
-- archive/delete workflow, so preserve the ledger rows instead of hard-deleting them.
drop policy if exists operational_expenses_delete on public.operational_expenses;
revoke delete on table public.operational_expenses from public, anon, authenticated;

do $verification$
begin
  if has_table_privilege('authenticated', 'public.operational_expenses', 'DELETE') then
    raise exception 'Authenticated users must not hard-delete operational expenses';
  end if;

  if exists (
    select 1 from pg_policies
     where schemaname = 'public'
       and tablename = 'operational_expenses'
       and cmd = 'DELETE'
  ) then
    raise exception 'Operational expense DELETE policy must not remain';
  end if;
end;
$verification$;

commit;
