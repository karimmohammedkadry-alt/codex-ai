# CODEX Attendance Shifts — Design and Implementation Gate

**Status:** Architecture/design only. No migration or Production change has been made.
**Branch:** `audit/migration-reconciliation-2026-12-15`
**Scope:** Shift scheduling, attendance calculations and reporting in the existing Attendance module. Leave Management is explicitly excluded.

## 1. Current verified baseline

The existing `employee_attendance` records contain the employee identity, Cairo business date, check-in/out timestamps, status, notes, source and audit timestamps. The current Flutter page supports self check-in/out, manager correction, a recent activity list, a current-month summary and Excel export.

The current model does not provide a verified shift definition, employee-to-shift effective assignment, weekly working-day schedule, grace period, configured breaks, or a persisted scheduled start/end snapshot. The current monthly duration is elapsed check-in-to-check-out time and does not deduct breaks. Late/absent counts currently count only rows explicitly carrying those statuses; missing attendance is not treated as absence.

The self-check-in guard validates the business date using the database's `Africa/Cairo` timezone. The Flutter page derives its date and month boundaries from device-local time, which can disagree when the device timezone is wrong or the employee is travelling.

## 2. Product behavior

### Employee
- See today's assigned shift, scheduled start/end, grace period and attendance state.
- Check in and out through the existing server-validated flow.
- See actual arrival, recorded departure, late minutes and net worked time only when those values can be calculated reliably.
- See a clear message when no shift is assigned or the day is not scheduled.
- Never be allowed to self-edit a shift, grace period, scheduled time, lateness, or another employee's attendance.

### Owner / authorized attendance manager
- Create and edit shift definitions.
- Assign a shift to an employee for a bounded effective period.
- Define working days, start/end times, grace minutes and unpaid break intervals.
- Preview the impact of schedule changes before saving.
- Correct attendance only through the existing manager-authorized path, with an audit reason.
- Review and export a date range with scheduled, present, late, absent-pending and finalized absence distinctions.

No Leave Management screens, requests, balances, accruals or leave approval workflows are part of this feature.

## 3. Proposed data model — subject to schema inventory

The exact account/tenant key, identity foreign-key strategy, permission-key naming and audit conventions must be copied from the current schema before any SQL is authored. Do not invent an `account_id` or change the existing `employee_uid` mapping without verifying the live schema.

### A. Shift definitions

Proposed `attendance_shifts`:
- UUID primary key.
- Existing CODEX tenant/account scope (exact column to be confirmed).
- Name and optional description.
- Local start time and local end time.
- ISO weekday set (1=Monday through 7=Sunday).
- Grace period in whole minutes, non-negative and bounded.
- Break rules as normalized child rows, each with start/end local time and paid/unpaid flag; avoid opaque JSON if rows need independent validation.
- IANA timezone, initially `Africa/Cairo`; do not store a fixed UTC offset.
- Active flag, created/updated actor and timestamps.

A shift may cross midnight. End time less than or equal to start time must be interpreted as next-day only when the product explicitly permits overnight shifts; otherwise reject it. The chosen rule must be consistent in UI, SQL and tests.

### B. Effective employee assignments

Proposed `attendance_shift_assignments`:
- Existing tenant/account scope.
- Employee identity using the verified existing UID relation.
- Shift foreign key.
- Effective start date inclusive and effective end date inclusive/nullable.
- Created/updated actor and timestamps.

Prevent overlapping effective assignments for the same employee within the same tenant. Historical assignments must remain queryable. A schedule change must not silently rewrite a finalized historical attendance calculation.

### C. Daily schedule snapshot

Before calculating attendance, materialize or deterministically create a per-employee, per-Cairo-work-date schedule snapshot. Proposed fields:
- Employee identity, work date, source assignment and shift reference.
- Scheduled start and end instants in UTC, plus the original local date/time and timezone used to calculate them.
- Grace minutes and a snapshot of the applicable break rules.
- State such as scheduled, present, absence_pending, absent_finalized, excused or non_working_day (exact enum/check constraint to be agreed).
- Snapshot creation/finalization timestamps and actor where applicable.

Unique constraint: one schedule snapshot per employee and business date. Reassigning a shift affects only future unfinalized dates; finalized history remains immutable except through an audited correction process.

This daily snapshot is the source of truth for expected work. Do not infer absence merely because an attendance row is missing.

## 4. Calculation rules

1. All work dates and local shift times use the IANA timezone `Africa/Cairo`, converted with timezone-aware server logic. Never hardcode UTC+2.
2. Arrival is late only when actual check-in is later than scheduled start plus grace. Define the boundary precisely: exactly at the grace cutoff is on time; one second after is late.
3. Late minutes are the whole elapsed minutes after the grace cutoff, rounded down. Keep raw timestamps for audit and display.
4. Early arrival does not move the scheduled start or create overtime automatically.
5. Net worked time is the sum of valid work intervals minus only configured unpaid breaks that overlap those intervals. Do not blindly subtract the full break duration if the employee checks out before or after it.
6. Multiple check-in/out sessions per day are not supported by the current UI. Do not add them implicitly; decide whether one interval/day remains the product rule or design a session child table.
7. Open attendance sessions do not produce finalized daily worked-hours totals.
8. Overtime, flexible shifts, rotating rosters, overnight shift premiums and payroll exports are out of scope until explicitly specified.

## 5. Absence finalization

- A scheduled day without a check-in remains `absence_pending` until its shift end plus a configurable finalization buffer.
- A scheduled day with a valid attendance record becomes present/late according to server calculations.
- A non-working day does not create an absence.
- Finalizing an absence must be an explicit server-side job or manager action with idempotency and audit logging.
- A later correction must preserve the prior state in an audit trail.
- No absence should be created from a partial or permission-filtered client-side query.
- This is attendance reconciliation only; it is not a leave request or leave entitlement system.

## 6. Security and permissions

Reuse the existing CODEX active-account helpers and RLS patterns. Re-inventory the exact helper signatures and permission catalog before implementation.

Expected policy boundaries:
- Employee can read their own shift assignment and own schedule snapshots.
- Employee can create their own check-in through the existing guarded flow, but cannot choose or modify schedule fields.
- Attendance manager can manage shifts/assignments and view the team only when the existing permission grants it.
- Only a server-side trusted function/job can finalize absences or calculate authoritative late/net-minute values.
- Direct client writes to calculated/snapshot fields must be rejected by grants, RLS and triggers/RPC validation as appropriate.
- Every manager correction records actor, timestamp and reason.
- Do not grant broad table access or blanket-revoke unrelated SECURITY DEFINER functions.

## 7. Reporting

The attendance report should accept a date range and explicit employee scope permitted by RLS, and show:
- Scheduled days.
- Present days.
- Late days and total late minutes.
- Pending absence count.
- Finalized absence count.
- Completed net worked hours.
- Open sessions separately.

Reports must disclose incomplete periods and pending absence finalization. Export must use the same server-authorized filters as the on-screen report, log the export, and avoid presenting a 60-row activity sample as a full report.

## 8. Migration and rollout plan

1. Re-read live schema definitions, foreign keys, RLS policies, triggers, grants, active-account helpers, existing status values and unique constraints. Confirm the exact tenant scope.
2. Finalize product rules for overnight shifts, one or multiple sessions per day, absence finalization buffer and break handling.
3. Write a forward-only migration for shift definitions, effective assignments, schedule snapshots and server calculation functions.
4. Add RLS/grants and immutable-history protections.
5. Add SQL tests for tenant isolation, overlapping assignments, DST transitions, grace cutoff, break overlap, overnight boundaries, duplicate check-in, pending/finalized absence, manager corrections and idempotent finalization.
6. Run migration and tests against a disposable PostgreSQL/Supabase environment first. The current Supabase Free project is not a test environment; do not apply this migration to Production.
7. Add Flutter management UI and employee shift card only after the schema contract and RPCs are stable.
8. Pilot with a small set of test employees and reconcile reports against hand-calculated cases before enabling automatic absence finalization.

## 9. Acceptance criteria

- A Member sees only their own shift and attendance data by default.
- Owner/authorized manager can assign shifts without overlapping effective periods.
- Date/time behavior is identical on devices configured for different timezones.
- Late calculation is server-authoritative and exactly matches the documented grace boundary.
- Net hours deduct only applicable unpaid break overlap.
- Missing attendance is never counted as finalized absence before the configured cutoff.
- Schedule edits do not rewrite historical finalized calculations.
- Tenant isolation and disabled/unmapped account behavior pass SQL tests.
- Export totals match the on-screen report for the same filter.
- No Leave Management capability is introduced.

## 10. Explicit non-actions

This document does not create tables, functions, triggers, policies, permissions or Flutter screens. It does not change Supabase settings, data, migration history, Storage, Social, or Production deployment. Implementation is blocked until the schema inventory and product rules above are confirmed and a disposable test database is available.
