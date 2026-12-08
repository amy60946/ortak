-- =====================================================================
-- Huni ve abonelik sağlığı ücretsiz planlara göre (ÖNERİ, 8 Aralık 2026; uygulanmadı). Tekrar çalıştırılabilir.
--   Kullanıcı kararı 8 Aralık 2026 (Koordinatör 4: "Önerini 3 madde içinde uygun buldum uygula"). Deneme düzeni
--   7 Aralık 2026'da kalktı (migrations/20261201120000_free_plans.sql); huni hâlâ deneme adımıyla sayıyordu.
--   1) "Deneme bitti" (trial_end) adımı iki üründe de kalkar (huni kümülatif: bu adım sonrakileri kesiyordu).
--   2) Moyo Mercek: "İlk Etkin eğitim" (first_training; ebeveyn eğitimi kapalıyken zaten yoktu) yerine "İlk rutin önerisi
--      gönderildi" (first_suggestion): uzmanın ya da kendi kliniğinin aileye giden ilk önerisi (clinic_task_suggestions,
--      taslak sayılmaz; zaman = önerinin yazıldığı an, taslaktan gönderilende taslağın yazıldığı an).
--   3) Kıyas göstergesi "Deneme → ücretli" (trial_to_paid) kalkar. Mercek'te yerine "Kayıt → ücretli" (signup_to_paid:
--      aralıkta kayıt olan uzmanlardan bugüne dek mağaza aboneliği alanlar). Moyo Ebeveyn ücretsiz: "İlk ücretli dönem" ve
--      "Yenileme" adımları yalnız ödeme kısıtı açıkken (app_config.billing.enforce) görünür; abonelik sağlığında Moyo için
--      deneme göstergesi yok. trial_to_paid kıyas satırları silinir (kaynakları seed dosyasında durur).
--   Değişen işlevler (önceki tanımlar): funnel_step_defs (20261123210000_parent_training_off.sql);
--   funnel_parent_steps, funnel_clinic_steps (20261121100000_security_audit_fixes.sql); admin_subscription_health,
--   kpi_benchmark_keys, kpi_benchmark_meta (20261120220000_funnel_analytics.sql). admin_funnel, admin_funnel_people
--   ve funnel_depth değişmez (adımları funnel_step_defs'ten alır). Sözleşme: sozlesme/admin.md "Huni, abonelik sağlığı, kıyas".
-- Önkoşul: migrations/20261120220000_funnel_analytics.sql, 20261121100000_security_audit_fixes.sql,
--          20261123210000_parent_training_off.sql.
-- =====================================================================
do $$ begin
  if to_regprocedure('public.funnel_step_defs(text)') is null or to_regprocedure('public.feature_flag_global(text)') is null
     or to_regclass('public.kpi_benchmarks') is null then
    raise exception 'Önce 20261120220000_funnel_analytics.sql ve 20261123210000_parent_training_off.sql çalıştırılmalı';
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 1. Adımlar (anahtarlar sabit; sıra yalnız artan olmalı)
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
    ('clinic', 5, 'survey_done', 'Karşılama anketi', true),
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
-- 2. Kişi başına adım zamanları (deneme sonu yok; Mercek'te ilk rutin önerisi)
-- ---------------------------------------------------------------------
-- Bir ailenin adımlarına ulaştığı ilk zamanlar ({adım: zaman}; ulaşılmayan adım yok). p_now'dan sonrası ve sonsuz zaman sayılmaz.
--   email_verified: aileyi açanın e-posta onayı (yoksa ailedeki ilk onay, yoksa doğrulama anı trial_started_at)
--   game_linked: bağlı çocuk cihazı; zaman tahmini = çocuk satırı ile oyunun anonim hesabından geç olanı (bağlanma anı tutulmuyor)
--   first_done: çocuğun ilk işareti (child_done_at; "Yapamam" sayılmaz) · first_approved: ebeveynin onayı (reviewed_by dolu)
--   active_d7: ebeveynlerden birinin kayıttan 7–13 gün sonra etkin günü (activity_days)
--   paid: mağaza aboneliğinin başlangıcı (family_subscriptions.started_at; source store / web, elle verilen sayılmaz)
--   renewed: TAHMİN — dönem sonu ilk dönemi aşmışsa (aylıkta başlangıç + 2 ay − 3 gün, yıllıkta + 2 yıl − 3 gün); zaman = başlangıç + 1 dönem
create or replace function public.funnel_parent_steps(p_family uuid, p_now timestamptz default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  t timestamptz := coalesce(p_now, now());
  f public.families%rowtype;
  s public.family_subscriptions%rowtype;
  d0 date;
  per interval;
  r jsonb;
begin
  select * into f from public.families where id = p_family;
  if not found then return null; end if;
  d0 := f.created_at::date;
  r := jsonb_build_object(
    'signup', f.created_at,
    'email_verified', coalesce((select u.email_confirmed_at from auth.users u where u.id = f.created_by),
                               (select min(u.email_confirmed_at) from public.profiles p join auth.users u on u.id = p.id
                                 where p.family_id = p_family),
                               f.trial_started_at),
    'child_added', (select min(c.created_at) from public.children c where c.family_id = p_family),
    'game_linked', (select min(greatest(c.created_at, coalesce(u.created_at, c.created_at)))
                      from public.children c left join auth.users u on u.id = c.user_id
                     where c.family_id = p_family and c.user_id is not null),
    'first_routine', (select min(x.created_at) from public.tasks x where x.family_id = p_family),
    'first_done', (select min(x.child_done_at) from public.completions x
                    where x.family_id = p_family and x.child_done_at is not null and x.status <> 'declined'),
    'first_approved', (select min(coalesce(x.reviewed_at, x.created_at)) from public.completions x
                        where x.family_id = p_family and x.status = 'approved' and x.reviewed_by is not null),
    'active_d7', (select min(d.day)::timestamptz from public.activity_days d join public.profiles p on p.id = d.user_id
                   where p.family_id = p_family and d.app = 'parent' and d.day between d0 + 7 and d0 + 13));
  select * into s from public.family_subscriptions
   where family_id = p_family and source in ('store', 'web') and started_at is not null;
  if found then
    per := case when s.billing = 'yearly' then interval '1 year' else interval '1 month' end;
    r := r || jsonb_build_object('paid', s.started_at);
    if s.period_end is not null and s.period_end >= s.started_at + per * 2 - interval '3 days' then
      r := r || jsonb_build_object('renewed', s.started_at + per);
    end if;
  end if;
  return coalesce((select jsonb_object_agg(e.key, e.value) from jsonb_each(r) e
                    where jsonb_typeof(e.value) = 'string' and isfinite((e.value #>> '{}')::timestamptz)
                      and (e.value #>> '{}')::timestamptz <= t), '{}'::jsonb);
end $$;
revoke execute on function public.funnel_parent_steps(uuid, timestamptz) from public, anon, authenticated;

-- Bir uzmanın adımları. "Kendi klinikleri" = uzmanın açtığı alanlar (clinics.created_by: kayıtta açılan klinik + bireysel alan).
--   survey_done: atlanmamış karşılama anketi · first_invite: ilk aile daveti (clinic_invites kind family; satırlar silinmez)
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
    'survey_done', (select s.created_at from public.clinician_surveys s where s.clinician_id = p_user and not s.skipped),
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

-- ---------------------------------------------------------------------
-- 3. Abonelik sağlığı: Moyo'da deneme göstergesi yok; Mercek'te "Kayıt → ücretli" (signup_to_paid).
--    Çıktının öteki alanları aynı (panel eski ve yeni sunucuyla çalışsın diye deneme alanları da duruyor).
-- ---------------------------------------------------------------------
create or replace function public.admin_subscription_health(p_product text, p_from date, p_to date)
returns json language plpgsql stable security definer set search_path = '' as $$
declare
  t timestamptz := now();
  a timestamptz := p_from;
  b timestamptz := p_to + 1;
  wb timestamptz;
  wa timestamptz;
  cfg jsonb := coalesce((select value from public.app_config where key = 'kpi'), '{}'::jsonb);
  bcfg jsonb := public.billing_config();
  pm numeric; py numeric;
  res json;
begin
  perform public.admin_require();
  perform public.funnel_check_args(p_product, p_from, p_to);
  wb := least(b, t);                 -- 30 günlük kayıp penceresi aralığın sonunda (bugünü geçmez)
  wa := wb - interval '30 days';

  if p_product = 'parent' then
    pm := coalesce((cfg ->> 'parent_monthly_try')::numeric, 0);
    py := coalesce((cfg ->> 'parent_yearly_try')::numeric, 0);
    with s as materialized (
      select x.*, case when x.billing = 'yearly' then interval '1 year' else interval '1 month' end as per,
             x.plan = 'premium' and x.status in ('active', 'grace', 'canceled') and (x.period_end is null or x.period_end > t) as live,
             case when x.status in ('expired', 'refunded') then x.updated_at end as ended_at
        from public.family_subscriptions x where x.source in ('store', 'web') and x.started_at is not null
    ), r as materialized (   -- tahmini yenileme anları: başlangıç + k dönem (k ≥ 1), dönem sonunu (+3 gün) aşmayan
      select s.family_id, s.started_at + s.per * k as at, k
        from s cross join lateral generate_series(1, greatest(0, floor(
               extract(epoch from (s.period_end + interval '3 days') - s.started_at) / extract(epoch from s.per))::int - 1)) k
       where s.period_end is not null
    ), f as materialized (
      select fa.id, fa.trial_started_at,
             greatest(fa.trial_started_at + make_interval(days => coalesce(fa.trial_days::int, (bcfg ->> 'trial_days')::int)),
                      coalesce(fa.bonus_until, '-infinity'::timestamptz)) as te,
             exists (select 1 from s where s.family_id = fa.id) as ever_paid,
             exists (select 1 from s where s.family_id = fa.id and s.live) as live
        from public.families fa where fa.trial_started_at is not null
    ), m1 as (select s.* from s where s.billing is distinct from 'yearly' and s.started_at + s.per >= a and s.started_at + s.per < b
                                  and s.started_at + s.per <= t - interval '3 days'),
       y1 as (select s.* from s where s.billing = 'yearly' and s.started_at + s.per >= a and s.started_at + s.per < b
                                  and s.started_at + s.per <= t - interval '3 days'),
       nums as (
      select (select count(*) from s where s.live) as active_paid,
             (select count(*) from s where s.live and s.billing = 'yearly') as yearly,
             (select count(*) from s where s.live and s.billing is distinct from 'yearly') as monthly,
             (select count(*) from f where f.te > t and not f.live) as in_trial,
             (select count(*) from f where f.trial_started_at >= a and f.trial_started_at < b) as trials_started,
             (select count(*) from f where f.te >= a and f.te < b and f.te <= t) as trials_ended,
             (select count(*) from f where f.te >= a and f.te < b and f.te <= t and f.ever_paid) as trial_paid,
             (select count(*) from s where s.started_at >= a and s.started_at < b) as new_paid,
             (select count(*) from s where s.ended_at >= a and s.ended_at < b) as churned,
             (select count(*) from r where r.at >= a and r.at < b and r.at <= t) as renewals,
             (select count(*) from s where s.status = 'refunded' and s.updated_at >= a and s.updated_at < b) as refunds,
             (select count(*) from s where s.status = 'grace' and s.updated_at >= a and s.updated_at < b) as billing_issues,
             (select count(*) from s where s.started_at < wa and (s.ended_at is null or s.ended_at >= wa)) as churn_base,
             (select count(*) from s where s.started_at < wa and s.ended_at >= wa and s.ended_at < wb) as churn_n,
             (select count(*) from m1) as m1_n,
             (select count(*) from m1 where exists (select 1 from r where r.family_id = m1.family_id and r.k = 1)) as m1_renewed,
             (select count(*) from y1) as y1_n,
             (select count(*) from y1 where exists (select 1 from r where r.family_id = y1.family_id and r.k = 1)) as y1_renewed
    )
    select json_build_object(
      'product', p_product, 'from', p_from, 'to', p_to,
      'active_paid', n.active_paid, 'in_trial', n.in_trial,
      'trials_started', n.trials_started, 'trials_ended', n.trials_ended,
      'trial_to_paid_pct', case when n.trials_ended > 0 then round(n.trial_paid * 100.0 / n.trials_ended, 1) end,
      'new_paid', n.new_paid, 'churned', n.churned,
      'churn_pct_30d', case when n.churn_base > 0 then round(n.churn_n * 100.0 / n.churn_base, 1) end,
      'renewals', n.renewals, 'refunds', n.refunds, 'billing_issues', n.billing_issues,
      'mrr_try', round(n.monthly * pm + n.yearly * py / 12, 2),
      'arpu_try', case when n.active_paid > 0 then round((n.monthly * pm + n.yearly * py / 12) / n.active_paid, 2) end,
      'prices_set', pm > 0 and py > 0,
      'by_plan', json_build_array(
         json_build_object('plan', 'premium_monthly', 'active', n.monthly, 'mrr_try', round(n.monthly * pm, 2)),
         json_build_object('plan', 'premium_yearly', 'active', n.yearly, 'mrr_try', round(n.yearly * py / 12, 2))),
      'weekly', (select coalesce(json_agg(json_build_object(
                   'week', to_char(w.wk at time zone 'Europe/Istanbul', 'YYYY-MM-DD'),
                   'trials', (select count(*) from f where f.trial_started_at >= w.wk and f.trial_started_at < w.wk + interval '7 days'),
                   'paid', (select count(*) from s where s.started_at >= w.wk and s.started_at < w.wk + interval '7 days'),
                   'churned', (select count(*) from s where s.ended_at >= w.wk and s.ended_at < w.wk + interval '7 days'))
                   order by w.wk), '[]')
                   from generate_series(date_trunc('week', p_from::timestamp), p_to::timestamp, interval '7 days') g(d)
                   cross join lateral (select g.d at time zone 'Europe/Istanbul' as wk) w),
      'kpis', json_build_object(
         'monthly_churn', public.funnel_kpi(n.churn_n, n.churn_base),
         'monthly_renewal_m1', public.funnel_kpi(n.m1_renewed, n.m1_n),
         'annual_renewal', public.funnel_kpi(n.y1_renewed, n.y1_n),
         'annual_share', public.funnel_kpi(n.yearly, n.active_paid),
         'refund_rate', public.funnel_kpi(n.refunds, n.new_paid + n.renewals),
         'billing_issue_rate', public.funnel_kpi(n.billing_issues, n.active_paid)),
      'notes', json_build_array('Moyo Ebeveyn ücretsiz (7 Aralık 2026): deneme yok; deneme alanları (in_trial, trials_*) eski kayıtlardan',
                                'Moyo aboneliğinin geçmişi tutulmuyor: yenileme dönem sonundan tahmin, kayıp ve iade son güncellemeden',
                                'MRR KDV dahil brüt; mağaza ve RevenueCat payı düşülmedi (admin_kpi_summary mrr_net_try)')
    ) into res from nums n;

  else
    with s as materialized (
      select x.*, p.period, p.price_try, case when p.period = 'yearly' then interval '1 year' else interval '1 month' end as per,
             x.status in ('active', 'canceled') and x.period_end > t as live,
             case when x.status in ('expired', 'refunded') then coalesce(
               (select min(e.created_at) from public.billing_events e
                 where e.source = x.source and e.external_id = x.external_id and e.kind in ('apply:expired', 'apply:refunded')
                   and e.created_at > coalesce((select max(e2.created_at) from public.billing_events e2
                                                 where e2.source = x.source and e2.external_id = x.external_id
                                                   and e2.kind in ('apply:active', 'apply:canceled', 'apply:pending')), '-infinity')),
               x.updated_at) end as ended_at,
             (select min(e.created_at) from public.billing_events e where e.source = x.source and e.external_id = x.external_id
                and e.kind = 'apply:active' and e.payload ->> 'type' = 'RENEWAL') as first_renewal
        from public.billing_subscriptions x join public.billing_plans p on p.id = x.plan_id
       where x.source <> 'manual'
    ), ev as materialized (
      select e.* from public.billing_events e where e.source <> 'manual' and e.created_at >= a and e.created_at < b
    ), k as materialized (   -- uzman başına: kayıt anı, kendi açtığı alanların en geç süreli erişim sonu, mağaza aboneliği
      select m.id, m.created_at,
             (select max(c.trial_ends_at) from public.clinics c where c.created_by = m.id) as te,
             exists (select 1 from s join public.clinics c on c.id = s.clinic_id where c.created_by = m.id) as ever_paid,
             exists (select 1 from s join public.clinics c on c.id = s.clinic_id where c.created_by = m.id and s.live) as live
        from public.clinicians m
    ), m1 as (select s.* from s where s.period = 'monthly' and s.created_at + s.per >= a and s.created_at + s.per < b
                                  and s.created_at + s.per <= t - interval '3 days'),
       y1 as (select s.* from s where s.period = 'yearly' and s.created_at + s.per >= a and s.created_at + s.per < b
                                  and s.created_at + s.per <= t - interval '3 days'),
       nums as (
      select (select count(distinct s.clinic_id) from s where s.live) as active_paid,
             (select count(*) from s where s.live and s.period = 'yearly') as yearly,
             (select count(*) from s where s.live) as live_subs,
             (select coalesce(sum(case when s.period = 'yearly' then s.price_try / 12 else s.price_try end), 0) from s where s.live) as mrr,
             (select count(*) from k where k.te > t and not k.live
                 and exists (select 1 from public.clinics c where c.created_by = k.id and c.plan = 'trial' and c.trial_ends_at > t)) as in_trial,
             (select count(*) from k where k.created_at >= a and k.created_at < b) as trials_started,
             (select count(*) from k where k.te >= a and k.te < b and k.te <= t) as trials_ended,
             (select count(*) from k where k.te >= a and k.te < b and k.te <= t and k.ever_paid) as trial_paid,
             (select count(*) from k where k.created_at >= a and k.created_at < b) as signups,
             (select count(*) from k where k.created_at >= a and k.created_at < b and k.ever_paid) as signup_paid,
             (select count(*) from s where s.created_at >= a and s.created_at < b) as new_paid,
             (select count(*) from s where s.ended_at >= a and s.ended_at < b) as churned,
             (select count(distinct (ev.external_id, ev.created_at::date)) from ev
               where ev.kind = 'apply:active' and ev.payload ->> 'type' = 'RENEWAL') as renewals,
             (select count(*) from s where s.status = 'refunded' and s.ended_at >= a and s.ended_at < b) as refunds,
             (select count(distinct ev.external_id) from ev where ev.kind = 'apply:active' and ev.payload ->> 'type' = 'BILLING_ISSUE') as billing_issues,
             (select count(*) from s where s.created_at < wa and (s.ended_at is null or s.ended_at >= wa)) as churn_base,
             (select count(*) from s where s.created_at < wa and s.ended_at >= wa and s.ended_at < wb) as churn_n,
             (select count(*) from m1) as m1_n,
             (select count(*) from m1 where m1.first_renewal is not null
                 or m1.period_end >= m1.created_at + m1.per * 2 - interval '3 days') as m1_renewed,
             (select count(*) from y1) as y1_n,
             (select count(*) from y1 where y1.first_renewal is not null
                 or y1.period_end >= y1.created_at + y1.per * 2 - interval '3 days') as y1_renewed
    )
    select json_build_object(
      'product', p_product, 'from', p_from, 'to', p_to,
      'active_paid', n.active_paid, 'in_trial', n.in_trial,
      'trials_started', n.trials_started, 'trials_ended', n.trials_ended,
      'trial_to_paid_pct', case when n.trials_ended > 0 then round(n.trial_paid * 100.0 / n.trials_ended, 1) end,
      'new_paid', n.new_paid, 'churned', n.churned,
      'churn_pct_30d', case when n.churn_base > 0 then round(n.churn_n * 100.0 / n.churn_base, 1) end,
      'renewals', n.renewals, 'refunds', n.refunds, 'billing_issues', n.billing_issues,
      'mrr_try', round(n.mrr, 2),
      'arpu_try', case when n.active_paid > 0 then round(n.mrr / n.active_paid, 2) end,
      'prices_set', true,
      'by_plan', (select coalesce(json_agg(json_build_object('plan', p.id, 'active', z.n, 'mrr_try', round(z.mrr, 2)) order by p.sort), '[]')
                    from public.billing_plans p
                    cross join lateral (select count(*) as n,
                                               coalesce(sum(case when s.period = 'yearly' then s.price_try / 12 else s.price_try end), 0) as mrr
                                          from s where s.live and s.plan_id = p.id) z),
      'weekly', (select coalesce(json_agg(json_build_object(
                   'week', to_char(w.wk at time zone 'Europe/Istanbul', 'YYYY-MM-DD'),
                   'trials', (select count(*) from k where k.created_at >= w.wk and k.created_at < w.wk + interval '7 days'),
                   'paid', (select count(*) from s where s.created_at >= w.wk and s.created_at < w.wk + interval '7 days'),
                   'churned', (select count(*) from s where s.ended_at >= w.wk and s.ended_at < w.wk + interval '7 days'))
                   order by w.wk), '[]')
                   from generate_series(date_trunc('week', p_from::timestamp), p_to::timestamp, interval '7 days') g(d)
                   cross join lateral (select g.d at time zone 'Europe/Istanbul' as wk) w),
      'kpis', json_build_object(
         'signup_to_paid', public.funnel_kpi(n.signup_paid, n.signups),
         'monthly_churn', public.funnel_kpi(n.churn_n, n.churn_base),
         'monthly_renewal_m1', public.funnel_kpi(n.m1_renewed, n.m1_n),
         'annual_renewal', public.funnel_kpi(n.y1_renewed, n.y1_n),
         'annual_share', public.funnel_kpi(n.yearly, n.live_subs),
         'refund_rate', public.funnel_kpi(n.refunds, n.new_paid + n.renewals),
         'billing_issue_rate', public.funnel_kpi(n.billing_issues, n.active_paid)),
      'notes', json_build_array('Moyo Mercek: elle verilen üyelik (manual) sayılmaz; kayıt → ücretli: aralıkta kayıt olan uzmanlardan bugüne dek mağaza aboneliği alanlar (yeni kayıt olanlar henüz ödememiş olabilir)',
                                'Süreli erişim (in_trial): panelden verilen süreli sınırsız erişim; deneme alanları (trials_*) eski kayıtlardan',
                                'MRR KDV dahil brüt; mağaza ve RevenueCat payı düşülmedi (admin_kpi_summary mrr_net_try)')
    ) into res from nums n;
  end if;
  return res;
end $$;
revoke execute on function public.admin_subscription_health(text, date, date) from public, anon;
grant execute on function public.admin_subscription_health(text, date, date) to authenticated;

-- ---------------------------------------------------------------------
-- 4. Kıyas anahtarları: trial_to_paid → signup_to_paid (yalnız Mercek'te hesaplanır)
-- ---------------------------------------------------------------------
create or replace function public.kpi_benchmark_keys()
returns text[] language sql immutable set search_path = '' as $$
  select array['store_tap_through', 'store_page_conversion', 'download_to_signup', 'signup_to_activation',
               'signup_to_paid', 'monthly_churn', 'monthly_renewal_m1', 'annual_renewal', 'annual_share',
               'refund_rate', 'billing_issue_rate', 'd1_retention', 'd7_retention', 'd30_retention']
$$;
revoke execute on function public.kpi_benchmark_keys() from public, anon, authenticated;

create or replace function public.kpi_benchmark_meta(p_key text)
returns table (label text, unit text, better text)
language sql immutable set search_path = '' as $$
  select v.label, '%'::text, v.better from (values
    ('store_tap_through', 'App Store gösterim → ürün sayfası', 'high'),
    ('store_page_conversion', 'Ürün sayfası → indirme', 'high'),
    ('download_to_signup', 'İndirme → kayıt', 'high'),
    ('signup_to_activation', 'Kayıt → etkinleşme', 'high'),
    ('signup_to_paid', 'Kayıt → ücretli', 'high'),
    ('monthly_churn', 'Aylık kayıp (30 gün)', 'low'),
    ('monthly_renewal_m1', 'Aylık planda ilk yenileme', 'high'),
    ('annual_renewal', 'Yıllık planda ilk yenileme', 'high'),
    ('annual_share', 'Yıllık plan payı', 'high'),
    ('refund_rate', 'İade oranı', 'low'),
    ('billing_issue_rate', 'Ödeme sorunu oranı', 'low'),
    ('d1_retention', 'G1 elde tutma', 'high'),
    ('d7_retention', 'G7 elde tutma', 'high'),
    ('d30_retention', 'G30 elde tutma', 'high')
  ) v(key, label, better) where v.key = p_key
$$;
revoke execute on function public.kpi_benchmark_meta(text) from public, anon, authenticated;

-- Deneme → ücretli kıyası artık hesaplanmıyor (kaynakları migrations/20261120221000_kpi_benchmarks_seed.sql'de durur).
-- "Kayıt → ücretli" için doğrulanmış kıyas yok; satır eklenmez (panel "kıyas yok" der, owner panelden girer).
delete from public.kpi_benchmarks where key = 'trial_to_paid';
