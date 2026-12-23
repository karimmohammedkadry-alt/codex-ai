create or replace function private.redact_codex_audit_json(p_value jsonb)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $function$
declare
  v_result jsonb;
begin
  if p_value is null then
    return null;
  end if;

  if jsonb_typeof(p_value) = 'object' then
    select coalesce(
      pg_catalog.jsonb_object_agg(
        entry.key,
        case
          when entry.key ~* '(password|passphrase|access.?token|refresh.?token|client.?secret|api.?key|authorization|bearer|secret|credential|private.?key|code.?verifier)'
            then '"[REDACTED]"'::jsonb
          else private.redact_codex_audit_json(entry.value)
        end
      ),
      '{}'::jsonb
    )
    into v_result
    from pg_catalog.jsonb_each(p_value) as entry;
    return v_result;
  elsif jsonb_typeof(p_value) = 'array' then
    select coalesce(
      pg_catalog.jsonb_agg(private.redact_codex_audit_json(entry.value)),
      '[]'::jsonb
    )
    into v_result
    from pg_catalog.jsonb_array_elements(p_value) as entry;
    return v_result;
  end if;

  return p_value;
end;
$function$;

create or replace function public.capture_codex_audit_log()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog', 'public', 'pg_temp'
as $function$
declare
  v_before jsonb;
  v_after jsonb;
  v_id text;
begin
  if tg_table_name = 'infrastructure_monitors'
     and tg_op = 'UPDATE'
     and (to_jsonb(new) - array['last_checked_at', 'last_response_ms', 'last_details', 'updated_at'])
         = (to_jsonb(old) - array['last_checked_at', 'last_response_ms', 'last_details', 'updated_at']) then
    return new;
  end if;

  if tg_op = 'INSERT' then
    v_after := private.redact_codex_audit_json(to_jsonb(new));
    v_id := to_jsonb(new)->>'id';
  elsif tg_op = 'UPDATE' then
    v_before := private.redact_codex_audit_json(to_jsonb(old));
    v_after := private.redact_codex_audit_json(to_jsonb(new));
    v_id := coalesce(to_jsonb(new)->>'id', to_jsonb(old)->>'id');
  else
    v_before := private.redact_codex_audit_json(to_jsonb(old));
    v_id := to_jsonb(old)->>'id';
  end if;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values(private.current_firebase_uid(), lower(tg_op), tg_table_name, v_id, v_before, v_after);

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$function$;

create or replace function public.write_audit_log()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog', 'public', 'pg_temp'
as $function$
declare
  entity_id_value text;
begin
  entity_id_value := coalesce(to_jsonb(new)->>'id', to_jsonb(old)->>'id');
  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values(
    private.current_firebase_uid(),
    lower(tg_op),
    tg_table_name,
    entity_id_value,
    case when tg_op in ('UPDATE','DELETE')
      then private.redact_codex_audit_json(to_jsonb(old)) else null end,
    case when tg_op in ('INSERT','UPDATE')
      then private.redact_codex_audit_json(to_jsonb(new)) else null end
  );
  if tg_op = 'DELETE' then return old; else return new; end if;
end;
$function$;

update public.audit_logs
   set before_data = private.redact_codex_audit_json(before_data),
       after_data = private.redact_codex_audit_json(after_data)
 where before_data is not null or after_data is not null;
