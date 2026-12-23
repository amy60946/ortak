-- Tanıtım e-postası izni (proposed/20261223140000_marketing_consent.sql): kapalı başlar, bayrak, metin sürümü, defter, geri alma,
-- listeden çıkma, e-posta değişimi, uygulamalar ayrı, yetki, veri dökümü, hesap silme.
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.fails(sql text, frag text, msg text) returns void language plpgsql as $$
begin
  begin execute sql;
  exception when others then
    if position(frag in sqlerrm) = 0 then raise exception 'TEST BAŞARISIZ (başka hata: %): %', sqlerrm, msg; end if;
    return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create or replace function tst.u(s text) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-00000000' || s)::uuid $$;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.n(u text, a text) returns bigint language sql as $$
  select count(*) from public.marketing_consents where user_id = tst.u(u) and app = a $$;

insert into auth.users (id, is_anonymous, email, email_confirmed_at, raw_user_meta_data) values
  (tst.u('0a01'), false, 'anne@ornek.test', now(), '{"nickname": "Anne"}'),
  (tst.u('0a02'), false, 'baba@ornek.test', null, '{"nickname": "Baba"}'),
  (tst.u('0a03'), false, 'uzman@ornek.test', now(), '{"account": "clinician", "name": "Uzman", "clinic_name": "Klinik"}');

-- varsayılan: kapalı, bayrak kapalıyken görünmez ve açılamaz
select tst.as_user(tst.u('0a01'));
select tst.check((public.marketing_consent('parent') ->> 'on') = 'false' and (public.marketing_consent('parent') ->> 'available') = 'false',
                 'kapalı başlar, bayrak kapalıyken görünmez');
select tst.fails($$select public.marketing_consent_set('parent', true, 'tanitim-eposta-v1', 'ios')$$, 'şu an kullanılamıyor', 'bayrak kapalıyken açılmaz');
select tst.check((public.marketing_consent_set('parent', false) ->> 'on') = 'false' and tst.n('0a01', 'parent') = 0, 'hiç açılmamışı kapatmak kayıt üretmez');

update public.feature_flags set enabled = true where key = 'marketing_consent';
select tst.check((public.marketing_consent('parent') ->> 'available') = 'true' and (public.marketing_consent('parent') ->> 'on') = 'false',
                 'bayrak açılınca görünür, yine kapalı');
select tst.fails($$select public.marketing_consent_set('parent', true, 'eski-surum', 'ios')$$, 'güncellendi', 'eski metin sürümüyle açılmaz');
select tst.fails($$select public.marketing_consent_set('parent', true)$$, 'güncellendi', 'sürümsüz açılmaz');
select tst.fails($$select public.marketing_consent_set('parent', null, 'tanitim-eposta-v1')$$, 'Geçersiz', 'boş seçim reddedilir');
select tst.fails($$select public.marketing_consent('child')$$, 'Geçersiz', 'çocuk uygulamasında yok');
select tst.fails($$select public.marketing_consent('clinic')$$, 'kullanılamıyor', 'ebeveyn uzman iznine erişemez');

-- aç, yinele, kapat
select tst.check((public.marketing_consent_set('parent', true, 'tanitim-eposta-v1', 'ios') ->> 'on') = 'true', 'açılır');
select public.marketing_consent_set('parent', true, 'tanitim-eposta-v1', 'ios');
select tst.check(tst.n('0a01', 'parent') = 1, 'yinelenen açma ikinci kayıt üretmez');
select tst.check((select granted and email = 'anne@ornek.test' and text_version = 'tanitim-eposta-v1' and source = 'settings' and platform = 'ios'
                         and created_at is not null from public.marketing_consents where user_id = tst.u('0a01')), 'zaman, adres, metin sürümü, yer yazılır');
select tst.check(not (public.marketing_consent('parent')::jsonb ? 'token'), 'belirteç uygulamaya dönmez');
select tst.check(public.marketing_consent_state(tst.u('0a01'), 'parent') and not public.marketing_consent_state(tst.u('0a01'), 'clinic'), 'uygulamalar ayrı');

-- bayrak kapanınca izin açık olan yine görür ve kapatabilir
update public.feature_flags set enabled = false where key = 'marketing_consent';
select tst.check((public.marketing_consent('parent') ->> 'available') = 'true', 'izin açıkken anahtar kaybolmaz');
select tst.check((public.marketing_consent_set('parent', false, null, 'web') ->> 'on') = 'false' and tst.n('0a01', 'parent') = 2, 'bayrak kapalıyken de kapatılır');
select public.marketing_consent_set('parent', false);
select tst.check(tst.n('0a01', 'parent') = 2, 'yinelenen kapatma kayıt üretmez');
update public.feature_flags set enabled = true where key = 'marketing_consent';

-- e-posta değişince izin kapalı sayılır; yeniden açılınca yeni adresle kayıt
select public.marketing_consent_set('parent', true, 'tanitim-eposta-v1', 'ios');
update auth.users set email = 'yeni@ornek.test' where id = tst.u('0a01');
select tst.check((public.marketing_consent('parent') ->> 'on') = 'false', 'adres değişince izin geçmez');
update auth.users set email = 'anne@ornek.test' where id = tst.u('0a01');
select tst.check((public.marketing_consent('parent') ->> 'on') = 'false'
             and (select source from public.marketing_consents where user_id = tst.u('0a01') order by id desc limit 1) = 'email_change', 'eski adrese dönünce kendiliğinden açılmaz');
update auth.users set email = 'yeni@ornek.test' where id = tst.u('0a01');
select tst.check(tst.n('0a01', 'parent') = 4, 'kapalı izinde adres değişimi kayıt üretmez');
select public.marketing_consent_set('parent', true, 'tanitim-eposta-v1', 'ios');
select tst.check(public.marketing_consent_state(tst.u('0a01'), 'parent')
             and (select email from public.marketing_consents where user_id = tst.u('0a01') order by id desc limit 1) = 'yeni@ornek.test', 'yeni adresle yeniden izin');

-- listeden çıkma bağlantısı: eski adrese giden bağlantı yeni adresin iznini kapatmaz; ikinci tıklama kayıt üretmez
select tst.check(public.marketing_unsubscribe((select token from public.marketing_consents where user_id = tst.u('0a01') order by id limit 1))
             and public.marketing_consent_state(tst.u('0a01'), 'parent'), 'eski adresin bağlantısı yeni izni kapatmaz');
create table tst.tok as select token from public.marketing_consents where user_id = tst.u('0a01') order by id desc limit 1;
select tst.check(public.marketing_unsubscribe((select token from tst.tok)), 'belirteç tanınır');
select tst.check(not public.marketing_consent_state(tst.u('0a01'), 'parent')
             and (select source from public.marketing_consents where user_id = tst.u('0a01') order by id desc limit 1) = 'unsubscribe_link', 'listeden çıkıldı, yeri yazıldı');
select tst.check(public.marketing_unsubscribe((select token from tst.tok)) and tst.n('0a01', 'parent') = 6, 'ikinci tıklama kayıt üretmez');
select tst.check(not public.marketing_unsubscribe(gen_random_uuid()), 'bilinmeyen belirteç');

-- doğrulanmamış adres
select tst.as_user(tst.u('0a02'));
select tst.fails($$select public.marketing_consent_set('parent', true, 'tanitim-eposta-v1', 'ios')$$, 'doğrula', 'doğrulanmamış adresle açılmaz');

-- uzman
select tst.as_user(tst.u('0a03'));
select tst.check((public.marketing_consent_set('clinic', true, 'tanitim-eposta-v1', 'web') ->> 'on') = 'true'
             and (public.marketing_consent('clinic') ->> 'body') like '%kapatabilirsiniz%', 'uzman kendi metniyle açar');

-- defter ve metin değiştirilemez
select tst.fails($$update public.marketing_consents set granted = true$$, 'değiştirilemez', 'defter satırı değiştirilemez');
select tst.fails($$update public.marketing_consent_texts set body = 'başka bir metin'$$, 'değiştirilemez', 'izin metni değiştirilemez');
select tst.fails($$delete from public.marketing_consent_texts$$, 'değiştirilemez', 'izin metni silinemez');

select tst.fails($$delete from public.marketing_consents$$, 'değiştirilemez', 'defter satırı silinemez');
select tst.fails($$truncate public.marketing_consents$$, 'değiştirilemez', 'defter boşaltılamaz');

-- yeni sürüm: açık izin sürer, eski sürümle yeni izin alınmaz
update public.marketing_consent_texts set is_current = false where app = 'clinic';
insert into public.marketing_consent_texts (app, version, title, body, is_current) values ('clinic', 'tanitim-eposta-v2', 'Kampanya', 'Yeni metin, ikinci sürüm.', true);
select tst.check((public.marketing_consent('clinic') ->> 'on') = 'true' and (public.marketing_consent('clinic') ->> 'version') = 'tanitim-eposta-v2', 'yeni sürüm');

-- veri dökümü ve hesap silme
select tst.check(jsonb_array_length(public.data_export_of(tst.u('0a01')) -> 'tanitim_izinleri') = 6
             and not ((public.data_export_of(tst.u('0a01')) -> 'tanitim_izinleri' -> 0) ? 'token')
             and public.data_export_of(tst.u('0a01')) ? 'yasal_onaylar', 'dökümde izin kayıtları, belirteç yok');
delete from auth.users where id = tst.u('0a01');
select tst.check(tst.n('0a01', 'parent') = 0, 'hesap silinince izin kayıtları silinir');

-- yetki
select tst.check(not has_table_privilege('authenticated', 'public.marketing_consents', 'select')
             and not has_table_privilege('authenticated', 'public.marketing_consents', 'insert')
             and not has_table_privilege('authenticated', 'public.marketing_consent_texts', 'select')
             and not has_table_privilege('anon', 'public.marketing_consents', 'select')
             and (select bool_and(relrowsecurity) from pg_class where oid in ('public.marketing_consents'::regclass, 'public.marketing_consent_texts'::regclass)), 'tablolar kapalı');
select tst.check(not has_function_privilege('authenticated', 'public.marketing_unsubscribe(uuid)', 'execute')
             and not has_function_privilege('authenticated', 'public.marketing_consent_state(uuid, text)', 'execute')
             and not has_function_privilege('anon', 'public.marketing_consent(text)', 'execute')
             and not has_function_privilege('anon', 'public.marketing_consent_set(text, boolean, text, text)', 'execute')
             and has_function_privilege('authenticated', 'public.marketing_consent_set(text, boolean, text, text)', 'execute')
             and has_function_privilege('service_role', 'public.marketing_unsubscribe(uuid)', 'execute'), 'işlev yetkileri');
