# CODEX System 2.0 — Phase 27: Reports & Export

## Source changes
- Added a Reports screen aggregating the existing clients, sales, and tasks providers.
- Added all-time, last-30-days, and last-90-days filters for dated sales/tasks. Client totals remain current totals because the client model has no creation timestamp.
- Added client status counts, sales counts and won revenue, active pipeline value, and task completion/overdue counts.
- Added CSV summary export by copying UTF-8 CSV text to the clipboard.
- Registered `/reports` and added a Dashboard entry point.
- Added a small test for the domain status categories used by the report.

## Scope and limitations
- CSV is copied to the clipboard; no direct file download or PDF export is implemented.
- Client counts are not date-filtered because the current Client model does not expose a created-at field.
- Report figures reflect whichever data source the existing repositories provide (Firestore when Firebase bootstrap is initialized, otherwise demo repositories).
- No repository schemas, Firebase project settings, or security rules were changed.
- Flutter SDK was unavailable; `flutter analyze`, `flutter test`, and APK build were not run. ZIP integrity was checked separately.
