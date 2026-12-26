-- Her rutine günde bir hatırlatma (migrations/20261227120000_routine_daily_reminder.sql; Oguz kararı 26 Aralık 2026).
-- Saatler Türkiye saati (+03). 7 Kasım 2026 Cumartesi.
create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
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
grant usage on schema tst to authenticated;
grant all on tst.kv to authenticated;
grant execute on all functions in schema tst to authenticated;

-- a1 ebeveyn, a3 başka ailenin ebeveyni, c1 çocuk cihazı
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a3', false, '{"nickname":"Komşu"}'),
  ('00000000-0000-0000-0000-0000000000c1', true, '{}');
insert into tst.kv select 'fid', family_id::text from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
insert into public.children (id, family_id, name, avatar)
  values ('00000000-0000-0000-0000-00000000c001', (select v::uuid from tst.kv where k = 'fid'), 'Nazlı', 'kedi');

-- sabah rutini 08:00 08:20 08:45 + 11:30 · akşam rutini 19:00 19:40 20:10 · rutinsiz 12:00 15:00 17:00
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, requires_review, reminder, routine_id, routine_title, routine_position)
select ('00000000-0000-0000-0000-0000000000' || k)::uuid, (select v::uuid from tst.kv where k = 'fid'), 'Adım ' || k, date '2026-11-01', true, 'daily', true, saat,
       case left(k, 1) when 'a' then '00000000-0000-0000-0000-00000000aa01'::uuid when 'b' then '00000000-0000-0000-0000-00000000aa02'::uuid end,
       case left(k, 1) when 'a' then 'Sabah rutini' when 'b' then 'Akşam rutini' end, case when left(k, 1) in ('a', 'b') then right(k, 1)::smallint end
  from (values ('a1', '08:00'), ('a2', '08:20'), ('a3', '08:45'), ('a4', '11:30'), ('b1', '19:00'), ('b2', '19:40'), ('b3', '20:10'),
               ('c1', '12:00'), ('c2', '15:00'), ('c3', '17:00')) as x (k, saat);
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins)
select t.id, '00000000-0000-0000-0000-00000000c001', t.family_id, 'easy', 5 from public.tasks t;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'ccode', code from public.create_invite_code('child', '00000000-0000-0000-0000-00000000c001');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.redeem_child_code((select v from tst.kv where k = 'ccode'));
select public.register_push_token('c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1', 'child', 'ios');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.parent_set_child_push('00000000-0000-0000-0000-00000000c001', true, '21:00', '07:00', false);

-- Cumartesi: her rutine bir, rutinsiz adımlara sınır kadar (2)
select tst.check(public.child_reminders_run('2026-11-07 08:05+03') = 1, 'sabah rutini');
select tst.check((select (data ->> 'count')::int from public.notifications where kind = 'task_reminder') = 3, 'sayı: sabahın üç adımı, 11:30 değil');
select tst.check(public.child_reminders_run('2026-11-07 08:21+03') = 0, 'aynı rutin yeniden gitmez');
select tst.check(public.child_reminders_run('2026-11-07 08:50+03') = 0, '30 dakikadan sonraki adım için de gitmez');
select tst.check(public.child_reminders_run('2026-11-07 11:35+03') = 0, 'rutinin öğledeki adımı için de gitmez');
select tst.check((select skipped from public.child_reminder_log where task_id = '00000000-0000-0000-0000-0000000000a4') = 'cap', 'kayıt: rutine bugün gitti');
select tst.check(public.child_reminders_run('2026-11-07 12:05+03') = 1, 'rutinsiz adım');
select tst.check(public.child_reminders_run('2026-11-07 15:05+03') = 1, 'rutinsiz ikinci adım');
select tst.check(public.child_reminders_run('2026-11-07 17:05+03') = 0, 'rutinsiz adımların günlük sınırı doldu');
select tst.check(public.child_reminders_run('2026-11-07 19:05+03') = 1, 'akşam rutinine sıra gelir');
select tst.check(public.child_reminders_run('2026-11-07 19:45+03') = 0, 'akşam rutini ikinci kez gitmez');
select tst.check(public.child_reminders_run('2026-11-07 20:15+03') = 0, 'akşam rutini üçüncü kez gitmez');

-- Pazar: ilk adım yapıldıysa hatırlatma, yapılmamış sıradaki adımın saatinde (erken gitmez)
insert into public.completions (task_id, child_id, family_id, date, status)
values ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000c001', (select v::uuid from tst.kv where k = 'fid'), '2026-11-08', 'pending');
select tst.check(public.child_reminders_run('2026-11-08 08:05+03') = 0, 'yapılan adım için gitmez, sonrakinin saati beklenir');
select tst.check(public.child_reminders_run('2026-11-08 08:21+03') = 1, 'sıradaki adımın saatinde gider');
select tst.check((select (data ->> 'count')::int from public.notifications where kind = 'task_reminder' order by id desc limit 1) = 2, 'sayı: kalan iki adım');
select tst.check(public.child_reminders_run('2026-11-08 19:05+03') = 1, 'akşam');

-- Pazartesi: rutinin başı sessiz saatte, devamı değil
update public.child_push_settings set quiet_to = '08:15';
select tst.check(public.child_reminders_run('2026-11-09 08:05+03') = 0, 'sessiz saatte gitmez');
select tst.check((select count(*) from public.child_reminder_log where day = '2026-11-09' and skipped = 'quiet') = 1, 'yalnız saati gelen adım atlanır');
select tst.check(public.child_reminders_run('2026-11-09 08:21+03') = 1, 'sessiz saatten sonraki adımda gider');
select tst.check(public.child_reminders_run('2026-11-09 19:05+03') = 1, 'akşam, üçüncü gün');

-- Salı: akşam rutini üç gün yapılmadı → gün aşırı, ebeveyne rutin için TEK not
select tst.check(public.child_reminders_run('2026-11-10 19:05+03') = 0, 'seyrelme');
select tst.check(public.child_reminders_run('2026-11-10 19:45+03') = 0, 'seyrelme, ikinci adım');
select tst.check(public.child_reminders_run('2026-11-10 20:15+03') = 0, 'seyrelme, üçüncü adım');
select tst.check((select count(*) from public.notifications where kind = 'child_reminder_quiet' and user_id = '00000000-0000-0000-0000-0000000000a1') = 1, 'rutin başına bir not');
select tst.check(public.child_reminders_run('2026-11-11 19:05+03') = 1, 'gün aşırı gönderilir');

-- rutinin bütün adımları yapıldıysa hiç gitmez
insert into public.completions (task_id, child_id, family_id, date, status)
select id, '00000000-0000-0000-0000-00000000c001', family_id, '2026-11-12', 'approved' from public.tasks where routine_id = '00000000-0000-0000-0000-00000000aa02';
select tst.check(public.child_reminders_run('2026-11-12 19:05+03') = 0, 'hepsi yapıldı');
select tst.check(public.child_reminders_run('2026-11-12 20:15+03') = 0, 'hepsi yapıldı, son adım');

set role authenticated;
select tst.fails($$select public.child_reminders_run()$$, 'ebeveyn gönderim işini çağıramaz');
select tst.fails($$select public.child_reminder_part('08:00')$$, 'yardımcı işlev dışarı kapalı');
reset role;
