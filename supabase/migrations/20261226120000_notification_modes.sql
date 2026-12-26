-- Bildirim ayarları: rutinler ve tek adımlar için seçenek (Oguz, 26 Aralık 2026: "ebeveyn bunları kendi tercihine göre ayarlayabilsin").
-- Varsayılan BUGÜNKÜ DÜZEN: rutin bitince bir bildirim, tek adımda hemen. Ebeveyn başına iki seçim, her biri üç değerli:
--   routine_mode (rutinler) · step_mode (rutin dışındaki adımlar):
--     each  rutin bitince / adım işaretlenince (varsayılan)
--     day   günde tek bildirim: çocuk günün bütün adımlarını yanıtlayınca gün özeti (day_complete). Yanıtsız kalan varsa akşam aynı türde
--           özet (data.unanswered): 21.30'dan sonra, çocuk 20 dakikadır işaret koymuyorsa; en geç 22.30. Çocuk ve gün başına telefona bir kez.
--     off   telefona gönderme; uygulama içi listede görünür.
--   Birinde "day" seçiliyken gün özeti day_complete anahtarı kapalı olsa da gider. İki ebeveyn farklı seçebilir.
--   Eski Moyo sürümü step_done anahtarını kullanır: kapatmak ikisini "off", açmak "off" olanları "each" yapar.
-- "Tekrar dene" düzeltmesi: rutinin (ya da günün) son yanıtı "Tekrar dene" denen adımdan gelirse rutinin bittiği hiç söylenmiyordu. Artık
--   aynı işaretin "bir daha denedi" bildiriminde yazar ("Rutin de bitti: …"); o bildirim kapalıysa rutin / gün bildirimi gider.
-- Bir işaret telefona en çok bir bildirim gönderir. Yeni tablo yok, iki sütun. Tekrar çalıştırılabilir.
-- Test: test_notification_modes.sql. Sözleşme: akislar.md 7.1 ve 25, durumlar.md 8, veritabani.md.

-- ---------------------------------------------------------------- 1. iki seçim
do $$ begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'parent_notification_prefs'
                    and column_name = 'routine_mode') then
    alter table public.parent_notification_prefs
      add column routine_mode text not null default 'each' check (routine_mode in ('each', 'day', 'off')),
      add column step_mode text not null default 'each' check (step_mode in ('each', 'day', 'off'));
    update public.parent_notification_prefs set routine_mode = 'off', step_mode = 'off' where not step_done;   -- kapatmış olan kapalı kalır
  end if;
end $$;

-- Önceki tanım: migrations/20261225230000_routine_notifications.sql
create or replace function public.parent_notification_prefs_of(p_user uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('step_done', coalesce(p.step_done, true), 'day_complete', coalesce(p.day_complete, true),
                            'tips', coalesce(p.tips, true), 'retry_done', coalesce(p.retry_done, true),
                            'routine_mode', coalesce(p.routine_mode, 'each'), 'step_mode', coalesce(p.step_mode, 'each'))
    from (select 1) x left join public.parent_notification_prefs p on p.user_id = p_user
$$;
revoke execute on function public.parent_notification_prefs_of(uuid) from public, anon, authenticated;

-- Önceki tanım: migrations/20261201110000_grouped_notifications.sql
create or replace function public.parent_notification_prefs_set(p_key text, p_on boolean)
returns json language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null or not exists (select 1 from public.profiles where id = uid) then
    raise exception 'Ebeveyn hesabı gerekli' using errcode = '42501';
  end if;
  if p_key is null or p_key not in ('step_done', 'day_complete', 'tips', 'retry_done') then
    raise exception 'Geçersiz bildirim ayarı' using errcode = '22023';
  end if;
  if p_on is null then
    raise exception 'Açık ya da kapalı seç' using errcode = '22023';
  end if;
  insert into public.parent_notification_prefs (user_id) values (uid) on conflict (user_id) do nothing;   -- varsayılanlarla
  update public.parent_notification_prefs
     set step_done    = case when p_key = 'step_done' then p_on else step_done end,
         -- eski sürümün tek anahtarı iki seçimi birden kapatır; açınca yalnız kapalı olanlar bugünkü düzene döner
         routine_mode = case when p_key <> 'step_done' then routine_mode when not p_on then 'off' when routine_mode = 'off' then 'each' else routine_mode end,
         step_mode    = case when p_key <> 'step_done' then step_mode when not p_on then 'off' when step_mode = 'off' then 'each' else step_mode end,
         day_complete = case when p_key = 'day_complete' then p_on else day_complete end,
         tips         = case when p_key = 'tips' then p_on else tips end,
         retry_done   = case when p_key = 'retry_done' then p_on else retry_done end,
         updated_at   = now()
   where user_id = uid;
  return public.parent_notification_prefs_of(uid)::json;
end $$;
revoke execute on function public.parent_notification_prefs_set(text, boolean) from public, anon;
grant execute on function public.parent_notification_prefs_set(text, boolean) to authenticated;

-- Moyo'nun yeni ayar ekranı: rutinler ya da tek adımlar için seçim
create or replace function public.parent_notification_mode_set(p_key text, p_mode text)
returns json language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null or not exists (select 1 from public.profiles where id = uid) then
    raise exception 'Ebeveyn hesabı gerekli' using errcode = '42501';
  end if;
  if p_key is null or p_key not in ('routine_mode', 'step_mode') or p_mode is null or p_mode not in ('each', 'day', 'off') then
    raise exception 'Geçersiz bildirim ayarı' using errcode = '22023';
  end if;
  insert into public.parent_notification_prefs (user_id) values (uid) on conflict (user_id) do nothing;   -- varsayılanlarla
  update public.parent_notification_prefs
     set routine_mode = case when p_key = 'routine_mode' then p_mode else routine_mode end,
         step_mode    = case when p_key = 'step_mode' then p_mode else step_mode end,
         step_done    = (case when p_key = 'routine_mode' then p_mode else routine_mode end) <> 'off'
                     or (case when p_key = 'step_mode' then p_mode else step_mode end) <> 'off',
         updated_at   = now()
   where user_id = uid;
  return public.parent_notification_prefs_of(uid)::json;
end $$;
revoke execute on function public.parent_notification_mode_set(text, text) from public, anon;
grant execute on function public.parent_notification_mode_set(text, text) to authenticated;

-- ---------------------------------------------------------------- 2. telefona gitsin mi
-- Önceki tanım: migrations/20261225230000_routine_notifications.sql. Aynı işarette tetikleyici sırası: gün → adım / bir daha denedi → rutin.
create or replace function public.notifications_push_pref() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  p jsonb;
  daily boolean;
begin
  if not new.push or new.app <> 'parent'
     or new.kind not in ('task_done', 'task_declined', 'routine_done', 'routine_left', 'day_complete', 'retry_done') then return new; end if;
  p := public.parent_notification_prefs_of(new.user_id);
  daily := p ->> 'routine_mode' = 'day' or p ->> 'step_mode' = 'day';
  if new.kind = 'day_complete' then
    if daily then
      -- günde tek: akşam özeti gittiyse sonradan biten gün yalnız listede
      new.push := not exists (select 1 from public.notifications n
                               where n.user_id = new.user_id and n.kind = 'day_complete' and n.push and n.data ? 'unanswered'
                                 and n.child_id is not distinct from new.child_id and n.data ->> 'date' = new.data ->> 'date');
    else
      new.push := (p ->> 'day_complete')::boolean and not (new.data ? 'retry' and (p ->> 'retry_done')::boolean);   -- "bir daha denedi" söyler
    end if;
    return new;
  end if;
  new.push := case new.kind
      when 'routine_done' then p ->> 'routine_mode' = 'each'
      when 'routine_left' then p ->> 'routine_mode' = 'each'
      when 'retry_done' then (p ->> 'retry_done')::boolean
      else p ->> 'step_mode' = 'each' and not new.data ? 'routine_id' end   -- rutin adımı tek tek gitmez
    -- aynı işaretten telefona tek bildirim: önce yazılan (gün özeti ya da "bir daha denedi") yeter
    and not exists (select 1 from public.notifications n
                     where n.user_id = new.user_id and n.kind in ('day_complete', 'retry_done') and n.push
                       and n.child_id is not distinct from new.child_id and n.created_at = now());
  return new;
end $$;
revoke execute on function public.notifications_push_pref() from public, anon, authenticated;

-- ---------------------------------------------------------------- 3. "Tekrar dene" günü ya da rutini bitirince
-- Önceki tanım: migrations/20261219100000_day_complete_declined.sql
create or replace function public.completions_notify_day() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  marked date;
  planned integer;
  done integer;
  waiting integer;
  declined integer;
  body text;
  again boolean := false;
begin
  if new.status not in ('pending', 'approved', 'declined') then return null; end if;
  if tg_op = 'UPDATE' and old.status in ('pending', 'approved', 'declined') then return null; end if;   -- zaten yanıtlıydı
  if new.date is distinct from public.tr_today() then return null; end if;                                -- yalnız bugünün adımı
  -- yalnız çocuğun kendi işareti (oyun); ebeveynin onayı ya da kaydı değil
  if not exists (select 1 from public.children where id = new.child_id and user_id = auth.uid()) then return null; end if;
  -- çocuk satırını kilitle: aynı çocuğun eşzamanlı son işaretleri sırayla sayılır, gün bir kez işaretlenir
  select day_complete_on into marked from public.children where id = new.child_id for no key update;
  if marked is not distinct from new.date then return null; end if;
  select count(*)::integer,
         count(*) filter (where c.status in ('pending', 'approved'))::integer,
         count(*) filter (where c.status = 'pending')::integer,
         count(*) filter (where c.status = 'declined')::integer
    into planned, done, waiting, declined
    from public.task_assignments a
    join public.tasks t on t.id = a.task_id
    left join public.completions c on c.task_id = a.task_id and c.child_id = a.child_id and c.date = new.date
   where a.child_id = new.child_id and public.task_occurs_on(t, new.date);
  if planned = 0 or done + declined < planned then return null; end if;
  update public.children set day_complete_on = new.date where id = new.child_id;
  -- "Tekrar dene" denen adım günü bitirdi ve bu işaret "bir daha denedi" bildirimi üretecek: hangisinin telefona gideceğini
  -- notifications_push_pref seçer. Aynı adım için o bildirim daha önce gittiyse ya da çocuk "Yapamam" dediyse gün özeti olağan yoldan gider.
  if tg_op = 'UPDATE' and old.status = 'retry' and new.status = 'pending' then
    again := not exists (select 1 from public.notifications x where x.kind = 'retry_done' and x.child_id = new.child_id
                            and x.data ->> 'task_id' = new.task_id::text and x.data ->> 'date' = new.date::text);
  end if;
  body := concat_ws(' ',
    case when waiting > 0 then 'Onayını bekleyen ' || waiting || ' adım var.' end,
    case when declined > 0 then declined || ' adımı yapamadı.' end);
  perform public.notify_parents(new.family_id, 'day_complete',
    public.child_name(new.child_id) || case when done = 0 then ' bugün adımlarını yapamadı'
                                            when declined > 0 then ' bugünün adımlarını bitirdi'
                                            else ' bugünün adımlarını tamamladı' end,
    coalesce(body, ''),
    jsonb_build_object('child_id', new.child_id, 'date', new.date, 'steps', planned, 'pending', waiting)
      || case when again then jsonb_build_object('retry', true) else '{}'::jsonb end
      || case when declined > 0 then jsonb_build_object('declined', declined) else '{}'::jsonb end,   -- eski biçim aynı kalır
    new.child_id);
  return null;
end $$;
revoke execute on function public.completions_notify_day() from public, anon, authenticated;

-- Önceki tanım: migrations/20261225230000_routine_notifications.sql
create or replace function public.completions_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  t record;
  coins integer;
  by_child boolean;
  nm text := public.child_name(new.child_id);
  d jsonb;
  extra text;
begin
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then return null; end if;
  select title, emoji, routine_id into t from public.tasks where id = new.task_id;
  select a.coins into coins from public.task_assignments a where a.task_id = new.task_id and a.child_id = new.child_id;
  by_child := exists (select 1 from public.children where id = new.child_id and user_id = auth.uid());
  d := jsonb_build_object('task_id', new.task_id, 'child_id', new.child_id, 'date', new.date, 'status', new.status);
  if t.routine_id is not null then d := d || jsonb_build_object('routine_id', t.routine_id); end if;   -- rutin adımı: telefona tek tek gitmez
  if by_child then
    if new.status = 'pending' and tg_op = 'UPDATE' and old.status = 'retry' then
      if not exists (select 1 from public.notifications x
                      where x.kind = 'retry_done' and x.child_id = new.child_id
                        and x.data ->> 'task_id' = new.task_id::text and x.data ->> 'date' = new.date::text) then
        -- bu işaret günü ya da rutini de bitirdiyse aynı bildirimde söylenir (bir işaret, tek bildirim)
        if exists (select 1 from public.notifications n where n.family_id = new.family_id and n.kind = 'day_complete'
                      and n.child_id = new.child_id and n.data ->> 'date' = new.date::text and n.created_at = now()) then
          extra := 'Bugünün adımları da bitti.';
        elsif t.routine_id is not null
              and not exists (select 1 from public.notifications n where n.family_id = new.family_id and n.kind = 'routine_done'
                                 and n.child_id = new.child_id and n.data ->> 'routine_id' = t.routine_id::text and n.data ->> 'date' = new.date::text) then
          select 'Rutin de bitti: ' || r.title || '.' into extra
            from public.child_routine_days(new.child_id, new.date) r where r.routine_id = t.routine_id and r.unanswered = 0;
        end if;
        perform public.notify_parents(new.family_id, 'retry_done', nm || ' bir daha denedi: ' || coalesce(t.title, ''),
          concat_ws(' ', 'Onayını bekliyor.', extra), d || jsonb_build_object('retry', true), new.child_id);
      end if;
    elsif new.status = 'pending' then
      perform public.notify_parents(new.family_id, 'task_done', nm || ' adımı tamamladı: ' || coalesce(t.title, ''),
        'Onayını bekliyor.', d, new.child_id);
    elsif new.status = 'approved' then
      perform public.notify_parents(new.family_id, 'task_done', nm || ' adımı tamamladı: ' || coalesce(t.title, ''),
        case when coalesce(coins, 0) > 0 then '+' || coins || ' tane inci kazandı.' else '' end, d, new.child_id);
    elsif new.status = 'declined' then
      perform public.notify_parents(new.family_id, 'task_declined', nm || ' yapamadı: ' || coalesce(t.title, ''),
        'Konuşmak isteyebilirsin.', d, new.child_id);
    end if;
  else
    if new.status = 'approved' then
      perform public.notify_child(new.child_id, 'task_approved', 'Aferin! ' || coalesce(t.title, '') || ' onaylandı',
        case when coalesce(coins, 0) > 0 then '+' || coins || ' tane inci kazandın.' else '' end, d);
    elsif new.status = 'rejected' then
      perform public.notify_child(new.child_id, 'task_rejected', coalesce(t.title, '') || ' onaylanmadı',
        coalesce(new.parent_note, ''), d);
    elsif new.status = 'retry' then
      perform public.notify_child(new.child_id, 'task_retry', coalesce(t.title, '') || ': bir daha dener misin?',
        coalesce(new.parent_note, ''), d);
    end if;
  end if;
  return null;
end $$;
revoke execute on function public.completions_notify() from public, anon, authenticated;

-- Önceki tanım: migrations/20261225230000_routine_notifications.sql
create or replace function public.completions_notify_routine() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  rid uuid;
  r record;
begin
  if new.status not in ('pending', 'approved', 'declined') then return null; end if;
  if tg_op = 'UPDATE' and old.status in ('pending', 'approved', 'declined') then return null; end if;   -- zaten yanıtlıydı ("tekrar dene" yanıtsız sayılır)
  if not exists (select 1 from public.children where id = new.child_id and user_id = auth.uid()) then return null; end if;   -- yalnız çocuğun işareti
  select t.routine_id into rid from public.tasks t where t.id = new.task_id;
  if rid is null then return null; end if;
  perform 1 from public.children where id = new.child_id for no key update;   -- eşzamanlı son işaretler sırayla sayılsın
  if exists (select 1 from public.notifications n where n.family_id = new.family_id and n.kind = 'routine_done' and n.child_id = new.child_id
                and n.data ->> 'routine_id' = rid::text and n.data ->> 'date' = new.date::text) then
    return null;
  end if;
  select * into r from public.child_routine_days(new.child_id, new.date) x where x.routine_id = rid;
  if not found or r.unanswered > 0 then return null; end if;
  perform public.notify_parents(new.family_id, 'routine_done',
    public.child_name(new.child_id) || case when r.done = 0 then ' rutini yapamadı: '
                                            when r.declined > 0 then ' rutini bitirdi: '
                                            else ' rutini tamamladı: ' end || r.title,
    concat_ws(' ', case when r.pending > 0 then 'Onayını bekleyen ' || r.pending || ' adım var.' end,
                   case when r.declined > 0 then r.declined || ' adımı yapamadı.' end),
    jsonb_build_object('child_id', new.child_id, 'date', new.date, 'routine_id', rid, 'steps', r.planned, 'pending', r.pending)
      || case when r.declined > 0 then jsonb_build_object('declined', r.declined) else '{}'::jsonb end,
    new.child_id);
  return null;
end $$;
revoke execute on function public.completions_notify_routine() from public, anon, authenticated;

-- ---------------------------------------------------------------- 4. akşam: yarım kalan rutin ya da günün özeti (ebeveynin seçimine göre)
-- Önceki tanım: migrations/20261225230000_routine_notifications.sql (zamanlanmış iş "routine-left" aynı)
create or replace function public.routine_left_run(p_now timestamptz default now())
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (p_now at time zone 'Europe/Istanbul')::date;
  v_t time := (p_now at time zone 'Europe/Istanbul')::time;
  k record;
  r record;
  p record;
  g record;
  daily boolean;
  sent boolean;
  n integer := 0;
begin
  if v_t < time '21:30' or v_t >= time '22:40' then return 0; end if;
  if not pg_try_advisory_xact_lock(hashtext('routine_left_run')) then return 0; end if;
  for k in
    select c.id, c.family_id, c.day_complete_on from public.children c
     where exists (select 1 from public.completion_events e where e.child_id = c.id and e.day = v_day and e.actor = 'child')
  loop
    -- çocuk şu an işaretliyor olabilir (uyku rutini): 20 dakika sessizlik beklenir, son turlarda beklenmez
    continue when v_t < time '22:20' and exists (select 1 from public.completion_events e
      where e.child_id = k.id and e.actor = 'child' and e.at > p_now - interval '20 minutes' and e.at <= p_now);
    select count(*)::integer as cnt, sum(x.pending)::integer as pending, sum(x.unanswered)::integer as unanswered,
           jsonb_agg(x.routine_id order by x.title) as ids, min(x.title) as first,
           string_agg(x.title || ': ' || x.txt, ' ' order by x.title) as many, min(x.txt) as one
      into r
      from (select d.*, concat_ws(', ', case when d.done > 0 then d.done || ' adım yapıldı' end,
                                        case when d.declined > 0 then d.declined || ' adım yapılamadı' end,
                                        d.unanswered || ' adım yanıtsız') || '.' as txt
              from public.child_routine_days(k.id, v_day) d
             where d.by_child and d.unanswered > 0 and d.done + d.declined > 0) x;
    sent := false;
    for p in
      select pr.id, m.j ->> 'routine_mode' as rm, m.j ->> 'step_mode' as sm
        from public.profiles pr cross join lateral (select public.parent_notification_prefs_of(pr.id) as j) m
       where pr.family_id = k.family_id
    loop
      daily := p.rm = 'day' or p.sm = 'day';
      -- günde tek bildirim seçen ebeveyn: seçtiği adımların özeti (rutinler "each" ise yarım kalan rutinler de bunun içinde)
      if daily and k.day_complete_on is distinct from v_day
         and not exists (select 1 from public.notifications x where x.user_id = p.id and x.child_id = k.id
                            and x.kind = 'day_complete' and x.data ->> 'date' = v_day::text) then
        select count(*)::integer as planned,
               count(*) filter (where c.status in ('pending', 'approved', 'rejected'))::integer as done,
               count(*) filter (where c.status = 'declined')::integer as declined,
               count(*) filter (where c.status = 'pending')::integer as pending,
               bool_or(c.status in ('pending', 'approved', 'rejected', 'declined') and exists (select 1 from public.completion_events e
                 where e.task_id = t.id and e.child_id = k.id and e.day = v_day and e.actor = 'child')) as by_child
          into g
          from public.task_assignments a
          join public.tasks t on t.id = a.task_id
          left join public.completions c on c.task_id = a.task_id and c.child_id = a.child_id and c.date = v_day
         where a.child_id = k.id and public.task_occurs_on(t, v_day)
           and case when t.routine_id is null then p.sm = 'day'
                    when p.rm = 'each' then coalesce(r.ids ? t.routine_id::text, false)
                    else p.rm = 'day' end;
        if g.by_child then
          perform public.notify(p.id, 'parent', 'day_complete', public.child_name(k.id) || ' için günün özeti',
            concat_ws(' ', concat_ws(', ', case when g.done > 0 then g.done || ' adım yapıldı' end,
                                           case when g.declined > 0 then g.declined || ' adım yapılamadı' end,
                                           case when g.planned > g.done + g.declined then (g.planned - g.done - g.declined) || ' adım yanıtsız' end) || '.',
                           case when g.pending > 0 then 'Onayını bekleyen ' || g.pending || ' adım var.' end),
            jsonb_build_object('child_id', k.id, 'date', v_day, 'steps', g.planned, 'pending', g.pending, 'unanswered', g.planned - g.done - g.declined)
              || case when g.declined > 0 then jsonb_build_object('declined', g.declined) else '{}'::jsonb end,
            k.family_id, k.id);
          sent := true;
        end if;
      end if;
      -- yarım kalan rutin: özetin içinde sayılmadıysa
      if r.cnt > 0 and p.rm <> 'day' and not (p.rm = 'each' and p.sm = 'day')
         and not exists (select 1 from public.notifications x where x.user_id = p.id and x.child_id = k.id
                            and x.kind = 'routine_left' and x.data ->> 'date' = v_day::text) then
        perform public.notify(p.id, 'parent', 'routine_left',
          public.child_name(k.id) || case when r.cnt = 1 then ' için yarım kalan rutin: ' || r.first else ' için yarım kalan ' || r.cnt || ' rutin' end,
          concat_ws(' ', case when r.cnt = 1 then r.one else r.many end,
                         case when r.pending > 0 then 'Onayını bekleyen ' || r.pending || ' adım var.' end),
          jsonb_build_object('child_id', k.id, 'date', v_day, 'routines', r.ids, 'pending', r.pending, 'unanswered', r.unanswered),
          k.family_id, k.id);
        sent := true;
      end if;
    end loop;
    if sent then n := n + 1; end if;
  end loop;
  return n;
end $$;
revoke execute on function public.routine_left_run(timestamptz) from public, anon, authenticated;
