-- Bildirim denetimi düzeltmeleri (26 Aralık 2026; Oguz: "doğru mekanizmalarda zamanında trigger edildiklerinden ve doğru
-- destinasyona ulaştığından emin ol"). Tekrar çalıştırılabilir. Test: supabase/test/test_notification_recipients.sql.
-- Sözleşme: sozlesme/akislar.md 7 "Çocuğa push" (tür süzgeci) ve "Çıkış yapılmış cihaz"; veritabani.md push_tokens.
--
-- 1. Çocuğun telefonuna yalnız olumlu haber gider: yeni macera, onay, ödül, hatırlatma (kullanıcı kararı 30 Kasım 2026).
--    Karar yazılmış, sunucuya eklenmemişti: "tekrar dene", ret, taş düşme ve mesaj da "Adada yeni bir haber var!" diye gidiyor,
--    günün tek haber hakkını harcıyordu. Bu türler oyunda görünmeye devam eder.
-- 2. Hesabı kapatılmış cihaza bildirim gitmez. "Çıkış yap" ve şifre değişikliği öteki cihazların oturumunu kapatıyor ama bildirim
--    kaydını silmiyordu: çıkış yapılmış telefon çocuğun haberlerini almayı sürdürüyordu. Anahtar artık oturumuyla kaydedilir;
--    oturumu kapanan anahtar gönderimden hemen önce silinir.

-- ---- 1. Çocuk: tür süzgeci ----
create or replace function public.notifications_child_kind() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.push and new.app = 'child' and not (
    new.kind in ('task_assigned', 'task_approved', 'reward_given', 'task_reminder')
    or (new.kind = 'reward_decided' and coalesce(new.data ->> 'approved', '') = 'true')   -- istediği ödül onaylandı
  ) then
    new.push := false;
  end if;
  return new;
end $$;
revoke execute on function public.notifications_child_kind() from public, anon, authenticated;
-- Adı notifications_push_*'tan önce gelir (tetikleyiciler ada göre sırayla çalışır): süzülen tür gönderim sınırını da harcamaz.
drop trigger if exists notifications_child_kind on public.notifications;
create trigger notifications_child_kind before insert on public.notifications
  for each row execute function public.notifications_child_kind();

-- ---- 2. Cihaz anahtarı oturumuyla kaydedilir ----
alter table public.push_tokens add column if not exists session_id uuid;   -- auth.sessions.id; null: oturumu bilinmiyor, silinmez

-- Oturum yalnız sunucuda görülebiliyorsa yazılır (görülemeyen oturum sonradan "kapanmış" sanılmasın).
create or replace function public.push_session_id() returns uuid
language plpgsql stable security definer set search_path = '' as $$
declare
  claim text := auth.jwt() ->> 'session_id';
  sid uuid;
begin
  if claim is null or claim !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' or to_regclass('auth.sessions') is null then return null; end if;
  execute 'select s.id from auth.sessions s where s.id = $1 and s.user_id = $2' into sid using claim::uuid, auth.uid();
  return sid;
exception when insufficient_privilege or undefined_column then
  return null;
end $$;
revoke execute on function public.push_session_id() from public, anon, authenticated;

create or replace function public.register_push_token(p_token text, p_app text, p_platform text default 'ios')
returns void language plpgsql security definer set search_path = '' as $$
declare sid uuid := public.push_session_id();
begin
  if auth.uid() is null then raise exception 'Giriş gerekli' using errcode = '42501'; end if;
  if p_app not in ('parent', 'child', 'clinic') then raise exception 'Geçersiz uygulama'; end if;
  insert into public.push_tokens (token, user_id, app, platform, updated_at, session_id)
  values (p_token, auth.uid(), p_app, coalesce(p_platform, 'ios'), now(), sid)
  on conflict (token) do update set user_id = excluded.user_id, app = excluded.app, platform = excluded.platform,
                                    updated_at = now(), session_id = excluded.session_id;
  -- Kişi başına en çok 5 cihaz (eskiler düşer)
  delete from public.push_tokens where user_id = auth.uid() and token in (
    select token from public.push_tokens where user_id = auth.uid() order by updated_at desc offset 5);
end $$;
revoke execute on function public.register_push_token(text, text, text) from public, anon;
grant execute on function public.register_push_token(text, text, text) to authenticated;

-- Oturumu kapanmış cihazların anahtarını siler. Hata olursa bildirim yine gider (gönderimi durdurmaz).
create or replace function public.push_tokens_prune(p_user uuid) returns integer
language plpgsql security definer set search_path = '' as $$
declare n integer := 0;
begin
  if to_regclass('auth.sessions') is null then return 0; end if;
  execute 'delete from public.push_tokens t where t.user_id = $1 and t.session_id is not null
             and exists (select 1 from auth.sessions)
             and not exists (select 1 from auth.sessions s where s.id = t.session_id)' using p_user;
  get diagnostics n = row_count;
  return n;
exception when others then
  raise warning 'push_tokens_prune: %', sqlerrm;
  return 0;
end $$;
revoke execute on function public.push_tokens_prune(uuid) from public, anon, authenticated;

-- migrations/20261214120000_push_without_expo.sql'deki tanım; tek fark: gönderimden önce kapanmış oturumların anahtarı silinir.
create or replace function public.notifications_push() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  secret text;
  hdrs jsonb := '{"Content-Type": "application/json"}'::jsonb;
begin
  -- Yalnız uygulama içi satır (tercih, sınır ya da tür süzgeci)
  if not new.push then
    return null;
  end if;
  perform public.push_tokens_prune(new.user_id);
  -- pg_net kurulu değilse (yerel test) atla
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

-- Eski kayıtlar (oturumu yazılmamış): kişinin bugün açık olan her oturumu bu kayıttan sonra açıldıysa ya da hiç açık oturumu yoksa
-- kaydı yapan oturum kapanmıştır. Uygulama her açılışta kaydı yenilediği için açık cihaz etkilenmez.
do $$ begin
  if to_regclass('auth.sessions') is not null then
    execute 'delete from public.push_tokens t where t.session_id is null and exists (select 1 from auth.sessions)
               and not exists (select 1 from auth.sessions s where s.user_id = t.user_id and s.created_at <= t.updated_at + interval ''1 minute'')';
  end if;
end $$;

select public.finite_time_guard_attach();
