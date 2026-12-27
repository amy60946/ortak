-- Analiz satırları daha hızlı (27 Aralık 2026 stres denemesi: 6 bin aile). Sonuç değişmez.
-- Haftanın günü, hafta ve ay yazıları satır başına değil gün başına bir kez hesaplanır. Tekrar çalıştırılabilir.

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

notify pgrst, 'reload schema';
