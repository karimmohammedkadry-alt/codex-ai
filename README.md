# CODEX System 2.0

CODEX is a private company-operations platform built with Flutter and Supabase. The application targets Web, Windows Desktop, and Android.

## Product areas

The current Flutter source includes:

- Workspace dashboard and company overview
- Clients, client profiles, assignments, and CRM
- Sales pipeline and sales activity
- Tasks, projects, project lifecycle, and knowledge base
- Finance/ERP, invoices, payments, contracts, and contract-document records
- Team users, attendance, employee targets, chat, and notifications
- Reports, audit logs, settings, and profile
- Automation, AI assistant, infrastructure monitoring, API integrations
- Social accounts, content, campaigns, and analytics screens

A screen being present does not by itself prove that its external provider or production integration is live. See **Production integration status** below.

## Online-only operating rule

- Startup initializes the Supabase client when valid public configuration is present. Client initialization alone does not prove network reachability; login and cloud-data operations require a live connection and surface failures/retry states. No offline workspace or local business-data mode is provided.
- Business data remains cloud-backed through Supabase. Device secure storage is used only for the optional App Lock verifier and attempt throttling, never as an offline business-data store.
- App Lock supports PIN, pattern, and password. Biometric/face/Windows Hello unlock has been removed.

## Production database history and current inventory

- Historical Phase 63 cleanup consolidated 11 duplicate permissive SELECT policy pairs and revoked direct API execution of the trigger-only `notify_task_assignee()` function while retaining its task trigger. At that point, 70/70 public tables had RLS enabled and no table/action/role group had multiple permissive policies.
- Live Production inventory checked on 2026-12-25: **88/88 public tables have RLS enabled**. Treat this as a point-in-time inventory, not a release test.
- The 2026-12-19 inventory also identified 17 authenticated-executable SECURITY DEFINER functions for continued review. Their presence alone does not establish an exploitable vulnerability.
- Migration source for the historical Phase 63 cleanup: `supabase/migrations/20261213210000_merge_duplicate_select_policies_phase63.sql`.

## Current completion roadmap

See [CODEX two-phase completion roadmap](docs/CODEX_TWO_PHASE_COMPLETION_ROADMAP.md) for the active scope covering core business completion followed by AI operations and final readiness.

## Platforms and build status

- **Web:** release build is configured in GitHub Actions.
- **Windows:** release build is configured and packaged as a ZIP containing the Flutter runner files.
- **Android:** the current workflow creates a **debug/internal-test APK**, not a Play Store-ready signed release APK. Release signing requires a protected Android keystore and credentials.
- CI uses Flutter **3.50.3**.

Local prerequisites: Flutter 3.50.3, Android SDK for Android builds, and Visual Studio with the Desktop development with C++ workload for Windows builds.

### Run locally

Install dependencies:

```sh
flutter pub get
```

Run Web:

```sh
flutter run -d chrome \
  --dart-define=APP_ENV=development \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

Run Windows or Android with the same three `--dart-define` values and the appropriate Flutter device target.

Verify source and tests:

```sh
flutter analyze
flutter test
```

## Authentication and permissions

- Private company access uses **username + password**.
- Public sign-up, social sign-in, email login, and phone login are not part of the app's intended authentication flow.
- System roles: **Owner, Admin, Employee**. The existing database role key `member` is presented in the interface as Employee for compatibility.
- Employee departments: **Sales, Marketing, Media**. The existing database key `social` is retained internally for Media so existing accounts are not renamed destructively.
- Multiple active Owners are supported. Owner creation is reserved for a separate privileged provisioning path and is not offered in ordinary user creation.
- Only an active Owner can create Admin/Employee accounts, change their roles, deactivate accounts, and manage per-user permission overrides.
- Account creation uses the `codex-create-user` Edge Function.
- Username login uses `codex-username-login`, which resolves the username on the server before authenticating with Supabase.
- PostgreSQL RLS is the authoritative data-access boundary. Client-side route and menu checks are navigation conveniences only.

## Supabase backend

- Production project: `CODEX SYSTEM` (`oogqvkespiaevnmuvozb`), region `eu-west-1`.
- The latest recorded production inventory has **88 public tables; all 88 have RLS enabled**. CODEX is online-only: the application requires a live Supabase Auth health response before opening the product UI; no offline workspace or local business-data mode is supported.
- SQL migrations are stored in `supabase/migrations/`.
- Before applying migrations, compare local and remote history with `supabase migration list`. Never run `supabase db push` while versions are out of sync.
- Verified on 2026-12-25: the source tree and Production migration ledger each contain **249 entries**, and every migration filename version matches a Production ledger version. Recheck both sides before each future schema change; do not use `supabase db push` to bypass a mismatch.
- The Phase 62 audit branch reconciles the local filename for `harden_client_excel_import_idempotency` with the version already recorded remotely. No production schema or business data was changed by that filename correction.

## Production integration status

The following functions were confirmed active in the connected Supabase project at the time of the audit:

- `codex-create-user`
- `codex-username-login`
- `codex-ai-assistant`
- `check-infrastructure`
- `generate-owner-weekly-pdf`
- `test-api-integration`

`codex-automation-engine` is intentionally retired and returns HTTP 410; its production function was redeployed in Phase 63 to match the repository source. Automation processing is implemented through database event triggers.

The following social OAuth/sync functions were deployed to production in Phase 63:

- `social-oauth-start`
- `social-oauth-callback`
- `social-sync`
- `social-sync-scheduler`

The connected Production project was rechecked on 2026-12-28 and returned **13 ACTIVE Edge Functions** in the current inventory. Relevant AI functions are:
- `codex-ai-assistant`: ACTIVE version 19 (`verify_jwt=true`).
- `codex-ai-agent-runtime`: ACTIVE version 15 (`verify_jwt=true`).
- `codex-ai-automation-worker`: ACTIVE version 3 (`verify_jwt=false`; the worker validates its dedicated request secret itself).

The assistant source supports free-tier provider routing/fallback for OpenRouter, Groq, Cloudflare, and Gemini, gated by the corresponding provider secrets and explicit `CODEX_*_FREE_TIER_CONFIRMED=true` flags. Production secret values cannot be read during this inventory, and a successful model response has **not** yet been verified. The last recorded Agent run failed because no confirmed free AI provider was configured. Do not describe AI Agent execution as production-verified until an authenticated Owner plan-only run succeeds.

`codex-automation-engine` appears as ACTIVE version 9 in Supabase metadata, but both the deployed source and repository source return HTTP 410 with a retired-endpoint response. This is an intentionally retained, non-operational endpoint; the ACTIVE metadata status does not mean it processes automation. Database triggers enqueue automation events. Do not infer that every ACTIVE function is enabled for business use.

Do not treat Meta/TikTok account authorization or provider synchronization as production-ready until their required server-side secrets are configured and a real account connection/sync is tested. Required secrets include META_APP_ID, META_APP_SECRET, META_GRAPH_API_VERSION, TIKTOK_CLIENT_KEY, and TIKTOK_CLIENT_SECRET.

Never place service-role or secret keys in Flutter, Web assets, GitHub source files, or client build arguments. Only a publishable/legacy anon key belongs in the client.

## Security notes and open configuration

- Supabase Auth leaked-password protection is reported disabled. This is an existing setting finding and is intentionally excluded from this remediation scope per project-owner instruction.
- Several `SECURITY DEFINER` functions are intentionally used for guarded permission/RPC operations. The 2026-12-23 metadata review found 82 such functions across `public` and `private`, zero executable by `anon`, zero without a fixed `search_path`, and 39 executable by `authenticated` across both schemas. Supabase's public-schema linter reports 32 authenticated-executable warnings; review grants and internal guards together rather than revoking them blindly.
- Unused-index advisories are candidates for measurement and review, not automatic deletion targets.
- Social provider credentials must be stored as Supabase Edge Function secrets/Vault values, never committed.

## Current verification limits

Flutter analyze, Flutter tests, and platform builds were intentionally not run in the Phase 63 completion pass, per the project owner's instruction. No successful Web, Windows, or Android artifact is claimed. The current `pubspec.lock` contains entries for `cryptography` and `flutter_secure_storage`. Dependency resolution and platform builds remain unverified in this completion cycle.


## Production lifecycle audit (2026-12-28)

The following sales-to-cash workflow was reviewed against the active Flutter repository source and current Production PostgreSQL function/trigger definitions. This is a static source/database-configuration audit, not a live commercial transaction test.

- **Client / CRM:** client visibility and update scope are permission- and assignment-aware. Client activity history is separately gated by CRM permissions; sales activity history is scoped to accessible opportunities. The client timeline combines CRM activities, sales activities, opportunities, and linked tasks where the signed-in user has the corresponding permissions.
- **Opportunity → quotation:** opportunities are scoped to their owner/creator or sales managers. Quotation creation is transactional, validates that the selected opportunity belongs to the same client and is accessible to the sales user, validates line items and discount/tax bounds, and creates quote items atomically.
- **Quotation acceptance:** status transitions are guarded in the database. A draft must be sent before acceptance; final states cannot be changed; expired quotes cannot be accepted. Accepting a quote advances its linked opportunity to won.
- **Quotation → contract:** only accepted quotations can create contracts. The function is idempotent per source quotation and creates a draft contract; contract activation is separately guarded by the allowed state machine.
- **Contract → project:** only active contracts can be converted. The conversion links the project to the contract and prevents a second project link. A project-insert trigger seeds eight lifecycle phases (planning, analysis, design, development, QA, bug fixing, deployment, delivery).
- **Quotation → invoice → collection:** only accepted quotations with line items can create invoices. Invoice header and line items are inserted together. Invoice/quotation/client/currency/project/contract relationships are guarded. Payment recording is an atomic RPC with an idempotency key, row locking, balance validation, and invoice-balance update in the same transaction. Receipt uploads create a database record after storage upload and compensate by removing the uploaded object if the record insert fails. Reversal requests require a separate reviewer; the invoice balance changes only after approval.
- **Project/task controls:** project task creation uses an atomic RPC; task assignment, project membership, schedule baselines, task dependencies, and completion constraints have database-side guards. Project completion is blocked while required child work remains incomplete.
- **Notifications / automation:** task assignment and overdue-invoice transitions have database notification triggers. Standard automation events are enqueued by database triggers and processed by the database automation queue function from active Cron job 9. AI event requests are enqueued separately and the AI worker is invoked by active Cron job 14. Both queues were empty at the time of the latest inventory; there were no active standard automation rules. Therefore these paths are configured, but successful end-to-end execution is not yet proven.

### Remaining production verification gates

- A signed-in Owner must run one plan-only AI Agent request from CODEX and provide its result. The current tool access does not provide a safe authenticated invocation path on the user's behalf.
- Meta/TikTok OAuth and sync still require real account authorization and a real sync check. Production secret values are not readable through the available management interface; do not infer readiness from ACTIVE function status.
- Do not create sample business transactions, enable automation rules, alter Cron/Secrets, deploy functions, or run builds/tests as part of a static audit. Full QA/build/APK verification remains reserved for the planned final QA phase.

### Lifecycle integration fix prepared on the active branch

Static review found that quote-derived invoices did not inherit an existing source contract/project link, and converting a contract to a project did not attach that new project to a still-draft invoice. Migration `20261228002000_link_quote_invoices_to_contract_projects.sql` now addresses both directions: invoice creation inherits an existing contract/project for the accepted quotation; contract-to-project conversion links matching draft invoices when the actor also has `finance.manage`. If a linked draft invoice exists, conversion is rejected before creating the project unless the actor has `finance.manage`, preventing stale contract/project references under invoker RLS. Issued invoices remain immutable and are not rewritten. This migration is committed on the active branch only and has **not** been applied to Production; it requires a separate explicit Production migration approval.

### Social OAuth and sync static security review (2026-12-28)

Static review of the active-branch `social-oauth-start`, `social-oauth-callback`, `social-sync`, and `social-sync-scheduler` sources plus Production PostgreSQL policies/functions found:

- OAuth start requires a valid Supabase user session and `social.manage`, and checks that the requested social account is visible to that user.
- OAuth state is generated with high entropy, stored as a hash, expires after 10 minutes, and is atomically marked consumed once in the callback. The initiating CODEX user's active `social.manage` authorization is revalidated after the provider round-trip.
- TikTok uses PKCE (`S256`). Meta callback exchanges the authorization code and requests the selected Page/Instagram business account credentials.
- Provider credentials are written through service-role-only RPCs into Supabase Vault; token-read and token-write RPC execution is not granted to `authenticated`. OAuth state rows are service-role-only.
- User-triggered sync requires a valid user session and `social.manage`; scheduled sync requires a Vault-backed cron secret. The scheduler selects active, connected accounts and runs a bounded concurrency pool. Production Cron job 7 is active every six hours.
- Sync code checks account/provider consistency, refreshes expiring TikTok tokens, records sync history, upserts metrics, and sanitizes error text before storing it.

This is a static security/configuration review only. No Meta/TikTok credentials were read, no OAuth consent was initiated, and no provider sync was executed. Production connection readiness and metric correctness remain unverified until the user authorizes real provider accounts and a real sync completes.

### CRM direct contact actions (2026-12-28)

- Client details now expose a direct email action when the stored email has a basic valid shape; archived clients and invalid addresses cannot launch it. The action opens the device's configured mail app with a CODEX follow-up subject.
- CRM activity cards now load the associated client's email alongside name and phone, and expose the same mail action when an address is present. Existing call action remains.
- Email launch is external to CODEX; the app does not send email or claim delivery. No SMTP provider, credentials, or paid email service were introduced.
- Static source review only; Flutter tests/analyzer/build remain deferred to Stage 5.

### Payment receipt storage review (2026-12-28)

Production review confirms the codex-payment-receipts bucket is private, has a 10 MiB limit, and allows only PDF/JPEG/PNG. Storage object policies require an active CODEX account and finance.manage for upload, finance.view for read, and restrict objects to a real payment UUID folder. Receipt-row RLS separately requires finance permissions and an existing payment. The Flutter upload uses a unique path, refuses overwrite, and compensates by removing the uploaded object if the receipt-row insert fails. Opening a receipt uses a five-minute signed URL; the UI now checks the widget lifecycle and reports a failed external open. No receipt files were uploaded, deleted, or modified during this review.


### Sales quotation permission alignment prepared on the active branch (2026-12-28)

- Production review found that `create_codex_sales_quotation` and the `sales_quotations` INSERT policy accept `sales.create_own`, but the `guard_codex_sales_quotation_initial_state` trigger required `sales.manage` only. This caused a permission mismatch for sales members creating their own quotations.
- Migration `20261228003000_allow_sales_create_own_quotation_insert.sql` aligns the trigger with the existing RPC/RLS contract: active users with `sales.manage` remain allowed; `sales.create_own` users may create their own draft quotation, and any linked opportunity must belong to the same client and be owned by that user. New quotations must still start as drafts and `created_by_uid` must match the authenticated CODEX user.
- This migration is committed on the active branch only and has **not** been applied to Production. Production migration ledger was checked on 2026-12-28 and contains neither `20261228002000` nor `20261228003000`. Both require separate explicit Production migration approval.
- Production trigger review also confirmed quotation items are immutable after the quotation leaves draft, and commercial fields on sent/final quotations are immutable. Payment reversal approval independently blocks requester self-approval inside the database function.
- Static source/database-definition review only. No commercial transactions, provider actions, tests, analyzer, builds, or deployments were run.


### Sales quotation status menu alignment (2026-12-28)

- The sales pipeline menu previously exposed every quotation status for every current status, although the database RPC rejects direct acceptance from draft and treats accepted/rejected/expired as terminal states.
- The UI now exposes only the transitions accepted by `update_codex_sales_quotation_status`: draft -> draft/sent/rejected/expired; sent -> draft/sent/accepted/rejected/expired; terminal states expose no status-change actions. The action handler repeats the local transition guard, while the database remains authoritative.
- Static source verification only; no Flutter analyzer, tests, build, or Production writes were performed.


### Sales pipeline ownership and RPC privilege verification (2026-12-28)

- Production RLS for `sales_opportunities` restricts `sales.create_own` updates to rows whose current and resulting `owner_uid` is the caller; insert policy also pins creator/owner and initial stage/probability. The shared opportunity update RPC is invoker-security and its execution grant is limited to `authenticated` and service_role; anon cannot execute it.
- Production quotation, contract, invoice, project-conversion, and payment-reversal RPC grants were inspected: all reviewed public RPCs deny anon execution and grant authenticated execution. Their internal permission and active-account checks remain in place.
- Production `client_contracts.source_quotation_id` has a unique partial index, preventing multiple contracts from being linked to one source quotation. Invoice creation serializes on the source quotation row before checking for an existing active invoice.
- The latest UI status-menu fix is committed as `eb793e9e49ab37e84d73ac7cc5a28fc850cb2ed5`; static checks confirmed draft cannot jump directly to accepted, sent can be accepted, and terminal statuses no longer expose invalid status actions.
- All findings are static code/database-definition reviews. No production data was changed and no test/build/analyzer/deploy was run.


### Finance retry durability and contract UI lifecycle review (2026-12-28)

- Project-payment creation previously kept its idempotency key only in the finance page's in-memory map. A timeout followed by app restart/page disposal could generate a new key for an identical retry and create a duplicate payment. Added `ProjectPaymentAttemptStore` using user-scoped Flutter secure storage; it persists the key before the RPC and removes it only after the RPC confirms success. The fingerprint is canonical JSON of the payment payload. If storage persistence fails, the RPC is not sent; if cleanup fails after server success, the retained key remains safe for retry.
- Contract status update now checks `mounted` after the status dialog closes, preventing an async database update after the page has been disposed.
- Production contract status trigger and UI transitions match: draft -> pending_review/terminated; pending_review -> draft/active/terminated; active -> expired/terminated. New contracts must start draft and creator identity/permission are enforced in the database.
- Open finance gap: project-only payments (payments with no invoice) are immutable after collection and support pending -> paid/void only. Unlike invoice-linked payments, they have no audited reversal/refund workflow. No ad-hoc update or delete path was added; this needs a dedicated reversal ledger and approval policy before implementation.
- Static source verification only. No tests, analyzer, builds, production changes, or deployments were run.


### Stage 3 functionality closure review — additional safeguards and production readiness (2026-12-28)

- Invoice payment retry fingerprints now use a fixed-order JSON tuple rather than delimiter concatenation. This prevents reference/notes values containing the delimiter from colliding and reusing the wrong idempotency key.
- Social account creation now stops if its dialog completes after the page is disposed; failed external profile-link launches are surfaced to the user instead of failing silently.
- Finance project-payment and expense dialogs now check that the page is still mounted before starting a database write after an asynchronous dialog/storage operation.
- AI provider diagnostics now reject non-2xx Edge Function responses before interpreting provider status data.
- Production read-only snapshot: the Operations Assistant is enabled with six enabled tools (one high-risk tool); AI automation and standard automation queues were empty at review time. Two social account rows exist but zero provider connections are currently connected. No API integration records exist. These facts do not prove provider credentials or end-to-end execution.
- Production migration history does not yet contain `20261228002000` or `20261228003000`. The branch contains both migrations; the invoice/contract/project conversion alignment and sales.create_own quotation-trigger fix therefore remain branch-only until separately approved for Production.
- Supabase security advisor returned no critical security findings in the security check. Warnings remain: leaked-password protection is disabled, and 40 exposed SECURITY DEFINER functions are executable by authenticated users. This is an advisory count, not proof that each function is exploitable; these functions require deliberate per-function permission review, not blanket revocation. Two unindexed foreign keys on AI automation request references were also reported as performance findings.
- Remaining Stage 3 external readiness gates: confirm at least one free AI provider through an authenticated, user-approved read-only provider diagnostic and complete a plan-only AI Agent run; authorize and complete real Meta/TikTok OAuth plus a user-triggered sync; configure and test required API integrations. No credentials were read or exposed, no OAuth flow or provider sync was started, and no AI tool was executed.
- Static source verification only. No tests, analyzer, builds, APKs, Production schema writes, Edge Function deployments, Cron changes, or Vercel actions were performed. Stage 3 is not marked complete until its external readiness gates and pending Production migrations are resolved under the user's separate approvals.

### Sales opportunity stage validation and async lifecycle guards (2026-12-28)

- Corrected `SalesPipelinePage._changeStage` so opportunity stage changes validate against the opportunity-stage map rather than the quotation-status transition helper. The database RPC remains authoritative for permission and state-transition enforcement.
- Added mounted checks after asynchronous permission resolution in opportunity creation, owner reassignment, stage changes, quotation creation/status updates, and invoice-from-quotation creation. These prevent database writes from starting after the sales page has been disposed.
- Static source verification only. Flutter analyzer, tests, builds, Production writes, and deployments were not run.

### Project workspace and lifecycle disposal guards (2026-12-28)

- Guarded project list/workspace refresh callbacks so asynchronous operations cannot call `setState` after their owning page is disposed.
- Guarded lifecycle task-schedule and baseline permission continuations after asynchronous policy loading; lifecycle notifications now safely no-op after disposal.
- These are lifecycle-safety changes only; no task, project, baseline, QA, bug, or deployment records were modified.
- Static source verification only. Flutter analyzer, tests, builds, Production writes, and deployments were not run.

### Project task status continuation guard (2026-12-28)

- Project workspace task status changes now reject unknown status values before mapping them to the domain enum.
- Added a mounted check immediately after the asynchronous task-status action, before reading the offline status queue through Riverpod. This avoids continuing with a disposed page/provider reference.
- Static source verification only. No task records were changed; analyzer, tests, builds, Production writes, and deployments were not run.


### Project-payment audited reversal workflow — branch-only (2026-12-28)

- Added migration `20261228004000_project_payment_reversals.sql` on the active branch. It extends the existing immutable payment-reversal ledger to support exactly one target per reversal: either an invoice or a standalone project payment. Existing invoice reversal rows remain invoice-scoped.
- The request RPC now accepts paid invoice payments and paid project-linked payments without an invoice. It serializes on a payment advisory lock before locking the original payment row, reserves pending plus completed reversal amounts, and rejects requests above the unreversed amount. The request, review, and trigger paths use the same payment lock order to avoid lock inversion. A required UUID request key is persisted in the reversal ledger with a unique index and advisory lock, so retries after a timeout return the original request instead of creating a duplicate. The trigger independently enforces the payment/target/currency relationship, immutable request details, and amount ceiling.
- Review remains a separate permission-gated RPC. The requester cannot approve or reject their own request. Invoice reversals update the invoice balance under the existing guarded transaction; project-only reversals leave the original payment untouched and are recorded as completed ledger entries.
- The existing finance dashboard totals already subtract completed reversal amounts from paid collections, so completed project reversals are reflected in net collection totals without rewriting the original payment.
- Added the Finance UI flow for paid project-only payments: request a partial/full reversal with a reason/reference, show the reversal ledger, and allow a different finance manager to approve/reject. The UI uses a user-scoped secure-storage attempt key so retrying identical request details reuses the same server request key. Server-side approval remains authoritative and blocks self-review. The Excel finance export now includes a separate Reversals sheet and audit row counts include reversal records.
- The migration and UI/store changes are committed to the active branch only. The migration has not been applied to Production. No payment/reversal rows were changed, no tests/analyzer/build were run, and no deployment occurred. Static SQL/source review remains pending alongside later Stage 5 validation.


### Invoice reversal request compatibility — branch-only (2026-12-28)

- The project-payment reversal migration replaces the legacy reversal RPC signature with a required idempotency request key. The invoice reversal UI previously still called the legacy signature, which would have caused invoice reversal requests to fail after the migration was applied.
- Updated the invoice reversal flow to persist a user-scoped request key in secure storage, reuse it for identical retries, pass it to the new RPC signature, and clear it only after the server confirms the request. A secure-storage cleanup failure does not misreport a confirmed request as failed; retaining the key remains safe for retry.
- Corrected the Finance panel's duplicate desktop reversal action and added the same project-reversal action to the compact/mobile payment list.
- Changes are committed to the active branch only. Production migration history and functions remain unchanged. No tests, analyzer, build, deployment, or Production writes were run.


### Finance retry and contract-document lifecycle hardening — branch-only (2026-12-28)

- A successful project-payment or project-reversal RPC is no longer reported as failed if secure-storage cleanup of its idempotency key fails. The retained key remains safe for an identical retry.
- Finance reversal history now loads the project target, request key, and review timestamp introduced by the project-reversal migration. Project labels prefer the reversal's explicit project link and fall back to the original payment relationship.
- Contract document upload now checks that its dialog remains mounted after file selection/read and after Storage upload. If the dialog closes before the database insert, the newly uploaded object is removed; after a successful insert, a closed dialog is not updated or reported as a failed upload.
- These are source-only changes on the active branch. The three sales/finance migrations remain unapplied to Production; no tests, analyzer, build, deploy, or Production writes were run.


### Social account action lifecycle hardening — branch-only (2026-12-28)

- Social account dashboard permission checks now stop safely if the page is disposed while permissions are loading.
- Account metric dialogs and deactivation confirmation are checked again after their asynchronous waits before accessing providers or updating state.
- Dashboard refresh is guarded against calls after disposal; an in-flight initial load exits safely if the page closes while permissions are resolving.
- No OAuth flow, provider token, sync job, external API call, Production setting, or deployment was changed or triggered by this UI-only patch.

### CRM and notification async lifecycle hardening — branch-only (2026-12-28)

- Notification read-one and read-all actions now stop after their asynchronous repository call if the page/tile has been disposed. The older-notification local update also checks that its owning page is still mounted before calling `setState`.
- Client assignment now stops after the assignment dialog if the clients page has been disposed, avoiding a database write from a closed workflow.
- Client detail phone-verification refresh, WhatsApp template selection, and archive/restore continuations now verify that the originating context is still mounted before using Riverpod providers or continuing navigation. Both responsive archive/restore entry points are covered.
- Changes are committed on the active branch only. These are source-level lifecycle safeguards; no client, notification, CRM, or other business records were changed. No tests, analyzer, builds, Production writes, Edge Function deployments, or Vercel actions were run.

### Client contact and CRM follow-up lifecycle hardening — branch-only (2026-12-28)

- Client detail phone verification now exits immediately when its context is disposed before attempting provider invalidation or constructing UI feedback.
- Both responsive client-detail layouts now stop WhatsApp template selection and archive/restore continuations after disposal. Restore no longer reads the archived-list provider after its page has closed.
- The clients-list assignment dialog now checks the owning page before starting the assignment RPC. This prevents a delayed dialog result from initiating a write after navigation away.
- No CRM or client records were modified. The code changes are committed to the active branch only; no analyzer, tests, build, Production write, Edge Function deployment, or Vercel action was run.

### CRM activity workflow lifecycle safeguards — branch-only (2026-12-28)

- CRM activity creation now checks the page context before invalidating the clients provider after a failed client-list load. The follow-up date picker also checks its context before applying a result.
- CRM activity deletion now requires the originating page to remain mounted after the confirmation dialog before starting the delete operation.
- Existing save/delete repository actions remain permission/RLS-governed; this patch only prevents stale UI continuations from starting work after navigation.
- Committed to the active branch only. No CRM activity rows were created/deleted/updated; no analyzer, tests, builds, Production writes, Edge Function deployments, or Vercel actions were run.

### Client export and assignment completion guards — branch-only (2026-12-28)

- Client export now stops before opening the system share sheet if the page is disposed while the required audit RPC is in flight. The audit remains fail-closed: no share occurs unless the audit RPC succeeds.
- Client assignment now checks page mounting again after the assignment RPC returns and before invalidating page-owned Riverpod providers.
- No client rows or export files were created or changed in this review. Active-branch source changes only; no tests, analyzer, builds, Production writes, Edge Function deployments, or Vercel actions were run.

### Stage 3 — additional reporting, project and task lifecycle safeguards (2026-12-28)

- Owner weekly-report refresh now checks that the panel remains mounted before replacing its Future.
- Project workspace update and atomic project-task creation now stop their UI continuation after the awaited database operation if the workspace has been disposed.
- Task deletion and attachment deletion now require the owning context to remain mounted after confirmation. Attachment upload stops after file selection/read if the task sheet has been dismissed.
- Task edit/create flows now check context mounting before opening forms after asynchronous data loading and before saving dialog results. Task date pickers check mounting before applying selected dates.
- These are branch-only UI lifecycle guards. They do not claim end-to-end report PDF, project, or task service verification. No tests, analyzer, builds, Production writes, Edge Function deployments, GitHub PR/merge/push, or Vercel actions were run.

### AI and task dependency lifecycle follow-up — branch-only (2026-12-28)

- The AI Assistant refresh callback now checks that its owning page remains mounted before replacing its data Future after an asynchronous request.
- The task dependency editor now stops after loading candidate/dependency rows if the task page has been dismissed, before opening the editor dialog.
- No AI request, approval, execution, automation trigger, task mutation, or business-data operation was run as part of this review. Source changes only on the active branch; tests/analyzer/builds and Production writes remain deferred/unauthorized.
