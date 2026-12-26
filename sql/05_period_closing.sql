-- إقفال وترحيل وترصيد الفترات المالية. إضافة فقط: لا يعدّل أي بيانات قائمة.
create table if not exists public.fin_periods(
  id bigserial primary key, date_from date not null, date_to date not null,
  basis text not null check (basis in ('check_in','invoice_date')), rate numeric not null,
  status text not null default 'closed' check (status in ('closed','reopened')),
  net_profit numeric not null default 0,
  closed_by uuid, closed_at timestamptz not null default now(),
  reopened_by uuid, reopened_at timestamptz, reopen_reason text,
  check (date_to >= date_from));
create table if not exists public.fin_lines(
  id bigserial primary key, period_id bigint not null references public.fin_periods(id),
  d date not null, account text not null, party text, debit numeric not null default 0,
  credit numeric not null default 0, ref text, memo text);
create index if not exists fin_lines_period_idx on public.fin_lines(period_id);
alter table public.fin_periods enable row level security;
alter table public.fin_lines enable row level security;
revoke all on public.fin_periods, public.fin_lines from anon, authenticated;

create or replace function public.fin_role() returns text language sql stable security definer set search_path=public as
$$ select role from profiles where id=auth.uid() and status='active' $$;
create or replace function public.fin_lock() returns date language sql stable security definer set search_path=public as
$$ select max(date_to) from fin_periods where status='closed' $$;

-- القيود المشتقة من العمليات (p_after < التاريخ <= p_to)
create or replace function public.fin_raw(p_basis text, p_after date, p_to date)
returns table(d date, account text, party text, debit numeric, credit numeric, ref text, memo text)
language sql stable security definer set search_path=public as $$
  with b as (select trim(client_name) c, invoice_number r, invoice_date idt,
      coalesce(case when p_basis='invoice_date' then invoice_date else check_in end, invoice_date) rd,
      coalesce(total,0) t, coalesce(discount,0) ds, coalesce(paid,0) pd from bookings),
  e as (select date dt, coalesce(total,0) a, coalesce(nullif(trim(category),''),'أخرى') cat, description ds from expenses),
  l(d,account,party,debit,credit,ref,memo) as (
    select rd,'1100 ذمم العملاء',c,t-ds,0,r,'فاتورة إقامة' from b
    union all select rd,'4900 الخصومات',null,ds,0,r,'خصم' from b where ds<>0
    union all select rd,'4000 إيرادات الإقامة',null,0,t,r,'فاتورة إقامة' from b
    union all select idt,'1000 البنك الأهلي',null,pd,0,r,'مدفوع عند الحجز' from b where pd<>0
    union all select idt,'1100 ذمم العملاء',c,0,pd,r,'مدفوع عند الحجز' from b where pd<>0
    union all select payment_date,'1000 البنك الأهلي',null,amount,0,null,'دفعة عميل' from client_payments
    union all select payment_date,'1100 ذمم العملاء',trim(client_name),0,amount,null,'دفعة عميل' from client_payments
    union all select dt,'5000 مصروف: '||cat,null,a,0,null,ds from e
    union all select dt,'1000 البنك الأهلي',null,0,a,null,ds from e
    union all select payment_date,'2100 حساب أبو زيد',null,amount,0,null,coalesce(description,'مسحوبات') from abuzaid_payments
    union all select payment_date,'1000 البنك الأهلي',null,0,amount,null,coalesce(description,'مسحوبات') from abuzaid_payments)
  select * from l where d is not null and (p_after is null or d>p_after) and d<=p_to
$$;

create or replace function public.fin_start(p_basis text) returns date language sql stable security definer set search_path=public as
$$ select coalesce(fin_lock()+1, (select min(d) from fin_raw(p_basis,null,'9999-12-31')), current_date) $$;

-- عمولة أبو زيد عن مدة: النسبة × (صافي الإيراد − المصروفات)، ولا تقل عن صفر
create or replace function public.fin_commission(p_basis text, p_rate numeric, a date, b date)
returns table(d date, account text, party text, debit numeric, credit numeric, ref text, memo text)
language sql stable security definer set search_path=public as $$
  with c as (select round(greatest(0, coalesce(sum(r.credit-r.debit),0))*p_rate/100,2) v
             from fin_raw(p_basis, a-1, b) r where left(r.account,1) in ('4','5'))
  select b, x.acc, null::text, x.dr, x.cr, null::text, 'عمولة أبو زيد '||a||' إلى '||b
  from c, lateral (values ('5900 عمولة أبو زيد', c.v, 0::numeric), ('2100 حساب أبو زيد', 0::numeric, c.v)) x(acc,dr,cr)
  where c.v>0 and b>=a
$$;

create or replace function public.fin_report(p_from date, p_to date, p_basis text default 'check_in', p_rate numeric default 20)
returns jsonb language plpgsql stable security definer set search_path=public as $$
declare v_lock date := fin_lock(); v_basis text := p_basis; v_start date; res jsonb;
begin
  if coalesce(fin_role(),'') not in ('admin','manager','accountant') then raise exception 'ليس لديك صلاحية على الحسابات'; end if;
  if p_from is null or p_to is null or p_to<p_from then raise exception 'حدد فترة صحيحة'; end if;
  select basis into v_basis from fin_periods where status='closed' order by date_to desc limit 1;
  v_basis := coalesce(v_basis, p_basis);
  if v_basis not in ('check_in','invoice_date') or p_rate not between 0 and 100 then raise exception 'إعدادات غير صحيحة'; end if;
  v_start := fin_start(v_basis);
  with l as (
    select f.d,f.account,f.party,f.debit,f.credit,f.ref,f.memo from fin_lines f join fin_periods p on p.id=f.period_id
      where p.status='closed' and f.d<=p_to
    union all select * from fin_raw(v_basis, v_lock, p_to)
    union all select * from fin_commission(v_basis, p_rate, v_start, least(p_from-1,p_to))
    union all select * from fin_commission(v_basis, p_rate, greatest(p_from,v_start), p_to)),
  -- أرصدة الإيراد والمصروف السابقة للفترة تُرحَّل إلى الأرباح المرحلة
  m as (select case when d<p_from and left(account,1) in ('4','5') then '3200 الأرباح المرحلة' else account end acc,
               party, d<p_from as prior, debit, credit from l)
  select jsonb_build_object(
    'accounts', (select coalesce(jsonb_agg(x order by x.account),'[]') from (
        select acc account, coalesce(sum(debit-credit) filter (where prior),0) opening,
          coalesce(sum(debit) filter (where not prior),0) debit, coalesce(sum(credit) filter (where not prior),0) credit,
          sum(debit-credit) closing from m group by acc) x),
    'parties', (select coalesce(jsonb_agg(x order by x.closing desc),'[]') from (
        select party, coalesce(sum(debit-credit) filter (where prior),0) opening,
          coalesce(sum(debit) filter (where not prior),0) debit, coalesce(sum(credit) filter (where not prior),0) credit,
          sum(debit-credit) closing from m where acc like '1100%' group by party) x
        where x.opening<>0 or x.debit<>0 or x.credit<>0),
    'lines', (select coalesce(jsonb_agg(l order by l.d, l.ref, l.memo),'[]') from l where l.d>=p_from),
    'periods', (select coalesce(jsonb_agg(p order by p.id desc),'[]') from fin_periods p),
    'warnings', (select coalesce(jsonb_agg(w),'[]') from (
        select 'الفاتورة '||invoice_number||': المدفوع + المتبقي لا يساوي الإجمالي بعد الخصم' w from bookings
          where abs(coalesce(total,0)-coalesce(discount,0)-coalesce(paid,0)-coalesce(remaining,0))>0.01
            and least(invoice_date,check_in)<=p_to and (v_lock is null or greatest(invoice_date,check_in)>v_lock)
        union all select 'مصروف بتاريخ مشتبه '||date||': '||description from expenses
          where date < created_at::date-90 and date<=p_to and (v_lock is null or date>v_lock)) s),
    'basis', v_basis, 'locked_to', v_lock, 'next_from', v_start, 'role', fin_role()) into res;
  return res;
end $$;

create or replace function public.fin_close(p_to date, p_basis text default 'check_in', p_rate numeric default 20)
returns bigint language plpgsql security definer set search_path=public as $$
declare v_lock date; v_basis text; v_start date; v_id bigint;
begin
  if coalesce(fin_role(),'') not in ('admin','accountant') then raise exception 'الإقفال للمدير أو المحاسب فقط'; end if;
  lock table bookings, expenses, client_payments, abuzaid_payments in share mode;
  lock table fin_periods in exclusive mode;
  v_lock := fin_lock();
  select basis into v_basis from fin_periods where status='closed' order by date_to desc limit 1;
  v_basis := coalesce(v_basis, p_basis); v_start := fin_start(v_basis);
  if p_rate is null or p_rate not between 0 and 100 then raise exception 'نسبة العمولة غير صحيحة'; end if;
  if p_to is null or p_to<v_start then raise exception 'تاريخ النهاية يجب ألا يسبق %', v_start; end if;
  if p_to >= (now() at time zone 'Asia/Riyadh')::date then raise exception 'لا يمكن إقفال اليوم أو تاريخ مستقبلي'; end if;
  insert into fin_periods(date_from,date_to,basis,rate,closed_by) values (v_start,p_to,v_basis,p_rate,auth.uid()) returning id into v_id;
  insert into fin_lines(period_id,d,account,party,debit,credit,ref,memo)
    select v_id,x.* from (select * from fin_raw(v_basis,v_lock,p_to)
      union all select * from fin_commission(v_basis,p_rate,v_start,p_to)) x;
  update fin_periods set net_profit=(select coalesce(sum(credit-debit),0) from fin_lines
    where period_id=v_id and left(account,1) in ('4','5')) where id=v_id;
  return v_id;
end $$;

create or replace function public.fin_reopen(p_id bigint, p_reason text) returns void
language plpgsql security definer set search_path=public as $$
begin
  if coalesce(fin_role(),'')<>'admin' then raise exception 'إعادة الفتح للمدير فقط'; end if;
  if coalesce(trim(p_reason),'')='' then raise exception 'اكتب سبب إعادة الفتح'; end if;
  lock table fin_periods in exclusive mode;
  if p_id is distinct from (select id from fin_periods where status='closed' order by date_to desc limit 1)
    then raise exception 'يُعاد فتح آخر فترة مقفلة فقط'; end if;
  update fin_periods set status='reopened', reopened_by=auth.uid(), reopened_at=now(), reopen_reason=p_reason where id=p_id;
end $$;

-- منع تعديل العمليات الداخلة في فترة مقفلة
create or replace function public.fin_guard() returns trigger language plpgsql security definer set search_path=public as $$
declare L date := fin_lock(); o jsonb; n jsonb; basis_col text; k text[]; dk text; blocked boolean := false;
begin
  if L is null then return coalesce(new,old); end if;
  if tg_op<>'INSERT' then o := to_jsonb(old); end if;
  if tg_op<>'DELETE' then n := to_jsonb(new); end if;
  if tg_table_name='bookings' then
    select basis into basis_col from fin_periods where status='closed' order by date_to desc limit 1;
    k := array['total','discount','client_name',basis_col];
    if tg_op<>'UPDATE' or exists(select 1 from unnest(k) c where o->c is distinct from n->c) then
      blocked := coalesce(coalesce(o->>basis_col,o->>'invoice_date')::date<=L,false)
              or coalesce(coalesce(n->>basis_col,n->>'invoice_date')::date<=L,false);
    end if;
    if tg_op<>'UPDATE' or exists(select 1 from unnest(array['paid','client_name','invoice_date']) c where o->c is distinct from n->c) then
      blocked := blocked or coalesce((o->>'invoice_date')::date<=L and (o->>'paid')::numeric<>0,false)
                         or coalesce((n->>'invoice_date')::date<=L and (n->>'paid')::numeric<>0,false);
    end if;
  else
    if tg_table_name='expenses' then dk:='date'; k:=array['date','total','category'];
    elsif tg_table_name='client_payments' then dk:='payment_date'; k:=array['payment_date','amount','client_name'];
    else dk:='payment_date'; k:=array['payment_date','amount']; end if;
    if tg_op<>'UPDATE' or exists(select 1 from unnest(k) c where o->c is distinct from n->c) then
      blocked := coalesce((o->>dk)::date<=L,false) or coalesce((n->>dk)::date<=L,false);
    end if;
  end if;
  if blocked then raise exception 'الفترة المالية مقفلة حتى %. لا يمكن إضافة أو تعديل أو حذف عملية داخلها', L; end if;
  return coalesce(new,old);
end $$;

do $$ declare t text; begin
  foreach t in array array['bookings','expenses','client_payments','abuzaid_payments'] loop
    execute format('drop trigger if exists fin_guard_trg on public.%I', t);
    execute format('create trigger fin_guard_trg before insert or update or delete on public.%I for each row execute function public.fin_guard()', t);
  end loop;
end $$;

revoke execute on function public.fin_role(), public.fin_lock(), public.fin_raw(text,date,date), public.fin_start(text),
  public.fin_commission(text,numeric,date,date), public.fin_guard(), public.fin_report(date,date,text,numeric),
  public.fin_close(date,text,numeric), public.fin_reopen(bigint,text) from public, anon, authenticated;
grant execute on function public.fin_report(date,date,text,numeric), public.fin_close(date,text,numeric), public.fin_reopen(bigint,text) to authenticated;
