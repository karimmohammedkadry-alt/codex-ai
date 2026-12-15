-- Run only in a disposable Supabase project after
-- 20261214203912_restrict_finance_mutation_surfaces.sql and
-- 20261215130000_fix_invoice_payment_integrity.sql.
-- The transaction rolls back all fixture rows.
BEGIN;

INSERT INTO public.app_users(firebase_uid, full_name, role, is_active)
VALUES ('15130000-0000-4000-8000-000000000001', 'Finance Regression Owner', 'owner', true)
ON CONFLICT (firebase_uid) DO UPDATE
SET full_name = EXCLUDED.full_name, role = 'owner', is_active = true;

INSERT INTO public.clients(id, full_name, created_by_user_id)
VALUES (
  '15130000-0000-4000-8000-000000000002',
  'Finance Regression Client',
  '15130000-0000-4000-8000-000000000001'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.client_invoices(
  id, client_id, invoice_number, status, currency,
  subtotal, total_amount, paid_amount, created_by_uid
)
VALUES
(
  '15130000-0000-4000-8000-000000000003',
  '15130000-0000-4000-8000-000000000002',
  'FIN-REGRESSION-15130000-1',
  'sent', 'EGP', 1000, 1000, 0,
  '15130000-0000-4000-8000-000000000001'
),
(
  '15130000-0000-4000-8000-000000000004',
  '15130000-0000-4000-8000-000000000002',
  'FIN-REGRESSION-15130000-2',
  'draft', 'EGP', 100, 100, 0,
  '15130000-0000-4000-8000-000000000001'
),
(
  '15130000-0000-4000-8000-000000000005',
  '15130000-0000-4000-8000-000000000002',
  'FIN-REGRESSION-15130000-3',
  'draft', 'EGP', 100, 100, 0,
  '15130000-0000-4000-8000-000000000001'
);

-- A pre-existing/legacy linked payment must protect even a draft invoice.
INSERT INTO public.client_payments(
  client_id, invoice_id, amount, currency, payment_type,
  status, paid_at, payment_method, created_by_uid
)
VALUES (
  '15130000-0000-4000-8000-000000000002',
  '15130000-0000-4000-8000-000000000005',
  10, 'EGP', 'milestone', 'paid', pg_catalog.now(), 'cash',
  '15130000-0000-4000-8000-000000000001'
);

SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"15130000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);

DO $test$
DECLARE
  first_payment uuid;
  second_payment uuid;
  paid_value numeric;
  invoice_status text;
  row_count integer;
BEGIN
  IF NOT private.has_codex_permission('finance.manage') THEN
    RAISE EXCEPTION 'Fixture owner must have finance.manage';
  END IF;

  -- The RPC is available to authenticated callers only; direct balance edits
  -- must remain unavailable even to finance managers.
  IF NOT pg_catalog.has_function_privilege(
    'authenticated',
    'public.record_client_invoice_payment(uuid,numeric,text,text,text)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'Authenticated role cannot execute the payment RPC';
  END IF;

  IF pg_catalog.has_function_privilege(
    'anon',
    'public.record_client_invoice_payment(uuid,numeric,text,text,text)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'Anonymous role must not execute the payment RPC';
  END IF;

  IF pg_catalog.has_column_privilege(
    'authenticated',
    'public.client_invoices',
    'paid_amount',
    'UPDATE'
  ) THEN
    RAISE EXCEPTION 'Authenticated role must not directly update invoice paid_amount';
  END IF;

  -- A partial payment must atomically create a payment and update the invoice.
  first_payment := public.record_client_invoice_payment(
    '15130000-0000-4000-8000-000000000003',
    200,
    'cash',
    'REGRESSION-PARTIAL',
    'Partial payment regression test'
  );

  SELECT paid_amount, status
    INTO paid_value, invoice_status
    FROM public.client_invoices
   WHERE id = '15130000-0000-4000-8000-000000000003';

  IF paid_value <> 200 OR invoice_status <> 'partially_paid' THEN
    RAISE EXCEPTION 'Partial payment did not reconcile invoice: paid %, status %',
      paid_value, invoice_status;
  END IF;

  -- Invalid precision and payment methods must be rejected.
  BEGIN
    PERFORM public.record_client_invoice_payment(
      '15130000-0000-4000-8000-000000000003',
      1.001,
      'cash',
      'REGRESSION-PRECISION',
      'Fractional minor unit must be rejected'
    );
    RAISE EXCEPTION 'Fractional payment unexpectedly succeeded';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;

  BEGIN
    PERFORM public.record_client_invoice_payment(
      '15130000-0000-4000-8000-000000000003',
      1,
      'crypto',
      'REGRESSION-METHOD',
      'Unsupported method must be rejected'
    );
    RAISE EXCEPTION 'Unsupported payment method unexpectedly succeeded';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;

  -- A partially paid invoice cannot be cancelled without an audited reversal.
  BEGIN
    UPDATE public.client_invoices
       SET status = 'cancelled'
     WHERE id = '15130000-0000-4000-8000-000000000003';
    RAISE EXCEPTION 'Partially paid invoice was unexpectedly cancelled';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  SELECT status, paid_amount
    INTO invoice_status, paid_value
    FROM public.client_invoices
   WHERE id = '15130000-0000-4000-8000-000000000003';

  IF invoice_status <> 'partially_paid' OR paid_value <> 200 THEN
    RAISE EXCEPTION 'Rejected cancellation changed invoice state: status %, paid %',
      invoice_status, paid_value;
  END IF;

  -- An overpayment must be rejected without creating another payment.
  BEGIN
    PERFORM public.record_client_invoice_payment(
      '15130000-0000-4000-8000-000000000003',
      801,
      'cash',
      'REGRESSION-OVERPAY',
      'This payment must be rejected'
    );
    RAISE EXCEPTION 'Overpayment unexpectedly succeeded';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;

  -- A direct invoice-linked payment insert must be rejected by RLS.
  BEGIN
    INSERT INTO public.client_payments(
      client_id, invoice_id, amount, currency, payment_type,
      status, paid_at, created_by_uid
    )
    VALUES (
      '15130000-0000-4000-8000-000000000002',
      '15130000-0000-4000-8000-000000000003',
      1, 'EGP', 'milestone', 'paid', pg_catalog.now(),
      '15130000-0000-4000-8000-000000000001'
    );
    RAISE EXCEPTION 'Direct invoice-linked payment insert unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  -- A direct update of an invoice-linked payment must affect no rows.
  UPDATE public.client_payments
     SET status = 'pending'
   WHERE id = first_payment;
  GET DIAGNOSTICS row_count = ROW_COUNT;
  IF row_count <> 0 THEN
    RAISE EXCEPTION 'Direct invoice-linked payment update unexpectedly affected % rows', row_count;
  END IF;

  -- A direct delete of an invoice-linked payment must affect no rows.
  DELETE FROM public.client_payments WHERE id = first_payment;
  GET DIAGNOSTICS row_count = ROW_COUNT;
  IF row_count <> 0 THEN
    RAISE EXCEPTION 'Direct invoice-linked payment delete unexpectedly affected % rows', row_count;
  END IF;

  -- The remaining balance can be paid, transitioning the invoice to paid.
  second_payment := public.record_client_invoice_payment(
    '15130000-0000-4000-8000-000000000003',
    800,
    'bank_transfer',
    'REGRESSION-FINAL',
    'Final payment regression test'
  );

  SELECT paid_amount, status
    INTO paid_value, invoice_status
    FROM public.client_invoices
   WHERE id = '15130000-0000-4000-8000-000000000003';

  IF paid_value <> 1000 OR invoice_status <> 'paid' THEN
    RAISE EXCEPTION 'Final payment did not reconcile invoice: paid %, status %',
      paid_value, invoice_status;
  END IF;

  SELECT count(*) INTO row_count
    FROM public.client_payments
   WHERE invoice_id = '15130000-0000-4000-8000-000000000003';

  IF row_count <> 2 THEN
    RAISE EXCEPTION 'Expected two immutable invoice-linked payment rows; found %', row_count;
  END IF;

  SELECT COALESCE(sum(amount), 0) INTO paid_value
    FROM public.client_payments
   WHERE invoice_id = '15130000-0000-4000-8000-000000000003'
     AND status = 'paid';

  IF paid_value <> 1000 THEN
    RAISE EXCEPTION 'Payment ledger total does not match invoice paid_amount: %', paid_value;
  END IF;

  -- Paid invoices cannot be deleted; the draft rollback path remains available.
  DELETE FROM public.client_invoices
   WHERE id = '15130000-0000-4000-8000-000000000003';
  GET DIAGNOSTICS row_count = ROW_COUNT;
  IF row_count <> 0 THEN
    RAISE EXCEPTION 'Paid invoice was unexpectedly deleted';
  END IF;

  DELETE FROM public.client_invoices
   WHERE id = '15130000-0000-4000-8000-000000000005';
  GET DIAGNOSTICS row_count = ROW_COUNT;
  IF row_count <> 0 THEN
    RAISE EXCEPTION 'Draft invoice with a linked payment was unexpectedly deleted';
  END IF;

  DELETE FROM public.client_invoices
   WHERE id = '15130000-0000-4000-8000-000000000004';
  GET DIAGNOSTICS row_count = ROW_COUNT;
  IF row_count <> 1 THEN
    RAISE EXCEPTION 'Expected draft invoice rollback delete to affect one row; affected %', row_count;
  END IF;
END;
$test$;

ROLLBACK;
