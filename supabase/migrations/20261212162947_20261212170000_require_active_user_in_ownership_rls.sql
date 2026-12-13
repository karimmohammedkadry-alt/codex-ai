-- Prevent disabled-but-still-authenticated sessions from using ownership
-- branches that compare rows directly to auth.uid().
ALTER POLICY employee_attendance_insert ON public.employee_attendance
  WITH CHECK (
    public.is_active_codex_user()
    AND (
      (employee_uid = public.current_firebase_uid()
       AND created_by_uid = public.current_firebase_uid())
      OR public.has_codex_permission('attendance.manage')
    )
  );
ALTER POLICY employee_attendance_read ON public.employee_attendance
  USING (
    public.is_active_codex_user()
    AND (
      public.has_codex_permission('attendance.view_all')
      OR employee_uid = public.current_firebase_uid()
    )
  );
ALTER POLICY employee_attendance_update ON public.employee_attendance
  USING (
    public.is_active_codex_user()
    AND (
      employee_uid = public.current_firebase_uid()
      OR public.has_codex_permission('attendance.manage')
    )
  )
  WITH CHECK (
    public.is_active_codex_user()
    AND (
      employee_uid = public.current_firebase_uid()
      OR public.has_codex_permission('attendance.manage')
    )
  );
ALTER POLICY knowledge_articles_read ON public.knowledge_articles
  USING (
    public.is_active_codex_user()
    AND (
      (status = 'published' AND visibility = 'team'
       AND public.has_codex_permission('knowledge.view'))
      OR author_uid = public.current_firebase_uid()
      OR public.has_codex_permission('knowledge.manage')
    )
  );
ALTER POLICY ai_action_logs_insert ON public.ai_action_logs
  WITH CHECK (
    public.is_active_codex_user()
    AND requested_by_uid = public.current_firebase_uid()
  );
ALTER POLICY support_tickets_insert ON public.support_tickets
  WITH CHECK (
    public.is_active_codex_user()
    AND public.has_codex_permission('tickets.create')
    AND created_by_uid = public.current_firebase_uid()
  );
ALTER POLICY support_tickets_read ON public.support_tickets
  USING (
    public.is_active_codex_user()
    AND (
      public.has_codex_permission('tickets.view_all')
      OR created_by_uid = public.current_firebase_uid()
      OR assigned_to_uid = public.current_firebase_uid()
    )
  );
ALTER POLICY support_tickets_update ON public.support_tickets
  USING (
    public.is_active_codex_user()
    AND (
      public.has_codex_permission('tickets.manage')
      OR assigned_to_uid = public.current_firebase_uid()
    )
  )
  WITH CHECK (
    public.is_active_codex_user()
    AND (
      public.has_codex_permission('tickets.manage')
      OR assigned_to_uid = public.current_firebase_uid()
    )
  );