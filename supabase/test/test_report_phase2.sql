-- Rapor Aşama 2 (migrations/20261202110000_report_phase2.sql; rapor.md §7):
--   0 yetki ve RLS (tablolar, işlevler; aile müdahale işaretini okumaz)
--   1 müdahale başlangıcı (clinic_behavior_phases): sunucu doldurur, gün aralığı, adım, tek gün tek işaret, sınır, başka klinik, paylaşım biter
--   2 tetikleyici / sonuç listesi ve yön (clinic_target_behaviors): liste kuralları, aile listeleri görür, yön varsayılanı
--   3 olay seçimi (family_incident_report): seçim, "Diğer", ABC kuralı, eski çağrı biçimi
--   4 "bugün olmadı" (behavior_none_days, family_behavior_none): gün aralığı, olayla çakışma, olay işareti kaldırır, okuma
--   5 KVKK veri dökümü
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
select tst.check((select relrowsecurity from pg_class where oid = 'public.clinic_behavior_phases'::regclass)
             and (select relrowsecurity from pg_class where oid = 'public.behavior_none_days'::regclass), 'iki yeni tabloda RLS açık');
select tst.check(not has_table_privilege('anon', t, p), t || ' anon ' || p || ' yok')
  from unnest(array['public.clinic_behavior_phases', 'public.behavior_none_days']) t, unnest(array['select', 'insert', 'update', 'delete']) p;
select tst.check(not has_table_privilege('authenticated', 'public.behavior_none_days', p), 'olmadı günü tablosuna istemci ' || p || ' yapamaz')
  from unnest(array['insert', 'update', 'delete']) p;
select tst.check(has_function_privilege('authenticated', 'public.family_behavior_none(uuid, uuid, date, boolean)', 'execute')
             and has_function_privilege('authenticated', 'public.family_incident_report(uuid, uuid, timestamptz, integer, integer, text, text, text, integer, text, text, text)', 'execute')
             and not has_function_privilege('anon', 'public.family_behavior_none(uuid, uuid, date, boolean)', 'execute')
             and not has_function_privilege('anon', 'public.family_incident_report(uuid, uuid, timestamptz, integer, integer, text, text, text, integer, text, text, text)', 'execute'),
                 'aile işlevleri giriş yapana açık, anon''a kapalı');
select tst.check(to_regprocedure('public.family_incident_report(uuid, uuid, timestamptz, integer, integer, text, text, text, integer, text)') is null,
                 'olay bildiriminin eski imzası kalktı (tek işlev, çağrı belirsiz değil)');
select tst.check(not has_function_privilege(r, f, 'execute'), f || ' ' || r || '''a kapalı')
  from unnest(array['public.clinic_behavior_phases_guard()', 'public.behavior_options_norm(jsonb, text)', 'public.clinic_target_behaviors_options()',
                    'public.behavior_choice_of(text, jsonb, text)', 'public.behavior_incidents_clear_none()']) f,
       unnest(array['anon', 'authenticated']) r;

-- ---------------------------------------------------------------- 1. müdahale başlangıcı
set role authenticated;
select tst.as_user(tst.u('d1'));
insert into public.clinic_behavior_phases (behavior_id, starts_on, label)
  values (tst.b('b1'), public.tr_today() - 10, '  Geçiş uyarısı ve sayaç  ') returning id \gset ph_
insert into tst.kv values ('p1', :'ph_id');
select tst.check((select (link_id, clinic_id, label, kind, created_by) from public.clinic_behavior_phases where id = tst.id('p1'))
                 = (tst.id('L1'), public.my_clinic_id(), 'Geçiş uyarısı ve sayaç'::text, 'intervention'::text, tst.u('d1')),
                 'sunucu paylaşımı, kliniği, oluşturanı doldurur; ad kırpılır; tür varsayılanı müdahale');
select tst.fails(format('insert into public.clinic_behavior_phases (behavior_id, starts_on, label) values (%L, %L, %L)',
                        tst.b('b1'), public.tr_today() - 10, 'İkinci'), 'aynı gün ikinci işaret yok (adlar birleştirilir)');
select tst.expect(format('insert into public.clinic_behavior_phases (behavior_id, starts_on, label) values (%L, %L, %L)',
                         tst.b('b1'), public.tr_today() + 31, 'İleri'), 'phase_date_invalid', '30 günden ileri gün');
select tst.expect(format('insert into public.clinic_behavior_phases (behavior_id, starts_on, label) values (%L, %L, %L)',
                         tst.b('b1'), public.tr_today() - 731, 'Eski'), 'phase_date_invalid', '2 yıldan eski gün');
select tst.fails(format('insert into public.clinic_behavior_phases (behavior_id, starts_on, label) values (%L, %L, %L)',
                        tst.b('b1'), public.tr_today() - 3, '   '), 'boş ad');
select tst.fails(format('insert into public.clinic_behavior_phases (behavior_id, starts_on, label) values (%L, %L, %L)',
                        tst.b('b1'), public.tr_today() - 3, repeat('x', 61)), '61 karakter ad');
select tst.fails(format('insert into public.clinic_behavior_phases (behavior_id, starts_on, label, kind) values (%L, %L, %L, %L)',
                        tst.b('b1'), public.tr_today() - 3, 'X', 'stop'), 'bilinmeyen tür');
select tst.expect(format('insert into public.clinic_behavior_phases (behavior_id, starts_on, label, task_id) values (%L, %L, %L, %L)',
                         tst.b('b1'), public.tr_today() - 3, 'Efe''nin adımı', tst.id('tEfe')), 'task_not_found', 'başka çocuğun adımı bağlanamaz');
insert into public.clinic_behavior_phases (behavior_id, starts_on, label, kind, task_id)
  values (tst.b('b1'), public.tr_today() - 3, 'Sayaç adımı', 'change', tst.id('tMira'));
select tst.check((select task_id from public.clinic_behavior_phases where behavior_id = tst.b('b1') and kind = 'change') = tst.id('tMira'),
                 'Mira''ya atanmış adım bağlanır (R15)');
update public.clinic_behavior_phases set label = 'Geçiş uyarısı', clinic_id = gen_random_uuid(), created_by = tst.u('e1') where id = tst.id('p1');
select tst.check((select (label, clinic_id, created_by) from public.clinic_behavior_phases where id = tst.id('p1'))
                 = ('Geçiş uyarısı'::text, public.my_clinic_id(), tst.u('d1')), 'düzeltmede ad değişir; klinik ve oluşturan değişmez');
select tst.expect(format('update public.clinic_behavior_phases set behavior_id = %L where id = %L', tst.b('b2'), tst.id('p1')),
                  'phase_behavior_fixed', 'işaret başka davranışa taşınamaz');
-- birden çok adım (20261207100000_phase_task_ids): task_ids ile task_id eş tutulur
select tst.check((select task_ids from public.clinic_behavior_phases where behavior_id = tst.b('b1') and kind = 'change') = array[tst.id('tMira')],
                 'yalnız task_id yazan (eski sürüm) eklemede liste = {task_id}');
insert into public.clinic_behavior_phases (behavior_id, starts_on, label, task_ids)
  values (tst.b('b1'), public.tr_today() - 5, 'Akşam rutini', array[tst.id('tMira2'), tst.id('tMira'), tst.id('tMira2'), tst.id('tMira3')]) returning id \gset pm_
insert into tst.kv values ('pm', :'pm_id');
select tst.check((select (task_ids, task_id) from public.clinic_behavior_phases where id = tst.id('pm'))
                 = (array[tst.id('tMira2'), tst.id('tMira'), tst.id('tMira3')], tst.id('tMira2')),
                 'üç adım bağlanır: yinelenen düşer, sıra korunur, task_id = ilk adım');
select tst.expect(format('update public.clinic_behavior_phases set task_ids = %L where id = %L',
                         array[tst.id('tMira'), tst.id('tEfe')], tst.id('pm')), 'task_not_found', 'listede başka çocuğun adımı olamaz');
select tst.expect(format('update public.clinic_behavior_phases set task_ids = (select array_agg(gen_random_uuid()) from generate_series(1, 13)) where id = %L',
                         tst.id('pm')), 'too_many_phase_tasks', 'bir döneme en çok 12 adım');
update public.clinic_behavior_phases set task_ids = array[tst.id('tMira3'), tst.id('tMira2')], task_id = tst.id('tMira3') where id = tst.id('pm');
select tst.check((select (task_ids, task_id) from public.clinic_behavior_phases where id = tst.id('pm'))
                 = (array[tst.id('tMira3'), tst.id('tMira2')], tst.id('tMira3')), 'liste değişir, task_id ilk adımı izler');
update public.clinic_behavior_phases set task_id = tst.id('tMira') where id = tst.id('pm');
select tst.check((select task_ids from public.clinic_behavior_phases where id = tst.id('pm')) = array[tst.id('tMira')],
                 'eski sürüm yalnız task_id değiştirirse liste ona göre kurulur');
update public.clinic_behavior_phases set task_ids = array[tst.id('tMira2'), tst.id('tMira3')] where id = tst.id('pm');
update public.clinic_behavior_phases set label = 'Akşam rutini 2' where id = tst.id('pm');
select tst.check((select (task_ids, task_id, label) from public.clinic_behavior_phases where id = tst.id('pm'))
                 = (array[tst.id('tMira2'), tst.id('tMira3')], tst.id('tMira2'), 'Akşam rutini 2'::text), 'ad düzeltmesi adımlara dokunmaz');
update public.clinic_behavior_phases set task_id = null where id = tst.id('pm');
select tst.check((select (task_ids, task_id) from public.clinic_behavior_phases where id = tst.id('pm'))
                 = (array[tst.id('tMira3')], tst.id('tMira3')), 'eski sürüm bağı kaldırırsa yalnız o adım düşer');
update public.clinic_behavior_phases set task_ids = '{}' where id = tst.id('pm');
select tst.check((select (task_ids, task_id) from public.clinic_behavior_phases where id = tst.id('pm')) = ('{}'::uuid[], null::uuid),
                 'liste boşalınca task_id de boşalır');
update public.clinic_behavior_phases set task_ids = array[tst.id('tMira2'), tst.id('tMira3'), tst.id('tMira')] where id = tst.id('pm');
-- adım silinince (aile siler; RLS dışı, sunucu rolüyle): dönem kalır, silinen adımlar listeden düşer, silme hata vermez
reset role;
delete from public.tasks where id = tst.id('tMira3');   -- ilk olmayan adım: dönem satırı güncellenmez, kimlik bir sonraki yazımda düşer
delete from public.tasks where id = tst.id('tMira2');
select tst.check((select (task_ids, task_id) from public.clinic_behavior_phases where id = tst.id('pm'))
                 = (array[tst.id('tMira')], tst.id('tMira')), 'ilk adım silinince: silinen iki adım da düşer, task_id kalan adım');
-- 2 yıldan eski dönemde adım silmek hata vermez (gün yalnız eklemede ya da değişince denetlenir)
alter table public.clinic_behavior_phases disable trigger user;
update public.clinic_behavior_phases set starts_on = public.tr_today() - 800 where id = tst.id('pm');
alter table public.clinic_behavior_phases enable trigger user;
delete from public.tasks where id = tst.id('tMira');
select tst.check((select (task_ids, task_id) from public.clinic_behavior_phases where id = tst.id('pm')) = ('{}'::uuid[], null::uuid),
                 'eski dönemde son adım silinir, dönem adımsız kalır');
select tst.check((select count(*) from public.clinic_behavior_phases where behavior_id = tst.b('b1') and kind = 'change' and task_id is null and task_ids = '{}') = 1,
                 'tek adımlı dönemin adımı silinince liste de boşalır');
delete from public.clinic_behavior_phases where id = tst.id('pm');
set role authenticated;
select tst.as_user(tst.u('d1'));
select tst.expect(format('insert into public.clinic_behavior_phases (behavior_id, starts_on, label) select %L, public.tr_today() - g, %L from generate_series(20, 40) g',
                         tst.b('b2'), 'Çok'), 'too_many_phases', 'davranış başına en çok 20 işaret');
insert into public.clinic_behavior_phases (behavior_id, starts_on, label) select tst.b('b2'), public.tr_today() - g, 'Çok ' || g from generate_series(21, 40) g;
select tst.check((select count(*) from public.clinic_behavior_phases where behavior_id = tst.b('b2')) = 20, '20 işarete kadar yazılır');
-- başka klinik görmez ve yazamaz
select tst.as_user(tst.u('e1'));
select tst.check((select count(*) from public.clinic_behavior_phases) = 0, 'başka klinik işaretleri görmez');
select tst.fails(format('insert into public.clinic_behavior_phases (behavior_id, starts_on, label) values (%L, %L, %L)',
                        tst.b('b1'), public.tr_today() - 1, 'Sızma'), 'başka klinik işaret yazamaz');
-- aile okumaz
select tst.as_user(tst.u('a1'));
select tst.check((select count(*) from public.clinic_behavior_phases) = 0, 'aile müdahale işaretlerini okumaz');
select tst.fails(format('insert into public.clinic_behavior_phases (behavior_id, starts_on, label) values (%L, %L, %L)',
                        tst.b('b1'), public.tr_today() - 1, 'Aile'), 'aile işaret yazamaz');
reset role;

-- ---------------------------------------------------------------- 2. liste ve yön
set role authenticated;
select tst.as_user(tst.u('d1'));
select tst.check((select array_agg(distinct direction) from public.clinic_target_behaviors) = '{decrease}'
             and (select bool_and(antecedent_options = '[]' and consequence_options = '[]') from public.clinic_target_behaviors),
                 'var olan davranışlar: yön azalt, listeler boş');
update public.clinic_target_behaviors set antecedent_options = '["  Ekran kapatılınca ", "Ödev zamanı"]', consequence_options = '["Sarıldık", "Ekran geri verildi"]'
 where id = tst.b('b1');
select tst.check((select (antecedent_options, consequence_options) from public.clinic_target_behaviors where id = tst.b('b1'))
                 = ('["Ekran kapatılınca", "Ödev zamanı"]'::jsonb, '["Sarıldık", "Ekran geri verildi"]'::jsonb), 'liste kırpılarak yazılır');
select tst.expect(format('update public.clinic_target_behaviors set antecedent_options = %L where id = %L', o, tst.b('b2')), 'options_invalid', 'liste reddedilir: ' || why)
  from (values
    ((select jsonb_agg('S' || g) from generate_series(1, 11) g)::text, '11 seçenek'),
    ('["Diğer"]', '"Diğer" yazılmaz'),
    ('["A", " A "]', 'tekrar (kırpınca)'),
    (jsonb_build_array(repeat('x', 81))::text, '81 karakter'),
    ('["  "]', 'boş seçenek'),
    ('[3]', 'sayı'),
    ('{"a": 1}', 'dizi değil')
  ) x(o, why);
select tst.expect(format('update public.clinic_target_behaviors set consequence_options = %L where id = %L', '["Diğer"]', tst.b('b2')), 'options_invalid', 'sonuç listesinde de "Diğer" yok');
update public.clinic_target_behaviors set antecedent_options = (select jsonb_agg('S' || g) from generate_series(1, 10) g) where id = tst.b('b2');
select tst.check((select jsonb_array_length(antecedent_options) from public.clinic_target_behaviors where id = tst.b('b2')) = 10, '10 seçenek yazılır');
update public.clinic_target_behaviors set direction = 'increase' where id = tst.b('b5');
select tst.check((select direction from public.clinic_target_behaviors where id = tst.b('b5')) = 'increase', 'yön artır yazılır');
select tst.fails(format('update public.clinic_target_behaviors set direction = %L where id = %L', 'up', tst.b('b5')), 'bilinmeyen yön');
select tst.as_user(tst.u('a1'));
select tst.check((select b -> 'antecedent_options' from jsonb_array_elements(public.family_target_behaviors()) l, jsonb_array_elements(l -> 'behaviors') b
                   where b ->> 'id' = tst.b('b1')::text) = '["Ekran kapatılınca", "Ödev zamanı"]'
             and (select b -> 'consequence_options' from jsonb_array_elements(public.family_target_behaviors()) l, jsonb_array_elements(l -> 'behaviors') b
                   where b ->> 'id' = tst.b('b1')::text) = '["Sarıldık", "Ekran geri verildi"]', 'aile listeleri family_target_behaviors''ta görür');
reset role;

-- ---------------------------------------------------------------- 3. olay seçimi
set role authenticated;
select tst.as_user(tst.u('a1'));
-- b1 (sıklık + ABC): listeden seçim ABC'yi karşılar, serbest metin gerekmez
insert into tst.kv select 'i1', public.family_incident_report(p_link => tst.id('L1'), p_behavior => tst.b('b1'), p_count => 2,
  p_antecedent_choice => ' Ekran kapatılınca ', p_consequence_choice => 'Sarıldık', p_occurred_at => now() - interval '3 days');
select tst.check((select (antecedent_choice, consequence_choice, antecedent, consequence) from public.behavior_incidents where id = tst.id('i1'))
                 = ('Ekran kapatılınca'::text, 'Sarıldık'::text, ''::text, ''::text), 'listeden seçim yazılır (kırpılır); ABC için metin gerekmez');
select tst.expect(format('select public.family_incident_report(p_link => %L, p_behavior => %L, p_count => 1, p_antecedent_choice => %L, p_consequence_choice => %L)',
                         tst.id('L1'), tst.b('b1'), 'Diğer', 'Sarıldık'), 'abc_required', 'ABC: "Diğer" seçilince açıklama zorunlu');
insert into tst.kv select 'i2', public.family_incident_report(p_link => tst.id('L1'), p_behavior => tst.b('b1'), p_count => 1,
  p_antecedent_choice => 'Diğer', p_antecedent => 'Banyo saati', p_consequence => 'Sakinleşti');
select tst.check((select (antecedent_choice, consequence_choice, antecedent, consequence) from public.behavior_incidents where id = tst.id('i2'))
                 = ('Diğer'::text, null::text, 'Banyo saati'::text, 'Sakinleşti'::text), '"Diğer" + açıklama; sonuç serbest metinle (seçimsiz)');
select tst.expect(format('select public.family_incident_report(p_link => %L, p_behavior => %L, p_count => 1, p_antecedent => %L, p_consequence => %L, p_antecedent_choice => %L)',
                         tst.id('L1'), tst.b('b1'), 'x', 'y', 'Uyku'), 'antecedent_choice_invalid', 'listede olmayan tetikleyici');
select tst.expect(format('select public.family_incident_report(p_link => %L, p_behavior => %L, p_count => 1, p_antecedent => %L, p_consequence => %L, p_consequence_choice => %L)',
                         tst.id('L1'), tst.b('b1'), 'x', 'y', 'ekran geri verildi'), 'consequence_choice_invalid', 'sonuçta tam eşleşme (büyük-küçük harf)');
select tst.expect(format('select public.family_incident_report(p_link => %L, p_behavior => %L, p_count => 1, p_consequence_choice => %L)',
                         tst.id('L1'), tst.b('b5'), 'Diğer'), 'consequence_choice_invalid', 'liste boşken "Diğer" de yok');
select tst.expect(format('select public.family_incident_report(p_link => %L, p_other_behavior => %L, p_antecedent_choice => %L)',
                         tst.id('L1'), 'Kavga', 'Diğer'), 'antecedent_choice_invalid', '"Diğer bildirilen olay"da seçim yok');
-- b2 (yalnız sıklık, tetikleyici listesi dolu): seçim ve açıklama yazılır; seçimsiz açıklama eskisi gibi yazılmaz
insert into tst.kv select 'i3', public.family_incident_report(p_link => tst.id('L1'), p_behavior => tst.b('b2'), p_count => 1,
  p_occurred_at => now() - interval '2 days',
  p_antecedent_choice => 'S3', p_antecedent => 'Okuldan sonra', p_consequence => 'Yazılmaz');
select tst.check((select (antecedent_choice, antecedent, consequence) from public.behavior_incidents where id = tst.id('i3'))
                 = ('S3'::text, 'Okuldan sonra'::text, ''::text), 'sıklık türünde seçimle açıklama yazılır; seçimsiz alan yazılmaz');
-- eski çağrı biçimi (10 konumlu bağımsız değişken) aynen çalışır
insert into tst.kv select 'i4', public.family_incident_report(tst.id('L1'), tst.b('b2'), now() - interval '2 days', 3, null, '', '', 'Uyarı', 4, '');
select tst.check((select (count, antecedent_choice, strategy) from public.behavior_incidents where id = tst.id('i4')) = (3, null::text, 'Uyarı'::text),
                 'eski Moyo çağrısı çalışır, seçim boş');
select tst.expect(format('select public.family_incident_report(%L, %L, null, null, 10, %L, %L, %L, 3)', tst.id('L1'), tst.b('b1'), 'Önce', '', ''),
                  'count_required', 'eski kurallar duruyor (sayı zorunlu)');
reset role;

-- ---------------------------------------------------------------- 4. "bugün olmadı"
set role authenticated;
select tst.as_user(tst.u('a1'));
select tst.check(public.family_behavior_none(tst.id('L1'), tst.b('b2')), 'bugün işaretlenir');
select tst.check(public.family_behavior_none(tst.id('L1'), tst.b('b2'), public.tr_today()), 'ikinci işaret sorun değil (tek satır)');
select tst.check((select (count(*), min(day), min(created_by::text)) from public.behavior_none_days where behavior_id = tst.b('b2'))
                 = (1::bigint, public.tr_today(), tst.u('a1')::text), 'tek satır: gün ve işaretleyen');
select tst.check(public.family_behavior_none(tst.id('L1'), tst.b('b2'), public.tr_today() - 7), '7 gün önce işaretlenir');
select tst.expect(format('select public.family_behavior_none(%L, %L, %L)', tst.id('L1'), tst.b('b2'), public.tr_today() - 8), 'date_out_of_range', '8 gün önce olmaz');
select tst.expect(format('select public.family_behavior_none(%L, %L, %L)', tst.id('L1'), tst.b('b2'), public.tr_today() + 1), 'date_out_of_range', 'yarın olmaz');
select tst.expect(format('select public.family_behavior_none(%L, %L, %L)', tst.id('L1'), tst.b('b5'), public.tr_today() - 5), 'date_out_of_range', 'davranış başlamadan önceki gün olmaz');
select tst.expect(format('select public.family_behavior_none(%L, %L)', tst.id('L1'), tst.b('b3')), 'behavior_not_found', 'arşivli davranış');
select tst.expect(format('select public.family_behavior_none(%L, %L)', tst.id('L1'), tst.b('b4')), 'behavior_not_found', 'ebeveyn kaydı kapalı davranış');
select tst.expect(format('select public.family_behavior_none(%L, %L)', tst.id('L1'), tst.b('b6')), 'behavior_not_found', 'başka çocuğun davranışı');
select tst.expect(format('select public.family_behavior_none(%L, %L, %L)', tst.id('L1'), tst.b('b1'), ((now() - interval '3 days') at time zone 'Europe/Istanbul')::date),
                  'incident_exists', 'o gün olay varsa işaret konmaz');
-- olay bildirilince o günün işareti kalkar
select tst.check(public.family_behavior_none(tst.id('L1'), tst.b('b1'), public.tr_today() - 1), 'dün işaretlenir');
select public.family_incident_report(p_link => tst.id('L1'), p_behavior => tst.b('b1'), p_count => 1, p_antecedent_choice => 'Ödev zamanı',
  p_consequence_choice => 'Sarıldık', p_occurred_at => ((public.tr_today() - 1)::timestamp + time '12:00') at time zone 'Europe/Istanbul');
select tst.check(not exists (select 1 from public.behavior_none_days where behavior_id = tst.b('b1') and day = public.tr_today() - 1),
                 'aynı gün olay bildirilince "olmadı" işareti kalkar');
select tst.check(not public.family_behavior_none(tst.id('L1'), tst.b('b2'), public.tr_today() - 7, false), 'kaldırınca false döner');
select tst.check(not exists (select 1 from public.behavior_none_days where behavior_id = tst.b('b2') and day = public.tr_today() - 7), 'işaret kaldırılır');
select tst.fails(format('insert into public.behavior_none_days (behavior_id, day, link_id, family_id, child_id) values (%L, %L, %L, %L, %L)',
                        tst.b('b2'), public.tr_today() - 2, tst.id('L1'), tst.id('famA'), tst.id('mira')), 'aile tabloya doğrudan yazamaz');
select tst.as_user(tst.u('a2'));
select tst.check((select count(*) from public.behavior_none_days) = 1, 'öteki ebeveyn ailenin işaretini okur');
select tst.as_user(tst.u('b1'));
select tst.check((select count(*) from public.behavior_none_days) = 0, 'başka aile okumaz');
select tst.expect(format('select public.family_behavior_none(%L, %L)', tst.id('L1'), tst.b('b2')), 'link_not_found', 'başka aile işaretleyemez');
select tst.as_user(tst.u('d1'));
select tst.check((select count(*) from public.behavior_none_days) = 1, 'uzman paylaşımın işaretlerini okur');
select tst.as_user(tst.u('e1'));
select tst.check((select count(*) from public.behavior_none_days) = 0, 'başka klinik okumaz');
reset role;

-- ---------------------------------------------------------------- 5. KVKK veri dökümü
select tst.check(jsonb_array_length(public.data_export_of(tst.u('a1')) -> 'davranis_olmayan_gunler') = 1
             and public.data_export_of(tst.u('a1')) -> 'davranis_olmayan_gunler' -> 0 ->> 'behavior_title' = 'Vurma'
             and not ((public.data_export_of(tst.u('a1')) -> 'davranis_olmayan_gunler' -> 0) ? 'family_id'),
                 'veri dökümünde "bugün olmadı" günleri (davranış adıyla, aile kimliği yok)');
select tst.check(coalesce(jsonb_array_length(public.data_export_of(tst.u('b1')) -> 'davranis_olmayan_gunler'), 0) = 0, 'başka ailenin dökümünde yok');
select tst.check(public.data_export_of(tst.u('a1')) ? 'adim_gecmisi', 'öteki bölümler duruyor');

-- ---------------------------------------------------------------- 6. paylaşım biter, davranış silinir
update public.clinic_links set status = 'revoked', revoked_at = now(), revoked_by = tst.u('a1') where id = tst.id('L1');
set role authenticated;
select tst.as_user(tst.u('d1'));
select tst.check((select count(*) from public.clinic_behavior_phases) = 0 and (select count(*) from public.behavior_none_days) = 0,
                 'paylaşım bitince uzman işaretleri ve "olmadı" günlerini görmez');
select tst.as_user(tst.u('a1'));
select tst.expect(format('select public.family_behavior_none(%L, %L)', tst.id('L1'), tst.b('b2')), 'link_not_found', 'paylaşım bitince işaret konmaz');
select tst.check((select count(*) from public.behavior_none_days) = 1, 'aile kendi işaretini okumaya devam eder');
reset role;
delete from public.clinic_target_behaviors where id = tst.b('b2');
select tst.check(not exists (select 1 from public.clinic_behavior_phases where behavior_id = tst.b('b2')), 'davranış silinince müdahale işaretleri silinir');
select tst.check((select (behavior_id, behavior_title, child_id) from public.behavior_none_days where day = public.tr_today())
                 = (null::uuid, 'Vurma'::text, tst.id('mira')), '"olmadı" günü ailede kalır: bağ boşalır, ad durur (3A)');
delete from public.clinic_links where id = tst.id('L1');
select tst.check((select count(*) from public.behavior_none_days where link_id is null) = 1, 'paylaşım kaydı silinince de ailede kalır');
delete from public.children where id = tst.id('mira');
select tst.check(not exists (select 1 from public.behavior_none_days), 'çocuk silinince silinir');
