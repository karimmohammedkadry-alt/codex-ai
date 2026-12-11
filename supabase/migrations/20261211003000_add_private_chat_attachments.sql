-- Private file attachments for internal direct and team messages.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'codex-chat-files',
  'codex-chat-files',
  false,
  20971520,
  array[
    'application/pdf',
    'image/jpeg',
    'image/png',
    'image/webp',
    'text/plain',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
  ]
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create table if not exists public.chat_message_attachments (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null references public.internal_messages(id) on delete cascade,
  sender_uid text not null,
  file_name text not null check (char_length(file_name) between 1 and 255),
  storage_path text not null unique,
  content_type text not null,
  file_size bigint not null check (file_size > 0 and file_size <= 20971520),
  created_at timestamptz not null default now()
);

create index if not exists chat_message_attachments_message_idx
  on public.chat_message_attachments(message_id, created_at);

alter table public.chat_message_attachments enable row level security;
revoke all on table public.chat_message_attachments from anon, public;
grant select, insert, delete on table public.chat_message_attachments to authenticated;

drop policy if exists chat_attachments_select_message_members on public.chat_message_attachments;
create policy chat_attachments_select_message_members
on public.chat_message_attachments
for select
to authenticated
using (
  public.is_active_codex_user()
  and exists (
    select 1
    from public.internal_messages m
    where m.id = message_id
      and (
        m.sender_uid = public.current_firebase_uid()
        or m.recipient_uid = public.current_firebase_uid()
        or (m.team_wide = true and public.has_codex_permission('team.view'))
      )
  )
);

drop policy if exists chat_attachments_insert_sender on public.chat_message_attachments;
create policy chat_attachments_insert_sender
on public.chat_message_attachments
for insert
to authenticated
with check (
  public.is_active_codex_user()
  and sender_uid = public.current_firebase_uid()
  and exists (
    select 1
    from public.internal_messages m
    where m.id = message_id
      and m.sender_uid = public.current_firebase_uid()
  )
);

drop policy if exists chat_attachments_delete_sender on public.chat_message_attachments;
create policy chat_attachments_delete_sender
on public.chat_message_attachments
for delete
to authenticated
using (
  sender_uid = public.current_firebase_uid()
  and public.is_active_codex_user()
);

drop policy if exists codex_chat_files_insert_sender on storage.objects;
create policy codex_chat_files_insert_sender
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'codex-chat-files'
  and (storage.foldername(name))[1] = public.current_firebase_uid()
  and exists (
    select 1
    from public.internal_messages m
    where m.id::text = (storage.foldername(name))[2]
      and m.sender_uid = public.current_firebase_uid()
      and public.is_active_codex_user()
  )
);

drop policy if exists codex_chat_files_select_members on storage.objects;
create policy codex_chat_files_select_members
on storage.objects
for select
to authenticated
using (
  bucket_id = 'codex-chat-files'
  and exists (
    select 1
    from public.chat_message_attachments a
    join public.internal_messages m on m.id = a.message_id
    where a.storage_path = name
      and (
        m.sender_uid = public.current_firebase_uid()
        or m.recipient_uid = public.current_firebase_uid()
        or (m.team_wide = true and public.has_codex_permission('team.view'))
      )
      and public.is_active_codex_user()
  )
);

drop policy if exists codex_chat_files_delete_sender on storage.objects;
create policy codex_chat_files_delete_sender
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'codex-chat-files'
  and (storage.foldername(name))[1] = public.current_firebase_uid()
  and public.is_active_codex_user()
);
