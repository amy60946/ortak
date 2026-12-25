-- =====================================================================
-- Okuma motoru (Oguz, 25 Aralık 2026). sozlesme/admin.md "Okuma motoru".
-- Sayıyı anlama, anlamı adıma, adımı ölçülen sonuca çevirir:
--   1) değişim gerçek mi (aile bazında sınama), 2) nereden geliyor (kırılım payı), 3) hangi grup geride (en açıklayıcı grup),
--   4) hafta olağan mı (önceki 8 haftadan beklenen aralık), 5) uygulanan iş işe yaradı mı (önce/sonra, ötekilerle karşılaştırarak).
-- * Yalnız toplam, oran ve grup adı; aile, çocuk ya da uzman kimliği hiçbir sonuçta ve kalıcı tabloda yok. En az 10 aile kuralı burada da geçerli.
-- * Dış servis ve yapay zekâ servisi yok; bütün hesap veritabanında, aynı veri aynı sonucu verir.
-- * Yanlış alarm: her aile tek gözlem sayılır (aynı ailenin yüzlerce adımı kanıtı şişirmez); çok sayıda karşılaştırma Benjamini-Hochberg ile düzeltilir.
-- Önce 20261225090000_analysis.sql ve 20261225100000_insights.sql. Tekrar çalıştırılabilir. Test: supabase/test/test_analysis_engine.sql
-- =====================================================================

-- ---------------------------------------------------------------- 1. Takvim: okul, bayram ve ekip notları
create table if not exists public.analysis_calendar (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('school', 'holiday', 'note')),
  label text not null check (char_length(label) between 2 and 80),
  day_from date not null,
  day_to date not null,
  created_by uuid,
  created_at timestamptz not null default now(),
  check (day_to >= day_from and day_to - day_from <= 120),
  unique (label, day_from)
);
alter table public.analysis_calendar enable row level security;
revoke all on public.analysis_calendar from anon, authenticated;
-- MEB 2026-2027 çalışma takvimi (genelge 13 Haziran 2026) ve 2027 dini bayramları
insert into public.analysis_calendar (kind, label, day_from, day_to) values
  ('school', 'Okulların açıldığı hafta', '2026-09-14', '2026-09-20'),
  ('school', 'Birinci dönem ara tatili', '2026-11-16', '2026-11-20'),
  ('school', 'Yarıyıl tatili', '2027-01-25', '2027-02-05'),
  ('school', 'İkinci dönem ara tatili', '2027-03-08', '2027-03-12'),
  ('holiday', 'Ramazan Bayramı', '2027-03-08', '2027-03-11'),
  ('holiday', 'Kurban Bayramı', '2027-05-15', '2027-05-19'),
  ('school', 'Yaz tatilinin başı', '2027-06-26', '2027-07-25')
on conflict (label, day_from) do nothing;

create or replace function public.admin_calendar()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'kind', c.kind, 'label', c.label, 'from', c.day_from, 'to', c.day_to) order by c.day_from desc)
                     from public.analysis_calendar c), '[]'::jsonb);
end $$;
revoke execute on function public.admin_calendar() from public, anon;
grant execute on function public.admin_calendar() to authenticated;

create or replace function public.admin_calendar_add(p_label text, p_from date, p_to date, p_reason text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); r bigint;
begin
  if p_from is null or char_length(trim(coalesce(p_label, ''))) not between 2 and 80 then raise exception 'Ad (2-80 harf) ve başlangıç günü gerekli'; end if;
  if coalesce(p_to, p_from) < p_from or coalesce(p_to, p_from) - p_from > 120 then raise exception 'Bitiş, başlangıçtan sonra ve en çok 120 gün olabilir'; end if;
  insert into public.analysis_calendar (kind, label, day_from, day_to, created_by) values ('note', trim(p_label), p_from, coalesce(p_to, p_from), me) returning id into r;
  perform public.admin_log(me, 'calendar.add', 'system', 'calendar:' || r, p_reason, null, jsonb_build_object('label', trim(p_label), 'from', p_from, 'to', coalesce(p_to, p_from)));
  return r;
exception when unique_violation then raise exception 'Bu not zaten var';
end $$;
revoke execute on function public.admin_calendar_add(text, date, date, text) from public, anon;
grant execute on function public.admin_calendar_add(text, date, date, text) to authenticated;

create or replace function public.admin_calendar_remove(p_id bigint, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); old public.analysis_calendar%rowtype;
begin
  delete from public.analysis_calendar where id = p_id returning * into old;
  if old.id is null then raise exception 'Kayıt bulunamadı'; end if;
  perform public.admin_log(me, 'calendar.remove', 'system', 'calendar:' || p_id, p_reason, jsonb_build_object('label', old.label, 'from', old.day_from, 'to', old.day_to), null);
end $$;
revoke execute on function public.admin_calendar_remove(bigint, text) from public, anon;
grant execute on function public.admin_calendar_remove(bigint, text) to authenticated;

-- ---------------------------------------------------------------- 2. Hesap yardımcıları
-- İki yönlü olasılık (Abramowitz-Stegun 26.2.17); erf() eski sürümlerde yok
create or replace function public.stat_p(p_z numeric)
returns numeric language sql immutable set search_path = '' as $$
  select case when p_z is null then 1 else least(1, greatest(0, (2 * exp(-x * x / 2) / sqrt(2 * pi())
           * (0.319381530 * t - 0.356563782 * t ^ 2 + 1.781477937 * t ^ 3 - 1.821255978 * t ^ 4 + 1.330274429 * t ^ 5))::numeric)) end
    from (select y.x, 1 / (1 + 0.2316419 * y.x) as t from (select least(abs(coalesce(p_z, 0)), 30)::double precision as x) y) q
$$;
revoke execute on function public.stat_p(numeric) from public, anon, authenticated;

-- Motorun okuduğu göstergeler. better: hangi yön iyi · gap: grubun geride sayılacağı en az fark (puan) · change: anlamlı değişim (oranda puan, sayıda yüzde)
-- dims: değişimin kaynağı aranan kırılımlar. Kişi ve toplam göstergelerinde kullanım süresi (tenure) yok: hesap eskidikçe grup değiştirir, kaynak gibi görünür.
-- lag: gün = kayıt günü olan göstergede dolması gereken süre · trend: gece değişim aranır · scan: gece geride kalan grup aranır
create or replace function public.analysis_goals()
returns table (metric text, name text, better text, gap numeric, change numeric, lag integer, only_kind text, trend boolean, scan boolean, dims text[], pairs text[])
language sql immutable set search_path = '' as $$
  values
    ('routine_rate', 'Rutin tamamlama', 'up', 10, 5, 0, null, true, true, array['topic','part','skill','difficulty','weekday','age_band','kids','tenure'],
       array['topic|age_band','topic|part','part|age_band','part|skill','skill|age_band','difficulty|age_band','part|weekday']),
    ('declined_rate', '"Yapamam" oranı', 'down', 8, 5, 0, null, true, true, array['topic','part','skill','difficulty','age_band','kids','tenure'], array['topic|age_band','skill|age_band']),
    ('approval_late', 'Geç onay oranı', 'down', 15, 8, 0, null, true, true, array['part','weekday','hour','kids','tenure'], array[]::text[]),
    ('nudge_open', 'Hatırlatmaya dokunma', 'up', 10, 8, 0, null, true, true, array['kind','weekday','tenure'], array[]::text[]),
    ('suggestion_accept', 'Uzman önerisi kabulü', 'up', 15, 10, 0, null, true, true, array['skill','difficulty','age_band'], array[]::text[]),
    ('activation', 'İlk hafta kurulumu', 'up', 15, 8, 8, null, true, false, array['kind','kids'], array[]::text[]),
    ('retention', '4. hafta kalıcılığı', 'up', 15, 8, 28, 'w04', true, false, array['kids','linked'], array[]::text[]),
    ('premium_rate', 'Satın alan aile oranı', 'up', 10, 3, 14, null, true, false, array['kids','linked'], array[]::text[]),
    ('active_families', 'Etkin aile', 'up', null, 10, 0, null, true, false, array['app','platform','version','kids'], array[]::text[]),
    ('new_families', 'Yeni aile', 'up', null, 20, 0, null, true, false, array[]::text[], array[]::text[]),
    ('clinic_active', 'Etkin uzman', 'up', null, 10, 0, null, true, false, array['platform','version'], array[]::text[]),
    ('routine_done', '"Yaptım" sayısı', 'up', null, 10, 0, null, false, false, array['topic','part','skill','age_band','difficulty'], array[]::text[]),
    ('reward_requests', 'Ödül istekleri', 'up', null, 15, 0, null, false, false, array['age_band','kids'], array[]::text[]),
    ('declined_reasons', '"Yapamam" cevapları', 'down', null, 15, 0, null, false, false, array['kind','topic','part','skill','difficulty','age_band'], array[]::text[]),
    ('coin_flow', 'İnci hareketi', 'up', null, 15, 0, null, false, false, array['kind','age_band'], array[]::text[]),
    ('feature_use', 'Özellik kullanan aile', 'up', null, 10, 0, null, false, false, array['kind','platform','version'], array[]::text[]),
    ('clinic_feature_use', 'Özellik kullanan uzman', 'up', null, 10, 0, null, false, false, array['kind','platform','version'], array[]::text[]),
    ('behavior_count', 'Davranış kaydı sayısı', 'none', null, 15, 0, null, false, false, array['part','age_band','kids'], array[]::text[])
$$;
revoke execute on function public.analysis_goals() from public, anon, authenticated;

-- Grup adı, cümle içinde (panelde de aynı değerler: admin-panel src/lib/analysis.ts)
create or replace function public.insight_group(p_dim text, p_val text)
returns text language sql stable security definer set search_path = '' as $$
  select coalesce(case
    when p_dim is null then ''
    when p_dim = 'part' then public.insight_name(p_val) || ' rutinleri'
    when p_dim = 'topic' then coalesce('"' || (select t.label from public.analysis_topics() t where t.key = p_val) || '" konusu', 'konusu bulunamayan kayıtlar')
    when p_dim = 'skill' then public.insight_name(p_val) || ' adımları'
    when p_dim = 'difficulty' then case p_val when 'easy' then 'kolay adımlar' when 'medium' then 'orta zorlukta adımlar' when 'hard' then 'zor adımlar' end
    when p_dim = 'weekday' then (array['pazartesi günleri','salı günleri','çarşamba günleri','perşembe günleri','cuma günleri','cumartesi günleri','pazar günleri'])[p_val::integer]
    when p_dim = 'hour' then p_val || ' saatleri'
    when p_dim = 'age_band' then case p_val when 'K' then '5 yaş ve altı' when 'A' then '6-8 yaş' when 'B' then '9-12 yaş' when 'C' then '13 yaş ve üstü' end
    when p_dim = 'kids' then case p_val when '1' then 'tek çocuklu aileler' when '2' then 'iki çocuklu aileler' when '3+' then 'üç ve daha çok çocuklu aileler' else 'çocuk eklememiş aileler' end
    when p_dim = 'tenure' then case p_val when '1' then 'ilk haftasındaki hesaplar' when '2' then '2-4. haftasındaki hesaplar' when '3' then '2-3. ayındaki hesaplar' else '3 aydan eski hesaplar' end
    when p_dim = 'linked' then case p_val when 'yes' then 'uzmanı olan aileler' else 'uzmanı olmayan aileler' end
    when p_dim = 'platform' then case p_val when 'ios' then 'iPhone ve iPad' when 'android' then 'Android' when 'web' then 'web' end
    when p_dim = 'version' then p_val || ' sürümü'
    when p_dim = 'app' then public.insight_name(p_val)
    when p_dim = 'kind' then coalesce((select r.label from public.nudge_rules r where r.key = p_val) || ' hatırlatması',
      case p_val when '1_child' then 'çocuk ekleme' when '2_routine' then 'ilk rutini kurma' when '3_game' then 'oyunu bağlama' when '4_done' then 'ilk "Yaptım"' when '5_approve' then 'ilk onay'
                 when 'task' then 'kazanılan İnci' when 'spend' then 'harcanan İnci' when 'adjust' then 'elle düzeltilen İnci' when 'task_undo' then 'geri alınan İnci' when 'welcome' then 'hoş geldin İncisi' end, public.insight_name(p_val)) end, 'bilinmeyen')
$$;
revoke execute on function public.insight_group(text, text) from public, anon, authenticated;

-- Bir göstergenin aile bazında toplanmış satırları, geçici tabloda. per: 1 = son dönem, 0 = önceki dönem, -1 = daha eski (yalnız hafta aralığı için)
create or replace function public.analysis_load(p_metric text, p_from date, p_to date, p_prev date, p_cut date)
returns void language plpgsql security definer set search_path = '' as $$
declare g record;
begin
  select * into g from public.analysis_goals() x where x.metric = p_metric;
  drop table if exists pg_temp.ax;
  create temp table ax on commit drop as
    select r.who, case when r.day >= p_cut then 1 when r.day >= p_prev then 0 else -1 end as per, r.week::date as wk, r.weekday, r.hour, r.part, r.skill, r.difficulty, r.kind,
           r.app, r.platform, r.version, r.age_band, r.kids, r.tenure, r.linked, r.plan, r.topic, sum(r.num) as n, sum(r.den) as d, false as gone
      from public.analysis_wide(p_metric, p_from, p_to) r where g.only_kind is null or r.kind = g.only_kind
     group by 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18;
  analyze pg_temp.ax;
end $$;
revoke execute on function public.analysis_load(text, date, date, date, date) from public, anon, authenticated;

-- Son dönem / önceki dönem. Oranda her ailenin iki dönemdeki sapması birlikte alınır (aynı aile iki dönemde de vardır, bağımsız sayılmaz).
create or replace function public.analysis_change(p_agg text)
returns table (v0 numeric, v1 numeric, diff numeric, se numeric, z numeric, people0 integer, people1 integer)
language plpgsql security definer set search_path = '' as $$
begin
  if p_agg = 'ratio' then
    return query
      with f as (select a.who, coalesce(sum(a.n) filter (where a.per = 0), 0) as n0, coalesce(sum(a.d) filter (where a.per = 0), 0) as d0,
                        coalesce(sum(a.n) filter (where a.per = 1), 0) as n1, coalesce(sum(a.d) filter (where a.per = 1), 0) as d1 from pg_temp.ax a where a.per >= 0 group by a.who),
      t as (select sum(n0) / nullif(sum(d0), 0) as r0, sum(n1) / nullif(sum(d1), 0) as r1, sum(d0) as s0, sum(d1) as s1,
                   count(*) filter (where d0 > 0) as p0, count(*) filter (where d1 > 0) as p1, count(*) as m from f)
      select 100 * t.r0, 100 * t.r1, 100 * (t.r1 - t.r0), q.se, 100 * (t.r1 - t.r0) / nullif(q.se, 0), t.p0::integer, t.p1::integer
        from t cross join lateral (select 100 * sqrt(sum(((f.n1 - t.r1 * f.d1) / nullif(t.s1, 0) - (f.n0 - t.r0 * f.d0) / nullif(t.s0, 0)) ^ 2) * t.m / greatest(t.m - 1, 1)) as se from f) q;
  else
    return query
      with f as (select a.who, case when p_agg = 'people' then (count(*) filter (where a.per = 0) > 0)::integer::numeric else coalesce(sum(a.n) filter (where a.per = 0), 0) end as x0,
                        case when p_agg = 'people' then (count(*) filter (where a.per = 1) > 0)::integer::numeric else coalesce(sum(a.n) filter (where a.per = 1), 0) end as x1,
                        count(*) filter (where a.per = 0) as c0, count(*) filter (where a.per = 1) as c1 from pg_temp.ax a where a.per >= 0 group by a.who)
      select sum(f.x0), sum(f.x1), sum(f.x1 - f.x0), sqrt(sum((f.x1 - f.x0) ^ 2)), sum(f.x1 - f.x0) / nullif(sqrt(sum((f.x1 - f.x0) ^ 2)), 0),
             count(*) filter (where f.c0 > 0)::integer, count(*) filter (where f.c1 > 0)::integer from f;
  end if;
end $$;
revoke execute on function public.analysis_change(text) from public, anon, authenticated;

-- Değişimin kaynağı. Oranda: rate = grubun kendi oranı değişti, mix = grubun payı değişti; ikisinin toplamı değişimin tamamıdır.
-- zd: grubun değişimi ötekilerin değişiminden farklı mı
create or replace function public.analysis_drivers(p_agg text, p_dims text[])
returns table (dim text, val text, v0 numeric, v1 numeric, rate numeric, mix numeric, weight numeric, weight0 numeric, zd numeric, people0 integer, people1 integer)
language plpgsql security definer set search_path = '' as $$
declare k text;
begin
  foreach k in array coalesce(p_dims, array[]::text[]) loop
    if p_agg = 'ratio' then
      return query execute format($q$
        with u as (select a.who, coalesce(a.%1$I, '-') as v, coalesce(sum(a.n) filter (where a.per = 0), 0) as n0, coalesce(sum(a.d) filter (where a.per = 0), 0) as d0,
                          coalesce(sum(a.n) filter (where a.per = 1), 0) as n1, coalesce(sum(a.d) filter (where a.per = 1), 0) as d1 from pg_temp.ax a where a.per >= 0 group by 1, 2),
        f as (select u.who, sum(u.n0) as n0, sum(u.d0) as d0, sum(u.n1) as n1, sum(u.d1) as d1 from u group by 1),
        t as (select nullif(sum(f.d0), 0) as d0, nullif(sum(f.d1), 0) as d1, sum(f.n0) as n0, sum(f.n1) as n1 from f),
        g as (select u.v, sum(u.n0) as n0, sum(u.d0) as d0, sum(u.n1) as n1, sum(u.d1) as d1, count(*) filter (where u.d0 > 0) as p0, count(*) filter (where u.d1 > 0) as p1 from u group by 1),
        e as (select g.v, sqrt(sum((
                 (coalesce(u.n1, 0) - g.n1 / nullif(g.d1, 0) * coalesce(u.d1, 0)) / nullif(g.d1, 0) - (coalesce(u.n0, 0) - g.n0 / nullif(g.d0, 0) * coalesce(u.d0, 0)) / nullif(g.d0, 0)
                 - (f.n1 - coalesce(u.n1, 0) - (t.n1 - g.n1) / nullif(t.d1 - g.d1, 0) * (f.d1 - coalesce(u.d1, 0))) / nullif(t.d1 - g.d1, 0)
                 + (f.n0 - coalesce(u.n0, 0) - (t.n0 - g.n0) / nullif(t.d0 - g.d0, 0) * (f.d0 - coalesce(u.d0, 0))) / nullif(t.d0 - g.d0, 0)) ^ 2)) as se
                from g cross join t cross join f left join u on u.who = f.who and u.v = g.v group by g.v)
        select %1$L::text, g.v, 100 * g.n0 / nullif(g.d0, 0), 100 * g.n1 / nullif(g.d1, 0),
               case when g.d0 > 0 and g.d1 > 0 then 100 * g.d1 / t.d1 * (g.n1 / g.d1 - g.n0 / g.d0) else 0 end,
               case when g.d0 > 0 and g.d1 > 0 then 100 * (g.d1 / t.d1 - g.d0 / t.d0) * (g.n0 / g.d0 - t.n0 / t.d0)
                    when g.d1 > 0 then 100 * g.d1 / t.d1 * (g.n1 / g.d1 - t.n0 / t.d0) when g.d0 > 0 then -100 * g.d0 / t.d0 * (g.n0 / g.d0 - t.n0 / t.d0) else 0 end,
               g.d1 / t.d1, g.d0 / t.d0,
               ((g.n1 / nullif(g.d1, 0) - g.n0 / nullif(g.d0, 0)) - ((t.n1 - g.n1) / nullif(t.d1 - g.d1, 0) - (t.n0 - g.n0) / nullif(t.d0 - g.d0, 0))) / nullif(e.se, 0),
               g.p0::integer, g.p1::integer from g cross join t join e on e.v = g.v $q$, k);
    else
      return query execute format($q$
        with u as (select a.who, coalesce(a.%1$I, '-') as v, case when %2$L = 'people' then (count(*) filter (where a.per = 0) > 0)::integer::numeric else coalesce(sum(a.n) filter (where a.per = 0), 0) end as x0,
                          case when %2$L = 'people' then (count(*) filter (where a.per = 1) > 0)::integer::numeric else coalesce(sum(a.n) filter (where a.per = 1), 0) end as x1,
                          count(*) filter (where a.per = 0) as c0, count(*) filter (where a.per = 1) as c1 from pg_temp.ax a where a.per >= 0 group by 1, 2),
        t as (select nullif(sum(u.x0), 0) as x0, nullif(sum(u.x1), 0) as x1 from u)
        select %1$L::text, u.v, sum(u.x0), sum(u.x1), sum(u.x1 - u.x0), 0::numeric, sum(u.x0) / max(t.x0), sum(u.x0) / max(t.x0),
               -- beklenen: toplamla aynı oranda değişmesi
               (sum(u.x1) - sum(u.x0) * max(t.x1) / max(t.x0)) / nullif(sqrt(sum((u.x1 - u.x0 * t.x1 / t.x0) ^ 2)), 0),
               count(*) filter (where u.c0 > 0)::integer, count(*) filter (where u.c1 > 0)::integer from u cross join t group by u.v $q$, k, p_agg);
    end if;
  end loop;
end $$;
revoke execute on function public.analysis_drivers(text, text[]) from public, anon, authenticated;

-- Geride kalan grup adayları: her grup, kendisi dışındaki kayıtlarla karşılaştırılır (son dönem, "gone" olmayan satırlar)
create or replace function public.analysis_gap_scan(p_dims text[], p_pairs text[])
returns table (dim text, val text, dim2 text, val2 text, people integer, others integer, rate numeric, rest numeric, obs numeric, se numeric)
language plpgsql security definer set search_path = '' as $$
declare k text; a text; b text;
begin
  foreach k in array coalesce(p_dims, array[]::text[]) || coalesce(p_pairs, array[]::text[]) loop
    a := split_part(k, '|', 1); b := nullif(split_part(k, '|', 2), '');
    return query execute format($q$
      with u as (select x.who, x.%1$I as v, %2$s as w, sum(x.n) as n, sum(x.d) as d from pg_temp.ax x where x.per = 1 and not x.gone group by 1, 2, 3),
      f as (select u.who, sum(u.n) as n, sum(u.d) as d from u group by 1),
      t as (select sum(f.n) as n, sum(f.d) as d, count(*) as m from f),
      g as (select u.v, u.w, sum(u.n) as n, sum(u.d) as d, count(*) as p from u where u.v is not null and u.w is not null group by 1, 2),
      e as (select g.v, g.w, sum(((coalesce(u.n, 0) - g.n / g.d * coalesce(u.d, 0)) / g.d
                       - (f.n - coalesce(u.n, 0) - (t.n - g.n) / (t.d - g.d) * (f.d - coalesce(u.d, 0))) / (t.d - g.d)) ^ 2) as q, count(*) filter (where f.d > coalesce(u.d, 0)) as o
              from g cross join t cross join f left join u on u.who = f.who and u.v = g.v and u.w = g.w where g.d > 0 and t.d > g.d and g.p >= 10 group by 1, 2)
      select %3$L::text, g.v, %4$L::text, nullif(g.w, ''), g.p::integer, e.o::integer, 100 * g.n / g.d, 100 * (t.n - g.n) / (t.d - g.d), g.d, 100 * sqrt(e.q * t.m / greatest(t.m - 1, 1))
        from g join e on e.v = g.v and e.w = g.w cross join t $q$, a, case when b is null then '''''::text' else format('x.%I', b) end, a, b);
  end loop;
end $$;
revoke execute on function public.analysis_gap_scan(text[], text[]) from public, anon, authenticated;

-- İki kırılımlı kutunun yanında 10'dan az ailelik kalan varsa (aynı satırda ya da sütunda) kutu yazılmaz: kalan, toplamdan çıkarılarak bulunurdu
create or replace function public.analysis_pairs_unsafe(p_pairs text[], p_min integer)
returns table (dim text, val text, dim2 text, val2 text)
language plpgsql security definer set search_path = '' as $$
declare k text;
begin
  foreach k in array coalesce(p_pairs, array[]::text[]) loop
    return query execute format($q$
      with q as (select distinct x.who, coalesce(x.%1$I::text, '?') as v, coalesce(x.%2$I::text, '?') as w from pg_temp.ax x where x.per = 1),
      o as (select q.*, count(*) over (partition by q.who, q.v) as nr, count(*) over (partition by q.who, q.w) as nc from q),
      rt as (select q.v, count(distinct q.who) as n from q group by 1), ct as (select q.w, count(distinct q.who) as n from q group by 1),
      c as (select o.v, o.w, rt.n - count(*) filter (where o.nr = 1) as rr, ct.n - count(*) filter (where o.nc = 1) as cr
              from o join rt on rt.v = o.v join ct on ct.w = o.w group by o.v, o.w, rt.n, ct.n)
      select %1$L::text, c.v, %2$L::text, c.w from c where c.rr between 1 and $1 - 1 or c.cr between 1 and $1 - 1 $q$, split_part(k, '|', 1), split_part(k, '|', 2)) using p_min;
  end loop;
end $$;
revoke execute on function public.analysis_pairs_unsafe(text[], integer) from public, anon, authenticated;

-- En açıklayıcı gruplar: en güçlü bulgu alınır, satırları çıkarılır, kalan yeniden taranır. Böylece aynı sorunun yan görünümleri ayrı öneri olmaz.
create or replace function public.analysis_gaps(p_metric text, p_min integer, p_max integer default 3)
returns table (dim text, val text, dim2 text, val2 text, people integer, others integer, rate numeric, rest numeric, obs numeric, p numeric, tested integer, prev numeric)
language plpgsql security definer set search_path = '' as $$
declare g record; c record; k integer := greatest(p_min, public.analysis_min_cell()); m integer; i integer; b record;
begin
  select * into g from public.analysis_goals() x where x.metric = p_metric;
  update pg_temp.ax set gone = false where gone;
  drop table if exists pg_temp.gu;
  create temp table gu on commit drop as select * from public.analysis_pairs_unsafe(g.pairs, k);
  for i in 1..p_max loop
    drop table if exists pg_temp.gx;
    create temp table gx on commit drop as
      select s.*, public.stat_p((s.rate - s.rest) / nullif(s.se, 0)) as p, (case g.better when 'up' then s.rest - s.rate else s.rate - s.rest end) as worse
        from public.analysis_gap_scan(g.dims, g.pairs) s where s.people >= k and s.others >= k and s.obs >= 50 and s.val <> 'other'   -- konusu bulunamayan kayıtlar bir grup değildir
          and not exists (select 1 from pg_temp.gu u where u.dim = s.dim and u.val = s.val and u.dim2 = s.dim2 and u.val2 = s.val2);
    select count(*) into m from pg_temp.gx;
    if i = 1 then drop table if exists pg_temp.gx1; create temp table gx1 on commit drop as select * from pg_temp.gx; end if;
    -- Benjamini-Hochberg: p <= 0,02 * sıra / sayı koşulunu sağlayan en büyük p'ye kadar
    select q.* into c from (
      select x.*, max(x.p) filter (where x.p <= 0.02 * x.r / m) over () as crit from (select y.*, row_number() over (order by y.p) as r from pg_temp.gx y) x) q
     where q.p <= q.crit and q.worse >= g.gap order by abs(q.rate - q.rest) / nullif(q.se, 0) desc nulls first limit 1;
    exit when not found;
    -- yazılan sayılar Analiz tablosundakiyle aynı olsun diye ilk taramadan
    select * into b from pg_temp.gx1 x where x.dim = c.dim and x.val = c.val and x.dim2 is not distinct from c.dim2 and x.val2 is not distinct from c.val2;
    if (case g.better when 'up' then b.rest - b.rate else b.rate - b.rest end) >= g.gap then
      dim := c.dim; val := c.val; dim2 := c.dim2; val2 := c.val2; people := b.people; others := b.others; rate := b.rate; rest := b.rest; obs := b.obs; p := c.p; tested := m;
      execute format('select case when count(distinct x.who) >= $1 then 100 * sum(x.n) / nullif(sum(x.d), 0) end from pg_temp.ax x where x.per = 0 and x.%I = $2 and %s', c.dim,
        case when c.dim2 is null then '$3::text is null' else format('x.%I = $3', c.dim2) end) into prev using k, c.val, c.val2;
      return next;
    end if;
    execute format('update pg_temp.ax set gone = true where %I = %L %s', c.dim, c.val, case when c.dim2 is null then '' else format('and %I = %L', c.dim2, c.val2) end);
  end loop;
end $$;
revoke execute on function public.analysis_gaps(text, integer, integer) from public, anon, authenticated;

-- Haftalar: değer ve önceki haftalardan beklenen aralık (ortanca eğim + ortanca sapma; tek tuhaf hafta beklentiyi bozmaz)
create or replace function public.analysis_weeks(p_agg text)
returns table (wk date, people integer, value numeric, se numeric, expected numeric, low numeric, high numeric)
language plpgsql security definer set search_path = '' as $$
declare k integer := public.analysis_min_cell();
begin
  return query
    with f as (select a.wk, a.who, sum(a.n) as n, sum(a.d) as d from pg_temp.ax a group by 1, 2),
    s as (select f.wk, count(*)::integer as people, case p_agg when 'ratio' then 100 * sum(f.n) / nullif(sum(f.d), 0) when 'sum' then sum(f.n) else count(*)::numeric end as v, sum(f.d) as d, sum(f.n) as n from f group by 1),
    w as (select s.wk, s.people, s.v, row_number() over (order by s.wk) as x,
                 case p_agg when 'ratio' then (select 100 * sqrt(sum(((f.n - s.v / 100 * f.d) / nullif(s.d, 0)) ^ 2)) from f where f.wk = s.wk)
                            when 'sum' then (select sqrt(sum(f.n ^ 2)) from f where f.wk = s.wk) / 2 else sqrt(s.v) / 2 end as e from s),
    slope as (select t.wk, coalesce((select percentile_cont(0.5) within group (order by (b.v - a.v) / (b.x - a.x)) from w a join w b on b.x > a.x and b.x < t.x and a.x >= t.x - 8)::numeric, 0) as m from w t),
    fit as (select t.wk, t.x, l.m, (select percentile_cont(0.5) within group (order by a.v - l.m * a.x) from w a where a.x < t.x and a.x >= t.x - 8)::numeric as c,
                   (select count(*) from w a where a.x < t.x and a.x >= t.x - 8 and a.people >= k) as hist from w t join slope l on l.wk = t.wk),
    res as (select i.wk, i.m * i.x + i.c as exp, i.hist, 1.4826 * (select percentile_cont(0.5) within group (order by abs(a.v - i.m * a.x - i.c)) from w a where a.x < i.x and a.x >= i.x - 8)::numeric as sd from fit i)
    select w.wk, w.people, w.v, w.e, case when r.hist >= 6 then greatest(0, r.exp) end,
           case when r.hist >= 6 then greatest(0, r.exp - 3.5 * sqrt(r.sd ^ 2 + 1.5 * w.e ^ 2)) end, case when r.hist >= 6 then r.exp + 3.5 * sqrt(r.sd ^ 2 + 1.5 * w.e ^ 2) end
      from w join res r on r.wk = w.wk order by w.wk;
end $$;
revoke execute on function public.analysis_weeks(text) from public, anon, authenticated;

-- Dönemi etkileyebilecek olaylar: okul ve bayram takvimi, ekip notları, yeni sürümler (en az 10 kişide görülen)
create or replace function public.analysis_context(p_from date, p_to date, p_who text)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('kind', q.kind, 'label', q.label, 'from', q.a, 'to', q.b) order by q.a), '[]'::jsonb) from (
    select c.kind, c.label, c.day_from as a, c.day_to as b from public.analysis_calendar c where c.day_from <= p_to and c.day_to >= p_from
    union all
    select 'release', public.insight_name(v.app) || ' ' || v.app_version || ' sürümü (' || case v.platform when 'ios' then 'iPhone' when 'android' then 'Android' else v.platform end || ')', v.first, v.first
      from (select e.app, e.platform, e.app_version, min((e.occurred_at at time zone 'Europe/Istanbul')::date) as first, count(distinct e.user_id) as n from public.app_events e
             where e.app_version is not null and e.platform in ('ios', 'android') and e.app = any (case p_who when 'family' then array['parent', 'child'] else array['clinic'] end)
               and e.occurred_at > p_from - interval '60 days' group by 1, 2, 3) v
     where v.first between p_from and p_to and v.n >= public.analysis_min_cell()) q
$$;
revoke execute on function public.analysis_context(date, date, text) from public, anon, authenticated;

-- ---------------------------------------------------------------- 3. Okuma: bir göstergenin son 4 tam haftası, önceki 4 haftayla
create or replace function public.analysis_fmt(p_unit text, p_v numeric)
returns text language sql stable security definer set search_path = '' as $$
  select case when p_unit = 'people' and coalesce(p_v, 0) < public.analysis_min_cell() then public.analysis_min_cell() || '''dan az'
              when p_v is null then 'bilinmiyor' when p_unit = 'pct' then '%' || round(p_v) else (floor(p_v / 5) * 5)::integer::text end
$$;
revoke execute on function public.analysis_fmt(text, numeric) from public, anon, authenticated;

create or replace function public.analysis_read(p_metric text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  k integer := public.analysis_min_cell();
  today date := (now() at time zone 'Europe/Istanbul')::date;
  m record; g record; c record; x record; w record; drv record; mx record;
  e date; cut date; rel numeric; size text; tone text; res jsonb; dims jsonb; weeks jsonb; ctx jsonb; s text[] := array[]::text[]; word text; pv numeric;
begin
  select * into m from public.analysis_metrics() q where q.metric = p_metric;
  select * into g from public.analysis_goals() q where q.metric = p_metric;
  if m.metric is null or g.metric is null then return null; end if;
  e := today - g.lag; e := e - extract(isodow from e)::integer;   -- son biten pazar
  cut := e - 27;
  perform public.analysis_load(p_metric, e - 62, e, cut - 28, cut);
  select * into c from public.analysis_change(m.agg);
  ctx := public.analysis_context(cut, e, m.who);
  res := jsonb_build_object('metric', p_metric, 'name', g.name, 'unit', m.unit, 'who', m.who, 'better', g.better, 'from', cut, 'to', e, 'before_from', cut - 28, 'min_cell', k, 'context', ctx);
  if coalesce(c.people0, 0) < k or (coalesce(c.people1, 0) < k and m.agg <> 'people') then
    return res || jsonb_build_object('state', 'few', 'text', format('Karşılaştırma için iki dönemde de en az %s %s gerekir.', k, case m.who when 'family' then 'aile' else 'uzman' end));
  end if;

  rel := case when m.agg = 'ratio' then c.diff else 100 * c.diff / nullif(c.v0, 0) end;   -- oranda puan, sayıda yüzde
  pv := public.stat_p(c.z);
  size := case when pv < 0.01 and abs(rel) >= g.change then 'clear' when pv < 0.05 and abs(rel) >= g.change / 2 then 'small' else 'flat' end;
  tone := case when size = 'flat' or g.better = 'none' then 'neutral' when (c.diff > 0) = (g.better = 'up') then 'good' else 'bad' end;
  word := case when c.diff > 0 then 'Artışın' else 'Düşüşün' end;

  drop table if exists pg_temp.dx;
  create temp table dx on commit drop as
    select d.*, (d.people0 < k or d.people1 < k) as hidden, d.rate / nullif(c.diff, 0) as share from public.analysis_drivers(m.agg, g.dims) d;
  -- tek gizli satır toplamdan bulunmasın
  update pg_temp.dx t set hidden = true from (
    select distinct on (q.dim) q.dim, q.val from pg_temp.dx q where not q.hidden and (select count(*) from pg_temp.dx h where h.dim = q.dim and h.hidden) = 1
     order by q.dim, q.people1, q.val) y where t.dim = y.dim and t.val = y.val;
  select null::text as dim, null::text as val, null::boolean as up into mx;
  select * into drv from pg_temp.dx where false;
  if size <> 'flat' then
    select * into drv from pg_temp.dx d where not d.hidden and d.val <> '-' and abs(d.zd) >= 2.5 and d.share >= 0.4 and (d.share >= 1.5 * d.weight or d.share >= 0.9)
     order by abs(d.zd) desc limit 1;
    if drv.dim is null and m.agg = 'ratio' then
      select q.dim, l.val, l.up into mx
        from (select d.dim, sum(d.mix) as total from pg_temp.dx d group by d.dim) q
        left join lateral (select d.val, coalesce(d.weight, 0) > coalesce(d.weight0, 0) as up from pg_temp.dx d where d.dim = q.dim and greatest(d.people0, d.people1) >= k and d.val <> '-' and d.mix * c.diff > 0
                            order by abs(d.mix) desc limit 1) l on true
       where q.total / nullif(c.diff, 0) >= 0.6 order by q.total / nullif(c.diff, 0) desc limit 1;
    end if;
  end if;

  select jsonb_agg(jsonb_build_object('dim', q.dim, 'rows', q.rows) order by q.top desc) into dims from (
    select d.dim, max(abs(coalesce(d.zd, 0))) filter (where not d.hidden) as top, jsonb_agg(jsonb_build_object('val', d.val, 'hidden', d.hidden,
             'before', case when not d.hidden then case when m.unit = 'pct' then round(d.v0) else floor(d.v0 / 5) * 5 end end,
             'now', case when not d.hidden then case when m.unit = 'pct' then round(d.v1) else floor(d.v1 / 5) * 5 end end,
             'effect', case when not d.hidden then case when m.unit = 'pct' then round(d.rate, 1) else round(d.rate / 5) * 5 end end,
             'mix', case when not d.hidden and m.unit = 'pct' then round(d.mix, 1) end,
             'people', case when not d.hidden then d.people1 / 5 * 5 end) order by d.hidden, abs(coalesce(d.rate, 0)) desc, d.val) as rows
      from pg_temp.dx d group by d.dim having count(*) filter (where not d.hidden) > 1) q;

  select * into w from (select z.*, (z.expected is not null and (z.value < z.low or z.value > z.high)
                                      and abs(z.value - z.expected) >= case when m.agg = 'ratio' then greatest(g.change, 8) else 0.2 * z.expected end) as out
                          from public.analysis_weeks(m.agg) z where z.people >= k) q order by q.wk desc limit 1;
  select jsonb_agg(jsonb_build_object('week', z.wk, 'value', case when z.people >= k then case when m.unit = 'pct' then round(z.value) else floor(z.value / 5) * 5 end end) order by z.wk)
    into weeks from public.analysis_weeks(m.agg) z;

  s := s || format(case when g.lag = 0 then 'Son 4 tam haftada %s, önceki 4 haftada %s.' else 'Süresi dolan son 4 haftalık kayıt grubunda %s, önceki 4 haftalık grupta %s.' end, public.analysis_fmt(m.unit, c.v1), public.analysis_fmt(m.unit, c.v0));
  s := s || case size when 'clear' then 'Bu fark rastlantıyla açıklanamayacak kadar büyük.' when 'small' then 'Fark küçük ama tutarlı; bir dönem daha izle.' else 'Fark olağan oynama sınırında; değişti denemez.' end;
  if drv.dim is not null then
    s := s || format('%s tek gruptan geliyor: %s (önce %s, şimdi %s).', word || case when drv.share >= 0.95 then ' tamamına yakını' else format(' yaklaşık %%%s kadarı', round(100 * drv.share)) end, case when p_metric = 'behavior_count' then replace(public.insight_group(drv.dim, drv.val), ' rutinleri', ' kayıtları') else public.insight_group(drv.dim, drv.val) end,
                     public.analysis_fmt(m.unit, drv.v0), public.analysis_fmt(m.unit, drv.v1));
  elsif mx.dim is not null then
    s := s || format('Grupların kendi oranı pek değişmedi; dağılım değişti%s.', case when mx.val is not null then format(', şu grubun payı %s: %s', case when mx.up then 'arttı' else 'azaldı' end, case when p_metric = 'behavior_count' then replace(public.insight_group(mx.dim, mx.val), ' rutinleri', ' kayıtları') else public.insight_group(mx.dim, mx.val) end) else '' end);
  elsif size = 'clear' and dims is not null then
    s := s || 'Değişim gruplarda benzer; tek bir gruba bağlanmıyor.'::text;
  end if;
  if coalesce(w.out, false) and w.wk = e - 6 then
    s := s || format('Son hafta beklenen aralığın dışında: %s (beklenen %s ile %s arası).', public.analysis_fmt(m.unit, w.value), public.analysis_fmt(m.unit, w.low), public.analysis_fmt(m.unit, case when m.unit = 'pct' then least(100, w.high) else w.high end));
  end if;
  if jsonb_array_length(ctx) > 0 then
    s := s || format('Aynı dönemde: %s.', (select string_agg(q ->> 'label', ', ') from (select q from jsonb_array_elements(ctx) q limit 4) z));
  end if;

  return res || jsonb_build_object('state', 'ok', 'size', size, 'tone', tone, 'p', round(pv, 6), 'diff', case when m.agg <> 'people' or c.people1 >= k then round(rel, 1) else -90 end,
    'now', case when m.unit = 'pct' then round(c.v1) when c.people1 >= k then floor(c.v1 / 5) * 5 end, 'before', case when m.unit = 'pct' then round(c.v0) else floor(c.v0 / 5) * 5 end,
    'people', case when c.people1 >= k then c.people1 / 5 * 5 else 0 end, 'reach', greatest(c.people0, c.people1) / 5 * 5, 'text', array_to_string(s, ' '),
    'driver', case when drv.dim is not null then jsonb_build_object('dim', drv.dim, 'val', drv.val, 'share', least(100, round(100 * drv.share))) end,
    'mix', case when mx.dim is not null then jsonb_build_object('dim', mx.dim, 'val', mx.val) end,
    'week', case when w.wk = e - 6 and w.expected is not null then jsonb_build_object('week', w.wk, 'value', round(w.value), 'low', round(w.low), 'high', round(w.high), 'out', w.out) end,
    'weeks', coalesce(weeks, '[]'::jsonb), 'dims', coalesce(dims, '[]'::jsonb));
end $$;
revoke execute on function public.analysis_read(text) from public, anon, authenticated;

-- Panel: okuma + geride kalan gruplar
create or replace function public.admin_analysis_read(p_metric text)
returns jsonb language plpgsql security definer set search_path = '' set statement_timeout = '50s' as $$
declare r jsonb; g record;
begin
  perform public.admin_require(array['owner']);
  perform public.analysis_gate();
  if p_metric = 'behavior_count' and not public.analysis_behavior_on() then
    raise exception 'Bu gösterge yeni yasal metin yayımlanınca açılır' using errcode = 'P0001', hint = 'legal_pending';
  end if;
  r := public.analysis_read(p_metric);
  if r is null then raise exception 'Bu gösterge için okuma yok'; end if;
  select * into g from public.analysis_goals() q where q.metric = p_metric;
  return (r - 'p') || jsonb_build_object('gaps', case when g.scan and r ->> 'state' = 'ok' then coalesce((
    select jsonb_agg(jsonb_build_object('dim', x.dim, 'val', x.val, 'dim2', x.dim2, 'val2', x.val2, 'rate', round(x.rate), 'rest', round(x.rest), 'people', x.people / 5 * 5))
      from public.analysis_gaps(p_metric, 20) x), '[]'::jsonb) end);
end $$;
revoke execute on function public.admin_analysis_read(text) from public, anon;
grant execute on function public.admin_analysis_read(text) to authenticated;

-- ---------------------------------------------------------------- 4. Uygulanan iş ve ölçülen sonucu
create table if not exists public.insight_actions (
  id uuid primary key default gen_random_uuid(),
  insight_id uuid references public.insights (id) on delete set null,
  rule_key text not null,
  title text not null check (char_length(title) <= 200),
  measure jsonb not null,                       -- {metric, dim, val, dim2, val2}: neyle ölçülecek
  done_on date not null,
  check_days integer not null default 28 check (check_days between 14 and 84),
  verdict text not null default 'waiting' check (verdict in ('waiting', 'better', 'same', 'worse', 'no_data')),
  result jsonb,
  verdict_at timestamptz,
  created_by uuid,
  created_at timestamptz not null default now()
);
create index if not exists insight_actions_waiting on public.insight_actions (done_on) where verdict = 'waiting';
alter table public.insight_actions enable row level security;
revoke all on public.insight_actions from anon, authenticated;

create or replace function public.admin_insight_action(p_insight uuid, p_done_on date, p_reason text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); i public.insights%rowtype; r uuid; today date := (now() at time zone 'Europe/Istanbul')::date;
begin
  perform public.analysis_gate();
  select * into i from public.insights where id = p_insight for update;
  if not found then raise exception 'Öneri bulunamadı'; end if;
  if i.measure is null then raise exception 'Bu önerinin ölçülecek bir göstergesi yok; "Bitti" de'; end if;
  if p_done_on is null or p_done_on > today or p_done_on < today - 60 then raise exception 'Uygulama günü son 60 gün içinde olmalı'; end if;
  if exists (select 1 from public.insight_actions a where a.insight_id = p_insight and a.verdict = 'waiting') then raise exception 'Bu işin sonucu zaten ölçülüyor'; end if;
  insert into public.insight_actions (insight_id, rule_key, title, measure, done_on, created_by) values (i.id, i.rule_key, i.title, i.measure, p_done_on, me) returning id into r;
  update public.insights set status = 'done', note = left(trim(p_reason), 500), status_at = now(), status_by = me, snooze_until = null where id = p_insight;
  perform public.admin_log(me, 'insight.action', 'system', 'insight_action:' || r, p_reason, null, jsonb_build_object('rule', i.rule_key, 'done_on', p_done_on, 'measure', i.measure));
  return r;
end $$;
revoke execute on function public.admin_insight_action(uuid, date, text) from public, anon;
grant execute on function public.admin_insight_action(uuid, date, text) to authenticated;

create or replace function public.admin_insight_actions()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  return coalesce((select jsonb_agg(jsonb_build_object('id', q.id, 'title', q.title, 'measure', q.measure, 'done_on', q.done_on, 'verdict', q.verdict, 'result', q.result,
             'due', q.done_on + q.check_days + 1 + coalesce(g.lag, 0), 'verdict_at', q.verdict_at) order by (q.verdict = 'waiting') desc, q.done_on desc)
           from (select * from public.insight_actions a order by a.created_at desc limit 60) q left join public.analysis_goals() g on g.metric = q.measure ->> 'metric'), '[]'::jsonb);
end $$;
revoke execute on function public.admin_insight_actions() from public, anon;
grant execute on function public.admin_insight_actions() to authenticated;

create or replace function public.admin_insight_action_cancel(p_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); a public.insight_actions%rowtype;
begin
  delete from public.insight_actions where id = p_id returning * into a;
  if a.id is null then raise exception 'Kayıt bulunamadı'; end if;
  update public.insights set status = 'new' where id = a.insight_id and status = 'done' and a.verdict = 'waiting';
  perform public.admin_log(me, 'insight.action_cancel', 'system', 'insight_action:' || p_id, p_reason, jsonb_build_object('title', a.title, 'done_on', a.done_on, 'verdict', a.verdict), null);
end $$;
revoke execute on function public.admin_insight_action_cancel(uuid, text) from public, anon;
grant execute on function public.admin_insight_action_cancel(uuid, text) to authenticated;

-- Süresi dolan işleri ölç: uygulamadan önceki ve sonraki 28 gün. Grup belliyse grubun değişimi ötekilerin değişiminden çıkarılır
-- (herkesi etkileyen tatil, sürüm gibi nedenler elensin diye). Bu bir karşılaştırmadır, kontrollü deney değildir.
create or replace function public.insight_actions_check()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  a record; g record; m record; c record; t record; k integer := public.analysis_min_cell(); n integer := 0; today date := (now() at time zone 'Europe/Istanbul')::date;
  eff numeric; own numeric; z numeric; v text; r jsonb;
begin
  for a in select * from public.insight_actions q where q.verdict = 'waiting' order by q.done_on loop
    select * into g from public.analysis_goals() q where q.metric = a.measure ->> 'metric';
    select * into m from public.analysis_metrics() q where q.metric = a.measure ->> 'metric';
    continue when g.metric is null or a.done_on + a.check_days + 1 + g.lag > today;
    perform public.analysis_load(g.metric, a.done_on - a.check_days, a.done_on + a.check_days, a.done_on - a.check_days, a.done_on + 1);
    delete from pg_temp.ax x where x.wk + x.weekday::integer - 1 = a.done_on;   -- uygulama günü iki döneme de girmez
    t := null;
    if a.measure ->> 'dim' is not null and m.agg = 'ratio' then
      -- tek ya da ikili grubu tek sütuna indir, geri kalan "öteki"
      execute format('update pg_temp.ax set kind = case when %I = %L %s then ''grup'' else ''öteki'' end', a.measure ->> 'dim', a.measure ->> 'val',
        case when a.measure ->> 'dim2' is null then '' else format('and %I = %L', a.measure ->> 'dim2', a.measure ->> 'val2') end);
      select * into t from public.analysis_drivers('ratio', array['kind']) q where q.val = 'grup';
      if t.dim is null or t.people0 < k or t.people1 < k or t.zd is null then
        v := 'no_data'; r := jsonb_build_object('people', case when coalesce(t.people1, 0) >= k then t.people1 / 5 * 5 end);
      else
        select q.v0, q.v1 into c from public.analysis_drivers('ratio', array['kind']) q where q.val = 'öteki';
        own := t.v1 - t.v0; eff := own - (c.v1 - c.v0); z := t.zd;
        r := jsonb_build_object('before', round(t.v0), 'after', round(t.v1), 'rest_before', round(c.v0), 'rest_after', round(c.v1), 'effect', round(eff, 1), 'people', t.people1 / 5 * 5);
      end if;
    else
      select * into c from public.analysis_change(m.agg);
      if coalesce(c.people0, 0) < k or coalesce(c.people1, 0) < k then v := 'no_data'; r := '{}'::jsonb;
      else
        eff := case when m.agg = 'ratio' then c.diff else 100 * c.diff / nullif(c.v0, 0) end; own := eff; z := c.z;
        r := jsonb_build_object('before', case when m.unit = 'pct' then round(c.v0) else floor(c.v0 / 5) * 5 end, 'after', case when m.unit = 'pct' then round(c.v1) else floor(c.v1 / 5) * 5 end,
                                'effect', round(eff, 1), 'people', c.people1 / 5 * 5);
      end if;
    end if;
    if r ? 'effect' then
      -- yalnız ötekiler değişti diye "işe yaradı" denmez: grubun kendisi de aynı yönde değişmiş olmalı
      v := case when abs(coalesce(z, 0)) < 1.96 or abs(eff) < 2 or own * eff <= 0 or abs(own) < 2 then 'same' when (eff > 0) = (g.better = 'up') then 'better' else 'worse' end;
    end if;
    update public.insight_actions set verdict = v, result = r || jsonb_build_object('context', public.analysis_context(a.done_on, a.done_on + a.check_days, m.who)), verdict_at = now() where id = a.id;
    n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function public.insight_actions_check() from public, anon, authenticated;

-- ---------------------------------------------------------------- 5. Öneri kuralları (gece motoru; insight_rule_run bilmediği kuralı buraya verir)
delete from public.insight_rules where key in ('skill_gap', 'part_gap');   -- yerini group_gap aldı
insert into public.insight_rules (key, label, category, min_n, note, sort) values
  ('group_gap', 'Geride kalan grup', 'product', 20, 'Bir grup ötekilerden belirgin düşük; aynı sorunun yan görünümleri tek öneri olur (grupta en az {n} aile)', 220),
  ('trend_down', 'Kötüye giden gösterge', 'risk', 20, 'Son 4 tam hafta, önceki 4 haftaya göre; kaynağıyla (en az {n} aile)', 100),
  ('week_break', 'Beklenmedik hafta', 'risk', 20, 'Son hafta, önceki 8 haftadan beklenen aralığın dışında ve kötü yönde (en az {n} aile)', 105),
  ('segment_risk', 'Uzaklaşan aileler', 'risk', 10, 'Aile grupları açıksa: 15-42 gündür girmeyen aile sayısı (en az {n} aile)', 130),
  ('nudge_weak', 'Etkisi görünmeyen hatırlatma', 'product', 100, 'Hatırlatma alanlar, almayan karşılaştırma grubundan daha çok adım atmıyor (en az {n} gönderim)', 280),
  ('coin_balance', 'Harcanmayan İnci', 'product', 20, 'Son 4 haftada harcanan, kazanılanın üçte birinden az (en az {n} aile)', 285),
  ('expert_lift', 'Uzmanı olan ailelerin farkı', 'revenue', 20, 'Uzmanı olan ailelerde kalıcılık ya da tamamlama belirgin yüksek (iki grupta da en az {n} aile)', 320),
  ('membership_gap', 'Üyelik ekranından dönen uzman', 'revenue', 20, 'Moyo Mercek üyelik ekranını açanların onda birinden azı satın aldı (en az {n} uzman)', 330),
  ('trend_good', 'İyiye giden gösterge', 'good', 20, 'Son 4 tam hafta, önceki 4 haftaya göre; kaynağıyla (en az {n} aile)', 410),
  ('rule_noise', 'Çok yararsız öneri üreten kural', 'fault', 4, 'Kararların yarısından çoğu "yararsız" (en az {n} karar)', 90)
on conflict (key) do update set label = excluded.label, category = excluded.category, note = excluded.note, sort = excluded.sort;

-- Grup ve göstergeye göre ne yapılacağı: kısa öneri, adımlar, hangi pencerenin işi
create or replace function public.insight_advice(p_metric text, p_dim text, p_val text)
returns jsonb language sql immutable set search_path = '' as $$
  select jsonb_build_object('action', q.a, 'steps', to_jsonb(q.s), 'team', q.t) from (select x.* from (values
    (1, p_metric = 'nudge_open', 'Bu hatırlatmanın metnini ve saatini değiştir.',
       array['Hatırlatma metnini tek cümleye indir, tek bir iş iste', 'Gönderim saatini ailelerin en çok girdiği saate al'], 'Moyo'),
    (2, p_metric = 'approval_late', 'Onayları akşam tek bildirimde topla.',
       array['Akşam "bugünün onayları" özet bildirimini dene', 'Güvenilen rutinlerde onaysız tamamlamayı öner'], 'Moyo'),
    (3, p_metric = 'suggestion_accept', 'Uzmana öneri gönderirken daha kolay bir başlangıç göster.',
       array['Öneri ekranına "kolay başla" ipucu ekle', 'Ailenin reddettiği önerilerde nedeni sor ve uzmana göster'], 'Moyo Mercek'),
    (4, p_metric = 'activation', 'İlk hafta kurulumunu kısalt.',
       array['Yeni aileyi ilk gün tek işe yönlendir', 'Yarım kalan adımı ana ekranda tek kartla göster'], 'Moyo'),
    (5, p_metric in ('retention', 'active_families', 'new_families', 'premium_rate') and p_dim in ('version', 'platform'), 'Bu sürümü gerçek cihazda baştan sona dene.',
       array['Kayıt, giriş ve ana ekranı bu cihazda dene', 'Hata varsa önceki sürüme dönmeyi değerlendir'], 'Moyo'),
    (6, p_metric = 'clinic_active', 'Moyo Mercek''i açmayan uzmanın nerede kaldığına bak.',
       array['Huni ekranında uzmanların durduğu adımı bul', 'Bu adımı kısaltan tek bir değişiklik seç'], 'Moyo Mercek'),
    (7, p_dim = 'part', 'Bu gün bölümü için daha kısa bir hazır rutin ve daha erken bir hatırlatma dene.',
       array['2 ya da 3 adımlık kısa bir hazır rutin ekle', 'Varsayılan hatırlatmayı 30 dakika öne al'], 'Moyo'),
    (8, p_dim = 'weekday', 'Bu gün için ayrı ve daha hafif bir rutin öner.',
       array['Güne özel hafif bir hazır rutin ekle', 'Rutin kurarken "bu gün farklı olsun mu" diye sor'], 'Moyo'),
    (8, p_dim = 'topic', 'Bu konuda daha kısa ve kolay bir hazır rutin dene.',
       array['Aşağıdaki seçeneklerden iş yükü en küçük olanı seç', 'Dört hafta sonra aynı grupta tamamlamaya bak'], 'Moyo'),
    (9, p_dim = 'skill', 'Bu alana daha kısa ve kolay hazır adımlar ekle.',
       array['Alanın en az tamamlanan hazır adımlarını ikiye böl', 'Yaşa göre en az üç kolay adım ekle'], 'Moyo'),
    (10, p_dim = 'difficulty', 'Zorlanılan adımı küçültmeyi öner.',
       array['Üst üste yapılmayan adım için "ikiye böl" ipucu göster', 'Zorluğu bir derece düşürmeyi tek dokunuşla sun'], 'Moyo'),
    (11, p_dim = 'age_band', 'Bu yaş grubuna göre yazılmış adımlar ve ödüller ekle.',
       array['Bu yaşın hazır rutinlerini gözden geçir, uzun olanları kısalt', 'Moyo Oyun''da bu yaşın ilgisini çeken yeni bir ödül dene'], 'Moyo ve Moyo Oyun'),
    (12, p_dim = 'kids', 'Kardeşleri olan ailede kurulumu kolaylaştır.',
       array['Bir rutini kardeşe tek dokunuşla kopyalat', 'Kardeşlerin rutinlerini tek ekranda onaylat'], 'Moyo'),
    (13, p_dim = 'tenure' and p_val in ('1', '2'), 'Yeni aileyi tek kısa rutinle başlat.',
       array['İlk haftada en çok bir rutin öner', 'Üç gün üst üste yapılınca ikinci rutini öner'], 'Moyo'),
    (14, p_dim = 'tenure', 'Uzun süredir kullanan aileye rutinini yenilemeyi öner.',
       array['60 günden eski rutin için "yenileyelim mi" kartı göster', 'Artık kolay gelen adımı yenisiyle değiştirmeyi öner'], 'Moyo'),
    (99, true, 'Analiz ekranında kaynağına bak, tek bir değişiklik seç ve sonucunu ölç.',
       array['Analiz ekranında göstergeyi aç, en çok değişen gruba in', 'Tek bir değişiklik seç, uygula'], 'Koordinatör')) x(o, ok, a, s, t) where x.ok order by x.o limit 1) q
$$;
revoke execute on function public.insight_advice(text, text, text) from public, anon, authenticated;

-- Gece taraması: her göstergenin okuması ve geride kalan grupları bir kez hesaplanır, kurallar buradan okur
create or replace function public.analysis_scan()
returns void language plpgsql security definer set search_path = '' as $$
declare g record; r jsonb; mn integer := coalesce((select min_n from public.insight_rules where key = 'group_gap'), 20);
begin
  if to_regclass('pg_temp.scan_read') is not null then return; end if;
  create temp table scan_read (metric text primary key, j jsonb) on commit drop;
  create temp table scan_gap (metric text, dim text, val text, dim2 text, val2 text, people integer, others integer, rate numeric, rest numeric, obs numeric, p numeric, tested integer, prev numeric) on commit drop;
  for g in select * from public.analysis_goals() q where q.trend loop
    r := public.analysis_read(g.metric);
    insert into pg_temp.scan_read values (g.metric, r);
    if g.scan and r ->> 'state' = 'ok' then
      insert into pg_temp.scan_gap select g.metric, x.* from public.analysis_gaps(g.metric, mn, case when g.metric = 'routine_rate' then 5 else 3 end) x;
    end if;
  end loop;
end $$;
revoke execute on function public.analysis_scan() from public, anon, authenticated;

create or replace function public.insight_engine_run(p_rule text, p_min integer)
returns void language plpgsql security definer set search_path = '' as $$
declare
  tz constant text := 'Europe/Istanbul';
  d date := (now() at time zone tz)::date; k integer := public.analysis_min_cell(); mn integer := greatest(p_min, k);
  r record; g record; adv jsonb; n bigint; m bigint; a numeric; b numeric; name text; holiday boolean; wide boolean; gain numeric;
begin
  if p_rule in ('group_gap', 'trend_down', 'trend_good', 'week_break') then perform public.analysis_scan(); end if;

  if p_rule = 'group_gap' then
    for r in select s.*, q.name as metric_name, q.better, q.gap from pg_temp.scan_gap s join public.analysis_goals() q on q.metric = s.metric
              where s.people >= mn and not (s.metric = 'declined_rate' and exists (select 1 from pg_temp.scan_gap o where o.metric = 'routine_rate' and o.dim = s.dim and o.val = s.val)) loop
      name := public.insight_group(r.dim, r.val) || case when r.dim2 is not null then ', ' || public.insight_group(r.dim2, r.val2) else '' end;
      adv := public.insight_advice(r.metric, r.dim, r.val);
      if to_regprocedure('public.platform_advice(text,text,text,text,text,integer,numeric,boolean)') is not null then
        adv := adv || coalesce(public.platform_advice(r.metric, r.dim, r.val, r.dim2, r.val2, r.people, abs(r.rest - r.rate), r.p < 0.001), '{}'::jsonb);
      end if;
      gain := abs(r.rest - r.rate) / 100 * r.obs;
      perform public.insight_put(p_rule, r.metric || ':' || r.dim || '=' || r.val || case when r.dim2 is not null then ';' || r.dim2 || '=' || r.val2 else '' end,
        case when abs(r.rest - r.rate) >= 2.5 * r.gap then 'high' else 'medium' end,
        format(case r.better when 'up' then '%s en çok burada geride: %s' else '%s en çok burada yüksek: %s' end, r.metric_name, name),
        format('Son 4 tam haftada bu grupta %%%s, ötekilerde %%%s. ', round(r.rate), round(r.rest))
          || case when r.prev is null then '' when abs(r.rate - r.prev) >= r.gap / 2 and (r.rate < r.prev) = (r.better = 'up') then format('Sorun yeni: önceki 4 haftada %%%s idi. ', round(r.prev))
                  when abs(r.rate - r.prev) >= r.gap / 2 then format('Toparlanıyor: önceki 4 haftada %%%s idi. ', round(r.prev)) else format('Yeni değil: önceki 4 haftada da %%%s idi. ', round(r.prev)) end
          || coalesce((adv ->> 'why') || ' ', '') || format('%s grup karşılaştırıldı; farkı en iyi bu açıklıyor.', r.tested),
        adv ->> 'action', jsonb_build_object('Aile', r.people / 5 * 5 || '+'),
        r.people, least(40, abs(r.rest - r.rate)), 'analiz/' || r.metric || '/' || r.dim || '/' || coalesce(r.dim2, '-') || '/-/4',
        jsonb_strip_nulls(jsonb_build_object('measure', jsonb_strip_nulls(jsonb_build_object('metric', r.metric, 'dim', r.dim, 'val', r.val, 'dim2', r.dim2, 'val2', r.val2)),
          'steps', adv -> 'steps', 'team', adv ->> 'team', 'options', adv -> 'options', 'rice', adv -> 'rice', 'strength', case when r.p < 0.001 then 'strong' else 'medium' end,
          'gain', case when r.metric = 'routine_rate' and gain >= 10 then format('Bu grup ötekilerin düzeyine gelirse 4 haftada yaklaşık %s adım daha tamamlanır.', floor(gain / 10) * 10) end)));
    end loop;

  elsif p_rule in ('trend_down', 'trend_good') then
    for r in
      with t as (select s.metric, s.j, (s.j ->> 'p')::numeric as p from pg_temp.scan_read s where s.j ->> 'state' = 'ok'),
      o as (select t.*, row_number() over (order by t.p) as rn, count(*) over () as c from t),
      bh as (select o.*, max(o.p) filter (where o.p <= 0.05 * o.rn / o.c) over () as crit from o)
      select bh.* from bh where bh.p <= bh.crit and bh.j ->> 'size' = 'clear' and bh.j ->> 'tone' = case p_rule when 'trend_down' then 'bad' else 'good' end and (bh.j ->> 'reach')::integer >= mn / 5 * 5
         -- tek haftalık bozulma week_break'te; "Yapamam" artışı tamamlama düşüşünün öteki yüzü
         and not (coalesce((bh.j -> 'week' ->> 'out')::boolean, false) and p_rule = 'trend_down')
         and not (bh.metric = 'declined_rate' and exists (select 1 from bh o where o.metric = 'routine_rate' and o.j ->> 'size' = 'clear' and o.j ->> 'tone' = bh.j ->> 'tone'))
    loop
      holiday := exists (select 1 from jsonb_array_elements(r.j -> 'context') q where q ->> 'kind' in ('school', 'holiday'));
      adv := public.insight_advice(r.metric, r.j -> 'driver' ->> 'dim', r.j -> 'driver' ->> 'val');
      perform public.insight_put(p_rule, r.metric, case when p_rule = 'trend_good' or holiday then 'low' when abs((r.j ->> 'diff')::numeric) >= 20 then 'high' else 'medium' end,
        format('%s %s: %s, önce %s', r.j ->> 'name', case when (r.j ->> 'diff')::numeric > 0 then 'yükseldi' else 'düştü' end,
               public.analysis_fmt(r.j ->> 'unit', (r.j ->> 'now')::numeric), public.analysis_fmt(r.j ->> 'unit', (r.j ->> 'before')::numeric)),
        r.j ->> 'text',
        case when p_rule = 'trend_good' then 'Neyin işe yaradığını not al ve öteki gruplarda da dene.'
             when holiday then 'Dönemde tatil var. İki hafta bekle, sürerse şunu yap: ' || (adv ->> 'action') else adv ->> 'action' end,
        jsonb_build_object(case r.j ->> 'who' when 'family' then 'Aile' else 'Uzman' end, (r.j ->> 'reach') || '+'),
        (r.j ->> 'people')::integer, least(40, abs((r.j ->> 'diff')::numeric)), 'analiz/' || r.metric || '/week/-/-/12',
        jsonb_strip_nulls(jsonb_build_object('measure', jsonb_strip_nulls(jsonb_build_object('metric', r.metric, 'dim', case when r.j ->> 'unit' = 'pct' then r.j -> 'driver' ->> 'dim' end, 'val', case when r.j ->> 'unit' = 'pct' then r.j -> 'driver' ->> 'val' end)),
          'steps', case when p_rule = 'trend_down' then adv -> 'steps' end, 'team', case when p_rule = 'trend_down' then adv ->> 'team' end,
          'strength', case when r.p < 0.001 then 'strong' else 'medium' end)));
    end loop;

  elsif p_rule = 'week_break' then
    for r in select s.metric, s.j from pg_temp.scan_read s join public.analysis_goals() q on q.metric = s.metric
              where s.j ->> 'state' = 'ok' and (s.j -> 'week' ->> 'out')::boolean and (s.j ->> 'people')::integer >= mn / 5 * 5
                and ((s.j -> 'week' ->> 'value')::numeric < (s.j -> 'week' ->> 'low')::numeric) = (q.better = 'up')
                and not (s.metric = 'declined_rate' and exists (select 1 from pg_temp.scan_read o where o.metric = 'routine_rate' and (o.j -> 'week' ->> 'out')::boolean)) loop
      -- az kayıtta beklenen aralık çok genişler: 40 puanı aşınca "Yüksek" yazmaz
      wide := r.j ->> 'unit' = 'pct' and least(100, (r.j -> 'week' ->> 'high')::numeric) - greatest(0, (r.j -> 'week' ->> 'low')::numeric) > 40;
      name := format('%s ile %s arası', public.analysis_fmt(r.j ->> 'unit', (r.j -> 'week' ->> 'low')::numeric),
                     public.analysis_fmt(r.j ->> 'unit', case when r.j ->> 'unit' = 'pct' then least(100, (r.j -> 'week' ->> 'high')::numeric) else (r.j -> 'week' ->> 'high')::numeric end));
      holiday := exists (select 1 from jsonb_array_elements(r.j -> 'context') q where q ->> 'kind' in ('school', 'holiday') and (q ->> 'to')::date >= (r.j -> 'week' ->> 'week')::date);
      perform public.insight_put(p_rule, r.metric, case when holiday then 'low' when wide then 'medium' else 'high' end, format('%s geçen hafta beklenmedik biçimde bozuldu', r.j ->> 'name'),
        format('Geçen hafta %s; önceki 8 haftadan beklenen %s.%s', public.analysis_fmt(r.j ->> 'unit', (r.j -> 'week' ->> 'value')::numeric), name,
               case when holiday then ' O hafta okul tatili ya da bayram vardı.' when wide then ' Önceki haftalar da çok oynaktı; tek haftaya göre karar verme.' else '' end),
        case when holiday then 'Tatil bitince kendiliğinden düzelmesi beklenir; gelecek hafta yeniden bak.' else 'Önce uygulamayı kendin dene, sonra Sistem sağlığı ekranına ve o hafta çıkan sürüme bak.' end,
        jsonb_build_object(case r.j ->> 'who' when 'family' then 'Aile' else 'Uzman' end, (r.j ->> 'people') || '+'),
        (r.j ->> 'people')::integer, 30, 'analiz/' || r.metric || '/week/-/-/12',
        jsonb_build_object('team', 'Koordinatör', 'steps', jsonb_build_array('Uygulamayı gerçek cihazda baştan sona dene', 'Sistem sağlığında o haftanın uyarılarına bak', 'O hafta çıkan sürümle önceki sürümü Analiz ekranında karşılaştır')));
    end loop;

  elsif p_rule = 'segment_risk' then
    if to_regprocedure('public.panel_gate_open(text)') is null or not public.panel_gate_open('segments') then return; end if;
    select count(*) filter (where s.segment = 'at_risk'), count(*) filter (where s.segment not in ('new', 'lost')) into n, m from public.family_segments() s;
    if n >= mn and m > 0 and n >= 0.15 * m then
      a := round(100.0 * n / m);
      perform public.insight_put(p_rule, '', case when a >= 30 then 'high' else 'medium' end, format('%s aile uzaklaşıyor', n),
        format('15 ile 42 gün arasında girmeyen %s aile var; yeni ve ayrılanlar dışındaki ailelerin %%%s kadarı.', n, a),
        'Aile grupları ekranında "Uzaklaşan" listesini aç; açık destek talebi ya da yarım kurulumu olanlardan başla.',
        jsonb_build_object('Uzaklaşan', n, 'Pay', '%' || a), n::integer, a / 2, 'gruplar',
        jsonb_build_object('measure', jsonb_build_object('metric', 'active_families'), 'team', 'Koordinatör',
          'steps', jsonb_build_array('Listede açık destek talebi olanı öne al', 'Oyunu bağlamamış olana kurulumda yardım et', 'En sık görülen bırakma nedenini not al')));
    end if;

  elsif p_rule = 'nudge_weak' then
    for r in
      select l.rule_key, u.label, count(*) filter (where l.result = 'sent') as s, count(*) filter (where l.result = 'sent' and l.converted_at is not null) as sc,
             count(*) filter (where l.result = 'holdout') as h, count(*) filter (where l.result = 'holdout' and l.converted_at is not null) as hc
        from public.nudge_log l join public.nudge_rules u on u.key = l.rule_key
       where l.result in ('sent', 'holdout') and l.day between d - 90 and d - 7 group by 1, 2
    loop
      if r.s >= p_min and r.h >= 30 then
        a := 100.0 * r.sc / r.s; b := 100.0 * r.hc / r.h;
        -- yeterli örnekte üst sınır bile 5 puanlık katkıya ulaşmıyorsa "etkisi görünmüyor"
        if a - b + 1.96 * 100 * sqrt((r.sc::numeric / r.s) * (1 - r.sc::numeric / r.s) / r.s + greatest((r.hc::numeric / r.h) * (1 - r.hc::numeric / r.h), 0.01) / r.h) < 5 then
          perform public.insight_put(p_rule, r.rule_key, 'low', format('"%s" hatırlatmasının etkisi görünmüyor', r.label),
            format('Son 3 ayda hatırlatma alanların %%%s kadarı adımı attı; hiç almayan karşılaştırma grubunda %%%s.', round(a), round(b)),
            'Hatırlatmanın metnini ya da zamanını değiştir; değişmezse kapat, gereksiz bildirim azalsın.',
            jsonb_build_object('Alan', '%' || round(a), 'Almayan', '%' || round(b), 'Gönderim', r.s / 5 * 5 || '+'), r.s::integer, 10, 'huni',
            jsonb_build_object('team', 'Moyo', 'steps', jsonb_build_array('Metni tek işe indir ve saatini değiştir', 'Dört hafta sonra karşılaştırma grubuyla yeniden bak', 'Fark yoksa hatırlatmayı kapat')));
        end if;
      end if;
    end loop;

  elsif p_rule = 'coin_balance' then
    select count(distinct x.who), coalesce(sum(x.num) filter (where x.kind = 'task'), 0), coalesce(sum(x.num) filter (where x.kind = 'spend'), 0) into n, a, b
      from public.analysis_wide('coin_flow', d - 28, d - 1) x;
    if n >= mn and a >= 1000 and b < a / 3 then
      perform public.insight_put(p_rule, '', 'medium', 'Çocuklar kazandığı İnciyi harcamıyor',
        format('Son 4 haftada kazanılan her 100 İnciden %s kadarı harcandı. Harcanmayan İnci zamanla ödül olma gücünü yitirir.', round(100 * b / a)),
        'Mağazaya orta fiyatlı yeni eşyalar ekle ve ebeveyne küçük ödüller önermeyi dene.',
        jsonb_build_object('Harcanan pay', '%' || round(100 * b / a), 'Aile', n / 5 * 5 || '+'), n::integer, 20, 'analiz/coin_flow/kind/week/-/12',
        jsonb_build_object('team', 'Moyo Oyun', 'steps', jsonb_build_array('Üç günlük kazançla alınabilen yeni eşyalar ekle', 'Ebeveyne hazır küçük ödül listesi sun', 'Dört hafta sonra harcanan paya yeniden bak')));
    end if;

  elsif p_rule = 'expert_lift' then
    for r in select * from (values ('retention', '4. hafta kalıcılığı', 180), ('routine_rate', 'rutin tamamlama', 28)) v(metric, label, days) loop
      with f as (select x.who, x.linked, sum(x.num) as n, sum(x.den) as d from public.analysis_wide(r.metric, d - r.days, d - 1) x
                  where r.metric <> 'retention' or x.kind = 'w04' group by 1, 2),
      t as (select f.linked, sum(f.n) / nullif(sum(f.d), 0) as rate, sum(f.d) as d, count(*) as c from f group by 1),
      e as (select f.linked, sqrt(sum(((f.n - t.rate * f.d) / t.d) ^ 2)) as se from f join t on t.linked = f.linked group by 1)
      select y.c as c1, o.c as c0, 100 * y.rate as r1, 100 * o.rate as r0, 100 * sqrt(ey.se ^ 2 + eo.se ^ 2) as se into g
        from t y join t o on o.linked = 'no' join e ey on ey.linked = 'yes' join e eo on eo.linked = 'no' where y.linked = 'yes';
      if coalesce(g.c1, 0) >= mn and g.c0 >= mn and g.r1 - g.r0 >= 10 and (g.r1 - g.r0) / nullif(g.se, 0) >= 3 then
        perform public.insight_put(p_rule, r.metric, 'medium', format('Uzmanı olan ailelerde %s daha yüksek', r.label),
          format('Uzmanı olanlarda %%%s, olmayanlarda %%%s. Bu bir ilişki; uzmana giden aile zaten daha istekli olabilir.', round(g.r1), round(g.r0)),
          'Moyo Mercek''e yeni uzman kazandırmayı büyüme önceliği yap; uzmanın ilk aile davetini kolaylaştır.',
          jsonb_build_object('Uzmanı var', '%' || round(g.r1), 'Uzmanı yok', '%' || round(g.r0), 'Aile (var)', g.c1 / 5 * 5 || '+'), (g.c1 + g.c0)::integer, g.r1 - g.r0,
          'analiz/' || r.metric || '/linked/-/-/' || case r.metric when 'retention' then '26' else '4' end,
          jsonb_build_object('measure', jsonb_build_object('metric', r.metric), 'team', 'Marketing', 'steps', jsonb_build_array('Uzmanlara yönelik tanıtımda bu farkı ilişki olarak anlat, sonuç vaadi verme', 'Moyo Mercek''te ilk aile davetini tek adıma indir', 'Yeni uzman sayısını ve davet edilen aileyi haftalık izle')));
      end if;
    end loop;

  elsif p_rule = 'membership_gap' then
    select count(distinct e.user_id) filter (where e.event = 'screen.membership'), count(distinct e.user_id) filter (where e.event = 'membership.purchased') into n, m
      from public.app_events e join public.clinicians c on c.id = e.user_id
     where e.app = 'clinic' and e.event in ('screen.membership', 'membership.purchased') and e.occurred_at >= now() - interval '56 days' and not public.is_internal('clinic', c.clinic_id);
    if n >= mn and m < 0.1 * n then
      perform public.insight_put(p_rule, '', 'medium', case when m = 0 then 'Üyelik ekranını açan uzmanlardan hiçbiri satın almadı' else format('Üyelik ekranını açan uzmanların çoğu satın almadan dönüyor (%%%s aldı)', round(100.0 * m / n)) end,
        format('Son 8 haftada %s uzman üyelik ekranını açtı.', n / 5 * 5 || '+'), 'Üyelik ekranında tek bir şeyi değiştirip dene: ya ilk cümle ya da öne çıkan paket.',
        jsonb_build_object('Uzman', n / 5 * 5 || '+'), n::integer, 25, 'huni',
        jsonb_build_object('measure', jsonb_build_object('metric', 'clinic_active'), 'team', 'Moyo Mercek', 'steps', jsonb_build_array('Ekranın ilk cümlesini uzmanın kazanacağı süre üzerine yaz', 'Yıllık ve aylık paketi yan yana, tek düğmeyle göster', 'Dört hafta sonra alan payı karşılaştır')));
    end if;

  elsif p_rule = 'rule_noise' then
    for r in select u.key, u.label, count(*) as c, count(*) filter (where i.status = 'dismissed') as x from public.insight_rules u join public.insights i on i.rule_key = u.key
              where i.status in ('planned', 'done', 'dismissed') and u.enabled and u.key <> 'rule_noise' group by 1, 2 loop
      if r.c >= p_min and 2 * r.x > r.c then
        perform public.insight_put(p_rule, r.key, 'low', format('"%s" kuralı çoğunlukla işine yaramıyor', r.label), format('Karar verdiğin %s öneriden %s tanesini yararsız buldun.', r.c, r.x),
          'Kurallar bölümünde bu kuralın en az örnek sayısını yükselt ya da kuralı kapat.', jsonb_build_object('Karar', r.c, 'Yararsız', r.x), r.c::integer, 0, null);
      end if;
    end loop;
  end if;
end $$;
revoke execute on function public.insight_engine_run(text, integer) from public, anon, authenticated;

-- Haftanın özeti: gece taramasından, yalnız gösterilebilir toplamlar
create or replace function public.analysis_brief()
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform public.analysis_scan();
  return (select jsonb_agg((s.j - 'dims' - 'p' - 'min_cell') order by g.ord) from pg_temp.scan_read s
            join (select q.metric, row_number() over () as ord from public.analysis_goals() q) x on x.metric = s.metric
            cross join lateral (select case s.metric when 'active_families' then 1 when 'new_families' then 2 when 'routine_rate' then 3 when 'retention' then 4 when 'activation' then 5 when 'clinic_active' then 6 else 6 + x.ord end as ord) g);
end $$;
revoke execute on function public.analysis_brief() from public, anon, authenticated;

-- ---------------------------------------------------------------- 6. Veri haritası: ne var, ne kadar, okunuyor mu, kapasite
create or replace function public.admin_analysis_sources()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  k integer := public.analysis_min_cell(); today date := (now() at time zone 'Europe/Istanbul')::date;
  r record; res jsonb := '[]'::jsonb; q jsonb := '[]'::jsonb; n bigint; n30 bigint; a date; b date; w bigint; fam bigint; cli bigint; h integer;
begin
  perform public.admin_require(array['owner']);
  perform public.analysis_gate();
  for r in select * from (values
    ('families', 'Aileler', 'created_at', 'id', 'family', 'Kayıt günü, çocuk sayısı, üyelik durumu'),
    ('children', 'Çocuklar', 'created_at', 'family_id', 'family', 'Yalnız yaş grubu; ad okunmaz'),
    ('tasks', 'Rutinler ve adımlar', 'created_at', 'family_id', 'family', 'Beceri, gün bölümü, tekrar; başlık ve açıklama okunmaz'),
    ('completions', '"Yaptım" ve "Yapamam" kayıtları', 'created_at', 'family_id', 'family', 'Durum, saat, neden, onay zamanı; ebeveyn notu okunmaz'),
    ('reward_requests', 'Ödül istekleri', 'created_at', 'family_id', 'family', 'Durum ve adet; ödülün adı okunmaz'),
    ('coin_ledger', 'İnci hareketleri', 'created_at', 'family_id', 'family', 'Miktar ve neden'),
    ('activity_days', 'Uygulamaya girilen günler', 'day', 'user_id', 'user', 'Gün ve uygulama'),
    ('app_events', 'Kullanılan ekran ve özellikler', 'occurred_at', 'user_id', 'user', 'İşlemin adı, cihaz türü, sürüm; içerik yok'),
    ('nudge_log', 'Hatırlatmalar', 'at', 'user_id', 'user', 'Gönderildi mi, dokunuldu mu, adım atıldı mı'),
    ('family_subscriptions', 'Aile üyelikleri', 'updated_at', 'family_id', 'family', 'Var ya da yok; ödeme bilgisi okunmaz'),
    ('clinic_task_suggestions', 'Uzman önerileri', 'created_at', 'family_id', 'family', 'Kabul durumu, beceri, zorluk; yazısı okunmaz'),
    ('abc_events', 'Ebeveynin davranış kayıtları', 'occurred_at', 'family_id', 'family', 'Yalnız sayı, zaman ve şiddet; yazı ve ses okunmaz')) v(t, label, col, who, kind, reads) loop
    execute format('select count(*), count(*) filter (where %2$I >= now() - interval ''30 days''), min((%2$I)::date), max((%2$I)::date), count(distinct %3$I) from public.%1$I',
                   r.t, r.col, r.who) into n, n30, a, b, w;
    res := res || jsonb_build_array(jsonb_build_object('key', r.t, 'label', r.label, 'reads', r.reads, 'rows', n, 'rows30', n30, 'first', a, 'last', b,
      'who', case when w >= k then w / 5 * 5 end, 'who_kind', r.kind, 'state', case when r.t = 'abc_events' and not public.analysis_behavior_on() then 'locked' when n = 0 then 'empty' else 'used' end));
  end loop;

  -- kalite: kırılımın çalışması için dolu olması gereken alanlar
  for r in select * from (values
    ('Yaş grubu bilinmeyen çocuk', $s$select count(*) filter (where c.age_band is null and c.birthday is null), count(*) from public.children c$s$, 'Yaş grubu kırılımında "Bilinmiyor" satırına düşer'),
    ('Gün bölümü olmayan rutin', $s$select count(*) filter (where t.day_part is null), count(*) from public.tasks t$s$, 'Gün bölümü kırılımında "Bilinmiyor" satırına düşer'),
    ('Becerisi seçilmemiş rutin', $s$select count(*) filter (where coalesce(t.skill, '') = ''), count(*) from public.tasks t$s$, 'Beceri kırılımında "Bilinmiyor" satırına düşer'),
    ('Sürümü yazılmamış kullanım kaydı', $s$select count(*) filter (where e.app_version is null), count(*) from public.app_events e where e.occurred_at > now() - interval '30 days'$s$, 'Sürüm karşılaştırması eksik kalır'),
    ('Onay zamanı eksik onaylı adım', $s$select count(*) filter (where c.reviewed_at is null or c.child_done_at is null), count(*) from public.completions c where c.status = 'approved'$s$, 'Onay süresi eksik hesaplanır')) v(label, sql, effect) loop
    execute r.sql into n, w;
    q := q || jsonb_build_array(jsonb_build_object('label', r.label, 'effect', r.effect, 'share', case when w > 0 then round(100.0 * n / w) end, 'total', w));
  end loop;

  select count(*) into fam from public.families f where not public.is_internal('family', f.id);
  select count(*) into cli from public.clinicians c where not public.is_internal('clinic', c.clinic_id);
  select floor((today - min(d.day)) / 7.0)::integer into h from public.activity_days d;
  return jsonb_build_object('sources', res, 'quality', q, 'min_cell', k, 'families', fam, 'clinicians', cli, 'weeks', coalesce(h, 0),
    -- bilerek okunmayanlar: ne analizde ne öneride
    'never', jsonb_build_array('Mesajlar, ses kayıtları ve fotoğraflar', 'Uzman notları, seans kayıtları ve raporlar', 'Uzmana bildirilen davranış olayları', 'Tanışma yanıtları', 'Ad, takma ad ve e-posta', 'Destek yazışmaları'),
    'ready', jsonb_build_array(
      jsonb_build_object('label', 'Hata ve arıza uyarıları', 'need', 'Hemen çalışır', 'ok', true),
      jsonb_build_object('label', 'Analiz tabloları', 'need', format('En az %s aile', k), 'ok', fam >= k),
      jsonb_build_object('label', 'Geride kalan grup ve değişim önerileri', 'need', 'En az 40 aile ve 8 tam hafta', 'ok', fam >= 40 and coalesce(h, 0) >= 9),
      jsonb_build_object('label', 'Beklenmedik hafta uyarısı', 'need', 'En az 20 aile ve 7 tam hafta', 'ok', fam >= 20 and coalesce(h, 0) >= 8),
      jsonb_build_object('label', 'Moyo Mercek ölçümleri', 'need', format('En az %s uzman', k), 'ok', cli >= k)),
    'capacity', jsonb_build_object('db_mb', round(pg_database_size(current_database()) / 1048576.0),
      'analysis_mb', (select round(sum(pg_total_relation_size(c.oid)) / 1048576.0) from pg_class c join pg_namespace s on s.oid = c.relnamespace
                       where s.nspname = 'public' and c.relname in ('tasks', 'task_assignments', 'completions', 'coin_ledger', 'activity_days', 'app_events', 'nudge_log', 'abc_events')),
      'run_ms', (select v.ms from public.insight_runs v where v.ms is not null order by v.id desc limit 1),
      -- gece çalışması için rahat sınır; yaklaşınca günlük özet tablosuna geçilir
      'run_limit_ms', 120000, 'families_ok', 3000));
end $$;
revoke execute on function public.admin_analysis_sources() from public, anon;
grant execute on function public.admin_analysis_sources() to authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
