-- Restrict direct finance mutations to the fields and states used by the application.
-- Invoice totals and identity fields must not be editable through the generic table API.

REVOKE UPDATE ON TABLE public.client_invoices FROM PUBLIC, anon, authenticated;
GRANT UPDATE (status, updated_at) ON TABLE public.client_invoices TO authenticated;

-- Remove legacy FOR ALL policies; permissive policies combine with OR.
DROP POLICY IF EXISTS operational_expenses_manage ON public.operational_expenses;
DROP POLICY IF EXISTS project_financials_manage ON public.project_financials;

-- Remove the original broad FOR ALL policy; otherwise its permissive policy OR
-- would bypass the draft-only policies below.
DROP POLICY IF EXISTS client_invoice_items_manage ON public.client_invoice_items;

-- Invoice line items are editable only while their parent invoice is a draft.
DROP POLICY IF EXISTS client_invoice_items_insert ON public.client_invoice_items;
CREATE POLICY client_invoice_items_insert
ON public.client_invoice_items
FOR INSERT TO authenticated
WITH CHECK (
  private.is_active_codex_account()
  AND private.has_codex_permission('finance.manage')
  AND EXISTS (
    SELECT 1
    FROM public.client_invoices AS invoice
    WHERE invoice.id = client_invoice_items.invoice_id
      AND invoice.status = 'draft'
  )
);

DROP POLICY IF EXISTS client_invoice_items_update ON public.client_invoice_items;
CREATE POLICY client_invoice_items_update
ON public.client_invoice_items
FOR UPDATE TO authenticated
USING (
  private.is_active_codex_account()
  AND private.has_codex_permission('finance.manage')
  AND EXISTS (
    SELECT 1
    FROM public.client_invoices AS invoice
    WHERE invoice.id = client_invoice_items.invoice_id
      AND invoice.status = 'draft'
  )
)
WITH CHECK (
  private.is_active_codex_account()
  AND private.has_codex_permission('finance.manage')
  AND EXISTS (
    SELECT 1
    FROM public.client_invoices AS invoice
    WHERE invoice.id = client_invoice_items.invoice_id
      AND invoice.status = 'draft'
  )
);

DROP POLICY IF EXISTS client_invoice_items_delete ON public.client_invoice_items;
CREATE POLICY client_invoice_items_delete
ON public.client_invoice_items
FOR DELETE TO authenticated
USING (
  private.is_active_codex_account()
  AND private.has_codex_permission('finance.manage')
  AND EXISTS (
    SELECT 1
    FROM public.client_invoices AS invoice
    WHERE invoice.id = client_invoice_items.invoice_id
      AND invoice.status = 'draft'
  )
);

-- Generic payment status changes remain available only for non-invoice payments.
-- Invoice-linked payments are recorded by record_client_invoice_payment and must
-- not be independently voided or edited without reconciling the parent invoice.
REVOKE UPDATE ON TABLE public.client_payments FROM PUBLIC, anon, authenticated;
GRANT UPDATE (status, paid_at) ON TABLE public.client_payments TO authenticated;

DROP POLICY IF EXISTS client_payments_manage ON public.client_payments;
DROP POLICY IF EXISTS client_payments_update ON public.client_payments;
CREATE POLICY client_payments_update
ON public.client_payments
FOR UPDATE TO authenticated
USING (
  private.is_active_codex_account()
  AND private.has_codex_permission('finance.manage')
  AND invoice_id IS NULL
)
WITH CHECK (
  private.is_active_codex_account()
  AND private.has_codex_permission('finance.manage')
  AND invoice_id IS NULL
);
