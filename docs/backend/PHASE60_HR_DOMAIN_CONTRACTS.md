# Phase 60.4 — HR Domain Models & Repository Contracts

## Status
The HR domain and repository contract layer now reflects the approved attendance, flexible work-schedule, and leave policies on `phase60/hr-backend`. These are contracts only. No HR SQL migration, Supabase repository implementation, database write, or production change has been made.

## Employee identity and visibility
- Every HR employee is an existing CODEX login identity anchored to `public.app_users.firebase_uid`; no second login identity is created.
- Owner sees all HR employees and records.
- Admin sees only explicitly assigned employees and their HR records.
- Member sees only their own profile and HR records.
- RLS is authoritative. Per-user permission overrides can restrict actions but never widen row visibility.
- Owner manages explicit, auditable Admin-to-employee assignments.

## Attendance capture
- Employees record their own check-in and check-out from an authenticated CODEX account.
- The database/server creates trusted UTC timestamps. Client timestamps are never authoritative.
- Attendance requires a live connection; offline events are neither stored nor queued.
- No GPS, location permission, geofencing, or location capture is used.
- Accepted events alternate check-in/check-out; multiple completed periods per day are allowed.
- An unmatched check-in remains open; it is not auto-closed at midnight. It is flagged for management review after 12 elapsed hours.
- Attendance corrections are separate auditable requests/actions; the original event is preserved. Members receive acknowledgement only on submission and a decision-only notification later, without request status/details.
- Attendance is displayed in `Africa/Cairo`, using timezone-aware conversion and daylight-saving rules.

## Flexible work schedules and workday totals
- Owner defines each employee's weekly schedule independently.
- Every weekday is explicitly configured as either a rest day or a positive required duration in minutes.
- Required duration may differ by weekday and by employee.
- There is no fixed start time, end time, shift, lateness calculation, early-departure calculation, or grace period.
- The backend calculates completed attendance duration from trusted event timestamps.
- Each completed check-in/check-out pair is assigned wholly to the Cairo calendar date of its check-in, even if check-out is after midnight.
- Multiple completed periods for a workday are accumulated.
- A rest day has no required-hours deficit. Work performed on a rest day is recorded as additional time.
- For scheduled workdays, the backend exposes required minutes, worked duration at second precision, deficit, and overtime. Deficit notifications go to the employee and Owner.
- Schedule changes are effective-dated. Historical workday summaries must retain the requirement snapshot used for that date; changing a future schedule must not rewrite past totals.
- Overtime is time reporting only and has no salary, compensation, or monetary calculation.

## Leave
- Owner creates, edits, and deactivates leave types. All leave types are unpaid; no paid/unpaid switch exists.
- Rest days and official holidays count as ordinary days in all leave periods.
- Requests support inclusive full calendar days and hourly intervals on a single date.
- The reason is mandatory and must not be blank.
- There is no fixed maximum duration and no annual balance/accrual.
- Only Owner approves or rejects leave requests. Admin may view requests only for explicitly assigned employees but cannot decide them.
- Employees cannot cancel or withdraw submitted requests.
- Pending and approved requests block overlapping submissions. Rejected requests do not block a new request.
- Overlap must be enforced by the trusted backend/database, not only by client validation.
- Full-day requests overlap any hourly request on a date within the full-day range. Hourly intervals use half-open boundaries, so adjacent time ranges do not overlap. An hourly interval may end at minute 1440 (midnight); the next date's interval beginning at minute 0 is adjacent, not overlapping.
- Editing or deactivating a leave type affects new requests only. Existing requests retain their historical type information and decision context.
- Member submission returns an acknowledgement only; Members cannot query request status/details after submission. A later decision notification contains no request details or reviewer notes.
- There are no payroll, salary, payslip, deduction, subscription, or payment-collection features in this HR scope.

## Implemented source contracts
- `CalendarDate`: strict `YYYY-MM-DD` calendar date independent of device timezone.
- `LeaveDateRange`: inclusive full-day date interval.
- `LeaveRequestPeriod`: full-day or same-date hourly interval with overlap comparison.
- `EmployeeWorkSchedule`: effective-dated weekly map of seven weekdays to required minutes or rest-day null.
- `AttendanceWorkdaySummary`: server-computed required minutes plus exact worked/deficit/overtime seconds for a Cairo work date.
- `LeaveRequestCommand`: requires a non-empty reason.
- `leaveRequestBlocksOverlap`: pending/approved block; rejected does not.
- `HrRepository`: schedule read/write and workday-summary read contracts, alongside attendance and leave contracts.
- No employee cancellation, leave balance, payroll, or salary API is defined.

## Not implemented yet
- Additive SQL tables, constraints, indexes, triggers, trusted RPCs, grants, and RLS policies.
- Explicit Admin-to-employee assignment relation and audit history.
- Supabase repository implementation and durable HR UI integration.
- Attendance sequence, duration, open-period flagging, notification and correction workflow enforcement in the database.
- Effective-dated schedule persistence and immutable historical workday requirement snapshots.
- Database enforcement for mixed full-day/hourly leave overlap and lifecycle states.
- Leave type historical snapshots and notification delivery.
- HR SQL/RLS acceptance tests against an approved non-production database.
- Removal of the legacy HR preview-only UI and any obsolete Payroll preview tab.

## Security requirements for persistence
- Never accept caller-supplied actor UID, role, assignment scope, or authoritative attendance timestamps.
- RLS must enforce Owner/Admin-assigned/Member-self visibility for parent and child records.
- Admin assignment scope is a hard row-visibility ceiling, regardless of permission overrides.
- Only Owner may create/edit leave types, manage work schedules, or decide leave requests.
- Employee attendance events and correction originals are immutable; approved corrections are separately audited.
- Use database transactions/locking to enforce alternating attendance events and overlapping leave constraints under concurrency.
- All exposed HR tables must have RLS enabled and explicit least-privilege policies.
- Any privileged RPC must have documented need, explicit actor checks, fixed `search_path`, restricted EXECUTE grants, and atomic audit behavior.

## Verification status
- Domain, repository, tests, and this contract document have been updated on `phase60/hr-backend`.
- Flutter Analyze/tests for the newest commits must complete before the branch is called green.
- No HR SQL/RLS runtime tests have been run; no HR database implementation exists.
- No Production SQL, Auth, RLS, Storage, secrets, data writes, deployment, or merge to `main` has occurred.


## Contract hardening follow-up
- Correction request reasons and management decision reasons are mandatory and trimmed at the domain boundary.
- Leave request and Owner decision reasons are mandatory and trimmed at the domain boundary.
- Employee correction timestamps are requested values only (not authoritative event timestamps) and must be represented as UTC instants; the database still validates and timestamps the actual event/correction.
- Exact attendance totals are stored in seconds so sub-minute duration is not rounded away. Required work targets remain whole minutes as configured by Owner.
- Owner leave-type management can request inactive leave types for historical/configuration screens; Member-facing catalogue reads remain active-only by default.
- These client-side checks are convenience and contract validation. The database/RPC must independently enforce all security and integrity rules.


## Schedule snapshot hardening
- `EmployeeWorkSchedule` normalizes the employee UID by trimming surrounding whitespace.
- Weekly targets are copied into an unmodifiable map at construction, so later caller-side map edits cannot mutate the schedule contract.
- Contract tests cover both identity normalization and defensive immutability.
- This is client/domain validation only; effective-date selection, authorization, and persisted historical snapshots remain backend/database responsibilities.


## Attendance and command input hardening
- Attendance event read models reject blank event/employee identifiers and reject timestamps that are not UTC instants; identifiers are normalized by trimming surrounding whitespace.
- Attendance workday summaries reject blank employee identifiers.
- Attendance correction and leave commands normalize their reference IDs before validation and storage.
- Leave request records reject blank request/type IDs and non-UTC submission timestamps.
- Leave type read models require nonblank IDs, names, and creator identity; optional descriptions are trimmed and blank descriptions normalize to null.
- Leave request history records require a nonblank reason and a UTC submission timestamp, matching the approved mandatory-reason policy.
- These are defensive client/domain checks only. Trusted database timestamps, actor identity, authorization, and persisted event integrity remain backend responsibilities.


## Leave midnight-boundary contract tests
- Hourly requests ending at 24:00 are accepted as same-day intervals.
- A following date's interval beginning at 00:00 is adjacent and does not overlap the prior date's final interval.
- A full-day request includes the entirety of its final calendar date, including its final minute, but does not include the following date.
- These client contract tests complement, but do not replace, the required serialized database overlap constraint.


## Approved follow-up policy decisions — 2026-11-28

- HR employee eligibility is restricted to canonical member accounts; Owner/Admin accounts are not HR employees and have no employee self-service attendance/leave role in this phase.
- Admin assignments are many-to-many: an employee may have multiple assigned Admins. Each Admin's visibility remains limited to their explicit assignment set.
- Owner schedule changes may take effect on the same Africa/Cairo calendar date. The current date's required-minutes target follows the latest effective version; attendance events and their timestamps/durations are never rewritten. Completed prior dates retain their schedule snapshots.
- A correction that would break the alternating attendance event sequence is not applied. The current request is rejected with a mandatory explanation and the employee may submit a corrected new request.
- HR records are retained and auditable. Automatic deletion is prohibited until an explicit retention duration and deletion process are approved; archiving must preserve source events and audit history.
- HR permissions do not grant customer-data editing. Customer edits remain governed by the separate CRM permission model.


## Employee enrollment and leave history read-model follow-up

- HR employees are explicitly enrolled existing Member accounts through a one-to-one HR profile marker; not every CODEX Member is automatically an HR employee.
- Owner may archive an HR employee without deleting the CODEX login or historical attendance/leave records. Active Admin assignments are revoked and audited.
- Leave history read models include the employee UID and leave-type name snapshot so Owner/Admin review screens do not depend on a live leave-type name.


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
- The workday/report grouping by the Cairo calendar date of check-in remains a proposed implementation default, not a separately confirmed policy decision.
- Same-day schedule updates create a new version effective on that Cairo date; that day's target is evaluated using the latest version. Past dates are not backdated or rewritten. This is the current implementation interpretation of the same-day decision.
- HR retention/archive duration has no approved number. Current implementation archives employees and retains historical rows; no automatic purge is implemented.
- Employee self-editable profile fields have not been approved. HR profile identity is currently read-only and minimal; no self-edit endpoint is exposed.
- The deficit dispatcher Edge Function has not been deployed or scheduled. Its SQL RPC and idempotency log exist, but a daily Supabase Cron invocation still needs to be configured in an approved environment.
- In-app notification rows are created by trusted database code. Push delivery, retry policy for downstream push providers, and end-to-end delivery have not been validated.
- No app build, device acceptance, database runtime/RLS/concurrency test, or production deployment has been performed as part of this work.

All changes remain on `phase60/hr-backend`. Production branch `main`, Production Supabase data/auth/RLS/storage, secrets, and production deployments have not been changed.


### Attendance correction revision path

- Review outcomes are `approved`, `rejected`, or `revision_requested`.
- If an approval would break the alternating event timeline, the backend rejects that approval without changing the request or original event.
- The reviewer can then choose `revision_requested`; this closes the old request without applying a correction, records the mandatory reason in the audit trail, and sends the employee a generic notification to submit a corrected request.
- The employee still cannot read the old request, status, or reviewer reason. A new request is a separate record.
