-- Consolidate chat and client-assignment directory access into one SELECT policy.
-- This preserves both permission paths while avoiding duplicate permissive policies.
alter policy chat_contacts_select
on public.chat_contacts
to authenticated
using (
  public.is_active_codex_user()
  and (
    public.has_codex_permission('chat.view')
    or public.has_codex_permission('clients.assign')
  )
);

drop policy if exists client_assigners_read_contact_directory
on public.chat_contacts;
