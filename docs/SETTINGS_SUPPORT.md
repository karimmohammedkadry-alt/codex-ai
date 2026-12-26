# Settings, Security, Integrations, and Support — Stage 7

This document records the source-level review of the authenticated settings and account-support experience.

## Settings and appearance
- User preferences persist locale, theme mode, and in-app notification preference in `user_preferences`.
- Light, dark, and system appearance choices are available only inside Settings.
- App Lock supports PIN, pattern, or password with configurable lock timing and secure local storage.
- Excel import training is shown only to accounts with the relevant management/import permission.

## Account and security
- The profile page shows the signed-in user's identity, role, department, and job title.
- Display-name changes use the `update_own_profile_name` RPC.
- Password changes use Supabase Auth and the shared password-security service. The enforced minimum is 6 characters, matching the Supabase Auth minimum.
- A confirmed Sign Out action is now available on the Profile page and returns the user to Login after the session ends.
- System Logs are Owner-only in both navigation and the page itself.

## System Logs scope
- The log view displays severity, occurrence time, location, likely cause, suggested resolution, and error details.
- Current implementation is an in-memory session log with a 500-entry cap. It does not persist across app restarts and does not yet include server-side logs. The page explains this coverage limit to the Owner.

## Integrations
- API credentials are not placed in the public integration configuration. The client removes the secret from the row payload and sends it directly to the `test-api-integration` Edge Function.
- The deployed `test-api-integration` function is active and its `index.ts` matches the repository source on this branch.
- The integrations list now retains its last successful snapshot during refresh and coalesces repeated refresh requests.

## Help and product information
- Added a Help Center with guidance for sign-in, clients/CRM, tasks/projects, finance, reports, AI, and connectivity.
- Added an About CODEX page with the product description, version, language support, and permission/security explanation.
- Both pages are available to every authenticated user through Settings, mobile More navigation, desktop sidebar, and workspace search.

## Validation limits
- Source review and read-only deployed Edge Function comparison were performed.
- No Flutter format/analyze, automated tests, app builds, or visual QA were run; these remain deferred to Stage 8.
- No manual Vercel deployment was initiated. The branch's automatic Vercel integration checks reported `Deployment rate limited — retry in 24 hours` for `codex-ai` and `codex-system`; no successful deployment was recorded.
- No merge to the default branch was performed.
