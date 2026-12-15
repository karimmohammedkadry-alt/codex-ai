-- Repair invoice payment permissions after finance mutation hardening.
-- Invoice-linked payments must be created through the atomic payment RPC only.
-- Direct insert/update/delete of invoice-linked payment rows can desynchronize
-- the parent invoice paid_amount/status and is therefore blocked.
--
-- The RPC is SECURITY DEFINER with an empty search_path and explicit permission
-- checks. All referenced application objects are schema-qualified.

CREATE OR REPLACE FUNCTION public.record_client_invoice_payment(
  p_invoice_id uuid,
  p_amount numeric,
  p_payment_method text,
  p_reference text DEFAULT NULL,
  p_notes text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  invoice_row public.client_invoices%ROWTYPE;
  actor_uid text;
  payment_id uuid;
  new_paid_amount numeric(14,2);
BEGIN
  actor_uid := private.current_firebase_uid();

  IF actor_uid IS NULL
     OR NOT private.is_active_codex_account()
     OR NOT private.has_codex_permission('finance.manage') THEN
    RAISE EXCEPTION 'Insufficient permissions to record invoice payments'
      USING ERRCODE = '42501';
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
    created_by_uid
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
    NULLIF(p_reference, ''),
    NULLIF(p_notes, ''),
    actor_uid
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

REVOKE ALL ON FUNCTION public.record_client_invoice_payment(uuid, numeric, text, text, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_client_invoice_payment(uuid, numeric, text, text, text)
  TO authenticated;

-- Ordinary authenticated inserts are only for payments not attached to invoices.
-- Invoice-linked rows are created by the guarded SECURITY DEFINER RPC above.
DROP POLICY IF EXISTS client_payments_insert ON public.client_payments;
CREATE POLICY client_payments_insert
ON public.client_payments
FOR INSERT TO authenticated
WITH CHECK (
  private.is_active_codex_account()
  AND private.has_codex_permission('finance.manage')
  AND created_by_uid = private.current_firebase_uid()
  AND invoice_id IS NULL
);

-- Never delete invoice-linked payment history through the generic table API.
-- A future refund/reversal workflow must use a dedicated audited RPC.
DROP POLICY IF EXISTS client_payments_delete ON public.client_payments;
CREATE POLICY client_payments_delete
ON public.client_payments
FOR DELETE TO authenticated
USING (
  private.is_active_codex_account()
  AND private.has_codex_permission('finance.manage')
  AND invoice_id IS NULL
);

-- Keep the UI's draft-invoice rollback path working. A trigger checks linked
-- payments with definer privileges so the check cannot be bypassed by an RLS
-- SELECT policy that hides payment rows from a finance manager.
CREATE OR REPLACE FUNCTION private.prevent_invoice_delete_with_payments()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF EXISTS (
    SELECT 1
      FROM public.client_payments AS payment
     WHERE payment.invoice_id = OLD.id
  ) THEN
    RAISE EXCEPTION 'An invoice with recorded payments cannot be deleted; use an audited reversal flow'
      USING ERRCODE = '23503';
  END IF;

  RETURN OLD;
END;
$function$;

REVOKE ALL ON FUNCTION private.prevent_invoice_delete_with_payments()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS prevent_invoice_delete_with_payments
  ON public.client_invoices;
CREATE TRIGGER prevent_invoice_delete_with_payments
BEFORE DELETE ON public.client_invoices
FOR EACH ROW
EXECUTE FUNCTION private.prevent_invoice_delete_with_payments();

DROP POLICY IF EXISTS client_invoices_delete ON public.client_invoices;
CREATE POLICY client_invoices_delete
ON public.client_invoices
FOR DELETE TO authenticated
USING (
  private.is_active_codex_account()
  AND private.has_codex_permission('finance.manage')
  AND status = 'draft'
);


-- A partially paid invoice cannot be cancelled until its received funds are
-- reversed through an audited refund/reversal flow. This prevents the UI from
-- hiding a collected balance behind a cancelled invoice status.
CREATE OR REPLACE FUNCTION public.guard_client_invoice_status_transition()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'public'
AS $function$
BEGIN
  IF NEW.paid_amount IS DISTINCT FROM OLD.paid_amount
     AND COALESCE(pg_catalog.current_setting('codex.payment_rpc', true), 'off') <> 'on' THEN
    RAISE EXCEPTION 'Invoice paid_amount can only be changed through the payment recording function'
      USING ERRCODE = '42501';
  END IF;

  IF NEW.status IS DISTINCT FROM OLD.status THEN
    IF OLD.status IN ('paid', 'cancelled') THEN
      RAISE EXCEPTION 'Paid or cancelled invoices are final and cannot change status';
    END IF;

    IF NEW.status = 'sent' THEN
      IF OLD.status <> 'draft' THEN
        RAISE EXCEPTION 'Only draft invoices can be marked as sent';
      END IF;
    ELSIF NEW.status = 'cancelled' THEN
      IF OLD.paid_amount > 0 THEN
        RAISE EXCEPTION 'An invoice with received payments cannot be cancelled before an audited reversal'
          USING ERRCODE = '23514';
      END IF;
    ELSIF NEW.status = 'partially_paid' THEN
      IF OLD.status NOT IN ('sent', 'partially_paid', 'overdue') THEN
        RAISE EXCEPTION 'A draft invoice cannot receive payments';
      END IF;
      IF NEW.paid_amount <= 0 OR NEW.paid_amount >= NEW.total_amount THEN
        RAISE EXCEPTION 'Partially paid status requires a positive remaining balance';
      END IF;
    ELSIF NEW.status = 'paid' THEN
      IF OLD.status NOT IN ('sent', 'partially_paid', 'overdue') THEN
        RAISE EXCEPTION 'A draft invoice cannot be marked as paid';
      END IF;
      IF NEW.paid_amount < NEW.total_amount THEN
        RAISE EXCEPTION 'Invoice cannot be marked as paid before the full balance is received';
      END IF;
    ELSIF NEW.status = 'overdue' THEN
      IF OLD.status NOT IN ('sent', 'partially_paid') THEN
        RAISE EXCEPTION 'Only sent or partially paid invoices can become overdue';
      END IF;
      IF NEW.due_date IS NULL OR NEW.due_date >= CURRENT_DATE OR NEW.paid_amount >= NEW.total_amount THEN
        RAISE EXCEPTION 'Invoice is not eligible for overdue status';
      END IF;
    ELSE
      RAISE EXCEPTION 'Unsupported invoice status transition';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;
