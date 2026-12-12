-- Replace weekly owner report file metadata in one database transaction.
-- Uploaded objects use a new immutable run path; the previous metadata remains valid
-- until this function commits the complete replacement set.
CREATE OR REPLACE FUNCTION public.replace_weekly_owner_report_files(
  p_report_id uuid,
  p_files jsonb,
  p_owner_path text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_aggregate_count integer;
BEGIN
  IF COALESCE(auth.role(), '') <> 'service_role' THEN
    RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501';
  END IF;

  IF p_report_id IS NULL
     OR jsonb_typeof(p_files) IS DISTINCT FROM 'array'
     OR jsonb_array_length(p_files) < 1
     OR jsonb_array_length(p_files) > 501
     OR p_owner_path IS NULL
     OR length(p_owner_path) > 1024 THEN
    RAISE EXCEPTION 'Invalid report file replacement payload' USING ERRCODE = '22023';
  END IF;

  SELECT
    count(*) FILTER (WHERE item.value->>'file_type' = 'aggregate')
  INTO v_aggregate_count
  FROM jsonb_array_elements(p_files) AS item(value);

  IF v_aggregate_count <> 1 THEN
    RAISE EXCEPTION 'Exactly one aggregate PDF is required' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(p_files) AS item(value)
    WHERE jsonb_typeof(item.value) IS DISTINCT FROM 'object'
       OR COALESCE(item.value->>'file_type', '') NOT IN ('aggregate', 'employee')
       OR COALESCE(item.value->>'storage_path', '') = ''
       OR length(item.value->>'storage_path') > 1024
       OR position('/' || p_report_id::text || '/runs/' IN (item.value->>'storage_path')) = 0
       OR item.value->>'storage_path' ~ '(^/|(^|/)[.][.]?(/|$))'
       OR (item.value->>'file_type' = 'aggregate' AND item.value->>'employee_uid' IS NOT NULL)
       OR (item.value->>'file_type' = 'employee' AND COALESCE(item.value->>'employee_uid', '') = '')
  ) THEN
    RAISE EXCEPTION 'Invalid report file entry' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(p_files) AS item(value)
    WHERE item.value->>'file_type' = 'aggregate'
      AND item.value->>'storage_path' <> p_owner_path
  ) THEN
    RAISE EXCEPTION 'Aggregate path does not match owner path' USING ERRCODE = '22023';
  END IF;

  IF (
    SELECT count(DISTINCT item.value->>'storage_path')
    FROM jsonb_array_elements(p_files) AS item(value)
  ) <> jsonb_array_length(p_files) OR (
    SELECT count(DISTINCT item.value->>'employee_uid')
    FROM jsonb_array_elements(p_files) AS item(value)
    WHERE item.value->>'file_type' = 'employee'
  ) <> (
    SELECT count(*)
    FROM jsonb_array_elements(p_files) AS item(value)
    WHERE item.value->>'file_type' = 'employee'
  ) THEN
    RAISE EXCEPTION 'Duplicate report file path or employee entry' USING ERRCODE = '22023';
  END IF;

  PERFORM 1
  FROM public.weekly_owner_reports
  WHERE id = p_report_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Weekly owner report not found' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.weekly_owner_reports
  SET pdf_storage_path = p_owner_path,
      pdf_status = 'generated',
      generated_at = pg_catalog.now()
  WHERE id = p_report_id;

  DELETE FROM public.weekly_owner_report_files
  WHERE report_id = p_report_id;

  INSERT INTO public.weekly_owner_report_files (
    report_id, employee_uid, file_type, storage_path, pdf_status, generated_at
  )
  SELECT
    p_report_id,
    NULLIF(item.value->>'employee_uid', ''),
    item.value->>'file_type',
    item.value->>'storage_path',
    'generated',
    pg_catalog.now()
  FROM jsonb_array_elements(p_files) AS item(value);
END;
$$;

REVOKE ALL ON FUNCTION public.replace_weekly_owner_report_files(uuid, jsonb, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.replace_weekly_owner_report_files(uuid, jsonb, text)
  TO service_role;
