-- Yer sağlayıcı trafik kaydı (5651 sayılı Kanun md. 5/3; araştırma hukuk/surumler/arastirma-2026-12-22.md 4c).
-- Karar: Koordinatör, 22 Aralık 2026, Oguz'un "optimal kararları sen alarak ilerle" yetkisiyle (21 Aralık 2026).
-- Aile mesajları (metin, fotoğraf, ses) barındırıldığı için yer sağlayıcı sayılma ihtimaline karşı asgari kayıt:
--   'session' : Moyo ve Moyo Oyun açılışı (track_session → user_activity satırı), IP ve zaman; aynı kullanıcı/uygulama/IP için 10 dakikada bir.
--   'message' : aile mesajı oluşturma (messages satırı), IP, zaman ve mesaj kimliği. İçerik yazılmaz.
-- Saklama 1 yıl (kanun: 1 yıldan az, 2 yıldan fazla olmamak üzere), sonra her gece silinir. Hesap silinse de süre dolana kadar
-- kalır (kanuni yükümlülük, KVKK md. 5/2-ç); bu yüzden kullanıcıya yabancı anahtar yok.
-- Erişim: yalnız sunucu (service role). İstemci ve panel okuyamaz; yetkili makam talebinde SQL Editor'den çıkarılır.
-- ÖNERİ; tekrar çalıştırılabilir. Önkoşul: 20261022100000_codes_15min.sql (request_ip), 20261023000000_admin.sql (user_activity).

create table if not exists public.traffic_log (
  id       bigint generated always as identity primary key,
  user_id  uuid not null,
  app      text,
  action   text not null check (action in ('session', 'message')),
  ip       text,
  ref      uuid,
  at       timestamptz not null default now()
);
-- 5651 md. 2/j trafik bilgisinden elde olan: hizmet türü (mesajda metin/görsel/ses) ve aktarılan veri miktarı (metin mesajında bayt; içerik değil).
-- Kaynak port ve oturum bitişi uygulama katmanında yok (Supabase ağ geçidi aktarmıyor); arastirma-2026-12-22.md 4c.
alter table public.traffic_log add column if not exists kind text;
alter table public.traffic_log add column if not exists bytes integer;

create index if not exists traffic_log_at_idx on public.traffic_log (at);
create index if not exists traffic_log_user_idx on public.traffic_log (user_id, at);

alter table public.traffic_log enable row level security;
revoke all on public.traffic_log from public, anon, authenticated;

-- Açılış kaydı: user_activity her track_session çağrısında yazılır
create or replace function public.traffic_log_session()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_ip text;
begin
  v_ip := public.request_ip();   -- başlık sırası request_ip(): cf-connecting-ip önce (Cloudflare yeniden yazar)
  -- yalnız aile mesajlaşmasının olduğu uygulamalar (Moyo Mercek'te aile içeriği barındırılmaz)
  if v_ip is null or new.app not in ('parent', 'child') then return new; end if;
  if not exists (select 1 from public.traffic_log
                  where user_id = new.user_id and app = new.app and action = 'session' and ip = v_ip
                    and at > now() - interval '10 minutes') then
    insert into public.traffic_log (user_id, app, action, ip) values (new.user_id, new.app, 'session', v_ip);
  end if;
  return new;
exception when others then
  return new;   -- kayıt hatası açılışı durdurmaz
end $$;
revoke execute on function public.traffic_log_session() from public, anon, authenticated;

drop trigger if exists traffic_log_session_trg on public.user_activity;
create trigger traffic_log_session_trg after insert or update on public.user_activity
  for each row execute function public.traffic_log_session();

-- Mesaj kaydı
create or replace function public.traffic_log_message()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.sender_id is not null then
    insert into public.traffic_log (user_id, app, action, ip, ref, kind, bytes)
    values (new.sender_id, case when new.sender = 'child' then 'child' else 'parent' end, 'message', public.request_ip(), new.id,
            new.kind, case when new.kind = 'text' then octet_length(new.body) end);
  end if;
  return new;
exception when others then
  return new;   -- kayıt hatası mesajı durdurmaz
end $$;
revoke execute on function public.traffic_log_message() from public, anon, authenticated;

drop trigger if exists traffic_log_message_trg on public.messages;
create trigger traffic_log_message_trg after insert on public.messages
  for each row execute function public.traffic_log_message();

-- Silme: 1 yıldan eski kayıtlar (5651 md. 5/3: en az 1, en çok 2 yıl)
create or replace function public.traffic_log_prune()
returns integer language plpgsql security definer set search_path = '' as $$
declare n integer;
begin
  delete from public.traffic_log where at < now() - interval '1 year';
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.traffic_log_prune() from public, anon, authenticated;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function public.traffic_log_prune() to service_role;
  end if;
end $$;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('traffic-log-prune', '41 0 * * *', $c$select public.traffic_log_prune()$c$);
  end if;
end $$;

select public.finite_time_guard_attach();
