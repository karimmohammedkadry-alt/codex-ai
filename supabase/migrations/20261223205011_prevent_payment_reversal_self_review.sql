CREATE OR REPLACE FUNCTION public.review_codex_payment_reversal(
  p_reversal_id uuid, p_decision text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_actor_uid text := private.current_firebase_uid();
  v_reversal public.client_payment_reversals%ROWTYPE;
  v_payment public.client_payments%ROWTYPE;
  v_invoice public.client_invoices%ROWTYPE;
  v_new_paid numeric(14,2);
  v_new_status text;
BEGIN
  IF v_actor_uid IS NULL
     OR NOT private.is_active_codex_account()
     OR NOT private.has_codex_permission('finance.manage') THEN
    RAISE EXCEPTION 'Insufficient permissions to review payment reversals'
      USING ERRCODE = '42501';
  END IF;

  IF p_decision IS NULL OR p_decision NOT IN ('approved','rejected') THEN
    RAISE EXCEPTION 'Invalid reversal decision'
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_reversal
    FROM public.client_payment_reversals
   WHERE id = p_reversal_id
   FOR UPDATE;

  IF NOT FOUND OR v_reversal.status <> 'pending' THEN
    RAISE EXCEPTION 'Pending payment reversal not found'
      USING ERRCODE = 'P0002';
  END IF;

  -- Enforce separation of duties at the database boundary.
  IF v_reversal.requested_by_uid IS NOT DISTINCT FROM v_actor_uid THEN
    RAISE EXCEPTION 'The requester cannot review their own payment reversal'
      USING ERRCODE = '42501';
  END IF;

  IF p_decision = 'rejected' THEN
    UPDATE public.client_payment_reversals
       SET status = 'rejected',
           reviewed_by_uid = v_actor_uid,
           reviewed_at = pg_catalog.now()
     WHERE id = p_reversal_id;
    RETURN;
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(v_reversal.payment_id::text));

  SELECT * INTO v_payment
    FROM public.client_payments
   WHERE id = v_reversal.payment_id
   FOR UPDATE;

  SELECT * INTO v_invoice
    FROM public.client_invoices
   WHERE id = v_reversal.invoice_id
   FOR UPDATE;

  IF NOT FOUND OR v_invoice.status = 'cancelled' THEN
    RAISE EXCEPTION 'Invoice is unavailable for reversal'
      USING ERRCODE = '23514';
  END IF;

  IF v_invoice.paid_amount < v_reversal.amount THEN
    RAISE EXCEPTION 'Invoice paid balance is smaller than the requested reversal'
      USING ERRCODE = '23514';
  END IF;

  v_new_paid := v_invoice.paid_amount - v_reversal.amount;
  IF v_new_paid <= 0 THEN
    v_new_paid := 0;
    v_new_status := CASE
      WHEN v_invoice.due_date IS NOT NULL AND v_invoice.due_date < current_date THEN 'overdue'
      ELSE 'sent'
    END;
  ELSE
    v_new_status := 'partially_paid';
  END IF;

  PERFORM pg_catalog.set_config('codex.payment_reversal_rpc','on',true);

  UPDATE public.client_invoices
     SET paid_amount = v_new_paid,
         status = v_new_status,
         updated_at = pg_catalog.now()
   WHERE id = v_invoice.id;

  UPDATE public.client_payment_reversals
     SET status = 'completed',
         reviewed_by_uid = v_actor_uid,
         reviewed_at = pg_catalog.now()
   WHERE id = p_reversal_id;

  PERFORM pg_catalog.set_config('codex.payment_reversal_rpc','off',true);
END;
$function$;

REVOKE ALL ON FUNCTION public.review_codex_payment_reversal(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.review_codex_payment_reversal(uuid, text) TO authenticated, service_role;
