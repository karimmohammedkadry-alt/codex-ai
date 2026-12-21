-- Invoice-linked payment rows are ledger entries created by the atomic payment RPC.
-- Keep the generic table API restricted to non-invoice payments for every DML path.

drop policy if exists client_payments_update on public.client_payments;
create policy client_payments_update
on public.client_payments
for update to authenticated
using (
  private.is_active_codex_account()
  and private.has_codex_permission('finance.manage')
  and invoice_id is null
)
with check (
  private.is_active_codex_account()
  and private.has_codex_permission('finance.manage')
  and invoice_id is null
);

drop policy if exists client_payments_insert on public.client_payments;
create policy client_payments_insert
on public.client_payments
for insert to authenticated
with check (
  private.is_active_codex_account()
  and private.has_codex_permission('finance.manage')
  and created_by_uid = private.current_firebase_uid()
  and invoice_id is null
);

drop policy if exists client_payments_delete on public.client_payments;
create policy client_payments_delete
on public.client_payments
for delete to authenticated
using (
  private.is_active_codex_account()
  and private.has_codex_permission('finance.manage')
  and invoice_id is null
);

do $verification$
declare
  v_policy record;
begin
  select qual, with_check
    into v_policy
    from pg_catalog.pg_policies
   where schemaname = 'public'
     and tablename = 'client_payments'
     and policyname = 'client_payments_update';

  if not found
     or pg_catalog.position('invoice_id IS NULL' in pg_catalog.upper(coalesce(v_policy.qual, ''))) = 0
     or pg_catalog.position('invoice_id IS NULL' in pg_catalog.upper(coalesce(v_policy.with_check, ''))) = 0 then
    raise exception 'Invoice-linked payment UPDATE remains available through the generic table API';
  end if;
end;
$verification$;
