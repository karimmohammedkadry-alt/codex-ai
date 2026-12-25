-- CODEX workweek is Saturday through Thursday, with Friday off.
-- Run the weekly snapshot on Friday morning (06:00 UTC / 08:00 Cairo in winter)
-- so the full Thursday workday and attendance are included in the previous
-- Friday-to-Thursday reporting window.
select cron.schedule(
  'codex-weekly-owner-report',
  '0 6 * * 5',
  'select codex_private.run_weekly_owner_report();'
);
