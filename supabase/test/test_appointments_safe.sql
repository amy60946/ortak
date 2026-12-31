-- Randevu, bekleme listesi, seri düzenleme ve rapor dönemi (20261228171000_appointments_safe.sql)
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
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  (tst.id('d1'), false, '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'), (tst.id('a1'), false, '{"nickname":"Anne"}');
create function tst.fam() returns uuid language sql security definer as $$ select family_id from public.profiles where id = tst.id('a1') $$;
create function tst.k() returns uuid language sql security definer as $$ select clinic_id from public.clinicians where id = tst.id('d1') $$;
insert into public.children (id, family_id, name, avatar) values (tst.id('c1'), tst.fam(), 'Nazlı', 'kedi');
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, consent_by) values (tst.id('11'), tst.k(), tst.id('d1'), tst.fam(), tst.id('c1'), tst.id('a1'));
insert into public.clinic_rooms (id, clinic_id, name) values (tst.id('f1'), tst.k(), 'A'), (tst.id('f2'), tst.k(), 'B');
grant execute on all functions in schema tst to anon, authenticated;
create function tst.s(x uuid) returns public.clinic_sessions language sql security definer as $$ select * from public.clinic_sessions where id = x $$;
create function tst.w() returns text language sql security definer as $$ select status from public.clinic_waitlist where link_id = tst.id('11') order by created_at desc limit 1 $$;
grant execute on all functions in schema tst to anon, authenticated;
create function tst.yeni(x text, gun int, saat text) returns uuid language sql security definer as $$
  insert into public.clinic_sessions (id, clinic_id, clinician_id, link_id, starts_at, duration_min, kind, mode, visible_to_family, created_by)
  values (tst.id(x), tst.k(), tst.id('d1'), tst.id('11'), tst.tr(gun, saat), 45, 'individual', 'in_person', true, tst.id('d1')) returning id $$;
grant execute on all functions in schema tst to anon, authenticated;
select tst.yeni('51', 5, '11:00'), tst.yeni('52', -2, '11:00'), tst.yeni('53', 5, '13:00');

-- 1. Silme
select tst.as_user(tst.id('d1'));
set role authenticated;
select public.clinic_session_record_patch(tst.id('52'), '{"observation":"İlk değerlendirme"}'), public.clinic_session_record_patch(tst.id('53'), '{"observation":"Hazırlık"}');
select tst.fails($$select public.clinic_session_delete(tst.id('52'))$$, 'saati geçmiş seansın notu silinmez', 'session_has_record');
select tst.check(public.clinic_session_delete(tst.id('53')) = 1, 'gelecekteki planlı seans notuyla silinir');
reset role;

-- 2 ve 3. Aile isteğine yanıt
create function tst.iste(o jsonb) returns uuid language plpgsql security definer as $$
declare r uuid;
begin
  update public.clinic_session_requests set status = 'withdrawn', closed_at = now() where session_id = tst.id('51') and status = 'pending';
  insert into public.clinic_session_requests (session_id, clinic_id, family_id, created_by, options, status, expires_at)
  select s.id, s.clinic_id, tst.fam(), tst.id('a1'), o, 'pending', now() + interval '2 days' from public.clinic_sessions s where s.id = tst.id('51') returning id into r;
  return r;
end $$;
grant execute on function tst.iste(jsonb) to authenticated;
set role authenticated;
insert into tst.kv select 'r', tst.iste(jsonb_build_array(jsonb_build_object('date', tst.day(6), 'time', '10:00', 'part', null)));
select tst.fails($$select public.clinic_session_request_answer(tst.u('r'), null)$$, 'boş eylem', 'bad_action');
select tst.check((tst.s(tst.id('51'))).status = 'planned', 'boş eylem randevuyu iptal etmez');
select tst.fails($$select public.clinic_session_request_answer(tst.u('r'), 'accept', tst.tr(7, '10:00'))$$, 'başka gün', 'option_mismatch');
select tst.check((public.clinic_session_request_answer(tst.u('r'), 'accept', tst.tr(6, '17:00')) ->> 'status') = 'rescheduled'
  and (tst.s(tst.id('51'))).family_response is null and (tst.s(tst.id('51'))).starts_at = tst.tr(6, '17:00'), 'başka saat: değişiklik sayılır, aile onayı yazılmaz');
update tst.kv set v = tst.iste(jsonb_build_array(jsonb_build_object('date', tst.day(8), 'time', '10:00', 'part', null))) where k = 'r';
select tst.check((public.clinic_session_request_answer(tst.u('r'), 'accept', tst.tr(8, '10:00')) ->> 'status') = 'accepted' and (tst.s(tst.id('51'))).family_response = 'ok', 'önerilen saat kabul');
update tst.kv set v = tst.iste(jsonb_build_array(jsonb_build_object('date', tst.day(9), 'time', null, 'part', 'afternoon'))) where k = 'r';
select tst.check((public.clinic_session_request_answer(tst.u('r'), 'accept', tst.tr(9, '14:30')) ->> 'status') = 'accepted', 'günün bölümü içinde kabul');
update tst.kv set v = tst.iste(jsonb_build_array(jsonb_build_object('date', tst.day(10), 'time', null, 'part', 'morning'))) where k = 'r';
select tst.check((public.clinic_session_request_answer(tst.u('r'), 'accept', tst.tr(10, '18:00')) ->> 'status') = 'rescheduled', 'sabah istenirken akşam kabul sayılmaz');
update tst.kv set v = tst.iste(jsonb_build_array(jsonb_build_object('date', tst.day(9), 'time', '10:00', 'part', null))) where k = 'r';
select tst.check((public.clinic_session_request_answer(tst.u('r'), 'cancel') ->> 'status') = 'cancelled' and (tst.s(tst.id('51'))).status = 'cancelled', 'iptal yalnız istenince');

-- 4. Bekleme listesi: iki öneri; biri geri çevrilince liste bozulmaz, biri alınınca öteki kapanır
insert into tst.kv select 'w', public.clinic_waitlist_save(tst.id('11'));
insert into tst.kv select 'o1', public.clinic_waitlist_offer(tst.u('w'), tst.tr(3, '10:00'));
insert into tst.kv select 'o2', public.clinic_waitlist_offer(tst.u('w'), tst.tr(3, '15:00'));
insert into tst.kv select 'o3', public.clinic_waitlist_offer(tst.u('w'), tst.tr(4, '15:00'));
select tst.as_user(tst.id('a1'));
select tst.check(public.family_offer_respond(tst.u('o3'), false) = 'cancelled' and tst.w() = 'offered', 'biri geri çevrildi: öteki öneriler sürer');
select tst.check(public.family_offer_respond(tst.u('o1'), true) = 'planned' and tst.w() = 'booked' and (tst.s(tst.u('o2'))).status = 'cancelled', 'biri alındı: öteki kapanır');
select tst.fails($$select public.family_offer_respond(tst.u('o2'), true)$$, 'kapanan öneri alınamaz', 'offer_not_found');
-- iptal ve silme: liste kaydı beklemeye döner
select tst.as_user(tst.id('d1'));
select tst.fails($$select public.clinic_session_set_status(tst.u('o2'), 'planned')$$, 'başka saati alınmış kaydın kapanan önerisi yeniden açılmaz', 'session_closed');
update tst.kv set v = public.clinic_waitlist_save(tst.id('11')) where k = 'w';
update tst.kv set v = public.clinic_waitlist_offer(tst.u('w'), tst.tr(5, '10:00')) where k = 'o1';
select tst.check(tst.w() = 'offered' and public.clinic_session_set_status(tst.u('o1'), 'cancelled', null, true) = 'cancelled' and tst.w() = 'waiting', 'iptal edilen öneri');
update tst.kv set v = public.clinic_waitlist_offer(tst.u('w'), tst.tr(5, '10:00')) where k = 'o1';
select tst.check(public.clinic_session_delete(tst.u('o1')) = 1 and tst.w() = 'waiting', 'silinen öneri');
-- listeden çıkarma: öneri kapanır
update tst.kv set v = public.clinic_waitlist_offer(tst.u('w'), tst.tr(5, '10:00')) where k = 'o1';
select public.clinic_waitlist_save(tst.id('11'), null, true);
select tst.check(tst.w() = 'removed' and (tst.s(tst.u('o1'))).status = 'cancelled', 'listeden çıkarılınca öneri kapanır');
select tst.as_user(tst.id('a1'));
select tst.fails($$select public.family_offer_respond(tst.u('o1'), true)$$, 'geri alınan öneri', 'offer_not_found');
-- 6. Öne alınan öneri: süre yeni saati aşmaz, başladıktan sonra alınamaz
select tst.as_user(tst.id('d1'));
update tst.kv set v = public.clinic_waitlist_save(tst.id('11')) where k = 'w';
update tst.kv set v = public.clinic_waitlist_offer(tst.u('w'), now() + interval '30 hours') where k = 'o1';
select public.clinic_session_update(tst.u('o1'), jsonb_build_object('starts_at', now() + interval '2 hours'));
select tst.check((tst.s(tst.u('o1'))).offer_expires_at = (tst.s(tst.u('o1'))).starts_at, 'öneri süresi yeni saatte biter');
reset role;
update public.clinic_sessions set starts_at = now() - interval '1 minute', offer_expires_at = now() + interval '1 hour' where id = tst.u('o1');
select tst.as_user(tst.id('a1'));
set role authenticated;
select tst.fails($$select public.family_offer_respond(tst.u('o1'), true)$$, 'başlamış öneri', 'offer_expired');

-- 7. Bekleme kaydını açan uzman ekipten ayrıldıysa öneri, öneriyi yapan uzmanın adına açılır (bağımsız okuma, 29 Aralık 2026)
begin;
reset role;
insert into auth.users (id, is_anonymous, raw_user_meta_data) values (tst.id('d2'), false, '{"account":"clinician","clinic_name":"Sarı","name":"Dr. Eski"}');
insert into public.clinic_members (clinic_id, clinician_id, role, status, left_at) values (tst.k(), tst.id('d2'), 'member', 'left', now());
select tst.as_user(tst.id('d1'));
set role authenticated;
update tst.kv set v = public.clinic_waitlist_save(tst.id('11')) where k = 'w';
reset role;
update public.clinic_waitlist set clinician_id = tst.id('d2') where id = tst.u('w');
set role authenticated;
update tst.kv set v = public.clinic_waitlist_offer(tst.u('w'), now() + interval '6 days') where k = 'o1';
select tst.check((tst.s(tst.u('o1'))).clinician_id = tst.id('d1'), 'ayrılmış uzmana randevu yazılmaz');
reset role;
update public.clinic_members set status = 'active', left_at = null where clinician_id = tst.id('d2') and clinic_id = tst.k();
set role authenticated;
update tst.kv set v = public.clinic_waitlist_offer(tst.u('w'), now() + interval '7 days') where k = 'o1';
select tst.check((tst.s(tst.u('o1'))).clinician_id = tst.id('d2'), 'ekipteki uzmanın bekleme kaydı onda kalır');
rollback;

-- 5. Seri düzenleme
select tst.as_user(tst.id('d1'));
insert into tst.kv select 'seri', public.clinic_session_create(jsonb_build_object('link_id', tst.id('11'), 'starts_at', tst.tr(20, '10:00'), 'repeat', 'weekly', 'count', 3, 'room_id', tst.id('f1'), 'visible_to_family', true)) ->> 'ids';
create view pg_temp.s3 as select (tst.v('seri')::jsonb ->> 0)::uuid a, (tst.v('seri')::jsonb ->> 1)::uuid b, (tst.v('seri')::jsonb ->> 2)::uuid c;
select public.clinic_session_update(b, jsonb_build_object('duration_min', 60, 'room_id', tst.id('f2'), 'visible_to_family', false)) from s3;
select tst.check((public.clinic_session_update(a, '{"title":"Gözden geçirme"}', 'following') ->> 'updated')::int = 3, 'üç seans') from s3;
select tst.check((tst.s(b)).duration_min = 60 and (tst.s(b)).room_id = tst.id('f2') and not (tst.s(b)).visible_to_family and (tst.s(b)).title = 'Gözden geçirme'
  and (tst.s(c)).duration_min = 45 and (tst.s(c)).room_id = tst.id('f1'), 'gönderilmeyen alan her seansta kendi değeri') from s3;
select public.clinic_session_update(a, jsonb_build_object('room_id', tst.id('f2')), 'following') from s3;
select tst.check((tst.s(c)).room_id = tst.id('f2') and (tst.s(b)).duration_min = 60, 'gönderilen alan hepsine') from s3;

-- 7. Rapor dönemi
select tst.fails($$select public.clinic_report_share(tst.id('11'), 'Rapor', '2026-11-01', '2026-11-30', '{"v":2,"period":{"start":"2026-10-01","end":"2026-10-31"},"sections":[{"type":"text","body":"İlerleme"}]}')$$, 'dönemler farklı', 'Rapor dönemi içeriktekiyle aynı değil');
select tst.check(public.clinic_report_share(tst.id('11'), 'Rapor', '2026-11-01', '2026-11-30', '{"v":2,"period":{"start":"2026-11-01","end":"2026-11-30"},"sections":[{"type":"text","body":"İlerleme"}]}') is not null, 'aynı dönem gider');
reset role;
