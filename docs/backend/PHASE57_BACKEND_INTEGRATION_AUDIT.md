# Phase 57 — Backend Integration Audit & Contract Plan

## Purpose
Begin the backend completion track after the frontend work. This phase inventories the real persistence boundary and defines a safe implementation order. It does not change any Supabase project or production data.

## Verified repository state

| Module | Current implementation evidence | Completion status |
|---|---|---|
| Authentication | Supabase username/password via AuthService and SessionRepository | Implemented in code; deployment/configuration and live acceptance still require isolated-environment verification |
| Access control | AccessControlService reads app_users and user_permission_overrides; AccessPolicy drives frontend navigation | Implemented for navigation; PostgreSQL RLS remains authoritative |
| Clients | Supabase and Demo repositories | Existing backend integration; verify CRUD, assignment scope, empty updates and RLS against test project |
| CRM | Supabase and Demo repositories | Existing backend integration; verify activity scope and full lifecycle |
| Tasks | Supabase and Demo repositories | Existing backend integration; verify assignment, status transitions and RLS |
| Projects | Supabase and Demo repositories | Existing backend integration; verify CRUD and role scope |
| Notifications | SupabaseNotificationsRepository | Existing read/status integration; verify event creation and read-state behavior |
| User management | Repository + RPC + codex-create-user Edge Function | Existing integration; verify Owner-only create, role/status changes, audit trail and partial failure behavior |
| Finance | WorkspaceModulePage local sample/session state | No proven database integration |
| Human Resources | WorkspaceModulePage local sample/session state | No proven database integration |
| CODEX Chat | Local in-memory conversation state | No message delivery, realtime or persistence integration |
| CODEX AI Agents | Local demo run history and local approval requests | No real agent execution, durable approval or audit integration |
| Reports | Aggregates clients/tasks/CRM repositories | Operational metrics only; no financial/HR reporting source |
| App settings | Riverpod state providers | In-memory preferences; no durable user/company settings store |

## Critical truth about the preview modules
Finance, HR, Chat and AI Agents are not production-ready backend modules. Their visible sample data and session-only interactions must not be interpreted as saved business records. The frontend must retain its preview notice until each module has a real repository and verified persistence.

## Recommended backend delivery sequence

### Phase 58 — Shared persistence and data-contract foundation
- Define tenant/company scope and the canonical company identifier before adding module tables.
- Standardize repository interfaces, DTO/domain mapping, pagination, sorting, filtering and error mapping.
- Add created_at, updated_at, created_by, updated_by and soft-delete/archive conventions where appropriate.
- Confirm audit event contract and idempotency strategy.
- Add repository contract tests using an isolated Supabase test project.

### Phase 59 — Finance data model and services
- Accounts/categories, transactions, invoices, invoice items, payment records and status history.
- Currency and decimal precision rules; EGP is not hardcoded as the only possible currency.
- Owner/Admin/Member access matrix and row-level policies.
- Reconciliation, duplicate prevention, immutable audit events and export rules.
- No accounting totals until definitions and source-of-truth rules are approved.

### Phase 60 — HR data model and services
- Employee records, departments, employment status, attendance, shifts, leave requests and payroll periods.
- Sensitive salary and personal data access boundaries.
- Approval workflow and audit events.
- Payroll calculation requirements must be defined before implementing calculations.

### Phase 61 — Chat persistence and realtime
- Conversations, participants, messages, attachments metadata, read receipts and membership lifecycle.
- Realtime authorization and RLS for every conversation/message.
- Storage access rules for attachments; no public buckets by default.
- Delivery, retry and offline/outbox behavior.

### Phase 62 — AI Agents orchestration and approvals
- Agent definitions, versioned tools/capabilities, run records, usage/cost limits and audit events.
- Explicit approval records for sensitive actions.
- Server-side execution only; never expose provider keys in Flutter.
- Least-privilege service identity, scoped tool permissions, cancellation and retry safety.

### Phase 63 — Reports, durable settings and cross-module integration
- Report definitions backed by approved source queries.
- User/company preferences persisted with safe defaults.
- Cross-module dashboards only after Finance/HR data contracts are verified.
- Export authorization and report snapshot behavior.

### Phase 64 — Backend security and acceptance QA
- RLS matrix for Owner/Admin/Member and per-user overrides.
- Disabled-user and stale-session tests.
- Edge Function authorization and secret-handling tests.
- Cross-company isolation tests once company scope is implemented.
- Backup/restore, migration rollback and operational monitoring checks.

## Blocking architecture decisions
1. Confirm whether the first release is single-company or multi-company. Do not invent a tenant model during module implementation.
2. Confirm whether Admin may see all financial and HR records or only assigned scopes.
3. Define approval authority for invoices, payroll, leave, and AI-agent actions.
4. Define retention and deletion policy for financial records, employee data, chat and AI run history.
5. Define whether offline writes are required for each module and the conflict-resolution policy.

## Safe execution constraints
- No migrations applied to production.
- No production Auth, RLS, Storage, secrets, or data mutations.
- No merge to main and no production deployment.
- Future schema work must target a dedicated test Supabase project first, with explicit approval before production rollout.

## Phase acceptance
This audit phase is complete when the owner confirms the blocking architecture decisions and a test Supabase environment is available. The subsequent module phases must include SQL migrations, RLS policies, repository implementation, automated tests, and evidence from the isolated test environment.
