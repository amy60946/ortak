-- TEŞHİS (yalnız okur, hiçbir şeyi değiştirmez). 18 Aralık 2026, Koordinatör.
-- Oyun "Ailen bakıyor" gösteriyor ama Moyo'da onay bekleyen yok: iki görevin sunucudaki kaydı.
-- Kişisel veri döndürmez (ad yok; kimlikler kısaltılmış).
with t as (
  select id, family_id, title, recurring, repeat_kind, requires_review, routine_id is not null as rutin,
         created_at, left(id::text, 8) as gorev
    from public.tasks
   where title in ('1 dakika derin nefes egzersizi yap', 'Ailece film gecesi yap')
)
select t.gorev, t.title, t.recurring, t.repeat_kind, t.requires_review, t.rutin,
       left(t.family_id::text, 8) as gorev_ailesi,
       (select count(*) from public.task_assignments a where a.task_id = t.id) as atama,
       c.date, c.status, left(c.family_id::text, 8) as kayit_ailesi, left(c.child_id::text, 8) as cocuk,
       c.created_at at time zone 'Europe/Istanbul' as kayit_zamani,
       (select count(*) from public.notifications n where n.kind in ('task_done','retry_done')
          and n.data ->> 'task_id' = t.id::text and n.data ->> 'date' = c.date::text) as bildirim,
       (select string_agg(distinct left(ch.family_id::text, 8), ',') from public.children ch where ch.id = c.child_id) as cocugun_ailesi
  from t left join public.completions c on c.task_id = t.id and c.date >= current_date - 3
 order by c.date desc nulls last, t.title;
