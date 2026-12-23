-- Review-only attendance approvers must be able to read the queue they are allowed to review.
-- Keep ordinary attendance visibility scoped to the employee, view_all, or attendance.manage.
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
