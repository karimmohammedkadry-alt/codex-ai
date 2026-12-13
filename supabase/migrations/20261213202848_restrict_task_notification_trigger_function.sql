-- This is a trigger-only SECURITY DEFINER function. Prevent direct API/RPC execution.
-- The existing tasks_notify_assignee trigger continues to invoke it.
revoke execute on function public.notify_task_assignee() from public, anon, authenticated;
