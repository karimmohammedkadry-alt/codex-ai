CREATE OR REPLACE FUNCTION public.capture_codex_audit_log()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
  v_before jsonb;
  v_after jsonb;
  v_id text;
begin
  -- Routine monitor polling updates last_checked_at, response time and details
  -- every interval. Keep real status/config changes in the audit log, but do not
  -- let heartbeat telemetry crowd out human business actions.
  if tg_table_name = 'infrastructure_monitors'
     and tg_op = 'UPDATE'
     and (to_jsonb(new) - array['last_checked_at', 'last_response_ms', 'last_details', 'updated_at'])
         = (to_jsonb(old) - array['last_checked_at', 'last_response_ms', 'last_details', 'updated_at']) then
    return new;
  end if;

  if tg_op = 'INSERT' then
    v_after := to_jsonb(new);
    v_id := v_after->>'id';
  elsif tg_op = 'UPDATE' then
    v_before := to_jsonb(old);
    v_after := to_jsonb(new);
    v_id := coalesce(v_after->>'id', v_before->>'id');
  else
    v_before := to_jsonb(old);
    v_id := v_before->>'id';
  end if;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values(private.current_firebase_uid(), lower(tg_op), tg_table_name, v_id, v_before, v_after);

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$function$;
