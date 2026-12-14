-- =====================================================================
-- Yasal metinlerin yürürlük tarihini bugüne çeker (14 Aralık 2026, kullanıcı: "son güncellemeler eski tarihleri gösteriyor").
-- UYARI (14 Aralık 2026): uygulandı. Bayat şablon hatası yüzünden metinleri 13 Aralık kopyasına döndürdü; yeniden çalıştırılmaz.
--   Düzeltme: 12 metin v3 olarak yeni tohumla; tohum artık güncellenen taslağın şablonunu siler (tools/legal_seed.py).
--   Taslak metinlerdeki [TARİH] / [YÜRÜRLÜK TARİHİ] legal_identity.effective'ten dolar; bu gün kimlik girildiğinde
--   (9 Aralık 2026) kalmıştı. Ad ve adres değişmez, yalnız gün. Yayımlanmış metne dokunulmaz (yalnız taslaklar).
--   Yayımlamadan hemen önce, yayım günü çalıştırılır. Tekrar çalıştırılabilir.
--   Son sorgu her metnin durumunu gösterir: "yururluk" metindeki tarih, "guncel" uygulamaların ve sitelerin şu an
--   gösterdiği sürüm.
-- Önkoşul: migrations/20261209100000_legal_identity.sql.
-- =====================================================================
update public.legal_identity set effective = current_date, updated_at = now()
 where id and effective is distinct from current_date;

update public.legal_documents set body_md = body_tpl
 where status = 'draft' and body_tpl is not null;

select d.key, d.version, d.status,
       to_char(d.updated_at at time zone 'Europe/Istanbul', 'DD.MM.YYYY HH24:MI') as guncelleme,
       substring(d.body_md from 'Yürürlük[^:\n]*: *([0-9]{1,2} [^ \n·]+ [0-9]{4})') as yururluk,
       d.version = public.legal_current_version(d.key) as guncel
  from public.legal_documents d
 where d.status <> 'retired'
 order by d.key, (substring(d.version from 2))::int desc;
