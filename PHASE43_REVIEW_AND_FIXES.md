# CODEX Phase 43 — Static Review & Follow-up Fixes

Date: 24 November 2026

## Review performed
- Inspected the username/password authentication service and login configuration.
- Inspected the user-management repository and Supabase Edge Function.
- Inspected the Owner/Admin/Member and username-auth migrations, bootstrap SQL, and regression SQL.
- Searched Flutter runtime source for Firebase Auth/Core initialization and direct client writes to `app_users` / `user_permission_overrides`.

## Finding fixed
The Phase 41 RBAC migration restricted `user_permission_overrides` SELECT access to Owner only, while the Flutter `AccessControlService` loads the signed-in user's overrides for every role. This would make Admin/Member policy loading fail against live RLS. The Phase 43 username-auth migration now replaces that policy with `overrides_select_self_or_owner`, allowing an active user to read only their own overrides and allowing Owner to inspect all overrides. The Phase 43 SQL regression test now checks that this policy exists.

## Static review results
- No Firebase Auth/Core dependencies or initialization references were found under Flutter `lib/` or `pubspec.yaml`.
- No direct client-side insert/update/delete calls against `app_users` or `user_permission_overrides` were found in Flutter `lib/`.
- The Flutter client configuration uses only the Supabase URL and publishable/anon key; the service-role key is documented as Edge Function-only.

## Not run / still required
This environment does not have Flutter, Dart, Deno, or `psql` installed, and no live Supabase project credentials/access were supplied. Therefore no claim is made that dependency resolution, analyzer, Flutter tests, SQL execution, Edge Function deployment, live sign-in, RLS, or Windows/Android builds pass.

Run in the project environment:

```bash
cd flutter_app
flutter pub get
flutter analyze
flutter test
```

Then apply all four migrations in the documented order to a staging Supabase project, run `supabase/tests/phase43_username_auth_regression.sql`, deploy `supabase/functions/codex-create-user`, bootstrap the first Owner, and test Owner/Admin/Member flows plus disabled-account revocation. Validate that the target Supabase Auth configuration accepts the reserved `@codex.invalid` identity before production rollout.

## Honest status
Phase 43 source has received a static review and one RLS policy mismatch has been corrected. Phase 43 remains **partially implemented / not production verified** until the runtime, staging database, security, and platform acceptance checks pass.
