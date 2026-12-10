# Phase 50 — AI Assistant & Business Intelligence

## Existing AI capabilities retained
- Authenticated Edge Function `codex-ai-assistant`.
- AI access permission check.
- Aggregated operational context.
- AI action proposals are logged in `ai_action_logs`.
- Owner review/approval before actions execute.
- Allowed actions remain internal task creation and Owner notification.
- `execute_codex_ai_actions` enforces `ai.manage` before execution.

## Added analytics
- Operational: overdue/blocked tasks, active/overdue projects.
- Sales: open opportunities and probability-weighted pipeline grouped by currency.
- Forecast: probability-weighted opportunities with expected close dates within 90 days, grouped by currency.
- Finance: paid receipts over the last 30 days, recorded operational expenses, net recorded cash movement, overdue pending payments, and active subscriptions normalized to a monthly equivalent.
- Team performance: current-week target count and average completion percentage.

## Financial safeguards
- EGP, USD, SAR, and other currencies are never summed together.
- Net recorded cash movement is explicitly not labeled accounting profit.
- Pipeline forecast is probability-weighted and not treated as guaranteed revenue.
- Queries execute through the signed-in user's Supabase session and remain subject to existing RLS.
- AI receives aggregate values only, not client names, phone numbers, emails, or other personal details.

## Configuration
The generative assistant requires the `OPENAI_API_KEY` Edge Function Secret. This phase does not create or invent a key. If the secret is absent, the Edge Function returns its existing configuration response while local analytics remain available.

## No data seeding
No demo finance records, target rows, employee accounts, or AI requests were inserted.
