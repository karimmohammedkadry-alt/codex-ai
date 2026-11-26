# Phase 37 — CRM Timeline & Follow-ups

## Delivered
- Added a CRM activity domain model for calls, emails, meetings, notes and follow-ups.
- Added a repository interface and an in-memory demo implementation.
- Added Riverpod providers/actions for listing, saving and deleting CRM activities.
- Added a CRM timeline screen with activity summaries, client association, follow-up dates, priorities, overdue indication, completion action and delete confirmation.
- Added a route at `/crm` and an entry in the More navigation menu.
- Added repository tests for ordering, client filtering, save/update and delete.

## Architecture constraints
- No Firebase or persistent database integration was added in Phase 37.
- CRM data is in-memory demo data and is lost when the app process ends.
- The existing client list is read through its current provider; CRM activity persistence remains isolated behind `CrmRepository`.

## Verification
- Source files and archive structure were checked after packaging.
- Flutter tests, `flutter analyze`, and APK build were not run because Flutter/Dart SDK availability was not established in this execution environment.
- The tests in `test/crm_module_test.dart` are authored but not confirmed as passing.

## Known limitations
- Activities are currently associated with clients only; no automated event capture from quotations, invoices or payments is implemented.
- Follow-up reminders are displayed in-app only; no background or push notification scheduling is implemented.
- Activity editing and attachment support are not part of this phase.
