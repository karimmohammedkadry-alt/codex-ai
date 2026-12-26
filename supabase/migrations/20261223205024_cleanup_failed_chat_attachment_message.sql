-- Narrow compensation path for chat messages created immediately before an
-- attachment upload. Ordinary message deletion remains revoked for authenticated users.
create or replace function public.cleanup_failed_codex_chat_attachment_message(
  p_message_id uuid,
  p_expected_body text
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_message public.internal_messages%rowtype;
  v_deleted integer;
begin
  if v_uid is null or not private.is_active_codex_account() then
    raise exception 'Active CODEX account required'
      using errcode = '42501';
  end if;

  if p_message_id is null or p_expected_body is null then
    raise exception 'Message id and expected body are required'
      using errcode = '22023';
  end if;

  select *
    into v_message
    from public.internal_messages
   where id = p_message_id
   for update;

  if not found
     or v_message.sender_uid is distinct from v_uid
     or v_message.body is distinct from p_expected_body
     or v_message.created_at < pg_catalog.now() - interval '2 minutes'
     or exists (
       select 1
         from public.chat_message_attachments a
        where a.message_id = p_message_id
     ) then
    raise exception 'This message is not eligible for attachment-failure cleanup'
      using errcode = '42501';
  end if;

  delete from public.internal_messages
   where id = p_message_id
     and sender_uid = v_uid;

  get diagnostics v_deleted = row_count;
  if v_deleted <> 1 then
    raise exception 'Temporary chat message cleanup failed';
  end if;
end;
$function$;

revoke all on function public.cleanup_failed_codex_chat_attachment_message(uuid, text)
  from public, anon;
grant execute on function public.cleanup_failed_codex_chat_attachment_message(uuid, text)
  to authenticated;
