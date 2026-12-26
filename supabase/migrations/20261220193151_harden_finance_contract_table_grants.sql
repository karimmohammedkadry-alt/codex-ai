-- Remove non-DML table privileges from client-facing roles on sensitive records.
-- Existing CRUD grants and RLS policies are intentionally preserved.
-- Development branch only.

begin;

revoke truncate, references, trigger on table
  public.client_payment_receipts,
  public.client_payment_reversals,
  public.contract_documents,
  public.contract_signature_events
from public, anon, authenticated;

do $verification$
declare
  v_table text;
begin
  foreach v_table in array array[
    'public.client_payment_receipts',
    'public.client_payment_reversals',
    'public.contract_documents',
    'public.contract_signature_events'
  ] loop
    if has_table_privilege('anon', v_table, 'TRUNCATE')
       or has_table_privilege('anon', v_table, 'REFERENCES')
       or has_table_privilege('anon', v_table, 'TRIGGER')
       or has_table_privilege('authenticated', v_table, 'TRUNCATE')
       or has_table_privilege('authenticated', v_table, 'REFERENCES')
       or has_table_privilege('authenticated', v_table, 'TRIGGER') then
      raise exception 'Unexpected non-DML privilege remains on %', v_table;
    end if;
  end loop;
end;
$verification$;

commit;
