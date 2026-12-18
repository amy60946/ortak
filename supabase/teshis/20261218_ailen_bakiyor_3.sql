-- TEŞHİS 3 (yalnız okur, hiçbir şeyi değiştirmez). 18 Aralık 2026, Koordinatör. Saatler İstanbul saati.
-- Çocuğun ve ebeveynin bugünkü uygulama olayları (sürüm, cihaz), çocuğun bugünkü bütün macera kayıtları.
with ch as (
  select c.id, c.user_id, c.family_id from public.children c
   where c.id in (select x.child_id from public.completions x join public.tasks t on t.id = x.task_id
                   where t.title = '1 dakika derin nefes egzersizi yap' and x.date = current_date)
)
select 'olay ' || e.app as satir, e.occurred_at at time zone 'Europe/Istanbul' as zaman, e.event as ne,
       e.app_version as surum, e.platform, left(e.props::text, 120) as ayrinti
  from public.app_events e join ch on ch.user_id = e.user_id
 where e.occurred_at >= now() - interval '12 hours'
union all
select 'olay ' || e.app, e.occurred_at at time zone 'Europe/Istanbul', e.event, e.app_version, e.platform, left(e.props::text, 120)
  from public.app_events e join public.profiles p on p.id = e.user_id
 where p.family_id in (select family_id from ch) and e.occurred_at >= now() - interval '12 hours'
union all
select 'kayıt', x.created_at at time zone 'Europe/Istanbul', x.status, left(t.title, 40),
       case when t.routine_id is null then 'tekli' else 'rutin' end,
       'onay: ' || coalesce(to_char(x.reviewed_at at time zone 'Europe/Istanbul', 'HH24:MI:SS'), '-')
  from public.completions x join ch on ch.id = x.child_id join public.tasks t on t.id = x.task_id
 where x.date = current_date
order by 2;
