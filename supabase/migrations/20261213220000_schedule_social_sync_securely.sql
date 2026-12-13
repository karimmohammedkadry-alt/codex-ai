-- Phase 63: securely schedule social account synchronization.
-- The cron credential is generated inside Vault and is never committed or returned.

create or replace function public.verify_social_sync_cron_secret(p_candidate text)
returns boolean
language sql
security definer
set search_path = ''
as $$
  select coalesce(
    p_candidate is not null
    and length(p_candidate) >= 32
    and exists (
      select 1
      from vault.decrypted_secrets
      where name = 'codex_social_sync_cron_secret'
        and decrypted_secret = p_candidate
    ),
    false
  );
$$;

revoke all on function public.verify_social_sync_cron_secret(text) from public, anon, authenticated;
grant execute on function public.verify_social_sync_cron_secret(text) to service_role;

select vault.create_secret(
  encode(gen_random_bytes(32), 'hex'),
  'codex_social_sync_cron_secret',
  'Dedicated credential for the CODEX scheduled social sync Edge Function'
);

select cron.unschedule(jobid)
from cron.job
where jobname = 'codex-social-sync-scheduler';

select cron.schedule(
  'codex-social-sync-scheduler',
  '0 */6 * * *',
  $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'codex_project_url' limit 1)
        || '/functions/v1/social-sync-scheduler',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'codex_social_sync_cron_secret' limit 1)
      ),
      body := jsonb_build_object('scheduled', true),
      timeout_milliseconds := 120000
    );
  $job$
);
