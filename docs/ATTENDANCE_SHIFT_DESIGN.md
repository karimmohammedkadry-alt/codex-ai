# CODEX Attendance Shifts — Design and Implementation Gate

**Status:** Database foundation applied and regression-tested on the connected Supabase project. Flutter integration and authoritative absence finalization remain pending.
**Branch:** `audit/migration-reconciliation-2026-12-15`
**Scope:** Shift scheduling, attendance calculations and reporting in the existing Attendance module. Leave Management is explicitly excluded.

## Implementation status (2026-12-15 follow-up)\n\nApplied migrations: `fix_invoice_payment_integrity`, `guard_self_attendance_checkin`, and `create_attendance_shift_tables`. The first two were previously pending; the third creates `attendance_shifts`, `attendance_shift_assignments`, and `attendance_schedule_days`. All three tables have RLS enabled, authenticated grants are constrained by policies, and manager-only writes are enforced through `attendance.manage`.\n\nThe shift schema supports Africa/Cairo local time, Monday-Friday by default, grace minutes, effective employee assignments, overlap prevention with per-employee transaction locks, and immutable daily schedule snapshots of scheduled instants and grace. Overnight shifts are rejected. No break deduction, overtime, automatic absence job, or Leave Management capability is included.\n\nRegression checks passed on the connected database inside rollback transactions: invoice payment integrity; self-check-in rejection cases under a synthetic Member identity; shift assignment overlap rejection; schedule snapshot derivation; Member read access to own schedule; Member denial when creating shifts. A verification query confirmed all synthetic users, clients, invoices, shifts, assignments, and schedule rows were rolled back (zero remaining). One initial finance test exposed an incorrect test expectation for the protected-delete trigger; the test was corrected to expect `foreign_key_violation`, then passed.\n\nThe schema is live, but the Flutter UI does not yet create shifts or display the new daily schedule snapshots. Absence status changes are manager-controlled; no automatic finalizer is deployed.\n\n## 1. Current verified baseline

The existing `employee_attendance` table contains:
- `id` UUID primary key.
- `employee_uid` and `created_by_uid` text foreign keys to `app_users.firebase_uid`.
- `work_date` date, defaulted using `Africa/Cairo`.
- `check_in_at` timestamptz, `check_out_at` nullable timestamptz.
- `status`, `source`, nullable `notes`, and audit timestamps.
- A check constraint requiring checkout to be after check-in.
- A unique index on `(employee_uid, work_date)`, so the live model permits one attendance row per employee per work date.

The `firebase_uid` column name is legacy: the live table comment and prior auth mapping audit confirm it stores Supabase `auth.uid()` as text. The identity foreign-key target is `app_users(firebase_uid)`. Do not rename it as part of this feature.

The live `app_users` schema has no tenant/account identifier column. Do not add or assume `account_id` / `tenant_id` in the attendance feature. Reuse the current active-account and per-user permission model, and confirm any future multi-company data-scope requirement separately before introducing a tenant key.

Live attendance permissions currently include:
- `attendance.manage`
- `attendance.view`
- `attendance.view_all`

Live RLS policies:
- SELECT: active account and either `attendance.view_all` or own `employee_uid`.
- INSERT: active account and own employee/creator UID, or `attendance.manage`.
- UPDATE: active account and own row, or `attendance.manage`.
- DELETE: `attendance.manage`.

Live triggers currently include the audit trigger and `employee_attendance_guard_self_update`. The branch-only migration `20261215150000_guard_self_checkin.sql` adds the self-insert guard, but this trigger is **not present in the live Production schema** because that migration has not been applied. Do not describe it as active in Production.

The current Flutter page supports self check-in/out, manager correction, a recent activity list, a current-month summary and Excel export. It derives date/month boundaries from device-local time, while the database uses the Cairo business date; this mismatch must be corrected before shift reporting is treated as authoritative.

No shift definitions, effective employee shift assignments, weekly work schedule, grace period, configured break rules, or persisted scheduled start/end snapshots were found in the live schema.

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
- Review and export a date range with scheduled, present, late, absence-pending and finalized-absence distinctions.

No Leave Management screens, requests, balances, accruals or leave approval workflows are part of this feature.

## 3. Proposed data model

Use the verified `app_users.firebase_uid` identity relation. Do not add an unverified tenant/account column. Because the current app supports one attendance interval per employee/day, keep the first release compatible with that model rather than silently introducing multiple sessions.

### A. Shift definitions

Proposed `attendance_shifts`:
- UUID primary key.
- Name and optional description.
- Local start time and local end time.
- ISO weekday set (1=Monday through 7=Sunday).
- Grace period in whole minutes, non-negative and bounded.
- IANA timezone, initially `Africa/Cairo`; do not store a fixed UTC offset.
- Active flag, created/updated actor and timestamps.

Break rules should be normalized child rows, each with start/end local time and paid/unpaid flag, if the product confirms that breaks are fixed schedule intervals. Do not store opaque JSON when individual break rules need independent validation.

A shift may cross midnight only if overnight shifts are explicitly approved. Until then, reject end time less than or equal to start time. This avoids ambiguity with the current Cairo work-date and one-row-per-day attendance model.

### B. Effective employee assignments

Proposed `attendance_shift_assignments`:
- Employee UID referencing `app_users(firebase_uid)`.
- Shift foreign key.
- Effective start date inclusive and effective end date inclusive/nullable.
- Created/updated actor and timestamps.

Prevent overlapping effective assignments for the same employee. Historical assignments must remain queryable. A schedule change must not silently rewrite a finalized historical attendance calculation.

### C. Daily schedule snapshot

Create or deterministically materialize one per-employee, per-Cairo-work-date schedule snapshot:
- Employee identity, work date, source assignment and shift reference.
- Scheduled start and end instants in UTC, plus original local date/time and timezone.
- Grace minutes and a snapshot of applicable break rules.
- State such as scheduled, present, absence_pending, absent_finalized, excused or non_working_day.
- Snapshot creation/finalization timestamps and actor where applicable.

Unique constraint: one schedule snapshot per employee and business date. Reassigning a shift affects only future unfinalized dates; finalized history remains immutable except through an audited correction process.

This daily snapshot is the source of truth for expected work. Do not infer absence merely because an attendance row is missing.

## 4. Calculation rules

1. All work dates and local shift times use IANA timezone `Africa/Cairo`, converted with timezone-aware server logic. Never hardcode UTC+2.
2. Arrival is late only when actual check-in is later than scheduled start plus grace. Exactly at the grace cutoff is on time; one second after is late.
3. Late minutes are whole elapsed minutes after the grace cutoff, rounded down. Keep raw timestamps for audit and display.
4. Early arrival does not move the scheduled start or create overtime automatically.
5. Net worked time subtracts only configured unpaid break overlap. Do not blindly subtract the full break duration if check-in/out do not cover it.
6. One check-in/out interval per employee/work date is the initial supported model, matching the live unique constraint. Any future multiple-session feature requires an explicit data-model migration and UI change.
7. Open attendance sessions do not produce finalized daily worked-hours totals.
8. Overtime, flexible shifts, rotating rosters, overnight shift premiums and payroll exports remain out of scope until approved.

## 5. Absence finalization

- A scheduled day without a check-in remains `absence_pending` until shift end plus a configurable finalization buffer.
- A scheduled day with a valid attendance record becomes present/late according to server calculations.
- A non-working day does not create an absence.
- Finalizing an absence must be an explicit server-side job or manager action with idempotency and audit logging.
- A later correction must preserve the prior state in an audit trail.
- No absence should be created from a partial or permission-filtered client-side query.
- The finalization buffer and whether absence finalization is automatic or manager-confirmed are still product decisions; do not enable automatic finalization until decided and tested.
- This is attendance reconciliation only; it is not a leave request or leave entitlement system.

## 6. Security and permissions

Reuse the existing CODEX active-account helpers and RLS patterns.
- Employee can read their own shift assignment and own schedule snapshots.
- Employee can create their own check-in through the guarded flow, but cannot choose or modify schedule fields.
- Attendance manager can manage shifts/assignments and view the team only when existing permission grants it.
- Only a server-side trusted function/job can finalize absences or calculate authoritative late/net-minute values.
- Direct client writes to calculated/snapshot fields must be rejected by grants, RLS and triggers/RPC validation as appropriate.
- Every manager correction records actor, timestamp and reason.
- Do not grant broad table access or blanket-revoke unrelated SECURITY DEFINER functions.

New permission keys, if needed, must be reviewed against the current Owner/Admin/Member override model before migration. Do not assume `attendance.manage` alone is the desired authority for schedule configuration without explicit product confirmation.

## 7. Reporting

The attendance report should accept a date range and employee scope permitted by RLS, and show:
- Scheduled days.
- Present days.
- Late days and total late minutes.
- Pending absence count.
- Finalized absence count.
- Completed net worked hours.
- Open sessions separately.

Reports must disclose incomplete periods and pending absence finalization. Export must use the same server-authorized filters as the on-screen report, log the export, and avoid presenting a 60-row activity sample as a full report.

## 8. Migration and rollout plan

1. Live schema, foreign keys, RLS policies, triggers, indexes, permissions and identity relation have now been inspected read-only.
2. Confirm the remaining product rules: overnight shifts (currently excluded by safe default), fixed vs flexible break rules, absence finalization buffer, and automatic vs manager-confirmed absence finalization.
3. Write a forward-only migration for shift definitions, effective assignments, schedule snapshots and server calculation functions only after those rules are fixed.
4. Add RLS/grants and immutable-history protections.
5. Add SQL tests for active/disabled/unmapped users, assignment overlap, DST transitions, grace cutoff, break overlap, overnight rejection, duplicate check-in, pending/finalized absence, manager corrections and idempotent finalization.
6. Run migration and tests against a disposable PostgreSQL/Supabase environment first. The current Supabase Free project is not a test environment; do not apply this migration to Production.
7. Add Flutter management UI and employee shift card only after the schema contract and RPCs are stable.
8. Pilot with test employees and reconcile reports against hand-calculated cases before enabling automatic absence finalization.

## 9. Acceptance criteria

- A Member sees only their own shift and attendance data by default.
- Owner/authorized manager can assign shifts without overlapping effective periods.
- Date/time behavior is identical on devices configured for different timezones.
- Late calculation is server-authoritative and exactly matches the documented grace boundary.
- Net hours deduct only applicable unpaid break overlap.
- Missing attendance is never counted as finalized absence before the configured cutoff.
- Schedule edits do not rewrite historical finalized calculations.
- Disabled/unmapped account behavior passes SQL tests.
- Export totals match the on-screen report for the same filter.
- No Leave Management capability is introduced.

## 10. Explicit non-actions

This document records verified live metadata and design only. It does not create tables, functions, triggers, policies, permissions or Flutter screens. It does not change Supabase settings, data, migration history, Storage, Social, or Production deployment.
