-- =====================================================================
-- Aileye seans hatırlatması varsayılanı tek: 2 saat önce (ÖNERİ, 1 Aralık 2026; Moyo Ebeveyn 2, Moyo Mercek penceresinin isteği).
--   Sorun: Mercek'te "Aileye hatırlatma" çoklu seçimdi ve varsayılanı {1440,120} (1 gün + 2 saat) idi. Mercek tek seçime geçti
--   (varsayılan 2 saat), ama takvim ayarını hiç kaydetmemiş klinikte sunucu yine {1440,120} döndürüyordu; aileye iki hatırlatma
--   gidiyordu. Değişiklik:
--     1. clinic_session_settings.reminders tablo varsayılanı {120}.
--     2. clinic_session_settings_row (satır yoksa kullanılan değerler) {120} döndürür (önceki tanım:
--        migrations/20261105100000_sessions.sql; yalnız bu değer değişti).
--     3. Var olan {1440,120} satırları {120} olur: bu değer çoklu seçimin hazır gelen varsayılanıydı, bilinçli seçim sayılmaz
--        (Moyo Mercek penceresinin önerisi). Başka değerlere dokunulmaz.
--   clinic_session_settings_save herhangi bir diziyi kabul etmeye devam eder (eski uygulama sürümü için).
-- Önkoşul: migrations/20261105100000_sessions.sql (canlıda). Tekrar çalıştırılabilir.
-- Sözleşme: sozlesme/veritabani.md 29, akislar.md 20. Test: supabase/test/test_session_reminder_default.sql.
-- =====================================================================
alter table public.clinic_session_settings alter column reminders set default '{120}';

update public.clinic_session_settings set reminders = '{120}', updated_at = now() where reminders = '{1440,120}'::int[];

create or replace function public.clinic_session_settings_row(p_clinic uuid)
returns public.clinic_session_settings language sql stable security definer set search_path = '' as $$
  select coalesce((select s from public.clinic_session_settings s where s.clinic_id = p_clinic),
                  row(p_clinic, 24, true, true, '{120}'::int[], false, 24, 21, 45, now())::public.clinic_session_settings)
$$;
revoke execute on function public.clinic_session_settings_row(uuid) from public, anon, authenticated;
