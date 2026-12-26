-- Defense in depth for private internal state tables.
-- Client roles have no direct table grants; privileged SECURITY DEFINER
-- functions owned by postgres remain the only intended access path.
-- RLS is enabled but not forced so those controlled functions keep working.

begin;

alter table private.codex_offline_task_operations enable row level security;
alter table private.codex_ai_agent_run_rate_limits enable row level security;

commit;
