-- Separate permission to initiate outbound API checks from general integration management.
-- Endpoint and secret writes remain server-managed; no production rows are changed.
begin;

insert into public.permissions(permission_key, description)
values ('integrations.test', 'Run an outbound API integration health or webhook check')
on conflict (permission_key) do update
set description = excluded.description;

insert into public.role_permissions(role_key, permission_key, is_allowed)
values
  ('owner', 'integrations.test', true),
  ('admin', 'integrations.test', false),
  ('member', 'integrations.test', false)
on conflict (role_key, permission_key) do update
set is_allowed = excluded.is_allowed;

-- Deleting an integration also cascades its check history; keep this destructive
-- operation Owner-only even if a non-owner is granted integrations.manage.
drop policy if exists api_integrations_delete on public.api_integrations;
create policy api_integrations_delete
  on public.api_integrations
  for delete to authenticated
  using (
    private.is_active_codex_account()
    and private.current_codex_role_key() = 'owner'
    and private.has_codex_permission('integrations.manage'::text)
  );

commit;
