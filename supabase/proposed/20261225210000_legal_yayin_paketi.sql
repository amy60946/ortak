-- =====================================================================
-- Yasal metinler BİRLEŞİK yayın paketi (taslak 25 Aralık 2026; hukuk_notlari AB ve AD).
-- v6 paketini (20261224230000), alt işleyenler v6'yı (20261225130000) ve eski v7 dosyasını TEK ADIMDA karşılar.
-- Yalnız Oguz çalıştırır; çalıştırmak yayın kararıdır.
-- Önkoşul: aynı sayfada önce yasal tohum (20261224220000_legal_seed.sql, bu daldan üretilmiş; bütün taslaklar).
-- Analiz paketi (supabase/paket/analiz.sql) önce ya da sonra çalışabilir: aşağıdaki ayarlar iki sırada da korunur.
-- Yayımlananlar (en son taslak sürümler): gizlilik v7, acik-riza-metinleri v5, aydinlatma-ebeveyn v7, aydinlatma-cocuk v6,
--   aydinlatma-uzman v6, kosullar-parentapp v6, kosullar-gameapp v4, sozlesme-uzman v6, veri-isleme-eki v5,
--   cerez-clinicapp-web v5, alt-isleyenler v6.
-- Değişen: v6 paketindekiler (Google/Apple yarım kaydın silinmesi, uzmanın gördüğü liste, uzman-paylasim-v2, olgu
--   düzeltmeleri) + aile grupları (md. 5/2-f), kimliksiz toplamlar, rutin adından konu, destek için bakma ve yazılı istekle
--   düzeltme, uzman kaydına uzmanın 72 saatlik izniyle ya da sözleşmedeki talimatıyla 30 dakikalık erişim (2A + 2B),
--   destek önerileri için çocuğun rutin gidişine adı görülmeden bakma (1B, md. 5/2-f, kapatılabilir), davranış yazısından konu için ayrı açık rıza
--   (`davranis-konu-v1`), hata kaydı, Google Analytics yalnız çerez onayıyla (alt işleyenler 9. satır), Mercek yıllık
--   yenileme hatırlatması, adreslerin tek yerde toplanması.
-- Ayarlar (sonunda): panel_access.legal_ready, analysis.topics_routine_legal, app_errors.legal_ready,
--   panel_options.clinician_direct.legal. Bunlar yalnız "yasal olarak açılabilir" demektir; bölümleri owner panelden ayrıca
--   açar. 2B yalnız yeni sözleşmeyi onaylamış uzmanda çalışır (o SQL denetler). Burada AÇILMAYANLAR:
--   1B (panel_options.children): metin artık meşru menfaate dayanıyor; analiz paketinin izin modeli kapatma (itiraz)
--   modeline, çocuk adı yaş grubuna, davranış sayısı çıkarılmaya çevrilince kendi SQL'i açar.
--   Davranış yazısından konu (analysis.topics_behavior_legal): 1B'den ayrı davranis-konu-v1 izin defteri ve Moyo ekranı
--   hazır olunca kendi SQL'i "consent" ile açar; "all" yazılmaz.
-- Tek işlem: bir taslak eksikse, yer tutucu kaldıysa ya da tarih çevrilemezse hiçbir metin yayımlanmaz, hiçbir ayar değişmez.
-- owner yoksa (test veritabanı) dokunmaz. İkinci kez çalışırsa "zaten yayında" der. Bir metnin daha yeni sürümü yayındaysa
-- durur. Yayımlanan metnin eski taslakları 'retired' olur; bu yüzden eski v6 / v7 dosyaları bundan sonra hiçbir şey değiştirmez.
-- =====================================================================
do $$
declare
  docs text[][] := array[['gizlilik','v7'],['acik-riza-metinleri','v5'],['aydinlatma-ebeveyn','v7'],['aydinlatma-cocuk','v6'],
                         ['aydinlatma-uzman','v6'],['kosullar-parentapp','v6'],['kosullar-gameapp','v4'],['sozlesme-uzman','v6'],
                         ['veri-isleme-eki','v5'],['cerez-clinicapp-web','v5'],['alt-isleyenler','v6']];
  n int := array_length(docs, 1);
  keys text[] := array(select docs[g][1] from generate_series(1, array_length(docs, 1)) g);
  i int;
  owner uuid;
  todo int[] := '{}';
  missing text := '';
  newer text := '';
  cnt int;
  vnum int;
  today text := public.legal_date_tr((now() at time zone 'Europe/Istanbul')::date);
begin
  select user_id into owner from public.admin_users where role = 'owner' limit 1;
  if owner is null then raise notice 'Panel sahibi (owner) bulunamadı; yayın yapılmadı'; return; end if;   -- test veritabanı

  perform 1 from public.legal_documents where key = any(keys) for update;

  for i in 1..n loop
    vnum := substring(docs[i][2] from 2)::int;
    if exists (select 1 from public.legal_documents where key = docs[i][1] and status = 'published'
                and substring(version from 2)::int > vnum) then
      newer := newer || ' ' || docs[i][1];
    elsif exists (select 1 from public.legal_documents where key = docs[i][1] and version = docs[i][2] and status = 'published') then
      null;                                                     -- bu metin zaten yayında
    elsif exists (select 1 from public.legal_documents where key = docs[i][1] and version = docs[i][2] and status = 'draft') then
      todo := todo || i;
    else
      missing := missing || ' ' || docs[i][1] || ' ' || docs[i][2];
    end if;
  end loop;
  if newer <> '' then raise exception 'Şu metinlerin daha yeni sürümü yayında, bu paket eskidi:%; yayın yapılmadı', newer; end if;
  if missing <> '' then
    raise exception 'Şu taslaklar yok:%. Önce aynı sayfadaki yasal tohum çalıştırılmalı; yayın yapılmadı', missing;
  end if;
  if cardinality(todo) = 0 then raise notice 'Bu paketin % metni zaten yayında; değişiklik yapılmadı', n; return; end if;

  update public.legal_identity set effective = (now() at time zone 'Europe/Istanbul')::date, updated_at = now() where id;
  foreach i in array todo loop
    update public.legal_documents
       set body_md = regexp_replace(body_md, '(Yürürlük tarihi: `?)([0-9]{1,2} [^ \n·`.]+ [0-9]{4}|\[TARİH\]|\[YÜRÜRLÜK TARİHİ\])', '\1' || today, 'g')
     where key = docs[i][1] and version = docs[i][2] and status = 'draft' and body_md like '%Yürürlük tarihi:%';
    if exists (select 1 from public.legal_documents where key = docs[i][1] and version = docs[i][2]
                and (body_md ~ '\[(AD SOYAD|ADRES|KEP ADRESİ|MERSİS/VKN|TARİH|YÜRÜRLÜK TARİHİ)\]'
                     or body_md ~ 'SEÇENEK [12]B' or body_md like '%<!--%'
                     or body_md ~ 'Google Analytics. \| Alt işleyen [^\n]*Şu an yüklenmez'
                     or (body_md like '%Yürürlük tarihi:%'
                         and body_md not like '%Yürürlük tarihi: ' || today || '%'
                         and body_md not like '%Yürürlük tarihi: `' || today || '%'))) then
      raise exception '% metninde tarih bugüne çevrilemedi ya da yer tutucu kaldı; hiçbir metin yayımlanmadı', docs[i][1];
    end if;
  end loop;

  foreach i in array todo loop
    vnum := substring(docs[i][2] from 2)::int;
    update public.legal_documents set status = 'retired' where key = docs[i][1] and status = 'published';
    update public.legal_documents set status = 'published', published_at = now()
     where key = docs[i][1] and version = docs[i][2] and status = 'draft';
    get diagnostics cnt = row_count;
    if cnt <> 1 then raise exception '% % yayımlanamadı; hiçbir metin yayımlanmadı', docs[i][1], docs[i][2]; end if;
    perform public.admin_log(owner, 'legal.publish', 'config', docs[i][1] || ':' || docs[i][2],
      'Birleşik yasal paket (v6 + alt işleyenler v6 + v7; hukuk_notlari AB, AD); SQL Editor');
  end loop;
  -- hiç yayımlanmamış eski taslaklar (ör. v6) kapanır: eski yayın dosyaları sonradan çalışsa bile geri dönülmez
  for i in 1..n loop
    update public.legal_documents set status = 'retired'
     where key = docs[i][1] and status = 'draft' and substring(version from 2)::int < substring(docs[i][2] from 2)::int;
  end loop;

  -- Panel bölümlerinin yasal önkoşulu. Analiz paketi sonra çalışırsa bu satırı ezmez ("on conflict do nothing").
  insert into public.app_config (key, value) values ('panel_access', '{"legal_ready": true}'::jsonb)
  on conflict (key) do update set value = jsonb_set(public.app_config.value, '{legal_ready}', 'true'::jsonb, true), updated_at = now();
  perform public.admin_log(owner, 'panel_access.legal_ready', 'config', 'panel_access', 'Birleşik yasal paket yayında');

  -- Rutin adından konu (ebeveyn aydınlatma 7-b, gizlilik 4. tablo). Analiz paketi sonra çalışırsa var olan değeri korur.
  insert into public.app_config (key, value) values ('analysis', '{"topics_routine_legal": true}'::jsonb)
  on conflict (key) do update set value = jsonb_set(public.app_config.value, '{topics_routine_legal}', 'true'::jsonb, true), updated_at = now();
  perform public.admin_log(owner, 'analysis.topics_routine_legal', 'config', 'analysis', 'Rutin adından konu metinde');

  -- Hata kaydı (Moyo ve Moyo Mercek; 20261225160000_app_errors.sql önce ya da sonra çalışabilir).
  insert into public.app_config (key, value) values ('app_errors', '{"legal_ready": true}'::jsonb)
  on conflict (key) do update set value = jsonb_set(public.app_config.value, '{legal_ready}', 'true'::jsonb, true), updated_at = now();
  perform public.admin_log(owner, 'app_errors.legal_ready', 'config', 'app_errors', 'Hata kaydı maddesi yayında');

  -- 2B: metni bu pakette. Seçenek SQL'i sonra çalışırsa "varsayılan || value" ile bu değeri korur. 1B burada açılmaz.
  insert into public.app_config (key, value)
  values ('panel_options', '{"clinician_direct": {"legal": true}}'::jsonb)
  on conflict (key) do update set value = public.app_config.value
      || jsonb_build_object('clinician_direct', coalesce(public.app_config.value -> 'clinician_direct', '{}'::jsonb)
                                         || '{"legal": true}'::jsonb),
      updated_at = now();
  perform public.admin_log(owner, 'panel_options.legal', 'config', 'panel_options',
    '2B metni yayında; açma owner kararı (1B ayrı SQL ile)');
end $$;

-- Sonuç: on bir satır "published"; ardından ayarlar.
select d.key as metin, d.version as surum, d.status as durum,
       to_char(d.published_at at time zone 'Europe/Istanbul', 'DD.MM.YYYY') as yayin,
       case when d.requires_acceptance then 'evet' else 'hayır' end as yeniden_onay
  from public.legal_documents d
 where d.key in ('gizlilik','acik-riza-metinleri','aydinlatma-ebeveyn','aydinlatma-cocuk','aydinlatma-uzman','kosullar-parentapp',
                 'kosullar-gameapp','sozlesme-uzman','veri-isleme-eki','cerez-clinicapp-web','alt-isleyenler')
   and d.status = 'published'
 order by d.key;
select key as ayar, value as deger from public.app_config where key in ('panel_access','analysis','app_errors','panel_options') order by key;
