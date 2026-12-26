# CODEX Backup & Recovery Audit

**Date:** 2026-12-15  
**Supabase project:** `CODEX SYSTEM` (`oogqvkespiaevnmuvozb`)  
**Organization:** `CODEX` (`osomtjndvaymrlrruxrc`)  
**Review branch:** `audit/migration-reconciliation-2026-12-15`

## Scope and safety

Read-only technical audit. No backup, restore, billing, Storage, Auth, Edge Function, database, or Production settings were changed. No backup was triggered and no restore was attempted.

## Executive result

**Status: HIGH RISK — no verified automated database backup or tested restore path is available on the current plan.**

- Supabase organization plan returned by the connected project API: **Free**.
- Project is active and healthy, running PostgreSQL 17.12.
- Supabase documentation says automatic daily database backups are included on Pro, Team, and Enterprise plans; Free projects should regularly export data with `supabase db dump` and keep off-site backups.
- Supabase documentation says PITR is an add-on for Pro, Team, and Enterprise plans and requires at least Small compute.
- The available Supabase connector does not expose the current backup inventory, backup timestamps, retention, or PITR recovery-point status. Therefore, no actual backup snapshot or restore point was verified.

References:
- https://supabase.com/docs/guides/platform/backups
- https://supabase.com/docs/guides/platform/manage-your-usage/point-in-time-recovery

## Storage inventory (read-only live query)

Four private buckets exist:

| Bucket | Public | Objects | Stored bytes |
|---|---:|---:|---:|
| `codex-chat-files` | No | 0 | 0 |
| `codex-private` | No | 0 | 0 |
| `codex-task-files` | No | 0 | 0 |
| `owner-weekly-reports` | No | 5 | 10,994 |

All four buckets are private. Five objects currently exist in `owner-weekly-reports`; the other three buckets currently contain no objects.

Storage RLS policies are present for chat attachments, private client files, task attachments, and owner weekly reports.

**Critical distinction:** Supabase database backups do not include the actual Storage object files. The database backup only captures metadata. A deleted Storage object is not recovered by restoring an older database backup. Supabase S3 compatibility also does not support S3 object versioning. See:
- https://supabase.com/docs/guides/platform/backups
- https://supabase.com/docs/guides/storage/s3/compatibility

## Repository and deployment inventory

- No repository script, GitHub Actions workflow, or scheduled pipeline dedicated to database or Storage backup was found in the current `main` tree.
- The three existing GitHub Actions workflows are Flutter verification/build workflows, not backup jobs.
- Their uploaded build artifacts have short retention windows (7 or 14 days) and are not database backups.
- The repository contains source directories for all **11** Edge Functions returned by the Supabase deployed-function inventory. This is a useful source-code recovery path, but it does not back up Edge Function secrets or dashboard-level configuration.
- `supabase/config.toml` records selected function JWT settings. The repository's `.env.example` contains only public client configuration placeholders and warns against putting the service-role key in the client.
- No Supabase development database branch exists in the current branch inventory; only the default `main` branch was returned. The GitHub review branch is source control only and is not a database backup.

## Recovery coverage matrix

| Asset | Current evidence | Assessment |
|---|---|---|
| PostgreSQL schema and data | Free plan; no backup inventory available via connector | No verified scheduled backup |
| Point-in-Time Recovery | Not included on Free plan | Not available on current plan |
| Storage objects | 5 private PDF report objects; Storage excluded from DB backups | No verified external object backup |
| Storage metadata | In Postgres backup scope, but no backup verified | Depends on DB export |
| Edge Function source | 11 deployed functions have matching source directories in GitHub | Source recoverable from Git |
| Edge Function secrets | Not stored in repo; secret inventory/values not exposed by connector | Separate secure escrow needed |
| Auth configuration/providers | No complete export verified | Document and escrow configuration |
| Migration history | Reconciliation review branch exists | Keep source-controlled; do not push until separately validated |
| Cron jobs / Vault secrets | Live scheduled jobs exist; no full config export verified | Document schedule, RPCs, Vault secret names and recovery steps |
| Restore test | No isolated restore drill performed | Not proven recoverable |

## Recommended recovery design (proposal only; not implemented)

### Tier 1 — minimum protection on the current Free plan

1. Schedule a regular encrypted logical database export using the Supabase CLI `supabase db dump` or supported `pg_dump` workflow.
2. Store exports outside Supabase in a private, access-controlled location with encryption and retention. Do not commit database dumps, credentials, or customer data to Git.
3. Back up Storage objects separately using Supabase Storage CLI or S3-compatible export tooling. Store a manifest of bucket, object path, size, checksum, and export timestamp.
4. Keep the migration directory and all 11 Edge Function source directories in GitHub.
5. Maintain a secure configuration escrow for Auth providers, Edge Function secret names/values, Vault secrets, cron schedules, SMTP/OAuth configuration, and relevant dashboard settings. Never place secret values in source control.
6. Run a restore drill into an isolated disposable project and verify schema, key records, Auth access, Storage files, RLS, functions, scheduled jobs, and app connectivity.

### Tier 2 — stronger recovery objectives

Evaluate moving to Pro for daily database backups and, if the business recovery-point objective requires it, price PITR separately. PITR is billed separately and is not covered by the spend cap according to Supabase documentation. Do not enable it without explicit cost approval.

Even with Pro/PITR, continue external Storage object backups and configuration escrow; database backups alone are not complete disaster recovery.

## Proposed recovery objectives for CODEX (to approve)

These are suggested targets, not current capabilities:
- Database RPO: 24 hours maximum with daily exports; tighter only after approved PITR or more frequent exports.
- Storage RPO: 24 hours maximum, with independent object replication.
- RTO: restore core application and database within 4 hours, subject to measured restore time.
- Retention: 7 daily, 4 weekly, and 3 monthly encrypted copies, subject to storage cost and privacy review.
- Restore test: at least monthly, plus after major schema or infrastructure changes.

## Required decisions before implementation

1. Confirm whether the company will stay on Free and accept scheduled external exports, or budget for Pro and optionally PITR.
2. Choose the approved external backup destination and who can access it.
3. Approve retention and recovery targets (RPO/RTO).
4. Approve the backup automation implementation.
5. Only then create automation, configure credentials, and perform the first isolated restore test.

## Explicit exclusions

- No plan upgrade, add-on purchase, or billing change.
- No S3 protocol enablement, credentials, bucket changes, or object movement.
- No database export or data copy was created.
- No Edge Function redeployment or secret changes.
- No Production restore, migration, or deployment.
- Leave Management remains excluded from CODEX scope.
