-- Yönetim paneli hata turu, 2. bölüm (27 Aralık 2026): Müşteriler, Huni, Öneriler, Analiz.
-- Yalnız var olan işlevlerin gövdesi değişir; imza, tablo ve yetki aynı kalır. Tekrar çalıştırılabilir. Test: test_panel_analysis_fixes.sql.

-- 1. Müşteriler: boş değer her sıralamada sonda; aktif gün en çok 30; ebeveyn, takma adı varken gerçek adıyla da bulunur; klinikte "Bitiş" görünen tarihe göre
create or replace function public.admin_customers(p_app text, p_segment text default 'all', p_q text default '',
                                                  p_sort text default 'created_at', p_desc boolean default true,
                                                  p_limit integer default 50, p_offset integer default 0)
returns json language plpgsql stable security definer set search_path = '' as $$
declare
  q text := lower(btrim(coalesce(p_q, '')));
  qq text;
  lim integer := least(greatest(coalesce(p_limit, 50), 1), 500);
  off integer := greatest(coalesce(p_offset, 0), 0);
  seg text := coalesce(nullif(p_segment, ''), 'all');
  srt text := coalesce(nullif(p_sort, ''), 'created_at');
  allowed text[];
  segs text[];
  d30 timestamptz := now() - interval '30 days';
  lim_free integer := coalesce((select (c.value ->> 'max_families')::int from public.app_config c where c.key = 'clinic_free'), 5);
  rows jsonb;
begin
  perform public.admin_require();
  if p_app not in ('parent', 'child', 'clinic') then raise exception 'Geçersiz uygulama'; end if;
  qq := '%' || replace(replace(replace(q, '\', '\\'), '%', '\%'), '_', '\_') || '%';

  if p_app = 'parent' then
    allowed := array['created_at', 'name', 'state', 'trial_ends_at', 'period_end', 'children', 'linked', 'last_seen',
                     'active_days_30', 'tasks_30', 'approved_30', 'pending_reviews', 'clinic_links'];
    segs := array['all', 'new', 'trial', 'trial_ending', 'premium', 'clinic', 'expired', 'pending', 'inactive', 'at_risk', 'no_child', 'no_device'];
    with f as materialized (
      select fa.id, fa.name, fa.created_at, public.family_access_of(fa.id) as acc,
             (select jsonb_agg(jsonb_build_object('id', p.id, 'name', coalesce(nullif(p.nickname, ''), p.name), 'email', u.email::text)
                                order by p.created_at)
                from public.profiles p left join auth.users u on u.id = p.id where p.family_id = fa.id) as parents,
              (select string_agg(p.name, ' ') from public.profiles p where p.family_id = fa.id and nullif(p.nickname, '') is not null) as parents_hay,
             (select count(*) from public.children c where c.family_id = fa.id) as children,
             (select count(*) from public.children c where c.family_id = fa.id and c.user_id is not null) as linked,
             (select max(a.last_seen_at) from public.user_activity a join public.profiles p on p.id = a.user_id
               where p.family_id = fa.id and a.app = 'parent') as last_seen,
             (select count(distinct d.day) from public.activity_days d join public.profiles p on p.id = d.user_id
               where p.family_id = fa.id and d.app = 'parent' and d.day > current_date - 30) as active_days_30,
             (select count(*) from public.tasks t where t.family_id = fa.id and t.created_at >= d30) as tasks_30,
             (select count(*) from public.completions c where c.family_id = fa.id and c.status = 'approved' and c.created_at >= d30) as approved_30,
             (select count(*) from public.completions c where c.family_id = fa.id and c.status = 'pending') as pending_reviews,
             (select count(*) from public.clinic_links l where l.family_id = fa.id and l.status = 'active') as clinic_links,
             exists (select 1 from public.push_tokens t join public.profiles p on p.id = t.user_id
                      where p.family_id = fa.id and t.app = 'parent') as push
        from public.families fa
    ), r as (
      select jsonb_build_object(
               'id', f.id, 'name', f.name, 'created_at', f.created_at, 'parents', coalesce(f.parents, '[]'::jsonb),
               'state', f.acc ->> 'state', 'plan', f.acc ->> 'plan', 'trial_ends_at', f.acc -> 'trial_ends_at',
               'days_left', f.acc -> 'days_left', 'period_end', f.acc -> 'period_end', 'auto_renew', f.acc -> 'auto_renew',
               'children', f.children, 'linked', f.linked, 'last_seen', f.last_seen, 'active_days_30', f.active_days_30,
               'tasks_30', f.tasks_30, 'approved_30', f.approved_30, 'pending_reviews', f.pending_reviews,
               'clinic_links', f.clinic_links, 'push', f.push) as j,
             array_remove(array[
               'all',
               case when f.created_at >= now() - interval '7 days' then 'new' end,
               case when f.acc ->> 'state' = 'trial' then 'trial' end,
               case when f.acc ->> 'state' = 'trial' and coalesce((f.acc ->> 'days_left')::int, 99) <= 3 then 'trial_ending' end,
               case when f.acc ->> 'state' = 'premium' then 'premium' end,
               case when f.acc ->> 'state' = 'clinic' then 'clinic' end,
               case when f.acc ->> 'state' = 'expired' then 'expired' end,
               case when f.acc ->> 'state' = 'pending' then 'pending' end,
               case when f.last_seen is null or f.last_seen < now() - interval '14 days' then 'inactive' end,
               case when f.acc ->> 'state' in ('trial', 'premium') and (f.last_seen is null or f.last_seen < now() - interval '7 days') then 'at_risk' end,
               case when f.children = 0 then 'no_child' end,
               case when f.children > 0 and f.linked = 0 then 'no_device' end], null) as tags,
             lower(coalesce(f.name, '') || ' ' || f.id::text || ' ' ||
                   coalesce((select string_agg(coalesce(x ->> 'name', '') || ' ' || coalesce(x ->> 'email', ''), ' ')
                               from jsonb_array_elements(f.parents) x), '') || ' ' || coalesce(f.parents_hay, '')) as hay
        from f
    )
    select jsonb_build_object(
      'total', (select count(*) from r where seg = any(r.tags) and (q = '' or r.hay like qq)),
      'segments', (select jsonb_object_agg(s, coalesce(z.n, 0)) from unnest(segs) s left join (select t, count(*) as n from r, unnest(r.tags) t where q = '' or r.hay like qq group by 1) z on z.t = s),
      'rows', coalesce((select jsonb_agg(x.j) from (
          select r.j from r where seg = any(r.tags) and (q = '' or r.hay like qq)
           order by case when p_desc then nullif(r.j -> srt, 'null'::jsonb) end desc nulls last, case when not p_desc then nullif(r.j -> srt, 'null'::jsonb) end asc nulls last, r.j ->> 'id'
           limit lim offset off) x), '[]'::jsonb))
      into rows;

  elsif p_app = 'child' then
    allowed := array['created_at', 'name', 'family', 'age_band', 'last_seen', 'active_days_30', 'level', 'coins', 'done_30', 'approved_30'];
    segs := array['all', 'new', 'linked', 'unlinked', 'active_7', 'inactive', 'clinic'];
    with c as materialized (
      select ch.id, ch.name, ch.avatar, ch.age_band, ch.created_at, ch.family_id, fa.name as family, ch.user_id is not null as linked,
             (select a.last_seen_at from public.user_activity a where a.user_id = ch.user_id and a.app = 'child') as last_seen,
             (select a.app_version from public.user_activity a where a.user_id = ch.user_id and a.app = 'child') as app_version,
             (select count(distinct d.day) from public.activity_days d where d.user_id = ch.user_id and d.app = 'child' and d.day > current_date - 30) as active_days_30,
             public.child_level(ch.id) as level,
             (select coalesce(sum(l.amount), 0) from public.coin_ledger l where l.child_id = ch.id) as coins,
             (select count(*) from public.completions m where m.child_id = ch.id and m.child_done_at >= d30) as done_30,
             (select count(*) from public.completions m where m.child_id = ch.id and m.status = 'approved' and m.created_at >= d30) as approved_30,
             exists (select 1 from public.clinic_links l where l.child_id = ch.id and l.status = 'active') as clinic,
             (select string_agg(coalesce(u.email::text, '') || ' ' || coalesce(p.nickname, '') || ' ' || coalesce(p.name, ''), ' ')
                from public.profiles p left join auth.users u on u.id = p.id where p.family_id = ch.family_id) as parents_hay
        from public.children ch join public.families fa on fa.id = ch.family_id
    ), r as (
      select jsonb_build_object(
               'id', c.id, 'name', c.name, 'avatar', c.avatar, 'age_band', c.age_band, 'created_at', c.created_at,
               'family_id', c.family_id, 'family', c.family, 'linked', c.linked, 'last_seen', c.last_seen, 'app_version', c.app_version,
               'active_days_30', c.active_days_30, 'level', c.level, 'coins', c.coins, 'done_30', c.done_30,
               'approved_30', c.approved_30, 'clinic', c.clinic) as j,
             array_remove(array[
               'all',
               case when c.created_at >= now() - interval '7 days' then 'new' end,
               case when c.linked then 'linked' else 'unlinked' end,
               case when c.last_seen >= now() - interval '7 days' then 'active_7' end,
               case when c.linked and (c.last_seen is null or c.last_seen < now() - interval '14 days') then 'inactive' end,
               case when c.clinic then 'clinic' end], null) as tags,
             lower(coalesce(c.name, '') || ' ' || coalesce(c.family, '') || ' ' || c.id::text || ' ' || coalesce(c.parents_hay, '')) as hay
        from c
    )
    select jsonb_build_object(
      'total', (select count(*) from r where seg = any(r.tags) and (q = '' or r.hay like qq)),
      'segments', (select jsonb_object_agg(s, coalesce(z.n, 0)) from unnest(segs) s left join (select t, count(*) as n from r, unnest(r.tags) t where q = '' or r.hay like qq group by 1) z on z.t = s),
      'rows', coalesce((select jsonb_agg(x.j) from (
          select r.j from r where seg = any(r.tags) and (q = '' or r.hay like qq)
           order by case when p_desc then nullif(r.j -> srt, 'null'::jsonb) end desc nulls last, case when not p_desc then nullif(r.j -> srt, 'null'::jsonb) end asc nulls last, r.j ->> 'id'
           limit lim offset off) x), '[]'::jsonb))
      into rows;

  else
    allowed := array['created_at', 'name', 'state', 'trial_ends_at', 'period_end', 'ends_at', 'members', 'clients', 'families', 'locked',
                     'invites_30', 'shared_30', 'suggestions_30', 'notes_30', 'last_seen', 'active_days_30'];
    segs := array['all', 'new', 'trial', 'trial_ending', 'paid', 'manual', 'free', 'over_limit', 'expired', 'no_clients',
                  'inactive', 'at_risk'];
    with k as materialized (
      select cl.id, cl.name, cl.plan, cl.seat_limit, cl.created_at, cl.trial_ends_at, cl.period_end,
             public.clinic_billing_state(cl.id) as state,
             (select jsonb_build_object('id', m.id, 'name', m.name, 'email', u.email::text)
                from public.clinic_members cm join public.clinicians m on m.id = cm.clinician_id
                left join auth.users u on u.id = m.id
               where cm.clinic_id = cl.id and cm.status = 'active' order by (cm.role <> 'owner'), cm.joined_at limit 1) as owner,
             (select count(*) from public.clinic_members cm where cm.clinic_id = cl.id and cm.status = 'active') as members,
             (select count(*) from public.clinic_members cm join public.clinicians m on m.id = cm.clinician_id
               where cm.clinic_id = cl.id and cm.status = 'active' and m.verified_at is not null) as verified,
             (select count(distinct l.child_id) from public.clinic_links l where l.clinic_id = cl.id and l.status = 'active') as clients,
             (select count(distinct l.family_id) from public.clinic_links l where l.clinic_id = cl.id and l.status = 'active') as families,
             (select count(*) from public.clinic_invites i where i.clinic_id = cl.id and i.kind = 'family' and i.created_at >= d30) as invites_30,
             (select count(*) from public.clinic_invites i where i.clinic_id = cl.id and i.kind = 'family' and i.used_at >= d30) as shared_30,
             (select count(*) from public.clinic_task_suggestions s where s.clinic_id = cl.id and s.created_at >= d30) as suggestions_30,
             (select count(*) from public.clinic_notes n where n.clinic_id = cl.id and n.created_at >= d30) as notes_30,
             (select max(a.last_seen_at) from public.user_activity a join public.clinic_members cm on cm.clinician_id = a.user_id
               where cm.clinic_id = cl.id and cm.status = 'active' and a.app = 'clinic') as last_seen,
             (select count(distinct d.day) from public.activity_days d join public.clinic_members cm on cm.clinician_id = d.user_id
               where cm.clinic_id = cl.id and cm.status = 'active' and d.app = 'clinic' and d.day > current_date - 30) as active_days_30,
             (select string_agg(coalesce(m.name, '') || ' ' || coalesce(u.email::text, ''), ' ')
                from public.clinic_members cm join public.clinicians m on m.id = cm.clinician_id
                left join auth.users u on u.id = m.id where cm.clinic_id = cl.id and cm.status = 'active') as members_hay
        from public.clinics cl
    ), k2 as (
      select k.*, case when k.state = 'free' then lim_free end as family_limit,
             case when k.state = 'free' then greatest(k.families - lim_free, 0) else 0 end as locked
        from k
    ), r as (
      select jsonb_build_object(
               'id', k2.id, 'name', k2.name, 'plan', k2.plan, 'state', k2.state, 'created_at', k2.created_at,
               'trial_ends_at', k2.trial_ends_at, 'period_end', k2.period_end,
                'ends_at', case when k2.state = 'trial' then k2.trial_ends_at else k2.period_end end, 'seat_limit', k2.seat_limit,
               'owner', k2.owner, 'members', k2.members, 'verified', k2.verified, 'clients', k2.clients,
               'families', k2.families, 'locked', k2.locked, 'family_limit', k2.family_limit,
               'invites_30', k2.invites_30, 'shared_30', k2.shared_30, 'suggestions_30', k2.suggestions_30,
               'notes_30', k2.notes_30, 'last_seen', k2.last_seen, 'active_days_30', k2.active_days_30) as j,
             array_remove(array[
               'all',
               case when k2.created_at >= now() - interval '7 days' then 'new' end,
               case when k2.state = 'trial' then 'trial' end,
               case when k2.state = 'trial' and k2.trial_ends_at <= now() + interval '3 days' then 'trial_ending' end,
               case when k2.state = 'paid' then 'paid' end,
               case when k2.state = 'manual' then 'manual' end,
               case when k2.state = 'free' then 'free' end,
               case when k2.locked > 0 then 'over_limit' end,
               case when k2.state = 'expired' then 'expired' end,
               case when k2.clients = 0 then 'no_clients' end,
               case when k2.last_seen is null or k2.last_seen < now() - interval '14 days' then 'inactive' end,
               case when k2.state in ('trial', 'paid') and (k2.last_seen is null or k2.last_seen < now() - interval '7 days') then 'at_risk' end], null) as tags,
             lower(coalesce(k2.name, '') || ' ' || k2.id::text || ' ' || coalesce(k2.members_hay, '')) as hay
        from k2
    )
    select jsonb_build_object(
      'total', (select count(*) from r where seg = any(r.tags) and (q = '' or r.hay like qq)),
      'segments', (select jsonb_object_agg(s, coalesce(z.n, 0)) from unnest(segs) s left join (select t, count(*) as n from r, unnest(r.tags) t where q = '' or r.hay like qq group by 1) z on z.t = s),
      'rows', coalesce((select jsonb_agg(x.j) from (
          select r.j from r where seg = any(r.tags) and (q = '' or r.hay like qq)
           order by case when p_desc then nullif(r.j -> srt, 'null'::jsonb) end desc nulls last, case when not p_desc then nullif(r.j -> srt, 'null'::jsonb) end asc nulls last, r.j ->> 'id'
           limit lim offset off) x), '[]'::jsonb))
      into rows;
  end if;

  if not (srt = any(allowed)) then raise exception 'Geçersiz sıralama: %', srt; end if;
  if not (seg = any(segs)) then raise exception 'Geçersiz kesim: %', seg; end if;
  return rows::json;
end $$;

-- 2. Özet sayıları: "aktif çocuk" seçilen gün sayısı kadar sayılır (bir gün fazla değil), DAU/WAU/MAU ile aynı ölçü
create or replace function public.admin_kpi_summary(p_days integer default 30)
returns json language plpgsql stable security definer set search_path = '' as $$
declare
  d integer := least(greatest(coalesce(p_days, 30), 1), 365);
  since timestamptz := now() - make_interval(days => d);
  cfg jsonb := coalesce((select value from public.app_config where key = 'kpi'), '{}'::jsonb);
  bcfg jsonb := public.billing_config();
  fee numeric := 1 - coalesce((cfg ->> 'store_fee_pct')::numeric, 15) / 100;
  rc numeric := 1 - coalesce((cfg ->> 'revenuecat_pct')::numeric, 1) / 100;
  pm integer; py integer; mrr_parent numeric; mrr_clinic numeric;
  trial_ended integer; trial_paid integer;
begin
  perform public.admin_require();
  select count(*) filter (where billing = 'monthly'), count(*) filter (where billing = 'yearly') into pm, py
    from public.family_subscriptions
   where source = 'store' and plan = 'premium' and status in ('active', 'grace', 'canceled') and (period_end is null or period_end > now());
  mrr_parent := pm * coalesce((cfg ->> 'parent_monthly_try')::numeric, 0) + py * coalesce((cfg ->> 'parent_yearly_try')::numeric, 0) / 12;
  select coalesce(sum(case when p.period = 'monthly' then p.price_try else p.price_try / 12 end), 0) into mrr_clinic
    from public.billing_subscriptions s join public.billing_plans p on p.id = s.plan_id
   where s.source <> 'manual' and s.status in ('active', 'canceled') and s.period_end > now();
  -- Denemesi son d günde biten aileler ve bunlardan bugün mağaza premium olanlar
  select count(*), count(*) filter (where exists (select 1 from public.family_subscriptions s where s.family_id = f.id
                                                    and s.source = 'store' and s.plan = 'premium'))
    into trial_ended, trial_paid
    from public.families f
   where f.trial_started_at is not null
     and f.trial_started_at + make_interval(days => (bcfg ->> 'trial_days')::int) between since and now();

  return json_build_object(
    'days', d,
    'totals', json_build_object(
      'families', (select count(*) from public.families),
      'parents', (select count(*) from public.profiles),
      'children', (select count(*) from public.children),
      'children_linked', (select count(*) from public.children where user_id is not null),
      'clinics', (select count(*) from public.clinics),
      'clinicians', (select count(*) from public.clinicians)),
    'active', (select coalesce(json_object_agg(x.app, json_build_object('dau', x.dau, 'wau', x.wau, 'mau', x.mau,
                 'stickiness', case when x.mau > 0 then round(x.dau::numeric / x.mau, 3) end)), '{}')
                 from (select a.app,
                              count(distinct a.user_id) filter (where a.day = current_date) as dau,
                              count(distinct a.user_id) filter (where a.day > current_date - 7) as wau,
                              count(distinct a.user_id) filter (where a.day > current_date - 30) as mau
                         from public.activity_days a where a.day > current_date - 30 group by a.app) x),
    'new', json_build_object(
      'families', (select count(*) from public.families where created_at >= since),
      'children_linked', (select count(*) from public.user_activity where app = 'child' and first_seen_at >= since),
      'clinics', (select count(*) from public.clinics where created_at >= since),
      'clinicians', (select count(*) from public.clinicians where created_at >= since)),
    'revenue', json_build_object(
      'parent_monthly', pm, 'parent_yearly', py,
      'parent_manual', (select count(*) from public.family_subscriptions where source = 'manual' and plan = 'premium'
                          and (period_end is null or period_end > now())),
      'clinic_paid', (select count(distinct s.clinic_id) from public.billing_subscriptions s
                        where s.source <> 'manual' and s.status in ('active', 'canceled') and s.period_end > now()),
      'clinic_manual', (select count(distinct s.clinic_id) from public.billing_subscriptions s
                          where s.source = 'manual' and s.status in ('active', 'canceled') and s.period_end > now()),
      'clinic_trial', (select count(*) from public.clinics where plan = 'trial' and trial_ends_at > now()),
      'mrr_gross_try', round(mrr_parent + mrr_clinic, 2),
      'mrr_net_try', round((mrr_parent + mrr_clinic) * fee * rc, 2),
      'parent_prices_set', coalesce((cfg ->> 'parent_monthly_try')::numeric, 0) > 0),
    'trial', json_build_object(
      'families_in_trial', (select count(*) from public.families f where f.trial_started_at is not null
                              and f.trial_started_at + make_interval(days => (bcfg ->> 'trial_days')::int) > now()),
      'ended', trial_ended, 'converted', trial_paid,
      'conversion', case when trial_ended > 0 then round(trial_paid::numeric / trial_ended, 3) end),
    'churn', json_build_object(
      'parent', (select count(*) from public.family_subscriptions where source = 'store' and status in ('expired', 'refunded')
                   and updated_at >= since),
      'parent_refunds', (select count(*) from public.family_subscriptions where source = 'store' and status = 'refunded'
                           and updated_at >= since),
      'clinic', (select count(distinct clinic_id) from public.billing_events where kind in ('apply:expired', 'apply:refunded')
                   and source <> 'manual' and created_at >= since)),
    'engagement', json_build_object(
      'tasks_created', (select count(*) from public.tasks where created_at >= since),
      'completions', (select count(*) from public.completions where created_at >= since),
      'approved', (select count(*) from public.completions where created_at >= since and status = 'approved'),
      'approval_rate', (select case when count(*) > 0 then round(count(*) filter (where status = 'approved')::numeric / count(*), 3) end
                          from public.completions where created_at >= since),
      'median_review_minutes', (select round((percentile_cont(0.5) within group (
                                   order by extract(epoch from reviewed_at - coalesce(child_done_at, created_at)) / 60))::numeric, 1)
                                  from public.completions where reviewed_at is not null and created_at >= since
                                   and isfinite(reviewed_at) and isfinite(created_at) and (child_done_at is null or isfinite(child_done_at))),
      'active_children', (select count(distinct user_id) from public.activity_days where app = 'child' and day > current_date - d),
      'notifications_read_rate', (select case when count(*) > 0 then round(count(read_at)::numeric / count(*), 3) end
                                    from public.notifications where created_at >= since),
      'push_users', (select count(distinct user_id) from public.push_tokens)),
    'clinic', json_build_object(
      'active_links', (select count(*) from public.clinic_links where status = 'active'),
      'clinics_with_clients', (select count(distinct clinic_id) from public.clinic_links where status = 'active'),
      'suggestions', (select count(*) from public.clinic_task_suggestions where created_at >= since),
      'notes', (select count(*) from public.clinic_notes where created_at >= since),
      'consent_revoked', (select count(*) from public.clinic_links where revoked_at >= since))
  );
end $$;

-- 3. Uygulama kartları: aynı düzeltme
create or replace function public.admin_kpi_apps(p_days integer default 30)
returns json language plpgsql stable security definer set search_path = '' as $$
declare
  d integer := least(greatest(coalesce(p_days, 30), 1), 365);
  since timestamptz := now() - make_interval(days => d);
  cfg jsonb := coalesce((select value from public.app_config where key = 'kpi'), '{}'::jsonb);
  bcfg jsonb := public.billing_config();
  net numeric := (1 - coalesce((cfg ->> 'store_fee_pct')::numeric, 15) / 100) * (1 - coalesce((cfg ->> 'revenuecat_pct')::numeric, 1) / 100);
  pm integer; py integer; mrr_p numeric; mrr_c numeric; t_end integer; t_paid integer;
begin
  perform public.admin_require();
  select count(*) filter (where billing = 'monthly'), count(*) filter (where billing = 'yearly') into pm, py
    from public.family_subscriptions
   where source = 'store' and plan = 'premium' and status in ('active', 'grace', 'canceled') and (period_end is null or period_end > now());
  mrr_p := pm * coalesce((cfg ->> 'parent_monthly_try')::numeric, 0) + py * coalesce((cfg ->> 'parent_yearly_try')::numeric, 0) / 12;
  select coalesce(sum(case when p.period = 'monthly' then p.price_try else p.price_try / 12 end), 0) into mrr_c
    from public.billing_subscriptions s join public.billing_plans p on p.id = s.plan_id
   where s.source <> 'manual' and s.status in ('active', 'canceled') and s.period_end > now();
  select count(*), count(*) filter (where exists (select 1 from public.family_subscriptions s where s.family_id = f.id
                                                    and s.source = 'store' and s.plan = 'premium'))
    into t_end, t_paid
    from public.families f
   where f.trial_started_at is not null
     and f.trial_started_at + make_interval(days => (bcfg ->> 'trial_days')::int) between since and now();

  return json_build_object(
    'days', d,
    'parent', json_build_object(
      'families', (select count(*) from public.families),
      'parents', (select count(*) from public.profiles),
      'new_families', (select count(*) from public.families where created_at >= since),
      'in_trial', (select count(*) from public.families f where f.trial_started_at is not null
                     and f.trial_started_at + make_interval(days => (bcfg ->> 'trial_days')::int) > now()),
      'trial_ended', t_end, 'trial_converted', t_paid,
      'trial_conversion', case when t_end > 0 then round(t_paid::numeric / t_end, 3) end,
      'subscribers_monthly', pm, 'subscribers_yearly', py,
      'manual_premium', (select count(*) from public.family_subscriptions where source = 'manual' and plan = 'premium'
                           and (period_end is null or period_end > now())),
      'mrr_gross_try', round(mrr_p, 2), 'mrr_net_try', round(mrr_p * net, 2),
      'prices_set', coalesce((cfg ->> 'parent_monthly_try')::numeric, 0) > 0,
      'churn', (select count(*) from public.family_subscriptions where source = 'store' and status in ('expired', 'refunded') and updated_at >= since),
      'refunds', (select count(*) from public.family_subscriptions where source = 'store' and status = 'refunded' and updated_at >= since),
      'tasks_created', (select count(*) from public.tasks where created_at >= since),
      'approved', (select count(*) from public.completions where created_at >= since and status = 'approved'),
      'approval_rate', (select case when count(*) > 0 then round(count(*) filter (where status = 'approved')::numeric / count(*), 3) end
                          from public.completions where created_at >= since),
      'median_review_minutes', (select round((percentile_cont(0.5) within group (
                                   order by extract(epoch from reviewed_at - coalesce(child_done_at, created_at)) / 60))::numeric, 1)
                                  from public.completions where reviewed_at is not null and created_at >= since
                                   and isfinite(reviewed_at) and isfinite(created_at) and (child_done_at is null or isfinite(child_done_at))),
      'rewards_given', (select count(*) from public.reward_requests where status = 'approved' and decided_at >= since),
      'families_with_clinic', (select count(distinct family_id) from public.clinic_links where status = 'active'),
      'notifications_read_rate', (select case when count(*) > 0 then round(count(read_at)::numeric / count(*), 3) end
                                    from public.notifications where app = 'parent' and created_at >= since),
      'push_users', (select count(distinct user_id) from public.push_tokens where app = 'parent')),
    'child', json_build_object(
      'children', (select count(*) from public.children),
      'linked', (select count(*) from public.children where user_id is not null),
      'new_linked', (select count(*) from public.user_activity where app = 'child' and first_seen_at >= since),
      'active', (select count(distinct user_id) from public.activity_days where app = 'child' and day > current_date - d),
      'done_marked', (select count(*) from public.completions where child_done_at >= since),
      'approved', (select count(*) from public.completions where created_at >= since and status = 'approved'),
      'reward_requests', (select count(*) from public.reward_requests where created_at >= since),
      'notifications_read_rate', (select case when count(*) > 0 then round(count(read_at)::numeric / count(*), 3) end
                                    from public.notifications where app = 'child' and created_at >= since),
      'push_users', (select count(distinct user_id) from public.push_tokens where app = 'child')),
    'clinic', json_build_object(
      'clinics', (select count(*) from public.clinics),
      'clinicians', (select count(*) from public.clinicians),
      'new_clinics', (select count(*) from public.clinics where created_at >= since),
      'new_clinicians', (select count(*) from public.clinicians where created_at >= since),
      'paid', (select count(distinct s.clinic_id) from public.billing_subscriptions s
                 where s.source <> 'manual' and s.status in ('active', 'canceled') and s.period_end > now()),
      'manual', (select count(distinct s.clinic_id) from public.billing_subscriptions s
                   where s.source = 'manual' and s.status in ('active', 'canceled') and s.period_end > now()),
      'in_trial', (select count(*) from public.clinics where plan = 'trial' and trial_ends_at > now()),
      'mrr_gross_try', round(mrr_c, 2), 'mrr_net_try', round(mrr_c * net, 2),
      'churn', (select count(distinct clinic_id) from public.billing_events where kind in ('apply:expired', 'apply:refunded')
                  and source <> 'manual' and created_at >= since),
      'active_links', (select count(*) from public.clinic_links where status = 'active'),
      'clinics_with_clients', (select count(distinct clinic_id) from public.clinic_links where status = 'active'),
      'suggestions', (select count(*) from public.clinic_task_suggestions where created_at >= since),
      'notes', (select count(*) from public.clinic_notes where created_at >= since),
      'consent_revoked', (select count(*) from public.clinic_links where revoked_at >= since),
      'notifications_read_rate', (select case when count(*) > 0 then round(count(read_at)::numeric / count(*), 3) end
                                    from public.notifications where app = 'clinic' and created_at >= since),
      'push_users', (select count(distinct user_id) from public.push_tokens where app = 'clinic')),
    'total', json_build_object('mrr_gross_try', round(mrr_p + mrr_c, 2), 'mrr_net_try', round((mrr_p + mrr_c) * net, 2))
  );
end $$;

-- 4. Huni kişi listesi: eski huniyle aynı yetki (Destek ve Sahip)
create or replace function public.admin_funnel_stage_people(p_product text, p_step text, p_from date, p_to date, p_limit integer default 50)
returns jsonb language plpgsql security definer set search_path = '' set statement_timeout = '50s' as $$
declare lim integer := least(greatest(coalesce(p_limit, 50), 1), 500); o integer; res jsonb;
begin
  perform public.admin_require(array['support']);
  perform public.funnel_stage_check(p_product, p_from, p_to);
  if p_product = 'child' then raise exception 'Çocuk uygulamasında kişi listesi yoktur'; end if;
  select d.ord into o from public.funnel_stage_defs(p_product) d where d.key = p_step and d.main and d.key not like 'store\_%';
  if o is null then raise exception 'Geçersiz adım'; end if;
  perform public.funnel_stage_load(p_product, p_from, p_to, p_from);
  with dp as (select s.id, max(d.ord) as d from pg_temp.fs s join public.funnel_stage_defs(p_product) d on d.key = s.key and d.main group by 1),
  y as materialized (select c.id, c.at, z.at as reached from pg_temp.fc c join dp on dp.id = c.id left join pg_temp.fs z on z.id = c.id and z.key = p_step where c.per = 1 and dp.d = o)
  select coalesce(jsonb_agg(q.j order by q.seen desc nulls last, q.at desc), '[]'::jsonb) into res from (
    select y.at, (t.j ->> 'last_seen')::timestamptz as seen,
           jsonb_build_object('id', y.id, 'id_short', left(y.id::text, 8), 'kind', case when p_product = 'parent' then 'family' else 'user' end, 'joined_at', y.at, 'reached', y.reached,
             'last_event', t.j ->> 'last_event', 'last_screen', t.j ->> 'last_screen', 'last_seen', (t.j ->> 'last_seen')::timestamptz,
             'state', case when p_product = 'parent' then public.family_access_of(y.id) ->> 'state' else public.clinic_billing_state((select c.clinic_id from public.clinicians c where c.id = y.id)) end) as j
      from y cross join lateral (select public.funnel_person_trace(p_product, y.id) as j) t
     order by 2 desc nulls last, 1 desc limit lim) q;
  return res;
end $$;

-- 5. Mağaza sayısı: "bugün" Türkiye gününe göre (gece 00.00–03.00 arası reddedilmez)
create or replace function public.admin_store_funnel_set(p_product text, p_day date, p_impressions integer, p_page_views integer,
                                                         p_downloads integer, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.admin_require(array['owner']);
  old jsonb;
begin
  if p_product is null or p_product not in ('parent', 'clinic') then raise exception 'Geçersiz ürün (parent / clinic)'; end if;
  if p_day is null or p_day > (now() at time zone 'Europe/Istanbul')::date or p_day < (now() at time zone 'Europe/Istanbul')::date - 730 then raise exception 'Gün bugünden ileri ya da 2 yıldan eski olamaz'; end if;
  if p_impressions < 0 or p_page_views < 0 or p_downloads < 0 then raise exception 'Değerler negatif olamaz'; end if;
  if char_length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Gerekçe yaz (en az 3 harf)'; end if;
  select to_jsonb(s) - 'updated_by' into old from public.store_funnel_daily s where s.product = p_product and s.day = p_day;
  if p_impressions is null and p_page_views is null and p_downloads is null then
    delete from public.store_funnel_daily where product = p_product and day = p_day;
  else
    insert into public.store_funnel_daily (product, day, impressions, page_views, downloads, source, updated_by, updated_at)
    values (p_product, p_day, p_impressions, p_page_views, p_downloads, 'manual', me, now())
    on conflict (product, day) do update set impressions = excluded.impressions, page_views = excluded.page_views,
      downloads = excluded.downloads, source = 'manual', updated_by = me, updated_at = now();
  end if;
  perform public.admin_log(me, 'store_funnel.set', 'config', 'store_funnel:' || p_product || ':' || p_day, p_reason, old,
                           jsonb_build_object('impressions', p_impressions, 'page_views', p_page_views, 'downloads', p_downloads));
end $$;

-- 6. Kapananlar: en son kapanan üstte
create or replace function public.admin_insights(p_view text default 'open')
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  perform public.analysis_gate();
  return jsonb_build_object(
    'items', coalesce((select jsonb_agg(to_jsonb(q) order by case when p_view = 'closed' then extract(epoch from q.closed_at) else q.rank end desc nulls last, q.last_seen desc) from (
      select i.id, i.rule_key, u.label as rule, u.category, i.level, i.title, i.body, i.action, i.evidence, i.n, i.link, i.status, i.note,
             i.measure, i.steps, i.team, i.gain, i.strength, i.options, i.rice, public.insight_measuring(i.id) as measuring,
             i.first_seen, i.last_seen, i.seen_count, i.resolved_at, i.reopened_at, i.snooze_until, i.score as rank,
              greatest(i.resolved_at, i.status_at) as closed_at
        from public.insights i join public.insight_rules u on u.key = i.rule_key
       where (i.resolved_at is null and i.status in ('new', 'planned')) = (coalesce(p_view, 'open') = 'open')
       order by case when p_view = 'closed' then extract(epoch from greatest(i.resolved_at, i.status_at)) else i.score end desc nulls last limit 200) q), '[]'::jsonb),
    'last_run', (select to_jsonb(x) from (select v.started_at, v.finished_at, v.trigger, v.found, v.resolved, v.errors, v.ms, v.brief from public.insight_runs v order by v.id desc limit 1) x),
    -- az veride neden sessiz olduğunu göstermek için
    'data', jsonb_build_object(
      'families', (select count(*) from public.families f where not public.is_internal('family', f.id)),
      'clinicians', (select count(*) from public.clinicians c where not public.is_internal('clinic', c.clinic_id)),
      'days', (select coalesce((now() at time zone 'Europe/Istanbul')::date - min(day), 0) from public.activity_days)));
end $$;

-- 7. Öneri motoru: düşüş önerisi yalnız "geçen hafta bozuldu" gerçekten yazılacaksa susar; iyi gidiş ölçüm istemez; kapalı hatırlatma için öneri yok
create or replace function public.insight_engine_run(p_rule text, p_min integer)
returns void language plpgsql security definer set search_path = '' as $$
declare
  tz constant text := 'Europe/Istanbul';
  d date := (now() at time zone tz)::date; k integer := public.analysis_min_cell(); mn integer := greatest(p_min, k);
  r record; g record; adv jsonb; n bigint; m bigint; a numeric; b numeric; name text; holiday boolean; wide boolean; gain numeric;
begin
  if p_rule in ('group_gap', 'trend_down', 'trend_good', 'week_break') then perform public.analysis_scan(); end if;

  if p_rule = 'group_gap' then
    for r in select s.*, q.name as metric_name, q.better, q.gap from pg_temp.scan_gap s join public.analysis_goals() q on q.metric = s.metric
              where s.people >= mn and not (s.metric = 'declined_rate' and exists (select 1 from pg_temp.scan_gap o where o.metric = 'routine_rate' and o.dim = s.dim and o.val = s.val)) loop
      name := public.insight_group(r.dim, r.val) || case when r.dim2 is not null then ', ' || public.insight_group(r.dim2, r.val2) else '' end;
      adv := public.insight_advice(r.metric, r.dim, r.val);
      if to_regprocedure('public.platform_advice(text,text,text,text,text,integer,numeric,boolean)') is not null then
        adv := adv || coalesce(public.platform_advice(r.metric, r.dim, r.val, r.dim2, r.val2, r.people, abs(r.rest - r.rate), r.p < 0.001), '{}'::jsonb);
      end if;
      gain := abs(r.rest - r.rate) / 100 * r.obs;
      perform public.insight_put(p_rule, r.metric || ':' || r.dim || '=' || r.val || case when r.dim2 is not null then ';' || r.dim2 || '=' || r.val2 else '' end,
        case when abs(r.rest - r.rate) >= 2.5 * r.gap then 'high' else 'medium' end,
        format(case r.better when 'up' then '%s en çok burada geride: %s' else '%s en çok burada yüksek: %s' end, r.metric_name, name),
        format('Son 4 tam haftada bu grupta %%%s, ötekilerde %%%s. ', round(r.rate), round(r.rest))
          || case when r.prev is null then '' when abs(r.rate - r.prev) >= r.gap / 2 and (r.rate < r.prev) = (r.better = 'up') then format('Sorun yeni: önceki 4 haftada %%%s idi. ', round(r.prev))
                  when abs(r.rate - r.prev) >= r.gap / 2 then format('Toparlanıyor: önceki 4 haftada %%%s idi. ', round(r.prev)) else format('Yeni değil: önceki 4 haftada da %%%s idi. ', round(r.prev)) end
          || coalesce((adv ->> 'why') || ' ', '') || format('%s grup karşılaştırıldı; farkı en iyi bu açıklıyor.', r.tested),
        adv ->> 'action', jsonb_build_object('Aile', r.people / 5 * 5 || '+'),
        r.people, least(40, abs(r.rest - r.rate)), 'analiz/' || r.metric || '/' || r.dim || '/' || coalesce(r.dim2, '-') || '/-/4',
        jsonb_strip_nulls(jsonb_build_object('measure', jsonb_strip_nulls(jsonb_build_object('metric', r.metric, 'dim', r.dim, 'val', r.val, 'dim2', r.dim2, 'val2', r.val2)),
          'steps', adv -> 'steps', 'team', adv ->> 'team', 'options', adv -> 'options', 'rice', adv -> 'rice', 'strength', case when r.p < 0.001 then 'strong' else 'medium' end,
          'gain', case when r.metric = 'routine_rate' and gain >= 10 then format('Bu grup ötekilerin düzeyine gelirse 4 haftada yaklaşık %s adım daha tamamlanır.', floor(gain / 10) * 10) end)));
    end loop;

  elsif p_rule in ('trend_down', 'trend_good') then
    for r in
      with t as (select s.metric, s.j, (s.j ->> 'p')::numeric as p from pg_temp.scan_read s where s.j ->> 'state' = 'ok'),
      o as (select t.*, row_number() over (order by t.p) as rn, count(*) over () as c from t),
      bh as (select o.*, max(o.p) filter (where o.p <= 0.05 * o.rn / o.c) over () as crit from o)
      select bh.* from bh where bh.p <= bh.crit and bh.j ->> 'size' = 'clear' and bh.j ->> 'tone' = case p_rule when 'trend_down' then 'bad' else 'good' end and (bh.j ->> 'reach')::integer >= mn / 5 * 5
         -- tek haftalık bozulma week_break'te; "Yapamam" artışı tamamlama düşüşünün öteki yüzü
         and not (p_rule = 'trend_down' and coalesce((bh.j -> 'week' ->> 'out')::boolean, false)
                   and exists (select 1 from public.insight_rules u where u.key = 'week_break' and u.enabled and (bh.j ->> 'people')::integer >= greatest(u.min_n, k) / 5 * 5)
                   and exists (select 1 from public.analysis_goals() q where q.metric = bh.metric and ((bh.j -> 'week' ->> 'value')::numeric < (bh.j -> 'week' ->> 'low')::numeric) = (q.better = 'up')))
         and not (bh.metric = 'declined_rate' and exists (select 1 from bh o where o.metric = 'routine_rate' and o.j ->> 'size' = 'clear' and o.j ->> 'tone' = bh.j ->> 'tone'))
    loop
      holiday := exists (select 1 from jsonb_array_elements(r.j -> 'context') q where q ->> 'kind' in ('school', 'holiday'));
      adv := public.insight_advice(r.metric, r.j -> 'driver' ->> 'dim', r.j -> 'driver' ->> 'val');
      perform public.insight_put(p_rule, r.metric, case when p_rule = 'trend_good' or holiday then 'low' when abs((r.j ->> 'diff')::numeric) >= 20 then 'high' else 'medium' end,
        format('%s %s: %s, önce %s', r.j ->> 'name', case when (r.j ->> 'diff')::numeric > 0 then 'yükseldi' else 'düştü' end,
               public.analysis_fmt(r.j ->> 'unit', (r.j ->> 'now')::numeric), public.analysis_fmt(r.j ->> 'unit', (r.j ->> 'before')::numeric)),
        r.j ->> 'text',
        case when p_rule = 'trend_good' then 'Neyin işe yaradığını not al ve öteki gruplarda da dene.'
             when holiday then 'Dönemde tatil var. İki hafta bekle, sürerse şunu yap: ' || (adv ->> 'action') else adv ->> 'action' end,
        jsonb_build_object(case r.j ->> 'who' when 'family' then 'Aile' else 'Uzman' end, (r.j ->> 'reach') || '+'),
        (r.j ->> 'people')::integer, least(40, abs((r.j ->> 'diff')::numeric)), 'analiz/' || r.metric || '/week/-/-/12',
        jsonb_strip_nulls(jsonb_build_object('measure', case when p_rule = 'trend_down' then jsonb_strip_nulls(jsonb_build_object('metric', r.metric, 'dim', case when r.j ->> 'unit' = 'pct' then r.j -> 'driver' ->> 'dim' end, 'val', case when r.j ->> 'unit' = 'pct' then r.j -> 'driver' ->> 'val' end)) end,
          'steps', case when p_rule = 'trend_down' then adv -> 'steps' end, 'team', case when p_rule = 'trend_down' then adv ->> 'team' end,
          'strength', case when r.p < 0.001 then 'strong' else 'medium' end)));
    end loop;

  elsif p_rule = 'week_break' then
    for r in select s.metric, s.j from pg_temp.scan_read s join public.analysis_goals() q on q.metric = s.metric
              where s.j ->> 'state' = 'ok' and (s.j -> 'week' ->> 'out')::boolean and (s.j ->> 'people')::integer >= mn / 5 * 5
                and ((s.j -> 'week' ->> 'value')::numeric < (s.j -> 'week' ->> 'low')::numeric) = (q.better = 'up')
                and not (s.metric = 'declined_rate' and exists (select 1 from pg_temp.scan_read o where o.metric = 'routine_rate' and (o.j -> 'week' ->> 'out')::boolean)) loop
      -- az kayıtta beklenen aralık çok genişler: 40 puanı aşınca "Yüksek" yazmaz
      wide := r.j ->> 'unit' = 'pct' and least(100, (r.j -> 'week' ->> 'high')::numeric) - greatest(0, (r.j -> 'week' ->> 'low')::numeric) > 40;
      name := format('%s ile %s arası', public.analysis_fmt(r.j ->> 'unit', (r.j -> 'week' ->> 'low')::numeric),
                     public.analysis_fmt(r.j ->> 'unit', case when r.j ->> 'unit' = 'pct' then least(100, (r.j -> 'week' ->> 'high')::numeric) else (r.j -> 'week' ->> 'high')::numeric end));
      holiday := exists (select 1 from jsonb_array_elements(r.j -> 'context') q where q ->> 'kind' in ('school', 'holiday') and (q ->> 'to')::date >= (r.j -> 'week' ->> 'week')::date);
      perform public.insight_put(p_rule, r.metric, case when holiday then 'low' when wide then 'medium' else 'high' end, format('%s geçen hafta beklenmedik biçimde bozuldu', r.j ->> 'name'),
        format('Geçen hafta %s; önceki 8 haftadan beklenen %s.%s', public.analysis_fmt(r.j ->> 'unit', (r.j -> 'week' ->> 'value')::numeric), name,
               case when holiday then ' O hafta okul tatili ya da bayram vardı.' when wide then ' Önceki haftalar da çok oynaktı; tek haftaya göre karar verme.' else '' end),
        case when holiday then 'Tatil bitince kendiliğinden düzelmesi beklenir; gelecek hafta yeniden bak.' else 'Önce uygulamayı kendin dene, sonra Sistem sağlığı ekranına ve o hafta çıkan sürüme bak.' end,
        jsonb_build_object(case r.j ->> 'who' when 'family' then 'Aile' else 'Uzman' end, (r.j ->> 'people') || '+'),
        (r.j ->> 'people')::integer, 30, 'analiz/' || r.metric || '/week/-/-/12',
        jsonb_build_object('team', 'Koordinatör', 'steps', jsonb_build_array('Uygulamayı gerçek cihazda baştan sona dene', 'Sistem sağlığında o haftanın uyarılarına bak', 'O hafta çıkan sürümle önceki sürümü Analiz ekranında karşılaştır')));
    end loop;

  elsif p_rule = 'segment_risk' then
    if to_regprocedure('public.panel_gate_open(text)') is null or not public.panel_gate_open('segments') then return; end if;
    select count(*) filter (where s.segment = 'at_risk'), count(*) filter (where s.segment not in ('new', 'lost')) into n, m from public.family_segments() s;
    if n >= mn and m > 0 and n >= 0.15 * m then
      a := round(100.0 * n / m);
      perform public.insight_put(p_rule, '', case when a >= 30 then 'high' else 'medium' end, format('%s aile uzaklaşıyor', n),
        format('15 ile 42 gün arasında girmeyen %s aile var; yeni ve ayrılanlar dışındaki ailelerin %%%s kadarı.', n, a),
        'Aile grupları ekranında "Uzaklaşan" listesini aç; açık destek talebi ya da yarım kurulumu olanlardan başla.',
        jsonb_build_object('Uzaklaşan', n, 'Pay', '%' || a), n::integer, a / 2, 'gruplar',
        jsonb_build_object('measure', jsonb_build_object('metric', 'active_families'), 'team', 'Koordinatör',
          'steps', jsonb_build_array('Listede açık destek talebi olanı öne al', 'Oyunu bağlamamış olana kurulumda yardım et', 'En sık görülen bırakma nedenini not al')));
    end if;

  elsif p_rule = 'nudge_weak' then
    for r in
      select l.rule_key, u.label, count(*) filter (where l.result = 'sent') as s, count(*) filter (where l.result = 'sent' and l.converted_at is not null) as sc,
             count(*) filter (where l.result = 'holdout') as h, count(*) filter (where l.result = 'holdout' and l.converted_at is not null) as hc
        from public.nudge_log l join public.nudge_rules u on u.key = l.rule_key
       where u.enabled and l.result in ('sent', 'holdout') and l.day between d - 90 and d - 7 group by 1, 2
    loop
      if r.s >= p_min and r.h >= 30 then
        a := 100.0 * r.sc / r.s; b := 100.0 * r.hc / r.h;
        -- yeterli örnekte üst sınır bile 5 puanlık katkıya ulaşmıyorsa "etkisi görünmüyor"
        if a - b + 1.96 * 100 * sqrt((r.sc::numeric / r.s) * (1 - r.sc::numeric / r.s) / r.s + greatest((r.hc::numeric / r.h) * (1 - r.hc::numeric / r.h), 0.01) / r.h) < 5 then
          perform public.insight_put(p_rule, r.rule_key, 'low', format('"%s" hatırlatmasının etkisi görünmüyor', r.label),
            format('Son 3 ayda hatırlatma alanların %%%s kadarı adımı attı; hiç almayan karşılaştırma grubunda %%%s.', round(a), round(b)),
            'Hatırlatmanın metnini ya da zamanını değiştir; değişmezse kapat, gereksiz bildirim azalsın.',
            jsonb_build_object('Alan', '%' || round(a), 'Almayan', '%' || round(b), 'Gönderim', r.s / 5 * 5 || '+'), r.s::integer, 10, 'huni',
            jsonb_build_object('team', 'Moyo', 'steps', jsonb_build_array('Metni tek işe indir ve saatini değiştir', 'Dört hafta sonra karşılaştırma grubuyla yeniden bak', 'Fark yoksa hatırlatmayı kapat')));
        end if;
      end if;
    end loop;

  elsif p_rule = 'coin_balance' then
    select count(distinct x.who), coalesce(sum(x.num) filter (where x.kind = 'task'), 0), coalesce(sum(x.num) filter (where x.kind = 'spend'), 0) into n, a, b
      from public.analysis_wide('coin_flow', d - 28, d - 1) x;
    if n >= mn and a >= 1000 and b < a / 3 then
      perform public.insight_put(p_rule, '', 'medium', 'Çocuklar kazandığı İnciyi harcamıyor',
        format('Son 4 haftada kazanılan her 100 İnciden %s kadarı harcandı. Harcanmayan İnci zamanla ödül olma gücünü yitirir.', round(100 * b / a)),
        'Mağazaya orta fiyatlı yeni eşyalar ekle ve ebeveyne küçük ödüller önermeyi dene.',
        jsonb_build_object('Harcanan pay', '%' || round(100 * b / a), 'Aile', n / 5 * 5 || '+'), n::integer, 20, 'analiz/coin_flow/kind/week/-/12',
        jsonb_build_object('team', 'Moyo Oyun', 'steps', jsonb_build_array('Üç günlük kazançla alınabilen yeni eşyalar ekle', 'Ebeveyne hazır küçük ödül listesi sun', 'Dört hafta sonra harcanan paya yeniden bak')));
    end if;

  elsif p_rule = 'expert_lift' then
    for r in select * from (values ('retention', '4. hafta kalıcılığı', 180), ('routine_rate', 'rutin tamamlama', 28)) v(metric, label, days) loop
      with f as (select x.who, x.linked, sum(x.num) as n, sum(x.den) as d from public.analysis_wide(r.metric, d - r.days, d - 1) x
                  where r.metric <> 'retention' or x.kind = 'w04' group by 1, 2),
      t as (select f.linked, sum(f.n) / nullif(sum(f.d), 0) as rate, sum(f.d) as d, count(*) as c from f group by 1),
      e as (select f.linked, sqrt(sum(((f.n - t.rate * f.d) / t.d) ^ 2)) as se from f join t on t.linked = f.linked group by 1)
      select y.c as c1, o.c as c0, 100 * y.rate as r1, 100 * o.rate as r0, 100 * sqrt(ey.se ^ 2 + eo.se ^ 2) as se into g
        from t y join t o on o.linked = 'no' join e ey on ey.linked = 'yes' join e eo on eo.linked = 'no' where y.linked = 'yes';
      if coalesce(g.c1, 0) >= mn and g.c0 >= mn and g.r1 - g.r0 >= 10 and (g.r1 - g.r0) / nullif(g.se, 0) >= 3 then
        perform public.insight_put(p_rule, r.metric, 'medium', format('Uzmanı olan ailelerde %s daha yüksek', r.label),
          format('Uzmanı olanlarda %%%s, olmayanlarda %%%s. Bu bir ilişki; uzmana giden aile zaten daha istekli olabilir.', round(g.r1), round(g.r0)),
          'Moyo Mercek''e yeni uzman kazandırmayı büyüme önceliği yap; uzmanın ilk aile davetini kolaylaştır.',
          jsonb_build_object('Uzmanı var', '%' || round(g.r1), 'Uzmanı yok', '%' || round(g.r0), 'Aile (var)', g.c1 / 5 * 5 || '+'), (g.c1 + g.c0)::integer, g.r1 - g.r0,
          'analiz/' || r.metric || '/linked/-/-/' || case r.metric when 'retention' then '26' else '4' end,
          jsonb_build_object('measure', jsonb_build_object('metric', r.metric), 'team', 'Marketing', 'steps', jsonb_build_array('Uzmanlara yönelik tanıtımda bu farkı ilişki olarak anlat, sonuç vaadi verme', 'Moyo Mercek''te ilk aile davetini tek adıma indir', 'Yeni uzman sayısını ve davet edilen aileyi haftalık izle')));
      end if;
    end loop;

  elsif p_rule = 'membership_gap' then
    select count(distinct e.user_id) filter (where e.event = 'screen.membership'), count(distinct e.user_id) filter (where e.event = 'membership.purchased') into n, m
      from public.app_events e join public.clinicians c on c.id = e.user_id
     where e.app = 'clinic' and e.event in ('screen.membership', 'membership.purchased') and e.occurred_at >= now() - interval '56 days' and not public.is_internal('clinic', c.clinic_id);
    if n >= mn and m < 0.1 * n then
      perform public.insight_put(p_rule, '', 'medium', case when m = 0 then 'Üyelik ekranını açan uzmanlardan hiçbiri satın almadı' else format('Üyelik ekranını açan uzmanların çoğu satın almadan dönüyor (%%%s aldı)', round(100.0 * m / n)) end,
        format('Son 8 haftada %s uzman üyelik ekranını açtı.', n / 5 * 5 || '+'), 'Üyelik ekranında tek bir şeyi değiştirip dene: ya ilk cümle ya da öne çıkan paket.',
        jsonb_build_object('Uzman', n / 5 * 5 || '+'), n::integer, 25, 'huni',
        jsonb_build_object('measure', jsonb_build_object('metric', 'clinic_active'), 'team', 'Moyo Mercek', 'steps', jsonb_build_array('Ekranın ilk cümlesini uzmanın kazanacağı süre üzerine yaz', 'Yıllık ve aylık paketi yan yana, tek düğmeyle göster', 'Dört hafta sonra alan payı karşılaştır')));
    end if;

  elsif p_rule = 'rule_noise' then
    for r in select u.key, u.label, count(*) as c, count(*) filter (where i.status = 'dismissed') as x from public.insight_rules u join public.insights i on i.rule_key = u.key
              where i.status in ('planned', 'done', 'dismissed') and u.enabled and u.key <> 'rule_noise' group by 1, 2 loop
      if r.c >= p_min and 2 * r.x > r.c then
        perform public.insight_put(p_rule, r.key, 'low', format('"%s" kuralı çoğunlukla işine yaramıyor', r.label), format('Karar verdiğin %s öneriden %s tanesini yararsız buldun.', r.c, r.x),
          'Kurallar bölümünde bu kuralın en az örnek sayısını yükselt ya da kuralı kapat.', jsonb_build_object('Karar', r.c, 'Yararsız', r.x), r.c::integer, 0, null);
      end if;
    end loop;
  end if;
end $$;

-- 8. Sürüm karşılaştırması: "yeni sürüm" ilk görüldüğü güne göre değil, sürüm numarasına göre
create or replace function public.insight_rule_run(p_rule text, p_min integer)
returns void language plpgsql security definer set search_path = '' as $$
declare
  tz constant text := 'Europe/Istanbul';
  d date := (now() at time zone tz)::date;
  fam_min integer := greatest(p_min, public.analysis_min_cell());
  r record; n bigint; m bigint; a numeric;
begin
  if p_rule = 'health' then
    for r in select c ->> 'key' as k, c ->> 'label' as label, c ->> 'level' as lvl, c ->> 'detail' as detail
               from jsonb_array_elements(public.ops_health() -> 'checks') c where c ->> 'level' in ('warn', 'fail') loop
      perform public.insight_put(p_rule, r.k, case r.lvl when 'fail' then 'high' else 'medium' end, r.label || ' dikkat istiyor', r.detail,
        'Sistem sağlığı ekranında satırı aç, yazan adımı uygula.', jsonb_build_object('Durum', case r.lvl when 'fail' then 'hata' else 'uyarı' end), null, 0, 'saglik');
    end loop;

  elsif p_rule = 'volume_drop' then
    for r in
      with flow as (
        select 'open_' || app as k, public.insight_name(app) || ' girişi' as label, day, count(*) as c from public.activity_days where day >= d - 29 group by app, day
        union all select 'done', '"Yaptım" kaydı', (child_done_at at time zone tz)::date, count(*) from public.completions where child_done_at >= now() - interval '31 days' group by 3
        union all select 'approve', 'Ebeveyn onayı', (reviewed_at at time zone tz)::date, count(*) from public.completions
                   where reviewed_at >= now() - interval '31 days' and reviewed_by is not null group by 3
        union all select 'notification', 'Bildirim', (created_at at time zone tz)::date, count(*) from public.notifications where created_at >= now() - interval '31 days' group by 3
        union all select 'event_' || app, public.insight_name(app) || ' kullanım kaydı', (occurred_at at time zone tz)::date, count(*) from public.app_events
                   where occurred_at >= now() - interval '31 days' group by app, 3
      ), base as (
        select f.k, f.label, coalesce((select z.c from flow z where z.k = f.k and z.day = d - 1), 0) as last,
               (select (percentile_cont(0.5) within group (order by coalesce(q.c, 0)))::numeric from generate_series(1, 4) w
                  left join flow q on q.k = f.k and q.day = d - 1 - 7 * w) as med
          from (select distinct flow.k, flow.label from flow) f
      ) select * from base where med >= p_min and last < 0.4 * med
    loop
      perform public.insight_put(p_rule, r.k, case when r.last = 0 then 'high' else 'medium' end,
        case when r.last = 0 then r.label || ' dün hiç gelmedi' else r.label || ' dün belirgin düştü' end,
        format('Dün %s kayıt geldi. Önceki dört haftanın aynı günlerinde genelde %s geliyordu.', r.last, round(r.med)),
        'Önce uygulamayı kendin dene, sonra son yayınlanan sürüme ve Sistem sağlığı ekranına bak.',
        jsonb_build_object('Dün', r.last, 'Olağan', round(r.med)), round(r.med)::integer, 100 * (1 - r.last / r.med), 'saglik');
    end loop;

  elsif p_rule = 'version_drop' then
    for r in
      with v as (
        select e.app, e.platform, e.app_version as ver, count(distinct e.user_id) as people,
               count(*)::numeric / count(distinct (e.user_id, (e.occurred_at at time zone tz)::date)) as rate, min(e.occurred_at) as first
          from public.app_events e
         where e.occurred_at >= now() - interval '14 days' and e.event <> 'app.open' and e.app_version is not null and e.platform is not null
         group by 1, 2, 3 having count(distinct e.user_id) >= p_min
      ), o as (select v.*, row_number() over (partition by v.app, v.platform order by case when v.ver ~ '^[0-9]{1,6}([.][0-9]{1,6}){0,3}$' then public.app_release_key(v.ver, 0) end desc nulls last, v.first desc, v.ver desc) as rn from v)
      select c.app, c.platform, c.ver, c.people, c.rate, p.ver as old_ver, p.people as old_people, p.rate as old_rate
        from o c join o p on p.app = c.app and p.platform = c.platform and p.rn = 2 where c.rn = 1 and c.rate < 0.6 * p.rate
    loop
      perform public.insight_put(p_rule, r.app || ':' || r.platform || ':' || r.ver, 'high',
        format('%s %s sürümünde kullanım düştü', public.insight_name(r.app), r.ver),
        format('Kişi başı günlük işlem %s. Önceki %s sürümünde %s idi (%s, son 14 gün).', replace(round(r.rate, 1)::text, '.', ','), r.old_ver, replace(round(r.old_rate, 1)::text, '.', ','), r.platform),
        'Yeni sürümde çalışmayan bir ekran olabilir. Sürümü gerçek cihazda dene; gerekirse önceki sürüme dön.',
        jsonb_build_object('Yeni sürüm', r.ver, 'Kişi (yeni)', r.people, 'Kişi (önceki)', r.old_people), r.people::integer, 100 * (1 - r.rate / r.old_rate), 'huni');
    end loop;

  elsif p_rule = 'coin_missing' then
    select count(*) into n from public.completions c
      join public.task_assignments t on t.task_id = c.task_id and t.child_id = c.child_id and t.coins > 0
     where c.status = 'approved' and c.reviewed_at between now() - interval '30 days' and now() - interval '10 minutes'
       and not exists (select 1 from public.coin_ledger l where l.child_id = c.child_id and l.reason = 'task' and l.ref like c.id::text || ':%');
    if n >= p_min then
      perform public.insight_put(p_rule, '', 'high', format('Onaylı %s adımın İncisi yazılmamış olabilir', n),
        'Son 30 günde onaylanan adımların bir kısmında İnci hareketi yok. Ödülü onaydan sonra artırılan rutinler de burada sayılabilir.',
        'Geliştirme penceresine ilet: onay ve İnci defteri karşılaştırılsın.', jsonb_build_object('Adım', n), n::integer, 30, 'saglik');
    end if;

  elsif p_rule = 'coin_negative' then
    select count(*) into n from (select l.child_id from public.coin_ledger l group by l.child_id having sum(l.amount) < 0) q;
    if n >= p_min then
      perform public.insight_put(p_rule, '', 'medium', format('%s çocuğun İnci bakiyesi eksiye düşmüş', n),
        'Bakiye sıfırın altına inmemeli. Harcanan İnci sonradan geri alınmış olabilir.',
        'Geliştirme penceresine ilet: geri alma ve harcama sırası incelensin.', jsonb_build_object('Bakiye', n), n::integer, 10, 'saglik');
    end if;

  elsif p_rule = 'link_mismatch' then
    select count(*) into n from public.clinic_links l join public.children c on c.id = l.child_id where l.status = 'active' and c.family_id <> l.family_id;
    if n >= p_min then
      perform public.insight_put(p_rule, '', 'high', format('%s uzman paylaşımında aile kaydı uyuşmuyor', n),
        'Paylaşımdaki aile ile çocuğun ailesi farklı. Yanlış kişiye veri görünmemesi için hemen bakılmalı.',
        'Geliştirme penceresine hemen ilet.', jsonb_build_object('Paylaşım', n), n::integer, 40, 'saglik');
    end if;

  elsif p_rule = 'support_spike' then
    for r in
      select s.app, count(*) filter (where s.created_at >= now() - interval '7 days') as last,
             count(*) filter (where s.created_at < now() - interval '7 days') / 4.0 as avg
        from public.support_requests s where s.status <> 'spam' and s.created_at >= now() - interval '35 days' group by s.app
    loop
      if r.last >= p_min and r.last >= 2 * r.avg then
        perform public.insight_put(p_rule, coalesce(r.app, ''), 'medium', format('%s için destek talepleri arttı', public.insight_name(coalesce(r.app, 'diğer'))),
          format('Son 7 günde %s talep geldi. Önceki dört haftanın ortalaması haftada %s.', r.last, replace(round(r.avg, 1)::text, '.', ',')),
          'Son talepleri aç, ortak bir sorun varsa hazır yanıt yaz ve hatayı geliştirme penceresine ilet.',
          jsonb_build_object('Son 7 gün', r.last, 'Haftalık ortalama', replace(round(r.avg, 1)::text, '.', ',')), r.last::integer, 20, 'destek');
      end if;
    end loop;

  elsif p_rule = 'clinic_quiet' then
    select count(*) into n from public.clinics c
     where c.created_at < now() - interval '14 days' and not public.is_internal('clinic', c.id) and public.clinic_billing_state(c.id) in ('paid', 'manual')
       and not exists (select 1 from public.clinicians u join public.activity_days y on y.user_id = u.id and y.app = 'clinic' where u.clinic_id = c.id and y.day > d - 14);
    if n >= p_min then
      perform public.insight_put(p_rule, '', 'medium', format('Üyeliği süren %s klinik 14 gündür girmiyor', n),
        'Ödediği hâlde kullanmayan klinik, yenileme zamanında ayrılmaya en yakın olandır.',
        'Müşteriler › Mercek listesinde kliniği bul, destek için kısa bir e-posta yaz.', jsonb_build_object('Klinik', n), n::integer, 25, 'musteriler');
    end if;

  elsif p_rule = 'family_quiet' then
    with act as (
      select p.family_id as f, bool_or(y.day between d - 28 and d - 15) as before, bool_or(y.day > d - 14) as lately
        from public.activity_days y join public.profiles p on p.id = y.user_id
       where y.app = 'parent' and y.day >= d - 28 and not public.is_internal('family', p.family_id) group by 1)
    select count(*) filter (where before), count(*) filter (where before and not coalesce(lately, false)) into n, m from act;
    if n >= fam_min and m >= 0.3 * n then
      a := round(100.0 * m / n);
      perform public.insight_put(p_rule, '', case when a >= 50 then 'high' else 'medium' end, format('Etkin aileler geri dönmüyor (kayıp %%%s)', a),
        format('Önceki iki haftada %s aile etkindi. Bunlardan %s aile son iki haftada hiç girmedi.', n, m),
        'Analiz ekranında "Etkin aile" göstergesini Moyo''da geçen süreye göre böl; kaybın ilk haftada mı sonra mı olduğuna bak.',
        jsonb_build_object('Etkin aile', n, 'Dönmeyen', m), n::integer, a / 2, 'analiz');
    end if;

  elsif p_rule = 'activation_gap' then
    for r in
      with f as (
        select x.id, exists (select 1 from public.children c where c.family_id = x.id) as s1,
               exists (select 1 from public.children c where c.family_id = x.id and c.user_id is not null) as s2,
               exists (select 1 from public.tasks t where t.family_id = x.id) as s3,
               exists (select 1 from public.completions c where c.family_id = x.id and c.child_done_at is not null and c.status <> 'declined') as s4,
               exists (select 1 from public.completions c where c.family_id = x.id and c.reviewed_by is not null) as s5
          from public.families x where x.created_at between now() - interval '60 days' and now() - interval '7 days' and not public.is_internal('family', x.id)
      ), c as (
        select count(*) as c0, count(*) filter (where s1) as c1, count(*) filter (where s1 and s3) as c2, count(*) filter (where s1 and s3 and s2) as c3,
               count(*) filter (where s1 and s3 and s2 and s4) as c4, count(*) filter (where s1 and s3 and s2 and s4 and s5) as c5 from f)
      select q.* from c cross join lateral (values
          ('child', 'çocuk ekleme', c.c0, c.c1, 'Çocuk ekleme ekranını kısalt; yalnız ad ve simge iste.'),
          ('routine', 'ilk rutini kurma', c.c1, c.c2, 'Kayıttan sonra yaşa uygun hazır bir rutini tek dokunuşla ekletmeyi dene.'),
          ('device', 'oyunu bağlama', c.c2, c.c3, 'Oyunu indirme ve kod girme adımını ana ekranda tek kartta göster.'),
          ('done', 'ilk "Yaptım"', c.c3, c.c4, 'İlk gün çocuğa tek ve kolay bir adım göster.'),
          ('approve', 'ilk onay', c.c4, c.c5, 'İlk "Yaptım" gelince ebeveyne hemen bildirim gönder.')) q(k, label, was, went, act)
       where q.was >= fam_min and q.went <= 0.7 * q.was order by (q.was - q.went)::numeric / c.c0 desc limit 1
    loop
      a := round(100.0 * (r.was - r.went) / r.was);
      perform public.insight_put(p_rule, r.k, case when a >= 50 then 'high' else 'medium' end, format('Yeni aileler en çok %s adımında kalıyor', r.label),
        format('Bu adıma %s aile geldi, %s aile geçti (kayıp %%%s).', r.was, r.went, a), r.act,
        jsonb_build_object('Gelen', r.was, 'Geçen', r.went), r.was::integer, a / 2, 'huni');
    end loop;

  elsif p_rule = 'approval_slow' then
    select count(distinct x.who), percentile_cont(0.5) within group (order by x.num) into n, a
      from public.analysis_facts('approval_hours', d - 28, d) x where not public.is_internal('family', x.who);
    if n >= fam_min and a > 24 then
      perform public.insight_put(p_rule, '', 'medium', 'Ebeveyn onayı bir günden uzun sürüyor',
        format('Son 4 haftada onayların yarısı %s saatten uzun bekledi. Çocuk ödülü geç görünce hevesi azalabilir.', round(a)),
        'Akşam tek bildirimle "bugünün onayları" özetini dene ya da güvenilen rutinlerde onaysız tamamlamayı öner.',
        jsonb_build_object('Süre', round(a) || ' saat', 'Aile', n / 5 * 5 || '+'), n::integer, least(40, a / 2), 'analiz');
    end if;

  elsif p_rule = 'declined_reason' then
    for r in
      select x.kind, count(*) as c, count(distinct x.who) as fam, sum(count(*)) over () as total
        from public.analysis_facts('declined_reasons', d - 28, d) x where x.kind <> 'none' and not public.is_internal('family', x.who) group by x.kind
    loop
      if r.total >= p_min and r.fam >= public.analysis_min_cell() and r.c >= 0.4 * r.total and r.kind <> 'other' then
        a := round(100.0 * r.c / r.total);
        perform public.insight_put(p_rule, r.kind, 'low', format('"Yapamam" için en sık neden: %s (%%%s)', public.insight_name(r.kind), a),
          'Son 4 haftada neden belirtilen cevaplara göre.',
          case r.kind when 'hard' then 'Ebeveyne, sık zorlanılan adımı ikiye bölmeyi öneren bir ipucu göster.'
                      when 'no_time' then 'Rutin saatini erkene almayı ya da adımı kısaltmayı öneren bir ipucu göster.'
                      else 'Ebeveyne ödülü ya da adımı çocukla birlikte seçmeyi öneren bir ipucu göster.' end,
          jsonb_build_object('Pay', '%' || a), (r.total / 5 * 5)::integer, a / 2, 'analiz');
      end if;
    end loop;

  elsif p_rule = 'feature_retention' then
    -- İlk hafta zaten çok giren aile hem özelliği dener hem kalır. Bu yüzden aileler ilk haftada girilen gün sayısına göre kümelere ayrılır,
    -- fark kümelerin içinde ölçülür ve birleştirilir (Mantel-Haenszel). İstekli aile her özelliği biraz daha çok denediği için, fark öteki
    -- özelliklerin ortanca farkından da belirgin yüksek olmalı. Yalnız bu iki elemeden geçen yazılır.
    for r in
      with fam as (
        select x.id, (x.created_at at time zone tz)::date as since from public.families x
         where x.created_at between now() - interval '120 days' and now() - interval '29 days' and not public.is_internal('family', x.id)
      ), ad as (
        select f.id, count(distinct y.day) filter (where y.day between f.since and f.since + 6) as first_week,
               coalesce(bool_or(y.day between f.since + 21 and f.since + 27), false) as kept
          from fam f left join public.profiles p on p.family_id = f.id
          left join public.activity_days y on y.user_id = p.id and y.app = 'parent' and y.day between f.since and f.since + 27 group by f.id
      ), k as (
        select f.id, f.since, ad.kept, ad.first_week as band from fam f join ad on ad.id = f.id
      ), used as (
        select distinct k.id, e.event from k join public.profiles p on p.family_id = k.id
          join public.app_events e on e.user_id = p.id and e.app = 'parent' and e.event !~ '^(app|screen|notification|push|nudge)\.'
           and (e.occurred_at at time zone tz)::date between k.since and k.since + 6
      ), c as (   -- her olay ve küme için dört gözlü tablo
        select v.event, k.band, count(*) as n, count(*) filter (where u.id is not null) as n1, count(*) filter (where k.kept) as x,
               count(*) filter (where u.id is not null and k.kept) as x1
          from (select distinct u.event from used u) v cross join k left join used u on u.event = v.event and u.id = k.id group by 1, 2
      ), t as (
        select c.event, sum(c.n1) as n1, sum(c.n - c.n1) as n0,
               sum(case when c.n1 > 0 and c.n > c.n1 then (c.x1::numeric / c.n1 - (c.x - c.x1)::numeric / (c.n - c.n1)) * c.n1 * (c.n - c.n1) / c.n end)
                 / nullif(sum(c.n1 * (c.n - c.n1)::numeric / c.n), 0) as diff,
               sum(c.x1 - c.n1::numeric * c.x / c.n) / nullif(sqrt(sum(case when c.n > 1 then c.n1::numeric * (c.n - c.n1) * c.x * (c.n - c.x) / (c.n::numeric * c.n * (c.n - 1)) end)), 0) as score,
               sum(c.x1)::numeric / nullif(sum(c.n1), 0) as p1, count(*) over () as tried
          from c group by c.event), md as (select percentile_cont(0.5) within group (order by t.diff) as usual, count(*) as c from t where t.n1 >= fam_min and t.n0 >= fam_min)
      select t.* from t, md where t.n1 >= fam_min and t.n0 >= fam_min and t.diff >= 0.12 and t.score >= 3 and (md.c < 3 or (t.diff - md.usual >= 0.1 and t.score * (t.diff - md.usual) / t.diff >= 2.6)) order by t.score desc limit 3
    loop
      perform public.insight_put(p_rule, r.event, 'low', format('İlk hafta "%s" yapan aileler daha çok kalıyor', public.insight_name(r.event)),
        format('4. haftada etkin kalma: yapanlarda %%%s; aynı sıklıkta giren ama yapmayanlardan %s puan yüksek. Bu bir ilişki; neden olduğu kesin değil.', round(100 * r.p1), round(100 * r.diff)),
        'Bu özelliği ilk hafta yeni ailelerin yarısına öne çıkar, dört hafta sonra iki yarıyı karşılaştır.',
        jsonb_build_object('Yapan aile', floor(r.n1 / 5) * 5 || '+', 'Yapmayan aile', floor(r.n0 / 5) * 5 || '+', 'Fark', round(100 * r.diff) || ' puan'), (r.n1 + r.n0)::integer, 100 * r.diff, 'analiz/retention/week/-/-/26',
        jsonb_build_object('measure', jsonb_build_object('metric', 'retention'), 'team', 'Moyo', 'steps', jsonb_build_array(
          'İlk hafta ana ekranda bu özelliğe tek dokunuşla giden bir kart göster', 'Kartı ailelerin yarısına aç', 'Dört hafta sonra iki yarının kalıcılığını karşılaştır')));
    end loop;

  elsif p_rule = 'suggestion_low' then
    select count(*), count(distinct x.who), 100 * avg(x.num) into n, m, a
      from public.analysis_facts('suggestion_accept', d - 56, d) x where not public.is_internal('family', x.who);
    if n >= p_min and m >= public.analysis_min_cell() and a < 50 then
      perform public.insight_put(p_rule, '', 'medium', 'Aileler uzman önerilerinin yarısından azını kabul ediyor',
        format('Son 8 haftada kabul oranı %%%s.', round(a)),
        'Analiz ekranında zorluğa göre böl. Uzmana öneri gönderirken "kolay başla" ipucu göstermek denenebilir.',
        jsonb_build_object('Kabul', '%' || round(a), 'Karar', n / 5 * 5 || '+'), n::integer, 50 - a, 'analiz');
    end if;

  elsif p_rule = 'family_limit' then
    select coalesce((value ->> 'max_families')::integer, 3) into m from public.app_config where key = 'clinic_free';
    select count(*) into n from public.clinics c
     where not public.is_internal('clinic', c.id) and public.clinic_billing_state(c.id) = 'free'
       and (select count(distinct l.family_id) from public.clinic_links l where l.clinic_id = c.id and l.status = 'active') >= coalesce(m, 3);
    if n >= p_min then
      perform public.insight_put(p_rule, '', 'medium', format('%s ücretsiz klinik aile sınırına geldi', n),
        format('Ücretsiz plan %s aileyle sınırlı. Bu klinikler Moyo Mercek''i gerçekten kullanıyor ve Pro için en yakın aday.', coalesce(m, 3)),
        'Müşteriler › Mercek › "Sınırı aşan" listesine bak. Uygulamadaki Pro ekranının sınırda çıktığını doğrula.',
        jsonb_build_object('Klinik', n), n::integer, 30, 'musteriler');
    end if;
  elsif p_rule like 'platform\_%' then
    perform public.platform_rule_run(p_rule, p_min);     -- platform analizi (20261225170000)
  elsif to_regprocedure('public.insight_engine_run(text,integer)') is not null then
    perform public.insight_engine_run(p_rule, p_min);   -- okuma motorunun kuralları
  end if;
end $$;

-- 9. Alışkanlıklar: paket payı yalnız bu dönemde rutini olan aileler ve bu dönem; onaylayan payı grafikteki öteki çizgilerle aynı tabanda; aile başına rutin yalnız Moyo'ya giren ailelerden
create or replace function public.usage_routines(p_to date, p_weeks integer)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare k integer := public.analysis_min_cell(); s1 date := p_to - 7 * p_weeks + 1; s0 date := p_to - 14 * p_weeks + 1; w0 date := p_to - 83; tz constant text := 'Europe/Istanbul';
        h integer := greatest(12, 2 * p_weeks); w1 integer := h - p_weeks; w00 integer := h - 2 * p_weeks; tot integer; res jsonb; top jsonb; small integer; nm boolean := public.analysis_topics_on();
begin
  drop table if exists pg_temp.rf, pg_temp.rt;
  create temp table rt on commit drop as select x.id, x.topic from public.topic_tasks() x;
  create temp table rf on commit drop as   -- aile × hafta × konu: planlanan ve yapılan (Sayılar ile aynı tanım)
    select f.who, (f.day - (p_to - 7 * h + 1)) / 7 as w, f.topic, sum(f.num) as n, sum(f.den) as d from public.analysis_facts('routine_rate', least(w0, s0), p_to) f where f.who in (select w.who from pg_temp.uw w) group by 1, 2, 3;
  select count(distinct r.who) into tot from pg_temp.rf r where r.w >= w1;
  if tot < k then return jsonb_build_object('people', null); end if;
  res := jsonb_build_object('people', tot / 5 * 5, 'names', nm,
    'prev', (select case when count(distinct r.who) >= k then count(distinct r.who) / 5 * 5 end from pg_temp.rf r where r.w >= w00 and r.w < w1),
    'series', (select jsonb_agg(jsonb_build_object('week', w0 + 7 * g.w,
                  'using', case when b.p >= k and q.did >= k then round(100.0 * q.did / b.p) end,                      -- Moyo'ya giren ailelerin yüzde kaçında en az bir rutin yapıldı
                  'per', case when q.did >= k then round(q.nin / q.did, 1) end,                                          -- yapan aile başına yapılan rutin
                  'rate', case when q.p >= k then round(100 * q.n / nullif(q.d, 0)) end,                               -- tamamlama
                  'adding', case when b.p >= k and c.p >= k then round(100.0 * c.p / b.p) end,                          -- yeni rutin ekleyen aile (o hafta Moyo'ya girenlerden)
                  'approving', case when b.p >= k and a.p >= k then round(100.0 * least(a.p, b.p) / b.p) end) order by g.w)   -- onaylayan aile
                 from generate_series(0, 11) g(w)
                 left join (select x.w - h + 12 as w, count(*) as p from pg_temp.ua x where x.w >= h - 12 group by 1) b on b.w = g.w
                 left join (select r.w - h + 12 as w, count(distinct r.who) as p, count(distinct r.who) filter (where r.n > 0 and x.who is not null) as did, sum(r.n) as n, sum(r.d) as d, sum(r.n) filter (where x.who is not null) as nin
                              from pg_temp.rf r left join pg_temp.ua x on x.who = r.who and x.w = r.w where r.w >= h - 12 group by 1) q on q.w = g.w
                 left join (select ((t.created_at at time zone tz)::date - w0) / 7 as w, count(distinct t.family_id) as p from public.tasks t
                             join pg_temp.ua x on x.who = t.family_id and x.w = h - 12 + ((t.created_at at time zone tz)::date - w0) / 7
                             where (t.created_at at time zone tz)::date between w0 and p_to group by 1) c on c.w = g.w
                 left join (select u.w - h + 12 as w, count(distinct u.who) as p from pg_temp.uk u where u.key in ('approve', 'parent_done') and u.w >= h - 12 group by 1) a on a.w = g.w));
  -- konu satırları: 10 aileden az konu "Konusu bulunamayan"a katılır
  update pg_temp.rf r set topic = 'other' where r.topic <> 'other' and r.topic not in (select q.topic from pg_temp.rf q where q.w >= w1 group by 1 having count(distinct q.who) >= k);
  select count(distinct r.who) into small from pg_temp.rf r where r.topic = 'other' and r.w >= w1;
  if small between 1 and k - 1 then
    update pg_temp.rf r set topic = 'other' where r.topic = (select q.topic from pg_temp.rf q where q.w >= w1 and q.topic <> 'other' group by 1 order by count(distinct q.who), 1 limit 1);
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('topic', q.topic, 'reach', round(100.0 * q.p / tot), 'prev', case when o.p >= k and o.t >= k then round(100.0 * o.p / o.t) end, 'rate', round(100 * q.n / nullif(q.d, 0)),
           'per_week', round(q.n / nullif(q.wk, 0), 1), 'trend', h.t) order by q.p desc, q.topic), '[]'::jsonb) into top
    from (select r.topic, count(distinct r.who) as p, sum(r.n) as n, sum(r.d) as d, count(distinct (r.who, r.w)) as wk from pg_temp.rf r where r.w >= w1 group by 1) q
    left join lateral (select count(distinct r.who) filter (where r.topic = q.topic) as p, count(distinct r.who) as t from pg_temp.rf r where r.w >= w00 and r.w < w1) o on true
    left join lateral (select jsonb_agg(case when z.p >= k and z.t >= k then round(100.0 * z.p / z.t) end order by g.w) as t from generate_series(0, 11) g(w)
                         left join (select r.w - h + 12 as w, count(distinct r.who) filter (where r.topic = q.topic) as p, count(distinct r.who) as t from pg_temp.rf r where r.w >= h - 12 group by 1) z on z.w = g.w) h on true;
  res := res || jsonb_build_object('topics', top, 'labels', (select jsonb_object_agg(l.key, l.label) from public.topic_labels('routine') l));
  -- hazır rutin paketleri (uygulamanın gönderdiği paket kimliği)
  res := res || jsonb_build_object('packs', coalesce((
    select jsonb_agg(jsonb_build_object('label', q.l, 'reach', round(100.0 * q.p / tot)) order by q.p desc, q.l)
      from (select l.l, count(distinct w.who) as p from public.app_events v join pg_temp.uw w on w.uid = v.user_id
              join (values ('morning', 'Sabah rutini'), ('afterschool', 'Okul dönüşü'), ('evening', 'Sakin bir akşam'), ('chores', 'Haftalık ev işleri'), ('family', 'Ailece bir hafta'), ('weekend', 'Hafta sonu keyfi')) l(k, l)
                on l.k = regexp_replace(v.props ->> 'id', '-(k|ka|c)$', '')
             where v.app = 'parent' and v.event = 'routine.add' and w.who in (select r.who from pg_temp.rf r where r.w >= w1) and v.occurred_at >= s1::timestamp at time zone tz and v.occurred_at < (p_to + 1)::timestamp at time zone tz group by 1) q where q.p >= k), '[]'::jsonb));
  -- bizim hazır rutinlerimizden en yaygınları (yalnız ad okuma açıkken)
  if nm then
    res := res || jsonb_build_object('ready', coalesce((
      select jsonb_agg(jsonb_build_object('label', z.l, 'topic', z.topic, 'reach', round(100.0 * z.p / tot), 'rate', z.rate) order by z.p desc, z.l)
        from (select g.l, min(g.topic) as topic, count(distinct t.family_id) as p, round(100 * sum(f.n) / nullif(sum(f.d), 0)) as rate
                from (select public.topic_plain(x.text) as x, min(x.text) as l, min(x.topic) as topic from public.topic_gold x where x.kind = 'routine' and x.part = 'library' group by 1) g
                join (select y.id, y.family_id, public.topic_plain(y.title) as x from public.tasks y where y.family_id in (select w.who from pg_temp.uw w)) t on t.x = g.x
                join (select a.task_id, count(*) filter (where c.status in ('pending', 'approved')) as n, count(*) as d from public.task_assignments a
                        join public.tasks y on y.id = a.task_id
                        cross join lateral generate_series(greatest(s1, y.start_date, (y.created_at at time zone tz)::date)::timestamp, least(p_to, coalesce(y.end_date, p_to))::timestamp, interval '1 day') e(d)
                        left join public.completions c on c.task_id = y.id and c.child_id = a.child_id and c.date = e.d::date
                       where (y.recurring and y.repeat_kind = 'daily') or public.task_occurs_on(y, e.d::date) group by 1) f on f.task_id = t.id
               group by 1 having count(distinct t.family_id) >= k order by 3 desc, 1 limit 20) z), '[]'::jsonb));
  end if;
  return res;
end $$;

-- 10. Alışkanlıklar: "kullandığı haftada" ortalaması kullanılan haftalara bölünür
create or replace function public.usage_rows(p_app text, p_to date, p_weeks integer)
returns table (sort integer, grp text, key text, label text, kind text, state text, people integer, reach numeric, prev numeric, move_p numeric,
               per_week numeric, days_week numeric, again numeric, first_days numeric, exits numeric, trend jsonb)
language plpgsql security definer set search_path = '' as $$
declare k integer := public.analysis_min_cell(); s1 date := p_to - 7 * p_weeks + 1; t0 date := p_to - greatest(84, 14 * p_weeks) + 1;
        h integer := greatest(12, 2 * p_weeks); w1 integer := h - p_weeks; w0 integer := h - 2 * p_weeks;   -- h: yüklenen hafta sayısı
begin
  return query
  with it as (select * from public.usage_items() i where i.app = p_app),
  ac as materialized (select a.who, a.w, a.since, coalesce(c.w <= a.w, false) as v2 from pg_temp.ua a left join pg_temp.uc c on c.who = a.who),
  -- taban: dönem ve hesap başına (1 = bu dönem, 0 = önceki)
  bs as materialized (select a.who, (a.w >= w1)::integer as per, bool_or(a.v2) as v2, count(*) as wk from ac a where a.w >= w0 group by 1, 2),
  bn as (select v.cv, b.per, count(*)::numeric as n from bs b cross join (values (1), (2)) v(cv) where v.cv = 1 or b.v2 group by 1, 2),
  us as materialized (select u.key, u.who, (u.w >= w1)::integer as per, sum(u.n) as n, sum(u.d) as d, count(*) as w from pg_temp.uk u where u.w >= w0 group by 1, 2, 3),
  un as (select i.key, x.per, count(*)::numeric as n, sum(x.n) as uses, sum(x.d) as days, sum(x.w) as wk, count(*) filter (where x.w >= 2) as again, count(*) filter (where b.wk >= 2) as could
           from it i join us x on x.key = i.key join bs b on b.who = x.who and b.per = x.per and (i.cv = 1 or b.v2) group by 1, 2),
  ever as (select distinct u.key from pg_temp.uk u),
  -- ilk kullanım: yalnız bu pencerede kaydolan ve öğeyi kullanan hesaplar
  fs as (select z.key, count(*) as n, percentile_cont(0.5) within group (order by z.d) as med
           from (select u.key, u.who, min(u.f) - min(a.since) as d from pg_temp.uk u join (select distinct x.who, x.since from pg_temp.ua x where x.since >= t0) a on a.who = u.who where u.f >= a.since group by 1, 2) z group by 1),
  -- ekrandan çıkış: oturumun son ekranı bu muydu (yalnız ekran satırları)
  se as materialized (select v.who, v.sid, v.key, row_number() over (partition by v.sid order by v.at desc, v.id desc) as r from pg_temp.uv v where v.scr and v.sid is not null and v.day >= s1),
  ex as (select z.key, count(*) as sess, count(*) filter (where z.last) as outs, count(distinct z.who) filter (where z.last) as people from (select x.key, x.sid, x.who, bool_or(x.r = 1) as last from se x group by 1, 2, 3) z group by 1),
  -- 12 haftanın gidişi: o hafta uygulamaya girenlerin yüzde kaçı kullandı
  ww as materialized (select a.who, a.w - h + 12 as w, a.v2 from ac a where a.w >= h - 12),
  wb as (select v.cv, g.w, count(x.who)::numeric as n from (values (1), (2)) v(cv) cross join generate_series(0, 11) g(w) left join ww x on x.w = g.w and (v.cv = 1 or x.v2) group by 1, 2),
  wu as (select i.key, z.w, count(*)::numeric as n from it i join (select u.key, u.who, u.w - h + 12 as w from pg_temp.uk u where u.w >= h - 12) z on z.key = i.key join ww x on x.who = z.who and x.w = z.w and (i.cv = 1 or x.v2) group by 1, 2),
  tr as (select i.key, jsonb_agg(case when wb.n >= k and coalesce(wu.n, 0) >= k then round(100 * wu.n / wb.n) end order by wb.w) as t from it i join wb on wb.cv = i.cv left join wu on wu.key = i.key and wu.w = wb.w group by 1),
  j as (select i.*, coalesce(b1.n, 0) as b1, coalesce(b0.n, 0) as b0, coalesce(u1.n, 0) as n1, coalesce(u0.n, 0) as n0, u1.uses, u1.days, u1.wk, u1.again as ag, u1.could,
               case when i.cv = 2 and not exists (select 1 from pg_temp.uc) then 'update' when not exists (select 1 from ever e where e.key = i.key) then 'none'
                    when coalesce(b1.n, 0) < k or coalesce(u1.n, 0) < k then 'few' else 'ok' end as st
          from it i left join bn b1 on b1.cv = i.cv and b1.per = 1 left join bn b0 on b0.cv = i.cv and b0.per = 0
          left join un u1 on u1.key = i.key and u1.per = 1 left join un u0 on u0.key = i.key and u0.per = 0)
  select j.sort, j.grp, j.key, j.label, j.kind, j.st, case when j.st = 'ok' then (j.n1::integer / 5) * 5 end, case when j.st = 'ok' then round(100 * j.n1 / j.b1) end,
         case when j.st = 'ok' and j.b0 >= k and j.n0 >= k then round(100 * j.n0 / j.b0) end,
         case when j.st = 'ok' and j.b0 >= k and j.n0 >= k and (j.n1 + j.n0) < (j.b1 + j.b0)
              then public.stat_p((j.n1 / j.b1 - j.n0 / j.b0) / nullif(sqrt((j.n1 + j.n0) / (j.b1 + j.b0) * (1 - (j.n1 + j.n0) / (j.b1 + j.b0)) * (1 / j.b1 + 1 / j.b0)), 0)) end,
         case when j.st = 'ok' then round(j.uses / j.wk, 1) end, case when j.st = 'ok' then round(j.days / j.wk, 1) end,
         case when j.st = 'ok' and j.could >= k then round(100.0 * j.ag / j.could) end, case when j.st = 'ok' and fs.n >= k then round(fs.med::numeric) end,
         case when j.st = 'ok' and j.kind = 'screen' and ex.people >= k then round(100.0 * ex.outs / ex.sess) end, case when j.st in ('ok', 'few') then tr.t end
    from j left join fs on fs.key = j.key left join ex on ex.key = j.key left join tr on tr.key = j.key
   order by j.sort;
end $$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
