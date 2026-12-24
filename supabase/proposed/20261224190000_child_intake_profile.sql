-- Çocuk profili: tanışma yanıtlarından çocuk başına okunabilir veri (Oguz, 24 Aralık 2026).
-- Yanıtlar intake_answers'ta durmayı sürdürür; profil her okumada oradan üretilir, ikinci kopya tutulmaz
-- (yanıt değişince, silinince ya da çocuk silinince profil de kendiliğinden değişir; dışa aktarma ve saklama kuralı aynı).
-- 1) child_intake_profile_of   iç işlev, istemciye kapalı.
-- 2) child_recommendation_profile   öneri sistemi için. Bayrak intake_recommendations KAPALI: null döner. Bugünkü öneriler
--    (parent-app src/lib/plan.ts: main_goal, other_goals, child_goals, child_routine) değişmez, bunu çağırmaz.
-- 3) clinic_child_profile   uzman için. Bayrak intake_for_clinician KAPALI: null döner. Bayrak açılsa da yalnız tanışma
--    yanıtlarını kapsayan paylaşım onayı (uzman-paylasim-v3) verilmiş çocukta döner; bugünkü v1/v2 onayları kapsamaz.
-- 4) admin_child_profile   yönetim paneli, çocuk kaydının içi. Yalnız owner, gerekçeyle, denetim kaydıyla (admin_intake gibi).
-- Düzey (level) yalnız sıklığın sırasıdır; toplam puan, tanı ya da değerlendirme üretilmez. Sözleşme: durumlar.md P16.1.
-- Tekrar çalıştırılabilir.

insert into public.feature_flags (key, enabled, description) values
  ('intake_recommendations', false, 'Tanışma yanıtlarından çocuk profili öneri sistemine açık (kapalı: 21 Ocak 2027''de karar)'),
  ('intake_for_clinician', false, 'Çocuk profili uzmana açık (kapalı; önce yasal metin ve uzman-paylasim-v3 onayı)')
on conflict (key) do nothing;

create or replace function public.child_intake_profile_of(p_child uuid, p_family boolean default true)
returns jsonb language sql stable security definer set search_path = '' as $$
  with kid as (
    select c.id, c.family_id, c.age_band from public.children c where c.id = p_child
  ), a as (   -- iki ebeveyn aynı soruyu yanıtladıysa en yenisi
    select distinct on (x.question_key) x.question_key as k, x.answer as v, x.updated_at as at
      from public.intake_answers x join kid on x.family_id = kid.family_id
     where x.child_id = kid.id or (p_family and x.child_id is null and x.question_key <> 'heard_from')
     order by x.question_key, x.updated_at desc
  ), freq as (
    select a.k, a.v ->> 0 as v,
           case a.v ->> 0 when 'never' then 0 when 'some_days' then 1 when 'most_days' then 2 when 'every_day' then 3 end as level
      from a
     where a.k in ('child_organizing', 'child_effort_avoid', 'child_waiting', 'child_rules_argue', 'child_tantrums',
                   'child_feelings', 'child_worry', 'child_transitions',
                   'task_conflict_freq', 'reminder_freq', 'prompt_conflict_freq')
  )
  select jsonb_build_object(
    'schema', 'cocuk-profili-v1',
    'child_id', kid.id,
    'age_band', kid.age_band,
    'answered', (select count(*) from a where a.k like 'child\_%'),
    'updated_at', (select max(a.at) from a),
    'routine', (select a.v ->> 0 from a where a.k = 'child_routine'),
    'goals', (select a.v from a where a.k = 'child_goals'),
    'interests', (select a.v from a where a.k = 'child_interests'),
    'motivators', (select a.v from a where a.k = 'child_motivators'),
    'works_with', (select a.v from a where a.k = 'child_therapists'),
    'frequency', coalesce((select jsonb_object_agg(substr(f.k, 7), jsonb_build_object('value', f.v, 'level', f.level))
                             from freq f where f.k like 'child\_%' and f.level is not null), '{}'::jsonb),
    'often', coalesce((select jsonb_agg(substr(f.k, 7) order by f.level desc, f.k)
                         from freq f where f.k like 'child\_%' and f.level >= 2), '[]'::jsonb),
    'answered_at', coalesce((select jsonb_object_agg(a.k, a.at) from a), '{}'::jsonb)
  ) || case when p_family then jsonb_build_object('family', jsonb_build_object(
    'main_goal', (select a.v ->> 0 from a where a.k = 'main_goal'),
    'other_goals', (select a.v from a where a.k = 'other_goals'),
    'frequency', coalesce((select jsonb_object_agg(replace(f.k, '_freq', ''), jsonb_build_object('value', f.v, 'level', f.level))
                             from freq f where f.k not like 'child\_%' and f.level is not null), '{}'::jsonb),
    'relates', coalesce((select jsonb_object_agg(substr(a.k, 8), a.v ->> 0 = 'yes') from a where a.k like 'relate\_%'), '{}'::jsonb)
  )) else '{}'::jsonb end
  from kid
$$;
revoke execute on function public.child_intake_profile_of(uuid, boolean) from public, anon, authenticated;

-- Öneri sistemi: yalnız kendi ailesinin çocuğu; bayrak kapalıyken null
create or replace function public.child_recommendation_profile(p_child uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.children c join public.profiles p on p.family_id = c.family_id
     where c.id = p_child and p.id = auth.uid()) then
    raise exception 'Çocuk bulunamadı' using errcode = '42501';
  end if;
  if not public.flag_on(auth.uid(), 'intake_recommendations') then return null; end if;
  return public.child_intake_profile_of(p_child, true);
end $$;
revoke execute on function public.child_recommendation_profile(uuid) from public, anon;
grant execute on function public.child_recommendation_profile(uuid) to authenticated;

-- Uzman: bağ görünür + bayrak açık + tanışma yanıtlarını kapsayan onay sürümü. Aile soruları verilmez.
create or replace function public.clinic_child_profile(p_child uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not coalesce(public.clinic_sees_child(p_child), false) then
    raise exception 'Çocuk bulunamadı' using errcode = '42501';
  end if;
  if not public.flag_on(auth.uid(), 'intake_for_clinician') then return null; end if;
  if not exists (select 1 from public.clinic_links l
                  where l.child_id = p_child and l.clinic_id = public.my_clinic_id() and l.status = 'active'
                    and public.clinic_link_visible(l.id)
                    and l.consent_version = 'uzman-paylasim-v3') then
    return null;
  end if;
  return public.child_intake_profile_of(p_child, false);
end $$;
revoke execute on function public.clinic_child_profile(uuid) from public, anon;
grant execute on function public.clinic_child_profile(uuid) to authenticated;

-- Yönetim paneli: çocuk kaydının içi. Yalnız owner; her açılış denetim kaydında (aile kaydında görünür).
create or replace function public.admin_child_profile(p_child uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); fam uuid;
begin
  select c.family_id into fam from public.children c where c.id = p_child;
  if fam is null then raise exception 'Çocuk bulunamadı'; end if;
  perform public.admin_log(me, 'intake.child_view', 'family', fam::text, p_reason);
  return public.child_intake_profile_of(p_child, true);
end $$;
revoke execute on function public.admin_child_profile(uuid, text) from public, anon;
grant execute on function public.admin_child_profile(uuid, text) to authenticated;

select public.finite_time_guard_attach();
