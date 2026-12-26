# Stage 2 — Core Screens

## Scope
This stage establishes the signed-out entry experience, branded loading state, role-aware home routing, and the authenticated dashboard.

## Implemented behavior

### Sign-in
- Company username and password are the only credential fields.
- Username input is normalized and validated against the backend contract (3–40 lowercase ASCII letters, digits, dots, underscores, or hyphens).
- Password visibility can be toggled; password input disables suggestions and autocorrect.
- Autofill is grouped and credentials are saved only after successful authentication.
- Duplicate submissions are ignored while a sign-in request is in progress.
- Authentication errors are presented in Arabic or English, including credential, network, server, and gateway-timeout cases.
- Authentication remains delegated to the Supabase-backed username-login Edge Function; the client does not construct an Auth email address.

### Loading and routing
- The pre-workspace loading state uses CODEX branding and skeleton UI.
- The authenticated router checks the current session and effective access policy.
- Access-policy loading, unavailable, and denied states have dedicated recovery/ retry UI.
- Owner/Admin accounts use the management dashboard; Member accounts use a focused employee workspace.
- Employee destinations are derived from effective route permissions and department. Supabase RLS remains the data security boundary.

### Dashboard
- Responsive metric and shortcut grids adapt to available width.
- Dashboard data refreshes without resetting the whole screen.
- Client, task, and CRM refresh paths preserve last-known data on transient errors where supported and expose retry actions.
- Retry controls compact to an icon on narrow metric cards.
- Task status, priority, and CRM activity labels use the localization layer.
- Finance and AI dashboard panels are only shown when the corresponding effective permissions allow them.

### Employee workspace
- Department-specific workspace identity and shortcuts are shown for Sales, Marketing, and Media.
- Task lists are limited to tasks assigned to the signed-in user and exclude completed/cancelled tasks.
- Navigation cards are filtered by effective route permissions.
- Empty, loading, error, and retry states are localized.

## Source review notes
- The username format enforced in the login form matches `AuthService.normalizeUsername` and its validation regex.
- Username resolution and session creation remain server-side through the existing Supabase Edge Function.
- Access-policy checks and route filtering are retained; no client-only permission check is treated as a replacement for database RLS.
- Dashboard refresh actions use existing providers and quiet refresh methods rather than forcing a full page reload.

## Validation status
- Source-level inspections and targeted source assertions were performed during implementation.
- Flutter formatting, analyzer, builds, emulator/device checks, visual comparison, and automated tests have **not** been run in this stage. They remain scheduled for the final QA stage.
- No manual Vercel deployment was initiated. The branch's automatic Vercel integration checks reported `Deployment rate limited — retry in 24 hours` for `codex-ai` and `codex-system`; no successful deployment was recorded.
