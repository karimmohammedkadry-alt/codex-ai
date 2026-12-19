-- Keep updated_at consistent for manager-edited shift definitions and assignment rows.
CREATE OR REPLACE FUNCTION private.touch_attendance_hr_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  NEW.updated_at := pg_catalog.now();
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.touch_attendance_hr_updated_at()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS attendance_shifts_touch_updated_at
  ON public.attendance_shifts;
CREATE TRIGGER attendance_shifts_touch_updated_at
BEFORE UPDATE
ON public.attendance_shifts
FOR EACH ROW
EXECUTE FUNCTION private.touch_attendance_hr_updated_at();

DROP TRIGGER IF EXISTS attendance_shift_assignments_touch_updated_at
  ON public.attendance_shift_assignments;
CREATE TRIGGER attendance_shift_assignments_touch_updated_at
BEFORE UPDATE
ON public.attendance_shift_assignments
FOR EACH ROW
EXECUTE FUNCTION private.touch_attendance_hr_updated_at();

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
