-- Uzmanın süreli izniyle uzman kaydı (supabase/migrations/20261225120000_clinician_grants.sql). run.sh çalıştırır.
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
create or replace function tst.g() returns uuid language sql security definer as $$ select id from public.clinic_support_grants order by granted_at desc, revoked_at nulls first limit 1 $$;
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

-- kapalı gelir
set role authenticated;
select tst.as_user(tst.u(701));
select tst.fails_with($$select public.support_grant_create('D-UZMAN1', 'note', tst.u(811))$$, 'kapalı', 'yasal metin yayımlanmadan uzman izin veremez');
select tst.check(public.support_grants_mine() = '[]', 'liste bölüm kapalıyken de çalışır');
select tst.as_mfa(tst.u(90));
select tst.fails_with($$select public.admin_clinic_grants()$$, 'kapalı', 'panelde kapalı');
reset role;
update public.app_config set value = value || '{"legal_ready": true, "clinician": true}' where key = 'panel_access';

-- izni yalnız yazan uzman verir
set role authenticated;
select tst.as_user(tst.u(1));
select tst.fails_with($$select public.support_grant_create('D-VELII1', 'note', tst.u(811))$$, 'yazan uzman', 'ebeveyn izin veremez');
select tst.as_user(tst.u(702));
select tst.fails_with($$select public.support_grant_create('D-UZMAN1', 'note', tst.u(811))$$, 'yazan uzman', 'başka uzman izin veremez');
select tst.as_mfa(tst.u(90));
select tst.fails_with($$select public.support_grant_create('D-UZMAN1', 'note', tst.u(811))$$, 'yazan uzman', 'yönetici kendine izin veremez');
select tst.as_user(tst.u(701));
select tst.fails_with($$select public.support_grant_create('D-VELII1', 'note', tst.u(811))$$, 'destek talebi yok', 'başkasının talebiyle olmaz');
select tst.fails_with($$select public.support_grant_create('D-UZMAN1', 'report', tst.u(831), true)$$, 'rapor düzeltilemez', 'gönderilmiş rapor düzeltilemez');
select tst.check(public.support_grant_create('D-UZMAN1', 'note', tst.u(811)) is not null, 'uzman kendi notu için izin verir');
select tst.fails($$select * from public.clinic_support_grants$$, 'tablo istemciye kapalı');
select tst.fails($$select * from public.clinic_support_edits$$, 'defter istemciye kapalı');
select tst.fails_with($$select public.admin_clinic_record(tst.g(), 'bakış')$$, 'Yetkisiz', 'uzman panel işlevini çağıramaz');

-- görüntüleme
select tst.as_mfa(tst.u(90));
select tst.check(jsonb_array_length(public.admin_clinic_grants('d-uzman1')) = 1, 'panel izni talep numarasıyla bulur');
select tst.fails($$select public.admin_clinic_record(tst.g(), '')$$, 'gerekçe şart');
select tst.check(public.admin_clinic_record(tst.g(), 'Talep D-UZMAN1') #>> '{record,body}' = 'GİZLİ not', 'izinli kayıt görünür');
select tst.fails_with($$select public.admin_clinic_record_edit(tst.g(), 'body', 'GİZLİ not', 'yeni', 'düzelt')$$, 'yalnız görüntüleme', 'görüntüleme izni düzeltmeye yetmez');

-- düzeltme: izin + yazılı içerik
select tst.as_user(tst.u(701));
select tst.check(public.support_grant_create('D-UZMAN1', 'note', tst.u(811), true) is not null, 'düzeltme izni');
select tst.check((select count(*) from jsonb_array_elements(public.support_grants_mine()) x where (x ->> 'active')::boolean) = 1, 'yeni izin eskisinin yerine geçer');
select tst.as_mfa(tst.u(90));
select tst.fails_with($$select public.admin_clinic_record_edit(tst.g(), 'body', 'GİZLİ not', 'yeni', 'düzelt')$$, 'doğrulanmış e-posta', 'yazılı içerik olmadan düzeltilemez');
reset role;
insert into public.support_messages (request_id, direction, from_email, body, auth) values (tst.u(401), 'in', 'uzman1@example.com', 'Not şöyle olsun', 'pass');
set role authenticated;
select tst.fails_with($$select public.admin_clinic_record_edit(tst.g(), 'author_id', '', 'x', 'düzelt')$$, 'destekten düzeltilemez', 'listede olmayan alan');
select tst.fails_with($$select public.admin_clinic_record_edit(tst.g(), 'body', 'eski', 'yeni', 'düzelt')$$, 'arada değişti', 'ekrandaki değer eskiyse yazılmaz');
select tst.fails_with($$select public.admin_clinic_record_edit(tst.g(), 'body', 'GİZLİ not', '', 'düzelt')$$, 'boş bırakılamaz', 'not boşaltılamaz');
select public.admin_clinic_record_edit(tst.g(), 'body', 'GİZLİ not', 'GİZLİ yeni not', 'Uzmanın yazılı isteği');
reset role;
select tst.check((select body = 'GİZLİ yeni not' and support_edited_at is not null and author_id = tst.u(701) from public.clinic_notes where id = tst.u(811)), 'not düzeldi, işaretlendi, yazanı değişmedi');
select tst.check(exists (select 1 from public.notifications where user_id = tst.u(701) and app = 'clinic' and title = 'Kaydın düzeltildi'), 'uzmana bildirim');
select tst.check(not exists (select 1 from public.notifications where body ~ 'GİZLİ') and not exists (select 1 from public.admin_audit where coalesce(after::text, '') || coalesce(before::text, '') ~ 'GİZLİ'),
                 'bildirimde ve denetim kaydında içerik yok');
set role authenticated;
select tst.as_user(tst.u(701));
select tst.check(public.support_grants_mine() #>> '{0,edits,0,new}' = 'GİZLİ yeni not', 'uzman düzeltmeyi kendi listesinde görür');
select tst.as_user(tst.u(702));
select tst.check(public.support_grants_mine() = '[]', 'başka uzman görmez');
select tst.fails_with($$select public.support_grant_revoke(tst.g())$$, 'İzin bulunamadı', 'başkasının izni geri alınamaz');

-- geri alma, süre, klinikten ayrılma
select tst.as_user(tst.u(701));
select public.support_grant_revoke(tst.g());
select tst.as_mfa(tst.u(90));
select tst.fails_with($$select public.admin_clinic_record(tst.g(), 'bakış')$$, 'izni yok', 'geri alınan izin çalışmaz');
select tst.as_user(tst.u(701));
select tst.check(public.support_grant_create('D-UZMAN1', 'session', tst.u(821), true) is not null, 'seans kaydı için izin');
select tst.as_mfa(tst.u(90));
select tst.check(public.admin_clinic_record((public.admin_clinic_grants() #>> '{0,id}')::uuid, 'bakış') #>> '{record,observation}' = 'GİZLİ gözlem', 'seans kaydı görünür');
select public.admin_clinic_record_edit((public.admin_clinic_grants() #>> '{0,id}')::uuid, 'worked', 'GİZLİ çalışma', 'GİZLİ yeni çalışma', 'Uzmanın yazılı isteği');
select tst.fails_with($$select public.admin_clinic_record_edit((public.admin_clinic_grants() #>> '{0,id}')::uuid, 'note_to_family', '', 'x', 'düzelt')$$, 'destekten düzeltilemez', 'aileye giden not düzeltilemez');
reset role;
select tst.check(jsonb_array_length(public.data_export_of(tst.u(701)) -> 'destek_izinleri') = 3 and public.data_export_of(tst.u(701)) -> 'destek_izinleri' #>> '{0,talep}' = 'D-UZMAN1', 'KVKK dökümünde uzmanın izinleri');
update public.clinic_support_grants set expires_at = now() - interval '1 second';
set role authenticated;
select tst.check(public.admin_clinic_grants() = '[]', 'süresi dolan izin listelenmez');
reset role;
select tst.fails_with($$update public.clinic_support_edits set new_value = 'x'$$, 'değiştirilemez', 'defter değiştirilemez');
delete from public.clinic_notes where id = tst.u(811);
select tst.check((select count(*) from public.clinic_support_edits where new_value is null) = 1 and (select count(*) from public.clinic_support_edits) = 2, 'not silinince defterdeki değeri boşalır');
delete from public.clinics where id = (select clinic_id from public.clinicians where id = tst.u(701));
select tst.check(not exists (select 1 from public.clinic_support_edits where coalesce(new_value, old_value, clinic_id::text) is not null) and not exists (select 1 from public.clinic_support_grants), 'klinik silinince değer ve izin kalmaz');
