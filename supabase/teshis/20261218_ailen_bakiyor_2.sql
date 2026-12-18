-- TEŞHİS 2 (yalnız okur, hiçbir şeyi değiştirmez). 18 Aralık 2026, Koordinatör. Saatler İstanbul saati.
-- Bugünkü iki görevi kim, ne zaman onayladı; çocuğun "Yaptım" anı; bildirimler ne zaman oluştu ve okundu.
with c as (
  select c.*, t.title from public.completions c join public.tasks t on t.id = c.task_id
   where t.title in ('1 dakika derin nefes egzersizi yap', 'Ailece film gecesi yap') and c.date >= current_date - 1
)
select 'kayıt' as satir, c.title, c.status,
       c.child_done_at at time zone 'Europe/Istanbul' as cocuk_yaptim,
       c.created_at at time zone 'Europe/Istanbul' as son_yazim,
       c.reviewed_at at time zone 'Europe/Istanbul' as onay_zamani,
       left(c.reviewed_by::text, 8) as kisi,
       (select left(p.family_id::text, 8) from public.profiles p where p.id = c.reviewed_by) as kisinin_ailesi,
       null::text as tur, null::timestamp as bildirim_okundu
  from c
union all
select 'bildirim', c.title, n.kind, null, n.created_at at time zone 'Europe/Istanbul', null,
       left(n.user_id::text, 8), (select left(p.family_id::text, 8) from public.profiles p where p.id = n.user_id),
       n.app || case when n.push then ' push' else ' push yok' end, n.read_at at time zone 'Europe/Istanbul'
  from c join public.notifications n on n.data ->> 'task_id' = c.task_id::text and n.data ->> 'date' = c.date::text
union all
select 'ebeveyn', null, null, null, null, null, left(p.id::text, 8), left(p.family_id::text, 8), null, null
  from public.profiles p where p.family_id in (select family_id from c)
order by 1, 5;
