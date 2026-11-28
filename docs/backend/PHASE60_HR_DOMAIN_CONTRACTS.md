# Phase 60.4 — HR Domain Models & Repository Contracts

## Status
Initial contract groundwork is implemented on `phase60/hr-backend`. This remains a client/domain contract layer. No HR SQL migration, Supabase repository implementation, database write, or production change has been made.

## Implemented contracts

### Attendance
- `AttendanceEvent` models an event with employee UID, event type, and trusted UTC timestamp.
- `AttendanceCorrectionCommand` captures an employee-requested correction value and reason. The requested timestamp is not authoritative.
- `AttendanceCorrectionReview` models the management decision and rationale.
- `HrRepository.recordAttendanceEvent` accepts only the event type; the trusted backend generates the timestamp and enforces alternating check-in/check-out events.
- `HrRepository.submitAttendanceCorrection` returns an acknowledgement only. It must not expose later request status/details to the employee.
- Management attendance reads and correction review remain subject to Owner/Admin assignment scope and effective permissions.

### Leave
- `CalendarDate` represents a strict `YYYY-MM-DD` calendar date without a time or device timezone.
- `LeaveDateRange` validates an inclusive date interval and supports overlap comparison.
- `LeaveType` represents Owner-managed types. There is no paid/unpaid switch because all leave types are unpaid under the approved policy.
- `LeaveRequestCommand` contains a leave type and calendar-date range. The reason is nullable in the contract because whether it is mandatory remains undecided.
- `LeaveSubmissionReceipt` exposes only a submission acknowledgement/reference.
- `LeaveRequestRecord` models an employee's own leave history and contains no leave-balance fields.
- Repository contracts expose no employee cancellation operation, no Member balance query, and no Admin leave-approval operation.
- Only Owner may decide leave requests. This must be enforced by the trusted backend/database, not the UI.
- Leave overlap is modeled as inclusive calendar-date overlap. Which request lifecycle states block a new request remains undecided and must be enforced by the trusted backend/database after policy approval.
- Owner-configurable per-type counting of weekly rest days and official holidays is approved, but concrete configuration values and holiday-calendar maintenance are still undecided.

## Explicitly not implemented yet
- Supabase data access implementation.
- SQL tables, indexes, constraints, triggers, RPCs, grants, or RLS policies.
- HR permission catalogue additions and database assignment relations.
- Attendance sequence enforcement, trusted timestamp generation, timezone serialization, correction side effects, and duration aggregation.
- Leave overlap enforcement at the database boundary and lifecycle-state treatment.
- Leave-type calendar-counting configuration fields and holiday-calendar source/maintenance.
- Leave partial-day/hourly rules, maximum duration, mandatory request fields, and behavior when leave types are deactivated.
- Payroll models/calculations; payroll policy remains undecided.
- UI integration or removal of preview data.

## Security requirements for the future persistence layer
- Use the authenticated CODEX identity mapped to the existing `app_users.firebase_uid`; do not create a second employee identity.
- Treat RLS as authoritative for Owner/Admin-assigned/Member-self row visibility.
- Generate attendance timestamps on the trusted database/server.
- Enforce Owner-only leave decisions on the backend.
- Never accept caller-supplied actor UID, role, assignment scope, or authoritative attendance timestamps.
- Keep correction originals and audit history immutable; approved corrections must be separate auditable actions.
- Keep leave balances absent from Member-facing contracts.
- A permission override may restrict an Admin's actions but must never widen their employee row scope.

## Verification status
- Domain and test source files were committed and fetched back from GitHub.
- The workflow for commit `008f8a3e90b3b8c8b56967f53ea6e1d2718a6027` completed successfully, including Flutter Analyze and Flutter tests.
- Subsequent calendar-date refactor commits were pushed after that run; their own CI runs must complete before claiming those latest changes pass.
- No SQL/RLS runtime tests have been run because no HR migration or database implementation exists yet.
