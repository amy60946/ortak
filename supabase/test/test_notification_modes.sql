-- Bildirim ayarları (migrations/20261226120000_notification_modes.sql): rutinler ve tek adımlar için her biri / günde tek / gönderme; "Tekrar dene" düzeltmesi.
\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create table if not exists tst.kv (k text primary key, v text);
create or replace function tst.v(key text) returns text language sql as $$ select v from tst.kv where k = key $$;
-- çocuğun işareti (n: adım, c: çocuk)
create or replace function tst.mark(c integer, n integer, s text, d date default public.tr_today()) returns void language plpgsql as $$
begin
  perform tst.as_user(('00000000-0000-0000-0000-0000000000c' || c)::uuid);
  perform public.child_set_status(('00000000-0000-0000-0000-000000007a0' || n)::uuid, d, s);
end $$;
-- telefona giden / listedeki satırlar
create or replace function tst.n(c integer, k text, p boolean default null) returns integer language sql security definer as $$
  select count(*)::integer from public.notifications where app = 'parent' and kind = k
     and child_id = ('00000000-0000-0000-0000-00000000c00' || c)::uuid and (p is null or push = p) $$;
create or replace function tst.last(c integer, k text) returns public.notifications language sql security definer as $$
  select * from public.notifications where app = 'parent' and kind = k
     and child_id = ('00000000-0000-0000-0000-00000000c00' || c)::uuid order by id desc limit 1 $$;
grant usage on schema tst to anon, authenticated, service_role;
grant all on tst.kv to authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;

insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, '{"nickname":"Baba"}'),
  ('00000000-0000-0000-0000-0000000000c1', true, '{}'),
  ('00000000-0000-0000-0000-0000000000c2', true, '{}'),
  ('00000000-0000-0000-0000-0000000000c3', true, '{}'),
  ('00000000-0000-0000-0000-0000000000c4', true, '{}');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check((public.parent_notification_prefs() ->> 'step_done')::boolean, '0: adım bildirimi varsayılan açık');
insert into public.children (id, family_id, name, avatar)
  select ('00000000-0000-0000-0000-00000000c00' || i)::uuid, public.my_family_id(), n, 'kedi'
    from (values (1, 'Nazlı'), (2, 'Efe'), (3, 'Ada'), (4, 'Can')) v(i, n);
-- 1–5 "Okul dönüşü" rutini, 6–7 "Uyku" rutini, 8–9 tek adım
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, repeat_days, requires_review, routine_id, routine_title, routine_position)
  select ('00000000-0000-0000-0000-000000007a0' || i)::uuid, public.my_family_id(), 'Adım ' || i, public.tr_today() - 3, true, 'daily', '{}', true,
         case when i <= 5 then '00000000-0000-0000-0000-00000000e001'::uuid when i <= 7 then '00000000-0000-0000-0000-00000000e002'::uuid end,
         case when i <= 5 then 'Okul dönüşü' when i <= 7 then 'Uyku' end, case when i <= 7 then i end
    from generate_series(1, 9) i;
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins)
  select t.id, c.id, public.my_family_id(), 'easy', 5 from public.tasks t, public.children c;
insert into tst.kv select 'k' || i, (select code from public.create_invite_code('child', ('00000000-0000-0000-0000-00000000c00' || i)::uuid))
  from generate_series(1, 4) i;
do $$ begin
  for i in 1..4 loop
    perform tst.as_user(('00000000-0000-0000-0000-0000000000c' || i)::uuid);
    perform public.redeem_child_code(tst.v('k' || i));
  end loop;
end $$;

-- ---------------------------------------------------------------------
-- yardımcılar: tek ebeveynin satırları, seçim, "Tekrar dene"
reset role;
create or replace function tst.pn(u text, c integer, k text, p boolean default null) returns integer language sql security definer as $$
  select count(*)::integer from public.notifications where user_id = ('00000000-0000-0000-0000-0000000000' || u)::uuid and app = 'parent' and kind = k
     and child_id = ('00000000-0000-0000-0000-00000000c00' || c)::uuid and (p is null or push = p) $$;
create or replace function tst.pushes(u text, c integer) returns integer language sql security definer as $$
  select count(*)::integer from public.notifications where user_id = ('00000000-0000-0000-0000-0000000000' || u)::uuid and app = 'parent' and push and kind <> 'device_linked'
     and child_id = ('00000000-0000-0000-0000-00000000c00' || c)::uuid $$;
create or replace function tst.pl(u text, c integer, k text) returns public.notifications language sql security definer as $$
  select * from public.notifications where user_id = ('00000000-0000-0000-0000-0000000000' || u)::uuid and app = 'parent' and kind = k
     and child_id = ('00000000-0000-0000-0000-00000000c00' || c)::uuid order by id desc limit 1 $$;
create or replace function tst.mode(u text, rm text, sm text) returns void language plpgsql as $$
begin
  perform tst.as_user(('00000000-0000-0000-0000-0000000000' || u)::uuid);
  perform public.parent_notification_mode_set('routine_mode', rm);
  perform public.parent_notification_mode_set('step_mode', sm);
end $$;
create or replace function tst.again(c integer, n integer) returns void language plpgsql as $$
begin
  perform tst.as_user('00000000-0000-0000-0000-0000000000a1');
  perform public.review_completion(('00000000-0000-0000-0000-000000007a0' || n)::uuid, ('00000000-0000-0000-0000-00000000c00' || c)::uuid, public.tr_today(), 'retry', null);
end $$;
create or replace function tst.at(t time) returns timestamptz language sql as $$ select (public.tr_today() + t) at time zone 'Europe/Istanbul' $$;
grant execute on all functions in schema tst to anon, authenticated, service_role;
-- Baba aynı aileye geçer
update public.profiles set family_id = (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1')
 where id = '00000000-0000-0000-0000-0000000000a2';
set role authenticated;

-- 1. Varsayılan bugünkü düzen; eski sürümün anahtarı iki seçimi birlikte yönetir
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(public.parent_notification_prefs()::jsonb @> '{"step_done": true, "routine_mode": "each", "step_mode": "each"}', '1: varsayılan her rutin ve hemen');
select tst.check(public.parent_notification_prefs_set('step_done', false)::jsonb @> '{"step_done": false, "routine_mode": "off", "step_mode": "off"}', '1: eski anahtar kapatınca ikisi kapanır');
select tst.check(public.parent_notification_prefs_set('step_done', true)::jsonb @> '{"step_done": true, "routine_mode": "each", "step_mode": "each"}', '1: açınca bugünkü düzen');
select tst.check(public.parent_notification_mode_set('routine_mode', 'day')::jsonb @> '{"step_done": true, "routine_mode": "day", "step_mode": "each"}', '1: seçim kaydedilir');
select tst.check(public.parent_notification_prefs_set('step_done', true)::jsonb @> '{"routine_mode": "day"}', '1: eski anahtarı açmak "günde tek"i bozmaz');
select tst.check(public.parent_notification_prefs_set('tips', true)::jsonb @> '{"routine_mode": "day", "step_mode": "each"}', '1: öteki anahtarlar seçime dokunmaz');
select tst.check(public.parent_notification_mode_set('routine_mode', 'off')::jsonb @> '{"step_done": true}'
             and public.parent_notification_mode_set('step_mode', 'off')::jsonb @> '{"step_done": false}', '1: ikisi kapanınca eski anahtar kapalı görünür');
do $$ begin
  perform public.parent_notification_mode_set('step_mode', 'week'); raise exception 'TEST BAŞARISIZ: 1: geçersiz seçim kabul edildi';
exception when sqlstate '22023' then raise notice 'ok: 1: geçersiz seçim reddedilir'; end $$;
do $$ begin
  perform public.parent_notification_mode_set('day_complete', 'day'); raise exception 'TEST BAŞARISIZ: 1: geçersiz anahtar kabul edildi';
exception when sqlstate '22023' then raise notice 'ok: 1: geçersiz anahtar reddedilir'; end $$;
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
do $$ begin
  perform public.parent_notification_mode_set('step_mode', 'off'); raise exception 'TEST BAŞARISIZ: 1: çocuk ayar değiştirdi';
exception when insufficient_privilege then raise notice 'ok: 1: çocuk hesabı değiştiremez'; end $$;

-- 2. Anne varsayılan, Baba günde tek. Nazlı (c1): gün biterse Baba'ya yalnız gün özeti
select tst.mode('a1', 'each', 'each');
select tst.mode('a2', 'day', 'day');
select tst.mark(1, 8, 'pending');
select tst.mark(1, i, 'pending') from generate_series(1, 5) i;
select tst.check(tst.pn('a1', 1, 'task_done', true) = 1 and tst.pn('a1', 1, 'routine_done', true) = 1, '2: Anne''ye adım ve rutin bugünkü gibi');
select tst.check(tst.pushes('a2', 1) = 0 and tst.pn('a2', 1, 'routine_done') = 1 and tst.pn('a2', 1, 'task_done') = 6, '2: Baba''nın telefonu susar, listede hepsi var');
select tst.mark(1, 9, 'declined');
select tst.mark(1, 6, 'pending');
select tst.mark(1, 7, 'pending');
select tst.check(tst.pushes('a2', 1) = 1 and tst.pn('a2', 1, 'day_complete', true) = 1, '2: gün bitince Baba''ya tek bildirim');
select tst.check(tst.pushes('a1', 1) = 4 and tst.pn('a1', 1, 'day_complete', true) = 1, '2: Anne: 2 tek adım, 1 rutin, 1 gün özeti');

-- 3. "Tekrar dene" rutini bitirir. Efe (c2): 1–4 yapıldı, 1 için "Tekrar dene", 5 yapıldı, sonra 1 yeniden
select tst.mark(2, i, 'pending') from generate_series(1, 4) i;
select tst.again(2, 1);
select tst.mark(2, 5, 'pending');
select tst.check(tst.pn('a1', 2, 'routine_done') = 0, '3: tekrar denenecek adım varken rutin bitmedi');
select tst.mark(2, 1, 'pending');
select tst.check(tst.pushes('a1', 2) = 1 and tst.pn('a1', 2, 'retry_done', true) = 1, '3: tek işaret, tek bildirim');
select tst.check((tst.pl('a1', 2, 'retry_done')).body = 'Onayını bekliyor. Rutin de bitti: Okul dönüşü.', '3: rutinin bittiği yazar: ' || (tst.pl('a1', 2, 'retry_done')).body);
select tst.check(tst.pn('a1', 2, 'routine_done', false) = 1, '3: rutin bildirimi listede');
select tst.again(2, 2);
select tst.mark(2, 2, 'pending');
select tst.check((tst.pl('a1', 2, 'retry_done')).body = 'Onayını bekliyor.' and tst.pn('a1', 2, 'routine_done') = 1, '3: bitmiş rutin ikinci kez yazılmaz');
select tst.check(tst.pushes('a2', 2) = 2 and tst.pn('a2', 2, 'retry_done', true) = 2, '3: "bir daha denedi" kendi anahtarına bağlı');

-- 4. "Bir daha denedi" kapalıysa rutin bildirimi telefona gider. Ada (c3)
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.parent_notification_prefs_set('retry_done', false);
select tst.mark(3, 6, 'pending');
select tst.again(3, 6);
select tst.mark(3, 7, 'pending');
select tst.mark(3, 6, 'pending');
select tst.check(tst.pushes('a1', 3) = 1 and tst.pn('a1', 3, 'routine_done', true) = 1, '4: rutin bildirimi gider');
-- günün son yanıtı "Tekrar dene"den
select tst.mark(3, i, 'pending') from generate_series(1, 5) i;
select tst.mark(3, 8, 'pending');
select tst.again(3, 8);
select tst.mark(3, 9, 'pending');
select tst.check(tst.pn('a1', 3, 'day_complete') = 0, '4: tekrar denenecek adım varken gün bitmedi');
select tst.mark(3, 8, 'pending');
select tst.check(tst.pn('a1', 3, 'day_complete', true) = 1, '4: gün özeti gider ("bir daha denedi" kapalı)');
select tst.check(tst.pn('a2', 3, 'day_complete', true) = 1 and (tst.pl('a2', 3, 'retry_done')).push = false
             and (tst.pl('a2', 3, 'retry_done')).body = 'Onayını bekliyor. Bugünün adımları da bitti.', '4: günde tek: özet gider, aynı işaretin öteki bildirimi listede');

-- 5. Akşam. Can (c4): rutin 1'den 2 Yaptım 1 Yapamam, tek adım 8 yapıldı. Efe (c2) rutin 1'i bitirdi, ötekilere başlamadı
select tst.mark(4, 1, 'pending');
select tst.mark(4, 2, 'pending');
select tst.mark(4, 3, 'declined');
select tst.mark(4, 8, 'pending');
reset role;
select tst.as_user(null);
update public.completion_events set at = tst.at('19:00') where actor = 'child';
select tst.check(public.routine_left_run(tst.at('21:20')) = 0, '5: 21.30''dan önce gitmez');
select tst.check(public.routine_left_run(tst.at('21:30')) = 2, '5: Efe ve Can');
select tst.check(tst.pn('a1', 4, 'routine_left', true) = 1 and tst.pn('a1', 4, 'day_complete') = 0, '5: Anne''ye bugünkü yarım rutin özeti');
select tst.check(tst.pn('a2', 4, 'routine_left') = 0 and tst.pushes('a2', 4) = 1, '5: Baba''ya tek bildirim');
select tst.check((tst.pl('a2', 4, 'day_complete')).title = 'Can için günün özeti', '5: başlık ' || (tst.pl('a2', 4, 'day_complete')).title);
select tst.check((tst.pl('a2', 4, 'day_complete')).body = '3 adım yapıldı, 1 adım yapılamadı, 5 adım yanıtsız. Onayını bekleyen 3 adım var.', '5: gövde ' || (tst.pl('a2', 4, 'day_complete')).body);
select tst.check((tst.pl('a2', 2, 'day_complete')).body = '5 adım yapıldı, 4 adım yanıtsız. Onayını bekleyen 5 adım var.' and tst.pn('a1', 2, 'routine_left') = 0, '5: biten rutin Baba''nın özetinde sayılır');
select tst.check(tst.pn('a2', 1, 'day_complete') = 1 and tst.pn('a2', 3, 'day_complete') = 1, '5: günü biten çocuk için akşam özeti yok');
select tst.check(public.routine_left_run(tst.at('22:20')) = 0, '5: günde bir kez');
-- sonradan bitirirse: Baba'ya ikinci bildirim yok, listede var; Anne'ye gün özeti gider
set role authenticated;
select tst.mark(4, i, 'pending') from generate_series(4, 7) i;
select tst.mark(4, 9, 'pending');
select tst.check(tst.pushes('a2', 4) = 1 and tst.pn('a2', 4, 'day_complete', false) = 1, '5: günde tek sözü tutulur');
select tst.check(tst.pn('a1', 4, 'day_complete', true) = 1, '5: Anne''nin gün özeti gider');

-- 6. Karışık seçimler (akşam). Can'ın işaretleri silinir, yeniden başlar
reset role;
select tst.as_user(null);
delete from public.completions where child_id = '00000000-0000-0000-0000-00000000c004';
delete from public.completion_events where child_id = '00000000-0000-0000-0000-00000000c004';
delete from public.notifications where child_id = '00000000-0000-0000-0000-00000000c004';
update public.children set day_complete_on = null where id = '00000000-0000-0000-0000-00000000c004';
set role authenticated;
select tst.mode('a1', 'each', 'day');   -- rutinler her biri, tek adımlar günde tek
select tst.mode('a2', 'off', 'day');    -- rutinler kapalı
select tst.mark(4, i, 'pending') from generate_series(1, 5) i;   -- rutin 1 bitti
select tst.mark(4, 6, 'pending');                                -- rutin 2 yarım
select tst.mark(4, 8, 'pending');                                -- tek adımlardan biri
select tst.check(tst.pushes('a1', 4) = 1 and tst.pn('a1', 4, 'routine_done', true) = 1 and tst.pushes('a2', 4) = 0, '6: gündüz yalnız rutin, yalnız Anne''ye');
reset role;
select tst.as_user(null);
update public.completion_events set at = tst.at('19:00') where actor = 'child';
select tst.check(public.routine_left_run(tst.at('21:40')) = 1, '6: akşam çalıştı');
select tst.check(tst.pushes('a1', 4) = 2 and tst.pn('a1', 4, 'routine_left') = 0
             and (tst.pl('a1', 4, 'day_complete')).body = '2 adım yapıldı, 2 adım yanıtsız. Onayını bekleyen 2 adım var.', '6: yarım rutin ve tek adımlar tek özette: ' || (tst.pl('a1', 4, 'day_complete')).body);
select tst.check(tst.pushes('a2', 4) = 1 and tst.pn('a2', 4, 'routine_left', false) = 1
             and (tst.pl('a2', 4, 'day_complete')).body = '1 adım yapıldı, 1 adım yanıtsız. Onayını bekleyen 1 adım var.', '6: rutinleri kapatana yalnız tek adımların özeti');

-- 7. Gün özeti anahtarı kapalıyken: "günde tek" yine gider; "gönderme" seçene hiçbiri gitmez
delete from public.completions where child_id = '00000000-0000-0000-0000-00000000c004';
delete from public.completion_events where child_id = '00000000-0000-0000-0000-00000000c004';
delete from public.notifications where child_id = '00000000-0000-0000-0000-00000000c004';
set role authenticated;
select tst.mode('a1', 'day', 'off');
select public.parent_notification_prefs_set('day_complete', false);
select tst.mode('a2', 'off', 'off');
select public.parent_notification_prefs_set('day_complete', false);
select tst.mark(4, i, 'pending') from generate_series(1, 9) i;
select tst.check(tst.pushes('a1', 4) = 1 and tst.pn('a1', 4, 'day_complete', true) = 1, '7: günde tek, gün özeti anahtarına bağlı değil');
select tst.check(tst.pushes('a2', 4) = 0 and tst.pn('a2', 4, 'routine_done') = 2 and tst.pn('a2', 4, 'day_complete') = 1, '7: kapatana telefon bildirimi yok, listede var');

-- 8. Yetkiler
reset role;
select tst.check(has_function_privilege('authenticated', 'public.parent_notification_mode_set(text, text)', 'execute')
             and not has_function_privilege('anon', 'public.parent_notification_mode_set(text, text)', 'execute'), '8: yalnız giriş yapmış kullanıcı');
select tst.check(not has_function_privilege('authenticated', 'public.routine_left_run(timestamptz)', 'execute'), '8: iç işlev kapalı');
