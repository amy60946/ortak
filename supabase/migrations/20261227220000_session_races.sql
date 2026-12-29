-- Seans ve randevu: aynı anda gelen iki isteğin birbirini ezmemesi (27 Aralık 2026 derin inceleme).
-- Yalnız var olan işlevlerin gövdesine kilit eklenir; imza, tablo ve yetki aynı kalır. Tekrar çalıştırılabilir. Test: test_session_races.sql.

-- 1. Boş saatten randevu: aynı uzmanın saatleri sırayla alınır; iki aile aynı saati, bir aile sınırdan çok randevuyu alamaz
create or replace function public.family_book_slot(p_link_id uuid, p_starts_at timestamptz)
returns uuid language plpgsql security definer set search_path = '' as $$
declare l record; st public.clinic_session_settings; v uuid; v_room uuid;
begin
  if not public.family_link_active(p_link_id) then raise exception 'link_not_active' using errcode = '42501'; end if;
  select * into l from public.clinic_links where id = p_link_id;
  perform pg_advisory_xact_lock(hashtextextended('slot:' || l.clinic_id::text, 0));
  -- sıra beklerken klinik aileyi başka uzmana geçirmiş ya da paylaşım bitmiş olabilir: denetlenen ve yazılan uzman aynı olmalı
  select * into l from public.clinic_links where id = p_link_id and status = 'active' for share;
  if not found then raise exception 'link_not_active' using errcode = '42501'; end if;
  if not exists (select 1 from json_array_elements(public.family_booking_slots(p_link_id)) e
                 where (e ->> 'starts_at')::timestamptz = p_starts_at) then
    raise exception 'slot_not_available' using errcode = '22023';
  end if;
  if (select count(*) from public.clinic_sessions where link_id = p_link_id and booked_by = 'family' and status = 'planned'
        and starts_at > now()) >= 2 then
    raise exception 'too_many_bookings' using errcode = '22023';
  end if;
  st := public.clinic_session_settings_row(l.clinic_id);
  select a.room_id into v_room from public.clinic_availability a
   where a.clinician_id = coalesce(l.clinician_id, (select clinician_id from public.clinic_members where clinic_id = l.clinic_id and role = 'owner' and status = 'active' order by joined_at limit 1))
     and a.bookable and a.weekday = extract(isodow from (p_starts_at at time zone 'Europe/Istanbul'))
     and (p_starts_at at time zone 'Europe/Istanbul')::time >= a.start_time and (p_starts_at at time zone 'Europe/Istanbul')::time < a.end_time
   limit 1;
  insert into public.clinic_sessions (clinic_id, clinician_id, link_id, starts_at, duration_min, room_id, status, visible_to_family,
                                      booked_by, family_response, family_responded_at, created_by)
  values (l.clinic_id, coalesce(l.clinician_id, (select clinician_id from public.clinic_members where clinic_id = l.clinic_id and role = 'owner' and status = 'active' order by joined_at limit 1)),
          p_link_id, p_starts_at, st.slot_minutes, v_room, 'planned', true, 'family', 'ok', now(), auth.uid())
  returning id into v;
  perform public.session_notify_clinician(v, 'session_booked', 'Aile randevu aldı', public.session_when(p_starts_at));
  return v;
end $$;

-- 2. Boşalan saat teklifine yanıt: ikinci yanıt birincisini ezemez
create or replace function public.family_offer_respond(p_id uuid, p_accept boolean)
returns text language plpgsql security definer set search_path = '' as $$
declare s public.clinic_sessions; v text;
begin
  select x.* into s from public.clinic_sessions x
    join public.clinic_links l on l.id = x.link_id and l.status = 'active' and l.family_id = public.my_family_id()
   where x.id = p_id and x.status = 'offered' for update of x;
  if s.id is null then raise exception 'offer_not_found' using errcode = 'P0002'; end if;
  if s.offer_expires_at <= now() then raise exception 'offer_expired' using errcode = '22023'; end if;
  v := case when p_accept then 'planned' else 'cancelled' end;
  update public.clinic_sessions set status = v, status_at = now(), status_by = auth.uid(), offer_expires_at = null,
         family_response = case when p_accept then 'ok' end, family_responded_at = now(),
         cancel_reason = case when p_accept then null else 'Aile teklifi kabul etmedi' end, updated_at = now()
   where id = p_id;
  update public.clinic_waitlist set status = case when p_accept then 'booked' else 'waiting' end, updated_at = now() where id = s.waitlist_id;
  perform public.session_notify_clinician(p_id, 'session_offer_answered',
    case when p_accept then 'Aile boşalan saati aldı' else 'Aile boşalan saati almadı' end, public.session_when(s.starts_at));
  return v;
end $$;

-- 3. Aile iptali: seansın son hâli kilitlenerek okunur
create or replace function public.family_session_cancel(p_id uuid, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare s public.clinic_sessions; v_note text := left(nullif(btrim(p_note), ''), 300);
begin
  select x.* into s from public.clinic_sessions x
    join public.clinic_links l on l.id = x.link_id and l.status = 'active' and l.family_id = public.my_family_id()
   where x.id = p_id and x.visible_to_family for update of x;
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

-- 4. Ailenin "gelemiyorum" yanıtı: seansın son hâli kilitlenerek okunur
create or replace function public.family_session_respond(p_id uuid, p_response text, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare s public.clinic_sessions;
begin
  select x.* into s from public.clinic_sessions x
    join public.clinic_links l on l.id = x.link_id and l.status = 'active' and l.family_id = public.my_family_id()
   where x.id = p_id and x.visible_to_family for update of x;
  if s.id is null then raise exception 'session_not_found' using errcode = 'P0002'; end if;
  if s.status <> 'planned' or s.starts_at <= now() then raise exception 'session_closed' using errcode = '22023'; end if;
  if p_response not in ('ok', 'unavailable') then raise exception 'bad_response' using errcode = '22023'; end if;
  update public.clinic_sessions set family_response = p_response, family_note = left(nullif(btrim(p_note), ''), 300),
         family_responded_at = now(), updated_at = now() where id = p_id;
  if p_response = 'unavailable' then
    perform public.session_notify_clinician(p_id, 'session_family_response', 'Aile seansa gelemiyor',
      public.session_when(s.starts_at) || coalesce(' · ' || left(nullif(btrim(p_note), ''), 120), ''));
  end if;
end $$;

-- 5. Ailenin saat değişikliği isteği: seansın son hâli kilitlenerek okunur
create or replace function public.family_session_change_request(p_id uuid, p_options jsonb, p_note text default null)
returns json language plpgsql security definer set search_path = '' as $$
declare s public.clinic_sessions; v_opts jsonb; v_id uuid; v_exp timestamptz; v_note text := left(nullif(btrim(p_note), ''), 300);
begin
  select x.* into s from public.clinic_sessions x
    join public.clinic_links l on l.id = x.link_id and l.status = 'active' and l.family_id = public.my_family_id()
   where x.id = p_id and x.visible_to_family for update of x;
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

-- 6. Uzmanın durum değişikliği: seansın son hâli kilitlenerek okunur
create or replace function public.clinic_session_set_status(p_id uuid, p_status text, p_reason text default null, p_waive boolean default false)
returns text language plpgsql security definer set search_path = '' as $$
declare s public.clinic_sessions; v text := p_status; st public.clinic_session_settings;
begin
  select * into s from public.clinic_sessions where id = p_id for update;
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

-- 7. Uzmanın istek yanıtı: önce seans, sonra istek kilitlenir (öteki işlevlerle aynı sıra)
create or replace function public.clinic_session_request_answer(p_request uuid, p_action text, p_starts_at timestamptz default null,
                                                                p_note text default null)
returns json language plpgsql security definer set search_path = '' as $$
declare
  q public.clinic_session_requests; s public.clinic_sessions;
  v_note text := left(nullif(btrim(p_note), ''), 300); v_status text; v_conf jsonb := '[]';
begin
  select * into q from public.clinic_session_requests where id = p_request;
  if q.id is null or not public.clinic_session_visible(q.session_id) then raise exception 'request_not_found' using errcode = 'P0002'; end if;
  select * into s from public.clinic_sessions where id = q.session_id for update;
  select * into q from public.clinic_session_requests where id = p_request for update;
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

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
