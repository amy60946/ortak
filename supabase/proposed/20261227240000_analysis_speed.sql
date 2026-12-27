-- Analiz satırları daha hızlı (27 Aralık 2026 stres denemesi: 6 bin aile). Sonuç değişmez.
-- Haftanın günü, hafta ve ay yazıları satır başına değil gün başına bir kez hesaplanır.
-- Rutin oranında yapılan günler rutin başına bir kez toplanır; eskiden her gün için bütün geçmiş taranıyordu. Tekrar çalıştırılabilir.

create or replace function public.analysis_wide(p_metric text, p_from date, p_to date)
returns table (who uuid, child uuid, day date, num numeric, den numeric, week text, month text, weekday text, hour text, part text, skill text,
               difficulty text, kind text, app text, platform text, version text, age_band text, kids text, tenure text, linked text, plan text, topic text)
language plpgsql stable security definer set search_path = '' as $$
declare
  tz constant text := 'Europe/Istanbul';
  w text := (select x.who from public.analysis_metrics() x where x.metric = p_metric);
  need_plan boolean := (select 'plan' = any (x.dims) from public.analysis_metrics() x where x.metric = p_metric);
begin
  if w = 'family' then
    return query
      with gun as materialized (   -- gün başına bir kez; milyonlarca satırda yeniden hesaplanmasın
        select x.d::date as day, (x.d::date - (extract(isodow from x.d)::integer - 1))::text as week, to_char(x.d, 'YYYY-MM') as month, extract(isodow from x.d)::text as weekday
          from generate_series(p_from::timestamp, p_to::timestamp, interval '1 day') x(d)
      ), skip as materialized (
        select i.id from public.internal_accounts i where i.kind = 'family'
        union select p.family_id from public.profiles p join public.admin_users a on a.user_id = p.id where p.family_id is not null
      ), fam as materialized (
        select f.id, (f.created_at at time zone tz)::date as since, case when k.n >= 3 then '3+' else coalesce(k.n, 0)::text end as kids, l.spans,
               case when need_plan then public.family_access_of(f.id) ->> 'state' end as plan
          from public.families f
          left join (select c.family_id, count(*) as n from public.children c group by 1) k on k.family_id = f.id
          left join (select x.family_id, range_agg(daterange((x.consent_at at time zone tz)::date, (x.revoked_at at time zone tz)::date)) as spans
                       from public.clinic_links x where x.consent_at is not null and (x.revoked_at is null or x.revoked_at >= x.consent_at) group by 1) l on l.family_id = f.id
         where f.id not in (select s.id from skip s)
      ), kid as materialized (select c.id, coalesce(c.age_band, case when c.birthday is not null then public.suggest_age_band(c.birthday) end) as band from public.children c)
      select r.who, r.child, r.day, r.num, r.den, g.week, g.month, g.weekday,
             public.analysis_hour(r.hr), r.part, r.skill, r.difficulty, r.kind, r.app, r.platform, r.version, kid.band, fam.kids,
             case when r.day - fam.since < 7 then '1' when r.day - fam.since < 28 then '2' when r.day - fam.since < 91 then '3' else '4' end,
             case when coalesce(fam.spans @> r.day, false) then 'yes' else 'no' end, fam.plan, r.topic
        from public.analysis_facts(p_metric, p_from, p_to) r left join gun g on g.day = r.day join fam on fam.id = r.who left join kid on kid.id = r.child;
  else
    return query
      with gun as materialized (   -- gün başına bir kez; milyonlarca satırda yeniden hesaplanmasın
        select x.d::date as day, (x.d::date - (extract(isodow from x.d)::integer - 1))::text as week, to_char(x.d, 'YYYY-MM') as month, extract(isodow from x.d)::text as weekday
          from generate_series(p_from::timestamp, p_to::timestamp, interval '1 day') x(d)
      ), ok as materialized (
        select c.id, (c.created_at at time zone tz)::date as since from public.clinicians c where not public.is_internal('clinic', c.clinic_id))
      select r.who, r.child, r.day, r.num, r.den, g.week, g.month, g.weekday,
             public.analysis_hour(r.hr), r.part, r.skill, r.difficulty, r.kind, r.app, r.platform, r.version, null::text, null::text,
             case when r.day - ok.since < 7 then '1' when r.day - ok.since < 28 then '2' when r.day - ok.since < 91 then '3' else '4' end, null::text, null::text, null::text
        from public.analysis_facts(p_metric, p_from, p_to) r left join gun g on g.day = r.day join ok on ok.id = r.who;
  end if;
end $$;

create or replace function public.analysis_facts(p_metric text, p_from date, p_to date)
returns table (who uuid, child uuid, day date, hr integer, num numeric, den numeric,
               skill text, difficulty text, part text, kind text, app text, platform text, version text, topic text)
language plpgsql stable security definer set search_path = '' as $$
declare tz constant text := 'Europe/Istanbul';
begin
  if p_metric = 'routine_rate' then   -- bugün sayılmaz: gün bitmeden oran düşük görünür
    return query
      with tk as materialized (select x.id, x.topic from public.topic_tasks() x),
      dn as materialized (   -- rutin ve çocuk başına yapılan günler, bir kez; geçmiş uzadıkça yavaşlamasın
        select c.task_id, c.child_id, array_agg(c.date) as days from public.completions c
         where c.date between p_from and p_to and c.status in ('pending', 'approved') group by 1, 2
      )
      select a.family_id, a.child_id, g.d::date, null::integer,
             (case when g.d::date = any (dn.days) then 1 else 0 end)::numeric, 1::numeric,
             t.skill, a.difficulty, t.day_part, null::text, null::text, null::text, null::text, tk.topic
        from public.tasks t
        join tk on tk.id = t.id
        join public.task_assignments a on a.task_id = t.id
        left join dn on dn.task_id = a.task_id and dn.child_id = a.child_id
        cross join lateral generate_series(greatest(p_from, t.start_date, (t.created_at at time zone tz)::date)::timestamp,
                                           least(p_to, coalesce(t.end_date, p_to), (now() at time zone tz)::date - 1)::timestamp, interval '1 day') g(d)
       where (t.recurring and t.repeat_kind = 'daily') or public.task_occurs_on(t, g.d::date);   -- her gün olanda başlangıç/bitiş yukarıda; işlev çağrısı pahalı
  elsif p_metric in ('routine_done', 'declined_rate', 'declined_reasons', 'approval_hours', 'approval_late') then
    return query
      with tk as materialized (select x.id, x.topic from public.topic_tasks() x)
      select c.family_id, c.child_id, c.date, extract(hour from c.child_done_at at time zone tz)::integer,
             case p_metric when 'declined_rate' then (c.status = 'declined')::integer::numeric
                           when 'approval_hours' then (extract(epoch from c.reviewed_at - c.child_done_at) / 3600)::numeric
                           when 'approval_late' then (c.reviewed_at - c.child_done_at > interval '24 hours')::integer::numeric
                           else 1::numeric end,
             1::numeric, t.skill, a.difficulty, t.day_part,
             case when p_metric = 'declined_reasons' then coalesce(c.decline_reason, 'none') end, null::text, null::text, null::text, tk.topic
        from public.completions c
        join public.tasks t on t.id = c.task_id
        join tk on tk.id = t.id
        left join public.task_assignments a on a.task_id = c.task_id and a.child_id = c.child_id
       where c.date between p_from and p_to
         and case p_metric when 'routine_done' then c.status in ('pending', 'approved')
                           when 'declined_reasons' then c.status = 'declined'
                           when 'approval_hours' then c.reviewed_by is not null and c.reviewed_at >= c.child_done_at
                           when 'approval_late' then c.reviewed_by is not null and c.reviewed_at >= c.child_done_at
                           else true end;
  elsif p_metric = 'reward_requests' then
    return query
      select r.family_id, r.child_id, (r.created_at at time zone tz)::date, null::integer, r.quantity::numeric, 1::numeric,
             null::text, null::text, null::text, r.status, null::text, null::text, null::text, null::text
        from public.reward_requests r
       where (r.created_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'coin_flow' then   -- kazanılan ve harcanan İnci; miktarın kendisi, yön kind'da
    return query
      select l.family_id, l.child_id, (l.created_at at time zone tz)::date, null::integer, abs(l.amount)::numeric, 1::numeric,
             null::text, null::text, null::text, l.reason, null::text, null::text, null::text, null::text
        from public.coin_ledger l where (l.created_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'new_families' then
    return query
      select f.id, null::uuid, (f.created_at at time zone tz)::date, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, null::text, null::text, null::text, null::text, null::text
        from public.families f where (f.created_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'activation' then   -- gün = kayıt günü; yalnız ilk 7 günü dolan aile. Adımlar birbirinden bağımsız sayılır
    return query
      select f.id, null::uuid, f.since, null::integer, s.ok::integer::numeric, 1::numeric,
             null::text, null::text, null::text, s.k, null::text, null::text, null::text, null::text
        from (select x.id, x.created_at, (x.created_at at time zone tz)::date as since from public.families x) f
       cross join lateral (values
         ('1_child', exists (select 1 from public.children c where c.family_id = f.id and c.created_at < f.created_at + interval '7 days')),
         ('2_routine', exists (select 1 from public.tasks t where t.family_id = f.id and t.created_at < f.created_at + interval '7 days')),
         ('3_game', exists (select 1 from public.children c join public.activity_days y on y.user_id = c.user_id and y.app = 'child'
                             where c.family_id = f.id and y.day <= f.since + 6)),
         ('4_done', exists (select 1 from public.completions c where c.family_id = f.id and c.status <> 'declined' and c.child_done_at < f.created_at + interval '7 days')),
         ('5_approve', exists (select 1 from public.completions c where c.family_id = f.id and c.reviewed_by is not null and c.reviewed_at < f.created_at + interval '7 days'))) s(k, ok)
       where f.since between p_from and least(p_to, (now() at time zone tz)::date - 8);
  elsif p_metric = 'retention' then   -- gün = kayıt günü; o hafta içinde Moyo'yu en az bir gün açan aile. Yalnız haftası dolan aile
    return query
      select f.id, null::uuid, f.since, null::integer,
             (exists (select 1 from public.profiles p join public.activity_days y on y.user_id = p.id and y.app = 'parent'
                       where p.family_id = f.id and y.day between f.since + 7 * w.n - 7 and f.since + 7 * w.n - 1))::integer::numeric, 1::numeric,
             null::text, null::text, null::text, 'w' || lpad(w.n::text, 2, '0'), null::text, null::text, null::text, null::text
        from (select x.id, (x.created_at at time zone tz)::date as since from public.families x) f
       cross join (values (2), (4), (8), (12)) w(n)
       where f.since between p_from and p_to and f.since + 7 * w.n - 1 < (now() at time zone tz)::date;
  elsif p_metric = 'premium_rate' then   -- gün = kayıt günü; mağazadan ya da webden üyelik başlatmış aile (elle verilen sayılmaz). Kayıttan 14 gün geçmiş olmalı
    return query
      select f.id, null::uuid, f.since, null::integer,
             (exists (select 1 from public.family_subscriptions s where s.family_id = f.id and s.source <> 'manual' and (s.plan = 'premium' or s.started_at is not null)))::integer::numeric,
             1::numeric, null::text, null::text, null::text, null::text, null::text, null::text, null::text, null::text
        from (select x.id, (x.created_at at time zone tz)::date as since from public.families x) f
       where f.since between p_from and least(p_to, (now() at time zone tz)::date - 14);
  elsif p_metric = 'nudge_open' then
    return query
      select p.family_id, null::uuid, l.day, null::integer, (l.opened_at is not null)::integer::numeric, 1::numeric,
             null::text, null::text, null::text, l.rule_key, null::text, null::text, null::text, null::text
        from public.nudge_log l join public.profiles p on p.id = l.user_id
       where l.product = 'parent' and l.result = 'sent' and l.day between p_from and least(p_to, (now() at time zone tz)::date - 2);
  elsif p_metric = 'active_families' then
    return query
      select coalesce(p.family_id, c.family_id), c.id, d.day, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, null::text, d.app, u.platform, u.app_version, null::text
        from public.activity_days d
        left join public.profiles p on p.id = d.user_id and d.app = 'parent'
        left join public.children c on c.user_id = d.user_id and d.app = 'child'
        left join public.user_activity u on u.user_id = d.user_id and u.app = d.app
       where d.app in ('parent', 'child') and d.day between p_from and p_to and coalesce(p.family_id, c.family_id) is not null;
  elsif p_metric = 'feature_use' then
    return query
      select p.family_id, null::uuid, (e.occurred_at at time zone tz)::date, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, e.event, e.app, e.platform, e.app_version, null::text
        from public.app_events e join public.profiles p on p.id = e.user_id
       where e.app = 'parent' and e.event <> 'app.open' and (e.occurred_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'suggestion_accept' then
    return query
      select s.family_id, s.child_id, (s.decided_at at time zone tz)::date, null::integer,
             (s.status = 'accepted')::integer::numeric, 1::numeric, s.skill, s.difficulty, null::text, null::text, null::text, null::text, null::text, null::text
        from public.clinic_task_suggestions s
       where s.status in ('accepted', 'declined') and (s.decided_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'clinic_active' then
    return query
      select d.user_id, null::uuid, d.day, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, null::text, d.app, u.platform, u.app_version, null::text
        from public.activity_days d
        join public.clinicians c on c.id = d.user_id
        left join public.user_activity u on u.user_id = d.user_id and u.app = d.app
       where d.app = 'clinic' and d.day between p_from and p_to;
  elsif p_metric = 'clinic_feature_use' then
    return query
      select e.user_id, null::uuid, (e.occurred_at at time zone tz)::date, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, e.event, e.app, e.platform, e.app_version, null::text
        from public.app_events e join public.clinicians c on c.id = e.user_id
       where e.app = 'clinic' and e.event <> 'app.open' and (e.occurred_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'behavior_count' and public.analysis_behavior_on() then
    -- yalnız ebeveynin kendi kaydı; metin alanları ve ses okunmaz
    return query
      select b.family_id, b.child_id, (b.occurred_at at time zone tz)::date, extract(hour from b.occurred_at at time zone tz)::integer,
             1::numeric, 1::numeric, null::text, null::text, b.day_part, b.intensity::text, null::text, null::text, null::text, null::text   -- davranış yazısı hiç okunmaz (hukuk_notlari AD)
        from public.abc_events b
       where (b.occurred_at at time zone tz)::date between p_from and p_to;
  end if;
end $$;

notify pgrst, 'reload schema';
