-- =====================================================================
-- Yasal metinler v4: yürürlük tarihini bugüne çeker ve beş taslağı TEK ADIMDA yayımlar (22 Aralık 2026).
-- Önkoşul: migrations/20261221231142_legal_seed.sql (v4 taslakları). Yalnız Oguz çalıştırır; çalıştırmak yayın kararıdır.
-- Yayımlananlar: gizlilik, aydinlatma-ebeveyn, aydinlatma-cocuk, alt-isleyenler, kvkk-basvuru (v3 → v4).
-- Yeniden onay isteyen: aydinlatma-ebeveyn (Moyo) ve aydinlatma-cocuk (Moyo'da veli). Öteki üçü yalnız bilgi.
-- Ne yapar: (1) beş taslak yoksa ya da şablonu yoksa hiçbir şey yapmadan durur; (2) legal_identity.effective = bugün
-- (İstanbul); (3) yalnız bu beş taslağın "Yürürlük tarihi:" satırındaki günü bugüne çevirir (şablon body_tpl kullanılmaz;
-- bayat ya da boş şablon riski yok, metnin geri kalanı aynen kalır) ve beşinde de bugünün tarihini doğrular; (4) admin_legal_publish ile aynı işlemi
-- yapar (eski sürüm 'retired', v4 'published', ekip işlemleri kaydı); (5) sonucu tablo olarak gösterir.
-- 20261214151500_legal_effective_today.sql YENİDEN ÇALIŞTIRILMAZ (bütün taslaklara dokunur); bu dosya yalnız beş metne.
-- İkinci kez çalışırsa taslak kalmadığı için hiçbir şeyi değiştirmeden sonucu gösterir.
-- =====================================================================
do $$
declare
  keys text[] := array['gizlilik','aydinlatma-ebeveyn','aydinlatma-cocuk','alt-isleyenler','kvkk-basvuru'];
  k text;
  owner uuid;
  ready int;
  today text := public.legal_date_tr((now() at time zone 'Europe/Istanbul')::date);
begin
  select count(*) into ready from public.legal_documents
   where key = any(keys) and version = 'v4' and status = 'draft';
  if ready = 0 and (select count(*) from public.legal_documents where key = any(keys) and version = 'v4' and status = 'published') = 5 then
    raise notice 'v4 zaten yayında; değişiklik yapılmadı';
    return;
  end if;
  if ready <> 5 then
    raise exception 'Beş v4 taslağından % tanesi hazır; yayın yapılmadı. Önce yasal tohum (20261221231142) çalıştırılmalı.', ready;
  end if;
  select user_id into owner from public.admin_users where role = 'owner' limit 1;
  if owner is null then raise notice 'Panel sahibi (owner) bulunamadı; yayın yapılmadı'; return; end if;   -- test veritabanı

  update public.legal_identity set effective = (now() at time zone 'Europe/Istanbul')::date, updated_at = now() where id;
  update public.legal_documents
     set body_md = regexp_replace(body_md, '(Yürürlük tarihi: `?)([0-9]{1,2} [^ \n·`]+ [0-9]{4}|\[TARİH\])', '\1' || today)
   where key = any(keys) and version = 'v4' and status = 'draft';

  if (select count(*) from public.legal_documents where key = any(keys) and version = 'v4' and status = 'draft'
        and (body_md like '%Yürürlük tarihi: ' || today || '%'
             or body_md like '%Yürürlük tarihi: `' || today || '%')) <> 5 then
    raise exception 'Yürürlük tarihi beş metinde bugüne çevrilemedi; yayın yapılmadı';
  end if;

  if exists (select 1 from public.legal_documents where key = any(keys) and version = 'v4'
              and body_md ~ '\[(AD SOYAD|ADRES|KEP ADRESİ|MERSİS/VKN|TARİH|YÜRÜRLÜK TARİHİ)\]') then
    raise exception 'Metinde doldurulmamış yer tutucu kaldı; yayın yapılmadı';
  end if;

  foreach k in array keys loop
    update public.legal_documents set status = 'retired' where key = k and status = 'published';
    update public.legal_documents set status = 'published', published_at = now() where key = k and version = 'v4';
    perform public.admin_log(owner, 'legal.publish', 'config', k || ':v4',
      'v4 toplu güncelleme (çocuğa hatırlatma, Android Oyun, 5651 trafik kaydı, yürürlük tarihi); SQL Editor');
  end loop;
end $$;

-- Sonuç: beş satır "v4 · published · bugünün tarihi" görünmeli; yeniden_onay yalnız iki aydınlatmada "evet".
select d.key as metin, d.version as surum, d.status as durum,
       substring(d.body_md from 'Yürürlük[^:\n]*: *`?([0-9]{1,2} [^ \n·`]+ [0-9]{4})') as yururluk,
       case when d.requires_acceptance then 'evet' else 'hayır' end as yeniden_onay
  from public.legal_documents d
 where d.key in ('gizlilik','aydinlatma-ebeveyn','aydinlatma-cocuk','alt-isleyenler','kvkk-basvuru')
   and d.status = 'published'
 order by d.key;
