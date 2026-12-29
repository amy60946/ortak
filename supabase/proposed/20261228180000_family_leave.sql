-- =====================================================================
-- Ebeveyn aileden kendisi ayrılır (ÖNERİ, 28 Aralık 2026). Tekrar çalıştırılabilir.
--   Oguz 28 Aralık 2026: "App içinde kullanıcı kendi yapabilsin/çıkabilsin". Destek ekibi ve öteki ebeveyni çıkarma YOK.
--   Ayrılan: hesabı açık kalır, kendi yeni ve boş ailesine geçer; eski ailenin çocuklarına, kayıtlarına, dosyalarına, bildirimlerine erişimi o an biter.
--   Kalan aile: hiçbir çocuk kaydı silinmez; ayrılanın yazdıkları, çocuğun oyunu ve uzman paylaşımı aynen sürer.
--   Tek ebeveyn ayrılamaz (çocuklar ebeveynsiz kalmasın): hint = last_parent.
--   En sonda: hata kaydının ekran listesine Leikki'nin iki yeni ekranı eklenir (app_error_screens).
--   Sözleşme: sozlesme/aileden-ayrilma.md. Test: test_family_leave.sql.
-- Önkoşul: profiles, families, invite_codes, notify_parents (canlıda). İki adımlı doğrulama önerisinden bağımsızdır; o varsa kendiliğinden uyar.
-- =====================================================================

-- Tanışma yanıtları kişiyle taşınabilsin: koruyucu (önceki tanım 20261224200000_intake_consent.sql) aile değişimini hep geri alıyordu,
-- ayrılanın yanıtları eski ailede kalıyor ve orada okunuyordu (29 Aralık 2026)
create or replace function public.intake_answers_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v jsonb;
  who uuid := case when tg_op = 'INSERT' then auth.uid() else old.user_id end;
  kid uuid := case when tg_op = 'INSERT' then new.child_id else old.child_id end;
begin
  if tg_op = 'UPDATE' then new.question_key := old.question_key; end if;
  -- Kaldırılan sağlık soruları: satır yazılmaz, hata da verilmez
  if new.question_key in ('child_diagnosis', 'child_medication') then return null; end if;
  new.consent_version := null;
  if public.intake_sensitive(new.question_key) then
    -- Geri alma ile aynı anda gelen yanıt silmeden sonra yazılıp kalmasın
    perform pg_advisory_xact_lock_shared(hashtextextended('intake_consent:' || coalesce(who::text, '') || ':' || coalesce(kid::text, ''), 0));
    new.consent_version := public.intake_consent_version(who, kid);
    if new.consent_version is null and public.flag_on(who, 'intake_sensitive_consent') then return null; end if;
  end if;
  if tg_op = 'INSERT' then
    new.user_id := auth.uid();
    new.family_id := public.my_family_id();
    new.created_at := now();
  else
    new.user_id := old.user_id;
    -- Aile yalnız kişinin kendi güncel ailesine, yalnız çocuğa bağlı olmayan yanıtta değişir (family_leave, join_family)
    if new.family_id is distinct from old.family_id and (old.child_id is not null
       or new.family_id is distinct from (select p.family_id from public.profiles p where p.id = old.user_id)) then
      new.family_id := old.family_id;
    end if;
    new.child_id := old.child_id;
    new.created_at := old.created_at;
  end if;
  if new.user_id is null or new.family_id is null then
    raise exception 'Önce ebeveyn olarak giriş yapmalısın' using errcode = '42501';
  end if;
  if new.child_id is not null and not exists (
    select 1 from public.children c where c.id = new.child_id and c.family_id = new.family_id) then
    raise exception 'Çocuk bulunamadı';
  end if;
  for v in select * from jsonb_array_elements(new.answer) loop
    if jsonb_typeof(v) <> 'string' or (v #>> '{}') !~ '^[a-z0-9_]{1,40}$' then
      raise exception 'Geçersiz yanıt';
    end if;
  end loop;
  new.updated_at := now();
  return new;
end $$;
revoke execute on function public.intake_answers_guard() from public, anon, authenticated;

create or replace function public.family_leave()
returns json language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  fid uuid := public.my_family_id();
  yeni uuid;
  ad text;
begin
  if fid is null then
    if exists (select 1 from public.profiles where id = uid) then   -- profil var, aile kapısı kapalı: iki adımlı doğrulama geçilmemiş
      raise exception 'Önce doğrulama kodunu gir' using errcode = '42501', hint = 'mfa_required';
    end if;
    raise exception 'Önce ebeveyn olarak giriş yapmalısın' using errcode = '42501';
  end if;
  -- İki ebeveyn aynı anda ayrılırsa ikincisi burada bekler, sonra aşağıda tek kaldığı görülür
  perform 1 from public.families where id = fid for update;
  select nullif(btrim(nickname), '') into ad from public.profiles where id = uid and family_id = fid for update;
  if not found then raise exception 'Bu ailede değilsin' using errcode = '42501'; end if;
  if not exists (select 1 from public.profiles where family_id = fid and id <> uid) then
    raise exception 'Ailedeki tek ebeveyn sensin, bu yüzden ayrılamazsın.' using errcode = 'P0001', hint = 'last_parent';
  end if;

  insert into public.families (created_by) values (uid) returning id into yeni;
  update public.profiles set family_id = yeni, invited_by = null, setup_completed_at = null where id = uid;

  -- Eski ailede geriye erişim yolu kalmasın: kullanılmamış bütün kodlar (öteki ebeveyn ve çocuk cihazı) kapanır
  update public.invite_codes set expires_at = now() where family_id = fid and used_at is null and expires_at > now();
  update public.support_access set closed_at = now() where family_id = fid and parent_id = uid and closed_at is null;
  delete from public.notifications where user_id = uid and family_id = fid;

  -- Ona verilmiş rutinler ve eğitimler: kayıt ailede kalır, kişi bağı kalkar (hesap silmedeki gibi)
  delete from public.parent_assignments where user_id = uid and family_id = fid;
  update public.parent_trainings set parent_id = null where family_id = fid and parent_id = uid;

  -- Kendi ders ilerlemesi ve taşları onunla gider
  update public.parent_lesson_progress set family_id = yeni, assignment_id = null where user_id = uid and family_id = fid;
  update public.parent_lesson_practice set family_id = yeni where user_id = uid and family_id = fid;
  update public.parent_stone_ledger set family_id = yeni where user_id = uid and family_id = fid;

  -- Çocuğa bağlı olmayan tanışma yanıtları kişinindir; çocuk hakkındakiler ailede kalır
  update public.intake_answers set family_id = yeni where user_id = uid and family_id = fid and child_id is null;

  -- Aileyi kuran ayrıldıysa kuruculuk en eski ebeveyne geçer
  update public.families f set created_by = (select p.id from public.profiles p where p.family_id = fid order by p.created_at, p.id limit 1)
   where f.id = fid and f.created_by = uid;

  perform public.notify_parents(fid, 'parent_left', coalesce(ad, 'Bir ebeveyn') || ' aileden ayrıldı',
    'Çocuk kayıtları ve varsa uzman paylaşımı sende sürüyor.', jsonb_build_object('profile_id', uid));
  insert into public.app_events (user_id, app, event) values (uid, 'parent', 'family.left');
  return json_build_object('family_id', yeni);
end $$;
revoke execute on function public.family_leave() from public, anon;
grant execute on function public.family_leave() to authenticated;


-- Davetle katılma: aile kilidi 20261228100000_family_actions_safe.sql ile aynı; ek olarak kişisel kayıtlar yeni aileye taşınır (29 Aralık 2026 incelemesi)
CREATE OR REPLACE FUNCTION public.join_family(p_code text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  uid uuid := auth.uid();
  inv public.invite_codes%rowtype;
  old_fid uuid;
  t json;
begin
  if uid is null or not exists (select 1 from public.profiles where id = uid) then
    raise exception 'Önce giriş yapmalısın' using errcode = '42501';
  end if;
  t := public.code_throttled();
  if t is not null then return t; end if;

  select * into inv from public.invite_codes
    where code = upper(trim(p_code)) and kind = 'parent'
    for update;
  if not found then return public.code_rejected('not_found'); end if;
  if public.code_problem(inv.used_at, inv.expires_at) is not null then
    return public.code_rejected(public.code_problem(inv.used_at, inv.expires_at));
  end if;

  select family_id into old_fid from public.profiles where id = uid for update;
  perform 1 from public.families where id = old_fid for update;   -- son kalan ebeveyn denetimi sırayla yapılır
  if old_fid = inv.family_id then
    raise exception 'Zaten bu ailedesin';
  end if;
  if old_fid is not null
     and not exists (select 1 from public.profiles where family_id = old_fid and id <> uid)
     and (exists (select 1 from public.children where family_id = old_fid)
          or exists (select 1 from public.tasks where family_id = old_fid)) then
    raise exception 'Kendi hesabında kayıtlı çocuk ya da rutin var; katılırsan silinir. Önce onları sil ya da başka bir e-postayla katıl.';
  end if;

  update public.profiles set family_id = inv.family_id, invited_by = inv.created_by where id = uid;
  update public.invite_codes set used_at = now(), used_by = uid where code = inv.code;
  -- Kişisel kayıtlar kişiyle gider (family_leave ile aynı dört tablo): eski aile aşağıda silinince ders, taş ve tanışma yanıtları kaybolmasın
  update public.parent_lesson_progress set family_id = inv.family_id, assignment_id = null where user_id = uid and family_id = old_fid;
  update public.parent_lesson_practice set family_id = inv.family_id where user_id = uid and family_id = old_fid;
  update public.parent_stone_ledger set family_id = inv.family_id where user_id = uid and family_id = old_fid;
  update public.intake_answers set family_id = inv.family_id where user_id = uid and family_id = old_fid and child_id is null;
  if old_fid is not null and not exists (select 1 from public.profiles where family_id = old_fid) then
    delete from public.families where id = old_fid;
  end if;
  return json_build_object('family_id', inv.family_id);
end $function$;
revoke execute on function public.join_family(text) from public, anon;
grant execute on function public.join_family(text) to authenticated;

-- ---------------------------------------------------------------- hesap silme: aynı aile kilidi
-- Bir ebeveyn ayrılırken öteki hesabını silerse (ya da ikisi birden silerse) çocuklar ebeveynsiz kalıyordu: iki işlem de ötekini "hâlâ ailede" görür.
-- Önceki tanım: migrations/20261105090000_workspaces.sql; yalnız kilit satırı eklendi.
create or replace function public.account_delete_of(p_uid uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  fid uuid;
  r record;
  heir uuid;
  sole uuid[] := '{}';
begin
  select family_id into fid from public.profiles where id = p_uid;
  perform 1 from public.families where id = fid for update;   -- aileden ayrılma ya da öteki ebeveynin silmesiyle aynı anda çalışmasın
  -- Aynı klinikteki iki uzman aynı anda silinirse klinik sahipsiz kalmasın (20261228100000_family_actions_safe.sql ile aynı satır)
  perform 1 from public.clinics c where c.id in (select x.clinic_id from public.clinic_members x where x.clinician_id = p_uid and x.status = 'active') order by c.id for update;
  if fid is not null and not exists (select 1 from public.profiles where family_id = fid and id <> p_uid) then
    delete from public.families where id = fid;
  end if;
  if exists (select 1 from public.clinicians where id = p_uid) then
    for r in select x.clinic_id, x.role from public.clinic_members x where x.clinician_id = p_uid and x.status = 'active' loop
      select y.clinician_id into heir from public.clinic_members y
       where y.clinic_id = r.clinic_id and y.status = 'active' and y.clinician_id <> p_uid
       order by (y.role <> 'owner'), y.joined_at limit 1;
      if heir is null then
        sole := sole || r.clinic_id;
      elsif r.role = 'owner' then
        update public.clinic_members set role = 'owner' where clinic_id = r.clinic_id and clinician_id = heir;
        update public.clinicians set role = 'owner' where id = heir and clinic_id = r.clinic_id;
        update public.clinic_links set clinician_id = heir where clinic_id = r.clinic_id and clinician_id = p_uid;
      else
        update public.clinic_links set clinician_id = null where clinic_id = r.clinic_id and clinician_id = p_uid;
      end if;
    end loop;
    -- kimsenin varsayılan alanı silinecek alanda kalmasın (başka uzmanın satırı silinmesin)
    update public.clinicians m set clinic_id = public.clinician_personal_workspace_for(m.id), role = 'owner'
     where m.id <> p_uid and m.clinic_id = any (sole);
    delete from public.clinics where id = any (sole) or personal_of = p_uid;
  end if;
  delete from auth.users where id = p_uid;
end $$;
revoke execute on function public.account_delete_of(uuid) from public, anon, authenticated;

-- Uygulama hata kaydının ekran listesi: Leikki'nin iki yeni ekranı (LeaveFamily, Security)
-- Önceki tanım: migrations/20261225160000_app_errors.sql; başka değişiklik yok
create or replace function public.app_error_screens(p_app text)
returns text[] language sql immutable set search_path = '' as $$
  select case p_app
    when 'parent' then array['Abc', 'Aile', 'Ben', 'CarePlan', 'Chat', 'Clinician', 'CreateTask', 'DeleteAccount', 'DeviceSetup', 'ExpertAsk',
      'ExpertCode', 'FinishSignUp', 'Forgot', 'Gelisim', 'GiftShop', 'GuestPass', 'Incident', 'Intake', 'Invite', 'Kvkk', 'LeaveFamily', 'LegalDocs', 'LegalText',
      'LegalUpdate', 'Lesson', 'Login', 'Maceralar', 'NotificationSettings', 'Notifications', 'PasswordChange', 'Report', 'Review', 'Rewards',
      'Routine', 'RoutineChart', 'Security', 'Setup', 'SignUp', 'Stones', 'Tabs', 'TaskDetails', 'Training', 'TrainingPlayer', 'TrainingTask', 'TrainingTodo',
      'Uzmanim', 'Welcome']
    when 'clinic' then array['auth', 'onboarding', 'clients', 'calendar', 'library', 'settings', 'membership', 'sample', 'notifications', 'invite',
      'verification', 'client_training', 'client_behaviors', 'client_summary', 'client_routine', 'client_goals', 'client_sessions', 'client_notes',
      'client_suggestions', 'client_report', 'client_details']
    else array[]::text[] end
$$;
revoke execute on function public.app_error_screens(text) from public, anon, authenticated;

notify pgrst, 'reload schema';

select to_regprocedure('public.family_leave()') is not null as hazir;
