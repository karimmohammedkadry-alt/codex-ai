begin;

drop policy if exists codex_payment_receipts_storage_delete on storage.objects;
create policy codex_payment_receipts_storage_delete
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'codex-payment-receipts'
  and private.is_active_codex_account()
  and private.has_codex_permission('finance.manage')
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and exists (
    select 1
      from public.client_payments p
     where p.id = ((storage.foldername(objects.name))[1])::uuid
  )
  and not exists (
    select 1
      from public.client_payment_receipts r
     where r.storage_path = objects.name
  )
);

commit;
