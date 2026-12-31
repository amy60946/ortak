-- Bildirim denetimi (migrations/20261227090000_notification_recipients.sql): çocuğa yalnız olumlu haber, kapanmış oturuma gönderim yok,
-- her olayda alıcı kümesi tam olarak beklenen kişiler.
\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.as_user(u uuid, sid uuid default null) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
  perform set_config('request.jwt.claims', case when sid is null then '' else json_build_object('sub', u, 'session_id', sid)::text end, false);
end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.u(n text) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(n, 12, '0'))::uuid $$;
grant usage on schema tst to authenticated, anon;
grant execute on all functions in schema tst to authenticated, anon;

-- Gönderim çağrıları kaydedilir (canlıda pg_net → push-apns)
create schema if not exists net;
create table tst.calls (id bigserial primary key, notification_id bigint);
create or replace function net.http_post(url text, body jsonb, headers jsonb) returns bigint language plpgsql security definer as $$
begin insert into tst.calls (notification_id) values ((body ->> 'notification_id')::bigint); return 1; end $$;
-- Son bakıştan beri telefona gönderilenler: "tür:kişi" kümesi
create table tst.seen (id bigint); insert into tst.seen values (0);
create or replace function tst.sent() returns text language plpgsql security definer as $$
declare r text;
begin
  select coalesce(string_agg(n.kind || ':' || ltrim(right(n.user_id::text, 12), '0'), ' ' order by n.kind, n.user_id), '') into r
    from tst.calls c join public.notifications n on n.id = c.notification_id where c.id > (select id from tst.seen);
  update tst.seen set id = coalesce((select max(id) from tst.calls), 0);
  return r;
end $$;
grant execute on all functions in schema tst to authenticated;

-- a1, a2 aynı ailenin ebeveynleri; b1 başka aile; c1 çocuğun cihazı, c2 kardeşin cihazı
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  (tst.u('a1'), false, '{"nickname":"Anne"}'), (tst.u('a2'), false, '{"nickname":"Baba"}'), (tst.u('b1'), false, '{"nickname":"Komşu"}'),
  (tst.u('c1'), true, '{}'), (tst.u('c2'), true, '{}');
update public.profiles set family_id = (select family_id from public.profiles where id = tst.u('a1')) where id = tst.u('a2');
insert into public.children (id, family_id, name, avatar)
  select x.id, p.family_id, x.name, 'kedi' from public.profiles p, (values (tst.u('c001'), 'Nazlı'), (tst.u('c002'), 'Ali')) x(id, name) where p.id = tst.u('a1');
update public.children set user_id = tst.u('c1') where id = tst.u('c001');
update public.children set user_id = tst.u('c2') where id = tst.u('c002');

-- Oturumlar (Supabase auth.sessions): a1 iki telefonda açık
create table if not exists auth.sessions (id uuid primary key, user_id uuid not null, created_at timestamptz not null default now(), updated_at timestamptz);
insert into auth.sessions (id, user_id) values (tst.u('5a11'), tst.u('a1')), (tst.u('5a12'), tst.u('a1')), (tst.u('5a21'), tst.u('a2')),
  (tst.u('5b11'), tst.u('b1')), (tst.u('5c11'), tst.u('c1')), (tst.u('5c21'), tst.u('c2'));

set role authenticated;
select tst.as_user(tst.u('a1'), tst.u('5a11')); select public.register_push_token('anahtar-a1-yeni', 'parent');
select tst.as_user(tst.u('a1'), tst.u('5a12')); select public.register_push_token('anahtar-a1-eski', 'parent');
select tst.as_user(tst.u('a2'), tst.u('5a21')); select public.register_push_token('anahtar-a2', 'parent', 'android');
select tst.as_user(tst.u('b1'), tst.u('5b11')); select public.register_push_token('anahtar-b1', 'parent');
select tst.as_user(tst.u('c1'), tst.u('5c11')); select public.register_push_token('anahtar-c1', 'child');
select tst.as_user(tst.u('c2'), tst.u('5c21')); select public.register_push_token('anahtar-c2', 'child');
reset role;
select tst.check((select count(*) from public.push_tokens where session_id is not null) = 6, 'anahtar oturumuyla kaydedilir');
update tst.seen set id = coalesce((select max(id) from tst.calls), 0);

-- ---- 1. Alıcı kümesi ve çocuğun tür süzgeci ----
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, requires_review)
  select x.id, p.family_id, x.t, (now() at time zone 'Europe/Istanbul')::date - 1, true, 'daily', true
    from public.profiles p, (values (tst.u('f1'), 'Kitap oku'), (tst.u('f2'), 'Masa kur')) x(id, t) where p.id = tst.u('a1');
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins)
  select t.id, tst.u('c001'), t.family_id, 'easy', 5 from public.tasks t where t.id in (tst.u('f1'), tst.u('f2'));
select tst.check(tst.sent() = 'task_assigned:c1 task_assigned:c1', 'yeni macera yalnız o çocuğun telefonuna gider (kardeşe değil)');

create or replace function tst.today() returns date language sql stable as $$ select (now() at time zone 'Europe/Istanbul')::date $$;
grant execute on function tst.today() to authenticated;
set role authenticated;
select tst.as_user(tst.u('c1'), tst.u('5c11'));
select public.child_set_status(tst.u('f1'), tst.today(), 'pending');
select tst.check(tst.sent() = 'task_done:a1 task_done:a2', 'tekli adım iki ebeveyne gider; başka aileye, çocuğa ve kardeşe gitmez');
select tst.as_user(tst.u('a1'), tst.u('5a11'));
select public.review_completion(tst.u('f1'), tst.u('c001'), tst.today(), 'retry', 'Son sayfa kaldı');
select tst.check(tst.sent() = '', '"tekrar dene" çocuğun telefonuna gitmez');
select tst.as_user(tst.u('c1'), tst.u('5c11'));
select tst.check((select count(*) from public.notifications where kind = 'task_retry' and not push) = 1, '"tekrar dene" oyunda görünür');
select public.child_set_status(tst.u('f1'), tst.today(), 'pending');
select tst.sent();
select tst.as_user(tst.u('a1'), tst.u('5a11'));
select public.review_completion(tst.u('f1'), tst.u('c001'), tst.today(), 'approved', '');
select tst.check(tst.sent() = 'task_approved:c1', 'onay çocuğun telefonuna gider, onaylayana gitmez');
reset role;

do $$
declare k record;
begin
  for k in select * from (values ('task_assigned', '{}', true), ('task_approved', '{}', true), ('reward_given', '{}', true),
      ('task_reminder', '{}', true), ('reward_decided', '{"approved":true}', true), ('reward_decided', '{"approved":false}', false),
      ('task_rejected', '{}', false), ('task_retry', '{}', false), ('stones_deducted', '{}', false), ('message', '{}', false),
      ('gift', '{}', false), ('admin_message', '{}', false), ('ileride_eklenen_tur', '{}', false)) x(kind, data, push)
  loop
    perform tst.sent();
    perform public.notify(tst.u('c2'), 'child', k.kind, 'Deneme', '', k.data::jsonb);
    perform tst.check((tst.sent() = k.kind || ':c2') = k.push, format('çocuk · %s %s → telefona %s', k.kind, k.data, case when k.push then 'gider' else 'gitmez' end));
  end loop;
  perform public.notify(tst.u('b1'), 'parent', 'message', 'Deneme', '');
  perform tst.check(tst.sent() = 'message:b1', 'süzgeç yalnız çocuk içindir');
end $$;

-- ---- 2. Kapanmış oturum ----
select tst.as_user(null);   -- sunucu olayı: işlemi yapan kişi yok
delete from auth.sessions where id = tst.u('5a12');   -- öteki telefonda çıkış yapıldı / şifre değişti
select public.notify(tst.u('a1'), 'parent', 'parent_joined', 'Deneme', '');
select tst.check((select string_agg(token, ',') from public.push_tokens where user_id = tst.u('a1')) = 'anahtar-a1-yeni', 'oturumu kapanan telefonun anahtarı gönderimden önce silinir, açık telefon kalır');
select tst.check(tst.sent() = 'parent_joined:a1', 'açık telefona bildirim gider');
delete from auth.sessions where user_id = tst.u('a1');
select public.notify(tst.u('a1'), 'parent', 'parent_joined', 'Deneme 2', '');
select tst.check(tst.sent() = '', 'hiç açık oturum kalmadıysa gönderim çağrısı yapılmaz');
select tst.check((select count(*) from public.notifications where user_id = tst.u('a1') and title = 'Deneme 2') = 1, 'bildirim uygulama içi listede durur');

-- Oturumu bilinmeyen kayıt (eski sunucu, jetonda session_id yok) silinmez
set role authenticated;
select tst.as_user(tst.u('a1')); select public.register_push_token('anahtar-oturumsuz', 'parent');
select tst.as_user(tst.u('a1'), tst.u('9999')); select public.register_push_token('anahtar-gorulmeyen', 'parent');
reset role; select tst.as_user(null);
select tst.check((select count(*) from public.push_tokens where user_id = tst.u('a1') and session_id is null) = 2, 'sunucuda görülmeyen oturum yazılmaz');
select public.notify(tst.u('a1'), 'parent', 'parent_joined', 'Deneme 3', '');
select tst.check(tst.sent() = 'parent_joined:a1', 'oturumu bilinmeyen anahtar silinmez');

-- Oturum tablosu okunamazsa (boş görünürse) hiçbir anahtar silinmez
delete from auth.sessions;
select public.notify(tst.u('a2'), 'parent', 'parent_joined', 'Deneme 4', '');
select tst.check(tst.sent() = 'parent_joined:a2', 'oturumlar okunamıyorsa anahtar silinmez');

-- Aynı telefonda başka hesap: anahtar yeni hesaba geçer, eski hesabın haberi gitmez
insert into auth.sessions (id, user_id) values (tst.u('5b11'), tst.u('b1'));
set role authenticated;
select tst.as_user(tst.u('b1'), tst.u('5b11')); select public.register_push_token('anahtar-a2', 'parent');
reset role; select tst.as_user(null);
select public.notify(tst.u('a2'), 'parent', 'parent_joined', 'Deneme 5', '');
select tst.check(tst.sent() = '', 'telefon başka hesaba geçince eski hesabın haberi oraya gitmez');

set role anon;
do $$ begin
  begin perform public.push_tokens_prune(tst.u('a1')); exception when insufficient_privilege then return; end;
  raise exception 'TEST BAŞARISIZ: anon push_tokens_prune çağırabildi';
end $$;
reset role; select tst.as_user(null);
