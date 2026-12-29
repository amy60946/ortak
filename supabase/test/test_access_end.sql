-- Erişim bitince eski bildirimler ve bekleyen işler kalmaz (20261228161000_access_end.sql)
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
grant usage on schema tst to anon, authenticated, service_role;
grant all on tst.kv to authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;


create function tst.id(x text) returns uuid language sql as $$ select ('00000000-0000-0000-0000-0000000000' || x)::uuid $$;
grant execute on function tst.id(text) to anon, authenticated;
-- Mavi klinik: d1 sahip, d2 sorumlu uzman, d3 ilgisiz ekip üyesi. Yeşil klinik: d9. a1 ailesi: Nazlı, Can; a2 aynı ailenin ikinci ebeveyni; a9 başka aile
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  (tst.id('d1'), false, '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  (tst.id('d2'), false, '{"account":"clinician","clinic_name":"İki","name":"Dr. Su"}'),
  (tst.id('d3'), false, '{"account":"clinician","clinic_name":"Üç","name":"Dr. Efe"}'),
  (tst.id('d9'), false, '{"account":"clinician","clinic_name":"Yeşil","name":"Dr. Can"}'),
  (tst.id('a1'), false, '{"nickname":"Anne"}'), (tst.id('a2'), false, '{"nickname":"Baba"}'), (tst.id('a9'), false, '{"nickname":"Teyze"}'),
  (tst.id('e1'), true, '{}'), (tst.id('e2'), true, '{}');
create function tst.fam(x text) returns uuid language sql security definer as $$ select family_id from public.profiles where id = tst.id(x) $$;
grant execute on function tst.fam(text) to anon, authenticated;
insert into tst.kv select 'mavi', clinic_id::text from public.clinicians where id = tst.id('d1');
insert into tst.kv select 'yesil', clinic_id::text from public.clinicians where id = tst.id('d9');
update public.clinics set plan = 'clinic', seat_limit = 5, period_end = now() + interval '30 days' where id in (tst.u('mavi'), tst.u('yesil'));
insert into public.clinic_members (clinic_id, clinician_id, role, status) values
  (tst.u('mavi'), tst.id('d2'), 'member', 'active'), (tst.u('mavi'), tst.id('d3'), 'member', 'active'), (tst.u('yesil'), tst.id('d2'), 'member', 'active');
update public.clinicians set clinic_id = tst.u('mavi'), role = 'member' where id in (tst.id('d2'), tst.id('d3'));
update public.profiles set family_id = tst.fam('a1') where id = tst.id('a2');
insert into public.children (id, family_id, name, avatar) values (tst.id('c1'), tst.fam('a1'), 'Nazlı', 'kedi'), (tst.id('c2'), tst.fam('a1'), 'Can', 'kedi');
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, consent_by) values
  (tst.id('11'), tst.u('mavi'), tst.id('d2'), tst.fam('a1'), tst.id('c1'), tst.id('a1')),
  (tst.id('12'), tst.u('mavi'), tst.id('d2'), tst.fam('a1'), tst.id('c2'), tst.id('a1'));
delete from public.notifications;
create function tst.n(who text, k text default null) returns int language sql security definer as $$
  select count(*)::int from public.notifications where user_id = tst.id(who) and (k is null or kind = k) $$;
create function tst.note(who text, k text, child text, d jsonb default '{}') returns void language sql as $$
  insert into public.notifications (user_id, app, kind, title, body, data, child_id)
  values (tst.id(who), 'clinic', k, 'x', '', jsonb_build_object('clinic_id', tst.v('mavi')) || d, tst.id(child)) $$;

-- 1. Uzmanı kalmamış randevu: aile yanıtı danışanı görebilene gider, ilgisiz üyeye gitmez; danışansız seans yalnız klinik sahibine
insert into public.clinic_sessions (id, clinic_id, clinician_id, link_id, starts_at, duration_min, kind, mode, visible_to_family, created_by) values
  (tst.id('51'), tst.u('mavi'), null, tst.id('11'), now() + interval '5 days', 45, 'individual', 'in_person', true, tst.id('d1')),
  (tst.id('52'), tst.u('mavi'), null, null, now() + interval '6 days', 45, 'individual', 'in_person', false, tst.id('d1')),
  (tst.id('53'), tst.u('mavi'), tst.id('d2'), tst.id('11'), now() - interval '2 days', 45, 'individual', 'in_person', true, tst.id('d1'));
select public.session_notify_clinician(tst.id('51'), 'session_unavailable', 'Aile gelemiyor', 'özel açıklama');
select tst.check(tst.n('d2') = 1 and tst.n('d3') = 0 and tst.n('d1') = 0, 'uzmansız randevunun haberi yalnız sorumluya');
-- sorumlusu değişmiş danışanın randevusu eski uzmanda kalmış olsa da haber yeni sorumluya gider
insert into public.clinic_sessions (id, clinic_id, clinician_id, link_id, starts_at, duration_min, kind, mode, visible_to_family, created_by) values
  (tst.id('54'), tst.u('mavi'), tst.id('d3'), tst.id('11'), now() + interval '7 days', 45, 'individual', 'in_person', true, tst.id('d1'));
select public.session_notify_clinician(tst.id('54'), 'session_unavailable', 'Aile gelemiyor', '');
select tst.check(tst.n('d2') = 2 and tst.n('d3') = 0, 'eski sorumluya gitmez, yenisine gider');
delete from public.notifications where user_id = tst.id('d2') and data ->> 'session_id' = tst.id('54')::text;
delete from public.clinic_sessions where id = tst.id('54');
select public.session_notify_clinician(tst.id('52'), 'session_unavailable', 'Not', '');
select tst.check(tst.n('d1') = 1 and tst.n('d3') = 0 and tst.n('d2') = 1, 'danışansız seans yalnız sahibine');

-- 2. Tek kişilik pakete düşen klinikte üyelere danışan bildirimi gitmez, sahibine gider
update public.clinics set seat_limit = 1 where id = tst.u('mavi');
select tst.check((select array_agg(x) from public.clinic_link_recipients(tst.id('11')) x) = array[tst.id('d1')], 'koltuk sınırı: alıcı yalnız sahip');
update public.clinics set seat_limit = 5 where id = tst.u('mavi');

-- 3. Paylaşım durunca o çocuğun bildirimleri silinir (toplu bildirim dahil), kardeşininki ve "durduruldu" haberi kalır
delete from public.notifications;
select tst.note('d2', 'abc_event', 'c1'), tst.note('d2', 'abc_event', 'c2', jsonb_build_object('items', jsonb_build_array(jsonb_build_object('abc_id', 1, 'child_id', tst.id('c2')), jsonb_build_object('abc_id', 2, 'child_id', tst.id('c1'))))),
       tst.note('d2', 'behavior_incident', 'c2'), tst.note('d1', 'abc_event', 'c1');
insert into public.notifications (user_id, app, kind, title, body, data) values (tst.id('d2'), 'clinic', 'clinic_shared', '2 çocuk paylaşıldı', 'Nazlı, Can',
  jsonb_build_object('clinic_id', tst.v('mavi'), 'links', jsonb_build_array(jsonb_build_object('child_id', tst.id('c1')), jsonb_build_object('child_id', tst.id('c2')))));
select tst.as_user(tst.id('a1'));
set role authenticated;
select public.revoke_clinic_link(tst.id('11'));
reset role;
select tst.check(tst.n('d2', 'abc_event') = 0 and tst.n('d2', 'clinic_shared') = 0 and tst.n('d2', 'behavior_incident') = 1 and tst.n('d1', 'abc_event') = 0 and tst.n('d2', 'clinic_revoked') = 1, 'paylaşım bitti: bildirimler silindi');

-- 3b. Tek işlemde yazılan iki davranış kaydı ve iki çocuğun birlikte paylaşımı: gerçek toplu bildirim de kliniğini taşır ve paylaşım bitince silinir
update public.clinic_links set status = 'active', revoked_at = null where id = tst.id('11');
delete from public.notifications;
insert into public.abc_events (family_id, child_id, occurred_at, antecedent, behavior, consequence, intensity, created_by)
select c.family_id, c.id, now() - make_interval(mins => i), 'Ödev', 'Ağladı', 'Mola', 3, tst.id('a1') from public.children c, generate_series(1, 2) i where c.id = tst.id('c1');
select tst.check((select count(*) = 1 and bool_and(data ->> 'clinic_id' = tst.v('mavi') and child_id is null) from public.notifications where user_id = tst.id('d2') and kind = 'abc_event'), 'toplu davranış bildirimi kliniğini taşır');
select tst.as_user(tst.id('a1'));
set role authenticated;
select public.revoke_clinic_link(tst.id('11'));
reset role;
select tst.check(tst.n('d2', 'abc_event') = 0, 'paylaşım bitti: gerçek toplu bildirim de silindi');

-- 4. İptal olan randevu yeniden açılamaz; geçmiş seansın sonucu yazılabilir
select tst.as_user(tst.id('d1'));
set role authenticated;
select tst.fails($$select public.clinic_session_set_status(tst.id('51'), 'planned')$$, 'biten paylaşımın randevusu açılmaz', 'link_not_visible');
select tst.check(public.clinic_session_set_status(tst.id('53'), 'done') = 'done', 'geçmiş seans yapıldı işaretlenir');
reset role;

-- 5. Sorumlu değişince ve erişim alınınca
insert into public.clinic_link_access (link_id, clinician_id, clinic_id) values (tst.id('12'), tst.id('d3'), tst.u('mavi'));
select tst.note('d3', 'abc_event', 'c2');
update public.clinic_links set clinician_id = tst.id('d1') where id = tst.id('12');
select tst.check(tst.n('d2', 'behavior_incident') = 0 and tst.n('d3', 'abc_event') = 1, 'sorumlu değişti: eskisinin bildirimi silinir, erişimi olanınki kalır');
delete from public.clinic_link_access where link_id = tst.id('12');
select tst.check(tst.n('d3', 'abc_event') = 0, 'erişim alındı: bildirimi silinir');

-- 6. Ekipten çıkan uzman: bildirimleri ve bekleyen isteği kalmaz; başka kliniğin bildirimi durur
select tst.note('d3', 'session_unavailable', 'c2'), tst.note('d3', 'team_removed', 'c2');
insert into public.notifications (user_id, app, kind, title, body, data, child_id) values (tst.id('d3'), 'clinic', 'abc_event', 'x', '', jsonb_build_object('clinic_id', tst.v('yesil')), tst.id('c2'));
insert into public.clinic_member_requests (id, clinic_id, clinician_id, requested_by) values (tst.id('71'), tst.u('mavi'), tst.id('d3'), tst.id('d1'));
select public.clinic_member_end(tst.u('mavi'), tst.id('d3'));
select tst.check(tst.n('d3', 'session_unavailable') = 0 and tst.n('d3', 'team_removed') = 1 and tst.n('d3', 'abc_event') = 1, 'ekipten çıktı: yalnız o kliniğin danışan bildirimleri silinir');
select tst.as_user(tst.id('d3'));
set role authenticated;
select tst.check((public.clinic_member_respond(tst.id('71'), true) ->> 'error') = 'closed', 'eski istek kabul edilemez');
reset role;
insert into public.clinic_member_requests (id, clinic_id, clinician_id, requested_by) values (tst.id('72'), tst.u('mavi'), tst.id('d3'), tst.id('d1'));
set role authenticated;
select tst.check((public.clinic_member_respond(tst.id('72'), true) ->> 'status') = 'accepted', 'yeni istek kabul edilir');
reset role;
select tst.check((select status from public.clinic_member_requests where id = tst.id('72')) = 'accepted', 'kabul kaydı doğru');

-- 7. Çocuk cihazı ve aile değişimi
update public.children set user_id = tst.id('e1') where id = tst.id('c1');
update public.children set user_id = tst.id('e2') where id = tst.id('c2');
insert into public.notifications (user_id, app, kind, title, body, data, child_id, family_id) values
  (tst.id('e1'), 'child', 'message', 'Annen yazdı', 'gizli', '{}', tst.id('c1'), tst.fam('a1')), (tst.id('a2'), 'parent', 'message', 'Nazlı', 'gizli', '{}', tst.id('c1'), tst.fam('a1')),
  (tst.id('a1'), 'parent', 'message', 'Nazlı', 'gizli', '{}', tst.id('c1'), tst.fam('a1'));
select tst.as_user(tst.id('e1'));
set role authenticated;
select tst.check(public.child_balance(tst.id('c1')) = 0, 'çocuk kendi bakiyesini okur');
select tst.fails($$select public.child_balance(tst.id('c2'))$$, 'kardeşinin bakiyesini okuyamaz', 'Yetki yok');
reset role;
select tst.as_user(tst.id('a1'));
set role authenticated;
select tst.check(public.child_balance(tst.id('c2')) = 0, 'ebeveyn ikisini de okur');
select public.unlink_child_device(tst.id('c1'));
reset role;
select tst.as_user(tst.id('a9'));
set role authenticated;
select tst.fails($$select public.child_balance(tst.id('c2'))$$, 'başka aile okuyamaz', 'Yetki yok');
reset role;
select tst.check(tst.n('e1') = 0 and tst.n('a1', 'message') = 1, 'cihaz ayrıldı: çocuğun bildirimi silinir, ebeveyninki kalır');
update public.profiles set family_id = tst.fam('a9') where id = tst.id('a2');
select tst.check(tst.n('a2', 'message') = 0 and tst.n('a1', 'message') = 1, 'başka aileye geçen ebeveynin eski bildirimleri silinir');

-- 8. Hatırlatma: açık, kapalı, sessiz saat, ara verilmiş
insert into public.child_push_settings (child_id, family_id, enabled, quiet_from, quiet_to, school_quiet) values (tst.id('c2'), tst.fam('a1'), true, '20:30', '08:00', false)
  on conflict (child_id) do update set enabled = true, quiet_from = '20:30', quiet_to = '08:00', school_quiet = false;
select tst.check(public.child_reminder_open(tst.id('e2'), tst.tr(0, '20:29')) and not public.child_reminder_open(tst.id('e2'), tst.tr(0, '20:31')), 'sessiz saat gönderirken de geçerli');
update public.child_push_settings set enabled = false where child_id = tst.id('c2');
select tst.check(not public.child_reminder_open(tst.id('e2'), tst.tr(0, '19:00')) and not public.child_reminder_open(tst.id('e1'), tst.tr(0, '19:00')), 'kapalıysa ve kaydı yoksa gitmez');

-- 9. Doğrudan yazma: onaylayan yazan kişidir; kimlik, çocuk ve gün değişmez; coin geri alma çalışır
insert into public.tasks (id, family_id, title, start_date) values (tst.id('81'), tst.fam('a1'), 'Kitap', (now() at time zone 'Europe/Istanbul')::date);
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins) values (tst.id('81'), tst.id('c2'), tst.fam('a1'), 'easy', 5);
select tst.as_user(tst.id('a1'));
set role authenticated;
insert into public.completions (id, family_id, task_id, child_id, date, status, reviewed_by) values (tst.id('91'), tst.fam('a1'), tst.id('81'), tst.id('c2'), (now() at time zone 'Europe/Istanbul')::date, 'approved', tst.id('a9'));
select tst.check((select reviewed_by from public.completions where id = tst.id('91')) = tst.id('a1'), 'başkası adına onay yazılamaz');
select tst.check(public.child_balance(tst.id('c2')) = 5, 'coin verildi');
update public.completions set id = tst.id('92'), child_id = tst.id('c1'), reviewed_by = tst.id('a9') where id = tst.id('91');
select tst.check((select child_id = tst.id('c2') and reviewed_by = tst.id('a1') from public.completions where id = tst.id('91')), 'kimlik ve çocuk değişmez');
delete from public.completions where id = tst.id('91');
select tst.check(public.child_balance(tst.id('c2')) = 0, 'silinen onayın coini geri alınır');

-- 10. Profil fotoğrafı yalnız kendi ailesinin klasöründen
select tst.fails(format($$update public.profiles set avatar = 'photo:%s/x.jpg' where id = tst.id('a1')$$, tst.fam('a9')), 'başka ailenin fotoğrafı', 'Fotoğraf yolu geçersiz');
update public.profiles set avatar = 'photo:' || tst.fam('a1') || '/x.jpg' where id = tst.id('a1');
reset role;
select tst.check(public.media_in_use('mail', tst.fam('a1') || '/x.jpg') and not public.media_in_use('mail', tst.fam('a9') || '/x.jpg'), 'kullanılan dosya');

-- 11. Randevu saatleri: uzmanın öteki klinikteki saatleri karışmaz
insert into public.clinic_session_settings (clinic_id) values (tst.u('mavi')) on conflict do nothing;
update public.clinic_session_settings set booking_enabled = true where clinic_id = tst.u('mavi');
update public.clinic_links set clinician_id = tst.id('d2') where id = tst.id('12');
insert into public.clinic_availability (clinic_id, clinician_id, weekday, start_time, end_time, bookable) select tst.u('yesil'), tst.id('d2'), g, '09:00', '12:00', true from generate_series(1, 7) g;
select tst.as_user(tst.id('a1'));
set role authenticated;
select tst.check(json_array_length(public.family_booking_slots(tst.id('12'))) = 0, 'başka kliniğin saati sunulmaz');
reset role;
insert into public.clinic_availability (clinic_id, clinician_id, weekday, start_time, end_time, bookable) select tst.u('mavi'), tst.id('d2'), g, '14:00', '16:00', true from generate_series(1, 7) g;
set role authenticated;
select tst.check(json_array_length(public.family_booking_slots(tst.id('12'))) > 0, 'kendi kliniğinin saati sunulur');
reset role;
