begin;

create table if not exists public.weekly_owner_report_file_versions (
  id uuid primary key default gen_random_uuid(),
  source_file_id uuid not null unique,
  report_id uuid not null references public.weekly_owner_reports(id) on delete restrict,
  employee_uid text,
  file_type text not null check (file_type in ('aggregate','employee')),
  storage_path text not null unique,
  pdf_status text not null check (pdf_status in ('pending','generated','failed')),
  generated_at timestamptz not null,
  archived_at timestamptz not null default pg_catalog.now()
);

create index if not exists weekly_owner_report_file_versions_report_archived_idx
  on public.weekly_owner_report_file_versions(report_id, archived_at desc);

alter table public.weekly_owner_report_file_versions enable row level security;

revoke all on table public.weekly_owner_report_file_versions
  from public, anon, authenticated;
grant select on table public.weekly_owner_report_file_versions to authenticated;
grant all on table public.weekly_owner_report_file_versions to service_role;

drop policy if exists weekly_owner_report_file_versions_owner_select
  on public.weekly_owner_report_file_versions;
create policy weekly_owner_report_file_versions_owner_select
  on public.weekly_owner_report_file_versions
  for select to authenticated
  using (
    exists (
      select 1
      from public.app_users u
      where u.firebase_uid = private.current_firebase_uid()
        and u.role = 'owner'
        and u.is_active = true
    )
  );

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

  -- Preserve every previous PDF reference before replacing the current pointer set.
  -- The storage objects remain in place; archived metadata keeps every version downloadable.
  INSERT INTO public.weekly_owner_report_file_versions (
    source_file_id, report_id, employee_uid, file_type,
    storage_path, pdf_status, generated_at
  )
  SELECT
    id, report_id, employee_uid, file_type,
    storage_path, pdf_status, generated_at
  FROM public.weekly_owner_report_files
  WHERE report_id = p_report_id
  ON CONFLICT (source_file_id) DO NOTHING;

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


commit;
