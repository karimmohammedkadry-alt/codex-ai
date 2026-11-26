# CODEX System 2.0 — Phase 32: Products & Services

## Delivered source changes
- Added a product/service domain model with type and active-state enums.
- Added a repository contract and an in-memory demo repository with sample products and services.
- Added Riverpod controller for listing, creating, updating, and deleting catalog entries.
- Added an Arabic RTL catalog screen with summary counts, text search, type/category filters, empty/loading/error states, and refresh.
- Added a validated create/edit dialog (name, SKU, category, non-negative price, description, type, status).
- Added delete confirmation.
- Registered `/products` and exposed Products & Services from the AppShell More menu.
- Added repository unit tests for sample data and CRUD behavior.

## Data and backend boundary
This phase intentionally remains frontend-first. `DemoProductsRepository` stores data in memory only. No Firebase, Firestore, backend, or durable local database integration was added. Data resets when the app process restarts. Product images, stock quantities, and inventory movements are deferred to later phases.

## Validation status
- `pubspec.yaml` parsed successfully with Python YAML parser.
- ZIP archive integrity checked successfully.
- Flutter/Dart SDK was not available in the environment; `flutter analyze`, `flutter test`, and APK/AAB build were not run. The test file is authored but not executed.
