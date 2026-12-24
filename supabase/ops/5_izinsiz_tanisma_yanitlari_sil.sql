-- =====================================================================
-- İZİNSİZ TANIŞMA YANITLARI — 2) SİL (GERİ ALINAMAZ)
-- ÇALIŞTIRILMAYACAK (Oguz kararı, 25 Aralık 2026: eski yanıtlar deneme kaydıdır, kalır; akislar.md 36, madde 7). Karar değişmedikçe yayın adımı değildir.
-- Kullanıcının açık onayı olmadan ÇALIŞTIRILMAZ. Göç değildir: proposed/ ya da migrations/ klasörüne taşınmaz, kendiliğinden çalışmaz.
--   * Silinen: tanışmadaki dokuz sorunun (intake_sensitive) izin kaydı olmayan yanıtları.
--   * Kalan: izinli yanıtlar, öteki tanışma yanıtları (child_routine, hedefler, ilgi alanları, aile soruları), çocuk, aile ve izin defteri.
--   * Bayrak intake_sensitive_consent herkese açık değilse durur ve hiçbir şey silmez: kapalıyken sorular izinsiz sorulmaya
--     devam eder, silinenlerin yerine yenileri gelir. Sıra: akislar.md 36.
-- Önce 4_izinsiz_tanisma_yanitlari_onizleme.sql. Tekrar çalıştırmak zarar vermez. Tek işlem: hata olursa hiçbir şey silinmez.
-- Kullanım: Supabase → SQL Editor → New query → tümünü yapıştır → Run. Sonuç: silinen ve kalan izinsiz yanıt sayısı (kalan 0 olmalı).
-- =====================================================================
do $$
declare n bigint;
begin
  perform set_config('moyo.silinen', 'durdu', false);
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
