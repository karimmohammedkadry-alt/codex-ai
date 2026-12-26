-- Prevent sales activity updates from rewriting audit identity and relationship keys.
-- RLS decides which activity rows may be changed; column grants decide which
-- parts of an activity may be edited. In particular, performed_by_uid,
-- opportunity_id and client_id are immutable for authenticated callers.

REVOKE UPDATE ON TABLE public.sales_activities FROM PUBLIC, anon, authenticated;

GRANT UPDATE (
  activity_type,
  title,
  description,
  outcome,
  follow_up_at,
  follow_up_status,
  occurred_at
) ON TABLE public.sales_activities TO authenticated;

DO $verification$
BEGIN
  IF pg_catalog.has_column_privilege(
    'authenticated', 'public.sales_activities', 'performed_by_uid', 'UPDATE'
  ) THEN
    RAISE EXCEPTION 'Authenticated users must not rewrite sales activity performer identity';
  END IF;

  IF pg_catalog.has_column_privilege(
    'authenticated', 'public.sales_activities', 'opportunity_id', 'UPDATE'
  ) THEN
    RAISE EXCEPTION 'Authenticated users must not move sales activities between opportunities';
  END IF;

  IF pg_catalog.has_column_privilege(
    'authenticated', 'public.sales_activities', 'client_id', 'UPDATE'
  ) THEN
    RAISE EXCEPTION 'Authenticated users must not rewrite sales activity client ownership';
  END IF;

  IF NOT pg_catalog.has_column_privilege(
    'authenticated', 'public.sales_activities', 'follow_up_status', 'UPDATE'
  ) THEN
    RAISE EXCEPTION 'Authenticated users must retain permission to complete permitted follow-ups';
  END IF;
END;
$verification$;
