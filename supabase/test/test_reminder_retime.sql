-- Hatırlatma saati değişen adım aynı gün yeniden hatırlatılır (migrations/20261228100000_reminder_retime.sql).
-- Türkiye saati = UTC+3. 7 Kasım 2026 Cumartesi. Saat verilen çağrılar sabittir; tetikleyici ayrıca gerçek günle denenir.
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

insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000c1', true, '{}');
insert into tst.kv select 'fid', family_id::text from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
insert into public.children (id, family_id, name, avatar)
  values ('00000000-0000-0000-0000-00000000c001', (select v::uuid from tst.kv where k = 'fid'), 'Nazlı', 'kedi');
update public.children set user_id = '00000000-0000-0000-0000-0000000000c1' where id = '00000000-0000-0000-0000-00000000c001';
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, requires_review, reminder, routine_id, routine_title, routine_icon, routine_position)
select x.id::uuid, (select v::uuid from tst.kv where k = 'fid'), x.title, date '2026-11-01', true, 'daily', true, x.rem, x.rid::uuid, x.rt, x.ri, x.pos::smallint
  from (values
    ('00000000-0000-0000-0000-0000000000f1', 'Kitap oku',       '06:30', null, null, null, null),
    ('00000000-0000-0000-0000-0000000000f2', 'Ödev',            '10:00', null, null, null, null),
    ('00000000-0000-0000-0000-0000000000f3', 'Çantanı hazırla', '12:00', null, null, null, null),
    ('00000000-0000-0000-0000-0000000000f4', 'Sofrayı kur',     '18:00', '00000000-0000-0000-0000-00000000aa01', 'Akşam', 'moon', 0),
    ('00000000-0000-0000-0000-0000000000f5', 'Pijamanı giy',    '18:30', '00000000-0000-0000-0000-00000000aa01', 'Akşam', 'moon', 1)
  ) as x (id, title, rem, rid, rt, ri, pos);
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins)
select t.id, '00000000-0000-0000-0000-00000000c001', t.family_id, 'easy', 5 from public.tasks t;
insert into public.push_tokens (token, user_id, app, platform) values ('deneme-anahtar-1', '00000000-0000-0000-0000-0000000000c1', 'child', 'ios');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.parent_set_child_push('00000000-0000-0000-0000-00000000c001', true, '20:30', '07:00', true);
select public.parent_set_child_reminders('00000000-0000-0000-0000-00000000c001', 1::smallint);
select tst.as_user(null);
delete from public.notifications;

-- ebeveyn 7 Kasım'da p_hm'de adımın saatini değiştirir (tetikleyicinin yaptığı, sabit saatle)
create or replace function tst.retime(p_task text, p_to text, p_hm text) returns void language plpgsql as $$
declare t uuid := ('00000000-0000-0000-0000-0000000000' || p_task)::uuid;
begin
  update public.tasks set reminder = p_to where id = t;
  perform public.child_reminder_reopen(t, p_to, ('2026-11-07 ' || p_hm)::timestamp at time zone 'Europe/Istanbul');
end $$;
create or replace function tst.run(p_hm text) returns int language sql as $$
  select public.child_reminders_run(('2026-11-07 ' || p_hm)::timestamp at time zone 'Europe/Istanbul') $$;
create or replace function tst.log(p_task text) returns text language sql as $$
  select string_agg(coalesce(skipped, 'sent') || case when retimed then '*' else '' end, ' ' order by id)
    from public.child_reminder_log where task_id = ('00000000-0000-0000-0000-0000000000' || p_task)::uuid and day = '2026-11-07' $$;

-- 1. sessiz saate takılan adım
select tst.check(tst.run('06:30') = 0 and tst.log('f1') = 'quiet', '06:30 sessiz saat: gitmez');
select tst.check(tst.run('07:05') = 0, 'saat değişmeden yeniden denenmez');
select tst.retime('f1', '07:10', '07:06');
select tst.check(tst.run('07:09') = 0, 'yeni saatinden önce gitmez');
select tst.check(tst.run('07:10') = 1 and tst.log('f1') = 'quiet* sent', 'saati ileri alınan adım yeni saatinde gider');
select tst.check(tst.run('07:11') = 0, 'aynı saat için ikinci kez gitmez');

-- 2. günlük sınıra takılan adım: sınır korunur, artırılıp yeni saat verilince gider
select tst.check(tst.run('10:00') = 0 and tst.log('f2') = 'cap', 'Az (1): ikinci adım sınıra takılır');
select tst.retime('f2', '10:10', '10:05');
select tst.check(tst.run('10:10') = 0 and tst.log('f2') = 'cap* cap', 'sınır değişmediyse yeni saat de gitmez');
update public.child_push_settings set reminder_cap = 3;
select tst.retime('f2', '10:20', '10:15');
select tst.check(tst.run('10:20') = 1, 'Daha çok (3): yeni saatinde gider');

-- 3. gitmiş adım: ileri saatte yeniden gider ve sınıra sayılır; geçmiş saate çekilince gitmez
select tst.retime('f2', '10:10', '10:30');
select tst.check(tst.run('10:30') = 0 and tst.log('f2') = 'cap* cap* sent', 'geçmiş saate çekilen adım yeniden gitmez');
select tst.retime('f2', '11:00', '10:40');
select tst.check(tst.run('11:00') = 1, 'gitmiş adım ileri saatte yeniden hatırlatılır');
select tst.check(tst.run('12:00') = 0 and tst.log('f3') = 'cap', 'eski gönderim de günlük sınıra sayılır (3 dolu)');

-- 4. yapılan adım saati değişse de hatırlatılmaz
insert into public.completions (family_id, task_id, child_id, date, status)
  values ((select v::uuid from tst.kv where k = 'fid'), '00000000-0000-0000-0000-0000000000f3', '00000000-0000-0000-0000-00000000c001', '2026-11-07', 'pending');
update public.child_push_settings set reminder_cap = 3;
delete from public.child_reminder_log where task_id = '00000000-0000-0000-0000-0000000000f1';
select tst.retime('f3', '12:30', '12:10');
select tst.check(tst.run('12:30') = 0 and tst.log('f3') = 'cap* done', 'yapılan adım yeni saatte de hatırlatılmaz');

-- 5. rutine günde bir hatırlatma kuralı saat değişince de geçerli
select tst.check(tst.run('18:00') = 1, 'rutin hatırlatması gider');
select tst.retime('f4', '18:45', '18:10');
select tst.retime('f5', '19:00', '18:10');
select tst.check(tst.run('18:45') = 0 and tst.run('19:00') = 0, 'saatleri kaydırılan rutine ikinci hatırlatma gitmez');

-- 6. seyrelme: aynı günün eski kaydı ayrıca sayılmaz (3 ayrı gün gerekir)
select tst.check(not (select fade from public.child_reminder_fades('00000000-0000-0000-0000-0000000000f2', '00000000-0000-0000-0000-00000000c001', '2026-11-08')),
  'aynı gün iki gönderim iki yapılmayan gün sayılmaz');

-- 7. tetikleyici: ebeveyn adımı düzenleyince bugünün kaydı açılır; başka gün, başka alan ve saati silmek dokunmaz
delete from public.child_reminder_log;
insert into public.child_reminder_log (child_id, family_id, task_id, day, skipped)
select '00000000-0000-0000-0000-00000000c001', t.family_id, t.id, d.day, 'quiet'
  from public.tasks t cross join (select (now() at time zone 'Europe/Istanbul')::date - i as day from generate_series(0, 1) i) d
 where t.id in ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000f2');
update public.tasks set title = 'Kitap okuma', reminder = reminder where id = '00000000-0000-0000-0000-0000000000f1';
select tst.check(not exists (select 1 from public.child_reminder_log where retimed), 'saat değişmediyse kayıt aynı kalır');
update public.tasks set reminder = null where id = '00000000-0000-0000-0000-0000000000f2';
select tst.check(not exists (select 1 from public.child_reminder_log where retimed), 'saati silmek kaydı açmaz');
grant usage on schema tst to authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
set role authenticated;
update public.tasks set reminder = '23:59' where id = '00000000-0000-0000-0000-0000000000f1';
reset role;
select tst.check((select count(*) = 1 and bool_and(day = (now() at time zone 'Europe/Istanbul')::date and task_id = '00000000-0000-0000-0000-0000000000f1')
                    from public.child_reminder_log where retimed), 'ebeveyn saati değiştirince yalnız o adımın bugünkü kaydı açılır');
select tst.check(not has_function_privilege('authenticated', 'public.child_reminder_reopen(uuid, text, timestamptz)', 'execute'), 'işlev uygulamalara kapalı');
