-- CODEX Phase 43 — Supabase-only username/password identity.
-- Apply AFTER 202611240001_owner_admin_member_rbac.sql.
-- firebase_uid is retained as a legacy column name to avoid a destructive rewrite
-- of existing foreign keys; it now stores Supabase Auth user UUIDs (auth.uid()).

begin;

alter table public.app_users add column if not exists username text;
create unique index if not exists app_users_username_lower_uq
  on public.app_users (lower(username)) where username is not null;

-- Supabase Auth is now the only identity provider. Disabled/unprovisioned users
-- resolve to NULL and cannot pass existing RLS checks.
create or replace function public.current_firebase_uid() returns text
language sql stable security definer set search_path = public, auth as $$
  select case
    when auth.uid() is not null and exists (
      select 1 from public.app_users u
      where u.firebase_uid = auth.uid()::text and u.is_active = true
    ) then auth.uid()::text
    else null
  end
$$;

-- Keep the owner-only user listing policy explicit under the new three-role model.
drop policy if exists users_select_self_or_management on public.app_users;
create policy users_select_self_or_management on public.app_users
  for select to authenticated
  using (firebase_uid = public.current_firebase_uid()
    or public.current_codex_role_key() in ('owner','admin'));

-- No authenticated client may directly create, delete, or promote users.
revoke insert, update, delete on public.app_users from anon, authenticated;
grant select on public.app_users to authenticated;

-- Users must be able to load their own permission overrides at sign-in.
-- The application resolves the effective navigation policy for every role;
-- restricting this table to Owner-only reads breaks Admin/Member startup.
drop policy if exists overrides_owner_read on public.user_permission_overrides;
drop policy if exists overrides_select_self_or_owner on public.user_permission_overrides;
create policy overrides_select_self_or_owner on public.user_permission_overrides
  for select to authenticated
  using (
    firebase_uid = public.current_firebase_uid()
    or public.current_codex_role_key() = 'owner'
  );

commit;

-- CODEX supports multiple active Owners. Do not create a single-owner unique index.
begin;

-- Owners are provisioned through trusted setup. The normal user-management interface
-- creates Admin/Member accounts and cannot promote an account to Owner.
create or replace function public.set_codex_user_role(
  p_target_uid text,
  p_role_key text
) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_old_role text;
begin
  if public.current_codex_role_key() <> 'owner' then
    raise exception 'Only Owner can change user roles' using errcode = '42501';
  end if;
  if p_target_uid is null or p_target_uid = public.current_firebase_uid() then
    raise exception 'Owner cannot change their own role';
  end if;
  if p_role_key not in ('admin','member') then
    raise exception 'Owner accounts are provisioned through trusted setup and cannot be assigned here';
  end if;
  select role into v_old_role from public.app_users where firebase_uid = p_target_uid;
  if not found then raise exception 'Target user does not exist'; end if;
  update public.app_users set role = p_role_key, updated_at = now() where firebase_uid = p_target_uid;
  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (public.current_firebase_uid(), 'user.role.changed', 'app_user', p_target_uid,
    jsonb_build_object('role',v_old_role), jsonb_build_object('role',p_role_key));
end
$$;
revoke all on function public.set_codex_user_role(text,text) from public, anon;
grant execute on function public.set_codex_user_role(text,text) to authenticated;

commit;
