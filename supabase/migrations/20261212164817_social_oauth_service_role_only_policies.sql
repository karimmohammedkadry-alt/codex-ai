-- Make the service-role-only access boundary explicit for server-owned OAuth tables.
-- No client role receives privileges or policies on these tables.
create policy social_oauth_states_service_role_only
  on public.social_oauth_states for all to service_role
  using (true) with check (true);
create policy social_provider_token_refs_service_role_only
  on public.social_provider_token_refs for all to service_role
  using (true) with check (true);