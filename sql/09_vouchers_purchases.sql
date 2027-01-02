-- ============================================================
-- 09_vouchers_purchases.sql
-- سندات القبض والدفع + فواتير المشتريات ومرفقاتها + إعدادات النظام
-- ملاحظة: رقم 08 محجوز لملف 08_grants.sql الموجود، فهذا الملف رقمه 09.
-- لا يحذف ولا يعدّل أي بيانات موجودة. آمن للتشغيل أكثر من مرة.
-- الترتيب: يُطبَّق بعد 07_push.sql و08_grants.sql.
-- ============================================================

begin;

-- ------------------------------------------------------------
-- 1) سندات القبض والدفع
--    سند القبض = مبلغ دخل من العميل (يرتبط بدفعة في client_payments)
--    سند الدفع = مبلغ صادر (مصروف مدفوع لمورد/جهة)
-- ------------------------------------------------------------
create sequence if not exists public.payment_vouchers_receipt_seq;
create sequence if not exists public.payment_vouchers_payment_seq;

create table if not exists public.payment_vouchers (
    id                uuid primary key default gen_random_uuid(),
    voucher_number    text unique,
    voucher_type      text not null check (voucher_type in ('receipt','payment')),
    voucher_date      date not null default current_date,
    client_id         uuid,
    client_name       text not null,
    amount            numeric(14,2) not null check (amount > 0),
    payment_method    text default 'نقدي',
    description       text,
    notes             text,
    balance_before    numeric(14,2),
    balance_after     numeric(14,2),
    client_payment_id uuid,               -- ربط بدفعة client_payments (مصدر الحقيقة للمبلغ)
    created_by        uuid default auth.uid(),
    created_at        timestamptz not null default now()
);

comment on table public.payment_vouchers is 'سندات قبض ودفع؛ كل سند قبض مرتبط بدفعة في client_payments عبر client_payment_id';
comment on column public.payment_vouchers.balance_after is 'متبقي العميل بعد السند (متبقي الفواتير − إجمالي دفعاته، بحد أدنى صفر)';

-- رقم مسلسل لكل نوع على حدة: RC-2027-0001 لسند القبض، PV-2027-0001 لسند الدفع
create or replace function public.set_voucher_number() returns trigger
language plpgsql as $$
begin
    if new.voucher_number is null or btrim(new.voucher_number) = '' then
        if new.voucher_type = 'receipt' then
            new.voucher_number := 'RC-' || to_char(coalesce(new.voucher_date, current_date), 'YYYY') || '-' ||
                lpad(nextval('public.payment_vouchers_receipt_seq')::text, 4, '0');
        else
            new.voucher_number := 'PV-' || to_char(coalesce(new.voucher_date, current_date), 'YYYY') || '-' ||
                lpad(nextval('public.payment_vouchers_payment_seq')::text, 4, '0');
        end if;
    end if;
    return new;
end $$;

drop trigger if exists trg_voucher_number on public.payment_vouchers;
create trigger trg_voucher_number before insert on public.payment_vouchers
    for each row execute function public.set_voucher_number();

create index if not exists payment_vouchers_date_idx on public.payment_vouchers (voucher_date desc);
create index if not exists payment_vouchers_payment_idx on public.payment_vouchers (client_payment_id);

-- ------------------------------------------------------------
-- 2) فواتير المشتريات + مرفقاتها
--    كل فاتورة تُسجَّل أيضًا في expenses (expense_id) حتى تدخل
--    تقارير المصروفات والميزانية تلقائيًا بلا مصدرين للحقيقة.
-- ------------------------------------------------------------
create table if not exists public.purchase_invoices (
    id             uuid primary key default gen_random_uuid(),
    invoice_date   date not null default current_date,
    invoice_number text,
    category       text not null default 'أخرى' check (category in ('كهرباء','إيجار','مشتريات','أخرى')),
    supplier       text not null,
    amount         numeric(14,2) not null default 0 check (amount >= 0),
    tax_amount     numeric(14,2) not null default 0 check (tax_amount >= 0),
    total_amount   numeric(14,2) generated always as (amount + tax_amount) stored,
    notes          text,
    receipt_path   text,      -- مسار الملف داخل bucket receipts
    receipt_name   text,      -- اسم الملف الأصلي
    receipt_mime   text,
    expense_id     uuid,      -- صف expenses المقابل
    created_by     uuid default auth.uid(),
    created_at     timestamptz not null default now(),
    updated_at     timestamptz not null default now()
);

comment on table public.purchase_invoices is 'فواتير المشتريات ومستنداتها؛ تُسجَّل كذلك في expenses عبر expense_id';

create index if not exists purchase_invoices_date_idx on public.purchase_invoices (invoice_date desc);
create index if not exists purchase_invoices_supplier_idx on public.purchase_invoices (supplier);

-- ------------------------------------------------------------
-- 3) إعدادات النظام (مفتاح/قيمة)
-- ------------------------------------------------------------
create table if not exists public.app_settings (
    key        text primary key,
    value      text,
    updated_at timestamptz not null default now(),
    updated_by uuid default auth.uid()
);

comment on table public.app_settings is 'إعدادات تشغيلية؛ allow_save_without_receipt = true|false';

insert into public.app_settings (key, value)
values ('allow_save_without_receipt', 'true')
on conflict (key) do nothing;

-- ------------------------------------------------------------
-- 4) RLS: نفس نمط باقي الجداول — المستخدم النشط فقط
-- ------------------------------------------------------------
alter table public.payment_vouchers enable row level security;
alter table public.purchase_invoices enable row level security;
alter table public.app_settings enable row level security;

revoke all on public.payment_vouchers from anon;
revoke all on public.purchase_invoices from anon;
revoke all on public.app_settings from anon;

drop policy if exists payment_vouchers_read on public.payment_vouchers;
create policy payment_vouchers_read on public.payment_vouchers for select to authenticated
    using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'));

drop policy if exists payment_vouchers_write on public.payment_vouchers;
create policy payment_vouchers_write on public.payment_vouchers for insert to authenticated
    with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'
                        and p.role in ('admin','manager','accountant','receptionist')));

drop policy if exists payment_vouchers_update on public.payment_vouchers;
create policy payment_vouchers_update on public.payment_vouchers for update to authenticated
    using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'
                   and p.role in ('admin','manager','accountant')))
    with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'
                        and p.role in ('admin','manager','accountant')));

drop policy if exists payment_vouchers_delete on public.payment_vouchers;
create policy payment_vouchers_delete on public.payment_vouchers for delete to authenticated
    using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'
                   and p.role in ('admin','manager')));

drop policy if exists purchase_invoices_read on public.purchase_invoices;
create policy purchase_invoices_read on public.purchase_invoices for select to authenticated
    using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'));

drop policy if exists purchase_invoices_write on public.purchase_invoices;
create policy purchase_invoices_write on public.purchase_invoices for insert to authenticated
    with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'
                        and p.role in ('admin','manager','accountant')));

drop policy if exists purchase_invoices_update on public.purchase_invoices;
create policy purchase_invoices_update on public.purchase_invoices for update to authenticated
    using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'
                   and p.role in ('admin','manager','accountant')))
    with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'
                        and p.role in ('admin','manager','accountant')));

drop policy if exists purchase_invoices_delete on public.purchase_invoices;
create policy purchase_invoices_delete on public.purchase_invoices for delete to authenticated
    using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'
                   and p.role in ('admin','manager')));

drop policy if exists app_settings_read on public.app_settings;
create policy app_settings_read on public.app_settings for select to authenticated
    using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'));

drop policy if exists app_settings_admin_write on public.app_settings;
create policy app_settings_admin_write on public.app_settings for all to authenticated
    using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active' and p.role = 'admin'))
    with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active' and p.role = 'admin'));

-- الصلاحيات (نفس نمط 08_grants.sql)
grant select, insert, update, delete on public.payment_vouchers, public.purchase_invoices, public.app_settings to authenticated;
grant usage, select on sequence public.payment_vouchers_receipt_seq, public.payment_vouchers_payment_seq to authenticated;

-- ------------------------------------------------------------
-- 5) Storage: bucket receipts (خاص) + سياسات
--    ملفات المستندات: صور أو PDF حتى 10 ميجابايت
-- ------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('receipts', 'receipts', false, 10485760,
        array['image/jpeg','image/png','image/webp','image/heic','application/pdf'])
on conflict (id) do update
    set public = false,
        file_size_limit = 10485760,
        allowed_mime_types = array['image/jpeg','image/png','image/webp','image/heic','application/pdf'];

drop policy if exists receipts_read on storage.objects;
create policy receipts_read on storage.objects for select to authenticated
    using (bucket_id = 'receipts'
           and exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'));

drop policy if exists receipts_insert on storage.objects;
create policy receipts_insert on storage.objects for insert to authenticated
    with check (bucket_id = 'receipts'
           and exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'));

drop policy if exists receipts_update on storage.objects;
create policy receipts_update on storage.objects for update to authenticated
    using (bucket_id = 'receipts'
           and exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'))
    with check (bucket_id = 'receipts'
           and exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'));

drop policy if exists receipts_delete on storage.objects;
create policy receipts_delete on storage.objects for delete to authenticated
    using (bucket_id = 'receipts'
           and exists (select 1 from public.profiles p where p.id = auth.uid() and p.status = 'active'
                       and p.role in ('admin','manager','accountant')));

commit;
