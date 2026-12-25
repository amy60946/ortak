-- =====================================================================
-- Alt işleyenler listesi v6'yı yayımlar (tanıtım sitelerinde Google Analytics onayla; hukuk_notlari AE).
-- Yalnız Oguz çalıştırır, YALNIZ Google Analytics kimliğinin sitelere girildiği gün (çerez-tanıtım v2 ve bant metniyle aynı gün).
-- Önkoşul: bu daldaki yasal tohum çalışmış olmalı (alt-isleyenler v6 taslağı). v6 paketinden bağımsızdır.
-- Taslak yoksa durur; owner yoksa (test veritabanı) dokunmaz; ikinci kez çalışırsa "zaten yayında" der.
-- =====================================================================
do $$
declare
  owner uuid;
  today text := public.legal_date_tr((now() at time zone 'Europe/Istanbul')::date);
  cnt int;
begin
  select user_id into owner from public.admin_users where role = 'owner' limit 1;
  if owner is null then raise notice 'Panel sahibi (owner) bulunamadı; yayın yapılmadı'; return; end if;   -- test veritabanı
  perform 1 from public.legal_documents where key = 'alt-isleyenler' for update;
  if exists (select 1 from public.legal_documents where key = 'alt-isleyenler' and version = 'v6' and status = 'published') then
    raise notice 'alt-isleyenler v6 zaten yayında; değişiklik yapılmadı'; return;
  end if;
  if not exists (select 1 from public.legal_documents where key = 'alt-isleyenler' and version = 'v6' and status = 'draft') then
    raise exception 'alt-isleyenler v6 taslağı yok; önce yasal tohum çalıştırılmalı';
  end if;
  update public.legal_documents
     set body_md = regexp_replace(body_md, '(Yürürlük tarihi: `?)([0-9]{1,2} [^ \n·`.]+ [0-9]{4}|\[TARİH\]|\[YÜRÜRLÜK TARİHİ\])', '\1' || today, 'g')
   where key = 'alt-isleyenler' and version = 'v6' and status = 'draft' and body_md like '%Yürürlük tarihi:%';
  if exists (select 1 from public.legal_documents where key = 'alt-isleyenler' and version = 'v6'
              and body_md ~ '\[(AD SOYAD|ADRES|KEP ADRESİ|MERSİS/VKN|TARİH|YÜRÜRLÜK TARİHİ)\]|<!--|Google Analytics. \| Alt işleyen [^\n]*Şu an yüklenmez') then
    raise exception 'alt-isleyenler v6 metninde yer tutucu ya da eski cümle kaldı; yayın yapılmadı';
  end if;
  update public.legal_documents set status = 'retired' where key = 'alt-isleyenler' and status = 'published';
  update public.legal_documents set status = 'published', published_at = now()
   where key = 'alt-isleyenler' and version = 'v6' and status = 'draft';
  get diagnostics cnt = row_count;
  if cnt <> 1 then raise exception 'alt-isleyenler v6 yayımlanamadı'; end if;
  perform public.admin_log(owner, 'legal.publish', 'config', 'alt-isleyenler:v6',
    'Google Analytics tanıtım sitelerinde onayla (hukuk_notlari AE); SQL Editor');
end $$;

-- Sonuç: bir satır, "published".
select key as metin, version as surum, status as durum,
       to_char(published_at at time zone 'Europe/Istanbul', 'DD.MM.YYYY') as yayin
  from public.legal_documents where key = 'alt-isleyenler' and status = 'published';
