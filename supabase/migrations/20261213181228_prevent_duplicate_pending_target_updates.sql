-- The client hides the submit action while an update is pending. Enforce the
-- same invariant in Postgres so concurrent requests or direct API calls cannot
-- create multiple pending reviews for the same employee and target.
CREATE UNIQUE INDEX IF NOT EXISTS employee_target_updates_one_pending_per_target
ON public.employee_target_updates (target_id, employee_uid)
WHERE status = 'pending';
