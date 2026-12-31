-- Aile grupları ve destek erişimi (supabase/migrations/20261225110000_support_access.sql). run.sh çalıştırır.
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
-- son açılan erişim ve taleplerin kimlikleri
create or replace function tst.acc() returns uuid language sql security definer as $$ select id from public.support_access order by (expires_at > now()) desc, opened_at desc, closed_at nulls first limit 1 $$;
create or replace function tst.req(r text) returns uuid language sql security definer as $$ select id from public.support_requests where ref = r $$;
grant execute on all functions in schema tst to anon, authenticated, service_role;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(1), false, 'veli1@example.com', '{"nickname":"Veli Bir"}'), (tst.u(2), false, 'veli2@example.com', '{"nickname":"Veli İki"}'),
  (tst.u(3), false, 'veli3@example.com', '{"nickname":"Veli Üç"}'), (tst.u(90), false, 'sahip@example.com', '{"nickname":"Sahip"}'), (tst.u(91), false, 'destek@example.com', '{"nickname":"Destek"}');
insert into public.admin_users (user_id, role) values (tst.u(90), 'owner'), (tst.u(91), 'support') on conflict do nothing;
insert into public.children (id, family_id, name, avatar, birthday) values (tst.u(101), tst.fam(1), 'Ada', '🦊', '2018-05-01'), (tst.u(102), tst.fam(2), 'Efe', '🦊', '2017-05-01');
insert into public.tasks (id, family_id, title, emoji, description, skill, start_date) values
  (tst.u(201), tst.fam(1), 'Diş fırçala', '🪥', 'Sabah', 'strength', tst.d() - 10), (tst.u(202), tst.fam(2), 'Kitap oku', '📖', '', 'focus', tst.d() - 10);
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins) values
  (tst.u(201), tst.u(101), tst.fam(1), 'easy', 5), (tst.u(202), tst.u(102), tst.fam(2), 'easy', 5);
insert into public.completions (family_id, task_id, child_id, date, status, child_done_at) values (tst.fam(1), tst.u(201), tst.u(101), tst.d() - 1, 'pending', now() - interval '1 day');
insert into public.abc_events (id, family_id, child_id, occurred_at, antecedent, behavior, consequence, intensity) values
  (tst.u(301), tst.fam(1), tst.u(101), now() - interval '2 days', 'GİZLİ-önce', 'GİZLİ-davranış', 'GİZLİ-sonra', 4);
insert into public.support_requests (id, ref, app, topic, email, message, channel, last_message_at) values
  (tst.u(401), 'D-AAAAA1', 'parent', 'other', 'Veli1@example.com', 'Çocuğumun adı yanlış yazılmış', 'email', now()),
  (tst.u(402), 'D-AAAAA2', 'parent', 'other', 'yabanci@example.com', 'Ailenin adını değiştirin', 'email', now()),
  (tst.u(403), 'D-AAAAA3', 'parent', 'other', 'veli1@example.com', 'Eski talep, çok eski talep', 'form', now() - interval '100 days');

-- ------------------------------------------------ kapalı gelir
set role authenticated;
select tst.as_mfa(tst.u(90));
select tst.check(public.admin_panel_access() = '{"legal_ready": false, "segments": false, "support": false, "clinician": false}', 'başlangıçta hepsi kapalı');
select tst.fails_with($$select public.admin_segments()$$, 'kapalı', 'gruplar kapalı');
select tst.fails_with($$select public.admin_segment_families('new')$$, 'kapalı', 'grup listesi kapalı');
select tst.fails_with($$select public.admin_support_access_open(tst.fam(1), 'D-AAAAA1', false, 'deneme')$$, 'kapalı', 'destek kapalı');
select tst.fails_with($$select public.admin_panel_access_set('support', true, 'aç')$$, 'yayımlanmadan', 'metin yayımlanmadan bölüm açılamaz');
select tst.fails_with($$select public.admin_panel_access_set('legal_ready', true, 'aç')$$, 'Geçersiz', 'metin hazır işareti panelden konamaz');
reset role;
-- yalnız bölüm anahtarı açık, metin hazır değil: yine kapalı
update public.app_config set value = value || '{"support": true, "segments": true}' where key = 'panel_access';
set role authenticated;
select tst.fails_with($$select public.admin_support_access_open(tst.fam(1), 'D-AAAAA1', false, 'deneme')$$, 'kapalı', 'yalnız bölüm anahtarı yetmez');
reset role;
update public.app_config set value = value || '{"legal_ready": true}' where key = 'panel_access';

-- ------------------------------------------------ gruplar
insert into public.activity_days (user_id, app, day) select tst.u(1), 'parent', tst.d() - g from generate_series(0, 19) g on conflict do nothing;
insert into public.activity_days (user_id, app, day) values (tst.u(2), 'parent', tst.d() - 20) on conflict do nothing;
update public.families set created_at = now() - interval '100 days' where id in (tst.fam(1), tst.fam(2));
insert into auth.users (id, is_anonymous, raw_user_meta_data) values (tst.u(501), true, '{}') on conflict do nothing;
update public.children set user_id = tst.u(501) where id = tst.u(101);
set role authenticated;
select tst.as_mfa(tst.u(90));
select tst.check((select jsonb_object_agg(x ->> 'key', x -> 'families') from jsonb_array_elements(public.admin_segments()) x)
                 = '{"new": 1, "setup": 0, "loyal": 1, "steady": 0, "light": 0, "at_risk": 1, "lost": 0}', 'aileler doğru grupta; yönetici ailesi sayılmaz');
select tst.check(public.admin_segment_families('loyal') -> 'rows' -> 0 ->> 'family_id' = tst.fam(1)::text, 'grubun aileleri listelenir');
select tst.fails_with($$select public.admin_segment_families('linked')$$, 'Grup bulunamadı', 'uzman bağlantısı diye bir grup yok');
select tst.as_mfa(tst.u(91));
select tst.fails_with($$select public.admin_segments()$$, 'rolün yetmiyor', 'destek rolü grupları göremez');
select tst.fails_with($$select public.admin_support_access_open(tst.fam(1), 'D-AAAAA1', false, 'deneme')$$, 'rolün yetmiyor', 'destek rolü erişim açamaz');
select tst.as_user(tst.u(90));
select tst.fails_with($$select public.admin_support_access_open(tst.fam(1), 'D-AAAAA1', false, 'deneme')$$, 'İki adımlı', 'iki adımlı giriş şart');

-- ------------------------------------------------ erişim açma
select tst.as_mfa(tst.u(90));
select tst.fails_with($$select public.admin_support_access_open(tst.fam(1), 'D-YOKYOK', false, 'deneme')$$, 'Talep bulunamadı', 'olmayan talep');
select tst.fails_with($$select public.admin_support_access_open(tst.fam(1), 'D-AAAAA2', false, 'deneme')$$, 'kayıtlı bir ebeveyn', 'başka adresten gelen talep');
select tst.fails_with($$select public.admin_support_access_open(tst.fam(2), 'D-AAAAA1', false, 'deneme')$$, 'kayıtlı bir ebeveyn', 'talep başka aileye ait');
select tst.fails_with($$select public.admin_support_access_open(tst.fam(1), 'D-AAAAA3', false, 'deneme')$$, '90 günden', 'eski talep');
select tst.fails($$select public.admin_support_access_open(tst.fam(1), 'D-AAAAA1', false, '')$$, 'gerekçe şart');
-- bildirim yok: açılış yalnız ebeveynin kayıtlı adresinden doğrulanmış e-postayla (20261226190000)
select tst.fails_with($$select public.admin_support_access_open(tst.fam(1), 'D-AAAAA1', false, 'deneme')$$, 'doğrulanmış bir e-posta', 'doğrulanmış e-posta yoksa açılamaz');
reset role;
insert into public.support_messages (id, request_id, direction, from_email, body, auth, created_at) values
  (tst.u(601), tst.u(401), 'in', 'veli1@example.com', 'Adı Eda olacak', 'fail', now() - interval '50 minutes');
select tst.check(public.support_edit_state(tst.u(401), 'veli1@example.com') ->> 'written_at' is null, 'kimliği doğrulanmayan e-posta sayılmaz');
insert into public.support_messages (id, request_id, direction, from_email, body, auth, created_at) values
  (tst.u(607), tst.u(401), 'in', 'yabanci@example.com', 'Ben de yazıyorum', 'pass', now() - interval '45 minutes');
set role authenticated;
select tst.fails_with($$select public.admin_support_access_open(tst.fam(1), 'D-AAAAA1', false, 'deneme')$$, 'doğrulanmış bir e-posta', 'doğrulanmamış ya da başka adresten e-postayla açılamaz');
reset role;
insert into public.support_messages (id, request_id, direction, from_email, body, auth, created_at) values
  (tst.u(602), tst.u(401), 'in', 'Veli1@Example.com', 'Adı Eda olacak', 'pass', now() - interval '40 minutes');
set role authenticated;
select public.admin_support_access_open(tst.fam(1), 'd-aaaaa1', false, 'Ad düzeltme isteği');
reset role;
select tst.check((select expires_at > now() + interval '23 hours' and expires_at <= now() + interval '24 hours' from public.support_access where id = tst.acc()), 'açılış 24 saat geçerli, 60 dakika değil');
set role authenticated;
select tst.check(public.admin_support_data(tst.acc()) #>> '{children,0,name}' = 'Ada', 'çocuk ve geçmişi görünür');
select tst.check(jsonb_array_length(public.admin_support_data(tst.acc()) #> '{children,0,routines,0,days}') = 1, 'rutin geçmişi günüyle görünür');
select tst.check(public.admin_support_data(tst.acc())::text !~ 'GİZLİ', 'davranış metni talep onunla ilgili değilse dönmez');
select tst.check(public.admin_support_data(tst.acc())::text !~ 'audio|avatar|Efe|Kitap', 'ses, fotoğraf ve başka aile yok');
select tst.fails($$select * from public.support_access$$, 'tablo istemciye kapalı');
select tst.fails($$select * from public.support_edits$$, 'defter istemciye kapalı');
select tst.fails($$select public.support_access_of(tst.acc())$$, 'iç işlev istemciye kapalı');

-- ------------------------------------------------ düzeltme: iki şart
select tst.fails_with($$select public.admin_support_edit(tst.acc(), 'child', tst.u(101), 'name', 'Ada', 'Eda', true, 'yazılı istek')$$, 'siz mi gönderdiniz', 'onay sorulmadan düzeltilemez');
reset role;
insert into public.support_messages (id, request_id, direction, body, send_status, sent_at, created_at) values
  (tst.u(603), tst.u(401), 'out', 'Merhaba. Bu talebi siz mi gönderdiniz? Ad: Ada → Eda', 'sent', now() - interval '30 minutes', now() - interval '30 minutes');
insert into public.support_messages (id, request_id, direction, from_email, body, auth, created_at) values
  (tst.u(604), tst.u(401), 'in', 'yabanci@example.com', 'Evet', 'pass', now() - interval '25 minutes');
set role authenticated;
select tst.fails_with($$select public.admin_support_edit(tst.acc(), 'child', tst.u(101), 'name', 'Ada', 'Eda', true, 'yazılı istek')$$, 'siz mi gönderdiniz', 'başka adresin yanıtı sayılmaz');
reset role;
insert into public.support_messages (id, request_id, direction, from_email, body, auth, created_at) values
  (tst.u(605), tst.u(401), 'in', 'veli1@example.com', 'Evet, ben gönderdim', 'pass', now() - interval '20 minutes');
set role authenticated;
select tst.fails_with($$select public.admin_support_edit(tst.acc(), 'child', tst.u(101), 'name', 'Ada', 'Eda', false, 'yazılı istek')$$, 'Yanıtı okuduğunu', 'yanıt okunmadan düzeltilemez');
select tst.fails_with($$select public.admin_support_edit(tst.acc(), 'child', tst.u(101), 'name', 'Adaa', 'Eda', true, 'yazılı istek')$$, 'arada değişti', 'ekrandaki değer eskiyse yazılmaz');
select tst.fails_with($$select public.admin_support_edit(tst.acc(), 'child', tst.u(102), 'name', 'Efe', 'Eda', true, 'yazılı istek')$$, 'bu ailede bulunamadı', 'başka ailenin kaydı');
select tst.fails_with($$select public.admin_support_edit(tst.acc(), 'child', tst.u(101), 'user_id', '', 'x', true, 'yazılı istek')$$, 'destekten düzeltilemez', 'listede olmayan alan');
select tst.fails_with($$select public.admin_support_edit(tst.acc(), 'child', tst.u(101), 'name', 'Ada', ' ', true, 'yazılı istek')$$, 'boş bırakılamaz', 'ad boş olamaz');
select tst.fails_with($$select public.admin_support_edit(tst.acc(), 'child', tst.u(101), 'birthday', '2018-05-01', '2090-01-01', true, 'yazılı istek')$$, 'Doğum tarihi', 'ileri doğum tarihi');
select tst.fails_with($$select public.admin_support_edit(tst.acc(), 'behavior', tst.u(301), 'intensity', '4', '2', true, 'yazılı istek')$$, 'ilgili değil', 'davranış için erişim ayrıca seçilir');
select public.admin_support_edit(tst.acc(), 'child', tst.u(101), 'name', 'Ada', 'Eda', true, 'Yazılı istek');
select public.admin_support_edit(tst.acc(), 'child', tst.u(101), 'birthday', '2018-05-01', '2018-06-01', true, 'Yazılı istek');
select public.admin_support_edit(tst.acc(), 'routine', tst.u(201), 'title', 'Diş fırçala', 'Diş fırçalama', true, 'Yazılı istek');
select public.admin_support_edit(tst.acc(), 'routine', tst.u(201), 'end_date', '', (tst.d() + 30)::text, true, 'Yazılı istek');
select public.admin_support_edit(tst.acc(), 'routine', tst.u(201), 'reminder', '', '08:30', true, 'Yazılı istek');
select public.admin_support_edit(tst.acc(), 'parent', tst.u(1), 'nickname', 'Veli Bir', 'Anne', true, 'Yazılı istek');
select tst.fails_with($$select public.admin_support_edit(tst.acc(), 'parent', tst.u(2), 'nickname', 'Veli İki', 'Baba', true, 'Yazılı istek')$$, 'bu ailede bulunamadı', 'başka ebeveynin adı');
select tst.fails($$select public.admin_support_edit(tst.acc(), 'routine', tst.u(201), 'reminder', '08:30', '99:99', true, 'Yazılı istek')$$, 'tablonun kuralı geçerli');
select tst.check(public.admin_support_data(tst.acc()) #>> '{children,0,name}' = 'Eda', 'düzeltme kaydedildi');
select tst.check(jsonb_array_length(public.admin_support_data(tst.acc()) -> 'edits') = 6, 'her düzeltme defterde eski ve yeni değeriyle');
-- davranış kaydı: yeni erişim
select public.admin_support_access_open(tst.fam(1), 'D-AAAAA1', true, 'Davranış kaydı düzeltme isteği');
select tst.check(public.admin_support_data(tst.acc()) #>> '{children,0,behaviors,0,behavior}' = 'GİZLİ-davranış', 'talep ilgiliyse metin görünür');
select public.admin_support_edit(tst.acc(), 'behavior', tst.u(301), 'intensity', '4', '2', true, 'Yazılı istek');
select public.admin_support_edit(tst.acc(), 'behavior', tst.u(301), 'consequence', 'GİZLİ-sonra', '', true, 'Yazılı istek');
select tst.fails_with($$select public.admin_support_edit(tst.acc(), 'behavior', tst.u(301), 'occurred_at', (public.admin_support_data(tst.acc()) #>> '{children,0,behaviors,0,occurred_at}'), (now() + interval '2 days')::text, true, 'Yazılı istek')$$, 'ileri tarihte', 'ileri zaman yazılamaz');
reset role;
select tst.check((select support_edited_at is not null and intensity = 2 and consequence = '' from public.abc_events where id = tst.u(301)), 'davranış kaydında destek işareti');
select tst.check((select count(*) from public.notifications where user_id = tst.u(1) and title = 'Kaydın düzeltildi') = 0, 'düzeltme kendiliğinden bildirmez (onay kuyruğunda işaretlenirse gider)');
select tst.check(not exists (select 1 from public.notifications where title = 'Destek ekibi kayıtlarını açtı' or body ~ 'düzeltme isteği|bakılıyor'), 'açılış aileye bildirilmez (Oguz, 26 Aralık 2026)');
select tst.check((select count(*) from public.admin_audit where action = 'support.access_open') = 2, 'her açılış denetim kaydında');
select tst.check(not exists (select 1 from public.admin_audit where action like 'support.%' and (coalesce(after::text, '') || coalesce(before::text, '')) ~ 'Eda|Ada|GİZLİ|Anne'), 'denetim kaydında değer yok');
select tst.check((select count(*) from public.support_edits where confirm_message = tst.u(605)) = 8, 'dayandığı onay iletisi kayıtlı');
select tst.check(jsonb_array_length(public.data_export_of(tst.u(1)) #> '{destek_duzeltmeleri,duzeltmeler}') = 8 and public.data_export_of(tst.u(2)) #> '{destek_duzeltmeleri,duzeltmeler}' = '[]', 'KVKK dökümünde ebeveynin kendi düzeltmeleri');
-- yeni soru sorulunca eski yanıt yetmez
insert into public.support_messages (id, request_id, direction, body, send_status, sent_at) values (tst.u(606), tst.u(401), 'out', 'Bu talebi siz mi gönderdiniz? (ikinci değişiklik)', 'sent', now());
select tst.check(public.support_edit_state(tst.u(401), 'veli1@example.com') ->> 'answered_at' is null, 'yeni soruya yeni yanıt gerekir');

-- ------------------------------------------------ süre, defter, silme
select tst.fails_with($$update public.support_edits set new_value = 'x'$$, 'değiştirilemez', 'defter değiştirilemez');
select tst.fails_with($$delete from public.support_edits$$, 'değiştirilemez', 'defter silinemez');
update public.support_access set expires_at = now() - interval '1 second';
set role authenticated;
select tst.fails_with($$select public.admin_support_data(tst.acc())$$, 'süresi doldu', 'süre dolunca kapanır');
select public.admin_support_access_open(tst.fam(1), 'D-AAAAA1', false, 'Yeniden bakış');
select public.admin_support_access_close(tst.acc());
select tst.fails_with($$select public.admin_support_data(tst.acc())$$, 'süresi doldu', 'kapatılan erişim çalışmaz');
select public.admin_support_access_open(tst.fam(1), 'D-AAAAA1', false, 'Yeniden bakış');
select public.admin_panel_access_set('support', false, 'Bölümü kapat');
select tst.fails_with($$select public.admin_support_data(tst.acc())$$, 'kapalı', 'bölüm kapanınca açık erişim de kapanır');
reset role;
delete from public.families where id = tst.fam(1);
select tst.check((select count(*) = 8 and count(coalesce(old_value, new_value, family_id::text, record_id::text, parent_id::text)) = 0 from public.support_edits), 'hesap silinince değer ve kimlik kalmaz, satır kalır');
select tst.check(not exists (select 1 from public.support_access), 'erişim kaydı aileyle silinir');
select set_config('moyo.support_edits_maintenance', 'on', false);
update public.support_edits set edited_at = now() - interval '4 years' where id = (select min(id) from public.support_edits);
select set_config('moyo.support_edits_maintenance', '', false);
select tst.check(public.support_access_prune() = 1, 'üç yılı dolan bir satır bulunur');
select tst.check((select count(*) from public.support_edits) = 7, 'üç yılı dolan satır silinir');
