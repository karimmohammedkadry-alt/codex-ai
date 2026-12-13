CREATE POLICY client_subscriptions_select_manager
ON public.client_subscriptions
FOR SELECT
TO authenticated
USING (private.has_codex_permission('subscriptions.manage'::text));
