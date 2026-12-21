-- Expose a caller-scoped permission check for authenticated Edge Function clients.
-- The implementation remains in the private schema; this wrapper only evaluates
-- the current caller and does not accept a target user identifier.
create or replace function public.has_codex_permission(p_permission_key text)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $function$
  select private.has_codex_permission(p_permission_key);
$function$;

revoke all on function public.has_codex_permission(text) from public;
revoke all on function public.has_codex_permission(text) from anon;
grant execute on function public.has_codex_permission(text) to authenticated;

comment on function public.has_codex_permission(text) is
  'Returns the current authenticated CODEX user permission only; delegates to the private authorization function.';
