-- Bildirim envanteri (göçlerdeki son üreticiler, 18 Aralık 2026).
-- P=parent K=clinic Ç=child. K satırlarına notifications_clinic_scope ayrıca clinic_id ekleyebilir.
-- "-" bilgi/sonuç, ayrı karar yok. ? isteğe bağlı. Eğitim üreticileri lansmanda kapalı.
-- app | kind | data anahtarları | çözen olay
-- P | task_done, task_declined, retry_done | task_id child_id date status reason? retry? | completions.status kararı / silme
-- P | task_undone | task_id child_id date undone | completions yeniden işaretleme (mevcut undo_seen)
-- P | day_complete | child_id date steps pending | o gün çocuğun son bekleyen onayı çözüldü (pending>0)
-- Ç | task_assigned | task_id child_id | tekrarlı görev, tek tarih yok
-- Ç | task_approved, task_rejected, task_retry | task_id child_id date status | karar sonucu (oyun kapsam dışı)
-- P | reward_request | request_id child_id first? | reward_requests.status (iptal de mevcut tetikleyicide)
-- P | reward_canceled | request_id child_id | -
-- P/Ç | reward_given | request_id child_id(P) | -
-- P/Ç | stones_deducted | amount child_id(P) | -
-- Ç | reward_decided | request_id approved | -
-- Ç | gift | gift_id item_id | oyun
-- P/Ç | message | message_id child_id | messages.read_at
-- P | clinic_suggestion | suggestion_id suggestion_ids? child_id routine_group? veya link_id | clinic_task_suggestions.status, son karar
-- P | care_plan_shared | link_id veya link_ids | plan ve öneri birlikte olabilir, tek karar yok
-- P | report_shared | report_id link_id | clinic_shared_reports.seen_at
-- P | target_behavior_added | behavior_id behavior_ids link_id count | -
-- P | weekly_goal | week_start target | -
-- P | device_linked | child_id | -
-- P | parent_joined | profile_id | -
-- P | guest_pass_used | code | -
-- P | referral_reward | status | -
-- K | clinic_shared | links family_id | rıza verilmiş, bekleyen rıza bildirimi yok
-- K/P | clinic_revoked | link_id child_id | -
-- K | client_assigned | link_id child_id | -
-- K | suggestion_decided | suggestion_id suggestion_ids child_id link_id accepted declined routine_group? | -
-- K | abc_event | items abc_id child_id | -
-- K | behavior_incident | incident_id behavior_id link_id child_id | -
-- K | team_request | request_id | clinic_member_requests.status
-- K | team_request_declined, team_joined, team_left | clinic_id clinician_id | -
-- K | team_removed, verification_suspended | {} | -
-- K | verification_approved, verification_rejected | verification_id reason? | -
-- K | invite_claimed, invite_child_updated, invite_declined, invite_expired | code | sonuç (istek nudge)
-- P | session_offer | session_id | clinic_sessions.status offered'dan çıkar veya seans silinir
-- P | session_scheduled, session_changed | session_id | clinic_sessions.family_response veya kapanış
-- P | session_cancelled, session_change_expired, session_change_kept, session_note | session_id | -
-- K | session_change_requested | session_id link_id clinic_id | clinic_session_requests.status
-- K | session_family_response | session_id link_id clinic_id | clinic_sessions saat değişimi, yanıt düzeltme veya kapanış
-- K | session_family_cancelled, session_offer_answered, session_booked | session_id link_id clinic_id | -
-- P | lesson_assigned | assignment_id lesson_key link_id | ders tamamlama (kapalı)
-- P | training_assigned, training_reminder, training_mastered | training_id link_id | eğitim ilerlemesi (kapalı)
-- K | training_activity | training_id link_id child_id | eğitim incelemesi (kapalı)
-- P/K | kvkk_answered | request_id | -
-- P/K/Ç | admin_message | from | -
-- P/K | nudge | nudge rule ref id + kurala özel alanlar (code, link_id vb.) | review_waiting: completions.id,
--     invite_expiring: clinic_invites.code (claim/kullanım/ret/iptal/süre bildirimi). Diğerleri genel hatırlatma.

create index if not exists notifications_unread_user_app_idx on public.notifications(user_id, app) where read_at is null;
create index if not exists notifications_unread_scope_idx on public.notifications(app, kind, family_id) where read_at is null;

-- Tekil kimliklerle eşleştir. Klinik seansının birden çok alıcısı olabilir.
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
      and n.kind = 'day_complete' and n.read_at is null and n.data @> payload
      order by n.id for update;
    update public.notifications n set read_at = now()
     where n.app = 'parent' and n.family_id = fam and n.read_at is null
       and ((n.kind = 'nudge' and n.data @> jsonb_build_object('nudge','review_waiting','ref',old.id::text))
         or (n.kind = 'day_complete' and n.data @> payload and n.data->'pending' > '0'::jsonb
             and not exists (select 1 from public.completions c where c.child_id = old.child_id
                             and c.date = old.date and c.status = 'pending')));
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

drop trigger if exists completions_auto_read on public.completions;
create trigger completions_auto_read after update of status or delete on public.completions
  for each row
  execute function public.notifications_auto_read();

drop trigger if exists reward_requests_auto_read on public.reward_requests;
create trigger reward_requests_auto_read after update of status on public.reward_requests
  for each row when (old.status = 'pending' and new.status <> 'pending')
  execute function public.notifications_auto_read();

drop trigger if exists messages_auto_read on public.messages;
create trigger messages_auto_read after update of read_at on public.messages
  for each row when (old.read_at is null and new.read_at is not null)
  execute function public.notifications_auto_read();

drop trigger if exists clinic_shared_reports_auto_read on public.clinic_shared_reports;
create trigger clinic_shared_reports_auto_read after update of seen_at on public.clinic_shared_reports
  for each row when (old.seen_at is null and new.seen_at is not null)
  execute function public.notifications_auto_read();

drop trigger if exists clinic_task_suggestions_auto_read on public.clinic_task_suggestions;
create trigger clinic_task_suggestions_auto_read after update of status on public.clinic_task_suggestions
  for each row when (old.status = 'pending' and new.status <> 'pending')
  execute function public.notifications_auto_read();

drop trigger if exists clinic_member_requests_auto_read on public.clinic_member_requests;
create trigger clinic_member_requests_auto_read after update of status on public.clinic_member_requests
  for each row when (old.status = 'pending' and new.status <> 'pending')
  execute function public.notifications_auto_read();

drop trigger if exists clinic_invites_auto_read on public.clinic_invites;
create trigger clinic_invites_auto_read after update of claimed_at, used_at, declined_at, revoked_at, expired_notified_at on public.clinic_invites
  for each row when (new.kind = 'family' and (new.claimed_at is not null or new.used_at is not null
    or new.declined_at is not null or new.revoked_at is not null or new.expired_notified_at is not null))
  execute function public.notifications_auto_read();

drop trigger if exists clinic_session_requests_auto_read on public.clinic_session_requests;
create trigger clinic_session_requests_auto_read after update of status on public.clinic_session_requests
  for each row when (old.status = 'pending' and new.status <> 'pending')
  execute function public.notifications_auto_read();

drop trigger if exists clinic_sessions_auto_read on public.clinic_sessions;
create trigger clinic_sessions_auto_read after update of status, family_response, family_responded_at, starts_at or delete on public.clinic_sessions
  for each row
  execute function public.notifications_auto_read();
