# Phase 19 — Session & Access Control

This patch builds on the Phase 18 minimal-login project.

## Changes
- GoRouter is now provided through Riverpod.
- Router redirects unauthenticated users away from protected `/home` routes to `/login`.
- Authenticated users are redirected away from `/login` to `/home`.
- Router refreshes from the authentication user stream.
- Home includes a sign-out action that invokes Firebase sign-out and returns to login.
- Firebase-not-initialized state leaves routing at login (auth operations still require Firebase setup).

## Login UI decision preserved
Login remains username + password only; no password reset, signup, Google, or additional options.\n
## Known limitation
The current Firebase Auth service still accepts an email address as the username field. A true username-to-account lookup requires a backend mapping/service and is not implemented in this phase. Firebase Auth configured session persistence is used; no custom token storage was added.

## Verification
The archive and source files were inspected/validated. Flutter SDK is not installed in this environment, so `flutter analyze`, widget tests, and Android build were not run.
