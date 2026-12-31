-- Uzman kaydına destek erişimi: 2A kalktı, eski izinler (migrations/20261225120000_clinician_grants.sql + proposed/20261226180000_support_report_only.sql). run.sh çalıştırır.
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
set session_replication_role = origin;
insert into public.support_requests (id, ref, app, topic, email, message, channel, last_message_at) values
  (tst.u(401), 'D-UZMAN1', 'clinic', 'other', 'Uzman1@example.com', 'Notumda bir hata var', 'email', now()),
  (tst.u(402), 'D-VELII1', 'parent', 'other', 'veli1@example.com', 'Uzmanın notunu görmek istiyorum', 'email', now());

-- 2A kalktı (Oguz 26 Aralık 2026; öneri 20261226180000_support_report_only.sql): uzman izin veremez, destek düzeltmez
update public.app_config set value = value || '{"legal_ready": true, "clinician": true}' where key = 'panel_access';
set role authenticated;
select tst.as_user(tst.u(701));
select tst.fails_with($$select public.support_grant_create('D-UZMAN1', 'note', tst.u(811))$$, 'kaldırıldı', 'uzman not izni veremez');
select tst.fails_with($$select public.support_grant_create('D-UZMAN1', 'report', tst.u(831))$$, 'kaldırıldı', 'uzman rapor izni de veremez');
select tst.check(public.support_grants_mine() = '[]', 'liste boş');
select tst.fails($$select * from public.clinic_support_grants$$, 'tablo istemciye kapalı');
select tst.fails($$select * from public.clinic_support_edits$$, 'defter istemciye kapalı');
select tst.fails_with($$select public.admin_clinic_record(tst.gk('report'), 'bakış')$$, 'Yetkisiz', 'uzman panel işlevini çağıramaz');
reset role;

-- kalkmadan önce verilmiş izinler: yalnız rapor ve raporun sistem kısmı görünür
insert into public.clinic_support_grants (clinic_id, clinician_id, kind, record_id, can_edit, request_id, request_ref)
  select c.clinic_id, c.id, k.kind, k.rec, k.kind <> 'report', tst.u(401), 'D-UZMAN1'
    from public.clinicians c, (values ('note', tst.u(811)), ('session', tst.u(821)), ('report', tst.u(831))) k(kind, rec) where c.id = tst.u(701);
set role authenticated;
select tst.as_mfa(tst.u(90));
select tst.check(jsonb_array_length(public.admin_clinic_grants('d-uzman1')) = 3, 'panel eski izinleri talep numarasıyla bulur');
select tst.check(public.admin_clinic_grants()::text !~ 'GİZLİ', 'izin listesinde içerik yok');
select tst.fails($$select public.admin_clinic_record(tst.gk('report'), '')$$, 'gerekçe şart');
select tst.fails_with($$select public.admin_clinic_record(tst.gk('note'), 'Talep D-UZMAN1')$$, 'açılmaz', 'eski not izni içerik döndürmez');
select tst.fails_with($$select public.admin_clinic_record(tst.gk('session'), 'Talep D-UZMAN1')$$, 'açılmaz', 'eski seans izni içerik döndürmez');
select tst.check((select r::text !~ 'GİZLİ' and jsonb_array_length(r #> '{record,content,sections}') = 2 and r #>> '{record,content,sections,1,title}' = 'Bu rapor hakkında'
                    and r ->> 'can_edit' = 'false' from (select public.admin_clinic_record(tst.gk('report'), 'Talep D-UZMAN1') r) q),
                 'raporun yalnız ailenin kayıtlarından üretilen kısmı görünür');
select tst.fails_with($$select public.admin_clinic_record_edit(tst.gk('note'), 'body', 'GİZLİ not', 'yeni', 'Uzmanın yazılı isteği')$$, 'destekten düzeltilmez', 'destekten düzeltme yok');
reset role;
select tst.check((select body = 'GİZLİ not' and support_edited_at is null from public.clinic_notes where id = tst.u(811)), 'not değişmedi');
select tst.check(not exists (select 1 from public.notifications where body ~ 'GİZLİ') and not exists (select 1 from public.admin_audit where coalesce(after::text, '') || coalesce(before::text, '') ~ 'GİZLİ'),
                 'bildirimde ve denetim kaydında içerik yok');
set role authenticated;
select tst.as_user(tst.u(701));
select tst.check(jsonb_array_length(public.support_grants_mine()) = 3, 'uzman eski izinlerini görür');
select public.support_grant_revoke(tst.gk('report'));
select tst.as_user(tst.u(702));
select tst.check(public.support_grants_mine() = '[]', 'başka uzman görmez');
select tst.fails_with($$select public.support_grant_revoke(tst.gk('note'))$$, 'İzin bulunamadı', 'başkasının izni geri alınamaz');
select tst.as_mfa(tst.u(90));
select tst.fails_with($$select public.admin_clinic_record(tst.gk('report'), 'bakış')$$, 'izni yok', 'geri alınan izin çalışmaz');
reset role;
select tst.check(jsonb_array_length(public.data_export_of(tst.u(701)) -> 'destek_izinleri') = 3 and public.data_export_of(tst.u(701)) -> 'destek_izinleri' #>> '{0,talep}' = 'D-UZMAN1', 'KVKK dökümünde uzmanın izinleri');
update public.clinic_support_grants set expires_at = now() - interval '1 second';
set role authenticated;
select tst.as_mfa(tst.u(90));
select tst.check(public.admin_clinic_grants() = '[]', 'süresi dolan izin listelenmez');
reset role;

-- defter: eski düzeltmeler yalnız eklenir, kayıt ve klinik silinince boşalır
insert into public.clinic_support_edits (grant_id, clinic_id, clinician_id, kind, record_id, field, old_value, new_value, request_ref, reason, admin_id)
  select tst.gk('note'), c.clinic_id, c.id, 'note', tst.u(811), 'body', 'GİZLİ eski', 'GİZLİ not', 'D-UZMAN1', 'Eski düzeltme', tst.u(90) from public.clinicians c where c.id = tst.u(701);
select tst.fails_with($$update public.clinic_support_edits set new_value = 'x'$$, 'değiştirilemez', 'defter değiştirilemez');
delete from public.clinic_notes where id = tst.u(811);
select tst.check((select count(*) from public.clinic_support_edits where new_value is null) = 1, 'not silinince defterdeki değeri boşalır');
delete from public.clinics where id = (select clinic_id from public.clinicians where id = tst.u(701));
select tst.check(not exists (select 1 from public.clinic_support_edits where coalesce(new_value, old_value, clinic_id::text) is not null) and not exists (select 1 from public.clinic_support_grants), 'klinik silinince değer ve izin kalmaz');
