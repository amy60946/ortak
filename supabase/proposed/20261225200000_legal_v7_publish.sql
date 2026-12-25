-- =====================================================================
-- Yasal metinler v7 paketi (hukuk_notlari AD; taslak 25 Aralık 2026): panelde analiz ve destek.
-- Yalnız Oguz çalıştırır; çalıştırmak yayın kararıdır. v6 paketi yayımlanmadan çalıştırılmaz.
-- Önkoşullar: (1) v6 yayında; (2) bu daldan üretilen yeni yasal tohum (v7 taslakları); (3) panel SQL'leri
--   (20261225110000_support_access.sql, 20261225120000_clinician_grants.sql; app_config 'panel_access').
-- Yayımlananlar: gizlilik v7, aydinlatma-ebeveyn v7, aydinlatma-cocuk v6, aydinlatma-uzman v6, kosullar-parentapp v6,
--   sozlesme-uzman v6, veri-isleme-eki v5, cerez-clinicapp-web v5.
-- Değişen: aile grupları (md. 5/2-f), kimliksiz toplamlar (rutin ve davranış sayıları), destek için kayıtlara bakma
--   ve yazılı istekle düzeltme, uzman kaydına uzmanın 72 saatlik izniyle erişim (seçenek 2A).
-- Sonunda app_config.panel_access.legal_ready = true yazar: panel bölümlerini açan tek yol budur.
-- app_config.app_errors.legal_ready = true da yazar (hata kaydı maddesi); bayrağı ayrıca owner açar.
-- Davranış kayıtlarının kimliksiz toplamı (app_config 'analysis' içinde behavior; önkoşul 20261225090000_analysis.sql) bu dosyada
--   AÇILMAZ: metin kapsıyor, açma kararı Oguz'un (hukuk_notlari AD).
-- Seçenek 1B ve 2B bu dosyada KAPALIDIR: yalnız seçilen B'nin metni yayına girdiyse aşağıdaki işaretli blok açılır.
-- Taslaklardan biri yoksa hiçbir şey yapmadan durur; owner yoksa (test veritabanı) dokunmaz; ikinci kez çalışırsa
-- "zaten yayında" der, değişiklik yapmaz.
-- =====================================================================
do $$
declare
  docs text[][] := array[['gizlilik','v7'],['aydinlatma-ebeveyn','v7'],['aydinlatma-cocuk','v6'],['aydinlatma-uzman','v6'],
                         ['kosullar-parentapp','v6'],['sozlesme-uzman','v6'],['veri-isleme-eki','v5'],
                         ['cerez-clinicapp-web','v5']];
  n int := array_length(docs, 1);
  i int;
  owner uuid;
  ready int := 0;
  live int := 0;
  cnt int;
  today text := public.legal_date_tr((now() at time zone 'Europe/Istanbul')::date);
begin
  select user_id into owner from public.admin_users where role = 'owner' limit 1;
  if owner is null then raise notice 'Panel sahibi (owner) bulunamadı; yayın yapılmadı'; return; end if;   -- test veritabanı
  if not exists (select 1 from public.app_config where key = 'panel_access') then
    raise exception 'Önce panel SQL''leri çalıştırılmalı (app_config panel_access yok); yayın yapılmadı';
  end if;

  perform 1 from public.legal_documents
   where key in ('gizlilik','aydinlatma-ebeveyn','aydinlatma-cocuk','aydinlatma-uzman','kosullar-parentapp','sozlesme-uzman','veri-isleme-eki','cerez-clinicapp-web')
   for update;
  for i in 1..n loop
    ready := ready + (select count(*) from public.legal_documents where key = docs[i][1] and version = docs[i][2] and status = 'draft');
    live  := live  + (select count(*) from public.legal_documents where key = docs[i][1] and version = docs[i][2] and status = 'published');
  end loop;
  if ready = 0 and live = n then raise notice 'v7 paketi zaten yayında; değişiklik yapılmadı'; return; end if;
  if ready <> n then
    raise exception 'Sekiz taslaktan % tanesi hazır; yayın yapılmadı. Önce v7 yasal tohumu çalıştırılmalı.', ready;
  end if;
  if exists (select 1 from public.legal_documents where key = 'gizlilik' and version = 'v6' and status = 'draft') then
    raise exception 'v6 paketi henüz yayımlanmamış; önce v6 yayımlanır';
  end if;

  update public.legal_identity set effective = (now() at time zone 'Europe/Istanbul')::date, updated_at = now() where id;
  for i in 1..n loop
    update public.legal_documents
       set body_md = regexp_replace(body_md, '(Yürürlük tarihi: `?)([0-9]{1,2} [^ \n·`.]+ [0-9]{4}|\[TARİH\]|\[YÜRÜRLÜK TARİHİ\])', '\1' || today, 'g')
     where key = docs[i][1] and version = docs[i][2] and status = 'draft' and body_md like '%Yürürlük tarihi:%';
  end loop;

  for i in 1..n loop
    if exists (select 1 from public.legal_documents where key = docs[i][1] and version = docs[i][2]
                and (body_md ~ '\[(AD SOYAD|ADRES|KEP ADRESİ|MERSİS/VKN|TARİH|YÜRÜRLÜK TARİHİ)\]'
                     or body_md ~ 'SEÇENEK [12]B'
                     or (body_md like '%Yürürlük tarihi:%'
                         and body_md not like '%Yürürlük tarihi: ' || today || '%'
                         and body_md not like '%Yürürlük tarihi: `' || today || '%'))) then
      raise exception '% metninde tarih bugüne çevrilemedi ya da yer tutucu kaldı; yayın yapılmadı', docs[i][1];
    end if;
  end loop;

  for i in 1..n loop
    update public.legal_documents set status = 'retired' where key = docs[i][1] and status = 'published';
    update public.legal_documents set status = 'published', published_at = now()
     where key = docs[i][1] and version = docs[i][2] and status = 'draft';
    get diagnostics cnt = row_count;
    if cnt <> 1 then raise exception '% % yayımlanamadı; hiçbir metin yayımlanmadı', docs[i][1], docs[i][2]; end if;
    perform public.admin_log(owner, 'legal.publish', 'config', docs[i][1] || ':' || docs[i][2],
      'v7 paketi: aile grupları, destek için bakma ve düzeltme, uzman kaydına süreli izin (hukuk_notlari AD); SQL Editor');
  end loop;

  -- Panel bölümlerinin yasal önkoşulu (A hâlleri). Bölümleri ayrıca owner panelden açar.
  update public.app_config set value = jsonb_set(value, '{legal_ready}', 'true'::jsonb, true) where key = 'panel_access';
  perform public.admin_log(owner, 'panel_access.legal_ready', 'config', 'panel_access', 'v7 metinleri yayında');
  -- Rutin adından konu (ebeveyn aydınlatma 7-b, gizlilik 4. tablo). Davranış yazısı çevrilmez: topics_behavior_legal yazılmaz (hukuk_notlari AD).
  insert into public.app_config(key, value) values ('analysis', '{"topics_routine_legal": true}'::jsonb)
  on conflict (key) do update set value = jsonb_set(public.app_config.value, '{topics_routine_legal}', 'true'::jsonb, true), updated_at = now();
  perform public.admin_log(owner, 'analysis.topics_routine_legal', 'config', 'analysis', 'v7: rutin adından konu metinde');

  -- Hata kaydının yasal önkoşulu (Moyo ve Moyo Mercek; 20261225160000_app_errors.sql). O dosyadan önce de çalışabilir:
  -- satır yoksa eklenir; o dosya kendi satırını "on conflict do nothing" ile yazdığı için bu değeri ezmez.
  insert into public.app_config (key, value) values ('app_errors', '{"legal_ready": true}'::jsonb)
  on conflict (key) do update set value = jsonb_set(public.app_config.value, '{legal_ready}', 'true'::jsonb, true), updated_at = now();
  perform public.admin_log(owner, 'app_errors.legal_ready', 'config', 'app_errors', 'v7 metinleri yayında (hata kaydı maddesi)');

  -- ---- Seçenek 1B: YALNIZ 1B seçildi ve acik-riza-metinleri 4. bölümü (cocuk-analiz-v1) yayına girdiyse açılır ----
  -- update public.app_config set value = jsonb_set(jsonb_set(value, '{children,legal}', 'true'::jsonb, true),
  --        '{children,version}', '"cocuk-analiz-v1"'::jsonb, true) where key = 'panel_options';
  -- ---- Seçenek 2B: YALNIZ 2B seçildi ve 2B metinleri (sözleşme 13.4-ç, ek 6.1-f) yayına girdiyse açılır ----
  -- update public.app_config set value = jsonb_set(value, '{clinician_direct,legal}', 'true'::jsonb, true) where key = 'panel_options';
end $$;

-- Sonuç: sekiz satır "published"; panel_access.legal_ready = true.
select d.key as metin, d.version as surum, d.status as durum,
       to_char(d.published_at at time zone 'Europe/Istanbul', 'DD.MM.YYYY') as yayin,
       case when d.requires_acceptance then 'evet' else 'hayır' end as yeniden_onay
  from public.legal_documents d
 where d.key in ('gizlilik','aydinlatma-ebeveyn','aydinlatma-cocuk','aydinlatma-uzman','kosullar-parentapp','sozlesme-uzman','veri-isleme-eki','cerez-clinicapp-web')
   and d.status = 'published'
 order by d.key;
select key as ayar, value -> 'legal_ready' as yasal_hazir from public.app_config where key in ('panel_access','app_errors') order by key;
select value -> 'topics_routine_legal' as rutin_konu_yasal, value -> 'topics_behavior_legal' as davranis_konu_yasal from public.app_config where key = 'analysis';
