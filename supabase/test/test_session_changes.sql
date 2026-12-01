-- Seans değişikliği ve iptali, aileye seans notu, geçmişe seans yok (migrations/20261201100000_session_changes.sql).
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

-- d1 uzman (Mavi), d9 başka klinik; a1 ailesi (Nazlı), a9 ailesi (Ece)
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', false, '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  ('00000000-0000-0000-0000-0000000000d9', false, '{"account":"clinician","clinic_name":"Yeşil","name":"Dr. Can"}'),
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a9', false, '{"nickname":"Baba"}');
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c001', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'), 'Nazlı', 'kedi'),
  ('00000000-0000-0000-0000-00000000c009', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a9'), 'Ece', 'kedi');
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, consent_by)
  select x.l::uuid, m.clinic_id, m.id, c.family_id, c.id, x.p::uuid
  from public.clinicians m, public.children c,
    (values ('00000000-0000-0000-0000-0000000011a1', '00000000-0000-0000-0000-00000000c001', '00000000-0000-0000-0000-0000000000a1'),
            ('00000000-0000-0000-0000-0000000011a9', '00000000-0000-0000-0000-00000000c009', '00000000-0000-0000-0000-0000000000a9')) as x(l, ch, p)
  where m.id = '00000000-0000-0000-0000-0000000000d1' and c.id = x.ch::uuid;

-- ---------------------------------------------------------------------
-- 1. Geçmişe seans yok (Moyo Mercek 15)
-- ---------------------------------------------------------------------
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.fails($$select public.clinic_session_create(jsonb_build_object('link_id', '00000000-0000-0000-0000-0000000011a1',
  'starts_at', now() - interval '1 day'))$$, '1: geçmiş tarihe seans açılmaz', 'session_in_past');
insert into tst.kv select 's1', public.clinic_session_create(jsonb_build_object('link_id', '00000000-0000-0000-0000-0000000011a1',
  'starts_at', tst.tr(5, '15:00'), 'visible_to_family', true)) -> 'ids' ->> 0;
insert into tst.kv select 's2', public.clinic_session_create(jsonb_build_object('link_id', '00000000-0000-0000-0000-0000000011a1',
  'starts_at', tst.tr(6, '15:00'), 'visible_to_family', true)) -> 'ids' ->> 0;
insert into tst.kv select 's3', public.clinic_session_create(jsonb_build_object('link_id', '00000000-0000-0000-0000-0000000011a1',
  'starts_at', tst.tr(7, '15:00'), 'visible_to_family', true)) -> 'ids' ->> 0;
insert into tst.kv select 'soon', public.clinic_session_create(jsonb_build_object('link_id', '00000000-0000-0000-0000-0000000011a1',
  'starts_at', now() + interval '2 hours', 'visible_to_family', true)) -> 'ids' ->> 0;
insert into tst.kv select 'hidden', public.clinic_session_create(jsonb_build_object('link_id', '00000000-0000-0000-0000-0000000011a1',
  'starts_at', tst.tr(8, '10:00'), 'visible_to_family', false)) -> 'ids' ->> 0;
select tst.check(tst.v('s1') is not null and tst.v('soon') is not null, '1: gelecekteki seanslar açıldı');
select tst.fails($$select public.clinic_session_update(tst.u('s3'), jsonb_build_object('starts_at', now() - interval '2 days'))$$,
  '1: seans geçmişe taşınmaz', 'session_in_past');
select tst.check((public.clinic_session_update(tst.u('s3'), jsonb_build_object('fee', '450')) ->> 'updated')::int = 1,
  '1: saati değişmeyen düzeltme yapılır');
select tst.fails($$insert into public.clinic_session_requests (session_id, clinic_id, family_id, options, expires_at)
  values (tst.u('s1'), public.my_clinic_id(), public.my_clinic_id(), '[]', now())$$, '1: istek tablosuna doğrudan yazılmaz');

-- ---------------------------------------------------------------------
-- 2. Aile yeni saat önerir (Moyo Ebeveyn 5.a.i)
-- ---------------------------------------------------------------------
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.fails(format($$select public.family_session_change_request(tst.u('s1'), '%s'::jsonb)$$,
  jsonb_build_array(jsonb_build_object('date', tst.day(2), 'part', 'morning'), jsonb_build_object('date', tst.day(3), 'part', 'evening'),
                    jsonb_build_object('date', tst.day(4), 'time', '10:00'), jsonb_build_object('date', tst.day(9), 'part', 'morning'))),
  '2: en çok 3 gün', 'bad_options');
select tst.fails(format($$select public.family_session_change_request(tst.u('s1'), '%s'::jsonb)$$,
  jsonb_build_array(jsonb_build_object('date', tst.day(-1), 'part', 'morning'))), '2: geçmiş gün önerilmez', 'bad_options');
select tst.fails(format($$select public.family_session_change_request(tst.u('s1'), '%s'::jsonb)$$,
  jsonb_build_array(jsonb_build_object('date', tst.day(2), 'part', 'morning', 'time', '10:00'))), '2: bölüm ya da saat, ikisi birden değil', 'bad_options');
select tst.fails(format($$select public.family_session_change_request(tst.u('s1'), '%s'::jsonb)$$,
  jsonb_build_array(jsonb_build_object('date', tst.day(2), 'part', 'morning'), jsonb_build_object('date', tst.day(2), 'part', 'evening'))),
  '2: aynı gün iki kez değil', 'bad_options');
select tst.fails(format($$select public.family_session_change_request(tst.u('s1'), '%s'::jsonb)$$,
  jsonb_build_array(jsonb_build_object('date', tst.day(2), 'part', 'gece'))), '2: bilinmeyen gün bölümü', 'bad_options');
select tst.fails(format($$select public.family_session_change_request(tst.u('soon'), '%s'::jsonb)$$,
  jsonb_build_array(jsonb_build_object('date', tst.day(2), 'part', 'morning'))), '2: 3 saatten az kala öneri yok', 'request_too_late');
select tst.fails(format($$select public.family_session_change_request(tst.u('hidden'), '%s'::jsonb)$$,
  jsonb_build_array(jsonb_build_object('date', tst.day(2), 'part', 'morning'))), '2: aileye gösterilmeyen seans', 'session_not_found');
insert into tst.kv select 'q1', public.family_session_change_request(tst.u('s1'),
  jsonb_build_array(jsonb_build_object('date', tst.day(3), 'time', '11:00'), jsonb_build_object('date', tst.day(2), 'part', 'afternoon')),
  ' Okul gezisi var ') ->> 'id';
select tst.check(tst.v('q1') is not null, '2: öneri alındı');
select tst.fails(format($$select public.family_session_change_request(tst.u('s1'), '%s'::jsonb)$$,
  jsonb_build_array(jsonb_build_object('date', tst.day(4), 'part', 'morning'))), '2: bekleyen öneri varken ikincisi yok', 'request_pending');
select tst.check((select (x -> 'request' ->> 'status') = 'pending' and (x -> 'request' -> 'options' -> 0 ->> 'date') = tst.day(2)
                    and (x -> 'request' ->> 'note') = 'Okul gezisi var'
                  from json_array_elements(public.family_sessions()) x where (x ->> 'id')::uuid = tst.u('s1')),
  '2: aile önerisini görür (günler sıralı, not temiz)');
select tst.check((select count(*) from public.clinic_session_requests) = 0, '2: aile istek tablosunu doğrudan okumaz');
select tst.as_user('00000000-0000-0000-0000-0000000000a9');
select tst.fails($$select public.family_session_change_withdraw(tst.u('q1'))$$, '2: başka aile geri alamaz', 'request_not_found');
select tst.fails($$select public.family_session_cancel(tst.u('s1'))$$, '2: başka aile iptal edemez', 'session_not_found');
select tst.as_user('00000000-0000-0000-0000-0000000000d9');
select tst.check((select count(*) from public.clinic_session_requests) = 0, '2: başka klinik öneriyi görmez');
select tst.fails($$select public.clinic_session_request_answer(tst.u('q1'), 'keep')$$, '2: başka klinik yanıtlayamaz', 'request_not_found');
reset role;
select tst.check((select count(*) from public.notifications where kind = 'session_change_requested'
                    and user_id = '00000000-0000-0000-0000-0000000000d1' and body like '%yerine:%öğleden sonra%' and body like '%Okul gezisi var%') = 1, '2: uzmana tek bildirim (günler ve not)');

-- ---------------------------------------------------------------------
-- 3. Geri alma ve uzmanın kabulü
-- ---------------------------------------------------------------------
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.family_session_change_withdraw(tst.u('q1'));
select tst.fails($$select public.family_session_change_withdraw(tst.u('q1'))$$, '3: geri alınan öneri yeniden geri alınmaz', 'request_not_pending');
insert into tst.kv select 'q2', public.family_session_change_request(tst.u('s1'),
  jsonb_build_array(jsonb_build_object('date', tst.day(3), 'part', 'morning'))) ->> 'id';
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check((select status from public.clinic_session_requests where id = tst.u('q1')) = 'withdrawn'
                 and (select status from public.clinic_session_requests where id = tst.u('q2')) = 'pending', '3: uzman öneriyi tablodan okur');
select tst.fails($$select public.clinic_session_request_answer(tst.u('q2'), 'accept', tst.tr(4, '10:00'))$$,
  '3: kabul ailenin önerdiği günlerden birinde', 'option_mismatch');
select tst.fails($$select public.clinic_session_request_answer(tst.u('q2'), 'accept')$$, '3: kabulde saat gerekir', 'starts_at_required');
select tst.fails($$select public.clinic_session_request_answer(tst.u('q2'), 'sil')$$, '3: bilinmeyen yanıt', 'bad_action');
select tst.check(public.clinic_session_request_answer(tst.u('q2'), 'accept', tst.tr(3, '10:30'), 'Sabah 10.30 uygun') ->> 'status' = 'accepted',
  '3: kabul');
select tst.check((select starts_at = tst.tr(3, '10:30') and family_response = 'ok' and status = 'planned'
                  from public.clinic_sessions where id = tst.u('s1')), '3: seans yeni saatte, aile "geleceğiz" sayılır');
select tst.fails($$select public.clinic_session_request_answer(tst.u('q2'), 'keep')$$, '3: yanıtlanmış öneri yeniden yanıtlanmaz', 'request_not_pending');
reset role;
select tst.check((select count(*) from public.notifications where kind = 'session_changed'
                    and user_id = '00000000-0000-0000-0000-0000000000a1' and title like 'Önerdiğin saat kabul edildi%') = 1,
  '3: aileye kabul bildirimi');
select tst.check((select count(*) from public.notifications where body like '%Sabah 10.30%') = 0, '3: uzmanın notu bildirimde yok');

-- ---------------------------------------------------------------------
-- 4. Eski saat kalsın, saati güncelle, uzman iptal
-- ---------------------------------------------------------------------
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'q3', public.family_session_change_request(tst.u('s2'),
  jsonb_build_array(jsonb_build_object('date', tst.day(4), 'part', 'evening'))) ->> 'id';
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.clinic_session_request_answer(tst.u('q3'), 'keep', null, 'O gün dolu') ->> 'status' = 'kept', '4: eski saat kalsın');
select tst.check((select starts_at from public.clinic_sessions where id = tst.u('s2')) = tst.tr(6, '15:00'), '4: saat değişmedi');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check((select (x -> 'request' ->> 'status') = 'kept' and (x -> 'request' ->> 'answer_note') = 'O gün dolu'
                  from json_array_elements(public.family_sessions()) x where (x ->> 'id')::uuid = tst.u('s2')),
  '4: aile yanıtı ve uzmanın notunu görür');
insert into tst.kv select 'q4', public.family_session_change_request(tst.u('s2'),
  jsonb_build_array(jsonb_build_object('date', tst.day(4), 'part', 'evening'))) ->> 'id';
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.fails($$select public.clinic_session_request_answer(tst.u('q4'), 'reschedule', now() - interval '1 hour')$$,
  '4: geçmiş saate güncellenmez', 'session_in_past');
select tst.check(public.clinic_session_request_answer(tst.u('q4'), 'reschedule', tst.tr(10, '09:00')) ->> 'status' = 'rescheduled',
  '4: başka saate güncelle');
select tst.check((select starts_at = tst.tr(10, '09:00') and family_response is null from public.clinic_sessions where id = tst.u('s2')),
  '4: seans uzmanın saatinde, aile yanıtı sıfır');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'q5', public.family_session_change_request(tst.u('s2'),
  jsonb_build_array(jsonb_build_object('date', tst.day(11), 'part', 'morning'))) ->> 'id';
select tst.fails(format($$select public.family_session_change_request(tst.u('s2'), '%s'::jsonb)$$,
  jsonb_build_array(jsonb_build_object('date', tst.day(12), 'part', 'morning'))), '4: bekleyen varken ikinci öneri yok', 'request_pending');
select public.family_session_change_withdraw(tst.u('q5'));
select tst.fails(format($$select public.family_session_change_request(tst.u('s2'), '%s'::jsonb)$$,
  jsonb_build_array(jsonb_build_object('date', tst.day(12), 'part', 'morning'))), '4: 24 saatte en çok 3 öneri', 'too_many_requests');
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
reset role;
delete from public.clinic_session_requests where id = tst.u('q5');   -- sınırı aşmadan devam
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'q6', public.family_session_change_request(tst.u('s2'),
  jsonb_build_array(jsonb_build_object('date', tst.day(12), 'part', 'morning'))) ->> 'id';
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.clinic_session_request_answer(tst.u('q6'), 'cancel', null, 'Raporlu') ->> 'status' = 'cancelled', '4: uzman iptal');
select tst.check((select status = 'cancelled' and cancelled_by = 'clinic' and cancel_reason = 'Raporlu'
                  from public.clinic_sessions where id = tst.u('s2')), '4: seans iptal, iptal eden klinik');
reset role;
select tst.check((select count(*) from public.notifications where user_id = '00000000-0000-0000-0000-0000000000a1'
                    and kind in ('session_change_kept', 'session_cancelled')) = 2, '4: aileye "aynı kaldı" ve "iptal" bildirimi');

-- ---------------------------------------------------------------------
-- 5. Aile doğrudan iptal eder
-- ---------------------------------------------------------------------
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'q7', public.family_session_change_request(tst.u('s3'),
  jsonb_build_array(jsonb_build_object('date', tst.day(9), 'part', 'morning'))) ->> 'id';
select public.family_session_cancel(tst.u('s3'), 'Hastayız');
select tst.check((select (x ->> 'status') = 'cancelled' and (x ->> 'cancelled_by') = 'family' and (x -> 'request' ->> 'status') = 'withdrawn'
                  from json_array_elements(public.family_sessions()) x where (x ->> 'id')::uuid = tst.u('s3')),
  '5: seans iptal, iptal eden aile, bekleyen öneri kapandı');
select tst.fails($$select public.family_session_cancel(tst.u('s3'))$$, '5: iptal edilmiş seans yeniden iptal edilmez', 'session_closed');
select public.family_session_cancel(tst.u('soon'));
select tst.check((select status from public.clinic_sessions where id = tst.u('soon')) is null, '5: aile seans tablosunu okumaz');
reset role;
select tst.check((select status from public.clinic_sessions where id = tst.u('soon')) = 'cancelled', '5: 3 saatten az kala da iptal edilir');
select tst.check((select count(*) from public.notifications where kind = 'session_family_cancelled'
                    and user_id = '00000000-0000-0000-0000-0000000000d1') = 2, '5: uzmana iptal bildirimi');

-- ---------------------------------------------------------------------
-- 6. Süre dolumu ve uzmanın takvimden taşıması
-- ---------------------------------------------------------------------
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
insert into tst.kv select 's4', public.clinic_session_create(jsonb_build_object('link_id', '00000000-0000-0000-0000-0000000011a1',
  'starts_at', tst.tr(14, '15:00'), 'visible_to_family', true)) -> 'ids' ->> 0;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'q8', public.family_session_change_request(tst.u('s4'),
  jsonb_build_array(jsonb_build_object('date', tst.day(15), 'time', '16:00'))) ->> 'id';
select tst.check((select (x -> 'request' ->> 'expires_at')::timestamptz between now() + interval '47 hours' and now() + interval '49 hours'
                  from json_array_elements(public.family_sessions()) x where (x ->> 'id')::uuid = tst.u('s4')), '6: öneri 48 saat geçerli');
reset role;
update public.clinic_session_requests set expires_at = now() - interval '1 minute' where id = tst.u('q8');
set role authenticated;
select tst.check((select (x -> 'request' ->> 'status') = 'expired'
                  from json_array_elements(public.family_sessions()) x where (x ->> 'id')::uuid = tst.u('s4')), '6: süresi geçen öneri "düştü" görünür');
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.fails($$select public.clinic_session_request_answer(tst.u('q8'), 'keep')$$, '6: süresi geçen öneri yanıtlanmaz', 'request_expired');
reset role;
select tst.check(public.session_requests_expire() = 1, '6: süre işi bir öneriyi kapattı');
select tst.check((select status from public.clinic_session_requests where id = tst.u('q8')) = 'expired', '6: öneri düştü');
select tst.check((select count(*) from public.notifications where kind = 'session_change_expired'
                    and user_id = '00000000-0000-0000-0000-0000000000a1') = 1, '6: aileye "eski saat geçerli" bildirimi');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'q9', public.family_session_change_request(tst.u('s4'),
  jsonb_build_array(jsonb_build_object('date', tst.day(16), 'part', 'afternoon'))) ->> 'id';
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select public.clinic_session_update(tst.u('s4'), jsonb_build_object('starts_at', tst.tr(16, '14:00')));
select tst.check((select status from public.clinic_session_requests where id = tst.u('q9')) = 'superseded',
  '6: uzman takvimden taşıyınca bekleyen öneri kapanır');

-- ---------------------------------------------------------------------
-- 7. Aileye seans notu (Moyo Mercek 11)
-- ---------------------------------------------------------------------
select tst.fails($$select public.clinic_session_family_note(tst.u('hidden'), 'Not')$$, '7: aileye gösterilmeyen seansa not yok',
  'session_not_visible_to_family');
select tst.fails(format($$select public.clinic_session_family_note(tst.u('s4'), '%s')$$, repeat('a', 1001)), '7: en çok 1000 karakter', 'note_too_long');
select public.clinic_session_record_save(tst.u('s4'), jsonb_build_object('observation', 'Yalnız klinik'));
select tst.check((public.clinic_session_family_note(tst.u('s4'), ' Bu hafta sabah rutinine odaklanın. ') ->> 'notified')::boolean,
  '7: not kaydedildi, bildirim gitti');
select tst.check(not (public.clinic_session_family_note(tst.u('s4'), 'Bu hafta sabah rutinine odaklanın; akşam da.') ->> 'notified')::boolean,
  '7: 10 dakika içinde düzeltme yeni bildirim göndermez');
select public.clinic_session_record_save(tst.u('s4'), jsonb_build_object('observation', 'Yalnız klinik, güncel'));
select tst.check((select note_to_family = 'Bu hafta sabah rutinine odaklanın; akşam da.' and observation = 'Yalnız klinik, güncel'
                  from public.clinic_session_records where session_id = tst.u('s4')), '7: notların kendiliğinden kaydı aileye notu silmez');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check((select (x ->> 'clinician_note') = 'Bu hafta sabah rutinine odaklanın; akşam da.' and x::text not like '%Yalnız klinik%'
                  from json_array_elements(public.family_sessions()) x where (x ->> 'id')::uuid = tst.u('s4')),
  '7: aile yalnız aileye notu görür');
select tst.check((select count(*) from public.clinic_session_records) = 0, '7: aile seans kaydını okumaz');
reset role;
select tst.check((select count(*) from public.notifications where kind = 'session_note' and user_id = '00000000-0000-0000-0000-0000000000a1'
                    and body not like '%rutin%') = 1, '7: tek bildirim, not metni bildirimde yok');

-- ---------------------------------------------------------------------
-- 8. Notu olan planlı seans silinir; yapılmış seansın kaydı silinmeyi engeller
-- ---------------------------------------------------------------------
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.clinic_session_delete(tst.u('s4')) = 1, '8: notu olan planlı seans silindi');
reset role;
select tst.check(not exists (select 1 from public.clinic_session_records where session_id = tst.u('s4')), '8: notu da silindi');
insert into public.clinic_sessions (id, clinic_id, clinician_id, link_id, starts_at)
  select '00000000-0000-0000-0000-00000000e001', clinic_id, id, '00000000-0000-0000-0000-0000000011a1', now() - interval '2 days'
  from public.clinicians where id = '00000000-0000-0000-0000-0000000000d1';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select public.clinic_session_set_status('00000000-0000-0000-0000-00000000e001', 'done');
select public.clinic_session_record_save('00000000-0000-0000-0000-00000000e001', jsonb_build_object('observation', 'Yapıldı'));
select tst.fails($$select public.clinic_session_delete('00000000-0000-0000-0000-00000000e001')$$, '8: yapılmış seans kaydıyla silinmez',
  'session_has_record');
select tst.check(public.clinic_session_set_status(tst.u('s1'), 'cancelled', null, true) = 'cancelled', '8: uzman iptal etti');
select tst.check((select cancelled_by from public.clinic_sessions where id = tst.u('s1')) = 'clinic', '8: uzmanın iptalinde iptal eden klinik');

-- ---------------------------------------------------------------------
-- 9. Paylaşım bitince bekleyen öneri kapanır
-- ---------------------------------------------------------------------
insert into tst.kv select 's5', public.clinic_session_create(jsonb_build_object('link_id', '00000000-0000-0000-0000-0000000011a1',
  'starts_at', tst.tr(20, '15:00'), 'visible_to_family', true)) -> 'ids' ->> 0;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'q10', public.family_session_change_request(tst.u('s5'),
  jsonb_build_array(jsonb_build_object('date', tst.day(21), 'part', 'morning'))) ->> 'id';
select public.revoke_clinic_link('00000000-0000-0000-0000-0000000011a1');
reset role;
select tst.check((select status from public.clinic_session_requests where id = tst.u('q10')) = 'superseded', '9: paylaşım bitince öneri kapandı');
