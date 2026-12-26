-- Keep quotation-to-invoice conversion aligned with direct invoice creation.
-- A caller must be authorized both to view finance records and to manage them;
-- SECURITY DEFINER does not inherit the caller's table RLS checks.

CREATE OR REPLACE FUNCTION public.create_codex_invoice_from_quotation(
  p_quotation_id uuid,
  p_invoice jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_actor_uid text := private.current_firebase_uid();
  v_quote public.sales_quotations%ROWTYPE;
  v_invoice_id uuid;
BEGIN
  IF v_actor_uid IS NULL
     OR NOT private.is_active_codex_account()
     OR NOT private.has_codex_permission('finance.view')
     OR NOT private.has_codex_permission('finance.manage') THEN
    RAISE EXCEPTION 'Insufficient permissions to create invoices'
      USING ERRCODE = '42501';
  END IF;

  IF p_quotation_id IS NULL
     OR p_invoice IS NULL
     OR pg_catalog.jsonb_typeof(p_invoice) <> 'object'
     OR NULLIF(pg_catalog.btrim(p_invoice->>'invoice_number'), '') IS NULL THEN
    RAISE EXCEPTION 'A quotation and invoice number are required'
      USING ERRCODE = '22023';
  END IF;

  SELECT *
    INTO v_quote
    FROM public.sales_quotations q
   WHERE q.id = p_quotation_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Quotation not found'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_quote.status <> 'accepted' THEN
    RAISE EXCEPTION 'Only an accepted quotation can be invoiced'
      USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.client_invoices i
     WHERE i.quotation_id = p_quotation_id
       AND i.status <> 'cancelled'
  ) THEN
    RAISE EXCEPTION 'An active invoice already exists for this quotation'
      USING ERRCODE = '23505';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.sales_quotation_items qi
     WHERE qi.quotation_id = p_quotation_id
  ) THEN
    RAISE EXCEPTION 'Quotation has no line items'
      USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.client_invoices (
    client_id, quotation_id, invoice_number, status, currency,
    issue_date, due_date, subtotal, discount_amount, tax_amount,
    total_amount, paid_amount, notes, created_by_uid
  ) VALUES (
    v_quote.client_id,
    v_quote.id,
    pg_catalog.btrim(p_invoice->>'invoice_number'),
    'draft',
    v_quote.currency,
    COALESCE(NULLIF(p_invoice->>'issue_date', '')::date, current_date),
    NULLIF(p_invoice->>'due_date', '')::date,
    v_quote.subtotal,
    v_quote.discount_amount,
    v_quote.tax_amount,
    v_quote.total_amount,
    0,
    NULLIF(p_invoice->>'notes', ''),
    v_actor_uid
  )
  RETURNING id INTO v_invoice_id;

  INSERT INTO public.client_invoice_items (
    invoice_id, description, quantity, unit_price, line_total
  )
  SELECT
    v_invoice_id, qi.description, qi.quantity, qi.unit_price,
    COALESCE(qi.line_total, pg_catalog.round(qi.quantity * qi.unit_price, 2))
  FROM public.sales_quotation_items qi
  WHERE qi.quotation_id = p_quotation_id;

  RETURN v_invoice_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_codex_invoice_from_quotation(uuid, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_codex_invoice_from_quotation(uuid, jsonb)
  TO authenticated;

DO $verification$
DECLARE
  function_source text;
BEGIN
  SELECT pg_catalog.pg_get_functiondef(
    'public.create_codex_invoice_from_quotation(uuid,jsonb)'::regprocedure
  ) INTO function_source;

  IF position('finance.view' IN function_source) = 0
     OR position('finance.manage' IN function_source) = 0 THEN
    RAISE EXCEPTION 'Quotation invoice conversion must require finance.view and finance.manage';
  END IF;
END;
$verification$;
