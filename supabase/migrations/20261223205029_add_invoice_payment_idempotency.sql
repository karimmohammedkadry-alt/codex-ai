-- Make invoice payment retries safe when the server commits but the
-- client loses the response. The request key is unique and immutable per
-- payment attempt; old historical rows remain valid with a NULL key.

BEGIN;

ALTER TABLE public.client_payments
  ADD COLUMN IF NOT EXISTS idempotency_key text;

CREATE UNIQUE INDEX IF NOT EXISTS client_payments_idempotency_key_uidx
  ON public.client_payments (idempotency_key)
  WHERE idempotency_key IS NOT NULL;

DROP FUNCTION IF EXISTS public.record_client_invoice_payment(
  uuid, numeric, text, text, text
);

CREATE FUNCTION public.record_client_invoice_payment(
  p_invoice_id uuid,
  p_amount numeric,
  p_payment_method text,
  p_reference text,
  p_notes text,
  p_idempotency_key text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  invoice_row public.client_invoices%ROWTYPE;
  existing_payment public.client_payments%ROWTYPE;
  actor_uid text;
  payment_id uuid;
  new_paid_amount numeric(14,2);
  normalized_key text;
  normalized_reference text;
  normalized_notes text;
BEGIN
  actor_uid := private.current_firebase_uid();

  IF actor_uid IS NULL
     OR NOT private.is_active_codex_account()
     OR NOT private.has_codex_permission('finance.manage')
     OR NOT private.has_codex_permission('finance.view') THEN
    RAISE EXCEPTION 'Insufficient permissions to record invoice payments'
      USING ERRCODE = '42501';
  END IF;

  normalized_key := pg_catalog.btrim(p_idempotency_key);
  normalized_reference := NULLIF(pg_catalog.btrim(p_reference), '');
  normalized_notes := NULLIF(pg_catalog.btrim(p_notes), '');

  IF normalized_key IS NULL
     OR pg_catalog.length(normalized_key) < 8
     OR pg_catalog.length(normalized_key) > 128 THEN
    RAISE EXCEPTION 'A valid payment request key is required'
      USING ERRCODE = '22023';
  END IF;

  IF p_invoice_id IS NULL
     OR p_amount IS NULL
     OR p_amount <= 0
     OR p_amount <> pg_catalog.round(p_amount, 2) THEN
    RAISE EXCEPTION 'Invalid invoice payment amount or invoice ID'
      USING ERRCODE = '22023';
  END IF;

  IF p_payment_method IS NULL
     OR p_payment_method NOT IN ('cash', 'bank_transfer', 'instapay', 'card', 'other') THEN
    RAISE EXCEPTION 'Invalid payment method'
      USING ERRCODE = '22023';
  END IF;

  -- Serialize duplicate requests even when they target different invoices.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(normalized_key, 0)
  );

  SELECT *
    INTO existing_payment
    FROM public.client_payments
   WHERE idempotency_key = normalized_key;

  IF FOUND THEN
    IF existing_payment.invoice_id IS DISTINCT FROM p_invoice_id
       OR existing_payment.amount IS DISTINCT FROM p_amount
       OR existing_payment.payment_method IS DISTINCT FROM p_payment_method
       OR existing_payment.reference IS DISTINCT FROM normalized_reference
       OR existing_payment.notes IS DISTINCT FROM normalized_notes
       OR existing_payment.created_by_uid IS DISTINCT FROM actor_uid THEN
      RAISE EXCEPTION 'Payment request key was already used with different details'
        USING ERRCODE = '22023';
    END IF;

    RETURN existing_payment.id;
  END IF;

  SELECT *
    INTO invoice_row
    FROM public.client_invoices
   WHERE id = p_invoice_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invoice not found'
      USING ERRCODE = 'P0002';
  END IF;

  IF invoice_row.status NOT IN ('sent', 'partially_paid', 'overdue') THEN
    RAISE EXCEPTION 'Only sent, partially paid, or overdue invoices can receive payments'
      USING ERRCODE = '22023';
  END IF;

  IF invoice_row.total_amount - invoice_row.paid_amount < p_amount THEN
    RAISE EXCEPTION 'Payment exceeds remaining invoice balance'
      USING ERRCODE = '22023';
  END IF;

  new_paid_amount := invoice_row.paid_amount + p_amount;

  INSERT INTO public.client_payments (
    client_id,
    project_id,
    invoice_id,
    amount,
    currency,
    payment_type,
    status,
    paid_at,
    payment_method,
    reference,
    notes,
    created_by_uid,
    idempotency_key
  )
  VALUES (
    invoice_row.client_id,
    invoice_row.project_id,
    invoice_row.id,
    p_amount,
    invoice_row.currency,
    CASE WHEN new_paid_amount >= invoice_row.total_amount THEN 'final' ELSE 'milestone' END,
    'paid',
    pg_catalog.now(),
    p_payment_method,
    normalized_reference,
    normalized_notes,
    actor_uid,
    normalized_key
  )
  RETURNING id INTO payment_id;

  PERFORM pg_catalog.set_config('codex.payment_rpc', 'on', true);

  UPDATE public.client_invoices
     SET paid_amount = new_paid_amount,
         status = CASE
           WHEN new_paid_amount >= total_amount THEN 'paid'
           ELSE 'partially_paid'
         END,
         updated_at = pg_catalog.now()
   WHERE id = invoice_row.id;

  PERFORM pg_catalog.set_config('codex.payment_rpc', 'off', true);

  RETURN payment_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.record_client_invoice_payment(
  uuid, numeric, text, text, text, text
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.record_client_invoice_payment(
  uuid, numeric, text, text, text, text
) TO authenticated;

COMMIT;
