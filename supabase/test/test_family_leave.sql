-- Ebeveyn aileden kendisi ayrılır (migrations/20261228180000_family_leave.sql)
\set ON_ERROR_STOP on

create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.hint(sql text) returns text language plpgsql as $$
declare h text;
begin
  execute sql;
  return 'hata yok';
exception when others then
  get stacked diagnostics h = pg_exception_hint;
  return h;
end $$;
create table if not exists tst.kv (k text primary key, v text);
grant usage on schema tst to anon, authenticated;
grant all on tst.kv to authenticated;
create or replace function tst.fam(u uuid) returns uuid language sql security definer as $$ select family_id from public.profiles where id = u $$;
grant execute on all functions in schema tst to anon, authenticated;

-- a1 aileyi kurdu, a2 davetle katıldı; Nazlı (cihazı cc) ve uzman paylaşımı var. a3 ayrı aile.
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', false, 'ece@test.local', '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  ('00000000-0000-0000-0000-0000000000a1', false, 'anne@test.local', '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, 'baba@test.local', '{"nickname":"Baba"}'),
  ('00000000-0000-0000-0000-0000000000a3', false, 'baska@test.local', '{"nickname":"Başka"}');
insert into auth.users (id, is_anonymous) values ('00000000-0000-0000-0000-0000000000cc', true);
insert into tst.kv values ('aile', tst.fam('00000000-0000-0000-0000-0000000000a1')::text);
insert into public.children (id, family_id, name, avatar) values ('00000000-0000-0000-0000-00000000c001', (select v::uuid from tst.kv where k = 'aile'), 'Nazlı', 'kedi');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'davet', code from public.create_invite_code('parent', null);
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select public.join_family((select v from tst.kv where k = 'davet'));
select tst.check(tst.fam('00000000-0000-0000-0000-0000000000a2')::text = (select v from tst.kv where k = 'aile'), 'hazırlık: iki ebeveynli aile');
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
insert into tst.kv select 'uzman', public.clinic_create_invite('family', 'N') ->> 'code';
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.redeem_clinic_invite_children((select v from tst.kv where k = 'uzman'), array['00000000-0000-0000-0000-00000000c001'::uuid]);
insert into public.abc_events (family_id, child_id, antecedent, behavior, consequence)
  values ((select v::uuid from tst.kv where k = 'aile'), '00000000-0000-0000-0000-00000000c001', 'a', 'b', 'c');
insert into tst.kv select 'cocukkodu', code from public.create_invite_code('child', '00000000-0000-0000-0000-00000000c001');
insert into tst.kv select 'yenidavet', code from public.create_invite_code('parent', null);
reset role;
update public.children set user_id = '00000000-0000-0000-0000-0000000000cc' where id = '00000000-0000-0000-0000-00000000c001';
insert into public.notifications (user_id, app, kind, title, family_id) values
  ('00000000-0000-0000-0000-0000000000a1', 'parent', 'task_done', 'Nazlı bitirdi', (select v::uuid from tst.kv where k = 'aile')),
  ('00000000-0000-0000-0000-0000000000a2', 'parent', 'task_done', 'Nazlı bitirdi', (select v::uuid from tst.kv where k = 'aile')),
  ('00000000-0000-0000-0000-0000000000a1', 'parent', 'nudge', 'Aileden bağımsız', null);
insert into public.parent_stone_ledger (user_id, family_id, amount, reason, ref) values ('00000000-0000-0000-0000-0000000000a1', (select v::uuid from tst.kv where k = 'aile'), 5, 'lesson', gen_random_uuid());
insert into public.parent_lessons (key, title, status) values ('tstders', 'Ders', 'published');
insert into public.parent_lesson_progress (user_id, lesson_key, family_id) values ('00000000-0000-0000-0000-0000000000a1', 'tstders', (select v::uuid from tst.kv where k = 'aile'));
insert into public.parent_lesson_practice (user_id, lesson_key, day, family_id) values ('00000000-0000-0000-0000-0000000000a1', 'tstders', current_date, (select v::uuid from tst.kv where k = 'aile'));
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into public.intake_answers (question_key, answer) values ('tst_soru', '["evet"]');
update public.intake_answers set family_id = gen_random_uuid() where question_key = 'tst_soru';
reset role;
select tst.check((select family_id::text from public.intake_answers where question_key = 'tst_soru') = (select v from tst.kv where k = 'aile'), 'yanıt başka aileye elle taşınamaz');
insert into tst.kv select 'ayak', (select count(*) from public.clinic_links where status = 'active')::text;

-- 1) kimler çağıramaz
select tst.check(not has_function_privilege('anon', 'public.family_leave()', 'execute') and has_function_privilege('authenticated', 'public.family_leave()', 'execute')
  and not has_function_privilege('authenticated', 'public.account_delete_of(uuid)', 'execute'), 'yetkiler');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a3');
select tst.check(tst.hint('select public.family_leave()') = 'last_parent', 'tek ebeveyn ayrılamaz');
select tst.as_user('00000000-0000-0000-0000-0000000000cc');
select tst.check(tst.hint('select public.family_leave()') <> 'hata yok', 'çocuk cihazı aileden ayrılamaz');
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(tst.hint('select public.family_leave()') <> 'hata yok', 'uzman hesabı çağıramaz');

-- 2) aileyi kuran ayrılır: hesabı durur, yeni boş ailesi olur, eski aileden hiçbir şey görmez
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'yeni', public.family_leave() ->> 'family_id';
select tst.check(public.my_family_id()::text = (select v from tst.kv where k = 'yeni') and (select v from tst.kv where k = 'yeni') <> (select v from tst.kv where k = 'aile'), 'ayrılan yeni ailesinde');
select tst.check((select count(*) from public.children) = 0 and (select count(*) from public.abc_events) = 0 and (select count(*) from public.clinic_links) = 0
  and (select count(*) from public.invite_codes) = 0 and (select count(*) from public.profiles) = 1, 'çocuk, davranış kaydı, uzman paylaşımı, davet kodu ve öteki ebeveyn görünmez');
select tst.check((select array_agg(title) from public.notifications) = array['Aileden bağımsız'], 'eski ailenin bildirimleri silindi');
select tst.check((select count(*) from public.families) = 1 and (select setup_completed_at is null and invited_by is null from public.profiles), 'kurulum yeniden başlar');
select tst.check((select sum(amount) from public.parent_stone_ledger) = 5, 'kendi ders taşları onunla gitti');
select tst.check(tst.hint('select public.family_leave()') = 'last_parent', 'yeni ailesinde tek başına, yeniden ayrılamaz');
select tst.check(tst.hint($$insert into public.abc_events (family_id, child_id, antecedent, behavior, consequence)
  values ((select v::uuid from tst.kv where k = 'aile'), '00000000-0000-0000-0000-00000000c001', 'x', 'y', 'z')$$) is distinct from 'hata yok', 'eski aileye yazamaz');
-- elindeki eski kodlar geri dönüş yolu değildir
select tst.check(public.join_family((select v from tst.kv where k = 'yenidavet')) ->> 'error' is not null, 'ayrılmadan önce ürettiği ebeveyn kodu geçmez');
select tst.as_user('00000000-0000-0000-0000-0000000000cc');
select tst.check(public.my_any_family_id()::text = (select v from tst.kv where k = 'aile'), 'çocuk cihazı ailede kalır');

-- 3) kalan aile: hiçbir kayıt eksilmez, haber gider, kuruculuk geçer
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select tst.check((select count(*) from public.children) = 1 and (select count(*) from public.abc_events) = 1, 'kalan ebeveyn bütün kayıtları görür (ayrılanın yazdıkları dahil)');
select tst.check((select count(*) from public.notifications where kind = 'parent_left' and title = 'Anne aileden ayrıldı') = 1
  and (select count(*) from public.notifications where kind = 'task_done') = 1, 'kalan ebeveyne haber gider, kendi bildirimleri durur');
select tst.check((select count(*) from public.profiles) = 1, 'kalan ebeveyn ayrılanı artık görmez');
reset role;
select tst.check((select count(*)::text from public.clinic_links where status = 'active') = (select v from tst.kv where k = 'ayak'), 'uzman paylaşımı sürer');
select tst.check((select created_by from public.families where id::text = (select v from tst.kv where k = 'aile')) = '00000000-0000-0000-0000-0000000000a2', 'kuruculuk kalan ebeveyne geçti');
select tst.check(not exists (select 1 from public.invite_codes where family_id::text = (select v from tst.kv where k = 'aile') and used_at is null and expires_at > now()), 'eski ailenin açık kodları kapandı');
select tst.check((select count(*) from public.app_events where event = 'family.left') = 1, 'ölçüm kaydı');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select tst.check(tst.hint('select public.family_leave()') = 'last_parent', 'kalan tek ebeveyn ayrılamaz');

-- 4) yeni davetle geri dönebilir; boş ailesi silinir
reset role;
select tst.check((select coalesce(sum(amount), 0) from public.parent_stone_ledger where user_id = '00000000-0000-0000-0000-0000000000a1' and family_id::text = (select v from tst.kv where k = 'yeni')) = 5
  and (select count(*) from public.parent_lesson_progress where user_id = '00000000-0000-0000-0000-0000000000a1' and family_id::text = (select v from tst.kv where k = 'yeni')) = 1
  and (select count(*) from public.parent_lesson_practice where user_id = '00000000-0000-0000-0000-0000000000a1' and family_id::text = (select v from tst.kv where k = 'yeni')) = 1
  and (select count(*) from public.intake_answers where user_id = '00000000-0000-0000-0000-0000000000a1' and family_id::text = (select v from tst.kv where k = 'yeni')) = 1, 'ayrılınca ders, taş ve tanışma yanıtları kişiyle gider');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
insert into tst.kv select 'geri', code from public.create_invite_code('parent', null);
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(public.join_family((select v from tst.kv where k = 'geri')) ->> 'family_id' = (select v from tst.kv where k = 'aile'), 'yeni kodla geri katılır');
select tst.check((select count(*) from public.children) = 1, 'geri dönünce kayıtlar görünür');
reset role;
select tst.check(not exists (select 1 from public.families where id::text = (select v from tst.kv where k = 'yeni')), 'boş aile geride kalmaz');
select tst.check((select coalesce(sum(amount), 0) from public.parent_stone_ledger where user_id = '00000000-0000-0000-0000-0000000000a1' and family_id::text = (select v from tst.kv where k = 'aile')) = 5
  and (select count(*) from public.parent_lesson_progress where user_id = '00000000-0000-0000-0000-0000000000a1' and family_id::text = (select v from tst.kv where k = 'aile')) = 1
  and (select count(*) from public.parent_lesson_practice where user_id = '00000000-0000-0000-0000-0000000000a1' and family_id::text = (select v from tst.kv where k = 'aile')) = 1
  and (select count(*) from public.intake_answers where user_id = '00000000-0000-0000-0000-0000000000a1' and family_id::text = (select v from tst.kv where k = 'aile')) = 1, 'geri dönünce de kişide kalır, eski boş aileyle silinmez');

-- 5) iki adımlı doğrulaması açık hesap kodsuz ayrılamaz (öneri 20261228150000 kuruluysa)
do $$ begin
  if to_regprocedure('public.account_mfa_ok()') is not null then
    create table if not exists auth.mfa_factors (id uuid primary key default gen_random_uuid(), user_id uuid not null, status text not null default 'verified');
    insert into auth.mfa_factors (user_id) values ('00000000-0000-0000-0000-0000000000a1');
    update public.feature_flags set enabled = true where key = 'account_mfa';
    perform tst.check(tst.hint('select public.family_leave()') = 'mfa_required', 'doğrulama kodu girilmeden ayrılamaz');
    delete from auth.mfa_factors;
  end if;
end $$;

-- 6) hesap silme aynı aile kilidini kullanır ve bugünkü gibi çalışır
select tst.check((select prosrc like '%from public.families where id = fid for update%' from pg_proc where oid = 'public.account_delete_of(uuid)'::regprocedure)
  and (select prosrc like '%from public.families where id = fid for update%' from pg_proc where oid = 'public.family_leave()'::regprocedure), 'ayrılma ve silme aynı aile kilidinde');
select tst.check((select prosrc like '%from public.clinics c where c.id in%order by c.id for update%' from pg_proc where oid = 'public.account_delete_of(uuid)'::regprocedure), 'hesap silme klinikleri de kilitler (panel düzeltmesi korunur)');
select public.account_delete_of('00000000-0000-0000-0000-0000000000a1');
select tst.check(exists (select 1 from public.children), 'iki ebeveynden biri silinince çocuk kalır');
select public.account_delete_of('00000000-0000-0000-0000-0000000000a2');
select tst.check(not exists (select 1 from public.children) and not exists (select 1 from public.families where id::text = (select v from tst.kv where k = 'aile')), 'son ebeveyn silinince aile silinir');

-- hata kaydının ekran listesi: yalnız iki ad eklendi, uygulama kullanıcısı işlevi çağıramaz
select tst.check(public.app_error_screens('parent') @> array['LeaveFamily', 'Security', 'Aile', 'Welcome'] and cardinality(public.app_error_screens('parent')) = 47
  and cardinality(public.app_error_screens('clinic')) = 21, 'ekran listesi: iki yeni ad, ötekiler duruyor');
select tst.check(not has_function_privilege('authenticated', 'public.app_error_screens(text)', 'execute'), 'ekran listesi istemciye kapalı');
