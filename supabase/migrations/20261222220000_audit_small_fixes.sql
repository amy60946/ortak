-- Küçük doğruluk düzeltmeleri (denetim, 22 Aralık 2026). Tekrar çalıştırılabilir. Tablo değişikliği yok.
--   1. Haftalık hedef Türkiye gününe göre: pazartesi 00.00–03.00 arasında geçen haftayı gösteriyordu (sunucu saati UTC)
--   2. Davet istatistiği yalnız bakılan kliniğin davetlerini ve üyelerini sayar
--   3. Panelden deneme uzatma, misafir kartı süresini ve davet ödülünü hesaba katar
--   4. Misafir kartı kodu güvenli rastgele üretilir
--   5. Veri dökümüne altı eksik bölüm
--   6. Sistem sağlığı: abonelik olayının kaynağı 'store'; kaydı olmayan dosya sayısı

-- ---------------------------------------------------------------- 1. haftalık hedef
create or replace function public.child_weekly_goal()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $$
declare me uuid := public.my_child_id();
begin
  if me is null then
    raise exception 'Bağlantı yok' using errcode = '42501';
  end if;
  return public.weekly_goal_calc(me, public.tr_today());
end $$;
revoke execute on function public.child_weekly_goal() from public, anon;
grant execute on function public.child_weekly_goal() to authenticated;
create or replace function public.claim_weekly_goal()
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  me uuid := public.my_child_id();
  fam uuid;
  nm text;
  g json;
  w date;
begin
  if me is null then
    raise exception 'Bağlantı yok' using errcode = '42501';
  end if;
  g := public.weekly_goal_calc(me, public.tr_today());
  w := (g ->> 'week_start')::date;
  if (g ->> 'target') is null then
    return json_build_object('ok', false, 'error', 'no_goal', 'stones', 0);
  end if;
  if (g ->> 'claimed')::boolean then
    return json_build_object('ok', false, 'error', 'already_claimed', 'stones', 0);
  end if;
  if (g ->> 'done')::int < (g ->> 'target')::int then
    return json_build_object('ok', false, 'error', 'not_reached', 'stones', 0);
  end if;
  select c.family_id, c.name into fam, nm from public.children c where c.id = me;
  insert into public.weekly_goal_claims (child_id, week_start, family_id, target) values (me, w, fam, (g ->> 'target')::int)
  on conflict (child_id, week_start) do nothing;
  if not found then
    return json_build_object('ok', false, 'error', 'already_claimed', 'stones', 0);
  end if;
  insert into public.sun_stone_ledger (family_id, child_id, amount, reason, ref)
  values (fam, me, 2, 'goal', 'goal:' || w::text);
  perform public.notify_parents(fam, 'weekly_goal', left(nm || ' haftalık hedefine ulaştı!', 120),
    (g ->> 'done') || ' adım tamamladı. Birlikte kutlayın!', json_build_object('week_start', w, 'target', g -> 'target')::jsonb, me);
  return json_build_object('ok', true, 'error', null, 'stones', 2);
end $$;
revoke execute on function public.claim_weekly_goal() from public, anon;
grant execute on function public.claim_weekly_goal() to authenticated;
create or replace function public.weekly_goal(p_child_id uuid)
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $$
begin
  if not exists (select 1 from public.children c where c.id = p_child_id and c.family_id = public.my_family_id()) then
    raise exception 'Çocuk bulunamadı' using errcode = '42501';
  end if;
  return public.weekly_goal_calc(p_child_id, public.tr_today());
end $$;
revoke execute on function public.weekly_goal(uuid) from public, anon;
grant execute on function public.weekly_goal(uuid) to authenticated;

-- ---------------------------------------------------------------- 2. davet istatistiği
create or replace function public.clinic_invite_stats(p_days integer DEFAULT 30)
 RETURNS TABLE(clinician_id uuid, clinician text, sent bigint, opened bigint, claimed bigint, shared bigint, expired bigint, open_now bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $$
  select m.id, coalesce(m.name, ''),
         count(i.code),
         count(i.code) filter (where i.opened_at is not null),
         count(i.code) filter (where i.claimed_at is not null and i.declined_at is null),
         count(i.code) filter (where i.used_at is not null),
         count(i.code) filter (where public.clinic_invite_status(i) = 'expired'),
         count(i.code) filter (where public.clinic_invite_status(i) in ('sent', 'opened', 'claimed'))
    from public.clinicians m
    join public.clinic_members k on k.clinician_id = m.id and k.clinic_id = public.my_clinic_id() and k.status = 'active'
    left join public.clinic_invites i on i.clinician_id = m.id and i.clinic_id = public.my_clinic_id() and i.kind = 'family'
         and i.created_at > now() - make_interval(days => greatest(1, least(coalesce(p_days, 30), 730)))
   where (m.id = auth.uid() or public.clinic_is_owner())
   group by m.id, m.name
   order by count(i.code) desc
$$;
revoke execute on function public.clinic_invite_stats(integer) from public, anon;
grant execute on function public.clinic_invite_stats(integer) to authenticated;

-- ---------------------------------------------------------------- 3. deneme uzatma
create or replace function public.admin_extend_trial(p_family uuid, p_days integer, p_reason text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  me uuid := public.admin_require(array['support', 'finance']);
  days integer := (public.billing_config() ->> 'trial_days')::int;
  f public.families%rowtype;
  old_end timestamptz;
  new_end timestamptz;
begin
  if p_days is null or p_days not between 1 and 90 then raise exception 'Gün 1–90 arası olmalı'; end if;
  select * into f from public.families where id = p_family for update;
  if not found then raise exception 'Aile bulunamadı'; end if;
  days := coalesce(f.trial_days::int, days);   -- misafir kartıyla gelen ailenin kendi deneme süresi
  old_end := greatest(f.trial_started_at + make_interval(days => days), f.bonus_until);   -- ailenin gördüğü son gün (family_access_of)
  new_end := greatest(coalesce(old_end, now()), now()) + make_interval(days => p_days);
  update public.families set trial_started_at = new_end - make_interval(days => days) where id = p_family;
  perform public.admin_log(me, 'family.trial_extend', 'family', p_family::text, p_reason,
                           jsonb_build_object('trial_ends_at', old_end), jsonb_build_object('trial_ends_at', new_end));
  return public.family_access_of(p_family);
end $$;
revoke execute on function public.admin_extend_trial(uuid, integer, text) from public, anon;
grant execute on function public.admin_extend_trial(uuid, integer, text) to authenticated;

-- ---------------------------------------------------------------- 4. misafir kartı kodu
create or replace function public.create_guest_pass()
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  fid uuid := public.my_family_id();
  g public.guest_passes%rowtype;
  c text;
begin
  if fid is null then raise exception 'Önce giriş yapmalısın' using errcode = '42501'; end if;
  select * into g from public.guest_passes
   where family_id = fid and redeemed_at is null and expires_at > now() order by created_at desc limit 1;
  if found then return json_build_object('code', g.code, 'expires_at', g.expires_at, 'new', false); end if;
  if (select count(*) from public.guest_passes where family_id = fid) >= 20 then
    raise exception 'Bu aile en çok 20 misafir kartı oluşturabilir' using errcode = 'P0001', hint = 'limit';
  end if;
  loop
    c := public.random_code(8);
    exit when not exists (select 1 from public.guest_passes where code = c);
  end loop;
  insert into public.guest_passes (code, family_id, created_by) values (c, fid, auth.uid()) returning * into g;
  return json_build_object('code', g.code, 'expires_at', g.expires_at, 'new', true);
end $$;
revoke execute on function public.create_guest_pass() from public, anon;
grant execute on function public.create_guest_pass() to authenticated;

-- ---------------------------------------------------------------- 5. veri dökümü (hukuk/42: ilgili kişinin bilgi alma hakkı)
create or replace function public.data_export_of(p_user uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $$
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
                                       from public.parent_assignments a where a.user_id = p_user), '[]'),
      'ebeveyn_tamamlamalari', coalesce((select jsonb_agg(to_jsonb(c) - 'family_id' - 'user_id' order by c.date, c.done_at)
                                           from public.parent_completions c where c.user_id = p_user), '[]'),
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
                                 where m.completed_by = $1), '[]'),
          'uygulama_kayitlari', coalesce((select jsonb_agg(to_jsonb(l) - 'family_id' - 'created_by'
                                                           || jsonb_build_object('egitim', t.title, 'uygulama', k.title, 'ailede_kalan', t.link_id is null)
                                                           order by l.day, l.created_at)
                                            from public.parent_training_logs l join public.parent_trainings t on t.id = l.training_id
                                            join public.parent_training_tasks k on k.id = l.task_id
                                           where l.created_by = $1), '[]'),
          'yapilacaklar', coalesce((select jsonb_agg(to_jsonb(d) - 'done_by'
                                                     || jsonb_build_object('egitim', t.title, 'ailede_kalan', t.link_id is null)
                                                     order by d.done_at, d.id)
                                      from public.parent_training_todos d join public.parent_trainings t on t.id = d.training_id
                                     where d.done_by = $1), '[]'))$q$
        into v_sec using p_user;
      out := out || jsonb_build_object('ebeveyn_egitimi', v_sec);
    end if;

    -- Davranış olayları (20261110110000_target_behaviors.sql uygulanınca): yalnız kendi bildirdikleri; öteki ebeveyninkiler
    -- sayı. Hedef davranışın tanımı kliniğin kaydıdır; adı olayda behavior_title, paylaşım kaydı silindiyse link_id boş.
    if to_regclass('public.behavior_incidents') is not null then
      execute $q$select coalesce((select jsonb_agg(to_jsonb(i) - 'family_id' - 'reporter_id' order by i.occurred_at, i.created_at)
                                    from public.behavior_incidents i where i.reporter_id = $1), '[]'),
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
      'danisan_kayitlari_notu', 'Ailelerle ilgili notlar, hedefler ve takip planı uzmanın kendi mesleki kaydıdır ve bu dosyaya girmez; rapor ve CSV Moyo Mercek''ten indirilir.');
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
  return out;
end $$;
revoke execute on function public.data_export_of(uuid) from public, anon, authenticated;
grant execute on function public.data_export_of(uuid) to service_role;

-- ---------------------------------------------------------------- 6. sistem sağlığı
create or replace function public.ops_health()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  checks jsonb := '[]'::jsonb;
  r record;
  n bigint;
  m bigint;
  k bigint;
  t timestamptz;
  cfg jsonb := coalesce((select value from public.app_config where key = 'retention'), '{}'::jsonb);
  worst text := 'ok';
  lvl text;
begin
  -- zamanlayıcı (pg_cron): son çalışması hata veren iş
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    begin
      execute $q$select count(*) filter (where d.status = 'failed'), count(*) from cron.job j
                   left join lateral (select status from cron.job_run_details x where x.jobid = j.jobid
                                       order by x.start_time desc limit 1) d on true$q$ into n, m;
      checks := checks || jsonb_build_array(jsonb_build_object('key', 'cron', 'level', case when n > 0 then 'fail' else 'ok' end,
        'label', 'Zamanlayıcı', 'detail', case when n > 0 then n || ' işin son çalışması hata verdi' else m || ' iş tanımlı' end));
    exception when others then
      checks := checks || jsonb_build_array(jsonb_build_object('key', 'cron', 'level', 'warn', 'label', 'Zamanlayıcı',
        'detail', 'İş listesi okunamadı'));
    end;
  else
    checks := checks || jsonb_build_array(jsonb_build_object('key', 'cron', 'level', 'warn', 'label', 'Zamanlayıcı',
      'detail', 'pg_cron açık değil: gece imha işi ve davet süresi bildirimi kendiliğinden çalışmaz'));
  end if;

  -- imha işi: son gece çalışması
  select * into r from public.retention_runs where trigger = 'cron' order by started_at desc limit 1;
  if not found then
    lvl := 'warn';
    checks := checks || jsonb_build_array(jsonb_build_object('key', 'retention', 'level', lvl, 'label', 'İmha işi',
      'detail', 'Gece işi henüz hiç çalışmadı'));
  else
    lvl := case when r.ok is false then 'fail'
                when r.finished_at is null and r.started_at < now() - interval '1 hour' then 'fail'
                when r.started_at < now() - interval '26 hours' then 'warn' else 'ok' end;
    checks := checks || jsonb_build_array(jsonb_build_object('key', 'retention', 'level', lvl, 'label', 'İmha işi',
      'detail', case when r.ok is false then 'Son çalışmada hata: ' || jsonb_array_length(r.errors) || ' adım'
                     when lvl = 'warn' then 'Son 26 saatte çalışmadı'
                     else 'Son çalışma ' || to_char(r.started_at at time zone 'Europe/Istanbul', 'DD.MM HH24:MI') end
                || case when coalesce((cfg ->> 'live')::boolean, false) then '' else ' · kuru çalıştırma (yalnız sayıyor)' end,
      'at', r.started_at));
  end if;

  -- KVKK başvuruları: 30 günlük yasal süre
  select count(*) filter (where due_at < now()), count(*) filter (where due_at < now() + interval '7 days'), count(*)
    into n, m, k from public.kvkk_requests where status in ('received', 'in_progress');
  checks := checks || jsonb_build_array(jsonb_build_object('key', 'kvkk', 'label', 'KVKK başvuruları',
    'level', case when n > 0 then 'fail' when m > 0 then 'warn' else 'ok' end,
    'detail', case when n > 0 then n || ' başvurunun yasal süresi geçti'
                   when m > 0 then m || ' başvurunun süresi 7 gün içinde doluyor'
                   else k || ' açık başvuru' end));

  -- uzman belgeleri: 3 günden uzun bekleyen
  select count(*) into n from public.clinician_verifications
   where status = 'pending' and coalesce(submitted_at, created_at) < now() - interval '3 days';
  checks := checks || jsonb_build_array(jsonb_build_object('key', 'verifications', 'label', 'Uzman belgeleri',
    'level', case when n > 0 then 'warn' else 'ok' end,
    'detail', case when n > 0 then n || ' belge 3 günden uzun süredir bekliyor' else 'Bekleyen eski belge yok' end));

  -- klinik denemeleri: 3 gün içinde biten (üyelik ödemesi canlı değilse panelden uzatılır)
  select count(*) into n from public.clinics where plan = 'trial' and trial_ends_at between now() and now() + interval '3 days';
  checks := checks || jsonb_build_array(jsonb_build_object('key', 'clinic_trials', 'label', 'Klinik denemeleri',
    'level', case when n > 0 then 'warn' else 'ok' end,
    'detail', case when n > 0 then n || ' kliniğin denemesi 3 gün içinde bitiyor' else '3 gün içinde biten deneme yok' end));

  -- abonelik olayları (billing-webhook): son olay; ödeme açıkken 14 gün sessizlik uyarı
  select greatest((select max(created_at) from public.billing_events where source = 'revenuecat'),
                  (select max(updated_at) from public.family_subscriptions where source = 'store')) into t;
  checks := checks || jsonb_build_array(jsonb_build_object('key', 'billing', 'label', 'Abonelik bildirimleri',
    'level', case when coalesce((select (value ->> 'enforce')::boolean from public.app_config where key = 'billing'), false)
                       and (t is null or t < now() - interval '14 days') then 'warn'
                  when t is null then 'info' else 'ok' end,
    'detail', case when t is null then 'Henüz RevenueCat olayı gelmedi'
                   else 'Son olay ' || to_char(t at time zone 'Europe/Istanbul', 'DD.MM.YYYY HH24:MI') end,
    'at', t));

  -- anlık bildirim: Apple anahtarı olan kullanıcıya 10 dakikadır gönderilmemiş bildirim (son 24 saat)
  select count(*) into n from public.notifications x
   where x.created_at between now() - interval '24 hours' and now() - interval '10 minutes' and x.apns_sent_at is null and x.push
     and exists (select 1 from public.push_tokens p where p.user_id = x.user_id and p.app = x.app and p.token not like 'ExponentPushToken%');
  checks := checks || jsonb_build_array(jsonb_build_object('key', 'push', 'label', 'Anlık bildirim',
    'level', case when n > 0 then 'warn' else 'ok' end,
    'detail', case when n > 0 then n || ' bildirim Apple''a gönderilmemiş (push-apns / PUSH_SECRET)' else 'Bekleyen gönderim yok' end));

  -- sunucu işlevi çağrıları (pg_net): son 6 saatte hata
  if exists (select 1 from pg_namespace where nspname = 'net') then
    begin
      execute $q$select count(*) filter (where status_code >= 500 or error_msg is not null), count(*) from net._http_response$q$ into n, m;
      checks := checks || jsonb_build_array(jsonb_build_object('key', 'net', 'label', 'Sunucu işlevi çağrıları',
        'level', case when n > 0 then 'warn' else 'ok' end,
        'detail', case when n > 0 then n || ' / ' || m || ' çağrı hata verdi (son 6 saat)' else m || ' çağrı, hata yok (son 6 saat)' end));
    exception when others then null;
    end;
  end if;

  -- destek talepleri (20261102210000_support.sql uygulanmışsa): 2 günden uzun yanıtsız (son iletiden; yeniden açılan talep
  -- eski sayılmaz, 20261122100000_support_inbox.sql)
  if to_regclass('public.support_requests') is not null then
    execute $q$select count(*) filter (where status = 'new' and last_message_at < now() - interval '2 days'),
                      count(*) filter (where status in ('new', 'in_progress'))
                 from public.support_requests$q$ into n, m;
    checks := checks || jsonb_build_array(jsonb_build_object('key', 'support', 'label', 'Destek talepleri',
      'level', case when n > 0 then 'warn' else 'ok' end,
      'detail', case when n > 0 then n || ' talep 2 günden uzun süredir yanıtsız' else m || ' açık talep' end));
  end if;

  -- destek formu kaynağı (20261121110000_support_invite_limits.sql uygulanmışsa): son 24 saatte kaynaksız gelen ("istenmeyen"
  -- olmayan) talep, kurulumun eksik olduğunu gösterir (SUPPORT_FORWARD_KEY yok ya da eski `support` işlevi yayında). O durumda
  -- bütün form saatte 30 talepten (KVKK 10) oluşan tek kaynaksız kovayı paylaşır; tek kişi kovayı doldurup formu kapatabilir.
  -- Yalnız sayı; adres, özet ya da e-posta yok.
  if exists (select 1 from pg_attribute where attrelid = to_regclass('public.support_requests') and attname = 'source_hash'
                                           and not attisdropped) then
    execute $q$select count(*) from public.support_requests
                where source_hash is null and status <> 'spam' and created_at > now() - interval '24 hours'$q$ into n;
    checks := checks || jsonb_build_array(jsonb_build_object('key', 'support_source', 'label', 'Destek formu kaynak sınırı',
      'level', case when n > 0 then 'warn' else 'ok' end,
      'detail', case when n > 0 then n || ' talep kaynaksız geldi (son 24 saat): SUPPORT_FORWARD_KEY''i Worker''a ve Supabase''e ekle, '
                                       || 'support işlevini yeniden yayınla'
                     else 'Son 24 saatte kaynaksız talep yok' end));
  end if;

  -- destek e-postası (20261122100000_support_inbox.sql): son 24 saatte gönderilemeyen ya da 15 dakikadır bekleyen giden ileti
  -- (otomatik yanıt ya da panelden yanıt; Resend / SUPPORT_FROM) ve sınır nedeniyle alınmayan gelen e-posta. Yalnız sayı.
  if to_regclass('public.support_messages') is not null and to_regclass('public.support_inbound_drops') is not null then
    execute $q$select count(*) filter (where send_status = 'failed'),
                      count(*) filter (where send_status = 'pending' and created_at < now() - interval '15 minutes')
                 from public.support_messages where direction = 'out' and created_at > now() - interval '24 hours'$q$ into n, m;
    execute $q$select coalesce(sum(dropped), 0) from public.support_inbound_drops where hour > now() - interval '24 hours'$q$ into k;
    checks := checks || jsonb_build_array(jsonb_build_object('key', 'support_mail', 'label', 'Destek e-postası',
      'level', case when n + m + k > 0 then 'warn' else 'ok' end,
      'detail', case when n + m + k > 0 then
                       concat_ws(' · ', case when n > 0 then n || ' giden ileti gönderilemedi' end,
                                        case when m > 0 then m || ' giden ileti 15 dakikadır bekliyor' end,
                                        case when k > 0 then k || ' gelen e-posta sınır nedeniyle alınmadı' end) || ' (son 24 saat)'
                     else 'Son 24 saatte sorun yok' end));
  end if;

  -- davet ödülü kodları (20261103200000_referral_codes.sql uygulanmışsa): kod bekleyen ödül, havuz azaldı, süre yaklaşıyor
  if to_regclass('public.offer_code_pool') is not null then
    execute $q$select (select count(*) from public.referral_rewards where status = 'code_pending'),
                      (select count(*) from public.offer_code_pool where assigned_at is null and billing = 'monthly'
                          and expires_at > now() + interval '14 days'),
                      (select count(*) from public.offer_code_pool),
                      (select min(expires_at) from public.offer_code_pool where assigned_at is null and expires_at > now() + interval '14 days')
               $q$ into n, m, k, t;
    checks := checks || jsonb_build_array(jsonb_build_object('key', 'referral', 'label', 'Davet ödülü kodları',
      'level', case when n > 0 or (k > 0 and m < 5) then 'warn' when k = 0 or t < now() + interval '30 days' then 'info' else 'ok' end,
      'detail', case when n > 0 then n || ' ödül kod bekliyor: kod dosyası yükle'
                     when k = 0 then 'Kod havuzu boş: App Store Connect''ten kod üretip yükle'
                     when m < 5 then 'Aylık ürün için ' || m || ' kod kaldı'
                     when t < now() + interval '30 days' then 'Kodların bir kısmının süresi ' || to_char(t at time zone 'Europe/Istanbul', 'DD.MM.YYYY') || ' bitiyor'
                     else m || ' aylık kod hazır' end));
  end if;

  -- silinmeyi bekleyen dosyalar
  select count(*) into n from public.storage_trash where created_at < now() - interval '2 days';
  checks := checks || jsonb_build_array(jsonb_build_object('key', 'storage_trash', 'label', 'Silinecek dosyalar',
    'level', case when n > 0 then 'warn' else 'ok' end,
    'detail', case when n > 0 then n || ' dosya 2 günden uzun süredir silinmeyi bekliyor' else 'Bekleyen yok' end));

  -- hiçbir kayıtta geçmeyen dosyalar (20261222200000_media_cleanup.sql uygulanınca); yalnız sayı, silinmez
  if to_regprocedure('public.media_unlinked_count()') is not null then
    execute 'select public.media_unlinked_count()' into n;
    checks := checks || jsonb_build_array(jsonb_build_object('key', 'media_unlinked', 'label', 'Kaydı olmayan dosyalar',
      'level', case when n > 0 then 'info' else 'ok' end,
      'detail', case when n > 0 then n || ' fotoğraf ya da ses dosyası hiçbir kayıtta geçmiyor' else 'Yok' end));
  end if;

  -- yayındaki yasal metin
  select count(*) into n from public.legal_documents where status = 'published';
  checks := checks || jsonb_build_array(jsonb_build_object('key', 'legal', 'label', 'Yasal metinler',
    'level', case when n = 0 then 'warn' else 'ok' end, 'detail', n || ' metin yayında'));

  select case when bool_or(c ->> 'level' = 'fail') then 'fail' when bool_or(c ->> 'level' = 'warn') then 'warn' else 'ok' end
    into worst from jsonb_array_elements(checks) c;
  return jsonb_build_object('status', worst, 'checked_at', now(), 'checks', checks);
end $$;
revoke execute on function public.ops_health() from public, anon, authenticated;
grant execute on function public.ops_health() to service_role;
