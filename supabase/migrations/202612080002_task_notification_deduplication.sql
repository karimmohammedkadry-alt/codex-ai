-- Prevent duplicate per-user task alerts for the same task and alert category.
create unique index if not exists notifications_recipient_category_entity_uidx
  on public.notifications (recipient_uid, category, related_entity_id);
