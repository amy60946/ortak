-- Seçenek 2B: uzman kaydını izinsiz, gerekçeyle açma (supabase/migrations/20261225150000_option_clinician_direct.sql). run.sh çalıştırır.
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
  perform set_config('request.jwt.claims', '{"aal":"aal1"}', false);
end $$;
create or replace function tst.as_mfa(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
  perform set_config('request.jwt.claims', '{"aal":"aal2"}', false);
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
grant usage on schema tst to anon, authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;


-- beklenen hata metniyle: yanlış nedenle düşen test geçmiş sayılmasın
create or replace function tst.fails_with(sql text, part text, msg text) returns void language plpgsql as $$
begin
  begin execute sql;
  exception when others then
    if position(part in sqlerrm) = 0 then raise exception 'TEST BAŞARISIZ (başka hata): % → %', msg, sqlerrm; end if;
    raise notice 'ok (beklenen hata): % → %', msg, sqlerrm;
    return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create or replace function tst.u(n integer) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create or replace function tst.fam(n integer) returns uuid language sql security definer as $$ select family_id from public.profiles where id = tst.u(n) $$;
create or replace function tst.d() returns date language sql stable as $$ select (now() at time zone 'Europe/Istanbul')::date $$;
create or replace function tst.g() returns uuid language sql security definer as $$ select (after ->> 'grant')::uuid from public.admin_audit where action = 'clinician_record.direct_open' order by id desc limit 1 $$;
grant execute on all functions in schema tst to anon, authenticated, service_role;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(1), false, 'veli1@example.com', '{"nickname":"Veli Bir"}'), (tst.u(90), false, 'sahip@example.com', '{"nickname":"Sahip"}'),
  (tst.u(701), false, 'uzman1@example.com', '{"account":"clinician","clinic_name":"Mavi","name":"Uzman Bir"}'),
  (tst.u(702), false, 'uzman2@example.com', '{"account":"clinician","clinic_name":"Yeşil","name":"Uzman İki"}');
insert into public.admin_users (user_id, role) values (tst.u(90), 'owner') on conflict do nothing;
insert into public.children (id, family_id, name, avatar) values (tst.u(101), tst.fam(1), 'Ada', '🦊');
set session_replication_role = replica;   -- yalnız test verisi
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, consent_by)
  select tst.u(801), c.clinic_id, c.id, tst.fam(1), tst.u(101), tst.u(1) from public.clinicians c where c.id = tst.u(701);
insert into public.clinic_notes (id, link_id, clinic_id, author_id, body) select tst.u(811), tst.u(801), c.clinic_id, c.id, 'GİZLİ not' from public.clinicians c where c.id = tst.u(701);
insert into public.clinic_notes (id, link_id, clinic_id, author_id, body) select tst.u(812), tst.u(801), c.clinic_id, c.id, 'GİZLİ öteki' from public.clinicians c where c.id = tst.u(702);
insert into public.clinic_sessions (id, clinic_id, clinician_id, link_id, starts_at) select tst.u(821), c.clinic_id, c.id, tst.u(801), now() from public.clinicians c where c.id = tst.u(701);
insert into public.clinic_session_records (session_id, clinic_id, observation, worked, author_id) select tst.u(821), c.clinic_id, 'GİZLİ gözlem', 'GİZLİ çalışma', c.id from public.clinicians c where c.id = tst.u(701);
insert into public.clinic_shared_reports (id, link_id, clinic_id, family_id, child_id, sent_by, title, content)
  select tst.u(831), tst.u(801), c.clinic_id, tst.fam(1), tst.u(101), c.id, 'Rapor', '{"metin": "GİZLİ rapor"}' from public.clinicians c where c.id = tst.u(701);
set session_replication_role = origin;
insert into public.support_requests (id, ref, app, topic, email, message, channel, last_message_at) values
  (tst.u(401), 'D-UZMAN1', 'clinic', 'other', 'Uzman1@example.com', 'Notumda bir hata var', 'email', now()),
  (tst.u(402), 'D-VELII1', 'parent', 'other', 'veli1@example.com', 'Uzmanın notunu görmek istiyorum', 'email', now());

-- kapalı gelir, kendi metnini ister
update public.app_config set value = value || '{"legal_ready": true, "clinician": true}' where key = 'panel_access';
set role authenticated;
select tst.as_mfa(tst.u(90));
select tst.fails_with($$select public.admin_clinic_direct_open('note', tst.u(811), 'clinician_request', 'D-UZMAN1', 'Uzmanın bildirdiği hata')$$, 'kapalı', 'uzman izni bölümü açıkken bile doğrudan açma kapalı');
select tst.fails_with($$select public.admin_clinic_record_index(tst.fam(1))$$, 'kapalı', 'liste kapalı');
select tst.fails_with($$select public.admin_panel_option_set('clinician_direct', true, 'aç')$$, 'yayımlanmadan', 'kendi metni olmadan açılamaz');
reset role;
update public.app_config set value = value || '{"clinician_direct": {"legal": true, "on": false}}' where key = 'panel_options';
set role authenticated;
select public.admin_panel_option_set('clinician_direct', true, 'Seçenek 2B');

-- yeni sözleşmeyi onaylamayan uzmanın kaydı açılamaz
select tst.fails_with($$select public.admin_clinic_direct_open('note', tst.u(811), 'security', null, 'Güvenlik incelemesi gerekiyor')$$, 'henüz onaylamadı', 'sözleşme onayı şart');
select tst.check((select bool_and(x ->> 'accepted' = 'false') from jsonb_array_elements(public.admin_clinic_record_index(tst.fam(1))) x), 'listede onay durumu görünür');
reset role;
do $do$ declare k text; begin
  foreach k in array array['sozlesme-uzman', 'veri-isleme-eki'] loop
    update public.legal_documents set status = 'retired' where key = k and status = 'published';
    insert into public.legal_documents (key, version, title, apps, requires_acceptance, body_md, status, published_at) values (k, 'v900', 'Deneme', '{clinic}', true, 'Deneme', 'published', now());
  end loop; end $do$;
insert into public.legal_acceptances (user_id, doc_key, version, app) values (tst.u(701), 'sozlesme-uzman', 'v900', 'clinic');
set role authenticated;
select tst.fails_with($$select public.admin_clinic_direct_open('note', tst.u(811), 'security', null, 'Güvenlik incelemesi gerekiyor')$$, 'henüz onaylamadı', 'yalnız sözleşme yetmez, ek de onaylanmalı');
reset role;
insert into public.legal_acceptances (user_id, doc_key, version, app) values (tst.u(701), 'veri-isleme-eki', 'v900', 'clinic');
set role authenticated;
select tst.fails_with($$select public.admin_clinic_direct_open('note', tst.u(812), 'security', null, 'Güvenlik incelemesi gerekiyor')$$, 'henüz onaylamadı', 'onaylamayan öteki uzmanın kaydı açılamaz');
select tst.fails_with($$select public.admin_clinic_direct_open('note', tst.u(811), 'merak', null, 'Güvenlik incelemesi gerekiyor')$$, 'nedenini seç', 'neden dört seçenekten biri');
select tst.fails_with($$select public.admin_clinic_direct_open('note', tst.u(811), 'clinician_request', null, 'Uzmanın bildirdiği hata')$$, 'kendi destek talebinin', 'uzman talebi numarasız açılmaz');
select tst.fails_with($$select public.admin_clinic_direct_open('note', tst.u(811), 'family_request', 'D-UZMAN1', 'Ailenin sorusuna yanıt için')$$, 'Bu ailenin destek', 'aile nedeni ailenin talebini ister');

-- liste içeriksiz
select tst.check(jsonb_array_length(public.admin_clinic_record_index(tst.fam(1))) = 4, 'ailenin uzman kayıtları listelenir');
select tst.check(public.admin_clinic_record_index(tst.fam(1))::text !~ 'GİZLİ', 'listede içerik yok');

-- açma
select tst.fails_with($$select public.admin_clinic_direct_open('note', tst.u(811), 'security', null, 'kısa')$$, 'en az 15', 'kısa gerekçe yetmez');
select tst.fails_with($$select public.admin_clinic_direct_open('note', tst.u(999), 'security', null, 'Uzmanın bildirdiği hata')$$, 'Kayıt bulunamadı', 'olmayan kayıt');
select tst.fails_with($$select public.admin_clinic_direct_open('note', tst.u(811), 'clinician_request', 'D-YOKYOK', 'Uzmanın bildirdiği hata')$$, 'Talep bulunamadı', 'olmayan talep');
select tst.check(public.admin_clinic_record(public.admin_clinic_direct_open('note', tst.u(811), 'security', null, 'Uzmanın bildirdiği hata'), 'Bakış') #>> '{record,body}' = 'GİZLİ not', 'talepsiz de gerekçeyle açılır');
select tst.fails_with($$select public.admin_clinic_record_edit(tst.g(), 'body', 'GİZLİ not', 'yeni', 'düzelt')$$, 'yalnız görüntüleme', 'talepsiz açılan kayıt düzeltilemez');
select tst.check(public.admin_clinic_record(public.admin_clinic_direct_open('note', tst.u(811), 'family_request', 'D-VELII1', 'Ailenin sorusuna yanıt için'), 'Bakış') ->> 'can_edit' = 'false', 'ailenin talebiyle uzman kaydı düzeltilemez');
select tst.check(public.admin_clinic_record(public.admin_clinic_direct_open('report', tst.u(831), 'clinician_request', 'D-UZMAN1', 'Uzmanın bildirdiği hata'), 'Bakış') ->> 'can_edit' = 'false', 'gönderilmiş rapor yalnız okunur');
reset role;
select tst.check((select count(*) from public.notifications where user_id = tst.u(701) and title = 'Destek ekibi bir kaydını açtı') = 3, 'uzmana her açılışta bildirim');
select tst.check(not exists (select 1 from public.notifications where body ~ 'GİZLİ|Uzmanın bildirdiği|Ailenin sorusuna'), 'bildirimde içerik ve gerekçe yok');
select tst.check(not exists (select 1 from public.admin_audit where coalesce(after::text, '') || coalesce(before::text, '') ~ 'GİZLİ'), 'denetim kaydında içerik yok');

-- düzeltme: yazan uzmanın yazılı isteği ve onay yanıtı
set role authenticated;
select tst.check(public.admin_clinic_direct_open('note', tst.u(811), 'clinician_request', 'D-UZMAN1', 'Uzmanın yazılı isteği') is not null, 'uzmanın talebiyle açılır');
select tst.fails_with($$select public.admin_clinic_record_edit(tst.g(), 'body', 'GİZLİ not', 'yeni', 'düzelt')$$, 'doğrulanmış e-posta', 'yazılı istek şart');
reset role;
insert into public.support_messages (request_id, direction, from_email, body, auth, created_at) values (tst.u(401), 'in', 'uzman1@example.com', 'Not şöyle olsun', 'pass', now() - interval '30 minutes');
set role authenticated;
select tst.fails_with($$select public.admin_clinic_record_edit(tst.g(), 'body', 'GİZLİ not', 'yeni', 'düzelt')$$, 'siz mi gönderdiniz', 'onay yanıtı şart');
reset role;
insert into public.support_messages (request_id, direction, body, send_status, sent_at, created_at) values (tst.u(401), 'out', 'Bu talebi siz mi gönderdiniz?', 'sent', now() - interval '20 minutes', now() - interval '20 minutes');
insert into public.support_messages (request_id, direction, from_email, body, auth, created_at) values (tst.u(401), 'in', 'uzman1@example.com', 'Evet', 'pass', now() - interval '10 minutes');
set role authenticated;
select public.admin_clinic_record_edit(tst.g(), 'body', 'GİZLİ not', 'GİZLİ yeni not', 'Uzmanın yazılı isteği');
reset role;
select tst.check((select body = 'GİZLİ yeni not' and support_edited_at is not null from public.clinic_notes where id = tst.u(811)), 'düzeltme kaydedildi ve işaretlendi');

-- uzman görür, geri alamaz; süre ve sınır
set role authenticated;
select tst.as_user(tst.u(701));
select tst.check((select count(*) from jsonb_array_elements(public.support_grants_mine()) x where x ->> 'basis' = 'direct') = 4, 'uzman açılışları listesinde görür');
select tst.fails_with($$select public.support_grant_revoke(tst.g())$$, 'İzin bulunamadı', 'doğrudan açılış uzman izni değildir');
select tst.fails($$select public.admin_clinic_direct_open('note', tst.u(812), 'security', null, 'Başka uzmanın notunu okuma')$$, 'uzman kendisi açamaz');
reset role;
update public.clinic_support_grants set expires_at = now() - interval '1 second';
set role authenticated;
select tst.as_mfa(tst.u(90));
select tst.fails_with($$select public.admin_clinic_record(tst.g(), 'Bakış')$$, 'süresi doldu', 'süre dolunca kapanır');
select tst.check((select count(public.admin_clinic_direct_open('note', tst.u(811), 'security', null, 'Uzmanın bildirdiği hata ' || g)) from generate_series(1, 16) g) = 16, 'günlük sınıra kadar açılır');
select tst.fails_with($$select public.admin_clinic_direct_open('note', tst.u(811), 'security', null, 'Uzmanın bildirdiği hata')$$, 'en çok 20', 'günlük sınır');
select public.admin_panel_option_set('clinician_direct', false, 'Kapat');
select tst.fails_with($$select public.admin_clinic_record(tst.g(), 'Bakış')$$, 'kapalı', 'seçenek kapanınca açık erişim de kapanır');
