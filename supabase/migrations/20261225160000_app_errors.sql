-- Uygulama hata kaydı (Koordinatör, 25 Aralık 2026; Oguz: "kendi hata kaydımız"a onay). Moyo ve Moyo Mercek'te bir ekran
-- bozulunca panelde görülür; yeni şirkete veri gitmez. sozlesme/admin.md "Uygulama hata kaydı", sozlesme/akislar.md 9.1.
--
-- KAPALI gelir: bayrak `app_errors` açılmadan uygulama göndermez, sunucu da yazmaz. Bayrak, gizlilik metninin hata kaydı
-- maddesi yayımlanmadan (app_config.app_errors.legal_ready) açılamaz.
--
-- Kayıt = gün + sürüm + hata satırı ve sayaç. Kişi, aile, çocuk, danışan, klinik, oturum, cihaz, IP, saat ve hata iletisi YOK.
-- Saat yazılmaz: tek kişilik bir saat, kullanım kaydıyla yan yana konunca kişiyi gösterebilir. Saklama en çok 90 gün.
-- Tekrar çalıştırılabilir. Önkoşul: 20261224100000_retention_job_log.sql.

do $$ begin
  if to_regprocedure('public.retention_job_log(text, bigint)') is null then
    raise exception 'Önce 20261224100000_retention_job_log.sql uygulanmalı';
  end if;
end $$;

-- ---------------------------------------------------------------- 1. tablolar
create table if not exists public.app_errors (
  day      date not null,                                                   -- Türkiye günü
  app      text not null check (app in ('parent', 'clinic')),
  platform text not null check (platform in ('ios', 'android', 'web')),
  version  text not null check (version ~ '^\d{1,3}(\.\d{1,3}){1,3}$'),
  build    integer not null default 0 check (build >= 0),                   -- derleme numarası; web'de yayın günü (YYYYAAGG); 0 = bilinmiyor
  os       smallint not null default 0 check (os between 0 and 99),         -- yalnız ana sürüm; 0 = bilinmiyor / web
  screen   text not null check (screen ~ '^[A-Za-z][A-Za-z_]{0,39}$'),      -- app_error_screens() listesinden; liste dışı 'other'
  kind     text not null check (kind in ('screen', 'uncaught', 'server')),
  cls      text not null check (cls ~ '^[A-Za-z][A-Za-z_]{0,39}$'),         -- app_error_classes() listesinden; liste dışı 'other'
  place    text not null check (place ~ '^[A-Za-z_$][A-Za-z0-9_$]{0,59}$'), -- kendi kodumuzdaki işlev / bileşen ya da sunucu işlevi adı
  n        integer not null default 1 check (n between 1 and 1000000),      -- kaç açılışta görüldü
  -- Parmak izi: sürüm, satır numarası ve ekran girmez; aynı hata yeni sürümde de aynı satırda toplanır
  fp       text generated always as (substr(md5(app || '|' || kind || '|' || cls || '|' || place
             || case when place = 'other' then '|' || screen else '' end), 1, 10)) stored,
  primary key (day, app, platform, version, build, os, screen, kind, cls, place)
);
create index if not exists app_errors_fp_idx on public.app_errors (fp, day);
alter table public.app_errors enable row level security;        -- politika yok: istemci okuyamaz/yazamaz
revoke all on public.app_errors from anon, authenticated;

-- "Bakıldı" işareti: o platformda bu sürüme kadar olan kayıt uyarı vermez; daha yeni sürümde görülürse uyarı geri gelir
create table if not exists public.app_error_marks (
  fp        text not null check (fp ~ '^[0-9a-f]{10}$'),
  platform  text not null check (platform in ('ios', 'android', 'web')),
  rel       integer[] not null,
  marked_on date not null,
  primary key (fp, platform)
);
alter table public.app_error_marks enable row level security;
revoke all on public.app_error_marks from anon, authenticated;

insert into public.app_config (key, value) values ('app_errors', '{"legal_ready": false}') on conflict (key) do nothing;
insert into public.feature_flags (key, enabled, rollout_pct, description)
values ('app_errors', false, 100, 'Uygulama hata kaydı: Moyo ve Moyo Mercek bozulan ekranı kimliksiz sayaç olarak bildirir')
on conflict (key) do nothing;

-- ---------------------------------------------------------------- 2. sabit listeler
create or replace function public.app_error_screens(p_app text)
returns text[] language sql immutable set search_path = '' as $$
  select case p_app
    when 'parent' then array['Abc', 'Aile', 'Ben', 'CarePlan', 'Chat', 'Clinician', 'CreateTask', 'DeleteAccount', 'DeviceSetup', 'ExpertAsk',
      'ExpertCode', 'FinishSignUp', 'Forgot', 'Gelisim', 'GiftShop', 'GuestPass', 'Incident', 'Intake', 'Invite', 'Kvkk', 'LegalDocs', 'LegalText',
      'LegalUpdate', 'Lesson', 'Login', 'Maceralar', 'NotificationSettings', 'Notifications', 'PasswordChange', 'Report', 'Review', 'Rewards',
      'Routine', 'RoutineChart', 'Setup', 'SignUp', 'Stones', 'Tabs', 'TaskDetails', 'Training', 'TrainingPlayer', 'TrainingTask', 'TrainingTodo',
      'Uzmanim', 'Welcome']
    when 'clinic' then array['auth', 'onboarding', 'clients', 'calendar', 'library', 'settings', 'membership', 'sample', 'notifications', 'invite',
      'verification', 'client_training', 'client_behaviors', 'client_summary', 'client_routine', 'client_goals', 'client_sessions', 'client_notes',
      'client_suggestions', 'client_report', 'client_details']
    else array[]::text[] end
$$;
revoke execute on function public.app_error_screens(text) from public, anon, authenticated;

create or replace function public.app_error_classes()
returns text[] language sql immutable set search_path = '' as $$
  select array['Error', 'TypeError', 'RangeError', 'ReferenceError', 'SyntaxError', 'URIError', 'EvalError', 'AggregateError', 'Invariant',
               'NotFoundError', 'QuotaExceededError', 'SecurityError', 'ChunkLoadError',            -- uygulama
               'timeout', 'permission', 'missing', 'invalid', 'rate_limit', 'server']               -- sunucu çağrısı
$$;
revoke execute on function public.app_error_classes() from public, anon, authenticated;

-- Sürüm sırası: 1.0.0 (280) → {1,0,0,0,280}
create or replace function public.app_release_key(p_version text, p_build integer)
returns integer[] language sql immutable set search_path = '' as $$
  select array[coalesce(nullif(split_part(p_version, '.', 1), ''), '0')::integer, coalesce(nullif(split_part(p_version, '.', 2), ''), '0')::integer,
               coalesce(nullif(split_part(p_version, '.', 3), ''), '0')::integer, coalesce(nullif(split_part(p_version, '.', 4), ''), '0')::integer, p_build]
$$;
revoke execute on function public.app_release_key(text, integer) from public, anon, authenticated;

create or replace function public.app_errors_legal_ready()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select (value ->> 'legal_ready')::boolean from public.app_config where key = 'app_errors'), false)
$$;
revoke execute on function public.app_errors_legal_ready() from public, anon, authenticated;

-- Birinden hata gelebilir mi: herkese, bir orana ya da yalnız tek kişiye açılmış olması yeter (panel ve sağlık satırı buna bakar)
create or replace function public.app_errors_on()
returns boolean language sql stable security definer set search_path = '' as $$
  select public.app_errors_legal_ready()
     and (exists (select 1 from public.feature_flags f where f.key = 'app_errors' and f.enabled and f.rollout_pct > 0)
          or exists (select 1 from public.user_flags u where u.key = 'app_errors' and u.enabled and (u.expires_at is null or u.expires_at > now())))
$$;
revoke execute on function public.app_errors_on() from public, anon, authenticated;

-- ---------------------------------------------------------------- 3. yasal kilit: metin yayımlanmadan bayrak (kişiye özel istisna da) açılamaz
create or replace function public.app_errors_flag_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.key = 'app_errors' and new.enabled and not public.app_errors_legal_ready() then
    raise exception 'Hata kaydı, gizlilik metninin ilgili maddesi yayımlanmadan açılamaz' using hint = 'legal_pending';
  end if;
  return new;
end $$;
revoke execute on function public.app_errors_flag_guard() from public, anon, authenticated;
drop trigger if exists app_errors_flag_guard on public.feature_flags;
create trigger app_errors_flag_guard before insert or update on public.feature_flags for each row execute function public.app_errors_flag_guard();
drop trigger if exists app_errors_flag_guard on public.user_flags;
create trigger app_errors_flag_guard before insert or update on public.user_flags for each row execute function public.app_errors_flag_guard();

-- ---------------------------------------------------------------- 4. uygulamanın çağırdığı işlev
-- p_errors: [{"day": "2026-12-25", "version": "1.0.0", "build": 280, "os": 27, "screen": "Routine", "kind": "screen", "cls": "TypeError", "place": "RoutineCard"}]
-- en çok 20 satır. Biçimi bozuk satır sessizce atlanır; başka alan gelirse okunmaz ve yazılmaz. Dönen: yazılan satır.
-- Uygulama aynı hatayı bir açılışta bir kez gönderir; bu yüzden sayaç "kaç açılışta görüldü" demektir.
create or replace function public.track_app_errors(p_app text, p_platform text, p_errors jsonb)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  today date := (now() at time zone 'Europe/Istanbul')::date;
  r record;
  w integer := 0;
begin
  if uid is null then raise exception 'Giriş gerekli' using errcode = '42501'; end if;
  if p_app is null or p_app not in ('parent', 'clinic') then raise exception 'Geçersiz uygulama'; end if;
  if p_platform is null or p_platform not in ('ios', 'android', 'web') then raise exception 'Geçersiz platform'; end if;
  if p_errors is null or jsonb_typeof(p_errors) <> 'array' or jsonb_array_length(p_errors) > 20 then raise exception 'En çok 20 hatalık dizi gönder'; end if;
  if not public.app_errors_legal_ready() or not public.flag_on(uid, 'app_errors') then return 0; end if;
  -- uygulama adı hesap türüyle eşleşmeli (track_app_guard ile aynı kural); kimlik yalnız burada bakılır, yazılmaz
  if not ((p_app = 'clinic' and exists (select 1 from public.clinicians where id = uid)) or (p_app = 'parent' and exists (select 1 from public.profiles where id = uid))) then
    return 0;
  end if;
  for r in
    select distinct
           coalesce((select today - g from generate_series(0, 7) g where (today - g)::text = e ->> 'day'), today) as day,   -- en çok 7 gün önce; başka değer bugün
           e ->> 'version' as version,
           case when e ->> 'build' ~ '^\d{1,9}$' then (e ->> 'build')::integer else 0 end as build,
           case when p_platform <> 'web' and e ->> 'os' ~ '^\d{1,2}$' then (e ->> 'os')::smallint else 0::smallint end as os,
           case when e ->> 'screen' = any (public.app_error_screens(p_app)) then e ->> 'screen' else 'other' end as screen,
           e ->> 'kind' as kind,
           case when e ->> 'cls' = any (public.app_error_classes()) then e ->> 'cls' else 'other' end as cls,
           case when e ->> 'kind' = 'server' then
                  -- sunucu çağrısında yalnız gerçekten var olan işlev / tablo adı ya da edge_<ad>
                  case when e ->> 'place' ~ '^edge_[a-z0-9_]{1,40}$'
                         or exists (select 1 from pg_catalog.pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = e ->> 'place')
                         or exists (select 1 from pg_catalog.pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v') and c.relname = e ->> 'place')
                       then e ->> 'place' else 'other' end
                when e ->> 'place' ~ '^[A-Za-z_$][A-Za-z0-9_$]{0,59}$' then e ->> 'place' else 'other' end as place
      from jsonb_array_elements(p_errors) e
     where jsonb_typeof(e) = 'object' and e ->> 'version' ~ '^\d{1,3}(\.\d{1,3}){1,3}$' and e ->> 'kind' in ('screen', 'uncaught', 'server')
     order by 1, 2, 3, 4, 5, 6, 7, 8
  loop
    update public.app_errors x set n = least(x.n + 1, 1000000)
     where x.day = r.day and x.app = p_app and x.platform = p_platform and x.version = r.version and x.build = r.build and x.os = r.os
       and x.screen = r.screen and x.kind = r.kind and x.cls = r.cls and x.place = r.place;
    if not found then
      -- günde uygulama başına en çok 300 farklı satır; dolunca var olanların sayacı işler, yenisi yazılmaz (panelde "sınır doldu")
      if (select count(*) from public.app_errors x where x.day = r.day and x.app = p_app) >= 300 then continue; end if;
      insert into public.app_errors as x (day, app, platform, version, build, os, screen, kind, cls, place)
      values (r.day, p_app, p_platform, r.version, r.build, r.os, r.screen, r.kind, r.cls, r.place)
      on conflict (day, app, platform, version, build, os, screen, kind, cls, place) do update set n = least(x.n + 1, 1000000);
    end if;
    w := w + 1;
  end loop;
  return w;
end $$;
revoke execute on function public.track_app_errors(text, text, jsonb) from public, anon;
grant execute on function public.track_app_errors(text, text, jsonb) to authenticated;

-- ---------------------------------------------------------------- 5. hangi hata uyarı verir
-- new   : son 7 günde ilk kez görüldü (saklanan 90 gün içinde)          back : "Bakıldı" denen hata daha yeni sürümde yine görüldü
-- spike : dün + bugün en az 10 ve önceki 7 günün ortalamasının 3 katı    seen : bakıldı    known : bilinen, olağan düzeyde
-- Sunucu çağrısı hatası tek tek olağandır (zaman aşımı); new / back için en az 5 kez görülmesi beklenir.
create or replace function public.app_errors_state()
returns table (fp text, state text, first_day date, last_day date)
language sql stable security definer set search_path = '' as $$
  with t as (select (now() at time zone 'Europe/Istanbul')::date as today),
  g as (
    select e.fp, min(e.kind) as kind, min(e.day) as first_day, max(e.day) as last_day, bool_or(m.fp is not null) as marked, max(m.marked_on) as marked_on,
           coalesce(sum(e.n) filter (where e.day >= t.today - 6 and (m.fp is null or public.app_release_key(e.version, e.build) > m.rel)), 0) as fresh,
           coalesce(sum(e.n) filter (where e.day >= t.today - 1), 0) as recent,
           coalesce(sum(e.n) filter (where e.day between t.today - 8 and t.today - 2), 0) as base, min(t.today) as today
      from public.app_errors e cross join t left join public.app_error_marks m on m.fp = e.fp and m.platform = e.platform
     group by e.fp)
  select g.fp,
         case when g.marked and g.fresh >= case g.kind when 'server' then 5 else 1 end then 'back'
              when not g.marked and g.first_day >= g.today - 6 and g.fresh >= case g.kind when 'server' then 5 else 1 end then 'new'
              when g.recent >= greatest(10, 6.0 * g.base / 7) and g.first_day < g.today - 6 and coalesce(g.marked_on < g.today - 1, true) then 'spike'
              when g.marked then 'seen' else 'known' end,
         g.first_day, g.last_day
    from g
$$;
revoke execute on function public.app_errors_state() from public, anon, authenticated;

-- ---------------------------------------------------------------- 6. panel
create or replace function public.admin_app_errors(p_days integer default 7)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  today date := (now() at time zone 'Europe/Istanbul')::date;
  since date;
begin
  perform public.admin_require();
  if p_days is null or p_days not in (7, 30, 90) then raise exception 'Dönem 7, 30 ya da 90 gün olabilir'; end if;
  since := today - p_days + 1;
  return jsonb_build_object(
    'on', public.app_errors_on(), 'legal_ready', public.app_errors_legal_ready(), 'days', p_days,
    'capped', exists (select 1 from public.app_errors e where e.day >= since group by e.day, e.app having count(*) >= 300),
    'errors', coalesce((
      select jsonb_agg(q.j order by q.rank, q.n desc, q.fp) from (
        select e.fp, sum(e.n) as n, case s.state when 'new' then 1 when 'back' then 1 when 'spike' then 1 when 'known' then 2 else 3 end as rank,
               jsonb_build_object('fp', e.fp, 'state', s.state, 'app', min(e.app), 'kind', min(e.kind), 'cls', min(e.cls), 'place', min(e.place), 'n', sum(e.n),
                 'before', (select coalesce(sum(b.n), 0) from public.app_errors b where b.fp = e.fp and b.day between since - p_days and since - 1),
                 'first_day', s.first_day, 'last_day', s.last_day,
                 'screens', (select jsonb_agg(jsonb_build_object('screen', z.screen, 'n', z.n) order by z.n desc, z.screen)
                               from (select x.screen, sum(x.n) as n from public.app_errors x where x.fp = e.fp and x.day >= since group by 1 order by 2 desc, 1 limit 5) z),
                 'releases', (select jsonb_agg(jsonb_build_object('platform', z.platform, 'version', z.version, 'build', z.build, 'n', z.n) order by z.k desc, z.platform)
                                from (select x.platform, x.version, x.build, sum(x.n) as n, public.app_release_key(x.version, x.build) as k
                                        from public.app_errors x where x.fp = e.fp and x.day >= since group by 1, 2, 3 order by k desc, 1 limit 5) z),
                 'os', (select jsonb_agg(jsonb_build_object('platform', z.platform, 'os', z.os, 'n', z.n) order by z.n desc, z.platform, z.os desc)
                          from (select x.platform, x.os, sum(x.n) as n from public.app_errors x where x.fp = e.fp and x.day >= since and x.os > 0
                                 group by 1, 2 order by 3 desc, 1, 2 desc limit 5) z)) as j
          from public.app_errors e join public.app_errors_state() s on s.fp = e.fp
         where e.day >= since group by e.fp, s.state, s.first_day, s.last_day
         order by 3, 2 desc, 1 limit 100) q), '[]'),
    'releases', coalesce((
      select jsonb_agg(jsonb_build_object('app', z.app, 'platform', z.platform, 'version', z.version, 'build', z.build, 'n', z.n, 'kinds', z.kinds)
                       order by z.app desc, z.platform desc, z.k desc)
        from (select x.app, x.platform, x.version, x.build, sum(x.n) as n, count(distinct x.fp) as kinds, public.app_release_key(x.version, x.build) as k
                from public.app_errors x where x.day >= since group by 1, 2, 3, 4 order by max(x.day) desc, k desc limit 30) z), '[]'));
end $$;
revoke execute on function public.admin_app_errors(integer) from public, anon;
grant execute on function public.admin_app_errors(integer) to authenticated;

create or replace function public.admin_app_error_mark(p_fp text, p_on boolean, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']);
begin
  if not exists (select 1 from public.app_errors where fp = p_fp) then raise exception 'Hata bulunamadı'; end if;
  delete from public.app_error_marks where fp = p_fp;
  if coalesce(p_on, true) then
    insert into public.app_error_marks (fp, platform, rel, marked_on)
    select p_fp, e.platform, max(public.app_release_key(e.version, e.build)), (now() at time zone 'Europe/Istanbul')::date
      from public.app_errors e where e.fp = p_fp group by e.platform;
  end if;
  perform public.admin_log(me, case when coalesce(p_on, true) then 'app_error.seen' else 'app_error.reopen' end, 'config', 'app_error:' || p_fp, p_reason);
end $$;
revoke execute on function public.admin_app_error_mark(text, boolean, text) from public, anon;
grant execute on function public.admin_app_error_mark(text, boolean, text) to authenticated;

-- ---------------------------------------------------------------- 7. Sistem sağlığı satırı (Özet uyarı bandına buradan düşer)
-- ops_health() değişmez: saatlik dış alarm hata kaydından etkilenmez, yalnız panel görür.
create or replace function public.app_errors_check()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare a integer; b integer; c integer; r record;
begin
  if not public.app_errors_on() then return null; end if;
  select count(*) filter (where s.state = 'new'), count(*) filter (where s.state = 'back'), count(*) filter (where s.state = 'spike') into a, b, c from public.app_errors_state() s;
  if a + b + c = 0 then
    return jsonb_build_object('key', 'app_errors', 'level', 'ok', 'label', 'Uygulama hataları', 'detail', 'Yeni ya da artan hata yok');
  end if;
  select e.app, e.version, e.build into r from public.app_errors e join public.app_errors_state() s on s.fp = e.fp and s.state in ('new', 'back', 'spike')
   order by e.day desc, public.app_release_key(e.version, e.build) desc, e.app limit 1;
  return jsonb_build_object('key', 'app_errors', 'level', 'warn', 'label', 'Uygulama hataları',
    'detail', concat_ws(', ', case when a > 0 then a || ' yeni hata' end, case when b > 0 then b || ' hata yeni sürümde yine görüldü' end, case when c > 0 then c || ' hata arttı' end)
              || format('. Son görülen: %s %s', case r.app when 'parent' then 'Moyo' else 'Moyo Mercek' end, r.version) || case when r.build > 0 then format(' (%s)', r.build) else '' end);
end $$;
revoke execute on function public.app_errors_check() from public, anon, authenticated;

create or replace function public.admin_health()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare h jsonb; c jsonb;
begin
  perform public.admin_require();
  h := public.ops_health(); c := public.app_errors_check();
  if c is null then return h; end if;
  return h || jsonb_build_object('checks', jsonb_build_array(c) || (h -> 'checks'),
    'status', case when h ->> 'status' = 'ok' then c ->> 'level' else h ->> 'status' end);
end $$;
revoke execute on function public.admin_health() from public, anon;
grant execute on function public.admin_health() to authenticated;

-- ---------------------------------------------------------------- 8. saklama: en çok 90 gün (yasal metin; uzatmak metin değişikliği ister)
create or replace function public.app_errors_prune()
returns integer language plpgsql security definer set search_path = '' as $$
declare k integer;
begin
  -- gece çalışır; 90. gün dolmadan silinsin diye 89
  delete from public.app_errors where day <= (now() at time zone 'Europe/Istanbul')::date - 89;
  get diagnostics k = row_count;
  delete from public.app_error_marks m where not exists (select 1 from public.app_errors e where e.fp = m.fp);
  perform public.retention_job_log('20b_app_errors', k);
  return k;
end $$;
revoke execute on function public.app_errors_prune() from public, anon, authenticated;
grant execute on function public.app_errors_prune() to service_role;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('app-errors-prune', '47 3 * * *', $c$select public.app_errors_prune()$c$);
  else
    raise notice 'pg_cron yok: app_errors_prune zamanlanmadı';
  end if;
exception when others then
  raise notice 'app_errors_prune zamanlanamadı: %', sqlerrm;
end $$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- Sonuç: kapalı. Bayrak panelde görünür; yasal metin yayımlanana kadar açılamaz.
select f.key as bayrak, f.enabled as acik, public.app_errors_legal_ready() as yasal_hazir from public.feature_flags f where f.key = 'app_errors';
