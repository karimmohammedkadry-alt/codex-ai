# CODEX System 2.0 — Phase 25: Tasks & Activities

## Source changes
- Added task domain model with status and priority enums.
- Added repository contract, Firestore implementation under `users/{uid}/tasks`, and in-memory demo implementation.
- Added Riverpod repository/data/action providers.
- Added Arabic RTL Tasks screen with task creation, due-date selection, optional client association, priority, status changes, completion checkbox, overdue/open summaries, and confirmed deletion.
- Registered `/tasks` route and connected the Home dashboard tasks panel to it.
- Added a domain test for status/priority labels.

## Data behavior
- Firestore is selected only when the existing Firebase bootstrap reports initialized.
- Otherwise an in-memory demo repository is used; demo changes are not persistent across app restarts.
- Firestore security rules and project configuration still need verification in the target Firebase project.

## Validation
- ZIP integrity and source presence checked.
- Flutter/Dart SDK is unavailable in this environment. `flutter analyze`, `flutter test`, and APK build were not run.
