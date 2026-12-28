-- Only an active Owner may create an integration and define its endpoint.
-- Subsequent authenticated updates are limited to connection-status metadata.
drop policy if exists api_integrations_insert on public.api_integrations;
create policy api_integrations_insert
  on public.api_integrations
  for insert to authenticated
  with check (
    private.is_active_codex_account()
    and private.current_codex_role_key() = 'owner'
    and private.has_codex_permission('integrations.manage'::text)
    and created_by_uid = private.current_firebase_uid()
  );
