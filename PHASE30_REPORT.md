# CODEX System 2.0 — Phase 30: Security & Access Control

## Implemented source changes
- Added `CodexRole` (admin, manager, employee) and a centralized permission policy.
- Added Firebase custom-claims reader. Missing or unknown roles fail closed to the least-privileged employee role.
- Added GoRouter route guards: employee can access clients/tasks and self-service settings/profile; manager can additionally access sales and reports; admin can access all registered sections.
- Added `firestore.rules` template aligned with the current `users/{uid}/clients`, `sales`, and `tasks` data layout. Per-user CRM data is owner-scoped; the user profile document can also be managed by an admin claim.
- Explicitly denies client access to `/auditLogs`; trusted audit ingestion must be implemented by a backend/Cloud Function.
- Added unit tests for role mapping and policy decisions.

## Required external setup (not performed)
- Assign `role` custom claims (`admin`, `manager`, `employee`) using a trusted Firebase Admin SDK environment. The mobile app cannot safely grant its own role.
- Review and deploy `firestore.rules` to the correct Firebase project. Rules are supplied as a template and have not been deployed or emulator-tested.
- Existing Firestore data access remains user-path scoped; this phase does not implement cross-user/team sharing or an admin console for assigning roles.
- A trusted immutable audit log, server-side permission enforcement for privileged business actions, and Cloud Functions are not implemented in this phase.

## Validation
- Source and route integration inspected.
- Test file authored but not executed.
- Flutter/Dart SDK unavailable in this environment; `flutter analyze`, `flutter test`, and APK build were not run.
- ZIP integrity checked after packaging.
- The supplied rules template also restricts client writes and sales reads/writes to manager/admin claims, while allowing the owner to manage their own tasks. Employee clients access is read-only at the Firestore rules layer.


## Superseded by Phase 40
This document records the historical Phase 30 implementation. The current route policy now reads the CODEX business role from `codex_role` (with temporary legacy fallback), and the dormant Firestore adapters/rules were removed during Phase 40. Do not deploy the historical Firestore rules as the current CODEX data security policy.
