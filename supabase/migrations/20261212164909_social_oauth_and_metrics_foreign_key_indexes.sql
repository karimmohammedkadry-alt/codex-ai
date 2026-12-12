-- Cover the newly introduced foreign keys used by OAuth cleanup and metrics joins.
create index if not exists social_oauth_states_owner_uid_idx
  on public.social_oauth_states(owner_uid);
create index if not exists social_oauth_states_social_account_id_idx
  on public.social_oauth_states(social_account_id);
create index if not exists social_post_metrics_daily_post_account_fk_idx
  on public.social_post_metrics_daily(social_post_id, social_account_id);