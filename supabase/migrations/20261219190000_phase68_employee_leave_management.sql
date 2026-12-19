-- CODEX Phase 68: employee leave requests, balances, approvals and audit history.
-- Production is intentionally not changed by this branch migration.
-- Leave duration is calculated from the employee's assigned Africa/Cairo shift days.

CREATE TABLE public.employee_leave_types (
  code text PRIMARY KEY CHECK (code ~ '^[a-z][a-z0-9_]{1,39}$'),
  name text NOT NULL CHECK (length(btrim(name)) BETWEEN 2 AND 80),
  is_paid boolean NOT NULL DEFAULT true,
  requires_balance boolean NOT NULL DEFAULT true,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now()
);

INSERT INTO public.employee_leave_types (code, name, is_paid, requires_balance)
VALUES
  ('annual', 'Annual leave', true, true),
  ('sick', 'Sick leave', true, true),
  ('unpaid', 'Unpaid leave', false, false)
ON CONFLICT (code) DO NOTHING;

CREATE TABLE public.employee_leave_balances (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  employee_uid text NOT NULL REFERENCES public.app_users(firebase_uid) ON DELETE RESTRICT,
  leave_type_code text NOT NULL REFERENCES public.employee_leave_types(code) ON DELETE RESTRICT,
  period_start date NOT NULL,
  period_end date NOT NULL,
  entitled_days numeric(7,2) NOT NULL DEFAULT 0 CHECK (entitled_days >= 0),
  used_days numeric(7,2) NOT NULL DEFAULT 0 CHECK (used_days >= 0),
  notes text,
  created_by_uid text NOT NULL REFERENCES public.app_users(firebase_uid),
  updated_by_uid text REFERENCES public.app_users(firebase_uid),
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT employee_leave_balance_period CHECK (period_end >= period_start),
  CONSTRAINT employee_leave_balance_unique UNIQUE (employee_uid, leave_type_code, period_start)
);

CREATE INDEX employee_leave_balances_employee_period_idx
  ON public.employee_leave_balances (employee_uid, period_end DESC);

CREATE TABLE public.employee_leave_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  employee_uid text NOT NULL REFERENCES public.app_users(firebase_uid) ON DELETE RESTRICT,
  leave_type_code text NOT NULL REFERENCES public.employee_leave_types(code) ON DELETE RESTRICT,
  start_date date NOT NULL,
  end_date date NOT NULL,
  requested_days numeric(7,2) NOT NULL DEFAULT 0 CHECK (requested_days > 0),
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 3 AND 1000),
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','approved','rejected','cancelled')),
  reviewed_by_uid text REFERENCES public.app_users(firebase_uid),
  reviewed_at timestamptz,
  review_note text,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT employee_leave_request_dates CHECK (end_date >= start_date),
  CONSTRAINT employee_leave_request_review_state CHECK (
    (status = 'pending' AND reviewed_by_uid IS NULL AND reviewed_at IS NULL)
    OR (status IN ('approved','rejected') AND reviewed_by_uid IS NOT NULL AND reviewed_at IS NOT NULL)
    OR status = 'cancelled'
  )
);

CREATE INDEX employee_leave_requests_employee_dates_idx
  ON public.employee_leave_requests (employee_uid, start_date DESC, end_date);

CREATE INDEX employee_leave_requests_status_created_idx
  ON public.employee_leave_requests (status, created_at DESC);

INSERT INTO public.permissions (permission_key, description)
VALUES
  ('leave.view', 'View own leave requests and balances'),
  ('leave.request', 'Submit and cancel own pending leave requests'),
  ('leave.view_all', 'View employee leave requests and balances'),
  ('leave.manage', 'Manage leave types, balances and approve leave requests')
ON CONFLICT (permission_key) DO NOTHING;

INSERT INTO public.role_permissions (role_key, permission_key, is_allowed)
VALUES
  ('member', 'leave.view', true),
  ('member', 'leave.request', true),
  ('member', 'leave.view_all', false),
  ('member', 'leave.manage', false),
  ('admin', 'leave.view', true),
  ('admin', 'leave.request', true),
  ('admin', 'leave.view_all', true),
  ('admin', 'leave.manage', true)
ON CONFLICT (role_key, permission_key)
DO UPDATE SET is_allowed = EXCLUDED.is_allowed;

CREATE OR REPLACE FUNCTION private.prepare_employee_leave_request()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
  actor_uid text;
  shift_days smallint[];
  assigned_from date;
  assigned_to date;
  overlap_exists boolean;
BEGIN
  actor_uid := private.current_firebase_uid();

  IF TG_OP = 'UPDATE'
     AND current_user = 'postgres'
     AND pg_catalog.current_setting('codex.internal_leave_review', true) = 'on' THEN
    IF NEW.employee_uid IS DISTINCT FROM OLD.employee_uid
       OR NEW.leave_type_code IS DISTINCT FROM OLD.leave_type_code
       OR NEW.start_date IS DISTINCT FROM OLD.start_date
       OR NEW.end_date IS DISTINCT FROM OLD.end_date
       OR NEW.requested_days IS DISTINCT FROM OLD.requested_days
       OR NEW.reason IS DISTINCT FROM OLD.reason
       OR NEW.created_at IS DISTINCT FROM OLD.created_at
       OR OLD.status <> 'pending' THEN
      RAISE EXCEPTION 'Leave request details are immutable after submission'
        USING ERRCODE = '42501';
    END IF;
    NEW.updated_at := pg_catalog.now();
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NOT private.is_active_codex_account()
       OR NOT private.has_codex_permission('leave.request')
       OR actor_uid IS NULL
       OR NEW.employee_uid IS DISTINCT FROM actor_uid THEN
      RAISE EXCEPTION 'You may only submit a leave request for your own active account'
        USING ERRCODE = '42501';
    END IF;

    IF NEW.end_date - NEW.start_date > 180 THEN
      RAISE EXCEPTION 'A single leave request cannot exceed 180 calendar days'
        USING ERRCODE = '22023';
    END IF;

    IF NEW.start_date < (pg_catalog.now() AT TIME ZONE 'Africa/Cairo')::date THEN
      RAISE EXCEPTION 'Leave requests cannot start in the past'
        USING ERRCODE = '22023';
    END IF;

    SELECT assignment.effective_from, assignment.effective_to, shift.working_days
      INTO assigned_from, assigned_to, shift_days
      FROM public.attendance_shift_assignments assignment
      JOIN public.attendance_shifts shift ON shift.id = assignment.shift_id
     WHERE assignment.employee_uid = NEW.employee_uid
       AND assignment.effective_from <= NEW.start_date
       AND (assignment.effective_to IS NULL OR assignment.effective_to >= NEW.end_date)
       AND shift.is_active
     ORDER BY assignment.effective_from DESC
     LIMIT 1;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'An active shift assignment covering the full leave period is required'
        USING ERRCODE = '22023';
    END IF;

    SELECT pg_catalog.count(*)::numeric
      INTO NEW.requested_days
      FROM pg_catalog.generate_series(NEW.start_date, NEW.end_date, interval '1 day') AS day_value
     WHERE extract(isodow FROM day_value)::smallint = ANY(shift_days);

    IF NEW.requested_days <= 0 THEN
      RAISE EXCEPTION 'The selected period contains no scheduled working days'
        USING ERRCODE = '22023';
    END IF;

    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(NEW.employee_uid, 6801)
    );

    SELECT EXISTS (
      SELECT 1
        FROM public.employee_leave_requests existing
       WHERE existing.employee_uid = NEW.employee_uid
         AND existing.status IN ('pending','approved')
         AND daterange(existing.start_date, existing.end_date + 1, '[)')
             && daterange(NEW.start_date, NEW.end_date + 1, '[)')
    ) INTO overlap_exists;

    IF overlap_exists THEN
      RAISE EXCEPTION 'A pending or approved leave request already overlaps this period'
        USING ERRCODE = '23P01';
    END IF;

    NEW.status := 'pending';
    NEW.reviewed_by_uid := NULL;
    NEW.reviewed_at := NULL;
    NEW.review_note := NULL;
    NEW.created_at := pg_catalog.now();
    NEW.updated_at := pg_catalog.now();
    RETURN NEW;
  END IF;

  RAISE EXCEPTION 'Leave requests are immutable outside approved review and cancellation RPCs'
    USING ERRCODE = '42501';
END;
$function$;

REVOKE ALL ON FUNCTION private.prepare_employee_leave_request()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER employee_leave_request_prepare
BEFORE INSERT OR UPDATE
ON public.employee_leave_requests
FOR EACH ROW
EXECUTE FUNCTION private.prepare_employee_leave_request();

CREATE OR REPLACE FUNCTION public.review_employee_leave_request(
  p_request_id uuid,
  p_decision text,
  p_review_note text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  request_row public.employee_leave_requests%ROWTYPE;
  leave_type_row public.employee_leave_types%ROWTYPE;
  balance_row public.employee_leave_balances%ROWTYPE;
  actor_uid text;
BEGIN
  IF NOT private.is_active_codex_account()
     OR NOT private.has_codex_permission('leave.manage') THEN
    RAISE EXCEPTION 'Leave management permission is required'
      USING ERRCODE = '42501';
  END IF;

  actor_uid := private.current_firebase_uid();
  IF actor_uid IS NULL OR p_decision NOT IN ('approved','rejected') THEN
    RAISE EXCEPTION 'A valid review decision is required'
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO request_row
    FROM public.employee_leave_requests
   WHERE id = p_request_id
   FOR UPDATE;

  IF NOT FOUND OR request_row.status <> 'pending' THEN
    RAISE EXCEPTION 'Only pending leave requests can be reviewed'
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO leave_type_row
    FROM public.employee_leave_types
   WHERE code = request_row.leave_type_code
     AND is_active;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'The selected leave type is no longer active'
      USING ERRCODE = '22023';
  END IF;

  IF p_decision = 'approved' AND leave_type_row.requires_balance THEN
    SELECT * INTO balance_row
      FROM public.employee_leave_balances
     WHERE employee_uid = request_row.employee_uid
       AND leave_type_code = request_row.leave_type_code
       AND period_start <= request_row.start_date
       AND period_end >= request_row.end_date
     ORDER BY period_start DESC
     LIMIT 1
     FOR UPDATE;

    IF NOT FOUND OR balance_row.entitled_days - balance_row.used_days < request_row.requested_days THEN
      RAISE EXCEPTION 'Insufficient leave balance for this request'
        USING ERRCODE = '23514';
    END IF;

    UPDATE public.employee_leave_balances
       SET used_days = used_days + request_row.requested_days,
           updated_by_uid = actor_uid,
           updated_at = pg_catalog.now()
     WHERE id = balance_row.id;
  END IF;

  PERFORM pg_catalog.set_config('codex.internal_leave_review', 'on', true);

  UPDATE public.employee_leave_requests
     SET status = p_decision,
         reviewed_by_uid = actor_uid,
         reviewed_at = pg_catalog.now(),
         review_note = NULLIF(pg_catalog.btrim(p_review_note), ''),
         updated_at = pg_catalog.now()
   WHERE id = request_row.id;

  PERFORM pg_catalog.set_config('codex.internal_leave_review', 'off', true);
END;
$function$;

CREATE OR REPLACE FUNCTION public.cancel_employee_leave_request(p_request_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  request_row public.employee_leave_requests%ROWTYPE;
  actor_uid text;
BEGIN
  IF NOT private.is_active_codex_account()
     OR NOT private.has_codex_permission('leave.request') THEN
    RAISE EXCEPTION 'Leave request permission is required'
      USING ERRCODE = '42501';
  END IF;

  actor_uid := private.current_firebase_uid();

  SELECT * INTO request_row
    FROM public.employee_leave_requests
   WHERE id = p_request_id
   FOR UPDATE;

  IF NOT FOUND
     OR request_row.employee_uid IS DISTINCT FROM actor_uid
     OR request_row.status <> 'pending' THEN
    RAISE EXCEPTION 'Only your own pending leave request can be cancelled'
      USING ERRCODE = '42501';
  END IF;

  PERFORM pg_catalog.set_config('codex.internal_leave_review', 'on', true);

  UPDATE public.employee_leave_requests
     SET status = 'cancelled',
         updated_at = pg_catalog.now()
   WHERE id = request_row.id;

  PERFORM pg_catalog.set_config('codex.internal_leave_review', 'off', true);
END;
$function$;

REVOKE ALL ON FUNCTION public.review_employee_leave_request(uuid, text, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.review_employee_leave_request(uuid, text, text)
  TO authenticated;

REVOKE ALL ON FUNCTION public.cancel_employee_leave_request(uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_employee_leave_request(uuid)
  TO authenticated;

ALTER TABLE public.employee_leave_types ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.employee_leave_balances ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.employee_leave_requests ENABLE ROW LEVEL SECURITY;

CREATE POLICY employee_leave_types_read
ON public.employee_leave_types FOR SELECT TO authenticated
USING (private.is_active_codex_account() AND is_active);

CREATE POLICY employee_leave_types_manage
ON public.employee_leave_types FOR ALL TO authenticated
USING (private.is_active_codex_account() AND private.has_codex_permission('leave.manage'))
WITH CHECK (private.is_active_codex_account() AND private.has_codex_permission('leave.manage'));

CREATE POLICY employee_leave_balances_read_scope
ON public.employee_leave_balances FOR SELECT TO authenticated
USING (
  private.is_active_codex_account()
  AND (
    employee_uid = private.current_firebase_uid()
    OR private.has_codex_permission('leave.view_all')
    OR private.has_codex_permission('leave.manage')
  )
);

CREATE POLICY employee_leave_balances_manage
ON public.employee_leave_balances FOR ALL TO authenticated
USING (private.is_active_codex_account() AND private.has_codex_permission('leave.manage'))
WITH CHECK (private.is_active_codex_account() AND private.has_codex_permission('leave.manage'));

CREATE POLICY employee_leave_requests_read_scope
ON public.employee_leave_requests FOR SELECT TO authenticated
USING (
  private.is_active_codex_account()
  AND (
    employee_uid = private.current_firebase_uid()
    OR private.has_codex_permission('leave.view_all')
    OR private.has_codex_permission('leave.manage')
  )
);

CREATE POLICY employee_leave_requests_insert_own
ON public.employee_leave_requests FOR INSERT TO authenticated
WITH CHECK (
  private.is_active_codex_account()
  AND private.has_codex_permission('leave.request')
  AND employee_uid = private.current_firebase_uid()
  AND status = 'pending'
);

CREATE POLICY employee_leave_requests_manager_update
ON public.employee_leave_requests FOR UPDATE TO authenticated
USING (private.is_active_codex_account() AND private.has_codex_permission('leave.manage'))
WITH CHECK (private.is_active_codex_account() AND private.has_codex_permission('leave.manage'));

REVOKE ALL ON TABLE public.employee_leave_types,
  public.employee_leave_balances,
  public.employee_leave_requests
FROM PUBLIC, anon, authenticated, service_role;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.employee_leave_types
  TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.employee_leave_balances
  TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.employee_leave_requests
  TO authenticated;
GRANT ALL ON TABLE public.employee_leave_types,
  public.employee_leave_balances,
  public.employee_leave_requests
TO service_role;

DROP TRIGGER IF EXISTS codex_audit_employee_leave_balances
  ON public.employee_leave_balances;
CREATE TRIGGER codex_audit_employee_leave_balances
AFTER INSERT OR UPDATE OR DELETE
ON public.employee_leave_balances
FOR EACH ROW
EXECUTE FUNCTION public.capture_codex_audit_log();

DROP TRIGGER IF EXISTS codex_audit_employee_leave_requests
  ON public.employee_leave_requests;
CREATE TRIGGER codex_audit_employee_leave_requests
AFTER INSERT OR UPDATE OR DELETE
ON public.employee_leave_requests
FOR EACH ROW
EXECUTE FUNCTION public.capture_codex_audit_log();
