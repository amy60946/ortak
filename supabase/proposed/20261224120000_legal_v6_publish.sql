-- =====================================================================
-- Gizlilik Politikası v6: yürürlük tarihini bugüne çeker ve TEK ADIMDA yayımlar (taslak 24 Aralık 2026).
-- Önkoşul: 20261223220705_legal_seed (taslaklar; yayın sayfasında aynı kopyada önce gelir).
-- Yalnız Oguz çalıştırır; çalıştırmak yayın kararıdır.
-- Değişen: tamamlanmamış Google / Apple kaydının kendiliğinden silinmesi (3. bölüm, 12. bölüm saklama tablosu).
-- Yeniden onay: YOK (gizlilik politikası yalnız bilgi). Öteki metinler değişmez.
-- Taslak yoksa durur; owner yoksa (test veritabanı) dokunmaz; ikinci kez çalışırsa "zaten yayında" der.
-- =====================================================================
do $$
declare
  owner uuid;
  cnt int;
  today text := public.legal_date_tr((now() at time zone 'Europe/Istanbul')::date);
begin
  perform 1 from public.legal_documents where key = 'gizlilik' for update;
  if exists (select 1 from public.legal_documents where key = 'gizlilik' and version = 'v6' and status = 'published') then
    raise notice 'gizlilik v6 zaten yayında; değişiklik yapılmadı'; return;
  end if;
  if not exists (select 1 from public.legal_documents where key = 'gizlilik' and version = 'v6' and status = 'draft') then
    raise exception 'gizlilik v6 taslağı yok; yayın yapılmadı. Önce yasal tohum çalıştırılmalı.';
  end if;
  select user_id into owner from public.admin_users where role = 'owner' limit 1;
  if owner is null then raise notice 'Panel sahibi (owner) bulunamadı; yayın yapılmadı'; return; end if;   -- test veritabanı

  update public.legal_identity set effective = (now() at time zone 'Europe/Istanbul')::date, updated_at = now() where id;
  update public.legal_documents
     set body_md = regexp_replace(body_md, '(Yürürlük tarihi: `?)([0-9]{1,2} [^ \n·`.]+ [0-9]{4}|\[TARİH\]|\[YÜRÜRLÜK TARİHİ\])', '\1' || today, 'g')
   where key = 'gizlilik' and version = 'v6' and status = 'draft';

  if exists (select 1 from public.legal_documents where key = 'gizlilik' and version = 'v6'
              and (body_md ~ '\[(AD SOYAD|ADRES|KEP ADRESİ|MERSİS/VKN|TARİH|YÜRÜRLÜK TARİHİ)\]'
                   or (body_md not like '%Yürürlük tarihi: ' || today || '%'
                       and body_md not like '%Yürürlük tarihi: `' || today || '%'))) then
    raise exception 'gizlilik v6 metninde tarih bugüne çevrilemedi ya da yer tutucu kaldı; yayın yapılmadı';
  end if;

  update public.legal_documents set status = 'retired' where key = 'gizlilik' and status = 'published';
  update public.legal_documents set status = 'published', published_at = now()
   where key = 'gizlilik' and version = 'v6' and status = 'draft';
  get diagnostics cnt = row_count;
  if cnt <> 1 then raise exception 'gizlilik v6 yayımlanamadı; değişiklik geri alındı'; end if;
  perform public.admin_log(owner, 'legal.publish', 'config', 'gizlilik:v6',
    'v6: tamamlanmamış Google / Apple kaydının silinmesi; uzmanın gördüğü "Yapamam" nedeni ve ses kaydı; SQL Editor');
end $$;

-- Sonuç: tek satır; gizlilik v6, published, bugünün tarihi, yeniden_onay "hayır".
select d.key as metin, d.version as surum, d.status as durum,
       to_char(d.published_at at time zone 'Europe/Istanbul', 'DD.MM.YYYY') as yayin,
       case when d.requires_acceptance then 'evet' else 'hayır' end as yeniden_onay
  from public.legal_documents d
 where d.key = 'gizlilik' and d.status = 'published';
