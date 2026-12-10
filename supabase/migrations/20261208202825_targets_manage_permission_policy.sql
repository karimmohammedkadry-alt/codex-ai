drop policy if exists employee_targets_manage on public.employee_targets;
create policy employee_targets_manage on public.employee_targets for all to authenticated
using (public.is_active_codex_user() and public.has_codex_permission('targets.manage'))
with check (public.is_active_codex_user() and public.has_codex_permission('targets.manage') and created_by_uid=public.current_firebase_uid());
