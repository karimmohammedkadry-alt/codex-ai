create table if not exists public.excel_import_templates (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  entity_type text not null default 'clients' check (entity_type in ('clients')),
  column_mapping jsonb not null default '{}'::jsonb,
  source_headers jsonb not null default '[]'::jsonb,
  created_by_uid text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint excel_import_templates_owner_name_unique unique (created_by_uid, name)
);
alter table public.excel_import_templates enable row level security;
drop policy if exists excel_import_templates_select on public.excel_import_templates;
create policy excel_import_templates_select on public.excel_import_templates
for select to authenticated using (is_active_codex_user() and (has_codex_permission('settings.manage') or has_codex_permission('clients.import')));
drop policy if exists excel_import_templates_insert on public.excel_import_templates;
create policy excel_import_templates_insert on public.excel_import_templates
for insert to authenticated with check (is_active_codex_user() and has_codex_permission('settings.manage') and created_by_uid = current_firebase_uid());
drop policy if exists excel_import_templates_update on public.excel_import_templates;
create policy excel_import_templates_update on public.excel_import_templates
for update to authenticated using (is_active_codex_user() and has_codex_permission('settings.manage') and created_by_uid = current_firebase_uid())
with check (is_active_codex_user() and has_codex_permission('settings.manage') and created_by_uid = current_firebase_uid());
drop policy if exists excel_import_templates_delete on public.excel_import_templates;
create policy excel_import_templates_delete on public.excel_import_templates
for delete to authenticated using (is_active_codex_user() and has_codex_permission('settings.manage') and created_by_uid = current_firebase_uid());
grant select, insert, update, delete on public.excel_import_templates to authenticated;
