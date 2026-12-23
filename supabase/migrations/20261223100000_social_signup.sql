-- =====================================================================
-- Google (ve ileride Apple) ile kayıt ve giriş: sunucu tarafı (ÖNERİ, 23 Aralık 2026; kullanıcı isteği 23 Aralık 2026: "platformlara
-- (Moyo Ebeveyn ve Moyo Mercek) Continue with Google register & login seçeneklerini entegre edelim"). Tekrar çalıştırılabilir.
--   Sorun: kayıt tetikleyicisi, hesap türü yazmayan herkesi aile olarak açar. Google kaydında tür gelmez: Mercek'ten gelen uzman aile
--   hesabı olurdu; Moyo'da da Kullanım Koşulları görülmeden aile açılırdı.
--   Çözüm: Google / Apple ile oluşan kullanıcıda tetikleyici hiçbir hesap açmaz ("yarım kayıt"). Uygulama adı ve onayı aldıktan sonra
--   parent_signup_complete ya da clinician_signup_complete çağırır. Kişi vazgeçerse signup_cancel yarım kaydı siler.
--   Bir kişi ya ebeveyn ya uzmandır; iki tamamlama işlevi aynı auth.users satırını kilitler, ikisi birden açılamaz.
--   Daha önce e-postayla açılmış hesap: Supabase doğrulanmış aynı e-postayı aynı kullanıcıya bağlar; tetikleyici çalışmaz, hesap türü değişmez.
-- Önkoşul (canlıda): migrations/20261105090000_workspaces.sql.
-- Sözleşme: sozlesme/akislar.md 33, veritabani.md 54. Test: test_social_signup.sql.
-- Sıra: bu dosya, Supabase'de Google sağlayıcısı AÇILMADAN ÖNCE çalıştırılır.
-- =====================================================================

do $$ begin
  if to_regprocedure('public.clinic_invite_claim_for(text, uuid, uuid)') is null or to_regclass('public.clinic_members') is null then
    raise exception 'Önce migrations/20261105090000_workspaces.sql çalıştırılmalı';
  end if;
end $$;

-- Hesap Google / Apple ile mi açıldı? Yalnız sunucunun yazdığı raw_app_meta_data'ya bakılır (kullanıcı değiştiremez).
create or replace function public.is_social_signup(p_app_meta jsonb)
returns boolean language sql immutable set search_path = '' as $$
  select coalesce(p_app_meta ->> 'provider', '') in ('google', 'apple')
$$;
revoke execute on function public.is_social_signup(jsonb) from public, anon, authenticated;

-- Kayıt tetikleyicisi (önceki tanım: migrations/20261105090000_workspaces.sql; yalnız Google / Apple satırı eklendi)
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  fid uuid;
  cid uuid;
  inv public.clinic_invites%rowtype;
  meta jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  nm text := left(coalesce(trim(meta ->> 'name'), ''), 80);
  cname text := nullif(trim(meta ->> 'clinic_name'), '');
  solo boolean;
begin
  if coalesce(new.is_anonymous, false) then
    return new;
  end if;
  -- Google / Apple: tür ve onay ekranda alınır, hesabı *_signup_complete açar
  if public.is_social_signup(new.raw_app_meta_data) then
    return new;
  end if;
  if meta ->> 'account' = 'clinician' then
    if nullif(trim(meta ->> 'team_code'), '') is not null then
      -- eski uygulama sürümü: ekip koduyla kayıt (yeni ClinicApp göstermez)
      select * into inv from public.clinic_invites
        where code = upper(trim(meta ->> 'team_code')) and kind = 'clinician'
          and used_at is null and expires_at > now()
        for update;
      if not found then
        raise exception 'Ekip kodu geçersiz ya da süresi dolmuş';
      end if;
      perform 1 from public.clinics where id = inv.clinic_id for update;
      if (select count(*) from public.clinic_members where clinic_id = inv.clinic_id and status = 'active')
         >= (select seat_limit from public.clinics where id = inv.clinic_id) then
        raise exception 'Kliniğin uzman koltuğu dolu';
      end if;
      cid := inv.clinic_id;
      update public.clinic_invites set used_at = now(), used_by = new.id where code = inv.code;
      insert into public.clinicians (id, clinic_id, name, title, role)
      values (new.id, cid, nm, left(coalesce(trim(meta ->> 'title'), ''), 80), 'member');
      insert into public.clinic_members (clinic_id, clinician_id, role, invited_by)
      values (cid, new.id, 'member', inv.clinician_id)
      on conflict (clinic_id, clinician_id) do update set invited_by = excluded.invited_by;
    else
      solo := coalesce(meta ->> 'practice', '') <> 'clinic'
              and (meta ->> 'practice' = 'solo' or cname is null or lower(cname) = lower(nm));
      insert into public.clinics (name, created_by)
      values (left(coalesce(cname, nullif(nm, ''), 'Kliniğim'), 120), new.id)
      returning id into cid;
      insert into public.clinicians (id, clinic_id, name, title, role)
      values (new.id, cid, nm, left(coalesce(trim(meta ->> 'title'), ''), 80), 'owner');
      if solo then update public.clinics set personal_of = new.id where id = cid; end if;
      insert into public.clinic_members (clinic_id, clinician_id, role)
      values (cid, new.id, 'owner') on conflict (clinic_id, clinician_id) do nothing;
    end if;
    return new;
  end if;
  insert into public.families (created_by) values (new.id) returning id into fid;
  insert into public.profiles (id, family_id, nickname, name, avatar)
  values (
    new.id,
    fid,
    coalesce(nullif(trim(meta ->> 'nickname'), ''), 'Ben'),
    coalesce(trim(meta ->> 'name'), ''),
    coalesce(nullif(meta ->> 'avatar', ''), 'erkek')
  );
  -- Uzman daveti (bağlantı anahtarı ya da kod); hata kaydı engellemez
  begin
    inv := public.clinic_family_invite_find(meta ->> 'clinic_invite');
    if inv.code is not null and inv.claimed_at is null and inv.used_at is null and inv.revoked_at is null and inv.expires_at > now() then
      perform public.clinic_invite_claim_for(inv.code, fid, new.id);
    end if;
  exception when others then null;
  end;
  return new;
end $$;
revoke execute on function public.handle_new_user() from public, anon, authenticated;

-- Oturumdaki hesabın türü: 'parent' | 'clinician' | 'none' (yarım kayıt). Yalnız kendi hesabını söyler.
create or replace function public.account_kind()
returns text language sql stable security definer set search_path = '' as $$
  select case
    when exists (select 1 from public.clinicians where id = auth.uid()) then 'clinician'
    when exists (select 1 from public.profiles where id = auth.uid()) then 'parent'
    else 'none' end
$$;
revoke execute on function public.account_kind() from public, anon;
grant execute on function public.account_kind() to authenticated;

-- Yarım kaydı kilitle; Google / Apple dışındaki hesaplar bu yoldan tamamlanamaz (iki tamamlama işlevinin ve vazgeçmenin ortak kapısı)
create or replace function public.social_signup_lock(p_uid uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  u record;
begin
  if p_uid is null then
    raise exception 'Önce giriş yapmalısın' using errcode = '42501';
  end if;
  select is_anonymous, raw_app_meta_data into u from auth.users where id = p_uid for update;
  if not found or coalesce(u.is_anonymous, false) or not public.is_social_signup(u.raw_app_meta_data) then
    raise exception 'Bu hesap bu yoldan tamamlanamaz' using errcode = '42501', hint = 'not_social_signup';
  end if;
end $$;
revoke execute on function public.social_signup_lock(uuid) from public, anon, authenticated;

-- Moyo: aile hesabını aç. İkinci çağrı zarar vermez (var olan hesap değişmez).
create or replace function public.parent_signup_complete(p_name text, p_clinic_invite text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  nm text := left(trim(coalesce(p_name, '')), 80);
  fid uuid;
  inv public.clinic_invites%rowtype;
begin
  perform public.social_signup_lock(uid);
  if exists (select 1 from public.clinicians where id = uid) then
    raise exception 'Bu e-posta bir uzman hesabında kullanılıyor' using errcode = 'P0001', hint = 'clinician_account';
  end if;
  if exists (select 1 from public.profiles where id = uid) then return; end if;
  if nm = '' then
    raise exception 'Adını yaz' using errcode = 'P0001', hint = 'name_required';
  end if;
  insert into public.families (created_by) values (uid) returning id into fid;
  insert into public.profiles (id, family_id, nickname, name, avatar) values (uid, fid, 'Ben', nm, 'erkek');
  update auth.users set raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb) || jsonb_build_object('account', 'parent', 'name', nm)
   where id = uid;
  -- Uzman daveti: önce elindeki kod / bağlantı; yoksa doğrulanmış e-postasına yazılmış davet (akislar.md 10 adım 5 ve 5a). Hata kaydı engellemez.
  begin
    inv := public.clinic_family_invite_find(p_clinic_invite);
    if inv.code is null then
      select i.* into inv from public.clinic_invites i join auth.users u on u.id = uid
       where i.kind = 'family' and u.email_confirmed_at is not null and lower(i.parent_email) = lower(u.email)
         and i.claimed_at is null and i.used_at is null and i.revoked_at is null and i.expires_at > now()
       order by i.created_at desc limit 1;
    end if;
    if inv.code is not null and inv.claimed_at is null and inv.used_at is null and inv.revoked_at is null and inv.expires_at > now() then
      perform public.clinic_invite_claim_for(inv.code, fid, uid);
    end if;
  exception when others then null;
  end;
end $$;
revoke execute on function public.parent_signup_complete(text, text) from public, anon;
grant execute on function public.parent_signup_complete(text, text) to authenticated;

-- Moyo Mercek: uzman hesabını aç. p_practice 'solo' | 'clinic' (kayıttaki meta ile aynı anlam). İkinci çağrı zarar vermez.
create or replace function public.clinician_signup_complete(p_name text, p_title text default '', p_practice text default 'solo', p_clinic_name text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  nm text := left(trim(coalesce(p_name, '')), 80);
  ttl text := left(trim(coalesce(p_title, '')), 80);
  cname text := nullif(trim(coalesce(p_clinic_name, '')), '');
  cid uuid;
begin
  perform public.social_signup_lock(uid);
  if exists (select 1 from public.profiles where id = uid) then
    raise exception 'Bu e-posta bir ebeveyn hesabında kullanılıyor' using errcode = 'P0001', hint = 'parent_account';
  end if;
  if exists (select 1 from public.clinicians where id = uid) then return; end if;
  if nm = '' then
    raise exception 'Adını yaz' using errcode = 'P0001', hint = 'name_required';
  end if;
  if coalesce(p_practice, '') not in ('solo', 'clinic') then
    raise exception 'Çalışma biçimini seç' using errcode = 'P0001', hint = 'practice_required';
  end if;
  insert into public.clinics (name, created_by)
  values (left(case when p_practice = 'solo' then nm else coalesce(cname, nm) end, 120), uid) returning id into cid;
  insert into public.clinicians (id, clinic_id, name, title, role) values (uid, cid, nm, ttl, 'owner');
  if p_practice = 'solo' then update public.clinics set personal_of = uid where id = cid; end if;
  insert into public.clinic_members (clinic_id, clinician_id, role) values (cid, uid, 'owner')
  on conflict (clinic_id, clinician_id) do nothing;
  update auth.users set raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb)
     || jsonb_build_object('account', 'clinician', 'name', nm, 'title', ttl, 'practice', p_practice)
   where id = uid;
end $$;
revoke execute on function public.clinician_signup_complete(text, text, text, text) from public, anon;
grant execute on function public.clinician_signup_complete(text, text, text, text) to authenticated;

-- Vazgeç: yalnız ailesi de kliniği de olmayan yarım Google / Apple kaydını siler. true = silindi.
create or replace function public.signup_cancel()
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  perform public.social_signup_lock(uid);
  if exists (select 1 from public.profiles where id = uid) or exists (select 1 from public.clinicians where id = uid) then
    return false;
  end if;
  delete from auth.users where id = uid;
  return true;
end $$;
revoke execute on function public.signup_cancel() from public, anon;
grant execute on function public.signup_cancel() to authenticated;
