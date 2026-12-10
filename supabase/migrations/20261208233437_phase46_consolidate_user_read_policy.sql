drop policy if exists users_select_self_or_management on public.app_users;
drop policy if exists users_select_self_or_authorized on public.app_users;
create policy users_select_self_or_authorized on public.app_users for select to authenticated using (
 firebase_uid=public.current_firebase_uid()
 or public.has_codex_permission('team.view')
 or public.has_codex_permission('users.manage')
 or public.current_codex_role_key() in ('owner','admin')
);