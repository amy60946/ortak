-- Çocuk profili (migrations/20261224190000_child_intake_profile.sql): kapalı bayraklar, onay sürümü, owner sınırı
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

-- a1 + a3 aynı aile, a2 başka aile; d1 uzman; f1 destek, f2 sahip
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, 'anne@example.com', '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, 'diger@example.com', '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a3', false, 'baba@example.com', '{"nickname":"Baba"}'),
  ('00000000-0000-0000-0000-0000000000d1', false, 'uzman@example.com', '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  ('00000000-0000-0000-0000-0000000000f1', false, 'destek@example.com', '{"nickname":"Destek"}'),
  ('00000000-0000-0000-0000-0000000000f2', false, 'sahip@example.com', '{"nickname":"Sahip"}');
insert into tst.kv select 'fam', family_id::text from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
update public.profiles set family_id = tst.v('fam') where id = '00000000-0000-0000-0000-0000000000a3';
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c001', tst.v('fam'), 'Efe', 'kedi'),
  ('00000000-0000-0000-0000-00000000c002', tst.v('fam'), 'Nazlı', 'kedi');
insert into public.admin_users (user_id, role) values ('00000000-0000-0000-0000-0000000000f1', 'support'),
  ('00000000-0000-0000-0000-0000000000f2', 'owner');

set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into public.intake_answers (child_id, question_key, answer) values
  (null, 'main_goal', '["structure"]'), (null, 'reminder_freq', '["every_day"]'), (null, 'heard_from', '["google"]'), (null, 'relate_reminding', '["yes"]'),
  ('00000000-0000-0000-0000-00000000c001', 'child_routine', '["struggle"]'),
  ('00000000-0000-0000-0000-00000000c001', 'child_waiting', '["most_days"]'),
  ('00000000-0000-0000-0000-00000000c001', 'child_worry', '["never"]'),
  ('00000000-0000-0000-0000-00000000c001', 'child_therapists', '["none"]'),
  ('00000000-0000-0000-0000-00000000c001', 'child_interests', '["books","sports"]'),
  ('00000000-0000-0000-0000-00000000c002', 'child_waiting', '["every_day"]');
select tst.check(public.child_recommendation_profile('00000000-0000-0000-0000-00000000c001') is null, 'bayrak kapalı: öneri sistemi okumaz');
select tst.fails($$select public.child_intake_profile_of('00000000-0000-0000-0000-00000000c001', true)$$, 'iç işlev istemciye kapalı');
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select tst.fails($$select public.child_recommendation_profile('00000000-0000-0000-0000-00000000c001')$$, 'başka aile okuyamaz');
select tst.fails($$select public.clinic_child_profile('00000000-0000-0000-0000-00000000c001')$$, 'ebeveyn uzman işlevini çağıramaz');

-- bayrak açılınca: yalnız o çocuğun yanıtları
reset role;
select tst.check((select count(*) from public.feature_flags where key in ('intake_recommendations', 'intake_for_clinician') and not enabled) = 2, 'iki bayrak da kapalı gelir');
update public.feature_flags set enabled = true where key = 'intake_recommendations';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv values ('p', public.child_recommendation_profile('00000000-0000-0000-0000-00000000c001')::text);
create or replace function pg_temp.p() returns jsonb language sql as $$ select v::jsonb from tst.kv where k = 'p' $$;
select tst.check(pg_temp.p() ->> 'schema' = 'cocuk-profili-v1' and pg_temp.p() ->> 'routine' = 'struggle', 'profil: düzen');
select tst.check(pg_temp.p() -> 'frequency' -> 'waiting' = '{"value":"most_days","level":2}', 'sıklık: değer + düzey');
select tst.check(pg_temp.p() -> 'often' = '["waiting"]', 'sık görülenler: yalnız çoğu gün ve üstü, yalnız bu çocuk');
select tst.check((pg_temp.p() ->> 'answered')::int = 5 and pg_temp.p() -> 'interests' = '["books","sports"]', 'yanıt sayısı ve ilgi alanları');
select tst.check(pg_temp.p() -> 'family' ->> 'main_goal' = 'structure' and (pg_temp.p() -> 'family' -> 'relates' ->> 'reminding')::boolean
  and (pg_temp.p() -> 'family' -> 'frequency' -> 'reminder' ->> 'level')::int = 3, 'aile yanıtları');
select tst.check(position('google' in pg_temp.p()::text) = 0 and position('heard_from' in pg_temp.p()::text) = 0, 'bizi nereden duydun profile girmez');
-- öteki ebeveynin daha yeni yanıtı geçerli; silinen yanıt profilden düşer
select pg_sleep(0.01);
select tst.as_user('00000000-0000-0000-0000-0000000000a3');
insert into public.intake_answers (child_id, question_key, answer) values ('00000000-0000-0000-0000-00000000c001', 'child_waiting', '["never"]');
select tst.check(public.child_recommendation_profile('00000000-0000-0000-0000-00000000c001') -> 'often' = '[]', 'en yeni yanıt geçerli');
delete from public.intake_answers where user_id = auth.uid();
select tst.check(public.child_recommendation_profile('00000000-0000-0000-0000-00000000c001') -> 'often' = '["waiting"]', 'silinen yanıt profilden düşer');

-- uzman: bayrak + onay sürümü birlikte gerekir
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.fails($$select public.clinic_child_profile('00000000-0000-0000-0000-00000000c001')$$, 'bağ yokken uzman okuyamaz');
insert into tst.kv values ('code', public.clinic_create_invite('family', '', '', '', '', null) ->> 'code');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv values ('acc', public.redeem_clinic_invite_children((select v from tst.kv where k = 'code'), array['00000000-0000-0000-0000-00000000c001'::uuid])::text);
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.clinic_child_profile('00000000-0000-0000-0000-00000000c001') is null, 'bayrak kapalı: uzman görmez');
select tst.fails($$select public.child_recommendation_profile('00000000-0000-0000-0000-00000000c001')$$, 'uzman aile işlevini çağıramaz');
reset role;
update public.feature_flags set enabled = true where key = 'intake_for_clinician';
update public.clinic_links set consent_version = 'uzman-paylasim-v2' where child_id = '00000000-0000-0000-0000-00000000c001';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.clinic_child_profile('00000000-0000-0000-0000-00000000c001') is null, 'bayrak açık, onay v2: uzman yine görmez');
reset role;
update public.clinic_links set consent_version = 'uzman-paylasim-v3' where child_id = '00000000-0000-0000-0000-00000000c001';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.clinic_child_profile('00000000-0000-0000-0000-00000000c001') -> 'often' = '["waiting"]', 'bayrak + onay v3: uzman görür');
select tst.check(not (public.clinic_child_profile('00000000-0000-0000-0000-00000000c001') ? 'family'), 'uzmana aile yanıtları gitmez');
reset role;
update public.clinic_links set status = 'revoked', revoked_at = now() where child_id = '00000000-0000-0000-0000-00000000c001';
set role authenticated;
select tst.fails($$select public.clinic_child_profile('00000000-0000-0000-0000-00000000c001')$$, 'paylaşım durunca uzman okuyamaz');

-- yönetim paneli: yalnız owner, gerekçe, denetim kaydı
select tst.as_mfa('00000000-0000-0000-0000-0000000000f1');
select tst.fails($$select public.admin_child_profile('00000000-0000-0000-0000-00000000c001', 'destek talebi')$$, 'destek rolü göremez');
select tst.as_mfa('00000000-0000-0000-0000-0000000000f2');
select tst.fails($$select public.admin_child_profile('00000000-0000-0000-0000-00000000c001', '')$$, 'gerekçe zorunlu');
select tst.check(public.admin_child_profile('00000000-0000-0000-0000-00000000c001', 'inceleme') ->> 'routine' = 'struggle', 'owner görür');
reset role;
select tst.check(exists (select 1 from public.admin_audit where action = 'intake.child_view' and target_id = tst.v('fam')::text), 'denetim kaydı yazıldı');

-- ayrı açık rıza bayrağı: kapalıyken her şey yukarıdaki gibi; açılınca rızasız dokuz soru tutulmaz ve profile girmez
update public.feature_flags set enabled = true where key = 'intake_sensitive_consent';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(public.child_recommendation_profile('00000000-0000-0000-0000-00000000c001') -> 'often' = '[]'
  and public.child_recommendation_profile('00000000-0000-0000-0000-00000000c001') ->> 'routine' = 'struggle', 'rızasız eski yanıt profile girmez, ötekiler durur');
insert into public.intake_answers (child_id, question_key, answer) values ('00000000-0000-0000-0000-00000000c002', 'child_worry', '["every_day"]');
select tst.check(not exists (select 1 from public.intake_answers where child_id = '00000000-0000-0000-0000-00000000c002' and question_key = 'child_worry'), 'rızasız yanıt yazılmaz, hata da vermez');
insert into public.intake_answers (child_id, question_key, answer, consent_version) values ('00000000-0000-0000-0000-00000000c002', 'child_worry', '["every_day"]', 'tanisma-yanitlari-v1');
select tst.check(not exists (select 1 from public.intake_answers where child_id = '00000000-0000-0000-0000-00000000c002' and question_key = 'child_worry'), 'istemcinin yazdığı sürüm izin sayılmaz');
select public.intake_consent_set('00000000-0000-0000-0000-00000000c002', true, 'tanisma-yanitlari-v1', 'ios');
insert into public.intake_answers (child_id, question_key, answer) values ('00000000-0000-0000-0000-00000000c002', 'child_worry', '["every_day"]');
select tst.check(public.child_recommendation_profile('00000000-0000-0000-0000-00000000c002') -> 'often' = '["worry"]', 'rızalı yanıt yazılır ve profile girer');
insert into public.intake_answers (child_id, question_key, answer) values ('00000000-0000-0000-0000-00000000c002', 'child_goals', '["bedtime"]');
select tst.check(public.child_recommendation_profile('00000000-0000-0000-0000-00000000c002') -> 'goals' = '["bedtime"]', 'öteki sorular rıza istemez');
