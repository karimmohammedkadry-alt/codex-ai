# Phase 60.4 — HR Domain Models & Repository Contracts

## Status
Initial contract groundwork started on `phase60/hr-backend`. This is a client/domain contract layer only. No HR SQL migration, Supabase repository implementation, database write, or production change has been made.

## Implemented contracts

### Attendance
- `AttendanceEvent` models a persisted event with employee UID, event type, and trusted UTC timestamp.
- `AttendanceCorrectionCommand` captures the employee's requested correction values and mandatory reason. Requested values are not authoritative event timestamps.
- `AttendanceCorrectionReview` models the management decision and mandatory rationale.
- `HrRepository.recordAttendanceEvent` accepts only the event type; the backend must generate the timestamp.
- `HrRepository.submitAttendanceCorrection` returns an acknowledgement string only. It must not expose later request status/details to the employee.
- Management attendance reads and correction review remain subject to Owner/Admin assignment scope and effective permissions.

### Leave
- `LeaveType` models Owner-managed type definitions. The current contract deliberately has no paid/unpaid switch because all leave types are approved as unpaid.
- `LeaveRequestCommand` captures a type, inclusive calendar date range, and reason. This is an initial minimal command; final required fields and partial-day behavior remain undecided.
- `LeaveSubmissionReceipt` exposes only a submission reference to the employee.
- `LeaveRequestRecord` models the employee's own history without introducing balance fields.
- `LeaveRequestReview` models the Owner's decision and rationale.
- Repository contracts expose no cancellation operation, no Member balance query, and no Admin leave-approval operation.
- `leaveDateRangesOverlap` compares inclusive calendar dates but intentionally does not decide which request lifecycle states block a new request. That state rule remains open.

## Explicitly not implemented yet
- Supabase data access implementation.
- SQL tables, indexes, constraints, triggers, RPCs, grants, or RLS policies.
- Permission catalogue additions.
- Attendance sequence enforcement, trusted timestamp generation, timezone serialization, correction side effects, and duration aggregation.
- Leave request overlap enforcement at the database boundary and lifecycle-state treatment.
- Leave type calendar-counting configuration fields; Owner-level per-type configuration is approved, but exact options and holiday-calendar maintenance are not.
- Payroll models/calculations; payroll policy is still undecided.
- UI integration or removal of preview data.

## Security requirements for the future persistence layer
- Use the authenticated CODEX identity mapped to the existing `app_users.firebase_uid`; do not create a second employee identity.
- Treat RLS as authoritative for Owner/Admin-assigned/Member-self row visibility.
- Generate attendance timestamps on the trusted database/server.
- Enforce Owner-only leave decisions on the backend, not only in UI.
- Never accept caller-supplied actor UID, role, assignment scope, or authoritative attendance timestamps.
- Keep correction originals and audit history immutable; approved corrections must be separate auditable actions.
- Keep leave balances absent from Member-facing contracts.

## Verification status
- Source files were committed and fetched back from GitHub to verify the expected content.
- Flutter analyzer and tests have **not** been run in this environment; no test pass is claimed.
- The existing Flutter validation workflow did not include `phase60/hr-backend` in its push branch filters when inspected. CI wiring is being corrected separately.
