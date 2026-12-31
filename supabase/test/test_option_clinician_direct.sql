-- Seçenek 2B: aileye gönderilmiş raporu gerekçeyle açma (migrations/20261225150000_option_clinician_direct.sql + proposed/20261226180000_support_report_only.sql). run.sh çalıştırır.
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
create or replace function tst.gk(k text) returns uuid language sql security definer as $$ select id from public.clinic_support_grants where kind = k order by granted_at desc limit 1 $$;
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
  select tst.u(831), tst.u(801), c.clinic_id, tst.fam(1), tst.u(101), c.id, 'Rapor', '{"v": 1, "sections": [{"type": "kv", "title": "Haftalık özet", "rows": [["Kayıt", "4"]]}, {"type": "text", "title": "Bu rapor hakkında", "body": "Ailenin kayıtlarından"}, {"type": "text", "title": "Uzmanınızın yorumu", "body": "GİZLİ yorum"}, {"type": "text", "title": "Uzmanınızın notu", "body": "GİZLİ uzman notu"}]}' from public.clinicians c where c.id = tst.u(701);
insert into public.clinic_shared_reports (id, link_id, clinic_id, family_id, child_id, sent_by, title, content)
  select tst.u(832), tst.u(801), c.clinic_id, tst.fam(1), tst.u(101), c.id, 'Rapor 2', '{"v": 1, "sections": []}' from public.clinicians c where c.id = tst.u(702);
set session_replication_role = origin;
insert into public.support_requests (id, ref, app, topic, email, message, channel, last_message_at) values
  (tst.u(401), 'D-UZMAN1', 'clinic', 'other', 'Uzman1@example.com', 'Notumda bir hata var', 'email', now()),
  (tst.u(402), 'D-VELII1', 'parent', 'other', 'veli1@example.com', 'Uzmanın notunu görmek istiyorum', 'email', now());

-- kapsam işareti; kapalı gelir, kendi metnini ister
select tst.check((select value -> 'clinician_direct' = '{"legal": false, "on": false, "scope": "report"}' from public.app_config where key = 'panel_options'), 'kapsam işareti kurulur, eski işaretler sıfırlanır');
update public.app_config set value = value || '{"legal_ready": true, "clinician": true}' where key = 'panel_access';
set role authenticated;
select tst.as_mfa(tst.u(90));
select tst.fails_with($$select public.admin_clinic_direct_open('report', tst.u(831), 'service', null, 'Raporda görünen hata için')$$, 'kapalı', 'uzman izni bölümü açıkken bile doğrudan açma kapalı');
select tst.fails_with($$select public.admin_clinic_record_index(tst.fam(1))$$, 'kapalı', 'liste kapalı');
select tst.fails_with($$select public.admin_panel_option_set('clinician_direct', true, 'aç')$$, 'yayımlanmadan', 'kendi metni olmadan açılamaz');
reset role;
update public.app_config set value = jsonb_set(value, '{clinician_direct,legal}', 'true') where key = 'panel_options';
set role authenticated;
select public.admin_panel_option_set('clinician_direct', true, 'Seçenek 2B');

-- yeni sözleşmeyi onaylamayan uzmanın raporu açılamaz
select tst.fails_with($$select public.admin_clinic_direct_open('report', tst.u(831), 'security', null, 'Güvenlik incelemesi gerekiyor')$$, 'henüz onaylamadı', 'sözleşme onayı şart');
select tst.check((select bool_and(x ->> 'accepted' = 'false') from jsonb_array_elements(public.admin_clinic_record_index(tst.fam(1))) x), 'listede onay durumu görünür');
reset role;
do $do$ declare k text; begin
  foreach k in array array['sozlesme-uzman', 'veri-isleme-eki'] loop
    update public.legal_documents set status = 'retired' where key = k and status = 'published';
    insert into public.legal_documents (key, version, title, apps, requires_acceptance, body_md, status, published_at) values (k, 'v900', 'Deneme', '{clinic}', true, 'Deneme', 'published', now());
  end loop; end $do$;
insert into public.legal_acceptances (user_id, doc_key, version, app) values (tst.u(701), 'sozlesme-uzman', 'v900', 'clinic');
set role authenticated;
select tst.fails_with($$select public.admin_clinic_direct_open('report', tst.u(831), 'security', null, 'Güvenlik incelemesi gerekiyor')$$, 'henüz onaylamadı', 'yalnız sözleşme yetmez, ek de onaylanmalı');
reset role;
insert into public.legal_acceptances (user_id, doc_key, version, app) values (tst.u(701), 'veri-isleme-eki', 'v900', 'clinic');
set role authenticated;
select tst.fails_with($$select public.admin_clinic_direct_open('report', tst.u(832), 'security', null, 'Güvenlik incelemesi gerekiyor')$$, 'henüz onaylamadı', 'onaylamayan öteki uzmanın raporu açılamaz');

-- yalnız aileye gönderilmiş rapor; uzmanın notu ve seans kaydı açılmaz
select tst.fails_with($$select public.admin_clinic_direct_open('note', tst.u(811), 'security', null, 'Güvenlik incelemesi gerekiyor')$$, 'Yalnız aileye gönderilmiş rapor', 'uzman notu açılmaz');
select tst.fails_with($$select public.admin_clinic_direct_open('session', tst.u(821), 'service', null, 'Hata giderme için bakılacak')$$, 'Yalnız aileye gönderilmiş rapor', 'seans kaydı açılmaz');
select tst.fails_with($$select public.admin_clinic_direct_open('report', tst.u(831), 'merak', null, 'Güvenlik incelemesi gerekiyor')$$, 'nedenini seç', 'neden beş seçenekten biri');
select tst.fails_with($$select public.admin_clinic_direct_open('report', tst.u(831), 'clinician_request', null, 'Uzmanın bildirdiği hata')$$, 'kendi destek talebinin', 'uzman talebi numarasız açılmaz');
select tst.fails_with($$select public.admin_clinic_direct_open('report', tst.u(831), 'family_request', 'D-UZMAN1', 'Ailenin sorusuna yanıt için')$$, 'Bu ailenin destek', 'aile nedeni ailenin talebini ister');

-- liste içeriksiz, yalnız raporlar
select tst.check((select count(*) = 2 and bool_and(x ->> 'kind' = 'report') from jsonb_array_elements(public.admin_clinic_record_index(tst.fam(1))) x), 'listede yalnız aileye gönderilmiş raporlar');
select tst.check(public.admin_clinic_record_index(tst.fam(1))::text !~ 'GİZLİ', 'listede içerik yok');

-- açma: neden + gerekçe; uzmanın notu ve yorumu dönmez; düzeltme yok
select tst.fails_with($$select public.admin_clinic_direct_open('report', tst.u(831), 'service', null, 'kısa')$$, 'en az 15', 'kısa gerekçe yetmez');
select tst.fails_with($$select public.admin_clinic_direct_open('report', tst.u(999), 'service', null, 'Uzmanın bildirdiği hata')$$, 'Kayıt bulunamadı', 'olmayan kayıt');
select tst.fails_with($$select public.admin_clinic_direct_open('report', tst.u(831), 'clinician_request', 'D-YOKYOK', 'Uzmanın bildirdiği hata')$$, 'Talep bulunamadı', 'olmayan talep');
select tst.check((select r::text !~ 'GİZLİ' and jsonb_array_length(r #> '{record,content,sections}') = 2 and r #>> '{record,content,sections,0,title}' = 'Haftalık özet'
                    and r ->> 'can_edit' = 'false' and (r ->> 'expires_at')::timestamptz > now() + interval '23 hours'
                    from (select public.admin_clinic_record(public.admin_clinic_direct_open('report', tst.u(831), 'service', null, 'Ailenin bildirdiği görünüm hatası'), 'Bakış') r) q),
                 'hata giderme için talepsiz açılır; uzmanın notu ve yorumu dönmez');
select tst.check(public.admin_clinic_record(public.admin_clinic_direct_open('report', tst.u(831), 'clinician_request', 'D-UZMAN1', 'Uzmanın bildirdiği hata'), 'Bakış') ->> 'can_edit' = 'false', 'uzmanın talebiyle de yalnız okunur');
select tst.check(public.admin_clinic_direct_open('report', tst.u(831), 'family_request', 'D-VELII1', 'Ailenin sorusuna yanıt için') is not null, 'ailenin talebiyle açılır');
select tst.fails_with($$select public.admin_clinic_record_edit(tst.g(), 'body', '', 'yeni', 'düzelt')$$, 'destekten düzeltilmez', 'düzeltme yok');
reset role;
select tst.check(not exists (select 1 from public.notifications where title = 'Destek ekibi bir kaydını açtı'), 'uzmana bildirim gitmez');
select tst.check(not exists (select 1 from public.admin_audit where coalesce(after::text, '') || coalesce(before::text, '') ~ 'GİZLİ'), 'denetim kaydında içerik yok');
select tst.check((select count(*) from public.admin_audit where action = 'clinician_record.direct_open') = 3 and (select count(*) from public.admin_audit where action = 'clinician_record.view') = 2, 'her açılış ve bakış kayıtta');

-- eski not izni (kapsam daralmadan açılmış) içerik döndürmez
insert into public.clinic_support_grants (clinic_id, clinician_id, kind, record_id, request_ref, basis, admin_id, purpose, expires_at)
  select c.clinic_id, c.id, 'note', tst.u(811), '', 'direct', tst.u(90), 'security', now() + interval '30 minutes' from public.clinicians c where c.id = tst.u(701);
set role authenticated;
select tst.fails_with($$select public.admin_clinic_record(tst.gk('note'), 'Bakış')$$, 'açılmaz', 'eski not açılışı içerik döndürmez');

-- uzman görür, geri alamaz; süre teknik, günlük sınır yok
select tst.as_user(tst.u(701));
select tst.check((select count(*) from jsonb_array_elements(public.support_grants_mine()) x where x ->> 'basis' = 'direct' and x ->> 'kind' = 'report') = 3, 'uzman açılışları listesinde görür');
select tst.fails_with($$select public.support_grant_revoke(tst.g())$$, 'İzin bulunamadı', 'doğrudan açılış uzman izni değildir');
select tst.fails($$select public.admin_clinic_direct_open('report', tst.u(832), 'security', null, 'Başka uzmanın raporunu okuma')$$, 'uzman kendisi açamaz');
reset role;
update public.clinic_support_grants set expires_at = now() - interval '1 second';
set role authenticated;
select tst.as_mfa(tst.u(90));
select tst.fails_with($$select public.admin_clinic_record(tst.g(), 'Bakış')$$, 'süresi doldu', 'süre dolunca kapanır');
select tst.check((select count(public.admin_clinic_direct_open('report', tst.u(831), 'service', null, 'Uzmanın bildirdiği hata ' || g)) from generate_series(1, 25) g) = 25, 'günlük sınır yok');

-- panel dökümünde uzmanın yazısı yok; ebeveynin kendi dökümü değişmez
select tst.check((select x::text !~ 'GİZLİ' and x -> 'uzman_raporlari' #>> '{0,content,sections,0,title}' = 'Haftalık özet' and x ? 'uzman_yazisi'
                    from (select public.admin_user_export(tst.u(1), 'KVKK erişim başvurusu') x) q), 'panel dökümünde uzmanın notu ve yorumu yok');
select tst.as_user(tst.u(1));
select tst.check(public.my_data_export()::text ~ 'GİZLİ yorum', 'ebeveynin kendi dökümünde uzmanın yorumu var');
select tst.as_mfa(tst.u(90));
select public.admin_panel_option_set('clinician_direct', false, 'Kapat');
select tst.fails_with($$select public.admin_clinic_record(tst.g(), 'Bakış')$$, 'kapalı', 'seçenek kapanınca açık erişim de kapanır');
reset role;
