-- Keep app_users mutation behind the audited, invariant-preserving RPCs.
-- User creation remains handled by the trusted codex-create-user Edge Function
-- using service_role. Authenticated clients need read access only.
-- Development branch only; do not apply to Production without explicit approval.

begin;

drop policy if exists users_owner_delete on public.app_users;
drop policy if exists users_owner_insert on public.app_users;
drop policy if exists users_owner_update on public.app_users;

revoke insert, update, delete, truncate, references, trigger
  on table public.app_users
  from anon, authenticated;

grant select on table public.app_users to authenticated;

commit;
