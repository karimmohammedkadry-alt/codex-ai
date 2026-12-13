


## Excel Import / Export Audit — 2026-12-12

Reviewed the client XLSX import/export implementation, its current migrations, live Production RLS policies, schemas, constraints, and audit tables.

### Confirmed current behavior
- XLSX export exists only on the Clients page and exports seven basic fields from the already-loaded client provider list.
- XLSX import exists only for clients. It reads the preferred `قاعدة البيانات الكاملة` sheet when present; otherwise it silently selects the first sheet. Training also reads only the first sheet.
- CODEX Sales Contact Pack custom columns are stored in `clients.custom_fields`, but are not included in the current export.
- Import preview is aggregate-count-only; it does not persist per-row validation results to the existing `client_import_rows` table.
- Import batch creation, client insert, and batch completion are separate requests, not one transaction.
- Duplicate detection is client-side and only sees rows visible to the caller under RLS.
- Export is not connected to `log_client_export`; production `data_export_logs` count is zero. The current function grants EXECUTE only to postgres/service_role, not authenticated clients.
- Current Production counts: clients=0, import batches=0, import rows=0, export logs=0. The previously prepared 264-row Sales Contact Pack remains unimported.
- Four declared packages (`excel`, `file_picker`, `share_plus`, `cross_file`) are missing from the branch `pubspec.lock`.
- No Excel-specific automated tests were found. Flutter/Dart build and tests were not run in this environment.

### Key risks
1. Export can be truncated because the client repository has no explicit pagination and export uses that same list.
2. Export omits `custom_fields`, source, identifiers and assignment metadata, losing Sales Contact Pack information.
3. Import ignores all but one sheet and could mis-handle unrelated multi-sheet workbooks; the nine-sheet IFC Academy workbook is not a CRM customer workbook and must not be imported as clients.
4. A successful client insert followed by a failed batch update can leave imported clients while the batch reports failure.
5. Duplicate checks can miss records outside the caller's RLS visibility and concurrent imports can race.
6. Excel numeric/date cell conversion is not explicitly normalized; numeric phone cells can lose leading zeroes.
7. Current feature scope is clients only; no complete employee, inventory, product, or finance XLSX flows exist.

### Decision
- Audit only; no source-code behavior or Production data changed in this review.
- Prioritize lockfile/build validation, paginated lossless export, server-side audit logging, explicit sheet selection, row-level dry-run validation, and a transaction-safe/idempotent import RPC.
- Keep IFC Academy import separate until its player/subscription/payment/payroll entities and mappings are defined.


## Excel Import / Export remediation — implementation branch

Implemented on `feat/full-audit-remediation-dec-2026`:
- Null-safe Supabase access and null-safe template mapping in the importer.
- Typed XLSX cell decoder; dates/times and text/numeric/boolean cells handled explicitly.
- Explicit worksheet selection and pre-import row/error preview.
- Atomic `import_clients_excel_atomic` RPC with server-side permission checks, serialized duplicate detection, per-row audit records and same-batch idempotent retry.
- Downloadable XLSX import-error report.
- Paginated client loading/export; expanded 19-column export includes custom fields and ownership/lifecycle metadata.
- Server-side export audit function permission alignment.
- Dart unit tests and SQL security/regression assertions added.

Still gated:
- Applied pending Production migrations in order: `20261212172503_atomic_weekly_owner_report_pdf_swap` and `20261212172505_atomic_client_excel_import_and_export_audit`.
- Run Flutter analyze, unit/widget tests, Web build and Windows build successfully.
- SQL regression assertions passed; verified both RPCs are SECURITY DEFINER with empty search_path, authenticated execute granted, anon execute denied. Production client/import/export row counts remain zero.
- Deploy and smoke-test the released app. The current PR remains draft; do not merge while checks are failing.
- Employee, inventory/product and finance Excel import/export are explicitly deferred to the next phase.


### Production transactional regression run — 2026-12-12

Executed a temporary owner-authenticated SQL integration test inside an explicit transaction and rolled it back:
- A two-row workbook payload with the same client phone/name inserted exactly one client and marked the second row duplicate.
- Two per-row audit records were written for the test batch.
- Repeating the same request with the same batch UUID returned `idempotent_replay=true` and did not insert additional rows.
- `log_client_export('all_clients', ...)` created an audit record during the test transaction.
- A separate anonymous-context transaction confirmed that both import and export-audit RPCs reject unauthenticated callers.
- Both transactions were rolled back. Follow-up Production counts remained clients=0, import batches=0, import rows=0, export logs=0.

This validates the database transaction, duplicate, idempotency, audit and anonymous-denial paths. It does not replace Flutter client integration or UI testing.


## Release blocker update

- The database layer is now applied and transaction-tested.
- The Flutter source and unit tests are committed, but GitHub Flutter/Web/Windows workflows still report failure with no accessible job-step logs, so a successful build is not claimed.
- Vercel rejected a new deployment with HTTP 402 because the team exceeded the daily deployment API limit (more than 100 deployments); retry is available after 24 hours. No production deployment or merge occurred.


## Excel parser Null-check remediation — 2026-12-12
- Replaced `excel 4.0.6` with `excel_plus 2.29.4`, a source-compatible replacement whose changelog fixes empty/duplicate shared-string index shifts and out-of-range shared-string/style references. The reported `Null check operator used on a null value` is consistent with the known sharedStrings parser failure in the original package.
- Added a regression XLSX fixture with an empty self-closing shared-string entry and duplicate string entries; expected cell values preserve indexes and do not throw.
- Import now uses asynchronous workbook decode and retains explicit sheet selection, row preview, row-level errors and downloadable error report.
- Raised minimum Dart SDK to 3.11 / Flutter 3.41 to match the new parser dependency; the user's current Flutter 3.47.1 / Dart 3.13.1 is compatible.
- Added production migration `20261212200000_harden_client_excel_import_idempotency`: rechecks batch UUID after advisory lock acquisition, rejects NULL payloads and non-object row items. Applied successfully; live function definition verified.
- Added SQL regression assertions for the new guards. Flutter analyze/test/build remain pending CI; no production app deployment yet.


## Employee and Finance Excel exports — 2026-12-12
- Added paginated employee workbook export from Attendance: Employees sheet is gated by `team.view`; Attendance sheet by `attendance.view_all`; Employee Targets by `reports.view_all`. Email addresses are intentionally excluded.
- Added paginated finance workbook export with Payments, Expenses and Project Financials sheets, gated by `finance.view` and protected by table RLS.
- Both export paths call `log_client_export('report', ...)` and only include rows returned by the authenticated user's RLS scope.
- Bulk employee account import and financial-ledger import remain intentionally out of scope: account creation must use secure Auth provisioning, and financial entries need a reviewed import/approval flow.
- Inventory import/export remains blocked because Production has no inventory/product/stock schema or UI module. Do not create a spreadsheet importer against invented tables.
- GitHub Actions PR workflows for the latest commits terminate within seconds with failed jobs and no step/log payloads. No green Flutter analyze/test/Web/Windows build is available; no app deployment or PR merge is claimed.


### Final database regression after idempotency hardening — 2026-12-12
- Re-ran the owner-authenticated import transaction against the updated Production RPC, with a two-row duplicate workbook, a same-batch retry, a NULL payload, and a non-object row.
- Verified one client inserted, one duplicate skipped, two row-audit entries, retry returned idempotent replay, and malformed payloads were rejected.
- Rolled the transaction back. Production counts remained clients=0, batches=0, import rows=0, export logs=0.
- Flutter dependency lockfile still requires regeneration with `flutter pub get`; this environment has no Flutter/Dart SDK. GitHub Actions jobs are failing before steps/logs become available. Vercel API deployment limit remains 24 hours. No app release is claimed.


## Startup recovery, loading UX and release validation — 2026-12-12

- Added a shared animated `CodexLoadingSkeleton` with responsive phone, tablet and desktop layouts.
- Replaced page-level loading spinners with the shared skeleton across clients, client details/edit, CRM, tasks, chat, social hub/analytics/account dashboard, attendance, contracts, projects/project lifecycle, knowledge base, sales, targets, audit, automation, AI analytics, integrations, infrastructure, invoices, notifications, reports, users and Excel import training. Small inline/action spinners remain intentionally where a full-page skeleton would be inappropriate.
- Added the skeleton to application startup and the workspace permission-loading state.
- Added an offline-startup widget test to verify the public landing page remains available when Supabase cannot initialize.
- Added Web boot diagnostics: if Flutter fails to produce its first frame or throws an uncaught browser error, the branded boot screen now explains that startup failed and exposes a retry action instead of remaining an indefinite blank/loading surface.
- Added responsive skeleton layout tests for phone, tablet and desktop widths.
- Pinned Flutter to 3.47.1 in GitHub workflows and the Vercel build script for reproducible builds.
- Added a Windows PowerShell release-check script at `scripts/verify_codex.ps1` to run dependency resolution, analysis, unit/widget tests, Web build and Windows build.
- CI and Vercel build scripts now fail clearly if `flutter pub get` changes the tracked `pubspec.lock`, preventing a release from silently using an uncommitted dependency graph.

### Remaining release gates

- The current `pubspec.lock` is stale relative to `pubspec.yaml`: the lockfile does not yet contain the new `excel_plus` / `pdf` dependency resolution. Run `flutter pub get` with Flutter 3.47.1 on the Windows development machine, review and commit the generated lockfile.
- Run `flutter analyze`, `flutter test`, `flutter build web --release`, and `flutter build windows --release` using the supplied PowerShell script. These checks have not been executed successfully in this environment because Flutter/Dart are not installed here.
- The previous Vercel preview build failed on an older commit because `pdf 3.12.0` conflicted with `excel_plus`'s XML dependency. The current branch raises the PDF constraint to `^3.13.1`; this fix still requires a successful dependency resolution and build.
- Vercel currently rejects new deployments with HTTP 402 due to the team daily deployment API limit (more than 100 deployments; retry after 24 hours). No new preview or production deployment was created.
- Latest branch commits have no successful CI/build result available yet. The PR remains Draft and unmerged. Do not merge or claim the white-screen issue is fully resolved until local checks and a live preview smoke test pass.
