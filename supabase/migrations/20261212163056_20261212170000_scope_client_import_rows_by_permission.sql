-- Align import-row access with the explicit permission model and batch ownership.
DROP POLICY IF EXISTS import_rows_insert_management ON public.client_import_rows;
DROP POLICY IF EXISTS import_rows_update_management ON public.client_import_rows;
DROP POLICY IF EXISTS import_rows_read_permission ON public.client_import_rows;

CREATE POLICY import_rows_read_scoped_permission
ON public.client_import_rows FOR SELECT TO authenticated
USING (
  public.is_active_codex_user()
  AND public.has_codex_permission('clients.import')
  AND EXISTS (
    SELECT 1 FROM public.client_import_batches b
    WHERE b.id = client_import_rows.batch_id
      AND (b.uploaded_by = public.current_firebase_uid()
        OR public.has_codex_permission('clients.view_all'))
  )
);

CREATE POLICY import_rows_insert_scoped_permission
ON public.client_import_rows FOR INSERT TO authenticated
WITH CHECK (
  public.is_active_codex_user()
  AND public.has_codex_permission('clients.import')
  AND EXISTS (
    SELECT 1 FROM public.client_import_batches b
    WHERE b.id = client_import_rows.batch_id
      AND (b.uploaded_by = public.current_firebase_uid()
        OR public.has_codex_permission('clients.view_all'))
  )
);

CREATE POLICY import_rows_update_scoped_permission
ON public.client_import_rows FOR UPDATE TO authenticated
USING (
  public.is_active_codex_user()
  AND public.has_codex_permission('clients.import')
  AND EXISTS (
    SELECT 1 FROM public.client_import_batches b
    WHERE b.id = client_import_rows.batch_id
      AND (b.uploaded_by = public.current_firebase_uid()
        OR public.has_codex_permission('clients.view_all'))
  )
)
WITH CHECK (
  public.is_active_codex_user()
  AND public.has_codex_permission('clients.import')
  AND EXISTS (
    SELECT 1 FROM public.client_import_batches b
    WHERE b.id = client_import_rows.batch_id
      AND (b.uploaded_by = public.current_firebase_uid()
        OR public.has_codex_permission('clients.view_all'))
  )
);