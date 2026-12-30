-- Davetle katılma uçtan uca, yalnız uygulamanın çağırdığı işlevlerle (migrations/20261228180000_family_leave.sql, join_family):
-- kendi ailesi varken ders yapmış, tanışma yanıtlamış ebeveyn eşinin ailesine katılır, ayrılır, yeniden katılır.
\set ON_ERROR_STOP on
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if; raise notice 'ok: %', msg; end $$;
create table if not exists tst.kv (k text primary key, v text);
grant usage on schema tst to anon, authenticated; grant all on tst.kv to authenticated;
grant execute on all functions in schema tst to anon, authenticated;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, 'anne@test.local', '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, 'baba@test.local', '{"nickname":"Baba"}');
insert into public.parent_lessons (key, title, status) values ('katilma1', 'Ders 1', 'published'), ('katilma2', 'Ders 2', 'published');
insert into public.feature_flags (key, enabled, rollout_pct) values ('parent_training', true, 100) on conflict (key) do update set enabled = true, rollout_pct = 100;
insert into public.children (id, family_id, name, avatar) select '00000000-0000-0000-0000-00000000c001', family_id, 'Nazlı', 'kedi' from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';

-- anne: ders, tanışma (biri çocuk için), davet
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.parent_lesson_start('katilma1');
insert into public.intake_answers (question_key, answer) values ('ortak_soru', '["anne"]');
insert into public.intake_answers (child_id, question_key, answer) values ('00000000-0000-0000-0000-00000000c001', 'cocuk_soru', '["evet"]');
insert into tst.kv select 'kod1', code from public.create_invite_code('parent');
insert into tst.kv select 'aile', public.my_family_id()::text;

-- baba: kendi ailesinde iki ders, uygulama günleri, aynı sorunun yanıtı
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select public.parent_lesson_start('katilma1');
select public.parent_lesson_start('katilma2');
select public.parent_lesson_finish('katilma1');
select public.parent_lesson_practice('katilma1', public.tr_today());
insert into public.intake_answers (question_key, answer) values ('ortak_soru', '["baba"]');
insert into tst.kv select 'eski', public.my_family_id()::text;
insert into tst.kv select 'tas', public.parent_stone_balance()::text;
create temp view benim as
  select public.parent_stone_balance()::text as tas,
         (select string_agg(lesson_key || ':' || status, ',' order by lesson_key) from public.parent_lesson_progress where user_id = auth.uid()) as ders,
         (select count(*) from public.parent_lesson_practice where user_id = auth.uid()) as gun,
         (select string_agg(answer::text, ',') from public.intake_answers where user_id = auth.uid()) as yanit;
create temp table once as select * from benim;
select tst.check((select tas::int > 0 and ders like 'katilma1:%,katilma2:%' and gun = 1 and yanit = '["baba"]' from once), 'hazırlık: babanın dersi, taşı, uygulama günü ve yanıtı var');

-- 1) katıl
select public.join_family((select v from tst.kv where k = 'kod1'));
select tst.check(public.my_family_id()::text = (select v from tst.kv where k = 'aile'), '1: katıldı');
select tst.check((select b from benim b) is not distinct from (select o from once o), '1: katılınca ders, gün, taş ve yanıt uygulamada aynı görünür');
select tst.check((select count(*) from public.children) = 1, '1: çocuğu görür');
-- yeni ailede sürdürür
select public.parent_lesson_finish('katilma2');
select public.parent_lesson_practice('katilma2', public.tr_today());
select tst.check((select count(*) from public.parent_lesson_practice where user_id = auth.uid()) = 2, '1: yeni ailede derse devam eder');
drop table once; create temp table once as select * from benim;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check((select count(*) from public.parent_lesson_progress where user_id = auth.uid()) = 1
  and (select string_agg(answer::text, ',' order by question_key) from public.intake_answers where user_id = auth.uid()) = '["evet"],["anne"]', '1: annenin kayıtları değişmedi');
insert into tst.kv select 'kod2', code from public.create_invite_code('parent');
reset role;
select tst.check(not exists (select 1 from public.families where id::text = (select v from tst.kv where k = 'eski')), '1: boşalan aile kalmadı');

-- 2) ayrıl: kendi kayıtları gelir, çocuğunki ve anneninki kalır
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select public.family_leave();
select tst.check((select b from benim b) is not distinct from (select o from once o), '2: ayrılınca ders, gün, taş ve yanıt aynı');
select tst.check((select count(*) from public.children) = 0 and (select count(*) from public.intake_answers) = 1, '2: çocuğu ve annenin yanıtlarını artık göremez');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check((select count(*) from public.intake_answers) = 2 and (select count(*) from public.children) = 1, '2: ailede yalnız annenin yanıtları ve çocuk kalır');
-- ayrılmadan önce üretilen kod kapanmıştır; yenisi gerekir
insert into tst.kv select 'kod3', code from public.create_invite_code('parent');

-- 3) yeniden katıl
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select public.join_family((select v from tst.kv where k = 'kod2'));   -- ret yanıtı döner, hata fırlatmaz
select tst.check(public.my_family_id()::text <> (select v from tst.kv where k = 'aile') and (select count(*) from public.children) = 0, '3: ayrılmadan önceki kod kapalı');
select public.join_family((select v from tst.kv where k = 'kod3'));
select tst.check((select b from benim b) is not distinct from (select o from once o) and (select count(*) from public.children) = 1, '3: geri dönünce hepsi yerinde');
reset role;
