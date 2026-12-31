-- =====================================================================
-- "Aileye katıldı" bildirimindeki ad (UYGULANDI 30 Aralık 2026). Tekrar çalıştırılabilir. Tablo değişmez.
--   Yeni hesabın takma adı 'Ben' ile başlar; kodla katılma takma ad sorulmadan önce olduğu için öteki ebeveyne "Ben aileye katıldı" gidiyordu.
--   Artık: takma ad ('Ben' değilse), yoksa kayıttaki ad, o da yoksa "Bir ebeveyn".
--   Önceki tanım: migrations/20261019130000_notifications.sql. Test: test_parent_joined_name.sql.
-- =====================================================================
create or replace function public.profiles_notify_join() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.family_id is not null and new.family_id is distinct from old.family_id then
    perform public.notify_parents(new.family_id, 'parent_joined',
      coalesce(nullif(nullif(regexp_replace(new.nickname, '^\s+|\s+$', '', 'g'), ''), 'Ben'), nullif(regexp_replace(new.name, '^\s+|\s+$', '', 'g'), ''), 'Bir ebeveyn') || ' aileye katıldı',
      '', jsonb_build_object('profile_id', new.id));
  end if;
  return null;
end $$;
revoke execute on function public.profiles_notify_join() from public, anon, authenticated;
