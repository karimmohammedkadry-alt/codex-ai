-- Run after applying 20261212172505_atomic_client_excel_import_and_export_audit.sql.
-- Static database regression checks; no business rows are inserted or changed.
DO $$
DECLARE
  v_import_oid oid := to_regprocedure('public.import_clients_excel_atomic(uuid,text,text,jsonb)');
  v_export_oid oid := to_regprocedure('public.log_client_export(text,integer,jsonb)');
  v_import_definition text;
BEGIN
  IF v_import_oid IS NULL THEN
    RAISE EXCEPTION 'Atomic Excel import RPC is missing';
  END IF;
  IF v_export_oid IS NULL THEN
    RAISE EXCEPTION 'Client export audit RPC is missing';
  END IF;
  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid = v_import_oid) THEN
    RAISE EXCEPTION 'Import RPC must be SECURITY DEFINER';
  END IF;
  IF NOT has_function_privilege('authenticated', v_import_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'Authenticated users must be able to invoke authorized imports';
  END IF;
  IF has_function_privilege('anon', v_import_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous users must not invoke imports';
  END IF;
  IF NOT has_function_privilege('authenticated', v_export_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'Authenticated users must be able to record authorized exports';
  END IF;
  IF has_function_privilege('anon', v_export_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous users must not invoke export audit';
  END IF;

  IF position('private.has_codex_permission(''clients.import'')' IN pg_get_functiondef(v_export_oid)) = 0 THEN
    RAISE EXCEPTION 'Export audit must require clients.import for client import error exports';
  END IF;
  IF position('private.has_codex_permission(''reports.view'')' IN pg_get_functiondef(v_export_oid)) = 0 THEN
    RAISE EXCEPTION 'Export audit must require reports.view for report exports';
  END IF;

  SELECT pg_get_functiondef(v_import_oid) INTO v_import_definition;
  IF position('pg_advisory_xact_lock' IN v_import_definition) = 0 THEN
    RAISE EXCEPTION 'Import RPC must serialize duplicate checks';
  END IF;
  IF position('Recheck after acquiring the lock' IN v_import_definition) = 0 THEN
    RAISE EXCEPTION 'Import RPC must recheck same-batch idempotency after lock acquisition';
  END IF;
  IF position('p_rows IS NULL' IN v_import_definition) = 0 THEN
    RAISE EXCEPTION 'Import RPC must reject a null payload';
  END IF;
  IF position('Each import row must be a JSON object' IN v_import_definition) = 0 THEN
    RAISE EXCEPTION 'Import RPC must reject non-object row payloads';
  END IF;
  IF position('client_import_rows' IN v_import_definition) = 0 THEN
    RAISE EXCEPTION 'Import RPC must persist row-level results';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.client_import_rows'::regclass
      AND contype = 'u'
      AND pg_get_constraintdef(oid) = 'UNIQUE (batch_id, row_number)'
  ) THEN
    RAISE EXCEPTION 'Import row idempotency constraint is missing';
  END IF;
END;
$$;
