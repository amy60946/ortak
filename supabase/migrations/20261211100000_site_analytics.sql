-- Tanıtım siteleri ziyaret ölçümü (11 Aralık 2026; kullanıcı isteği: siteleri ölçümle, yönetim panelinde göster).
-- Tasarım: çerezsiz, kimliksiz, toplu günlük sayım. Cihaza bir şey yazılmaz, IP ya da tarayıcı parmak izi tutulmaz,
-- ziyaretçiler birbirinden ayrılmaz (ziyaretçi sayısı yok, yalnız görüntüleme, giriş ve düğme tıklaması sayısı).
-- Yazan: Edge Function `site-beacon` (service_role). Okuyan: yönetim paneli (`admin_site_stats`).
-- Sözleşme: sozlesme/admin.md "Tanıtım siteleri", veritabani.md; hukuk notu sozlesme/hukuk_notlari.md (site ölçümü).

create table if not exists public.site_daily (
  day          date        not null,
  site         text        not null check (site in ('moyo', 'mercek')),
  path         text        not null check (char_length(path) between 1 and 80),
  kind         text        not null check (kind in ('view', 'entry', 'cta')),
  name         text        not null default '' check (char_length(name) <= 40),
  ref_host     text        not null default '' check (char_length(ref_host) <= 80),
  utm_source   text        not null default '' check (char_length(utm_source) <= 40),
  utm_medium   text        not null default '' check (char_length(utm_medium) <= 40),
  utm_campaign text        not null default '' check (char_length(utm_campaign) <= 40),
  device       text        not null default '' check (device in ('', 'mobile', 'tablet', 'desktop')),
  n            integer     not null default 0 check (n >= 0),
  updated_at   timestamptz not null default now(),
  primary key (day, site, path, kind, name, ref_host, utm_source, utm_medium, utm_campaign, device)
);

alter table public.site_daily enable row level security;
-- Politika yok: istemciler okuyamaz, yazamaz. Yalnız aşağıdaki security definer işlevleri.
revoke all on public.site_daily from public, anon, authenticated;

-- Bir olay yazar. Değerler Edge Function'da süzülür; burada yeniden sınırlanır.
-- Gün başına satır sınırı (20 000): aşılınca yalnız var olan satırlar artar (rastgele yollarla şişirme olmasın).
create or replace function public.site_track(
  p_site text, p_path text, p_kind text,
  p_name text default '', p_ref_host text default '',
  p_utm_source text default '', p_utm_medium text default '', p_utm_campaign text default '',
  p_device text default ''
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_day  date := (now() at time zone 'Europe/Istanbul')::date;
  v_path text := lower(coalesce(p_path, ''));
  v_kind text := coalesce(p_kind, '');
  v_name text := left(lower(coalesce(p_name, '')), 40);
  v_ref  text := left(lower(coalesce(p_ref_host, '')), 80);
  v_src  text := left(lower(coalesce(p_utm_source, '')), 40);
  v_med  text := left(lower(coalesce(p_utm_medium, '')), 40);
  v_cmp  text := left(lower(coalesce(p_utm_campaign, '')), 40);
  v_dev  text := coalesce(p_device, '');
begin
  if p_site not in ('moyo', 'mercek') or v_kind not in ('view', 'entry', 'cta') then
    return;
  end if;
  if char_length(v_path) > 80 or v_path !~ '^/[a-z0-9/_.\-]*$' then
    v_path := '/(diğer)';
  end if;
  if v_dev not in ('', 'mobile', 'tablet', 'desktop') then v_dev := ''; end if;
  if v_kind <> 'cta' then v_name := ''; end if;
  -- Kaynak ve kampanya yalnız girişte (sitenin dışından gelişte) tutulur.
  if v_kind <> 'entry' then v_ref := ''; v_src := ''; v_med := ''; v_cmp := ''; end if;

  update public.site_daily
     set n = n + 1, updated_at = now()
   where day = v_day and site = p_site and path = v_path and kind = v_kind and name = v_name
     and ref_host = v_ref and utm_source = v_src and utm_medium = v_med and utm_campaign = v_cmp
     and device = v_dev;
  if found then return; end if;

  if (select count(*) from public.site_daily where day = v_day) >= 20000 then
    return;
  end if;

  insert into public.site_daily (day, site, path, kind, name, ref_host, utm_source, utm_medium, utm_campaign, device, n)
  values (v_day, p_site, v_path, v_kind, v_name, v_ref, v_src, v_med, v_cmp, v_dev, 1)
  on conflict (day, site, path, kind, name, ref_host, utm_source, utm_medium, utm_campaign, device)
  do update set n = public.site_daily.n + 1, updated_at = now();
end $$;

revoke execute on function public.site_track(text, text, text, text, text, text, text, text, text) from public, anon, authenticated;
grant execute on function public.site_track(text, text, text, text, text, text, text, text, text) to service_role;

-- Yönetim paneli: son p_days gün (bugün dahil), isteğe bağlı tek site. Önceki eşit dönemle karşılaştırma.
create or replace function public.admin_site_stats(p_days integer default 30, p_site text default null)
returns json
language plpgsql stable security definer set search_path = '' as $$
declare
  v_days  integer := greatest(1, least(coalesce(p_days, 30), 365));
  v_today date := (now() at time zone 'Europe/Istanbul')::date;
  v_from  date;
  v_prev  date;
  v_out   json;
begin
  perform public.admin_require();
  if p_site is not null and p_site not in ('moyo', 'mercek') then
    raise exception 'Bilinmeyen site';
  end if;
  v_from := v_today - (v_days - 1);
  v_prev := v_from - v_days;

  with cur as (
    select * from public.site_daily
     where day between v_from and v_today and (p_site is null or site = p_site)
  ), prev as (
    select * from public.site_daily
     where day between v_prev and v_from - 1 and (p_site is null or site = p_site)
  )
  select json_build_object(
    'from', v_from, 'to', v_today, 'days_count', v_days, 'site', p_site,
    'totals', json_build_object(
      'views',   coalesce((select sum(n) from cur where kind = 'view'), 0),
      'entries', coalesce((select sum(n) from cur where kind = 'entry'), 0),
      'cta',     coalesce((select sum(n) from cur where kind = 'cta'), 0)),
    'prev', json_build_object(
      'views',   coalesce((select sum(n) from prev where kind = 'view'), 0),
      'entries', coalesce((select sum(n) from prev where kind = 'entry'), 0),
      'cta',     coalesce((select sum(n) from prev where kind = 'cta'), 0)),
    'days', (select coalesce(json_agg(json_build_object('day', d.day, 'views', d.v, 'entries', d.e, 'cta', d.c) order by d.day), '[]'::json)
               from (select g::date as day,
                            coalesce(sum(cur.n) filter (where cur.kind = 'view'), 0)  as v,
                            coalesce(sum(cur.n) filter (where cur.kind = 'entry'), 0) as e,
                            coalesce(sum(cur.n) filter (where cur.kind = 'cta'), 0)   as c
                       from generate_series(v_from, v_today, interval '1 day') g
                       left join cur on cur.day = g::date
                      group by g) d),
    'pages', (select coalesce(json_agg(json_build_object('site', p.site, 'path', p.path, 'views', p.v) order by p.v desc, p.path), '[]'::json)
                from (select site, path, sum(n) as v from cur where kind = 'view'
                       group by site, path order by sum(n) desc, path limit 15) p),
    'referrers', (select coalesce(json_agg(json_build_object('host', r.ref_host, 'entries', r.v) order by r.v desc, r.ref_host), '[]'::json)
                    from (select ref_host, sum(n) as v from cur where kind = 'entry'
                           group by ref_host order by sum(n) desc, ref_host limit 10) r),
    'campaigns', (select coalesce(json_agg(json_build_object('source', c.utm_source, 'medium', c.utm_medium, 'campaign', c.utm_campaign, 'entries', c.v) order by c.v desc), '[]'::json)
                    from (select utm_source, utm_medium, utm_campaign, sum(n) as v from cur
                           where kind = 'entry' and (utm_source <> '' or utm_campaign <> '')
                           group by utm_source, utm_medium, utm_campaign order by sum(n) desc limit 10) c),
    'cta', (select coalesce(json_agg(json_build_object('site', a.site, 'name', a.name, 'clicks', a.v) order by a.v desc, a.name), '[]'::json)
              from (select site, name, sum(n) as v from cur where kind = 'cta'
                     group by site, name order by sum(n) desc, name limit 15) a),
    'devices', (select coalesce(json_agg(json_build_object('device', x.device, 'views', x.v) order by x.v desc), '[]'::json)
                  from (select device, sum(n) as v from cur where kind = 'view' group by device) x)
  ) into v_out;
  return v_out;
end $$;

revoke execute on function public.admin_site_stats(integer, text) from public, anon;
grant execute on function public.admin_site_stats(integer, text) to authenticated;

select public.finite_time_guard_attach();
