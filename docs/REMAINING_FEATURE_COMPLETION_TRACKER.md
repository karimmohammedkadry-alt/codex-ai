# CODEX Remaining Feature Completion Tracker

Updated: 2026-12-23
Target branch: codex/phase1-core-redesign-ai-foundation

This register distinguishes source implementation from production activation. A migration committed to this branch is **not** applied to the Production Supabase project.

## Implemented in this development pass

| Area | Change | Activation state |
|---|---|---|
| Contract documents | Version groups, numbered revisions, current-version tracking, immutable version identity, and protection against deleting a revision that has a successor | Migration committed; UI updated to upload a new revision from the current version; database activation pending |
| Subscription billing | Idempotent invoice generation per subscription billing period, row locking, invoice line creation, next-cycle advancement, and a daily Cairo-time cron job | Migration committed; no payment collection or card charging is performed; database activation pending |
| Attendance closeout | Monthly employee attendance snapshots, pending/approved/rejected review states, owner/admin review permission, required rejection comment, and protected RPC-only writes | Migration and review panel committed; database activation pending |
| Regression coverage | Read-only catalog checks for document versioning, subscription billing, and attendance approval security | SQL tests committed; not yet executed |

## Existing capabilities verified from source or Production metadata

- Task dependency data and a database guard already exist. Do not replace them with a second dependency engine; verify the UI timeline/Gantt and edge cases in the final test phase.
- The AI Agent runtime is deployed and active. Its request path authenticates the caller, checks the AI permission, scopes agents by department, validates enabled tools against the allowlist, and requires human approval for high-risk tools. Operational end-to-end validation remains outstanding.
- Social OAuth, connection records, sync history, and scheduled metric synchronization exist. The current scheduled worker synchronizes account data; it does not publish scheduled content to social platforms.
- Attendance shift assignment and schedule generation have atomic database functions. Device-level clock-in/out and full manager review flow still need validation.
- Finance invoice/payment lifecycle guards and subscription status transition guards already exist.

## Remaining work and external dependencies

### Social publishing
Not marked complete. A safe publisher must be implemented separately for each supported provider and content type. It requires verified provider app configuration, publishing scopes, account/page permissions, valid token lifetimes, media upload handling, and provider review where required. The current project configuration does not establish that all of these are available. Never simulate success by merely changing a CODEX post status to published.

### Backup and restore
Not marked complete. The current Supabase plan/backup constraints do not provide a verified restore workflow. Do not create an unverified backup job or claim recoverability. A plan with suitable backup/PITR retention and a controlled restore target is required before this can be completed safely.

### Attendance review
A monthly closeout and review workflow is now present in the development branch: managers can submit monthly snapshots; Owner/Admin can approve or reject; rejection requires a comment; approved periods cannot be silently resubmitted. Apply the migration and run the regression script before calling it active. It is not payroll processing. Leave management remains explicitly out of scope.

### Gantt and dependencies
The dependency model, database enforcement, and a basic visual task timeline already exist. The current timeline is not yet a full Gantt editor: verify date scaling, dependency visualization/editing, all four dependency types, lag handling, cycle rejection, and behavior when a predecessor is delayed. Do not add duplicate dependency storage.

### AI Agent operations
Runtime and approval tables exist. Remaining work: verify the run lifecycle from request to approved tool execution, idempotency, cancellation, retry handling, usage/cost reporting, and failure recovery without bypassing caller permissions. Never auto-approve high-risk tools.

### Security review
Production health metadata currently reports 28 authenticated-executable SECURITY DEFINER functions and leaked-password protection disabled. A read-only review of sensitive permission-management routines found internal Owner-role checks; social/API Vault token read/write routines are granted to service_role rather than authenticated; and several entries are trigger helpers. These findings explain why the warning count must not be treated as 28 confirmed vulnerabilities. The full function-by-function call-site audit remains open; do not blanket-revoke. Enable leaked-password protection manually in Supabase Authentication settings after confirming the setting with the project owner.

### Device validation
CI builds are not device smoke tests. Actual Windows installation, Android install/login, Arabic RTL, file upload/download, notifications, and offline/reconnect flows require the target devices and a controlled account matrix.

## Safety and release controls

- Do not apply the new migrations to Production without fresh explicit approval.
- Do not merge the development branch into main.
- Do not create a Production deployment.
- Preserve all social accounts, provider connections, token references, and existing customer data.
- Do not add Leave Management or electronic signatures.
- Run the final analyzer, tests, and platform builds only in the explicitly approved final verification phase.
- Do not describe any feature as production-ready until the migration is applied, permissions are checked, tests pass, and the user-facing workflow is validated.


## Phase 1 closeout update — 2026-12-25

### Production reconciliation completed
- 256/256 branch migration SQL files match 256/256 Production migration ledger entries by exact version and name.
- 89/89 public tables have RLS enabled; no public base table was found without RLS.
- 12/12 Supabase Edge Functions are ACTIVE. Seven stale deployed functions were redeployed from reviewed branch source with their original `verify_jwt` settings preserved; entrypoints and required shared files were compared byte-for-byte. The other five already matched source.
- Sales `sales.create_own` permission and ownership guards are active.
- New Production migration `20261225144751_guard_task_initial_state` prevents direct API insertion of tasks already In Progress/Done or with actual start/completion timestamps.
- Security catalog screen: 58 public SECURITY DEFINER functions, none executable by anon; 34 authenticated-executable functions have empty search_path and actor/permission guard markers. Critical Security Advisor issue list is empty; this is not a full behavioral audit.

### Offline work completed in this pass
- Encrypted, per-user task-status outbox and idempotent server replay are wired to task status controls.
- A bounded AES-256-GCM task snapshot (up to 100 tasks / 64 KiB plaintext) supports a limited read-only Tasks view on network failure. Create/edit/delete and attachment/detail actions are disabled in that mode; task-status changes remain queued and pending status is overlaid on the cached list.
- Foreground retry runs while the Tasks workspace is open. Replay is serialized and bound to the requesting UID. Sign-out/account switch hides the prior user's cache/queue without silently deleting unsynced work.
- This is not full offline support: other modules have no offline cache and there is no OS-level background worker or end-to-end offline replay/conflict acceptance.

### Automated verification on code head `7f214931a6ba1800bcd572a8085b7178d284fbd9`
- Flutter analysis: passed.
- Widget/unit tests: passed.
- Flutter Web release build: passed; artifact uploaded.
- Windows desktop release build: passed; artifact uploaded.
- Android internal test APK: passed; artifact uploaded. This artifact uses Production Supabase configuration and is not a signed public release.
- Edge Function type-check: passed.
- Vercel Preview: READY at `https://codex-system-2sud7pgj0-codex-7d26.vercel.app`.

### Remaining release blockers / capability gaps
- No approved external backup destination or credentials; no DB/Storage backup or restore drill.
- Native Supabase leaked-password protection remains disabled on Free; no plan upgrade was approved. App-side profile password screening remains bypassable through direct Auth API calls.
- Social scheduled publishing is not provider-dispatched.
- Full Gantt editing, end-to-end AI Agent lifecycle acceptance, project cost-allocation reconciliation, Knowledge Base attachment/review completion, and cross-module offline support remain open.
- No OS-level background sync worker.
- Manual browser/visual/physical-device acceptance and real authorized workflow acceptance remain outstanding. Employee test accounts are excluded from the release gate per the Owner's instruction.

### Controls preserved
- PR #38 remains Draft/open/unmerged.
- No Vercel Production deployment/promotion, no plan upgrade, no test environment, and no synthetic Production records were created.
- The Owner's explicit exclusions remain: no Leave Management and no electronic-signature feature.


## Follow-up hardening — social publication evidence (2026-12-25)

The Social Content screen previously allowed a permitted user to set a post to `published` while passing a null post URL. The lifecycle RPC already supports storing an HTTP(S) URL, but the UI did not require evidence. The UI now opens an explicit confirmation dialog, explains that CODEX does not publish to the provider, validates an HTTP(S) URL with a non-empty host, and passes that URL to `transition_codex_social_post`. The success message explicitly says the app only recorded the external publication and did not send content to the platform.

This reduces accidental false-positive publication records but does not implement provider publishing, provider API credentials, media upload, token refresh, or scheduled dispatch. Automated CI is running for this source change; do not call it verified until those checks complete.


## Follow-up hardening — private Knowledge Base attachments (2026-12-25)

- Added and applied Production migration `20261225175012_knowledge_article_private_attachments`.
- New `public.knowledge_article_attachments` metadata table uses RLS, active-account checks, `knowledge.manage` for writes/deletes, and article-visibility checks for reads.
- New private Storage bucket `codex-knowledge-files` is limited to 20 MiB and an allowlist of PDF, DOC/DOCX, XLSX, PNG/JPEG/WebP and TXT.
- Three table policies and three Storage object policies were verified in Production. Catalog checks confirm table RLS enabled, bucket `public=false`, and no anon SELECT privilege.
- Knowledge Base article UI now lists attachments, uploads files with rollback cleanup if metadata insert fails, opens files using 5-minute signed URLs, and offers manager-only deletion. Article deletion is restricted while attachments remain, preventing silent orphaning.
- No article records or test files were inserted into Production. Binary upload/download acceptance with an authorized account remains outstanding; CI is running for the Flutter UI change.


### Knowledge attachment cleanup hardening — 2026-12-25
- Follow-up Production migration `20261225175428_allow_knowledge_attachment_orphan_cleanup` updates the Storage delete policy so a Knowledge manager can remove a failed-upload orphan from the folder of an existing article, even when metadata insertion did not complete.
- Deletion remains restricted to the private Knowledge bucket, active CODEX accounts, `knowledge.manage`, and a valid existing article UUID folder. This makes the Flutter upload rollback path effective without granting broad Storage deletion.
- Migration ledger and source filename are aligned. No test file or article was created in Production.


### Knowledge attachment metadata privilege hardening — 2026-12-25
- Applied Production migration `20261225175715_revoke_knowledge_attachment_update_privilege`.
- Explicitly revoked all table privileges from anon, public and authenticated, then granted only SELECT, INSERT and DELETE to authenticated. Metadata updates are not part of the app workflow.
- Production catalog verification: anon SELECT/INSERT/UPDATE/DELETE all false; authenticated SELECT/INSERT/DELETE true and UPDATE false. The SQL regression script now asserts this invariant.


### Additional product-scope gaps confirmed — 2026-12-25
- A generic configurable approval/workflow engine is not present. Existing approval flows are feature-specific (AI Agent runs, attendance period closeout, payment reversals). Workflow definitions, reusable steps, delegation, SLAs and centralized action history remain future work.
- Employee capabilities exist within the shared role-aware app (tasks, attendance, targets), but a distinct employee-first mobile home/workspace and full device acceptance remain open.
