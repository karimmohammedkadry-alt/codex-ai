select vault.create_secret(encode(gen_random_bytes(32),'hex'),'codex_infrastructure_cron_secret','Private shared secret for scheduled CODEX infrastructure checks',null)
where not exists(select 1 from vault.secrets where name='codex_infrastructure_cron_secret');
create or replace function public.verify_codex_infrastructure_cron_secret(p_secret text)
returns boolean language sql security definer set search_path=public,vault as $$
 select p_secret is not null and p_secret=(select decrypted_secret from vault.decrypted_secrets where name='codex_infrastructure_cron_secret' limit 1);
$$;
revoke all on function public.verify_codex_infrastructure_cron_secret(text) from public,anon,authenticated;
grant execute on function public.verify_codex_infrastructure_cron_secret(text) to service_role;
select cron.unschedule(jobid) from cron.job where jobname='codex-infrastructure-checks';
select cron.schedule('codex-infrastructure-checks','*/5 * * * *',$job$
 select net.http_post(
  url := (select decrypted_secret from vault.decrypted_secrets where name='codex_project_url' limit 1)||'/functions/v1/check-infrastructure',
  headers := jsonb_build_object('Content-Type','application/json','x-cron-secret',(select decrypted_secret from vault.decrypted_secrets where name='codex_infrastructure_cron_secret' limit 1)),
  body := jsonb_build_object('scheduled',true),
  timeout_milliseconds := 15000
 );
$job$);
