-- Yasal metinlerde işletenin kimliği sunucuda doldurulur (proposed/20261209100000_legal_identity.sql)
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.fails(sql text, msg text) returns void language plpgsql as $$
begin
  begin execute sql; exception when others then raise notice 'ok (beklenen hata): % → %', msg, sqlerrm; return; end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
grant usage on schema tst to authenticated, anon;
grant execute on all functions in schema tst to authenticated, anon;
create or replace function tst.body(k text) returns text language sql as $$
  select body_md from public.legal_documents where key = k and version = 'v1'
$$;
create or replace function tst.ph(s text) returns boolean language sql as $$
  select s ~ '\[(AD SOYAD|ADRES|KEP ADRESİ|MERSİS/VKN|TARİH|YÜRÜRLÜK TARİHİ)\]'
$$;

-- ---------------------------------------------------------------- değer girilmeden metin aynı
select tst.check((select count(*) from public.legal_documents where status = 'draft' and tst.ph(body_md)) >= 5,
                 'tohumdaki taslak metinlerde yer tutucu var');
select tst.check(public.legal_fill('[AD SOYAD], [ADRES]') = '[AD SOYAD], [ADRES]', 'kimlik yokken doldurma metni değiştirmez');

-- ---------------------------------------------------------------- erişim
set role authenticated;
select tst.fails($$select * from public.legal_identity$$, 'oturum açmış kullanıcı kimlik tablosunu okuyamaz');
select tst.fails($$select public.legal_identity_set('Deneme Kişi', 'Örnek Mah. 1, İstanbul')$$, 'oturum açmış kullanıcı kimlik giremez');
select tst.fails($$select public.legal_fill('[AD SOYAD]')$$, 'oturum açmış kullanıcı doldurma işlevini çağıramaz');
reset role;
set role anon;
select tst.fails($$select * from public.legal_identity$$, 'anon kimlik tablosunu okuyamaz');
reset role;
select tst.fails($$select public.legal_identity_set(' ', 'Örnek Mah. 1, İstanbul')$$, 'ad boş olamaz');
select tst.fails($$select public.legal_identity_set('Deneme [Kişi]', 'Örnek Mah. 1, İstanbul')$$, 'köşeli parantez reddedilir');

-- ---------------------------------------------------------------- doldurma (KEP ve MERSİS/VKN yok)
select tst.check((public.legal_identity_set('Deneme Kişi', 'Örnek Mah. Test Sok. No 1, Kadıköy / İstanbul', '2026-12-09')::jsonb
                    -> 'docs_with_placeholders') = '[]'::jsonb, 'bütün taslaklar doldu, yer tutucu kalmadı');
select tst.check((select count(*) from public.legal_documents where status = 'draft' and tst.ph(body_md)) = 0
             and (select count(*) from public.legal_documents where status = 'draft' and body_md ~ 'MERSİS') = 0
             and (select count(*) from public.legal_documents where status = 'draft' and body_md like '%`Deneme Kişi`%') = 0,
                 'yer tutucu, MERSİS ifadesi ve ters tırnaklı ad kalmadı');
select tst.check(position('Deneme Kişi' in tst.body('gizlilik')) > 0 and position('9 Aralık 2026' in tst.body('gizlilik')) > 0
             and tst.ph((select body_tpl from public.legal_documents where key = 'gizlilik' and version = 'v1')),
                 'gizlilikte ad ve yürürlük günü; özgün metin body_tpl''de');
select tst.check(position('imzalı olarak Örnek Mah. Test Sok. No 1, Kadıköy / İstanbul adresine.' in tst.body('aydinlatma-ebeveyn')) > 0
             and position('KEP)' in tst.body('aydinlatma-ebeveyn')) = 0,
                 'aydınlatmada KEP maddesi çıktı, önceki madde noktayla biter');
select tst.check((select count(*) from public.legal_documents where status = 'draft' and body_md ~ '\| \*\*KEP\*\* \|') = 0
             and (select count(*) from public.legal_documents where status = 'draft'
                   and body_md like '%yazılı ve imzalı; KEP:%') = 0
             and (select count(*) from public.legal_documents where status = 'draft'
                   and version = public.legal_current_version(key)
                   and body_md like '%Kadıköy / İstanbul adresine yazılı ve imzalı.%') = 1,
                 'KEP tablo satırı ve "; KEP: …" ifadesi çıktı');
select tst.check(position('Adresimiz Örnek Mah. Test Sok. No 1, Kadıköy / İstanbul.' in tst.body('kosullar-parentapp')) > 0,
                 'koşullarda "MERSİS/VKN …" ifadesi iki noktasız da çıkar');

-- ---------------------------------------------------------------- değişiklik, yeni tohum, yayımlanmış metin
select public.legal_identity_set('Yeni Kişi', 'Başka Mah. 2, Ankara');
select tst.check(position('Yeni Kişi' in tst.body('gizlilik')) > 0 and position('Deneme Kişi' in tst.body('gizlilik')) = 0
             and position('9 Aralık 2026' in tst.body('gizlilik')) > 0,
                 'ad değişince metin yeniden dolar; yürürlük günü verilmezse eskisi kalır');
update public.legal_documents set body_md = body_tpl || E'\n\nEk: [AD SOYAD]' where key = 'gizlilik' and version = 'v1';
select tst.check(tst.body('gizlilik') like '%Ek: Yeni Kişi' and (select body_tpl from public.legal_documents where key = 'gizlilik' and version = 'v1') like '%Ek: [AD SOYAD]',
                 'yeni tohum (yer tutuculu metin) yazılınca dolar');
insert into public.legal_documents (key, version, title, apps, body_md, status, published_at)
  values ('deneme-yayin', 'v1', 'Deneme', '{web}', 'İşleten: [AD SOYAD]', 'published', now());
select public.legal_identity_set('Üçüncü Kişi', 'Başka Mah. 2, Ankara');
select tst.check((select body_md from public.legal_documents where key = 'deneme-yayin') = 'İşleten: [AD SOYAD]',
                 'yayımlanmış metne dokunulmaz');
select tst.check(public.legal_identity_set('Üçüncü Kişi', 'Başka Mah. 2, Ankara')::jsonb -> 'docs_with_placeholders'
                   = '["deneme-yayin v1"]'::jsonb, 'yer tutucusu kalan yayımlanmış metin listelenir');

-- ---------------------------------------------------------------- KEP ve MERSİS/VKN verilirse yazılır
select public.legal_identity_set('Üçüncü Kişi', 'Başka Mah. 2, Ankara', null, 'ornek@hs01.kep.tr', '1234567890');
select tst.check((select count(*) from public.legal_documents where status = 'draft' and version = public.legal_current_version(key)
                   and body_md like '%| **KEP** | ornek@hs01.kep.tr adresine%') = 1
             and position('MERSİS/VKN: 1234567890' in tst.body('aydinlatma-uzman')) > 0,
                 'KEP ve MERSİS/VKN verilince satırlar kalır, değerler yazılır');
select tst.check((select effective from public.legal_identity) = '2026-12-09', 'yürürlük günü korunur');

-- ---------------------------------------------------------------- şablon bayatlamaz (20261214164000_legal_tpl_fix.sql)
insert into public.legal_documents (key, version, title, apps, body_md) values ('tst-tpl', 'v1', 'Deneme', '{parent}', 'İlk metin');
update public.legal_documents set body_tpl = body_md, body_md = 'İlk metin (temiz)' where key = 'tst-tpl';
select tst.check((select body_tpl from public.legal_documents where key = 'tst-tpl') = 'İlk metin',
                 'şablonu kendisi yazan komut (inceleme görünümü) korunur');
update public.legal_documents set body_md = 'Yeni metin' where key = 'tst-tpl';
select tst.check((select body_tpl is null and body_md = 'Yeni metin' from public.legal_documents where key = 'tst-tpl'),
                 'yer tutucusuz yeni metin eski şablonu siler');
update public.legal_documents set body_md = 'Yeni [TARİH]' where key = 'tst-tpl';
select tst.check((select body_tpl = 'Yeni [TARİH]' and not tst.ph(body_md) from public.legal_documents where key = 'tst-tpl'),
                 'yer tutuculu yeni metin şablonu yeniler ve doldurur');
update public.legal_documents set body_md = coalesce(body_tpl, body_md) where key = 'tst-tpl';
select tst.check((select body_md from public.legal_documents where key = 'tst-tpl') like 'Yeni %2026',
                 'şablondan geri yazma güncel metni verir');
delete from public.legal_documents where key = 'tst-tpl';
