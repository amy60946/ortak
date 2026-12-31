-- TEŞHİS (yalnız okur, hiçbir şeyi değiştirmez). 25 Aralık 2026. Saatler İstanbul saati. Ad, e-posta, cihaz anahtarı döndürmez.
-- "Ailen bakıyor" kalması, "Yaptım"/"Yapamam" kayıtları ve telefona gitmeyen bildirimler. Sonuç tek hücre: metnin tamamı kopyalanır.
with aile as (
  select c.family_id from public.completions c join public.tasks t on t.id = c.task_id
   where c.date >= current_date - 3
     and exists (select 1 from public.tasks a where a.family_id = c.family_id and a.title = '1 dakika derin nefes egzersizi yap')
     and exists (select 1 from public.tasks b where b.family_id = c.family_id and b.title = 'Ailece film gecesi yap')
   group by 1 order by count(*) desc limit 1
), s as (
  select 1 as k, c.date::text as o, 'GÜN ' || c.date || ' ' || c.status || ': ' || count(*) as x
    from public.completions c where c.family_id = (select family_id from aile) and c.date >= current_date - 9 group by c.date, c.status
  union all
  select 2, c.date::text || to_char(c.child_done_at, 'HH24MISS'),
         'KAYIT ' || c.date || ' [' || left(c.task_id::text, 4) || '/' || left(c.child_id::text, 4) || case when t.routine_id is null then ' tekli' else ' rutin' end || '] '
         || left(t.title, 38) || ' = ' || c.status || ' yaptım ' || coalesce(to_char(c.child_done_at at time zone 'Europe/Istanbul', 'DD HH24:MI:SS'), '-')
         || ' karar ' || coalesce(to_char(c.reviewed_at at time zone 'Europe/Istanbul', 'DD HH24:MI:SS'), '-')
    from public.completions c join public.tasks t on t.id = c.task_id
   where c.family_id = (select family_id from aile) and (c.date >= current_date - 1 or (c.status = 'pending' and c.date >= current_date - 30))
  union all
  select 3, lpad(e.id::text, 12, '0'),
         'OLAY ' || e.day || ' ' || to_char(e.at at time zone 'Europe/Istanbul', 'DD HH24:MI:SS') || ' [' || coalesce(left(e.task_id::text, 4), '-') || '] '
         || e.actor || ' ' || e.event || coalesce(' (' || e.decline_reason || ')', '')
    from public.completion_events e left join public.tasks t on t.id = e.task_id
   where e.family_id = (select family_id from aile)
     and (e.day >= current_date - 1 or (e.day >= current_date - 8 and (t.title in ('1 dakika derin nefes egzersizi yap', 'Ailece film gecesi yap') or e.event in ('undo', 'reopen', 'redo'))))
  union all
  select 4, lpad(n.id::text, 12, '0'),
         'BİLDİRİM ' || to_char(n.created_at at time zone 'Europe/Istanbul', 'DD HH24:MI:SS') || ' ' || n.app || ' ' || n.kind || case when n.push then ' push' else ' yalnız-liste' end
         || ' gönderim ' || coalesce(to_char(n.apns_sent_at at time zone 'Europe/Istanbul', 'HH24:MI:SS'), '-') || ' okundu ' || coalesce(to_char(n.read_at at time zone 'Europe/Istanbul', 'DD HH24:MI'), '-')
         || ' kişi ' || left(n.user_id::text, 4)
    from public.notifications n where n.family_id = (select family_id from aile) and n.created_at > now() - interval '3 days'
  union all
  select 5, p.id::text, 'EBEVEYN ' || left(p.id::text, 4) || ' tercih ' || public.parent_notification_prefs_of(p.id)::text || ' anahtar '
         || coalesce((select string_agg(k.app || '/' || k.platform || ' ' || to_char(k.updated_at at time zone 'Europe/Istanbul', 'DD.MM HH24:MI'), ', ') from public.push_tokens k where k.user_id = p.id), 'YOK')
    from public.profiles p where p.family_id = (select family_id from aile)
  union all
  select 6, c.id::text, 'ÇOCUK ' || left(c.id::text, 4) || ' bildirim ' || coalesce((select c2.enabled::text from public.child_push_settings c2 where c2.child_id = c.id), 'ayar yok') || ' anahtar '
         || coalesce((select string_agg(k.app || '/' || k.platform || ' ' || to_char(k.updated_at at time zone 'Europe/Istanbul', 'DD.MM HH24:MI'), ', ') from public.push_tokens k where k.user_id = c.user_id), 'YOK')
    from public.children c where c.family_id = (select family_id from aile)
  union all
  select 7, to_char(a.occurred_at, 'YYYYMMDDHH24MISS'), 'KULLANIM ' || a.app || ' ' || to_char(a.occurred_at at time zone 'Europe/Istanbul', 'DD HH24:MI:SS') || ' ' || a.event || ' sürüm ' || coalesce(a.app_version, '-') || ' ' || left(coalesce(a.props::text, ''), 80)
    from public.app_events a
   where a.occurred_at > now() - interval '40 hours' and a.event in ('task.review', 'task.review_undo', 'task.done', 'task.cant')
     and (a.user_id in (select id from public.profiles where family_id = (select family_id from aile)) or a.user_id in (select user_id from public.children where family_id = (select family_id from aile)))
)
select string_agg(x, E'\n' order by k, o) as sonuc from s;
