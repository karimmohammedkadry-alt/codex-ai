-- Phase 64 active-account helper regression.
-- Run only in a disposable Supabase project after
-- 20261214130000_enforce_active_account_in_non_social_rls.sql.
-- Uses simulated JWT claims and rolls all fixture rows back.
BEGIN;

INSERT INTO public.app_users (firebase_uid, full_name, role, is_active)
VALUES
  ('64100000-0000-4000-8000-000000000001', 'Phase 64 Active Fixture', 'member', true),
  ('64100000-0000-4000-8000-000000000002', 'Phase 64 Disabled Fixture', 'member', false);

SET LOCAL ROLE authenticated;

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"64100000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);

DO $$
BEGIN
  IF private.is_active_codex_account() IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Active account must pass private.is_active_codex_account()';
  END IF;
END
$$;

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"64100000-0000-4000-8000-000000000002","role":"authenticated"}',
  true
);

DO $$
BEGIN
  IF private.is_active_codex_account() IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'Disabled account must fail private.is_active_codex_account()';
  END IF;
  IF private.current_firebase_uid() IS NOT NULL THEN
    RAISE EXCEPTION 'Disabled account must not resolve to an active application UID';
  END IF;
END
$$;

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"64100000-0000-4000-8000-000000000003","role":"authenticated"}',
  true
);

DO $$
BEGIN
  IF private.is_active_codex_account() IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'Unknown account must fail private.is_active_codex_account()';
  END IF;
END
$$;

ROLLBACK;
