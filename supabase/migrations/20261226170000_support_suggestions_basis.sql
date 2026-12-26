-- =====================================================================
-- Destek önerileri (1B): açık rıza yerine kapatma, çocuğun adı yerine yaş grubu
-- Oguz, 26 Aralık 2026: ayrı izin ekranı yok. Dayanak meşru menfaat (KVKK md. 5/2-f), metin Ebeveyn Aydınlatma 15-b.
-- Canlıdaki 20261225140000 ile metin arasındaki farkları kapatır:
--   * child_analysis_children(): herkesin onayı aranmaz; ailede bir ebeveyn kapattıysa o ailenin hiçbir çocuğu okunmaz.
--   * Çocuğun adı dönmez, yaş grubu döner (K, A, B, C; doğum günü ve seçim yoksa boş).
--   * Davranış günlüğü, sayısı dahil, hiç okunmaz; "Davranış kaydı artan" listesi kalktı.
--   * "Düzenli giden" listesi kalktı: metindeki amaç yalnız rutini ZORLAŞAN aileye öneri.
--   * Kullanılmayan izin defteri (child_analysis_consents) ve işlevleri kalkar. Bölüm hiç açılmadığı için boştur; boş değilse dosya durur.
-- KAPALI kalır: "legal" işaretini yalnız 15-b'yi yayımlayan SQL yazar, bölümü owner panelden ayrıca açar.
-- Önce 20261226160000_support_suggestions_optout.sql. Tekrar çalıştırılabilir. Test: supabase/test/test_option_children.sql
-- =====================================================================
do $$ begin
  if to_regclass('public.support_suggestion_optouts') is null then
    raise exception 'Önce 20261226160000_support_suggestions_optout.sql çalıştırılmalı';
  end if;
end $$;

-- Model değişince eski işaretler geçmez. Yayın SQL'i "legal" yazmadan önce model = 'optout' olduğuna bakar.
update public.app_config
   set value = jsonb_set(value, '{children}', '{"legal": false, "on": false, "model": "optout"}'::jsonb), updated_at = now()
 where key = 'panel_options' and value -> 'children' ->> 'model' is distinct from 'optout';

create or replace function public.child_analysis_children()
returns table (child_id uuid, family_id uuid) language sql stable security definer set search_path = '' as $$
  select c.id, c.family_id from public.children c
   where public.panel_option_legal('children') and not public.is_internal('family', c.family_id)
     and exists (select 1 from public.profiles p where p.family_id = c.family_id)
     and not exists (select 1 from public.profiles p join public.support_suggestion_optouts o on o.user_id = p.id where p.family_id = c.family_id)
$$;
revoke execute on function public.child_analysis_children() from public, anon, authenticated;

create or replace function public.child_analysis_age(p_child uuid)
returns text language sql stable security definer set search_path = '' as $$
  select coalesce(c.age_band, case when c.birthday is not null then public.age_band(c.birthday, null) end) from public.children c where c.id = p_child
$$;
revoke execute on function public.child_analysis_age(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------- hesap (hiçbir yerde saklanmaz)
-- Artık kapatmayan bütün çocuklar okunduğu için listeler de burada, tek geçişte bulunur.
drop function if exists public.child_analysis_facts();   -- dönen sütunlar değişti
create or replace function public.child_analysis_facts()
returns table (child_id uuid, family_id uuid, planned integer, done integer, planned_prev integer, done_prev integer, declined integer, answered integer,
               waiting integer, last_done date, lists text[])
language sql stable security definer set search_path = '' as $$
  with t as (select (now() at time zone 'Europe/Istanbul')::date as d), k as materialized (select * from public.child_analysis_children()),
  occ as (
    select k.child_id, g.d::date > t.d - 29 as cur, count(*)::integer as planned, count(*) filter (where c.status in ('pending', 'approved'))::integer as done
      from k cross join t join public.task_assignments a on a.child_id = k.child_id join public.tasks s on s.id = a.task_id
      cross join lateral generate_series(greatest(t.d - 56, s.start_date, (s.created_at at time zone 'Europe/Istanbul')::date)::timestamp,
                                         least(t.d - 1, coalesce(s.end_date, t.d - 1))::timestamp, interval '1 day') g(d)
      left join public.completions c on c.task_id = s.id and c.child_id = k.child_id and c.date = g.d::date
     -- task_occurs_on ile aynı kural; her gün ve haftalık rutin satır içinde (bütün çocuklarda işlev çağrısı 10 kat yavaş). Başlangıç ve bitiş yukarıdaki aralıkta.
     where case when s.recurring and s.repeat_kind = 'daily' then true
                when s.recurring and s.repeat_kind = 'weekly' then extract(isodow from g.d)::smallint = any (s.repeat_days)
                else public.task_occurs_on(s, g.d::date) end group by 1, 2),
  cmp as (
    select k.child_id, count(*) filter (where c.status = 'declined' and c.date > t.d - 29)::integer as declined, count(*) filter (where c.date > t.d - 29)::integer as answered,
           count(*) filter (where c.status = 'pending' and c.child_done_at < now() - interval '48 hours')::integer as waiting,
           max(c.date) filter (where c.status in ('pending', 'approved')) as last_done
      from k cross join t join public.completions c on c.child_id = k.child_id and c.date > t.d - 84 group by 1),   -- metin: yalnız son 12 hafta
  f as (
    select k.child_id, k.family_id, coalesce(o.planned, 0) as planned, coalesce(o.done, 0) as done, coalesce(p.planned, 0) as planned_prev, coalesce(p.done, 0) as done_prev,
           coalesce(cmp.declined, 0) as declined, coalesce(cmp.answered, 0) as answered, coalesce(cmp.waiting, 0) as waiting, cmp.last_done
      from k left join occ o on o.child_id = k.child_id and o.cur left join occ p on p.child_id = k.child_id and not p.cur left join cmp on cmp.child_id = k.child_id)
  select f.*, array_remove(array[
           case when f.planned >= 10 and f.planned_prev >= 10 and f.done::numeric / nullif(f.planned, 0) <= f.done_prev::numeric / nullif(f.planned_prev, 0) - 0.20 then 'rate_drop' end,
           case when f.planned >= 14 and f.done::numeric / nullif(f.planned, 0) < 0.5 then 'low_rate' end,
           case when f.answered >= 8 and f.declined::numeric / nullif(f.answered, 0) >= 0.25 then 'declined' end,
           case when f.waiting >= 5 then 'waiting' end,
           case when f.planned >= 14 and coalesce(f.last_done < t.d - 14, true) then 'quiet' end], null)
    from f cross join t
$$;
revoke execute on function public.child_analysis_facts() from public, anon, authenticated;

create or replace function public.child_analysis_lists()
returns table (ord integer, key text, label text, meaning text, action text) language sql immutable set search_path = '' as $$
  values (1, 'rate_drop', 'Tamamlaması düşen', 'Son 28 günde oran, önceki 28 güne göre en az 20 puan düştü (iki dönemde de en az 10 planlı rutin)', 'Rutin sayısını ve saatini gözden geçirmeyi öner; açık destek talebi varsa öne al.'),
         (2, 'low_rate', 'Az tamamlanan', 'Son 28 günde planlı rutinlerin yarısından azı yapıldı (en az 14 planlı rutin)', 'Daha az ve daha kısa rutinle başlamayı öner.'),
         (3, 'declined', '"Yapamam" çok olan', 'Yanıtların en az dörtte biri "Yapamam" (en az 8 yanıt)', 'Rutinin zorluğunu düşürmeyi ya da adımlara bölmeyi öner.'),
         (4, 'waiting', 'Onay bekleyen', 'En az 5 "Yaptım" 48 saatten uzun süredir onay bekliyor', 'Ebeveyne onay hatırlatmasının ulaşıp ulaşmadığına bak.'),
         (5, 'quiet', 'Rutini duran', 'Planlı rutini var, 14 gündür hiçbiri yapılmadı', 'Cihaz bağlantısını ve bildirimleri kontrol et.')
$$;
revoke execute on function public.child_analysis_lists() from public, anon, authenticated;

drop function if exists public.child_analysis_members(text);   -- eşleşme artık child_analysis_facts().lists

-- ---------------------------------------------------------------- panel (yalnız owner)
create or replace function public.admin_children_lists()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  perform public.panel_option_gate('children');
  return (with f as materialized (select x.lists from public.child_analysis_facts() x)
    select jsonb_build_object('open', (select count(*) from f),
      'children', (select count(*) from public.children c where not public.is_internal('family', c.family_id)),
      'lists', (select jsonb_agg(jsonb_build_object('key', l.key, 'label', l.label, 'meaning', l.meaning, 'action', l.action,
                                                    'n', (select count(*) from f where l.key = any (f.lists))) order by l.ord) from public.child_analysis_lists() l)));
end $$;
revoke execute on function public.admin_children_lists() from public, anon;
grant execute on function public.admin_children_lists() to authenticated;

create or replace function public.admin_children_list(p_key text, p_reason text, p_limit integer default 50, p_offset integer default 0)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); lim integer := least(greatest(coalesce(p_limit, 50), 1), 100); off integer := greatest(coalesce(p_offset, 0), 0); res jsonb;
begin
  perform public.panel_option_gate('children');
  if not exists (select 1 from public.child_analysis_lists() l where l.key = p_key) then raise exception 'Liste bulunamadı'; end if;
  with f as materialized (select x.* from public.child_analysis_facts() x where p_key = any (x.lists))
  select jsonb_build_object('total', (select count(*) from f), 'rows', coalesce((select jsonb_agg(to_jsonb(q)) from (
      select f.child_id, f.family_id, public.child_analysis_age(f.child_id) as age_band, m.name as family, f.planned, f.done, f.planned_prev, f.done_prev, f.declined, f.answered, f.waiting, f.last_done
        from f join public.children c on c.id = f.child_id join public.families m on m.id = f.family_id order by c.created_at, c.id limit lim offset off) q), '[]'::jsonb)) into res;
  perform public.admin_log(me, 'children.list_view', 'system', 'children:' || p_key, p_reason, null, jsonb_build_object('n', jsonb_array_length(res -> 'rows'), 'offset', off));
  return res;
end $$;
revoke execute on function public.admin_children_list(text, text, integer, integer) from public, anon;
grant execute on function public.admin_children_list(text, text, integer, integer) to authenticated;

-- Tek çocuğun 12 haftalık gidişi
create or replace function public.admin_child_trend(p_child uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); k record; today date := (now() at time zone 'Europe/Istanbul')::date; res jsonb;
begin
  perform public.panel_option_gate('children');
  select * into k from public.child_analysis_children() x where x.child_id = p_child;
  if not found then raise exception 'Bu çocuğun gidişine bakılamaz: destek önerileri kapatılmış' using errcode = 'P0001', hint = 'opted_out'; end if;
  with w as (select g.d::date as wk from generate_series(date_trunc('week', today::timestamp) - interval '11 weeks', date_trunc('week', today::timestamp), interval '1 week') g(d)),
  o as (select date_trunc('week', g.d)::date as wk, count(*) as planned, count(*) filter (where c.status in ('pending', 'approved')) as done, count(*) filter (where c.status = 'declined') as declined
          from public.task_assignments a join public.tasks s on s.id = a.task_id
          cross join lateral generate_series(greatest((select min(wk) from w), s.start_date, (s.created_at at time zone 'Europe/Istanbul')::date)::timestamp,
                                             least(today - 1, coalesce(s.end_date, today - 1))::timestamp, interval '1 day') g(d)
          left join public.completions c on c.task_id = s.id and c.child_id = p_child and c.date = g.d::date
         where a.child_id = p_child and public.task_occurs_on(s, g.d::date) group by 1)
  select jsonb_build_object('child_id', p_child, 'family_id', k.family_id, 'age_band', public.child_analysis_age(p_child),
           'weeks', jsonb_agg(jsonb_build_object('week', w.wk, 'planned', coalesce(o.planned, 0), 'done', coalesce(o.done, 0), 'declined', coalesce(o.declined, 0)) order by w.wk))
    into res from w left join o on o.wk = w.wk;
  perform public.admin_log(me, 'children.trend_view', 'family', k.family_id::text, p_reason, null, jsonb_build_object('child', p_child));
  return res;
end $$;
revoke execute on function public.admin_child_trend(uuid, text) from public, anon;
grant execute on function public.admin_child_trend(uuid, text) to authenticated;

-- ---------------------------------------------------------------- kullanılmayan izin defteri
drop function if exists public.child_analysis_consent_set(uuid, boolean, text, text);
drop function if exists public.child_analysis_consent();
drop function if exists public.child_analysis_version();

do $$
declare
  d text := pg_get_functiondef('public.data_export_of(uuid)'::regprocedure);
  part text := $a$
  -- çocuk bazında analiz izinleri
  out := out || jsonb_build_object('cocuk_analiz_izinleri', coalesce((select jsonb_agg(jsonb_build_object('child_id', x.child_id, 'verildi', x.granted, 'metin', x.text_version, 'zaman', x.created_at) order by x.id)
    from public.child_analysis_consents x where x.user_id = p_user), '[]'));$a$;
begin
  if position('cocuk_analiz_izinleri' in d) = 0 then return; end if;
  if (length(d) - length(replace(d, part, ''))) <> length(part) then raise exception 'data_export_of beklenen biçimde değil; elle güncellenmeli'; end if;
  execute replace(d, part, '');
end $$;

do $$ begin
  if to_regclass('public.child_analysis_consents') is null then return; end if;
  if exists (select 1 from public.child_analysis_consents) then raise exception 'child_analysis_consents boş değil; silinmedi, önce kayıtlara bakılmalı'; end if;
  drop table public.child_analysis_consents;
end $$;
drop function if exists public.child_analysis_consents_guard();

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
