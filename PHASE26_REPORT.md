# CODEX System 2.0 — Phase 26: Notifications & Reminders

## Implemented source changes
- Added an in-app Notifications Center screen.
- Added task-derived alerts for overdue tasks and tasks due within the next 24 hours.
- Added per-session dismiss/read actions and a mark-all-read action.
- Added empty, loading, and error states with retry.
- Registered `/notifications` in GoRouter and connected the dashboard bell button.
- Added a small test covering task status values used by notification filtering.

## Important scope and limitations
- These are in-app reminders derived when the screen loads; this phase does not schedule operating-system push/local notifications.
- Read/dismiss state is currently held in widget memory and resets when the screen/app is recreated; persistent read state is not implemented.
- Alerts are task-based only. Sale-status alerts and background reminders are not implemented.
- Firestore data is read through the existing tasks repository; no Firebase project configuration or security rules were changed.
- Flutter SDK was unavailable in the authoring environment. `flutter analyze`, `flutter test`, and APK build were not run. ZIP integrity is checked separately.
