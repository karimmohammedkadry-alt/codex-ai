# Phase 60 — HR Backend Discovery & Design

## Status
Started on `phase60/hr-backend`. This phase begins with a source audit and backend contract design. No HR schema migration has been applied, no production database has been modified, and no payroll/attendance policy has been invented.

## Baseline and boundaries
- Single-company CODEX workspace; no tenant selector and no `company_id` on HR rows.
- Existing identity remains Supabase Auth UUID mapped through legacy `app_users.firebase_uid` (text). Do not rename this column.
- Existing `app_users` already stores full name, email, role, active state, job title and department. HR must not create a second login/user identity table.
- Owner/Admin/Member and per-user permission overrides remain the authorization model.
- RLS is the security boundary. UI filtering is never sufficient.
- HR personal data and payroll are sensitive. Least privilege, audit history, archive/retention and scoped reads are mandatory.
- No Production SQL, Auth, RLS, Storage, secrets, data writes, deployment or merge to `main` without explicit approval.

## Existing frontend audit
The legacy `WorkspaceModule.people` screen exposes four tabs:
1. Employees
2. Attendance
3. Leave
4. Payroll

The screen currently uses hard-coded illustrative people and session-only leave approval state. It explicitly labels HR records as sample-only and says backend services and permission policies are required. This is not durable HR data and must not be presented as persisted.

## Initial domain map (proposal, not yet a final policy)
- Employee profile: employment-specific data linked 1:1 to an existing `app_users` record when the person has a CODEX login; support non-login staff only if product rules explicitly require it.
- Attendance: daily attendance events/records with date, status, timestamps, source and actor/audit metadata.
- Leave: leave types, requests, date range, reason, status, reviewer and immutable decision history.
- Payroll: payroll periods and employee payroll records with exact decimal amounts and currency; sensitive visibility and explicit approval lifecycle.
- HR audit: server-authored before/after audit events for sensitive changes.

## Proposed authorization principles
- Owner: full HR access and policy/configuration control.
- Admin: no automatic access to all employee personal data or payroll. Scope and permitted operations must be explicitly defined and enforced by RLS.
- Member: self-service access only where explicitly enabled; no payroll visibility by default.
- Payroll amounts, approval status, reviewer identity, attendance actor and leave decision metadata must be server-derived or server-validated.
- Updates must include both RLS `USING` and `WITH CHECK`; users must not be able to change the employee owner/subject UID to another person.
- Child records must inherit access from their employee/request/period parent.
- No unrestricted SECURITY DEFINER reporting views/functions. Any privileged RPC needs a documented reason, explicit actor checks, fixed search_path, restricted EXECUTE grants and atomic audit behavior.

## Product decisions required before schema/RPC implementation
1. Employee population: are HR employees exactly the existing `app_users`, or must the system support staff without login accounts?
2. Attendance policy: manual check-in/out, manager entry, device-based check-in, or a combination? Define grace period, late/early rules, shifts, holidays and timezone.
3. Leave policy: leave types, paid/unpaid, annual balance/accrual, carry-over, weekends/holidays, partial days and approval chain.
4. Payroll policy: monthly or configurable periods; fixed salary/allowances/deductions/overtime/bonuses; currency; rounding; payslip visibility; approval and lock/reopen behavior.
5. Admin scope: all employees, assigned employees/departments, or only specific permissions? Should an Admin be allowed to view payroll at all?
6. Member self-service: which personal profile, attendance, leave balance, requests and payslips can an employee view or edit?
7. Retention: how long to retain attendance, leave and payroll records; archive versus deletion requirements.

Until these are settled, do not encode assumptions into SQL constraints, payroll calculations, or role defaults.

## Planned implementation sequence
- 60.1: inspect current HR UI, app_users schema, RBAC helpers and audit infrastructure.
- 60.2: agree employee identity and permission matrix.
- 60.3: agree attendance, leave and payroll business rules.
- 60.4: create domain models and repository contracts with exact decimal strings for money.
- 60.5: design additive SQL tables, indexes, RLS and trusted RPCs.
- 60.6: add repository implementation and connect the HR UI without sample-data fallback.
- 60.7: add unit/widget tests and SQL/RLS acceptance tests in an approved non-production database.

## Acceptance gates
- Approved employee identity and HR policy matrix.
- Source-reviewed additive migrations with RLS on every exposed HR table.
- Owner/Admin/Member and cross-user isolation tests, including permission overrides.
- Attendance/leave lifecycle tests and payroll arithmetic/rounding/locking tests.
- Server-side audit verification and no unauthorized payroll disclosure.
- Flutter Analyze, unit tests, focused widget tests and physical UI acceptance.
- Production rollout is a separate action requiring explicit approval.

## Phase 59 carry-forward gates
Phase 59 Flutter CI is green, but PostgreSQL migration execution, pgTAP/integration RLS tests and physical/device acceptance remain outstanding. Those facts remain open and are not reclassified as passed by starting Phase 60.

## Source audit completed — 2026-11-28

### Database and identity findings
- The initial schema defines `public.app_users` with:
  - `firebase_uid text primary key`
  - `full_name text not null`
  - `email`
  - `role` constrained to Owner/Admin/Member
  - `is_active`
  - `job_title`
  - `department`
  - `avatar_path`
  - `created_at` and `updated_at`
- Existing HR-relevant identity fields are therefore already present. A second employee/login identity table would create duplicate identity and lifecycle risks.
- The reviewed migration directory contains the core schema, security/RBAC, auth compatibility, and Phase 59 Finance migrations; no HR employee, attendance, leave, payroll, shift, or payslip tables are present.
- Existing RBAC has a per-user override model and Owner/Admin/Member roles. No HR-specific permission keys have yet been added.
- The legacy `firebase_uid` column is referenced throughout existing schema/security code and remains unchanged.

### Frontend behavior verified in source
- `WorkspaceModule.people` has Employees, Attendance, Leave and Payroll tabs.
- Employee cards, HR metric values, employee details, shift values and attendance totals are hard-coded illustrative content.
- Adding an employee only inserts a session-local preview entry; it does not create an `app_users` row or durable HR record.
- Leave approvals are tracked in an in-memory `Set`; they are lost when the screen/session is recreated.
- Attendance and payroll screens are preview-only; no repository or database persistence is wired.
- The shared workspace banner explicitly states that changes are temporary and are not saved to the database.
- The current generic details dialog repeats a preview disclaimer and must not be treated as a real employee record.

### Prior-decision check
A review of prior CODEX decisions found no explicit user-approved rules for:
- whether staff without CODEX login accounts must be supported;
- attendance capture, shifts, grace periods, late/early rules or timezone;
- leave types, balances, accrual, carry-over, weekends or approval chain;
- payroll components, period, overtime, deductions, currency, rounding, payslips or locking;
- Admin access to all HR records versus assigned employees/departments, or payroll visibility;
- Member self-service permissions;
- HR retention and archival periods.

These are genuine product-policy gaps, not implementation details. They remain open and must not be guessed into SQL, RLS, or payroll logic.

## Updated implementation gate
Source discovery is complete. The next safe implementation step is to agree the employee identity model and the HR permission/scope matrix. Until those decisions are approved, no HR migration or payroll/attendance RPC should be authored. This keeps the work additive and avoids locking in an incorrect data model.

## Approved product decisions — 2026-11-28

### Employee identity — approved
- Every HR employee must have a CODEX login account.
- The existing `public.app_users` row is the employee's identity anchor; do not create a second employee login or identity record.
- Employment-specific HR data may live in a separate one-to-one profile table keyed to the existing `app_users.firebase_uid`.
- Deactivation through `app_users.is_active` blocks access while preserving historical attendance, leave and payroll records.

### HR visibility matrix — approved
- **Owner:** can view all employees and all HR data, including payroll, and retains the platform's Owner-level permission management.
- **Admin:** can view only employees explicitly assigned to that Admin, including HR and payroll records for those assigned employees. Admin visibility never expands merely because a permission key is granted.
- **Member:** can view only their own employee profile and own HR records. No cross-employee reads.
- The matrix defines maximum row visibility. Per-user permission overrides may further restrict actions, but must never widen the row scope above this matrix.
- RLS must enforce the matrix for parent and child records. UI filtering is supplemental only.
- Admin assignment must be represented by an explicit, auditable database relationship. Admins cannot assign themselves, alter assignment ownership, or see unassigned/other-admin employees.
- Owner may manage assignments. The exact assignment workflow and reassignment history will be implemented as a dedicated HR assignment relation, not inferred from department text.

### Approved attendance capture decision — 2026-11-28
- Attendance capture mode: **employee self-service**.
- Each employee records their own check-in and check-out while authenticated in their CODEX account.
- Attendance event timestamps must be generated by the trusted server/database, not accepted from a client-supplied clock value.
- A submitted event is immutable to the employee. Corrections, if permitted, must be a separate privileged workflow with actor, reason, before/after values and timestamp in the audit trail.
- The employee may read only their own attendance records; Admin and Owner visibility follows the approved HR visibility matrix.

### Approved attendance schedule decision — 2026-11-28
- The attendance system will operate **without fixed work schedules or assigned shifts**.
- Do not create default shift start/end times, grace periods, weekly rest days, or holiday calendars.
- Check-in and check-out record the employee's actual events using trusted server/database timestamps.
- No lateness or early-departure calculation will be performed against a schedule.
- The system records attendance events only; any future schedule-based rules require a separate explicit product decision.

### Approved repeat attendance events decision — 2026-11-28 (with the consecutive check-in rule approved below)
- There is no one-check-in/one-check-out-per-day restriction; employees may have multiple valid attendance periods in a day.
- The system must preserve each accepted event with its trusted server/database timestamp rather than silently replacing an earlier event.
- A new check-in is rejected if the employee's latest accepted attendance event is already a check-in with no subsequent accepted check-out. The UI must tell the employee to record check-out first.
- A check-out is rejected if the employee's latest accepted attendance event is already a check-out with no subsequent accepted check-in. The UI must tell the employee to record a new check-in first.
- These sequence validations do not delete or replace prior events; they enforce alternating accepted check-in/check-out events while allowing multiple valid periods per day.

### Approved attendance location decision — 2026-11-28
- Attendance check-in and check-out are recorded from the authenticated CODEX account **without GPS, geolocation permission, location capture, or geofencing**.
- The application must not request device location permission for attendance.
- Location is not collected as an attendance field or used to validate an attendance event.


### Approved attendance timezone decision — 2026-11-28
- Attendance timestamps are generated by the trusted server/database and stored as UTC instants.
- Attendance dates and times are presented to users in the `Africa/Cairo` timezone.
- The implementation must use timezone-aware conversion rules so daylight-saving changes are handled by the timezone database, not by a hard-coded UTC offset.
- Client-provided local timestamps must not override the server/database event timestamp.


### Approved offline attendance decision — 2026-11-28
- Attendance check-in and check-out require an active internet connection.
- If the device is offline or the attendance service cannot be reached, the application must not record or queue an attendance event locally.
- The UI must clearly tell the employee that the event was not recorded and that they should retry when connectivity is restored.
- No client-side timestamp or deferred offline synchronization is accepted as an attendance event.

### Approved attendance duration calculation decision — 2026-11-28
- The system must calculate attendance duration automatically from each valid check-in/check-out pair, using the trusted server/database event timestamps.
- Duration calculations must not use client-provided timestamps or fixed shift/schedule assumptions; no schedule-based lateness or early-departure rules are implied.
- A valid check-in/check-out pair may span midnight or a calendar-date boundary. Calculate the full elapsed duration from the trusted check-in timestamp to the trusted check-out timestamp; do not truncate the duration at midnight or split the pair solely because the date changed.
- This approval does not define how to resolve unmatched events created through management corrections, or how totals are grouped into workdays and reports. Those edge-case and reporting rules remain open and must not be guessed.

### Approved unmatched check-in handling decision — 2026-11-28
- If an employee has an accepted check-in with no subsequent accepted check-out, keep the attendance period open; do not automatically close it at midnight or assign a fabricated check-out time.
- Expose the unmatched/open attendance period to authorized management for review, subject to the approved Owner/Admin employee-visibility matrix and effective permissions.
- This does not authorize management to silently alter the original event. Any correction must follow the separately approved auditable correction workflow.
- An unmatched/open attendance period becomes flagged for management review after 12 elapsed hours from its trusted check-in timestamp. Measure the threshold using elapsed time, not a calendar-date change or a fixed Cairo midnight boundary.
- The period remains open until a valid check-out or an approved auditable correction resolves it; flagging it for review does not automatically close or modify it.

### Remaining attendance details
- Workday grouping and report summarization rules remain open.
- Handling unmatched events created through management corrections and pairs spanning calendar dates in workday reports remains open.
- The employee correction-request and management-approval workflow is approved above; implementation details must follow that policy.
- Until the remaining grouping, edge-case, escalation, and reporting behaviors are decided, do not invent constraints or calculations for them.

### Approved leave request approval authority — 2026-11-28
- **Only the Owner may approve or reject employee leave requests.**
- Admins may not approve or reject leave requests, including requests from employees assigned to them.
- Leave approval authority is not delegated through Admin assignment or permission overrides under this decision.
- This rule applies to leave requests only; it does not change the separately approved attendance-correction review workflow.

### Approved leave types ownership decision — 2026-11-28
- The system must not ship with a hard-coded or assumed fixed list of leave types.
- The Owner is responsible for creating and managing leave types and defining their configuration.
- The exact configuration fields and rules (including paid/unpaid treatment, balances, accrual, carry-over, weekends/holidays, partial-day handling, and approval routing) remain undecided and must not be invented during implementation.
- Admins and Members must not be granted authority to create or change company leave-type definitions unless a later explicit decision authorizes it.

### Approved attendance correction decision — 2026-11-28 (supersedes the earlier no-request decision)
- Employees (Member role) **may submit an attendance correction request** when they recorded an attendance event incorrectly.
- Submitting a request does not change the original attendance event or its timestamp. The requested correction remains pending until an authorized Owner or Admin reviews and approves it.
- Owner may review requests and approve corrections across the company.
- Admin may review and approve requests only for employees explicitly assigned to that Admin; permission overrides may further restrict this action and cannot widen row visibility.
- Employees may submit correction requests but cannot view request records, review decisions, or request status after submission. The system may show a simple submission acknowledgement without exposing the request's subsequent status.
- When the Owner or an authorized Admin approves or rejects a correction request, the employee receives a notification of the decision only. The notification must not expose request details, before/after values, reviewer notes, or a request-status/details screen; employees still cannot view the request record or decision details.
- Owner can view all correction requests. Admin can view requests only for employees explicitly assigned to that Admin, subject to effective permissions.
- Each request and its decision must be auditable, including the requesting employee, reviewer, submission/review timestamps, mandatory reason, requested before/after values, decision, and any applied correction.
- The original attendance event must remain preserved in the audit history; an approved correction must be represented as a separate auditable action and must never silently erase the original event.
- Rejected requests leave the original attendance event unchanged.

### Approved employee leave visibility decision — 2026-11-28
- Members may view their own leave history/records only.
- The employee-facing leave area must not display an available, used, accrued, or remaining leave balance.
- This is a visibility decision only; it does not define how leave balances are calculated or whether balances are maintained internally. Balance and accrual policy remains undecided.
- This does not grant access to another employee's leave records. Owner/Admin access continues to follow the approved HR visibility matrix.

### Approved employee leave request cancellation decision — 2026-11-28
- Once an employee submits a leave request, the employee cannot cancel or withdraw it.
- No employee-facing cancellation action or self-service withdrawal flow should be implemented for submitted leave requests.
- This decision does not define whether the Owner may reject a pending request or how an already-approved leave is handled; those remain governed by the Owner-only approval rule and any separately approved policy.

### Approved overlapping leave request validation — 2026-11-28
- The system must reject a new leave request when its requested date/time interval overlaps another leave request belonging to the same employee.
- Overlap validation must be enforced by the trusted backend/database, not only by frontend checks.
- The exact treatment of requests in different lifecycle states (for example pending, approved, or rejected) must be specified before implementation; do not assume rejected requests block a new request.

### Approved leave pay treatment — 2026-11-28
- All leave types created by the Owner are unpaid.
- The leave-type configuration must not allow the Owner to mark a leave type as paid under the current policy.
- This decision defines leave pay treatment only; it does not define annual leave balances, accrual, deductions, payroll integration, or how unpaid leave affects salary calculations. Those policies remain open and must not be inferred.

### Approved annual leave balance policy — 2026-11-28
- The HR leave system will not maintain an annual leave allowance or annual leave balance for employees.
- Employees may submit leave requests as needed, subject to the existing Owner-only approval authority and the approved no-overlapping-requests validation.
- The absence of an annual balance does not mean a request is automatically approved or unlimited in duration; approval remains required, and no maximum duration has been defined.
- This decision does not define payroll deductions or salary treatment beyond the separately approved rule that all leave types are unpaid.

### Approved leave calendar counting configuration — 2026-11-28
- The Owner may configure, separately for each leave type, how weekly rest days and official holidays are counted within a requested leave period.
- The system must not impose one global counting rule across all leave types.
- The exact configuration options and calendar source/maintenance process remain to be specified before implementation; do not assume a country's holiday calendar or hard-code weekend days.


## Phase 60.4 started — 2026-11-28
- Initial Dart HR domain contracts were added under `lib/features/hr/domain/hr_records.dart`.
- Initial repository boundary was added under `lib/features/hr/data/hr_repository.dart`.
- Initial domain contract tests were added under `test/hr_domain_contract_test.dart`.
- Detailed scope and outstanding policy boundaries are documented in `docs/backend/PHASE60_HR_DOMAIN_CONTRACTS.md`.
- Flutter validation workflow now includes the `phase60/hr-backend` branch.
- This work is contract groundwork only: no Supabase repository implementation, HR SQL migration, RLS policy, or database mutation has been performed.
- CI/test results remain pending until the branch workflow completes.

## Policy reconciliation note — 2026-11-28
The early sections titled "Initial domain map", "Proposed authorization principles", and "Product decisions required before schema/RPC implementation" are historical discovery proposals. Where they conflict with the later dated "Approved product decisions" below, the later user-approved decisions supersede the earlier proposals. In particular:
- HR employees are exactly existing CODEX login users; no non-login employee population is in scope.
- Admin HR visibility is limited to explicitly assigned employees; Members see only their own HR records; Owner sees all.
- Attendance is employee self-service, online-only, without fixed shifts/schedules or location capture.
- Leave types are Owner-created, unpaid, have no annual balance, and only Owner approves/rejects. Employee cancellation is unavailable.
- Per-leave-type weekly-rest/official-holiday counting is Owner-configurable; exact options and calendar maintenance are still open.

## Leave policy details still open — 2026-11-28
- Which leave request lifecycle states block overlap (pending/approved/rejected).
- Whether partial-day or hourly leave is supported.
- Whether a reason is mandatory and what other fields are required at submission.
- Maximum leave request duration, if any.
- Exact per-type calendar-counting options and how official holiday calendars are created/maintained.
- Behavior of existing requests when a leave type is deactivated or edited.
- Any payroll impact of unpaid leave remains open; no deduction formula is assumed.


## Latest approved HR policy reconciliation — 2026-11-28

This section supersedes any earlier proposal or historical wording in this discovery document where the two conflict. It records the final decisions made after the initial audit.

### Commercial and payroll scope
- HR is not a paid customer subscription or payment-collection product.
- No employee salaries, payroll, payslips, salary deductions, compensation calculations, or overtime payment calculations are part of HR.
- Do not add payment gates, customer subscription requirements, or billing flows to HR.
- Existing unrelated Finance/business features are not implicitly deleted or changed by this HR scope decision.

### Attendance and flexible work schedules
- Owner sets an effective-dated weekly target schedule separately for each employee.
- Each weekday is either a rest day or a required number of work minutes; targets can differ by weekday.
- No fixed start/end time or shift exists. No lateness, early-departure, or grace-period calculation exists.
- The backend calculates completed work duration from trusted UTC event timestamps and displays it in `Africa/Cairo`.
- Each completed check-in/check-out pair is assigned wholly to the Cairo calendar date on which check-in occurred, including overnight pairs. Multiple pairs on a day accumulate.
- On a scheduled workday, the backend reports deficit or overtime minutes relative to that day's target. Deficit alerts go to the employee and Owner.
- On a rest day, no deficit is calculated; time worked is reported as additional time.
- Overtime is informational only and has no monetary meaning.
- Changes to a schedule apply from their effective date and must not rewrite historical summaries or target snapshots.
- Previously approved rules remain in force: online-only capture, no location collection, trusted database timestamps, alternating event sequence, 12-hour open-period review flag, and auditable corrections.

### Leave
- Full-day inclusive date ranges and hourly intervals on a single calendar date are supported.
- Leave reason is mandatory and cannot be blank.
- No maximum request duration or annual leave balance/accrual exists.
- All leave types are unpaid; no salary/payroll impact is calculated.
- Weekly rest days and official holidays count as normal days in every leave type.
- Pending and approved requests block overlap; rejected requests do not.
- Mixed full-day/hourly overlap is rejected; adjacent hourly intervals are allowed.
- Only Owner approves/rejects leave. Employees cannot cancel/withdraw submitted requests.
- Owner edits/deactivates leave types for new requests only; existing requests preserve historical context.
- Member receives submission acknowledgement only and a decision-only notification later, without a status/details view.

### Implementation implications
- The earlier no-fixed-schedule decision is superseded by the employee-specific weekly required-hours schedule above; however, fixed clock-in/clock-out times remain explicitly disallowed.
- The earlier unresolved leave reason, partial-day, overlap lifecycle, holiday counting, maximum duration, and payroll questions are now resolved by the decisions above.
- The legacy Payroll tab is preview-only and must not be mistaken for an approved HR capability; removal from the UI is part of later UI integration work.
- The new domain/repository contracts are groundwork only. SQL/RLS implementation and tests remain pending and must not be run against Production without explicit approval.


## Phase 60.5 reconciliation — implementation gate update
The original discovery sections above intentionally preserve the historical audit and initial proposals. The approved policy reconciliation later in this document and the current `PHASE60_HR_DOMAIN_CONTRACTS.md` / `PHASE60_HR_SCHEMA_AND_RLS_DESIGN.md` supersede conflicting historical proposal text.

### Additional approved implementation details
- Employee-specific weekly required-hours schedules are used; no fixed clock-in/clock-out times or shifts are introduced.
- Completed workday totals retain exact seconds. Required targets are configured in whole minutes.
- Workday deficit alerts are sent to the employee and Owner; overtime is informational only.
- Full-day and hourly leave periods are supported. Leave reasons and management decision reasons are mandatory.
- Pending and approved leave requests block overlap; rejected requests do not.
- No salary, payroll, payslip, salary deductions, overtime compensation, annual leave balance, or payment collection is part of this HR scope.

### Remaining gates before HR SQL/RPC implementation
- Decide same-day schedule change semantics after work has started, without mutating historical summaries.
- Decide how an approved attendance correction is handled if its resulting event timeline violates alternating check-in/check-out sequence or changes existing pair boundaries.
- Decide whether Admin/Owner login accounts can also be HR employees with schedules and self-service attendance/leave.
- Decide whether an employee may be assigned to multiple Admins simultaneously.
- Approve HR record retention/archive duration and Member-editable profile fields.
- Verify the existing notification infrastructure and its in-app/push delivery behavior before wiring decision/deficit notifications.
- Secure an approved non-production database validation target. Production remains explicitly out of scope without separate approval.

No SQL migration or database write should be performed while these material gates remain unresolved. The Flutter domain and repository contract layer can continue to be hardened and tested independently.


## Existing RBAC helper compatibility note — source verified
The canonical HR authorization role helper is `public.current_codex_role_key()` (`owner`, `admin`, `member`, `disabled`). The legacy `public.current_codex_role()` intentionally maps these to legacy labels (`admin`, `manager`, `employee`) for older modules. New HR RLS policies and RPCs must use the canonical role-key helper only. Actor UID must be derived from `public.current_firebase_uid()`, and HR permission keys must be added to the existing `permissions` / `role_permissions` catalogue while keeping row visibility independently constrained by explicit Admin assignments or Member self scope.


## Approved follow-up decisions — 2026-11-28

The following decisions supersede earlier open-gate statements in this document:

### Employee role eligibility
- Only accounts with the canonical member role may be HR employees.
- Owner and Admin accounts are not HR employees and do not receive employee schedules, self-service attendance, or leave-request capabilities.
- Every HR employee remains anchored to their existing public.app_users.firebase_uid identity.

### Multiple Admin assignments
- An employee may be assigned to more than one Admin at the same time.
- The assignment relation is many-to-many, with one active relationship per Admin/employee pair and an auditable history.
- Each Admin's row visibility is the union of employees explicitly assigned to that Admin; it never includes unassigned employees or employees assigned only to another Admin.

### Same-day schedule changes
- Owner may change an employee's required weekday minutes on the current Africa/Cairo calendar date.
- The new schedule version takes effect for that same Cairo date, not only the following day.
- A schedule change does not rewrite attendance events or their trusted timestamps/durations.
- Prior completed work dates retain their historical schedule snapshots. The current date's required-minutes target is updated by the new effective version and the change is auditable.
- There are no fixed shift start/end times, grace periods, lateness, or early-departure calculations.

### Attendance correction that would break event order
- A proposed correction that would create consecutive check-ins/check-outs or otherwise make the accepted event timeline invalid must not be applied.
- The reviewer must reject the current request with a mandatory explanation that the requested correction needs to be amended.
- The employee may submit a new correction request with a corrected requested event/time. The original event remains untouched until a valid request is approved.
- The employee still receives only a decision notification and cannot read request status, reviewer notes, or correction details.

### Retention and archive
- HR records require a retention/archive policy and must remain auditable.
- No automatic deletion or destructive purge is authorized while the retention duration is unspecified.
- Records are retained and may be marked archived without erasing source events, decisions, or audit history. A concrete retention duration and any lawful deletion process remain an explicit policy gate.

### Customer data boundary
- HR access does not grant employees permission to edit customer records.
- Customer-data editing remains governed by the separate CRM permission model; no customer-edit permission is added by Phase 60.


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
- The migration conditionally schedules a daily 21:05 UTC pg_cron job if pg_cron is already enabled; it does not install the extension. The service-role-only Edge Function is available as a dispatcher fallback. Because the migration has not been applied to an approved database, no scheduler is active yet.
- In-app notification rows are created by trusted database code. Push delivery, retry policy for downstream push providers, and end-to-end delivery have not been validated.
- No app build, device acceptance, database runtime/RLS/concurrency test, or production deployment has been performed as part of this work.

All changes remain on `phase60/hr-backend`. Production branch `main`, Production Supabase data/auth/RLS/storage, secrets, and production deployments have not been changed.
