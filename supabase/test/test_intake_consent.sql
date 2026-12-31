-- Tanışmadaki dokuz sorunun izni (migrations/20261224200000_intake_consent.sql): kayıt, geri alma, silme, dışa aktarma
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
  perform set_config('request.jwt.claims', '{"aal":"aal1"}', false);
end $$;
create or replace function tst.as_mfa(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
  perform set_config('request.jwt.claims', '{"aal":"aal2"}', false);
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
create or replace function tst.v(key text) returns uuid language sql as $$ select v::uuid from tst.kv where k = key $$;
grant usage on schema tst to anon, authenticated, service_role;
grant all on tst.kv to authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;

-- a1 + a3 aynı aile, a2 başka aile
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, 'anne@example.com', '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, 'diger@example.com', '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a3', false, 'baba@example.com', '{"nickname":"Baba"}'),
  ('00000000-0000-0000-0000-0000000000d1', false, 'uzman@example.com', '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}');
insert into tst.kv select 'fam', family_id::text from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
update public.profiles set family_id = tst.v('fam') where id = '00000000-0000-0000-0000-0000000000a3';
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c001', tst.v('fam'), 'Efe', 'kedi'),
  ('00000000-0000-0000-0000-00000000c002', tst.v('fam'), 'Nazlı', 'kedi');
create or replace function tst.n(u uuid, c uuid, sensitive boolean) returns bigint language sql security definer as $$
  select count(*) from public.intake_answers where user_id = u and child_id = c and public.intake_sensitive(question_key) = sensitive $$;
create or replace function tst.rows(u uuid) returns bigint language sql security definer as $$
  select count(*) from public.intake_consents where user_id = u $$;
grant execute on all functions in schema tst to authenticated;

-- bayrak kapalı: bugünkü davranış; izin verilemez, sorular yazılır
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(public.intake_consents() = '{"available": false, "children": []}'::jsonb, 'bayrak kapalı: ekran yok, izin yok');
select tst.fails($$select public.intake_consent_set('00000000-0000-0000-0000-00000000c001', true, 'tanisma-yanitlari-v1', 'ios')$$, 'bayrak kapalı: izin verilemez');
insert into public.intake_answers (child_id, question_key, answer, consent_version) values
  ('00000000-0000-0000-0000-00000000c001', 'child_waiting', '["never"]', 'uydurma');
select tst.check((select consent_version is null from public.intake_answers where question_key = 'child_waiting'), 'bayrak kapalı: yanıt yazılır, istemcinin sürümü yazılmaz');

-- bayrak açık, izin yok
reset role;
update public.feature_flags set enabled = true where key = 'intake_sensitive_consent';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check((public.intake_consents() ->> 'available')::boolean, 'bayrak açık: ekran gösterilir');
insert into public.intake_answers (child_id, question_key, answer) values
  ('00000000-0000-0000-0000-00000000c001', 'child_worry', '["never"]'),
  ('00000000-0000-0000-0000-00000000c001', 'child_routine', '["struggle"]'),
  ('00000000-0000-0000-0000-00000000c001', 'child_goals', '["bedtime"]');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000c001', true) = 1
             and tst.n('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000c001', false) = 2, 'izinsiz: hassas yanıt yazılmaz, öteki sorular yazılır');

-- mağazadaki eski sürüm (izin ekranı yok) her yanıtı ayrı upsert ile gönderir: hata almaz, yazılmaz, eski yanıt değişmez, kurulum biter
insert into public.intake_answers (child_id, question_key, answer, version) values ('00000000-0000-0000-0000-00000000c001', 'child_therapists', '["none"]', 'v2')
  on conflict (user_id, child_id, question_key) do update set child_id = excluded.child_id, question_key = excluded.question_key, answer = excluded.answer, version = excluded.version;
insert into public.intake_answers (child_id, question_key, answer, version) values ('00000000-0000-0000-0000-00000000c001', 'child_waiting', '["every_day"]', 'v2')
  on conflict (user_id, child_id, question_key) do update set child_id = excluded.child_id, question_key = excluded.question_key, answer = excluded.answer, version = excluded.version;
insert into public.intake_answers (child_id, question_key, answer, version) values ('00000000-0000-0000-0000-00000000c001', 'child_goals', '["focus"]', 'v2')
  on conflict (user_id, child_id, question_key) do update set child_id = excluded.child_id, question_key = excluded.question_key, answer = excluded.answer, version = excluded.version;
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000c001', true) = 1
             and (select answer = '["never"]' from public.intake_answers where question_key = 'child_waiting'), 'eski sürüm: izinsiz yanıt ne eklenir ne değiştirilir, hata çıkmaz');
select tst.check((select answer = '["focus"]' from public.intake_answers where question_key = 'child_goals'), 'eski sürüm: sonraki soru yazılmayı sürdürür');
select public.parent_setup_complete();
select tst.check((select setup_completed_at is not null from public.profiles where id = auth.uid()), 'eski sürüm: kurulum tamamlanır');

-- hatalı istekler
select tst.fails($$select public.intake_consent_set('00000000-0000-0000-0000-00000000c001', null, 'tanisma-yanitlari-v1', 'ios')$$, 'seçim boş olamaz');
select tst.fails($$select public.intake_consent_set('00000000-0000-0000-0000-00000000c001', true, null, 'ios')$$, 'sürümsüz izin yok');
select tst.fails($$select public.intake_consent_set('00000000-0000-0000-0000-00000000c001', true, 'baska-metin-v1', 'ios')$$, 'başka metnin sürümü geçmez');
select tst.fails($$select public.intake_consent_set('00000000-0000-0000-0000-00000000c001', true, 'tanisma-yanitlari-v1', 'masaustu')$$, 'bilinmeyen platform geçmez');
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select tst.fails($$select public.intake_consent_set('00000000-0000-0000-0000-00000000c001', true, 'tanisma-yanitlari-v1', 'ios')$$, 'başka aile izin veremez');
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.fails($$select public.intake_consents()$$, 'uzman okuyamaz');
select tst.fails($$select public.intake_consent_set('00000000-0000-0000-0000-00000000c001', true, 'tanisma-yanitlari-v1', 'ios')$$, 'uzman izin veremez');

-- izin: yanıt yazılır, sürüm defterden gelir; yalnız o çocuk ve o ebeveyn
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(public.intake_consent_set('00000000-0000-0000-0000-00000000c001', true, 'tanisma-yanitlari-v1', 'ios') -> 'children' -> 0
                 @> '{"child_id":"00000000-0000-0000-0000-00000000c001","version":"tanisma-yanitlari-v1"}', 'izin kaydedildi');
select public.intake_consent_set('00000000-0000-0000-0000-00000000c001', true, 'tanisma-yanitlari-v1', 'ios');
select tst.check(tst.rows('00000000-0000-0000-0000-0000000000a1') = 1, 'aynı izin ikinci kez yazılmaz');
insert into public.intake_answers (child_id, question_key, answer) values
  ('00000000-0000-0000-0000-00000000c001', 'child_therapists', '["none"]'), ('00000000-0000-0000-0000-00000000c001', 'child_organizing', '["never"]'),
  ('00000000-0000-0000-0000-00000000c001', 'child_effort_avoid', '["never"]'), ('00000000-0000-0000-0000-00000000c001', 'child_rules_argue', '["never"]'),
  ('00000000-0000-0000-0000-00000000c001', 'child_tantrums', '["never"]'), ('00000000-0000-0000-0000-00000000c001', 'child_feelings', '["never"]'),
  ('00000000-0000-0000-0000-00000000c001', 'child_worry', '["never"]'), ('00000000-0000-0000-0000-00000000c001', 'child_transitions', '["never"]'),
  ('00000000-0000-0000-0000-00000000c002', 'child_worry', '["never"]');
insert into public.intake_answers (child_id, question_key, answer, version) values ('00000000-0000-0000-0000-00000000c001', 'child_waiting', '["every_day"]', 'v2')
  on conflict (user_id, child_id, question_key) do update set answer = excluded.answer, version = excluded.version;
select tst.check((select count(*) = 8 and bool_and(consent_version = 'tanisma-yanitlari-v1') from public.intake_answers
                   where child_id = '00000000-0000-0000-0000-00000000c001' and question_key not in ('child_routine', 'child_goals')), 'sekiz yanıt yazılır (uzman sorusu 20261228200000 ile kalktı), sürümü defterden; eski yanıt da güncellenir');
select tst.check((select count(*) = 0 from public.intake_answers where child_id = '00000000-0000-0000-0000-00000000c002'), 'izin yalnız o çocuk için');
select tst.check((select bool_and(consent_version is null) from public.intake_answers where question_key in ('child_routine', 'child_goals')), 'öteki yanıtlara sürüm yazılmaz');
select tst.as_user('00000000-0000-0000-0000-0000000000a3');
select tst.check(public.intake_consents() -> 'children' = '[]', 'öteki ebeveynin izni kendi adına sayılmaz');
insert into public.intake_answers (child_id, question_key, answer) values ('00000000-0000-0000-0000-00000000c001', 'child_worry', '["never"]');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a3', '00000000-0000-0000-0000-00000000c001', true) = 0, 'öteki ebeveyn kendi izni olmadan yazamaz');
select public.intake_consent_set('00000000-0000-0000-0000-00000000c001', true, 'tanisma-yanitlari-v1', 'android');
insert into public.intake_answers (child_id, question_key, answer) values ('00000000-0000-0000-0000-00000000c001', 'child_worry', '["never"]');

-- geri alma: yalnız kendi dokuz yanıtı silinir; bayrak kapalıyken de çalışır
reset role;
update public.feature_flags set enabled = false where key = 'intake_sensitive_consent';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(jsonb_array_length(public.intake_consents() -> 'children') = 1, 'bayrak kapansa da verilmiş izin görünür');
select tst.check(public.intake_consent_set('00000000-0000-0000-0000-00000000c001', false, null, 'web') -> 'children' = '[]', 'izin geri alındı');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000c001', true) = 0
             and tst.n('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000c001', false) = 2, 'dokuz yanıt silindi, ötekiler duruyor');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a3', '00000000-0000-0000-0000-00000000c001', true) = 1, 'öteki ebeveynin yanıtı duruyor');
select public.intake_consent_set('00000000-0000-0000-0000-00000000c001', false, null, 'web');
select tst.check(tst.rows('00000000-0000-0000-0000-0000000000a1') = 2, 'ikinci geri alma yeni satır yazmaz');

-- yeniden izin: sorular yeniden yanıtlanabilir; yeni metin sürümü yeni satır
reset role;
update public.feature_flags set enabled = true where key = 'intake_sensitive_consent';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into public.intake_answers (child_id, question_key, answer) values ('00000000-0000-0000-0000-00000000c001', 'child_worry', '["never"]');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000c001', true) = 0, 'geri alınca yeni yanıt yazılmaz');
select public.intake_consent_set('00000000-0000-0000-0000-00000000c001', true, 'tanisma-yanitlari-v1', 'web');
select public.intake_consent_set('00000000-0000-0000-0000-00000000c001', true, 'tanisma-yanitlari-v2', 'web');
insert into public.intake_answers (child_id, question_key, answer) values ('00000000-0000-0000-0000-00000000c001', 'child_worry', '["never"]');
select tst.check((select consent_version = 'tanisma-yanitlari-v2' from public.intake_answers where user_id = auth.uid() and question_key = 'child_worry')
             and tst.rows('00000000-0000-0000-0000-0000000000a1') = 4, 'yeniden izin ve yeni metin sürümü');
select tst.fails($$select count(*) from public.intake_consents$$, 'defter istemciye kapalı');
select tst.fails($$select public.intake_consent_version('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000c001')$$, 'iç işlev istemciye kapalı');
reset role;

-- izinden önce verilmiş yanıtlar: ops/4 sayar; ops/5 çalıştırılmaz (Oguz kararı, 25 Aralık 2026), kilidi ve korumaları denetlenir
set moyo.silme_kilidi = 'acik';
update public.feature_flags set enabled = false where key = 'intake_sensitive_consent';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
insert into tst.kv select 'fam2', public.my_family_id()::text;
reset role;
insert into public.children (id, family_id, name, avatar) values ('00000000-0000-0000-0000-00000000c003', tst.v('fam2'), 'Can', 'kedi');
set role authenticated;
insert into public.intake_answers (child_id, question_key, answer) values
  ('00000000-0000-0000-0000-00000000c003', 'child_worry', '["never"]'), ('00000000-0000-0000-0000-00000000c003', 'child_feelings', '["never"]'),
  ('00000000-0000-0000-0000-00000000c003', 'child_routine', '["struggle"]');
reset role;
\ir ../ops/4_izinsiz_tanisma_yanitlari_onizleme.sql
\echo 'beklenen hata (bayrak kapalı):'
\set ON_ERROR_STOP off
\ir ../ops/5_izinsiz_tanisma_yanitlari_sil.sql
\set ON_ERROR_STOP on
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-00000000c003', true) = 2, 'bayrak kapalı: silme durur');
update public.feature_flags set enabled = true, rollout_pct = 50 where key = 'intake_sensitive_consent';
\set ON_ERROR_STOP off
\ir ../ops/5_izinsiz_tanisma_yanitlari_sil.sql
\set ON_ERROR_STOP on
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-00000000c003', true) = 2, 'bayrak herkese açık değil: silme durur');
update public.feature_flags set rollout_pct = 100 where key = 'intake_sensitive_consent';
reset moyo.silme_kilidi;
\echo 'beklenen hata (dosya kilitli):'
\set ON_ERROR_STOP off
\ir ../ops/5_izinsiz_tanisma_yanitlari_sil.sql
\set ON_ERROR_STOP on
select tst.check(current_setting('moyo.silinen', true) is distinct from '2' and tst.n('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-00000000c003', true) = 2, 'kilitli: bayrak açıkken bile silme durur');
set moyo.silme_kilidi = 'acik';
\ir ../ops/5_izinsiz_tanisma_yanitlari_sil.sql
select tst.check(current_setting('moyo.silinen') = '2' and tst.n('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-00000000c003', true) = 0
             and tst.n('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-00000000c003', false) = 1, 'izinsiz iki yanıt silinir, öteki yanıt durur');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000c001', true) = 1
             and tst.n('00000000-0000-0000-0000-0000000000a3', '00000000-0000-0000-0000-00000000c001', true) = 1, 'izinli yanıtlara dokunulmaz');
\ir ../ops/5_izinsiz_tanisma_yanitlari_sil.sql
select tst.check(current_setting('moyo.silinen') = '0', 'ikinci çalıştırma bir şey silmez');

-- defter değiştirilemez; dökümde var; çocuk ve hesap silinince gider
select tst.fails($$update public.intake_consents set granted = false$$, 'defter satırı değiştirilemez');
select tst.fails($$delete from public.intake_consents$$, 'defter satırı silinemez');
select tst.fails($$truncate public.intake_consents$$, 'defter boşaltılamaz');
select tst.check(jsonb_array_length(public.data_export_of('00000000-0000-0000-0000-0000000000a1') -> 'tanisma_izinleri') = 4
             and (public.data_export_of('00000000-0000-0000-0000-0000000000a1') -> 'tanisma_izinleri' -> 1) @> '{"izin":false,"metin_surumu":"tanisma-yanitlari-v1","platform":"web"}', 'dökümde izin geçmişi');
delete from auth.users where id = '00000000-0000-0000-0000-0000000000a3';
select tst.check(tst.rows('00000000-0000-0000-0000-0000000000a3') = 0, 'hesap silinince izin kaydı gider');
delete from public.children where id = '00000000-0000-0000-0000-00000000c001';
select tst.check(tst.rows('00000000-0000-0000-0000-0000000000a1') = 0, 'çocuk silinince izin kaydı gider');
select tst.check(not has_table_privilege('authenticated', 'public.intake_consents', 'select') and not has_table_privilege('anon', 'public.intake_consents', 'select')
             and (select relrowsecurity from pg_class where oid = 'public.intake_consents'::regclass), 'tablo kapalı');
