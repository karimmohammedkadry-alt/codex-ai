-- Enforce the matching permission for every supported export-audit type.
-- This function records audit metadata only; the actual data export remains
-- subject to the caller's table/RLS permissions.
CREATE OR REPLACE FUNCTION public.log_client_export(
  p_export_type text,
  p_row_count integer,
  p_filters jsonb DEFAULT '{}'::jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_uid text;
  v_id uuid;
BEGIN
  v_uid := private.current_firebase_uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF p_export_type NOT IN ('assigned_clients', 'all_clients', 'client_import_errors', 'report') THEN
    RAISE EXCEPTION 'Invalid export type';
  END IF;

  IF p_row_count IS NULL OR p_row_count < 0 THEN
    RAISE EXCEPTION 'Invalid row count';
  END IF;

  IF p_export_type = 'all_clients'
     AND (NOT private.has_codex_permission('clients.export_all')
       OR NOT private.has_codex_permission('clients.view_all')) THEN
    RAISE EXCEPTION 'Not authorized to export all clients' USING ERRCODE = '42501';
  END IF;

  IF p_export_type = 'assigned_clients'
     AND NOT private.has_codex_permission('clients.export_all') THEN
    RAISE EXCEPTION 'Not authorized to export clients' USING ERRCODE = '42501';
  END IF;

  IF p_export_type = 'client_import_errors'
     AND NOT private.has_codex_permission('clients.import') THEN
    RAISE EXCEPTION 'Not authorized to export client import errors' USING ERRCODE = '42501';
  END IF;

  IF p_export_type = 'report'
     AND NOT private.has_codex_permission('reports.view') THEN
    RAISE EXCEPTION 'Not authorized to export reports' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.data_export_logs(exported_by_uid, export_type, row_count, filters)
  VALUES (v_uid, p_export_type, p_row_count, COALESCE(p_filters, '{}'::jsonb))
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$function$;
