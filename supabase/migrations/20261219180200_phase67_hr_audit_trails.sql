-- Phase 67: audit employee HR schedule configuration and review changes.
-- Reuses the existing CODEX audit writer; no new audit data model is introduced.

DROP TRIGGER IF EXISTS codex_audit_attendance_shifts
  ON public.attendance_shifts;
CREATE TRIGGER codex_audit_attendance_shifts
AFTER INSERT OR UPDATE OR DELETE
ON public.attendance_shifts
FOR EACH ROW
EXECUTE FUNCTION public.capture_codex_audit_log();

DROP TRIGGER IF EXISTS codex_audit_attendance_shift_assignments
  ON public.attendance_shift_assignments;
CREATE TRIGGER codex_audit_attendance_shift_assignments
AFTER INSERT OR UPDATE OR DELETE
ON public.attendance_shift_assignments
FOR EACH ROW
EXECUTE FUNCTION public.capture_codex_audit_log();

DROP TRIGGER IF EXISTS codex_audit_attendance_schedule_days
  ON public.attendance_schedule_days;
CREATE TRIGGER codex_audit_attendance_schedule_days
AFTER UPDATE OR DELETE
ON public.attendance_schedule_days
FOR EACH ROW
EXECUTE FUNCTION public.capture_codex_audit_log();
