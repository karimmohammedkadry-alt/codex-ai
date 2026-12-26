-- Catalog-level regression checks for the narrowly scoped failed-attachment cleanup path.
-- Run only after the migration is applied to an approved disposable database.

do $$
declare
  v_definition text;
  v_signature regprocedure :=
    'public.cleanup_failed_codex_chat_attachment_message(uuid,text)'::regprocedure;
begin
  if v_signature is null then
    raise exception 'chat attachment compensation function is missing';
  end if;

  v_definition := lower(pg_get_functiondef(v_signature));

  if position('current_firebase_uid' in v_definition) = 0
     or position('sender_uid' in v_definition) = 0
     or position('created_at' in v_definition) = 0
     or position('interval ''2 minutes''' in v_definition) = 0
     or position('chat_message_attachments' in v_definition) = 0
     or position('expected_body' in v_definition) = 0 then
    raise exception 'chat cleanup function is missing sender, age, body, or attachment safeguards';
  end if;

  if has_table_privilege('authenticated', 'public.internal_messages', 'DELETE') then
    raise exception 'authenticated users must not receive broad internal_messages DELETE access';
  end if;

  if has_function_privilege(
    'anon',
    'public.cleanup_failed_codex_chat_attachment_message(uuid,text)',
    'EXECUTE'
  ) then
    raise exception 'anonymous users must not execute chat attachment cleanup';
  end if;

  if not has_function_privilege(
    'authenticated',
    'public.cleanup_failed_codex_chat_attachment_message(uuid,text)',
    'EXECUTE'
  ) then
    raise exception 'authenticated users need the narrowly scoped compensation RPC';
  end if;
end;
$$;
