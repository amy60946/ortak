-- Silinen kayıtların dosyaları sunucuda da silinsin (denetim, 22 Aralık 2026; hukuk/42 "dosya temizliği").
-- Önceden fotoğraf ve ses dosyasını yalnız uygulama siliyordu: hesap silmede, bağlantı kopunca, panelden silmede ya da çocuk
-- fotoğrafı değişince dosya kovada kalabiliyordu. Artık kayıt silinince ya da dosyası değişince yol storage_trash kuyruğuna girer;
-- media-purge Edge Function'ı (functions/media-purge) kuyruğu Storage üzerinden boşaltır.
--   * Kuyruğa yalnız satırın kendi ailesinin klasöründeki yol girer (başka ailenin dosyası silinemez).
--   * Hâlâ bir kayıtta kullanılan dosya (ortak davranış kaydının sesi) silinmez.
--   * Gece süpürmesi yalnız ailesi artık olmayan klasörleri kuyruğa alır. Yaşayan ailede kaydı olmayan dosya silinmez, sayısı
--     Sistem sağlığı'nda görünür.
-- Ön koşul yok; media-purge yayınlanana dek dosyalar kuyrukta bekler (Sistem sağlığı 2 günden eskiyi uyarır). Tekrar çalıştırılabilir.

-- ---------------------------------------------------------------- 1. kuyruğa alma
-- claimed_at: media-purge satırı ne zaman aldı
alter table public.storage_trash add column if not exists claimed_at timestamptz;
create index if not exists storage_trash_path_idx on public.storage_trash (bucket, path);

-- Aynı yol iki kez girebilir (aynı sesi kullanan iki kaydın silinmesi). Bilerek elenmez: media_trash_take satırlardan birini
-- "hâlâ kullanımda" diye düşürürken son kullanan silinirse, onun kendi satırı kuyrukta kalmalı. İkinci silme zararsızdır.
create or replace function public.media_trash_add(p_bucket text, p_path text, p_family uuid) returns void
language sql security definer set search_path = '' as $$
  insert into public.storage_trash (bucket, path)
  select p_bucket, p_path
   where p_family is not null and p_path is not null and char_length(p_path) <= 500
     and left(p_path, 37) = p_family::text || '/' and position('..' in p_path) = 0
$$;
revoke execute on function public.media_trash_add(text, text, uuid) from public, anon, authenticated;

-- children.avatar / profiles.avatar içindeki fotoğraf yolu ('photo:<aile>/…'); hazır resimde null
create or replace function public.avatar_photo_path(p_avatar text) returns text
language sql immutable set search_path = '' as $$
  select case when p_avatar like 'photo:%' then substr(p_avatar, 7) end
$$;
revoke execute on function public.avatar_photo_path(text) from public, anon, authenticated;

-- Profil aileden ayrılınca (aile silindi ya da başka aileye geçti) eski ailenin klasöründeki fotoğrafı artık okuyamaz: hazır resme
-- döner, fotoğraf kuyruğa girer. Yoksa kayıt dosyayı "kullanımda" gösterir ve dosya hiç silinmez.
create or replace function public.profile_photo_family() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.family_id is distinct from old.family_id and new.avatar like 'photo:%'
     and left(public.avatar_photo_path(new.avatar), 37) is distinct from new.family_id::text || '/' then
    new.avatar := 'erkek';   -- profiles.avatar varsayılanı (durumlar.md)
  end if;
  return new;
end $$;
revoke execute on function public.profile_photo_family() from public, anon, authenticated;
drop trigger if exists profiles_photo_family on public.profiles;
create trigger profiles_photo_family before update of family_id on public.profiles
  for each row when (new.avatar like 'photo:%') execute function public.profile_photo_family();

create or replace function public.media_trash_row() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_table_name = 'messages' then
    if tg_op = 'DELETE' or new.media_path is distinct from old.media_path then
      perform public.media_trash_add('mail', old.media_path, old.family_id);
    end if;
  elsif tg_table_name = 'abc_events' then
    if tg_op = 'DELETE' or new.audio_path is distinct from old.audio_path then
      perform public.media_trash_add('abc', old.audio_path, old.family_id);
    end if;
  else   -- children, profiles
    -- aile silinince profilin ailesi boşalır (on delete set null): fotoğraf eski ailenin klasöründedir
    if tg_op = 'DELETE' or new.avatar is distinct from old.avatar or new.family_id is distinct from old.family_id then
      perform public.media_trash_add('mail', public.avatar_photo_path(old.avatar), old.family_id);
    end if;
  end if;
  return null;
end $$;
revoke execute on function public.media_trash_row() from public, anon, authenticated;

drop trigger if exists messages_media_trash on public.messages;
create trigger messages_media_trash after delete or update of media_path on public.messages
  for each row when (old.media_path is not null) execute function public.media_trash_row();
drop trigger if exists abc_events_media_trash on public.abc_events;
create trigger abc_events_media_trash after delete or update of audio_path on public.abc_events
  for each row when (old.audio_path is not null) execute function public.media_trash_row();
drop trigger if exists children_media_trash on public.children;
create trigger children_media_trash after delete or update of avatar on public.children
  for each row when (old.avatar like 'photo:%') execute function public.media_trash_row();
drop trigger if exists profiles_media_trash on public.profiles;
create trigger profiles_media_trash after delete or update of avatar, family_id on public.profiles
  for each row when (old.avatar like 'photo:%') execute function public.media_trash_row();

-- Kuyruktaki dosya yeniden kullanılırsa (ör. eski ekrandan aynı fotoğraf geri yazılırsa) kuyruktan düşer. media-purge onu o anda
-- siliyorsa (claimed_at) kayıt yazılmaz: dosyası olmayan bir kayıt oluşmaz. Yol kilidi iki işlemi sıraya koyar
-- (media_trash_take aynı kilidi alamazsa, yani kayıt o anda yazılıyorsa, dosyaya dokunmaz).

create or replace function public.media_reuse_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare b text := case when tg_table_name = 'abc_events' then 'abc' else 'mail' end;
        p text;
begin
  p := case tg_table_name when 'messages' then to_jsonb(new) ->> 'media_path' when 'abc_events' then to_jsonb(new) ->> 'audio_path'
       else public.avatar_photo_path(to_jsonb(new) ->> 'avatar') end;
  if p is null or new.family_id is null or left(p, 37) <> new.family_id::text || '/' then return new; end if;
  perform pg_advisory_xact_lock(hashtext('media:' || b || ':' || p));
  delete from public.storage_trash t where t.bucket = b and t.path = p and t.claimed_at is null;
  if exists (select 1 from public.storage_trash t where t.bucket = b and t.path = p) then
    raise exception 'Bu dosya silindi; yeniden yükle' using hint = 'media_gone';
  end if;
  return new;
end $$;
revoke execute on function public.media_reuse_guard() from public, anon, authenticated;
drop trigger if exists messages_media_reuse on public.messages;
create trigger messages_media_reuse before insert or update of media_path on public.messages
  for each row when (new.media_path is not null) execute function public.media_reuse_guard();
drop trigger if exists abc_events_media_reuse on public.abc_events;
create trigger abc_events_media_reuse before insert or update of audio_path on public.abc_events
  for each row when (new.audio_path is not null) execute function public.media_reuse_guard();
drop trigger if exists children_media_reuse on public.children;
create trigger children_media_reuse before insert or update of avatar on public.children
  for each row when (new.avatar like 'photo:%') execute function public.media_reuse_guard();
drop trigger if exists profiles_media_reuse on public.profiles;
create trigger profiles_media_reuse before insert or update of avatar on public.profiles
  for each row when (new.avatar like 'photo:%') execute function public.media_reuse_guard();

-- ---------------------------------------------------------------- 2. kuyruktan alma (yalnız media-purge)
create or replace function public.media_in_use(p_bucket text, p_path text) returns boolean
language sql stable security definer set search_path = '' as $$
  select case p_bucket
    when 'abc' then exists (select 1 from public.abc_events e where e.audio_path = p_path)
    when 'mail' then exists (select 1 from public.messages m where m.media_path = p_path)
                  or exists (select 1 from public.children c where c.avatar = 'photo:' || p_path)
                  or exists (select 1 from public.profiles p where p.avatar = 'photo:' || p_path)
    else true end
$$;
revoke execute on function public.media_in_use(text, text) from public, anon, authenticated;
create index if not exists messages_media_path_idx on public.messages (media_path) where media_path is not null;
create index if not exists abc_events_audio_path_idx on public.abc_events (audio_path) where audio_path is not null;

-- Kullanımdaki dosyanın kaydı kuyruktan düşer: onu kullanan son kayıt silinince yeniden girer. Alınan satır 15 dakika sahiplenilir;
-- silinemeyen satır sıranın sonuna geçer, ötekileri bekletmez.
create or replace function public.media_trash_take(p_limit integer default 100)
returns table (id bigint, bucket text, path text)
language plpgsql security definer set search_path = '' as $$
declare r record;
        n integer := 0;
begin
  for r in
    select t.id, t.bucket, t.path from public.storage_trash t
     where t.bucket in ('mail', 'abc') and (t.claimed_at is null or t.claimed_at < now() - interval '15 minutes')
     order by t.claimed_at nulls first, t.id limit 1000
  loop
    exit when n >= greatest(1, least(coalesce(p_limit, 100), 500));
    continue when not pg_try_advisory_xact_lock(hashtext('media:' || r.bucket || ':' || r.path));
    if public.media_in_use(r.bucket, r.path) then
      delete from public.storage_trash t where t.id = r.id;
      continue;
    end if;
    update public.storage_trash t set claimed_at = now()
     where t.id = r.id and (t.claimed_at is null or t.claimed_at < now() - interval '15 minutes');
    if found then
      id := r.id; bucket := r.bucket; path := r.path; n := n + 1;
      return next;
    end if;
  end loop;
end $$;
revoke execute on function public.media_trash_take(integer) from public, anon, authenticated;
grant execute on function public.media_trash_take(integer) to service_role;

-- ---------------------------------------------------------------- 3. gece süpürmesi: ailesi silinmiş klasörler
create or replace function public.media_orphans_queue() returns integer
language plpgsql security definer set search_path = '' as $$
declare n integer;
begin
  insert into public.storage_trash (bucket, path)
  select o.bucket_id, o.name from storage.objects o
   where o.bucket_id in ('mail', 'abc') and o.created_at < now() - interval '1 day'
     and split_part(o.name, '/', 1) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     and not exists (select 1 from public.families f where f.id::text = split_part(o.name, '/', 1))
     and not public.media_in_use(o.bucket_id, o.name)
     and not exists (select 1 from public.storage_trash t where t.bucket = o.bucket_id and t.path = o.name)
   limit 5000;
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.media_orphans_queue() from public, anon, authenticated;

-- Yaşayan ailede hiçbir kayıtta geçmeyen, 7 günden eski dosya sayısı (yalnız Sistem sağlığı'nda sayı; silinmez)
create or replace function public.media_unlinked_count() returns bigint
language sql stable security definer set search_path = '' as $$
  select count(*) from storage.objects o
   where o.bucket_id in ('mail', 'abc') and o.created_at < now() - interval '7 days'
     and not public.media_in_use(o.bucket_id, o.name)
     and not exists (select 1 from public.storage_trash t where t.bucket = o.bucket_id and t.path = o.name)
$$;
revoke execute on function public.media_unlinked_count() from public, anon, authenticated;

-- ---------------------------------------------------------------- 4. media-purge'ü çağırma (notifications_push ile aynı yol ve anahtar)
create or replace function public.media_purge_kick() returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  secret text;
begin
  if not exists (select 1 from public.storage_trash where bucket in ('mail', 'abc')) then return false; end if;
  if not exists (select 1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace
                  where s.nspname = 'net' and p.proname = 'http_post') then return false; end if;
  if exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
              where n.nspname = 'vault' and c.relname = 'decrypted_secrets') then
    execute 'select decrypted_secret from vault.decrypted_secrets where name = ''push_secret'' limit 1' into secret;
  end if;
  if secret is null then return false; end if;
  execute 'select net.http_post(url := $1, body := $2, headers := $3)'
    using 'https://uhelhxqgpcjemadhsifx.supabase.co/functions/v1/media-purge', '{}'::jsonb,
          jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', secret);
  return true;
exception when others then
  raise warning 'media-purge çağrılamadı: %', sqlerrm;
  return false;
end $$;
revoke execute on function public.media_purge_kick() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('media-purge', '*/10 * * * *', $c$select public.media_purge_kick()$c$);
    perform cron.schedule('media-orphans', '47 0 * * *', $c$select public.media_orphans_queue()$c$);
  else
    raise notice 'pg_cron yok: media-purge zamanlanmadı';
  end if;
end $$;

-- ---------------------------------------------------------------- 5. ebeveyn uygulamasının hesap silme sırası
-- Açıkken uygulama önce delete_account çağırır ve dosyayı kendisi silmez (kuyruk siler). media-purge yayınlanıp denendikten SONRA
-- panelden açılır; kapalıyken eski sıra sürer.
insert into public.feature_flags (key, enabled, rollout_pct, description)
values ('account_media_purge', false, 100, 'Hesap silmede fotoğraf ve sesleri sunucu temizler (media-purge yayınlandıktan sonra aç)')
on conflict (key) do nothing;

select public.finite_time_guard_attach();
