-- =====================================================================
-- Hesapta iki adımlı doğrulama, İSTEĞE BAĞLI (ÖNERİ, 28 Aralık 2026). Tekrar çalıştırılabilir.
--   Oguz 28 Aralık 2026: "İki adımlı doğrulama entegre edilebilir, leikki mercek ve leikki için ancak hesap ayarlarında aktif edilme süreci olsun".
--   Uzman (Leikki Uzman) ve ebeveyn (Leikki) hesap ayarlarından açar (Supabase TOTP). Açan kişi yeni girişte 6 haneli kodu da yazar;
--   açmayan bugünkü gibi girer. Çocuk (Leikki Oyun) girişi değişmez.
--   Kural SUNUCUDA: doğrulaması olan hesabın ikinci adımı geçmemiş oturumu (aal1) aile, klinik ve danışan kaydı okuyamaz, yazamaz.
--   Kapı: my_clinic_id(), clinic_link_visible(), my_family_id(), my_any_family_id(); ayrıca bildirimler, takvim adresi, veri indirme, profil, hesap silme.
--   Bayrak `account_mfa` KAPALI gelir: kapalıyken ayar görünmez ve hiçbir hesap etkilenmez. Panel yöneticilerinin doğrulaması aynı hesapta durduğu
--   için bu gereklidir: bayrak, iki uygulamanın kod soran sürümü çıkmadan açılırsa yönetici kendi Leikki hesabını eski sürümde boş görür.
--   Telefonunu kaybeden: tek kullanımlık 8 kurtarma kodu (yalnız özeti saklanır) ya da panelden sıfırlama (owner / support, gerekçeli).
-- Önkoşul (canlıda): 20261105090000_workspaces.sql, 20261201120000_free_plans.sql, 20261023000000_admin.sql,
--   20261224190000_child_intake_profile.sql.
-- Sözleşme: sozlesme/uzman-guvenligi.md. Test: test_account_mfa.sql.
-- =====================================================================

do $$ begin
  if to_regprocedure('public.my_clinic_id()') is null or to_regprocedure('public.clinic_link_unlocked(uuid)') is null
     or to_regprocedure('public.flag_on(uuid, text)') is null or to_regprocedure('public.code_throttled()') is null then
    raise exception 'Önce workspaces, free_plans, admin ve codes_15min göçleri çalıştırılmalı';
  end if;
  -- Kurtarma, doğrulama kaydını siler; yetki yoksa kurulum burada dursun (yarım kurulmasın)
  -- (virgüllü yetki listesi "herhangi biri" demektir, bu yüzden tek tek bakılır)
  if to_regclass('auth.mfa_factors') is not null and not (has_table_privilege('auth.mfa_factors', 'select') and has_table_privilege('auth.mfa_factors', 'delete')) then
    raise exception 'auth.mfa_factors üzerinde silme yetkisi yok; kurtarma çalışmaz';
  end if;
  if to_regclass('auth.sessions') is not null and not (has_table_privilege('auth.sessions', 'select') and has_table_privilege('auth.sessions', 'delete')) then
    raise exception 'auth.sessions üzerinde silme yetkisi yok; kurtarma çalışmaz';
  end if;
end $$;

insert into public.feature_flags (key, enabled, description) values
  ('account_mfa', false, 'Hesap ayarlarında iki adımlı doğrulama, isteğe bağlı (kapalı: önce kod soran Leikki ve Leikki Uzman sürümleri yayınlanır)')
on conflict (key) do nothing;

-- ---------------------------------------------------------------- tablo (istemciye tamamen kapalı)
create table if not exists public.account_mfa_recovery (
  user_id    uuid not null references auth.users (id) on delete cascade,
  code_hash  text not null,
  created_at timestamptz not null default now(),
  used_at    timestamptz,
  primary key (user_id, code_hash)
);
alter table public.account_mfa_recovery enable row level security;
revoke all on public.account_mfa_recovery from public, anon, authenticated;

-- ---------------------------------------------------------------- denetim
create or replace function public.account_mfa_enabled(p_user uuid)
returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  if p_user is null or to_regclass('auth.mfa_factors') is null then return false; end if;
  return exists (select 1 from auth.mfa_factors f where f.user_id = p_user and f.status::text = 'verified');
end $$;
-- Özellik açık mı? Herkese açıksa kişiye özel kapatma sayılmaz (doğrulamayı aşmanın yolu olmasın).
create or replace function public.account_mfa_available(p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.feature_flags f where f.key = 'account_mfa' and f.enabled and f.rollout_pct = 100)
      or public.flag_on(p_user, 'account_mfa')
$$;
revoke execute on function public.account_mfa_enabled(uuid), public.account_mfa_available(uuid) from public, anon, authenticated;

-- Bu oturum kayıtlara geçebilir mi? Yalnız kendi oturumunu söyler.
create or replace function public.account_mfa_ok()
returns boolean language sql stable security definer set search_path = '' as $$
  select case
    when coalesce(auth.jwt() ->> 'aal', '') = 'aal2' then true
    when not public.account_mfa_enabled(auth.uid()) then true
    else not public.account_mfa_available(auth.uid())
  end
$$;
revoke execute on function public.account_mfa_ok() from public, anon;
grant execute on function public.account_mfa_ok() to authenticated;   -- satır kuralları çağırır

create or replace function public.account_mfa_require()
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.account_mfa_ok() then raise exception 'Önce doğrulama kodunu gir' using errcode = '42501', hint = 'mfa_required'; end if;
end $$;
revoke execute on function public.account_mfa_require() from public, anon, authenticated;

-- Uygulama girişten hemen sonra ve ayar ekranında sorar. ok = false ise başka çağrı yapmadan kod ekranını açar.
-- Doğrulama kapatılmışsa kalan kurtarma kodlarını siler (bu yüzden "stable" değildir).
create or replace function public.account_mfa_state()
returns json language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  v boolean := public.account_mfa_enabled(uid);
begin
  if uid is null then raise exception 'Önce giriş yapmalısın' using errcode = '42501'; end if;
  if not v then delete from public.account_mfa_recovery where user_id = uid; end if;
  return json_build_object(
    'available', public.account_mfa_available(uid),
    'enabled', v,
    'ok', public.account_mfa_ok(),
    'aal2', coalesce(auth.jwt() ->> 'aal', '') = 'aal2',
    'recovery_left', (select count(*) from public.account_mfa_recovery r where r.user_id = uid and r.used_at is null));
end $$;
revoke execute on function public.account_mfa_state() from public, anon;
grant execute on function public.account_mfa_state() to authenticated;

-- ---------------------------------------------------------------- kapılar: uzman
-- Önceki tanım: migrations/20261105090000_workspaces.sql; yalnız ikinci adım satırı eklendi
create or replace function public.my_clinic_id()
returns uuid language plpgsql stable security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  h text;
  cid uuid;
begin
  if uid is null then return null; end if;
  if not public.account_mfa_ok() then return null; end if;
  begin
    h := nullif(current_setting('request.headers', true), '')::json ->> 'x-clinic-id';
  exception when others then h := null;
  end;
  if coalesce(btrim(h), '') <> '' then
    begin
      cid := btrim(h)::uuid;
    exception when others then return null;
    end;
    if exists (select 1 from public.clinic_members where clinic_id = cid and clinician_id = uid and status = 'active') then
      return cid;
    end if;
    return null;
  end if;
  select m.clinic_id into cid from public.clinicians m
   where m.id = uid
     and exists (select 1 from public.clinic_members x where x.clinic_id = m.clinic_id and x.clinician_id = uid and x.status = 'active');
  return cid;
end $$;

-- Önceki tanım: migrations/20261201120000_free_plans.sql; yalnız ikinci adım koşulu eklendi
create or replace function public.clinic_link_visible(p_link_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.clinic_links l
    join public.clinic_members m on m.clinician_id = auth.uid() and m.clinic_id = l.clinic_id and m.status = 'active'
    where l.id = p_link_id
      and (m.role = 'owner' or l.clinician_id = m.clinician_id
           or exists (select 1 from public.clinic_link_access a where a.link_id = l.id and a.clinician_id = m.clinician_id))
  ) and public.account_mfa_ok() and public.clinic_link_unlocked(p_link_id)
$$;

-- Takvim aboneliği belirteci gizli bir adrestir (seans saatleri, isteğe bağlı baş harf): o da ikinci adımdan sonra okunur
drop policy if exists "takvim beslemesi: ikinci adım" on public.clinic_calendar_feeds;
create policy "takvim beslemesi: ikinci adım" on public.clinic_calendar_feeds as restrictive for select to authenticated
  using ((select public.account_mfa_ok()));

-- ---------------------------------------------------------------- kapılar: ebeveyn
-- Önceki tanım: migrations/20261013000000_init.sql; yalnız ikinci adım koşulu eklendi
create or replace function public.my_family_id()
returns uuid language sql stable security definer set search_path = '' as $$
  select family_id from public.profiles where id = auth.uid() and public.account_mfa_ok()
$$;
create or replace function public.my_any_family_id()
returns uuid language sql stable security definer set search_path = '' as $$
  select coalesce(public.my_family_id(), (select family_id from public.children where user_id = auth.uid()))
$$;

-- Önceki tanım: migrations/20261224190000_child_intake_profile.sql; aileyi profilden doğrudan okuyordu, artık aile kapısından geçer
create or replace function public.child_recommendation_profile(p_child uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null or not exists (select 1 from public.children c where c.id = p_child and c.family_id = public.my_family_id()) then
    raise exception 'Çocuk bulunamadı' using errcode = '42501';
  end if;
  if not public.flag_on(auth.uid(), 'intake_recommendations') then return null; end if;
  return public.child_intake_profile_of(p_child, true);
end $$;
revoke execute on function public.child_recommendation_profile(uuid) from public, anon;
grant execute on function public.child_recommendation_profile(uuid) to authenticated;

-- Bildirim metni çocuğun adını taşıyabilir (Leikki ve Leikki Uzman). Okuma gibi silme ve okundu yapma da kapalı ("for all")
drop policy if exists "bildirim: ikinci adım" on public.notifications;
create policy "bildirim: ikinci adım" on public.notifications as restrictive for all to authenticated
  using ((select public.account_mfa_ok()));

-- Kendi profilini değiştirme, başka aileye (join_family) ve başka kliniğe (clinic_join_team) katılma kişinin kendi satırından geçer
create or replace function public.account_mfa_profile_guard()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() = new.id then perform public.account_mfa_require(); end if;
  return new;
end $$;
revoke execute on function public.account_mfa_profile_guard() from public, anon, authenticated;
drop trigger if exists account_mfa_profile_guard on public.profiles;
create trigger account_mfa_profile_guard before update on public.profiles for each row execute function public.account_mfa_profile_guard();
drop trigger if exists account_mfa_profile_guard on public.clinicians;
create trigger account_mfa_profile_guard before update on public.clinicians for each row execute function public.account_mfa_profile_guard();

-- Ekip üyeliği, ekip isteği ve uzmanın kişisel kodu: kişi bunları kendi hesabıyla (auth.uid()) yazar, klinik kapısından geçmez.
-- Koruma tabloda durur; sonradan eklenen işlevi de kapsar. Sunucu işi (auth.uid() boş) ve kayıt etkilenmez.
create or replace function public.account_mfa_row_guard()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is not null then perform public.account_mfa_require(); end if;
  return new;
end $$;
revoke execute on function public.account_mfa_row_guard() from public, anon, authenticated;
do $$ declare t text; begin
  foreach t in array array['clinic_members', 'clinic_member_requests', 'clinician_codes'] loop
    execute format('drop trigger if exists account_mfa_row_guard on public.%I', t);
    execute format('create trigger account_mfa_row_guard before insert or update on public.%I for each row execute function public.account_mfa_row_guard()', t);
  end loop;
end $$;

-- "Hepsini okundu yap" satır kuralını atlar (security definer): ikinci adım koşulu gövdede, hata yerine 0 döner
create or replace function public.mark_notifications_read(p_ids bigint[] default null)
returns integer language sql security definer set search_path = '' as $$
  with u as (
    update public.notifications set read_at = now()
     where user_id = auth.uid() and read_at is null and (p_ids is null or id = any (p_ids)) and public.account_mfa_ok()
    returning 1)
  select count(*)::integer from u
$$;
revoke execute on function public.mark_notifications_read(bigint[]) from public, anon;
grant execute on function public.mark_notifications_read(bigint[]) to authenticated;

-- Veri indirme (ebeveynde çocuk kayıtlarını içerir): günlük sayaç satırı yazılırken denetlenir, işlevin gövdesi değişmez
create or replace function public.account_mfa_export_guard()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() = new.user_id then perform public.account_mfa_require(); end if;
  return new;
end $$;
revoke execute on function public.account_mfa_export_guard() from public, anon, authenticated;
drop trigger if exists account_mfa_export_guard on public.app_events;
create trigger account_mfa_export_guard before insert on public.app_events for each row
  when (new.event = 'kvkk.data_export') execute function public.account_mfa_export_guard();

-- Hesap silme geri alınamaz: doğrulaması olan kişi kendi hesabını ikinci adımsız silemez. Panel ve SQL Editor etkilenmez; reddedince her şey geri alınır.
create or replace function public.account_mfa_delete_guard()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() = old.id and not public.account_mfa_ok() then
    raise exception 'Hesabı silmek için doğrulama kodunu gir' using errcode = '42501', hint = 'mfa_required';
  end if;
  return old;
end $$;
revoke execute on function public.account_mfa_delete_guard() from public, anon, authenticated;
drop trigger if exists account_mfa_delete_guard on auth.users;
create trigger account_mfa_delete_guard before delete on auth.users for each row execute function public.account_mfa_delete_guard();

-- ---------------------------------------------------------------- kurtarma kodları
-- 8 yeni kod üretir, eskileri geçersiz kılar. Kodlar yalnız bu yanıtta görünür; sunucuda özeti durur.
create or replace function public.account_mfa_recovery_create()
returns text[] language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';   -- 32 harf ve rakam; I, O, 0, 1 yok
  codes text[] := '{}';
  b bytea;
  c text;
  k integer;
begin
  if uid is null or not public.account_mfa_enabled(uid) then
    raise exception 'Önce iki adımlı doğrulamayı aç' using errcode = '42501';
  end if;
  if coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
    raise exception 'Önce doğrulama kodunu gir' using errcode = '42501', hint = 'mfa_required';
  end if;
  -- Panel yöneticisinin doğrulaması paneli de korur; kodla kaldırılamaz
  if public.admin_role_of(uid) is not null then
    raise exception 'Yönetici hesabında kurtarma kodu kullanılmaz' using errcode = '42501', hint = 'admin_account';
  end if;
  delete from public.account_mfa_recovery where user_id = uid;
  while cardinality(codes) < 8 loop
    b := decode(replace(gen_random_uuid()::text, '-', ''), 'hex');
    c := '';
    foreach k in array array[0, 1, 2, 3, 4, 5, 9, 10, 11, 12] loop   -- uuid'nin sabit bitli baytları (6, 8) kullanılmaz
      c := c || substr(alphabet, (get_byte(b, k) & 31) + 1, 1);
    end loop;
    insert into public.account_mfa_recovery (user_id, code_hash)
    values (uid, encode(sha256(convert_to(uid::text || ':' || c, 'UTF8')), 'hex')) on conflict do nothing;
    if found then codes := codes || (left(c, 5) || '-' || right(c, 5)); end if;
  end loop;
  return codes;
end $$;
revoke execute on function public.account_mfa_recovery_create() from public, anon;
grant execute on function public.account_mfa_recovery_create() to authenticated;

-- Doğrulamayı ve o kişinin bütün oturumlarını kaldırır (iç işlev)
create or replace function public.account_mfa_clear(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if to_regclass('auth.mfa_factors') is not null then delete from auth.mfa_factors where user_id = p_user; end if;
  if to_regclass('auth.sessions') is not null then delete from auth.sessions where user_id = p_user; end if;
  delete from public.account_mfa_recovery where user_id = p_user;
end $$;
revoke execute on function public.account_mfa_clear(uuid) from public, anon, authenticated;

-- Şifresiyle girmiş kişi kurtarma kodunu yazar: doğrulama kapanır, bütün cihazlardan çıkılır; yeniden girer, isterse yeniden açar.
create or replace function public.account_mfa_recover(p_code text)
returns json language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  t json;
  h text;
begin
  if uid is null or not public.account_mfa_enabled(uid) then
    raise exception 'Bu hesapta iki adımlı doğrulama açık değil' using errcode = '42501';
  end if;
  if public.admin_role_of(uid) is not null then
    raise exception 'Yönetici hesabında kurtarma kodu kullanılmaz' using errcode = '42501', hint = 'admin_account';
  end if;
  t := public.code_throttled();
  if t is not null then return t; end if;
  h := encode(sha256(convert_to(uid::text || ':' || upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')), 'UTF8')), 'hex');
  update public.account_mfa_recovery set used_at = now() where user_id = uid and code_hash = h and used_at is null;
  if not found then return public.code_failed('Kurtarma kodu geçersiz'); end if;
  delete from public.code_attempts where user_id = uid;
  perform public.account_mfa_clear(uid);
  return json_build_object('ok', true);
end $$;
revoke execute on function public.account_mfa_recover(text) from public, anon;
grant execute on function public.account_mfa_recover(text) to authenticated;

-- Panel: telefonunu ve kodlarını kaybeden uzman ya da ebeveyn. Kimlik denetimi yönergesi sozlesme/uzman-guvenligi.md 4.
create or replace function public.admin_account_mfa_reset(p_user uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner', 'support']);
begin
  if p_user = me then raise exception 'Kendi doğrulamanı buradan sıfırlayamazsın'; end if;
  if public.admin_role_of(p_user) is not null then raise exception 'Yönetici hesabının doğrulaması buradan sıfırlanamaz'; end if;
  if not public.account_mfa_enabled(p_user) then raise exception 'Bu hesapta iki adımlı doğrulama açık değil'; end if;
  perform public.admin_log(me, 'account.mfa_reset', 'user', p_user::text, p_reason);
  perform public.account_mfa_clear(p_user);
end $$;
revoke execute on function public.admin_account_mfa_reset(uuid, text) from public, anon;
grant execute on function public.admin_account_mfa_reset(uuid, text) to authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- Sonuç: kapalı gelir.
select f.key as bayrak, f.enabled as acik from public.feature_flags f where f.key = 'account_mfa';
