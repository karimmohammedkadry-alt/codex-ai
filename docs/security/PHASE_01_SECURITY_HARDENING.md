# CODEX SYSTEM — Phase 1 Security Hardening

Status date: 2026-12-08
Target branch: codex/phase-01-frontend-foundation
Supabase project: CODEX SYSTEM (oogqvkespiaevnmuvozb)
Scope: security review and safe source-level hardening. No production DB DDL, Auth setting, live data, secrets, or deployment was changed in this pass.

## 1. Verified baseline

- Supabase project is ACTIVE_HEALTHY, PostgreSQL 17.12, region eu-west-1.
- 21 public base tables were found; all 21 have Row Level Security enabled.
- 18 SECURITY DEFINER functions exist in public.
- Supabase Security Advisor reports 13 SECURITY DEFINER functions executable by authenticated users. These must be reviewed by call-site and intended API exposure; do not blanket-revoke because RLS policies call some helper functions.
- Supabase Security Advisor reports Leaked Password Protection disabled.
- Current inspected database session negotiated TLS 1.3 with TLS_AES_256_GCM_SHA384 (256-bit).
- PostgreSQL reports ssl=on and password_encryption=scram-sha-256.
- This does not prove SSL Enforcement is enabled for every incoming Postgres connection. The Dashboard SSL Enforcement setting still needs confirmation.
- Supabase project HTTP APIs (Auth, Data API, Storage, Realtime, Edge Functions) enforce HTTPS and support TLS 1.2/1.3 according to current Supabase documentation.
- Supabase documents AES-256 encryption at rest for customer data. Application-level encryption is a separate design decision for especially sensitive fields and secrets.
- The repository contains five SQL migrations, while the live project reports no migration records and has no supabase_migrations schema. Do not apply repository migrations or new DDL until a schema baseline and history-reconciliation plan are verified.
- The repository branch is not protected; no merge or production deployment was performed.

## 2. Source-level changes made on this branch

### Android transport
- Added INTERNET permission to the main Android manifest so release builds can use the network.
- Set android:usesCleartextTraffic=false to reject cleartext HTTP traffic from the Android app.
- This is source-level configuration only; a release APK still needs to be built and inspected to verify the merged manifest.

### Web response headers
- Added HSTS (max-age=31536000), X-Content-Type-Options, X-Frame-Options, Referrer-Policy, and Permissions-Policy to Vercel response headers.
- These headers are not live until a successful Vercel deployment. Deployment was not triggered or verified here.
- Content Security Policy is intentionally not added yet: Flutter Web's required asset, worker, and runtime sources must be inventoried first to avoid breaking the app with an incorrect policy.

## 3. Confirmed issues requiring database remediation

### Critical: non-delegable user administration
- set_codex_user_permission accepts any key present in public.permissions.
- has_codex_permission applies user overrides before role defaults for non-Owner users.
- Therefore users.manage can currently be granted to an Admin or Member through a direct Owner RPC call, even though the UI hides this option.
- Required database fix: reject users.manage in both set_codex_user_permission and clear_codex_user_permission, and make has_codex_permission('users.manage') return true only for the Owner role.
- A regression test was added at supabase/tests/phase45_security_regression.sql. It is intended to pass only after the database fix is applied in a reviewed migration.

### SECURITY DEFINER exposure
- Advisor reports 13 functions executable by authenticated. Some functions are intentionally called from policies or RPCs.
- Review each function's caller, auth.uid() checks, fixed search_path, object qualification, grants, and whether it needs to be exposed through PostgREST.
- Do not remove authenticated execution from shared RLS helper functions without redesigning dependent policies.

### RLS overlap
- app_users has two permissive SELECT policies with overlapping but non-identical predicates. PostgreSQL combines permissive policies with OR.
- Consolidate only after verifying Owner, Admin, Member, disabled-user, and self-profile read requirements with authenticated tests.

### Auth
- Enable Leaked Password Protection in Supabase Dashboard > Authentication > Settings > Password Security after confirming the desired production policy.
- Review password minimum length, rate limits, CAPTCHA/bot protection, MFA for Owner accounts, JWT lifetime, refresh-token rotation, and session revocation.
- Authorization must use trusted database/app metadata, never user-editable user_metadata.

### Edge Function
- codex-create-user currently emits Access-Control-Allow-Origin: *.
- It validates the caller with Auth and requires an active Owner row before using the service-role key, which is a useful authorization boundary.
- Replace wildcard CORS with an explicit CODEX_ALLOWED_ORIGINS allowlist after the production and preview web origins are confirmed. CORS is not a substitute for authentication or authorization.
- Keep SUPABASE_SERVICE_ROLE_KEY only in Edge Function secrets; never embed it in web, Android, or Windows client builds.

## 4. Encryption and protocol policy

- Web and mobile clients must use HTTPS only.
- Supabase HTTP APIs use TLS 1.2 or TLS 1.3; prefer TLS 1.3 where the platform negotiates it.
- Direct PostgreSQL and pooler connections must use SSL. For managed backend connections, use certificate verification (verify-full with the Supabase root certificate) where the driver supports it; sslmode=require encrypts but does not verify server identity.
- Never disable certificate validation or install a permissive bad-certificate callback.
- Keep modern AEAD cipher suites (for example AES-GCM or ChaCha20-Poly1305); do not re-enable deprecated TLS 1.0/1.1 or weak CBC-only compatibility.
- Supabase-managed at-rest encryption is AES-256. Do not invent a custom encryption scheme for ordinary database rows. For highly sensitive application fields, define a key-management and rotation model before field-level encryption.
- Passwords are managed by Supabase Auth; database password hashing setting observed is SCRAM-SHA-256. Do not store plaintext passwords.
- Secrets belong in Vercel/Supabase secret stores, never in source, public build variables, logs, or client code.

## 5. Pending validation and release gates

- Confirm Supabase Database > Settings > SSL Configuration has SSL Enforcement enabled. Check database clients first; enabling it disconnects existing non-SSL sessions.
- Confirm the deployed Vercel domain redirects HTTP to HTTPS and returns the new security headers.
- Build Android release and inspect merged manifest; verify cleartext HTTP requests fail and HTTPS API requests succeed.
- Review Windows/Tauri network permissions and CSP configuration before release.
- Add explicit CORS origin allowlist once production and preview origins are known.
- Reconcile all five repository migrations against the live schema and choose a tracked migration-history strategy before any DDL.
- Apply the non-delegable users.manage fix only after the migration baseline is verified; run the new regression SQL in staging.
- Run authenticated RLS CRUD tests, Flutter analyze/tests, Android release QA, and web security-header checks. These tests have not been run in this pass.

## 6. Current scope statement

No live database schema, RLS policy, database grant, Auth configuration, password policy, network restriction, SSL Enforcement setting, secret, user row, or production deployment was changed. Changes in this pass are committed only to the existing feature branch.


## Vercel and Supabase connection update (2026-12-08)

- Verified default production domain: `https://codex-system-three.vercel.app`.
- Added production-only Vercel build configuration for the Supabase project URL, publishable key, and production app environment. No service-role secret was placed in client variables.
- Build script now reads environment values from Vercel and fails closed for missing production Supabase configuration. Preview builds do not inherit production database credentials.
- Deployed `codex-create-user` Edge Function version 2 with exact-origin CORS allowlisting for the default Vercel domain; JWT verification remains enabled.
- Vercel SSO protection now applies to previews only; production default domain is not blocked by team SSO.
- Fixed six Dart compilation issues found in the previous failed build.
- Vercel deployment API currently rejects new deployments with a 24-hour daily deployment limit. The corrected build has not yet been compiled/deployed, so live-site behavior is not certified.
- No production database schema, RLS, live data, or secrets were changed.
