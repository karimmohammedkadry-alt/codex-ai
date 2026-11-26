# Phase 41 — CODEX System 2.0 Scope Reset & Backend Foundation

The application scope is now a single-company internal operations platform for a software company:
- Team/user access and roles
- Clients CRM, Excel import, assignment and communication history
- Tasks and projects
- Internal messages and notifications
- KPIs, operational reports, audit trail and settings

Commercial modules (products, inventory, quotations, invoices, sales and finance) were removed from the app source/routes/navigation.

## Database foundation
- Migration: `supabase/migrations/202611200001_initial_codex_schema.sql`
- Manual RLS test: `supabase/tests/client_assignment_rls.sql`
- Setup checklist: `docs/backend/02_SETUP_AND_RESPONSIBILITIES.md`
- Excel workflow: `docs/backend/03_EXCEL_IMPORT_AND_EXPORT.md`
- Security tests: `docs/backend/04_SECURITY_AND_ACCEPTANCE_TESTS.md`

## Critical access rule
Each employee can read only their assigned clients. Admin and manager roles can read the company client base. This is enforced by PostgreSQL RLS, not merely client-side filtering.

## Before cloud integration
1. Create the Supabase project.
2. Configure Firebase as a Supabase third-party auth provider.
3. Provision the first Owner from a trusted environment using the updated bootstrap template.
4. Apply migrations in order: 001 initial schema, 002 security hardening, then 41.2 Owner/Admin/Member RBAC.
5. Run RLS/RBAC tests with Owner, Admin, Member, and disabled accounts.
6. Only then connect Flutter repositories and implement Excel import/export.

Do not put Supabase service-role or Firebase Admin private keys in Flutter or source control.

## Verification caveat
No Flutter/Dart SDK or live Supabase project was available during this phase. `flutter analyze`, `flutter test`, Android build, migration execution and RLS tests have not been run. The current demo repositories are empty and are not persistent storage.

## Phase 41.1 hardening migration
Before any live application data is entered, also apply:
- `supabase/migrations/202611200002_security_hardening.sql`
- Run `supabase/tests/phase411_security_regression.sql` in a disposable project after the original RLS test.

This follow-up migration disables client-side writes to import staging and export logs until trusted server-side import/export endpoints are implemented. It also removes direct client assignment-column updates and disables access for inactive/unprovisioned Firebase users.

## Phase 41.2 — Owner / Admin / Member
- Migration: `supabase/migrations/202611240001_owner_admin_member_rbac.sql`
- Regression test: `supabase/tests/phase412_rbac_regression.sql`
- Owner-only RPCs manage user roles, activation and per-user permission overrides.
- Effective permissions are enforced in PostgreSQL RLS; Flutter reads versioned trusted Firebase claims for navigation hints.
- The live management screen and automatic Firebase-claims synchronization require the Supabase integration phase; they are not represented as complete in this package.


## Phase 42 implementation
See `PHASE42_IMPLEMENTATION_REPORT.md` for the Supabase client bootstrap, Owner user-management screen, required public configuration, and remaining live integration checks.
