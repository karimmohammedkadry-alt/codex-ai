# CODEX Phase 67 — Employee & HR System Completion

**Branch:** `phase67/employee-hr-completion`  
**Base:** `phase66/stability-ci-cd-verification`  
**Status:** Implementation branch prepared; local Flutter analysis and isolated-database regression tests are not yet executed.  
**Production status:** No Phase 67 migration from this branch has been applied to Production.

## Goal

Complete the existing employee and HR experience without creating a second identity, permissions, attendance, department, or project-contribution system.

## Existing foundations retained

- `app_users.firebase_uid` remains the identity key and stores Supabase Auth UID values as text.
- Owner/Admin/Member roles and per-user permission overrides remain the authorization model.
- Department defaults continue to use Sales, Marketing, and Social through `department_permissions`.
- Existing employee management UI continues to assign departments and manage per-user overrides.
- Existing project membership and contribution UI continues to use `project_member_contributions` and the validated `set_project_member_contributions` RPC.
- Existing employee workspace remains the Member landing page; Owner/Admin keep the management dashboard.
- Existing attendance check-in/out and export flows remain in place.

## Phase 67 implementation in this branch

### 1. Employee workspace

- Added a dedicated employee destination for the personal shift schedule.
- Kept navigation filtered through the existing `AccessPolicy`; RLS remains authoritative.
- Existing task, attendance, targets, notifications, chat, knowledge, and profile destinations remain intact.

### 2. Shift management and schedule

- Added `AttendanceShiftsPage` with schedule, shifts, and employee-assignment tabs.
- Authorized attendance managers can create/edit/activate/deactivate shifts.
- Shift configuration supports start/end time, working weekdays, grace minutes, and the fixed `Africa/Cairo` timezone.
- Overnight shifts remain rejected, matching the one-attendance-row-per-work-date model.
- Authorized managers can assign active shifts to employees for effective date ranges.
- Employee views are restricted by existing RLS to their own assignment/schedule unless their permissions allow team visibility.
- Added route and navigation entry at `/attendance/shifts`.

### 3. Server-generated daily schedule snapshots

Migration:
- `20261219180000_phase67_generate_attendance_schedule_days.sql`

Adds `public.codex_cairo_business_date()` as the authoritative business-date source for the app, plus `public.generate_attendance_schedule_days(uuid,date,date)`:
- Requires an active CODEX account and `attendance.manage`.
- Validates the assignment and effective date range.
- Limits one generation request to at most 91 calendar days.
- Generates only the shift's configured working weekdays.
- Relies on the existing snapshot trigger to copy scheduled instants, grace, shift and assignment identifiers.
- Is idempotent through the unique employee/work-date key.
- Includes a guarded assignment-close RPC that shortens an assignment, refuses closure across attended/reviewed days, and removes only unreviewed future schedule placeholders beyond the new end date.
- Does not modify historical snapshots.

### 4. Attendance metrics and absence review

Migrations:
- `20261219180100_phase67_attendance_schedule_metrics.sql`
- `20261219180200_phase67_hr_audit_trails.sql`

Adds:
- `late_minutes`: elapsed whole minutes after the scheduled start plus grace.
- `worked_minutes`: elapsed whole minutes between check-in and check-out; null until checkout exists.

A trusted server-side trigger synchronizes schedule status and calculated metrics when attendance is recorded or updated, and backfills the metrics if the schedule snapshot is created after attendance.

Absence workflow:
- Manager moves a past scheduled day with no attendance to `absence_pending`, with a required reason.
- Manager explicitly approves it as `absent_finalized`.
- The database requires the pending-review transition, a reason, a past Cairo work date, and no attendance record before final approval.
- Finalization records actor and timestamp through the existing snapshot trigger.
- Shift definitions, assignment changes, and schedule status/metric updates are recorded through the existing CODEX audit log writer.
- Database validation rejects current/future dates, attendance-backed absences, missing reasons, and skipping the pending-review state.
- There is no automatic absence job or silent absence finalization.

## Explicitly out of scope

- Leave requests, balances, accrual, or leave approvals.
- Payroll, overtime, flexible shifts, overnight shifts, or break deductions.
- Multiple check-in/out sessions per employee/day.
- Automatic absence finalization.
- Multi-tenant/account identifiers; the current `app_users` schema has no tenant key.
- Social module changes.

## Regression assets

- `supabase/tests/employee_departments_project_contributions.sql` (existing department defaults, per-user overrides, and project-share validation)
- `supabase/tests/phase67_attendance_schedule_generator.sql`
- `supabase/tests/phase67_attendance_metrics.sql`
- `supabase/tests/phase67_absence_review.sql`

All four scripts are explicitly for an isolated/disposable Supabase database and end with rollback. They must not be run against Production.

## Release gates still required

1. Run `flutter analyze` and the relevant Flutter tests on this exact branch.
2. Run all four SQL regression scripts on an approved disposable Supabase project after applying the branch migrations there.
3. Exercise Owner, Admin, Member, and disabled-account behavior against RLS.
4. Verify narrow layouts, Arabic/English direction, Web, Windows, and Android.
5. Review all three Phase 67 migrations before separately approving any Production application.

## Change-control boundary

This branch is not merged. No Production migration was applied, no Vercel deployment was initiated, and no Production data was changed as part of Phase 67 implementation.
