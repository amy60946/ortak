-- =====================================================================
-- Yasal metinler v6 paketi (hukuk_notlari AB): yürürlük tarihini bugüne çeker ve yedi taslağı TEK ADIMDA yayımlar
-- (taslak 24 Aralık 2026). Önkoşul: 20261224121109_legal_seed.sql (taslaklar; yayın sayfasında aynı kopyada önce gelir).
-- Yalnız Oguz çalıştırır; çalıştırmak yayın kararıdır.
-- Yayımlananlar: gizlilik v6, acik-riza-metinleri v4, aydinlatma-ebeveyn v6, aydinlatma-cocuk v5, kosullar-parentapp v5,
-- sozlesme-uzman v5, veri-isleme-eki v4.
-- Değişen: (1) tamamlanmamış Google / Apple kaydının kendiliğinden silinmesi (gizlilik 3. ve 12. bölüm);
-- (2) uzmanın gördüğü liste koddaki erişimle bire bir: "Yapamam" ve nedeni, davranış kaydındaki ses kaydı, ebeveyn adları,
-- adım notu ve motivasyon, "Bugün olmadı", takip planı zorluk/engel/not, adım durum geçmişi, onaydaki Güneş Taşı sayısı;
-- (3) Moyo rıza ekranı `uzman-paylasim-v2` (açık rıza metinleri 1. bölüm); öteki metinlerde anahtar sürümsüz yazıldı.
-- Yeniden onay: Moyo'da aydinlatma-ebeveyn ve kosullar-parentapp (tek ekranda); Mercek'te sozlesme-uzman.
-- Öteki dört metin yalnız bilgi.
-- Taslaklardan biri yoksa hiçbir şey yapmadan durur; owner yoksa (test veritabanı) dokunmaz; ikinci kez çalışırsa
-- "zaten yayında" der, değişiklik yapmaz.
-- =====================================================================
do $$
declare
  docs text[][] := array[['gizlilik','v6'],['acik-riza-metinleri','v4'],['aydinlatma-ebeveyn','v6'],['aydinlatma-cocuk','v5'],
                         ['kosullar-parentapp','v5'],['sozlesme-uzman','v5'],['veri-isleme-eki','v4']];
  n int := array_length(docs, 1);
  i int;
  owner uuid;
  ready int := 0;
  live int := 0;
  cnt int;
  today text := public.legal_date_tr((now() at time zone 'Europe/Istanbul')::date);
begin
  -- Aynı anda başka bir yayın ya da düzenleme araya girmesin: yedi metnin bütün satırlarını kilitle
  perform 1 from public.legal_documents
   where key in ('gizlilik','acik-riza-metinleri','aydinlatma-ebeveyn','aydinlatma-cocuk','kosullar-parentapp','sozlesme-uzman','veri-isleme-eki')
   for update;
  for i in 1..n loop
    ready := ready + (select count(*) from public.legal_documents where key = docs[i][1] and version = docs[i][2] and status = 'draft');
    live  := live  + (select count(*) from public.legal_documents where key = docs[i][1] and version = docs[i][2] and status = 'published');
  end loop;
  if ready = 0 and live = n then raise notice 'v6 paketi zaten yayında; değişiklik yapılmadı'; return; end if;
  if ready <> n then
    raise exception 'Yedi taslaktan % tanesi hazır; yayın yapılmadı. Önce yasal tohum çalıştırılmalı.', ready;
  end if;
  select user_id into owner from public.admin_users where role = 'owner' limit 1;
  if owner is null then raise notice 'Panel sahibi (owner) bulunamadı; yayın yapılmadı'; return; end if;   -- test veritabanı

  update public.legal_identity set effective = (now() at time zone 'Europe/Istanbul')::date, updated_at = now() where id;
  for i in 1..n loop
    update public.legal_documents
       set body_md = regexp_replace(body_md, '(Yürürlük tarihi: `?)([0-9]{1,2} [^ \n·`.]+ [0-9]{4}|\[TARİH\]|\[YÜRÜRLÜK TARİHİ\])', '\1' || today, 'g')
     where key = docs[i][1] and version = docs[i][2] and status = 'draft' and body_md like '%Yürürlük tarihi:%';
  end loop;

  for i in 1..n loop
    if exists (select 1 from public.legal_documents where key = docs[i][1] and version = docs[i][2]
                and (body_md ~ '\[(AD SOYAD|ADRES|KEP ADRESİ|MERSİS/VKN|TARİH|YÜRÜRLÜK TARİHİ)\]'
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
      'v6 paketi: tamamlanmamış kaydın silinmesi; uzmanın gördüğü liste ve uzman-paylasim-v2 (hukuk_notlari AB); SQL Editor');
  end loop;
end $$;

-- Sonuç: yedi satır, her biri "published"; yeniden_onay üç metinde "evet" (aydinlatma-ebeveyn, kosullar-parentapp, sozlesme-uzman).
select d.key as metin, d.version as surum, d.status as durum,
       to_char(d.published_at at time zone 'Europe/Istanbul', 'DD.MM.YYYY') as yayin,
       case when d.requires_acceptance then 'evet' else 'hayır' end as yeniden_onay
  from public.legal_documents d
 where d.key in ('gizlilik','acik-riza-metinleri','aydinlatma-ebeveyn','aydinlatma-cocuk','kosullar-parentapp','sozlesme-uzman','veri-isleme-eki')
   and d.status = 'published'
 order by d.key;
