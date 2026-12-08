drop policy if exists users_owner_manage on public.app_users;
create policy users_owner_insert on public.app_users for insert to authenticated with check(public.current_codex_role_key()='owner');
create policy users_owner_update on public.app_users for update to authenticated using(public.current_codex_role_key()='owner') with check(public.current_codex_role_key()='owner');
create policy users_owner_delete on public.app_users for delete to authenticated using(public.current_codex_role_key()='owner');