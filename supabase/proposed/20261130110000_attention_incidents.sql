-- =====================================================================
-- Dikkat özetinde bildirilen olaylar (ÖNERİ, 30 Kasım 2026; uygulanmadı). Tekrar çalıştırılabilir.
-- Neden: Moyo Mercek ana ekranındaki "Ebeveynden yeni" bölümü ebeveynin bildirdiği olayları (behavior_incidents,
--   migrations/20261110110000_target_behaviors.sql) saymıyor; yalnız davranış kaydını (abc_events) ve öneri kararlarını sayıyor.
-- Ne: clinic_attention_summary() yanıtının SONUNA iki alan eklenir:
--     incidents_7d       son 7 günde bildirilen olay (bildirim zamanı created_at; abc_7d ile aynı kural)
--     incidents_last_at  son olayın bildirim zamanı
--   Olay paylaşıma göre sayılır (behavior_incidents.link_id = paylaşım): "olay: klinik okur" politikasıyla aynı kapsam. Bağı
--   boşalmış (ailede kalan) olay ve çocuğun başka klinikle paylaşımındaki olay sayılmaz.
--   Var olan 14 alanın adı, sırası ve türü DEĞİŞMEDİ; eski uygulama sürümü fazla alanı yok sayar. Tek hesap değişikliği:
--   last_family_at artık bildirilen olayı da sayar (olay bildiren aile "Sessiz kalanlar"a düşmesin; eski sürümde de düzelir). Erişim kuralı aynı: kendi çalışma alanı, etkin paylaşım, clinician_access, clinic_link_visible.
--   Dönüş tipi değiştiği için işlev düşürülüp yeniden kurulur (PostgreSQL `create or replace` ile sütun ekletmez); izinler aynı.
-- Önceki tanım: migrations/20261102600000_clinic_attention_summary.sql (gövde aynen; yalnız `bi` birleşimi ve iki alan eklendi).
-- Sözleşme: sozlesme/veritabani.md 25. Test: supabase/test/test_clinic_attention_summary.sql (4b. bölüm).
-- =====================================================================

do $$ begin
  if to_regclass('public.behavior_incidents') is null then
    raise exception 'Önce migrations/20261110110000_target_behaviors.sql çalıştırılmalı (behavior_incidents yok)';
  end if;
end $$;

drop function if exists public.clinic_attention_summary();
create function public.clinic_attention_summary()
returns table (
  link_id           uuid,
  last_family_at    timestamptz,   -- ailenin son kaydı (görev "yaptım"/onay, davranış kaydı, bildirilen olay, program uygulaması, öneri kararı)
  done_7d           integer,       -- son 7 günde "yaptım" ya da onay alan görev günü
  abc_7d            integer,       -- son 7 günde girilen davranış kaydı
  abc_last_at       timestamptz,
  logs_7d           integer,       -- son 7 günde program uygulama kaydı
  decided_7d        integer,       -- son 7 günde ebeveynin karar verdiği öneri
  decided_last_at   timestamptz,
  pending           integer,       -- ebeveyn kararı bekleyen öneri
  drafts            integer,       -- gönderilmemiş taslak (rutin paketi ya da tek öneri sayısı)
  plan_unsent       integer,       -- gönderilmiş sürümden farklı hedef/program
  goals_active      integer,       -- süren hedef
  review_due        integer,       -- değerlendirme zamanı gelmiş hedef
  plan_published_at timestamptz,
  incidents_7d      integer,       -- son 7 günde ebeveynin bildirdiği olay (YENİ)
  incidents_last_at timestamptz    -- son olayın bildirim zamanı (YENİ)
)
language sql stable security definer set search_path = '' as $$
  with ls as (
    select l.id, l.child_id, l.plan_published_at
      from public.clinic_links l
     where l.clinic_id = public.my_clinic_id() and l.status = 'active' and public.clinician_access()
       and public.clinic_link_visible(l.id)
  ),
  d as (select (now() at time zone 'Europe/Istanbul')::date as today, now() - interval '7 days' as since)
  select ls.id,
         nullif(greatest(coalesce(c.last_at, '-infinity'), coalesce(a.last_at, '-infinity'),
                         coalesce(g.last_at, '-infinity'), coalesce(s.decided_last_at, '-infinity'),
                         coalesce(bi.last_at, '-infinity')), '-infinity'::timestamptz),
         coalesce(c.n7, 0), coalesce(a.n7, 0), a.last_at, coalesce(g.n7, 0),
         coalesce(s.decided_7d, 0), s.decided_last_at, coalesce(s.pending, 0), coalesce(s.drafts, 0),
         coalesce(pg.n, 0) + coalesce(pm.n, 0), coalesce(gs.active, 0), coalesce(gs.due, 0),
         ls.plan_published_at,
         coalesce(bi.n7, 0), bi.last_at
    from ls cross join d
    left join lateral (
      select max(greatest(x.created_at, coalesce(x.child_done_at, x.created_at), coalesce(x.reviewed_at, x.created_at))) as last_at,
             count(*) filter (where greatest(coalesce(x.child_done_at, x.created_at), coalesce(x.reviewed_at, x.created_at)) >= d.since)::integer as n7
        from public.completions x where x.child_id = ls.child_id
    ) c on true
    left join lateral (
      select max(x.created_at) as last_at, count(*) filter (where x.created_at >= d.since)::integer as n7
        from public.abc_events x where x.child_id = ls.child_id
    ) a on true
    left join lateral (
      select max(x.created_at) as last_at, count(*) filter (where x.created_at >= d.since)::integer as n7
        from public.care_module_logs x join public.care_modules m on m.id = x.module_id where m.link_id = ls.id
    ) g on true
    left join lateral (
      select max(x.decided_at) filter (where x.status in ('accepted', 'declined')) as decided_last_at,
             count(*) filter (where x.status in ('accepted', 'declined') and x.decided_at >= d.since)::integer as decided_7d,
             count(*) filter (where x.status = 'pending')::integer as pending,
             count(distinct coalesce(x.routine_group, x.id)) filter (where x.status = 'draft')::integer as drafts
        from public.clinic_task_suggestions x where x.link_id = ls.id
    ) s on true
    -- gönderilmiş sürümden farklı hedef/program: care_plan_snapshot_hold'un yazacağı hâl ile pub karşılaştırılır
    left join lateral (
      select count(*)::integer as n from public.clinic_goals x
       where x.link_id = ls.id and (case when x.shared and not x.archived then jsonb_build_object(
               'title', x.title, 'description', x.description, 'domain', x.domain, 'measure', x.measure, 'baseline', x.baseline,
               'target', x.target, 'weeks', x.weeks, 'home_support', x.home_support, 'status', x.status, 'position', x.position) end)
             is distinct from x.pub
    ) pg on true
    left join lateral (
      select count(*)::integer as n from public.care_modules m
       where m.link_id = ls.id and (case when m.status <> 'planned' then jsonb_build_object(
               'title', m.title, 'aim', m.aim, 'practice', m.practice, 'checklist', m.checklist, 'status', m.status, 'position', m.position,
               'goal_ids', coalesce((select jsonb_agg(y.goal_id order by gg.position, gg.created_at)
                                       from public.care_module_goals y join public.clinic_goals gg on gg.id = y.goal_id
                                      where y.module_id = m.id and gg.pub is not null), '[]'::jsonb)) end)
             is distinct from m.pub
    ) pm on true
    left join lateral (
      select count(*)::integer as active,
             count(*) filter (where
               coalesce(r.last_week, (x.created_at at time zone 'UTC')::date) <= d.today - 28
               or (x.weeks is not null and d.today >= (x.created_at at time zone 'UTC')::date + x.weeks * 7
                   and (r.last_week is null or r.last_week < (x.created_at at time zone 'UTC')::date + x.weeks * 7 - 7)))::integer as due
        from public.clinic_goals x
        left join lateral (select max(w.week) as last_week from public.goal_ratings w where w.goal_id = x.id) r on true
       where x.link_id = ls.id and x.status = 'active' and not x.archived
    ) gs on true
    -- ebeveynin bildirdiği olaylar: bu paylaşıma bağlı olanlar ("olay: klinik okur" ile aynı kapsam)
    left join lateral (
      select max(x.created_at) as last_at, count(*) filter (where x.created_at >= d.since)::integer as n7
        from public.behavior_incidents x where x.link_id = ls.id
    ) bi on true
$$;
revoke execute on function public.clinic_attention_summary() from public, anon;
grant execute on function public.clinic_attention_summary() to authenticated;
