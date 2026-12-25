-- Adım ve rutin bildirimleri (migrations/20261225230000_routine_notifications.sql): tekli adım hemen, rutin bitince tek, yarım kalan rutin akşam.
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
-- çocuğun işareti (n: adım, c: çocuk)
create or replace function tst.mark(c integer, n integer, s text, d date default public.tr_today()) returns void language plpgsql as $$
begin
  perform tst.as_user(('00000000-0000-0000-0000-0000000000c' || c)::uuid);
  perform public.child_set_status(('00000000-0000-0000-0000-000000007a0' || n)::uuid, d, s);
end $$;
-- telefona giden / listedeki satırlar
create or replace function tst.n(c integer, k text, p boolean default null) returns integer language sql security definer as $$
  select count(*)::integer from public.notifications where app = 'parent' and kind = k
     and child_id = ('00000000-0000-0000-0000-00000000c00' || c)::uuid and (p is null or push = p) $$;
create or replace function tst.last(c integer, k text) returns public.notifications language sql security definer as $$
  select * from public.notifications where app = 'parent' and kind = k
     and child_id = ('00000000-0000-0000-0000-00000000c00' || c)::uuid order by id desc limit 1 $$;
grant usage on schema tst to anon, authenticated, service_role;
grant all on tst.kv to authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;

insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000c1', true, '{}'),
  ('00000000-0000-0000-0000-0000000000c2', true, '{}'),
  ('00000000-0000-0000-0000-0000000000c3', true, '{}'),
  ('00000000-0000-0000-0000-0000000000c4', true, '{}');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check((public.parent_notification_prefs() ->> 'step_done')::boolean, '0: adım bildirimi varsayılan açık');
insert into public.children (id, family_id, name, avatar)
  select ('00000000-0000-0000-0000-00000000c00' || i)::uuid, public.my_family_id(), n, 'kedi'
    from (values (1, 'Nazlı'), (2, 'Efe'), (3, 'Ada'), (4, 'Can')) v(i, n);
-- 1–5 "Okul dönüşü" rutini, 6–7 "Uyku" rutini, 8–9 tek adım
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, repeat_days, requires_review, routine_id, routine_title, routine_position)
  select ('00000000-0000-0000-0000-000000007a0' || i)::uuid, public.my_family_id(), 'Adım ' || i, public.tr_today() - 3, true, 'daily', '{}', true,
         case when i <= 5 then '00000000-0000-0000-0000-00000000e001'::uuid when i <= 7 then '00000000-0000-0000-0000-00000000e002'::uuid end,
         case when i <= 5 then 'Okul dönüşü' when i <= 7 then 'Uyku' end, case when i <= 7 then i end
    from generate_series(1, 9) i;
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins)
  select t.id, c.id, public.my_family_id(), 'easy', 5 from public.tasks t, public.children c;
insert into tst.kv select 'k' || i, (select code from public.create_invite_code('child', ('00000000-0000-0000-0000-00000000c00' || i)::uuid))
  from generate_series(1, 4) i;
do $$ begin
  for i in 1..4 loop
    perform tst.as_user(('00000000-0000-0000-0000-0000000000c' || i)::uuid);
    perform public.redeem_child_code(tst.v('k' || i));
  end loop;
end $$;

-- 1. Tek adım hemen telefona gider (Yaptım ve Yapamam)
select tst.mark(1, 8, 'pending');
select tst.check(tst.n(1, 'task_done', true) = 1, '1: tek adım telefona gider');

-- 2. Rutin adımları tek tek gitmez; 4 yapıldı + 1 yapılamadı → tek bildirim
select tst.mark(1, 1, 'pending');
select tst.mark(1, 2, 'pending');
select tst.mark(1, 3, 'declined');
select tst.mark(1, 4, 'pending');
select tst.check(tst.n(1, 'task_done', false) = 3 and tst.n(1, 'task_declined', false) = 1, '2: rutin adımları yalnız listede');
select tst.check(tst.n(1, 'routine_done') = 0, '2: rutin bitmeden bildirim yok');
select tst.mark(1, 5, 'pending');
select tst.check(tst.n(1, 'routine_done', true) = 1, '2: rutin bitince tek bildirim');
select tst.check((tst.last(1, 'routine_done')).title = 'Nazlı rutini bitirdi: Okul dönüşü', '2: başlık ' || (tst.last(1, 'routine_done')).title);
select tst.check((tst.last(1, 'routine_done')).body = 'Onayını bekleyen 4 adım var. 1 adımı yapamadı.', '2: gövde ' || (tst.last(1, 'routine_done')).body);

-- 3. Geri alıp yeniden işaretlemek ikinci rutin bildirimi üretmez; geri alma telefona gitmez
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
delete from public.completions where task_id = '00000000-0000-0000-0000-000000007a05' and child_id = '00000000-0000-0000-0000-00000000c001';
select tst.check(tst.n(1, 'task_undone', true) = 0, '3: geri alma yalnız listede');
select tst.mark(1, 5, 'pending');
select tst.check(tst.n(1, 'routine_done') = 1, '3: ikinci rutin bildirimi yok');

-- 4. Rutinin bütün bekleyenleri onaylanınca bildirim okunur; biri beklerken okunmaz
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.review_completion(('00000000-0000-0000-0000-000000007a0' || i)::uuid, '00000000-0000-0000-0000-00000000c001', public.tr_today(), 'approved', null)
  from generate_series(1, 4) i where i <> 3;
select tst.check((tst.last(1, 'routine_done')).read_at is null, '4: bekleyen varken okunmadı');
select public.review_completion('00000000-0000-0000-0000-000000007a05', '00000000-0000-0000-0000-00000000c001', public.tr_today(), 'approved', null);
select tst.check((tst.last(1, 'routine_done')).read_at is not null, '4: hepsi onaylanınca okundu (tek adım beklese de)');

-- 5. Günün son işareti rutini de bitirir → telefona yalnız gün özeti
select tst.mark(1, 9, 'declined');
select tst.check(tst.n(1, 'task_declined', true) = 1, '5: tek adımda Yapamam telefona gider');
select tst.mark(1, 6, 'pending');
select tst.mark(1, 7, 'pending');
select tst.check(tst.n(1, 'day_complete', true) = 1, '5: gün özeti gitti');
select tst.check(tst.n(1, 'routine_done') = 2 and tst.n(1, 'routine_done', true) = 1, '5: aynı işarette rutin bildirimi yalnız listede');

-- 6. Yarım kalan rutin: Efe 5 adımın 3'ünü yanıtlar (2 Yaptım, 1 Yapamam), Uyku'ya hiç başlamaz
select tst.mark(2, 1, 'pending');
select tst.mark(2, 2, 'pending');
select tst.mark(2, 3, 'declined');
-- Ada iki rutinde de yarım; Can hiç başlamadı
select tst.mark(3, 1, 'pending');
select tst.mark(3, 6, 'pending');
reset role;
select tst.as_user(null);
create or replace function tst.at(t time) returns timestamptz language sql as $$ select (public.tr_today() + t) at time zone 'Europe/Istanbul' $$;
update public.completion_events set at = tst.at('21:20') where child_id = '00000000-0000-0000-0000-00000000c002' and actor = 'child';
update public.completion_events set at = tst.at('19:00') where child_id = '00000000-0000-0000-0000-00000000c003' and actor = 'child';
select tst.check(public.routine_left_run(tst.at('21:20')) = 0, '6: 21.30''dan önce gitmez');
select tst.check(public.routine_left_run(tst.at('21:30')) = 1 and tst.n(3, 'routine_left', true) = 1 and tst.n(2, 'routine_left') = 0, '6: hâlâ işaretleyen çocuk beklenir');
select tst.check(public.routine_left_run(tst.at('21:50')) = 1 and tst.n(2, 'routine_left', true) = 1, '6: 20 dakika sessizlikten sonra gider');
select tst.check(public.routine_left_run(tst.at('22:20')) = 0, '6: günde bir kez');
select tst.check(tst.n(4, 'routine_left') = 0 and tst.n(1, 'routine_left') = 0, '6: hiç başlamayan ve bitiren için gitmez');
select tst.check((tst.last(2, 'routine_left')).title = 'Efe için yarım kalan rutin: Okul dönüşü', '6: başlık ' || (tst.last(2, 'routine_left')).title);
select tst.check((tst.last(2, 'routine_left')).body = '2 adım yapıldı, 1 adım yapılamadı, 2 adım yanıtsız. Onayını bekleyen 2 adım var.', '6: gövde ' || (tst.last(2, 'routine_left')).body);
select tst.check((tst.last(3, 'routine_left')).title = 'Ada için yarım kalan 2 rutin', '6: iki rutin tek bildirim');
select tst.check((tst.last(3, 'routine_left')).body = 'Okul dönüşü: 1 adım yapıldı, 4 adım yanıtsız. Uyku: 1 adım yapıldı, 1 adım yanıtsız. Onayını bekleyen 2 adım var.', '6: gövde ' || (tst.last(3, 'routine_left')).body);
select tst.check(public.routine_left_run(tst.at('23:00')) = 0, '6: 22.40''tan sonra gitmez');

-- 7. Özetten sonra bitirirse rutin bildirimi gider
set role authenticated;
select tst.mark(2, 4, 'pending');
select tst.mark(2, 5, 'pending');
select tst.check(tst.n(2, 'routine_done', true) = 1, '7: sonradan biten rutin bildirilir');

-- 8. Ayar kapalıysa hepsi yalnız listede; ebeveynin kendi kaydı bildirim üretmez
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.parent_notification_prefs_set('step_done', false);
select tst.mark(4, 8, 'pending');
select tst.mark(4, 6, 'pending');
select tst.mark(4, 7, 'pending');
select tst.check(tst.n(4, 'task_done', true) = 0 and tst.n(4, 'routine_done', false) = 1, '8: ayar kapalı, telefona gitmez');

-- 9. Sel koruması: adım haberleri saatte 30
reset role;
insert into public.notification_push_log (sender_id, user_id, kind)
  select '00000000-0000-0000-0000-0000000000c3', '00000000-0000-0000-0000-0000000000a1', 'task_done' from generate_series(1, 28);
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.parent_notification_prefs_set('step_done', true);
select tst.mark(3, 8, 'pending');
select tst.mark(3, 9, 'pending');
select tst.check(tst.n(3, 'task_done', true) = 2, '9: 30''a kadar gider');
select tst.mark(3, 7, 'pending');
select tst.check(tst.n(3, 'routine_done', false) = 1, '9: 30''dan sonra yalnız listede');

-- 10. İstemci iç işlevleri çağıramaz
reset role;
select tst.check(not has_function_privilege('authenticated', 'public.routine_left_run(timestamptz)', 'execute')
             and not has_function_privilege('authenticated', 'public.child_routine_days(uuid, date)', 'execute')
             and not has_function_privilege('anon', 'public.routine_left_run(timestamptz)', 'execute'), '10: iç işlevler kapalı');
select tst.check(position('routine_left' in pg_get_functiondef('public.nudge_candidates(timestamptz, boolean, boolean)'::regprocedure)) > 0,
  '10: rutin bildirimi giden adım için ayrıca "onay bekliyor" hatırlatması gitmez');
