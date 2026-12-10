# Phase 52 — API Integrations

## Existing foundation
The `api_integrations` registry and its Owner/Admin permissions already existed. This phase adds secure credential storage and real connection checks instead of treating a manually selected status as proof of connectivity.

## Implemented
- API integration records include a public HTTPS health URL and a selected auth mode.
- Supported authentication modes: none, Bearer token, API-key header, and Basic Auth.
- Credentials are sent over HTTPS to a JWT-protected Edge Function and stored encrypted using Supabase Vault.
- The API integrations table stores only a Vault reference, never the credential value.
- Credentials can be rotated without exposing the previously stored value.
- Connection checks run with a service-side function after verifying the caller's `integrations.manage` permission.
- Public-host validation blocks private/reserved IPs, IP literals, non-HTTPS URLs, URL credentials, query tokens, and cross-origin redirects.
- Health checks use HEAD with a small ranged GET fallback for endpoints that reject HEAD.
- Webhook Test mode sends a fixed, non-sensitive `codex.integration.test` POST payload. This is a manual verification only, not automatic event delivery.
- Test results store status, HTTP code, latency, error message, and safe metadata in `api_integration_checks`.
- Integration page shows current connection state, Vault presence, response details, test history, and secret rotation.

## Security
- Vault storage/retrieval SQL functions are executable only by `service_role`, not anon or authenticated users.
- The Edge Function verifies the user's JWT and `integrations.manage` permission before storing or testing.
- Secret values are never returned to the client or included in test logs/results.
- Redirects to a different origin are blocked to prevent credential forwarding.
- Public configuration contains only endpoint and auth metadata, not secret material.

## Limitations
- The feature is a generic HTTPS health-check/webhook-test framework; provider-specific OAuth flows and business API actions are not yet implemented.
- Webhook tests are manual. Automatic outbound webhook delivery from CODEX business events remains future work.
- No provider credentials, demo integrations, or sample records were added.
