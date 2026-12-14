-- =====================================================================
-- Anlık bildirimde Expo yedek yolu kalkar (ÖNERİ, 14 Aralık 2026; hukuk incelemesi, yurt dışı aktarım).
--   Gerekçe: Expo Kurul'un standart sözleşmesini sunmuyor (hukuk/surumler/saglayici-sozlesme-2026-12-14.md);
--   uygulamaların ana dalı Expo anahtarı üretmiyor (bildirim doğrudan Apple APNs ve Android'de FCM ile, push-apns işlevi).
--   1) notifications_push yalnız push-apns işlevini çağırır; iOS ve Android anahtarları için (akislar.md 29).
--   2) Kayıtlı Expo anahtarları silinir; eski bir sürüm yeniden kaydederse kullanılmaz.
--   Tekrar çalıştırılabilir.
-- =====================================================================

create or replace function public.notifications_push() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  secret text;
  hdrs jsonb := '{"Content-Type": "application/json"}'::jsonb;
begin
  if not new.push then
    return null;   -- yalnız uygulama içi (ebeveynin bildirim tercihi)
  end if;
  if not exists (select 1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace
                  where s.nspname = 'net' and p.proname = 'http_post') then
    return null;
  end if;
  if exists (select 1 from public.push_tokens where user_id = new.user_id and platform in ('ios', 'android') and token not like 'ExponentPushToken[%') then
    begin
      if exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
                  where n.nspname = 'vault' and c.relname = 'decrypted_secrets') then
        execute 'select decrypted_secret from vault.decrypted_secrets where name = ''push_secret'' limit 1' into secret;
      end if;
      if secret is not null then hdrs := hdrs || jsonb_build_object('x-push-secret', secret); end if;
      execute 'select net.http_post(url := $1, body := $2, headers := $3)'
        using 'https://uhelhxqgpcjemadhsifx.supabase.co/functions/v1/push-apns',
              jsonb_build_object('notification_id', new.id), hdrs;
    exception when others then
      raise warning 'push-apns çağrılamadı: %', sqlerrm;
    end;
  end if;
  return null;
end $$;
revoke execute on function public.notifications_push() from public, anon, authenticated;

delete from public.push_tokens where token like 'ExponentPushToken[%';

