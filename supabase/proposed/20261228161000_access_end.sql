-- Paylaşım, ekip ya da cihaz bağı bitince eski bilgiler kalmasın: Astra 6.3 incelemesi (28 Aralık 2026) bulguları. Tekrar çalıştırılabilir.
-- 1. Erişim bitince (paylaşım durdu, uzman ekipten çıktı, sorumlu değişti, ebeveyn başka aileye geçti, cihaz çocuktan ayrıldı) o kişiye daha
--    önce gitmiş, o çocuğu ya da aileyi anlatan bildirimler silinir; sırada bekleyen telefon bildirimi de gönderilmez.
-- 2. Paylaşımı biten ailenin iptal olmuş randevusu yeniden açılamaz. (Seans geçmişi ve uzmanın kendi notları sözleşmedeki gibi klinikte kalır.)
-- 3. Uzmanı kalmamış randevunun haberi bütün ekibe değil, o danışanı görebilenlere (yoksa klinik sahibine) gider; tek kişilik pakete düşen
--    kliniğin öteki üyelerine danışan bildirimi gitmez.
-- 4. Ekipten çıkan uzmanın eski ekip isteği kapanır, sonradan kabul edilemez.
-- 5. Aile randevusunda yalnız o kliniğin saatleri ve odaları görünür (uzman iki klinikte çalışıyorsa).
-- 6. Rutin onayında kaydın kimliği, çocuğu ve günü doğrudan yazmayla değişmez; "kim onayladı" her zaman yazan kişidir. Coin geri alma böylece bozulmaz.
-- 7. Çocuk yalnız kendi coin bakiyesini okur. Başka ailenin fotoğraf yolu profil resmi yapılamaz ve o dosyanın silinmesini engellemez.

-- Kliniğin, artık erişimi olmayan kişilere gitmiş çocuk bildirimleri. "Paylaşım durduruldu" haberi kalır.
create or replace function public.clinic_notices_prune(p_clinic uuid, p_child uuid) returns void
language sql security definer set search_path = '' as $$
  delete from public.notifications n
   where n.app = 'clinic' and n.kind <> 'clinic_revoked' and n.data ->> 'clinic_id' = p_clinic::text
     and n.user_id in (select m.clinician_id from public.clinic_members m where m.clinic_id = p_clinic)
     and (n.child_id = p_child or n.data ->> 'child_id' = p_child::text
          or n.data -> 'items' @> jsonb_build_array(jsonb_build_object('child_id', p_child))
          or n.data -> 'links' @> jsonb_build_array(jsonb_build_object('child_id', p_child)))
     and not exists (
       select 1 from public.clinic_links l
         join public.clinic_members m on m.clinic_id = l.clinic_id and m.clinician_id = n.user_id and m.status = 'active'
        where l.clinic_id = p_clinic and l.child_id = p_child and l.status = 'active'
          and (m.role = 'owner' or l.clinician_id = m.clinician_id
               or exists (select 1 from public.clinic_link_access a where a.link_id = l.id and a.clinician_id = m.clinician_id)));
$$;
revoke execute on function public.clinic_notices_prune(uuid, uuid) from public, anon, authenticated;

create or replace function public.clinic_links_prune_notices() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if (old.status = 'active' and new.status <> 'active') or new.clinician_id is distinct from old.clinician_id then
    perform public.clinic_notices_prune(new.clinic_id, new.child_id);
  end if;
  return null;
end
$$;
revoke execute on function public.clinic_links_prune_notices() from public, anon, authenticated;
drop trigger if exists clinic_links_prune_notices on public.clinic_links;
create trigger clinic_links_prune_notices after update of status, clinician_id on public.clinic_links for each row execute function public.clinic_links_prune_notices();

create or replace function public.clinic_link_access_prune_notices() returns trigger language plpgsql security definer set search_path = '' as $$
declare c uuid;
begin
  select l.child_id into c from public.clinic_links l where l.id = old.link_id;
  if c is not null then perform public.clinic_notices_prune(old.clinic_id, c); end if;
  return null;
end
$$;
revoke execute on function public.clinic_link_access_prune_notices() from public, anon, authenticated;
drop trigger if exists clinic_link_access_prune_notices on public.clinic_link_access;
create trigger clinic_link_access_prune_notices after delete on public.clinic_link_access for each row execute function public.clinic_link_access_prune_notices();

create or replace function public.clinic_members_close() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  -- Üyelik başladı ya da bitti: bekleyen eski istek kapanır (kabul akışı kendi isteğini hemen ardından "accepted" yazar)
  update public.clinic_member_requests set status = 'cancelled', decided_at = now()
   where clinic_id = new.clinic_id and clinician_id = new.clinician_id and status = 'pending';
  if new.status <> 'active' then
    delete from public.notifications n
     where n.user_id = new.clinician_id and n.app = 'clinic' and n.data ->> 'clinic_id' = new.clinic_id::text
       and n.kind not in ('clinic_revoked', 'team_removed', 'team_left')
       and (n.child_id is not null or n.data ?| array['child_id', 'link_id', 'session_id', 'items', 'links']);
  end if;
  return null;
end
$$;
revoke execute on function public.clinic_members_close() from public, anon, authenticated;
drop trigger if exists clinic_members_close on public.clinic_members;
create trigger clinic_members_close after insert or update of status on public.clinic_members for each row execute function public.clinic_members_close();

create or replace function public.children_prune_device_notices() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.user_id is not null and new.user_id is distinct from old.user_id then
    delete from public.notifications n where n.user_id = old.user_id and n.app = 'child' and n.child_id = new.id;
  end if;
  return null;
end
$$;
revoke execute on function public.children_prune_device_notices() from public, anon, authenticated;
drop trigger if exists children_prune_device_notices on public.children;
create trigger children_prune_device_notices after update of user_id on public.children for each row execute function public.children_prune_device_notices();

create or replace function public.profiles_prune_family_notices() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.family_id is not null and new.family_id is distinct from old.family_id then
    delete from public.notifications n where n.user_id = new.id and n.app = 'parent' and n.family_id = old.family_id;
  end if;
  return null;
end
$$;
revoke execute on function public.profiles_prune_family_notices() from public, anon, authenticated;
drop trigger if exists profiles_prune_family_notices on public.profiles;
create trigger profiles_prune_family_notices after update of family_id on public.profiles for each row execute function public.profiles_prune_family_notices();

create or replace function public.clinic_session_set_status(p_id uuid, p_status text, p_reason text DEFAULT NULL::text, p_waive boolean DEFAULT false)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare s public.clinic_sessions; v text := p_status; st public.clinic_session_settings;
begin
  perform 1 from public.clinic_waitlist w where w.id = (select x.waitlist_id from public.clinic_sessions x where x.id = p_id) for update;   -- kilit sırası: önce bekleme kaydı
  select * into s from public.clinic_sessions where id = p_id for update;
  if s.id is null or not public.clinic_session_visible(p_id) then raise exception 'session_not_found' using errcode = 'P0002'; end if;
  if p_status not in ('planned', 'done', 'no_show', 'cancelled', 'late_cancel', 'postponed') then
    raise exception 'bad_status' using errcode = '22023';
  end if;
  if p_status = 'planned' and s.status <> 'planned' and s.link_id is not null and not public.clinic_link_mine(s.link_id) then
    raise exception 'link_not_visible' using errcode = '42501';   -- paylaşımı biten ailenin randevusu yeniden açılmaz
  end if;
  -- Aynı bekleme kaydının başka bir saati alındıysa kapanan öneri yeniden açılmaz: aileye iki randevu yazılırdı
  if p_status = 'planned' and s.status <> 'planned' and s.waitlist_id is not null and exists (
       select 1 from public.clinic_sessions x where x.waitlist_id = s.waitlist_id and x.id <> s.id and x.status = 'planned') then
    raise exception 'session_closed' using errcode = '22023';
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
end $function$;

create or replace function public.notify_clinic(p_clinic uuid, p_clinician uuid, p_kind text, p_title text, p_body text, p_data jsonb DEFAULT '{}'::jsonb, p_child uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare r record;
begin
  for r in select m.clinician_id as id from public.clinic_members m
            where m.clinic_id = p_clinic and m.status = 'active' and (m.clinician_id = p_clinician or (p_clinician is null and m.role = 'owner')) loop
    perform public.notify(r.id, 'clinic', p_kind, p_title, p_body,
                          coalesce(p_data, '{}'::jsonb) || jsonb_build_object('clinic_id', p_clinic), null, p_child);
  end loop;
end $function$;

create or replace function public.session_notify_clinician(p_session uuid, p_kind text, p_title text, p_body text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare s record; who uuid[]; u uuid;
begin
  select x.clinic_id, x.clinician_id, x.link_id, l.child_id into s
    from public.clinic_sessions x left join public.clinic_links l on l.id = x.link_id where x.id = p_session;
  if s.clinic_id is null then return; end if;
  -- Seansın uzmanı, danışanı hâlâ görebiliyorsa; ekipten çıktıysa, sorumlu değiştiyse ya da atanmadıysa danışanı görebilenler;
  -- seans bir danışana bağlı değilse klinik sahibi
  who := array(select m.clinician_id from public.clinic_members m
                where m.clinic_id = s.clinic_id and m.status = 'active' and m.clinician_id = s.clinician_id
                  and (s.link_id is null or m.role = 'owner' or m.clinician_id in (select * from public.clinic_link_recipients(s.link_id))));
  if who = '{}' and s.link_id is not null then who := array(select * from public.clinic_link_recipients(s.link_id)); end if;
  if who = '{}' then who := array[null::uuid]; end if;
  foreach u in array who loop
    perform public.notify_clinic(s.clinic_id, u, p_kind,
      p_title || coalesce(': ' || public.child_name(s.child_id), ''), p_body,
      jsonb_build_object('session_id', p_session, 'link_id', s.link_id), s.child_id);
  end loop;
end $function$;

create or replace function public.clinic_link_recipients(p_link_id uuid)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 set search_path = ''
AS $function$
  with l as (select * from public.clinic_links where id = p_link_id and public.clinic_link_unlocked(p_link_id)),
  act as (select m.clinician_id, m.role from l join public.clinic_members m on m.clinic_id = l.clinic_id and m.status = 'active'
            join public.clinics c on c.id = l.clinic_id where m.role = 'owner' or c.seat_limit > 1),
  r as (
    select a.clinician_id as id from l join act a on a.clinician_id = l.clinician_id
    union
    select x.clinician_id from public.clinic_link_access x join act a on a.clinician_id = x.clinician_id where x.link_id = p_link_id
  )
  select id from r
  union
  select a.clinician_id from act a where a.role = 'owner' and not exists (select 1 from r)
$function$;

create or replace function public.family_booking_slots(p_link_id uuid)
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 set search_path = ''
AS $function$
declare l record; st public.clinic_session_settings; v_clin uuid; v json;
begin
  if not public.family_link_active(p_link_id) then return '[]'; end if;
  select * into l from public.clinic_links where id = p_link_id;
  st := public.clinic_session_settings_row(l.clinic_id);
  if not st.booking_enabled then return '[]'; end if;
  v_clin := coalesce(l.clinician_id, (select clinician_id from public.clinic_members where clinic_id = l.clinic_id and role = 'owner' and status = 'active' order by joined_at limit 1));
  with days as (
    select d::date as day from generate_series((now() at time zone 'Europe/Istanbul')::date,
                                               (now() at time zone 'Europe/Istanbul')::date + st.booking_horizon_days, interval '1 day') d
  ), slots as (
    select ((dd.day + a.start_time + make_interval(mins => st.slot_minutes * g)) at time zone 'Europe/Istanbul') as starts_at, a.room_id
    from days dd
    join public.clinic_availability a on a.clinic_id = l.clinic_id and a.clinician_id = v_clin and a.bookable and a.weekday = extract(isodow from dd.day)
    cross join lateral generate_series(0, greatest(0, (extract(epoch from (a.end_time - a.start_time)) / 60)::int / st.slot_minutes - 1)) g
    where a.start_time + make_interval(mins => st.slot_minutes * (g + 1)) <= a.end_time
  )
  select coalesce(json_agg(json_build_object('starts_at', x.starts_at, 'duration_min', st.slot_minutes) order by x.starts_at), '[]') into v
  from (select distinct on (s.starts_at) s.starts_at from slots s
        where s.starts_at > now() + make_interval(hours => st.booking_notice_hours)
          and not exists (select 1 from public.clinic_sessions x
                          where x.clinic_id = l.clinic_id and x.status in ('planned', 'offered')
                            and (x.clinician_id = v_clin or (s.room_id is not null and x.room_id = s.room_id))
                            and x.starts_at < s.starts_at + make_interval(mins => st.slot_minutes)
                            and s.starts_at < x.starts_at + make_interval(mins => x.duration_min))
        order by s.starts_at limit 60) x;
  return v;
end $function$;

create or replace function public.family_book_slot(p_link_id uuid, p_starts_at timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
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
   where a.clinic_id = l.clinic_id and a.clinician_id = coalesce(l.clinician_id, (select clinician_id from public.clinic_members where clinic_id = l.clinic_id and role = 'owner' and status = 'active' order by joined_at limit 1))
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
end $function$;

-- Doğrudan yazma (uygulamanın yedek yolu ve eski sürümler): işlevlerden gelen yazma etkilenmez (current_user orada tablo sahibidir)
create or replace function public.completions_direct_guard() returns trigger language plpgsql set search_path = '' as $$
begin
  if current_user not in ('authenticated', 'anon') then return new; end if;
  if tg_op = 'UPDATE' then
    new.id := old.id; new.family_id := old.family_id; new.child_id := old.child_id; new.task_id := old.task_id;
    new.date := old.date; new.created_at := old.created_at;
    if new.reviewed_by is distinct from old.reviewed_by and new.reviewed_by is not null then new.reviewed_by := auth.uid(); end if;
  elsif new.reviewed_by is not null then
    new.reviewed_by := auth.uid();
  end if;
  return new;
end $$;
revoke execute on function public.completions_direct_guard() from public, anon, authenticated;
drop trigger if exists completions_a_direct_guard on public.completions;
create trigger completions_a_direct_guard before insert or update on public.completions for each row execute function public.completions_direct_guard();

create or replace function public.child_balance(p_child_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 set search_path = ''
AS $function$
begin
  if p_child_id is distinct from public.my_child_id()   -- çocuk cihazı yalnız kendi bakiyesini okur
     and (public.my_family_id() is null or public.child_family(p_child_id) is distinct from public.my_family_id()) then
    raise exception 'Yetki yok' using errcode = '42501';
  end if;
  return public.coin_balance(p_child_id);
end $function$;

create or replace function public.profile_photo_family() returns trigger language plpgsql set search_path = '' as $$
begin
  if new.avatar like 'photo:%' and substr(new.avatar, 7, 37) is distinct from new.family_id::text || '/' then
    if tg_op = 'UPDATE' and new.avatar is not distinct from old.avatar then
      new.avatar := 'erkek';   -- aile değişti: eski ailenin fotoğrafı kalmaz; profiles.avatar varsayılanı (durumlar.md)
    else
      raise exception 'Fotoğraf yolu geçersiz' using errcode = '22023', hint = 'invalid_avatar';
    end if;
  end if;
  return new;
end $$;
revoke execute on function public.profile_photo_family() from public, anon, authenticated;
drop trigger if exists profiles_photo_family on public.profiles;
create trigger profiles_photo_family before insert or update of avatar, family_id on public.profiles for each row execute function public.profile_photo_family();

create or replace function public.media_in_use(p_bucket text, p_path text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 set search_path = ''
AS $function$
  select case p_bucket
    when 'abc' then exists (select 1 from public.abc_events e where e.audio_path = p_path)
    when 'mail' then exists (select 1 from public.messages m where m.media_path = p_path)
                  or exists (select 1 from public.children c where c.avatar = 'photo:' || p_path)
                  or exists (select 1 from public.profiles p where p.avatar = 'photo:' || p_path and left(p_path, 37) = p.family_id::text || '/')
    else true end
$function$;

-- Çocuk hatırlatması telefona gitmeden hemen önce (push-apns): ebeveyn bu arada kapattıysa ya da sessiz saat başladıysa gitmez
create or replace function public.child_reminder_open(p_user uuid, p_now timestamptz default now()) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select ps.enabled and not public.child_push_quiet(p_now, ps.quiet_from, ps.quiet_to, ps.school_quiet)
                          and (ps.reminders_paused_until is null or ps.reminders_paused_until < (p_now at time zone 'Europe/Istanbul')::date)
                     from public.child_push_settings ps join public.children c on c.id = ps.child_id where c.user_id = p_user), false)
$$;
revoke execute on function public.child_reminder_open(uuid, timestamptz) from public, anon, authenticated;
grant execute on function public.child_reminder_open(uuid, timestamptz) to service_role;

-- Birden çok kaydı ya da çocuğu tek bildirimde toplayan iletiler de kliniğini taşır; yoksa paylaşım bitince silinemezdi
create or replace function public.abc_events_notify()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare r record;
begin
  for r in
    select l.clinic_id, rc.rid, count(*) as n, string_agg(c.name, ', ' order by c.name) as names,
           max(n.intensity) as intensity, bool_or(n.audio_path is not null) as has_audio,
           (array_agg(n.child_id))[1] as first_child,
           jsonb_agg(jsonb_build_object('abc_id', n.id, 'child_id', n.child_id)) as items
      from new_rows n
      join public.clinic_links l on l.child_id = n.child_id and l.status = 'active'
      join public.children c on c.id = n.child_id
      cross join lateral public.clinic_link_recipients(l.id) as rc(rid)
     group by l.clinic_id, rc.rid
  loop
    perform public.notify(r.rid, 'clinic', 'abc_event', 'Yeni davranış kaydı: ' || r.names,
      'Şiddet ' || r.intensity || '/5' || case when r.has_audio then ' · 🎤 sesli kayıt' else '' end,
      jsonb_build_object('clinic_id', r.clinic_id, 'items', r.items, 'abc_id', (r.items -> 0 ->> 'abc_id'), 'child_id', r.first_child), null,
      case when r.n = 1 then r.first_child end);
  end loop;
  return null;
end $function$;

create or replace function public.clinic_links_notify_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare r record;
begin
  for r in
    select n.clinic_id, rc.rid, n.family_id, count(*) as n_children,
           string_agg(c.name, ', ' order by c.name) as names, (array_agg(n.child_id))[1] as first_child,
           jsonb_agg(jsonb_build_object('link_id', n.id, 'child_id', n.child_id)) as links
      from new_rows n
      join public.children c on c.id = n.child_id
      cross join lateral public.clinic_link_recipients(n.id) as rc(rid)
     group by n.clinic_id, rc.rid, n.family_id
  loop
    perform public.notify(r.rid, 'clinic', 'clinic_shared',
      case when r.n_children = 1 then 'Yeni paylaşım: ' || r.names else r.n_children || ' çocuk paylaşıldı' end,
      'Aile rıza verdi: ' || r.names || '. Rutinleri ve kayıtları artık görebilirsin.',
      jsonb_build_object('clinic_id', r.clinic_id, 'links', r.links, 'family_id', r.family_id), null,
      case when r.n_children = 1 then r.first_child end);
  end loop;
  return null;
end $function$;

-- Daha önce kalmış olanlar (tek sefer; yeniden çalıştırmak zararsız)
update public.notifications n set data = n.data || jsonb_build_object('clinic_id', x.clinic_id)
  from (select o.id, (select l.clinic_id from public.clinic_links l join public.clinic_members m on m.clinic_id = l.clinic_id and m.clinician_id = o.user_id
                       where l.child_id in (select (e ->> 'child_id')::uuid from jsonb_array_elements(coalesce(o.data -> 'items', o.data -> 'links')) e)
                       order by (l.status = 'active') desc, l.consent_at desc limit 1) as clinic_id
          from public.notifications o
         where o.app = 'clinic' and not o.data ? 'clinic_id' and jsonb_typeof(coalesce(o.data -> 'items', o.data -> 'links')) = 'array') x
 where n.id = x.id and x.clinic_id is not null;
delete from public.notifications n using public.children c
 where n.app = 'child' and n.child_id = c.id and c.user_id is distinct from n.user_id;
delete from public.notifications n using public.profiles p
 where n.app = 'parent' and n.user_id = p.id and n.family_id is not null and p.family_id is not null and n.family_id <> p.family_id;
select public.clinic_notices_prune(x.clinic_id, x.child_id)
  from (select distinct clinic_id, child_id from public.clinic_links where status <> 'active') x where x.child_id is not null;
delete from public.notifications n using public.clinic_members m
 where m.status <> 'active' and n.user_id = m.clinician_id and n.app = 'clinic' and n.data ->> 'clinic_id' = m.clinic_id::text
   and n.kind not in ('clinic_revoked', 'team_removed', 'team_left')
   and (n.child_id is not null or n.data ?| array['child_id', 'link_id', 'session_id', 'items', 'links']);

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
