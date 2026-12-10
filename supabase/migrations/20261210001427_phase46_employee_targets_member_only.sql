create or replace function public.create_employee_target_template(
  p_employee_uid text,
  p_template_key text,
  p_period_start date,
  p_period_end date
)
returns integer
language plpgsql
security invoker
set search_path=public
as $$
declare
  v_uid text;
  v_inserted integer:=0;
begin
  v_uid:=public.current_firebase_uid();
  if v_uid is null or not public.is_active_codex_user()
     or not public.has_codex_permission('targets.manage') then
    raise exception 'Insufficient permissions to create employee targets' using errcode='42501';
  end if;
  if p_template_key not in ('marketing','sales','page_manager') then
    raise exception 'Unknown target template';
  end if;
  if p_period_end<>p_period_start+5 or extract(isodow from p_period_start)<>6 then
    raise exception 'Weekly target period must run from Saturday through Thursday';
  end if;
  if not exists(
    select 1 from public.app_users
    where firebase_uid=p_employee_uid and is_active and role='member'
  ) then
    raise exception 'Target must be assigned to an active Member employee';
  end if;

  if p_template_key='marketing' then
    insert into public.employee_targets(employee_uid,metric_key,metric_label,period_type,period_start,period_end,target_value,actual_value,unit,created_by_uid)
    select p_employee_uid,v.metric_key,v.metric_label,'weekly',p_period_start,p_period_end,v.target_value,0,v.unit,v_uid
    from (values
      ('marketing_leads_researched','عملاء محتملون تم البحث عنهم',20::numeric,'عميل'),
      ('marketing_qualified_leads','عملاء محتملون مؤهلون',10::numeric,'عميل'),
      ('marketing_competitor_reviews','مراجعات منافسين',3::numeric,'مراجعة'),
      ('marketing_market_analyses','تحليلات سوق',2::numeric,'تحليل'),
      ('marketing_partnerships','فرص شراكة',3::numeric,'فرصة'),
      ('marketing_ideas','أفكار تسويقية',3::numeric,'فكرة')
    ) as v(metric_key,metric_label,target_value,unit)
    where not exists(select 1 from public.employee_targets e where e.employee_uid=p_employee_uid and e.metric_key=v.metric_key and e.period_start=p_period_start);
    get diagnostics v_inserted=row_count;
  elsif p_template_key='sales' then
    insert into public.employee_targets(employee_uid,metric_key,metric_label,period_type,period_start,period_end,target_value,actual_value,unit,created_by_uid)
    select p_employee_uid,v.metric_key,v.metric_label,'weekly',p_period_start,p_period_end,v.target_value,0,v.unit,v_uid
    from (values
      ('sales_outreach','محاولات تواصل مع العملاء',15::numeric,'محاولة'),
      ('sales_followups','متابعات العملاء',10::numeric,'متابعة'),
      ('sales_serious_conversations','محادثات جادة',5::numeric,'محادثة'),
      ('sales_meetings','اجتماعات',2::numeric,'اجتماع'),
      ('sales_proposals','عروض أسعار مقدمة',2::numeric,'عرض')
    ) as v(metric_key,metric_label,target_value,unit)
    where not exists(select 1 from public.employee_targets e where e.employee_uid=p_employee_uid and e.metric_key=v.metric_key and e.period_start=p_period_start);
    get diagnostics v_inserted=row_count;
  else
    insert into public.employee_targets(employee_uid,metric_key,metric_label,period_type,period_start,period_end,target_value,actual_value,unit,created_by_uid)
    select p_employee_uid,v.metric_key,v.metric_label,'weekly',p_period_start,p_period_end,v.target_value,0,v.unit,v_uid
    from (values
      ('page_videos','فيديوهات منشورة',5::numeric,'فيديو'),
      ('page_inbox_days','أيام متابعة الرسائل والتعليقات',6::numeric,'يوم'),
      ('page_competitor_reviews','صفحات منافسة تمت مراجعتها',3::numeric,'صفحة'),
      ('page_content_ideas','أفكار محتوى',5::numeric,'فكرة')
    ) as v(metric_key,metric_label,target_value,unit)
    where not exists(select 1 from public.employee_targets e where e.employee_uid=p_employee_uid and e.metric_key=v.metric_key and e.period_start=p_period_start);
    get diagnostics v_inserted=row_count;
  end if;
  return v_inserted;
end;
$$;

drop policy if exists employee_targets_insert on public.employee_targets;
create policy employee_targets_insert on public.employee_targets
for insert to authenticated
with check (
  public.is_active_codex_user()
  and public.has_codex_permission('targets.manage')
  and created_by_uid=public.current_firebase_uid()
  and exists(select 1 from public.app_users u where u.firebase_uid=employee_uid and u.is_active and u.role='member')
);

drop policy if exists employee_targets_update on public.employee_targets;
create policy employee_targets_update on public.employee_targets
for update to authenticated
using (public.is_active_codex_user() and public.has_codex_permission('targets.manage'))
with check (
  public.is_active_codex_user()
  and public.has_codex_permission('targets.manage')
  and exists(select 1 from public.app_users u where u.firebase_uid=employee_uid and u.is_active and u.role='member')
);
