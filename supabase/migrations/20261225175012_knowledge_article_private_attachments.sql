begin;

create table if not exists public.knowledge_article_attachments (
  id uuid primary key default gen_random_uuid(),
  article_id uuid not null references public.knowledge_articles(id) on delete restrict,
  file_name text not null check (length(btrim(file_name)) between 1 and 255),
  storage_path text not null unique,
  mime_type text not null check (mime_type in (
    'application/pdf',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'image/jpeg',
    'image/png',
    'image/webp',
    'text/plain'
  )),
  file_size_bytes bigint not null check (file_size_bytes between 1 and 20971520),
  uploaded_by_uid text not null,
  created_at timestamptz not null default now(),
  constraint knowledge_article_attachments_path_matches_article
    check (split_part(storage_path, '/', 1) = article_id::text)
);

create index if not exists knowledge_article_attachments_article_created_idx
  on public.knowledge_article_attachments(article_id, created_at desc, id);

alter table public.knowledge_article_attachments enable row level security;
revoke all on public.knowledge_article_attachments from anon, public;
grant select, insert, delete on public.knowledge_article_attachments to authenticated;

drop policy if exists knowledge_article_attachments_read on public.knowledge_article_attachments;
create policy knowledge_article_attachments_read
on public.knowledge_article_attachments for select to authenticated
using (
  private.is_active_codex_account()
  and exists (
    select 1
    from public.knowledge_articles a
    where a.id = knowledge_article_attachments.article_id
      and (
        (a.status = 'published' and a.visibility = 'team'
          and private.has_codex_permission('knowledge.view'))
        or a.author_uid = private.current_firebase_uid()
        or private.has_codex_permission('knowledge.manage')
      )
  )
);

drop policy if exists knowledge_article_attachments_insert on public.knowledge_article_attachments;
create policy knowledge_article_attachments_insert
on public.knowledge_article_attachments for insert to authenticated
with check (
  private.is_active_codex_account()
  and private.has_codex_permission('knowledge.manage')
  and uploaded_by_uid = private.current_firebase_uid()
  and split_part(storage_path, '/', 1) = article_id::text
  and exists (
    select 1 from public.knowledge_articles a
    where a.id = knowledge_article_attachments.article_id
  )
);

drop policy if exists knowledge_article_attachments_delete on public.knowledge_article_attachments;
create policy knowledge_article_attachments_delete
on public.knowledge_article_attachments for delete to authenticated
using (
  private.is_active_codex_account()
  and private.has_codex_permission('knowledge.manage')
);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'codex-knowledge-files',
  'codex-knowledge-files',
  false,
  20971520,
  array[
    'application/pdf',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'image/jpeg',
    'image/png',
    'image/webp',
    'text/plain'
  ]::text[]
)
on conflict (id) do nothing;

drop policy if exists codex_knowledge_files_insert on storage.objects;
create policy codex_knowledge_files_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'codex-knowledge-files'
  and private.is_active_codex_account()
  and private.has_codex_permission('knowledge.manage')
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and exists (
    select 1 from public.knowledge_articles a
    where a.id = ((storage.foldername(name))[1])::uuid
  )
);

drop policy if exists codex_knowledge_files_select on storage.objects;
create policy codex_knowledge_files_select
on storage.objects for select to authenticated
using (
  bucket_id = 'codex-knowledge-files'
  and private.is_active_codex_account()
  and exists (
    select 1
    from public.knowledge_article_attachments att
    join public.knowledge_articles a on a.id = att.article_id
    where att.storage_path = storage.objects.name
      and (
        (a.status = 'published' and a.visibility = 'team'
          and private.has_codex_permission('knowledge.view'))
        or a.author_uid = private.current_firebase_uid()
        or private.has_codex_permission('knowledge.manage')
      )
  )
);

drop policy if exists codex_knowledge_files_delete on storage.objects;
create policy codex_knowledge_files_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'codex-knowledge-files'
  and private.is_active_codex_account()
  and private.has_codex_permission('knowledge.manage')
  and exists (
    select 1 from public.knowledge_article_attachments att
    where att.storage_path = storage.objects.name
  )
);

commit;
