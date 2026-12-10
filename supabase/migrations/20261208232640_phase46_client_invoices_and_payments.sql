create table if not exists public.client_invoices (
 id uuid primary key default gen_random_uuid(),
 client_id uuid not null references public.clients(id) on delete restrict,
 project_id uuid references public.projects(id) on delete set null,
 contract_id uuid references public.client_contracts(id) on delete set null,
 quotation_id uuid references public.sales_quotations(id) on delete set null,
 invoice_number text not null unique,
 status text not null default 'draft' check(status in ('draft','sent','partially_paid','paid','overdue','cancelled')),
 currency text not null default 'EGP' check(currency in ('EGP','USD','SAR')),
 issue_date date not null default current_date,due_date date,
 subtotal numeric(14,2) not null default 0 check(subtotal>=0),
 discount_amount numeric(14,2) not null default 0 check(discount_amount>=0),
 tax_amount numeric(14,2) not null default 0 check(tax_amount>=0),
 total_amount numeric(14,2) not null default 0 check(total_amount>=0),
 paid_amount numeric(14,2) not null default 0 check(paid_amount>=0 and paid_amount<=total_amount),
 notes text,created_by_uid text not null references public.app_users(firebase_uid),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now()
);
create index if not exists client_invoices_client_idx on public.client_invoices(client_id);
create index if not exists client_invoices_project_idx on public.client_invoices(project_id);
create index if not exists client_invoices_due_idx on public.client_invoices(due_date,status);
create table if not exists public.client_invoice_items (
 id uuid primary key default gen_random_uuid(),
 invoice_id uuid not null references public.client_invoices(id) on delete cascade,
 description text not null check(length(btrim(description)) between 1 and 500),
 quantity numeric(12,2) not null default 1 check(quantity>0),
 unit_price numeric(14,2) not null default 0 check(unit_price>=0),
 line_total numeric(14,2) generated always as(round(quantity*unit_price,2)) stored,
 created_at timestamptz not null default now()
);
create index if not exists client_invoice_items_invoice_idx on public.client_invoice_items(invoice_id);
alter table public.client_payments add column if not exists invoice_id uuid references public.client_invoices(id) on delete set null;
create index if not exists client_payments_invoice_idx on public.client_payments(invoice_id);
alter table public.client_invoices enable row level security;
alter table public.client_invoice_items enable row level security;
drop policy if exists client_invoices_read on public.client_invoices;
create policy client_invoices_read on public.client_invoices for select to authenticated using(public.is_active_codex_user() and public.has_codex_permission('finance.view'));
drop policy if exists client_invoices_insert on public.client_invoices;
create policy client_invoices_insert on public.client_invoices for insert to authenticated with check(public.is_active_codex_user() and public.has_codex_permission('finance.manage') and created_by_uid=public.current_firebase_uid());
drop policy if exists client_invoices_update on public.client_invoices;
create policy client_invoices_update on public.client_invoices for update to authenticated using(public.is_active_codex_user() and public.has_codex_permission('finance.manage')) with check(public.is_active_codex_user() and public.has_codex_permission('finance.manage'));
drop policy if exists client_invoices_delete on public.client_invoices;
create policy client_invoices_delete on public.client_invoices for delete to authenticated using(public.is_active_codex_user() and public.has_codex_permission('finance.manage'));
drop policy if exists client_invoice_items_read on public.client_invoice_items;
create policy client_invoice_items_read on public.client_invoice_items for select to authenticated using(public.is_active_codex_user() and public.has_codex_permission('finance.view'));
drop policy if exists client_invoice_items_manage on public.client_invoice_items;
create policy client_invoice_items_manage on public.client_invoice_items for all to authenticated using(public.is_active_codex_user() and public.has_codex_permission('finance.manage') and exists(select 1 from public.client_invoices i where i.id=invoice_id)) with check(public.is_active_codex_user() and public.has_codex_permission('finance.manage') and exists(select 1 from public.client_invoices i where i.id=invoice_id));
create or replace function public.record_client_invoice_payment(p_invoice_id uuid,p_amount numeric,p_payment_method text,p_reference text default null,p_notes text default null)
returns uuid language plpgsql security invoker set search_path=public as $$
declare inv public.client_invoices%rowtype; v_uid text; v_payment_id uuid; v_new_paid numeric(14,2);
begin
 v_uid:=public.current_firebase_uid();
 if v_uid is null or not public.is_active_codex_user() or not public.has_codex_permission('finance.manage') then raise exception 'Insufficient permissions to record invoice payments'; end if;
 if p_amount is null or p_amount<=0 then raise exception 'Payment amount must be greater than zero'; end if;
 if p_payment_method not in ('cash','bank_transfer','instapay','card','other') then raise exception 'Invalid payment method'; end if;
 select * into inv from public.client_invoices where id=p_invoice_id for update;
 if not found then raise exception 'Invoice not found'; end if;
 if inv.status='cancelled' then raise exception 'Cannot pay a cancelled invoice'; end if;
 if inv.total_amount-inv.paid_amount<p_amount then raise exception 'Payment exceeds remaining invoice balance'; end if;
 v_new_paid:=inv.paid_amount+p_amount;
 insert into public.client_payments(client_id,project_id,invoice_id,amount,currency,payment_type,status,paid_at,payment_method,reference,notes,created_by_uid)
 values(inv.client_id,inv.project_id,inv.id,p_amount,inv.currency,case when v_new_paid>=inv.total_amount then 'final' else 'milestone' end,'paid',now(),p_payment_method,nullif(p_reference,''),nullif(p_notes,''),v_uid)
 returning id into v_payment_id;
 update public.client_invoices set paid_amount=v_new_paid,status=case when v_new_paid>=total_amount then 'paid' else 'partially_paid' end,updated_at=now() where id=inv.id;
 return v_payment_id;
end; $$;
grant execute on function public.record_client_invoice_payment(uuid,numeric,text,text,text) to authenticated;
drop trigger if exists codex_audit_client_invoices on public.client_invoices;
create trigger codex_audit_client_invoices after insert or update or delete on public.client_invoices for each row execute function public.capture_codex_audit_log();
drop trigger if exists codex_audit_client_invoice_items on public.client_invoice_items;
create trigger codex_audit_client_invoice_items after insert or update or delete on public.client_invoice_items for each row execute function public.capture_codex_audit_log();
create or replace function public.capture_codex_automation_event()
returns trigger language plpgsql security definer set search_path=public as $$
declare event_name text; payload jsonb; actor text;
begin
 if pg_trigger_depth()>1 then return new; end if;
 if tg_table_name='clients' and tg_op='INSERT' then event_name:='clients.created';
 elsif tg_table_name='projects' and tg_op='INSERT' then event_name:='projects.created';
 elsif tg_table_name='tasks' and tg_op='INSERT' then event_name:='tasks.created';
 elsif tg_table_name='tasks' and tg_op='UPDATE' and old.status is distinct from new.status and new.status='done' then event_name:='tasks.completed';
 elsif tg_table_name='client_payments' and ((tg_op='INSERT' and new.status='paid') or (tg_op='UPDATE' and old.status is distinct from new.status and new.status='paid')) then event_name:='payments.received';
 elsif tg_table_name='client_contracts' and tg_op='UPDATE' and old.status is distinct from new.status and new.status='active' then event_name:='contracts.activated';
 else return new; end if;
 payload:=to_jsonb(new);
 actor:=coalesce(public.current_firebase_uid(),payload->>'created_by_uid',payload->>'owner_uid');
 perform public.process_codex_automation_event(event_name,payload,actor);
 return new;
end; $$;
drop trigger if exists codex_automation_payments on public.client_payments;
create trigger codex_automation_payments after insert or update of status on public.client_payments for each row execute function public.capture_codex_automation_event();
