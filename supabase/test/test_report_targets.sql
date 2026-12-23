-- Sayısal hedefler (migrations/20261222180000_report_targets.sql; rapor.md §15): yetki ve RLS, sunucunun doldurdukları, kurallar,
-- başka klinik ve aile göremez, paylaşım bitince kapanır, davranış silinince silinir
\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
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
-- Hatanın ipucu (hint; yoksa iletisi); hata yoksa 'NO_ERROR'
create or replace function tst.err(sql text) returns text language plpgsql as $$
declare h text; m text;
begin
  begin
    execute sql;
  exception when others then
    get stacked diagnostics h = pg_exception_hint, m = message_text;
    return coalesce(nullif(h, ''), m);
  end;
  return 'NO_ERROR';
end $$;
create or replace function tst.expect(sql text, want text, msg text) returns void language plpgsql as $$
declare got text := tst.err(sql);
begin
  if got is distinct from want then raise exception 'TEST BAŞARISIZ: % (beklenen %, gelen %)', msg, want, got; end if;
  raise notice 'ok: % → %', msg, got;
end $$;
create table if not exists tst.kv (k text primary key, v text);
create or replace function tst.v(key text) returns text language sql stable as $$ select v from tst.kv where k = key $$;
create or replace function tst.id(key text) returns uuid language sql stable as $$ select v::uuid from tst.kv where k = key $$;
create or replace function tst.u(x text) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-0000000000' || x)::uuid $$;
create or replace function tst.b(x text) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-0000000080' || x)::uuid $$;
grant usage on schema tst to anon, authenticated;
grant all on tst.kv to anon, authenticated;
grant execute on all functions in schema tst to anon, authenticated;

-- ---------------------------------------------------------------- veri
-- a1, a2 aynı ailenin ebeveynleri (Mira, Efe); b1 başka aile (Deniz); d1 uzman (Mavi), e1 başka klinik
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  (tst.u('a1'), false, '{"nickname":"Anne"}'),
  (tst.u('a2'), false, '{"nickname":"Baba"}'),
  (tst.u('b1'), false, '{"nickname":"Komşu"}'),
  (tst.u('d1'), false, '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  (tst.u('e1'), false, '{"account":"clinician","clinic_name":"Yeşil","name":"Dr. Can"}');
update public.profiles set family_id = (select family_id from public.profiles where id = tst.u('a1')) where id = tst.u('a2');
insert into tst.kv values
  ('famA', (select family_id::text from public.profiles where id = tst.u('a1'))),
  ('famB', (select family_id::text from public.profiles where id = tst.u('b1'))),
  ('mira', '00000000-0000-0000-0000-00000000c001'), ('efe', '00000000-0000-0000-0000-00000000c002'),
  ('deniz', '00000000-0000-0000-0000-00000000c003'),
  ('L1', '00000000-0000-0000-0000-0000000011a1'), ('L2', '00000000-0000-0000-0000-0000000011a2'),
  ('L3', '00000000-0000-0000-0000-0000000011b1'),
  ('tMira', '00000000-0000-0000-0000-000000007a51'), ('tEfe', '00000000-0000-0000-0000-000000007a52'),
  ('tMira2', '00000000-0000-0000-0000-000000007a53'), ('tMira3', '00000000-0000-0000-0000-000000007a54');
insert into public.children (id, family_id, name, avatar) values
  (tst.id('mira'), tst.id('famA'), 'Mira', 'tavşan'), (tst.id('efe'), tst.id('famA'), 'Efe', 'kedi'),
  (tst.id('deniz'), tst.id('famB'), 'Deniz', 'kedi');
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, consent_by)
select x.link, m.clinic_id, m.id, x.fam, x.child, x.by
  from public.clinicians m,
       (values (tst.id('L1'), tst.id('famA'), tst.id('mira'), tst.u('a1')), (tst.id('L2'), tst.id('famA'), tst.id('efe'), tst.u('a1')),
               (tst.id('L3'), tst.id('famB'), tst.id('deniz'), tst.u('b1'))) x(link, fam, child, by)
 where m.id = tst.u('d1');
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, requires_review) values
  (tst.id('tMira'), tst.id('famA'), 'Sayaç kur', current_date - 3, true, 'daily', false),
  (tst.id('tMira2'), tst.id('famA'), 'Dişini fırçala', current_date - 3, true, 'daily', false),
  (tst.id('tMira3'), tst.id('famA'), 'Pijamanı giy', current_date - 3, true, 'daily', false),
  (tst.id('tEfe'), tst.id('famA'), 'Kitap oku', current_date - 3, true, 'daily', false);
insert into public.task_assignments (task_id, child_id, family_id, difficulty) values
  (tst.id('tMira'), tst.id('mira'), tst.id('famA'), 'easy'), (tst.id('tMira2'), tst.id('mira'), tst.id('famA'), 'easy'),
  (tst.id('tMira3'), tst.id('mira'), tst.id('famA'), 'easy'), (tst.id('tEfe'), tst.id('efe'), tst.id('famA'), 'easy');
-- hedef davranışlar (Mira): b1 sıklık + ABC, b2 sıklık, b3 arşivli, b4 ebeveyn kaydı kapalı, b5 iki gün önce başladı; Efe: b6
set role authenticated;
select tst.as_user(tst.u('d1'));
insert into public.clinic_target_behaviors (id, clinic_id, link_id, title, log_types, started_at) values
  (tst.b('b1'), public.my_clinic_id(), tst.id('L1'), 'Ağlama', '{frequency,abc}', now() - interval '40 days'),
  (tst.b('b2'), public.my_clinic_id(), tst.id('L1'), 'Vurma', '{frequency}', now() - interval '40 days'),
  (tst.b('b5'), public.my_clinic_id(), tst.id('L1'), 'Yeni', '{frequency}', now() - interval '2 days'),
  (tst.b('b6'), public.my_clinic_id(), tst.id('L2'), 'Efe bağırma', '{frequency}', now() - interval '40 days');
insert into public.clinic_target_behaviors (id, clinic_id, link_id, title, log_types, archived) values
  (tst.b('b3'), public.my_clinic_id(), tst.id('L1'), 'Eski', '{frequency}', true);
insert into public.clinic_target_behaviors (id, clinic_id, link_id, title, log_types, parent_logging) values
  (tst.b('b4'), public.my_clinic_id(), tst.id('L1'), 'Kapalı', '{frequency}', false);
reset role;

-- ---------------------------------------------------------------- 0. yetki ve RLS
select tst.check((select relrowsecurity from pg_class where oid = 'public.clinic_report_targets'::regclass), 'RLS açık');
select tst.check(not has_table_privilege('anon', 'public.clinic_report_targets', p), 'anon ' || p || ' yok')
  from unnest(array['select', 'insert', 'update', 'delete']) p;
update public.tasks set routine_id = tst.b('f1'), routine_title = 'Sabah' where id in (tst.id('tMira'), tst.id('tMira2'));
update public.tasks set routine_id = tst.b('f2'), routine_title = 'Akşam' where id = tst.id('tEfe');

-- ---------------------------------------------------------------- 1. yazma ve kurallar
set role authenticated;
select tst.as_user(tst.u('d1'));
insert into public.clinic_report_targets (behavior_id, link_id, clinic_id, measure, bound, value, streak_weeks, review_on)
values (tst.b('b1'), tst.id('L1'), public.my_clinic_id(), 'frequency', 'max', 3, 3, public.tr_today() + 30);
insert into public.clinic_report_targets (routine_id, link_id, clinic_id, measure, bound, value, streak_weeks, review_on)
values (tst.b('f1'), tst.id('L1'), public.my_clinic_id(), 'rate', 'min', 80, 3, public.tr_today());
select tst.check((select count(*) from public.clinic_report_targets) = 2, 'davranış ve rutin hedefi yazıldı');
select tst.check((select created_by = tst.u('d1') and clinic_id = public.my_clinic_id() from public.clinic_report_targets where behavior_id = tst.b('b1')), 'yazan ve klinik sunucudan');
-- uygulamanın yazma biçimi: aynı konuda ikinci yazma günceller
insert into public.clinic_report_targets (behavior_id, link_id, clinic_id, measure, bound, value, streak_weeks, review_on)
values (tst.b('b1'), tst.id('L1'), public.my_clinic_id(), 'frequency', 'max', 2, 4, public.tr_today() + 40)
on conflict (behavior_id) do update set value = excluded.value, streak_weeks = excluded.streak_weeks, review_on = excluded.review_on;
select tst.check((select count(*) = 1 and min(value) = 2 and min(streak_weeks) = 4 from public.clinic_report_targets where behavior_id = tst.b('b1')), 'ikinci yazma günceller');
create or replace function pg_temp.ins(b text, r text, l text, m text, bo text, v text, w text, d text) returns text language sql as $$
  select format('insert into public.clinic_report_targets (behavior_id, routine_id, link_id, clinic_id, measure, bound, value, streak_weeks, review_on) values (%s, %s, %L, public.my_clinic_id(), %L, %L, %s, %s, public.tr_today() + %s)',
    coalesce(quote_literal(tst.b(b)), 'null'), coalesce(quote_literal(tst.b(r)), 'null'), tst.id(l), m, bo, v, w, d) $$;
select tst.fails(pg_temp.ins('b2', 'f1', 'L1', 'frequency', 'max', '1', '3', '5'), 'iki konu birden');
select tst.fails(pg_temp.ins(null, null, 'L1', 'frequency', 'max', '1', '3', '5'), 'konusuz');
select tst.fails(pg_temp.ins('b2', null, 'L1', 'rate', 'min', '1', '3', '5'), 'davranışta oran');
select tst.fails(pg_temp.ins('b2', null, 'L1', 'frequency', 'max', '-1', '3', '5'), 'eksi değer');
select tst.fails(pg_temp.ins('b2', null, 'L1', 'frequency', 'max', '1', '0', '5'), 'sıfır hafta');
select tst.fails(pg_temp.ins('b2', null, 'L1', 'frequency', 'max', '1', '13', '5'), '13 hafta');
select tst.expect(pg_temp.ins('b2', null, 'L1', 'frequency', 'max', '1', '3', '-1'), 'target_date_invalid', 'geçmiş gün');
select tst.expect(pg_temp.ins('b2', null, 'L1', 'frequency', 'max', '1', '3', '731'), 'target_date_invalid', '2 yıldan uzak gün');
select tst.expect(pg_temp.ins(null, 'f2', 'L1', 'rate', 'min', '80', '3', '5'), 'routine_not_found', 'başka çocuğun rutini');
select tst.fails(pg_temp.ins(null, 'f1', 'L2', 'rate', 'min', '101', '3', '5'), 'yüzde 100 üstü ya da atanmamış');
-- tek adım
create or replace function pg_temp.ins_task(t text, l text, m text, v text) returns text language sql as $$
  select format('insert into public.clinic_report_targets (task_id, link_id, clinic_id, measure, bound, value, streak_weeks, review_on) values (%L, %L, public.my_clinic_id(), %L, ''min'', %s, 3, public.tr_today() + 5)',
    tst.id(t), tst.id(l), m, v) $$;
select tst.expect(pg_temp.ins_task('tEfe', 'L1', 'rate', '80'), 'task_not_found', 'başka çocuğun adımı');
select tst.fails(pg_temp.ins_task('tMira3', 'L1', 'frequency', '3'), 'adımda olay sayısı');
select tst.fails(pg_temp.ins_task('tMira3', 'L1', 'rate', '101'), 'adımda yüzde 100 üstü');
select tst.fails(format('insert into public.clinic_report_targets (task_id, routine_id, link_id, clinic_id, measure, bound, value, streak_weeks, review_on) values (%L, %L, %L, public.my_clinic_id(), ''rate'', ''min'', 80, 3, public.tr_today() + 5)',
  tst.id('tMira'), tst.b('f1'), tst.id('L1')), 'adım ve rutin birden');
insert into public.clinic_report_targets (task_id, link_id, clinic_id, measure, bound, value, streak_weeks, review_on)
values (tst.id('tMira3'), tst.id('L1'), public.my_clinic_id(), 'rate', 'min', 80, 3, public.tr_today() + 5);
insert into public.clinic_report_targets (task_id, link_id, clinic_id, measure, bound, value, streak_weeks, review_on)
values (tst.id('tMira3'), tst.id('L1'), public.my_clinic_id(), 'rate', 'min', 90, 2, public.tr_today() + 5)
on conflict (link_id, task_id) do update set value = excluded.value, streak_weeks = excluded.streak_weeks, review_on = excluded.review_on;
select tst.check((select count(*) = 1 and min(value) = 90 from public.clinic_report_targets where task_id = tst.id('tMira3')), 'adım hedefi yazıldı, ikinci yazma günceller');
select tst.expect(format('update public.clinic_report_targets set task_id = %L where task_id = %L', tst.id('tMira2'), tst.id('tMira3')), 'target_topic_fixed', 'adım değişmez');
select tst.expect(format('update public.clinic_report_targets set behavior_id = %L where behavior_id = %L', tst.b('b2'), tst.b('b1')), 'target_topic_fixed', 'konu değişmez');
-- yanlış paylaşım yazılsa da davranışınki geçerli
insert into public.clinic_report_targets (behavior_id, link_id, clinic_id, measure, bound, value, streak_weeks, review_on)
values (tst.b('b6'), tst.id('L1'), public.my_clinic_id(), 'frequency', 'max', 1, 2, public.tr_today() + 7);
select tst.check((select link_id = tst.id('L2') from public.clinic_report_targets where behavior_id = tst.b('b6')), 'paylaşım davranıştan alınır');

-- günü geçmiş hedefin değeri düzeltilebilir
reset role;
alter table public.clinic_report_targets disable trigger clinic_report_targets_guard;
update public.clinic_report_targets set review_on = public.tr_today() - 10 where behavior_id = tst.b('b1');
alter table public.clinic_report_targets enable trigger clinic_report_targets_guard;
set role authenticated;
update public.clinic_report_targets set value = 1 where behavior_id = tst.b('b1');
select tst.check((select value = 1 from public.clinic_report_targets where behavior_id = tst.b('b1')), 'günü geçmiş hedefin değeri düzeltilir');

-- ---------------------------------------------------------------- 2. kimler göremez
select tst.as_user(tst.u('a1'));
select tst.check((select count(*) from public.clinic_target_behaviors) > 0 and (select count(*) from public.clinic_report_targets) = 0, 'aile davranışı görür, sayısal hedefi görmez');
select tst.fails(pg_temp.ins('b2', null, 'L1', 'frequency', 'max', '1', '3', '5'), 'aile yazamaz');
select tst.expect(pg_temp.ins('b2', null, 'L1', 'frequency', 'max', '1', '3', '5'), 'behavior_not_found', 'aile: var olan davranış da "bulunamadı"');
select tst.expect(pg_temp.ins(null, 'f1', 'L1', 'rate', 'min', '80', '3', '5'), 'link_not_found', 'aile: atanmış rutin öğrenilemez');
select tst.expect(pg_temp.ins(null, 'f2', 'L1', 'rate', 'min', '80', '3', '5'), 'link_not_found', 'aile: atanmamış rutinde aynı hata');
select tst.expect(pg_temp.ins_task('tMira3', 'L1', 'rate', '80'), 'link_not_found', 'aile: atanmış adım öğrenilemez');
select tst.as_user(tst.u('e1'));
select tst.check((select count(*) from public.clinic_report_targets) = 0, 'başka klinik görmez');
select tst.fails(pg_temp.ins('b2', null, 'L1', 'frequency', 'max', '1', '3', '5'), 'başka klinik yazamaz');
with d as (delete from public.clinic_report_targets returning 1) select tst.check((select count(*) from d) = 0, 'başka klinik silemez');
reset role;

-- ---------------------------------------------------------------- 3. silme ve paylaşım bitişi
delete from public.clinic_target_behaviors where id = tst.b('b6');
select tst.check((select count(*) from public.clinic_report_targets where behavior_id = tst.b('b6')) = 0, 'davranış silinince hedefi silinir');
delete from public.tasks where id = tst.id('tMira3');
select tst.check((select count(*) from public.clinic_report_targets where task_id is not null) = 0, 'adım silinince hedefi silinir');
update public.clinic_links set status = 'revoked', revoked_at = now(), revoked_by = tst.u('a1') where id = tst.id('L1');
set role authenticated;
select tst.as_user(tst.u('d1'));
select tst.check((select count(*) from public.clinic_report_targets) = 0, 'paylaşım bitince uzman görmez');
reset role;
select 'TEST GEÇTİ: sayısal hedefler' as sonuc;
