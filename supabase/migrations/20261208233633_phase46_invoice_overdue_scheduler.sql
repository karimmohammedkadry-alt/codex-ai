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
 update public.client_invoices set paid_amount=v_new_paid,status=case when v_new_paid>=total_amount then 'paid' when inv.status='overdue' or (inv.due_date is not null and inv.due_date<current_date) then 'overdue' else 'partially_paid' end,updated_at=now() where id=inv.id;
 return v_payment_id;
end; $$;
grant execute on function public.record_client_invoice_payment(uuid,numeric,text,text,text) to authenticated;
create or replace function public.mark_overdue_client_invoices()
returns integer language plpgsql security definer set search_path=public as $$
declare inv record; v_count integer:=0;
begin
 for inv in update public.client_invoices set status='overdue',updated_at=now()
  where status in ('sent','partially_paid') and due_date is not null and due_date<current_date and paid_amount<total_amount
  returning id,invoice_number,total_amount-paid_amount as balance
 loop
  insert into public.notifications(recipient_uid,title,body,category,related_entity_type,related_entity_id)
  select u.firebase_uid,'فاتورة متأخرة','الفاتورة '||inv.invoice_number||' متأخرة. الرصيد المتبقي: '||to_char(inv.balance,'FM999999999990.00'),'finance','client_invoice',inv.id
  from public.app_users u where u.is_active and u.role='owner';
  v_count:=v_count+1;
 end loop;
 return v_count;
end; $$;
revoke all on function public.mark_overdue_client_invoices() from public,anon,authenticated;
select cron.unschedule(jobid) from cron.job where jobname='codex-invoice-overdue-status';
select cron.schedule('codex-invoice-overdue-status','10 0 * * *','select public.mark_overdue_client_invoices();');
