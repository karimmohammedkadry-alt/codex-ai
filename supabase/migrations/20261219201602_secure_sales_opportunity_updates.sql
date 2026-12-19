-- Securely update sales opportunity ownership and stage without rewriting creator metadata.
-- This migration is branch-only until explicitly approved for Production.

CREATE OR REPLACE FUNCTION public.update_codex_sales_opportunity(
  p_opportunity_id uuid,
  p_owner_uid text DEFAULT NULL,
  p_stage text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  actor_uid text;
BEGIN
  actor_uid := private.current_firebase_uid();

  IF actor_uid IS NULL
     OR NOT private.is_active_codex_account()
     OR NOT private.has_codex_permission('sales.manage') THEN
    RAISE EXCEPTION 'Insufficient permissions to manage sales opportunities'
      USING ERRCODE = '42501';
  END IF;

  IF p_opportunity_id IS NULL
     OR (p_owner_uid IS NULL AND p_stage IS NULL) THEN
    RAISE EXCEPTION 'An opportunity and at least one change are required'
      USING ERRCODE = '22023';
  END IF;

  IF p_stage IS NOT NULL
     AND p_stage NOT IN ('lead', 'qualified', 'proposal', 'negotiation', 'won', 'lost') THEN
    RAISE EXCEPTION 'Invalid sales opportunity stage'
      USING ERRCODE = '22023';
  END IF;

  PERFORM 1
    FROM public.sales_opportunities
   WHERE id = p_opportunity_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sales opportunity not found'
      USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.sales_opportunities
     SET owner_uid = COALESCE(p_owner_uid, owner_uid),
         stage = COALESCE(p_stage, stage),
         probability = CASE p_stage
           WHEN 'lead' THEN 10
           WHEN 'qualified' THEN 30
           WHEN 'proposal' THEN 55
           WHEN 'negotiation' THEN 75
           WHEN 'won' THEN 100
           WHEN 'lost' THEN 0
           ELSE probability
         END,
         updated_at = pg_catalog.now()
   WHERE id = p_opportunity_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.update_codex_sales_opportunity(uuid, text, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_codex_sales_opportunity(uuid, text, text)
  TO authenticated;
