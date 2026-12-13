-- Enforce the actual application account state in non-social RLS policies.
-- Keep the legacy is_active_codex_user() untouched because Social is explicitly
-- out of scope. Replace its use only in non-social policies with this helper.
CREATE OR REPLACE FUNCTION private.is_active_codex_account()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.app_users AS u
    WHERE u.firebase_uid = private.current_firebase_uid()
      AND u.is_active = true
  );
$function$;

REVOKE ALL ON FUNCTION private.is_active_codex_account() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.is_active_codex_account() TO authenticated;

DO $migration$
DECLARE
  policy_row record;
  statement text;
BEGIN
  FOR policy_row IN
    SELECT schemaname, tablename, policyname, qual, with_check
    FROM pg_policies
    WHERE schemaname = 'public'
      AND (
        (
          schemaname = 'public'
          AND tablename NOT LIKE 'social_%'
        )
        OR (
          schemaname = 'storage'
          AND tablename = 'objects'
          AND coalesce(qual, '') NOT ILIKE '%social%'
          AND coalesce(with_check, '') NOT ILIKE '%social%'
        )
      )
      AND (
        coalesce(qual, '') LIKE '%private.is_active_codex_user()%'
        OR coalesce(with_check, '') LIKE '%private.is_active_codex_user()%'
      )
  LOOP
    statement := format(
      'ALTER POLICY %I ON %I.%I',
      policy_row.policyname,
      policy_row.schemaname,
      policy_row.tablename
    );

    IF policy_row.qual IS NOT NULL THEN
      statement := statement || format(
        ' USING (%s)',
        replace(
          policy_row.qual,
          'private.is_active_codex_user()',
          'private.is_active_codex_account()'
        )
      );
    END IF;

    IF policy_row.with_check IS NOT NULL THEN
      statement := statement || format(
        ' WITH CHECK (%s)',
        replace(
          policy_row.with_check,
          'private.is_active_codex_user()',
          'private.is_active_codex_account()'
        )
      );
    END IF;

    EXECUTE statement;
  END LOOP;
END;
$migration$;
