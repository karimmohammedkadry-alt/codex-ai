begin;

-- Contract document versions are an audit trail. No client-facing hard-delete
-- workflow exists, so authenticated users must not remove document rows.
drop policy if exists contract_documents_delete on public.contract_documents;
revoke delete on table public.contract_documents from public, anon, authenticated;

do $verification$
begin
  if has_table_privilege('authenticated', 'public.contract_documents', 'DELETE') then
    raise exception 'Authenticated users must not retain hard-delete access to contract documents';
  end if;

  if exists (
    select 1
      from pg_policies
     where schemaname = 'public'
       and tablename = 'contract_documents'
       and cmd = 'DELETE'
  ) then
    raise exception 'A contract-document DELETE policy must not remain';
  end if;
end;
$verification$;

commit;
