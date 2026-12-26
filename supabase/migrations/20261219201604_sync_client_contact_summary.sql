-- Keep the client summary fields aligned with CRM and sales activity history.
-- This migration is committed to the development branch only; Production is unchanged.

CREATE OR REPLACE FUNCTION private.sync_client_contact_summary()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  target_client_id uuid;
BEGIN
  IF TG_OP = 'DELETE' THEN
    target_client_id := OLD.client_id;
  ELSE
    target_client_id := NEW.client_id;
  END IF;

  UPDATE public.clients AS client
     SET last_contacted_at = (
           SELECT pg_catalog.max(contact.occurred_at)
             FROM (
               SELECT activity.occurred_at
                 FROM public.client_activities AS activity
                WHERE activity.client_id = target_client_id
                  AND activity.activity_type IN ('call', 'whatsapp', 'email', 'meeting')
               UNION ALL
               SELECT activity.occurred_at
                 FROM public.sales_activities AS activity
                WHERE activity.client_id = target_client_id
                  AND activity.activity_type IN ('call', 'whatsapp', 'email', 'meeting')
             ) AS contact
         ),
         next_follow_up_at = (
           SELECT pg_catalog.min(follow_up.follow_up_at)
             FROM (
               SELECT activity.follow_up_at
                 FROM public.client_activities AS activity
                WHERE activity.client_id = target_client_id
                  AND activity.follow_up_status = 'pending'
                  AND activity.follow_up_at IS NOT NULL
               UNION ALL
               SELECT activity.follow_up_at
                 FROM public.sales_activities AS activity
                WHERE activity.client_id = target_client_id
                  AND activity.follow_up_status = 'pending'
                  AND activity.follow_up_at IS NOT NULL
             ) AS follow_up
         ),
         updated_at = pg_catalog.now()
   WHERE client.id = target_client_id;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.sync_client_contact_summary()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS sync_client_contact_summary_from_crm
  ON public.client_activities;
CREATE TRIGGER sync_client_contact_summary_from_crm
AFTER INSERT OR UPDATE OR DELETE ON public.client_activities
FOR EACH ROW EXECUTE FUNCTION private.sync_client_contact_summary();

DROP TRIGGER IF EXISTS sync_client_contact_summary_from_sales
  ON public.sales_activities;
CREATE TRIGGER sync_client_contact_summary_from_sales
AFTER INSERT OR UPDATE OR DELETE ON public.sales_activities
FOR EACH ROW EXECUTE FUNCTION private.sync_client_contact_summary();
