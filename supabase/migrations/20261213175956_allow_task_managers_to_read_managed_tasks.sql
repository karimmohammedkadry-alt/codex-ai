-- A task manager must be able to read the tasks and attachments they are
-- authorized to manage, even when the separate tasks.view permission is absent.
-- Keep row scope identical to the existing task-management model.

CREATE POLICY tasks_select_manager
ON public.tasks
FOR SELECT
TO authenticated
USING (
  private.is_active_codex_user()
  AND private.has_codex_permission('tasks.manage'::text)
  AND (
    private.has_codex_permission('tasks.manage_team'::text)
    OR assigned_to_uid = private.current_firebase_uid()
    OR created_by_uid = private.current_firebase_uid()
  )
);

CREATE POLICY task_attachments_select_manager
ON public.task_attachments
FOR SELECT
TO authenticated
USING (
  private.is_active_codex_user()
  AND EXISTS (
    SELECT 1
    FROM public.tasks t
    WHERE t.id = task_attachments.task_id
      AND private.has_codex_permission('tasks.manage'::text)
      AND (
        private.has_codex_permission('tasks.manage_team'::text)
        OR t.assigned_to_uid = private.current_firebase_uid()
        OR t.created_by_uid = private.current_firebase_uid()
      )
  )
);

CREATE POLICY codex_task_files_read_manager
ON storage.objects
FOR SELECT
TO authenticated
USING (
  bucket_id = 'codex-task-files'
  AND private.is_active_codex_user()
  AND EXISTS (
    SELECT 1
    FROM public.task_attachments a
    JOIN public.tasks t ON t.id = a.task_id
    WHERE a.storage_path = objects.name
      AND private.has_codex_permission('tasks.manage'::text)
      AND (
        private.has_codex_permission('tasks.manage_team'::text)
        OR t.assigned_to_uid = private.current_firebase_uid()
        OR t.created_by_uid = private.current_firebase_uid()
      )
  )
);