-- The client edit form supports address changes, but authenticated users
-- currently lack the column-level UPDATE grant required for that field.
-- RLS continues to scope which client rows each user may update.
-- Assignment ownership remains RPC-only and is intentionally not granted.

BEGIN;

GRANT UPDATE (address) ON TABLE public.clients TO authenticated;

DO $verification$
BEGIN
  IF NOT has_column_privilege(
    'authenticated',
    'public.clients',
    'address',
    'UPDATE'
  ) THEN
    RAISE EXCEPTION 'Authenticated client address updates are not enabled';
  END IF;

  IF has_column_privilege(
    'authenticated',
    'public.clients',
    'assigned_to_user_id',
    'UPDATE'
  ) THEN
    RAISE EXCEPTION 'Direct client assignment updates must remain disabled';
  END IF;
END;
$verification$;

COMMIT;
