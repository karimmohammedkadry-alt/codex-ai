# CODEX SYSTEM — Phase 02 Architecture Baseline

**Status:** Architecture baseline drafted from Phase 01 evidence.  
**Branch:** `codex/phase-01-audit-and-phase-02-architecture`  
**Scope:** Web Browser, Windows Desktop, Android.  
**Change policy:** This document does not modify application behavior, Supabase schema/data, Vercel, or Production.

## 1. Architecture decisions

### ADR-001 — One Flutter client across all three platforms

**Decision:** Continue with the existing Flutter application as the shared client for Web, Windows, and Android.

**Reasoning:** The repository is already a Flutter application using Riverpod and GoRouter. Introducing a second UI stack or migrating to Tauri would duplicate navigation, UI, testing, and business logic without a demonstrated need.

**Implementation requirements:**
- Generate and validate the missing Web and Windows platform scaffolding in a controlled feature branch.
- Retain the existing Android project, but replace the placeholder application ID and debug release signing before production packaging.
- Use responsive layouts and platform-aware file, notification, and lifecycle adapters where needed.
- Maintain Arabic RTL and English LTR across all platforms.

### ADR-002 — Supabase remains the only backend and identity provider

**Decision:** Keep Supabase Auth, PostgreSQL, RLS, and Edge Functions as the backend foundation.

**Rules:**
- No Firebase reintroduction.
- Publishable/anon client key only in client builds.
- Service-role/secret keys remain server-side secrets only.
- Privileged account creation, imports, exports, and other elevated operations must run through validated server-side functions or carefully reviewed database RPCs.
- Supabase RLS is authoritative; route guards and client permission checks only shape the UI.

### ADR-003 — Preserve the single-company operating model

**Decision:** Keep the current single-company CODEX model.

**Reasoning:** The current README and schema describe one internal company with Owner, Admin, and Member users. No multi-company requirement was approved in the current roadmap selection.

**Consequences:**
- Do not add `company_id` columns, tenant routing, tenant switching, or cross-tenant policies as part of this roadmap.
- Revisit this ADR only if CODEX is explicitly repositioned as a multi-tenant SaaS product.

### ADR-004 — Identity and authorization

**Decision:** Preserve the existing private username/password identity model and three roles.

- Username/password through Supabase Auth using the reserved `@codex.invalid` identity mapping.
- Roles: Owner, Admin, Member.
- Owner provisions Admin/Member accounts and manages per-user permission overrides.
- Multiple active Owners remain supported.
- Every sensitive operation must be authorized in PostgreSQL RLS or a trusted server function, not only in Flutter.

### ADR-005 — Domain-first modular application

Organize business capabilities into independently testable feature modules. Each module should have:

1. Presentation layer — screens and UI state.
2. Domain layer — entities, validation, use cases, and repository contracts.
3. Data layer — remote/local data sources and repository implementations.

Shared infrastructure belongs in `lib/core`: authentication, authorization, routing, logging, networking, persistence, synchronization, error handling, and design system.

Feature screens must not issue ad-hoc Supabase queries directly. They should call domain-facing providers/use cases through repository contracts.

## 2. Target logical architecture

```text
Flutter Client (Web / Windows / Android)
  ├── Presentation: responsive screens, RTL/LTR, theme
  ├── State: Riverpod providers and application state
  ├── Domain: entities, validation, use cases, repository contracts
  ├── Data
  │    ├── Remote data sources (Supabase)
  │    └── Local data sources (platform-compatible persistence)
  ├── Sync Engine
  │    ├── durable outbox for offline writes
  │    ├── retry/backoff and idempotency
  │    ├── conflict detection/resolution
  │    └── sync status and failure recovery
  └── Platform adapters
       ├── Web
       ├── Windows
       └── Android

Supabase
  ├── Auth
  ├── PostgreSQL + RLS
  ├── Edge Functions / reviewed RPCs
  ├── Storage
  └── Realtime
       └── AI runtime/provider integration (server-side, later phase)
```

## 3. Offline and synchronization architecture

Offline support is a product requirement, but Phase 01 did not find a confirmed end-to-end implementation.

**Target behavior:**
- Read screens can use a local cache when offline.
- Mutations are written to a durable local outbox before the UI reports them as safely queued.
- Each queued operation has an idempotency identifier, entity identifier, actor, timestamps, and retry state.
- Reconnection triggers ordered synchronization with bounded retry/backoff.
- The app exposes pending, synced, conflict, and failed states.
- Server authorization is re-evaluated when queued writes reach Supabase; offline UI state never bypasses RLS.

**Not yet decided:**
- Local persistence package and schema.
- Per-entity conflict policy (for example, append-only activity records versus mutable profile/status fields).
- Whether selected workflows are read-only offline or permit queued writes.
- Retention and encryption policy for cached business data.

These choices must be made after mapping each domain's mutation semantics. Do not apply a universal last-write-wins rule to every entity.

## 4. Domain module boundaries

| Module | Primary responsibility | Backend direction |
|---|---|---|
| Auth & Users | Login, sessions, user lifecycle, role and permission management | Supabase Auth + reviewed Edge Function/RPC |
| Home / Dashboard | Aggregated operational KPIs | RLS-scoped queries/views |
| CRM | Clients, imports, assignment, activities, follow-ups, exports | PostgreSQL + RLS + trusted import/export pipeline |
| Projects | Projects, members, milestones, ownership | PostgreSQL + RLS |
| Tasks | Assignment, status, deadlines, completion, history | PostgreSQL + RLS |
| Finance | Ledger, invoices, expenses, budgets, payroll/cost reporting as approved | New reviewed schema and financial audit trail |
| HR | Employee profiles, shifts, attendance, leave, corrections | New reviewed schema and immutable correction history |
| Chat & Notifications | Direct/team messages, read state, notifications | PostgreSQL + Realtime |
| Reports | Permission-scoped, reproducible reports | Server-side aggregates / RLS-scoped reads |
| Settings | User preferences and company-wide settings | User-scoped table + management-only settings |
| AI Agents | Agent definitions, runs, tools, memory, approvals, audit | Server-side runtime; secrets never in Flutter |
| AI Automation | Schedules, triggers, orchestration, approvals, retries | Server-side workflow/queue infrastructure |

## 5. Data ownership and security boundaries

- Supabase PostgreSQL is the canonical shared data store.
- Local storage is a cache and offline queue, not an alternate authority.
- RLS policies must be tested separately for Owner, Admin, Member, inactive, and unauthenticated sessions.
- Security-definer functions must be inventoried individually, have explicit authorization checks, and have least-privilege EXECUTE grants.
- Audit logs must be written by trusted database triggers or server functions for sensitive state changes.
- Sensitive secrets, AI provider keys, and service-role keys must never be shipped in Flutter builds.
- Import/export pipelines must validate files server-side and record truthful counts and actor metadata.

## 6. Environment strategy

| Environment | Purpose | Data policy |
|---|---|---|
| Local development | Developer iteration and unit/widget tests | Local/test data only |
| Preview / staging | Integration, RLS, platform, and acceptance tests | Separate non-production project or isolated test dataset |
| Production | Real company operations | Explicitly approved migrations and releases only |

No migration or destructive operation may target Production without explicit user approval and a reviewed rollback/backup plan.

## 7. Phase dependency map

- Phase 03–05: UI foundation, platform scaffolding, design system, test baseline.
- Phase 06–09: Supabase schema reconciliation, repositories, auth/RBAC, RLS/security.
- Phase 10–15: Dashboard, CRM, Projects/Tasks, Finance, HR, Reports/Settings.
- Phase 16: Realtime messaging and notifications.
- Phase 17–18: Server-side AI Agents and Automation.
- Phase 19–20: Full QA, performance, platform packaging, release and operations.

## 8. Architecture acceptance criteria

Phase 02 is complete when:
- The Flutter/Supabase/single-company architecture is documented and reflected in code boundaries.
- Web, Windows, and Android build targets and platform-specific gaps are explicitly mapped.
- Repository contracts and data-source ownership are defined for each business module.
- Offline persistence, outbox, retry, and conflict behavior are specified per entity before implementation.
- Security boundaries and server-only operations are documented.
- No Production, Supabase, or Vercel settings/data have been changed.

## 9. Open decisions to resolve during implementation

1. Exact offline persistence package and browser storage strategy.
2. Conflict rules for CRM client status, task status, HR attendance corrections, and finance transactions.
3. Which reports require server-side materialization versus live RLS-scoped aggregation.
4. AI provider/runtime and budget controls; credentials remain server-side.
5. Android application ID, Windows installer identity, signing certificates, and release distribution policy.
