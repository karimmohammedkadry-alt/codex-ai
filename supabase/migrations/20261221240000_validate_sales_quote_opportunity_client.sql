-- Keep sales quotation client and opportunity relationships consistent.
-- A quotation must never be linked to an opportunity belonging to another client.
-- This guard applies to both RPC-created rows and direct authenticated writes.

CREATE OR REPLACE FUNCTION private.guard_sales_quotation_client_opportunity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  opportunity_client_id uuid;
BEGIN
  IF NEW.opportunity_id IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT o.client_id
    INTO opportunity_client_id
    FROM public.sales_opportunities o
   WHERE o.id = NEW.opportunity_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'The selected sales opportunity does not exist'
      USING ERRCODE = '23503';
  END IF;

  IF opportunity_client_id IS DISTINCT FROM NEW.client_id THEN
    RAISE EXCEPTION 'The quotation client must match the linked sales opportunity client'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.guard_sales_quotation_client_opportunity()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_sales_quotation_client_opportunity_guard
  ON public.sales_quotations;

CREATE TRIGGER trg_sales_quotation_client_opportunity_guard
BEFORE INSERT OR UPDATE OF client_id, opportunity_id
ON public.sales_quotations
FOR EACH ROW
EXECUTE FUNCTION private.guard_sales_quotation_client_opportunity();

DO $verification$
BEGIN
  IF NOT EXISTS (
    SELECT 1
      FROM pg_catalog.pg_trigger t
      JOIN pg_catalog.pg_class c ON c.oid = t.tgrelid
      JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
     WHERE t.tgname = 'trg_sales_quotation_client_opportunity_guard'
       AND NOT t.tgisinternal
       AND n.nspname = 'public'
       AND c.relname = 'sales_quotations'
  ) THEN
    RAISE EXCEPTION 'Sales quotation client/opportunity integrity trigger is missing';
  END IF;
END;
$verification$;
