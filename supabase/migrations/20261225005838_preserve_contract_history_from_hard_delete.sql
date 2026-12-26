begin;

-- Contract history has no archive/restore workflow. Keep records immutable
-- at the row-lifecycle boundary; termination remains the supported end state.
drop policy if exists client_contracts_delete on public.client_contracts;
revoke delete on table public.client_contracts from public, anon, authenticated;

do $verification$
begin
  if has_table_privilege('authenticated', 'public.client_contracts', 'DELETE') then
    raise exception 'Authenticated users must not retain hard-delete access to contracts';
  end if;

  if exists (
    select 1
      from pg_policies
     where schemaname = 'public'
       and tablename = 'client_contracts'
       and cmd = 'DELETE'
  ) then
    raise exception 'A client-contract DELETE policy must not remain';
  end if;
end;
$verification$;

commit;
