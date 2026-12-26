-- Allow Knowledge managers to remove an uploaded object when metadata creation
-- failed, while keeping deletion restricted to this private bucket and an
-- existing article folder. This prevents failed uploads from leaving
-- inaccessible Storage objects behind.
drop policy if exists codex_knowledge_files_delete on storage.objects;
create policy codex_knowledge_files_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'codex-knowledge-files'
  and private.is_active_codex_account()
  and private.has_codex_permission('knowledge.manage')
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and exists (
    select 1 from public.knowledge_articles a
    where a.id = ((storage.foldername(name))[1])::uuid
  )
);
