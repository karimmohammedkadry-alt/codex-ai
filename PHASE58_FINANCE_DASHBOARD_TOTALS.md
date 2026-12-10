# Phase 58 — Complete Finance Dashboard Totals

## Changes
- Added `public.codex_finance_dashboard_totals()` as a stable SQL function with `SECURITY INVOKER`.
- The function aggregates all paid payments, pending payments, and operational expenses, grouped by currency.
- Because it runs as the caller, existing table RLS policies remain the authorization boundary; it does not bypass financial visibility.
- Execute is revoked from PUBLIC and anon and granted to authenticated users.
- The finance panel now uses these all-record totals for its headline metrics. The detail lists remain limited to the latest 50 records.
- No currency conversion is performed, and net cash movement is not labeled accounting profit.

## Live configuration check
- The function exists in the CODEX Supabase project.
- It is not SECURITY DEFINER.
- authenticated has EXECUTE; anon does not.
- The current production finance tables returned no summary rows, consistent with no payment/expense records currently being entered. No sample data was added.

## Not performed
- No business records, users, roles, or permissions were changed.
- No automated tests, Flutter builds, or APK builds were run.
