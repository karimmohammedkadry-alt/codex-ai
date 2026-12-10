create unique index if not exists employee_targets_employee_metric_period_uq
on public.employee_targets(employee_uid,metric_key,period_start);
