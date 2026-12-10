# Supabase Migration Reconciliation

## Current state
- Remote history: 62 migrations.
- Local migration files: 72.
- All 62 remote versions have exact matching filenames.
- Ten legacy migration files are present locally but absent from the remote history table. Their live effects were checked:
  - Initial schema, security hardening, RBAC, and username-auth objects are present.
  - Multi-owner compatibility metadata has now been restored by a tracked Phase 56 migration.
  - The old chat contacts RPC was superseded and dropped in Phase 53; the Chat UI now uses the RLS-protected chat_contacts table.
  - The task-notification unique index exists.
  - Employee-target insert/update/delete policies exist.
  - The attendance self-checkout guard trigger exists.
  - Project lifecycle same-project composite foreign keys exist.

## Legacy versions to mark as applied
After linking the local repository to the CODEX Supabase project, run:

    supabase link --project-ref oogqvkespiaevnmuvozb

    supabase migration repair 202611200001 202611200002 202611240001 202611240002 202611260001 202612080001 202612080002 202612080003 20261209000100 20261209000200 --status applied --remote

This command updates only the remote migration history; it does not execute the SQL again. The versions above correspond to legacy migrations whose schema effects are already present or have since been superseded by later tracked migrations.

Then verify:

    supabase migration list --remote

Only after local and remote migration versions align should anyone consider:

    supabase db push --remote

## Important
Do not use --include-all or run db push before the repair. That could replay legacy baseline migrations against an already-populated database. The migration repair step was documented but not executed here because the available Supabase connector does not provide the CLI migration-repair action.
