-- "Gün tamamlandı" bildirimi "Yapamam" denen adımda takılmaz (migrations/20261219100000_day_complete_declined.sql).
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
create or replace function tst.day(c text) returns setof public.notifications language sql security definer as $$
  select * from public.notifications where kind = 'day_complete' and child_id = c::uuid $$;
grant usage on schema tst to anon, authenticated, service_role;
grant all on tst.kv to authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;

insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000c1', true, '{}'),
  ('00000000-0000-0000-0000-0000000000c2', true, '{}'),
  ('00000000-0000-0000-0000-0000000000c3', true, '{}');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c001', public.my_family_id(), 'Nazlı', 'kedi'),
  ('00000000-0000-0000-0000-00000000c002', public.my_family_id(), 'Efe', 'kedi'),
  ('00000000-0000-0000-0000-00000000c003', public.my_family_id(), 'Ada', 'kedi');
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, repeat_days, requires_review) values
  ('00000000-0000-0000-0000-000000007a01', public.my_family_id(), 'Dişlerini fırçala', public.tr_today() - 3, true, 'daily', '{}', true),
  ('00000000-0000-0000-0000-000000007a02', public.my_family_id(), 'Kitap oku', public.tr_today() - 3, true, 'daily', '{}', true),
  ('00000000-0000-0000-0000-000000007a03', public.my_family_id(), 'Çantanı hazırla', public.tr_today() - 3, true, 'daily', '{}', true);
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins)
  select t.id, c.id, public.my_family_id(), 'easy', 5
  from public.tasks t, public.children c;
insert into tst.kv select 'k1', code from public.create_invite_code('child', '00000000-0000-0000-0000-00000000c001');
insert into tst.kv select 'k2', code from public.create_invite_code('child', '00000000-0000-0000-0000-00000000c002');
insert into tst.kv select 'k3', code from public.create_invite_code('child', '00000000-0000-0000-0000-00000000c003');
select tst.as_user('00000000-0000-0000-0000-0000000000c1'); select public.redeem_child_code(tst.v('k1'));
select tst.as_user('00000000-0000-0000-0000-0000000000c2'); select public.redeem_child_code(tst.v('k2'));
select tst.as_user('00000000-0000-0000-0000-0000000000c3'); select public.redeem_child_code(tst.v('k3'));

-- 1. Nazlı: Yaptım, Yapamam, Yaptım → son "Yaptım" günü bitirir (18 Aralık canlı denemedeki durum)
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_status('00000000-0000-0000-0000-000000007a01', public.tr_today(), 'pending');
select public.child_set_status('00000000-0000-0000-0000-000000007a02', public.tr_today(), 'declined');
reset role;
select tst.check((select count(*) from tst.day('00000000-0000-0000-0000-00000000c001')) = 0, '1: yanıtsız adım varken gün bildirimi yok');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_status('00000000-0000-0000-0000-000000007a03', public.tr_today(), 'pending');
reset role;
select tst.check((select count(*) = 1 and min(title) = 'Nazlı bugünün adımlarını bitirdi'
                    and min(body) = 'Onayını bekleyen 2 adım var. 1 adımı yapamadı.'
                    and min(data ->> 'declined') = '1' and min(data ->> 'pending') = '2' and min(data ->> 'steps') = '3'
                  from tst.day('00000000-0000-0000-0000-00000000c001')), '1: Yapamam olan gün tek bildirim, metin');

-- 2. Efe: günün son yanıtı "Yapamam" → gün yine biter
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000c2');
select public.child_set_status('00000000-0000-0000-0000-000000007a01', public.tr_today(), 'pending');
select public.child_set_status('00000000-0000-0000-0000-000000007a02', public.tr_today(), 'pending');
select public.child_set_status('00000000-0000-0000-0000-000000007a03', public.tr_today(), 'declined');
reset role;
select tst.check((select count(*) from tst.day('00000000-0000-0000-0000-00000000c002')) = 1, '2: son yanıt Yapamam da günü bitirir');
-- aynı gün ikinci kez yok
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000c2');
select public.child_set_status('00000000-0000-0000-0000-000000007a03', public.tr_today(), 'pending');
reset role;
select tst.check((select count(*) from tst.day('00000000-0000-0000-0000-00000000c002')) = 1, '2: fikrini değiştirse de ikinci gün bildirimi yok');

-- 3. Ada: hepsi Yapamam → yine tek özet bildirimi (adım başı "yapamadı" varsayılanda telefona gitmez)
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000c3');
select public.child_set_status('00000000-0000-0000-0000-000000007a01', public.tr_today(), 'declined');
select public.child_set_status('00000000-0000-0000-0000-000000007a02', public.tr_today(), 'declined');
select public.child_set_status('00000000-0000-0000-0000-000000007a03', public.tr_today(), 'declined');
reset role;
select tst.check((select count(*) = 1 and min(title) = 'Ada bugün adımlarını yapamadı' and min(body) = '3 adımı yapamadı.'
                  from tst.day('00000000-0000-0000-0000-00000000c003')), '3: hepsi Yapamam ise tek özet, metin');

-- 4. Yapamamsız gün eski metinle
select tst.check(exists (select 1 from pg_proc where proname = 'completions_notify_day'), '4: işlev var');
