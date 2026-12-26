# CODEX Production Security and Release Review — 2026-12-26

## Scope and method

Read-only review of the live Supabase Production catalog, Auth security advisories, Edge Function inventory, and recent service logs. No Production data, schema, permissions, secrets, Auth settings, or Edge Function deployments were changed.

## Database security catalog

Observed on 2026-12-26:

- 89/89 public base tables have Row Level Security enabled.
- 37 public SECURITY DEFINER functions are executable by authenticated.
- 0 public SECURITY DEFINER functions are executable by anon.
- All 37 authenticated-executable functions have an empty/fixed search_path.
- The private identity helper private.current_firebase_uid() resolves the caller from auth.uid(), validates the JWT session against auth.sessions, and requires an active public.app_users record.
- private.current_codex_role_key() resolves only an active account; disabled/missing users map to disabled.
- private.has_codex_permission() denies when no active caller exists, reserves users.manage for Owner, and applies user overrides, active department templates, department defaults, then role defaults.
- Private helper execute grants were inspected: the identity/permission helpers are callable by authenticated users as needed; none of the 37 exposed public functions are executable by anon.

The Supabase linter still reports the 37 authenticated-executable SECURITY DEFINER functions as WARN. This is an exposure/catalog warning, not proof of a vulnerability. Their intended RPC use is guarded by active-session/role/permission checks. A full adversarial test for every function (cross-user IDs, role boundaries, replay/race behavior, and malformed payloads) remains outstanding and must not be represented as completed.

Two AI task/action functions were manually inspected because they contain dynamic-looking execution-related names. Their current definitions contain fixed, explicit SQL operations and no user-controlled dynamic SQL statement. Both require an active authenticated user and relevant AI/task permissions; the Agent task path additionally validates run ownership/manager status, enabled agent/tool state, finalized proposal equality, approval separation when required, and idempotent retry state.

## Auth and advisory findings

- Supabase Auth leaked-password protection is disabled. The current project plan/settings surfaced this as a WARN. No Auth setting was changed.
- The private codex_login_rate_limits table has RLS enabled and no policies; it is in the private schema and not exposed through the public REST schema. This is an INFO advisory, not evidence of public access.
- Recent log query: no HTTP 5xx responses were returned in the selected 24-hour window.
- Two HTTP 403 records were observed for OPTIONS requests to codex-username-login on 2026-12-25. The log records did not include an Origin value, so their cause is undetermined; do not infer a user-facing login outage from these two records alone.
- The username login Edge Function currently has an explicit allowlist of known application origins and returns 403 for a non-empty unrecognized Origin. Preview-origin login should be verified once a valid preview host is available.

## Release validation snapshot

On PR head 0b7a6b85479ad45d3262907857c7add938584b2e:

- Flutter Verification: success.
- Edge Function Verification: success.
- Web and Windows Build: success.
- Android internal debug APK: build job remained in progress at the time of this review. The workflow builds --debug, not a signed public release APK.
- No Production end-to-end business mutations were run. Safe read-only catalog/log checks are not substitutes for signed-in user journeys.

## Outstanding release blockers

1. Android build completion and artifact upload on the current PR head.
2. Rendered screenshot/device acceptance for desktop, tablet, and phone in Arabic RTL and English LTR, including light/dark.
3. Adversarial per-function authorization tests, preferably against an isolated test database. No such environment is configured/used in this review.
4. Signed-in end-to-end smoke tests with an explicitly designated test account and controlled test records. Avoid creating test records in live customer data.
5. Enable leaked-password protection through a supported Supabase plan/configuration, after owner approval.
6. Obtain a successful current-branch preview/build path for browser-based visual QA. No new Vercel deployment was initiated as part of this review.

## Conclusion

The read-only Production catalog review found strong baseline controls (RLS on all public base tables, fixed search paths, no anon execution for the reviewed SECURITY DEFINER functions, and active-session/permission helpers). It did not establish that every business flow is production-ready. CODEX is not yet approved for general customer launch until the remaining blockers above are closed.
