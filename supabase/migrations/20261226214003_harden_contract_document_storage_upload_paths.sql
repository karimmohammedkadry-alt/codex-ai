-- Restrict contract document uploads to an existing contract's dedicated folder.
-- The client uploads the Storage object before inserting contract_documents metadata,
-- so the policy validates the parent contract, not a metadata row that does not exist yet.
-- Existing Storage objects are untouched; this policy only governs future INSERTs.

ALTER POLICY codex_contract_documents_insert
ON storage.objects
WITH CHECK (
  bucket_id = 'codex-contract-documents'
  AND private.is_active_codex_account()
  AND private.has_codex_permission('contracts.manage')
  AND cardinality(storage.foldername(name)) = 1
  AND storage.filename(name) <> ''
  AND EXISTS (
    SELECT 1
    FROM public.client_contracts AS contract
    WHERE contract.id::text = (storage.foldername(name))[1]
  )
);
