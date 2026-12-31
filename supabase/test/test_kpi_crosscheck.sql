-- Paneldeki sayılar kaynak kayıtla aynı mı (27 Aralık 2026 taraması): rastgele ama yinelenebilir veri yazılır, her sayı
-- işlevden bağımsız, başka bir yoldan (kişi × gün dökümü) yeniden hesaplanır ve karşılaştırılır.
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.ayni(a anyelement, b anyelement, msg text) returns void language plpgsql as $$
begin
  if a is distinct from b then raise exception 'TEST BAŞARISIZ: % (panel %, kaynak %)', msg, a, b; end if;
  raise notice 'ok: % = %', msg, a;
end $$;
create or replace function tst.u(g integer, n integer) returns uuid language sql immutable as $$ select ('00000000-0000-0000-' || lpad(g::text, 4, '0') || '-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values (tst.u(9, 1), false, 'sahip@example.com', '{"nickname":"Sahip"}');
insert into public.admin_users (user_id, role) values (tst.u(9, 1), 'owner');
delete from public.families; delete from public.activity_days; delete from public.user_activity;
select set_config('request.jwt.claim.sub', tst.u(9, 1)::text, false), set_config('request.jwt.claims', '{"aal":"aal2"}', false);

set session_replication_role = replica;   -- tetikler kapalı: veri tam yazdığımız gibi
select setseed(0.4271);
insert into auth.users (id, is_anonymous, email) select tst.u(g, n), g = 2, case when g <> 2 then 'k' || g || '-' || n || '@example.com' end from generate_series(1, 3) g, generate_series(1, 120) n;
insert into public.families (id, name, created_at) select tst.u(1000, n), 'Aile ' || n, now() - make_interval(hours => (random() * 24 * 60)::integer) from generate_series(1, 120) n;
insert into public.profiles (id, family_id, nickname, name, avatar) select tst.u(1, n), tst.u(1000, n), 'E' || n, '', 'bear' from generate_series(1, 120) n;
insert into public.children (id, family_id, name, avatar, user_id, created_at) select tst.u(2000, n), tst.u(1000, n), 'Ç' || n, 'bear', case when n % 3 > 0 then tst.u(2, n) end, now() - make_interval(hours => (random() * 24 * 60)::integer) from generate_series(1, 100) n;
insert into public.clinics (id, name, plan, trial_ends_at, created_at) select tst.u(3000, n), 'Klinik ' || n, 'free', now(), now() - make_interval(hours => (random() * 24 * 60)::integer) from generate_series(1, 40) n;
insert into public.clinicians (id, clinic_id, name, role, created_at) select tst.u(3, n), tst.u(3000, n), 'U' || n, 'owner', now() - make_interval(hours => (random() * 24 * 60)::integer) from generate_series(1, 40) n;
insert into public.activity_days (user_id, app, day) select tst.u(a.g, n), a.app, current_date - d from (values (1, 'parent', 120), (2, 'child', 100), (3, 'clinic', 40)) a(g, app, c), generate_series(1, 120) n, generate_series(0, 60) d where n <= a.c and (a.g <> 2 or n % 3 > 0) and random() < 0.15;
insert into public.activity_days (user_id, app, day) select tst.u(2, 119), 'child', current_date - 30;   -- yalnız 30 gün önce: son 30 günde sayılmaz
insert into public.user_activity (user_id, app, first_seen_at, last_seen_at, last_active_date) select user_id, app, min(day)::timestamptz + interval '10 hours', max(day)::timestamptz + interval '10 hours', max(day) from public.activity_days group by 1, 2;
insert into public.tasks (id, family_id, title, emoji, skill, start_date, created_at) select tst.u(4000, n), tst.u(1000, 1 + (n % 90)), 'r' || n, '📖', 'focus', current_date, now() - make_interval(hours => (random() * 24 * 50)::integer) from generate_series(1, 200) n;
insert into public.completions (family_id, task_id, child_id, date, status, created_at, child_done_at, reviewed_at)
  select tst.u(1000, 1 + (n % 90)), tst.u(4000, n), tst.u(2000, 1 + (n % 90)), (x.t)::date, x.s, x.t, x.t, case when x.s = 'approved' then x.t + make_interval(mins => (random() * 600)::integer) end
    from generate_series(1, 200) n cross join lateral (select now() - make_interval(days => d, mins => (random() * 1000)::integer) as t, (array['pending', 'approved', 'approved', 'declined'])[1 + (random() * 3.99)::integer % 4] as s from generate_series(0, 45, 9) d where n > 0) x on conflict do nothing;
insert into public.family_subscriptions (family_id, plan, source, period_end, billing, status, updated_at)
  select tst.u(1000, n), case when n % 5 = 0 then 'free' else 'premium' end, case when n % 7 = 0 then 'manual' else 'store' end, now() + make_interval(days => 40 - n), case when n % 2 = 0 then 'monthly' else 'yearly' end,
         case when n % 5 = 0 then 'expired' when n % 6 = 0 then 'canceled' else 'active' end, now() - make_interval(days => n) from generate_series(1, 60) n;
insert into public.clinic_invites (code, clinic_id, clinician_id, kind, label, created_at, expires_at, opened_at, claimed_at, used_at, declined_at, revoked_at, channel)
  select 'K' || lpad(n::text, 5, '0'), tst.u(3000, 1 + n % 40), tst.u(3, 1 + n % 40), case when n % 10 = 0 then 'clinician' else 'family' end, '', now() - make_interval(days => n % 45), now() - make_interval(days => n % 45 - 14),
         case when n % 2 = 0 then now() end, case when n % 3 = 0 then now() end, case when n % 6 = 0 then now() end, case when n % 11 = 0 then now() end, case when n % 13 = 0 then now() end, (array['whatsapp', 'email', null])[1 + n % 3] from generate_series(1, 180) n;
set session_replication_role = origin;

-- 1. Etkin kişiler: üç uygulama, üç pencere; "aktif çocuk" aynı pencereyle aynı sayı
do $$
declare s jsonb; a text; d integer; k text; n bigint;
begin
  foreach d in array array[7, 30] loop
    s := public.admin_kpi_summary(d)::jsonb;
    foreach a in array array['parent', 'child', 'clinic'] loop
      foreach k in array array['dau', 'wau', 'mau'] loop
        select count(*) into n from (select user_id from public.activity_days where app = a and current_date - day < case k when 'dau' then 1 when 'wau' then 7 else 30 end group by user_id) q;
        perform tst.ayni((s #>> array['active', a, k])::bigint, n, a || ' ' || k);
      end loop;
    end loop;
    perform tst.ayni((s #>> '{engagement,active_children}')::bigint, (s #>> array['active', 'child', case d when 7 then 'wau' else 'mau' end])::bigint, 'aktif çocuk, son ' || d || ' gün');
    perform tst.ayni((public.admin_kpi_apps(d)::jsonb #>> '{child,active}')::bigint, (s #>> '{engagement,active_children}')::bigint, 'uygulama kartında da aynı');
  end loop;
end $$;

-- 2. Özet ile uygulama kartları birbirini tutar; sayılar tabloyla aynı
do $$
declare d integer; s jsonb; a jsonb; t0 timestamptz; o bigint; c bigint;
begin
  foreach d in array array[7, 30, 90] loop
    s := public.admin_kpi_summary(d)::jsonb; a := public.admin_kpi_apps(d)::jsonb; t0 := now() - make_interval(days => d);
    perform tst.ayni((s #>> '{totals,families}')::bigint, (select count(distinct family_id) from public.profiles), 'aile');
    perform tst.ayni((s #>> '{new,families}')::bigint, (select sum((f.created_at >= t0)::integer) from public.families f), 'yeni aile');
    perform tst.ayni(a #> '{parent,new_families}', s #> '{new,families}', 'yeni aile iki yerde aynı');
    perform tst.ayni((s #>> '{new,children_linked}')::bigint, (select count(*) from (select user_id, min(day) m from public.activity_days where app = 'child' group by 1) q where m::timestamptz + interval '10 hours' >= t0), 'ilk kez oynayan çocuk');
    select count(*) filter (where status = 'approved'), count(*) into o, c from public.completions where created_at >= t0;
    perform tst.ayni((s #>> '{engagement,completions}')::bigint, c, 'tamamlama');
    perform tst.ayni((s #>> '{engagement,approved}')::bigint, o, 'onay');
    perform tst.ayni((s #>> '{engagement,approval_rate}')::numeric, round(o::numeric / c, 3), 'onay oranı');
    perform tst.ayni(a #> '{parent,approved}', a #> '{child,approved}', 'onay iki kartta aynı');
    perform tst.ayni((s #>> '{engagement,median_review_minutes}')::numeric, (select round(avg(m), 1) from (select m, row_number() over (order by m) r, count(*) over () n from (
        select extract(epoch from reviewed_at - created_at) / 60 m from public.completions where reviewed_at is not null and created_at >= t0) z) y where r in ((n + 1) / 2, n / 2 + 1)), 'onay süresi ortancası');
    perform tst.ayni((s #>> '{churn,parent}')::bigint, (select count(*) from generate_series(1, 60) n where n % 5 = 0 and n % 7 > 0 and n < d), 'kayıp');
  end loop;
end $$;

-- 3. Gelir: fiyat × etkin abone; süresi geçmiş ve elle verilen sayılmaz
update public.app_config set value = value || '{"parent_monthly_try": 100, "parent_yearly_try": 960, "store_fee_pct": 15, "revenuecat_pct": 1}' where key = 'kpi';
select tst.ayni((x #>> '{revenue,mrr_gross_try}')::numeric, (select round(sum(case when n % 2 = 0 then 100 else 80 end)::numeric, 2) from generate_series(1, 39) n where n % 5 > 0 and n % 7 > 0), 'brüt aylık gelir'),
       tst.ayni((x #>> '{revenue,mrr_net_try}')::numeric, round((x #>> '{revenue,mrr_gross_try}')::numeric * 0.85 * 0.99, 2), 'net aylık gelir'),
       tst.ayni((x #>> '{revenue,parent_manual}')::bigint, (select count(*) from generate_series(1, 39) n where n % 7 = 0 and n % 5 > 0), 'elle premium') from (select public.admin_kpi_summary(30)::jsonb x) q;

-- 4. Günlük seri: her günün etkin kişisi; yeni kişilerin toplamı ilk görülenlerin hepsi
select tst.ayni((select sum(active_users) from public.admin_kpi_daily(current_date - 60, current_date))::bigint, (select count(*) from public.activity_days), 'günlük etkin toplamı');
select tst.ayni((select sum(new_users) from public.admin_kpi_daily(current_date - 60, current_date))::bigint, (select count(distinct (user_id, app)) from public.activity_days), 'günlük yeni toplamı');
select tst.ayni((select active_users from public.admin_kpi_daily(current_date - 9, current_date - 9) where app = 'child'), (select count(*) from public.activity_days where app = 'child' and day = current_date - 9), 'tek gün, tek uygulama');

-- 5. Elde tutma: kişi kişi yeniden hesap (dolmamış hafta boş)
do $$
declare r record; n bigint; x numeric; g integer; v numeric;
begin
  for r in select * from public.admin_kpi_retention(8) loop
    select count(*) into n from (select min(day) m from public.activity_days where app = r.app group by user_id) q where date_trunc('week', m)::date = r.cohort_week;
    perform tst.ayni(r.users, n, r.app || ' ' || r.cohort_week || ' kohort');
    foreach g in array array[1, 7, 30] loop
      select case when max(m) + g < current_date then round(sum((exists (select 1 from public.activity_days b where b.app = r.app and b.user_id = q.user_id and b.day - g = q.m))::integer)::numeric / count(*), 3) end into x
        from (select user_id, min(day) m from public.activity_days where app = r.app group by user_id) q where date_trunc('week', m)::date = r.cohort_week;
      v := case g when 1 then r.d1 when 7 then r.d7 else r.d30 end;
      if v is distinct from x then raise exception 'TEST BAŞARISIZ: % % G% (panel %, kaynak %)', r.app, r.cohort_week, g, v, x; end if;
    end loop;
  end loop;
end $$;

-- 6. Huni ve davet
select tst.ayni((select array_agg(count order by step) from public.admin_kpi_funnel('parent', current_date - 30, current_date)), (
  select array[count(*), 0, count(*) filter (where n <= 100), count(*) filter (where n <= 100 and n % 3 > 0), count(*) filter (where t), count(*) filter (where o), count(*) filter (where n <= 60 and n % 5 > 0 and n % 7 > 0)]
    from (select substr(f.id::text, 25)::integer n, f.id in (select family_id from public.tasks) t, f.id in (select family_id from public.completions where status = 'approved') o from public.families f where f.created_at >= current_date - 30) q), 'Moyo hunisi');
select tst.ayni((x #>> '{totals,sent}')::bigint, (select count(*) from generate_series(1, 180) n where n % 10 > 0 and n % 45 < 30), 'gönderilen davet'),
       tst.ayni((x #>> '{totals,shared}')::bigint, (select count(*) from generate_series(1, 180) n where n % 10 > 0 and n % 45 < 30 and n % 6 = 0 and n % 11 > 0), 'paylaşan aile'),
       tst.ayni((x #>> '{totals,sent}')::bigint, (select sum((c ->> 'sent')::bigint)::bigint from jsonb_array_elements(x -> 'by_channel') c), 'yolların toplamı'),
       tst.ayni((x #>> '{totals,sent}')::bigint, (select sum((c ->> 'sent')::bigint)::bigint from jsonb_array_elements(x -> 'by_clinician') c), 'uzmanların toplamı') from (select public.admin_kpi_invites(30)::jsonb x) q;

-- 7. Müşteriler: kesimlerin sayısı listenin sayısıyla aynı, liste toplamı özetle aynı
do $$
declare a text; s record; x jsonb;
begin
  foreach a in array array['parent', 'child', 'clinic'] loop
    x := public.admin_customers(a, 'all', '', 'created_at', true, 50, 0)::jsonb;
    perform tst.ayni((x ->> 'total')::bigint, (select case a when 'parent' then (select count(*) from public.families) when 'child' then (select count(*) from public.children) else (select count(*) from public.clinics) end), a || ' listesi');
    for s in select * from jsonb_each_text(coalesce(x -> 'counts', x -> 'segments')) loop
      perform tst.ayni((public.admin_customers(a, s.key, '', 'created_at', true, 50, 0)::jsonb ->> 'total')::bigint, s.value::bigint, a || ' kesimi ' || s.key);
    end loop;
  end loop;
end $$;
-- Analiz satırlarında haftanın günü, hafta ve ay günün kendisiyle tutar; hiçbir satır düşmez
do $$
declare m record; hata integer; satir integer; ham integer;
begin
  for m in select x.metric from public.analysis_metrics() x loop
    select count(*), count(*) filter (where r.week is distinct from date_trunc('week', r.day)::date::text or r.month is distinct from to_char(r.day, 'YYYY-MM')
                                         or r.weekday is distinct from extract(isodow from r.day)::text) into satir, hata from public.analysis_wide(m.metric, current_date - 40, current_date) r;
    if hata > 0 then raise exception '%: % satırda takvim alanı yanlış', m.metric, hata; end if;
    select count(*) into ham from public.analysis_facts(m.metric, current_date - 40, current_date);
    if satir > ham then raise exception '%: satır çoğaldı (% > %)', m.metric, satir, ham; end if;
  end loop;
end $$;
select 'PANEL SAYILARI KAYNAKLA AYNI' as sonuc;
