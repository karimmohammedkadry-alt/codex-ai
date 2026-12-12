-- Atomic, idempotent client XLSX import and permission-aligned export audit.
-- Applied only when this migration is deliberately promoted to Production.

CREATE OR REPLACE FUNCTION public.import_clients_excel_atomic(
  p_batch_id uuid,
  p_file_name text,
  p_sheet_name text,
  p_rows jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_uid text;
  v_existing public.client_import_batches%ROWTYPE;
  v_item jsonb;
  v_client jsonb;
  v_raw jsonb;
  v_errors jsonb;
  v_row_number integer;
  v_row_status text;
  v_client_id uuid;
  v_full_name text;
  v_phone text;
  v_lead_id text;
  v_inserted integer := 0;
  v_skipped integer := 0;
  v_errors_count integer := 0;
  v_duplicates integer := 0;
  v_total integer := 0;
BEGIN
  v_uid := private.current_firebase_uid();
  IF v_uid IS NULL OR NOT private.has_codex_permission('clients.import') THEN
    RAISE EXCEPTION 'Not authorized to import clients' USING ERRCODE = '42501';
  END IF;

  IF p_batch_id IS NULL OR p_file_name IS NULL OR btrim(p_file_name) = ''
     OR p_sheet_name IS NULL OR btrim(p_sheet_name) = '' THEN
    RAISE EXCEPTION 'Import file, sheet, and batch ID are required';
  END IF;
  IF jsonb_typeof(p_rows) <> 'array' OR jsonb_array_length(p_rows) < 1
     OR jsonb_array_length(p_rows) > 10000 THEN
    RAISE EXCEPTION 'Import payload must contain between 1 and 10000 rows';
  END IF;

  -- A retry with the same batch UUID returns the original result without inserting twice.
  SELECT * INTO v_existing
    FROM public.client_import_batches
   WHERE id = p_batch_id
     AND uploaded_by = v_uid;
  IF FOUND THEN
    RETURN jsonb_build_object(
      'batch_id', v_existing.id,
      'status', v_existing.status,
      'total_rows', v_existing.total_rows,
      'imported_rows', v_existing.imported_rows,
      'skipped_rows', v_existing.skipped_rows,
      'error_rows', v_existing.error_rows,
      'idempotent_replay', true,
      'summary', v_existing.summary
    );
  END IF;

  -- Serialize all imports so two simultaneous workbooks cannot pass duplicate checks together.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('codex-client-xlsx-import-global', 0)
  );

  INSERT INTO public.client_import_batches (
    id, file_name, uploaded_by, status, total_rows, imported_rows,
    skipped_rows, error_rows, summary
  ) VALUES (
    p_batch_id, p_file_name, v_uid, 'processing', jsonb_array_length(p_rows),
    0, 0, 0, jsonb_build_object('sheet_name', p_sheet_name)
  );

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_rows)
  LOOP
    v_total := v_total + 1;
    v_row_number := COALESCE(NULLIF(v_item->>'row_number', '')::integer, v_total + 1);
    v_raw := COALESCE(v_item->'raw_data', '{}'::jsonb);
    v_client := v_item->'client_data';
    v_errors := CASE
      WHEN jsonb_typeof(v_item->'validation_errors') = 'array'
        THEN v_item->'validation_errors'
      ELSE '[]'::jsonb
    END;
    v_row_status := COALESCE(v_item->>'row_status', 'valid');

    IF v_row_status NOT IN ('valid', 'duplicate', 'invalid', 'skipped') THEN
      v_row_status := 'invalid';
      v_errors := v_errors || jsonb_build_array('حالة الصف غير معروفة');
    END IF;

    IF v_row_status = 'valid' THEN
      IF jsonb_typeof(v_client) <> 'object' THEN
        v_row_status := 'invalid';
        v_errors := v_errors || jsonb_build_array('بيانات العميل غير صالحة');
      ELSE
        v_full_name := NULLIF(btrim(v_client->>'full_name'), '');
        v_phone := NULLIF(btrim(v_client->>'phone'), '');
        v_lead_id := NULLIF(btrim(COALESCE(v_client->'custom_fields'->>'lead_id', '')), '');

        IF v_full_name IS NULL THEN
          v_row_status := 'invalid';
          v_errors := v_errors || jsonb_build_array('اسم العميل مطلوب');
        ELSIF COALESCE(v_client->>'status', 'new') NOT IN
          ('new','contacted','interested','not_interested','qualified','converted','inactive') THEN
          v_row_status := 'invalid';
          v_errors := v_errors || jsonb_build_array('حالة العميل غير معتمدة');
        ELSE
          IF EXISTS (
            SELECT 1
              FROM public.clients c
             WHERE (
               v_phone IS NOT NULL
               AND NULLIF(pg_catalog.regexp_replace(
                 pg_catalog.translate(COALESCE(c.phone, ''),
                   '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹',
                   '01234567890123456789'),
                 '[^0-9]', '', 'g'), '') =
                 NULLIF(pg_catalog.regexp_replace(
                   pg_catalog.translate(v_phone,
                     '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹',
                     '01234567890123456789'),
                   '[^0-9]', '', 'g'), '')
               AND pg_catalog.lower(pg_catalog.regexp_replace(pg_catalog.btrim(c.full_name), '\s+', ' ', 'g')) =
                   pg_catalog.lower(pg_catalog.regexp_replace(v_full_name, '\s+', ' ', 'g'))
             )
             OR (
               v_lead_id IS NOT NULL
               AND c.source = 'CODEX Sales Contact Pack'
               AND c.custom_fields->>'lead_id' = v_lead_id
             )
          ) THEN
            v_row_status := 'duplicate';
            v_errors := v_errors || jsonb_build_array('هذا السجل موجود بالفعل في قاعدة العملاء');
          END IF;
        END IF;
      END IF;
    END IF;

    v_client_id := NULL;
    IF v_row_status = 'valid' THEN
      v_client_id := COALESCE(NULLIF(v_client->>'id', '')::uuid, pg_catalog.gen_random_uuid());
      INSERT INTO public.clients (
        id, full_name, company_name, phone, email, address, status, notes,
        source, custom_fields, created_by_user_id, import_batch_id
      ) VALUES (
        v_client_id,
        btrim(v_client->>'full_name'),
        NULLIF(btrim(v_client->>'company_name'), ''),
        NULLIF(btrim(v_client->>'phone'), ''),
        NULLIF(btrim(v_client->>'email'), ''),
        NULLIF(btrim(v_client->>'address'), ''),
        COALESCE(v_client->>'status', 'new'),
        NULLIF(btrim(v_client->>'notes'), ''),
        COALESCE(NULLIF(v_client->>'source', ''), 'Excel Import'),
        CASE WHEN jsonb_typeof(v_client->'custom_fields') = 'object'
          THEN v_client->'custom_fields' ELSE '{}'::jsonb END,
        v_uid,
        p_batch_id
      );
      v_inserted := v_inserted + 1;
    ELSIF v_row_status = 'duplicate' OR v_row_status = 'skipped' THEN
      v_skipped := v_skipped + 1;
      IF v_row_status = 'duplicate' THEN v_duplicates := v_duplicates + 1; END IF;
    ELSE
      v_errors_count := v_errors_count + 1;
    END IF;

    INSERT INTO public.client_import_rows (
      batch_id, row_number, raw_data, normalized_data,
      validation_errors, row_status, client_id
    ) VALUES (
      p_batch_id, v_row_number, v_raw,
      CASE WHEN jsonb_typeof(v_client) = 'object' THEN v_client ELSE NULL END,
      v_errors, CASE WHEN v_row_status = 'valid' THEN 'imported' ELSE v_row_status END,
      v_client_id
    );
  END LOOP;

  UPDATE public.client_import_batches
     SET status = CASE WHEN v_inserted > 0 THEN 'completed' ELSE 'failed' END,
         imported_rows = v_inserted,
         skipped_rows = v_skipped,
         error_rows = v_errors_count,
         completed_at = pg_catalog.now(),
         summary = jsonb_build_object(
           'sheet_name', p_sheet_name,
           'duplicate_rows', v_duplicates,
           'invalid_rows', v_errors_count,
           'skipped_rows', v_skipped,
           'atomic', true
         )
   WHERE id = p_batch_id;

  RETURN jsonb_build_object(
    'batch_id', p_batch_id,
    'status', CASE WHEN v_inserted > 0 THEN 'completed' ELSE 'failed' END,
    'total_rows', v_total,
    'imported_rows', v_inserted,
    'skipped_rows', v_skipped,
    'duplicate_rows', v_duplicates,
    'error_rows', v_errors_count,
    'idempotent_replay', false
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.import_clients_excel_atomic(uuid, text, text, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.import_clients_excel_atomic(uuid, text, text, jsonb) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.log_client_export(
  p_export_type text,
  p_row_count integer,
  p_filters jsonb DEFAULT '{}'::jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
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

  INSERT INTO public.data_export_logs(exported_by_uid, export_type, row_count, filters)
  VALUES (v_uid, p_export_type, p_row_count, COALESCE(p_filters, '{}'::jsonb))
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.log_client_export(text, integer, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.log_client_export(text, integer, jsonb) TO authenticated, service_role;
