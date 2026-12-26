-- Enforce separation of duties for AI execution as well as review.
-- A reviewer may approve a proposal, but a different authorized user must
-- execute its side effects.

DO $migration$
DECLARE
  v_definition text;
  v_updated text;
BEGIN
  SELECT pg_catalog.pg_get_functiondef('public.execute_codex_ai_actions(uuid)'::regprocedure)
    INTO v_definition;
  v_updated := pg_catalog.replace(
    v_definition,
    $old$  if log_row.approval_status <> 'approved'
     or log_row.reviewed_by_uid is null
     or log_row.reviewed_at is null then
    raise exception 'AI actions must be reviewed and approved before execution';
  end if;$old$,
    $new$  if log_row.approval_status <> 'approved'
     or log_row.reviewed_by_uid is null
     or log_row.reviewed_at is null then
    raise exception 'AI actions must be reviewed and approved before execution';
  end if;

  if log_row.reviewed_by_uid = actor_uid then
    raise exception 'The reviewer cannot execute the same AI action.'
      using errcode = '42501';
  end if;$new$
  );
  IF v_updated = v_definition THEN
    RAISE EXCEPTION 'Could not locate the expected legacy AI execution approval guard.';
  END IF;
  EXECUTE v_updated;

  SELECT pg_catalog.pg_get_functiondef('public.execute_codex_ai_agent_task_create(uuid,uuid,jsonb)'::regprocedure)
    INTO v_definition;
  v_updated := pg_catalog.replace(
    v_definition,
    $old$  if v_requires_approval
     and (
       v_run.approved_by_uid is null
       or v_run.approved_at is null
       or v_run.approved_at < v_planned_at
     ) then
    raise exception 'A valid human approval for the finalized plan is required'
      using errcode = '42501';
  end if;$old$,
    $new$  if v_requires_approval
     and (
       v_run.approved_by_uid is null
       or v_run.approved_at is null
       or v_run.approved_at < v_planned_at
       or v_run.approved_by_uid = v_uid
     ) then
    raise exception 'A valid approval from a different user for the finalized plan is required'
      using errcode = '42501';
  end if;$new$
  );
  IF v_updated = v_definition THEN
    RAISE EXCEPTION 'Could not locate the expected AI Agent execution approval guard.';
  END IF;
  EXECUTE v_updated;
END;
$migration$;
