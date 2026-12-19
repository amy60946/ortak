-- Çocuğa hatırlatma bildirimi (kullanıcı kararı 19 Aralık 2026: "Hatırlatma saati girilirse çocuğa o saatte hatırlatma amaçlı
-- bildirim gider"; kurallar 1–6 onaylı, varsayılan sınır 2). Benchmark: Joon "Child Reminder" (görev başına saat, sınır yok),
-- Routine Kids (rutin başına tek hatırlatma), RoosterMoney (görev başına saat, tatilde duraklatma). Ayrıntı: sozlesme/akislar.md
-- "Çocuğa push" ve "Çocuğa hatırlatma".
--
-- Kural (hepsi sunucuda, child_reminders_run her dakika):
--   0. Yalnız ebeveyn "Çocuğa bildirim"i açtıysa (child_push_settings.enabled) ve çocuğun cihaz anahtarı varsa; duraklatılmışsa yok.
--   1. Yapıldıysa gitmez: adım o gün işaretlendiyse (completions, 'retry' dışında her durum) hatırlatma yok.
--   2. Toplu: aynı rutinin (rutinsizler kendi aralarında) 30 dakika içindeki adımları tek bildirim.
--   3. Günlük sınır: günde en çok reminder_cap hatırlatma (1–3, varsayılan 2). Haber bildirimi (günde en çok 1) ayrı sayılır.
--   4. Sessiz saatte (gece + isteğe bağlı okul saati) gitmez; o günün o adımı için yeniden denenmez.
--   5. Seyrelme: son 3 hatırlatmaya rağmen yapılmayan adımın hatırlatması gün aşırıya düşer; ebeveyne uygulama içi not (14 günde bir).
--      Çocuk adımı yapınca her gün hatırlatmaya döner.
--   6. Ebeveyn hatırlatmaları bir tarihe kadar duraklatabilir (tatil). Metin genel ve sakin: yalnız gün bölümü ve adım sayısı;
--      rutin adı, görev başlığı, not ya da kişi adı yazmaz (Apple'a giden metinde kişisel veri yok).
--   Saat geçtikten en geç 60 dakika içinde gönderilir (sunucu gecikirse geç bildirim gitmez).
-- Gönderim: notifications satırı (app 'child', kind 'task_reminder', okunmuş yazılır: oyunun haber listesine girmez) → mevcut
-- tetikleyici → Edge Function push-apns (bu kind için günlük haber hakkını kullanmaz, metni satırdan alır).
-- Kayıt child_reminder_log: hangi adım hangi gün hatırlatıldı ya da neden atlandı (sınır ve seyrelme bununla); 30 gün sonra silinir.
-- ÖNERİ; tekrar çalıştırılabilir. Önkoşul: 20261102200000_child_push.sql, 20261120210000_parent_notification_prefs.sql.

-- ---------------------------------------------------------------- 1. ayar sütunları
alter table public.child_push_settings add column if not exists reminder_cap smallint not null default 2;
alter table public.child_push_settings add column if not exists reminders_paused_until date;   -- bu gün dahil duraklatılmış
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'child_push_settings_reminder_cap_check') then
    alter table public.child_push_settings add constraint child_push_settings_reminder_cap_check check (reminder_cap between 1 and 3);
  end if;
end $$;

-- ---------------------------------------------------------------- 2. kayıt
create table if not exists public.child_reminder_log (
  id               bigserial primary key,
  child_id         uuid not null references public.children (id) on delete cascade,
  family_id        uuid not null references public.families (id) on delete cascade,
  task_id          uuid not null references public.tasks (id) on delete cascade,
  day              date not null,                                   -- Türkiye günü
  notification_id  bigint references public.notifications (id) on delete set null,
  skipped          text check (skipped in ('done', 'quiet', 'cap', 'fade')),   -- null: hatırlatma gönderildi
  created_at       timestamptz not null default now(),
  unique (task_id, child_id, day)
);
create index if not exists child_reminder_log_child_day_idx on public.child_reminder_log (child_id, day);
create index if not exists child_reminder_log_family_idx on public.child_reminder_log (family_id);

alter table public.child_reminder_log enable row level security;
revoke all on public.child_reminder_log from anon, authenticated;
grant select on public.child_reminder_log to authenticated;
drop policy if exists child_reminder_log_family_read on public.child_reminder_log;
create policy child_reminder_log_family_read on public.child_reminder_log
  for select to authenticated using (family_id = public.my_family_id());

-- ---------------------------------------------------------------- 3. ebeveyn: sınır ve duraklatma
create or replace function public.parent_set_child_reminders(p_child uuid, p_cap smallint default 2, p_paused_until date default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  fam uuid := public.my_family_id();
  today date := (now() at time zone 'Europe/Istanbul')::date;
  r public.child_push_settings;
begin
  if auth.uid() is null or fam is null then raise exception 'Yalnız ebeveyn' using errcode = '42501'; end if;
  if not exists (select 1 from public.children c where c.id = p_child and c.family_id = fam) then
    raise exception 'Çocuk bulunamadı' using errcode = '42501';
  end if;
  if p_cap is null or p_cap not between 1 and 3 then
    raise exception 'Günlük hatırlatma sınırı 1–3 olmalı' using errcode = '22023';
  end if;
  if p_paused_until is not null and (p_paused_until < today or p_paused_until > today + 90) then
    raise exception 'Duraklatma bugünden en çok 90 gün sonrasına kadar olabilir' using errcode = '22023';
  end if;
  insert into public.child_push_settings as s (child_id, family_id, reminder_cap, reminders_paused_until, updated_by, updated_at)
  values (p_child, fam, p_cap, p_paused_until, auth.uid(), now())
  on conflict (child_id) do update
    set reminder_cap = excluded.reminder_cap, reminders_paused_until = excluded.reminders_paused_until,
        updated_by = excluded.updated_by, updated_at = now()
  returning * into r;
  return jsonb_build_object('child_id', r.child_id, 'enabled', r.enabled, 'reminder_cap', r.reminder_cap,
    'reminders_paused_until', r.reminders_paused_until);
end $$;

-- ---------------------------------------------------------------- 4. iç: metin ve seyrelme
-- Gün bölümü (durumlar.md "Gün bölümü saat aralığı"): sabah 05–11, öğle 11–16, akşam 16–21, gece 21–05.
create or replace function public.child_reminder_text(p_at time, p_count int, p_day date)
returns text language sql immutable set search_path = '' as $$
  with a as (select case when p_at >= time '05:00' and p_at < time '11:00' then 'sabah'
                         when p_at >= time '11:00' and p_at < time '16:00' then 'öğle'
                         when p_at >= time '16:00' and p_at < time '21:00' then 'akşam'
                         else 'gece' end as part,
                    (extract(doy from p_day)::int % 3) as v),
       b as (select a.part, a.v,
                    case a.part when 'sabah' then 'Sabah' when 'öğle' then 'Öğle' when 'akşam' then 'Akşam' else 'Gece' end as big
               from a)
  select case b.v
    when 0 then case when p_count > 1 then b.big || ' adımların seni bekliyor.' else b.big || ' adımın seni bekliyor.' end
    when 1 then case when p_count > 1 then 'Okti hatırlatıyor: ' || b.part || ' için ' || p_count || ' adımın var.'
                     else 'Okti hatırlatıyor: ' || b.part || ' için bir adımın var.' end
    else case when p_count > 1 then 'Hazır olunca ' || b.part || ' adımlarına bir göz at.' else 'Hazır olunca ' || b.part || ' adımına bir göz at.' end
  end
  from b
$$;

-- Bu adım bugün seyrelmeye mi düşüyor? Son hatırlatmalara bakar: yapılmadan geçen 3 hatırlatma ve en sonuncusu gönderilmiş
-- (seyrelme değil) ise evet. 'quiet'/'cap' tarafsız; yapılan bir gün (done ya da gönderilip yapılan) diziyi bitirir.
create or replace function public.child_reminder_fades(p_task uuid, p_child uuid, p_day date, out fade boolean, out first_time boolean)
language plpgsql stable set search_path = '' as $$
declare
  r record;
  sent int := 0;
  last text := null;
begin
  for r in
    select l.day, l.skipped,
           exists (select 1 from public.completions c where c.task_id = l.task_id and c.child_id = l.child_id
                    and c.date = l.day and c.status <> 'retry') as did
      from public.child_reminder_log l
     where l.task_id = p_task and l.child_id = p_child and l.day < p_day
     order by l.day desc limit 14
  loop
    if r.skipped in ('quiet', 'cap') then continue; end if;
    if r.skipped = 'fade' then last := coalesce(last, 'fade'); continue; end if;
    if r.skipped is null and not r.did then sent := sent + 1; last := coalesce(last, 'sent'); continue; end if;
    exit;   -- yapılan gün
  end loop;
  fade := sent >= 3 and last = 'sent';
  first_time := fade and sent = 3;
end $$;

-- ---------------------------------------------------------------- 5. sunucu: her dakika
create or replace function public.child_reminders_run(p_now timestamptz default now())
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (p_now at time zone 'Europe/Istanbul')::date;
  v_t time := (p_now at time zone 'Europe/Istanbul')::time;
  s record;
  a record;
  m record;
  f record;
  keep uuid[];
  nid bigint;
  sent int := 0;
  done_today int;
begin
  -- aynı anda iki çalışma olmasın (cron bir öncekini beklemez)
  if not pg_try_advisory_xact_lock(hashtext('child_reminders_run')) then return 0; end if;
  delete from public.child_reminder_log where day < v_day - 30;   -- saklama: 30 gün (hukuk/42)

  for s in
    select ps.*, c.user_id, c.name as child_name
      from public.child_push_settings ps
      join public.children c on c.id = ps.child_id
     where ps.enabled and c.user_id is not null
       and (ps.reminders_paused_until is null or ps.reminders_paused_until < v_day)
       and exists (select 1 from public.push_tokens pt where pt.user_id = c.user_id and pt.app = 'child')
  loop
    -- saati gelmiş (son 60 dk), bugün henüz ele alınmamış ilk adım; grubu onunla birlikte değerlendirilir
    for a in
      select t.id, t.routine_id, t.reminder::time as at
        from public.task_assignments ta
        join public.tasks t on t.id = ta.task_id
       where ta.child_id = s.child_id
         and t.reminder ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
         and public.task_occurs_on(t, v_day)
         and t.reminder::time <= v_t and v_t - t.reminder::time <= interval '60 minutes'
         and not exists (select 1 from public.child_reminder_log l where l.task_id = t.id and l.child_id = s.child_id and l.day = v_day)
       order by t.reminder::time, t.routine_position nulls last
    loop
      -- önceki tur bu adımı grubuyla birlikte ele aldıysa geç
      continue when exists (select 1 from public.child_reminder_log l where l.task_id = a.id and l.child_id = s.child_id and l.day = v_day);
      keep := '{}';
      for m in
        select t.id, t.title
          from public.task_assignments ta
          join public.tasks t on t.id = ta.task_id
         where ta.child_id = s.child_id
           and t.reminder ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
           and public.task_occurs_on(t, v_day)
           and t.routine_id is not distinct from a.routine_id
           and t.reminder::time >= a.at and t.reminder::time - a.at <= interval '30 minutes'
           and not exists (select 1 from public.child_reminder_log l where l.task_id = t.id and l.child_id = s.child_id and l.day = v_day)
      loop
        if exists (select 1 from public.completions c where c.task_id = m.id and c.child_id = s.child_id
                    and c.date = v_day and c.status <> 'retry') then
          insert into public.child_reminder_log (child_id, family_id, task_id, day, skipped) values (s.child_id, s.family_id, m.id, v_day, 'done');
          continue;
        end if;
        select * into f from public.child_reminder_fades(m.id, s.child_id, v_day);
        if f.fade then
          insert into public.child_reminder_log (child_id, family_id, task_id, day, skipped) values (s.child_id, s.family_id, m.id, v_day, 'fade');
          if f.first_time and not exists (
               select 1 from public.notifications n where n.kind = 'child_reminder_quiet' and n.data ->> 'task_id' = m.id::text
                  and n.data ->> 'child_id' = s.child_id::text and n.created_at > p_now - interval '14 days') then
            insert into public.notifications (user_id, app, kind, title, body, data, family_id, child_id, push)
            select p.id, 'parent', 'child_reminder_quiet', 'Hatırlatma etkisiz görünüyor',
                   left(format('%s, "%s" adımını son 3 hatırlatmada yapmadı. Bu adımın hatırlatmasını gün aşırıya aldık; '
                               'saatini değiştirmek iyi gelebilir.', s.child_name, m.title), 300),
                   jsonb_build_object('child_id', s.child_id, 'task_id', m.id), s.family_id, s.child_id, false
              from public.profiles p where p.family_id = s.family_id;
          end if;
          continue;
        end if;
        keep := keep || m.id;
      end loop;

      continue when cardinality(keep) = 0;
      if public.child_push_quiet(p_now, s.quiet_from, s.quiet_to, s.school_quiet) then
        insert into public.child_reminder_log (child_id, family_id, task_id, day, skipped)
        select s.child_id, s.family_id, k, v_day, 'quiet' from unnest(keep) k;
        continue;
      end if;
      select count(distinct l.notification_id) into done_today from public.child_reminder_log l
       where l.child_id = s.child_id and l.day = v_day and l.skipped is null;
      if done_today >= s.reminder_cap then
        insert into public.child_reminder_log (child_id, family_id, task_id, day, skipped)
        select s.child_id, s.family_id, k, v_day, 'cap' from unnest(keep) k;
        continue;
      end if;
      insert into public.notifications (user_id, app, kind, title, body, data, family_id, child_id, read_at)
      values (s.user_id, 'child', 'task_reminder', 'Hatırlatma',
              public.child_reminder_text(a.at, cardinality(keep), v_day),
              jsonb_build_object('count', cardinality(keep)), s.family_id, s.child_id, p_now)
      returning id into nid;
      insert into public.child_reminder_log (child_id, family_id, task_id, day, notification_id)
      select s.child_id, s.family_id, k, v_day, nid from unnest(keep) k;
      sent := sent + 1;
    end loop;
  end loop;
  return sent;
end $$;

revoke execute on function public.parent_set_child_reminders(uuid, smallint, date) from public, anon;
grant execute on function public.parent_set_child_reminders(uuid, smallint, date) to authenticated;
revoke execute on function public.child_reminder_text(time, int, date) from public, anon, authenticated;
revoke execute on function public.child_reminder_fades(uuid, uuid, date) from public, anon, authenticated;
revoke execute on function public.child_reminders_run(timestamptz) from public, anon, authenticated;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function public.child_reminders_run(timestamptz) to service_role;
  end if;
end $$;

-- ---------------------------------------------------------------- 6. zamanlama (pg_cron; yoksa iş kurulmaz, işlev elle çağrılabilir)
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('child-reminders', '* * * * *', $c$select public.child_reminders_run()$c$);
  end if;
end $$;

select public.finite_time_guard_attach();
