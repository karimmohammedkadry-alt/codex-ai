


## Excel Import/Export audit note — 2026-12-12

Excel audit is documented in `docs/backend/03_EXCEL_IMPORT_AND_EXPORT.md`. No Excel-related migration was applied during this audit. Production has zero clients, import batches, import rows, and export logs. Existing RLS is enabled on all three client/import tables. The importer currently writes only batch summary and client records; it does not populate the row-level `client_import_rows` table. The export UI does not call the existing `log_client_export` function. Do not treat the current XLSX functionality as a completed company-wide import/export platform.


## Client Excel remediation — 2026-12-12

A new branch-only migration `20261212193000_atomic_client_excel_import_and_export_audit.sql` adds an atomic, permission-checked client import RPC and corrects export audit execution grants. It writes one row-level result per input row, serializes duplicate checks and makes same-batch retries idempotent. The Flutter branch now explicitly selects worksheets, previews rows/errors, parses typed Excel cells, downloads error reports, paginates client reads and exports custom and lifecycle metadata.

This migration has not been applied to Production. Do not deploy the matching Flutter importer before the RPC exists. Employee, inventory/product and finance XLSX flows are not included yet.
