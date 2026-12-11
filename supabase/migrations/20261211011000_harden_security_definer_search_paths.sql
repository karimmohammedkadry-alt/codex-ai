-- Harden name resolution for the SECURITY DEFINER functions that must remain
-- callable by authenticated users for RLS policy evaluation or guarded RPC use.
-- Every application object referenced by these functions is schema-qualified.
-- An empty search_path prevents caller-controlled schemas/temp objects from
-- shadowing names while PostgreSQL still resolves built-ins from pg_catalog.

alter function public.assign_clients_bulk(uuid[], text, text) set search_path = '';
alter function public.clear_codex_user_permission(text, text) set search_path = '';
alter function public.current_codex_role() set search_path = '';
alter function public.current_codex_role_key() set search_path = '';
alter function public.current_firebase_uid() set search_path = '';
alter function public.has_codex_permission(text) set search_path = '';
alter function public.is_active_codex_user() set search_path = '';
alter function public.is_assigned_client(uuid) set search_path = '';
alter function public.set_codex_user_active(text, boolean) set search_path = '';
alter function public.set_codex_user_permission(text, text, boolean) set search_path = '';
alter function public.set_codex_user_role(text, text) set search_path = '';
