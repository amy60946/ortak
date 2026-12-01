-- =====================================================================
-- Toplu öneri bildirimi ve "bir daha denedi" bildirimi (ÖNERİ, 1 Aralık 2026; kullanıcının 30 Kasım "bug fixing" listesi:
-- Moyo Mercek 4, Moyo Ebeveyn 3 — kullanıcı kararı 30 Kasım: "tekrar dene" adımı yapılınca ayrı bildirim). Tekrar çalıştırılabilir.
--   1. Uzman bir rutini ya da birden çok adımı tek seferde önerince (tek ekleme) ebeveyne TEK bildirim: çocuk başına bir satır.
--      Rutin paketi: "Uzmanın <ad> için rutin önerdi" · "<rutin adı> · n adım"; karışık adımlar: "… için n adım önerdi" · ilk iki adım
--      + "ve k adım daha". Tek öneri eskisi gibi.
--   2. Ebeveynin kararları uzmana TEK bildirim: karar satırı önce kısa bir sıraya (suggestion_decision_queue) yazılır; sıra
--      a) Moyo paket kararını bitirince çağırdığı family_suggestions_decided() ile hemen, b) yoksa en geç ~2 dakika sonra (pg_cron
--      her dakika; pg_cron yoksa sonraki karar anında) boşaltılır. Aynı danışan ve aynı öneren uzman için bir bildirim:
--      "Rutin kararı: <rutin adı>" ya da "Ebeveyn n öneriye karar verdi" · "<ad> · a eklendi, b eklenmedi". Tek karar eskisi gibi.
--      Paylaşım bittiyse bildirim yok (eskisi gibi).
--   3. "Bir daha denedi" (Moyo Ebeveyn 3): ebeveynin "Tekrar dene" dediği adımı çocuk yeniden "Yaptım" deyince ayrı bildirim
--      retry_done: "<ad> bir daha denedi: <adım>" · "Onayını bekliyor."; aynı adım ve gün için en çok bir; o işaret günü de
--      tamamlarsa yalnız bu gider (day_complete gitmez, gün yine "tamamlandı" sayılır). Anlık bildirim yeni ayara bağlı:
--      parent_notification_prefs.retry_done (varsayılan AÇIK; Moyo › Bildirimler).
--   4. Metin: ebeveynin ve çocuğun "+n coin kazandı(n)" metni "+n tane inci kazandı(n)." (ekonomi.md §0).
-- Önkoşul (hepsi canlıda): migrations/20261120100000_rutin_server_texts.sql, 20261120210000_parent_notification_prefs.sql,
--   20261120230000_nudge_engine.sql, 20261121100000_security_audit_fixes.sql.
-- Sözleşme: sozlesme/akislar.md 7.1, veritabani.md 45 (+ 34), durumlar.md 8, hukuk/46 Ek A. Test: supabase/test/test_grouped_notifications.sql.
-- =====================================================================

do $$ begin
  if not exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'parent_notification_prefs' and column_name = 'tips') then
    raise exception 'Önce migrations/20261120230000_nudge_engine.sql çalıştırılmalı (parent_notification_prefs.tips yok)';
  end if;
  if to_regprocedure('public.finite_time_guard_attach()') is null then
    raise exception 'Önce migrations/20261121100000_security_audit_fixes.sql çalıştırılmalı (finite_time_guard_attach yok)';
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 1. Öneri ekleme: çocuk başına tek bildirim (deyim düzeyi tetikleyici)
-- ---------------------------------------------------------------------
create or replace function public.suggestions_notify_insert() returns trigger
language plpgsql security definer set search_path = '' as $$
declare g record; nm text; v_title text; v_body text;
begin
  for g in
    select family_id, child_id, count(*)::int as n,
           array_agg(id order by routine_position nulls last, created_at, id) as ids,
           array_agg(coalesce(emoji || ' ', '') || title order by routine_position nulls last, created_at, id) as titles,
           bool_and(kind = 'change') as all_change, bool_or(kind = 'change') as any_change,
           case when count(routine_group) = count(*) and count(distinct routine_group) = 1 then min(routine_group::text) end as rgroup,
           max(routine_title) as rtitle
      from new_rows
     where status = 'pending'
     group by family_id, child_id
  loop
    nm := public.child_name(g.child_id);
    if g.n = 1 then
      v_title := case when g.all_change then 'Uzmanın ' || nm || ' için değişiklik önerdi' else 'Uzmanın ' || nm || ' için adım önerdi' end;
      v_body := g.titles[1];
    elsif g.rgroup is not null then
      v_title := 'Uzmanın ' || nm || ' için rutin önerdi';
      v_body := coalesce(g.rtitle, 'Rutin') || ' · ' || g.n || ' adım';
    else
      v_title := 'Uzmanın ' || nm || ' için ' || g.n || case when g.all_change then ' değişiklik önerdi'
                                                          when g.any_change then ' öneri gönderdi' else ' adım önerdi' end;
      v_body := g.titles[1] || ' · ' || g.titles[2] || case when g.n > 2 then ' ve ' || (g.n - 2) || ' öneri daha' else '' end;
    end if;
    perform public.notify_parents(g.family_id, 'clinic_suggestion', v_title, v_body,
      jsonb_build_object('suggestion_id', g.ids[1], 'suggestion_ids', to_jsonb(g.ids), 'child_id', g.child_id)
        || case when g.rgroup is not null then jsonb_build_object('routine_group', g.rgroup) else '{}'::jsonb end,
      g.child_id);
  end loop;
  return null;
end $$;
revoke execute on function public.suggestions_notify_insert() from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 2. Ebeveyn kararları: sıra + toplu bildirim
-- ---------------------------------------------------------------------
create table if not exists public.suggestion_decision_queue (
  suggestion_id  uuid primary key references public.clinic_task_suggestions (id) on delete cascade,
  link_id        uuid not null,
  family_id      uuid not null references public.families (id) on delete cascade,
  child_id       uuid not null,
  created_by     uuid,
  status         text not null check (status in ('accepted', 'declined')),
  kind           text,
  title          text,
  routine_group  uuid,
  routine_title  text,
  queued_at      timestamptz not null default now()
);
create index if not exists suggestion_decision_queue_family_idx on public.suggestion_decision_queue (family_id);
alter table public.suggestion_decision_queue enable row level security;   -- politika yok: yalnız sunucu işlevleri
revoke all on public.suggestion_decision_queue from anon, authenticated;

-- Kararı kime: öneriyi yazan uzman danışanı hâlâ görüyorsa ona; görmüyorsa danışanın alıcılarına (önceki kural aynen)
create or replace function public.suggestion_decision_recipients(p_link uuid, p_created_by uuid)
returns setof uuid language sql stable security definer set search_path = '' as $$
  with author_sees as (
    select p_created_by as id where p_created_by is not null and exists (
      select 1 from public.clinic_members m join public.clinic_links l on l.id = p_link
       where m.clinician_id = p_created_by and m.clinic_id = l.clinic_id and m.status = 'active'
         and (m.role = 'owner' or l.clinician_id = m.clinician_id
              or exists (select 1 from public.clinic_link_access a where a.link_id = l.id and a.clinician_id = m.clinician_id))))
  select id from author_sees
  union
  select x from public.clinic_link_recipients(p_link) x where not exists (select 1 from author_sees)
$$;
revoke execute on function public.suggestion_decision_recipients(uuid, uuid) from public, anon, authenticated;

-- Sırayı boşaltır. p_family verilirse o ailenin bütün sırası (yaşına bakmadan); verilmezse p_min_age'den eski olanlar.
create or replace function public.suggestion_decisions_flush(p_family uuid default null, p_min_age interval default interval '2 minutes')
returns int language plpgsql security definer set search_path = '' as $$
declare v_ids uuid[]; g record; rid uuid; nm text; v_title text; v_body text; n int := 0;
begin
  select array_agg(q.suggestion_id) into v_ids
    from (select suggestion_id from public.suggestion_decision_queue
           where (p_family is not null and family_id = p_family) or (p_family is null and queued_at <= now() - p_min_age)
           for update skip locked) q;
  if v_ids is null then return 0; end if;
  for g in
    select link_id, child_id, created_by, count(*)::int as n,
           count(*) filter (where status = 'accepted')::int as acc, count(*) filter (where status = 'declined')::int as dec,
           bool_and(kind = 'change') as all_change,
           array_agg(suggestion_id order by queued_at, suggestion_id) as ids,
           (array_agg(status order by queued_at, suggestion_id))[1] as first_status,
           (array_agg(title order by queued_at, suggestion_id))[1] as first_title,
           case when count(routine_group) = count(*) and count(distinct routine_group) = 1 then min(routine_group::text) end as rgroup,
           max(routine_title) as rtitle
      from public.suggestion_decision_queue
     where suggestion_id = any (v_ids)
     group by link_id, child_id, created_by
  loop
    if not exists (select 1 from public.clinic_links l where l.id = g.link_id and l.status = 'active') then continue; end if;
    nm := public.child_name(g.child_id);
    if g.n = 1 then
      v_title := case when g.all_change then
                   case when g.first_status = 'accepted' then 'Değişiklik uygulandı: ' else 'Değişiklik şimdilik uygulanmadı: ' end
                 else case when g.first_status = 'accepted' then 'Öneri kabul edildi: ' else 'Öneri şimdilik eklenmedi: ' end end
                 || coalesce(g.first_title, '');
      v_body := nm;
    else
      v_title := case when g.rgroup is not null then 'Rutin kararı: ' || coalesce(g.rtitle, 'Rutin')
                      else 'Ebeveyn ' || g.n || ' öneriye karar verdi' end;
      v_body := nm || ' · ' || case when g.all_change then g.acc || ' uygulandı' else g.acc || ' eklendi' end
                || case when g.dec > 0 then ', ' || g.dec || case when g.all_change then ' uygulanmadı' else ' eklenmedi' end else '' end;
    end if;
    for rid in select public.suggestion_decision_recipients(g.link_id, g.created_by) loop
      perform public.notify(rid, 'clinic', 'suggestion_decided', v_title, v_body,
        jsonb_build_object('suggestion_id', g.ids[1], 'suggestion_ids', to_jsonb(g.ids), 'child_id', g.child_id, 'link_id', g.link_id,
                           'accepted', g.acc, 'declined', g.dec)
          || case when g.rgroup is not null then jsonb_build_object('routine_group', g.rgroup) else '{}'::jsonb end,
        null, g.child_id);
      n := n + 1;
    end loop;
  end loop;
  delete from public.suggestion_decision_queue where suggestion_id = any (v_ids);
  return n;
end $$;
revoke execute on function public.suggestion_decisions_flush(uuid, interval) from public, anon, authenticated;

-- Moyo: bir öneriye ya da bir paketin bütün adımlarına karar verdikten sonra BİR KEZ çağırır → uzmana tek bildirim hemen gider.
create or replace function public.family_suggestions_decided()
returns int language plpgsql security definer set search_path = '' as $$
declare f uuid := public.my_family_id();
begin
  if f is null then return 0; end if;
  return public.suggestion_decisions_flush(f);
end $$;
revoke execute on function public.family_suggestions_decided() from public, anon;
grant execute on function public.family_suggestions_decided() to authenticated;

-- Satır düzeyi: yalnız karar (ekleme bildirimi yukarıda, deyim düzeyinde). Önceki tanım: migrations/20261121100000_security_audit_fixes.sql.
create or replace function public.suggestions_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and old.status = 'pending' and new.status in ('accepted', 'declined')
     and exists (select 1 from public.clinic_links l where l.id = new.link_id and l.status = 'active') then   -- paylaşım bittiyse yok
    insert into public.suggestion_decision_queue (suggestion_id, link_id, family_id, child_id, created_by, status, kind, title,
                                                  routine_group, routine_title)
    values (new.id, new.link_id, new.family_id, new.child_id, new.created_by, new.status, new.kind, new.title,
            new.routine_group, new.routine_title)
    on conflict (suggestion_id) do update set status = excluded.status, queued_at = now();
    perform public.suggestion_decisions_flush(null, interval '2 minutes');   -- pg_cron yoksa eski sıralar burada boşalır
  end if;
  return null;
end $$;
revoke execute on function public.suggestions_notify() from public, anon, authenticated;

drop trigger if exists suggestions_notify on public.clinic_task_suggestions;
create trigger suggestions_notify after update of status on public.clinic_task_suggestions
  for each row execute function public.suggestions_notify();
drop trigger if exists suggestions_notify_insert on public.clinic_task_suggestions;
create trigger suggestions_notify_insert after insert on public.clinic_task_suggestions
  referencing new table as new_rows for each statement execute function public.suggestions_notify_insert();

do $$ begin
  create extension if not exists pg_cron;
  perform cron.schedule('suggestion-decisions-flush', '* * * * *', $c$select public.suggestion_decisions_flush()$c$);
exception when others then
  raise notice 'pg_cron yok: karar sırası Moyo çağrısında ve sonraki kararda boşalır';
end $$;

-- ---------------------------------------------------------------------
-- 3. "Bir daha denedi" bildirimi ve ayarı
-- ---------------------------------------------------------------------
alter table public.parent_notification_prefs add column if not exists retry_done boolean not null default true;

-- Son tanım burada (önceki: migrations/20261120230000_nudge_engine.sql)
create or replace function public.parent_notification_prefs_of(p_user uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('step_done', coalesce(p.step_done, false), 'day_complete', coalesce(p.day_complete, true),
                            'tips', coalesce(p.tips, true), 'retry_done', coalesce(p.retry_done, true))
    from (select 1) x left join public.parent_notification_prefs p on p.user_id = p_user
$$;
revoke execute on function public.parent_notification_prefs_of(uuid) from public, anon, authenticated;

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
         day_complete = case when p_key = 'day_complete' then p_on else day_complete end,
         tips         = case when p_key = 'tips' then p_on else tips end,
         retry_done   = case when p_key = 'retry_done' then p_on else retry_done end,
         updated_at   = now()
   where user_id = uid;
  return public.parent_notification_prefs_of(uid)::json;
end $$;
revoke execute on function public.parent_notification_prefs_set(text, boolean) from public, anon;
grant execute on function public.parent_notification_prefs_set(text, boolean) to authenticated;

-- Önceki tanım: migrations/20261120210000_parent_notification_prefs.sql (retry_done eklendi)
create or replace function public.notifications_push_pref() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.push and new.app = 'parent' then
    if new.kind in ('task_done', 'task_declined') then
      new.push := (public.parent_notification_prefs_of(new.user_id) ->> 'step_done')::boolean;
    elsif new.kind = 'day_complete' then
      new.push := (public.parent_notification_prefs_of(new.user_id) ->> 'day_complete')::boolean;
    elsif new.kind = 'retry_done' then
      new.push := (public.parent_notification_prefs_of(new.user_id) ->> 'retry_done')::boolean;
    end if;
  end if;
  return new;
end $$;
revoke execute on function public.notifications_push_pref() from public, anon, authenticated;

-- Önceki tanım: migrations/20261120100000_rutin_server_texts.sql (bir daha denedi + "inci" metni)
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
  select title, emoji into t from public.tasks where id = new.task_id;
  select a.coins into coins from public.task_assignments a where a.task_id = new.task_id and a.child_id = new.child_id;
  by_child := exists (select 1 from public.children where id = new.child_id and user_id = auth.uid());
  d := jsonb_build_object('task_id', new.task_id, 'child_id', new.child_id, 'date', new.date, 'status', new.status);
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

-- Önceki tanım: migrations/20261120210000_parent_notification_prefs.sql. Tekrar denemesi günü tamamlarsa gün "tamamlandı" sayılır,
-- ama day_complete gitmez (retry_done yeter).
create or replace function public.completions_notify_day() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  marked date;
  planned integer;
  done integer;
  waiting integer;
begin
  if new.status not in ('pending', 'approved') then return null; end if;
  if tg_op = 'UPDATE' and old.status in ('pending', 'approved') then return null; end if;   -- zaten işaretliydi
  if new.date is distinct from public.tr_today() then return null; end if;                  -- yalnız bugünün adımı
  -- yalnız çocuğun kendi işareti (oyun); ebeveynin onayı ya da kaydı değil
  if not exists (select 1 from public.children where id = new.child_id and user_id = auth.uid()) then return null; end if;
  -- çocuk satırını kilitle: aynı çocuğun eşzamanlı son işaretleri sırayla sayılır, gün bir kez işaretlenir
  select day_complete_on into marked from public.children where id = new.child_id for no key update;
  if marked is not distinct from new.date then return null; end if;
  select count(*)::integer,
         count(*) filter (where c.status in ('pending', 'approved'))::integer,
         count(*) filter (where c.status = 'pending')::integer
    into planned, done, waiting
    from public.task_assignments a
    join public.tasks t on t.id = a.task_id
    left join public.completions c on c.task_id = a.task_id and c.child_id = a.child_id and c.date = new.date
   where a.child_id = new.child_id and public.task_occurs_on(t, new.date);
  if planned = 0 or done < planned then return null; end if;
  update public.children set day_complete_on = new.date where id = new.child_id;
  if tg_op = 'UPDATE' and old.status = 'retry' then return null; end if;   -- "bir daha denedi" bildirimi yeter
  perform public.notify_parents(new.family_id, 'day_complete',
    public.child_name(new.child_id) || ' bugünün adımlarını tamamladı',
    case when waiting > 0 then 'Onayını bekleyen ' || waiting || ' adım var.' else '' end,
    jsonb_build_object('child_id', new.child_id, 'date', new.date, 'steps', planned, 'pending', waiting), new.child_id);
  return null;
end $$;
revoke execute on function public.completions_notify_day() from public, anon, authenticated;

select public.finite_time_guard_attach();
