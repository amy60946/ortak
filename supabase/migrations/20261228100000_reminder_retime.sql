-- Hatırlatma saati değişen adım aynı gün yeniden hatırlatılabilir (27 Aralık 2026, hatırlatma denemesi incelenirken bulundu).
-- Önceki durum: bir adımın bugünkü saati bir kez ele alınınca (gitti, sessiz saate ya da günlük sınıra takıldı) o adıma o gün bir daha
-- bakılmıyordu; ebeveyn saati ileri alsa da hatırlatma gitmiyordu. Ayrıntı: sozlesme/akislar.md "Çocuğa hatırlatma".
--
-- Yeni kural: adımın hatırlatma saati bugün için ileri bir saate değişince bugünkü kaydı "retimed" olur ve adım yeni saatinde yeniden
-- değerlendirilir. Geri kalanı aynı: yapılan adım, sessiz saat, okul saati, duraklatma, seyrelme. Sınırlar korunur: giden hatırlatma
-- (retimed olsa da) günlük sınıra ve "her rutine günde bir" kuralına sayılır. Geçmiş bir saate çekmek yeniden göndermez.
-- Uygulandı 27 Aralık 2026 (Oguz, SQL Editor); tekrar çalıştırılabilir. Test: supabase/test/test_reminder_retime.sql. Önkoşul: 20261227120000_routine_daily_reminder.sql.

alter table public.child_reminder_log add column if not exists retimed boolean not null default false;   -- saati sonradan değişti
create unique index if not exists child_reminder_log_once_idx on public.child_reminder_log (task_id, child_id, day) where not retimed;
alter table public.child_reminder_log drop constraint if exists child_reminder_log_task_id_child_id_day_key;

-- p_now yalnız test için; canlıda şimdi
create or replace function public.child_reminder_reopen(p_task uuid, p_reminder text, p_now timestamptz default now()) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_now timestamp := p_now at time zone 'Europe/Istanbul';
begin
  if p_reminder ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' and p_reminder::time >= date_trunc('minute', v_now)::time then
    update public.child_reminder_log set retimed = true where task_id = p_task and day = v_now::date and not retimed;
  end if;
end $$;
revoke execute on function public.child_reminder_reopen(uuid, text, timestamptz) from public, anon, authenticated;

create or replace function public.tasks_reminder_retime() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.child_reminder_reopen(new.id, new.reminder);
  return null;
end $$;
revoke execute on function public.tasks_reminder_retime() from public, anon, authenticated;
drop trigger if exists tasks_reminder_retime on public.tasks;
create trigger tasks_reminder_retime after update of reminder on public.tasks
  for each row when (old.reminder is distinct from new.reminder) execute function public.tasks_reminder_retime();

-- Seyrelme: bir gün bir kez sayılır (saati değişen eski kayıt sayılmaz). Gövde 20261219130000_child_reminders ile aynı.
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
     where l.task_id = p_task and l.child_id = p_child and l.day < p_day and not l.retimed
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
revoke execute on function public.child_reminder_fades(uuid, uuid, date) from public, anon, authenticated;

-- Her dakikalık çalışma: yalnız "bugün ele alındı mı" denetimi değişti (and not l.retimed). Gövde 20261227120000_routine_daily_reminder ile aynı.
create or replace function public.child_reminders_run(p_now timestamptz default now())
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (p_now at time zone 'Europe/Istanbul')::date;
  v_t time := (p_now at time zone 'Europe/Istanbul')::time;
  s record;
  a record;
  m record;
  f record;
  keep uuid[];   -- hatırlatmanın saydığı adımlar
  due uuid[];    -- bunlardan saati gelmiş olanlar (gönderilmezse yalnız bunlar ele alınmış sayılır)
  reached boolean;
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
      select t.id, t.routine_id, t.reminder::time as at, public.child_reminder_part(t.reminder::time) as part
        from public.task_assignments ta
        join public.tasks t on t.id = ta.task_id
       where ta.child_id = s.child_id
         and t.reminder ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
         and public.task_occurs_on(t, v_day)
         and t.reminder::time <= v_t and v_t - t.reminder::time <= interval '60 minutes'
         and not exists (select 1 from public.child_reminder_log l where l.task_id = t.id and l.child_id = s.child_id and l.day = v_day and not l.retimed)
       order by t.reminder::time, t.routine_position nulls last
    loop
      -- önceki tur bu adımı grubuyla birlikte ele aldıysa geç
      continue when exists (select 1 from public.child_reminder_log l where l.task_id = a.id and l.child_id = s.child_id and l.day = v_day and not l.retimed);
      keep := '{}'; due := '{}';
      for m in
        select t.id, t.title, t.reminder::time <= v_t as due
          from public.task_assignments ta
          join public.tasks t on t.id = ta.task_id
         where ta.child_id = s.child_id
           and t.reminder ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
           and public.task_occurs_on(t, v_day)
           and t.routine_id is not distinct from a.routine_id
           -- rutin: günün aynı bölümündeki bütün adımları (hiçbir bölüm 6 saatten uzun değil); rutinsiz: 30 dakika içindekiler
           and t.reminder::time >= a.at
           and case when a.routine_id is null then t.reminder::time - a.at <= interval '30 minutes'
                    else public.child_reminder_part(t.reminder::time) = a.part and t.reminder::time - a.at < interval '6 hours' end
           and not exists (select 1 from public.child_reminder_log l where l.task_id = t.id and l.child_id = s.child_id and l.day = v_day and not l.retimed)
      loop
        if exists (select 1 from public.completions c where c.task_id = m.id and c.child_id = s.child_id
                    and c.date = v_day and c.status <> 'retry') then
          continue when not m.due;   -- saati gelmemiş adım kendi saatinde yeniden bakılır (işareti geri alınabilir)
          insert into public.child_reminder_log (child_id, family_id, task_id, day, skipped) values (s.child_id, s.family_id, m.id, v_day, 'done');
          continue;
        end if;
        select * into f from public.child_reminder_fades(m.id, s.child_id, v_day);
        if f.fade then
          continue when not m.due;
          insert into public.child_reminder_log (child_id, family_id, task_id, day, skipped) values (s.child_id, s.family_id, m.id, v_day, 'fade');
          if f.first_time and not exists (
               select 1 from public.notifications n where n.kind = 'child_reminder_quiet' and n.data ->> 'task_id' = m.id::text
                  and n.data ->> 'child_id' = s.child_id::text and n.created_at > p_now - interval '14 days')
             -- aynı rutinin adımları birlikte seyrelir: ebeveyne adım adım değil, rutin başına bir not
             and (a.routine_id is null or not exists (
               select 1 from public.notifications n join public.tasks nt on nt.id::text = n.data ->> 'task_id'
                where n.kind = 'child_reminder_quiet' and n.data ->> 'child_id' = s.child_id::text and nt.routine_id = a.routine_id
                  and n.created_at > p_now - interval '14 days')) then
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
        if m.due then due := due || m.id; end if;
      end loop;

      continue when cardinality(due) = 0;   -- saati gelen yapılmışsa sonraki adımın saati beklenir (erken gitmez)
      if public.child_push_quiet(p_now, s.quiet_from, s.quiet_to, s.school_quiet) then
        insert into public.child_reminder_log (child_id, family_id, task_id, day, skipped)
        select s.child_id, s.family_id, k, v_day, 'quiet' from unnest(due) k;
        continue;
      end if;
      if a.routine_id is not null then   -- rutin: bugün hatırlatıldıysa bir daha gitmez; günlük sınıra sayılmaz
        reached := exists (select 1 from public.child_reminder_log l join public.tasks lt on lt.id = l.task_id
                            where l.child_id = s.child_id and l.day = v_day and l.skipped is null and lt.routine_id = a.routine_id);
      else                               -- rutine bağlı olmayan adımlar: ebeveynin seçtiği günlük sınır
        select count(distinct l.notification_id) >= s.reminder_cap into reached
          from public.child_reminder_log l join public.tasks lt on lt.id = l.task_id
         where l.child_id = s.child_id and l.day = v_day and l.skipped is null and lt.routine_id is null;
      end if;
      if reached then
        insert into public.child_reminder_log (child_id, family_id, task_id, day, skipped)
        select s.child_id, s.family_id, k, v_day, 'cap' from unnest(due) k;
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

revoke execute on function public.child_reminders_run(timestamptz) from public, anon, authenticated;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function public.child_reminders_run(timestamptz) to service_role;
  end if;
end $$;
