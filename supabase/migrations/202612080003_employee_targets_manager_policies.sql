-- Separate employee-target insert/update/delete policies so any authorized manager
-- can update progress, while new target creation remains attributed to its creator.
drop policy if exists employee_targets_manage on public.employee_targets;

create policy employee_targets_insert
on public.employee_targets
for insert
to authenticated
with check (
  is_active_codex_user()
  and has_codex_permission('targets.manage')
  and created_by_uid = current_firebase_uid()
);

create policy employee_targets_update
on public.employee_targets
for update
to authenticated
using (
  is_active_codex_user()
  and has_codex_permission('targets.manage')
)
with check (
  is_active_codex_user()
  and has_codex_permission('targets.manage')
);

create policy employee_targets_delete
on public.employee_targets
for delete
to authenticated
using (
  is_active_codex_user()
  and has_codex_permission('targets.manage')
);
