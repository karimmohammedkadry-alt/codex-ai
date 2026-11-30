# Phase 60.5 — HR Schema & RLS Design

## Status
Design baseline for the implemented branch migration `202611280009_phase60_hr_schema_and_rpcs.sql`. The migration and regression suite exist on `phase60/hr-backend` but have not been applied or executed against any database. No production database, Auth, RLS, Storage, secrets, or data have been changed.

## Non-negotiable boundaries
- Reuse `public.app_users.firebase_uid` as the only employee identity.
- Do not create a second login identity table.
- Single-company schema; no `company_id` or tenant selector.
- Owner/Admin/Member are the only application roles.
- RLS is authoritative for row visibility. UI filtering is never a security boundary.
- Admin row scope is only explicitly assigned employees. Permission overrides may restrict actions but cannot widen this scope.
- Member scope is self-only.
- Owner scope is company-wide.
- No HR payroll, salary, payslip, salary deduction, overtime compensation, subscription, or payment collection objects.
- Never apply this design to Production without explicit user approval.

## Implemented tables

### 1. `hr_admin_employee_assignments`
Purpose: explicit, auditable visibility relationship between an Admin and an employee.

Fields:
- `id uuid primary key`
- `admin_uid text references app_users(firebase_uid)`
- `employee_uid text references app_users(firebase_uid)`
- `assigned_by_uid text references app_users(firebase_uid)`
- `assigned_at timestamptz`
- `unassigned_by_uid text null`
- `unassigned_at timestamptz null`
- `unassignment_reason text null`

Constraints and rules:
- Admin target must be an active `admin`.
- The employee target must be an active existing CODEX Member identity. Owner/Admin accounts are not eligible HR employees.
- Only an Owner-authorized trusted RPC can create or end an assignment.
- An Admin cannot assign themselves, change the assignment owner, or reassign an employee.
- Multiple Admins may be assigned to the same employee. Each active Admin/employee pair is unique; different Admins may each have an active assignment to the same employee.
- At most one active row for the same Admin/employee pair.
- Reassignment closes the old relationship and creates a new row; history is never overwritten.
- Owner can read all assignments; an Admin can read only their own assignment rows; Members cannot enumerate assignment data.

### 2. `hr_work_schedule_versions`
Purpose: effective-dated weekly required-hours schedule for one existing employee.

Fields:
- `id uuid primary key`
- `employee_uid text references app_users(firebase_uid)`
- `effective_from date`
- `monday_required_minutes integer null`
- `tuesday_required_minutes integer null`
- `wednesday_required_minutes integer null`
- `thursday_required_minutes integer null`
- `friday_required_minutes integer null`
- `saturday_required_minutes integer null`
- `sunday_required_minutes integer null`
- `created_by_uid text references app_users(firebase_uid)`
- `created_at timestamptz`

Rules:
- A null weekday value means rest day.
- A non-null weekday value must be greater than zero.
- Exactly one version per employee/effective date.
- Schedule versions are append-only; updates/deletes are prohibited.
- Owner is the only role allowed to create schedule versions.
- Members can read their own effective schedule. Admins can read schedules only for assigned employees. Owner can read all.
- The backend resolves the latest version effective on the work date.
- Owner may create a new schedule version effective on the same Cairo calendar date. The newest version for that effective date becomes the target for that date; prior attendance events and their timestamps are never rewritten. Schedule-version history remains append-only.
- No start/end clock time, shift, grace period, lateness, or early-departure field exists.

### 3. `hr_attendance_events`
Purpose: immutable trusted check-in/check-out event stream.

Fields:
- `id uuid primary key`
- `employee_uid text references app_users(firebase_uid)`
- `event_type text check in ('check_in','check_out')`
- `occurred_at timestamptz default clock_timestamp()`
- `created_at timestamptz default clock_timestamp()`

Rules:
- Employee can create only their own event through a trusted RPC; direct client insert/update/delete is revoked.
- The RPC derives employee identity from `current_firebase_uid()`; caller cannot pass actor UID or timestamp.
- The RPC locks the employee identity row before checking the latest accepted event, serializing concurrent attempts.
- Only alternating accepted events are allowed. Multiple pairs per day are valid.
- Events are immutable; a correction never edits or deletes the original.
- No location, GPS, device clock, client timestamp, or offline queue field exists.
- Store UTC instants. Display in `Africa/Cairo` using timezone-aware database conversion.
- Open check-in periods remain open and are flagged after 12 elapsed hours; no midnight auto-checkout.

### 4. `hr_attendance_correction_requests` and append-only applied correction history
Purpose: employee-submitted correction requests and management decisions.

Request fields:
- `id uuid primary key`
- `attendance_event_id uuid references hr_attendance_events(id)`
- `employee_uid text references app_users(firebase_uid)`
- requested event type and requested timestamp
- mandatory employee reason
- `submitted_at timestamptz`
- decision state, reviewer UID, review timestamp, reviewer reason

Applied correction history:
- separate append-only record with request ID, original event ID, before snapshot, approved after values, applying reviewer, applied timestamp, and mandatory reason.

Rules:
- Member can submit a request for their own event through a trusted RPC and receives only an acknowledgement.
- Member cannot select the request, decision, reviewer notes, or status after submission.
- Owner can review all requests. Admin can review only requests for employees assigned to that Admin.
- Permission overrides may restrict review actions but cannot widen the assignment scope.
- Owner/Admin approval or rejection triggers a decision-only notification to the employee; no request details or status screen is exposed.
- Approval must validate the resulting effective event timeline and preserve the original event. A rejected request changes no attendance event.
- Notification content must contain only the decision and generic subject, not before/after values or reviewer notes.

### 5. `hr_leave_types`
Purpose: Owner-managed leave type catalogue.

Fields:
- `id uuid primary key`
- name and optional description
- `is_active boolean`
- creator/updater UIDs and timestamps

Rules:
- Only Owner can create, edit, or deactivate types.
- All types are unpaid; no paid/unpaid switch or payroll link.
- No annual allowance, accrual, or balance field.
- Rest days and official holidays count as normal calendar days for every leave type.
- Editing/deactivation affects future requests only. Requests keep a type-name snapshot so later edits do not rewrite historical meaning.

### 6. `hr_leave_requests`
Purpose: full-day or hourly leave submissions and Owner decisions.

Fields:
- `id uuid primary key`
- `employee_uid text references app_users(firebase_uid)`
- `leave_type_id uuid references hr_leave_types(id)`
- `leave_type_name_snapshot text`
- `period_kind text check in ('full_days','hourly')`
- full-day `start_date date` and `end_date date`
- hourly `leave_date date`, `start_minute_of_day integer`, `end_minute_of_day integer`
- mandatory nonblank `reason text`
- decision state, submitted timestamp, Owner reviewer UID, reviewed timestamp, reviewer reason

Rules:
- Full-day range is inclusive.
- Hourly request is a same-calendar-date interval; use half-open [start,end) minute boundaries.
- Full-day and hourly intervals are compared on one common calendar-minute axis. Any full-day/hourly collision is rejected; adjacent hourly intervals are allowed.
- Pending and approved requests block overlap. Rejected requests remain in history but do not block a new request.
- Submission RPC locks the employee row before checking overlap and inserting, preventing concurrent overlapping submissions.
- No employee cancellation/withdrawal operation exists.
- Only Owner may decide. Admin can read and review only assigned employees' attendance correction requests; Admin cannot approve or reject leave.
- Member submission returns acknowledgement only. Later decision notification reveals only approved/rejected outcome, not request details or reviewer notes.
- No annual leave balance or maximum duration is maintained.

## Authorization model

### Row visibility ceiling
| Role | Employee and HR row scope |
|---|---|
| Owner | All employees and all HR records |
| Admin | Only employees with an active explicit assignment to that Admin |
| Member | Own employee UID only |

This row ceiling is checked independently from granular permission keys. A permission override cannot widen it.

### HR permission keys
- `hr.employees.view`
- `hr.employees.manage`
- `hr.assignments.manage`
- `hr.schedules.view`
- `hr.schedules.manage`
- `hr.attendance.view`
- `hr.attendance.self_record`
- `hr.attendance.correction_request`
- `hr.attendance.correction_review`
- `hr.leave.view`
- `hr.leave.request`
- `hr.leave.types.manage`
- `hr.leave.review`

Role checks remain mandatory in addition to permission checks:
- Owner-only: employee/assignment/schedule management, leave type management, leave decisions.
- Owner and assigned Admin: scoped HR management reads and attendance correction review.
- Member: own attendance capture, own correction request, own leave request and self reads.
- No payroll-related HR permission key is added.

## RLS and database API requirements
- Enable RLS on every new table in the exposed `public` schema.
- Define explicit SELECT policies using role checks plus employee self or active Admin assignment scope.
- Do not rely on `has_codex_permission()` alone for row visibility.
- Revoke direct client writes on immutable/event/decision tables; expose only validated RPCs for mutations.
- Every UPDATE policy, if any are later justified, must have both `USING` and `WITH CHECK`.
- Index all employee UID, event timestamp, effective date, assignment-active, leave decision, and overlap lookup columns.
- Supabase's October 30, 2026 Data API change means new public tables are not automatically exposed. Before client integration, explicitly verify Data API exposure and grants for the intended tables/functions; RLS remains mandatory regardless of exposure.
- Do not create broad SECURITY DEFINER functions in the exposed schema. Any required privileged function must have a documented reason, fixed `search_path`, explicit authenticated actor checks, minimal EXECUTE grants, and atomic audit behavior.
- Use the existing `public.notifications` table for generic decision-only notifications, with its recipient-scoped RLS. Do not expose HR request metadata in notification payloads.

## Acceptance tests required before implementation is considered complete
- Owner sees all HR rows.
- Admin sees assigned employees and cannot see unassigned or another Admin's employees, even with permission overrides.
- Member sees only own records and cannot enumerate assignments.
- Inactive users cannot read or write HR rows.
- Concurrent check-ins/check-outs cannot violate alternating sequence.
- Multiple same-day attendance periods work; overnight pair duration is not truncated and belongs to Cairo check-in date.
- 12-hour open-period flag uses elapsed time and never closes the period.
- Schedule changes do not alter historical workday targets/totals.
- Deficit notifications reach employee and Owner; overtime is informational only.
- Mixed full-day/hourly leave overlap is rejected under concurrent submissions.
- Pending/approved leave blocks; rejected leave does not.
- Only Owner can decide leave requests.
- Member cannot read correction request status/details after submitting.
- Original attendance events and audit history remain immutable.
- All HR exposed tables have RLS; grants and Data API exposure are explicitly tested.

## Current blockers before writing the migration
- No approved non-production database is available; paid Supabase branching was declined.
- Production schema changes are explicitly not authorized.
- Runtime SQL validation remains blocked until an appropriate non-production migration-validation target is available; do not apply the migration to Production.
- The exact UI notification delivery mechanism and schedule-change handling for same-day work already started must be validated in the implementation design before SQL is authored.


## Remaining policy / integration gates (do not guess)
- **Schedule changes on the current Cairo date:** the effective-date model is approved, but the exact handling when an Owner changes today's schedule after work has started is not. Historical summaries must remain immutable; no cutoff or retroactive recomputation rule is assumed.
- **Approved attendance correction that changes event sequence:** the backend must validate the resulting timeline, but the precise outcome when a requested correction would create consecutive check-ins/check-outs or alter pair boundaries needs a deterministic product rule before the approval RPC is implemented.
- **Employee role eligibility:** every HR employee has an existing CODEX login, but it is not yet established whether Admin/Owner accounts can also have an employee schedule and self-service attendance/leave. The SQL assignment target must not silently assume Member-only.
- **Multiple Admin assignments:** one employee may have multiple active Admin assignments. Each Admin sees that employee only while their own assignment is active.
- **Retention/archive:** no retention duration or deletion/archive policy has been approved.
- **Employee profile self-editing:** no Member self-service profile edit fields have been approved.
- **Notifications:** the decision-only content and recipient are approved; the concrete in-app/push delivery implementation and retry behavior still require source verification before adding triggers/RPC side effects.


## Existing CODEX security and audit integration findings — source verified
- Canonical current role helper is `public.current_codex_role_key()`, whose values are `owner`, `admin`, `member`, or `disabled`.
- `public.current_codex_role()` is a legacy compatibility helper that maps the canonical roles to legacy `admin`/`manager`/`employee` labels. HR policies and RPCs must use `current_codex_role_key()` and must not compare legacy labels.
- `public.current_firebase_uid()` returns the authenticated active CODEX user's UID (or null). Trusted HR RPCs must derive actor identity from this helper, never from a caller argument.
- `public.has_codex_permission(text)` resolves Owner/Admin/Member defaults plus per-user overrides; Owner always returns true. HR must still apply the explicit employee row-scope predicate independently of this helper.
- Existing `public.audit_logs` stores actor, action, entity, before/after JSON and timestamp. Client writes are revoked; management reads are controlled by existing RLS. HR trusted writes should append audit rows inside the same transaction as the business mutation.
- Existing `public.notifications` is recipient-scoped by `recipient_uid = current_firebase_uid()`. HR decision/deficit notifications should be created only by trusted server/database code, addressed to the target employee and Owner, and contain only approved generic content. Do not trust client notification inserts as proof of a business decision.
- Add HR permission keys to the existing `public.permissions` catalogue and explicit `public.role_permissions` defaults in the migration. Permission keys must never be used as a substitute for the Owner/Admin-assignment/Member-self row-scope check.
- The current app already grants authenticated table privileges broadly and relies on RLS. Each new HR table must therefore enable RLS and have explicit policies; direct write privileges should be revoked for immutable event, decision, assignment, schedule-version and audit-sensitive tables, with narrowly granted RPC execution instead.


### Proposed default permission matrix for the existing RBAC catalogue
These defaults are action gates only. They do not grant cross-employee visibility. RLS must still apply the Owner / assigned-Admin / Member-self row scope.

| Permission key | Owner | Admin | Member | Notes |
|---|---:|---:|---:|---|
| `hr.employees.view` | yes | yes | no | Member self-profile reads are separately scoped by RLS and the self-service contract. |
| `hr.employees.manage` | yes | no | no | Owner-only employee HR management. |
| `hr.assignments.manage` | yes | no | no | Owner-only Admin assignment management. |
| `hr.schedules.view` | yes | yes | yes | Admin only assigned employees; Member only self. |
| `hr.schedules.manage` | yes | no | no | Owner-only schedule version creation. |
| `hr.attendance.view` | yes | yes | yes | Admin assigned scope; Member own events only. |
| `hr.attendance.self_record` | no | no | yes | Only Member self-service is enabled until Admin/Owner employee eligibility is explicitly approved. |
| `hr.attendance.correction_request` | no | no | yes | Only Member self-service is enabled until Admin/Owner employee eligibility is explicitly approved. |
| `hr.attendance.correction_review` | yes | yes | no | Owner company-wide; Admin only assigned employee requests. |
| `hr.leave.view` | yes | yes | yes | Admin assigned scope; Member own leave history only. |
| `hr.leave.request` | no | no | yes | Only Member self-service is enabled until Admin/Owner employee eligibility is explicitly approved. |
| `hr.leave.types.manage` | yes | no | no | Owner-only. |
| `hr.leave.review` | yes | no | no | Owner-only. |

Important:
- The existing `has_codex_permission()` returns true for Owner unconditionally. RPCs must still check the exact role where the operation is Owner-only, and independently check the subject row scope.
- The default Admin permission values above do not allow access to unassigned employees.
- The Member self-service defaults are enabled for the confirmed employee role. Admin/Owner self-service is explicitly denied until the open employee-role eligibility rule is resolved. Owner's global permission-helper bypass does not override the RPC's explicit Member-role requirement.


## Approved follow-up decisions — 2026-11-28 (supersedes matching open gates above)

- Only canonical member accounts can be HR employees. Owner/Admin accounts cannot receive employee schedules or self-service attendance/leave.
- One employee may have multiple simultaneous Admin assignments. Assignment visibility is many-to-many and each Admin sees only their explicitly assigned employees.
- Owner may change required weekday minutes on the current Africa/Cairo date. The new version applies on that same date. It never rewrites attendance events or their timestamps/durations; prior completed dates keep their saved schedule snapshots. The current date's required target follows the new effective version.
- If an attendance correction would invalidate alternating event order or pair boundaries, it is not applied. The reviewer rejects that request with a mandatory explanation; the employee can submit a corrected new request. Original attendance events remain unchanged.
- HR records must be retained and auditable. No automatic deletion/purge is permitted until a retention duration and lawful deletion process are explicitly approved. Archiving must not erase original events or audit history.
- HR access does not grant customer-record editing. Customer edits remain outside Phase 60 and use the separate CRM permission model.


## Implementation follow-up — branch-only status (2026-11-28)

This section supersedes earlier statements that the HR migration/repository/UI work had not yet been authored.

- Added `supabase/migrations/202611280009_phase60_hr_schema_and_rpcs.sql` on `phase60/hr-backend`. It defines explicit one-to-one HR enrollment against existing Member login accounts, many-to-many Admin assignments, effective-dated weekly minute targets, immutable attendance events, correction requests and applied correction history, leave types/requests, audit writes, and trusted read/write RPCs.
- HR employees are explicitly enrolled existing Member accounts. Not every CODEX Member is automatically an HR employee. Owner and Admin accounts are not HR employees. Archiving an HR profile preserves the CODEX login and historical HR records, and revokes active Admin assignments.
- All client reads are now routed through scoped RPCs. Direct SELECT grants on new HR tables and views are revoked to avoid relying on automatic Data API exposure for newly created public tables.
- Added `supabase/tests/phase60_hr_regression.sql` covering role/assignment scope, same-day schedule version precedence, alternating attendance events, correction visibility and invalid-sequence rejection, mixed leave overlap, employee archive, open-period 12-hour flagging, idempotent deficit notifications, and direct raw-event access restrictions.
- Added `supabase/functions/hr-workday-alerts/index.ts` as a service-role-only scheduled dispatcher. It uses the Africa/Cairo timezone database and calls the idempotent deficit-notification RPC.
- Added HR read models, repository RPC calls, providers/actions, role-aware access permissions, and a real HR workspace route. The old HR/Payroll sample preview route was removed. No salary or payroll feature is included.
- Attendance display labels are formatted server-side using `Africa/Cairo`; trusted UTC instants remain the stored values.

### Still blocked / not yet verified

- The migration and SQL regression suite have **not** been executed against PostgreSQL. No approved non-production database target exists. Do not apply this migration to Production.
- The current implementation groups a completed attendance pair by the Cairo calendar date of its check-in. This is an implementation convention and should be revisited if reporting policy changes; it does not split cross-midnight periods.
- Same-day schedule updates create a new version effective on that Cairo date; that day's target is evaluated using the latest version. Past dates are not backdated or rewritten. This is the current implementation interpretation of the same-day decision.
- HR retention/archive duration has no approved number. Current implementation archives employees and retains historical rows; no automatic purge is implemented.
- Employee self-editable profile fields have not been approved. HR profile identity is currently read-only and minimal; no self-edit endpoint is exposed.
- The migration conditionally schedules a daily 01:05 UTC pg_cron job if pg_cron is already enabled; it does not install the extension. The service-role-only Edge Function is available as a dispatcher fallback. Because the migration has not been applied to an approved database, no scheduler is active yet.
- In-app notification rows are created by trusted database code. Push delivery, retry policy for downstream push providers, and end-to-end delivery have not been validated.
- No app build, device acceptance, database runtime/RLS/concurrency test, or production deployment has been performed as part of this work.

All changes remain on `phase60/hr-backend`. Production branch `main`, Production Supabase data/auth/RLS/storage, secrets, and production deployments have not been changed.


### Attendance correction revision path

- Review outcomes are `approved`, `rejected`, or `revision_requested`.
- If an approval would break the alternating event timeline, the backend rejects that approval without changing the request or original event.
- The reviewer can then choose `revision_requested`; this closes the old request without applying a correction, records the mandatory reason in the audit trail, and sends the employee a generic notification to submit a corrected request.
- The employee still cannot read the old request, status, or reviewer reason. A new request is a separate record.
