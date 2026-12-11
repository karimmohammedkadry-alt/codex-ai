# Supabase Migration Reconciliation

Last checked: 2026-12-12
Owner decision: no separate Supabase staging project
Project: `oogqvkespiaevnmuvozb`
Branch: `feat/full-audit-remediation-dec-2026`

## Verified state

- Remote migration history: **76** versions.
- Local migration files on the working branch: **88**.
- The remote history contains 76 versions. One local filename had the wrong timestamp for an already-applied migration: the remote version is `20261210215621_add_unindexed_fk_indexes`, while the local file was named `20261210215400_add_unindexed_fk_indexes.sql`. The working branch corrects this filename to match the remote version exactly; the SQL body is unchanged.
- After that filename correction, the 76 remote versions have matching local migration filenames.
- **12 newer migrations remain local-only** (6 core remediation migrations, 5 social-intelligence migrations, and 1 security search-path hardening migration dated 2026-12-11). They have not been applied to the production database.
- Current public schema check: **63 tables, all 63 with RLS enabled**.
- Supabase project status: ACTIVE_HEALTHY.

## Critical correction to the previous instructions

The previous version of this document incorrectly described ten remote versions as absent and suggested running `supabase migration repair` for them. That instruction is obsolete and must NOT be run: those versions already exist in the current remote migration history. Do not mark them applied again and do not use `--include-all`.

## Safe rollout sequence

1. Keep production untouched while reviewing the 12 pending migrations.
2. The Owner declined a separate Supabase staging project. Do not create one and do not apply these migrations to production as a substitute.
3. Complete static SQL review and application-side tests that do not require the pending schema.
4. Before any future database rollout, agree on a disposable local/non-production PostgreSQL test path and verify the complete migration chain, RLS, permissions, Storage, and RPC behavior.
5. Only after successful non-production acceptance, request explicit approval before any production migration.
6. Before any production push, run `supabase migration list --remote` and verify the local/remote diff. Do not use `db push` as a substitute for reconciliation.

## Pending branch migrations

- `20261211000000_secure_client_excel_import_permissions.sql`
- `20261211001000_secure_self_profile_name_update.sql`
- `20261211002000_secure_client_assignment_rpc.sql`
- `20261211003000_add_private_chat_attachments.sql`
- `20261211004000_reset_imported_lead_phone_verification.sql`
- `20261211005000_allow_clients_without_phone.sql`
- `20261211006000_phase59_social_intelligence_foundation.sql`
- `20261211007000_phase60_social_oauth_security.sql`
- `20261211008000_phase60_social_metric_semantics.sql`
- `20261211009000_phase60_allow_valid_engagement_rates.sql`
- `20261211010000_phase60_fix_provider_post_upsert_index.sql`
- `20261211011000_harden_security_definer_search_paths.sql`

## Production boundary

No migration from the list above has been applied to production in this work. No production data has been modified.
