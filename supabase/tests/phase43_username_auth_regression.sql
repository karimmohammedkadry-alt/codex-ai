-- Run in Supabase SQL Editor after applying migration 202611240002.
-- This is a schema-level regression check; Auth/Edge Function behavior needs HTTP tests.
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='app_users' and column_name='username'
  ) then raise exception 'app_users.username missing'; end if;

  if not exists (
    select 1 from pg_indexes
    where schemaname='public' and indexname='app_users_username_lower_uq'
  ) then raise exception 'Username unique index missing'; end if;

  if exists (
    select 1 from pg_indexes
    where schemaname='public' and indexname='app_users_single_owner_uq'
  ) then raise exception 'Single Owner index must not exist; CODEX supports multiple Owners'; end if;

  if has_table_privilege('authenticated','public.app_users','INSERT') then
    raise exception 'Authenticated users must not insert app_users directly';
  end if;
  if has_table_privilege('authenticated','public.app_users','UPDATE') then
    raise exception 'Authenticated users must not update app_users directly';
  end if;
  if has_table_privilege('anon','public.app_users','SELECT') then
    raise exception 'Anonymous users must not read app_users';
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname='public'
      and tablename='user_permission_overrides'
      and policyname='overrides_select_self_or_owner'
      and cmd='SELECT'
  ) then raise exception 'Self/Owner permission-override read policy missing'; end if;
end $$;

-- Verify that two active Owners can coexist; rollback leaves no test accounts behind.
begin;
insert into public.app_users(firebase_uid, username, full_name, email, role, is_active)
values
 ('43000000-0000-4000-8000-000000000001','43000000-0000-4000-8000-000000000001','Phase 43 Owner A','phase43-owner-a@example.invalid','owner',true),
 ('43000000-0000-4000-8000-000000000002','43000000-0000-4000-8000-000000000002','Phase 43 Owner B','phase43-owner-b@example.invalid','owner',true);
rollback;
