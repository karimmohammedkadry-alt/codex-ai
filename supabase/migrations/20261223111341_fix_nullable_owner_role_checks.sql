DO $codex_security_fix$
DECLARE
  r record;
  v_definition text;
  v_old_pattern text := 'private\.current_codex_role_key\(\)\s*<>\s*''owner''';
  v_new_check text := 'private.current_codex_role_key() IS DISTINCT FROM ''owner''';
BEGIN
  FOR r IN
    SELECT p.oid, p.proname
      FROM pg_catalog.pg_proc p
      JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname = 'public'
       AND p.proname IN (
         'set_codex_user_active',
         'set_codex_user_permission',
         'set_codex_user_role',
         'clear_codex_user_permission'
       )
       AND p.prosecdef
  LOOP
    v_definition := pg_catalog.pg_get_functiondef(r.oid);
    IF v_definition !~* v_old_pattern THEN
      RAISE EXCEPTION 'Expected nullable Owner check not found in %; aborting migration', r.proname;
    END IF;
    v_definition := pg_catalog.regexp_replace(v_definition, v_old_pattern, v_new_check, 'gi');
    IF v_definition ~* v_old_pattern THEN
      RAISE EXCEPTION 'Unsafe Owner check remains in %; aborting migration', r.proname;
    END IF;
    EXECUTE v_definition;
  END LOOP;
END
$codex_security_fix$;
