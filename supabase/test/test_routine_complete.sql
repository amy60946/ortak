-- "Rutin bitince bildirim" (proposed/20261217110000_routine_complete.sql; kullanıcı kararı 17 Aralık 2026).
-- Rutinin bugünkü bütün adımları işaretlenince tek routine_complete; gün de bittiyse yalnız day_complete; 1 adımlı rutin, ebeveynin
-- işareti, geri al + yeniden yap, Günün özeti kapalıyken push yok, metinde çocuk adı yok.
\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.fails(sql text, msg text) returns void language plpgsql as $$
begin
  begin
    execute sql;
  exception when others then
    raise notice 'ok (beklenen hata): % → %', msg, sqlerrm;
    return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create table if not exists tst.kv (k text primary key, v text);

-- pg_net taklidi: push çağrılarını kaydeder
create schema if not exists net;
create table tst.push_calls (url text, body jsonb);
create or replace function net.http_post(url text, body jsonb, headers jsonb) returns bigint language plpgsql security definer as $$
begin insert into tst.push_calls values (url, body); return 1; end $$;

-- yardımcılar (satır güvenliğini aşar: yalnız test)
create or replace function tst.n(u text, k text, c text default null) returns integer language sql security definer as $$
  select count(*)::integer from public.notifications
   where user_id = u::uuid and kind = k and (c is null or child_id = c::uuid) $$;
create or replace function tst.last(u text, k text, c text default null) returns public.notifications language sql security definer as $$
  select * from public.notifications
   where user_id = u::uuid and kind = k and (c is null or child_id = c::uuid) order by id desc limit 1 $$;
create or replace function tst.pushed(nid bigint) returns boolean language sql security definer as $$
  select exists (select 1 from tst.push_calls where url like '%/functions/v1/push-apns' and (body ->> 'notification_id')::bigint = nid)
      or exists (select 1 from tst.push_calls p,
                        jsonb_array_elements(case when jsonb_typeof(p.body) = 'array' then p.body else '[]' end) e
                  where p.url like 'https://exp.host/%' and (e -> 'data' ->> 'notification_id')::bigint = nid) $$;
create or replace function tst.day() returns date language sql security definer as $$ select v::date from tst.kv where k = 'd' $$;
create or replace function tst.marked(c text) returns date language sql security definer as $$
  select day_complete_on from public.children where id = c::uuid $$;
grant usage on schema tst to authenticated, anon;
grant all on tst.kv to authenticated;
grant execute on all functions in schema tst to authenticated, anon;
grant usage on schema tst to authenticated, anon;
grant all on tst.kv to authenticated;
grant execute on all functions in schema tst to authenticated, anon;

-- a1 Anne, a2 Baba (aynı aile); c1 Nazlı, c2 Efe, c3 Can (çocuk cihazları)
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, '{"nickname":"Baba"}'),
  ('00000000-0000-0000-0000-0000000000c1', true, '{}'),
  ('00000000-0000-0000-0000-0000000000c2', true, '{}'),
  ('00000000-0000-0000-0000-0000000000c3', true, '{}');
insert into tst.kv select 'fid', family_id::text from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
insert into tst.kv values ('d', public.tr_today()::text);
insert into public.family_subscriptions (family_id, plan) values ((select v::uuid from tst.kv where k = 'fid'), 'premium');

set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'pcode', code from public.create_invite_code('parent', null);
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select public.join_family((select v from tst.kv where k = 'pcode'));
select public.register_push_token('a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2', 'parent', 'ios');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.register_push_token('a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1', 'parent', 'ios');

insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c001', public.my_family_id(), 'Nazlı', 'kedi'),
  ('00000000-0000-0000-0000-00000000c002', public.my_family_id(), 'Efe', 'kedi'),
  ('00000000-0000-0000-0000-00000000c003', public.my_family_id(), 'Can', 'kedi');
-- Nazlı: "Sabah rutini" (2 adım, biri incelemeli) + rutin dışı bir adım + yarın olan rutin adımı (bugün sayılmaz)
-- Efe: "Akşam rutini" (2 adım) tek işi; Can: 1 adımlı rutin + rutin dışı adım
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, repeat_days, requires_review,
                          routine_id, routine_title, routine_position) values
  ('00000000-0000-0000-0000-000000007b01', public.my_family_id(), 'Dişlerini fırçala', tst.day() - 3, true, 'daily', '{}', true,
     '00000000-0000-0000-0000-0000000000f1', 'Sabah rutini', 0),
  ('00000000-0000-0000-0000-000000007b02', public.my_family_id(), 'Yatağını topla', tst.day() - 3, true, 'daily', '{}', false,
     '00000000-0000-0000-0000-0000000000f1', 'Sabah rutini', 1),
  ('00000000-0000-0000-0000-000000007b03', public.my_family_id(), 'Bitkiyi sula', tst.day() - 3, true, 'weekly',
     array[extract(isodow from tst.day() + 1)::smallint], true, '00000000-0000-0000-0000-0000000000f1', 'Sabah rutini', 2),
  ('00000000-0000-0000-0000-000000007b04', public.my_family_id(), 'Kitap oku', tst.day() - 3, true, 'daily', '{}', true,
     null, null, null),
  ('00000000-0000-0000-0000-000000007b05', public.my_family_id(), 'Pijamanı giy', tst.day() - 3, true, 'daily', '{}', true,
     '00000000-0000-0000-0000-0000000000f2', 'Akşam rutini', 0),
  ('00000000-0000-0000-0000-000000007b06', public.my_family_id(), 'Dişlerini fırçala', tst.day() - 3, true, 'daily', '{}', true,
     '00000000-0000-0000-0000-0000000000f2', 'Akşam rutini', 1),
  ('00000000-0000-0000-0000-000000007b07', public.my_family_id(), 'Çantanı hazırla', tst.day() - 3, true, 'daily', '{}', true,
     '00000000-0000-0000-0000-0000000000f3', 'Okul rutini', 0),
  ('00000000-0000-0000-0000-000000007b08', public.my_family_id(), 'Masayı kur', tst.day() - 3, true, 'daily', '{}', true,
     null, null, null);
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins) values
  ('00000000-0000-0000-0000-000000007b01', '00000000-0000-0000-0000-00000000c001', public.my_family_id(), 'easy', 5),
  ('00000000-0000-0000-0000-000000007b02', '00000000-0000-0000-0000-00000000c001', public.my_family_id(), 'easy', 5),
  ('00000000-0000-0000-0000-000000007b03', '00000000-0000-0000-0000-00000000c001', public.my_family_id(), 'easy', 5),
  ('00000000-0000-0000-0000-000000007b04', '00000000-0000-0000-0000-00000000c001', public.my_family_id(), 'easy', 5),
  ('00000000-0000-0000-0000-000000007b05', '00000000-0000-0000-0000-00000000c002', public.my_family_id(), 'easy', 5),
  ('00000000-0000-0000-0000-000000007b06', '00000000-0000-0000-0000-00000000c002', public.my_family_id(), 'easy', 5),
  ('00000000-0000-0000-0000-000000007b07', '00000000-0000-0000-0000-00000000c003', public.my_family_id(), 'easy', 5),
  ('00000000-0000-0000-0000-000000007b08', '00000000-0000-0000-0000-00000000c003', public.my_family_id(), 'easy', 5);
insert into tst.kv select 'k1', code from public.create_invite_code('child', '00000000-0000-0000-0000-00000000c001');
insert into tst.kv select 'k2', code from public.create_invite_code('child', '00000000-0000-0000-0000-00000000c002');
insert into tst.kv select 'k3', code from public.create_invite_code('child', '00000000-0000-0000-0000-00000000c003');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.redeem_child_code((select v from tst.kv where k = 'k1'));
select tst.as_user('00000000-0000-0000-0000-0000000000c2');
select public.redeem_child_code((select v from tst.kv where k = 'k2'));
select tst.as_user('00000000-0000-0000-0000-0000000000c3');
select public.redeem_child_code((select v from tst.kv where k = 'k3'));

-- ---------------------------------------------------------------- 1. Nazlı sabah rutinini bitirir, gün bitmez
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_status('00000000-0000-0000-0000-000000007b01', tst.day(), 'pending');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', 'routine_complete') = 0, '1: rutinin bir adımı açıkken bildirim yok');
select public.child_set_status('00000000-0000-0000-0000-000000007b02', tst.day(), 'pending');   -- incelemesiz: approved
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', 'routine_complete', '00000000-0000-0000-0000-00000000c001') = 1
             and tst.n('00000000-0000-0000-0000-0000000000a2', 'routine_complete', '00000000-0000-0000-0000-00000000c001') = 1,
             '1: rutinin son adımıyla iki ebeveyne de tek bildirim');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', 'day_complete') = 0, '1: gün bitmedi, day_complete yok');
select tst.check((tst.last('00000000-0000-0000-0000-0000000000a1', 'routine_complete')).title = 'Sabah rutini tamamlandı', '1: başlık rutin adı');
select tst.check((tst.last('00000000-0000-0000-0000-0000000000a1', 'routine_complete')).body = 'Bütün adımlar işaretlendi. Onayını bekleyen 1 adım var.',
             '1: metin onay bekleyen sayısı');
select tst.check(position('Nazlı' in (tst.last('00000000-0000-0000-0000-0000000000a1', 'routine_complete')).title
                 || (tst.last('00000000-0000-0000-0000-0000000000a1', 'routine_complete')).body) = 0, '1: metinde çocuk adı yok');
select tst.check((tst.last('00000000-0000-0000-0000-0000000000a1', 'routine_complete')).data ->> 'routine_id' = '00000000-0000-0000-0000-0000000000f1'
             and ((tst.last('00000000-0000-0000-0000-0000000000a1', 'routine_complete')).data ->> 'steps')::int = 2, '1: veri rutin ve adım sayısı');
select tst.check(tst.pushed((tst.last('00000000-0000-0000-0000-0000000000a1', 'routine_complete')).id), '1: varsayılanda telefona gider');
select tst.check((select count(*) from public.notifications where kind = 'routine_complete') = 0, '1: çocuk cihazı bildirimi görmez');

-- ---------------------------------------------------------------- 2. geri al + yeniden yap ikinci bildirim üretmez
select public.child_set_status('00000000-0000-0000-0000-000000007b01', tst.day(), 'assigned');
select public.child_set_status('00000000-0000-0000-0000-000000007b01', tst.day(), 'pending');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', 'routine_complete') = 1, '2: geri alıp yeniden işaretlemek ikinci bildirim üretmez');

-- ---------------------------------------------------------------- 3. günü de bitiren son işaret: yalnız day_complete
select public.child_set_status('00000000-0000-0000-0000-000000007b04', tst.day(), 'pending');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', 'day_complete', '00000000-0000-0000-0000-00000000c001') = 1, '3: Nazlı günü bitirdi');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', 'routine_complete') = 1, '3: rutin dışı adım rutin bildirimi üretmez');
select tst.as_user('00000000-0000-0000-0000-0000000000c2');
select public.child_set_status('00000000-0000-0000-0000-000000007b05', tst.day(), 'pending');
select public.child_set_status('00000000-0000-0000-0000-000000007b06', tst.day(), 'pending');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', 'day_complete', '00000000-0000-0000-0000-00000000c002') = 1
             and tst.n('00000000-0000-0000-0000-0000000000a1', 'routine_complete', '00000000-0000-0000-0000-00000000c002') = 0,
             '3: rutin günün tek işiyse yalnız day_complete');

-- ---------------------------------------------------------------- 4. 1 adımlı rutin bildirim üretmez
select tst.as_user('00000000-0000-0000-0000-0000000000c3');
select public.child_set_status('00000000-0000-0000-0000-000000007b07', tst.day(), 'pending');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', 'routine_complete', '00000000-0000-0000-0000-00000000c003') = 0, '4: 1 adımlı rutin bildirim üretmez');

-- ---------------------------------------------------------------- 5. ebeveynin işareti ve "Günün özeti" kapalı
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.parent_notification_prefs_set('day_complete', false);
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', 'routine_complete', '00000000-0000-0000-0000-00000000c002') = 0, '5: ön koşul');
-- Efe'nin yarınki rutin adımlarını ebeveyn işaretler: bugün değil ve çocuk değil, bildirim yok
select tst.fails($$select public.child_set_status('00000000-0000-0000-0000-000000007b05', public.tr_today(), 'pending')$$,
                 '5: ebeveyn çocuğun işlevini çağıramaz');
-- yeni gün gibi: Nazlı'nın işaretini ve kaydı silip yeniden kur (yalnız test)
reset role;
delete from public.notifications where kind = 'routine_complete' and child_id = '00000000-0000-0000-0000-00000000c001';
delete from public.completions where child_id = '00000000-0000-0000-0000-00000000c001' and task_id in
  ('00000000-0000-0000-0000-000000007b01', '00000000-0000-0000-0000-000000007b02', '00000000-0000-0000-0000-000000007b04');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_status('00000000-0000-0000-0000-000000007b01', tst.day(), 'pending');
select public.child_set_status('00000000-0000-0000-0000-000000007b02', tst.day(), 'pending');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', 'routine_complete', '00000000-0000-0000-0000-00000000c001') = 1, '5: satır yine yazılır (liste)');
select tst.check(not (tst.last('00000000-0000-0000-0000-0000000000a1', 'routine_complete')).push
             and not tst.pushed((tst.last('00000000-0000-0000-0000-0000000000a1', 'routine_complete')).id), '5: Anne "Günün özeti"ni kapattı: push yok');
select tst.check((tst.last('00000000-0000-0000-0000-0000000000a2', 'routine_complete')).push
             and tst.pushed((tst.last('00000000-0000-0000-0000-0000000000a2', 'routine_complete')).id), '5: Baba açık: push gider');

reset role;
select tst.check(not has_function_privilege('anon', 'public.completions_notify_routine()', 'execute')
             and not has_function_privilege('authenticated', 'public.notifications_push_pref_routine()', 'execute'), 'işlevler çağrılamaz');
