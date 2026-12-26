-- CODEX attendance shift foundation.
-- Uses the existing app_users.firebase_uid identity mapping and current attendance permissions.
-- First release: Africa/Cairo only, no overnight shifts, one attendance row per employee/work date.
-- No Leave Management objects are introduced.

CREATE TABLE public.attendance_shifts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL CHECK (length(btrim(name)) BETWEEN 2 AND 100),
  description text,
  start_time time without time zone NOT NULL,
  end_time time without time zone NOT NULL,
  working_days smallint[] NOT NULL DEFAULT ARRAY[1,2,3,4,5]::smallint[],
  grace_minutes smallint NOT NULL DEFAULT 0 CHECK (grace_minutes BETWEEN 0 AND 240),
  timezone text NOT NULL DEFAULT 'Africa/Cairo' CHECK (timezone = 'Africa/Cairo'),
  is_active boolean NOT NULL DEFAULT true,
  created_by_uid text NOT NULL REFERENCES public.app_users(firebase_uid),
  updated_by_uid text REFERENCES public.app_users(firebase_uid),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT attendance_shifts_day_count CHECK (cardinality(working_days) BETWEEN 1 AND 7),
  CONSTRAINT attendance_shifts_valid_days CHECK (working_days <@ ARRAY[1,2,3,4,5,6,7]::smallint[]),
  CONSTRAINT attendance_shifts_no_overnight CHECK (end_time > start_time)
);

CREATE UNIQUE INDEX attendance_shifts_active_name_uidx
  ON public.attendance_shifts (lower(name))
  WHERE is_active;

CREATE TABLE public.attendance_shift_assignments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  employee_uid text NOT NULL REFERENCES public.app_users(firebase_uid),
  shift_id uuid NOT NULL REFERENCES public.attendance_shifts(id) ON DELETE RESTRICT,
  effective_from date NOT NULL,
  effective_to date,
  created_by_uid text NOT NULL REFERENCES public.app_users(firebase_uid),
  updated_by_uid text REFERENCES public.app_users(firebase_uid),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT attendance_shift_assignment_dates CHECK (
    effective_to IS NULL OR effective_to >= effective_from
  )
);

CREATE INDEX attendance_shift_assignments_employee_dates_idx
  ON public.attendance_shift_assignments (employee_uid, effective_from, effective_to);

CREATE INDEX attendance_shift_assignments_shift_idx
  ON public.attendance_shift_assignments (shift_id);

CREATE TABLE public.attendance_schedule_days (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  employee_uid text NOT NULL REFERENCES public.app_users(firebase_uid),
  assignment_id uuid NOT NULL REFERENCES public.attendance_shift_assignments(id) ON DELETE RESTRICT,
  shift_id uuid NOT NULL REFERENCES public.attendance_shifts(id) ON DELETE RESTRICT,
  work_date date NOT NULL,
  scheduled_start_at timestamptz NOT NULL,
  scheduled_end_at timestamptz NOT NULL,
  grace_minutes smallint NOT NULL CHECK (grace_minutes BETWEEN 0 AND 240),
  status text NOT NULL DEFAULT 'scheduled'
    CHECK (status IN ('scheduled','present','late','absence_pending','absent_finalized','non_working_day','excused')),
  notes text,
  finalized_at timestamptz,
  finalized_by_uid text REFERENCES public.app_users(firebase_uid),
  created_by_uid text NOT NULL REFERENCES public.app_users(firebase_uid),
  updated_by_uid text REFERENCES public.app_users(firebase_uid),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT attendance_schedule_day_unique UNIQUE (employee_uid, work_date),
  CONSTRAINT attendance_schedule_day_interval CHECK (scheduled_end_at > scheduled_start_at)
);

CREATE INDEX attendance_schedule_days_date_idx
  ON public.attendance_schedule_days (work_date DESC);

CREATE INDEX attendance_schedule_days_employee_date_idx
  ON public.attendance_schedule_days (employee_uid, work_date DESC);

-- Serialize assignment writes per employee, then reject intersecting inclusive date ranges.
CREATE OR REPLACE FUNCTION private.guard_attendance_shift_assignment_overlap()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
  range_end date;
BEGIN
  IF NEW.employee_uid IS NULL OR NEW.effective_from IS NULL THEN
    RAISE EXCEPTION 'Employee and assignment start date are required'
      USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(NEW.employee_uid, 0)
  );

  range_end := CASE
    WHEN NEW.effective_to IS NULL THEN 'infinity'::date
    ELSE NEW.effective_to + 1
  END;

  IF EXISTS (
    SELECT 1
      FROM public.attendance_shift_assignments existing
     WHERE existing.employee_uid = NEW.employee_uid
       AND existing.id IS DISTINCT FROM NEW.id
       AND daterange(
             existing.effective_from,
             CASE
               WHEN existing.effective_to IS NULL THEN 'infinity'::date
               ELSE existing.effective_to + 1
             END,
             '[)'
           )
           && daterange(NEW.effective_from, range_end, '[)')
  ) THEN
    RAISE EXCEPTION 'Employee already has a shift assignment during this period'
      USING ERRCODE = '23P01';
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.guard_attendance_shift_assignment_overlap()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER attendance_shift_assignment_no_overlap
BEFORE INSERT OR UPDATE OF employee_uid, effective_from, effective_to
ON public.attendance_shift_assignments
FOR EACH ROW
EXECUTE FUNCTION private.guard_attendance_shift_assignment_overlap();

-- Schedule snapshots are generated only by an authorized attendance manager.
-- Shift times/grace are copied into the daily row so later shift edits do not rewrite history.
CREATE OR REPLACE FUNCTION private.prepare_attendance_schedule_day()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
  assignment_row public.attendance_shift_assignments%ROWTYPE;
  shift_row public.attendance_shifts%ROWTYPE;
  local_weekday integer;
  actor_uid text;
BEGIN
  IF NOT private.is_active_codex_account()
     OR NOT private.has_codex_permission('attendance.manage') THEN
    RAISE EXCEPTION 'Attendance management permission is required to create or update schedule days'
      USING ERRCODE = '42501';
  END IF;

  actor_uid := private.current_firebase_uid();
  IF actor_uid IS NULL THEN
    RAISE EXCEPTION 'An active CODEX user is required'
      USING ERRCODE = '42501';
  END IF;

  IF TG_OP = 'INSERT' THEN
    SELECT *
      INTO assignment_row
      FROM public.attendance_shift_assignments
     WHERE id = NEW.assignment_id
       AND employee_uid = NEW.employee_uid
       AND NEW.work_date >= effective_from
       AND (effective_to IS NULL OR NEW.work_date <= effective_to);

    IF NOT FOUND THEN
      RAISE EXCEPTION 'No matching employee shift assignment exists for this work date'
        USING ERRCODE = '23503';
    END IF;

    SELECT *
      INTO shift_row
      FROM public.attendance_shifts
     WHERE id = assignment_row.shift_id
       AND is_active;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'The assigned shift is not active'
        USING ERRCODE = '23503';
    END IF;

    local_weekday := extract(isodow FROM NEW.work_date)::integer;
    NEW.shift_id := shift_row.id;

    IF NOT (local_weekday::smallint = ANY(shift_row.working_days)) THEN
      RAISE EXCEPTION 'The selected work date is not a scheduled working day'
        USING ERRCODE = '22023';
    END IF;

    NEW.scheduled_start_at :=
      ((NEW.work_date + shift_row.start_time) AT TIME ZONE shift_row.timezone);
    NEW.scheduled_end_at :=
      ((NEW.work_date + shift_row.end_time) AT TIME ZONE shift_row.timezone);
    NEW.grace_minutes := shift_row.grace_minutes;
    NEW.status := 'scheduled';
    NEW.finalized_at := NULL;
    NEW.finalized_by_uid := NULL;
    NEW.created_by_uid := actor_uid;
    NEW.updated_by_uid := actor_uid;
    NEW.created_at := pg_catalog.now();
    NEW.updated_at := pg_catalog.now();
    RETURN NEW;
  END IF;

  IF NEW.employee_uid IS DISTINCT FROM OLD.employee_uid
     OR NEW.assignment_id IS DISTINCT FROM OLD.assignment_id
     OR NEW.shift_id IS DISTINCT FROM OLD.shift_id
     OR NEW.work_date IS DISTINCT FROM OLD.work_date
     OR NEW.scheduled_start_at IS DISTINCT FROM OLD.scheduled_start_at
     OR NEW.scheduled_end_at IS DISTINCT FROM OLD.scheduled_end_at
     OR NEW.grace_minutes IS DISTINCT FROM OLD.grace_minutes THEN
    RAISE EXCEPTION 'Schedule snapshot fields are immutable; create a new audited correction workflow'
      USING ERRCODE = '42501';
  END IF;

  IF NEW.status = 'absent_finalized' AND OLD.status IS DISTINCT FROM 'absent_finalized' THEN
    NEW.finalized_at := pg_catalog.now();
    NEW.finalized_by_uid := actor_uid;
  ELSIF NEW.status IS DISTINCT FROM 'absent_finalized' THEN
    NEW.finalized_at := NULL;
    NEW.finalized_by_uid := NULL;
  END IF;

  NEW.updated_by_uid := actor_uid;
  NEW.updated_at := pg_catalog.now();
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.prepare_attendance_schedule_day()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER attendance_schedule_day_prepare
BEFORE INSERT OR UPDATE
ON public.attendance_schedule_days
FOR EACH ROW
EXECUTE FUNCTION private.prepare_attendance_schedule_day();

ALTER TABLE public.attendance_shifts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_shift_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_schedule_days ENABLE ROW LEVEL SECURITY;

CREATE POLICY attendance_shifts_read_assigned
ON public.attendance_shifts
FOR SELECT TO authenticated
USING (
  private.is_active_codex_account()
  AND (
    private.has_codex_permission('attendance.manage')
    OR private.has_codex_permission('attendance.view_all')
    OR EXISTS (
      SELECT 1
        FROM public.attendance_shift_assignments assignment
       WHERE assignment.shift_id = attendance_shifts.id
         AND assignment.employee_uid = private.current_firebase_uid()
    )
  )
);

CREATE POLICY attendance_shifts_manage
ON public.attendance_shifts
FOR ALL TO authenticated
USING (
  private.is_active_codex_account()
  AND private.has_codex_permission('attendance.manage')
)
WITH CHECK (
  private.is_active_codex_account()
  AND private.has_codex_permission('attendance.manage')
);

CREATE POLICY attendance_shift_assignments_read_scope
ON public.attendance_shift_assignments
FOR SELECT TO authenticated
USING (
  private.is_active_codex_account()
  AND (
    private.has_codex_permission('attendance.manage')
    OR private.has_codex_permission('attendance.view_all')
    OR employee_uid = private.current_firebase_uid()
  )
);

CREATE POLICY attendance_shift_assignments_manage
ON public.attendance_shift_assignments
FOR ALL TO authenticated
USING (
  private.is_active_codex_account()
  AND private.has_codex_permission('attendance.manage')
)
WITH CHECK (
  private.is_active_codex_account()
  AND private.has_codex_permission('attendance.manage')
);

CREATE POLICY attendance_schedule_days_read_scope
ON public.attendance_schedule_days
FOR SELECT TO authenticated
USING (
  private.is_active_codex_account()
  AND (
    private.has_codex_permission('attendance.manage')
    OR private.has_codex_permission('attendance.view_all')
    OR employee_uid = private.current_firebase_uid()
  )
);

CREATE POLICY attendance_schedule_days_manage
ON public.attendance_schedule_days
FOR ALL TO authenticated
USING (
  private.is_active_codex_account()
  AND private.has_codex_permission('attendance.manage')
)
WITH CHECK (
  private.is_active_codex_account()
  AND private.has_codex_permission('attendance.manage')
);

REVOKE ALL ON TABLE public.attendance_shifts,
  public.attendance_shift_assignments,
  public.attendance_schedule_days
FROM PUBLIC, anon, authenticated, service_role;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.attendance_shifts,
  public.attendance_shift_assignments,
  public.attendance_schedule_days
TO authenticated;

GRANT ALL ON TABLE public.attendance_shifts,
  public.attendance_shift_assignments,
  public.attendance_schedule_days
TO service_role;
