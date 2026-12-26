-- Ensure the review permission exists even when this follow-up is applied independently.
insert into public.permissions(permission_key, description)
values ('attendance.review', 'Review and approve monthly employee attendance closeouts')
on conflict (permission_key) do update
set description = excluded.description;

-- Review-only attendance approvers must be able to read the queue they are allowed to review.
drop policy if exists attendance_period_approvals_read on public.attendance_period_approvals;

create policy attendance_period_approvals_read
on public.attendance_period_approvals
for select
to authenticated
using (
  employee_uid = private.current_firebase_uid()
  or private.has_codex_permission('attendance.view_all')
  or private.has_codex_permission('attendance.manage')
  or private.has_codex_permission('attendance.review')
);
