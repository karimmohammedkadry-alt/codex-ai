-- The atomic project-task RPC performs explicit account and permission checks.
-- Run it as the caller so table grants and RLS remain in force.
ALTER FUNCTION public.create_codex_project_task_atomically(uuid, jsonb) SECURITY INVOKER;
