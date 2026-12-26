-- "Çocuğa bildirim" açık gelir (20261227100000_child_push_default_on.sql; Oguz kararı 26 Aralık 2026).
\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.u(n text) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(n, 12, '0'))::uuid $$;
grant usage on schema tst to authenticated;
grant execute on all functions in schema tst to authenticated;

insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  (tst.u('a1'), false, '{"nickname":"Anne"}'), (tst.u('b1'), false, '{"nickname":"Komşu"}'), (tst.u('c1'), true, '{}');

-- Ebeveyn çocuk ekler: hiçbir ayara dokunmadan açık
set role authenticated;
select tst.as_user(tst.u('a1'));
insert into public.children (id, family_id, name, avatar) values (tst.u('c001'), public.my_family_id(), 'Nazlı', 'kedi');
select tst.check((select enabled and quiet_from = '20:30' and quiet_to = '08:00' and school_quiet and reminder_cap = 2 and updated_by is null
                    from public.child_push_settings where child_id = tst.u('c001')), 'yeni çocukta bildirim açık, sessiz saatler ve sınır varsayılan');
select tst.as_user(tst.u('b1'));
select tst.check((select count(*) from public.child_push_settings) = 0, 'başka aile ayarı göremez');
reset role;
update public.children set user_id = tst.u('c1') where id = tst.u('c001');

set role authenticated;
select tst.as_user(tst.u('c1'));
select tst.check((public.child_push_settings_me() ->> 'enabled')::boolean, 'oyun ayarı açık okur, telefonunu kaydeder');
select public.register_push_token(repeat('ab', 32), 'child');
reset role;

-- Hatırlatma ve haber ebeveyn bir şey açmadan çalışır; sessiz saat ve günlük sınır geçerli. 7 Kasım 2026 Cumartesi, Türkiye = UTC+3
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, requires_review, reminder)
  select tst.u('f1'), family_id, 'Kitap oku', '2026-11-01', true, 'daily', true, '18:00' from public.profiles where id = tst.u('a1');
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins)
  select id, tst.u('c001'), family_id, 'easy', 5 from public.tasks where id = tst.u('f1');
select tst.check(public.child_reminders_run('2026-11-07 14:59+00') = 0, '17:59 hatırlatma gitmez');
select tst.check(public.child_reminders_run('2026-11-07 15:00+00') = 1, '18:00 hatırlatma gider');
select tst.check(public.child_push_claim(tst.u('c1'), '2026-11-07 09:00+00'), 'Cumartesi 12:00 haber gider');
select tst.check(not public.child_push_claim(tst.u('c1'), '2026-11-07 10:00+00'), 'aynı gün ikinci haber gitmez');
select tst.check(not public.child_push_claim(tst.u('c1'), '2026-11-08 18:00+00'), 'Pazar 21:00 sessiz saatte gitmez');

-- Hatırlatma sınırını değiştirmek bildirimi kapatmaz
set role authenticated;
select tst.as_user(tst.u('a1'));
select tst.check((public.parent_set_child_reminders(tst.u('c001'), 1::smallint, null) ->> 'enabled')::boolean, 'hatırlatma sınırı değişince bildirim açık kalır');

-- Ebeveyn kapatır: telefon kaydı silinir, hiçbir şey gitmez
select public.parent_set_child_push(tst.u('c001'), false);
reset role;
select tst.check((select count(*) from public.push_tokens where app = 'child') = 0, 'kapatınca telefonun kaydı silinir');
select tst.check(not public.child_push_claim(tst.u('c1'), '2026-11-09 14:00+00') and public.child_reminders_run('2026-11-09 15:00+00') = 0, 'kapalıyken haber ve hatırlatma gitmez');
set role authenticated;
select tst.as_user(tst.u('c1'));
select tst.check(not (public.child_push_settings_me() ->> 'enabled')::boolean, 'oyun ayarı kapalı okur');
reset role;

delete from public.children where id = tst.u('c001');
select tst.check((select count(*) from public.child_push_settings) = 0, 'çocuk silinince ayar da silinir');
