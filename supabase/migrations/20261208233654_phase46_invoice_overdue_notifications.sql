create or replace function public.notify_overdue_invoice_transition()
returns trigger language plpgsql security definer set search_path=public as $$
begin
 if old.status is distinct from new.status and new.status='overdue' then
  insert into public.notifications(recipient_uid,title,body,category,related_entity_type,related_entity_id)
  select u.firebase_uid,'فاتورة متأخرة','الفاتورة '||new.invoice_number||' متأخرة. الرصيد المتبقي: '||to_char(new.total_amount-new.paid_amount,'FM999999999990.00'),'finance','client_invoice',new.id
  from public.app_users u where u.is_active and u.role='owner';
 end if;
 return new;
end; $$;
revoke all on function public.notify_overdue_invoice_transition() from public,anon,authenticated;
drop trigger if exists client_invoice_overdue_notification on public.client_invoices;
create trigger client_invoice_overdue_notification after update of status on public.client_invoices for each row execute function public.notify_overdue_invoice_transition();
create or replace function public.mark_overdue_client_invoices()
returns integer language plpgsql security definer set search_path=public as $$
declare v_count integer:=0;
begin
 update public.client_invoices set status='overdue',updated_at=now()
 where status in ('sent','partially_paid') and due_date is not null and due_date<current_date and paid_amount<total_amount;
 get diagnostics v_count=row_count;
 return v_count;
end; $$;
revoke all on function public.mark_overdue_client_invoices() from public,anon,authenticated;
