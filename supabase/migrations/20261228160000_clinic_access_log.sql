-- =====================================================================
-- Leikki Uzman: uzman erişim kaydı (ÖNERİ, 28 Aralık 2026; kullanıcı 28 Aralık 2026: "Basla"). Tekrar çalıştırılabilir.
--   Hangi uzman, hangi çocuğun kaydını, ne zaman açtı, değiştirdi ya da dışa aktardı? Kayıt yalnız sunucuda durur; aileye ve uzmana
--   gösterilmez, panelden yalnız owner gerekçe yazarak okur. Kayıtta çocuğun adı, not ya da davranış metni YOKTUR (yalnız kimlik numarası).
--   Üç yol:
--     1) Değişiklik: klinik tablolarındaki ekleme / değiştirme / silme tetikleyiciyle yazılır (uygulama atlayamaz). Kurulunca çalışır.
--     2) Açma: uygulama danışan dosyasını açarken clinic_child_open çağırır. Bayrak `clinic_access_required` açılınca notlar, davranış
--        kayıtları, olaylar, yapılan görevler ve önceki uzman kayıtları bu çağrı olmadan OKUNAMAZ (12 saat geçerli): kayıtsız okuma kalmaz.
--     3) Dışa aktarma: PDF, CSV, yazdırma, paylaşma başlayınca uygulama clinic_access_export çağırır (cihazda olduğu için bildirime dayanır).
--   Bayrak KAPALI gelir; kapalıyken okuma davranışı bugünküyle aynıdır.
-- Sınır: danışan listesi, özet ve takvim ekranı "açma" sayılmaz; seans kaydı okuması bayrağın dışında kalır (takvim topluca okur).
-- Önkoşul: 20261228150000_account_mfa.sql.
-- Sözleşme: sozlesme/uzman-guvenligi.md. Test: test_clinic_access_log.sql.
-- =====================================================================

do $$ begin
  if to_regprocedure('public.account_mfa_ok()') is null then raise exception 'Önce 20261228150000_account_mfa.sql çalıştırılmalı'; end if;
end $$;

insert into public.feature_flags (key, enabled, description) values
  ('clinic_access_required', false, 'Leikki Uzman danışan kayıtları yalnız dosya açma kaydıyla okunur (kapalı: önce açmayı bildiren Leikki Uzman sürümü yayınlanır)')
on conflict (key) do nothing;

-- ---------------------------------------------------------------- tablolar (istemciye tamamen kapalı)
-- Yabancı anahtar bilerek yok: çocuk, bağ ya da uzman silinince kayıt kimlik numarasıyla kalır, ad kalmaz.
create table if not exists public.clinic_access_log (
  id           bigint generated always as identity primary key,
  at           timestamptz not null default now(),
  clinician_id uuid not null,
  clinic_id    uuid,
  link_id      uuid,
  child_id     uuid,
  action       text not null check (action in ('open', 'export', 'create', 'update', 'delete')),
  area         text not null check (char_length(area) between 1 and 40),
  n            integer not null default 1 check (n > 0),
  platform     text check (platform in ('iphone', 'ipad', 'android', 'web'))
);
create index if not exists clinic_access_log_child on public.clinic_access_log (child_id, at desc);
create index if not exists clinic_access_log_clinician on public.clinic_access_log (clinician_id, at desc);
create index if not exists clinic_access_log_at on public.clinic_access_log (at);
create table if not exists public.clinic_open_grants (
  clinician_id uuid not null references public.clinicians (id) on delete cascade,
  link_id      uuid not null references public.clinic_links (id) on delete cascade,
  opened_at    timestamptz not null default now(),
  primary key (clinician_id, link_id)
);
alter table public.clinic_access_log enable row level security;
alter table public.clinic_open_grants enable row level security;
revoke all on public.clinic_access_log, public.clinic_open_grants from public, anon, authenticated;

-- Kayıt değiştirilemez; yalnız süresi dolanı silen gece işi silebilir (en az 1 yıl eski kesim)
create or replace function public.clinic_access_immutable()
returns trigger language plpgsql set search_path = '' as $$
declare cutoff timestamptz := nullif(current_setting('ortak.access_purge_before', true), '')::timestamptz;
begin
  if tg_op = 'DELETE' and cutoff is not null and cutoff <= now() - interval '365 days' and old.at < cutoff then return old; end if;
  raise exception 'Erişim kaydı değiştirilemez' using errcode = '42501';
end $$;
revoke execute on function public.clinic_access_immutable() from public, anon, authenticated;
drop trigger if exists clinic_access_immutable on public.clinic_access_log;
create trigger clinic_access_immutable before update or delete on public.clinic_access_log
  for each row execute function public.clinic_access_immutable();

-- ---------------------------------------------------------------- 1) değişiklik kaydı (tetikleyici)
-- Yalnız uzmanın kendi kliniğindeki işlemi yazılır; ebeveynin kararı, zamanlı işler ve zincirleme silme yazılmaz.
-- Aynı danışanın aynı bölümünde art arda "değiştirme" 5 dakikada bir satırdır (yazarken kendiliğinden kaydetme).
create or replace function public.clinic_access_change()
returns trigger language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null or not exists (select 1 from public.clinicians c where c.id = uid) then return null; end if;
  insert into public.clinic_access_log (clinician_id, clinic_id, link_id, child_id, action, area, n)
  select uid, l.clinic_id, l.id, l.child_id, case tg_op when 'INSERT' then 'create' when 'UPDATE' then 'update' else 'delete' end, tg_argv[0], d.n
    from (select x.link_id, count(*)::integer as n from degisen x where x.link_id is not null group by 1) d
    join public.clinic_links l on l.id = d.link_id
   where exists (select 1 from public.clinic_members m where m.clinician_id = uid and m.clinic_id = l.clinic_id and m.status = 'active')
     and not (tg_op = 'UPDATE' and exists (
           select 1 from public.clinic_access_log g
            where g.clinician_id = uid and g.at > now() - interval '5 minutes' and g.link_id = l.id and g.action = 'update' and g.area = tg_argv[0]));
  return null;
end $$;
create or replace function public.clinic_access_change_session()
returns trigger language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null or not exists (select 1 from public.clinicians c where c.id = uid) then return null; end if;
  insert into public.clinic_access_log (clinician_id, clinic_id, link_id, child_id, action, area, n)
  select uid, l.clinic_id, l.id, l.child_id, case tg_op when 'INSERT' then 'create' when 'UPDATE' then 'update' else 'delete' end, tg_argv[0], d.n
    from (select s.link_id, count(*)::integer as n from degisen x join public.clinic_sessions s on s.id = x.session_id
           where s.link_id is not null group by 1) d
    join public.clinic_links l on l.id = d.link_id
   where exists (select 1 from public.clinic_members m where m.clinician_id = uid and m.clinic_id = l.clinic_id and m.status = 'active')
     and not (tg_op = 'UPDATE' and exists (
           select 1 from public.clinic_access_log g
            where g.clinician_id = uid and g.at > now() - interval '5 minutes' and g.link_id = l.id and g.action = 'update' and g.area = tg_argv[0]));
  return null;
end $$;
revoke execute on function public.clinic_access_change(), public.clinic_access_change_session() from public, anon, authenticated;

do $$
declare r record; o text;
begin
  for r in select * from (values
      ('clinic_notes', 'note', 'clinic_access_change'), ('clinic_goals', 'goal', 'clinic_access_change'),
      ('clinic_target_behaviors', 'target', 'clinic_access_change'), ('clinic_behavior_phases', 'phase', 'clinic_access_change'),
      ('behavior_incidents', 'incident', 'clinic_access_change'), ('care_modules', 'module', 'clinic_access_change'),
      ('clinic_task_suggestions', 'suggestion', 'clinic_access_change'), ('parent_trainings', 'training', 'clinic_access_change'),
      ('clinic_shared_reports', 'report', 'clinic_access_change'), ('clinic_sessions', 'session', 'clinic_access_change'),
      ('clinic_session_records', 'session_record', 'clinic_access_change_session')) v(tablo, alan, islev) loop
    foreach o in array array['insert', 'update', 'delete'] loop
      execute format('drop trigger if exists %I on public.%I', 'erisim_kaydi_' || o, r.tablo);
      execute format('create trigger %I after %s on public.%I referencing %s table as degisen for each statement execute function public.%I(%L)',
                     'erisim_kaydi_' || o, o, r.tablo, case o when 'delete' then 'old' else 'new' end, r.islev, r.alan);
    end loop;
  end loop;
end $$;

-- ---------------------------------------------------------------- 2) açma kaydı
-- Uzman bu bağı görebiliyor mu? (biten paylaşım dahil: kendi eski notlarını açması da kayda geçer)
create or replace function public.clinic_access_link(p_link_id uuid)
returns public.clinic_links language sql stable security definer set search_path = '' as $$
  select l from public.clinic_links l
   where l.id = p_link_id and l.clinic_id = public.my_clinic_id() and public.clinician_access() and public.clinic_link_visible(l.id)
$$;
revoke execute on function public.clinic_access_link(uuid) from public, anon, authenticated;

-- Danışan dosyası açılırken bir kez çağrılır; aynı danışan 5 dakika içinde yeniden açılırsa ikinci satır yazılmaz. Dönen: ne zamana kadar açık.
create or replace function public.clinic_child_open(p_link_id uuid, p_platform text default null)
returns timestamptz language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  l public.clinic_links%rowtype;
begin
  select * into l from public.clinic_access_link(p_link_id);
  if l.id is null then raise exception 'Bu danışana erişimin yok' using errcode = '42501'; end if;
  if p_platform is not null and p_platform not in ('iphone', 'ipad', 'android', 'web') then raise exception 'Geçersiz cihaz türü'; end if;
  if not exists (select 1 from public.clinic_access_log g
                  where g.clinician_id = uid and g.at > now() - interval '5 minutes' and g.link_id = l.id and g.action = 'open') then
    insert into public.clinic_access_log (clinician_id, clinic_id, link_id, child_id, action, area, platform)
    values (uid, l.clinic_id, l.id, l.child_id, 'open', 'client', p_platform);
  end if;
  insert into public.clinic_open_grants (clinician_id, link_id) values (uid, l.id)
  on conflict (clinician_id, link_id) do update set opened_at = now();
  return now() + interval '12 hours';
end $$;

-- 3) dışa aktarma başlarken çağrılır
create or replace function public.clinic_access_export(p_link_id uuid, p_kind text, p_platform text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare l public.clinic_links%rowtype;
begin
  if p_kind is null or p_kind not in ('pdf', 'csv', 'print', 'share') then raise exception 'Geçersiz dışa aktarma türü'; end if;
  if p_platform is not null and p_platform not in ('iphone', 'ipad', 'android', 'web') then raise exception 'Geçersiz cihaz türü'; end if;
  select * into l from public.clinic_access_link(p_link_id);
  if l.id is null then raise exception 'Bu danışana erişimin yok' using errcode = '42501'; end if;
  insert into public.clinic_access_log (clinician_id, clinic_id, link_id, child_id, action, area, platform)
  values (auth.uid(), l.clinic_id, l.id, l.child_id, 'export', p_kind, p_platform);
end $$;
revoke execute on function public.clinic_child_open(uuid, text), public.clinic_access_export(uuid, text, text) from public, anon;
grant execute on function public.clinic_child_open(uuid, text), public.clinic_access_export(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------- bayrak açılınca: açma kaydı olmadan okuma yok
-- Uzman olmayan (ebeveyn, çocuk) için ve bayrak kapalıyken kural devrede değildir; sorgu başına bir kez hesaplanır.
create or replace function public.clinic_open_free()
returns boolean language sql stable security definer set search_path = '' as $$
  select case
    when not exists (select 1 from public.clinicians c where c.id = auth.uid()) then true
    when exists (select 1 from public.feature_flags f where f.key = 'clinic_access_required' and f.enabled and f.rollout_pct = 100) then false
    else not public.flag_on(auth.uid(), 'clinic_access_required')
  end
$$;
create or replace function public.clinic_opened_link(p_link_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.clinic_open_grants g
                  where g.clinician_id = auth.uid() and g.link_id = p_link_id and g.opened_at > now() - interval '12 hours')
$$;
-- Hem ebeveyn hem uzman olan kişi kendi çocuğunu bu kural olmadan görür
create or replace function public.clinic_opened_child(p_child_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.clinic_open_grants g join public.clinic_links l on l.id = g.link_id
                  where g.clinician_id = auth.uid() and l.child_id = p_child_id and g.opened_at > now() - interval '12 hours')
      or exists (select 1 from public.children c where c.id = p_child_id and c.family_id = public.my_family_id())
$$;
revoke execute on function public.clinic_open_free(), public.clinic_opened_link(uuid), public.clinic_opened_child(uuid) from public, anon;
grant execute on function public.clinic_open_free(), public.clinic_opened_link(uuid), public.clinic_opened_child(uuid) to authenticated;

do $$
declare r record;
begin
  for r in select * from (values
      ('clinic_notes', 'public.clinic_opened_link(link_id)'), ('abc_events', 'public.clinic_opened_child(child_id)'),
      ('behavior_incidents', 'public.clinic_opened_child(child_id)'), ('behavior_none_days', 'public.clinic_opened_child(child_id)'),
      ('completions', 'public.clinic_opened_child(child_id)'), ('completion_events', 'public.clinic_opened_child(child_id)')) v(tablo, kosul) loop
    execute format('drop policy if exists "uzman: önce dosya açılır" on public.%I', r.tablo);
    execute format('create policy "uzman: önce dosya açılır" on public.%I as restrictive for select to authenticated using ((select public.clinic_open_free()) or %s)',
                   r.tablo, r.kosul);
  end loop;
end $$;

-- Önceki uzman kayıtları (adları gizli notlar): önceki tanım aynen; yalnız "önce dosya açılır" satırı eklendi
create or replace function public.clinic_inherited_records(p_link_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  res jsonb := '[]'::jsonb;
  o public.clinic_links%rowtype;
  nm text[];
  seen uuid[] := '{}';
  k integer;
  upto timestamptz;
begin
  if not public.clinic_link_mine(p_link_id) then return res; end if;
  if not (public.clinic_open_free() or public.clinic_opened_link(p_link_id)) then return res; end if;   -- 28 Aralık 2026: önce danışan açılır
  for o in select ol.* from public.clinic_link_history h join public.clinic_links ol on ol.id = h.from_link_id
            where h.link_id = p_link_id and ol.status <> 'active' order by ol.consent_at loop
    -- aynı klinik aynı numara
    if not (o.clinic_id = any(seen)) then seen := seen || o.clinic_id; end if;
    k := array_position(seen, o.clinic_id);
    upto := coalesce(o.revoked_at, now());
    nm := public.clinic_redact_names(o.clinic_id, o.clinician_id, o.child_id);
    res := res || jsonb_build_array(jsonb_build_object(
      'n', k,
      'label', 'Önceki uzman ' || k,
      'from', to_char(o.consent_at, 'YYYY-MM'),
      'to', case when o.revoked_at is null then null else to_char(o.revoked_at, 'YYYY-MM') end,
      'notes', coalesce((select jsonb_agg(jsonb_build_object('body', public.clinic_redact(x.body, nm), 'created_at', x.created_at)
                                          order by x.created_at desc)
                           from public.clinic_notes x where x.link_id = o.id and x.created_at <= upto), '[]'::jsonb),
      'suggestions', coalesce((select jsonb_agg(jsonb_build_object(
                                 'title', public.clinic_redact(x.title, nm), 'emoji', x.emoji, 'skill', x.skill, 'category', x.category,
                                 'description', public.clinic_redact(x.description, nm), 'note', public.clinic_redact(x.note, nm),
                                 'recurring', x.recurring, 'status', x.status, 'created_at', x.created_at, 'decided_at', x.decided_at)
                                 order by x.created_at desc)
                           from public.clinic_task_suggestions x where x.link_id = o.id and x.created_at <= upto), '[]'::jsonb),
      'goals', coalesce((select jsonb_agg(jsonb_build_object(
                           'title', public.clinic_redact(g.title, nm), 'description', public.clinic_redact(g.description, nm),
                           'domain', g.domain, 'measure', g.measure, 'baseline', public.clinic_redact(g.baseline, nm),
                           'target', public.clinic_redact(g.target, nm), 'weeks', g.weeks,
                           'home_support', public.clinic_redact(g.home_support, nm), 'status', g.status, 'archived', g.archived,
                           'created_at', g.created_at,
                           'ratings', coalesce((select jsonb_agg(jsonb_build_object('week', r.week, 'rating', r.rating) order by r.week)
                                                  from public.goal_ratings r where r.goal_id = g.id), '[]'::jsonb))
                           order by g.position, g.created_at)
                     from public.clinic_goals g where g.link_id = o.id and g.created_at <= upto), '[]'::jsonb),
      'modules', coalesce((select jsonb_agg(jsonb_build_object(
                             'title', public.clinic_redact(m.title, nm), 'aim', public.clinic_redact(m.aim, nm),
                             'practice', public.clinic_redact(m.practice, nm),
                             'checklist', coalesce((select jsonb_agg(public.clinic_redact(c, nm)) from jsonb_array_elements_text(m.checklist) c), '[]'::jsonb),
                             'status', m.status, 'created_at', m.created_at,
                             'logs', coalesce((select jsonb_agg(jsonb_build_object('day', x.day, 'practiced', x.practiced,
                                                 'difficulty', x.difficulty, 'barrier', x.barrier) order by x.day desc)
                                                from public.care_module_logs x where x.module_id = m.id and x.created_at <= upto), '[]'::jsonb))
                             order by m.position, m.created_at)
                       from public.care_modules m where m.link_id = o.id and m.created_at <= upto), '[]'::jsonb)
    ));
  end loop;
  return res;
end $function$;

-- ---------------------------------------------------------------- panel: yalnız owner, gerekçeyle; her bakış denetim kaydına yazılır
create or replace function public.admin_clinic_access(p_reason text, p_child uuid default null, p_clinician uuid default null, p_days integer default 90)
returns table (at timestamptz, clinician_id uuid, clinician text, clinic text, child_id uuid, action text, area text, n integer, platform text)
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare me uuid := public.admin_require(array['owner']);
begin
  if p_child is null and p_clinician is null then raise exception 'Çocuk ya da uzman seç'; end if;
  if p_days is null or p_days not between 1 and 1830 then raise exception 'Dönem 1 ile 1830 gün arasında olmalı'; end if;
  perform public.admin_log(me, 'clinic_access.view', 'user', coalesce(p_clinician, p_child)::text, p_reason, null,
                           jsonb_build_object('days', p_days, 'clinician', p_clinician, 'child', p_child));
  return query
    select g.at, g.clinician_id, coalesce(m.name, ''), coalesce(c.name, ''), g.child_id, g.action, g.area, g.n, g.platform
      from public.clinic_access_log g
      left join public.clinicians m on m.id = g.clinician_id
      left join public.clinics c on c.id = g.clinic_id
     where (p_child is null or g.child_id = p_child) and (p_clinician is null or g.clinician_id = p_clinician)
       and g.at > now() - make_interval(days => p_days)
     order by g.at desc, g.id desc limit 1000;
end $$;
revoke execute on function public.admin_clinic_access(text, uuid, uuid, integer) from public, anon;
grant execute on function public.admin_clinic_access(text, uuid, uuid, integer) to authenticated;

-- ---------------------------------------------------------------- süre: 5 yıl (hukuk/42 satır 22 denetim kaydıyla aynı; app_config retention.clinic_access_days)
create or replace function public.clinic_access_prune()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  cfg jsonb := coalesce((select value from public.app_config where key = 'retention'), '{}'::jsonb);
  cut timestamptz := now() - make_interval(days => public.retention_cfg_int(cfg, 'clinic_access_days', 1825, 366));
  k integer;
begin
  perform set_config('ortak.access_purge_before', cut::text, true);
  delete from public.clinic_access_log where at < cut;
  get diagnostics k = row_count;
  perform set_config('ortak.access_purge_before', '', true);
  delete from public.clinic_open_grants where opened_at < now() - interval '7 days';
  perform public.retention_job_log('22a_clinic_access', k);
  return k;
end $$;
revoke execute on function public.clinic_access_prune() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('clinic-access-prune', '53 3 * * *', $c$select public.clinic_access_prune()$c$);
  else
    raise notice 'pg_cron yok: clinic_access_prune zamanlanmadı';
  end if;
exception when others then
  raise notice 'clinic_access_prune zamanlanamadı: %', sqlerrm;
end $$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- Sonuç: değişiklik kaydı çalışır, okuma kuralı kapalı gelir.
select f.key as bayrak, f.enabled as acik from public.feature_flags f where f.key = 'clinic_access_required';
