-- =====================================================================
-- Yasal metinlerde Apple incelemesi için geçici temiz görünüm (uygulandı; canlıda açık, doğrulama 14 Aralık 2026). Tekrar çalıştırılabilir.
--   Kullanıcı kararı 9 Aralık 2026: TestFlight dış test incelemesinden (Beta App Review) önce taslak içerik
--   kaldırılır, inceleme bitince geri getirilir; son hâli avukat onayından sonra yeni yasal tohumla gelir.
--   Açmak:   select public.legal_review_mode(true);
--   Kapatmak: select public.legal_review_mode(false);   (özgün metin body_tpl'den geri yazılır, kimlik yeniden doldurulur)
--   Temizlenenler: "Kısaca" bölümü; [SÜRE]'ler (metindeki öneri değeriyle; önerisi olmayan yerde "makul bir süre");
--   köşeli parantezli iç notlar (avukat, imzalanacak, eklenecek); [EKRAN YOLU: …] işareti (yol kalır); "Avukatın teyit
--   edeceği dayanak" dipnotu; Açık Rıza metnindeki "TASLAK — avukat onayı bekler" ve "Kayıt (ve sürüm)" alt bölümleri.
--   Yalnız taslak (draft) metinler değişir. Sayfadaki sarı taslak bandı ve alttaki sürüm satırı yönetim panelinin
--   Worker'ında gizlenir (admin-panel worker/render.ts REVIEW_CLEAN). Ön koşul: legal_identity (20261209100000).
-- =====================================================================

do $$ begin
  if to_regclass('public.legal_identity') is null then
    raise exception 'Önce 20261209100000_legal_identity.sql uygulanmalı';
  end if;
end $$;

create or replace function public.legal_review_clean(p text) returns text
language plpgsql immutable set search_path = '' as $$
declare t text := p;
begin
  if t is null then return null; end if;
  -- Kısaca bölümü: başlıktan sonraki "## " başlığına kadar
  t := regexp_replace(t, '\n## Kısaca\n.*?(?=\n## )', '');
  -- [SÜRE]: önce öneri değeri, sonra kalan kalıplar
  t := replace(t, '`[SÜRE]`', '[SÜRE]');
  t := regexp_replace(t, '\[SÜRE\] saat\*\* \(öneri: ([^)]+)\)', '\1**', 'g');
  t := regexp_replace(t, '\[SÜRE\] (önce|içinde) \(öneri: ([^)]+)\)', '\2 \1', 'g');
  t := regexp_replace(t, '\[SÜRE\] \(öneri: ([^)]+)\)', '\1', 'g');
  t := regexp_replace(t, '\[SÜRE\] \(okuma aralığı ([^)]+)\)', 'Okuma aralığı: \1', 'g');
  t := regexp_replace(t, ' ?\(derhal fesihte fesihten sonra \[SÜRE\] içinde\)', '', 'g');
  t := replace(t, 'en geç [SÜRE] saat', 'en geç 24 saat');
  t := replace(t, '([SÜRE] saat)', '(24 saat)');
  t := replace(t, 'en az [SÜRE] önce', 'makul bir süre önce');
  t := replace(t, '[SÜRE]', 'makul bir süre');
  -- ekran yolu işareti: yol kalır
  t := regexp_replace(t, '`?\[EKRAN YOLU: ([^]`]+)\]`?', '\1', 'g');
  -- iç notlar
  t := regexp_replace(t, '\n\\\* Avukatın teyit edeceği dayanak[^\n]*', '', 'g');
  t := regexp_replace(t, ' ?\[[^]\n]*avukat[^]\n]*\](?!\()', '', 'g');
  t := replace(t, '[standart sözleşme imzalanacak]', 'Standart sözleşme');
  t := regexp_replace(t, ' — \[[^]\n]*eklenecek\]', '', 'g');
  t := regexp_replace(t, '; ?\[[^]\n]*eklenecek\]', '', 'g');
  t := regexp_replace(t, ' ?\[[^]\n]*eklenecek\]', '', 'g');
  t := replace(t, 'Kodda var; canlıda kalıp kalmayacağı karar bekliyor', 'Yedek yol');
  -- Açık Rıza metni: taslak durumu ve teknik kayıt alt bölümleri (ilk nicelik tembel: PostgreSQL'de bütün
  -- ifadenin açgözlülüğünü ilk nicelik belirler)
  t := replace(t, 'TASLAK — avukat onayı bekler', '—');
  t := regexp_replace(t, '\n### [0-9]\.[0-9] Kayıt[^\n]*?\n.*?(?=\n---|\n## |$)', '', 'g');
  return t;
end $$;

create or replace function public.legal_review_mode(p_on boolean) returns json
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if p_on is null then raise exception 'Açık (true) ya da kapalı (false) seçilmeli'; end if;
  if p_on then
    -- özgün metin body_tpl'de kalır (yer tutucusu olmayan metinde de); temiz metinde yer tutucu yok, tetikleyici dokunmaz
    update public.legal_documents
       set body_tpl = coalesce(body_tpl, body_md), body_md = public.legal_review_clean(body_md)
     where status = 'draft' and body_md is distinct from public.legal_review_clean(body_md);
  else
    -- yer tutuculu özgün metin yazılınca legal_documents_fill yeniden doldurur
    update public.legal_documents set body_md = body_tpl
     where status = 'draft' and body_tpl is not null and body_md is distinct from public.legal_fill(body_tpl);
  end if;
  get diagnostics n = row_count;
  return json_build_object('changed_docs', n, 'review_mode', p_on);
end $$;

revoke execute on function public.legal_review_clean(text) from public, anon, authenticated;
revoke execute on function public.legal_review_mode(boolean) from public, anon, authenticated;
