-- =====================================================================
-- Seçenek 1B: çocuk bazında kimlikli analiz (KAPALI gelir; karar Oguz'da)
-- Kurallar (sozlesme/admin.md "Karar bekleyen seçenekler"):
--   * Yalnız ebeveynin o çocuk için verdiği AYRI açık rıza geçerliyken; metin sürümü güncel olmalı. Rızasız çocuk hiç okunmaz, sayısı bile yalnız toplamda görünür.
--   * Ailedeki her ebeveyn ayrı ayrı izin verir; biri vermezse ya da geri alırsa çocuk listede yoktur. Geri alma her zaman çalışır ve anında geçerlidir: sonuç saklanmaz.
--   * Okunan: rutin tamamlama, "Yapamam", bekleyen onay, ebeveynin davranış günlüğünün SAYISI. Okunmayan: her türlü yazı, ses, fotoğraf, mesaj,
--     tanışma yanıtları, davranış takibi (uzmanla ilgili), uzman kaydı ve uzman bağlantısı.
--   * Puan, tanı, risk derecesi yok. Tanıtım, fiyat ya da erişim farkı için kullanılmaz; dışa aktarma yok.
-- Önce 20261225130000_panel_options.sql. Tekrar çalıştırılabilir. Test: supabase/test/test_option_children.sql
-- =====================================================================
-- version: yayımlanan rıza metninin sürümü; yayın SQL'i "legal" ile birlikte yazar
update public.app_config set value = '{"children": {"legal": false, "on": false, "version": null}}'::jsonb || value where key = 'panel_options';

create table if not exists public.child_analysis_consents (
  id            bigint generated always as identity primary key,
  user_id       uuid not null references auth.users (id) on delete cascade,
  child_id      uuid not null references public.children (id) on delete cascade,
  granted       boolean not null,
  text_version  text not null check (text_version ~ '^cocuk-analiz-v[0-9]{1,3}$'),
  platform      text check (platform in ('ios', 'android', 'web')),
  created_at    timestamptz not null default now()
);
create index if not exists child_analysis_consents_last on public.child_analysis_consents (child_id, user_id, id desc);
alter table public.child_analysis_consents enable row level security;
revoke all on public.child_analysis_consents from anon, authenticated;

create or replace function public.child_analysis_consents_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' and (not exists (select 1 from auth.users where id = old.user_id)
                           or not exists (select 1 from public.children where id = old.child_id)) then return old; end if;
  raise exception 'İzin kaydı değiştirilemez';
end $$;
revoke execute on function public.child_analysis_consents_guard() from public, anon, authenticated;
drop trigger if exists child_analysis_consents_guard on public.child_analysis_consents;
create trigger child_analysis_consents_guard before update or delete on public.child_analysis_consents for each row execute function public.child_analysis_consents_guard();
drop trigger if exists child_analysis_consents_no_truncate on public.child_analysis_consents;
create trigger child_analysis_consents_no_truncate before truncate on public.child_analysis_consents for each statement execute function public.child_analysis_consents_guard();

create or replace function public.child_analysis_version()
returns text language sql stable security definer set search_path = '' as $$
  select case when public.panel_option_legal('children') then (select value -> 'children' ->> 'version' from public.app_config where key = 'panel_options') end
$$;
revoke execute on function public.child_analysis_version() from public, anon, authenticated;

-- Rızası geçerli çocuklar: ailedeki HER ebeveynin son kaydı güncel metne onay (Açık Rıza Metinleri 4.1). Biri vermediyse ya da geri aldıysa çocuk yok.
create or replace function public.child_analysis_children()
returns table (child_id uuid, family_id uuid) language sql stable security definer set search_path = '' as $$
  select c.id, c.family_id from public.children c
   where public.child_analysis_version() is not null and not public.is_internal('family', c.family_id)
     and exists (select 1 from public.profiles p where p.family_id = c.family_id)
     and not exists (select 1 from public.profiles p where p.family_id = c.family_id
           and not coalesce((select x.granted and x.text_version = public.child_analysis_version() from public.child_analysis_consents x
                              where x.user_id = p.id and x.child_id = c.id order by x.id desc limit 1), false))
$$;
revoke execute on function public.child_analysis_children() from public, anon, authenticated;

-- ---------------------------------------------------------------- Moyo (ebeveyn)
create or replace function public.child_analysis_consent()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := auth.uid(); fam uuid := public.my_family_id();
begin
  if uid is null or fam is null then raise exception 'Yalnız ebeveyn' using errcode = '42501'; end if;
  return jsonb_build_object('available', public.child_analysis_version() is not null, 'version', public.child_analysis_version(),
    'children', coalesce((select jsonb_agg(jsonb_build_object('child_id', l.child_id, 'version', l.text_version, 'at', l.created_at,
        'active', exists (select 1 from public.child_analysis_children() k where k.child_id = l.child_id)) order by l.id)
      from (select distinct on (c.child_id) c.* from public.child_analysis_consents c join public.children k on k.id = c.child_id and k.family_id = fam
             where c.user_id = uid order by c.child_id, c.id desc) l where l.granted), '[]'::jsonb));
end $$;
revoke execute on function public.child_analysis_consent() from public, anon;
grant execute on function public.child_analysis_consent() to authenticated;

create or replace function public.child_analysis_consent_set(p_child uuid, p_on boolean, p_version text default null, p_platform text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); fam uuid := public.my_family_id(); cur record;
begin
  if uid is null or fam is null then raise exception 'Yalnız ebeveyn' using errcode = '42501'; end if;
  if p_on is null then raise exception 'Geçersiz seçim'; end if;
  if not exists (select 1 from public.children c where c.id = p_child and c.family_id = fam) then raise exception 'Çocuk bulunamadı' using errcode = '42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended('child_analysis:' || uid::text || ':' || p_child::text, 0));
  select x.granted, x.text_version into cur from public.child_analysis_consents x where x.user_id = uid and x.child_id = p_child order by x.id desc limit 1;
  if p_on then
    if public.child_analysis_version() is null then raise exception 'Bu ayar şu an kullanılamıyor'; end if;
    if p_version is distinct from public.child_analysis_version() then raise exception 'İzin metni değişti; sayfayı yenile' using errcode = 'P0001', hint = 'version_changed'; end if;
    if cur.granted is not true or cur.text_version <> p_version then
      insert into public.child_analysis_consents (user_id, child_id, granted, text_version, platform) values (uid, p_child, true, p_version, p_platform);
    end if;
  elsif cur.granted is not false then   -- hiç vermemiş ebeveynin "hayır"ı da yazılır
    if cur.text_version is not null or public.child_analysis_version() is not null then
      insert into public.child_analysis_consents (user_id, child_id, granted, text_version, platform)
      values (uid, p_child, false, coalesce(cur.text_version, public.child_analysis_version()), p_platform);
    end if;
  end if;
  return public.child_analysis_consent();
end $$;
revoke execute on function public.child_analysis_consent_set(uuid, boolean, text, text) from public, anon;
grant execute on function public.child_analysis_consent_set(uuid, boolean, text, text) to authenticated;

-- ---------------------------------------------------------------- hesap (yalnız rızalı çocuklar; hiçbir yerde saklanmaz)
create or replace function public.child_analysis_facts()
returns table (child_id uuid, family_id uuid, planned integer, done integer, planned_prev integer, done_prev integer, declined integer, answered integer,
               waiting integer, behaviors integer, behaviors_prev integer, last_done date)
language sql stable security definer set search_path = '' as $$
  with t as (select (now() at time zone 'Europe/Istanbul')::date as d), k as materialized (select * from public.child_analysis_children()),
  occ as (
    select k.child_id, g.d::date > t.d - 29 as cur, count(*)::integer as planned, count(*) filter (where c.status in ('pending', 'approved'))::integer as done
      from k cross join t join public.task_assignments a on a.child_id = k.child_id join public.tasks s on s.id = a.task_id
      cross join lateral generate_series(greatest(t.d - 56, s.start_date, (s.created_at at time zone 'Europe/Istanbul')::date)::timestamp,
                                         least(t.d - 1, coalesce(s.end_date, t.d - 1))::timestamp, interval '1 day') g(d)
      left join public.completions c on c.task_id = s.id and c.child_id = k.child_id and c.date = g.d::date
     where public.task_occurs_on(s, g.d::date) group by 1, 2),
  cmp as (
    select k.child_id, count(*) filter (where c.status = 'declined' and c.date > t.d - 29)::integer as declined, count(*) filter (where c.date > t.d - 29)::integer as answered,
           count(*) filter (where c.status = 'pending' and c.child_done_at < now() - interval '48 hours')::integer as waiting,
           max(c.date) filter (where c.status in ('pending', 'approved')) as last_done
      from k cross join t join public.completions c on c.child_id = k.child_id and c.date > t.d - 84 group by 1),   -- metin: yalnız son 12 hafta
  beh as (
    select k.child_id, count(*) filter (where e.occurred_at >= now() - interval '28 days')::integer as n,
           count(*) filter (where e.occurred_at < now() - interval '28 days' and e.occurred_at >= now() - interval '56 days')::integer as prev
      from k join public.abc_events e on e.child_id = k.child_id and e.family_id = k.family_id group by 1)
  select k.child_id, k.family_id, coalesce(o.planned, 0), coalesce(o.done, 0), coalesce(p.planned, 0), coalesce(p.done, 0), coalesce(cmp.declined, 0), coalesce(cmp.answered, 0),
         coalesce(cmp.waiting, 0), coalesce(beh.n, 0), coalesce(beh.prev, 0), cmp.last_done
    from k left join occ o on o.child_id = k.child_id and o.cur left join occ p on p.child_id = k.child_id and not p.cur
           left join cmp on cmp.child_id = k.child_id left join beh on beh.child_id = k.child_id
$$;
revoke execute on function public.child_analysis_facts() from public, anon, authenticated;

-- Listeler: bir çocuk birden çok listede olabilir. Eşikler ekranda yazar; derece ya da puan üretilmez.
create or replace function public.child_analysis_lists()
returns table (ord integer, key text, label text, meaning text, action text) language sql immutable set search_path = '' as $$
  values (1, 'rate_drop', 'Tamamlaması düşen', 'Son 28 günde oran, önceki 28 güne göre en az 20 puan düştü (iki dönemde de en az 10 planlı rutin)', 'Rutin sayısını ve saatini gözden geçirmeyi öner; açık destek talebi varsa öne al.'),
         (2, 'low_rate', 'Az tamamlanan', 'Son 28 günde planlı rutinlerin yarısından azı yapıldı (en az 14 planlı rutin)', 'Daha az ve daha kısa rutinle başlamayı öner.'),
         (3, 'declined', '"Yapamam" çok olan', 'Yanıtların en az dörtte biri "Yapamam" (en az 8 yanıt)', 'Rutinin zorluğunu düşürmeyi ya da adımlara bölmeyi öner.'),
         (4, 'waiting', 'Onay bekleyen', 'En az 5 "Yaptım" 48 saatten uzun süredir onay bekliyor', 'Ebeveyne onay hatırlatmasının ulaşıp ulaşmadığına bak.'),
         (5, 'behavior_up', 'Davranış kaydı artan', 'Ebeveynin günlüğünde son 28 günde önceki döneme göre en az 3 kayıt ve %50 artış', 'Kayıt sayısı artmış olabilir, davranış artmamış olabilir. Yalnız destek isterse yardım et.'),
         (6, 'quiet', 'Rutini duran', 'Planlı rutini var, 14 gündür hiçbiri yapılmadı', 'Cihaz bağlantısını ve bildirimleri kontrol et.'),
         (7, 'steady', 'Düzenli giden', 'Son 28 günde planlı rutinlerin en az %80''i yapıldı (en az 14 planlı rutin)', 'Neyin işe yaradığını öğrenmek için görüş iste.')
$$;
revoke execute on function public.child_analysis_lists() from public, anon, authenticated;

create or replace function public.child_analysis_members(p_key text)
returns setof uuid language sql stable security definer set search_path = '' as $$
  select f.child_id from public.child_analysis_facts() f
   where case p_key
     when 'rate_drop' then f.planned >= 10 and f.planned_prev >= 10 and f.done::numeric / f.planned <= f.done_prev::numeric / f.planned_prev - 0.20
     when 'low_rate' then f.planned >= 14 and f.done::numeric / f.planned < 0.5
     when 'declined' then f.answered >= 8 and f.declined::numeric / f.answered >= 0.25
     when 'waiting' then f.waiting >= 5
     when 'behavior_up' then f.behaviors >= f.behaviors_prev + 3 and f.behaviors >= f.behaviors_prev * 1.5
     when 'quiet' then f.planned >= 14 and coalesce(f.last_done < (now() at time zone 'Europe/Istanbul')::date - 14, true)
     when 'steady' then f.planned >= 14 and f.done::numeric / f.planned >= 0.8
     else false end
$$;
revoke execute on function public.child_analysis_members(text) from public, anon, authenticated;

-- ---------------------------------------------------------------- panel (yalnız owner)
create or replace function public.admin_children_lists()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  perform public.panel_option_gate('children');
  return jsonb_build_object('consented', (select count(*) from public.child_analysis_children()),
    'children', (select count(*) from public.children c where not public.is_internal('family', c.family_id)),
    'lists', (select jsonb_agg(jsonb_build_object('key', l.key, 'label', l.label, 'meaning', l.meaning, 'action', l.action,
                                                  'n', (select count(*) from public.child_analysis_members(l.key))) order by l.ord) from public.child_analysis_lists() l));
end $$;
revoke execute on function public.admin_children_lists() from public, anon;
grant execute on function public.admin_children_lists() to authenticated;

create or replace function public.admin_children_list(p_key text, p_reason text, p_limit integer default 50, p_offset integer default 0)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); lim integer := least(greatest(coalesce(p_limit, 50), 1), 100); off integer := greatest(coalesce(p_offset, 0), 0); res jsonb;
begin
  perform public.panel_option_gate('children');
  if not exists (select 1 from public.child_analysis_lists() l where l.key = p_key) then raise exception 'Liste bulunamadı'; end if;
  select jsonb_build_object('total', (select count(*) from public.child_analysis_members(p_key)), 'rows', coalesce((select jsonb_agg(to_jsonb(q)) from (
      select f.child_id, f.family_id, c.name, m.name as family, f.planned, f.done, f.planned_prev, f.done_prev, f.declined, f.answered, f.waiting, f.behaviors, f.behaviors_prev, f.last_done
        from public.child_analysis_facts() f join public.children c on c.id = f.child_id join public.families m on m.id = f.family_id
       where f.child_id in (select public.child_analysis_members(p_key)) order by c.created_at, c.id limit lim offset off) q), '[]'::jsonb)) into res;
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
  if not found then raise exception 'Bu çocuk için geçerli izin yok' using errcode = 'P0001', hint = 'no_consent'; end if;
  with w as (select g.d::date as wk from generate_series(date_trunc('week', today::timestamp) - interval '11 weeks', date_trunc('week', today::timestamp), interval '1 week') g(d)),
  o as (select date_trunc('week', g.d)::date as wk, count(*) as planned, count(*) filter (where c.status in ('pending', 'approved')) as done, count(*) filter (where c.status = 'declined') as declined
          from public.task_assignments a join public.tasks s on s.id = a.task_id
          cross join lateral generate_series(greatest((select min(wk) from w), s.start_date, (s.created_at at time zone 'Europe/Istanbul')::date)::timestamp,
                                             least(today - 1, coalesce(s.end_date, today - 1))::timestamp, interval '1 day') g(d)
          left join public.completions c on c.task_id = s.id and c.child_id = p_child and c.date = g.d::date
         where a.child_id = p_child and public.task_occurs_on(s, g.d::date) group by 1),
  b as (select date_trunc('week', e.occurred_at at time zone 'Europe/Istanbul')::date as wk, count(*) as n from public.abc_events e where e.child_id = p_child and e.family_id = k.family_id group by 1)
  select jsonb_build_object('child_id', p_child, 'family_id', k.family_id, 'name', (select c.name from public.children c where c.id = p_child),
           'weeks', jsonb_agg(jsonb_build_object('week', w.wk, 'planned', coalesce(o.planned, 0), 'done', coalesce(o.done, 0), 'declined', coalesce(o.declined, 0), 'behaviors', coalesce(b.n, 0)) order by w.wk))
    into res from w left join o on o.wk = w.wk left join b on b.wk = w.wk;
  perform public.admin_log(me, 'children.trend_view', 'family', k.family_id::text, p_reason, null, jsonb_build_object('child', p_child));
  return res;
end $$;
revoke execute on function public.admin_child_trend(uuid, text) from public, anon;
grant execute on function public.admin_child_trend(uuid, text) to authenticated;

-- KVKK veri dökümü (data_export_of): çocuk bazında analiz izinleri (bir kez eklenir)
do $$
declare
  d text := pg_get_functiondef('public.data_export_of(uuid)'::regprocedure);
  anchor text := E'\n  return out;\nend';
  addition text := $a$
  -- çocuk bazında analiz izinleri
  out := out || jsonb_build_object('cocuk_analiz_izinleri', coalesce((select jsonb_agg(jsonb_build_object('child_id', x.child_id, 'verildi', x.granted, 'metin', x.text_version, 'zaman', x.created_at) order by x.id)
    from public.child_analysis_consents x where x.user_id = p_user), '[]'));$a$;
begin
  if position('cocuk_analiz_izinleri' in d) > 0 then return; end if;
  if (length(d) - length(replace(d, anchor, ''))) <> length(anchor) then raise exception 'data_export_of beklenen biçimde değil; elle güncellenmeli'; end if;
  execute replace(d, anchor, addition || anchor);
end $$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
