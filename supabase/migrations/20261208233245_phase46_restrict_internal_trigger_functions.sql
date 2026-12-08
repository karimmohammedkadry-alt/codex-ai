revoke all on function public.process_codex_automation_event(text,jsonb,text) from public,anon,authenticated;
revoke all on function public.capture_codex_automation_event() from public,anon,authenticated;
revoke all on function public.capture_codex_audit_log() from public,anon,authenticated;
revoke all on function public.validate_codex_automation_rule() from public,anon,authenticated;
