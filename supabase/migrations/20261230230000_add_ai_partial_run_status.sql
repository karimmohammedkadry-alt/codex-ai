-- Preserve successful tool results when a later tool call fails.
-- Branch-only: apply only with the matching Runtime version during approved rollout.

alter table public.codex_ai_agent_runs
  drop constraint if exists codex_ai_agent_runs_status_check;

alter table public.codex_ai_agent_runs
  add constraint codex_ai_agent_runs_status_check
  check (status = any (array[
    'queued'::text,
    'running'::text,
    'awaiting_approval'::text,
    'succeeded'::text,
    'partial'::text,
    'failed'::text,
    'cancelled'::text
  ]));
