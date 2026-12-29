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

-- Ayrılan ebeveynin geride bıraktığı aile: kalan ebeveyn varken ayrılma (family_leave) ve kodla başka aileye geçme (join_family)
-- aynı temizliği yapar. Çağıran, aile satırını kilitlemiş ve kişinin profilini yeni aileye geçirmiş olmalı.
create or replace function public.family_left_behind(p_family uuid, p_user uuid, p_name text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  -- Eski ailede geriye erişim yolu kalmasın: kullanılmamış bütün kodlar (öteki ebeveyn ve çocuk cihazı) kapanır
  update public.invite_codes set expires_at = now() where family_id = p_family and used_at is null and expires_at > now();
  update public.support_access set closed_at = now() where family_id = p_family and parent_id = p_user and closed_at is null;
  delete from public.notifications where user_id = p_user and family_id = p_family;

  -- Ona verilmiş rutinler ve eğitimler: kayıt ailede kalır, kişi bağı kalkar (hesap silmedeki gibi)
  delete from public.parent_assignments where user_id = p_user and family_id = p_family;
  update public.parent_trainings set parent_id = null where family_id = p_family and parent_id = p_user;

  -- Aileyi kuran ayrıldıysa kuruculuk en eski ebeveyne geçer
  update public.families f set created_by = (select p.id from public.profiles p where p.family_id = p_family order by p.created_at, p.id limit 1)
   where f.id = p_family and f.created_by = p_user;

  perform public.notify_parents(p_family, 'parent_left', coalesce(p_name, 'Bir ebeveyn') || ' aileden ayrıldı',
    'Çocuk kayıtları ve varsa uzman paylaşımı sende sürüyor.', jsonb_build_object('profile_id', p_user));
end $$;
revoke execute on function public.family_left_behind(uuid, uuid, text) from public, anon, authenticated;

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

  perform public.family_left_behind(fid, uid, ad);

  -- Kendi ders ilerlemesi ve taşları onunla gider
  update public.parent_lesson_progress set family_id = yeni, assignment_id = null where user_id = uid and family_id = fid;
  update public.parent_lesson_practice set family_id = yeni where user_id = uid and family_id = fid;
  update public.parent_stone_ledger set family_id = yeni where user_id = uid and family_id = fid;

  -- Çocuğa bağlı olmayan tanışma yanıtları kişinindir; çocuk hakkındakiler ailede kalır
  update public.intake_answers set family_id = yeni where user_id = uid and family_id = fid and child_id is null;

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
  ad text;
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

  select family_id, nullif(btrim(nickname), '') into old_fid, ad from public.profiles where id = uid for update;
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
  if old_fid is not null then
    if exists (select 1 from public.profiles where family_id = old_fid) then
      perform public.family_left_behind(old_fid, uid, ad);   -- öteki ebeveyn kaldı: ayrılmayla aynı (açık kodlar kapanır, kuruculuk geçer, haber gider)
    else
      delete from public.families where id = old_fid;
    end if;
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


-- Kod üretme ile ayrılma aynı anda: gövde 20261022100000_codes_15min.sql ile aynı, yalnız aile kilidi ve yeniden denetim eklendi
CREATE OR REPLACE FUNCTION public.create_invite_code(p_kind text DEFAULT 'parent'::text, p_child_id uuid DEFAULT NULL::uuid) RETURNS TABLE(code text, expires_at timestamp with time zone)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
#variable_conflict use_column
declare
  fid uuid := public.my_family_id();
  new_code text;
  exp timestamptz := now() + interval '15 minutes';
begin
  if fid is null then
    raise exception 'Önce giriş yapmalısın' using errcode = '42501';
  end if;
  -- Aynı anda aileden ayrılıyorsa ayrılmanın bitmesi beklenir; kapatma adımından sonra eski aileye açık kod yazılmaz
  perform 1 from public.families where id = fid for share;
  if public.my_family_id() is distinct from fid then raise exception 'Ailen değişti, sayfayı yenile' using errcode = '42501'; end if;
  if p_kind not in ('parent', 'child') then
    raise exception 'Geçersiz kod türü';
  end if;
  if p_kind = 'child' then
    if p_child_id is null or not exists (
      select 1 from public.children c where c.id = p_child_id and c.family_id = fid
    ) then
      raise exception 'Çocuk bulunamadı';
    end if;
    -- Aynı çocuğun kullanılmamış eski kodlarının süresi biter (kullanılırsa "süresi doldu" denir)
    update public.invite_codes i set expires_at = now()
      where i.child_id = p_child_id and i.used_at is null and i.expires_at > now();
  else
    p_child_id := null;
  end if;
  delete from public.invite_codes i
    where i.family_id = fid and i.used_at is null and i.expires_at < now() - interval '1 day';
  loop
    new_code := public.random_code();
    exit when not exists (select 1 from public.invite_codes ic where ic.code = new_code)
          and not exists (select 1 from public.clinic_invites ci where ci.code = new_code);
  end loop;
  insert into public.invite_codes (code, family_id, kind, child_id, created_by, expires_at)
  values (new_code, fid, p_kind, p_child_id, auth.uid(), exp);
  return query select new_code, exp;
end $$;

-- Veri dökümü: ayrılan ebeveynin dosyasında eski ailenin kaydı olmaz (sozlesme/aileden-ayrilma.md). Gövde canlıdakiyle aynı;
-- kişiye göre süzülen ebeveyn rutini, eğitim, davranış olayı ve destek düzeltmesi artık bulunduğu aileyle de süzülür.
CREATE OR REPLACE FUNCTION public.data_export_of(p_user uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $_$
declare
  u record;
  fam uuid;
  kids uuid[];
  cl record;
  out jsonb;
  v_sec jsonb;
  v_n bigint;
begin
  select id, email, created_at, last_sign_in_at, email_confirmed_at, is_anonymous into u from auth.users where id = p_user;
  if not found or u.is_anonymous then raise exception 'Hesap bulunamadı'; end if;

  out := jsonb_build_object(
    'bicim', 'veri-disa-aktarma-v1',
    'olusturulma', now(),
    'aciklama', 'Hesabına ve velisi olduğun çocuklara ait kayıtların dökümüdür. Diğer ebeveynin yazdıkları ayıklanmış, '
             || 'yalnız sayıları yazılmıştır. Fotoğraf ve ses dosyaları "dosyalar" listesindedir. Sorular için KVKK başvuru '
             || 'yolunu kullanabilirsin.',
    'hesap', jsonb_build_object('id', u.id, 'eposta', u.email, 'kayit', u.created_at,
                                'eposta_dogrulama', u.email_confirmed_at, 'son_giris', u.last_sign_in_at));

  -- Ebeveyn: profil, aile, çocuklar ve aile kayıtları
  select family_id into fam from public.profiles where id = p_user;
  if fam is not null then
    select coalesce(array_agg(id), '{}') into kids from public.children where family_id = fam;
    out := out || jsonb_build_object(
      'profil', (select to_jsonb(p) - 'family_id' from public.profiles p where p.id = p_user),
      'aile', (select jsonb_build_object('id', f.id, 'ad', f.name, 'olusturulma', f.created_at, 'deneme_baslangici', f.trial_started_at,
                                         'diger_ebeveyn_sayisi', (select count(*) from public.profiles x where x.family_id = fam and x.id <> p_user))
                 from public.families f where f.id = fam),
      'abonelik', (select to_jsonb(s) - 'family_id' - 'store_transaction_id' from public.family_subscriptions s where s.family_id = fam),
      'cocuklar', coalesce((select jsonb_agg(to_jsonb(c) - 'family_id' - 'user_id' || jsonb_build_object('oyun_cihazi_bagli', c.user_id is not null)
                                             order by c.created_at) from public.children c where c.family_id = fam), '[]'),
      'gorevler', coalesce((select jsonb_agg(to_jsonb(t) - 'family_id'
                                             || jsonb_build_object('atamalar', coalesce((select jsonb_agg(to_jsonb(a) - 'family_id' - 'task_id')
                                                                                          from public.task_assignments a where a.task_id = t.id), '[]'))
                                             order by t.created_at) from public.tasks t where t.family_id = fam), '[]'),
      'tamamlamalar', coalesce((select jsonb_agg(case when c.reviewed_by is not null and c.reviewed_by <> p_user
                                                      then to_jsonb(c) - 'family_id' - 'parent_note' - 'decline_reason'
                                                      else to_jsonb(c) - 'family_id' end order by c.date, c.created_at)
                                  from public.completions c where c.family_id = fam), '[]'),
      'oduller', coalesce((select jsonb_agg(to_jsonb(r) - 'family_id' order by r.created_at) from public.rewards r where r.family_id = fam), '[]'),
      'odul_istekleri', coalesce((select jsonb_agg(to_jsonb(r) - 'family_id' order by r.created_at) from public.reward_requests r where r.family_id = fam), '[]'),
      'coin_defteri', coalesce((select jsonb_agg(to_jsonb(l) - 'family_id' order by l.created_at) from public.coin_ledger l where l.family_id = fam), '[]'),
      'gunes_tasi_defteri', coalesce((select jsonb_agg(case when l.created_by is not null and l.created_by <> p_user
                                                            then to_jsonb(l) - 'family_id' - 'note' else to_jsonb(l) - 'family_id' end
                                                       order by l.created_at) from public.sun_stone_ledger l where l.family_id = fam), '[]'),
      'haftalik_hedefler', coalesce((select jsonb_agg(to_jsonb(w) - 'family_id' order by w.week_start) from public.weekly_goal_claims w where w.family_id = fam), '[]'),
      'oyun_kayitlari', coalesce((select jsonb_agg(jsonb_build_object('child_id', g.child_id, 'guncelleme', g.updated_at, 'veri', g.data))
                                    from public.game_saves g where g.family_id = fam), '[]'),
      'mesajlar', coalesce((select jsonb_agg(to_jsonb(m) - 'family_id' order by m.created_at) from public.messages m
                             where m.family_id = fam and (m.sender = 'child' or m.sender_id = p_user)), '[]'),
      'davranis_kayitlari', coalesce((select jsonb_agg(to_jsonb(e) - 'family_id' order by e.occurred_at) from public.abc_events e
                                       where e.family_id = fam and (e.created_by is null or e.created_by = p_user)), '[]'),
      'ev_programi_kayitlari', coalesce((select jsonb_agg(to_jsonb(l) - 'family_id' order by l.day) from public.care_module_logs l
                                          where l.family_id = fam and (l.created_by is null or l.created_by = p_user)), '[]'),
      'uzman_paylasimlari', coalesce((select jsonb_agg(jsonb_build_object('child_id', k.child_id, 'klinik', cl2.name, 'durum', k.status,
                                                                         'riza_surumu', k.consent_version, 'riza_zamani', k.consent_at,
                                                                         'geri_alinma', k.revoked_at, 'olusturulma', k.created_at) order by k.created_at)
                                         from public.clinic_links k left join public.clinics cl2 on cl2.id = k.clinic_id
                                        where k.family_id = fam), '[]'),
      'ayiklanan', jsonb_build_object(
        'diger_ebeveynin_mesajlari', (select count(*) from public.messages m where m.family_id = fam and m.sender <> 'child' and m.sender_id is distinct from p_user),
        'diger_ebeveynin_davranis_kayitlari', (select count(*) from public.abc_events e where e.family_id = fam and e.created_by is not null and e.created_by <> p_user),
        'diger_ebeveynin_ev_programi_kayitlari', (select count(*) from public.care_module_logs l where l.family_id = fam and l.created_by is not null and l.created_by <> p_user),
        'diger_ebeveynin_tanisma_yanitlari', (select count(*) from public.intake_answers a where a.family_id = fam and a.user_id <> p_user),
        'diger_ebeveynin_hediye_notlari', (select count(*) from public.child_gifts g where g.family_id = fam and g.from_user is distinct from p_user
                                                                                    and (g.note <> '' or g.from_name <> ''))),
      'dosyalar', coalesce((select jsonb_agg(x order by x ->> 'yol') from (
          select jsonb_build_object('kova', 'mail', 'yol', m.media_path, 'tur', m.kind, 'kaynak', 'mesaj') x
            from public.messages m where m.family_id = fam and m.media_path is not null and (m.sender = 'child' or m.sender_id = p_user)
          union all
          select jsonb_build_object('kova', 'abc', 'yol', e.audio_path, 'tur', 'audio', 'kaynak', 'davranis_kaydi')
            from public.abc_events e where e.family_id = fam and e.audio_path is not null and (e.created_by is null or e.created_by = p_user)) s), '[]'));

    -- Ebeveynin kendi kayıtları ve ailenin öteki tabloları (9 Kasım 2026)
    out := out || jsonb_build_object(
      'tanisma_yanitlari', coalesce((select jsonb_agg(to_jsonb(a) - 'family_id' - 'user_id' order by a.created_at, a.question_key)
                                       from public.intake_answers a where a.family_id = fam and a.user_id = p_user), '[]'),
      'ebeveyn_gorevleri', coalesce((select jsonb_agg(to_jsonb(a) - 'family_id' - 'user_id' order by a.created_at)
                                       from public.parent_assignments a where a.user_id = p_user and a.family_id = fam), '[]'),
      'ebeveyn_tamamlamalari', coalesce((select jsonb_agg(to_jsonb(c) - 'family_id' - 'user_id' order by c.date, c.done_at)
                                           from public.parent_completions c where c.user_id = p_user and c.family_id = fam), '[]'),
      'ebeveyn_tasi_defteri', coalesce((select jsonb_agg(to_jsonb(l) - 'family_id' - 'user_id' order by l.created_at, l.id)
                                          from public.parent_stone_ledger l where l.user_id = p_user), '[]'),
      'ebeveyn_dersleri', jsonb_build_object(
        'dersler', coalesce((select jsonb_agg(to_jsonb(p) - 'family_id' - 'user_id' || jsonb_build_object('baslik', l.title) order by p.started_at)
                               from public.parent_lesson_progress p left join public.parent_lessons l on l.key = p.lesson_key
                              where p.user_id = p_user), '[]'),
        'uygulama_gunleri', coalesce((select jsonb_agg(to_jsonb(p) - 'family_id' - 'user_id' order by p.day, p.lesson_key)
                                        from public.parent_lesson_practice p where p.user_id = p_user), '[]')),
      'hediyeler', coalesce((select jsonb_agg(case when g.from_user is distinct from p_user
                                                   then to_jsonb(g) - 'family_id' - 'note' - 'from_name' || jsonb_build_object('gonderen', 'diğer ebeveyn')
                                                   else to_jsonb(g) - 'family_id' end order by g.created_at)
                               from public.child_gifts g where g.family_id = fam), '[]'),
      'haftalik_hedef_ayarlari', coalesce((select jsonb_agg(to_jsonb(s) - 'family_id' order by s.child_id)
                                             from public.child_goal_settings s where s.family_id = fam), '[]'),
      'gorev_hatirlatmalari', coalesce((select jsonb_agg(to_jsonb(b) - 'family_id' order by b.date, b.offered_at)
                                          from public.task_boosts b where b.family_id = fam), '[]'),
      'kayitli_sablonlar', coalesce((select jsonb_agg(to_jsonb(t) - 'family_id' order by t.created_at)
                                       from public.saved_templates t where t.family_id = fam), '[]'),
      'misafir_gecisleri', coalesce((select jsonb_agg(to_jsonb(g) - 'family_id' - 'redeemed_family'
                                                      || jsonb_build_object('kullanildi', g.redeemed_at is not null) order by g.created_at)
                                       from public.guest_passes g where g.family_id = fam), '[]'),
      'kullanilan_misafir_gecisi', coalesce((select jsonb_agg(jsonb_build_object('kod', g.code, 'kullanilma', g.redeemed_at) order by g.redeemed_at)
                                               from public.guest_passes g where g.redeemed_family = fam), '[]'),
      'davet_odulleri', coalesce((select jsonb_agg(to_jsonb(r) - 'family_id' order by r.created_at)
                                    from public.referral_rewards r where r.family_id = fam), '[]'));

    -- Ebeveyn eğitimi (20261110100000_parent_trainings.sql uygulanınca): yalnız kendi tamamladığı modüller, uygulama
    -- kayıtları ve yapılacaklar; her birinde eğitimin adı (egitim), uygulama kaydında görevin adı (uygulama), paylaşım kaydı
    -- silinip eğitim ailede kaldıysa ailede_kalan = true (20261120200000_family_keeps_records.sql). Eğitimin öteki alanları,
    -- uygulama görevlerinin tanımı ve uzmanın gözlem verisi kliniğin kaydıdır.
    if to_regclass('public.parent_training_modules') is not null and to_regclass('public.parent_training_logs') is not null
       and to_regclass('public.parent_training_todos') is not null and to_regclass('public.parent_trainings') is not null
       and to_regclass('public.parent_training_tasks') is not null then
      execute $q$select jsonb_build_object(
          'moduller', coalesce((select jsonb_agg(to_jsonb(m) - 'completed_by'
                                                 || jsonb_build_object('egitim', t.title, 'ailede_kalan', t.link_id is null)
                                                 order by m.completed_at, m.id)
                                  from public.parent_training_modules m join public.parent_trainings t on t.id = m.training_id
                                 where m.completed_by = $1 and t.family_id = $2), '[]'),
          'uygulama_kayitlari', coalesce((select jsonb_agg(to_jsonb(l) - 'family_id' - 'created_by'
                                                           || jsonb_build_object('egitim', t.title, 'uygulama', k.title, 'ailede_kalan', t.link_id is null)
                                                           order by l.day, l.created_at)
                                            from public.parent_training_logs l join public.parent_trainings t on t.id = l.training_id
                                            join public.parent_training_tasks k on k.id = l.task_id
                                           where l.created_by = $1 and t.family_id = $2), '[]'),
          'yapilacaklar', coalesce((select jsonb_agg(to_jsonb(d) - 'done_by'
                                                     || jsonb_build_object('egitim', t.title, 'ailede_kalan', t.link_id is null)
                                                     order by d.done_at, d.id)
                                      from public.parent_training_todos d join public.parent_trainings t on t.id = d.training_id
                                     where d.done_by = $1 and t.family_id = $2), '[]'))$q$
        into v_sec using p_user, fam;
      out := out || jsonb_build_object('ebeveyn_egitimi', v_sec);
    end if;

    -- Davranış olayları (20261110110000_target_behaviors.sql uygulanınca): yalnız kendi bildirdikleri; öteki ebeveyninkiler
    -- sayı. Hedef davranışın tanımı kliniğin kaydıdır; adı olayda behavior_title, paylaşım kaydı silindiyse link_id boş.
    if to_regclass('public.behavior_incidents') is not null then
      execute $q$select coalesce((select jsonb_agg(to_jsonb(i) - 'family_id' - 'reporter_id' order by i.occurred_at, i.created_at)
                                    from public.behavior_incidents i where i.reporter_id = $1 and i.family_id = $2), '[]'),
                        (select count(*) from public.behavior_incidents i where i.family_id = $2 and i.reporter_id <> $1)$q$
        into v_sec, v_n using p_user, fam;
      out := out || jsonb_build_object('davranis_olaylari', v_sec)
                 || jsonb_build_object('ayiklanan', (out -> 'ayiklanan') || jsonb_build_object('diger_ebeveynin_davranis_olaylari', v_n));
    end if;
    -- Tamamlama iz kaydı (20261130100000_completion_events.sql uygulanınca): ailenin çocuklarının adım durum değişimleri
    if to_regclass('public.completion_events') is not null then
      execute $q$select coalesce((select jsonb_agg(to_jsonb(e) - 'family_id' order by e.id)
                                    from public.completion_events e where e.family_id = $1), '[]')$q$
        into v_sec using fam;
      out := out || jsonb_build_object('adim_gecmisi', v_sec);
    end if;
    -- "Bugün olmadı" günleri (20261202110000_report_phase2.sql): ailenin işaretlediği, hedef davranışın olmadığı günler
    if to_regclass('public.behavior_none_days') is not null then
      execute $q$select coalesce((select jsonb_agg(jsonb_build_object('child_id', n.child_id, 'behavior_id', n.behavior_id,
                                    'behavior_title', n.behavior_title, 'day', n.day, 'created_at', n.created_at) order by n.day, n.id)
                                    from public.behavior_none_days n where n.family_id = $1), '[]')$q$
        into v_sec using fam;
      out := out || jsonb_build_object('davranis_olmayan_gunler', v_sec);
    end if;
  end if;

  -- Uzmanın aileye gönderdikleri ve ailenin ayarları (22 Aralık 2026). Uzmanın taslağı ('draft') aileye gönderilmemiştir, girmez.
  if fam is not null then
    out := out || jsonb_build_object(
      'uzman_onerileri', coalesce((select jsonb_agg(to_jsonb(s) - 'clinic_id' - 'created_by' - 'decided_by' order by s.created_at)
                                     from public.clinic_task_suggestions s join public.clinic_links k on k.id = s.link_id
                                    where k.family_id = fam and s.status <> 'draft'), '[]'),
      'uzman_raporlari', coalesce((select jsonb_agg(to_jsonb(r) - 'family_id' - 'clinic_id' - 'sent_by' order by r.created_at)
                                     from public.clinic_shared_reports r where r.family_id = fam), '[]'),
      'seans_saat_onerileri', coalesce((select jsonb_agg(to_jsonb(q) - 'family_id' - 'clinic_id' - 'created_by' - 'answered_by'
                                                         || jsonb_build_object('ben_yanitladim', q.answered_by is not distinct from p_user) order by q.created_at)
                                          from public.clinic_session_requests q where q.family_id = fam), '[]'),
      'cocuk_bildirim_ayarlari', coalesce((select jsonb_agg(to_jsonb(s) - 'family_id' - 'updated_by' order by s.child_id)
                                             from public.child_push_settings s where s.family_id = fam), '[]'),
      'bildirim_tercihleri', coalesce((select jsonb_agg(to_jsonb(s) - 'user_id') from public.parent_notification_prefs s where s.user_id = p_user), '[]'),
      'uzmanin_verdigi_dersler', coalesce((select jsonb_agg(to_jsonb(a) - 'family_id' - 'clinic_id' - 'assigned_by')
                                             from public.parent_lesson_assignments a where a.link_id in (select id from public.clinic_links where family_id = fam)), '[]'));
  end if;

  -- Uzman: kendi hesabı, kliniği, belge incelemesi, anket (danışan kayıtları kliniğin kaydıdır, ayrı dışa aktarılır)
  select c.*, k.name as clinic_name, k.plan as clinic_plan, k.created_by as clinic_owner into cl
    from public.clinicians c left join public.clinics k on k.id = c.clinic_id where c.id = p_user;
  if found then
    out := out || jsonb_build_object(
      'uzman', jsonb_build_object('ad', cl.name, 'unvan', cl.title, 'rol', cl.role, 'kayit', cl.created_at,
                                  'dogrulanan_meslek', cl.verified_profession, 'dogrulama', cl.verified_at,
                                  'klinik', jsonb_build_object('id', cl.clinic_id, 'ad', cl.clinic_name, 'plan', cl.clinic_plan,
                                                               'sahibi_benim', cl.clinic_owner = p_user)),
      'klinik_uyeligi', case when cl.clinic_owner = p_user then
                          coalesce((select jsonb_agg(jsonb_build_object('plan', b.plan_id, 'durum', b.status, 'bitis', b.period_end,
                                                                        'kaynak', b.source, 'olusturulma', b.created_at) order by b.created_at)
                                      from public.billing_subscriptions b where b.clinic_id = cl.clinic_id), '[]') end,
      'belge_incelemeleri', coalesce((select jsonb_agg(to_jsonb(v) - 'clinician_id' - 'file_path' - 'decided_by' order by v.created_at)
                                        from public.clinician_verifications v where v.clinician_id = p_user), '[]'),
      'karsilama_anketi', (select to_jsonb(s) - 'clinician_id' from public.clinician_surveys s where s.clinician_id = p_user),
      'danisan_kayitlari_notu', 'Ailelerle ilgili notlar, hedefler ve takip planı uzmanın kendi mesleki kaydıdır ve bu dosyaya girmez; rapor ve CSV Leikki Uzman''dan indirilir.');
  end if;

  -- Herkes: bildirimler, otomatik hatırlatma kaydı, yasal onaylar, KVKK başvuruları, kullanım özeti, cihazlar, ekip işlemleri
  out := out || jsonb_build_object(
    'bildirimler', coalesce((select jsonb_agg(jsonb_build_object('uygulama', n.app, 'tur', n.kind, 'baslik', n.title, 'metin', n.body,
                                                                 'zaman', n.created_at, 'okunma', n.read_at) order by n.created_at)
                               from public.notifications n where n.user_id = p_user), '[]'),
    'hatirlatmalar', coalesce((select jsonb_agg(jsonb_build_object('uygulama', l.product, 'kural', l.rule_key, 'sonuc', l.result,
                                                                  'zaman', l.at, 'acilma', l.opened_at, 'hedefe_gecis', l.converted_at) order by l.at)
                                 from public.nudge_log l where l.user_id = p_user), '[]'),
    'yasal_onaylar', coalesce((select jsonb_agg(jsonb_build_object('metin', a.doc_key, 'surum', a.version, 'uygulama', a.app, 'zaman', a.accepted_at)
                                                order by a.accepted_at) from public.legal_acceptances a where a.user_id = p_user), '[]'),
    'tanitim_izinleri', coalesce((select jsonb_agg(jsonb_build_object('uygulama', m.app, 'kanal', m.channel, 'izin', m.granted, 'eposta', m.email,
                                                                      'metin_surumu', m.text_version, 'metin', t.title || ': ' || t.body,
                                                                      'yer', m.source, 'platform', m.platform, 'zaman', m.created_at) order by m.id)
                                    from public.marketing_consents m
                                    join public.marketing_consent_texts t on t.app = m.app and t.version = m.text_version
                                   where m.user_id = p_user), '[]'),
    'tanisma_izinleri', coalesce((select jsonb_agg(jsonb_build_object('cocuk', c.child_id, 'izin', c.granted, 'metin_surumu', c.text_version,
                                                                      'platform', c.platform, 'zaman', c.created_at) order by c.id)
                                    from public.intake_consents c where c.user_id = p_user), '[]'),
    'kvkk_basvurulari', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'tur', r.kind, 'kanal', r.channel, 'ayrinti', r.detail,
                                                                      'durum', r.status, 'alinis', r.received_at, 'son_gun', r.due_at,
                                                                      'yanit', r.answered_at) order by r.received_at)
                                    from public.kvkk_requests r where r.user_id = p_user), '[]'),
    'kullanim', jsonb_build_object(
      'uygulamalar', coalesce((select jsonb_agg(to_jsonb(a) - 'user_id') from public.user_activity a where a.user_id = p_user), '[]'),
      'olaylar', coalesce((select jsonb_agg(jsonb_build_object('uygulama', e.app, 'olay', e.event, 'sayi', e.n, 'ilk', e.first_at, 'son', e.last_at)
                                            order by e.app, e.event)
                             from (select app, event, count(*) n, min(occurred_at) first_at, max(occurred_at) last_at
                                     from public.app_events where user_id = p_user group by app, event) e), '[]'),
      'acilis_gunleri', coalesce((select jsonb_agg(jsonb_build_object('uygulama', d.app, 'gun', d.day) order by d.day, d.app)
                                    from public.activity_days d where d.user_id = p_user), '[]'),
      'aciklama', 'Uygulama açma günleri ve ekran/özellik olay adları; içerik yok. Satır satır döküm KVKK başvurusuyla istenebilir.'),
    'cihazlar', coalesce((select jsonb_agg(jsonb_build_object('uygulama', t.app, 'platform', t.platform, 'guncelleme', t.updated_at))
                            from public.push_tokens t where t.user_id = p_user), '[]'),
    'ozel_ayarlar', coalesce((select jsonb_agg(jsonb_build_object('anahtar', f.key, 'acik', f.enabled, 'bitis', f.expires_at))
                                from public.user_flags f where f.user_id = p_user), '[]'),
    'ekip_islemleri', coalesce((select jsonb_agg(jsonb_build_object('islem', a.action, 'zaman', a.at) order by a.at)
                                  from public.admin_audit a where a.target_type = 'user' and a.target_id = p_user::text), '[]'));
  -- destek ekibinin görüntülemeleri ve yazılı istekle yaptığı düzeltmeler
  out := out || jsonb_build_object('destek_duzeltmeleri', jsonb_build_object(
    'goruntulemeler', coalesce((select jsonb_agg(jsonb_build_object('talep', s.request_ref, 'zaman', s.opened_at) order by s.opened_at)
                                  from public.support_access s where s.family_id = fam), '[]'),
    'duzeltmeler', coalesce((select jsonb_agg(jsonb_build_object('talep', e.request_ref, 'kayit', e.entity, 'alan', e.field, 'eski', e.old_value, 'yeni', e.new_value,
                                                                'zaman', e.edited_at) order by e.id) from public.support_edits e where e.parent_id = p_user and e.family_id = fam), '[]'),
    'diger_ebeveynin_istegiyle', (select count(*) from public.support_edits e where e.family_id = fam and e.parent_id <> p_user)));
  -- uzmanın desteğe verdiği süreli izinler
  out := out || jsonb_build_object('destek_izinleri', coalesce((select jsonb_agg(jsonb_build_object('talep', g.request_ref, 'tur', g.kind, 'duzeltme', g.can_edit,
      'verildi', g.granted_at, 'bitis', g.expires_at, 'geri_alindi', g.revoked_at, 'acildi', g.viewed_at,
      'duzeltmeler', (select count(*) from public.clinic_support_edits e where e.grant_id = g.id)) order by g.granted_at)
    from public.clinic_support_grants g where g.clinician_id = p_user), '[]'));
  -- destek önerilerini kapatma
  out := out || jsonb_build_object('destek_onerileri_kapali', (select o.created_at from public.support_suggestion_optouts o where o.user_id = p_user));
  return out;
end $_$;
