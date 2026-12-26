-- Prevent permanent client deletion from cascading or nulling business history.
-- Archiving is the normal removal path. Permanent deletion is reserved for an
-- archived client with no linked business records.

CREATE OR REPLACE FUNCTION private.guard_client_hard_delete()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF OLD.is_archived IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Archive the client before attempting permanent deletion.'
      USING ERRCODE = '23514';
  END IF;

  IF EXISTS (SELECT 1 FROM public.client_activities x WHERE x.client_id = OLD.id)
     OR EXISTS (SELECT 1 FROM public.client_assignments x WHERE x.client_id = OLD.id)
     OR EXISTS (SELECT 1 FROM public.client_contracts x WHERE x.client_id = OLD.id)
     OR EXISTS (SELECT 1 FROM public.client_import_rows x WHERE x.client_id = OLD.id)
     OR EXISTS (SELECT 1 FROM public.client_invoices x WHERE x.client_id = OLD.id)
     OR EXISTS (SELECT 1 FROM public.client_payments x WHERE x.client_id = OLD.id)
     OR EXISTS (SELECT 1 FROM public.client_subscriptions x WHERE x.client_id = OLD.id)
     OR EXISTS (SELECT 1 FROM public.projects x WHERE x.client_id = OLD.id)
     OR EXISTS (SELECT 1 FROM public.sales_activities x WHERE x.client_id = OLD.id)
     OR EXISTS (SELECT 1 FROM public.sales_opportunities x WHERE x.client_id = OLD.id)
     OR EXISTS (SELECT 1 FROM public.sales_quotations x WHERE x.client_id = OLD.id)
     OR EXISTS (SELECT 1 FROM public.support_tickets x WHERE x.client_id = OLD.id)
     OR EXISTS (SELECT 1 FROM public.tasks x WHERE x.client_id = OLD.id)
     OR EXISTS (SELECT 1 FROM public.whatsapp_message_logs x WHERE x.client_id = OLD.id) THEN
    RAISE EXCEPTION 'This client has linked business history. Keep the record archived instead of deleting it.'
      USING ERRCODE = '23514';
  END IF;

  RETURN OLD;
END;
$function$;

REVOKE ALL ON FUNCTION private.guard_client_hard_delete() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_guard_client_hard_delete ON public.clients;
CREATE TRIGGER trg_guard_client_hard_delete
BEFORE DELETE ON public.clients
FOR EACH ROW
EXECUTE FUNCTION private.guard_client_hard_delete();
