-- Static permission regression for quotation-to-invoice conversion.
-- Run only in a disposable Supabase project after
-- 20261221230000_require_finance_read_for_quote_invoices.sql.
BEGIN;

DO $test$
DECLARE
  function_source text;
BEGIN
  SELECT pg_catalog.pg_get_functiondef(
    'public.create_codex_invoice_from_quotation(uuid,jsonb)'::regprocedure
  ) INTO function_source;

  IF position('finance.view' IN function_source) = 0 THEN
    RAISE EXCEPTION 'Quote invoicing RPC does not require finance.view';
  END IF;

  IF position('finance.manage' IN function_source) = 0 THEN
    RAISE EXCEPTION 'Quote invoicing RPC does not require finance.manage';
  END IF;
END;
$test$;

ROLLBACK;
