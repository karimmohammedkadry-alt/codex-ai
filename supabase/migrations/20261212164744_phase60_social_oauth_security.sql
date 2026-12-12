-- Phase 60: secure OAuth state and server-only provider token storage.
-- OAuth state and token references are never readable by authenticated clients.
create table if not exists public.social_oauth_states (
  state_hash text primary key check (length(state_hash) = 64),
  social_account_id uuid not null references public.social_accounts(id) on delete cascade,
  provider text not null check (provider in ('facebook','instagram','tiktok')),
  owner_uid text not null references public.app_users(firebase_uid) on delete cascade,
  redirect_uri text not null,
  code_verifier text,
  expires_at timestamptz not null,
  consumed_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists social_oauth_states_expiry_idx
  on public.social_oauth_states(expires_at);

create table if not exists public.social_provider_token_refs (
  social_account_id uuid primary key references public.social_accounts(id) on delete cascade,
  provider text not null check (provider in ('facebook','instagram','tiktok')),
  vault_secret_id uuid not null,
  updated_at timestamptz not null default now()
);
alter table public.social_oauth_states enable row level security;
alter table public.social_provider_token_refs enable row level security;
revoke all on public.social_oauth_states, public.social_provider_token_refs
  from public, anon, authenticated;
grant all on public.social_oauth_states, public.social_provider_token_refs to service_role;

create or replace function public.store_social_provider_token(
  p_social_account_id uuid,
  p_provider text,
  p_secret text
) returns void
language plpgsql
security definer
set search_path = pg_catalog, public, vault, pg_temp
as $$
declare
  v_secret_id uuid;
  v_name text;
begin
  if p_provider not in ('facebook','instagram','tiktok') then
    raise exception 'Unsupported social provider';
  end if;
  if p_secret is null or length(p_secret) < 8 or length(p_secret) > 20000 then
    raise exception 'Social provider credential payload length is invalid';
  end if;
  if not exists (
    select 1 from public.social_accounts
    where id = p_social_account_id and platform = p_provider
  ) then
    raise exception 'Social account/provider mismatch';
  end if;

  select vault_secret_id into v_secret_id
  from public.social_provider_token_refs
  where social_account_id = p_social_account_id;

  if v_secret_id is not null and not exists (
    select 1 from vault.secrets where id = v_secret_id
  ) then
    v_secret_id := null;
  end if;

  v_name := 'codex_social_provider_' || p_social_account_id::text;
  if v_secret_id is null then
    v_secret_id := vault.create_secret(
      new_secret := p_secret,
      new_name := v_name,
      new_description := 'CODEX server-only social provider OAuth credentials'
    );
  else
    perform vault.update_secret(
      secret_id := v_secret_id,
      new_secret := p_secret,
      new_name := v_name,
      new_description := 'CODEX server-only social provider OAuth credentials'
    );
  end if;

  insert into public.social_provider_token_refs(social_account_id, provider, vault_secret_id, updated_at)
  values (p_social_account_id, p_provider, v_secret_id, now())
  on conflict (social_account_id) do update
    set provider = excluded.provider,
        vault_secret_id = excluded.vault_secret_id,
        updated_at = now();
end;
$$;

create or replace function public.get_social_provider_token(p_social_account_id uuid)
returns text
language plpgsql
security definer
set search_path = pg_catalog, public, vault, pg_temp
as $$
declare
  v_secret_id uuid;
  v_secret text;
begin
  select vault_secret_id into v_secret_id
  from public.social_provider_token_refs
  where social_account_id = p_social_account_id;
  if v_secret_id is null then return null; end if;
  select decrypted_secret into v_secret
  from vault.decrypted_secrets
  where id = v_secret_id;
  return v_secret;
end;
$$;

revoke all on function public.store_social_provider_token(uuid,text,text)
  from public, anon, authenticated;
revoke all on function public.get_social_provider_token(uuid)
  from public, anon, authenticated;
grant execute on function public.store_social_provider_token(uuid,text,text)
  to service_role;
grant execute on function public.get_social_provider_token(uuid)
  to service_role;

-- Expired or consumed OAuth states are cleaned by a scheduled database job later.
