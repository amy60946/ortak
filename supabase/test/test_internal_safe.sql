-- Sunucu içi işler: silinen hesabın izi, yarıda kalan e-postalar, saklama işi (20261228192000_internal_safe.sql)
\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.fails(sql text, msg text, code text default null) returns void language plpgsql as $$
begin
  begin
    execute sql;
  exception when others then
    if code is not null and sqlerrm <> code then raise exception 'TEST BAŞARISIZ (% bekleniyordu, gelen %): %', code, sqlerrm, msg; end if;
    raise notice 'ok (beklenen hata): % → %', msg, sqlerrm;
    return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create table if not exists tst.kv (k text primary key, v text);
create or replace function tst.v(key text) returns text language sql as $$ select v from tst.kv where k = key $$;
create or replace function tst.u(key text) returns uuid language sql as $$ select v::uuid from tst.kv where k = key $$;
-- Türkiye günü + n, saat hh:mm → zaman
create or replace function tst.tr(n int, hm text) returns timestamptz language sql as $$
  select (((now() at time zone 'Europe/Istanbul')::date + n) + hm::time) at time zone 'Europe/Istanbul' $$;
create or replace function tst.day(n int) returns text language sql as $$
  select to_char((now() at time zone 'Europe/Istanbul')::date + n, 'YYYY-MM-DD') $$;

create function tst.id(x text) returns uuid language sql as $$ select ('00000000-0000-0000-0000-0000000000' || x)::uuid $$;
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  (tst.id('d1'), false, '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'), (tst.id('d2'), false, '{"account":"clinician","clinic_name":"Sarı","name":"Dr. Can"}'),
  (tst.id('a1'), false, '{"nickname":"Ayşegül"}'), (tst.id('a2'), false, '{"nickname":"Baba"}');
create function tst.fam(x text default 'a1') returns uuid language sql security definer as $$ select family_id from public.profiles where id = tst.id(x) $$;
create function tst.k(x text default 'd1') returns uuid language sql security definer as $$ select clinic_id from public.clinicians where id = tst.id(x) $$;
grant execute on all functions in schema tst to anon, authenticated;

-- 1. "Davetini kabul etti" bildirimi aileye bağlı; aile hesabını silince ad kalmaz
insert into public.clinic_invites (code, clinic_id, clinician_id, kind, label, parent_name, parent_email, expires_at) values
  ('DVT111', tst.k(), tst.id('d1'), 'family', '', 'Ayşegül', 'a@ornek.test', now() + interval '5 days'),
  ('DVT222', tst.k(), tst.id('d1'), 'family', '', 'Zehra', 'z@ornek.test', now() + interval '5 days');
select public.clinic_invite_claim_for('DVT111', tst.fam(), tst.id('a1'));
select tst.check((select family_id = tst.fam() and title like '%Ayşegül%' from public.notifications where user_id = tst.id('d1') and kind = 'invite_claimed'), 'davet bildirimi aileye bağlı');
select public.account_delete_of(tst.id('a1'));
select tst.check(not exists (select 1 from public.notifications where title like '%Ayşegül%' or body like '%Ayşegül%'), 'hesap silinince uzmanın bildiriminde ad kalmaz');
select tst.check((select claimed_family is null and claimed_at is not null and parent_name = 'Ayşegül' from public.clinic_invites where code = 'DVT111'), 'uzmanın yazdığı davet kaydı duruyor');

-- 2. Kabul edilmiş, kullanılmamış davet: 30 gün + saklama süresi sonunda ad ve e-posta silinir
update public.clinic_invites set claimed_at = now() - interval '35 days' where code = 'DVT111';
select public.retention_run('cron', false);
select tst.check((select parent_name from public.clinic_invites where code = 'DVT111') = 'Ayşegül', 'süre dolmadan silinmez');
update public.clinic_invites set claimed_at = now() - interval '800 days' where code = 'DVT111';
select public.retention_run('cron', false);
select tst.check((select parent_name = '' and parent_email is null from public.clinic_invites where code = 'DVT111'), 'kullanılmamış kabul edilmiş davette ad ve e-posta silinir');
select tst.check((select parent_name from public.clinic_invites where code = 'DVT222') = 'Zehra', 'süren davete dokunulmaz');

-- 3. Uzman hesabını silince ortak klinikte kalan kayıtlarda bağ boşalır
insert into public.children (id, family_id, name, avatar) values (tst.id('c1'), tst.fam('a2'), 'Nazlı', 'kedi');
insert into public.clinic_members (clinic_id, clinician_id, role, status) values (tst.k('d2'), tst.id('d1'), 'member', 'active');
update public.clinics set seat_limit = 3 where id = tst.k('d2');
update public.clinicians set clinic_id = tst.k('d2'), role = 'member' where id = tst.id('d1');   -- ortak klinikte çalışıyor
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, consent_by) values (tst.id('11'), tst.k('d2'), tst.id('d1'), tst.fam('a2'), tst.id('c1'), tst.id('a2'));
select tst.as_user(tst.id('d1'));
insert into public.clinic_target_behaviors (id, clinic_id, link_id, title) values (tst.id('b1'), tst.k('d2'), tst.id('11'), 'Vurma');
insert into public.clinic_routines (id, clinic_id, title, icon, items) values (tst.id('e1'), tst.k('d2'), 'Sabah', 'sun', '[{"title":"Diş"}]');
insert into public.clinic_plan_templates (id, clinic_id, title, content) values (tst.id('e2'), tst.k('d2'), 'Şablon', '{"goal":{"title":"Paylaşma"}}');
insert into public.clinic_behavior_phases (id, clinic_id, link_id, behavior_id, starts_on, label, kind) values (tst.id('e3'), tst.k('d2'), tst.id('11'), tst.id('b1'), public.tr_today(), 'Başlangıç', 'change');
insert into public.clinic_report_targets (id, clinic_id, link_id, behavior_id, measure, bound, value, streak_weeks, review_on) values (tst.id('e4'), tst.k('d2'), tst.id('11'), tst.id('b1'), 'frequency', 'max', 3, 3, public.tr_today() + 30);
select tst.as_user(null);
create function tst.bag() returns text language sql as $$
  select concat_ws(',', (select count(created_by) from public.clinic_target_behaviors), (select count(created_by) from public.clinic_routines where id = tst.id('e1')),
    (select count(created_by) from public.clinic_plan_templates where id = tst.id('e2')), (select count(created_by) from public.clinic_behavior_phases), (select count(created_by) from public.clinic_report_targets)) $$;
select tst.check(tst.bag() = '1,1,1,1,1', 'kayıtları yazan uzman belli: ' || tst.bag());
select tst.as_user(tst.id('d1'));
update public.clinic_target_behaviors set created_by = null where id = tst.id('b1');
select tst.check(tst.bag() = '1,1,1,1,1', 'uzman yazan kişiyi elle boşaltamaz');
select public.account_delete_of(tst.id('d1'));   -- kendi oturumuyla siler
select tst.as_user(null);
select tst.check(tst.bag() = '0,0,0,0,0', 'uzman silinince bağ boşalır: ' || tst.bag());
select tst.check((select count(*) from public.clinic_target_behaviors) + (select count(*) from public.clinic_behavior_phases) + (select count(*) from public.clinic_report_targets) = 3, 'kayıtlar klinikte durur');

-- 4. İlk hatırlatma 10 gün gidemedi: haftada bir denenir, gidince silme takvimi işler
insert into auth.users (id, email, is_anonymous, raw_user_meta_data, created_at) values (tst.id('f1'), 'onaysiz@ornek.test', false, '{"nickname":"Deneme"}', now() - interval '20 days');
insert into public.signup_reminders (user_id, last_day, claimed_at, tried_at, failed) values (tst.id('f1'), public.tr_today() - 5, now() - interval '12 days', now() - interval '3 days', true);
create function tst.sr() returns bigint language sql as $$ select count(*) from public.signup_reminder_retry() where user_id = tst.id('f1') $$;
select tst.check(tst.sr() = 0, 'on günden sonra her gün denenmez');
update public.signup_reminders set tried_at = now() - interval '8 days' where user_id = tst.id('f1');
select tst.check(tst.sr() = 1, 'haftada bir denenir');
select tst.check((select count(*) from public.signup_reminder_take() where user_id = tst.id('f1')) = 1, 'yeniden alınır');
select tst.check((select last_day from public.signup_reminders where user_id = tst.id('f1')) = public.tr_today() + 6, 'yeniden alınınca son gün ileri taşınır');
select tst.check(tst.sr() = 0, 'aynı hafta bir daha alınmaz');

-- 6. Aynı kullanım satırı iki çalışmada bir kez sayılır
insert into public.activity_days (user_id, app, day) values (tst.id('d2'), 'clinic', public.tr_today() - 900);
select public.retention_run('cron', false), public.retention_run('cron', false);
select tst.check((select users from public.usage_daily_totals where day = public.tr_today() - 900 and app = 'clinic' and metric = 'active') = 1, 'eski kullanım satırı bir kez sayıldı');

-- 7. Çok uzun takvim kimliği: "yok say" işareti korunur
insert into public.clinic_calendar_sources (id, clinician_id, clinic_id, url) values (tst.id('71'), tst.id('d2'), tst.k('d2'), 'https://ornek.test/a.ics');
create function tst.al() returns integer language sql as $$
  select public.calendar_import_store(tst.id('71'), jsonb_build_array(jsonb_build_object('uid', repeat('u', 301), 'start', tst.tr(3, '10:00'), 'end', tst.tr(3, '11:00'), 'summary', 'Toplantı')), now(), now() + interval '30 days') $$;
select tst.al();
update public.clinic_external_events set ignored = true;
insert into tst.kv select 'olay', id::text from public.clinic_external_events;
select tst.al();
select tst.check((select count(*) from public.clinic_external_events) = 1 and (select ignored and id = tst.u('olay') from public.clinic_external_events), 'uzun kimlikli etkinlik yeniden yaratılmaz');

-- 7. Aynı doğrulama belgesi silme sırasına bir kez girer
insert into public.clinician_verifications (id, clinician_id, profession, status, file_path) values (tst.id('91'), tst.id('d2'), 'psikolog', 'pending', 'd2/91.pdf');
update public.clinician_verifications set status = 'approved' where id = tst.id('91');
delete from public.clinician_verifications where id = tst.id('91');
select tst.check((select count(*) from public.storage_trash where bucket = 'verify' and path = 'd2/91.pdf') = 1, 'belge silme sırasında bir kez');

-- 8. Onay verilince kendiliğinden kapanan hatırlatma açılmış sayılmaz; kişi okuyunca sayılır
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, requires_review) values (tst.id('81'), tst.fam('a2'), 'Diş fırçala', public.tr_today() - 3, true, 'daily', true);
insert into public.task_assignments (task_id, child_id, family_id, difficulty) values (tst.id('81'), tst.id('c1'), tst.fam('a2'), 'easy');
insert into public.completions (id, family_id, child_id, task_id, date, status) values (tst.id('82'), tst.fam('a2'), tst.id('c1'), tst.id('81'), public.tr_today(), 'pending');
create function tst.nudge(r text) returns bigint language plpgsql as $$
declare n bigint;
begin
  insert into public.notifications (user_id, app, kind, title, body, data, family_id) values (tst.id('a2'), 'parent', 'nudge', 'Onay bekliyor', '', jsonb_build_object('nudge', 'review_waiting', 'ref', r), tst.fam('a2')) returning id into n;
  insert into public.nudge_log (user_id, product, rule_key, ref, result, day, at, notification_id) values (tst.id('a2'), 'parent', (select key from public.nudge_rules where product = 'parent' order by key limit 1), r, 'sent', public.tr_today(), now(), n);
  return n;
end $$;
insert into tst.kv select 'n1', tst.nudge(tst.id('82')::text)::text;
insert into tst.kv select 'n2', tst.nudge('baska')::text;
update public.completions set status = 'approved' where id = tst.id('82');
select tst.check((select read_at is not null from public.notifications where id = tst.v('n1')::bigint), 'onaylanınca hatırlatma kapanır');
select tst.check((select opened_at is null from public.nudge_log where notification_id = tst.v('n1')::bigint), 'kendiliğinden kapanan açılmış sayılmaz');
update public.notifications set read_at = now() where id = tst.v('n2')::bigint;
select tst.check((select opened_at is not null from public.nudge_log where notification_id = tst.v('n2')::bigint), 'kişinin açtığı sayılır');
