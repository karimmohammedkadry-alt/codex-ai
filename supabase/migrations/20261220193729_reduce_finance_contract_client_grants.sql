-- Remove authenticated DML privileges that have no matching RLS write policy.
-- Receipt and contract document insert/delete workflows remain available;
-- provider signature events remain read-only to authenticated clients.

begin;

revoke update on table
  public.client_payment_receipts,
  public.contract_documents
from public, anon, authenticated;

revoke insert, update, delete, truncate, references, trigger
  on table public.contract_signature_events
from public, anon, authenticated;

grant select on table public.contract_signature_events to authenticated;

do $verification$
begin
  if has_table_privilege('authenticated', 'public.client_payment_receipts', 'UPDATE')
     or has_table_privilege('authenticated', 'public.contract_documents', 'UPDATE') then
    raise exception 'Unexpected authenticated UPDATE privilege remains on receipt/document tables';
  end if;

  if has_table_privilege('authenticated', 'public.contract_signature_events', 'INSERT')
     or has_table_privilege('authenticated', 'public.contract_signature_events', 'UPDATE')
     or has_table_privilege('authenticated', 'public.contract_signature_events', 'DELETE') then
    raise exception 'Authenticated clients retain write privileges on signature event records';
  end if;

  if not has_table_privilege('authenticated', 'public.contract_signature_events', 'SELECT') then
    raise exception 'Authenticated read access to signature events was removed unexpectedly';
  end if;
end;
$verification$;

commit;
