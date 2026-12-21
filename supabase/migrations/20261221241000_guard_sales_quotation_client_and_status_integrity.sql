-- Enforce sales quotation ownership and lifecycle integrity at the database boundary.
-- This protects both SECURITY DEFINER RPCs and direct table writes.

CREATE OR REPLACE FUNCTION private.guard_sales_quotation_integrity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.opportunity_id IS NOT NULL
     AND NOT EXISTS (
       SELECT 1
         FROM public.sales_opportunities o
        WHERE o.id = NEW.opportunity_id
          AND o.client_id = NEW.client_id
     ) THEN
    RAISE EXCEPTION 'The selected opportunity does not belong to the quotation client'
      USING ERRCODE = '23514';
  END IF;

  IF TG_OP = 'UPDATE' AND NEW.status IS DISTINCT FROM OLD.status THEN
    IF OLD.status IN ('accepted', 'rejected', 'expired') THEN
      RAISE EXCEPTION 'A final quotation status cannot be changed'
        USING ERRCODE = '23514';
    END IF;

    IF OLD.status = 'draft'
       AND NEW.status NOT IN ('draft', 'sent', 'rejected', 'expired') THEN
      RAISE EXCEPTION 'A draft quotation must be sent before it can be accepted'
        USING ERRCODE = '23514';
    END IF;

    IF OLD.status = 'sent'
       AND NEW.status NOT IN ('sent', 'accepted', 'rejected', 'expired') THEN
      RAISE EXCEPTION 'A sent quotation cannot return to draft'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.guard_sales_quotation_integrity()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS sales_quotations_integrity_guard
  ON public.sales_quotations;

CREATE TRIGGER sales_quotations_integrity_guard
BEFORE INSERT OR UPDATE OF client_id, opportunity_id, status
ON public.sales_quotations
FOR EACH ROW
EXECUTE FUNCTION private.guard_sales_quotation_integrity();

DO $verification$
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
    RAISE EXCEPTION 'Sales quotation integrity trigger is missing or disabled';
  END IF;

  SELECT pg_catalog.pg_get_functiondef(
    'private.guard_sales_quotation_integrity()'::regprocedure
  ) INTO function_source;

  IF position('o.client_id = NEW.client_id' IN function_source) = 0
     OR position('A sent quotation cannot return to draft' IN function_source) = 0 THEN
    RAISE EXCEPTION 'Sales quotation integrity trigger definition is incomplete';
  END IF;
END;
$verification$;
