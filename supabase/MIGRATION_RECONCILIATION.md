


## Excel Import/Export audit note — 2026-12-12

Excel audit is documented in `docs/backend/03_EXCEL_IMPORT_AND_EXPORT.md`. No Excel-related migration was applied during this audit. Production has zero clients, import batches, import rows, and export logs. Existing RLS is enabled on all three client/import tables. The importer currently writes only batch summary and client records; it does not populate the row-level `client_import_rows` table. The export UI does not call the existing `log_client_export` function. Do not treat the current XLSX functionality as a completed company-wide import/export platform.


## Client Excel remediation — 2026-12-12

The migration file was renamed to `20261212172505_atomic_client_excel_import_and_export_audit.sql` to match the version recorded by Supabase. It was applied to Production after the preceding atomic weekly report migration (`20261212172503`). The RPC writes one row-level result per input row, serializes duplicate checks and makes same-batch retries idempotent. The Flutter branch explicitly selects worksheets, previews rows/errors, parses typed Excel cells, downloads error reports, paginates client reads and exports custom and lifecycle metadata.

SQL regression assertions passed. The production function definitions have empty search_path, authenticated execute is granted and anon execute is denied. Production clients, import batches, import rows and export logs remain empty; no test or customer data was inserted. Employee, inventory/product and finance XLSX flows are not included yet.


### Production transactional regression run — 2026-12-12

Executed a temporary owner-authenticated SQL integration test inside an explicit transaction and rolled it back:
- A two-row workbook payload with the same client phone/name inserted exactly one client and marked the second row duplicate.
- Two per-row audit records were written for the test batch.
- Repeating the same request with the same batch UUID returned `idempotent_replay=true` and did not insert additional rows.
- `log_client_export('all_clients', ...)` created an audit record during the test transaction.
- A separate anonymous-context transaction confirmed that both import and export-audit RPCs reject unauthenticated callers.
- Both transactions were rolled back. Follow-up Production counts remained clients=0, import batches=0, import rows=0, export logs=0.

This validates the database transaction, duplicate, idempotency, audit and anonymous-denial paths. It does not replace Flutter client integration or UI testing.


## Excel parser and atomic import hardening — 2026-12-12
- Switched app dependency to `excel_plus 2.29.4` to fix the known empty/duplicate shared-string index parser failure that can surface as a null-check exception. A regression XLSX fixture now covers this format.
- Applied Production migration `20261212200000_harden_client_excel_import_idempotency`; it adds a post-advisory-lock idempotency recheck and rejects NULL/non-object payloads.
- Production business data was not changed. Flutter app release remains blocked pending CI and deployment verification.


## Employee / Finance Excel export scope — 2026-12-12
Employee and finance XLSX exports have been added in the application branch. They paginate all records returned by RLS and write an audit row through `log_client_export('report', ...)`. Employee exports omit email. Bulk employee-auth and finance-ledger import are not enabled. Inventory export/import remains blocked until a real inventory schema is approved and deployed. No Production business rows were modified by these UI additions.


### Final database regression after idempotency hardening — 2026-12-12
- Re-ran the owner-authenticated import transaction against the updated Production RPC, with a two-row duplicate workbook, a same-batch retry, a NULL payload, and a non-object row.
- Verified one client inserted, one duplicate skipped, two row-audit entries, retry returned idempotent replay, and malformed payloads were rejected.
- Rolled the transaction back. Production counts remained clients=0, batches=0, import rows=0, export logs=0.
- Flutter dependency lockfile still requires regeneration with `flutter pub get`; this environment has no Flutter/Dart SDK. GitHub Actions jobs are failing before steps/logs become available. Vercel API deployment limit remains 24 hours. No app release is claimed.
