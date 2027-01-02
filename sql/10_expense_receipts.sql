-- طُبّق على القاعدة الحية 2 يناير 2027
alter table public.expenses add column if not exists receipt_path text, add column if not exists receipt_name text;
