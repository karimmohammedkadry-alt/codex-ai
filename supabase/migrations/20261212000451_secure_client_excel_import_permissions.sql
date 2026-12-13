-- The importer currently processes the workbook locally and does not retain a storage object.
alter table public.client_import_batches alter column storage_path drop not null;

-- Replace legacy role-name policies with explicit permission-scoped policies.
-- PostgreSQL permissive policies are OR-combined, so leaving the legacy UPDATE
-- policy in place would allow admins/managers to update other users' batches.
drop policy if exists import_batches_insert_management on public.client_import_batches;
drop policy if exists import_batches_update_management on public.client_import_batches;
drop policy if exists import_batches_read_permission on public.client_import_batches;

-- Allow users who have the explicit clients.import permission to import clients
-- and maintain their own import batch history. RLS remains the enforcement layer.
create policy clients_import_insert_permission
on public.clients
for insert
to authenticated
with check (
  public.has_codex_permission('clients.import')
  and created_by_user_id = public.current_firebase_uid()
);

create policy client_import_batches_read_scoped_permission
on public.client_import_batches
for select
to authenticated
using (
  public.has_codex_permission('clients.import')
  and (
    uploaded_by = public.current_firebase_uid()
    or public.has_codex_permission('clients.view_all')
  )
);

create policy client_import_batches_insert_permission
on public.client_import_batches
for insert
to authenticated
with check (
  public.has_codex_permission('clients.import')
  and uploaded_by = public.current_firebase_uid()
);

create policy client_import_batches_update_own_permission
on public.client_import_batches
for update
to authenticated
using (
  public.has_codex_permission('clients.import')
  and uploaded_by = public.current_firebase_uid()
)
with check (
  public.has_codex_permission('clients.import')
  and uploaded_by = public.current_firebase_uid()
);
