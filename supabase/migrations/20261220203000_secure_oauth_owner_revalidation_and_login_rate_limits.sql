-- Phase 7: service-role-only helpers for OAuth owner revalidation and login throttling.
-- Raw usernames and IP addresses are never stored; login keys are SHA-256 digests.

create table if not exists private.codex_login_rate_limits (
  key_hash text primary key check (key_hash ~ '^[0-9a-f]{64}
revoke all on table private.codex_login_rate_limits from public, anon, authenticated;
grant all on table private.codex_login_rate_limits to service_role;

create or replace function private.has_codex_user_permission(
  p_firebase_uid text,
  p_permission_key text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_role text;
  v_department text;
  v_override boolean;
  v_template_allowed boolean;
  v_default boolean;
begin
  if p_firebase_uid is null or btrim(p_firebase_uid) = '' or
     p_permission_key is null or btrim(p_permission_key) = '' then
    return false;
  end if;

  select lower(u.role), u.department
    into v_role, v_department
    from public.app_users u
   where u.firebase_uid = p_firebase_uid
     and u.is_active = true;

  if not found or v_role = 'disabled' then
    return false;
  end if;

  if p_permission_key = 'users.manage' then
    return v_role = 'owner';
  end if;
  if v_role = 'owner' then
    return true;
  end if;

  select o.is_allowed into v_override
    from public.user_permission_overrides o
   where o.firebase_uid = p_firebase_uid
     and o.permission_key = p_permission_key;
  if found then
    return v_override;
  end if;

  select i.is_allowed into v_template_allowed
    from public.user_permission_template_assignments a
    join public.permission_templates t
      on t.id = a.template_id and t.is_active = true
    join public.permission_template_items i
      on i.template_id = t.id
   where a.firebase_uid = p_firebase_uid
     and i.permission_key = p_permission_key
     and (t.department_key is null or t.department_key is not distinct from v_department);
  if found then
    return v_template_allowed;
  end if;

  if v_role = 'member' and v_department in ('sales', 'marketing', 'social') then
    select dp.is_allowed into v_default
      from public.department_permissions dp
     where dp.department_key = v_department
       and dp.permission_key = p_permission_key;
    if found then
      return v_default;
    end if;
  end if;

  select rp.is_allowed into v_default
    from public.role_permissions rp
   where rp.role_key = v_role
     and rp.permission_key = p_permission_key;
  return coalesce(v_default, false);
end;
$function$;

revoke all on function private.has_codex_user_permission(text, text) from public, anon, authenticated;
grant execute on function private.has_codex_user_permission(text, text) to service_role;

create or replace function public.is_codex_user_authorized(
  p_firebase_uid text,
  p_permission_key text
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select private.has_codex_user_permission(p_firebase_uid, p_permission_key);
$function$;

revoke all on function public.is_codex_user_authorized(text, text) from public, anon, authenticated;
grant execute on function public.is_codex_user_authorized(text, text) to service_role;

create or replace function public.consume_codex_login_attempt(
  p_key_hash text,
  p_limit integer,
  p_window_seconds integer
)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $function$
declare
  v_attempt_count integer;
  v_now timestamptz := clock_timestamp();
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'service role required' using errcode = '42501';
  end if;
  if p_key_hash is null or p_key_hash !~ '^[0-9a-f]{64}
    raise exception 'invalid rate limit parameters' using errcode = '22023';
  end if;

  delete from private.codex_login_rate_limits
   where updated_at < v_now - interval '24 hours';

  insert into private.codex_login_rate_limits(key_hash, window_started_at, attempt_count, updated_at)
  values (p_key_hash, v_now, 1, v_now)
  on conflict (key_hash) do update
    set window_started_at = case
          when private.codex_login_rate_limits.window_started_at <= v_now - make_interval(secs => p_window_seconds)
          then v_now
          else private.codex_login_rate_limits.window_started_at
        end,
        attempt_count = case
          when private.codex_login_rate_limits.window_started_at <= v_now - make_interval(secs => p_window_seconds)
          then 1
          else private.codex_login_rate_limits.attempt_count + 1
        end,
        updated_at = v_now
  returning attempt_count into v_attempt_count;

  return v_attempt_count <= p_limit;
end;
$function$;

revoke all on function public.consume_codex_login_attempt(text, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_codex_login_attempt(text, integer, integer) to service_role;

comment on function public.is_codex_user_authorized(text, text) is
  'Service-role-only check that revalidates an active CODEX user and their effective permission for an in-flight server-side OAuth callback.';
comment on function public.consume_codex_login_attempt(text, integer, integer) is
  'Service-role-only atomic sliding-window counter keyed by SHA-256 digests; stores no raw usernames or IP addresses.';
 or
     p_limit is null or p_limit < 1 or p_limit > 100 or
     p_window_seconds is null or p_window_seconds < 60 or p_window_seconds > 3600 then
    raise exception 'invalid rate limit parameters' using errcode = '22023';
  end if;

  insert into private.codex_login_rate_limits(key_hash, window_started_at, attempt_count, updated_at)
  values (p_key_hash, v_now, 1, v_now)
  on conflict (key_hash) do update
    set window_started_at = case
          when private.codex_login_rate_limits.window_started_at <= v_now - make_interval(secs => p_window_seconds)
          then v_now
          else private.codex_login_rate_limits.window_started_at
        end,
        attempt_count = case
          when private.codex_login_rate_limits.window_started_at <= v_now - make_interval(secs => p_window_seconds)
          then 1
          else private.codex_login_rate_limits.attempt_count + 1
        end,
        updated_at = v_now
  returning attempt_count into v_attempt_count;

  return v_attempt_count <= p_limit;
end;
$function$;

revoke all on function public.consume_codex_login_attempt(text, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_codex_login_attempt(text, integer, integer) to service_role;

comment on function public.is_codex_user_authorized(text, text) is
  'Service-role-only check that revalidates an active CODEX user and their effective permission for an in-flight server-side OAuth callback.';
comment on function public.consume_codex_login_attempt(text, integer, integer) is
  'Service-role-only atomic sliding-window counter keyed by SHA-256 digests; stores no raw usernames or IP addresses.';
),
  window_started_at timestamptz not null,
  attempt_count integer not null check (attempt_count > 0),
  updated_at timestamptz not null default now()
);

create index if not exists codex_login_rate_limits_updated_at_idx
  on private.codex_login_rate_limits(updated_at);

revoke all on table private.codex_login_rate_limits from public, anon, authenticated;
grant all on table private.codex_login_rate_limits to service_role;

create or replace function private.has_codex_user_permission(
  p_firebase_uid text,
  p_permission_key text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_role text;
  v_department text;
  v_override boolean;
  v_template_allowed boolean;
  v_default boolean;
begin
  if p_firebase_uid is null or btrim(p_firebase_uid) = '' or
     p_permission_key is null or btrim(p_permission_key) = '' then
    return false;
  end if;

  select lower(u.role), u.department
    into v_role, v_department
    from public.app_users u
   where u.firebase_uid = p_firebase_uid
     and u.is_active = true;

  if not found or v_role = 'disabled' then
    return false;
  end if;

  if p_permission_key = 'users.manage' then
    return v_role = 'owner';
  end if;
  if v_role = 'owner' then
    return true;
  end if;

  select o.is_allowed into v_override
    from public.user_permission_overrides o
   where o.firebase_uid = p_firebase_uid
     and o.permission_key = p_permission_key;
  if found then
    return v_override;
  end if;

  select i.is_allowed into v_template_allowed
    from public.user_permission_template_assignments a
    join public.permission_templates t
      on t.id = a.template_id and t.is_active = true
    join public.permission_template_items i
      on i.template_id = t.id
   where a.firebase_uid = p_firebase_uid
     and i.permission_key = p_permission_key
     and (t.department_key is null or t.department_key is not distinct from v_department);
  if found then
    return v_template_allowed;
  end if;

  if v_role = 'member' and v_department in ('sales', 'marketing', 'social') then
    select dp.is_allowed into v_default
      from public.department_permissions dp
     where dp.department_key = v_department
       and dp.permission_key = p_permission_key;
    if found then
      return v_default;
    end if;
  end if;

  select rp.is_allowed into v_default
    from public.role_permissions rp
   where rp.role_key = v_role
     and rp.permission_key = p_permission_key;
  return coalesce(v_default, false);
end;
$function$;

revoke all on function private.has_codex_user_permission(text, text) from public, anon, authenticated;
grant execute on function private.has_codex_user_permission(text, text) to service_role;

create or replace function public.is_codex_user_authorized(
  p_firebase_uid text,
  p_permission_key text
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select private.has_codex_user_permission(p_firebase_uid, p_permission_key);
$function$;

revoke all on function public.is_codex_user_authorized(text, text) from public, anon, authenticated;
grant execute on function public.is_codex_user_authorized(text, text) to service_role;

create or replace function public.consume_codex_login_attempt(
  p_key_hash text,
  p_limit integer,
  p_window_seconds integer
)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $function$
declare
  v_attempt_count integer;
  v_now timestamptz := clock_timestamp();
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'service role required' using errcode = '42501';
  end if;
  if p_key_hash is null or p_key_hash !~ '^[0-9a-f]{64}
    raise exception 'invalid rate limit parameters' using errcode = '22023';
  end if;

  delete from private.codex_login_rate_limits
   where updated_at < v_now - interval '24 hours';

  insert into private.codex_login_rate_limits(key_hash, window_started_at, attempt_count, updated_at)
  values (p_key_hash, v_now, 1, v_now)
  on conflict (key_hash) do update
    set window_started_at = case
          when private.codex_login_rate_limits.window_started_at <= v_now - make_interval(secs => p_window_seconds)
          then v_now
          else private.codex_login_rate_limits.window_started_at
        end,
        attempt_count = case
          when private.codex_login_rate_limits.window_started_at <= v_now - make_interval(secs => p_window_seconds)
          then 1
          else private.codex_login_rate_limits.attempt_count + 1
        end,
        updated_at = v_now
  returning attempt_count into v_attempt_count;

  return v_attempt_count <= p_limit;
end;
$function$;

revoke all on function public.consume_codex_login_attempt(text, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_codex_login_attempt(text, integer, integer) to service_role;

comment on function public.is_codex_user_authorized(text, text) is
  'Service-role-only check that revalidates an active CODEX user and their effective permission for an in-flight server-side OAuth callback.';
comment on function public.consume_codex_login_attempt(text, integer, integer) is
  'Service-role-only atomic sliding-window counter keyed by SHA-256 digests; stores no raw usernames or IP addresses.';
 or
     p_limit is null or p_limit < 1 or p_limit > 100 or
     p_window_seconds is null or p_window_seconds < 60 or p_window_seconds > 3600 then
    raise exception 'invalid rate limit parameters' using errcode = '22023';
  end if;

  insert into private.codex_login_rate_limits(key_hash, window_started_at, attempt_count, updated_at)
  values (p_key_hash, v_now, 1, v_now)
  on conflict (key_hash) do update
    set window_started_at = case
          when private.codex_login_rate_limits.window_started_at <= v_now - make_interval(secs => p_window_seconds)
          then v_now
          else private.codex_login_rate_limits.window_started_at
        end,
        attempt_count = case
          when private.codex_login_rate_limits.window_started_at <= v_now - make_interval(secs => p_window_seconds)
          then 1
          else private.codex_login_rate_limits.attempt_count + 1
        end,
        updated_at = v_now
  returning attempt_count into v_attempt_count;

  return v_attempt_count <= p_limit;
end;
$function$;

revoke all on function public.consume_codex_login_attempt(text, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_codex_login_attempt(text, integer, integer) to service_role;

comment on function public.is_codex_user_authorized(text, text) is
  'Service-role-only check that revalidates an active CODEX user and their effective permission for an in-flight server-side OAuth callback.';
comment on function public.consume_codex_login_attempt(text, integer, integer) is
  'Service-role-only atomic sliding-window counter keyed by SHA-256 digests; stores no raw usernames or IP addresses.';
