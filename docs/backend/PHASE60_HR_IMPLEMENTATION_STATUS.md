# Phase 60 — HR Backend Implementation Status

**Branch:** `phase60/hr-backend`  
**Date:** 2026-11-30  
**Scope:** HR only; salary, payroll, payslips, deductions, overtime compensation, and annual leave balances are excluded.

## Implemented on the branch

- HR employee enrollment is a one-to-one profile marker attached to an existing CODEX Member login. Not every Member account is automatically an HR employee. Owner/Admin accounts are not HR employees.
- Owner-only employee enrollment and archival RPCs. Archival preserves login and HR history and revokes active Admin assignments with audit records.
- Owner-managed many-to-many Admin-to-employee assignments.
- Effective-dated weekly required-minute schedules; blank weekday target means rest day. No fixed shifts or clock start/end.
- Immutable database-timestamp attendance event stream with alternating check-in/check-out enforcement and multiple periods per day.
- Effective attendance view with Cairo display labels, cross-midnight elapsed duration, open periods, and 12-hour management-review flag.
- Auditable attendance correction requests and applied corrections. Member cannot read request status/details. Approval that breaks event order is rejected by the backend.
- Owner-managed unpaid leave types, full-day/hourly requests, mandatory reasons, serialized overlap validation, Owner-only review, and no employee cancellation API.
- Trusted deficit-notification RPC and idempotency log; open attendance periods are excluded from deficit alerts until a real checkout or approved correction closes them. The daily pg_cron job calls the database RPC directly and revisits historical scheduled dates so delayed closures are evaluated later. The separate service-role-only Edge Function exists but is not part of this scheduled path.
- Scoped read RPCs for all HR data. New HR tables/views have no direct client SELECT grants.
- Dart domain contracts, repository interface/implementation, Riverpod providers/actions, HR access-policy keys, and role-aware HR UI route.
- SQL regression suite authored but not executed; it covers Member-only employee enrollment, multiple Admin assignments, open-period alert deferral, and closed-period deficit idempotency.

## Files added/updated

- `supabase/migrations/202611280009_phase60_hr_schema_and_rpcs.sql`
- `supabase/tests/phase60_hr_regression.sql`
- `supabase/functions/hr-workday-alerts/index.ts`
- `lib/features/hr/domain/hr_records.dart`
- `lib/features/hr/data/hr_repository.dart`
- `lib/features/hr/data/supabase_hr_repository.dart`
- `lib/features/hr/presentation/hr_providers.dart`
- `lib/features/hr/presentation/hr_module_page.dart`
- `lib/core/security/access_policy.dart`
- `lib/features/workspace/presentation/workspace_module_page.dart`
- HR domain/access/workspace tests and Phase 60 design documents.

## Outstanding gates

1. No approved non-production Supabase database is available. The SQL migration and regression suite are not runtime-verified. **Do not apply to Production.**
2. Cairo check-in-date workday grouping is still a proposed default, not a separately confirmed policy.
3. Same-day schedule change currently means a new version effective on that Cairo date; that date's target uses the latest version.
4. Retention duration remains undecided; records are archived/retained and no purge job exists.
5. Employee self-editable profile fields remain undecided; none are exposed.
6. The Edge Function is not deployed and is not part of the scheduled path. When pg_cron already exists, the migration conditionally installs a daily 01:05 UTC job that calls the database RPC directly and revisits prior scheduled dates; until the migration is applied to an approved database, no scheduler is active.
7. In-app notification writes exist, but push delivery and downstream retries are unverified. Open periods are deliberately not treated as zero-duration completed days; their deficit notification is deferred until closure.
8. Full app builds, device acceptance, database RLS/concurrency tests, and end-to-end UI checks remain outstanding.

## Safety boundary

All changes are confined to `phase60/hr-backend`. No merge to `main`, Production Supabase mutation, secret change, or production deployment has been performed.

## CRM customer editing boundary

Member customer editing remains governed by the existing CODEX permission `clients.update_assigned`, which is scoped to clients assigned to that employee. No new broad `customers.edit` permission was introduced, and HR permissions do not widen CRM customer visibility.


### Attendance correction revision path

- Review outcomes are `approved`, `rejected`, or `revision_requested`.
- If an approval would break the alternating event timeline, the backend rejects that approval without changing the request or original event.
- The reviewer can then choose `revision_requested`; this closes the old request without applying a correction, records the mandatory reason in the audit trail, and sends the employee a generic notification to submit a corrected request.
- The employee still cannot read the old request, status, or reviewer reason. A new request is a separate record.


- All direct table and view privileges are revoked from `PUBLIC`, `anon`, and `authenticated`; the UI uses the trusted RPC boundary only. The deficit idempotency log is service-role-only. SQL regression now asserts that neither client role has direct SELECT/INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER privileges on any HR table or view.
