# CODEX Supabase connection configuration

Configured project URL: `https://oogqvkespiaevnmuvozb.supabase.co`

The Flutter launch/build scripts in this folder pass the public publishable key through Dart compile-time defines. This key is intended for client applications; database access must still be protected by RLS.

## Run on Windows
Double-click `run_windows.bat` or run it from Command Prompt.

## Run on Android
Connect an Android device with USB debugging enabled, then run `run_android.bat`.

## Release builds
- Windows: `build_windows.bat`
- Android APK: `build_android_apk.bat`

## Live Supabase project status (26 Nov 2026)
- Target project: `oogqvkespiaevnmuvozb`.
- The four schema migrations have been applied to the live database in order, with the multi-Owner correction: the role conversion preserves existing `owner` rows, and the single-Owner unique index is intentionally omitted.
- The live database currently contains the full 21-table CODEX schema, the Owner/Admin/Member permission matrix, and RLS policies.
- KARIM and Hema are both active Owners in `app_users`.
- `codex-create-user` exists and is ACTIVE with JWT verification enabled. The source wording has been corrected in this package; the deployed function version has not yet been replaced with that wording update.

## Remaining Dashboard / release checks
1. Disable public sign-ups in Supabase Auth.
2. Confirm the Edge Function secrets are configured server-side (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`).
3. Enable leaked-password protection in Supabase Auth security settings.
4. Build and test the Web target on a machine with Flutter installed. This source archive does not yet contain a generated `web/` platform directory.
5. Run the regression SQL tests in a disposable/staging project, then perform authenticated Owner/Admin/Member tests against the live project.
6. Never place the service-role key in Flutter, scripts, or source control.

SQL was applied directly to the live project and is not yet reconciled into the Supabase CLI migration-history table. Before using `supabase db push`, synchronize the live schema with local migrations to avoid replaying already-applied migrations.


## Username identity mapping
The Flutter login converts a username to `<normalized-username>@codex.invalid`. The Auth email for each existing account must match that identity; the real contact email remains in `public.app_users.email`. See `AUTH_USERNAME_MAPPING.md` for the two initial Owner accounts and the verification query.
