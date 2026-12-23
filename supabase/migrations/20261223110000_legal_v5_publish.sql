-- =====================================================================
-- Yasal metinler v5 paketi (Google ve Apple ile giriş; hukuk_notlari Y): yürürlük tarihini bugüne çeker ve altı taslağı
-- TEK ADIMDA yayımlar (23 Aralık 2026). Önkoşul: migrations/'a alınmış 20261223100049_legal_seed.sql (taslaklar).
-- Yalnız Oguz çalıştırır; çalıştırmak yayın kararıdır.
-- Yayımlananlar: gizlilik v5, aydinlatma-ebeveyn v5, alt-isleyenler v5, kosullar-parentapp v4, aydinlatma-uzman v4,
-- sozlesme-uzman v4. Yeniden onay: Moyo'da kosullar-parentapp ve aydinlatma-ebeveyn; Mercek'te sozlesme-uzman ve
-- aydinlatma-uzman (her uygulamada tek ekranda). Gizlilik ve alt işleyenler yalnız bilgi.
-- Ne yapar: (1) altı taslak yoksa hiçbir şey yapmadan durur; (2) legal_identity.effective = bugün (İstanbul);
-- (3) metinde "Yürürlük tarihi:" satırı varsa günü bugüne çevirir (şablon kullanılmaz) ve doğrular; (4) admin_legal_publish
-- ile aynı işlemi yapar (eski sürüm 'retired', yeni 'published', ekip işlemleri kaydı); (5) sonucu gösterir.
-- Owner yoksa (test veritabanı) dokunmaz. İkinci kez çalışırsa "zaten yayında" der, değişiklik yapmaz.
-- =====================================================================
do $$
declare
  docs text[][] := array[['gizlilik','v5'],['aydinlatma-ebeveyn','v5'],['alt-isleyenler','v5'],
                         ['kosullar-parentapp','v4'],['aydinlatma-uzman','v4'],['sozlesme-uzman','v4']];
  n int := array_length(docs, 1);
  i int;
  owner uuid;
  ready int := 0;
  live int := 0;
  cnt int;
  today text := public.legal_date_tr((now() at time zone 'Europe/Istanbul')::date);
begin
  -- Aynı anda başka bir yayın ya da düzenleme araya girmesin: altı metnin bütün satırlarını kilitle
  perform 1 from public.legal_documents
   where key in ('gizlilik','aydinlatma-ebeveyn','alt-isleyenler','kosullar-parentapp','aydinlatma-uzman','sozlesme-uzman')
   for update;
  for i in 1..n loop
    ready := ready + (select count(*) from public.legal_documents where key = docs[i][1] and version = docs[i][2] and status = 'draft');
    live  := live  + (select count(*) from public.legal_documents where key = docs[i][1] and version = docs[i][2] and status = 'published');
  end loop;
  if ready = 0 and live = n then raise notice 'v5 paketi zaten yayında; değişiklik yapılmadı'; return; end if;
  if ready <> n then
    raise exception 'Altı taslaktan % tanesi hazır; yayın yapılmadı. Önce yasal tohum çalıştırılmalı.', ready;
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
      'v5 paketi: Google ve Apple ile kayıt ve giriş (hukuk_notlari Y); SQL Editor');
  end loop;
end $$;

-- Sonuç: altı satır, her biri "published"; yeniden_onay dört metinde "evet" (iki koşul, iki aydınlatma).
select d.key as metin, d.version as surum, d.status as durum,
       to_char(d.published_at at time zone 'Europe/Istanbul', 'DD.MM.YYYY') as yayin,
       case when d.requires_acceptance then 'evet' else 'hayır' end as yeniden_onay
  from public.legal_documents d
 where d.key in ('gizlilik','aydinlatma-ebeveyn','alt-isleyenler','kosullar-parentapp','aydinlatma-uzman','sozlesme-uzman')
   and d.status = 'published'
 order by d.key;
