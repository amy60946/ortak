-- "Çocuğa bildirim" açık gelir (Oguz kararı 26 Aralık 2026). Ebeveyn istediği an Moyo'dan kapatır; bilgi satırı, onay kartı ya da
-- tek seferlik not yok. YASAL METİN PAKETİYLE AYNI GÜN çalıştırılır (ortak PR 485): yürürlükteki metin "yalnız veli açarsa" diyor.
-- Tekrar çalıştırılabilir: ikinci çalıştırma sonradan kapatan ebeveynin tercihine dokunmaz.
-- Test: supabase/test/test_child_push_default.sql. Sözleşme: akislar.md 7 "Çocuğa push", veritabani.md child_push_settings.
--
-- Ön koşul: 20261227090000_notification_recipients.sql. Kurulu değilse burada durur ve hiçbir şeyi değiştirmez (o olmadan "tekrar dene",
-- ret ve taş düşme de çocuğun telefonuna gider; açık gelen ayar bunu bütün çocuklara yayardı).
do $$ begin
  if not exists (select 1 from pg_trigger where tgrelid = 'public.notifications'::regclass and tgname = 'notifications_child_kind' and tgenabled <> 'D')
     or not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'push_tokens' and column_name = 'session_id') then
    raise exception 'Durdu: önce bildirim düzeltmeleri kurulmalı (20261227090000_notification_recipients.sql). Hiçbir şey değişmedi.';
  end if;
end $$;

-- Her çocuğun ayar satırı vardır; "satır yok" durumu kalmaz (gönderim, hatırlatma ve ekran aynı satırı okur).
create or replace function public.children_child_push_default() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.child_push_settings (child_id, family_id, enabled) values (new.id, new.family_id, true)
  on conflict (child_id) do nothing;
  return null;
end $$;
revoke execute on function public.children_child_push_default() from public, anon, authenticated;
drop trigger if exists children_child_push_default on public.children;
create trigger children_child_push_default after insert on public.children
  for each row execute function public.children_child_push_default();

-- Tek seferlik: mevcut çocuklar (hepsi deneme hesabı, Oguz 26 Aralık 2026) da açılır. İlk çalıştırma sütun varsayılanından anlaşılır.
do $$
declare d text;
begin
  select c.column_default into d from information_schema.columns c
   where c.table_schema = 'public' and c.table_name = 'child_push_settings' and c.column_name = 'enabled';
  if d is distinct from 'true' then
    insert into public.child_push_settings (child_id, family_id, enabled)
      select c.id, c.family_id, true from public.children c
      on conflict (child_id) do update set enabled = true, updated_at = now();
    alter table public.child_push_settings alter column enabled set default true;
  end if;
end $$;

select public.finite_time_guard_attach();
