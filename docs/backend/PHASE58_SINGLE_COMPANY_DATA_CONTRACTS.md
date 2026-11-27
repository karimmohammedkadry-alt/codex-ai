# Phase 58 — Single-Company Shared Data Contracts

## Decision recorded
CODEX is designed as a **single-company system** for this release. All business records belong to the one CODEX company workspace. There is no tenant selector, tenant membership model, or per-row `company_id` in this architecture phase.

This does not mean every employee can see every record. Owner/Admin/Member roles, per-user permission overrides, assignment scope, and PostgreSQL RLS continue to control access within the company.

## Scope of this phase
- Establish shared pagination and sorting contracts for future repositories.
- Record canonical data and persistence conventions.
- Audit current schema assumptions and identify gaps before module-specific migrations.
- Keep the existing production schema untouched.

## Shared Flutter data contract
Added `lib/core/data/page_query.dart`:
- Zero-based page indexes.
- Default page size 25; allowed range 1–100.
- Optional sort field restricted to a simple snake_case column identifier (never a raw SQL expression).
- Explicit ascending/descending direction.
- A page result includes an immutable item list, total count, page count, and navigation flags.
- Repositories must use a deterministic order when paging mutable tables; append a unique tie-breaker such as `id` to avoid unstable page boundaries.

This contract is additive. Existing repository signatures remain unchanged in this phase, so no existing screens or data flows are broken.

## Canonical persistence conventions

| Concern | Contract |
|---|---|
| Company scope | One CODEX company workspace; no tenant_id/company_id on every business row |
| Primary keys | UUID for business records unless an existing table has a deliberate alternative |
| Auth identity | Supabase Auth UUID stored as text in legacy `firebase_uid` / `*_uid` columns until a separately reviewed migration renames them |
| Timestamps | Store instants as `timestamptz` in UTC; convert to local time only for display |
| Calendar dates | Use SQL `date` for due dates, payroll periods and other date-only concepts |
| Money | SQL `numeric` with explicit precision/scale; never binary floating point for persisted amounts |
| Currency | Store ISO 4217 currency code with monetary records; EGP may be the initial company default, not a hardcoded universal assumption |
| Audit | Preserve actor, action, entity, before/after values and server timestamp for sensitive changes |
| Deletion | Prefer archive/soft-delete for records with financial, HR, chat or audit significance; hard-delete only by explicit retention policy |
| Metadata | New mutable business tables should define server-managed `created_at` and `updated_at`; add actor metadata where the workflow requires it |
| JSON | Use JSONB only for genuinely flexible extension/configuration data, not core searchable business fields |
| Authorization | UI policy is convenience; RLS and trusted server functions are the security boundary |

## Existing schema inventory (repository review)
Existing migrations already define or support:
- `app_users`, `roles`, `permissions`, `role_permissions`, `user_permission_overrides`
- `clients`, `client_assignments`, client import staging and export logs
- `client_activities` (CRM)
- `projects`, `project_members`, `tasks`
- `internal_messages`, `notifications`
- KPI definitions/entries, `audit_logs`, `user_preferences`, `app_settings`

The legacy `firebase_uid` naming remains in schema even though authentication is Supabase Auth. Do not rename it casually; it is referenced by existing policies, functions and foreign keys.

## Gaps to resolve in later phases
1. Existing business tables do not share a fully consistent `updated_by` audit field or soft-delete strategy.
2. Finance tables are not present in the reviewed initial schema.
3. HR employee/attendance/leave/payroll tables are not present in the reviewed initial schema.
4. The current `internal_messages` table is a legacy sender/recipient message model, not a conversation/participant/realtime chat model.
5. AI agent definitions, versioned tools, runs, approvals, usage limits and execution logs need a dedicated design.
6. Settings currently mix user preferences and company-wide settings; authorization and persistence contracts must be separated.
7. Report definitions and KPI sources need explicit ownership and calculation rules.

## Single-company data boundary
- The authenticated CODEX user must resolve to an active `app_users` row.
- Company-wide configuration belongs in controlled system settings, not user-editable profile metadata.
- User preferences remain scoped to one Auth UID.
- Business rows are company-owned by architecture, while RLS narrows visibility according to role, permission and assignment.
- Do not accept a client-supplied company identifier as an authorization input.
- If CODEX later becomes multi-company, that requires a deliberate tenant migration, backfill, revised RLS, and isolation tests; it is not an implicit future toggle.

## Explicitly not done
- No SQL migration created or applied.
- No production Supabase connection, query, Auth change, RLS change, Storage change, or secret change.
- No repository CRUD behavior changed.
- No Finance/HR/Chat/AI Agents data tables created.
- No claim of offline sync or persistent preview data.

## Validation
- Unit tests cover pagination bounds, safe sort identifiers, offsets, page counts, empty results, immutable page items and navigation flags.
- Existing repositories are intentionally unchanged; feature-level paging adoption belongs in their individual integration phases.
