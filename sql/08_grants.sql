
-- صلاحيات الجداول الجديدة (مطبقة على القاعدة)
grant select, insert, update, delete on public.fin_assets, public.employees, public.employee_salaries to authenticated;
grant usage, select on sequence public.fin_assets_id_seq, public.employees_id_seq to authenticated;
