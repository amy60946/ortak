-- =====================================================================
-- Analiz ekranı: kimliksiz toplamlar, en alt kırılıma kadar (Oguz, 24 Aralık 2026). sozlesme/admin.md "Analiz".
-- * Yalnız sahip. Yalnız sayı, oran ve ortanca döner; ad, başlık, açıklama, not, mesaj ve medya hiç okunmaz.
-- * 10'dan az farklı aile (Mercek göstergelerinde uzman) içeren hücre gizli; geri hesaplanabilen ikinci hücre de gizli;
--   sayılar 5'e yuvarlanır, tarih haftaya yuvarlanır, en çok üç süzgeç; süzgecin dışında kalan küçük grup da korunur.
-- * Tanışma yanıtları ve uzmana bildirilen davranış olayları (behavior_incidents) hiç okunmaz.
-- * Ebeveynin kendi davranış kaydı (abc_events) yalnız app_config.analysis.behavior = true iken (metin v7 yayımlanınca).
-- Uygulama: Supabase → SQL Editor → tamamı → Run. Tekrar çalıştırılabilir. Test: supabase/test/test_analysis.sql
-- =====================================================================

-- Test ve ekip hesapları: analiz ve önerilerden çıkar (müşteri listesi ve KPI değişmez)
create table if not exists public.internal_accounts (
  kind text not null check (kind in ('family', 'clinic')),
  id uuid not null,
  added_by uuid,
  created_at timestamptz not null default now(),
  primary key (kind, id)
);
alter table public.internal_accounts enable row level security;
revoke all on public.internal_accounts from anon, authenticated;

create or replace function public.admin_set_internal(p_kind text, p_id uuid, p_on boolean, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']);
begin
  if p_kind not in ('family', 'clinic') or p_id is null or p_on is null then raise exception 'Geçersiz istek'; end if;
  if (p_kind = 'family' and not exists (select 1 from public.families where id = p_id))
     or (p_kind = 'clinic' and not exists (select 1 from public.clinics where id = p_id)) then
    raise exception 'Hesap bulunamadı';
  end if;
  if p_on then
    insert into public.internal_accounts (kind, id, added_by) values (p_kind, p_id, me) on conflict do nothing;
  else
    delete from public.internal_accounts where kind = p_kind and id = p_id;
  end if;
  perform public.admin_log(me, 'internal.set', p_kind, p_id::text, p_reason, null, jsonb_build_object('internal', p_on));
end $$;
revoke execute on function public.admin_set_internal(text, uuid, boolean, text) from public, anon;
grant execute on function public.admin_set_internal(text, uuid, boolean, text) to authenticated;

-- İşaretli hesap ya da üyesi panel yöneticisi olan aile / klinik
create or replace function public.is_internal(p_kind text, p_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.internal_accounts i where i.kind = p_kind and i.id = p_id)
      or (p_kind = 'family' and exists (select 1 from public.profiles p join public.admin_users a on a.user_id = p.id where p.family_id = p_id))
      or (p_kind = 'clinic' and exists (select 1 from public.clinicians c join public.admin_users a on a.user_id = c.id where c.clinic_id = p_id))
$$;
revoke execute on function public.is_internal(text, uuid) from public, anon, authenticated;

create or replace function public.admin_is_internal(p_kind text, p_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require();
  return jsonb_build_object('marked', exists (select 1 from public.internal_accounts where kind = p_kind and id = p_id),
                            'internal', public.is_internal(p_kind, p_id));
end $$;
revoke execute on function public.admin_is_internal(text, uuid) from public, anon;
grant execute on function public.admin_is_internal(text, uuid) to authenticated;

-- Hesap silinince işareti de silinir
create or replace function public.internal_account_drop()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  delete from public.internal_accounts where kind = tg_argv[0] and id = old.id;
  return null;
end $$;
revoke execute on function public.internal_account_drop() from public, anon, authenticated;
drop trigger if exists families_internal_drop on public.families;
create trigger families_internal_drop after delete on public.families for each row execute function public.internal_account_drop('family');
drop trigger if exists clinics_internal_drop on public.clinics;
create trigger clinics_internal_drop after delete on public.clinics for each row execute function public.internal_account_drop('clinic');

insert into public.app_config (key, value) values ('analysis', '{"min_cell": 10, "behavior": false}'::jsonb) on conflict (key) do nothing;

-- Eşik ayardan yükseltilebilir, 10'un altına inemez
create or replace function public.analysis_min_cell()
returns integer language sql stable security definer set search_path = '' as $$
  select greatest(10, coalesce((select (value ->> 'min_cell')::integer from public.app_config where key = 'analysis'), 10))
$$;
revoke execute on function public.analysis_min_cell() from public, anon, authenticated;

create or replace function public.analysis_behavior_on()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select (value ->> 'behavior')::boolean from public.app_config where key = 'analysis'), false)
$$;
revoke execute on function public.analysis_behavior_on() from public, anon, authenticated;

-- Göstergeler ve izinli kırılımlar (panel ve sunucu aynı listeyi kullanır)
create or replace function public.analysis_metrics()
returns table (metric text, label text, unit text, agg text, who text, dims text[])
language sql immutable set search_path = '' as $$
  values
    ('routine_rate', 'Rutin tamamlama oranı', 'pct', 'ratio', 'family',
      array['week','month','weekday','part','age_band','skill','difficulty','kids','tenure','linked']),
    ('routine_done', '"Yaptım" sayısı', 'count', 'sum', 'family',
      array['week','month','weekday','hour','part','age_band','skill','difficulty','kids','tenure','linked']),
    ('declined_rate', '"Yapamam" oranı', 'pct', 'ratio', 'family',
      array['week','month','weekday','part','age_band','skill','difficulty','kids','tenure','linked']),
    ('declined_reasons', '"Yapamam" nedenleri', 'count', 'sum', 'family',
      array['kind','week','month','weekday','part','age_band','skill','difficulty','kids','tenure']),
    ('approval_hours', 'Onay süresi (ortanca)', 'hours', 'median', 'family',
      array['week','month','weekday','hour','part','skill','kids','tenure']),
    ('reward_requests', 'Ödül istekleri', 'count', 'sum', 'family',
      array['week','month','weekday','kind','age_band','kids','tenure']),
    ('active_families', 'Etkin aile', 'people', 'people', 'family',
      array['week','month','weekday','app','platform','version','kids','tenure','linked']),
    ('feature_use', 'Moyo özellik kullanımı', 'people', 'people', 'family',
      array['kind','week','month','platform','version','kids','tenure']),
    ('suggestion_accept', 'Uzman önerisinin kabul oranı', 'pct', 'ratio', 'family',
      array['week','month','skill','difficulty','age_band','kids','tenure']),
    ('clinic_active', 'Etkin uzman', 'people', 'people', 'clinician',
      array['week','month','weekday','platform','version','tenure']),
    ('clinic_feature_use', 'Moyo Mercek özellik kullanımı', 'people', 'people', 'clinician',
      array['kind','week','month','platform','version','tenure']),
    ('behavior_count', 'Ebeveynin davranış kaydı sayısı', 'count', 'sum', 'family',
      array['week','month','weekday','hour','part','kind','age_band','kids','tenure'])
$$;
revoke execute on function public.analysis_metrics() from public, anon, authenticated;

create or replace function public.admin_analysis_catalog()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  return jsonb_build_object('min_cell', public.analysis_min_cell(), 'metrics', (
    select jsonb_agg(jsonb_build_object('metric', m.metric, 'label', m.label, 'unit', m.unit, 'who', m.who, 'dims', m.dims,
                                        'locked', m.metric = 'behavior_count' and not public.analysis_behavior_on()))
      from public.analysis_metrics() m));
end $$;
revoke execute on function public.admin_analysis_catalog() from public, anon;
grant execute on function public.admin_analysis_catalog() to authenticated;

-- Göstergenin ham satırları (istemciye kapalı). who = aile ya da uzman kimliği; yalnız eşik sayımı için.
create or replace function public.analysis_facts(p_metric text, p_from date, p_to date)
returns table (who uuid, child uuid, day date, hr integer, num numeric, den numeric,
               skill text, difficulty text, part text, kind text, app text, platform text, version text)
language plpgsql stable security definer set search_path = '' as $$
declare tz constant text := 'Europe/Istanbul';
begin
  if p_metric = 'routine_rate' then   -- bugün sayılmaz: gün bitmeden oran düşük görünür
    return query
      select a.family_id, a.child_id, g.d::date, null::integer,
             (case when c.status in ('pending', 'approved') then 1 else 0 end)::numeric, 1::numeric,
             t.skill, a.difficulty, t.day_part, null::text, null::text, null::text, null::text
        from public.tasks t
        join public.task_assignments a on a.task_id = t.id
        cross join lateral generate_series(greatest(p_from, t.start_date, (t.created_at at time zone tz)::date)::timestamp,
                                           least(p_to, coalesce(t.end_date, p_to), (now() at time zone tz)::date - 1)::timestamp, interval '1 day') g(d)
        left join public.completions c on c.task_id = t.id and c.child_id = a.child_id and c.date = g.d::date
       where public.task_occurs_on(t, g.d::date);
  elsif p_metric in ('routine_done', 'declined_rate', 'declined_reasons', 'approval_hours') then
    return query
      select c.family_id, c.child_id, c.date, extract(hour from c.child_done_at at time zone tz)::integer,
             case p_metric when 'declined_rate' then (c.status = 'declined')::integer::numeric
                           when 'approval_hours' then (extract(epoch from c.reviewed_at - c.child_done_at) / 3600)::numeric
                           else 1::numeric end,
             1::numeric, t.skill, a.difficulty, t.day_part,
             case when p_metric = 'declined_reasons' then coalesce(c.decline_reason, 'none') end, null::text, null::text, null::text
        from public.completions c
        join public.tasks t on t.id = c.task_id
        left join public.task_assignments a on a.task_id = c.task_id and a.child_id = c.child_id
       where c.date between p_from and p_to
         and case p_metric when 'routine_done' then c.status in ('pending', 'approved')
                           when 'declined_reasons' then c.status = 'declined'
                           when 'approval_hours' then c.reviewed_by is not null and c.reviewed_at >= c.child_done_at
                           else true end;
  elsif p_metric = 'reward_requests' then
    return query
      select r.family_id, r.child_id, (r.created_at at time zone tz)::date, null::integer, r.quantity::numeric, 1::numeric,
             null::text, null::text, null::text, r.status, null::text, null::text, null::text
        from public.reward_requests r
       where (r.created_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'active_families' then
    return query
      select coalesce(p.family_id, c.family_id), c.id, d.day, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, null::text, d.app, u.platform, u.app_version
        from public.activity_days d
        left join public.profiles p on p.id = d.user_id and d.app = 'parent'
        left join public.children c on c.user_id = d.user_id and d.app = 'child'
        left join public.user_activity u on u.user_id = d.user_id and u.app = d.app
       where d.app in ('parent', 'child') and d.day between p_from and p_to and coalesce(p.family_id, c.family_id) is not null;
  elsif p_metric = 'feature_use' then
    return query
      select p.family_id, null::uuid, (e.occurred_at at time zone tz)::date, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, e.event, e.app, e.platform, e.app_version
        from public.app_events e join public.profiles p on p.id = e.user_id
       where e.app = 'parent' and e.event <> 'app.open' and (e.occurred_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'suggestion_accept' then
    return query
      select s.family_id, s.child_id, (s.decided_at at time zone tz)::date, null::integer,
             (s.status = 'accepted')::integer::numeric, 1::numeric, s.skill, s.difficulty, null::text, null::text, null::text, null::text, null::text
        from public.clinic_task_suggestions s
       where s.status in ('accepted', 'declined') and (s.decided_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'clinic_active' then
    return query
      select d.user_id, null::uuid, d.day, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, null::text, d.app, u.platform, u.app_version
        from public.activity_days d
        join public.clinicians c on c.id = d.user_id
        left join public.user_activity u on u.user_id = d.user_id and u.app = d.app
       where d.app = 'clinic' and d.day between p_from and p_to;
  elsif p_metric = 'clinic_feature_use' then
    return query
      select e.user_id, null::uuid, (e.occurred_at at time zone tz)::date, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, e.event, e.app, e.platform, e.app_version
        from public.app_events e join public.clinicians c on c.id = e.user_id
       where e.app = 'clinic' and e.event <> 'app.open' and (e.occurred_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'behavior_count' and public.analysis_behavior_on() then
    -- yalnız ebeveynin kendi kaydı; metin alanları ve ses okunmaz
    return query
      select b.family_id, b.child_id, (b.occurred_at at time zone tz)::date, extract(hour from b.occurred_at at time zone tz)::integer,
             1::numeric, 1::numeric, null::text, null::text, b.day_part, b.intensity::text, null::text, null::text, null::text
        from public.abc_events b
       where (b.occurred_at at time zone tz)::date between p_from and p_to;
  end if;
end $$;
revoke execute on function public.analysis_facts(text, date, date) from public, anon, authenticated;

-- Sorgu. Dönüş: {metric, label, unit, who, by, split, from, to, min_cell, blocked, total {value, people, hidden}, rows [{b, s, value, people, hidden}]}
-- people 5'e aşağı yuvarlanır. blocked = süzgeç küçük bir grubu ele verir ya da toplamda yeterli aile yok (rows boş).
create or replace function public.admin_analysis(p_metric text, p_by text, p_split text default null,
                                                 p_filters jsonb default '{}'::jsonb, p_from date default null, p_to date default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  m record;
  f jsonb := coalesce(p_filters, '{}'::jsonb);
  k integer := public.analysis_min_cell();
  today date := (now() at time zone 'Europe/Istanbul')::date;
  d0 date; d1 date; key text; n integer; i integer; tot numeric; res jsonb; blocked boolean := false;
begin
  perform public.admin_require(array['owner']);
  select * into m from public.analysis_metrics() x where x.metric = p_metric;
  if not found then raise exception 'Gösterge bulunamadı'; end if;
  if p_metric = 'behavior_count' and not public.analysis_behavior_on() then
    raise exception 'Bu gösterge yeni yasal metin yayımlanınca açılır' using errcode = 'P0001', hint = 'legal_pending';
  end if;
  if p_by is null or not p_by = any (m.dims) or (p_split is not null and (p_split = p_by or not p_split = any (m.dims))) then
    raise exception 'Bu kırılım bu göstergede yok';
  end if;
  if jsonb_typeof(f) <> 'object' then raise exception 'Süzgeç geçersiz'; end if;
  select count(*) into n from jsonb_object_keys(f);
  if n > 3 then raise exception 'En çok üç süzgeç seçilebilir'; end if;
  for key in select jsonb_object_keys(f) loop
    if not key = any (m.dims) or jsonb_typeof(f -> key) <> 'string' then raise exception 'Süzgeç geçersiz'; end if;
  end loop;
  -- tam haftalar (pazartesi–pazar); en az bir, en çok 53 hafta
  d1 := least(coalesce(p_to, today), today);
  d0 := coalesce(p_from, d1 - 83);
  if d0 > d1 then raise exception 'Başlangıç bitişten sonra olamaz'; end if;
  d0 := d0 - (extract(isodow from d0)::integer - 1);
  d1 := least(d1 + (7 - extract(isodow from d1)::integer), today);
  if d1 - d0 > 371 then raise exception 'Aralık en çok bir yıl olabilir'; end if;

  drop table if exists pg_temp.analysis_rows;
  create temp table analysis_rows on commit drop as
    select r.who, r.num, r.den,
           jsonb_strip_nulls(jsonb_build_object(
             'week', to_char(date_trunc('week', r.day::timestamp), 'YYYY-MM-DD'),
             'month', to_char(r.day, 'YYYY-MM'),
             'weekday', extract(isodow from r.day)::text,
             'hour', case when r.hr is null then null when r.hr < 6 then '00-06' when r.hr < 9 then '06-09' when r.hr < 12 then '09-12'
                          when r.hr < 15 then '12-15' when r.hr < 18 then '15-18' when r.hr < 21 then '18-21' else '21-24' end,
             'part', r.part, 'skill', r.skill, 'difficulty', r.difficulty, 'kind', r.kind,
             'app', r.app, 'platform', r.platform, 'version', r.version,
             'age_band', coalesce(c.age_band, public.suggest_age_band(c.birthday)),
             'kids', case when m.who = 'family' then case when q.kids >= 3 then '3+' else q.kids::text end end,
             'tenure', case when r.day - o.since < 7 then '1' when r.day - o.since < 28 then '2' when r.day - o.since < 91 then '3' else '4' end,
             'linked', case when m.who = 'family' then case when exists (
                 select 1 from public.clinic_links l where l.family_id = r.who and (l.consent_at at time zone 'Europe/Istanbul')::date <= r.day
                    and (l.revoked_at is null or (l.revoked_at at time zone 'Europe/Istanbul')::date > r.day)) then 'yes' else 'no' end end)) as dims
      from public.analysis_facts(p_metric, d0, d1) r
      left join public.children c on c.id = r.child
      left join lateral (select count(*) as kids from public.children x where m.who = 'family' and x.family_id = r.who) q on true
      left join lateral (select (case when m.who = 'family' then (select x.created_at from public.families x where x.id = r.who)
                                      else (select x.created_at from public.clinicians x where x.id = r.who) end at time zone 'Europe/Istanbul')::date as since) o on true
     where case when m.who = 'family' then not public.is_internal('family', r.who)
                else not exists (select 1 from public.clinicians x where x.id = r.who and public.is_internal('clinic', x.clinic_id)) end;

  -- süzgecin dışında kalan 1..k-1 aile varsa sonuç o küçük grubu ele verir
  for key in select jsonb_object_keys(f) loop
    select count(distinct r.who) into n from pg_temp.analysis_rows r
     where r.dims @> (f - key) and coalesce(r.dims ->> key, '') <> (f ->> key);
    if n between 1 and k - 1 then blocked := true; end if;
  end loop;
  delete from pg_temp.analysis_rows r where not r.dims @> f;
  select count(distinct r.who) into n from pg_temp.analysis_rows r;
  if n < k then blocked := true; end if;

  drop table if exists pg_temp.analysis_cells;
  create temp table analysis_cells on commit drop as
    select coalesce(r.dims ->> p_by, '-') as b, case when p_split is null then '' else coalesce(r.dims ->> p_split, '-') end as s,
           count(distinct r.who)::integer as people,
           case m.agg when 'ratio' then round(100 * sum(r.num) / nullif(sum(r.den), 0))
                      when 'sum' then round(sum(r.num) / 5) * 5
                      when 'median' then round((percentile_cont(0.5) within group (order by r.num))::numeric, 1)
                      else floor(count(distinct r.who) / 5.0) * 5 end as value,
           count(distinct r.who) < k as hidden
      from pg_temp.analysis_rows r where not blocked group by 1, 2;
  -- ikincil gizleme: satır ya da sütun toplamından bulunabilen tek (ya da birlikte küçük) gizli hücre varsa en küçük görünen de gizlenir
  for i in 1..50 loop
    with g as (
      select 'b' as axis, c.b as v, count(*) filter (where c.hidden) as h, coalesce(sum(c.people) filter (where c.hidden), 0) as hp,
             count(*) filter (where not c.hidden) as vis from pg_temp.analysis_cells c where p_split is not null group by c.b
      union all
      select 's', c.s, count(*) filter (where c.hidden), coalesce(sum(c.people) filter (where c.hidden), 0),
             count(*) filter (where not c.hidden) from pg_temp.analysis_cells c group by c.s
    ), pick as (
      select x.b, x.s from g join lateral (
        select c.b, c.s from pg_temp.analysis_cells c
         where not c.hidden and case g.axis when 'b' then c.b = g.v else c.s = g.v end
         order by c.people, c.b, c.s limit 1) x on true
       where g.vis > 0 and g.h > 0 and (g.h = 1 or g.hp < k)
    )
    update pg_temp.analysis_cells c set hidden = true from pick p where c.b = p.b and c.s = p.s;
    exit when not found;
  end loop;

  select case m.agg when 'ratio' then round(100 * sum(r.num) / nullif(sum(r.den), 0))
                    when 'sum' then round(sum(r.num) / 5) * 5
                    when 'median' then round((percentile_cont(0.5) within group (order by r.num))::numeric, 1)
                    else floor(count(distinct r.who) / 5.0) * 5 end into tot
    from pg_temp.analysis_rows r;
  res := jsonb_build_object('metric', m.metric, 'label', m.label, 'unit', m.unit, 'who', m.who, 'by', p_by, 'split', p_split,
    'from', d0, 'to', d1, 'min_cell', k, 'blocked', blocked,
    'total', jsonb_build_object('value', case when blocked then null else tot end,
                                'people', case when n >= k then n / 5 * 5 end, 'hidden', blocked),
    'rows', coalesce((select jsonb_agg(jsonb_build_object('b', c.b, 's', nullif(c.s, ''), 'hidden', c.hidden,
                               'value', case when not c.hidden then c.value end, 'people', case when not c.hidden then c.people / 5 * 5 end)
                             order by c.b, c.s) from pg_temp.analysis_cells c), '[]'::jsonb));
  drop table pg_temp.analysis_rows;
  drop table pg_temp.analysis_cells;
  return res;
end $$;
revoke execute on function public.admin_analysis(text, text, text, jsonb, date, date) from public, anon;
grant execute on function public.admin_analysis(text, text, text, jsonb, date, date) to authenticated;

select public.finite_time_guard_attach();
