-- Onay kuyruğu düzeltmeleri (hata taraması, 27 Aralık 2026). Yalnız üç işlev yenilenir; tablo ve kayıt değişmez.
--   1. E-postayla, yazılı ya da KEP'le gelip KVKK listesine elle yazılan başvuruda, kimlik sorusu gidince yanıt beklenmeden
--      "doğrulandı" sayılıyordu (approval_state). Yalnız uygulama içinden (giriş yaparak) gelen başvuru doğrulanmış sayılır.
--   2. Kimlik sorusu yanıtsız kaldığı için reddedilen talep listeye geri dönüyor, ikinci kez reddedilebiliyordu (approval_state).
--   3. Eski bir konuşmada sonradan gelen ihlal bildiriminde olay kaydının 72 saati konuşmanın ilk iletisinden başlıyordu
--      (admin_approval_apply). Artık kartta yazan süreyle aynı.
--   4. Kimlik sorusu beklerken türü değiştirilen talep "kapanmış" sayılıp listeden düşüyordu (admin_approval_kind_set).
-- ÖNERİ; tekrar çalıştırılabilir. Önkoşul: 20261226210000_approval_queue.sql. Test: supabase/test/test_approval_queue.sql.

create or replace function public.approval_state(p_request uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  r public.support_requests%rowtype; q public.kvkk_requests%rowtype; d public.approval_decisions%rowtype;
  uid uuid; acc text; fam uuid; done_at timestamptz; since timestamptz; base_in timestamptz; first_in timestamptz; asked timestamptz; ans public.support_messages%rowtype;
  body text; round text; later text; own boolean; guess text; wide text; k text; st text; due timestamptz; pending boolean; verified boolean;
  denied boolean := false; unclear boolean := false; unproven boolean := false; a text;
begin
  select * into r from public.support_requests where id = p_request;
  if not found then return null; end if;
  if r.kvkk_request_id is not null then select * into q from public.kvkk_requests where id = r.kvkk_request_id; end if;
  select u.id into uid from auth.users u where lower(u.email::text) = lower(btrim(r.email)) and not coalesce(u.is_anonymous, false) limit 1;
  acc := case when uid is null then 'none' else public.account_kind(uid) end;
  if acc = 'parent' then select p.family_id into fam from public.profiles p where p.id = uid; end if;

  -- iş yapıldı, e-postası gitmedi mi?
  select * into d from public.approval_decisions x where x.request_id = r.id order by x.decided_at desc limit 1;
  pending := d.id is not null and not exists (select 1 from public.support_messages m where m.request_id = r.id and m.direction = 'out' and not m.auto
                                               and m.send_status = 'sent' and m.created_at >= d.decided_at);
  select max(x.decided_at) into done_at from public.approval_decisions x
   where x.request_id = r.id and x.decision in ('approve', 'reject') and not (pending and x.id = d.id);

  select max(coalesce(m.sent_at, m.created_at)) into since from public.support_messages m
   where m.request_id = r.id and m.direction = 'out' and not m.auto and m.send_status = 'sent' and not public.approval_ask_line(m.body);
  select min(m.created_at) into base_in from public.support_messages m where m.request_id = r.id and m.direction = 'in' and (done_at is null or m.created_at > done_at);
  base_in := coalesce(base_in, r.created_at);
  select min(m.created_at) into first_in from public.support_messages m where m.request_id = r.id and m.direction = 'in' and m.created_at >= base_in and (since is null or m.created_at > since);
  first_in := coalesce(first_in, base_in);
  select max(coalesce(m.sent_at, m.created_at)) into asked from public.support_messages m
   where m.request_id = r.id and m.direction = 'out' and not m.auto and m.send_status = 'sent' and public.approval_ask_line(m.body) and coalesce(m.sent_at, m.created_at) > first_in
     and (done_at is null or coalesce(m.sent_at, m.created_at) > done_at);   -- karar verilmiş talebin eski sorusu sayılmaz
  if asked is not null then
    select * into ans from public.support_messages m where m.request_id = r.id and m.direction = 'in' and m.auth = 'pass'
       and lower(btrim(m.from_email)) = lower(btrim(r.email)) and m.created_at > asked order by m.created_at limit 1;
    -- yanıtın kendi satırları: "…yazdı:" ve ">" ile başlayan alıntı okunmaz
    a := public.approval_plain(regexp_replace(split_part(regexp_replace(E'\n' || coalesce(ans.body, ''), E'\n[^\n]*(yazdı|wrote):[ \t]*(\n|$)', E'\n\x01'), E'\x01', 1), E'\n>[^\n]*', '', 'g'));
    denied := ans.id is not null and a !~ '^[^a-z]*evet\M' and a ~ '(\mhayir\M|\mgondermedi(m|k)\M|\mben degil|\mbana ait degil|\mbenim degil)';
    unclear := ans.id is not null and not denied and a !~ '\m(evet|gonderdi(m|k)|onayl[a-z]*|bendim)\M';
    unproven := ans.id is null and exists (select 1 from public.support_messages m where m.request_id = r.id and m.direction = 'in' and m.created_at > asked);
    select left(string_agg(m.body, E'\n\n' order by m.created_at), 3000) into later from public.support_messages m
     where m.request_id = r.id and m.direction = 'in' and m.created_at > asked and m.id is distinct from ans.id;
  end if;
  -- talebin metni: soruya kadar gelen iletiler (teyit yanıtı ve sonra yazılanlar ayrı gösterilir)
  select left(string_agg(m.body, E'\n\n' order by m.created_at), 6000), string_agg(m.body, ' ' order by m.created_at) filter (where m.created_at >= first_in) into body, round
    from public.support_messages m where m.request_id = r.id and m.direction = 'in' and m.created_at >= base_in and (asked is null or m.created_at <= asked);
  body := coalesce(body, r.message); round := coalesce(round, body);
  own := exists (select 1 from public.support_messages m where m.request_id = r.id and m.direction = 'in' and m.auth = 'pass'
                  and lower(btrim(m.from_email)) = lower(btrim(r.email)) and m.created_at >= first_in);

  guess := public.approval_guess(r.topic, round);
  if guess in ('reply', 'unknown') then   -- konu satırı ve ara yanıttan önceki iletiler de okunur
    wide := public.approval_guess(r.topic, concat_ws(' ', case when done_at is null then r.subject end, body));
    if wide not in ('reply', 'unknown') then guess := wide; end if;
  end if;
  k := case when r.approval_kind is not null and r.approval_kind_at >= base_in then r.approval_kind else guess end;
  verified := case when k in ('correct', 'delete') then ans.id is not null
                   when k = 'access' then ans.id is not null or coalesce(q.channel = 'app', false)
                   when k = 'object' then own or coalesce(q.channel = 'app', false)
                   else true end;
  st := case when pending then 'mail'
             when k = 'unknown' then 'choose'
             when verified then 'ready'
             when asked is not null and not unproven then 'asked'
             else 'ask' end;
  if public.approval_legal(k) or k = 'breach' then
    select min(m.created_at) into due from public.support_messages m where m.request_id = r.id and m.direction = 'in' and m.created_at >= base_in
       and (m.created_at = first_in or case when k = 'breach' then public.approval_guess(r.topic, m.body) = 'breach' else public.approval_legal(public.approval_guess(r.topic, m.body)) end);
    due := coalesce(due, first_in) + case when k = 'breach' then interval '72 hours' else interval '30 days' end;
    if k <> 'breach' and q.id is not null then due := least(due, q.due_at); end if;
  end if;
  return jsonb_build_object('source', 'support', 'id', r.id, 'ref', r.ref, 'app', r.app, 'channel', coalesce(q.channel, r.channel),
    'kind', k, 'guess', guess, 'state', st, 'created_at', base_in, 'due_at', due, 'seen_at', r.last_message_at, 'status', r.status,
    'user_id', uid, 'account', acc, 'family_id', fam, 'own', own, 'asked_at', asked, 'answered_at', ans.created_at, 'denied', denied, 'unclear', unclear, 'unproven', unproven,
    'text', body, 'answer', left(ans.body, 1000), 'later', later, 'email', r.email, 'name', nullif(r.name, ''), 'subject', r.subject,
    'decision', case when pending then jsonb_build_object('id', d.id, 'kind', d.kind, 'decision', d.decision, 'done', d.done, 'mail', d.mail, 'attach', d.attach, 'decided_at', d.decided_at) end);
end $$;

create or replace function public.admin_approval_kind_set(p_source text, p_id uuid, p_kind text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); s jsonb := public.approval_of(p_source, p_id);
begin
  if p_kind is null or p_kind not in ('correct', 'delete', 'access', 'info', 'object', 'clinic', 'breach', 'reply') then raise exception 'Türü seç'; end if;
  if p_source = 'support' then
    -- kimlik sorusu gidince konuşma "yanıtlandı" olur; türü değişen talep yeniden iş bekler
    update public.support_requests set approval_kind = p_kind, approval_kind_at = now(),
           status = case when s ->> 'state' = 'asked' and status = 'answered' then 'in_progress' else status end where id = p_id;
  else update public.kvkk_requests set approval_kind = p_kind where id = p_id; end if;
  perform public.admin_log(me, 'approval.kind', 'system', s ->> 'ref', 'Talebin türü seçildi', jsonb_build_object('kind', s ->> 'kind'), jsonb_build_object('kind', p_kind));
end $$;

create or replace function public.admin_approval_apply(p_source text, p_id uuid, p_kind text, p_decision text, p_work jsonb, p_mail text, p_seen timestamptz)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.admin_require(array['owner']);
  s jsonb; w jsonb := coalesce(p_work, '{}'::jsonb); body text := public.support_clean_body(p_mail, 20001);
  rid uuid; q uuid; uid uuid; fam uuid; app text; ref text; why text; what text; acc uuid; att boolean := false; did uuid; tid text; bno text;
begin
  if p_source = 'support' then perform 1 from public.support_requests where id = p_id for update;
  elsif p_source = 'kvkk' then perform 1 from public.kvkk_requests where id = p_id for update; end if;
  s := public.approval_of(p_source, p_id);
  if (s ->> 'seen_at')::timestamptz is distinct from p_seen or s ->> 'kind' <> p_kind then
    raise exception 'Talep arada değişti; sayfayı yenile' using errcode = 'P0001', hint = 'edit_conflict'; end if;
  if s ->> 'state' = 'mail' then raise exception 'Bu iş yapıldı, yalnız e-postası bekliyor' using errcode = 'P0001', hint = 'already_done'; end if;
  if s ->> 'state' = 'choose' then raise exception 'Önce talebin türünü seç'; end if;
  if s ->> 'status' in ('rejected', 'spam') or (s ->> 'status' in ('answered', 'closed') and s ->> 'state' <> 'asked') then raise exception 'Bu talep kapanmış; sayfayı yenile' using errcode = 'P0001', hint = 'edit_conflict'; end if;
  if p_decision is null or p_decision not in ('approve', 'reject', 'ask') then raise exception 'Geçersiz karar'; end if;
  if coalesce(s ->> 'email', '') = '' then raise exception 'Bu başvuruda e-posta adresi yok; Hukuk ve KVKK sayfasından yanıtla'; end if;
  if body = '' then raise exception 'E-posta boş olamaz'; end if;
  if char_length(body) > 20000 then raise exception 'E-posta en çok 20 000 karakter'; end if;
  if body ~ '\[[^\]\n]{1,80}\]' then raise exception 'E-postada doldurulmamış yer var: %', substring(body from '\[[^\]\n]{1,80}\]') using errcode = 'P0001', hint = 'placeholder'; end if;
  if p_decision = 'ask' and not public.approval_ask_line(body) then raise exception 'Soruda "Bu talebi siz mi gönderdiniz?" cümlesi olmalı'; end if;
  if p_decision = 'approve' and s ->> 'state' <> 'ready' then raise exception 'Önce kimlik sorusuna kayıtlı adresten yanıt gelmeli' using errcode = 'P0001', hint = 'needs_confirm'; end if;
  if p_decision = 'approve' and p_kind in ('correct', 'delete', 'access') and (s ->> 'denied')::boolean then raise exception 'Kişi bu talebi kendisinin göndermediğini yazdı; iş yapılamaz' using errcode = 'P0001', hint = 'denied'; end if;

  uid := (s ->> 'user_id')::uuid; fam := (s ->> 'family_id')::uuid; ref := s ->> 'ref'; why := 'Yazılı talep ' || ref || ' (onay kuyruğu)';
  app := case when s ->> 'account' = 'clinician' then 'clinic' else 'parent' end;

  -- uygulama içi başvuru: yanıt e-postayla gider, konuşması şimdi açılır
  if p_source = 'support' then
    rid := p_id; q := (select r.kvkk_request_id from public.support_requests r where r.id = p_id);
  else
    q := p_id;
    if exists (select 1 from public.support_requests r where r.kvkk_request_id = p_id) then raise exception 'Bu başvurunun konuşması açık; sayfayı yenile' using errcode = 'P0001', hint = 'edit_conflict'; end if;
    insert into public.support_requests (ref, app, topic, email, name, message, status, channel, subject, created_at, last_message_at, kvkk_due_at, approval_kind, approval_kind_at, kvkk_request_id)
    values (public.support_new_ref(), s ->> 'app', 'privacy', lower(s ->> 'email'), '', left(case when s ->> 'channel' = 'app' then 'Uygulama içi başvuru: ' else 'KVKK başvurusu: ' end || (s ->> 'text'), 3000), 'in_progress', 'form',
            left(s ->> 'subject', 200), (s ->> 'created_at')::timestamptz, now(), (select k.due_at from public.kvkk_requests k where k.id = p_id), nullif(p_kind, 'unknown'), now(), p_id)
    returning id into rid;
  end if;

  if p_decision = 'ask' then
    what := 'Kimlik soruldu';
    if q is not null then update public.kvkk_requests set status = 'in_progress', handled_by = me, updated_at = now() where id = q and status = 'received'; end if;
  else
    if p_decision = 'reject' then
      what := 'Gerekçesi e-postada yazıldı';
    elsif p_kind = 'correct' then
      if fam is null then raise exception 'Bu adres kayıtlı bir ebeveyne ait değil'; end if;
      if coalesce(w ->> 'entity', '') not in ('child', 'parent', 'routine') then raise exception 'Düzeltilecek kaydı seç'; end if;
      acc := public.admin_support_access_open(fam, (select r.ref from public.support_requests r where r.id = rid), false, why);
      perform public.admin_support_edit(acc, w ->> 'entity', (w ->> 'id')::uuid, w ->> 'field', w ->> 'old', w ->> 'new', true, why);
      perform public.admin_support_access_close(acc);
      if (w -> 'notify') = 'true'::jsonb then
        insert into public.notifications (user_id, app, kind, title, body, data, family_id)
        values (uid, 'parent', 'admin_message', 'Kaydın düzeltildi', 'Yazılı isteğin üzerine kaydını düzelttik. Talep no: ' || ref || '. Ayrıntı e-postanda.', '{"from": "admin"}'::jsonb, fam);
      end if;
      what := 'Kayıt düzeltildi' || case when (w -> 'notify') = 'true'::jsonb then ', uygulamada bildirildi' else '' end;
    elsif p_kind = 'delete' then
      if s ->> 'account' <> 'parent' then raise exception 'Buradan yalnız ebeveyn hesabı silinir'; end if;
      if coalesce(w ->> 'confirm', '') <> 'SİL' then raise exception 'Silmeyi onaylamak için SİL yaz'; end if;
      what := 'Hesap silindi';
    elsif p_kind = 'access' then
      if uid is null then raise exception 'Bu adres kayıtlı bir hesaba ait değil'; end if;
      att := true; what := 'Verinin kopyası hazırlandı';
    elsif p_kind = 'object' then
      if w ->> 'setting' = 'suggestions' and uid is not null then
        insert into public.support_suggestion_optouts (user_id, platform) values (uid, null) on conflict (user_id) do nothing; what := 'Destek önerileri kapatıldı';
      elsif w ->> 'setting' = 'marketing' and uid is not null then
        insert into public.marketing_consents (user_id, app, granted, email, text_version, source, platform)
        select l.user_id, l.app, false, l.email, l.text_version, 'settings', null
          from (select distinct on (m.app) m.* from public.marketing_consents m where m.user_id = uid order by m.app, m.id desc) l where l.granted;
        what := 'Tanıtım izni kapatıldı';
      elsif w ->> 'setting' = 'none' then what := 'İtiraz yanıtlandı, ayar değişmedi';
      else raise exception 'Kapatılacak ayarı seç'; end if;
    elsif p_kind = 'breach' then
      if char_length(btrim(coalesce(w ->> 'what', ''))) < 5 then raise exception 'Ne olduğunu kısaca yaz'; end if;
      select b.no into bno from public.breach_log b where b.request_id = rid and b.closed_at is null limit 1;   -- aynı talepte açık olay varsa ikincisi açılmaz
      if bno is null then
      bno := 'İ-' || to_char(now() at time zone 'Europe/Istanbul', 'YYYY') || '-' || lpad(nextval('public.breach_log_no')::text, 2, '0');
      insert into public.breach_log (no, request_id, learned_at, due_at, what, admin_id)
      values (bno, rid, (s ->> 'due_at')::timestamptz - interval '72 hours', (s ->> 'due_at')::timestamptz, left(btrim(w ->> 'what'), 3000), me);
      what := 'Olay kaydı açıldı: ' || bno;
      else what := 'Yanıtlandı, olay kaydı açık: ' || bno; end if;
    else what := 'Yanıtlandı'; end if;
    -- uygulama içi başvurunun durumu ("Yanıtlandı") ve kısa bildirimi var olan işlevle
    if q is not null then perform public.admin_kvkk_request_update(q, case when p_decision = 'reject' then 'rejected' else 'answered' end, what, why); end if;
  end if;

  insert into public.approval_decisions (request_id, ref, kind, decision, done, mail, attach, subject_user, admin_id)
  values (rid, ref, p_kind, p_decision, what, body, att, case when att then uid end, me) returning id into did;
  perform public.admin_log(me, 'approval.' || p_decision, 'system', 'support:' || ref, why, null, jsonb_build_object('kind', p_kind, 'done', what));
  if p_decision = 'approve' and p_kind = 'delete' then perform public.admin_delete_user(uid, why); end if;
  return jsonb_build_object('decision_id', did, 'request_id', rid, 'attach', att, 'mail', body, 'close', p_decision = 'approve' and p_kind = 'delete');
end $$;

revoke execute on function public.approval_state(uuid) from public, anon, authenticated;
revoke execute on function public.admin_approval_kind_set(text, uuid, text) from public, anon;
grant execute on function public.admin_approval_kind_set(text, uuid, text) to authenticated;
revoke execute on function public.admin_approval_apply(text, uuid, text, text, jsonb, text, timestamptz) from public, anon;
grant execute on function public.admin_approval_apply(text, uuid, text, text, jsonb, text, timestamptz) to authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
