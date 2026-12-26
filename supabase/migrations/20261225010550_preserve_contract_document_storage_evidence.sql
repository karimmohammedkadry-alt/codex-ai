begin;

drop policy if exists codex_contract_documents_delete on storage.objects;
create policy codex_contract_documents_delete
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'codex-contract-documents'
  and private.is_active_codex_account()
  and private.has_codex_permission('contracts.manage')
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and exists (
    select 1
      from public.client_contracts c
     where c.id = ((storage.foldername(objects.name))[1])::uuid
  )
  and not exists (
    select 1
      from public.contract_documents d
     where d.storage_path = objects.name
  )
);

commit;
