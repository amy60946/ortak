-- Adım ve rutin bildirimleri (25 Aralık 2026, Oguz: "bu limitlemeyi kaldıralım … rutinin içindeki bir sürü adım için bildirim gitmesin,
-- rutindeki adımlar tamamlanınca tek bildirim halinde gitsin").
-- Önceki kural (19 Aralık 2026): telefona yalnız gün bitince tek bildirim; adım haberi (step_done) varsayılan kapalı.
-- Yeni kural, ebeveynin telefonuna:
--   * rutin dışındaki adım: çocuk işaretleyince hemen (task_done / task_declined).
--   * rutin adımı: tek tek gitmez, yalnız uygulama içi listede. Rutinin o günkü adımlarının hepsi yanıtlanınca (Yaptım ya da Yapamam)
--     TEK bildirim: routine_done. Çocuk, rutin ve gün başına en çok bir.
--   * yarım kalan rutin: çocuk rutine başladı ama bütün adımları yanıtlamadıysa akşam tek özet: routine_left. 21.30'dan sonra, çocuk 20
--     dakikadır işaret koymuyorsa; en geç 22.30. Çocuk ve gün başına bir. Hiç başlanmamış rutin için gitmez. Sonradan bitirirse routine_done gider.
--   * günün son işareti: yalnız gün özeti (day_complete) gider; aynı işaret için ayrıca adım ya da rutin bildirimi telefona gitmez.
--   * "Geri al" (task_undone) yalnız uygulama içi listede.
-- Ayar: hepsi step_done anahtarında; varsayılan AÇIK oldu. Kayıtlı satırlar bir kez açılır (eski varsayılan "false" ile yazılmışlardı).
-- Sel koruması: çocuğun adım haberleri saatte 30; öteki türlerin sınırı (tür başına 6, toplam 12) aynı.
-- Yeni tablo ve sütun yok. Tekrar çalıştırılabilir. Test: test_routine_notifications.sql. Sözleşme: akislar.md 7 ve 25, durumlar.md 8.

-- ---------------------------------------------------------------- 1. ayar: varsayılan açık
do $$ begin
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'parent_notification_prefs'
                and column_name = 'step_done' and column_default = 'false') then
    update public.parent_notification_prefs set step_done = true, updated_at = now() where not step_done;   -- yalnız ilk çalıştırmada
    alter table public.parent_notification_prefs alter column step_done set default true;
  end if;
end $$;

-- Önceki tanım: migrations/20261201110000_grouped_notifications.sql
create or replace function public.parent_notification_prefs_of(p_user uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('step_done', coalesce(p.step_done, true), 'day_complete', coalesce(p.day_complete, true),
                            'tips', coalesce(p.tips, true), 'retry_done', coalesce(p.retry_done, true))
    from (select 1) x left join public.parent_notification_prefs p on p.user_id = p_user
$$;
revoke execute on function public.parent_notification_prefs_of(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------- 2. telefona gitsin mi
-- Önceki tanım: migrations/20261201110000_grouped_notifications.sql (rutin adımı, rutin türleri ve "aynı işarette gün özeti" eklendi)
create or replace function public.notifications_push_pref() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.push and new.app = 'parent' then
    if new.kind in ('task_done', 'task_declined', 'routine_done', 'routine_left') then
      new.push := (public.parent_notification_prefs_of(new.user_id) ->> 'step_done')::boolean
        and not (new.kind in ('task_done', 'task_declined') and new.data ? 'routine_id')
        -- aynı işaret günü de bitirdiyse telefona yalnız gün özeti gider (completions_day_notify önce çalışır)
        and not exists (select 1 from public.notifications n
                         where n.user_id = new.user_id and n.kind = 'day_complete' and n.push
                           and n.child_id is not distinct from new.child_id and n.created_at = now());
    elsif new.kind = 'day_complete' then
      new.push := (public.parent_notification_prefs_of(new.user_id) ->> 'day_complete')::boolean;
    elsif new.kind = 'retry_done' then
      new.push := (public.parent_notification_prefs_of(new.user_id) ->> 'retry_done')::boolean;
    end if;
  end if;
  return new;
end $$;
revoke execute on function public.notifications_push_pref() from public, anon, authenticated;

-- Önceki tanım: migrations/20261217100000_game_messages_complete.sql
create or replace function public.notifications_push_pref_game() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.push and new.app = 'parent' then
    if new.kind = 'task_undone' then
      new.push := false;   -- geri alma yalnız uygulama içi listede
    elsif new.kind = 'reward_canceled' then
      new.push := false;
    end if;
  end if;
  return new;
end $$;
revoke execute on function public.notifications_push_pref_game() from public, anon, authenticated;

-- Önceki tanım: migrations/20261121100000_security_audit_fixes.sql
create or replace function public.notifications_push_throttle() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  s uuid := auth.uid();
  steps constant text[] := array['task_done', 'task_declined', 'routine_done', 'day_complete'];   -- çocuğun adım haberleri
begin
  if not new.push or s is null or s = new.user_id or public.notification_push_exempt(new.kind) then return new; end if;
  -- gönderen hesabı bu işlemde silinmişse (hesap silmenin zincirleme bildirimleri) sunucu işi gibi: sayılmaz, silme takılmaz
  if not exists (select 1 from auth.users u where u.id = s) then return new; end if;
  -- aynı (gönderen, alıcı) için eşzamanlı işlemler sırayla sayılır (tür başına ve toplam sınır aynı kilitle)
  perform pg_advisory_xact_lock(hashtextextended('push:' || s::text || ':' || new.user_id::text, 0));
  if exists (select 1 from public.notifications n
              where n.user_id = new.user_id and n.kind = new.kind and n.push and n.data = new.data
                and n.child_id is not distinct from new.child_id and n.created_at > now() - interval '10 minutes') then
    new.push := false;
    return new;
  end if;
  -- adım haberleri ayrı sayılır: saatte 30 (arka arkaya işaretlenen tek adımların hepsi ulaşsın; sel koruması sürer)
  if new.kind = any (steps) then
    if (select count(*) from public.notification_push_log l
         where l.sender_id = s and l.user_id = new.user_id and l.kind = any (steps) and l.at > now() - interval '1 hour') >= 30 then
      new.push := false;
      return new;
    end if;
    delete from public.notification_push_log where sender_id = s and at < now() - interval '1 day';
    insert into public.notification_push_log (sender_id, user_id, kind) values (s, new.user_id, new.kind);
    return new;
  end if;
  if (select count(*) from public.notification_push_log l
       where l.sender_id = s and l.user_id = new.user_id and l.kind = new.kind and l.at > now() - interval '1 hour') >= 6 then
    new.push := false;
    return new;
  end if;
  -- bütün türler toplamı: aynı gönderenden aynı alıcıya saatte en çok 12 anlık bildirim (türleri dolaşarak sel yok)
  if (select count(*) from public.notification_push_log l
       where l.sender_id = s and l.user_id = new.user_id and l.kind <> all (steps) and l.at > now() - interval '1 hour') >= 12 then
    new.push := false;
    return new;
  end if;
  delete from public.notification_push_log where sender_id = s and at < now() - interval '1 day';
  insert into public.notification_push_log (sender_id, user_id, kind) values (s, new.user_id, new.kind);
  return new;
end $$;
revoke execute on function public.notifications_push_throttle() from public, anon, authenticated;

-- ---------------------------------------------------------------- 3. adım haberi: rutin adımı verisinde routine_id
-- Önceki tanım: migrations/20261201110000_grouped_notifications.sql
create or replace function public.completions_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  t record;
  coins integer;
  by_child boolean;
  nm text := public.child_name(new.child_id);
  d jsonb;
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
        perform public.notify_parents(new.family_id, 'retry_done', nm || ' bir daha denedi: ' || coalesce(t.title, ''),
          'Onayını bekliyor.', d || jsonb_build_object('retry', true), new.child_id);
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

-- Gün özeti adım haberinden önce yazılsın (tetikleyiciler ada göre çalışır); işlev aynı: migrations/20261219100000
drop trigger if exists completions_notify_day on public.completions;
drop trigger if exists completions_day_notify on public.completions;
create trigger completions_day_notify after insert or update of status on public.completions
  for each row execute function public.completions_notify_day();

-- ---------------------------------------------------------------- 4. rutin bitince tek bildirim
-- Çocuğun bir gündeki rutinleri: planlı, yapılan, yapılamayan, onay bekleyen, yanıtsız. "Tekrar dene" denen adım yanıtsız sayılır.
create or replace function public.child_routine_days(p_child uuid, p_day date)
returns table (routine_id uuid, title text, planned integer, done integer, declined integer, pending integer, unanswered integer, by_child boolean)
language sql stable security definer set search_path = '' as $$
  select t.routine_id, max(t.routine_title), count(*)::integer,
         count(*) filter (where c.status in ('pending', 'approved', 'rejected'))::integer,
         count(*) filter (where c.status = 'declined')::integer,
         count(*) filter (where c.status = 'pending')::integer,
         count(*) filter (where c.status is null or c.status not in ('pending', 'approved', 'rejected', 'declined'))::integer,
         bool_or(exists (select 1 from public.completion_events e
                          where e.task_id = t.id and e.child_id = p_child and e.day = p_day and e.actor = 'child'))
    from public.task_assignments a
    join public.tasks t on t.id = a.task_id
    left join public.completions c on c.task_id = a.task_id and c.child_id = a.child_id and c.date = p_day
   where a.child_id = p_child and t.routine_id is not null and public.task_occurs_on(t, p_day)
   group by t.routine_id
$$;
revoke execute on function public.child_routine_days(uuid, date) from public, anon, authenticated;

create or replace function public.completions_notify_routine() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  rid uuid;
  r record;
begin
  if new.status not in ('pending', 'approved', 'declined') then return null; end if;
  if tg_op = 'UPDATE' and old.status in ('pending', 'approved', 'declined', 'retry') then return null; end if;   -- zaten yanıtlıydı; "bir daha denedi" kendi bildirimini yollar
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
drop trigger if exists completions_notify_routine on public.completions;
create trigger completions_notify_routine after insert or update of status on public.completions
  for each row execute function public.completions_notify_routine();

-- ---------------------------------------------------------------- 5. yarım kalan rutin: akşam tek özet
create or replace function public.routine_left_run(p_now timestamptz default now())
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (p_now at time zone 'Europe/Istanbul')::date;
  v_t time := (p_now at time zone 'Europe/Istanbul')::time;
  k record;
  r record;
  n integer := 0;
begin
  if v_t < time '21:30' or v_t >= time '22:40' then return 0; end if;
  if not pg_try_advisory_xact_lock(hashtext('routine_left_run')) then return 0; end if;
  for k in
    select c.id, c.family_id from public.children c
     where exists (select 1 from public.completion_events e where e.child_id = c.id and e.day = v_day and e.actor = 'child')
       and not exists (select 1 from public.notifications x where x.family_id = c.family_id and x.child_id = c.id
                          and x.kind = 'routine_left' and x.data ->> 'date' = v_day::text)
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
    continue when r.cnt = 0;
    perform public.notify_parents(k.family_id, 'routine_left',
      public.child_name(k.id) || case when r.cnt = 1 then ' için yarım kalan rutin: ' || r.first else ' için yarım kalan ' || r.cnt || ' rutin' end,
      concat_ws(' ', case when r.cnt = 1 then r.one else r.many end,
                     case when r.pending > 0 then 'Onayını bekleyen ' || r.pending || ' adım var.' end),
      jsonb_build_object('child_id', k.id, 'date', v_day, 'routines', r.ids, 'pending', r.pending, 'unanswered', r.unanswered), k.id);
    n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function public.routine_left_run(timestamptz) from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('routine-left', '*/10 * * * *', $c$select public.routine_left_run()$c$);
  end if;
end $$;

-- ---------------------------------------------------------------- 6. okundu ve "onay bekliyor" hatırlatması yeni türleri de tanır
-- Önceki tanım: migrations/20261218100000_notifications_auto_read.sql
create or replace function public.notifications_auto_read() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  fam uuid;
  recipient uuid;
  target_app text := 'parent';
  kinds text[];
  payload jsonb;
begin
  case tg_table_name
  when 'completions' then
    fam := old.family_id;
    kinds := array['task_done','retry_done','task_declined'];
    if tg_op = 'UPDATE' then
      if old.status = new.status then return null; end if;
      -- Çocuk yanıtını değiştirdiğinde yalnız önceki yanıtı kapat.
      if new.status = 'pending' then
        if old.status <> 'declined' then return null; end if;
        kinds := array['task_declined'];
      elsif new.status = 'declined' then
        kinds := array['task_done','retry_done'];
      elsif new.status not in ('approved','rejected','retry') then return null;
      end if;
    end if;
    payload := jsonb_build_object('child_id',old.child_id,'date',old.date);
    -- İki ebeveyn son iki kararı eşzamanlı verirse ikinci sorgu ilk kararı da görsün.
    perform 1 from public.notifications n where n.app = 'parent' and n.family_id = fam
      and n.kind in ('day_complete', 'routine_done', 'routine_left') and n.read_at is null and n.data @> payload
      order by n.id for update;
    update public.notifications n set read_at = now()
     where n.app = 'parent' and n.family_id = fam and n.read_at is null
       and ((n.kind = 'nudge' and n.data @> jsonb_build_object('nudge','review_waiting','ref',old.id::text))
         or (n.kind = 'day_complete' and n.data @> payload and n.data->'pending' > '0'::jsonb
             and not exists (select 1 from public.completions c where c.child_id = old.child_id
                             and c.date = old.date and c.status = 'pending'))
         or (n.kind in ('routine_done', 'routine_left') and n.data @> payload and n.data->'pending' > '0'::jsonb
             and not exists (select 1 from public.completions c join public.tasks rt on rt.id = c.task_id
                              where c.child_id = old.child_id and c.date = old.date and c.status = 'pending'
                                and (rt.routine_id::text = n.data ->> 'routine_id' or n.data -> 'routines' ? rt.routine_id::text))));
    payload := payload || jsonb_build_object('task_id',old.task_id);
  when 'reward_requests' then
    fam := old.family_id;
    kinds := array['reward_request'];
    payload := jsonb_build_object('request_id',old.id);
  when 'messages' then
    fam := old.family_id;
    target_app := case old.sender when 'child' then 'parent' else 'child' end;
    -- Ebeveynde yalnız okuyan kişinin bildirimi kapanır: anne okudu diye babanın "çocuğun yazdı" haberi silinmez.
    if target_app = 'parent' then recipient := auth.uid(); end if;
    kinds := array['message'];
    payload := jsonb_build_object('message_id',old.id);
  when 'clinic_shared_reports' then
    fam := old.family_id;
    kinds := array['report_shared'];
    payload := jsonb_build_object('report_id',old.id);
  when 'clinic_task_suggestions' then
    -- Aynı pakette eşzamanlı kararları bildirim satırlarında sırala.
    perform 1 from public.notifications n where n.app = 'parent' and n.family_id = old.family_id
      and n.child_id = old.child_id and n.kind = 'clinic_suggestion' and n.read_at is null
      order by n.id for update;
    -- Paket kimlikleri varsa yalnız o paket, eski plan yayınlarında yalnız bağlantı biliniyor.
    update public.notifications n set read_at = now()
     where n.app = 'parent' and n.family_id = old.family_id and n.child_id = old.child_id
       and n.kind = 'clinic_suggestion' and n.read_at is null
       and case
         when n.data ? 'suggestion_ids' then n.data->'suggestion_ids' ? old.id::text
           and not exists (select 1 from public.clinic_task_suggestions s
                            where s.child_id = old.child_id and s.status = 'pending'
                              and n.data->'suggestion_ids' ? s.id::text)
         when n.data ? 'suggestion_id' then n.data->>'suggestion_id' = old.id::text
         else n.data->>'link_id' = old.link_id::text and not exists (
           select 1 from public.clinic_task_suggestions s where s.link_id = old.link_id and s.status = 'pending')
       end;
    return null;
  when 'clinic_member_requests' then
    target_app := 'clinic';
    recipient := old.clinician_id;
    kinds := array['team_request'];
    payload := jsonb_build_object('request_id',old.id);
  when 'clinic_invites' then
    target_app := 'clinic';
    recipient := old.clinician_id;
    kinds := array['nudge'];
    payload := jsonb_build_object('nudge','invite_expiring','ref',old.code);
  when 'clinic_session_requests' then
    target_app := 'clinic';
    kinds := array['session_change_requested'];
    payload := jsonb_build_object('session_id',old.session_id);
  when 'clinic_sessions' then
    payload := jsonb_build_object('session_id',old.id);
    if tg_op = 'DELETE' then
      update public.notifications set read_at = now()
       where read_at is null and data @> payload
         and ((app = 'parent' and kind in ('session_offer','session_scheduled','session_changed'))
           or (app = 'clinic' and kind in ('session_family_response','session_change_requested')));
      return null;
    end if;
    if old.starts_at <> new.starts_at or new.status not in ('planned','offered')
       or (old.family_response = 'unavailable' and new.family_response is distinct from old.family_response) then
      update public.notifications set read_at = now()
       where app = 'clinic' and kind = 'session_family_response' and read_at is null and data @> payload;
    end if;
    select l.family_id into fam from public.clinic_links l where l.id = old.link_id;
    if fam is null then return null; end if;
    if old.status = 'offered' and new.status <> 'offered' then
      kinds := array['session_offer'];
    elsif old.status = 'planned' and (new.status <> 'planned' or
        (new.family_response is not null and (new.family_response is distinct from old.family_response
          or new.family_responded_at is distinct from old.family_responded_at))) then
      kinds := array['session_scheduled','session_changed'];
    else return null;
    end if;
  end case;

  update public.notifications n set read_at = now()
   where n.app = target_app and n.read_at is null and n.kind = any(kinds)
     and (target_app = 'clinic' or n.family_id = fam)
     and (recipient is null or n.user_id = recipient) and n.data @> payload;
  return null;
end $$;
revoke execute on function public.notifications_auto_read() from public, anon, authenticated;

-- Önceki tanım: migrations/20261120230000_nudge_engine.sql
create or replace function public.nudge_candidates(p_now timestamptz, p_parent boolean, p_clinic boolean)
returns table (user_id uuid, rule_key text, ref text, extra jsonb)
language plpgsql stable security definer set search_path = '' as $$
declare
  t timestamptz := p_now;
  today date := (p_now at time zone 'Europe/Istanbul')::date;
  tdays integer := (public.billing_config() ->> 'trial_days')::int;
begin
  -- A. Huni adımında takılı (ilk 60 gün)
  return query
  with ppl as (
    select 'parent'::text as product, public.family_primary_parent(f.id) as uid, public.funnel_parent_steps(f.id, t) as s
      from public.families f where p_parent and f.created_at > t - interval '60 days' and f.created_at <= t
    union all
    select 'clinic'::text, m.id, public.funnel_clinic_steps(m.id, t)
      from public.clinicians m where p_clinic and m.created_at > t - interval '60 days' and m.created_at <= t
  )
  select p.uid, r.key, ''::text, '{}'::jsonb
    from ppl p
    join public.nudge_rules r on r.product = p.product and r.trigger = 'step' and r.enabled
    cross join lateral (select max((p.s ->> k)::timestamptz) as since from unnest(array[r.from_step] || r.requires) k) w
   where p.uid is not null and p.s ? r.from_step and p.s ?& r.requires
     and not p.s ? r.target_step and not p.s ?| r.stops
     and w.since + make_interval(hours => r.wait_hours) <= t
     and w.since + make_interval(hours => r.max_age_hours) > t;

  -- B. Moyo: onay bekleyen "Yaptım"
  return query
  select pp.uid, r.key, x.id::text, '{}'::jsonb
    from public.nudge_rules r
    cross join lateral (
      select distinct on (c.family_id) c.family_id, c.id, c.child_done_at
        from public.completions c
       where c.status = 'pending' and c.child_done_at is not null
         and c.child_done_at <= t - make_interval(hours => r.wait_hours)
         and c.child_done_at > t - make_interval(hours => r.max_age_hours)
       order by c.family_id, c.child_done_at, c.id) x
    cross join lateral (select public.family_primary_parent(x.family_id) as uid) pp
   where p_parent and r.trigger = 'review_waiting' and r.enabled and pp.uid is not null
     and not exists (select 1 from public.notifications n
                      where n.user_id = pp.uid and n.app = 'parent' and n.kind in ('task_done', 'day_complete', 'routine_done', 'routine_left') and n.push
                        and n.created_at >= x.child_done_at - interval '1 minute' and n.created_at <= t);

  -- C. Moyo: aileden kimse wait_hours'tır açmadı (rutini / adımı olan aile)
  return query
  select pp.uid, r.key, to_char(ls.seen at time zone 'Europe/Istanbul', 'YYYY-MM-DD'), '{}'::jsonb
    from public.nudge_rules r
    cross join lateral (
      select f.id as fid, (select max(a.last_seen_at) from public.user_activity a join public.profiles p on p.id = a.user_id
                            where p.family_id = f.id and a.app = 'parent') as seen
        from public.families f where exists (select 1 from public.tasks x where x.family_id = f.id)) ls
    cross join lateral (select public.family_primary_parent(ls.fid) as uid) pp
   where p_parent and r.trigger = 'inactive' and r.enabled and pp.uid is not null
     and ls.seen <= t - make_interval(hours => r.wait_hours)
     and ls.seen > t - make_interval(hours => r.max_age_hours);

  -- D. Moyo: deneme bitişinden 3 gün önce (abone ya da ücretli kliniğe bağlı aile almaz)
  return query
  select pp.uid, r.key, to_char(te.te at time zone 'Europe/Istanbul', 'YYYY-MM-DD'), '{}'::jsonb
    from public.nudge_rules r
    cross join lateral (
      select f.id as fid, greatest(f.trial_started_at + make_interval(days => coalesce(f.trial_days::int, tdays)),
                                   coalesce(f.bonus_until, '-infinity'::timestamptz)) as te
        from public.families f where f.trial_started_at is not null and f.trial_started_at > t - interval '200 days') te
    cross join lateral (select public.family_primary_parent(te.fid) as uid) pp
   where p_parent and r.product = 'parent' and r.trigger = 'trial_ending' and r.enabled and pp.uid is not null
     and te.te > t and (te.te at time zone 'Europe/Istanbul')::date - 3 = today
     and not exists (select 1 from public.family_subscriptions s
                      where s.family_id = te.fid and s.plan = 'premium' and s.status in ('active', 'grace', 'canceled')
                        and (s.period_end is null or s.period_end > t))
     and not exists (select 1 from public.clinic_links l join public.clinics c on c.id = l.clinic_id
                      where l.family_id = te.fid and l.status = 'active' and c.plan <> 'trial' and public.clinic_active(c.id));

  -- E. Moyo Mercek: deneme bitişi (kendi açtığı alanların en geç deneme sonu; hâlâ denemede, mağaza üyeliği yok)
  return query
  select k.uid, r.key, to_char(k.te at time zone 'Europe/Istanbul', 'YYYY-MM-DD'), '{}'::jsonb
    from public.nudge_rules r
    cross join lateral (
      select m.id as uid, (select max(c.trial_ends_at) from public.clinics c where c.created_by = m.id and c.plan = 'trial') as te
        from public.clinicians m) k
   where p_clinic and r.product = 'clinic' and r.trigger = 'trial_ending' and r.enabled
     and k.te > t and public.nudge_clinic_trial_day(k.te) = today
     and not exists (select 1 from public.billing_subscriptions b join public.clinics c on c.id = b.clinic_id
                      where c.created_by = k.uid and b.source <> 'manual' and b.status in ('active', 'canceled') and b.period_end > t);

  -- F. Moyo Mercek: süresi dolmak üzere olan açık aile daveti
  return query
  select i.clinician_id, r.key, i.code, jsonb_build_object('code', i.code)
    from public.nudge_rules r
    join public.clinic_invites i on i.kind = 'family'
   where p_clinic and r.trigger = 'invite_expiring' and r.enabled
     and i.used_at is null and i.claimed_at is null and i.revoked_at is null and i.declined_at is null
     and i.expires_at > t + interval '2 hours' and i.expires_at <= t + make_interval(hours => r.wait_hours);

  -- G. Moyo Mercek: aile bağlandı, eğitim yok (sorumlu uzman; yoksa kliniği açan)
  return query
  select coalesce(l.clinician_id, k.created_by), r.key, l.id::text, jsonb_build_object('link_id', l.id)
    from public.nudge_rules r
    join public.clinic_links l on l.status = 'active'
    join public.clinics k on k.id = l.clinic_id
   where p_clinic and r.trigger = 'training_none' and r.enabled
     and l.created_at <= t - make_interval(hours => r.wait_hours) and l.created_at > t - make_interval(hours => r.max_age_hours)
     and not exists (select 1 from public.parent_trainings x where x.link_id = l.id)
     and exists (select 1 from public.clinicians m where m.id = coalesce(l.clinician_id, k.created_by));

  -- H. Moyo Mercek: eğitim taslakta bekliyor (oluşturan uzman; yoksa sorumlu uzman)
  return query
  select coalesce(m.id, l.clinician_id), r.key, x.id::text, jsonb_build_object('link_id', x.link_id, 'training_id', x.id)
    from public.nudge_rules r
    join public.parent_trainings x on x.status = 'draft'
    join public.clinic_links l on l.id = x.link_id and l.status = 'active'
    left join public.clinicians m on m.id = x.created_by
   where p_clinic and r.trigger = 'training_draft' and r.enabled
     and x.created_at <= t - make_interval(hours => r.wait_hours) and x.created_at > t - make_interval(hours => r.max_age_hours)
     and coalesce(m.id, l.clinician_id) is not null;
end $$;
