create table public.fin_assets(id bigserial primary key, name text not null, qty int not null default 1 check(qty>0),
 cost numeric not null check(cost>0), purchase_date date not null check(purchase_date<=current_date+1), life_years int not null check(life_years between 0 and 100),
 funding text not null check(funding in ('capital','bank')), created_at timestamptz default now());
alter table public.fin_assets enable row level security;
revoke all on public.fin_assets from anon;
create policy fin_assets_staff on public.fin_assets for all to authenticated
 using (exists(select 1 from profiles p where p.id=auth.uid() and p.status='active' and p.role in ('admin','accountant','manager')))
 with check (exists(select 1 from profiles p where p.id=auth.uid() and p.status='active' and p.role in ('admin','accountant','manager')));
create function public.fin_asset_guard() returns trigger language plpgsql security definer set search_path=public as $f$
begin
 if (tg_op<>'INSERT' and old.purchase_date<=fin_lock()) or (tg_op<>'DELETE' and new.purchase_date<=fin_lock())
 then raise exception 'تاريخ الأصل داخل فترة مقفلة'; end if;
 return coalesce(new,old);
end $f$;
create trigger fin_asset_guard_trg before insert or update or delete on public.fin_assets for each row execute function public.fin_asset_guard();
-- قيود الأصول والإهلاك الشهري (القسط الثابت)، والعمولة لا تتأثر بالإهلاك
do $m$ begin
 execute replace(pg_get_functiondef('public.fin_raw(text,date,date)'::regprocedure), 'select * from l where', $q$select * from (select * from l
 union all select purchase_date,'1500 الأصول الثابتة',null,cost,0,null,name from fin_assets
 union all select purchase_date,case when funding='bank' then '1000 البنك الأهلي' else '3100 رأس المال' end,null,0,cost,null,name from fin_assets
 union all select m.d,x.acc,null,x.dr,x.cr,null,'إهلاك '||a.name from fin_assets a
   cross join lateral generate_series(1,a.life_years*12) i
   cross join lateral (select (date_trunc('month',a.purchase_date)+make_interval(months=>i)-interval '1 day')::date d,
     round(a.cost*i/(a.life_years*12),2)-round(a.cost*(i-1)/(a.life_years*12),2) v) m
   cross join lateral (values ('5800 مصروف الإهلاك',m.v,0::numeric),('1590 مجمع الإهلاك',0::numeric,m.v)) x(acc,dr,cr)) z where$q$);
 execute replace(pg_get_functiondef('public.fin_commission(text,numeric,date,date)'::regprocedure), $q$in ('4','5'))$q$, $q$in ('4','5') and r.account not like '5800%')$q$);
end $m$;
