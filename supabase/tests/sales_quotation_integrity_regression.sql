-- Static regression for sales quotation ownership and lifecycle guards.
-- Run only in a disposable Supabase project after
-- 20261221241000_guard_sales_quotation_client_and_status_integrity.sql.
BEGIN;

DO $test$
DECLARE
  trigger_relation regclass;
  trigger_enabled text;
  function_source text;
BEGIN
  SELECT t.tgrelid::regclass, t.tgenabled::text
    INTO trigger_relation, trigger_enabled
    FROM pg_catalog.pg_trigger t
   WHERE t.tgname = 'sales_quotations_integrity_guard'
     AND NOT t.tgisinternal;

  IF trigger_relation IS DISTINCT FROM 'public.sales_quotations'::regclass
     OR trigger_enabled IS DISTINCT FROM 'O' THEN
    RAISE EXCEPTION 'Quotation integrity trigger is missing or disabled';
  END IF;

  SELECT pg_catalog.pg_get_functiondef(
    'private.guard_sales_quotation_integrity()'::regprocedure
  ) INTO function_source;

  IF position('o.id = NEW.opportunity_id' IN function_source) = 0
     OR position('o.client_id = NEW.client_id' IN function_source) = 0 THEN
    RAISE EXCEPTION 'Quotation trigger does not validate opportunity/client ownership';
  END IF;

  IF position('A sent quotation cannot return to draft' IN function_source) = 0
     OR position('A draft quotation must be sent before it can be accepted' IN function_source) = 0
     OR position('A final quotation status cannot be changed' IN function_source) = 0 THEN
    RAISE EXCEPTION 'Quotation trigger does not enforce the expected lifecycle transitions';
  END IF;
END;
$test$;

ROLLBACK;
