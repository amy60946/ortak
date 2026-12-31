-- =====================================================================
-- ÇALIŞTIRILMAZ. Oguz kararı, 25 Aralık 2026: eski yanıtlar deneme kaydıdır, silinmez (akislar.md 36, madde 7).
-- Dosya kilitlidir: yapıştırılıp çalıştırılırsa hata verir, hiçbir şey silmez. Kilidi yalnız test açar (test_intake_consent.sql).
-- =====================================================================
-- İZİNSİZ TANIŞMA YANITLARI: SİLME (geri alınamaz). Karar değişirse diye durur; göç değildir, yayın adımı değildir.
--   * Silinen: tanışmadaki dokuz sorunun (intake_sensitive) izin kaydı olmayan yanıtları.
--   * Kalan: izinli yanıtlar, öteki tanışma yanıtları (child_routine, hedefler, ilgi alanları, aile soruları), çocuk, aile ve izin defteri.
--   * Kilit açık olsa bile bayrak intake_sensitive_consent herkese açık değilse durur: kapalıyken sorular izinsiz sorulmaya
--     devam eder, silinenlerin yerine yenileri gelir.
-- =====================================================================
do $$
declare n bigint;
begin
  perform set_config('moyo.silinen', 'durdu', false);
  if coalesce(current_setting('moyo.silme_kilidi', true), '') <> 'acik' then
    raise exception 'Durdu: bu dosya çalıştırılmaz (Oguz kararı, 25 Aralık 2026); hiçbir şey silinmedi';
  end if;
  if not exists (select 1 from public.feature_flags where key = 'intake_sensitive_consent' and enabled and rollout_pct = 100) then
    raise exception 'Durdu: intake_sensitive_consent bayrağı herkese açık değil; hiçbir şey silinmedi';
  end if;
  delete from public.intake_answers a
   where public.intake_sensitive(a.question_key)
     and a.consent_version is null
     and public.intake_consent_version(a.user_id, a.child_id) is null;
  get diagnostics n = row_count;
  perform set_config('moyo.silinen', n::text, false);
end $$;
select current_setting('moyo.silinen', true) as silinen,
       (select count(*) from public.intake_answers a
         where public.intake_sensitive(a.question_key) and a.consent_version is null
           and public.intake_consent_version(a.user_id, a.child_id) is null) as kalan_izinsiz;
