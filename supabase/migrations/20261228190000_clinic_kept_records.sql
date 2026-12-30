-- =====================================================================
-- Aile ya da çocuk silinince uzmanın kendi kayıtları 30 gün salt okunur (ÖNERİ, 28 Aralık 2026). Tekrar çalıştırılabilir.
--   Karar: Oguz, 28 Aralık 2026 (yasal son rapor Karar 5, "Ok"). 20 Kasım B.8'in ("aile silinince uzman kayıtları da hemen
--   silinir") yerine geçer. Metinler: hukuk 01 §13, 10 §7, 12, 22 Kısaca ve 6.4-b, 23 13.2-c, 42 satır 9, 50.
--   - Aile verisine erişim eskisi gibi hemen biter: bağ (clinic_links) ve ona bağlı her şey silinir.
--   - Bağ silinmeden hemen önce uzmanın KENDİ kayıtlarının bir kopyası clinic_kept_records'a alınır: notlar, hedefler (haftalık
--     değerlendirmeleriyle) ve seans kayıtları (gözlem, çalışılan, sonraki adım). Aileye ait hiçbir şey kopyalanmaz: ebeveyn adı,
--     e-posta, davranış olayları, rutinler, aileye giden metinler, ailenin yanıtları, ses ve fotoğraf.
--   - Çocuk kopyada yalnız uzmanın gördüğü adla durur, yanında uzmanın kendi etiketi (clinic_link_labels): uzman kaydı kendi
--     arşiviyle eşleştirsin. Soyadı, doğum tarihi, fotoğraf yok.
--   - Kopya 30 gün yalnız o bağı görebilen uzmanlara (sorumlu uzman, erişim verilenler) ve klinik sahibine salt okunur açıktır.
--     Uzmana uygulamada ve e-postayla haber verilir: hemen ve bitime 3 gün kala. Süre dolunca kopya silinir.
--   - Klinik silinirse (uzman hesabını silerse) kopya da silinir. Ebeveyn paylaşımı geri alınca bağ silinmez; bu dosya o
--     yolu değiştirmez.
--   - Silme hiçbir koşulda durmaz: kopya alınamazsa uyarı yazılır, silme sürer.
--   Yedekten dönüş (yerel/yedekten-donme.md, silinenler listesi deleted_ledger):
--   - Aynı bağ için ikinci kopya açılmaz (link_id tek).
--   - deleted_replay silmeden önce set_config('leikki.kept_deleted_at', <özgün silme saati>, true) verirse süre o saatten
--     sayılır; 30 günü geçmişse kopya açılmaz. Ayar yoksa süre dönüşte yeniden silindiği andan başlar.
--   - Yedekten gelen, süresi dolmuş kopyaları ilk zamanlı iş siler (süre keep_until'e göre, oluşturma saatine göre değil).
-- Ekranlar: Leikki Uzman clinic_kept_list / clinic_kept_record (sozlesme/akislar.md 37). E-posta: functions/kept-notice.
-- Önkoşul: notifications, retention_job_log, finite_time_guard_attach. Test: test_clinic_kept.sql.
-- =====================================================================

-- ---------------------------------------------------------------- 1. tablolar (istemciye kapalı; okuma yalnız işlevlerle)
create table if not exists public.clinic_kept_records (
  id              uuid primary key default gen_random_uuid(),
  clinic_id       uuid not null references public.clinics (id) on delete cascade,
  link_id         uuid not null unique,                    -- silinen bağ (yabancı anahtar yok: bağ artık yok)
  reason          text not null check (reason in ('family_deleted', 'child_deleted')),
  child_label     text not null default '' check (char_length(child_label) <= 60),   -- çocuğun uzmanın gördüğü adı
  link_label      text not null default '' check (char_length(link_label) <= 60),    -- uzmanın kendi etiketi
  viewers         uuid[] not null default '{}',             -- bağı görebilen uzmanlar; klinik sahibi her zaman görür
  deleted_at      timestamptz not null default now(),
  keep_until      timestamptz not null,
  notes           jsonb not null default '[]',
  goals           jsonb not null default '[]',
  sessions        jsonb not null default '[]',
  first_notice_at timestamptz,                              -- uygulama içi ilk bildirim yazıldı
  last_notice_at  timestamptz,                              -- bitime 3 gün kala bildirim yazıldı (ya da ilk bildirim zaten bu aralıktaydı)
  constraint clinic_kept_records_window check (keep_until > deleted_at and keep_until <= deleted_at + interval '30 days')
);
create index if not exists clinic_kept_records_clinic_idx on public.clinic_kept_records (clinic_id, keep_until);
create index if not exists clinic_kept_records_until_idx on public.clinic_kept_records (keep_until);
alter table public.clinic_kept_records enable row level security;
revoke all on public.clinic_kept_records from public, anon, authenticated;

-- E-posta kuyruğu: her alıcıya her aşamada bir e-posta (renewal_notices ile aynı sahiplenme yolu)
create table if not exists public.clinic_kept_notices (
  kept_id    uuid not null references public.clinic_kept_records (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  stage      text not null check (stage in ('first', 'last')),
  notice_id  uuid not null default gen_random_uuid() unique,   -- Resend aynı anahtarı 24 saat tanır
  created_at timestamptz not null default now(),
  claimed_at timestamptz,
  tried_at   timestamptz,
  sent_at    timestamptz,
  primary key (kept_id, user_id, stage)
);
create index if not exists clinic_kept_notices_open_idx on public.clinic_kept_notices (created_at) where sent_at is null;
alter table public.clinic_kept_notices enable row level security;
revoke all on public.clinic_kept_notices from public, anon, authenticated;

-- ---------------------------------------------------------------- 2. kopya
-- Bağın uzman kayıtlarını kopyalar. Çağıran: bağ ve çocuk satırlarının silme tetikleyicileri.
create or replace function public.clinic_kept_take(p_link uuid, p_reason text, p_child_name text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  l public.clinic_links;
  at timestamptz := now();
  s text;
begin
  select * into l from public.clinic_links where id = p_link;
  if not found or not exists (select 1 from public.clinics where id = l.clinic_id) then return; end if;
  begin
    s := nullif(current_setting('leikki.kept_deleted_at', true), '');
    if s is not null then at := least(s::timestamptz, now()); end if;
  exception when others then at := now();
  end;
  if at + interval '30 days' <= now() then return; end if;   -- yedekten dönüşte: süresi zaten dolmuş
  insert into public.clinic_kept_records (clinic_id, link_id, reason, child_label, link_label, viewers, deleted_at, keep_until, notes, goals, sessions)
  select l.clinic_id, l.id, p_reason,
         left(coalesce(btrim(p_child_name), ''), 60),
         coalesce((select left(btrim(b.label), 60) from public.clinic_link_labels b where b.link_id = l.id), ''),
         array(select v from (select l.clinician_id as v
                              union select a.clinician_id from public.clinic_link_access a where a.link_id = l.id) x
                where v is not null),
         at, at + interval '30 days',
         (select coalesce(jsonb_agg(jsonb_build_object('body', n.body, 'created_at', n.created_at, 'author', coalesce(c.name, ''))
                                    order by n.created_at), '[]'::jsonb)
            from public.clinic_notes n left join public.clinicians c on c.id = n.author_id
           where n.link_id = l.id),
         (select coalesce(jsonb_agg(jsonb_build_object('title', g.title, 'description', g.description, 'created_at', g.created_at,
                    'ratings', (select coalesce(jsonb_agg(jsonb_build_object('week', r.week, 'rating', r.rating, 'note', r.note)
                                                          order by r.week), '[]'::jsonb)
                                  from public.goal_ratings r where r.goal_id = g.id))
                                    order by g.created_at), '[]'::jsonb)
            from public.clinic_goals g
           where g.link_id = l.id),
         (select coalesce(jsonb_agg(jsonb_build_object('starts_at', x.starts_at, 'status', x.status,
                    'observation', r.observation, 'worked', r.worked, 'next_step', r.next_step)
                                    order by x.starts_at), '[]'::jsonb)
            from public.clinic_sessions x left join public.clinic_session_records r on r.session_id = x.id
           where x.link_id = l.id and (x.starts_at <= at or r.session_id is not null))
  on conflict (link_id) do nothing;
exception when others then
  raise warning 'uzman kayıtlarının kopyası alınamadı: %', sqlerrm;   -- silme hiçbir koşulda durmaz
end $$;
revoke execute on function public.clinic_kept_take(uuid, text, text) from public, anon, authenticated;

-- Bağ silinirken: klinik duruyor ve aile ya da çocuk silinmişse kopyala. Klinik silindiyse kopya yok.
-- Aile ve çocuk duruyorsa (bugün böyle bir yol yok) kopya açılmaz.
create or replace function public.clinic_links_keep() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  why text;
begin
  if not exists (select 1 from public.clinics where id = old.clinic_id) then return old; end if;
  if not exists (select 1 from public.families where id = old.family_id) then why := 'family_deleted';
  elsif not exists (select 1 from public.children where id = old.child_id) then why := 'child_deleted';
  else return old;
  end if;
  perform public.clinic_kept_take(old.id, why, (select name from public.children where id = old.child_id));
  return old;
exception when others then
  raise warning 'uzman kayıtlarının kopyası alınamadı: %', sqlerrm;
  return old;
end $$;
revoke execute on function public.clinic_links_keep() from public, anon, authenticated;
drop trigger if exists clinic_links_keep on public.clinic_links;
create trigger clinic_links_keep before delete on public.clinic_links
  for each row execute function public.clinic_links_keep();

-- Çocuk silinirken (çocuk satırı henüz görünür): bağları çocuğun adıyla kopyala. Aile silinirken çocuklar bağlardan önce
-- silinirse çocuğun adı burada alınır; bağlar önce silinirse yukarıdaki tetikleyici adı çocuk satırından okur.
create or replace function public.children_keep_clinic() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  r record;
  why text;
begin
  why := case when exists (select 1 from public.families where id = old.family_id) then 'child_deleted' else 'family_deleted' end;
  for r in select id from public.clinic_links where child_id = old.id loop
    perform public.clinic_kept_take(r.id, why, old.name);
  end loop;
  return old;
exception when others then
  raise warning 'uzman kayıtlarının kopyası alınamadı: %', sqlerrm;
  return old;
end $$;
revoke execute on function public.children_keep_clinic() from public, anon, authenticated;
drop trigger if exists children_keep_clinic on public.children;
create trigger children_keep_clinic before delete on public.children
  for each row execute function public.children_keep_clinic();

-- ---------------------------------------------------------------- 3. okuma (Leikki Uzman; seçili çalışma alanı x-clinic-id)
-- Görebilen: kliniğin etkin üyesi olup klinik sahibi olan ya da bağı görebilen (viewers). Süresi dolan görünmez.
create or replace function public.clinic_kept_list()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', k.id, 'child', k.child_label, 'label', k.link_label, 'reason', k.reason, 'deleted_at', k.deleted_at, 'keep_until', k.keep_until,
           'notes', jsonb_array_length(k.notes), 'goals', jsonb_array_length(k.goals), 'sessions', jsonb_array_length(k.sessions))
           order by k.keep_until), '[]'::jsonb)
    from public.clinic_kept_records k
    join public.clinic_members m on m.clinic_id = k.clinic_id and m.clinician_id = auth.uid() and m.status = 'active'
   where k.clinic_id = public.my_clinic_id() and k.keep_until > now()
     and (m.role = 'owner' or m.clinician_id = any (k.viewers))
$$;
revoke execute on function public.clinic_kept_list() from public, anon;
grant execute on function public.clinic_kept_list() to authenticated;

-- Görme yetkisi olan kopya (yoksa, süresi dolduysa ya da yetki yoksa satır yok)
create or replace function public.clinic_kept_visible(p_id uuid)
returns setof public.clinic_kept_records language sql stable security definer set search_path = '' as $$
  select k.*
    from public.clinic_kept_records k
    join public.clinic_members m on m.clinic_id = k.clinic_id and m.clinician_id = auth.uid() and m.status = 'active'
   where k.id = p_id and k.clinic_id = public.my_clinic_id() and k.keep_until > now()
     and (m.role = 'owner' or m.clinician_id = any (k.viewers))
$$;
revoke execute on function public.clinic_kept_visible(uuid) from public, anon, authenticated;

-- Erişim kaydı (öneri 20261228160000_clinic_access_log.sql, Oguz 28 Aralık 2026 "aç"): tablo varsa açma ve dışa aktarma yazılır
-- (link_id var, child_id yok; alan 'kept'); tablo yoksa işlevler yine çalışır. Aynı kopya 5 dakika içinde yeniden açılırsa ikinci satır yok.
create or replace function public.clinic_kept_log(p_k public.clinic_kept_records, p_action text, p_area text, p_platform text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_platform is not null and p_platform not in ('iphone', 'ipad', 'android', 'web') then raise exception 'Geçersiz cihaz türü'; end if;
  if to_regclass('public.clinic_access_log') is null then return; end if;
  execute 'insert into public.clinic_access_log (clinician_id, clinic_id, link_id, child_id, action, area, platform)
           select $1, $2, $3, null, $4, $5, $6
            where $4 <> ''open'' or not exists (select 1 from public.clinic_access_log g
                                                where g.clinician_id = $1 and g.link_id = $3 and g.action = ''open'' and g.area = $5
                                                  and g.at > now() - interval ''5 minutes'')'
    using auth.uid(), p_k.clinic_id, p_k.link_id, p_action, p_area, p_platform;
end $$;
revoke execute on function public.clinic_kept_log(public.clinic_kept_records, text, text, text) from public, anon, authenticated;

-- Tek kayıt; yoksa, süresi dolduysa ya da görme yetkisi yoksa null (ekran "Bu kayıtlar silindi" der). Açma erişim kaydına yazılır.
drop function if exists public.clinic_kept_record(uuid);
create or replace function public.clinic_kept_record(p_id uuid, p_platform text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare k public.clinic_kept_records;
begin
  select * into k from public.clinic_kept_visible(p_id);
  if k.id is null then return null; end if;
  perform public.clinic_kept_log(k, 'open', 'kept', p_platform);
  return jsonb_build_object('id', k.id, 'child', k.child_label, 'label', k.link_label, 'reason', k.reason, 'deleted_at', k.deleted_at,
                            'keep_until', k.keep_until, 'notes', k.notes, 'goals', k.goals, 'sessions', k.sessions);
end $$;
revoke execute on function public.clinic_kept_record(uuid, text) from public, anon;
grant execute on function public.clinic_kept_record(uuid, text) to authenticated;

-- Yazdırma ya da PDF başlarken çağrılır (erişim kaydı: dışa aktarma). Yetki yoksa hata.
create or replace function public.clinic_kept_export(p_id uuid, p_kind text, p_platform text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare k public.clinic_kept_records;
begin
  if p_kind is null or p_kind not in ('pdf', 'print', 'share') then raise exception 'Geçersiz dışa aktarma türü'; end if;
  select * into k from public.clinic_kept_visible(p_id);
  if k.id is null then raise exception 'Bu kayda erişimin yok' using errcode = '42501'; end if;
  perform public.clinic_kept_log(k, 'export', 'kept-' || p_kind, p_platform);
end $$;
revoke execute on function public.clinic_kept_export(uuid, text, text) from public, anon;
grant execute on function public.clinic_kept_export(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------- 4. bildirim, e-posta kuyruğu ve silme (zamanlı iş)
-- Alıcılar: kliniğin etkin üyelerinden sahip ya da bağı görebilenler
create or replace function public.clinic_kept_recipients(p_kept uuid)
returns setof uuid language sql stable security definer set search_path = '' as $$
  select distinct m.clinician_id
    from public.clinic_kept_records k
    join public.clinic_members m on m.clinic_id = k.clinic_id and m.status = 'active'
   where k.id = p_kept and (m.role = 'owner' or m.clinician_id = any (k.viewers))
$$;
revoke execute on function public.clinic_kept_recipients(uuid) from public, anon, authenticated;


-- Süresi dolanı siler. Bildirimden ayrı iş ve ayrı işlem: bildirim ya da e-posta kuyruğu hata verse de 30 günlük silme geri alınmaz.
create or replace function public.clinic_kept_prune()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  n integer;
begin
  delete from public.clinic_kept_records where keep_until <= now();
  get diagnostics n = row_count;
  begin
    perform public.retention_job_log('29b_clinic_kept', n);
  exception when others then
    raise warning 'silme günlüğü yazılamadı: %', sqlerrm;
  end;
  return n;
end $$;
revoke execute on function public.clinic_kept_prune() from public, anon, authenticated;

-- Bildirimde ve e-postada çocuğun adı yok.
create or replace function public.clinic_kept_run()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  k record;
  u uuid;
  first_n integer := 0;
  last_n integer := 0;
  bad_n integer := 0;
begin
  for k in select id, clinic_id, reason, keep_until from public.clinic_kept_records
            where first_notice_at is null and keep_until > now() order by deleted_at for update skip locked loop
    begin
    for u in select public.clinic_kept_recipients(k.id) loop
      perform public.notify(u, 'clinic', 'records_kept',
        case k.reason when 'child_deleted' then 'Bir aile çocuk profilini sildi' else 'Bir aile hesabını sildi' end,
        'O çocuk için tuttuğun notlar '
          || case when k.keep_until >= now() + interval '29 days' then '30 gün daha'   -- yedekten dönüşte ya da iş gecikince kalan süre kısadır: gerçek gün yazılır
                  else public.legal_date_tr((k.keep_until at time zone 'Europe/Istanbul')::date) || ' gününe kadar' end
          || ' salt okunur açık; saklaman gerekenleri bu sürede kendin al.',
        jsonb_build_object('kept_id', k.id, 'clinic_id', k.clinic_id));
      insert into public.clinic_kept_notices (kept_id, user_id, stage) values (k.id, u, 'first') on conflict do nothing;
    end loop;
    update public.clinic_kept_records
       set first_notice_at = now(),
           last_notice_at = case when keep_until <= now() + interval '3 days' then now() else last_notice_at end
     where id = k.id;
    first_n := first_n + 1;
    exception when others then   -- biri takılınca ötekiler sürer; bu kayıt sonraki çalışmada yeniden denenir
      bad_n := bad_n + 1;
      raise warning 'uzman kaydı bildirimi yazılamadı: %', sqlerrm;
    end;
  end loop;

  for k in select id, clinic_id, reason from public.clinic_kept_records
            where first_notice_at is not null and last_notice_at is null and keep_until > now() and keep_until <= now() + interval '3 days'
            order by keep_until for update skip locked loop
    begin
    for u in select public.clinic_kept_recipients(k.id) loop
      perform public.notify(u, 'clinic', 'records_kept', 'Notların 3 gün sonra silinecek',
        case k.reason when 'child_deleted' then 'Çocuk profilini' else 'Hesabını' end || ' silen bir aileye ait notların 3 gün sonra silinecek; saklaman gerekenleri şimdi al.',
        jsonb_build_object('kept_id', k.id, 'clinic_id', k.clinic_id, 'last', true));
      insert into public.clinic_kept_notices (kept_id, user_id, stage) values (k.id, u, 'last') on conflict do nothing;
    end loop;
    update public.clinic_kept_records set last_notice_at = now() where id = k.id;
    last_n := last_n + 1;
    exception when others then
      bad_n := bad_n + 1;
      raise warning 'uzman kaydı son bildirimi yazılamadı: %', sqlerrm;
    end;
  end loop;

  perform public.clinic_kept_notice_kick();
  return jsonb_build_object('ilk', first_n, 'son', last_n, 'hata', bad_n);
end $$;
revoke execute on function public.clinic_kept_run() from public, anon, authenticated;

-- E-posta: sahiplen (aynı satırı iki çağrı alamaz) → gönder → sonuç. Sonucu belirsiz gönderim 50 dakika sonra aynı notice_id ile
-- yeniden verilir; 20 saatten sonra bir daha denenmez. Süresi dolan kaydın e-postası gitmez (kayıtla birlikte silinir).
create or replace function public.clinic_kept_notice_take(p_limit integer default 50)
returns table (notice_id uuid, user_id uuid, stage text, keep_until timestamptz, retry boolean)
language sql volatile security definer set search_path = '' as $$
  with fresh as (
    update public.clinic_kept_notices n set claimed_at = now(), tried_at = now()
     where n.notice_id in (select x.notice_id from public.clinic_kept_notices x
                            where x.claimed_at is null order by x.created_at
                            limit least(greatest(p_limit, 1), 200) for update skip locked)
    returning n.notice_id, n.user_id, n.stage, n.kept_id, false as retry
  ), again as (
    update public.clinic_kept_notices n set tried_at = now()
     where n.sent_at is null and n.claimed_at is not null
       and n.tried_at < now() - interval '50 minutes' and n.claimed_at > now() - interval '20 hours'
    returning n.notice_id, n.user_id, n.stage, n.kept_id, true as retry
  )
  select p.notice_id, p.user_id, p.stage, k.keep_until, p.retry
    from (select * from fresh union all select * from again) p
    join public.clinic_kept_records k on k.id = p.kept_id and k.keep_until > now()
$$;
revoke execute on function public.clinic_kept_notice_take(integer) from public, anon, authenticated;
grant execute on function public.clinic_kept_notice_take(integer) to service_role;

create or replace function public.clinic_kept_notice_done(p_notice uuid, p_sent boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_sent then update public.clinic_kept_notices set sent_at = now() where notice_id = p_notice; end if;
  -- kesin gitmediyse satır bırakılır: 50 dakika sonra yeniden denenir (20 saat boyunca)
end $$;
revoke execute on function public.clinic_kept_notice_done(uuid, boolean) from public, anon, authenticated;
grant execute on function public.clinic_kept_notice_done(uuid, boolean) to service_role;

-- Gönderilecek varken kept-notice'i çağırır (renewal_notice_kick ile aynı yol ve anahtar)
create or replace function public.clinic_kept_notice_kick() returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  secret text;
begin
  if not exists (select 1 from public.clinic_kept_notices n join public.clinic_kept_records k on k.id = n.kept_id
                  where k.keep_until > now() and n.sent_at is null
                    and (n.claimed_at is null
                         or (n.tried_at < now() - interval '50 minutes' and n.claimed_at > now() - interval '20 hours'))) then
    return false;
  end if;
  if not exists (select 1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace
                  where s.nspname = 'net' and p.proname = 'http_post') then return false; end if;
  if exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
              where n.nspname = 'vault' and c.relname = 'decrypted_secrets') then
    execute 'select decrypted_secret from vault.decrypted_secrets where name = ''push_secret'' limit 1' into secret;
  end if;
  if secret is null then return false; end if;
  execute 'select net.http_post(url := $1, body := $2, headers := $3)'
    using 'https://uhelhxqgpcjemadhsifx.supabase.co/functions/v1/kept-notice', '{}'::jsonb,
          jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', secret);
  return true;
exception when others then
  raise warning 'kept-notice çağrılamadı: %', sqlerrm;
  return false;
end $$;
revoke execute on function public.clinic_kept_notice_kick() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('clinic-kept-prune', '7-59/15 * * * *', $c$select public.clinic_kept_prune()$c$);
    perform cron.schedule('clinic-kept-run', '*/15 * * * *', $c$select public.clinic_kept_run()$c$);
  else
    raise notice 'pg_cron yok: clinic_kept_prune ve clinic_kept_run zamanlanmadı';
  end if;
exception when others then
  raise notice 'clinic_kept_prune ve clinic_kept_run zamanlanamadı: %', sqlerrm;
end $$;

select public.finite_time_guard_attach();
