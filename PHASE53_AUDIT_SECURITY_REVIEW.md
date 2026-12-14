# Phase 53 — Audit Logs & Security Hardening

## Audit trail
- Audit Logs page now supports text search across actor UID, entity type, entity ID, and action.
- Added entity-type filter alongside insert/update/delete filters.
- Before/after JSON is recursively redacted for keys containing password, secret, token, authorization, or API-key markers.
- Audit page text now follows the `audit.view` permission instead of claiming the page is Owner-only.
- Existing audit history currently contains 187 entries.
- Added audit coverage for `contract_signatures`.
- Added a descending `created_at` index.
- Audit table is append-only: authenticated users cannot insert/update/delete; an explicit trigger blocks updates/deletes except direct postgres maintenance.

## Access hardening
- `get_chat_contacts()` SECURITY DEFINER RPC was removed.
- Replaced it with a narrow `chat_contacts` directory table containing only UID, display name, username, role, job title, and department.
- Directory rows sync from active `app_users` records.
- RLS allows reading the directory only to active users with `chat.view`.
- Chat UI now reads the restricted directory table.
- `can_manage_codex_users()` changed to SECURITY INVOKER.
- Unused legacy `is_codex_admin_or_manager()` RPC execution was revoked.
- Internal audit/automation/secret helper functions remain non-executable by authenticated users.

## Remaining Security Advisor items (historical Phase 53 snapshot)
At the original Phase 53 review, the advisor reported 11 authenticated-callable SECURITY DEFINER functions. A later read-only snapshot on 2026-12-14 reports 9:
- Role/identity/permission helpers are used by RLS policies and cannot be revoked without redesigning those policies.
- Client assignment and Owner-only user-management RPCs enforce explicit permission/Owner checks before making changes.
- Leaked Password Protection remains disabled.

## Manual Auth setting still required
The available Supabase project tools do not expose the Auth leaked-password protection setting, so it was not changed from this session. Enable it in Supabase Auth password security settings:
https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection

## Data safety
- No users, passwords, permissions, or business records were changed.
- No audit rows were edited or deleted.
- No sample audit events were inserted.

## Follow-up review — 2026-12-14

### Live Edge Function parity
- Read-only inspection confirms the deployed source exactly matches this branch for:
  - `test-api-integration` v5 (`verify_jwt = true`)
  - `codex-username-login` v4 (`verify_jwt = false`)
  - `check-infrastructure` v8 (`verify_jwt = false`)
- `generate-owner-weekly-pdf` remains a known deployment drift item: deployed v5 is older than the branch implementation. Do not deploy without a separate release review.

### Open SSRF hardening item
- `test-api-integration` and `check-infrastructure` resolve A/AAAA records and reject many private/reserved addresses before making outbound HTTPS requests.
- The outbound request still uses the hostname, allowing the HTTP runtime to resolve it again. The validated DNS answer is not pinned to the socket/TLS connection. This leaves a DNS-rebinding/time-of-check-to-time-of-use gap; same-origin redirects are revalidated but have the same gap.
- Do not mark SSRF protection complete. A correct remediation must pin the validated destination IP for the connection while preserving TLS SNI, hostname certificate validation, redirect validation, and rejection of all non-public IPv4/IPv6 ranges. A simple string check or one more DNS lookup is not sufficient.
- No outbound request was made to any user-configured integration or monitor during this review.

### Login abuse controls
- `codex-username-login` returns a generic invalid-credentials response for missing, inactive, and password-mismatch cases, reducing direct username enumeration.
- No application-level rate limiter or lockout is implemented in this function. Supabase Auth's password sign-in protections still apply when the function calls `signInWithPassword`, but this review did not retrieve the project's effective Auth rate-limit configuration or verify abuse thresholds.
- Added an 8 KiB streaming request-body limit to `codex-username-login`; oversized payloads are rejected with HTTP 413 before JSON parsing. This limits memory/CPU abuse from oversized login requests but is not a substitute for rate limiting.
- Treat per-username and per-source throttling, plus monitoring/alerting, as an open hardening item. Do not claim brute-force protection is fully verified.

- Added `supabase/tests/phase64_active_account_rls_regression.sql` to verify active, disabled, and unknown accounts against the new helper. It is a disposable-project regression script only; it has not been executed against Production or any other database.


### Bounded Edge Function request bodies
- Added shared `supabase/functions/_shared/request.ts` streaming JSON reader with a strict byte cap, malformed-body handling, and compatibility for empty request bodies.
- Applied limits to:
  - `codex-username-login`: 8 KiB
  - `codex-create-user`: 8 KiB; password length is now capped at 1,024 characters
  - `codex-ai-assistant`: 8 KiB (the prompt itself remains capped at 3,000 characters)
  - `test-api-integration`: 8 KiB
  - `check-infrastructure`: 2 KiB
- Oversized requests are rejected with HTTP 413. This limits request-body memory abuse; it is not a rate limiter.
- No Edge Function was deployed. Production continues to run the previously inspected versions until a separately approved deployment.

### Expanded special-use IP rejection
- Updated both `test-api-integration` and `check-infrastructure` validators to reject additional special-use IPv4 ranges and non-global/special-use IPv6 ranges, including IPv6 link-local/site-local and transition/documentation ranges.
- This narrows the address-classification gaps found in the previous review.
- **SSRF is still not considered fully remediated:** the runtime fetch still connects by hostname after the DNS check, so DNS rebinding/TOCTOU remains possible. A connection-pinned transport with correct TLS hostname validation is still required before closing this finding.
- The new request parsing and IP-range changes are repository-only changes and have not been executed or tested in Production.


### CI supply-chain hardening
- Pinned the third-party GitHub Actions used by the three repository workflows to immutable commit SHAs rather than moving major-version tags.
- Added `.github/dependabot.yml` for weekly GitHub Actions and Dart/Flutter dependency update proposals. Updates remain pull requests; no automatic merge is configured.
- Static workflow review found all three workflows declare `contents: read`; no `pull_request_target` workflow or write-capable token permission was found in the reviewed workflow files.
- Workflows were not dispatched or executed during this review.
- A repository-tree filename scan found only `.env.example` among environment/credential-like filenames and no tracked APK/AAB/EXE/DLL/ZIP artifacts. This is a filename-level check, not a full secret scan of all historical Git objects.

### Current Security Advisor snapshot
- 9 authenticated-callable SECURITY DEFINER warnings remain. These are the reviewed permission-gated RPCs and should not be blanket-revoked without redesigning their callers and policies.
- 1 warning remains for disabled leaked-password protection. It requires an explicit Auth dashboard setting change; it was not changed here.
- No production settings, Edge Functions, database objects, or user data were changed during this follow-up review.

### SSRF and active-account migration remediation — branch-only follow-up

- Added a shared strict IP parser for IPv4/IPv6 DNS answers and wired both outbound-check Edge Functions to fail closed unless every returned address is public. The IPv6 parser expands compressed forms before evaluating special-use ranges, including `2001::/23`, `2001:db8::/32`, 6to4, and `3fff::/20`.
- Added Deno regression cases for public addresses, private/reserved ranges, compressed IPv6, IPv4-mapped IPv6, and malformed/scoped inputs.
- Replaced the hostname re-resolution path with the pinned-IP HTTPS transport already introduced on this branch. The transport preserves the original hostname for TLS SNI/certificate validation and uses the vetted IP for TCP. Timeout handling now aborts connection setup, closes active sockets, and closes sockets that settle after the timeout. Webhook POST is still never retried after an ambiguous failure.
- Corrected the active-account migration's policy selection predicate so it can select non-Social `public` policies and non-Social `storage.objects` policies; the prior outer `schemaname = 'public'` condition accidentally excluded Storage.
- These are repository-branch changes only. Deno is not installed in the current review environment, so the new Deno tests, type checking, and hosted Edge Runtime checks have not been run. The SQL regression script has not been executed. Do not consider SSRF or RLS hardening runtime-verified, and do not apply the migration to Production as part of this stage.


### Final source-review follow-up — integration UI and report notifications

- Updated the non-Social Integrations page to avoid rendering raw exception text from database/function failures or raw stored `last_error` content in the main list. User-facing messages now direct the operator to retry or inspect the integration history instead of exposing unfiltered backend details.
- Updated weekly PDF generation to log notification-update failures explicitly after the report metadata has been committed. Notification delivery remains best-effort and does not incorrectly turn a successfully generated report into a failed generation response.
- These are source-only changes on the remediation branch. No Flutter/Deno tests, Supabase SQL execution, hosted Edge Runtime checks, or Production actions were performed.


### Integration history disclosure follow-up — 2026-12-14

- Removed `error_message` from the integration-check history query and UI. The history dialog now shows only the check timestamp, check mode, status, HTTP status, and response duration; raw backend error strings are not rendered to operators.
- This is a branch-only UI change. Flutter analysis/build/tests were not run, in accordance with the current validation constraints.
- The remaining account-creation rollback limitation is unchanged: Auth and `app_users` are separate systems of record and cannot be made atomic by the current handler. Failed cleanup is logged for manual reconciliation; no reconciliation table or automated repair process has been added.
- Login throttling beyond Supabase Auth's own 429 response remains unimplemented. Request-size limits are not rate limiting. Do not describe this as solved.


### Username-login input and lookup hardening — 2026-12-14

- Normalize submitted usernames to lowercase before validation and lookup, matching the account-creation normalization and the case-insensitive username uniqueness rule.
- Reject unexpected JSON fields so the login endpoint accepts only `username` and `password`.
- Keep case-insensitive lookup for existing mixed-case usernames, while escaping underscores so they are treated literally rather than as PostgREST ILIKE single-character wildcards.
- This does not add application-level rate limiting. Supabase Auth throttling/429 handling remains the only active throttling mechanism visible in this handler; no new database table, RPC, or production setting was introduced.
- No Deno tests or hosted Auth/Edge Runtime checks were run.


### User provisioning input and error-surface hardening — 2026-12-14

- The Owner-only `codex-create-user` Edge Function now accepts only the six fields used by the current Flutter client (`username`, `full_name`, `password`, `role`, `department`, and `job_title`). Unknown fields and non-string values are rejected instead of being silently coerced to strings.
- Added explicit length bounds for optional department and job-title values, while retaining the existing username, full-name, password, and Admin/Member role constraints.
- The Users page no longer displays raw exception strings from user-list, permission-list, or account-management failures; it shows neutral recovery guidance instead.
- These changes are branch-only. They do not solve the separate Auth/profile atomicity and automated reconciliation gap. No Flutter/Deno tests, database changes, hosted Edge Runtime checks, or Production actions were performed.


### Account provisioning reconciliation marker — 2026-12-14

- Added a best-effort durable `audit_logs` event (`user.provisioning.reconciliation_required`) when account rollback leaves either the Auth identity or `app_users` profile behind.
- The marker records the failure stage and cleanup booleans, without storing passwords, email credentials, or raw database error text. The existing server log remains a fallback if the audit insert itself fails.
- This improves detection and gives operators a searchable reconciliation signal; it is not an automated repair worker and does not guarantee the marker can be written during an audit-table outage.
- Branch-only source change. No new table, migration, scheduled job, database write, or Production operation was introduced. Runtime behavior remains untested.


### Username-login type validation — 2026-12-14

- Username login now rejects non-string `username` and `password` values rather than coercing arbitrary JSON values with `String(...)`. This closes a type-confusion edge case where a JSON object or number could become a password string.
- The endpoint continues to reject unknown fields and normalize usernames case-insensitively.
- Branch-only; no runtime or auth integration tests were run.


### Account reconciliation audit visibility — 2026-12-14

- The Audit Logs page now provides a dedicated filter for `user.provisioning.reconciliation_required` events and displays a readable Arabic action label in the list and detail view.
- This makes incomplete account cleanup easier to locate without introducing a new table, background worker, permission change, or database migration. The existing audit-log RLS and access model remain unchanged.
- Branch-only UI change. Flutter analyze, widget tests, and runtime verification were not run.


### Username-login rate-limit design review — 2026-12-14

- The username-login Edge Function calls Supabase Auth server-to-server using the project anon key. Supabase Auth's default sign-in rate limit is IP-based; without trusted end-user IP forwarding, requests can be attributed to the Edge Function egress IP rather than the originating user. A synthetic sign-in for unknown usernames would therefore risk consuming a shared server-side bucket and causing collateral login failures.
- Supabase documents end-user IP forwarding as requiring a secret API key and explicit project configuration. The current function uses the anon key, and no production Auth configuration or secrets were changed.
- A synthetic/dummy sign-in experiment was reverted. The endpoint retains its prior generic invalid-credentials response for unknown/inactive users.
- Do not claim effective per-client rate limiting from the current Auth 429 handling. A safe follow-up requires a verified trusted client-IP path (or an anti-abuse challenge such as CAPTCHA/Turnstile with its secret and client integration) and a tested design that does not lock out a target account. No database limiter or migration was added.
- Branch-only documentation. No hosted Auth settings, secrets, database schema, or production resources were changed; no runtime tests were run.


### Client-management error disclosure follow-up — 2026-12-14

- Replaced raw exception rendering in the Clients page for list loading, Excel export, and client assignment with neutral Arabic recovery messages. Backend exception strings are no longer displayed directly in these user-facing paths.
- Excel export audit logging remains best-effort: a failed audit write still does not discard an already generated workbook, and the existing warning message remains intact.
- Branch-only UI change. No Flutter analysis, widget tests, database execution, or Production actions were performed.

- Extended the same safe error-surface treatment to client detail and edit flows: phone-verification updates, deletion, form loading, and form saves now show generic recovery guidance rather than raw exception text. The Excel export audit failure is tracked as a boolean only; its raw exception string is no longer retained in page state.


### Additional non-Social UI error-disclosure remediation — 2026-12-14

- AI assistant: replaced raw exception text in assistant requests, approved-action execution/review, and analytics loading with user-safe messages.
- Attendance: sanitized export, record loading, correction, check-in, and check-out failures.
- Automation: sanitized create/update/load failures and removed raw run error text from the visible run list; failed runs retain a generic explanation.
- Infrastructure monitoring: sanitized check/create/update/load failures and stopped rendering stored raw check error messages in the visible history.
- CRM, contracts, projects, and sales pipeline: replaced raw backend exception rendering in load and mutation feedback with generic recovery guidance.
- Internal chat: removed SQL schema details, permission keys, raw database messages, and exception text from user-facing error summaries; attachment picker/open failures now use generic messages.
- Exception bindings made unused by these changes were replaced with underscore bindings in the affected attendance, contracts, projects, and sales handlers.
- These are branch-only Flutter UI changes. No Flutter analyzer, widget tests, Deno tests, SQL tests, or Production operations were performed.


### AI action review and execution boundary — 2026-12-14

- Source review found that authenticated users with `ai.manage` had direct table UPDATE access to `ai_action_logs`. The UI only changed the decision and reviewer metadata, but the database policy did not constrain the updated columns or derive the reviewer identity server-side.
- Added `review_codex_ai_action(uuid,text)` as a SECURITY DEFINER RPC. It verifies an active account with both `ai.view` and `ai.manage`, locks the target row, accepts only `approved` or `rejected` for a currently pending item, and writes the reviewer UID from the authenticated session.
- Revoked direct UPDATE from PUBLIC, anon, and authenticated, and removed the now-unneeded broad UPDATE policy. The Flutter review action now calls the RPC instead of submitting reviewer identity and timestamps from the client.
- Tightened the INSERT policy as well: only active users with `ai.view` may create their own pending proposals containing 1–5 actions (or an approved record with an empty action list); client inserts cannot pre-populate reviewer/execution metadata. This closes the alternate path of inserting an already-approved executable record without using the review RPC.
- Hardened `execute_codex_ai_actions(uuid)` as a permission-checked SECURITY DEFINER RPC with an empty search path. It now requires an active account with both AI permissions, requires a reviewed approved item, and preserves the original reviewer attribution instead of overwriting it with the executor.
- Audit trigger coverage remains in place for changes to `ai_action_logs`. The migration and Flutter source changes are branch-only. SQL execution, Flutter analyze/tests, and end-to-end approval/execution checks have not been run; do not treat the change as runtime-verified.

### CRM activity permission boundary — 2026-12-14

- Reviewed CRM activity RLS against the permissions used by `CrmPage`. The prior policies relied on role names and assignment scope, allowing direct API calls to read assigned activity rows without `crm.view`, create/update assigned activities without `crm.manage`, or delete as an admin/manager without checking `crm.delete`.
- Added `20261214203848_enforce_crm_activity_permissions.sql` to require active accounts and matching permissions at the database boundary: `crm.view` for reads, `crm.view` + `crm.manage` + `clients.view` for inserts/updates, and `crm.view` + `crm.delete` for deletes.
- Preserved row scope: users with `clients.view_all` can act across the client directory; otherwise activity access is limited to clients assigned to the current user. Inserts bind `performed_by_uid` to the authenticated user.
- Revoked broad UPDATE and granted only activity content/status/date columns, preventing direct API callers from changing `client_id` or `performed_by_uid` during an update.
- Branch-only source change. No SQL execution, Flutter analyzer/tests, or end-to-end permission matrix tests have been run.

### Client CRUD permission boundary — 2026-12-14

- Source review found the client UPDATE/DELETE policies and assignment guard still contained legacy role-name checks (`admin`, `manager`, `employee`) after the application moved to Owner/Admin/Member and explicit permission keys. In particular, the update policy allowed assigned users to modify client rows without requiring `clients.update_assigned`, and the guard's legacy `employee` archive check did not match the current `member` role.
- Added `20261214203851_enforce_client_crud_permissions.sql`: client updates now require `clients.manage` or `clients.update_assigned` within the assigned-client scope; deletes require `clients.delete`; inserts require an active account plus `clients.import` or `clients.manage`.
- Updated the assignment guard to keep assignment mutations behind the trusted RPC and to require `clients.manage` for creator metadata corrections and archive/restore transitions. This removes the legacy role-name dependency from those checks.
- Branch-only change. No SQL execution, Flutter analysis/tests, or Owner/Admin/Member permission-matrix tests have been run.

### Client assignment target consistency — 2026-12-14

- The bulk assignment RPC already restricted targets to active `member` accounts, but the single-client RPC accepted any active CODEX account. The assignment picker also loaded every active directory row, so single and bulk assignment had different target rules.
- Added `20261214203854_restrict_single_client_assignment_to_members.sql` to apply the same active-Member requirement to single assignment, while retaining the `clients.assign` permission check, row lock, assignment-history closure/insertion, and assignment update in one transaction.
- The assignment picker now displays only directory entries whose role is `member`.
- Branch-only change. SQL execution, Flutter analysis/tests, and role-matrix runtime checks have not been run.

### Client assignment visibility scope — 2026-12-14

- Follow-up review found that `clients.assign` was checked by the single and bulk assignment RPCs, but neither RPC required the caller to have `clients.view_all` or already be assigned to each target client. A custom permission grant could therefore let an assigner submit arbitrary client IDs outside the rows visible in the application.
- Single-client assignment now locks only a non-archived client within the caller's scope. Bulk assignment locks eligible rows first, then verifies every requested ID is in scope before changing assignment history or client ownership.
- Callers with `clients.view_all` retain global assignment scope; other callers can reassign only clients already assigned to them. Assignment targets remain active Member accounts.
- Branch-only database migration changes. No SQL execution or concurrency/RLS runtime tests were run.

### WhatsApp template administration permission — 2026-12-14

- The `whatsapp_templates_manage` policy used `crm.manage`, even though the application permission model defines a dedicated `whatsapp.manage` permission granted by default only to Owner/Admin. Member accounts receive `crm.manage` for assigned-client CRM workflows, so direct API calls could administer shared WhatsApp templates.
- Added `20261214203900_enforce_whatsapp_template_permission.sql` with separate insert/update/delete policies requiring an active account and `whatsapp.manage`. Creator identity is fixed on insert and excluded from the authenticated UPDATE column grant.
- Template reads continue to require `crm.view`; message-log sending remains a separate CRM workflow.
- Branch-only migration. No SQL execution or WhatsApp integration runtime tests were run.


### Finance mutation boundary and error-surface follow-up — 2026-12-14

- Sanitized raw exception display in the client-invoice creation, payment recording, status update, and PDF-sharing flows.
- Sanitized audit-log and sales-activity load errors, plus sales activity create/complete feedback.
- Source review found that invoice managers had table-wide UPDATE privileges even though the UI only changes invoice status. Added a branch-only migration that limits direct invoice UPDATE to `status` and `updated_at`.
- Invoice line-item INSERT/UPDATE/DELETE is now scoped to draft invoices; sent/paid/cancelled invoice contents cannot be edited through direct table mutations.
- Invoice-linked payments can no longer be independently updated through the generic payment workflow. Generic payment status updates remain available only for rows without an `invoice_id`, and only `status` / `paid_at` are granted for UPDATE.
- Removed legacy permissive `FOR ALL` finance policies for client payments, operational expenses, and project financials where newer per-operation policies had been introduced. PostgreSQL permissive policies combine with OR, so leaving the older policy in place would have bypassed the newer checks.
- Migration: `20261214203912_restrict_finance_mutation_surfaces.sql`.
- All changes are repository-branch only. SQL migration execution, Flutter analysis/tests, and runtime/RLS verification have not been performed. Review of invoice/payment concurrency and existing production policy state remains required before any deployment.


### Production SQL remediation execution — 2026-12-14

- Applied ten reviewed non-Social migrations to the active CODEX SYSTEM Supabase Production project, in dependency order: anon table privilege revocation; authenticated DDL privilege revocation; active-account non-Social RLS; AI action review/execution; CRM activity permissions; client CRUD; single and bulk client assignment scope; WhatsApp template permission; and finance mutation boundaries.
- The finance migration required one correction after the first attempt failed: the permission helper is in the `private` schema, not `public`. The corrected migration now calls `private.has_codex_permission` and `private.is_active_codex_account`. The failed attempt did not record a migration; the corrected run succeeded.
- Catalog verification confirmed all ten migration records, the expected new RLS policies, the removal of the old broad WhatsApp template policies, and invoice/payment column-level UPDATE restrictions.
- Finance verification: authenticated users can update invoice `status` and `updated_at`, but not invoice totals, paid amount, client ID, or invoice number. Payment UPDATE is limited to `status` and `paid_at`; amount, client ID, invoice ID, and creator identity are not updateable. Invoice items are limited to draft invoices.
- Remaining Security Advisor warnings: leaked-password protection is disabled (separate Auth configuration, unchanged) and 11 authenticated-executable SECURITY DEFINER RPCs. The 11 are expected authenticated RPC entry points; the inspected ACLs deny anon execution, and the functions require per-call authorization. Do not blanket-revoke them.
- The pre-existing ERP permission migration remains a history mismatch only: its permission rows/grants were already present, so it was not replayed. The Social migration version mismatch was left untouched.
- Production SQL catalog checks completed. No app runtime test, Flutter analyze/build/test, Deno test, or Owner/Admin/Member end-to-end test was run. No Edge Function deploy or Social change occurred.


### Production Edge Function parity audit — 2026-12-14 (read-only)

The live project was compared against the current remediation branch. The following seven non-Social functions were inspected. A source mismatch means the branch implementation is not what Production is currently serving; it is not evidence that the branch code has been deployed.

| Function | Production version | verify_jwt | Branch source matches Production |
|---|---:|---:|---|
| check-infrastructure | 8 | false | No |
| codex-username-login | 4 | false | No |
| generate-owner-weekly-pdf | 5 | false | No |
| test-api-integration | 5 | true | No |
| codex-automation-engine | 4 | true | Yes |
| codex-ai-assistant | 7 | true | No |
| codex-create-user | 3 | true | No |

- The live `check-infrastructure` and `test-api-integration` versions still make outbound requests using the hostname after a separate DNS validation. They do not use the branch's pinned-IP TCP/TLS transport. The DNS-rebinding/TOCTOU SSRF finding therefore remains open in Production.
- The branch has newer source for login normalization/strict input handling, bounded request parsing, AI assistant limits/authorization, account-provisioning validation, and weekly-report cleanup/notification handling. These improvements are not live until a separately reviewed deployment.
- `verify_jwt = false` is not automatically a vulnerability: the login endpoint is intentionally unauthenticated, while infrastructure checks and weekly PDF generation implement their own bearer-token/Owner or cron-secret authentication. These custom paths still require runtime verification.
- Social functions were deliberately excluded from this audit and remain untouched.
- No Edge Function was deployed or invoked as part of this inspection.

### SECURITY DEFINER RPC review — Production catalog and source inspection

The 11 authenticated-executable public SECURITY DEFINER RPCs were enumerated and inspected:

- Client assignment: `assign_client_to_user`, `assign_clients_bulk`.
- AI action review/execution: `review_codex_ai_action`, `execute_codex_ai_actions`.
- User administration: `set_codex_user_active`, `set_codex_user_role`, `set_codex_user_permission`, `clear_codex_user_permission`.
- Client import/export audit: `import_clients_excel_atomic`, `log_client_export`.
- Own-profile update: `update_own_profile_name`.

Catalog checks confirm that none of these 11 functions grants EXECUTE to `anon`; authenticated execution is intentional for their application call paths. Source review confirms explicit identity/active-account/permission checks in the sensitive mutation paths, with Owner-only checks on user administration and row locks on state transitions.

**One lower-severity audit-integrity gap remains:** `log_client_export` accepts `client_import_errors` and `report` as export types but does not currently apply a type-specific `clients.import` or `reports.view` permission check for those two values. The current Clients UI only submits `all_clients` or `assigned_clients`, and the function records an export event rather than returning the exported data; this is not a direct data-read bypass, but a caller could create misleading export-audit records for the unguarded types. Fix requires a new migration and regression coverage. The already-applied historical migration must not be edited or replayed.

### Validation and release boundary

- Branch source review and Production catalog/source comparison completed.
- Current Security Advisor snapshot: 11 authenticated SECURITY DEFINER warnings and 1 disabled leaked-password protection warning.
- The branch's pinned HTTPS transport and IP-classification changes have not been run under Deno or the hosted Edge Runtime. No pinned-transport-specific regression test was found in the branch test inventory.
- No Flutter analyzer/build/tests, Deno tests, SQL regression suite, or Owner/Admin/Member end-to-end tests were executed.
- No Production SQL, Auth setting, Edge Function, user, or business data was changed during this follow-up.
- Do not merge or deploy this branch until the transport is runtime-tested, the export-audit permission gap is addressed, and the production/source differences are reviewed as one release.


### Edge Function permission RPC correction — 2026-12-14 (branch-only)

- A focused review found that three non-Social Edge Functions called `userClient.rpc("has_codex_permission", ...)`, but Production has no `public.has_codex_permission` function. The permission helper exists only as `private.has_codex_permission`; a normal `supabase-js` RPC call on the default `public` schema cannot invoke that private-schema function.
- This affected the manual permission gate in `check-infrastructure`, the `integrations.manage` gate in `test-api-integration`, and the `ai.view` gate in `codex-ai-assistant`. The functions could reject otherwise-authorized users because the RPC lookup fails.
- Added shared `supabase/functions/_shared/codex_permissions.ts`. It validates the bearer token with `admin.auth.getUser(token)`, requires an active `app_users` record, preserves the Owner-only `users.manage` rule and Owner bypass, then applies per-user override precedence before role defaults. Database lookup errors fail closed and are reported as service-unavailable rather than being treated as a permission grant.
- Replaced the invalid RPC calls in all three functions. The AI assistant still performs business-data reads/writes through its user-scoped client so the existing RLS boundary remains in place; the service-role client is used only for verified identity and permission lookup. The integration test function uses the server-side permission resolver before loading integration credentials.
- Read-only Production catalog verification confirmed that `has_codex_permission` exists only in schema `private`, and the Production role defaults for `infrastructure.manage` are Owner=true, Admin=false, Member=false. The shared resolver's logic matches the database helper's active-account, Owner, override, and role-default precedence.
- Static source verification confirms the three branch functions now use the shared resolver and no longer call the nonexistent public RPC. This is a branch-only correction; no Deno type-check/tests or hosted invocation were run, and Production Edge Functions remain unchanged until a separately approved deployment.

- Added `supabase/functions/_shared/codex_permissions_test.ts` with regression cases for inactive/missing accounts, Owner-only `users.manage`, explicit override precedence, role-default fallback, and fail-closed lookup errors. The test file has not been executed because Deno is unavailable in the current environment.


### Phase exit status — 2026-12-14

**Status: partially remediated; phase remains open pending runtime validation and controlled release.**

Completed:
1. Reviewed Production's 11 authenticated-executable public SECURITY DEFINER RPCs and verified `anon` has no EXECUTE grant on them. Their authorization gates were reviewed; the Advisor warning remains informational for intentional authenticated RPC surfaces.
2. Reviewed seven non-Social Edge Functions and recorded Production/branch version and source drift.
3. Fixed the invalid public-schema permission RPC usage in `check-infrastructure`, `test-api-integration`, and `codex-ai-assistant` using a shared server-side resolver that verifies the JWT, active account, Owner-only rule, user override precedence, and role default.
4. Added four permission-resolver unit cases. All four passed in a local Node/TypeScript harness; this is not a Deno runtime test.
5. Added and applied `20261214204940_harden_client_export_audit_permissions.sql` to Production. The `client_import_errors` and `report` audit types now require `clients.import` and `reports.view`, respectively.
6. Executed `supabase/tests/client_excel_import_regression.sql` against Production after the migration; it passed with zero rows returned and no business data mutation.
7. Aligned the new migration filename with Production's exact ledger version and updated the reconciliation and security audit documents.
8. Opened draft PR #29; no merge to `main`.

Still required before closure:
1. Obtain a disposable Supabase validation branch and run Deno tests/type checks plus SQL role-matrix tests. Branch creation requires explicit cost approval: the quoted compute rate is USD $0.01344/hour.
2. Verify the pinned HTTPS transport under the actual Supabase Edge Runtime. Deno's API documentation confirms the API shape, but hosted-runtime compatibility has not been demonstrated.
3. After successful validation, deploy the reviewed non-Social Edge Function updates so Production receives the SSRF and permission-resolution fixes. Production currently still serves the older versions.
4. Enable leaked-password protection through Supabase Auth security settings. The available Supabase connector does not expose an Auth password-security update operation, so this setting has not been changed.
5. Deliberately reconcile the two remaining historical migration exceptions: the unrecorded ERP permission migration (permissions already exist) and the Social migration version/name mismatch. Do not run `supabase db push` until reconciled.
6. Run Owner/Admin/Member end-to-end tests in the disposable environment.

No Social code, data, or settings were changed. No Edge Function was deployed, no merge was performed, and no test/preview branch was created. The phase must not be marked complete until the runtime checks and release steps pass.

### Validation status and explicit skips — 2026-12-14 (latest live review)

- User instruction: complete work that does not require a separate paid test environment; skip any step that requires creating or using that environment.
- No Supabase development branch or extra Supabase project was created. This avoids the previously quoted branch compute charge. The only Supabase branch remains the default `main`; Production project `oogqvkespiaevnmuvozb` is `ACTIVE_HEALTHY` in `eu-west-1`.
- The live Production migration ledger includes `20261214204940_harden_client_export_audit_permissions`, in addition to the previously applied non-Social security migrations. The client Excel import regression SQL was previously executed successfully against Production; this does not substitute for the skipped disposable-environment role matrix.
- GitHub Actions has a completed run for this commit with failures in all three workflows observed: `CODEX Supabase Edge Verification`, `Build CODEX Web and Windows`, and `CODEX Flutter Verification`. The GitHub job-step endpoint returned empty step arrays, and log downloads returned 404 BlobNotFound. Therefore the failure causes could not be diagnosed from available CI evidence; do not label these checks as passing or claim a verified fix.
- The Deno unit/type-check run, hosted Supabase Edge Runtime checks, full Owner/Admin/Member permission matrix, and disposable-database SQL regressions are **SKIPPED / NOT VERIFIED** because they require the omitted test environment or runtime validation. Do not deploy the branch-only Edge Function changes to Production on the basis of source review or the local Node shim.
- No Edge Function was deployed, no Auth configuration was changed, no Social resource was changed, and no merge to `main` was performed.
- Latest live Supabase issue scan reports 11 authenticated-callable SECURITY DEFINER warnings (reviewed permission-gated RPCs; do not blanket-revoke), one warning for disabled leaked-password protection (requires a separate Auth Dashboard setting), and 116 unused-index informational findings. Unused indexes were not dropped without workload evidence.
- The PR remains draft pending a diagnosable green CI run and the skipped runtime/role-matrix verification. Migration-history exceptions documented above remain intentionally unreconciled; do not run `supabase db push`.
