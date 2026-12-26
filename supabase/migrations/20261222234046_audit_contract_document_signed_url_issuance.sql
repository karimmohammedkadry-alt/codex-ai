-- Audit the issuance of short-lived signed URLs for private contract documents.
begin;

create or replace function public.log_codex_contract_document_access(
  p_document_id uuid
)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_contract_id uuid;
  v_file_name text;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not (
       private.has_codex_permission('contracts.view')
       or private.has_codex_permission('contracts.manage')
     ) then
    raise exception 'Insufficient permissions to access contract documents'
      using errcode = '42501';
  end if;

  if p_document_id is null then
    raise exception 'A contract document is required'
      using errcode = '22023';
  end if;

  select contract_id, file_name
    into v_contract_id, v_file_name
    from public.contract_documents
   where id = p_document_id;

  if not found then
    raise exception 'Contract document not found'
      using errcode = 'P0002';
  end if;

  insert into public.audit_logs (
    actor_uid, action, entity_type, entity_id, before_data, after_data
  ) values (
    v_uid,
    'signed_url_issued',
    'contract_document',
    p_document_id::text,
    null,
    pg_catalog.jsonb_build_object(
      'contract_id', v_contract_id,
      'file_name', v_file_name
    )
  );
end;
$function$;

revoke all on function public.log_codex_contract_document_access(uuid) from public, anon;
grant execute on function public.log_codex_contract_document_access(uuid) to authenticated;

do $verification$
begin
  if has_function_privilege('anon',
       'public.log_codex_contract_document_access(uuid)', 'EXECUTE') then
    raise exception 'Anonymous document access logging must remain revoked';
  end if;
  if not has_function_privilege('authenticated',
       'public.log_codex_contract_document_access(uuid)', 'EXECUTE') then
    raise exception 'Authenticated document access logging is unavailable';
  end if;
end;
$verification$;

commit;
