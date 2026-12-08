-- =====================================================================
-- Moyo Mercek hunisi: karşılama anketini atlayan uzman da "anketi geçti" sayılır (uygulandı 8 Aralık 2026). Tekrar çalıştırılabilir.
--   Kullanıcı kararı 8 Aralık 2026 (Koordinatör 5, seçenek A). 20 Kasım 2026'dan beri anketin her adımı atlanabiliyor
--   ("Geç"); hepsini atlayan uzman için satır skipped = true yazılır. Huni kümülatif olduğu için survey_done adımı yalnız
--   atlanmamış anketi saydığında anketi atlayan uzman kayıttan sonra huniden düşüyor, sonraki adımlar (davet, aile,
--   öneri, ücretli) olduğundan düşük görünüyordu. Bundan sonra adım = karşılama anketi ekranı geçildi (yanıtlı ya da
--   atlanmış; anket satırı yazıldı). Anahtar aynı (survey_done), ad "Karşılama anketi geçildi".
--   Değişen işlevler (önceki tanımlar migrations/20261208120000_funnel_free_plans.sql): funnel_step_defs (yalnız bu adımın
--   adı), funnel_clinic_steps (yalnız survey_done satırı). admin_funnel, admin_funnel_people, funnel_depth değişmez.
-- Önkoşul: migrations/20261208120000_funnel_free_plans.sql.
-- =====================================================================
do $$ begin
  if to_regprocedure('public.funnel_clinic_steps(uuid,timestamp with time zone)') is null
     or to_regprocedure('public.feature_flag_global(text)') is null then
    raise exception 'Önce 20261208120000_funnel_free_plans.sql çalıştırılmalı';
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 1. Adımlar (anahtarlar sabit; yalnız survey_done'ın adı değişti)
-- ---------------------------------------------------------------------
create or replace function public.funnel_step_defs(p_product text)
returns table (ord integer, key text, label text, cohort boolean)
language sql stable security definer set search_path = '' as $$
  select v.ord, v.key, v.label, v.cohort from (values
    ('parent', 1, 'store_impression', 'App Store gösterimi', false),
    ('parent', 2, 'store_page_view', 'Ürün sayfası görüntüleme', false),
    ('parent', 3, 'store_download', 'İndirme', false),
    ('parent', 4, 'signup', 'Kayıt (aile açıldı)', true),
    ('parent', 5, 'email_verified', 'E-posta onaylandı', true),
    ('parent', 6, 'child_added', 'Çocuk eklendi', true),
    ('parent', 7, 'game_linked', 'Moyo Oyun bağlandı', true),
    ('parent', 8, 'first_routine', 'İlk rutin / adım', true),
    ('parent', 9, 'first_done', 'Çocuğun ilk "Yaptım"ı', true),
    ('parent', 10, 'first_approved', 'İlk ebeveyn onayı', true),
    ('parent', 11, 'active_d7', 'İkinci haftada etkin (7–13. gün)', true),
    ('parent', 12, 'paid', 'İlk ücretli dönem', true),
    ('parent', 13, 'renewed', 'Yenileme (ikinci dönem)', true),
    ('clinic', 1, 'store_impression', 'App Store gösterimi', false),
    ('clinic', 2, 'store_page_view', 'Ürün sayfası görüntüleme', false),
    ('clinic', 3, 'store_download', 'İndirme', false),
    ('clinic', 4, 'signup', 'Kayıt (uzman)', true),
    ('clinic', 5, 'survey_done', 'Karşılama anketi geçildi', true),
    ('clinic', 6, 'first_invite', 'İlk aile daveti', true),
    ('clinic', 7, 'family_linked', 'İlk aile bağlandı (paylaşım)', true),
    ('clinic', 8, 'first_suggestion', 'İlk rutin önerisi gönderildi', true),
    ('clinic', 9, 'active_w2', 'İkinci haftada etkin (7–13. gün)', true),
    ('clinic', 10, 'paid', 'İlk ücretli dönem', true),
    ('clinic', 11, 'renewed', 'Yenileme (ikinci dönem)', true)
  ) v(product, ord, key, label, cohort)
  where v.product = p_product
    and (v.product <> 'parent' or v.key not in ('paid', 'renewed')
         or coalesce((public.billing_config() ->> 'enforce')::boolean, false))
  order by v.ord
$$;
revoke execute on function public.funnel_step_defs(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 2. Uzmanın adımları: survey_done = anket satırı (yanıtlı ya da atlanmış)
-- ---------------------------------------------------------------------
-- Bir uzmanın adımları. "Kendi klinikleri" = uzmanın açtığı alanlar (clinics.created_by: kayıtta açılan klinik + bireysel alan).
--   survey_done: karşılama anketi geçildi (yanıtlı ya da atlanmış; clinician_surveys satırı) · first_invite: ilk aile daveti (clinic_invites kind family; satırlar silinmez)
--   family_linked: sorumlusu olduğu ya da kendi kliniğindeki ilk paylaşım (clinic_links.created_at)
--   first_suggestion: kendisinin ya da kendi kliniğinin aileye giden ilk önerisi (clinic_task_suggestions; taslak sayılmaz;
--                     geri çekilip silinen öneri sayılmaz; zaman = satırın yazıldığı an)
--   active_w2: kayıttan 7–13 gün sonra etkin gün
--   paid: kendi kliniğinde ilk mağaza aboneliği (billing_subscriptions, elle verilen sayılmaz)
--   renewed: RevenueCat RENEWAL olayı (billing_events.payload.type) ya da dönem sonu ilk dönemi aşmış (aile ile aynı tahmin)
create or replace function public.funnel_clinic_steps(p_user uuid, p_now timestamptz default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  t timestamptz := coalesce(p_now, now());
  m public.clinicians%rowtype;
  owned uuid[];
  d0 date;
  r jsonb;
begin
  select * into m from public.clinicians where id = p_user;
  if not found then return null; end if;
  owned := array(select c.id from public.clinics c where c.created_by = p_user);
  d0 := m.created_at::date;
  r := jsonb_build_object(
    'signup', m.created_at,
    'survey_done', (select s.created_at from public.clinician_surveys s where s.clinician_id = p_user),
    'first_invite', (select min(i.created_at) from public.clinic_invites i where i.clinician_id = p_user and i.kind = 'family'),
    'family_linked', (select min(l.created_at) from public.clinic_links l
                       where l.clinician_id = p_user or l.clinic_id = any (owned)),
    'first_suggestion', (select min(x.created_at) from public.clinic_task_suggestions x
                          where x.status <> 'draft' and isfinite(x.created_at)
                            and (x.created_by = p_user or x.clinic_id = any (owned))),
    'active_w2', (select min(d.day)::timestamptz from public.activity_days d
                   where d.user_id = p_user and d.app = 'clinic' and d.day between d0 + 7 and d0 + 13),
    'paid', (select min(b.created_at) from public.billing_subscriptions b where b.clinic_id = any (owned) and b.source <> 'manual'),
    'renewed', (select min(coalesce(
                  (select min(e.created_at) from public.billing_events e
                    where e.source = b.source and e.external_id = b.external_id and e.kind = 'apply:active'
                      and e.payload ->> 'type' = 'RENEWAL'),
                  case when b.period_end >= b.created_at + (case when p.period = 'yearly' then interval '1 year' else interval '1 month' end) * 2
                                            - interval '3 days'
                       then b.created_at + case when p.period = 'yearly' then interval '1 year' else interval '1 month' end end))
                  from public.billing_subscriptions b join public.billing_plans p on p.id = b.plan_id
                 where b.clinic_id = any (owned) and b.source <> 'manual'));
  return coalesce((select jsonb_object_agg(e.key, e.value) from jsonb_each(r) e
                    where jsonb_typeof(e.value) = 'string' and isfinite((e.value #>> '{}')::timestamptz)
                      and (e.value #>> '{}')::timestamptz <= t), '{}'::jsonb);
end $$;
revoke execute on function public.funnel_clinic_steps(uuid, timestamptz) from public, anon, authenticated;
