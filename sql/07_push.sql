create extension if not exists pg_net;
create table public.push_config(id int primary key check(id=1), secret text not null default gen_random_uuid()::text, public_key text, private_key text);
insert into public.push_config(id) values(1);
create table public.push_subscriptions(endpoint text primary key check(endpoint like 'https://%'), user_id uuid not null, p256dh text not null, auth text not null, created_at timestamptz default now());
alter table public.push_config enable row level security;
alter table public.push_subscriptions enable row level security;
revoke all on public.push_config, public.push_subscriptions from anon, authenticated;
create function public.push_public_key() returns text language sql stable security definer set search_path=public as $$ select public_key from push_config where id=1 $$;
create function public.push_save(p_endpoint text,p_p256dh text,p_auth text) returns void language plpgsql security definer set search_path=public as $$
begin
 if not exists(select 1 from profiles where id=auth.uid() and status='active') then raise exception 'غير مصرح'; end if;
 insert into push_subscriptions(endpoint,user_id,p256dh,auth) values(p_endpoint,auth.uid(),p_p256dh,p_auth)
 on conflict(endpoint) do update set user_id=auth.uid(), p256dh=p_p256dh, auth=p_auth;
end $$;
revoke execute on function public.push_public_key(), public.push_save(text,text,text) from public, anon;
grant execute on function public.push_public_key(), public.push_save(text,text,text) to authenticated;
create function public.push_notify() returns trigger language plpgsql security definer set search_path=public as $$
declare msg jsonb;
begin
 begin
  if tg_table_name='bookings' then msg := jsonb_build_object('title','حجز جديد','body',concat_ws(' | ',new.client_name,'الدخول '||new.check_in),'url','bookings.html');
  else msg := jsonb_build_object('title','طلب حجز من الموقع','body',concat_ws(' | ',new.guest_name,new.unit_name,'الدخول '||new.check_in),'url','website-requests.html'); end if;
  perform net.http_post(url:='https://zwuvcblrrrriuylajvba.supabase.co/functions/v1/send-push', body:=msg,
    headers:=jsonb_build_object('Content-Type','application/json','x-push-secret',(select secret from push_config where id=1)));
 exception when others then raise warning 'push: %', sqlerrm;  -- لا يتعطل الحجز بسبب الإشعار
 end;
 return new;
end $$;
revoke execute on function public.push_notify() from public, anon, authenticated;
create trigger push_new_booking after insert on public.bookings for each row execute function public.push_notify();
create trigger push_new_request after insert on public.website_requests for each row execute function public.push_notify();
grant select, update on public.push_config to service_role; grant select, delete on public.push_subscriptions to service_role; grant select on public.profiles to service_role;
