# CODEX Phase 68 — Employee Leave Management

**Branch:** `phase68/employee-leave-management`  
**Base:** `phase67/employee-hr-completion`  
**Status:** Initial implementation prepared; automated tests intentionally not run per user instruction.  
**Production database:** Phase 67 migrations applied to CODEX SYSTEM. Phase 68 migration remains branch-only.

## Goal

Add a controlled employee leave workflow on top of the existing CODEX identity, role, permission, attendance-shift, and audit foundations.

## Implemented in this phase branch

### 1. Leave types and balances
- Adds configurable leave-type records, initially seeded with annual, sick, and unpaid leave.
- Adds employee balances by leave type and entitlement period.
- Managers can add or update an employee's entitlement using the existing active employee directory.
- Balance reads are scoped to the employee or authorized leave managers.

### 2. Employee leave requests
- Employees can submit their own requests with leave type, start/end dates, and a reason.
- The database calculates requested working days from the employee's active assigned shift, not from a client-supplied day count.
- A request must fit within one active shift-assignment period.
- Past-starting requests, zero-working-day requests, requests longer than 180 calendar days, and overlapping pending/approved requests are rejected.
- Employees can cancel only their own pending requests.

### 3. Manager review and balance enforcement
- Authorized managers can approve or reject pending requests.
- Approval checks and locks the matching balance period before reserving used days.
- Requests that require a balance cannot be approved when the matching period or sufficient balance is missing.
- Unpaid leave does not consume a paid leave balance.
- Review transitions use guarded server-side RPC functions; request details cannot be edited after submission.

### 4. Access and navigation
- Adds `leave.view`, `leave.request`, `leave.view_all`, and `leave.manage` permissions.
- Members receive own-view/request defaults; Admin receives team-view/manage defaults; Owner retains the existing Owner bypass.
- Adds the `/leave` route, sidebar navigation, and an employee workspace shortcut.
- RLS remains authoritative; client navigation checks are only presentation hints.

### 5. Audit
- Reuses the existing CODEX audit writer for leave-request and leave-balance changes.

## Files added or changed

- `supabase/migrations/20261219190000_phase68_employee_leave_management.sql`
- `lib/features/leave/presentation/employee_leave_page.dart`
- `lib/core/router/app_router.dart`
- `lib/core/security/access_policy.dart`
- `lib/app/app_shell.dart`
- `lib/features/home/presentation/employee_workspace_page.dart`

## Explicitly out of scope for this first slice

- Automatic annual accrual or carry-over.
- Payroll integration or salary deductions.
- Medical certificate uploads and document storage.
- Public holidays calendar and custom weekend calendar.
- Partial-day/hourly leave.
- Automatic notifications or email delivery.
- Automatic application of approved leave to attendance schedule snapshots.

## Release gates

1. Review migration SQL and permission/RLS behavior.
2. Run Flutter analysis and tests only when the user authorizes testing.
3. Run SQL regression coverage on a disposable database only when separately authorized.
4. Verify Owner/Admin/Member and disabled-account behavior.
5. Verify Arabic/English layout and Web/Windows/Android.
6. Apply the Phase 68 migration to Production only after explicit approval.

## Change-control boundary

- No Phase 68 migration has been applied to CODEX SYSTEM Production.
- No tests were run.
- No PR was created, no merge to `main` was performed, and no Vercel deployment was initiated.
