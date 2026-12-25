-- Read-only catalog regression checks for private Knowledge Base attachments.
-- This script creates no records and performs no Storage operations.
do $$
declare
  v_rls boolean;
  v_table_policies integer;
  v_storage_policies integer;
  v_bucket_public boolean;
  v_bucket_limit bigint;
begin
  select c.relrowsecurity into v_rls
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public'
     and c.relname = 'knowledge_article_attachments';

  if coalesce(v_rls, false) is not true then
    raise exception 'Knowledge attachment metadata must have RLS enabled';
  end if;

  if has_table_privilege('anon', 'public.knowledge_article_attachments', 'select')
     or has_table_privilege('anon', 'public.knowledge_article_attachments', 'insert')
     or has_table_privilege('anon', 'public.knowledge_article_attachments', 'update')
     or has_table_privilege('anon', 'public.knowledge_article_attachments', 'delete') then
    raise exception 'anon must have no Knowledge attachment metadata privileges';
  end if;

  if not has_table_privilege('authenticated', 'public.knowledge_article_attachments', 'select')
     or not has_table_privilege('authenticated', 'public.knowledge_article_attachments', 'insert')
     or not has_table_privilege('authenticated', 'public.knowledge_article_attachments', 'delete')
     or has_table_privilege('authenticated', 'public.knowledge_article_attachments', 'update') then
    raise exception 'authenticated table grants do not match the immutable attachment workflow';
  end if;

  select count(*) into v_table_policies
    from pg_policies
   where schemaname = 'public'
     and tablename = 'knowledge_article_attachments'
     and policyname in (
       'knowledge_article_attachments_read',
       'knowledge_article_attachments_insert',
       'knowledge_article_attachments_delete'
     );

  if v_table_policies <> 3 then
    raise exception 'Expected three Knowledge attachment table policies; found %', v_table_policies;
  end if;

  select public, file_size_limit into v_bucket_public, v_bucket_limit
    from storage.buckets
   where id = 'codex-knowledge-files';

  if not found or v_bucket_public is distinct from false or v_bucket_limit <> 20971520 then
    raise exception 'Knowledge attachment bucket must be private with a 20 MiB size limit';
  end if;

  select count(*) into v_storage_policies
    from pg_policies
   where schemaname = 'storage'
     and tablename = 'objects'
     and policyname in (
       'codex_knowledge_files_insert',
       'codex_knowledge_files_select',
       'codex_knowledge_files_delete'
     );

  if v_storage_policies <> 3 then
    raise exception 'Expected three Knowledge Storage policies; found %', v_storage_policies;
  end if;
end;
$$;
