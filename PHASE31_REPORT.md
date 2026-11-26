# Phase 31 — Application Architecture & Navigation

## Implemented source changes
- Added a shared authenticated `AppShell` used by all signed-in routes through GoRouter `ShellRoute`.
- Added consistent primary navigation for Home, Clients, Sales, and Tasks.
- Added a More sheet for Notifications, Reports, Profile, and Settings.
- Added a responsive layout: bottom navigation on compact widths and NavigationRail on wide layouts.
- Added locale-aware RTL/LTR direction handling inside the shell.
- Removed the old Home-only navigation bar so navigation is owned centrally by the application shell.
- Preserved the login route outside the authenticated shell and retained existing feature route paths and redirect/access-policy logic.
- Added a widget test for the shell's primary and secondary navigation.

## Scope boundaries
- This phase is navigation and app-shell architecture only. It does not add a backend, database, or new business modules.
- Feature pages retain their existing app bars and content. The shell supplies shared navigation, not a duplicate global app bar.
- The More sheet is an in-app navigation surface; role-aware hiding of destinations remains dependent on the access policy work and is not newly implemented here.

## Validation
- Source files and route declarations were inspected after edits.
- `pubspec.yaml` was parsed successfully with Python YAML.
- ZIP archive integrity was checked with `unzip -t`.
- Flutter SDK is not available in this environment; `flutter analyze`, widget tests, and Android builds were not run.
