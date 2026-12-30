-- Aileden ayrılan ya da davet koduyla başka aileye geçen ebeveyn: geride kalan aile kapanır, veri dökümünde eski ailenin kaydı olmaz
-- (migrations/20261228180000_family_leave.sql; bağımsız okuma bulguları, 29 Aralık 2026).
\set ON_ERROR_STOP on
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if; raise notice 'ok: %', msg; end $$;
create or replace function tst.u(n text) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-0000000000' || n)::uuid $$;
create or replace function tst.fam(u uuid) returns uuid language sql security definer as $$ select family_id from public.profiles where id = u $$;
create table if not exists tst.kv (k text primary key, v text);
grant usage on schema tst to anon, authenticated; grant all on tst.kv to authenticated;
grant execute on all functions in schema tst to anon, authenticated;

-- a1 aileyi kurdu, a2 ve a4 aynı ailede; a3 başka aile. Nazlı ilk ailenin çocuğu.
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u('d1'), false, 'ece@test.local', '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  (tst.u('a1'), false, 'anne@test.local', '{"nickname":"Anne"}'), (tst.u('a2'), false, 'baba@test.local', '{"nickname":"Baba"}'),
  (tst.u('a3'), false, 'baska@test.local', '{"nickname":"Başka"}'), (tst.u('a4'), false, 'dede@test.local', '{"nickname":"Dede"}');
insert into tst.kv values ('aile', tst.fam(tst.u('a1'))::text), ('aile3', tst.fam(tst.u('a3'))::text);
insert into public.children (id, family_id, name, avatar) values (tst.u('c1'), tst.fam(tst.u('a1')), 'Nazlı', 'kedi');
update public.profiles set family_id = tst.fam(tst.u('a1')) where id in (tst.u('a2'), tst.u('a4'));
update public.families set created_by = tst.u('a1') where id = tst.fam(tst.u('a1'));

-- a1 ve a2'nin yalnız kişiye bağlı kayıtları: ebeveyn rutini, davranış olayı, eğitim
insert into public.tasks (id, family_id, title, start_date) values (tst.u('e1'), tst.fam(tst.u('a1')), 'ESKIAILE rutini', public.tr_today());
insert into public.parent_assignments (task_id, user_id, family_id) select tst.u('e1'), id, family_id from public.profiles where id in (tst.u('a1'), tst.u('a2'));
insert into public.parent_completions (task_id, user_id, family_id, date) select tst.u('e1'), id, family_id, public.tr_today() from public.profiles where id in (tst.u('a1'), tst.u('a2'));
insert into public.behavior_incidents (family_id, child_id, other_behavior, behavior_title, antecedent, reporter_id)
  select family_id, tst.u('c1'), 'ESKIAILE', 'ESKIAILE', 'ESKIAILE', id from public.profiles where id in (tst.u('a1'), tst.u('a2'));
insert into public.support_edits (family_id, parent_id, request_ref, entity, field, old_value, new_value, reason, admin_id)
  select family_id, id, 'T1', 'child', 'name', 'ESKIAILE', 'Nazlı', 'yazılı istek', tst.u('a3') from public.profiles where id in (tst.u('a1'), tst.u('a2'));
set session_replication_role = replica;   -- yalnız örnek eğitim kaydı için (paylaşım kurmadan)
insert into public.parent_trainings (id, family_id, child_id, parent_id, title, status) select ('00000000-0000-0000-0000-0000000001' || right(id::text, 2))::uuid, family_id, tst.u('c1'), id, 'ESKIAILE eğitimi', 'active'
  from public.profiles where id in (tst.u('a1'), tst.u('a2'));
insert into public.parent_training_tasks (id, training_id, title) select ('00000000-0000-0000-0000-0000000002' || right(id::text, 2))::uuid, id, 'Uygulama' from public.parent_trainings;
insert into public.parent_training_logs (task_id, training_id, family_id, day, reflection, created_by)
  select k.id, t.id, t.family_id, public.tr_today(), 'ESKIAILE', t.parent_id from public.parent_trainings t join public.parent_training_tasks k on k.training_id = t.id;
set session_replication_role = origin;

create function tst.dokum(p text) returns text language sql security definer as $$ select public.data_export_of(tst.u(p))::text $$;
create function tst.iz(p text) returns integer language sql as $$ select (length(d) - length(replace(d, 'ESKIAILE', ''))) / 8 from (select tst.dokum(p) d) x $$;
select tst.check(tst.iz('a1') >= 6 and tst.iz('a2') >= 6 and tst.dokum('a1') like '%' || tst.u('c1') || '%', 'hazırlık: ailedeyken dökümde kendi kayıtları var (' || tst.iz('a1') || ', ' || tst.iz('a2') || ')');

set role authenticated;
select tst.as_user(tst.u('a2'));
insert into tst.kv select 'ebeveynkodu', code from public.create_invite_code('parent');
insert into tst.kv select 'cocukkodu', code from public.create_invite_code('child', tst.u('c1'));
select tst.as_user(tst.u('a3'));
insert into tst.kv select 'kod3', code from public.create_invite_code('parent');

-- 1) a1 (kurucu) kodla a3'ün ailesine geçer; eski ailede a2 ve a4 kalır
select tst.as_user(tst.u('a1'));
select public.join_family((select v from tst.kv where k = 'kod3'));
reset role;
select tst.check(tst.fam(tst.u('a1'))::text = (select v from tst.kv where k = 'aile3'), '1: yeni ailesinde');
select tst.check(not exists (select 1 from public.invite_codes where family_id::text = (select v from tst.kv where k = 'aile') and used_at is null and expires_at > now()), '1: eski ailenin açık kodları kapandı');
select tst.check((select created_by from public.families where id::text = (select v from tst.kv where k = 'aile')) in (tst.u('a2'), tst.u('a4')), '1: kuruculuk kalan ebeveyne geçti');
select tst.check((select parent_id is null from public.parent_trainings where title = 'ESKIAILE eğitimi' and id::text like '%a1') and (select parent_id = tst.u('a2') from public.parent_trainings where id::text like '%a2'), '1: eğitim ailede kaldı, yalnız geçenin bağı kalktı');
select tst.check(not exists (select 1 from public.parent_assignments where user_id = tst.u('a1')) and exists (select 1 from public.parent_assignments where user_id = tst.u('a2')), '1: ataması kalktı, kalanınki durur');
select tst.check((select count(*) from public.parent_completions where user_id = tst.u('a1') and family_id::text = (select v from tst.kv where k = 'aile')) = 1, '1: yaptığı gün eski ailenin geçmişinde');
select tst.check((select count(*) from public.notifications where kind = 'parent_left' and title = 'Anne aileden ayrıldı' and user_id in (tst.u('a2'), tst.u('a4'))) = 2
  and not exists (select 1 from public.notifications where kind = 'parent_left' and user_id in (tst.u('a1'), tst.u('a3'))), '1: kalan iki ebeveyne haber gitti, yeni aileye gitmedi');
select tst.check(tst.iz('a1') = 0 and tst.dokum('a1') not like '%' || tst.u('c1') || '%', '1: dökümünde eski ailenin kaydı yok');
select tst.check(tst.iz('a2') >= 6, '1: kalan ebeveynin dökümü değişmedi');
set role authenticated;
select tst.as_user(tst.u('a1'));
select public.join_family((select v from tst.kv where k = 'ebeveynkodu'));
select tst.check(tst.fam(tst.u('a1'))::text = (select v from tst.kv where k = 'aile3'), '1: bildiği eski kodla geri dönemez');

-- 2) a2 family_leave ile ayrılır
select tst.as_user(tst.u('a2'));
select public.family_leave();
reset role;
select tst.check(tst.iz('a2') = 0 and tst.dokum('a2') not like '%' || tst.u('c1') || '%', '2: ayrılanın dökümünde eski ailenin kaydı yok');
select tst.check((select count(*) from public.behavior_incidents) = 2 and (select count(*) from public.parent_training_logs) = 2, '2: kayıtlar ailede duruyor');
select tst.check((select created_by from public.families where id::text = (select v from tst.kv where k = 'aile')) = tst.u('a4'), '2: kuruculuk son kalana geçti');

-- 3) boş ailesinden geçen (geride kimse yok): aile silinir, haber gitmez
set role authenticated;
select tst.as_user(tst.u('a4'));
insert into tst.kv select 'kod4', code from public.create_invite_code('parent');
insert into tst.kv values ('bos', tst.fam(tst.u('a2'))::text);
select tst.as_user(tst.u('a2'));
select public.join_family((select v from tst.kv where k = 'kod4'));
reset role;
select tst.check(tst.fam(tst.u('a2'))::text = (select v from tst.kv where k = 'aile') and not exists (select 1 from public.families where id::text = (select v from tst.kv where k = 'bos')), '3: boş aile silindi');
select tst.check(tst.iz('a2') >= 4, '3: geri dönünce kendi kayıtları yeniden dökümde (' || tst.iz('a2') || ')');

-- 4) iç işlev istemciye kapalı; kod üretme aileyi kilitleyip yeniden denetler
select tst.check(not has_function_privilege('authenticated', 'public.family_left_behind(uuid, uuid, text)', 'execute') and not has_function_privilege('anon', 'public.family_left_behind(uuid, uuid, text)', 'execute')
  and not has_function_privilege('authenticated', 'public.data_export_of(uuid)', 'execute'), '4: iç işlevler kapalı');
select tst.check((select prosrc ~ 'for share' and prosrc ~ 'my_family_id\(\) is distinct from fid' from pg_proc where proname = 'create_invite_code'), '4: kod üretme ayrılmayı bekler');
