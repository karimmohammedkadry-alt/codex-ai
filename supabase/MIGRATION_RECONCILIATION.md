


## Excel Import/Export audit note — 2026-12-12

Excel audit is documented in `docs/backend/03_EXCEL_IMPORT_AND_EXPORT.md`. No Excel-related migration was applied during this audit. Production has zero clients, import batches, import rows, and export logs. Existing RLS is enabled on all three client/import tables. The importer currently writes only batch summary and client records; it does not populate the row-level `client_import_rows` table. The export UI does not call the existing `log_client_export` function. Do not treat the current XLSX functionality as a completed company-wide import/export platform.


## Client Excel remediation — 2026-12-12

The migration file was renamed to `20261212172505_atomic_client_excel_import_and_export_audit.sql` to match the version recorded by Supabase. It was applied to Production after the preceding atomic weekly report migration (`20261212172503`). The RPC writes one row-level result per input row, serializes duplicate checks and makes same-batch retries idempotent. The Flutter branch explicitly selects worksheets, previews rows/errors, parses typed Excel cells, downloads error reports, paginates client reads and exports custom and lifecycle metadata.

SQL regression assertions passed. The production function definitions have empty search_path, authenticated execute is granted and anon execute is denied. Production clients, import batches, import rows and export logs remain empty; no test or customer data was inserted. Employee, inventory/product and finance XLSX flows are not included yet.
