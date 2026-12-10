# Phase 47 — Sales Activity Timeline

## Purpose
Add deal-specific follow-up history to the existing Sales Pipeline. The existing CRM activity timeline is client-wide; this module records actions against one specific sales opportunity so the sales owner can see the actual history of that deal.

## Delivered
- New `public.sales_activities` table with opportunity/client links, activity type, title, details, outcome, occurrence time, and optional follow-up date/status.
- Opportunity-specific activity timeline screen.
- Record call, WhatsApp, email, meeting, note, and follow-up activities.
- Record outcomes and schedule a follow-up date.
- Mark pending follow-ups completed.
- Entry point from each opportunity card in Sales Pipeline.
- Audit trigger coverage for sales activity changes.

## Access control
- RLS enabled; anonymous access revoked.
- Owner/Admin with sales management access can view and manage deal activities.
- Members with sales.view can only read activities for opportunities they own or created.
- Members can record their own activity only for opportunities they own or created.
- Updates are limited to the activity author or users with sales.manage.
- Activity client_id must match the opportunity client_id on insert/update.
- No delete policy is provided to prevent loss of sales history.

## Verification
- Migration applied to the CODEX Supabase project.
- Verified table exists, RLS is enabled, and three policies are present.
- Automated Flutter analyze/tests are pending CI for this branch.
- Full authenticated end-to-end verification requires real Member and Admin sessions; no user accounts or sample business data were created.
