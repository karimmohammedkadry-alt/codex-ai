# Phase 40 — Backend Decision: Firebase + Supabase

## Decision
Use **Firebase Authentication as the identity provider** and **Supabase PostgreSQL as the single source of truth for CODEX business data**. Use Supabase Auth only if a later decision intentionally migrates identity away from Firebase. Do not write the same clients, products, quotations, invoices, payments, expenses, inventory, CRM, or sales records to both Firestore and Postgres.

## Why this fits CODEX
CODEX is a business-management system with relational data: organizations, members, customers, products, quote lines, invoice lines, payments, inventory movements, expenses, and reports. PostgreSQL provides foreign keys, constraints, transactions, joins, and SQL reporting that fit these relationships. Supabase exposes Postgres plus Auth, Storage, Realtime, and Edge Functions in one platform.

Firestore remains a capable option for document-oriented data, real-time synchronization, and offline-first mobile workflows. It supports aggregation queries, but relational reporting and integrity across invoice/payment/inventory relationships would require more deliberate document modeling and denormalization.

## Can Firebase and Supabase work together?
Yes. Supabase officially supports Firebase Auth as a third-party authentication provider. The app can sign in with Firebase Auth and pass the Firebase ID token to Supabase so Supabase APIs, Storage, Realtime, and RLS can authorize the request.

Important claim mapping: Supabase expects the JWT `role` claim to identify the Postgres API role, normally `authenticated`. The current CODEX app interprets `role` as `admin`, `manager`, or `employee`. Before enabling the integration, migrate CODEX's business role to `codex_role` and reserve `role: authenticated` for Supabase. The app's Phase 40 route policy accepts `codex_role` and temporarily supports legacy claims during migration.

Important UID mapping: Firebase UIDs are strings and are not guaranteed to be UUIDs. Supabase documents that `auth.uid()` casts the JWT `sub` to UUID and will fail for non-UUID subjects. Store the external Firebase UID in a `text` column and write RLS policies using `(select auth.jwt()->>'sub')`, or create a mapping table with a text external UID. Do not assume Firebase UID can be used as a PostgreSQL UUID.

Issuer restriction: Keep the Supabase third-party integration registered to the exact Firebase project. Add restrictive RLS checks for the expected Firebase `iss` and `aud` claims as defense in depth, especially if the project is ever self-hosted or multiple identity issuers are trusted.

## Recommended division of responsibilities
| Service | Responsibility |
|---|---|
| Firebase Authentication | Email/password sign-in, session identity, ID tokens |
| Supabase PostgreSQL | All operational and financial business records |
| Supabase RLS | Organization isolation and row-level authorization |
| Supabase Storage | Client/company files, avatars, invoice attachments |
| Supabase Realtime | Optional live updates where they add value |
| Supabase Edge Functions | Trusted server-side workflows, invoice numbering, sensitive financial operations, scheduled tasks |
| Firebase Cloud Messaging | Optional push delivery only if a clear notification need justifies it |
| Firebase Crashlytics | Optional crash reporting only if adopted deliberately |

## Multi-tenant data model requirement
Do not model company data only under `/users/{uid}`. CODEX is intended for companies and client projects where multiple employees may share one company workspace. Create an `organizations` table and an `organization_members` table, then include `organization_id` on tenant-owned rows. RLS must check membership and role for every table. The user's Firebase UID should be stored as an external identity key mapped to a CODEX member record.

Suggested core entities (to refine before migration):
- organizations, organization_members, profiles
- clients, client_contacts, crm_activities, tasks
- products, inventory_items, stock_movements
- quotations, quotation_items
- invoices, invoice_items, payments
- expenses, expense_categories
- audit_events

Financial and inventory operations that must be atomic should run in database transactions or trusted server-side functions, not as a series of client-side writes. Invoice line descriptions, quantities, prices, discount, tax, and totals must be snapshotted at invoice creation.

## Cost and operational trade-offs
- Supabase Free currently includes a 500 MB database per project and 5 GB egress, but free projects may pause after one week of inactivity and do not include automatic backups. This is suitable for development/testing, not a production financial system without a separate backup process.
- Firestore Free currently includes 1 GiB stored data, 50,000 document reads/day, 20,000 writes/day, and 20,000 deletes/day for one free database; billing is required for several backup/restore features.
- Before launch, estimate usage and compare current regional pricing; do not choose based only on the free tier.

## Why not use both databases?
Using Firestore and Supabase Postgres as peer databases would add duplicate writes, conflict resolution, data drift, two security models, two backup/restore processes, more SDKs, more failure modes, and harder reporting. A hybrid identity + one database is reasonable; a dual-database source of truth is not recommended for CODEX.

## Migration prerequisites
1. Confirm whether CODEX is single-company or multi-tenant SaaS. Recommended assumption: multi-tenant with organization workspaces.
2. Confirm Firebase project ID and ensure every Firebase user has the required Supabase-compatible `role: authenticated` claim plus `codex_role`; use the Firebase UID as text in the data model.
3. Create Supabase project in a chosen region and configure the Firebase third-party auth integration.
4. Define SQL migrations, foreign keys, unique constraints, indexes, RLS policies, and database tests before enabling app writes.
5. Create a staging environment and test user isolation with at least two organizations.
6. Migrate existing demo data only if it is real and approved; demo seed records should remain clearly marked.
7. Set up backups/exports and restore drills before production data is entered.

## Official references
- Supabase Flutter quickstart: https://supabase.com/docs/guides/getting-started/quickstarts/flutter
- Supabase Firebase Auth integration: https://supabase.com/docs/guides/auth/third-party/firebase-auth
- Supabase Row Level Security: https://supabase.com/docs/guides/database/postgres/row-level-security
- Supabase third-party OIDC subject handling: https://supabase.com/docs/guides/auth/third-party/custom-oidc
- Supabase pricing: https://supabase.com/pricing
- Firebase Firestore quotas: https://firebase.google.com/docs/firestore/quotas
- Firebase Firestore aggregation queries: https://firebase.google.com/docs/firestore/query-data/aggregation-queries

---

## Scope correction (Phase 41 — supersedes the earlier business-domain assumptions)
The earlier description of CODEX as a general commercial ERP with products, inventory, quotations, invoices, payments and expenses does **not** match the owner's clarified requirements. CODEX is a single-company software business platform focused on internal team management, tasks/projects, communication, KPIs, and client CRM. Those commerce modules are out of scope and have been removed from the app. The database is single-company (no organization/tenant SaaS layer). Employees must see and export only clients assigned to them; Admin/Manager access is broader. See `PHASE41_SCOPE_RESET_REPORT.md` and `docs/backend/01_SCOPE_AND_MODULES.md` for the authoritative scope.
