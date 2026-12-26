-- Add indexes for actor foreign keys used by attendance approval history.
begin;

create index if not exists attendance_period_approvals_submitted_by_uid_idx
  on public.attendance_period_approvals (submitted_by_uid);

create index if not exists attendance_period_approvals_reviewed_by_uid_idx
  on public.attendance_period_approvals (reviewed_by_uid);

commit;
