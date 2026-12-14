-- Yasal metinlerde Apple incelemesi için geçici temiz görünüm (migrations/20261209200000_legal_review_mode.sql)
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
create table tst.once as select key, version, body_md from public.legal_documents where false;

-- ---------------------------------------------------------------- erişim
set role authenticated;
select tst.fails($$select public.legal_review_mode(true)$$, 'oturum açmış kullanıcı inceleme görünümünü açamaz');
select tst.fails($$select public.legal_review_clean('x')$$, 'oturum açmış kullanıcı temizleme işlevini çağıramaz');
reset role;
set role anon;
select tst.fails($$select public.legal_review_mode(true)$$, 'anon inceleme görünümünü açamaz');
reset role;
select tst.fails($$select public.legal_review_mode(null)$$, 'boş seçim reddedilir');

-- ---------------------------------------------------------------- açılış (canlıdaki gibi kimlik girilmiş)
select public.legal_identity_set('Deneme Kişi', 'Örnek Mah. Test Sok. No 1, Kadıköy / İstanbul');
insert into tst.once select key, version, body_md from public.legal_documents where status = 'draft';
select tst.check((select count(*) from tst.once where body_md like '%## Kısaca%') >= 10, 'özgün metinlerde Kısaca var');
select tst.check(((public.legal_review_mode(true))->>'changed_docs')::int = (select count(*) from tst.once),
                 'bütün taslak metinler temizlendi');
select tst.check(not exists (select 1 from public.legal_documents where status = 'draft' and body_md ~
  '## Kısaca|\[SÜRE\]|avukat|Avukat|EKRAN YOLU|eklenecek|imzalanacak|TASLAK|karar bekliyor|öneri:'),
  'taslak işareti, iç not ve yer tutucu kalmadı');
select tst.check(tst.body('gizlilik') ~ '^# Gizlilik Politikası\n\n## 1\. ', 'gizlilik başlıktan sonra 1. bölümle başlar');
select tst.check(tst.body('gizlilik') like '%imzadan sonra 5 iş günü içinde Kurul''a bildiririz.%', 'gizlilikte not sonrası cümle temiz');
select tst.check(tst.body('sozlesme-uzman') like '%kaldıracaksa bunu en az 30 gün önce bildirir.%', 'öneri değeri yazılır (30 gün)');
select tst.check(tst.body('sozlesme-uzman') like '%bildirim süresi en az 90 gün olur%', 'öneri değeri yazılır (90 gün)');
select tst.check(tst.body('veri-isleme-eki') like '%**en geç 24 saat** içinde%', 'kalın saat ifadesi doğru');
select tst.check(tst.body('veri-isleme-eki') like '%başvuruyu 5 iş günü içinde Uzmana%', 'iş günü önerisi yazılır');
select tst.check(tst.body('alt-isleyenler') like '%| En geç 7 gün içinde |%', '"içinde (öneri)" kalıbı');
select tst.check(tst.body('alt-isleyenler') like '%| Bulut altyapısı ve destek hizmetleri |%', '"eklenecek" notu tire ile birlikte çıkar');
select tst.check(tst.body('kosullar-parentapp') like '%bunu makul bir süre önce bildiririz.%', 'önerisi olmayan süre');
select tst.check(tst.body('kosullar-parentapp') like '%içinden (Aile › Hesap › Hesabımı sil) silebilirsiniz%', 'ekran yolu kalır, işaret çıkar');
select tst.check(tst.body('aydinlatma-uzman') like '%| Okuma aralığı: bugünden 14 gün önce ile 60 gün sonrası; eşitlemede yenilenir |%', 'takvim saklama hücresi');
select tst.check(tst.body('kvkk-basvuru') like '%Hesabımı sil; mesaj ve kayıtları silmek |%', 'noktalı virgüllü not çıkar');
select tst.check(tst.body('acik-riza-metinleri') like '%| Durum | — |%' and tst.body('acik-riza-metinleri') like '%## 2. %',
                 'rıza tablosu bozulmaz, sonraki bölüm durur');
select tst.check(tst.body('acik-riza-metinleri') not like '%consent_version%', 'teknik kayıt alt bölümü çıkar');
select tst.check(tst.body('gizlilik') like '%Deneme Kişi%', 'işletenin adı kalır');
select tst.check(((public.legal_review_mode(true))->>'changed_docs')::int = 0, 'ikinci açılış değişiklik yapmaz');

-- ---------------------------------------------------------------- kapanış: özgün metin geri gelir
select tst.check(((public.legal_review_mode(false))->>'changed_docs')::int = (select count(*) from tst.once),
                 'bütün metinler geri yazıldı');
select tst.check(not exists (select 1 from tst.once o join public.legal_documents d on d.key = o.key and d.version = o.version and d.status = 'draft'
                             where d.body_md is distinct from o.body_md), 'geri alınan metin özgünüyle aynı');
select tst.check(((public.legal_review_mode(false))->>'changed_docs')::int = 0, 'ikinci kapanış değişiklik yapmaz');
select tst.check(((public.legal_identity_set('Deneme Kişi', 'Örnek Mah. Test Sok. No 1, Kadıköy / İstanbul'))->'docs_with_placeholders')::text = '[]',
                 'kapanıştan sonra kimlik yine doldurur');
