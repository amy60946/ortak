-- Android bildirimi (kural migrations/20261214120000_push_without_expo.sql ile geldi): yalnız Android anahtarı olan kullanıcıda da
-- push-apns çağrılır; anahtarı olmayan kullanıcıda çağrılmaz; yalnız uygulama içi satır (push = false) çağırmaz.
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create schema if not exists net;
create table tst.push_calls (url text, body jsonb);
create or replace function net.http_post(url text, body jsonb, headers jsonb) returns bigint language plpgsql security definer as $$
begin insert into tst.push_calls values (url, body); return 1; end $$;
create or replace function tst.pushed(nid bigint) returns boolean language sql as $$
  select exists (select 1 from tst.push_calls where url like '%/functions/v1/push-apns' and (body ->> 'notification_id')::bigint = nid) $$;

insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Android ebeveyn"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, '{"nickname":"Anahtarsız"}'),
  ('00000000-0000-0000-0000-0000000000a3', false, '{"nickname":"iPhone ebeveyn"}');
insert into public.push_tokens (token, user_id, app, platform) values
  ('fcm-token-android-1', '00000000-0000-0000-0000-0000000000a1', 'parent', 'android'),
  ('apns-token-ios-0001', '00000000-0000-0000-0000-0000000000a3', 'parent', 'ios');

do $$
declare a bigint; b bigint; c bigint; d bigint;
begin
  insert into public.notifications (user_id, app, kind, title) values ('00000000-0000-0000-0000-0000000000a1', 'parent', 'deneme', 'Android') returning id into a;
  insert into public.notifications (user_id, app, kind, title) values ('00000000-0000-0000-0000-0000000000a2', 'parent', 'deneme', 'Anahtarsız') returning id into b;
  insert into public.notifications (user_id, app, kind, title) values ('00000000-0000-0000-0000-0000000000a3', 'parent', 'deneme', 'iPhone') returning id into c;
  insert into public.notifications (user_id, app, kind, title, push) values ('00000000-0000-0000-0000-0000000000a1', 'parent', 'deneme', 'Yalnız uygulama içi', false) returning id into d;
  perform tst.check(tst.pushed(a), 'yalnız Android anahtarı olan kullanıcıda push-apns çağrılır');
  perform tst.check(not tst.pushed(b), 'anahtarı olmayan kullanıcıda çağrılmaz');
  perform tst.check(tst.pushed(c), 'iPhone kullanıcısında eskisi gibi çağrılır');
  perform tst.check(not tst.pushed(d), 'yalnız uygulama içi satır çağırmaz');
end $$;
