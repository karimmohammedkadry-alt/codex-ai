-- Static privilege regression for sales activity identity protection.
-- Run only in a disposable Supabase project after
-- 20261221220000_protect_sales_activity_identity.sql.
BEGIN;

DO $test$
BEGIN
  IF pg_catalog.has_column_privilege(
    'authenticated', 'public.sales_activities', 'performed_by_uid', 'UPDATE'
  ) THEN
    RAISE EXCEPTION 'Authenticated role can rewrite performed_by_uid';
  END IF;

  IF pg_catalog.has_column_privilege(
    'authenticated', 'public.sales_activities', 'opportunity_id', 'UPDATE'
  ) THEN
    RAISE EXCEPTION 'Authenticated role can move an activity to another opportunity';
  END IF;

  IF pg_catalog.has_column_privilege(
    'authenticated', 'public.sales_activities', 'client_id', 'UPDATE'
  ) THEN
    RAISE EXCEPTION 'Authenticated role can rewrite client ownership';
  END IF;

  IF pg_catalog.has_column_privilege(
    'authenticated', 'public.sales_activities', 'follow_up_status', 'UPDATE'
  ) IS NOT TRUE THEN
    RAISE EXCEPTION 'Authenticated role cannot update permitted follow-up status';
  END IF;

  IF pg_catalog.has_table_privilege(
    'authenticated', 'public.sales_activities', 'UPDATE'
  ) THEN
    RAISE EXCEPTION 'Authenticated role unexpectedly retains table-wide UPDATE privilege';
  END IF;
END;
$test$;

ROLLBACK;
