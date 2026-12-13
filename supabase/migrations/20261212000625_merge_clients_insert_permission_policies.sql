-- Consolidate the two permissive INSERT policies into one policy.
-- The effective access remains clients.import OR clients.manage, while avoiding
-- duplicate permissive-policy evaluation for every client insert.
drop policy if exists clients_import_insert_permission on public.clients;
drop policy if exists clients_insert_authorized on public.clients;

create policy clients_insert_authorized
on public.clients
for insert
to authenticated
with check (
  (public.has_codex_permission('clients.import') or public.has_codex_permission('clients.manage'))
  and created_by_user_id = public.current_firebase_uid()
);
