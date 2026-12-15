# CODEX Employee Workspace — Mobile-First Architecture

**Status:** First UI slice implemented on the review branch; device/build verification remains pending  
**Branch:** `audit/migration-reconciliation-2026-12-15`  
**Scope:** Existing Flutter application and existing CODEX identity/backend. No duplicate employee app, account system, or parallel data model. Leave Management and Social are excluded.

## 1. Current state observed

- CODEX already has a Flutter application with Android build workflow; this is the natural mobile delivery surface.
- The application already contains task, attendance, employee target, knowledge, notification, chat and profile features.
- `HomePage` is a general workspace dashboard. It loads client, task and CRM metrics only when the current access policy allows the corresponding permissions, and it exposes finance panels only to finance-authorized users.
- `AppShell` already groups employee-facing destinations such as chat, attendance and targets, but the navigation is a general company workspace rather than a focused employee home.
- Authentication, active-account mapping, RLS and per-user permission overrides already exist and must remain the only source of identity and authorization.

The gap is therefore not a missing second mobile application. It is a focused, role-aware employee experience inside the existing Flutter app.

## 2. Product objective

Give a Member a fast mobile workspace that answers four questions immediately:

1. What do I need to do today?
2. What is my attendance status?
3. What progress or target update needs my attention?
4. What message, notification, article or approval should I review?

The employee workspace must not expose client lists, financial figures, team-wide reports, user administration or manager-only records unless the user's explicit permissions allow those modules.

## 3. Proposed employee home

### Header
- CODEX identity, localized greeting and current account/user display name.
- Notification indicator from the existing notification system.
- Clear connectivity/sync status when offline support is introduced.
- No owner/company financial KPIs on the default Member home.

### Today card
- Today's tasks assigned to the current employee, ordered by due date and priority.
- Status, due time and project label only when the employee can read the project.
- Quick actions use the existing task update flow and permission checks.
- Overdue indicators must use a consistent business timezone and not trust device time for authorization.

### Attendance card
- Current Cairo business date and check-in/check-out state.
- Check-in and check-out call the existing attendance path.
- Server time and active-account validation remain authoritative.
- Show clear rejected/duplicate/already-checked-out states.
- Do not allow offline check-in to be queued as if it were a valid timestamp; the current database guard expects a near-current server time.

### Targets and progress
- Show only the employee's own targets and updates, unless a team-view permission is present.
- Submit progress through the existing `employee_target_updates` review lifecycle.
- Display pending/approved/rejected state and reviewer note.
- Do not optimistically treat a pending update as approved actual progress.

### Knowledge and notifications
- Surface published team-visible articles and articles the user is authorized to read.
- Show due-for-review information only to users with the relevant management capability.
- Reuse existing notifications and chat; do not create duplicate inbox tables.

### Approvals
- When the generic workflow engine is implemented, show assigned requests in the employee workspace.
- Until then, expose existing target/AI review paths only where their current permissions allow them.
- Never show an approval action merely because a button is present; the server must validate reviewer assignment and module permission.

## 4. Navigation proposal

Use a compact mobile bottom navigation with a small number of destinations:
- الرئيسية — employee home.
- مهامي — existing tasks page, filtered to the current employee where appropriate.
- الحضور — existing attendance page with self-service focus.
- أهدافي — existing target page with own-target focus.
- المزيد — knowledge, notifications, chat, profile and other allowed pages.

The manager/admin experience should retain its current navigation and module access. The same routes can render role-aware content; avoid forking the application into separate employee and manager codebases.

## 5. Permission and data rules

- Use the existing access policy for route visibility and module-level actions.
- Use RLS as the final row-level boundary; UI filters are not security.
- Do not infer employee identity from a user-editable profile field. Use the existing active mapped identity.
- A Member's default queries should be narrow and scoped to their own UID.
- Manager/team views require explicit existing permissions.
- Finance, user administration, CRM/client data and audit data remain hidden unless separately granted.
- Disabled or unmapped accounts must not receive cached private data after sign-out or account switch.

## 6. Offline behavior

Offline support must distinguish safe cached reads from actions that need server validation.

Safe initial scope:
- Cache a limited, permission-scoped snapshot of assigned tasks, own targets, published knowledge and recent notifications.
- Mark cached data with its last successful sync time.
- Clear account-scoped cache on sign-out, account switch or loss of active status.

Actions that should remain online until idempotent server support exists:
- Attendance check-in/out, because the server enforces near-current timestamps and Cairo work date.
- Approval/rejection and target review decisions.
- Financial or permission-changing operations.
- Task mutations that lack a verified idempotency/version-conflict contract.

Queued offline actions, if later introduced, must carry an idempotency key, actor, original client time, server receipt time and conflict result. They must never be silently replayed as successful.

## 7. Accessibility, localization and performance

- Arabic RTL and English LTR using the existing localization conventions.
- Large touch targets, clear status labels and readable contrast.
- Avoid loading manager-wide datasets on the employee landing screen.
- Fetch only the visible user's relevant rows; paginate long task/article lists.
- Skeleton, empty, offline, stale-data, retry and permission-denied states.
- Test narrow Android screens and tablet/desktop layouts without changing CODEX brand identity.

## 8. Implementation phases

1. **Permission and route inventory:** map existing employee routes, permission keys, query providers and RLS policies.
2. **Employee home shell:** role-aware home and mobile navigation; reuse existing providers.
3. **Self-service views:** assigned tasks, own attendance, own targets, knowledge and notifications.
4. **Server consistency:** align business date/timezone, task update idempotency and stale-write handling.
5. **Offline read cache:** account-scoped cache and explicit stale/offline UI.
6. **Workflow inbox:** integrate only after the generic approval engine is implemented and tested.
7. **Device verification:** Android build, screen-size/accessibility checks, Member/Admin/Owner and disabled-account tests.

## 9. Required tests

- Member sees only own tasks, attendance and targets by default.
- Explicit manager permissions enable only the corresponding team views.
- Disabled/unmapped account cannot load private data or reuse stale cached content.
- Route hiding does not replace RLS checks.
- Attendance uses server-authoritative Cairo date/time and cannot be queued offline.
- Pending target updates do not change approved actual progress.
- Notifications and chat do not duplicate existing records.
- Role switching and account switching clear sensitive state.
- Arabic/English direction and small-screen navigation remain correct.

## 10. Implementation status and permission ownership

The first UI slice is now implemented on the review branch:
- `/home` routes authenticated `Member` accounts to `EmployeeWorkspacePage`; `Owner` and `Admin` retain the existing management dashboard.
- The employee landing page reuses the existing task provider and displays only tasks assigned to the signed-in UID in its personal task preview.
- Employee destinations are shown only when the current `AccessPolicy` allows the corresponding existing route. The Owner controls each employee's access through the existing per-user permission overrides in the user/permission administration flow; no parallel permission model or duplicate permission keys were introduced.
- Existing router authorization and Supabase RLS remain the enforcement boundary. Hiding a card is not treated as security.
- Refresh reloads the task provider and permission policy. No offline action queue or cached private data was added.

**Not yet verified:** Flutter analyze/test, Android build, narrow-screen device behavior, Arabic/English direction, and live Member/disabled-account behavior. This branch change does not alter Production Supabase, create schema, change the Social module, or deploy Production.

The initial default is now settled: Members land in the employee workspace; Owner/Admin keep the management dashboard. An Admin/Member mode switch is not added in this slice. If a user has dual responsibilities, the Owner can grant the necessary module permissions; a dedicated mode switch can be considered later without duplicating identity or authorization.
