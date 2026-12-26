-- Reconcile the checked_at lookup index already present in Production.
-- IF NOT EXISTS keeps this safe if an equivalent index was created earlier.
CREATE INDEX IF NOT EXISTS infrastructure_checks_checked_at_idx
  ON public.infrastructure_checks USING btree (checked_at DESC);
