# Supabase Migration Reconciliation

## Current verified status — 2026-12-14 audit of main

Read-only comparison of the current repository migration directory against the live Production Supabase migration history (`oogqvkespiaevnmuvozb`) found **migration filename/version drift**. This is newer than, and supersedes, the historical Phase 62 snapshot below.

- Repository contains **123 SQL migration files** and **122 distinct filename version prefixes**.
- Production contains **122 recorded migration versions**.
- **105** entries match by both version and migration name.
- **12** production migrations have a different version prefix from the local file with the same migration name. These are filename/version mismatches, not evidence that the SQL should be re-run.
- **5** entries have the same version prefix but a different migration-name suffix. The remote history records a timestamp-prefixed name while the local filename omits that embedded timestamp:
  - `20261212162356_revoke_anon_public_function_execution.sql`
  - `20261212162801_serialize_permission_override_role_changes.sql`
  - `20261212162947_require_active_user_in_ownership_rls.sql`
  - `20261212163056_scope_client_import_rows_by_permission.sql`
  - `20261212163731_move_internal_auth_helpers_to_private_schema.sql`
- One local migration, `20261213170000_add_erp_view_permission.sql`, is not recorded in Production. Its intended `erp.view` and `targets.view` permission catalog rows and Owner/Admin/Member role grants are already present in the live database, but the migration version itself is absent from migration history. Treat this as an unrecorded/applied-or-manually-reconciled state—not as permission to run the file or repair history automatically. Verify the origin and reconcile deliberately.
- Two local files share the same version prefix `20261213210000`: `merge_duplicate_select_policies_phase63` and `reduce_infrastructure_heartbeat_audit_noise`. This duplicate prefix must be resolved before using the CLI migration workflow.

**Safety decision:** do not run `supabase db push`, do not apply any migration, and do not alter Production migration history as part of this audit. First reconcile filenames against the exact remote version/name pairs, inspect the pending ERP permission migration, and confirm the resulting local/remote listing. No SQL, schema, user, permission, or business-data changes were made during this check.

## Historical status — Phase 62 audit branch


- Production Supabase migration history: **109 versions**.
- Local migration files on `phase62/full-system-audit-cleanup`: **109 versions**.
- The local and remote version sets match exactly on this branch.
- The remote version `20261212185021` is named `harden_client_excel_import_idempotency`.
- The local migration file was renamed from `20261212200000_harden_client_excel_import_idempotency.sql` to `20261212185021_harden_client_excel_import_idempotency.sql` to match the already-applied remote version.
- This was a repository filename correction only. No SQL was executed and no production schema or business data was changed by Phase 62.
- Re-check the remote history after merging or rebasing before running any future migration deployment.

**Do not run `supabase db push` when local and remote migration versions do not match.** Resolve version drift deliberately first.

## Historical audit and implementation notes

The sections below preserve earlier audit observations. Some findings were superseded by later implementation entries.

## Excel Import/Export audit note — 2026-12-12

Excel audit is documented in `docs/backend/03_EXCEL_IMPORT_AND_EXPORT.md`. The initial audit found that the importer wrote batch summary and client records without populating the row-level `client_import_rows` table, and that the export UI was not connected to `log_client_export`. Do not treat the current XLSX functionality as a completed company-wide import/export platform.

## Client Excel remediation — 2026-12-12

The migration `20261212172505_atomic_client_excel_import_and_export_audit.sql` was applied to Production after the preceding atomic weekly report migration (`20261212172503`). The RPC writes one row-level result per input row, serializes duplicate checks, and makes same-batch retries idempotent. The Flutter implementation explicitly selects worksheets, previews rows/errors, parses typed Excel cells, downloads error reports, paginates client reads, and exports custom and lifecycle metadata.

SQL regression assertions passed. The production function definitions have empty search_path, authenticated execute is granted, and anon execute is denied. Production clients, import batches, import rows, and export logs remained empty after the rolled-back regression tests. Employee, inventory/product, and finance XLSX import flows are not included.

### Production transactional regression run — 2026-12-12

A temporary owner-authenticated SQL integration test was executed inside an explicit transaction and rolled back:

- A two-row workbook payload with the same client phone/name inserted exactly one client and marked the second row duplicate.
- Two per-row audit records were written for the test batch.
- Repeating the same request with the same batch UUID returned `idempotent_replay=true` and did not insert additional rows.
- `log_client_export('all_clients', ...)` created an audit record during the test transaction.
- A separate anonymous-context transaction confirmed that both import and export-audit RPCs reject unauthenticated callers.
- Both transactions were rolled back. Follow-up Production counts remained clients=0, import batches=0, import rows=0, and export logs=0.

This validates the database transaction, duplicate, idempotency, audit, and anonymous-denial paths. It does not replace Flutter client integration or UI testing.

## Excel parser and atomic import hardening — 2026-12-12

- Switched the app dependency to `excel_plus 2.29.4` to address a shared-string parser failure involving empty/duplicate shared-string entries. A regression XLSX fixture covers this format.
- The idempotency migration adds a post-advisory-lock idempotency recheck and rejects NULL/non-object payloads.
- Production business data was not changed by the regression tests. Flutter release verification remained pending CI.

## Employee / Finance Excel export scope — 2026-12-12

Employee and finance workbook exports were added in the application branch. They paginate records returned by RLS and write an audit row through `log_client_export('report', ...)`. Employee exports omit email. Bulk employee-auth and finance-ledger import are not enabled. Inventory export/import remains blocked until a real inventory schema is approved and deployed. No Production business rows were modified by these UI additions.

### Final database regression after idempotency hardening — 2026-12-12

- Re-ran the owner-authenticated import transaction with a two-row duplicate workbook, a same-batch retry, a NULL payload, and a non-object row.
- Verified one client inserted, one duplicate skipped, two row-audit entries, retry returned idempotent replay, and malformed payloads were rejected.
- Rolled the transaction back. Production counts remained clients=0, batches=0, import rows=0, and export logs=0.
- These SQL tests do not establish that Flutter analyze, Flutter tests, or platform builds pass.
