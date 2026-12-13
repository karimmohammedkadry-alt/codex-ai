-- The client assignment picker uses this directory but does not require chat access.
-- Keep the existing chat.view policy intact; permissive SELECT policies are OR-combined.
create policy client_assigners_read_contact_directory
on public.chat_contacts
for select
to authenticated
using (
  public.is_active_codex_user()
  and public.has_codex_permission('clients.assign')
);
