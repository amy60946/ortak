-- =====================================================================
-- Seans değişikliği ve iptali, aileye seans notu, geçmişe seans yok (ÖNERİ, 1 Aralık 2026; kullanıcının 30 Kasım "bug fixing"
-- listesi: Moyo Mercek 2.a, 11, 15; Moyo Ebeveyn 5, 5.a, 5.a.i). Tekrar çalıştırılabilir.
--   1. Ebeveynin "İptal / değiştir"i (Moyo Ebeveyn 5.a.i):
--      a. Yeni gün / saat önerisi: en çok 3 gün, her gün için günün bölümü (sabah / öğleden sonra / akşam) ya da tam saat,
--         isteğe bağlı not. Öneri beklerken eski seans geçerlidir. Seansa 3 saatten az kala öneri yapılamaz. Uzman 48 saatte
--         (seans daha önceyse seans saatine kadar) yanıt vermezse öneri düşer ve aileye bildirim gider. Aile "Öneriyi geri al"
--         ile vazgeçer. Bir seansa 24 saatte en çok 3 öneri.
--      b. Doğrudan iptal: seans başlamadan önce; seans "İptal" olur, iptal eden "aile" diye yazılır, uzmana bildirim gider.
--   2. Uzmanın yanıtı (Moyo Mercek 2.a): kabul (ailenin önerdiği günlerden birinde saat seçer) · saati güncelle (başka bir
--      saat) · eski saat kalsın · seansı iptal et. Her yanıtta aileye tek bildirim. Uzman seansı takvimden kendisi taşır ya da
--      iptal ederse bekleyen öneri kendiliğinden kapanır (superseded).
--   3. Aileye seans notu (Moyo Mercek 11): seans notlarının altında ayrı "Aileye not" alanı; yalnız bu alan aileye gider
--      (Moyo › Uzmanım › Randevular'da okunur), öteki notlar klinikte kalır. "Gönder" ile kaydedilir; aileye bildirim (metin
--      bildirimde yok); aynı seans için 10 dakikada en çok bir bildirim. Yalnız aileye gösterilen seansta.
--   4. Geçmişe seans yok (Moyo Mercek 15): clinic_session_create ve saati değiştiren clinic_session_update geçmiş zamanı
--      reddeder (5 dakika pay). Saati değişmeyen düzeltme (tür, ücret, oda) geçmiş seansta da yapılır.
--   5. Kaydı olan seansın silinmesi (Moyo Mercek penceresinin notu): planlı / teklif edilmiş seans, notu olsa da silinir
--      (not da silinir); yapılmış ya da kapanmış seans kaydı varsa silinmez (session_has_record, eskisi gibi).
-- Önkoşul (hepsi canlıda): migrations/20261105100000_sessions.sql, 20261123100000_mercek_updates.sql,
--   20261123200000_session_fee_family.sql, 20261121100000_security_audit_fixes.sql.
-- Sözleşme: sozlesme/akislar.md 20.1, veritabani.md 44, durumlar.md P18, hukuk/46 Ek A. Test: supabase/test/test_session_changes.sql.
-- =====================================================================

do $$ begin
  if not exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'clinic_sessions' and column_name = 'fee') then
    raise exception 'Önce migrations/20261123100000_mercek_updates.sql çalıştırılmalı (clinic_sessions.fee yok)';
  end if;
  if to_regprocedure('public.finite_time_guard_attach()') is null then
    raise exception 'Önce migrations/20261121100000_security_audit_fixes.sql çalıştırılmalı (finite_time_guard_attach yok)';
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 0. Alanlar ve tablo
-- ---------------------------------------------------------------------
alter table public.clinic_sessions
  add column if not exists cancelled_by text check (cancelled_by in ('clinic', 'family'));

alter table public.clinic_session_records
  add column if not exists note_to_family text check (note_to_family is null or char_length(note_to_family) <= 1000),
  add column if not exists note_to_family_at timestamptz,
  add column if not exists note_to_family_notified_at timestamptz;

create table if not exists public.clinic_session_requests (
  id             uuid primary key default gen_random_uuid(),
  session_id     uuid not null references public.clinic_sessions (id) on delete cascade,
  clinic_id      uuid not null references public.clinics (id) on delete cascade,
  family_id      uuid not null references public.families (id) on delete cascade,
  options        jsonb not null,             -- [{date: 'YYYY-MM-DD', part: 'morning'|'afternoon'|'evening'|null, time: 'HH:MM'|null}], 1–3
  note           text check (note is null or char_length(note) <= 300),
  status         text not null default 'pending'
                   check (status in ('pending', 'accepted', 'rescheduled', 'kept', 'cancelled', 'withdrawn', 'expired', 'superseded')),
  expires_at     timestamptz not null,
  created_by     uuid,
  created_at     timestamptz not null default now(),
  answered_by    uuid,
  answered_at    timestamptz,
  answer_note    text check (answer_note is null or char_length(answer_note) <= 300),
  new_starts_at  timestamptz,
  closed_at      timestamptz
);
create index if not exists clinic_session_requests_session_idx on public.clinic_session_requests (session_id, created_at desc);
create index if not exists clinic_session_requests_clinic_open_idx on public.clinic_session_requests (clinic_id) where status = 'pending';
create unique index if not exists clinic_session_requests_one_open on public.clinic_session_requests (session_id) where status = 'pending';

alter table public.clinic_session_requests enable row level security;
revoke all on public.clinic_session_requests from anon;
revoke insert, update, delete, truncate on public.clinic_session_requests from authenticated;
drop policy if exists "seans isteği: klinik okur" on public.clinic_session_requests;
create policy "seans isteği: klinik okur" on public.clinic_session_requests for select to authenticated
  using (public.clinic_session_visible(session_id));
-- Aile satırı doğrudan okumaz; family_sessions() son isteği döndürür.

-- ---------------------------------------------------------------------
-- 1. Yardımcılar
-- ---------------------------------------------------------------------
-- Ailenin önerdiği günleri denetler ve sıralı, temiz biçime çevirir. Hata: bad_options.
create or replace function public.session_options_norm(p jsonb)
returns jsonb language plpgsql stable set search_path = '' as $$
declare
  e jsonb; d date; v_part text; v_time text;
  v_today date := (now() at time zone 'Europe/Istanbul')::date;
  v_out jsonb := '[]'; v_days date[] := '{}';
begin
  if p is null or jsonb_typeof(p) <> 'array' or jsonb_array_length(p) not between 1 and 3 then
    raise exception 'bad_options' using errcode = '22023';
  end if;
  for e in select x from jsonb_array_elements(p) x loop
    if jsonb_typeof(e) <> 'object' or coalesce(e ->> 'date', '') !~ '^\d{4}-\d{2}-\d{2}$' then
      raise exception 'bad_options' using errcode = '22023';
    end if;
    begin d := (e ->> 'date')::date; exception when others then raise exception 'bad_options' using errcode = '22023'; end;
    v_part := nullif(e ->> 'part', '');
    v_time := nullif(e ->> 'time', '');
    if (v_part is null) = (v_time is null)                                  -- tam olarak biri
       or (v_part is not null and v_part not in ('morning', 'afternoon', 'evening'))
       or (v_time is not null and v_time !~ '^([01]\d|2[0-3]):[0-5]\d$')
       or d < v_today or d > v_today + 60
       or d = any (v_days)
       or (v_time is not null and ((d + v_time::time) at time zone 'Europe/Istanbul') < now() + interval '3 hours') then
      raise exception 'bad_options' using errcode = '22023';
    end if;
    v_days := v_days || d;
    v_out := v_out || jsonb_build_object('date', to_char(d, 'YYYY-MM-DD'), 'part', v_part, 'time', v_time);
  end loop;
  return (select jsonb_agg(x order by x ->> 'date') from jsonb_array_elements(v_out) x);
end $$;
revoke execute on function public.session_options_norm(jsonb) from public, anon, authenticated;

-- "05.12 sabah · 06.12 15:00" (uzmana giden bildirim metni için)
create or replace function public.session_options_text(p jsonb)
returns text language sql immutable set search_path = '' as $$
  select string_agg(to_char((x ->> 'date')::date, 'DD.MM') || ' ' ||
           coalesce(x ->> 'time', case x ->> 'part' when 'morning' then 'sabah' when 'afternoon' then 'öğleden sonra' else 'akşam' end),
           ' · ' order by x ->> 'date')
  from jsonb_array_elements(p) x
$$;
revoke execute on function public.session_options_text(jsonb) from public, anon, authenticated;

-- Süresi geçen önerileri kapatır; seans hâlâ planlı ve gelecekteyse aileye "eski saat geçerli" bildirimi.
-- p_session verilirse yalnız o seansın önerisi. pg_cron yoksa ilgili işlevler çağrıldıkça çalışır.
create or replace function public.session_requests_expire(p_session uuid default null)
returns int language plpgsql security definer set search_path = '' as $$
declare v_ids uuid[]; v_sid uuid; v_at timestamptz;
begin
  with u as (
    update public.clinic_session_requests q set status = 'expired', closed_at = now()
     where q.status = 'pending' and q.expires_at <= now() and (p_session is null or q.session_id = p_session)
    returning q.session_id)
  select array_agg(session_id) into v_ids from u;
  foreach v_sid in array coalesce(v_ids, '{}') loop
    select starts_at into v_at from public.clinic_sessions where id = v_sid and status = 'planned' and starts_at > now();
    if v_at is not null then
      perform public.session_notify_family(v_sid, 'session_change_expired', 'Önerine yanıt gelmedi',
        'Randevu eski saatinde: ' || public.session_when(v_at));
    end if;
  end loop;
  return coalesce(array_length(v_ids, 1), 0);
end $$;
revoke execute on function public.session_requests_expire(uuid) from public, anon, authenticated;

do $$ begin
  create extension if not exists pg_cron;
  perform cron.schedule('session-requests-expire', '*/15 * * * *', 'select public.session_requests_expire()');
exception when others then
  raise notice 'pg_cron yok: süresi geçen seans önerileri ilgili işlevler çağrıldıkça kapanır';
end $$;

-- Seansın saati ya da durumu başka yoldan değişince bekleyen öneri kapanır (uzman takvimden taşıdı, iptal etti, paylaşım bitti).
create or replace function public.clinic_session_requests_on_change() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status is distinct from old.status or new.starts_at is distinct from old.starts_at then
    update public.clinic_session_requests set status = 'superseded', closed_at = now()
     where session_id = new.id and status = 'pending';
  end if;
  return new;
end $$;
revoke execute on function public.clinic_session_requests_on_change() from public, anon, authenticated;
drop trigger if exists clinic_session_requests_on_change on public.clinic_sessions;
create trigger clinic_session_requests_on_change after update of status, starts_at on public.clinic_sessions
  for each row execute function public.clinic_session_requests_on_change();

-- ---------------------------------------------------------------------
-- 2. Aile: yeni saat önerisi, geri alma, doğrudan iptal
-- ---------------------------------------------------------------------
create or replace function public.family_session_change_request(p_id uuid, p_options jsonb, p_note text default null)
returns json language plpgsql security definer set search_path = '' as $$
declare s public.clinic_sessions; v_opts jsonb; v_id uuid; v_exp timestamptz; v_note text := left(nullif(btrim(p_note), ''), 300);
begin
  select x.* into s from public.clinic_sessions x
    join public.clinic_links l on l.id = x.link_id and l.status = 'active' and l.family_id = public.my_family_id()
   where x.id = p_id and x.visible_to_family;
  if s.id is null then raise exception 'session_not_found' using errcode = 'P0002'; end if;
  if s.status <> 'planned' or s.starts_at <= now() then raise exception 'session_closed' using errcode = '22023'; end if;
  if s.starts_at < now() + interval '3 hours' then raise exception 'request_too_late' using errcode = '22023'; end if;
  perform public.session_requests_expire(p_id);
  if exists (select 1 from public.clinic_session_requests where session_id = p_id and status = 'pending') then
    raise exception 'request_pending' using errcode = '23505';
  end if;
  if (select count(*) from public.clinic_session_requests where session_id = p_id and created_at > now() - interval '24 hours') >= 3 then
    raise exception 'too_many_requests' using errcode = '54000';
  end if;
  v_opts := public.session_options_norm(p_options);
  v_exp := least(now() + interval '48 hours', s.starts_at);
  insert into public.clinic_session_requests (session_id, clinic_id, family_id, options, note, expires_at, created_by)
  values (p_id, s.clinic_id, public.my_family_id(), v_opts, v_note, v_exp, auth.uid())
  returning id into v_id;
  perform public.session_notify_clinician(p_id, 'session_change_requested', 'Aile yeni saat öneriyor',
    public.session_when(s.starts_at) || ' yerine: ' || public.session_options_text(v_opts) || coalesce(' · ' || left(v_note, 120), ''));
  return json_build_object('id', v_id, 'expires_at', v_exp);
end $$;
revoke execute on function public.family_session_change_request(uuid, jsonb, text) from public, anon;
grant execute on function public.family_session_change_request(uuid, jsonb, text) to authenticated;

create or replace function public.family_session_change_withdraw(p_request uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare q public.clinic_session_requests;
begin
  select r.* into q from public.clinic_session_requests r
    join public.clinic_sessions x on x.id = r.session_id
    join public.clinic_links l on l.id = x.link_id and l.status = 'active' and l.family_id = public.my_family_id()
   where r.id = p_request;
  if q.id is null then raise exception 'request_not_found' using errcode = 'P0002'; end if;
  if q.status <> 'pending' or q.expires_at <= now() then raise exception 'request_not_pending' using errcode = '22023'; end if;
  update public.clinic_session_requests set status = 'withdrawn', closed_at = now() where id = p_request;
end $$;
revoke execute on function public.family_session_change_withdraw(uuid) from public, anon;
grant execute on function public.family_session_change_withdraw(uuid) to authenticated;

create or replace function public.family_session_cancel(p_id uuid, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare s public.clinic_sessions; v_note text := left(nullif(btrim(p_note), ''), 300);
begin
  select x.* into s from public.clinic_sessions x
    join public.clinic_links l on l.id = x.link_id and l.status = 'active' and l.family_id = public.my_family_id()
   where x.id = p_id and x.visible_to_family;
  if s.id is null then raise exception 'session_not_found' using errcode = 'P0002'; end if;
  if s.status <> 'planned' or s.starts_at <= now() then raise exception 'session_closed' using errcode = '22023'; end if;
  update public.clinic_session_requests set status = 'withdrawn', closed_at = now() where session_id = p_id and status = 'pending';
  update public.clinic_sessions set status = 'cancelled', cancelled_by = 'family', status_at = now(), status_by = auth.uid(),
         cancel_reason = left(v_note, 200), family_response = 'unavailable', family_note = v_note, family_responded_at = now(),
         updated_at = now()
   where id = p_id;
  perform public.session_notify_clinician(p_id, 'session_family_cancelled', 'Aile seansı iptal etti',
    public.session_when(s.starts_at) || coalesce(' · ' || left(v_note, 120), ''));
end $$;
revoke execute on function public.family_session_cancel(uuid, text) from public, anon;
grant execute on function public.family_session_cancel(uuid, text) to authenticated;

-- ---------------------------------------------------------------------
-- 3. Uzman: öneriye yanıt
--    p_action: 'accept' (ailenin önerdiği günlerden birinde, p_starts_at) · 'reschedule' (başka bir saat, p_starts_at)
--              · 'keep' (eski saat kalsın) · 'cancel' (seans iptal). p_note ≤ 300, aile uygulamada görür (bildirimde yok).
-- ---------------------------------------------------------------------
create or replace function public.clinic_session_request_answer(p_request uuid, p_action text, p_starts_at timestamptz default null,
                                                                p_note text default null)
returns json language plpgsql security definer set search_path = '' as $$
declare
  q public.clinic_session_requests; s public.clinic_sessions;
  v_note text := left(nullif(btrim(p_note), ''), 300); v_status text; v_conf jsonb := '[]';
begin
  select * into q from public.clinic_session_requests where id = p_request;
  if q.id is null or not public.clinic_session_visible(q.session_id) then raise exception 'request_not_found' using errcode = 'P0002'; end if;
  select * into s from public.clinic_sessions where id = q.session_id;
  if q.status <> 'pending' then raise exception 'request_not_pending' using errcode = '22023'; end if;
  if q.expires_at <= now() then raise exception 'request_expired' using errcode = '22023'; end if;
  if s.status <> 'planned' then raise exception 'session_closed' using errcode = '22023'; end if;
  if p_action not in ('accept', 'reschedule', 'keep', 'cancel') then raise exception 'bad_action' using errcode = '22023'; end if;
  if p_action in ('accept', 'reschedule') then
    if p_starts_at is null then raise exception 'starts_at_required' using errcode = '23502'; end if;
    if p_starts_at < now() then raise exception 'session_in_past' using errcode = '22023'; end if;
    if p_action = 'accept' and not exists (select 1 from jsonb_array_elements(q.options) e
                                           where (e ->> 'date')::date = (p_starts_at at time zone 'Europe/Istanbul')::date) then
      raise exception 'option_mismatch' using errcode = '22023';
    end if;
  end if;
  v_status := case p_action when 'accept' then 'accepted' when 'reschedule' then 'rescheduled' when 'keep' then 'kept' else 'cancelled' end;
  update public.clinic_session_requests
     set status = v_status, answered_by = auth.uid(), answered_at = now(), answer_note = v_note, closed_at = now(),
         new_starts_at = case when p_action in ('accept', 'reschedule') then p_starts_at end
   where id = q.id;
  if p_action in ('accept', 'reschedule') then
    update public.clinic_sessions
       set starts_at = p_starts_at, family_response = case when p_action = 'accept' then 'ok' end, family_note = null,
           family_responded_at = case when p_action = 'accept' then now() end, updated_at = now()
     where id = s.id;
    v_conf := public.session_conflicts(s.clinic_id, s.clinician_id, s.room_id, p_starts_at, s.duration_min, s.id);
    perform public.session_notify_family(s.id, 'session_changed',
      case p_action when 'accept' then 'Önerdiğin saat kabul edildi' else 'Randevu saati değişti' end, public.session_when(p_starts_at));
  elsif p_action = 'keep' then
    perform public.session_notify_family(s.id, 'session_change_kept', 'Randevu saati aynı kaldı', public.session_when(s.starts_at));
  else
    update public.clinic_sessions set status = 'cancelled', cancelled_by = 'clinic', status_at = now(), status_by = auth.uid(),
           cancel_reason = left(v_note, 200), updated_at = now()
     where id = s.id;
    perform public.session_notify_family(s.id, 'session_cancelled', 'Randevu iptal edildi', public.session_when(s.starts_at));
  end if;
  return json_build_object('status', v_status, 'conflicts', v_conf);
end $$;
revoke execute on function public.clinic_session_request_answer(uuid, text, timestamptz, text) from public, anon;
grant execute on function public.clinic_session_request_answer(uuid, text, timestamptz, text) to authenticated;

-- ---------------------------------------------------------------------
-- 4. Aileye seans notu (Moyo Mercek 11)
-- ---------------------------------------------------------------------
create or replace function public.clinic_session_family_note(p_session uuid, p_note text)
returns json language plpgsql security definer set search_path = '' as $$
declare
  s public.clinic_sessions; v text := nullif(btrim(p_note), '');
  v_last timestamptz; v_notify boolean := false;
begin
  select * into s from public.clinic_sessions where id = p_session;
  if s.id is null or not public.clinic_session_visible(p_session) or (s.link_id is not null and not public.clinic_link_mine(s.link_id)) then
    raise exception 'session_not_found' using errcode = 'P0002';
  end if;
  if s.link_id is null or not s.visible_to_family then raise exception 'session_not_visible_to_family' using errcode = '22023'; end if;
  if char_length(v) > 1000 then raise exception 'note_too_long' using errcode = '22001'; end if;
  select note_to_family_notified_at into v_last from public.clinic_session_records where session_id = p_session;
  insert into public.clinic_session_records as t (session_id, clinic_id, author_id, note_to_family, note_to_family_at, updated_at)
  values (p_session, s.clinic_id, auth.uid(), v, case when v is not null then now() end, now())
  on conflict (session_id) do update set note_to_family = excluded.note_to_family, note_to_family_at = excluded.note_to_family_at,
         updated_at = now();
  if v is not null and (v_last is null or v_last < now() - interval '10 minutes') then
    v_notify := true;
    update public.clinic_session_records set note_to_family_notified_at = now() where session_id = p_session;
    perform public.session_notify_family(p_session, 'session_note', 'Seans notu',
      'Uzmanın ' || to_char(s.starts_at at time zone 'Europe/Istanbul', 'DD.MM') || ' seansı için not bıraktı.');
  end if;
  return json_build_object('saved', v is not null, 'notified', v_notify);
end $$;
revoke execute on function public.clinic_session_family_note(uuid, text) from public, anon;
grant execute on function public.clinic_session_family_note(uuid, text) to authenticated;

-- ---------------------------------------------------------------------
-- 5. Aile görünümü: iptal eden, uzmanın notu, son öneri (önceki tanım: migrations/20261123200000_session_fee_family.sql)
-- ---------------------------------------------------------------------
create or replace function public.family_sessions(p_from timestamptz default null, p_to timestamptz default null)
returns json language sql stable security definer set search_path = '' as $$
  select coalesce(json_agg(json_build_object(
      'id', s.id, 'link_id', s.link_id, 'child_id', l.child_id, 'child', public.child_name(l.child_id),
      'clinician', coalesce(m.name, ''), 'clinic', c.name,
      'starts_at', s.starts_at, 'duration_min', s.duration_min, 'kind', s.kind, 'kind_label', public.session_kind_label(s.kind),
      'mode', s.mode, 'room', r.name, 'location', r.location, 'status', s.status, 'cancelled_by', s.cancelled_by,
      'family_response', s.family_response, 'family_note', s.family_note, 'booked_by', s.booked_by,
      'offer_expires_at', s.offer_expires_at, 'series', s.series_id is not null,
      'reminders', (public.clinic_session_settings_row(s.clinic_id)).reminders,
      'fee', s.fee,
      'clinician_note', rec.note_to_family, 'clinician_note_at', rec.note_to_family_at,
      'request', (select json_build_object('id', q.id,
                    'status', case when q.status = 'pending' and q.expires_at <= now() then 'expired' else q.status end,
                    'options', q.options, 'note', q.note, 'created_at', q.created_at, 'expires_at', q.expires_at,
                    'answer_note', q.answer_note, 'answered_at', q.answered_at, 'new_starts_at', q.new_starts_at)
                  from public.clinic_session_requests q where q.session_id = s.id order by q.created_at desc limit 1))
    order by s.starts_at), '[]')
  from public.clinic_sessions s
  join public.clinic_links l on l.id = s.link_id and l.status = 'active' and l.family_id = public.my_family_id()
  join public.clinics c on c.id = s.clinic_id
  left join public.clinicians m on m.id = s.clinician_id
  left join public.clinic_rooms r on r.id = s.room_id
  left join public.clinic_session_records rec on rec.session_id = s.id
  where s.visible_to_family
    and (s.status <> 'offered' or s.offer_expires_at > now())
    and s.starts_at >= coalesce(p_from, now() - interval '60 days')
    and s.starts_at <= coalesce(p_to, now() + interval '180 days')
$$;
revoke execute on function public.family_sessions(timestamptz, timestamptz) from public, anon;
grant execute on function public.family_sessions(timestamptz, timestamptz) to authenticated;

-- ---------------------------------------------------------------------
-- 6. Geçmişe seans yok + iptal edeni yaz + planlı seans notuyla silinir
--    (önceki tanımlar: clinic_session_create / _update migrations/20261123100000_mercek_updates.sql;
--     clinic_session_set_status / _delete migrations/20261105100000_sessions.sql)
-- ---------------------------------------------------------------------
create or replace function public.clinic_session_create(p jsonb)
returns json language plpgsql security definer set search_path = '' as $$
declare
  k uuid := public.my_clinic_id();
  v_link uuid := nullif(p ->> 'link_id', '')::uuid;
  v_clin uuid := coalesce(nullif(p ->> 'clinician_id', '')::uuid, auth.uid());
  v_room uuid := nullif(p ->> 'room_id', '')::uuid;
  v_pkg uuid := nullif(p ->> 'package_id', '')::uuid;
  v_start timestamptz := (p ->> 'starts_at')::timestamptz;
  v_min int := coalesce((p ->> 'duration_min')::int, 45);
  v_rep text := coalesce(p ->> 'repeat', 'none');
  v_count int := least(greatest(coalesce((p ->> 'count')::int, 1), 1), 52);
  v_fee numeric := public.session_fee_of(p);
  v_step interval;
  v_series uuid;
  v_vis boolean := coalesce((p ->> 'visible_to_family')::boolean, false) and v_link is not null;
  v_ids uuid[] := '{}';
  v_conf jsonb := '[]';
  v_id uuid;
  i int;
begin
  if not public.clinician_access() then raise exception 'no_access' using errcode = '42501'; end if;
  if v_start is null then raise exception 'starts_at_required' using errcode = '23502'; end if;
  if v_start < now() - interval '5 minutes' then raise exception 'session_in_past' using errcode = '22023'; end if;
  perform public.session_check_refs(v_link, v_clin, v_room, v_pkg);
  if v_rep = 'none' then v_count := 1; end if;
  v_step := case v_rep when 'biweekly' then interval '14 days' else interval '7 days' end;
  if v_count > 1 then v_series := gen_random_uuid(); end if;
  for i in 0 .. v_count - 1 loop
    v_conf := v_conf || public.session_conflicts(k, v_clin, v_room, v_start + v_step * i, v_min);
    insert into public.clinic_sessions (clinic_id, clinician_id, link_id, title, series_id, starts_at, duration_min, kind, mode, room_id,
                                        visible_to_family, package_id, fee, created_by)
    values (k, v_clin, v_link, nullif(btrim(p ->> 'title'), ''), v_series, v_start + v_step * i, v_min,
            coalesce(p ->> 'kind', 'individual'), coalesce(p ->> 'mode', 'in_person'), v_room, v_vis, v_pkg, v_fee, auth.uid())
    returning id into v_id;
    v_ids := v_ids || v_id;
  end loop;
  if v_vis then
    perform public.session_notify_family(v_ids[1], 'session_scheduled', 'Yeni randevu',
      case when v_count > 1 then v_count || ' seans, ' || public.session_when(v_start) || ' başlayarak '
             || case v_rep when 'biweekly' then 'iki haftada bir' else 'her hafta' end
           else public.session_when(v_start) end);
  end if;
  return json_build_object('ids', to_json(v_ids), 'conflicts', v_conf);
end $$;
revoke execute on function public.clinic_session_create(jsonb) from public, anon;
grant execute on function public.clinic_session_create(jsonb) to authenticated;

create or replace function public.clinic_session_update(p_id uuid, p jsonb, p_scope text default 'one')
returns json language plpgsql security definer set search_path = '' as $$
declare
  s public.clinic_sessions;
  v_delta interval := interval '0';
  v_room uuid; v_clin uuid; v_pkg uuid; v_vis boolean; v_min int;
  v_fee numeric := public.session_fee_of(p);
  v_n int := 0; v_conf jsonb := '[]'; r record;
begin
  select * into s from public.clinic_sessions where id = p_id;
  if s.id is null or not public.clinic_session_visible(p_id) then raise exception 'session_not_found' using errcode = 'P0002'; end if;
  v_room := case when p ? 'room_id' then nullif(p ->> 'room_id', '')::uuid else s.room_id end;
  v_clin := case when p ? 'clinician_id' then coalesce(nullif(p ->> 'clinician_id', '')::uuid, s.clinician_id) else s.clinician_id end;
  v_pkg := case when p ? 'package_id' then nullif(p ->> 'package_id', '')::uuid else s.package_id end;
  v_vis := case when p ? 'visible_to_family' then coalesce((p ->> 'visible_to_family')::boolean, false) and s.link_id is not null
                else s.visible_to_family end;
  v_min := coalesce((p ->> 'duration_min')::int, s.duration_min);
  perform public.session_check_refs(s.link_id, case when v_clin is distinct from s.clinician_id then v_clin end, v_room, v_pkg);
  if p ? 'starts_at' then v_delta := (p ->> 'starts_at')::timestamptz - s.starts_at; end if;
  if v_delta <> interval '0' and s.starts_at + v_delta < now() - interval '5 minutes' then
    raise exception 'session_in_past' using errcode = '22023';
  end if;
  for r in select x.* from public.clinic_sessions x
            where x.id = p_id or (p_scope = 'following' and s.series_id is not null and x.series_id = s.series_id
                                  and x.starts_at > s.starts_at and x.status = 'planned')
            order by x.starts_at loop
    update public.clinic_sessions set
      starts_at = r.starts_at + v_delta, duration_min = v_min,
      kind = coalesce(p ->> 'kind', r.kind), mode = coalesce(p ->> 'mode', r.mode), room_id = v_room, clinician_id = v_clin,
      title = case when p ? 'title' then nullif(btrim(p ->> 'title'), '') else r.title end,
      visible_to_family = v_vis, package_id = v_pkg,
      fee = case when p ? 'fee' then v_fee else r.fee end,
      family_response = case when v_delta <> interval '0' then null else r.family_response end,
      family_note = case when v_delta <> interval '0' then null else r.family_note end,
      updated_at = now()
    where id = r.id;
    v_conf := v_conf || public.session_conflicts(r.clinic_id, v_clin, v_room, r.starts_at + v_delta, v_min, r.id);
    v_n := v_n + 1;
  end loop;
  if v_vis and (v_delta <> interval '0' or (v_vis and not s.visible_to_family)) and s.status = 'planned' then
    perform public.session_notify_family(p_id, case when s.visible_to_family then 'session_changed' else 'session_scheduled' end,
      case when s.visible_to_family then 'Randevu değişti' else 'Yeni randevu' end,
      public.session_when(s.starts_at + v_delta) || case when v_n > 1 then ' (ve sonraki ' || (v_n - 1) || ' seans)' else '' end);
  end if;
  return json_build_object('updated', v_n, 'conflicts', v_conf);
end $$;
revoke execute on function public.clinic_session_update(uuid, jsonb, text) from public, anon;
grant execute on function public.clinic_session_update(uuid, jsonb, text) to authenticated;

create or replace function public.clinic_session_set_status(p_id uuid, p_status text, p_reason text default null, p_waive boolean default false)
returns text language plpgsql security definer set search_path = '' as $$
declare s public.clinic_sessions; v text := p_status; st public.clinic_session_settings;
begin
  select * into s from public.clinic_sessions where id = p_id;
  if s.id is null or not public.clinic_session_visible(p_id) then raise exception 'session_not_found' using errcode = 'P0002'; end if;
  if p_status not in ('planned', 'done', 'no_show', 'cancelled', 'late_cancel', 'postponed') then
    raise exception 'bad_status' using errcode = '22023';
  end if;
  if p_status in ('done', 'no_show') and s.starts_at > now() + interval '30 minutes' then
    raise exception 'session_not_started' using errcode = '22023';
  end if;
  if p_status = 'cancelled' and not p_waive then
    st := public.clinic_session_settings_row(s.clinic_id);
    if now() > s.starts_at - make_interval(hours => st.cancel_hours) then v := 'late_cancel'; end if;
  end if;
  update public.clinic_sessions set status = v, status_at = now(), status_by = auth.uid(),
         cancel_reason = case when v in ('cancelled', 'late_cancel', 'postponed') then nullif(btrim(p_reason), '') else null end,
         cancelled_by = case when v in ('cancelled', 'late_cancel', 'postponed') then 'clinic' end,
         updated_at = now()
   where id = p_id;
  if v in ('cancelled', 'late_cancel', 'postponed') and s.status in ('planned', 'offered') and s.starts_at > now() then
    perform public.session_notify_family(p_id, 'session_cancelled', case v when 'postponed' then 'Randevu ertelendi' else 'Randevu iptal edildi' end,
                                         public.session_when(s.starts_at));
  end if;
  return v;
end $$;
revoke execute on function public.clinic_session_set_status(uuid, text, text, boolean) from public, anon;
grant execute on function public.clinic_session_set_status(uuid, text, text, boolean) to authenticated;

create or replace function public.clinic_session_delete(p_id uuid, p_scope text default 'one')
returns int language plpgsql security definer set search_path = '' as $$
declare s public.clinic_sessions; v_n int;
begin
  select * into s from public.clinic_sessions where id = p_id;
  if s.id is null or not public.clinic_session_visible(p_id) then raise exception 'session_not_found' using errcode = 'P0002'; end if;
  if s.status not in ('planned', 'offered') and exists (select 1 from public.clinic_session_records r where r.session_id = p_id) then
    raise exception 'session_has_record' using errcode = '23503';
  end if;
  if s.visible_to_family and s.status in ('planned', 'offered') and s.starts_at > now() then
    perform public.session_notify_family(p_id, 'session_cancelled', 'Randevu iptal edildi',
      public.session_when(s.starts_at) || case when p_scope = 'following' and s.series_id is not null then ' ve sonraki seanslar' else '' end);
  end if;
  delete from public.clinic_sessions x
   where (x.id = p_id or (p_scope = 'following' and s.series_id is not null and x.series_id = s.series_id
                          and x.starts_at > s.starts_at and x.status = 'planned'))
     and (x.status in ('planned', 'offered') or not exists (select 1 from public.clinic_session_records r where r.session_id = x.id));
  get diagnostics v_n = row_count;
  return v_n;
end $$;
revoke execute on function public.clinic_session_delete(uuid, text) from public, anon;
grant execute on function public.clinic_session_delete(uuid, text) to authenticated;

select public.finite_time_guard_attach();
