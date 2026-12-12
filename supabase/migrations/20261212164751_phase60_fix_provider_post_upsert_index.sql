-- Make provider post identity directly inferable by PostgREST upsert.
-- NULL provider IDs remain allowed and are not considered equal by default.
drop index if exists public.social_posts_provider_identity_idx;
create unique index social_posts_provider_identity_idx
  on public.social_posts(social_account_id, provider_post_id);
