# CODEX System 2.0 — Phase 28: Settings & User Preferences

## Implemented source changes
- Added a Settings screen with account/session summary, language preference, appearance preference, in-app notification toggle, and app version information.
- Added Arabic and English locale selection, connected to `MaterialApp.router`.
- Added Light and Dark theme selection, connected to `MaterialApp.router`.
- Added in-app notification preference toggle (preference state only; notification delivery behavior is not changed).
- Added `/settings` route and a Settings entry on the Home dashboard.
- Added a provider-level test for default preferences.

## Important limitations
- Preferences are held in Riverpod in-memory state only; they reset when the app process restarts. Persistent storage is not implemented in this phase.
- Account display uses the current Firebase Auth session when available; this screen does not edit account credentials or profile data.
- Notification toggle is a preference flag and is not yet wired to operating-system push notifications or all notification producers.
- Flutter SDK was not available in the authoring environment. `flutter analyze`, `flutter test`, and APK build were not run.
