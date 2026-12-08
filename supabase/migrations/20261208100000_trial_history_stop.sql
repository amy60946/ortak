-- =====================================================================
-- Deneme geçmişi (e-posta özeti) kaydı durur ve silinir (uygulandı 8 Aralık 2026). Tekrar çalıştırılabilir.
-- Kullanıcı kararı 8 Aralık 2026 (Koordinatör 3: "Durdur ve sil").
-- Neden: deneme düzeni 7 Aralık 2026'da iki üründe de kalktı (migrations/20261201120000_free_plans.sql). trial_history yalnız
--   "aynı e-posta ikinci kez deneme almasın" diye vardı; amacı kalmadığı için kayıt tutulmaz (KVKK md. 4, md. 7).
--   1. start_family_trial (önceki tanım: migrations/20261121100000_security_audit_fixes.sql) artık e-posta özetini yazmaz ve
--      okumaz. Yalnız ailenin trial_started_at alanını e-posta doğrulama tarihiyle doldurur: family_access_of 'pending' durumu ve
--      yönetim panelindeki "e-posta doğrulandı" adımı bu alanı okur. İmza aynı kalır (tetikleyiciler değişmez).
--   2. Var olan bütün trial_history satırları silinir (geri alınamaz; satırlarda yalnız e-posta özeti ve tarih vardı).
--   Tablo, imha işinin 16. adımı (retention_run, boş tabloda iş yapmaz) ve email_hash / email_hash_legacy işlevleri durur;
--   deneme ileride geri gelirse yeniden kullanılabilir. Uygulamalarda değişiklik gerekmez.
-- Önkoşul (canlıda): migrations/20261022110000_subscriptions.sql, 20261121100000_security_audit_fixes.sql.
-- Sözleşme: sozlesme/veritabani.md 6.3, hukuk/42 satır 16, hukuk/46 K11, hukuk_notlari.md U. Test: test_subscriptions.sql,
--   test_security_audit_fixes.sql (7. bölüm).
-- =====================================================================

do $$ begin
  if to_regclass('public.trial_history') is null then
    raise exception 'Önce migrations/20261022110000_subscriptions.sql çalıştırılmalı';
  end if;
end $$;

create or replace function public.start_family_trial(p_user uuid, p_email text, p_confirmed timestamptz)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_confirmed is null then return; end if;
  update public.families set trial_started_at = p_confirmed
   where created_by = p_user and trial_started_at is null;
end $$;
revoke execute on function public.start_family_trial(uuid, text, timestamptz) from public, anon, authenticated;

delete from public.trial_history;

comment on table public.trial_history is
  'Kullanılmıyor (8 Aralık 2026): deneme düzeni kalktı, e-posta özeti yazılmaz; var olan satırlar silindi.';
