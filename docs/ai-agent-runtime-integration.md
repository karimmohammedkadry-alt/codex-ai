# CODEX AI Agent Runtime Integration

## Current integration

The Flutter AI screen now uses the authenticated `codex-ai-agent-runtime` Edge Function instead of the legacy `codex-ai-assistant` Gemini endpoint and `ai_action_logs` execution path.

The deployed Production runtime source and its two shared dependencies are mirrored in this repository:

- `supabase/functions/codex-ai-agent-runtime/index.ts`
- `supabase/functions/_shared/codex-ai-tool-registry.ts`
- `supabase/functions/_shared/system_logger.ts`

The runtime is configured with JWT verification enabled. The Flutter client obtains the enabled general Operations Agent through the caller-authenticated Supabase client and invokes the Edge Function with the user's session.

## Request lifecycle

1. The user submits a prompt to the `plan` action.
2. The runtime verifies the session, `ai.view`, active employee profile, Agent scope, enabled tool registry, and each tool permission.
3. The provider returns a plan. The runtime validates every proposed tool and its input schema.
4. Read-only plans execute through the runtime. Plans containing a write action move to `awaiting_approval`.
5. A user with `ai.manage` can approve or reject the finalized plan through the `review` action.
6. Approved plans are executed through `execute` by the original requester only. A Manager/Owner can approve another employee's finalized plan, but cannot execute it under their own broader data scope; the requester executes it from their account. The run owner can cancel an eligible run through `cancel`.

The Flutter repository does not query or mutate business tables directly, apart from reading the RLS-scoped Agent run history. Server-side permissions and scope checks remain authoritative. The UI restores pending approvals and queued, approved runs from this history after navigation or refresh.

## Enabled tool surface currently present in Production

The database currently enables these five tool keys:

- `tasks.summary`
- `projects.summary`
- `clients.summary`
- `sales.pipeline.summary`
- `tasks.create`

The `finance.cash.summary` database row remains disabled. The runtime registry does not expose it. The AI screen no longer loads Finance tables or reads/writes legacy `ai_action_logs`.

## Remaining planned work

The broader approved product scope contains 33 operational tasks plus general chat. The 14 logical tools previously mapped for that scope are not all implemented or enabled yet. The nine additional tool definitions/handlers, their exact permission and data-scope contracts, and the corresponding database configuration must be completed before the full task list can be represented as available.

Quotation data already has dedicated `sales_quotations` and `sales_quotation_items` tables. Future quotation drafting must reuse that schema rather than create a parallel quotation system.

## Safety and rollout boundaries

- No Supabase Production schema, row, secret, or Edge Function was changed as part of this repository integration.
- No provider request, AI run, worker, automation trigger, or Cron job was activated during implementation.
- Finance is excluded from AI context and tool access; Finance remains a CODEX business module.
- Existing legacy AI logs and records are preserved as historical data.
- Provider credentials and free-tier attestations remain server-side. The app does not contain provider API keys.
- Preview deployments may not be able to call the Production runtime until their exact origin is explicitly added to its CORS allowlist. Do not broaden the allowlist to arbitrary Vercel preview domains.
- Automated tests and final end-to-end verification remain deferred to the final QA stage, per project direction.
