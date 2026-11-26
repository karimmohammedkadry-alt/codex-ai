# Phase 43 – Test follow-up fixes

## Changes in this package
- Reworked the login smoke test to test `LoginPage` directly inside `MaterialApp` and `ProviderScope`, with Supabase readiness explicitly disabled. This avoids making a UI rendering test depend on GoRouter initialization or external Supabase configuration.
- Added `pumpAndSettle()` before checking rendered widgets.
- Moved the dashboard metric placeholder assertion before scrolling. The dashboard uses a lazily-built `ListView`, so metric widgets near the top are not guaranteed to remain mounted after scrolling to the bottom.
- Kept the existing dashboard checks for the team, insights, and activity sections.

## Validation status
These are source-level test corrections based on the supplied Flutter output. Flutter/Dart CLI is not available in this packaging environment, so this ZIP has **not** been run through `flutter analyze` or `flutter test` here. Run both on the Windows development machine before treating Phase 43 as verified.
