# CODEX — Phase 7 Final Integration & Operational Readiness Audit

**Audit date:** 2026-12-20  
**Repository:** `karimmohammedkadry-alt/codex-ai`  
**Branch:** `codex/phase1-core-redesign-ai-foundation`  
**Production Supabase project:** `oogqvkespiaevnmuvozb` (`CODEX SYSTEM`)

## Executive decision

**Phase 7 is in progress; release readiness is not established.**

The permission-RPC integration migration has now been applied successfully to Production and verified. The dependent AI and Social Edge Functions were reviewed against the new RPC and their authorization paths. No Edge Function was redeployed, and no live OAuth or Social sync operation was triggered.

## 1. Production database and migration

- Project status: `ACTIVE_HEALTHY`; PostgreSQL 17.12; region `eu-west-1`.
- Public base tables: **89**.
- Public tables without RLS: **0**.
- Production migration ledger: **172** entries after this migration.
- New applied migration: `20261220200643_expose_authenticated_codex_permission_check`.
- Repository migration source: `supabase/migrations/20261220200000_expose_authenticated_codex_permission_check.sql`.

The migration creates `public.has_codex_permission(text)` as a narrow `SECURITY INVOKER` wrapper over `private.has_codex_permission(text)`. It accepts only a permission key and evaluates the current caller; it does not accept a target user.

### Verified function privileges

| Check | Result |
|---|---|
| Function exists in public schema | Yes |
| SECURITY INVOKER | Yes |
| Empty search_path | Yes |
| EXECUTE for authenticated | Granted |
| EXECUTE for anon | Revoked |
| EXECUTE for PUBLIC | Revoked |
| Migration recorded in Production ledger | Yes |

The private implementation checks the caller's identity and role, applies Owner-only handling for `users.manage`, and resolves individual override, active permission template, department permission, then role permission. A disabled role returns false. The wrapper itself does not elevate privileges.

## 2. Live data preservation

Read-only counts observed during the review:
- Application users: **3**.
- Clients: **264**.
- Social accounts: **2**.
- Audit records: **1,038**.

No business records, Social accounts, tokens, connections, or content were modified.

## 3. Edge Function review

The Production project reports **11 active Edge Functions**.

### AI assistant — `codex-ai-assistant` (version 7)

- Requires a Bearer session and validates it with Supabase Auth.
- Calls the new public `has_codex_permission` RPC for `ai.view`.
- Reads operational and financial data through the caller-scoped client, so RLS still limits visible rows.
- Inserts proposed actions into `ai_action_logs`; the live INSERT policy requires active account, `ai.view`, caller-matching `requested_by_uid`, bounded action count, and pending/approved state consistency.
- No direct action execution occurs in this function; proposals are recorded for the approval workflow.

**Follow-up:** the function checks whether `GEMINI_API_KEY` exists before checking `ai.view`. This can disclose provider-configuration availability to a signed-in user without AI permission. Reorder the checks so authorization happens first. No Edge Function deployment was performed.

### Social OAuth start — `social-oauth-start` (version 1)

- Requires and validates a signed-in session.
- Calls the new public RPC for `social.manage`.
- Reads the target social account through the caller-scoped client and RLS.
- Creates a random, hashed, short-lived OAuth state and a PKCE verifier for TikTok.
- Provider credentials are read from server-side secrets.

### Social OAuth callback — `social-oauth-callback` (version 1)

- Public callback is expected for provider redirects.
- Consumes a matching, unexpired OAuth state atomically and only once.
- Exchanges the provider code server-side and stores tokens through the server-side token RPC.
- Returns a no-store response and escapes displayed error text.

**Follow-up:** `owner_uid` is stored in OAuth state but is not revalidated against the current active user and `social.manage` permission at callback time. State is random, hashed, short-lived, and single-use, but permission revocation during the OAuth window is not enforced. Consider checking the initiating owner is still active and authorized before persisting provider credentials. No live OAuth attempt was made.

### Social sync — `social-sync` (version 1)

- User-originated requests validate the session and require `social.manage` through the new public RPC.
- Internal scheduler requests use the service-role bearer only after the scheduler validates its separate cron secret through `verify_social_sync_cron_secret`.
- User-originated account reads remain subject to RLS.
- Sync uses server-side stored tokens and records run outcomes.

No sync was triggered, to avoid changing existing Social state or consuming provider API quota.

### Social scheduler — `social-sync-scheduler` (version 2)

- Requires a configured cron secret.
- Verifies the candidate against the database function before loading connected accounts.
- Uses the service-role key only for internal calls to the sync function.
- The service-role bypass is therefore behind the separate scheduler secret check.

### Username login — `codex-username-login` (version 5)

- `verify_jwt=false` is expected for a password-login entry point.
- Uses Supabase Auth to verify the password and returns a user-scoped session.
- Uses a generic error for missing, inactive, or invalid credentials.

**Follow-up:** username lookup occurs before the Supabase Auth password attempt. Nonexistent/inactive username probes do not reach the Auth password endpoint's normal attempt throttling. Add an explicit edge-level rate limit or a common throttling mechanism for all lookup outcomes. No credential attempts were made.

### User creation — `codex-create-user` (version 4)

- Validates the caller session.
- Requires an active Owner before using the service role.
- Restricts new accounts to Admin or Member.
- Rolls back the Auth user and profile if profile insertion or audit insertion fails.

### Automation — `codex-automation-engine` (version 4)

- Current endpoint is retired and returns HTTP 410; it states that automations are processed by database event triggers. This is intentional endpoint retirement, not an active automation executor.

## 4. RBAC, RLS and business workflows reviewed

- **RBAC:** app-user, role, department, individual override, and permission-template operations were compared with live policies and function definitions.
- **CRM:** client activity and assignment policies were reviewed against repository direct operations.
- **Sales:** opportunity read scope is owner/creator unless the caller has sales.manage; mutation requires sales.manage.
- **Finance:** payment and expense access requires finance.view/finance.manage; invoice-linked payments are restricted to the atomic invoice payment RPC path.
- **Subscriptions:** separate view/manage permissions are present.
- **Projects:** read scope is project owner/member unless projects.manage; mutations require projects.manage.
- **Tasks:** reads are scoped to assigned/created tasks unless team-management permission applies; mutations require task-management permission.
- **Social content:** create/edit/delete are separately gated; status transitions use the dedicated permission-checked RPC.
- **AI action logs:** insert and read policies require ai.view and caller identity for requested_by_uid.

These checks are schema/source reviews, not end-user runtime impersonation tests. Positive and negative Owner/Admin/Member/disabled-user cases remain unverified.

## 5. Security Advisor and remaining risks

Current Supabase Security Advisor warnings observed:
- **26** authenticated-callable SECURITY DEFINER functions.
- **1** leaked-password-protection warning.

The SECURITY DEFINER count is an advisor warning, not proof that all 26 functions are exploitable. Reviewed functions use an empty search_path and many contain explicit caller/permission checks, but every function still requires a complete authorization review and role-matrix evidence. Do not mark the warnings as cleared.

Leaked-password protection remains disabled and needs an owner decision/configuration review.



## 6A. Follow-up source fixes committed (not deployed)

The following source changes are committed on the development branch only:

- `codex-ai-assistant`: the `ai.view` permission check now runs before the Gemini secret availability check, avoiding provider-configuration disclosure to unauthorized signed-in users.
- `social-oauth-callback`: after atomically consuming the OAuth state and before provider token exchange/persistence, the callback calls a service-role-only `is_codex_user_authorized` RPC to revalidate that the initiating user is still active and still has `social.manage`.
- `codex-username-login`: adds distributed, atomic throttling before username lookup: 30 requests per IP digest and 5 requests per username+IP digest in a 15-minute window. Only SHA-256 digests are stored; raw username/IP values are not stored. Rate-limit RPC errors fail closed with HTTP 503; blocked attempts return HTTP 429.
- New migration: `20261220203000_secure_oauth_owner_revalidation_and_login_rate_limits.sql`. It creates the private rate-limit table and two service-role-only RPCs. It is **not applied to Production**.

No Edge Function was deployed. Production Edge Function versions therefore remain unchanged. These source edits have not been built or runtime-tested.

Production preflight confirmed `social_oauth_states.owner_uid` is text and the permission-template columns required by the helper are present. The new rate-limit table and both RPCs do not yet exist in Production. The pending migration includes an index for stale rate-limit cleanup.

## 6. Remaining Phase 7 exit gates

| Gate | Status | Required evidence |
|---|---|---|
| Permission-RPC migration | **Applied and verified** | Complete |
| AI permission-check ordering | Source fixed; not deployed | Separately authorized Edge Function deployment and runtime check |
| OAuth callback revocation handling | Source fixed; migration pending | Apply supporting migration, deploy callback, then test revoked-user callback |
| Username login throttling | Source fixed; migration pending | Apply supporting migration, deploy login function, then verify 429 and window reset |
| Owner/Admin/Member/disabled-user matrix | Not runtime-verified | Positive and negative UI, RPC, RLS and Edge Function checks |
| Remaining SECURITY DEFINER warnings | Open review | Function-by-function authorization evidence |
| Leaked-password protection | Open configuration item | Owner decision and Auth setting review |
| Backup and restore readiness | Not verified | Current backup inventory and isolated restore drill |
| Desktop/Tablet/Android behavior | Not verified | Approved responsive smoke checks |
| Build/Tests/Analyzer | Not run | Separate user authorization required |
| Production deployment | Not performed | Separate explicit authorization required |

## 7. Execution boundaries respected

- The earlier permission-RPC migration was applied under explicit authorization. The new OAuth/rate-limit migration is committed only and has not been applied.
- No Edge Function deployment.
- No GitHub merge to `main`.
- No Vercel deployment or build trigger.
- No Build, Tests, or Analyzer run.
- No Social connection, token, content, or sync changes.
- Logs work remains deferred to the designated final step of Phase 7.
- No Payroll, Leave Management, electronic-signature feature, or standalone Document Center scope was introduced.

## Final status

**Phase 7 remains in progress.** The permission-RPC mismatch is fixed at the database layer and its grants are verified. Source-level fixes for AI permission-check ordering, OAuth callback owner revalidation, and distributed username-login throttling have now been committed to the development branch. The supporting migration is committed but **not applied to Production**. Edge Functions have not been redeployed, so live behavior remains unchanged until the migration is approved and the functions are separately authorized for deployment. Runtime role-matrix, backup/restore, and cross-platform verification remain open. Phase 8 responsive and cross-device consolidation follows after the Phase 7 exit gates are closed.

## 6B. Migration source integrity blocker

A subsequent line-range inspection of `supabase/migrations/20261220203000_secure_oauth_owner_revalidation_and_login_rate_limits.sql` found that the committed file is malformed and must not be applied:

- The `CREATE TABLE` statement is truncated immediately after the `key_hash` check expression; the closing quote, check terminator, remaining columns, and table terminator are missing at that location.
- The login RPC's hash-validation condition is also truncated before its closing quote and boolean expression.
- A detached `or p_limit is null ...` fragment and a second copy of table/function definitions appear after the function comments.
- The result is not a valid, internally consistent migration source. The earlier preflight only checked schema compatibility; it did not establish SQL syntax validity.

**Disposition:** migration remains unapplied and is now explicitly blocked pending a clean, single-definition rewrite and source review. Do not apply it to Production. The OAuth callback and username-login source changes depend on the RPCs from this migration and must not be deployed until the corrected migration is applied under separate explicit authorization. No Production data or Edge Function state was changed by this finding.

## 6C. Corrected migration source review

The malformed pending migration was replaced on the development branch with one clean, single-definition SQL script.

- Rebuilt `private.codex_login_rate_limits` with a SHA-256 digest key, bounded window counters, an indexed `updated_at`, RLS enabled, and no grants to `public`, `anon`, or `authenticated`.
- Rebuilt the target-user permission helper using the same effective-permission precedence observed in the live `private.has_codex_permission`: active account, Owner special case, individual override, active permission template, department default, then role default.
- Restricted both public RPC wrappers to `service_role`; the login limiter also validates the JWT role claim and rejects invalid digest/limit/window parameters.
- Replaced the earlier deprecated `auth.role()` check with the JWT role claim check.
- Read-only Production catalog inspection confirmed the referenced columns exist on `app_users`, `user_permission_overrides`, `user_permission_template_assignments`, `permission_templates`, `permission_template_items`, `department_permissions`, `role_permissions`, and `social_oauth_states`.
- The corrected SQL was inspected in three contiguous ranges after commit. This is source review only, not database execution or a successful migration test.

**Disposition:** corrected migration source is committed but remains unapplied. OAuth callback and username-login Edge Function changes remain undeployed and dependent on this migration. Production migration application and Edge Function deployment still require separate explicit user approvals.


## 8. 2026-12-20 execution addendum — supersedes earlier pending statuses

This addendum is the current state of Phase 7 and supersedes earlier statements in this document that the corrected OAuth/rate-limit migration was pending or that the three dependent Edge Functions were not deployed.

### Production migration applied and verified

- Applied migration: `20261220201525_secure_oauth_owner_revalidation_and_login_rate_limits`.
- Confirmed in the Production migration ledger.
- Confirmed `private.codex_login_rate_limits` exists with RLS enabled.
- Confirmed `anon` and `authenticated` cannot SELECT the private rate-limit table.
- Confirmed `anon` and `authenticated` cannot EXECUTE either server-only RPC.
- Confirmed `service_role` can EXECUTE `public.is_codex_user_authorized(text,text)` and `public.consume_codex_login_attempt(text,integer,integer)`.
- The migration was applied after explicit user approval. No OAuth state, Social token, account, content, or client record was modified by the migration.

### Edge Functions deployed

Production deployment results:

| Function | Previous version | Deployed version | JWT verification |
|---|---:|---:|---|
| `codex-ai-assistant` | 7 | 8 | true |
| `social-oauth-callback` | 1 | 2 | false |
| `codex-username-login` | 5 | 7 | false |

All three functions report ACTIVE after deployment. The assistant deployment included its shared structured logger dependency. The OAuth callback now revalidates the initiating active user's `social.manage` permission before exchanging or storing provider credentials. The login endpoint applies distributed 15-minute fixed-window limits before username lookup: 30 attempts per IP digest and 5 per username+IP digest. Login rate-limit keys were further hardened to HMAC-SHA-256 using the server-only service-role key as the HMAC key; the database still stores only 64-character hex digests, and no new secret was required. The HMAC change was committed to the development branch and deployed as login version 7.

No live password attempts, OAuth round-trip, or Social sync were triggered. Function deployment status and configuration were verified through the Supabase function inventory.

### Authorization and advisor review

- A read-only claim-context check resolved the active Owner correctly and returned Owner-only `users.manage=true`.
- The sampled Admin resolved as active Admin and did not inherit Owner-only `users.manage`, `ai.view`, or `finance.manage` permissions by default. Admin access remains delegated by configured permissions, not automatically elevated.
- Production currently has two active Owners and one active Admin; there is no active Member account, so the Member runtime matrix cannot be sampled without creating a test account. No test user was created.
- All 26 authenticated-callable `SECURITY DEFINER` warnings have `search_path=''`; none grants EXECUTE to `anon`. The reviewed RPC bodies enforce caller identity, active-account checks and/or specific role/permission checks appropriate to each operation. These are exposed atomic business RPCs used by the app; blanket revocation would break supported workflows. The Supabase advisor warning remains because authenticated users can call these guarded RPCs. It is not being represented as cleared.
- The private rate-limit table's RLS-without-policy INFO finding is intentional: only the service role has table privileges; anon/authenticated have none.
- Security Advisor still reports leaked-password protection disabled.
- Performance Advisor reports three multiple-permissive-policy warnings on attendance schedule/shift tables. They are optimization findings, not evidence of an authorization bypass; no policy rewrite was applied without a separately reviewed migration.
- Health Advisor returned no findings at the time of this review.

### Backup, restore, and operational constraints

The CODEX Supabase organization is on the Free plan. Current Supabase documentation states that automated daily database backups are provided on Pro, Team, and Enterprise plans; Free-plan projects should create regular CLI database dumps and keep off-site copies. See [Supabase Database Backups](https://supabase.com/docs/guides/platform/backups).

No backup inventory or independent restore proof was available through the connected Supabase tools. A production restore was deliberately not attempted: it can make the project unavailable and roll database state backward. No isolated restore target exists, consistent with the user's instruction not to create a separate test environment. Therefore backup/restore readiness remains an open release gate. Enabling a paid plan or arranging an external off-site backup requires an owner decision and any applicable cost approval.

Leaked-password protection is **not available on the current Free plan**; Supabase documentation lists it as Pro Plan and above. It therefore cannot be enabled merely by changing a dashboard toggle on the current plan. An upgrade is a paid plan decision and was not made. Documentation: [Supabase Password Security](https://supabase.com/docs/guides/auth/password-security).

### Cross-platform, build, and runtime verification

- No Build, Tests, or Analyzer were run. The user had asked to defer these until the final verification window, and no separate isolated test environment is available. No production credentials were exercised as test credentials.
- The Member role matrix remains unverified because no active Member exists in Production.
- Desktop, Tablet, and Android smoke checks remain open for Phase 8's responsive consolidation; they cannot be truthfully marked complete from database/function inspection alone.
- Login CORS origins are restricted in the deployed login function to the three explicit Vercel origins in source. Vercel project-domain verification could not be completed because the connected Vercel team scope returned an authorization error; do not assume a custom production domain is covered until the project domains are checked.

### Current Phase 7 disposition

**Core migration and three Edge Function deployments are complete and verified at the control-plane level. Phase 7 is not yet fully closed.** Remaining exit gates are: owner enabling leaked-password protection, establishing an off-site backup/restore plan appropriate to the Free plan, confirming the production frontend origin against the login CORS allowlist, deciding whether to consolidate the three attendance policy pairs, and completing the final permitted build/runtime verification and available cross-platform smoke checks. No Vercel build/deployment, GitHub merge to main, production restore, social sync, or user data mutation was performed.

## 9. Final Logs implementation step — 2026-12-21

The previously deferred Logs implementation step has now been addressed at the source/UI layer, as the final implementation item carried over from Phase 7:

- The Owner-only System Logs page remains explicitly Owner-gated through the access policy and is available at `/settings/system-logs`.
- System Logs are intentionally session-local diagnostics (up to 500 captured entries); the UI explicitly tells the Owner that they do not include server-side or historical events and are not retained after the app closes. This is not represented as centralized server logging.
- System Logs metric cards now reflow to one, two, or three columns according to available width; filter controls wrap on narrow screens; long entry titles are ellipsized; search follows the active locale direction.
- The separate Audit Logs page at `/audit` continues to query the append-only `audit_logs` table with a 300-row cap, supports search/filter and redacts sensitive-key values in displayed before/after JSON. Its page direction now follows the selected locale, its details dialog scales to narrow viewports, and long row labels are constrained.
- Route-level access policy maps `/audit` to `viewAuditLogs`; `/settings/system-logs` is Owner-only. The Audit Logs data query remains subject to the Production table's RLS policy; this source review does not substitute for the runtime role/RLS verification in the comprehensive review stage.
- No logging migration, Production database change, or Edge Function deployment was performed in this final UI pass. No log data was deleted or modified.

**Disposition:** the deferred Logs UI implementation pass is complete at source level. Centralized durable server logs are not claimed: System Logs are session-local, while Audit Logs are database-backed business audit records. Authorization/RLS behavior and responsive rendering still require Stage 3 verification. Build, analyzer, tests, and device checks remain deferred to Stage 3.

### Production Audit Logs access verification — read-only

A read-only Production catalog check confirmed that `public.audit_logs` has RLS enabled and a single SELECT policy whose predicate is `private.has_codex_permission('audit.view')`. The application permission enum maps `viewAuditLogs` to the same `audit.view` key. Current default role permissions are Owner=true, Admin=false, Member=false; the live project currently has two active Owners and one active Admin. This is catalog/configuration evidence, not a simulated request as each user. The Owner-only System Logs page is separately guarded in the application access policy and contains only current-session client diagnostics.
