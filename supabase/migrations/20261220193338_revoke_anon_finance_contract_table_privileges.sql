-- Remove legacy anon DML grants from sensitive finance and contract tables.
-- Authenticated grants and RLS policies are intentionally unchanged.

begin;

revoke all on table
  public.client_payment_receipts,
  public.client_payment_reversals,
  public.contract_documents,
  public.contract_signature_events
from public, anon;

do $verification$
declare
  v_table text;
  v_privilege text;
begin
  foreach v_table in array array[
    'public.client_payment_receipts',
    'public.client_payment_reversals',
    'public.contract_documents',
    'public.contract_signature_events'
  ] loop
    foreach v_privilege in array array[
      'SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'
    ] loop
      if has_table_privilege('anon', v_table, v_privilege) then
        raise exception 'Anon retains % on %', v_privilege, v_table;
      end if;
    end loop;
  end loop;
end;
$verification$;

commit;
