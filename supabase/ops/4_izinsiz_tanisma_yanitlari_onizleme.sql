-- =====================================================================
-- İZİNSİZ TANIŞMA YANITLARI — 1) ÖNİZLEME (hiçbir şeyi değiştirmez)
-- Tanışmadaki dokuz sorunun izin ekranı gelmeden önce verilmiş yanıtları sayar (akislar.md 36; hukuk/30 bölüm 3).
-- Yanıtların kendisi ve kime ait olduğu gösterilmez, yalnız sayılar. Önkoşul: 20261224200000_intake_consent.sql uygulanmış.
-- Kullanım: Supabase → SQL Editor → New query → tümünü yapıştır → Run. Yalnız sayar; 5_izinsiz_tanisma_yanitlari_sil.sql çalıştırılmayacak (Oguz kararı, 25 Aralık 2026).
-- =====================================================================
with y as (
  select a.user_id, a.child_id, a.updated_at, public.intake_sensitive(a.question_key) as dokuz_soru,
         public.intake_consent_version(a.user_id, a.child_id) is not null as izinli, a.consent_version
    from public.intake_answers a
)
select '1 SİLİNİR: dokuz sorunun izinsiz yanıtı' as sonuc, count(*) as yanit, count(distinct user_id) as ebeveyn,
       count(distinct child_id) as cocuk, max(updated_at) as en_son
  from y where dokuz_soru and not izinli and consent_version is null
union all
select '2 KALIR: dokuz sorunun izinli yanıtı', count(*), count(distinct user_id), count(distinct child_id), max(updated_at)
  from y where dokuz_soru and (izinli or consent_version is not null)
union all
select '3 KALIR: öteki tanışma yanıtları', count(*), count(distinct user_id), count(distinct child_id), max(updated_at)
  from y where not dokuz_soru
union all
select '4 BAYRAK intake_sensitive_consent: ' || coalesce((select case when f.enabled and f.rollout_pct = 100 then 'AÇIK (silme çalışır)' else 'KAPALI (silme durur)' end
         from public.feature_flags f where f.key = 'intake_sensitive_consent'), 'YOK (silme durur)'), null, null, null, null
order by 1;
