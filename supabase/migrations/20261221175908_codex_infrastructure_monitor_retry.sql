-- Retry infrastructure checks once per minute. The function filters each monitor by interval_minutes and last_checked_at,
-- so this retries transient invocation failures without increasing a monitor's configured check frequency.
SELECT cron.alter_job(
  job_id := 4,
  schedule := '* * * * *',
  command := $cmd$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name='codex_project_url' limit 1) || '/functions/v1/check-infrastructure',
      headers := jsonb_build_object(
        'Content-Type','application/json',
        'x-cron-secret',(select decrypted_secret from vault.decrypted_secrets where name='codex_infrastructure_cron_secret' limit 1)
      ),
      body := jsonb_build_object('scheduled',true),
      timeout_milliseconds := 45000
    );
  $cmd$,
  database := NULL,
  username := NULL,
  active := true
);
