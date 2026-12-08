-- Existing write_audit_log() triggers already cover these tables.
-- Keep only one audit record per row mutation.
drop trigger if exists codex_audit_clients on public.clients;
drop trigger if exists codex_audit_projects on public.projects;
drop trigger if exists codex_audit_tasks on public.tasks;
