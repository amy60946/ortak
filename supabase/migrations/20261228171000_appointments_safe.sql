-- Randevu, bekleme listesi ve rapor dönemi: Astra 6.3 incelemesi (28 Aralık 2026) bulguları. Tekrar çalıştırılabilir. 20261228161000'dan sonra.
-- 1. Saati geçmiş ama "yapıldı" işaretlenmemiş seansın notu, seans silinerek kaybolmaz (gelecekteki planlı seans 1 Aralık kararındaki gibi notuyla silinir).
-- 2. Ailenin önerdiği günün başka bir saati "kabul edildi" sayılmaz: saat değişikliği olarak yazılır, aile yeni saati görür ve yanıtlar.
-- 3. Boş eylem randevuyu iptal etmez (işlem reddedilir).
-- 4. Bekleme listesinde bir öneri alınınca ötekiler kapanır; biri geri çevrilince öteki açık öneri bozulmaz; kayıt silinince önerisi de kapanır;
--    öneri iptal edilir ya da silinirse aile listeye geri döner.
-- 5. Seri düzenlemede yalnız değiştirilen alan sonraki seanslara yazılır; tek tek ayarlanmış oda, süre, uzman ve paket korunur.
-- 6. Öne alınan öneri başladıktan sonra kabul edilemez.
-- 7. Paylaşılan raporun içindeki dönem ile kayıttaki dönem aynı olmalı.

create or replace function public.clinic_session_delete(p_id uuid, p_scope text DEFAULT 'one'::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare s public.clinic_sessions; v_n int;
begin
  -- Kilit sırası her yerde aynı: önce bekleme kaydı, sonra seans (aile aynı anda yanıtlarsa iki işlem birbirini beklemesin)
  perform 1 from public.clinic_waitlist w where w.id = (select x.waitlist_id from public.clinic_sessions x where x.id = p_id) for update;
  select * into s from public.clinic_sessions where id = p_id for update;
  if s.id is null or not public.clinic_session_visible(p_id) then raise exception 'session_not_found' using errcode = 'P0002'; end if;
  if (s.status not in ('planned', 'offered') or s.starts_at <= now()) and exists (select 1 from public.clinic_session_records r where r.session_id = p_id) then
    raise exception 'session_has_record' using errcode = '23503';
  end if;
  if s.visible_to_family and s.status in ('planned', 'offered') and s.starts_at > now() then
    perform public.session_notify_family(p_id, 'session_cancelled', 'Randevu iptal edildi',
      public.session_when(s.starts_at) || case when p_scope = 'following' and s.series_id is not null then ' ve sonraki seanslar' else '' end);
  end if;
  delete from public.clinic_sessions x
   where (x.id = p_id or (p_scope = 'following' and s.series_id is not null and x.series_id = s.series_id
                          and x.starts_at > s.starts_at and x.status = 'planned'))
     and ((x.status in ('planned', 'offered') and x.starts_at > now()) or not exists (select 1 from public.clinic_session_records r where r.session_id = x.id));
  get diagnostics v_n = row_count;
  return v_n;
end $function$;

create or replace function public.clinic_session_request_answer(p_request uuid, p_action text, p_starts_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_note text DEFAULT NULL::text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  q public.clinic_session_requests; s public.clinic_sessions;
  v_note text := left(nullif(btrim(p_note), ''), 300); v_status text; v_conf jsonb := '[]'; v_opt jsonb; v_t time;
begin
  select * into q from public.clinic_session_requests where id = p_request;
  if q.id is null or not public.clinic_session_visible(q.session_id) then raise exception 'request_not_found' using errcode = 'P0002'; end if;
  select * into s from public.clinic_sessions where id = q.session_id for update;
  select * into q from public.clinic_session_requests where id = p_request for update;
  if q.status <> 'pending' then raise exception 'request_not_pending' using errcode = '22023'; end if;
  if q.expires_at <= now() then raise exception 'request_expired' using errcode = '22023'; end if;
  if s.status <> 'planned' then raise exception 'session_closed' using errcode = '22023'; end if;
  if p_action is null or p_action not in ('accept', 'reschedule', 'keep', 'cancel') then raise exception 'bad_action' using errcode = '22023'; end if;
  if p_action in ('accept', 'reschedule') then
    if p_starts_at is null then raise exception 'starts_at_required' using errcode = '23502'; end if;
    if p_starts_at < now() then raise exception 'session_in_past' using errcode = '22023'; end if;
    if p_action = 'accept' then
      select e into v_opt from jsonb_array_elements(q.options) e
       where (e ->> 'date')::date = (p_starts_at at time zone 'Europe/Istanbul')::date limit 1;
      if v_opt is null then raise exception 'option_mismatch' using errcode = '22023'; end if;
      -- Aynı gün, başka saat: ailenin önerisi değil. Günün bölümü istenmişse o bölümün içindeki her saat uyar.
      v_t := (p_starts_at at time zone 'Europe/Istanbul')::time;
      if not coalesce(case when v_opt ->> 'time' is not null then to_char(v_t, 'HH24:MI') = v_opt ->> 'time'
                           when v_opt ->> 'part' = 'morning' then v_t < '12:00'
                           when v_opt ->> 'part' = 'afternoon' then v_t >= '12:00' and v_t < '18:00'
                           when v_opt ->> 'part' = 'evening' then v_t >= '17:00' end, false) then
        p_action := 'reschedule';
      end if;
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
  elsif p_action = 'cancel' then
    update public.clinic_sessions set status = 'cancelled', cancelled_by = 'clinic', status_at = now(), status_by = auth.uid(),
           cancel_reason = left(v_note, 200), updated_at = now()
     where id = s.id;
    perform public.session_notify_family(s.id, 'session_cancelled', 'Randevu iptal edildi', public.session_when(s.starts_at));
  end if;
  return json_build_object('status', v_status, 'conflicts', v_conf);
end $function$;

create or replace function public.clinic_waitlist_offer(p_waitlist uuid, p_starts_at timestamp with time zone, p_duration integer DEFAULT 45, p_room uuid DEFAULT NULL::uuid, p_hours integer DEFAULT 24)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare w public.clinic_waitlist; v uuid; v_clin uuid;
begin
  select * into w from public.clinic_waitlist where id = p_waitlist and status in ('waiting', 'offered') for update;
  if w.id is null or not public.clinic_link_mine(w.link_id) then raise exception 'waitlist_not_found' using errcode = 'P0002'; end if;
  if p_starts_at <= now() then raise exception 'offer_in_past' using errcode = '22023'; end if;
  v_clin := coalesce((select m.clinician_id from public.clinic_members m   -- kaydı açan uzman ekipten ayrıldıysa öneriyi yapan uzman
                       where m.clinic_id = w.clinic_id and m.clinician_id = w.clinician_id and m.status = 'active'), auth.uid());
  perform public.session_check_refs(w.link_id, null, p_room, null);
  insert into public.clinic_sessions (clinic_id, clinician_id, link_id, starts_at, duration_min, room_id, status, visible_to_family,
                                      waitlist_id, offer_expires_at, created_by)
  values (w.clinic_id, v_clin, w.link_id, p_starts_at, coalesce(p_duration, 45), p_room, 'offered', true, w.id,
          least(now() + make_interval(hours => greatest(coalesce(p_hours, 24), 1)), p_starts_at), auth.uid())
  returning id into v;
  update public.clinic_waitlist set status = 'offered', updated_at = now() where id = w.id;
  perform public.session_notify_family(v, 'session_offer', 'Boşalan saat önerisi',
    public.session_when(p_starts_at) || ' · yanıtlamak için Moyo › Uzmanım');
  return v;
end $function$;

create or replace function public.clinic_waitlist_save(p_link uuid, p_note text DEFAULT NULL::text, p_remove boolean DEFAULT false)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare v uuid; r record;
begin
  if not public.clinic_link_mine(p_link) then raise exception 'link_not_visible' using errcode = '42501'; end if;
  if p_remove then
    update public.clinic_waitlist set status = 'removed', updated_at = now() where link_id = p_link and status in ('waiting', 'offered')
    returning id into v;
    for r in update public.clinic_sessions set status = 'cancelled', status_at = now(), status_by = auth.uid(), cancelled_by = 'clinic',
                    cancel_reason = 'Bekleme listesinden çıkarıldı', updated_at = now()
              where waitlist_id = v and status = 'offered' returning id, starts_at, offer_expires_at loop
      if r.offer_expires_at > now() then
        perform public.session_notify_family(r.id, 'session_cancelled', 'Saat önerisi geri alındı', public.session_when(r.starts_at));
      end if;
    end loop;
    return v;
  end if;
  select id into v from public.clinic_waitlist where link_id = p_link and status in ('waiting', 'offered');
  if v is null then
    insert into public.clinic_waitlist (clinic_id, link_id, clinician_id, note, created_by)
    values (public.my_clinic_id(), p_link, (select clinician_id from public.clinic_links where id = p_link), nullif(btrim(p_note), ''), auth.uid())
    returning id into v;
  else
    update public.clinic_waitlist set note = nullif(btrim(p_note), ''), updated_at = now() where id = v;
  end if;
  return v;
end $function$;

create or replace function public.family_offer_respond(p_id uuid, p_accept boolean)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare s public.clinic_sessions; v text; w text;
begin
  -- Önce bekleme kaydı kilitlenir: aynı kaydın iki önerisine aynı anda gelen yanıtlar sıraya girer
  select l.status into w from public.clinic_waitlist l where l.id = (select waitlist_id from public.clinic_sessions where id = p_id) for update;
  select x.* into s from public.clinic_sessions x
    join public.clinic_links l on l.id = x.link_id and l.status = 'active' and l.family_id = public.my_family_id()
   where x.id = p_id and x.status = 'offered' for update of x;
  if s.id is null then raise exception 'offer_not_found' using errcode = 'P0002'; end if;
  -- Kilit beklerken geçen süre de sayılır (now() işlemin başındaki saattir)
  if s.offer_expires_at <= clock_timestamp() or s.starts_at <= clock_timestamp() or (s.waitlist_id is not null and w is distinct from 'offered') then raise exception 'offer_expired' using errcode = '22023'; end if;
  v := case when p_accept then 'planned' else 'cancelled' end;
  update public.clinic_sessions set status = v, status_at = now(), status_by = auth.uid(), offer_expires_at = null,
         family_response = case when p_accept then 'ok' end, family_responded_at = now(),
         cancel_reason = case when p_accept then null else 'Aile teklifi kabul etmedi' end, updated_at = now()
   where id = p_id;
  perform public.session_notify_clinician(p_id, 'session_offer_answered',
    case when p_accept then 'Aile boşalan saati aldı' else 'Aile boşalan saati almadı' end, public.session_when(s.starts_at));
  return v;
end $function$;

create or replace function public.clinic_sessions_waitlist_sync() returns trigger language plpgsql security definer set search_path = '' as $$
declare w uuid := old.waitlist_id;
begin
  if tg_op = 'UPDATE' and new.status = 'planned' then
    -- Öneri alındı: aynı kaydın öteki açık önerileri kapanır
    update public.clinic_waitlist set status = 'booked', updated_at = now() where id = w and status = 'offered';
    update public.clinic_sessions set status = 'cancelled', status_at = now(), cancel_reason = 'Aile başka saati aldı', offer_expires_at = null, updated_at = now()
     where waitlist_id = w and status = 'offered' and id <> new.id;
  else
    -- Öneri geri çevrildi, iptal edildi ya da silindi: başka açık öneri yoksa aile listeye döner
    update public.clinic_waitlist set status = 'waiting', updated_at = now()
     where id = w and status = 'offered'
       and not exists (select 1 from public.clinic_sessions x where x.waitlist_id = w and x.status = 'offered' and x.offer_expires_at > now()
                                                                and x.id <> old.id);
  end if;
  return null;
end
$$;
revoke execute on function public.clinic_sessions_waitlist_sync() from public, anon, authenticated;
drop trigger if exists clinic_sessions_waitlist_sync on public.clinic_sessions;
create trigger clinic_sessions_waitlist_sync after update of status or delete on public.clinic_sessions for each row when (old.status = 'offered' and old.waitlist_id is not null) execute function public.clinic_sessions_waitlist_sync();

create or replace function public.clinic_session_update(p_id uuid, p jsonb, p_scope text DEFAULT 'one'::text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  s public.clinic_sessions;
  v_delta interval := interval '0';
  v_room uuid; v_clin uuid; v_pkg uuid; v_vis boolean; v_min int;
  v_fee numeric := public.session_fee_of(p);
  v_n int := 0; v_conf jsonb := '[]'; r record;
begin
  select * into s from public.clinic_sessions where id = p_id for update;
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
  -- Sonraki seanslarda yalnız gönderilen alan değişir; gönderilmeyen alan her seansın kendi değeridir
  for r in select x.* from public.clinic_sessions x
            where x.id = p_id or (p_scope = 'following' and s.series_id is not null and x.series_id = s.series_id
                                  and x.starts_at > s.starts_at and x.status = 'planned')
            order by x.starts_at for update loop
    update public.clinic_sessions set
      starts_at = r.starts_at + v_delta, duration_min = case when p ? 'duration_min' then v_min else r.duration_min end,
      kind = coalesce(p ->> 'kind', r.kind), mode = coalesce(p ->> 'mode', r.mode), room_id = case when p ? 'room_id' then v_room else r.room_id end,
      clinician_id = case when p ? 'clinician_id' then v_clin else r.clinician_id end,
      title = case when p ? 'title' then nullif(btrim(p ->> 'title'), '') else r.title end,
      visible_to_family = case when p ? 'visible_to_family' then v_vis else r.visible_to_family end,
      package_id = case when p ? 'package_id' then v_pkg else r.package_id end,
      offer_expires_at = case when r.status = 'offered' then least(r.offer_expires_at, r.starts_at + v_delta) else r.offer_expires_at end,
      fee = case when p ? 'fee' then v_fee else r.fee end,
      family_response = case when v_delta <> interval '0' then null else r.family_response end,
      family_note = case when v_delta <> interval '0' then null else r.family_note end,
      updated_at = now()
    where id = r.id;
    v_conf := v_conf || public.session_conflicts(r.clinic_id, case when p ? 'clinician_id' then v_clin else r.clinician_id end,
                         case when p ? 'room_id' then v_room else r.room_id end, r.starts_at + v_delta,
                         case when p ? 'duration_min' then v_min else r.duration_min end, r.id);
    v_n := v_n + 1;
  end loop;
  if v_vis and (v_delta <> interval '0' or (v_vis and not s.visible_to_family)) and s.status = 'planned' then
    perform public.session_notify_family(p_id, case when s.visible_to_family then 'session_changed' else 'session_scheduled' end,
      case when s.visible_to_family then 'Randevu değişti' else 'Yeni randevu' end,
      public.session_when(s.starts_at + v_delta) || case when v_n > 1 then ' (ve sonraki ' || (v_n - 1) || ' seans)' else '' end);
  end if;
  return json_build_object('updated', v_n, 'conflicts', v_conf);
end $function$;

create or replace function public.clinic_report_share(p_link uuid, p_title text, p_period_start date, p_period_end date, p_content jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  l public.clinic_links%rowtype;
  v_name text;
  v_title text := btrim(coalesce(p_title, ''));
  v_id uuid;
begin
  if not public.clinician_access() then
    raise exception 'Üyelik etkin değil' using errcode = 'P0402', hint = 'no_access';
  end if;
  if p_link is null or not public.clinic_link_mine(p_link) then
    raise exception 'Bu aileyle paylaşım açık değil' using errcode = '42501', hint = 'link_not_visible';
  end if;
  if char_length(v_title) not between 1 and 120 then
    raise exception 'Rapor başlığı 1–120 karakter olmalı' using errcode = '22023', hint = 'title_invalid';
  end if;
  if (p_period_start is null) <> (p_period_end is null) or p_period_start > p_period_end then
    raise exception 'Rapor dönemi geçersiz' using errcode = '22023', hint = 'period_invalid';
  end if;
  perform public.report_content_check(p_content);
  if p_content ? 'period' and p_period_start is not null
     and (p_content -> 'period' ->> 'start' <> to_char(p_period_start, 'YYYY-MM-DD') or p_content -> 'period' ->> 'end' <> to_char(p_period_end, 'YYYY-MM-DD')) then
    raise exception 'Rapor dönemi içeriktekiyle aynı değil' using errcode = '22023', hint = 'period_invalid';
  end if;
  select * into l from public.clinic_links where id = p_link;
  perform pg_advisory_xact_lock(hashtextextended('report_share:' || p_link::text, 0));
  if (select count(*) from public.clinic_shared_reports
       where link_id = p_link and created_at > now() - interval '24 hours') >= 20 then
    raise exception 'Bu aileye son 24 saatte 20 rapor gönderdin; biraz sonra yeniden dene'
      using errcode = 'P0001', hint = 'too_many_reports';
  end if;
  select left(concat_ws(', ', nullif(btrim(c.name), ''), nullif(btrim(c.title), '')), 120) into v_name
    from public.clinicians c where c.id = auth.uid();
  insert into public.clinic_shared_reports (link_id, clinic_id, family_id, child_id, sent_by, clinician_name, title,
                                            period_start, period_end, content)
  values (l.id, l.clinic_id, l.family_id, l.child_id, auth.uid(), coalesce(v_name, ''), v_title, p_period_start, p_period_end, p_content)
  returning id into v_id;
  perform public.notify_parents(l.family_id, 'report_shared', 'Uzmanınızdan yeni rapor',
    'Uzmanınız bir rapor paylaştı. Moyo''da açabilirsiniz.', jsonb_build_object('report_id', v_id, 'link_id', l.id), l.child_id);
  return v_id;
end $function$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
