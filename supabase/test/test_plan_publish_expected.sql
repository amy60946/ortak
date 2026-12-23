-- 20261222230000_plan_publish_expected.sql: görülmeyen taslak aileye gitmez (kurulum test_plan_publish_selected.sql ile aynı)
-- ailede eski hâlinde kalır, gerisi tek bildirimle gider; değişiklik yoksa bildirim gitmez; yetki.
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
  begin execute sql;
  exception when others then raise notice 'ok (beklenen hata): % → %', msg, sqlerrm; return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
-- RLS'siz okuyucular (test için)
create or replace function tst.nc(u uuid) returns integer language sql security definer as $$
  select count(*)::integer from public.notifications where user_id = u and kind in ('care_plan_shared', 'clinic_suggestion') $$;
create or replace function tst.gpub(g uuid) returns jsonb language sql security definer as $$
  select pub from public.clinic_goals where id = g $$;
create or replace function tst.mpub(m uuid) returns jsonb language sql security definer as $$
  select pub from public.care_modules where id = m $$;
create or replace function tst.st(t text) returns text language sql security definer as $$
  select string_agg(distinct status, ',') from public.clinic_task_suggestions where title = t $$;
grant usage on schema tst to authenticated;
grant execute on all functions in schema tst to authenticated;

-- ebeveyn a1, klinik sahibi d1, başka klinik d9
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000d1', false, '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  ('00000000-0000-0000-0000-0000000000d9', false, '{"account":"clinician","clinic_name":"Başka","name":"Dr. Can"}');
insert into public.children (id, family_id, name, avatar)
  select '00000000-0000-0000-0000-00000000c0de', family_id, 'Mira', 'tavşan' from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, consent_by)
  select '00000000-0000-0000-0000-0000000011a1', m.clinic_id, m.id, c.family_id, c.id, '00000000-0000-0000-0000-0000000000a1'
  from public.clinicians m, public.children c where m.id = '00000000-0000-0000-0000-0000000000d1' and c.id = '00000000-0000-0000-0000-00000000c0de';

set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
-- iki aileye açık hedef, iki hedefe bağlı bir program, bir rutin paketi (2 görev) ve bir tek görev taslağı
insert into public.clinic_goals (id, link_id, clinic_id, title, shared) values
  ('00000000-0000-0000-0000-0000000060a1', '00000000-0000-0000-0000-0000000011a1', public.my_clinic_id(), 'Sabah rutini', true),
  ('00000000-0000-0000-0000-0000000060a2', '00000000-0000-0000-0000-0000000011a1', public.my_clinic_id(), 'Ödev odağı', true);
insert into public.care_modules (id, link_id, clinic_id, title, status) values
  ('00000000-0000-0000-0000-0000000070a1', '00000000-0000-0000-0000-0000000011a1', public.my_clinic_id(), 'Övgü', 'active');
insert into public.care_module_goals (module_id, goal_id) values
  ('00000000-0000-0000-0000-0000000070a1', '00000000-0000-0000-0000-0000000060a1'),
  ('00000000-0000-0000-0000-0000000070a1', '00000000-0000-0000-0000-0000000060a2');
insert into public.clinic_task_suggestions (link_id, clinic_id, family_id, child_id, title, emoji, status, routine_group, routine_title, routine_position, goal_id, created_by)
  select l.id, l.clinic_id, l.family_id, l.child_id, x.t, '⭐', 'draft', '00000000-0000-0000-0000-0000000077a1', 'Güne hazır sabah', x.p,
         '00000000-0000-0000-0000-0000000060a1', auth.uid()
  from public.clinic_links l, (values ('Yatağını topla', 0), ('Dişlerini fırçala', 1)) as x(t, p)
  where l.id = '00000000-0000-0000-0000-0000000011a1';
insert into public.clinic_task_suggestions (link_id, clinic_id, family_id, child_id, title, emoji, status, created_by)
  select l.id, l.clinic_id, l.family_id, l.child_id, 'Çantanı hazırla', '🎒', 'draft', auth.uid()
  from public.clinic_links l where l.id = '00000000-0000-0000-0000-0000000011a1';

reset role;
create or replace function tst.pub(e text) returns void language sql as $$ select public.care_plan_publish_selected('00000000-0000-0000-0000-0000000011a1', '{}', e) $$;
create or replace function tst.tok() returns text language sql as $$ select public.care_plan_draft_token('00000000-0000-0000-0000-0000000011a1') $$;
create or replace function tst.degisti(e text, msg text) returns void language plpgsql as $$
declare h text;
begin
  begin perform tst.pub(e); exception when others then get stacked diagnostics h = pg_exception_hint; end;
  perform tst.check(h is not distinct from 'drafts_changed', msg);
end $$;
create or replace function tst.yap(q text) returns void language plpgsql security definer as $$ begin execute q; end $$;
create table tst.t (k text primary key, v text);
grant all on tst.t to authenticated;
grant execute on all functions in schema tst to authenticated;
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
insert into tst.t values ('t1', tst.tok());
select tst.check(tst.tok() = (select v from tst.t where k = 't1'), 'değişiklik yokken imza aynı');

select tst.yap($$update public.clinic_task_suggestions set title = 'Çantanı akşam hazırla' where title = 'Çantanı hazırla'$$);
select tst.degisti((select v from tst.t where k = 't1'), 'değişen öneri: gönderilmez');
select tst.check(tst.gpub('00000000-0000-0000-0000-0000000060a1') is null and tst.st('Çantanı akşam hazırla') = 'draft'
  and tst.nc('00000000-0000-0000-0000-0000000000a1') = 0, 'reddedilince hiçbir şey aileye gitmez');

insert into tst.t values ('t1b', tst.tok());
select tst.yap($$update public.clinic_goals set title = 'Ara' where id = '00000000-0000-0000-0000-0000000060a1'$$);
select tst.yap($$update public.clinic_goals set title = 'Sabah rutini' where id = '00000000-0000-0000-0000-0000000060a1'$$);
select tst.degisti((select v from tst.t where k = 't1b'), 'değişip eski hâline dönen hedef de fark edilir');
insert into tst.t values ('t2', tst.tok());
select tst.yap($$update public.clinic_goals set title = 'Sabah düzeni' where id = '00000000-0000-0000-0000-0000000060a1'$$);
select tst.degisti((select v from tst.t where k = 't2'), 'değişen hedef: gönderilmez');
insert into tst.t values ('t3', tst.tok());
select tst.yap($$delete from public.care_module_goals where goal_id = '00000000-0000-0000-0000-0000000060a2'$$);
select tst.degisti((select v from tst.t where k = 't3'), 'programın hedefi değişti: gönderilmez');
insert into tst.t values ('t4', tst.tok());
insert into public.clinic_goals (link_id, clinic_id, title, shared) values ('00000000-0000-0000-0000-0000000011a1', public.my_clinic_id(), 'Yeni hedef', true);
select tst.degisti((select v from tst.t where k = 't4'), 'yeni eklenen hedef: gönderilmez');

select tst.as_user('00000000-0000-0000-0000-0000000000d9');
select tst.fails($$select tst.tok()$$, 'başka klinik imza alamaz');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.fails($$select tst.tok()$$, 'ebeveyn imza alamaz');

select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.pub(tst.tok());
select tst.check(tst.gpub('00000000-0000-0000-0000-0000000060a1') ->> 'title' = 'Sabah düzeni' and tst.st('Çantanı akşam hazırla') = 'pending',
  'güncel imzayla gönderilir');
insert into tst.t values ('t5', tst.tok());
select tst.check(tst.tok() = (select v from tst.t where k = 't5'), 'gönderimden sonra imza kararlı');
-- eski çağrı (p_expected yok) aynen çalışır
select tst.yap($$update public.clinic_goals set title = 'Ödev düzeni' where id = '00000000-0000-0000-0000-0000000060a2'$$);
select public.care_plan_publish_selected('00000000-0000-0000-0000-0000000011a1', '{}');
select tst.check(tst.gpub('00000000-0000-0000-0000-0000000060a2') ->> 'title' = 'Ödev düzeni', 'eski çağrı aynen çalışır');
select 'TAMAM: test_plan_publish_expected' as sonuc;
