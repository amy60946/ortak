-- =====================================================================
-- Leikki Mercek: girişte ikinci adım (ÖNERİ, 28 Aralık 2026; kullanıcı 28 Aralık 2026: "Basla"). Tekrar çalıştırılabilir.
--   Uzman şifre, Google ya da Apple ile girdikten sonra telefonundaki doğrulama uygulamasının 6 haneli kodunu da girer (Supabase TOTP;
--   oturum belirtecinde aal = aal2). Kural SUNUCUDA: ikinci adımı geçmemiş oturum hiçbir klinik ve danışan kaydını okuyamaz, yazamaz.
--   Kapı iki yerde: my_clinic_id() (bütün klinik işlevleri ve satır kuralları buradan geçer) ve clinic_link_visible() (danışan bağı).
--   Bayrak `clinician_mfa` KAPALI gelir: kapalıyken davranış bugünküyle aynıdır. Önce Mercek'in kod soran sürümü yayınlanır, sonra bayrak
--   önce tek uzmana (admin_set_user_flag), sonra herkese açılır. Bayrak herkese açıkken kişiye özel "kapalı" kaydı KAPIYI AÇMAZ.
--   Ebeveyn (Leikki) ve çocuk (Leikki Oyun) girişleri değişmez.
--   Telefonunu kaybeden uzman: tek kullanımlık 8 kurtarma kodu (yalnız özeti saklanır) ya da panelden sıfırlama (owner / support, gerekçeli).
--   Mağaza incelemesi: yalnız SQL Editor'den, süreli ve TEK deneme ailesine bağlı izin (clinician_mfa_review_set).
-- Önkoşul (canlıda): 20261105090000_workspaces.sql, 20261201120000_free_plans.sql, 20261023000000_admin.sql.
-- Sözleşme: sozlesme/uzman-guvenligi.md. Test: test_clinician_mfa.sql.
-- =====================================================================

do $$ begin
  if to_regprocedure('public.my_clinic_id()') is null or to_regprocedure('public.clinic_link_unlocked(uuid)') is null
     or to_regprocedure('public.flag_on(uuid, text)') is null or to_regprocedure('public.code_throttled()') is null then
    raise exception 'Önce workspaces, free_plans, admin ve codes_15min göçleri çalıştırılmalı';
  end if;
  -- Kurtarma, doğrulama kaydını siler; yetki yoksa kurulum burada dursun (yarım kurulmasın)
  if to_regclass('auth.mfa_factors') is not null and not has_table_privilege('auth.mfa_factors', 'select, delete') then
    raise exception 'auth.mfa_factors üzerinde silme yetkisi yok; kurtarma çalışmaz';
  end if;
end $$;

insert into public.feature_flags (key, enabled, description) values
  ('clinician_mfa', false, 'Mercek girişinde ikinci adım zorunlu (kapalı: önce kod soran Mercek sürümü yayınlanır)')
on conflict (key) do nothing;

-- ---------------------------------------------------------------- tablolar (istemciye tamamen kapalı)
create table if not exists public.clinician_mfa_recovery (
  clinician_id uuid not null references public.clinicians (id) on delete cascade,
  code_hash    text not null,
  created_at   timestamptz not null default now(),
  used_at      timestamptz,
  primary key (clinician_id, code_hash)
);
create table if not exists public.clinician_mfa_review (
  clinician_id uuid primary key references public.clinicians (id) on delete cascade,
  family_id    uuid not null references public.families (id) on delete cascade,
  until        timestamptz not null,
  note         text not null default '',
  created_at   timestamptz not null default now()
);
alter table public.clinician_mfa_recovery enable row level security;
alter table public.clinician_mfa_review enable row level security;
revoke all on public.clinician_mfa_recovery, public.clinician_mfa_review from public, anon, authenticated;

-- ---------------------------------------------------------------- denetim
-- Bu kişi için ikinci adım zorunlu mu? Herkese açıksa kişiye özel kapatma sayılmaz (genel bir kaçış yolu olmasın).
create or replace function public.clinician_mfa_required(p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.feature_flags f where f.key = 'clinician_mfa' and f.enabled and f.rollout_pct = 100)
      or public.flag_on(p_user, 'clinician_mfa')
$$;
revoke execute on function public.clinician_mfa_required(uuid) from public, anon, authenticated;

-- Oturum klinik verisine geçebilir mi? İnceleme hesabı geçer, ama yalnız kendi deneme ailesini görür (clinic_link_visible).
create or replace function public.clinician_mfa_ok()
returns boolean language sql stable security definer set search_path = '' as $$
  select case
    when coalesce(auth.jwt() ->> 'aal', '') = 'aal2' then true
    when not public.clinician_mfa_required(auth.uid()) then true
    else exists (select 1 from public.clinician_mfa_review r where r.clinician_id = auth.uid() and r.until > now())
  end
$$;
create or replace function public.clinician_mfa_family_ok(p_family uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select case
    when coalesce(auth.jwt() ->> 'aal', '') = 'aal2' then true
    when not public.clinician_mfa_required(auth.uid()) then true
    else exists (select 1 from public.clinician_mfa_review r
                  where r.clinician_id = auth.uid() and r.until > now() and r.family_id = p_family)
  end
$$;
revoke execute on function public.clinician_mfa_ok(), public.clinician_mfa_family_ok(uuid) from public, anon;
grant execute on function public.clinician_mfa_ok() to authenticated;   -- satır kuralı (takvim beslemesi) çağırır; yalnız kendi oturumunu söyler

-- Uygulama girişten hemen sonra sorar. ok = false ise başka hiçbir klinik çağrısı yapmadan kurulum ya da kod ekranını açar.
create or replace function public.clinician_mfa_state()
returns json language sql stable security definer set search_path = '' as $$
  select json_build_object(
    'required', public.clinician_mfa_required(auth.uid()) and exists (select 1 from public.clinicians m where m.id = auth.uid()),
    'ok', public.clinician_mfa_ok(),
    'aal2', coalesce(auth.jwt() ->> 'aal', '') = 'aal2',
    'recovery_left', (select count(*) from public.clinician_mfa_recovery r where r.clinician_id = auth.uid() and r.used_at is null))
$$;
revoke execute on function public.clinician_mfa_state() from public, anon;
grant execute on function public.clinician_mfa_state() to authenticated;

-- ---------------------------------------------------------------- kapılar
-- Önceki tanım: migrations/20261105090000_workspaces.sql; yalnız ikinci adım satırı eklendi
create or replace function public.my_clinic_id()
returns uuid language plpgsql stable security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  h text;
  cid uuid;
begin
  if uid is null then return null; end if;
  if not public.clinician_mfa_ok() then return null; end if;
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
      and public.clinician_mfa_family_ok(l.family_id)
  ) and public.clinic_link_unlocked(p_link_id)
$$;

-- Takvim aboneliği belirteci gizli bir adrestir (seans saatleri, isteğe bağlı baş harf): o da ikinci adımdan sonra okunur
drop policy if exists "takvim beslemesi: ikinci adım" on public.clinic_calendar_feeds;
create policy "takvim beslemesi: ikinci adım" on public.clinic_calendar_feeds as restrictive for select to authenticated
  using ((select public.clinician_mfa_ok()));

-- Mercek bildirimlerinin uygulama içi metni danışan bilgisi taşıyabilir; Leikki ve Leikki Oyun bildirimleri bu kuralın dışındadır
drop policy if exists "bildirim: Mercek ikinci adım" on public.notifications;
create policy "bildirim: Mercek ikinci adım" on public.notifications as restrictive for select to authenticated
  using (app <> 'clinic' or (select public.clinician_mfa_ok()));

-- ---------------------------------------------------------------- kurtarma kodları
-- 8 yeni kod üretir, eskileri geçersiz kılar. Kodlar yalnız bu yanıtta görünür; sunucuda özeti durur.
create or replace function public.clinician_mfa_recovery_create()
returns text[] language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';   -- 32 harf ve rakam; I, O, 0, 1 yok
  codes text[] := '{}';
  b bytea;
  c text;
  k integer;
begin
  if uid is null or not exists (select 1 from public.clinicians where id = uid) then
    raise exception 'Önce giriş yapmalısın' using errcode = '42501';
  end if;
  if coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
    raise exception 'Önce doğrulama kodunu gir' using errcode = '42501', hint = 'mfa_required';
  end if;
  delete from public.clinician_mfa_recovery where clinician_id = uid;
  while cardinality(codes) < 8 loop
    b := decode(replace(gen_random_uuid()::text, '-', ''), 'hex');
    c := '';
    foreach k in array array[0, 1, 2, 3, 4, 5, 9, 10, 11, 12] loop   -- uuid'nin sabit bitli baytları (6, 8) kullanılmaz
      c := c || substr(alphabet, (get_byte(b, k) & 31) + 1, 1);
    end loop;
    insert into public.clinician_mfa_recovery (clinician_id, code_hash)
    values (uid, encode(sha256(convert_to(uid::text || ':' || c, 'UTF8')), 'hex')) on conflict do nothing;
    if found then codes := codes || (left(c, 5) || '-' || right(c, 5)); end if;
  end loop;
  return codes;
end $$;
revoke execute on function public.clinician_mfa_recovery_create() from public, anon;
grant execute on function public.clinician_mfa_recovery_create() to authenticated;

-- Doğrulama kayıtlarını ve o kişinin bütün oturumlarını kaldırır (iç işlev)
create or replace function public.clinician_mfa_clear(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if to_regclass('auth.mfa_factors') is not null then
    execute 'delete from auth.mfa_factors where user_id = $1' using p_user;
  end if;
  if to_regclass('auth.sessions') is not null then
    execute 'delete from auth.sessions where user_id = $1' using p_user;
  end if;
  delete from public.clinician_mfa_recovery where clinician_id = p_user;
end $$;
revoke execute on function public.clinician_mfa_clear(uuid) from public, anon, authenticated;

-- Şifresiyle girmiş uzman kurtarma kodunu yazar: eski doğrulama silinir, bütün cihazlardan çıkılır; yeniden girip yeni doğrulama kurar.
create or replace function public.clinician_mfa_recover(p_code text)
returns json language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  t json;
  h text;
begin
  if uid is null or not exists (select 1 from public.clinicians where id = uid) then
    raise exception 'Önce giriş yapmalısın' using errcode = '42501';
  end if;
  t := public.code_throttled();
  if t is not null then return t; end if;
  h := encode(sha256(convert_to(uid::text || ':' || upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')), 'UTF8')), 'hex');
  update public.clinician_mfa_recovery set used_at = now() where clinician_id = uid and code_hash = h and used_at is null;
  if not found then return public.code_failed('Kurtarma kodu geçersiz'); end if;
  delete from public.code_attempts where user_id = uid;
  perform public.clinician_mfa_clear(uid);
  return json_build_object('ok', true);
end $$;
revoke execute on function public.clinician_mfa_recover(text) from public, anon;
grant execute on function public.clinician_mfa_recover(text) to authenticated;

-- Panel: telefonunu ve kodlarını kaybeden uzman. Kimlik denetimi yönergesi sozlesme/uzman-guvenligi.md 4.
create or replace function public.admin_clinician_mfa_reset(p_user uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner', 'support']);
begin
  if not exists (select 1 from public.clinicians where id = p_user) then raise exception 'Uzman bulunamadı'; end if;
  if p_user = me then raise exception 'Kendi doğrulamanı buradan sıfırlayamazsın'; end if;
  if public.admin_role_of(p_user) is not null then raise exception 'Yönetici hesabının doğrulaması buradan sıfırlanamaz'; end if;
  perform public.admin_log(me, 'clinician.mfa_reset', 'user', p_user::text, p_reason);
  perform public.clinician_mfa_clear(p_user);
end $$;
revoke execute on function public.admin_clinician_mfa_reset(uuid, text) from public, anon;
grant execute on function public.admin_clinician_mfa_reset(uuid, text) to authenticated;

-- ---------------------------------------------------------------- mağaza inceleme hesabı (yalnız SQL Editor)
-- Uzman hesabı ikinci adımsız girer, ama yalnız verilen ebeveynin ailesini görür; süre en çok 60 gün.
create or replace function public.clinician_mfa_review_set(p_clinician_email text, p_parent_email text, p_days integer default 30, p_note text default 'App Review')
returns timestamptz language plpgsql security definer set search_path = '' as $$
declare
  c uuid;
  f uuid;
  u timestamptz;
begin
  if p_days is null or p_days not between 1 and 60 then raise exception 'Süre 1 ile 60 gün arasında olmalı'; end if;
  select m.id into c from public.clinicians m join auth.users x on x.id = m.id where lower(x.email) = lower(btrim(p_clinician_email));
  if c is null then raise exception 'Uzman hesabı bulunamadı'; end if;
  select p.family_id into f from public.profiles p join auth.users x on x.id = p.id where lower(x.email) = lower(btrim(p_parent_email));
  if f is null then raise exception 'Deneme ailesi bulunamadı'; end if;
  u := now() + make_interval(days => p_days);
  insert into public.clinician_mfa_review (clinician_id, family_id, until, note) values (c, f, u, coalesce(p_note, ''))
  on conflict (clinician_id) do update set family_id = excluded.family_id, until = excluded.until, note = excluded.note, created_at = now();
  return u;
end $$;
create or replace function public.clinician_mfa_review_off(p_clinician_email text)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  delete from public.clinician_mfa_review r using auth.users x where x.id = r.clinician_id and lower(x.email) = lower(btrim(p_clinician_email));
  return found;
end $$;
revoke execute on function public.clinician_mfa_review_set(text, text, integer, text), public.clinician_mfa_review_off(text) from public, anon, authenticated;

-- Hesap silme geri alınamaz: doğrulaması olan uzman kendi hesabını ikinci adımı geçmeden silemez (yalnız şifreyi ele geçiren silemesin).
-- Bayraktan bağımsız; doğrulaması olmayan, ebeveyn, panel ve SQL Editor etkilenmez. Silme işlevine dokunmaz, reddedince bütün işlem geri alınır.
create or replace function public.clinician_mfa_delete_guard()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v boolean := false;
begin
  if auth.uid() = old.id and coalesce(auth.jwt() ->> 'aal', '') <> 'aal2'
     and to_regclass('auth.mfa_factors') is not null and exists (select 1 from public.clinicians c where c.id = old.id) then
    execute 'select exists (select 1 from auth.mfa_factors where user_id = $1 and status::text = ''verified'')' into v using old.id;
    if v then raise exception 'Hesabı silmek için doğrulama kodunu gir' using errcode = '42501', hint = 'mfa_required'; end if;
  end if;
  return old;
end $$;
revoke execute on function public.clinician_mfa_delete_guard() from public, anon, authenticated;
drop trigger if exists clinician_mfa_delete_guard on auth.users;
create trigger clinician_mfa_delete_guard before delete on auth.users for each row execute function public.clinician_mfa_delete_guard();
-- Uzmanın tek üyesi olduğu klinik önce silinir ve uzman satırını da götürür; o yolda denetim burada yapılır.
drop trigger if exists clinician_mfa_delete_guard on public.clinicians;
create trigger clinician_mfa_delete_guard before delete on public.clinicians for each row execute function public.clinician_mfa_delete_guard();

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- Sonuç: kapalı gelir.
select f.key as bayrak, f.enabled as acik from public.feature_flags f where f.key = 'clinician_mfa';
