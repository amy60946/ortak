-- Android bildirimi: tetikleyici push-apns'i yalnız iPhone anahtarı olan kullanıcı için çağırıyordu; yalnız Android'de
-- oturum açmış kullanıcıya hiç gitmiyordu (12–14 Aralık 2026 emülatör denemesi: Android → iPhone geldi, iPhone → Android
-- gelmedi). push-apns 12 Aralık 2026'dan beri android anahtarlarına FCM ile gönderiyor (functions/push-apns, Android bölümü).
-- Tek değişiklik: koşul platform in ('ios', 'android'). Öteki her şey migrations/20261120210000_parent_notification_prefs.sql'deki
-- son tanımla aynı (yalnız uygulama içi satır, Vault push_secret, Expo anahtarları). Tekrar çalıştırılabilir.
-- Sözleşme: sozlesme/akislar.md 29 "Bildirim"; günlük: android/DURUM.md.

create or replace function public.notifications_push() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  msgs jsonb;
  unread integer;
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
  select count(*) into unread from public.notifications where user_id = new.user_id and read_at is null;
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
  select jsonb_agg(jsonb_build_object('to', token, 'title', new.title, 'body', new.body, 'sound', 'default', 'badge', unread,
                                      'data', new.data || jsonb_build_object('kind', new.kind, 'notification_id', new.id)))
    into msgs
    from public.push_tokens where user_id = new.user_id and token like 'ExponentPushToken[%';
  if msgs is null then return null; end if;
  begin
    execute 'select net.http_post(url := $1, body := $2, headers := $3)'
      using 'https://exp.host/--/api/v2/push/send', msgs, '{"Content-Type": "application/json", "Accept": "application/json"}'::jsonb;
  exception when others then
    raise warning 'push gönderilemedi: %', sqlerrm;
  end;
  return null;
end $$;
revoke execute on function public.notifications_push() from public, anon, authenticated;
