


## Excel Import/Export audit note — 2026-12-12

Excel audit is documented in `docs/backend/03_EXCEL_IMPORT_AND_EXPORT.md`. No Excel-related migration was applied during this audit. Production has zero clients, import batches, import rows, and export logs. Existing RLS is enabled on all three client/import tables. The importer currently writes only batch summary and client records; it does not populate the row-level `client_import_rows` table. The export UI does not call the existing `log_client_export` function. Do not treat the current XLSX functionality as a completed company-wide import/export platform.
