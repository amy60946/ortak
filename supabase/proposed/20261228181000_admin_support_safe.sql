-- Yönetici işlemleri, destek yanıtı, davet e-postası: Astra 6.3 incelemesi (28 Aralık 2026) bulguları. Tekrar çalıştırılabilir.
-- Edge Function `support` ve `invite-email` ile birlikte; önce bu dosya, sonra işlevler (eski işlevler bu dosyadan sonra da çalışır).
-- 1. Aynı destek yanıtı (panelin verdiği işlem kimliğiyle) ikinci kez istenirse yeni ileti açılmaz, aynı e-posta tamamlanır. Onaylı veri
--    kopyası onay başına tek ileti; araya giren sıradan bir yanıt kopyanın gönderilmesini engellemez.
-- 2. Yarıda kalmış otomatik "talebiniz alındı" yanıtı, ileti yeniden teslim edilince tamamlanır.
-- 3. Saklama ve KPI ayarlarını iki yönetici aynı anda değiştirirse iki değişiklik de kalır; hazır yanıt sınırı aynı anda aşılmaz; rozet iki kez askıya alınmaz.
-- 4. Sonuçlanmış KVKK kararı öteki sonuca çevrilemez; "yanıtlandı" bildirimi e-posta gitmeden "gönderdik" demez.
-- 5. Destek erişiminin kapanması denetim günlüğüne yazılır. Boş bırakılan not eski notu silmez. Ölçümü bitmiş önlem silinmez. Olay numarası 100'den sonra da çalışır.
do $$ begin
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'support_messages' and column_name = 'op_id') then return; end if;
  alter table public.support_messages add column op_id uuid;
  -- Bugüne kadar gönderilmiş onaylı kopyalar gönderilmiş sayılmaya devam eder: yalnız metni kararın metniyle aynı olan ileti.
  -- Karardan sonraki sıradan bir yanıt kopya sayılmaz, yoksa gerçek kopya hiç gönderilemezdi
  update public.support_messages m set op_id = x.id
    from (select distinct on (d.id) d.id, m2.id as mid from public.approval_decisions d
            join public.support_messages m2 on m2.request_id = d.request_id and m2.direction = 'out' and not m2.auto
                                           and m2.send_status = 'sent' and m2.created_at >= d.decided_at
                                           and m2.body = public.support_clean_body(d.mail, 20001)
           where d.attach order by d.id, m2.created_at) x
   where m.id = x.mid;
end $$;
create unique index if not exists support_messages_op_key on public.support_messages (op_id) where op_id is not null;

drop function if exists public.admin_support_reply(uuid, text, boolean);
create or replace function public.admin_support_reply(p_id uuid, p_body text, p_close boolean DEFAULT false, p_op uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  me uuid := public.admin_require(array['support']);
  b text := public.support_clean_body(p_body, 20001);
  r public.support_requests%rowtype;
  st text := case when coalesce(p_close, false) then 'closed' else 'answered' end;
  mid uuid;
  old public.support_messages%rowtype;
begin
  if b = '' then raise exception 'Yanıt boş olamaz'; end if;
  if char_length(b) > 20000 then raise exception 'Yanıt en çok 20 000 karakter'; end if;
  select * into r from public.support_requests where id = p_id for update;
  if not found then raise exception 'Talep bulunamadı'; end if;
  if r.status = 'spam' then raise exception 'İstenmeyen olarak işaretli talebe yanıt gönderilmez; önce durumunu değiştir'; end if;
  -- "Yeniden gönder" iletinin kendi kimliğini yollar
  if p_op is not null then select * into old from public.support_messages where op_id = p_op or id = p_op limit 1; end if;
  if old.id is not null then   -- aynı işlemin yeniden denenmesi
    if old.request_id <> r.id or old.direction <> 'out' or old.auto then raise exception 'Geçersiz işlem kimliği'; end if;
    if old.send_status = 'sent' then
      return jsonb_build_object('message_id', old.id, 'to', r.email, 'subject', public.support_reply_subject(r.subject, r.ref),
                                'ref', r.ref, 'body', old.body, 'name', nullif(r.name, ''), 'already', true);
    end if;
    update public.support_messages set send_status = 'pending', send_error = null where id = old.id;
    mid := old.id; b := old.body;
  else
    insert into public.support_messages (request_id, direction, author, body, send_status, op_id)
    values (r.id, 'out', me, b, 'pending', p_op) returning id into mid;
  end if;
  update public.support_requests
     set status = st, answered_at = coalesce(answered_at, now()), handled_by = me, updated_at = now(), last_message_at = now()
   where id = r.id;
  perform public.admin_log(me, 'support.reply', 'system', 'support:' || r.ref, case when old.id is null then 'Destek yanıtı gönderildi' else 'Destek yanıtı yeniden denendi' end,
                           jsonb_build_object('status', r.status), jsonb_build_object('status', st));
  return jsonb_build_object('message_id', mid, 'to', r.email, 'subject', public.support_reply_subject(r.subject, r.ref),
                            'ref', r.ref, 'body', b, 'name', nullif(r.name, ''));
end $function$;
revoke execute on function public.admin_support_reply(uuid, text, boolean, uuid) from public, anon;
grant execute on function public.admin_support_reply(uuid, text, boolean, uuid) to authenticated;

create or replace function public.support_message_sent(p_message uuid, p_ok boolean, p_error text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  ok boolean := coalesce(p_ok, false);
  m public.support_messages%rowtype;
begin
  -- Kilit sırası yanıt yazmayla aynı: önce talep, sonra ileti
  perform 1 from public.support_requests r where r.id = (select x.request_id from public.support_messages x where x.id = p_message) for update;
  update public.support_messages
     set send_status = case when ok then 'sent' else 'failed' end,
         sent_at = case when ok then now() end,
         send_error = case when ok then null
                           else coalesce(nullif(left(btrim(regexp_replace(coalesce(p_error, ''), '[^A-Za-z0-9_.:-]+', '_', 'g'), '_'), 80), ''),
                                         'error') end
   where id = p_message and direction = 'out' and (send_status = 'pending' or (ok and send_status = 'failed'))
  returning * into m;
  if found and not ok and not m.auto then
    update public.support_requests set status = 'in_progress', updated_at = now()
     where id = m.request_id and status in ('answered', 'closed');
  end if;
end $function$;

create or replace function public.admin_approval_export(p_request uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare me uuid := public.admin_require(array['owner']); d public.approval_decisions%rowtype;
begin
  select * into d from public.approval_decisions where request_id = p_request order by decided_at desc limit 1;
  if d.id is null or not d.attach or d.subject_user is null then raise exception 'Bu talepte onaylanmış veri kopyası yok'; end if;
  if exists (select 1 from public.support_messages m where m.op_id = d.id and m.send_status = 'sent') then
    raise exception 'Kopya gönderilmiş'; end if;
  if not exists (select 1 from public.support_requests r join auth.users u on lower(u.email::text) = lower(btrim(r.email)) where r.id = p_request and u.id = d.subject_user) then
    raise exception 'Hesabın adresi değişmiş; kopya gönderilmez'; end if;
  return public.admin_user_export(d.subject_user, 'Yazılı talep ' || d.ref || ' (onay kuyruğu)') || jsonb_build_object('_op', d.id);   -- işlev _op'u ayırır, kopyaya girmez
end $function$;

-- Kararın e-postası gitti mi? Veri kopyası ekli kararda yalnız kopyayı taşıyan ileti sayılır.
create or replace function public.approval_mailed(p_decision uuid) returns boolean
language sql stable security definer set search_path = '' as $function$
  select exists (select 1 from public.approval_decisions d join public.support_messages m on m.request_id = d.request_id
                  where d.id = p_decision and m.direction = 'out' and not m.auto and m.send_status = 'sent'
                    -- Kararın kendi iletisi: panel kararın kimliğiyle gönderir. Kimliksiz eski iletide metin aynı olmalı; araya giren sıradan
                    -- bir yanıt, gitmemiş karar e-postasını gitmiş göstermez
                    and (m.op_id = d.id or (not d.attach and m.op_id is null and m.created_at >= d.decided_at
                                            and m.body = public.support_clean_body(d.mail, 20001))))
$function$;
revoke execute on function public.approval_mailed(uuid) from public, anon, authenticated;

create or replace function public.approval_state(p_request uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 set search_path = ''
AS $function$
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
  pending := d.id is not null and not public.approval_mailed(d.id);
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
end $function$;

create or replace function public.admin_approvals()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 set search_path = ''
AS $function$
declare me uuid := public.admin_require(array['owner']); items jsonb; waiting integer; done jsonb; breaches jsonb;
begin
  with s as (
    select public.approval_state(r.id) as x from public.support_requests r
     where r.status in ('new', 'in_progress')
        or (r.status in ('answered', 'closed') and r.last_message_at > now() - interval '45 days'
            and exists (select 1 from public.support_messages m where m.request_id = r.id and m.direction = 'out' and public.approval_ask_line(m.body)))
        or exists (select 1 from public.approval_decisions d where d.request_id = r.id and d.decided_at > now() - interval '45 days' and r.status <> 'spam'
                     and not public.approval_mailed(d.id))
    union all
    select public.approval_state_kvkk(q.id) from public.kvkk_requests q
     where q.status in ('received', 'in_progress') and not exists (select 1 from public.support_requests r where r.kvkk_request_id = q.id)),
  c as (select x - array['text', 'answer', 'later', 'email', 'name', 'user_id', 'family_id', 'decision'] as x, x ->> 'state' as st, x ->> 'status' as status, (x ->> 'due_at')::timestamptz as due from s)
  select coalesce(jsonb_agg(x order by due nulls last, x ->> 'created_at') filter (where (st = 'asked' and due < now() + interval '7 days') or (st <> 'asked' and (status not in ('answered', 'closed', 'rejected') or st = 'mail'))), '[]'::jsonb),
         count(*) filter (where st = 'asked' and due >= now() + interval '7 days')
    into items, waiting from c;
  select coalesce(jsonb_agg(jsonb_build_object('source', 'breach', 'id', b.id, 'ref', b.no, 'kind', 'breach', 'state', 'open', 'created_at', b.learned_at, 'due_at', b.due_at, 'app', 'other', 'channel', 'app') order by b.due_at), '[]'::jsonb)
    into breaches from public.breach_log b where b.closed_at is null;
  select coalesce(jsonb_agg(to_jsonb(z) order by z.decided_at desc), '[]'::jsonb) into done from (
    select d.id, d.ref, d.kind, d.decision, d.done, d.decided_at, d.request_id,
           public.approval_mailed(d.id) as mailed
      from public.approval_decisions d order by d.decided_at desc limit 50) z;
  select coalesce(jsonb_agg(x order by (x ->> 'due_at')::timestamptz nulls last, x ->> 'created_at'), '[]'::jsonb) into items from jsonb_array_elements(breaches || items) x;
  return jsonb_build_object('items', items, 'waiting', waiting, 'done', done, 'support_open', public.panel_gate_open('support'));
end $function$;

create or replace function public.support_inbound_email(p_from text, p_from_name text, p_subject text, p_body text, p_message_id text, p_refs text, p_attachments jsonb, p_auto boolean, p_auth text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  em text := lower(btrim(coalesce(p_from, '')));
  nm text := public.support_clean_line(p_from_name, 80);
  full_subj text := public.support_clean_line(p_subject, 998);
  subj text := nullif(public.support_clean_line(p_subject, 200), '');
  body text := public.support_clean_body(p_body, 20000);
  mid text := nullif(left(btrim(coalesce(p_message_id, ''), E' \t\r\n<>'), 500), '');
  au text := case when p_auth in ('pass', 'fail', 'none') then p_auth else 'none' end;
  att jsonb := public.support_clean_attachments(p_attachments);
  is_auto boolean := coalesce(p_auto, false);
  n_from integer;
  n_all integer;
  spam boolean;
  req public.support_requests%rowtype;
  x text;
  refs text[];
  is_new boolean := false;
  reopened boolean := false;
  ack boolean := false;
  ack_id uuid;
  ack_text text;
begin
  if char_length(em) not between 6 and 254 or em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    return jsonb_build_object('ok', false, 'error', 'invalid');
  end if;
  if body = '' then body := '(boş ileti)'; end if;

  if mid is not null then perform pg_advisory_xact_lock(hashtext('support:inbound_mid'), hashtext(mid)); end if;
  perform pg_advisory_xact_lock(hashtext('support:inbound_from'), hashtext(em));
  perform pg_advisory_xact_lock(hashtext('support:inbound_pool'), 0);

  -- yinelenen teslim
  if mid is not null then
    select r.* into req from public.support_messages m join public.support_requests r on r.id = m.request_id
     where m.message_id = mid;
    if found then
      -- İlk teslimde yanıt gönderilemeden bağlantı koptuysa bekleyen "talebiniz alındı" iletisi tamamlanır (aynı kimlikle: çift gitmez)
      select a.id, a.body into ack_id, ack_text from public.support_messages a
       where a.request_id = req.id and a.direction = 'out' and a.auto and a.send_status = 'pending' and a.created_at > now() - interval '20 hours'
       order by a.created_at limit 1;
      return jsonb_build_object('ok', true, 'duplicate', true, 'ref', req.ref, 'request_id', req.id, 'new', false,
                                'reopened', false, 'ack', ack_id is not null, 'ack_message_id', ack_id, 'ack_body', ack_text, 'notify', false);
    end if;
  end if;

  select count(*) into n_from from public.support_messages
   where direction = 'in' and auth is not null and lower(from_email) = em and created_at > now() - interval '24 hours';
  select count(*) into n_all from public.support_messages
   where direction = 'in' and auth is not null and created_at > now() - interval '24 hours';
  if n_from >= 100 or n_all >= 2000 then
    insert into public.support_inbound_drops (hour, dropped) values (date_trunc('hour', now()), 1)
      on conflict (hour) do update set dropped = public.support_inbound_drops.dropped + 1;
    delete from public.support_inbound_drops where hour < now() - interval '8 days';
    return jsonb_build_object('ok', false, 'error', 'dropped');
  end if;
  spam := n_from >= 20;

  if spam then
    body := left(body, 2000);
    select * into req from public.support_requests
     where lower(email) = em and channel = 'email' and status = 'spam' and last_message_at > now() - interval '24 hours'
     order by last_message_at desc limit 1 for update;
  else
    -- 1) konudaki numara, aynı gönderen
    for x in select upper(m[1]) from regexp_matches(full_subj, '\[\s*([Dd]-[A-Za-z0-9]{6})\s*\]', 'g') as m limit 10 loop
      select * into req from public.support_requests where ref = x and lower(email) = em for update;
      exit when found;
    end loop;
    -- 2) References / In-Reply-To: aynı gönderenin talebindeki gelen ileti
    if req.id is null then
      refs := array(select t[1] from regexp_matches(left(coalesce(p_refs, ''), 8000), '<([^<>[:space:]]+)>', 'g') as t
                     where char_length(t[1]) <= 500 limit 50);
      if cardinality(refs) > 0 then
        select r.* into req from public.support_messages m join public.support_requests r on r.id = m.request_id
         where m.message_id = any (refs) and m.direction = 'in' and lower(r.email) = em
         order by m.created_at desc limit 1;
        if found then
          select * into req from public.support_requests where id = req.id for update;
        end if;
      end if;
    end if;
  end if;

  if req.id is not null then
    reopened := req.status in ('answered', 'closed');
    insert into public.support_messages (request_id, direction, from_email, body, message_id, attachments, auth)
    values (req.id, 'in', em, body, mid, att, au);
    update public.support_requests
       set status = case when reopened then 'new' else status end, last_message_at = now(), updated_at = now()
     where id = req.id;
  else
    is_new := true;
    insert into public.support_requests (ref, app, topic, email, name, message, status, channel, subject, last_message_at)
    values (public.support_new_ref(), 'other', 'other', em, nm, left(body, 3000), case when spam then 'spam' else 'new' end,
            'email', subj, now())
    returning * into req;
    insert into public.support_messages (request_id, direction, from_email, body, message_id, attachments, auth)
    values (req.id, 'in', em, body, mid, att, au);
    ack := not spam and not is_auto and au <> 'fail' and not public.support_own_domain(em)
           and (select count(*) from public.support_messages m join public.support_requests r on r.id = m.request_id
                 where r.email = em and m.direction = 'out' and m.auto and m.created_at > now() - interval '24 hours') < 3;
    if ack then
      ack_text := public.support_ack_body(req.ref);
      insert into public.support_messages (request_id, created_at, direction, auto, body, send_status)
      values (req.id, clock_timestamp(), 'out', true, ack_text, 'pending')
      returning id into ack_id;
    end if;
  end if;

  return jsonb_build_object('ok', true, 'ref', req.ref, 'request_id', req.id, 'new', is_new, 'reopened', reopened,
                            'ack', ack, 'ack_message_id', ack_id, 'ack_body', ack_text,
                            'notify', not spam and req.status <> 'spam' and (is_new or reopened));
end $function$;

create or replace function public.admin_set_retention_config(p_value jsonb, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  me uuid := public.admin_require(array['owner']);
  old jsonb;
  mins constant jsonb := '{"trial_history_days":30,"code_attempts_hours":1,"notifications_days":30,"usage_days":400,
                           "anon_orphan_days":7,"audit_days":365,"kvkk_closed_days":365,"invite_pii_days":3,"runs_days":1095,
                           "support_days":30}';
  k text; v jsonb; nv jsonb;
begin
  if p_value is null or jsonb_typeof(p_value) <> 'object' then raise exception 'Ayar bir nesne olmalı'; end if;
  for k, v in select * from jsonb_each(p_value) loop
    if k = 'live' then
      if jsonb_typeof(v) <> 'boolean' then raise exception 'live doğru/yanlış olmalı'; end if;
    elsif mins ? k then
      if jsonb_typeof(v) <> 'number' or v::text !~ '^\d+$' then raise exception '% tam sayı olmalı', k; end if;
      if (v::text)::integer < (mins ->> k)::integer or (v::text)::integer > (case when k = 'code_attempts_hours' then 48 else 7300 end) then
        raise exception '% izinli aralıkta değil (en az %)', k, mins ->> k;
      end if;
    else
      raise exception 'Bilinmeyen ayar: %', k;
    end if;
  end loop;
  insert into public.app_config (key, value) values ('retention', '{}'::jsonb) on conflict (key) do nothing;
  select coalesce(value, '{}'::jsonb) into old from public.app_config where key = 'retention' for update;
  nv := old || p_value;
  insert into public.app_config (key, value, updated_at) values ('retention', nv, now())
  on conflict (key) do update set value = excluded.value, updated_at = now();
  perform public.admin_log(me, 'config.retention', 'config', 'retention', p_reason, old, nv);
  return nv;
end $function$;

create or replace function public.admin_set_kpi_config(p_value jsonb, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  me uuid := public.admin_require(array['owner', 'finance']);
  old jsonb;
begin
  if jsonb_typeof(p_value) <> 'object' then raise exception 'Nesne olmalı'; end if;
  select value into old from public.app_config where key = 'kpi' for update;
  if not found then raise exception 'KPI ayarı bulunamadı'; end if;
  update public.app_config set value = coalesce(old, '{}'::jsonb) || p_value where key = 'kpi';
  perform public.admin_log(me, 'config.kpi', 'config', 'kpi', p_reason, old, p_value);
end $function$;

create or replace function public.admin_approval_apply(p_source text, p_id uuid, p_kind text, p_decision text, p_work jsonb, p_mail text, p_seen timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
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
      bno := 'İ-' || to_char(now() at time zone 'Europe/Istanbul', 'YYYY') || '-' || to_char(nextval('public.breach_log_no'), 'FM999900');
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
end $function$;

create or replace function public.admin_kvkk_request_update(p_id uuid, p_status text, p_note text, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  me uuid := public.admin_require(array['support']);
  r public.kvkk_requests%rowtype;
begin
  if p_status not in ('received', 'in_progress', 'answered', 'rejected') then raise exception 'Geçersiz durum'; end if;
  select * into r from public.kvkk_requests where id = p_id for update;
  if not found then raise exception 'Başvuru bulunamadı'; end if;
  if r.status in ('answered', 'rejected') and p_status in ('received', 'in_progress') then raise exception 'Kapanmış başvuru yeniden açılamaz'; end if;
  if r.status in ('answered', 'rejected') and p_status <> r.status then raise exception 'Sonuçlanmış başvurunun kararı değiştirilemez'; end if;
  if p_status = 'rejected' and char_length(btrim(coalesce(p_note, r.answer_note, ''))) < 5 then raise exception 'Ret gerekçesini nota yaz'; end if;
  update public.kvkk_requests
     set status = p_status, answer_note = case when p_note is null then r.answer_note else left(nullif(btrim(p_note), ''), 2000) end, handled_by = me, updated_at = now(),
         answered_at = case when p_status in ('answered', 'rejected') then coalesce(answered_at, now()) end
   where id = p_id;
  if p_status in ('answered', 'rejected') and r.status not in ('answered', 'rejected') and r.user_id is not null and r.app in ('parent', 'clinic') then
    perform public.notify(r.user_id, r.app, 'kvkk_answered', 'KVKK başvurun yanıtlandı', 'Yanıtını e-posta adresine gönderiyoruz.',
                          jsonb_build_object('request_id', r.id));
  end if;
  perform public.admin_log(me, 'kvkk.update', case when r.user_id is null then 'system' else 'user' end,
                           coalesce(r.user_id::text, r.id::text), p_reason, jsonb_build_object('status', r.status),
                           jsonb_build_object('status', p_status, 'request_id', r.id));
end $function$;

create or replace function public.admin_support_access_close(p_access uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare me uuid := public.admin_require(array['owner']); r record;
begin
  update public.support_access set closed_at = now() where id = p_access and admin_id = me and closed_at is null returning family_id, request_ref into r;
  if found then
    perform public.admin_log(me, 'support.access_close', 'family', r.family_id::text, 'Destek erişimi kapatıldı (' || r.request_ref || ')', null, jsonb_build_object('access', p_access));
  end if;
end $function$;

create or replace function public.admin_support_access_open(p_family uuid, p_ref text, p_behavior boolean, p_reason text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare me uuid := public.admin_require(array['owner']); r public.support_requests%rowtype; who uuid; mail text; aid uuid; k record;
begin
  perform public.panel_gate('support');
  if not exists (select 1 from public.families where id = p_family) then raise exception 'Aile bulunamadı'; end if;
  select * into r from public.support_requests where ref = upper(btrim(coalesce(p_ref, '')));
  if not found then raise exception 'Talep bulunamadı: numarayı "D-" ile yaz'; end if;
  if r.status = 'spam' then raise exception 'İstenmeyen talep ile açılamaz'; end if;
  if r.last_message_at < now() - interval '90 days' then raise exception 'Talep 90 günden eski'; end if;
  select p.id, u.email::text into who, mail from public.profiles p join auth.users u on u.id = p.id
   where p.family_id = p_family and lower(u.email::text) = lower(btrim(r.email)) limit 1;
  if who is null then raise exception 'Bu talep bu ailenin kayıtlı bir ebeveyn adresinden gelmemiş' using errcode = 'P0001', hint = 'not_parent'; end if;
  if not exists (select 1 from public.support_messages x
                  where x.request_id = r.id and x.direction = 'in' and x.auth = 'pass'
                    and lower(btrim(x.from_email)) = lower(btrim(mail))) then
    raise exception 'Talepte ebeveynin kayıtlı adresinden doğrulanmış bir e-posta yok; formdan geldiyse yanıtımıza o adresten yanıt vermesini iste'
      using errcode = 'P0001', hint = 'needs_email';
  end if;
  for k in update public.support_access set closed_at = now() where family_id = p_family and admin_id = me and closed_at is null and expires_at > now() returning id, request_ref loop
    perform public.admin_log(me, 'support.access_close', 'family', p_family::text, 'Yeni erişim açıldığı için kapandı (' || k.request_ref || ')', null, jsonb_build_object('access', k.id));
  end loop;
  insert into public.support_access (family_id, request_id, request_ref, parent_id, behavior, admin_id, reason, expires_at)
  values (p_family, r.id, r.ref, who, coalesce(p_behavior, false), me, left(btrim(coalesce(p_reason, '')), 500), now() + interval '24 hours')
  returning id into aid;
  perform public.admin_log(me, 'support.access_open', 'family', p_family::text, p_reason, null,
                           jsonb_build_object('ref', r.ref, 'behavior', coalesce(p_behavior, false), 'access', aid));
  -- Aileye bildirim yok (Oguz, 26 Aralık 2026). Ebeveyn isterse açılışların listesi (tarih, talep no) verilir.
  return aid;
end $function$;

create or replace function public.admin_support_update(p_id uuid, p_status text, p_note text, p_reason text, p_topic text DEFAULT NULL::text, p_expected_updated_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  me uuid := public.admin_require(array['support']);
  old record;
  st text;
  tp text;
begin
  if p_status is not null and p_status not in ('new', 'in_progress', 'answered', 'closed', 'spam') then raise exception 'Geçersiz durum'; end if;
  if p_topic is not null and p_topic not in ('account', 'subscription', 'bug', 'privacy', 'clinic', 'other') then
    raise exception 'Geçersiz konu';
  end if;
  if char_length(coalesce(p_note, '')) > 2000 then raise exception 'Not en çok 2000 karakter'; end if;
  select * into old from public.support_requests where id = p_id for update;
  if not found then raise exception 'Talep bulunamadı'; end if;
  if p_expected_updated_at is not null and old.updated_at is distinct from p_expected_updated_at then
    raise exception 'Talep bu arada değişti (yeni ileti ya da başka bir ekip üyesi). Sayfayı yenileyip yeniden dene.' using hint = 'support_conflict';
  end if;
  st := coalesce(p_status, old.status);
  tp := coalesce(p_topic, old.topic);
  update public.support_requests
     set status = st, topic = tp, note = case when p_note is null then note else nullif(trim(p_note), '') end, handled_by = me, updated_at = now(),
         answered_at = case when st = 'answered' then coalesce(answered_at, now()) else answered_at end
   where id = p_id;
  perform public.admin_log(me, 'support.update', 'system', 'support:' || old.ref, p_reason,
                           jsonb_build_object('status', old.status, 'topic', old.topic), jsonb_build_object('status', st, 'topic', tp));
end $function$;

create or replace function public.admin_breach_save(p_id uuid, p_fields jsonb, p_outcome text, p_outcome_note text, p_seen timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare me uuid := public.admin_require(array['owner']); b public.breach_log%rowtype; f jsonb := coalesce(p_fields, '{}'::jsonb);
begin
  select * into b from public.breach_log where id = p_id for update;
  if not found then raise exception 'Olay kaydı bulunamadı'; end if;
  if b.closed_at is not null or b.updated_at is distinct from p_seen then raise exception 'Kayıt arada değişti; sayfayı yenile' using errcode = 'P0001', hint = 'edit_conflict'; end if;
  if p_outcome is not null and p_outcome not in ('reported', 'not_needed') then raise exception 'Geçersiz sonuç'; end if;
  if p_outcome = 'not_needed' and char_length(btrim(coalesce(p_outcome_note, ''))) < 10 then raise exception 'Bildirim gerekmediyse gerekçesini yaz'; end if;
  if char_length(btrim(coalesce(f ->> 'what', b.what))) < 5 then raise exception 'Ne olduğunu kısaca yaz'; end if;
  update public.breach_log set
    what = left(btrim(coalesce(f ->> 'what', what)), 3000), data_kinds = left(btrim(coalesce(f ->> 'data_kinds', data_kinds)), 1000),
    people = case when f ? 'people' then nullif(f ->> 'people', '')::integer else people end, severity = coalesce(f ->> 'severity', severity),
    measures = left(btrim(coalesce(f ->> 'measures', measures)), 3000), outcome = p_outcome, outcome_note = case when p_outcome_note is null then outcome_note else left(nullif(btrim(p_outcome_note), ''), 1000) end,
    closed_at = case when p_outcome is not null then now() end, admin_id = me, updated_at = clock_timestamp()
   where id = p_id;
  perform public.admin_log(me, case when p_outcome is null then 'breach.save' else 'breach.close' end, 'system', b.no, coalesce(nullif(btrim(p_outcome_note), ''), 'Olay kaydı güncellendi'), null, jsonb_build_object('outcome', p_outcome));
end $function$;

create or replace function public.admin_insight_action_cancel(p_id uuid, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare me uuid := public.admin_require(array['owner']); a public.insight_actions%rowtype;
begin
  select * into a from public.insight_actions where id = p_id for update;
  if a.id is null then raise exception 'Kayıt bulunamadı'; end if;
  if a.verdict <> 'waiting' then raise exception 'Ölçümü bitmiş kayıt silinemez'; end if;
  delete from public.insight_actions where id = p_id;
  update public.insights set status = 'new' where id = a.insight_id and status = 'done' and a.verdict = 'waiting';
  perform public.admin_log(me, 'insight.action_cancel', 'system', 'insight_action:' || p_id, p_reason, jsonb_build_object('title', a.title, 'done_on', a.done_on, 'verdict', a.verdict), null);
end $function$;

create or replace function public.admin_verification_suspend(p_clinician uuid, p_note text, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  me uuid := public.admin_require(array['support']);
begin
  perform 1 from public.clinicians where id = p_clinician and verified_at is not null for update;   -- aynı anda iki askıya alma: ikincisi bulamaz
  if not found then
    raise exception 'Uzmanın rozeti yok';
  end if;
  update public.clinicians set verified_profession = null, verified_at = null where id = p_clinician;
  update public.clinician_verifications set status = 'suspended', reason = 'other', note = left(nullif(btrim(coalesce(p_note, '')), ''), 300)
   where clinician_id = p_clinician and status = 'approved';
  perform public.notify(p_clinician, 'clinic', 'verification_suspended', 'Belge rozetin askıya alındı',
    left(coalesce(nullif(btrim(coalesce(p_note, '')), ''), 'Ayrıntı için destek ekibine yaz.'), 300), '{}'::jsonb);
  perform public.admin_log(me, 'verification.suspend', 'user', p_clinician::text, p_reason, null, null);
end $function$;

create or replace function public.admin_support_canned_save(p_id uuid, p_title text, p_body text, p_position integer, p_reason text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  me uuid := public.admin_require(array['support']);
  t text := public.support_clean_line(p_title, 81);
  b text := public.support_clean_body(p_body, 5001);
  old public.support_canned_replies%rowtype;
  pos integer;
  rid uuid;
begin
  if t = '' or char_length(t) > 80 then raise exception 'Başlık 1–80 karakter olmalı'; end if;
  if b = '' or char_length(b) > 5000 then raise exception 'Metin 1–5000 karakter olmalı'; end if;
  if p_position is not null and p_position not between 0 and 10000 then raise exception 'Geçersiz sıra'; end if;
  if p_id is null then
    perform pg_advisory_xact_lock(hashtext('support_canned_save'));
    if (select count(*) from public.support_canned_replies) >= 100 then raise exception 'En çok 100 hazır yanıt'; end if;
    pos := coalesce(p_position, (select coalesce(max(position), 0) + 1 from public.support_canned_replies));
    insert into public.support_canned_replies (title, body, position) values (t, b, least(pos, 10000)) returning id into rid;
    perform public.admin_log(me, 'support.canned_save', 'system', 'support_canned:' || rid, p_reason,
                             null, jsonb_build_object('title', t, 'position', least(pos, 10000)));
  else
    select * into old from public.support_canned_replies where id = p_id for update;
    if not found then raise exception 'Hazır yanıt bulunamadı'; end if;
    pos := coalesce(p_position, old.position);
    update public.support_canned_replies set title = t, body = b, position = pos, updated_at = now() where id = p_id;
    rid := p_id;
    perform public.admin_log(me, 'support.canned_save', 'system', 'support_canned:' || rid, p_reason,
                             jsonb_build_object('title', old.title, 'position', old.position), jsonb_build_object('title', t, 'position', pos));
  end if;
  return rid;
end $function$;

create or replace function public.clinic_invite_email_take(p_code text, p_user uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  me public.clinicians%rowtype;
  inv public.clinic_invites%rowtype;
  c public.clinics%rowtype;
  rl text;
  th text;
  pl text;
  cap integer;
  used integer;
  mine integer;
  mine_day integer;
  fresh boolean;
begin
  select * into me from public.clinicians where id = p_user;
  if not found then return jsonb_build_object('error', 'not_found'); end if;
  select * into inv from public.clinic_invites where code = upper(trim(coalesce(p_code, ''))) and kind = 'family' for update;
  if found then rl := public.clinic_member_role(inv.clinic_id, me.id); end if;
  if not found or rl is null or not (inv.clinician_id = me.id or rl = 'owner') then
    return jsonb_build_object('error', 'not_found');
  end if;
  select * into c from public.clinics where id = inv.clinic_id;
  if not (public.clinic_usable(c.id) and (rl = 'owner' or c.seat_limit > 1)) then return jsonb_build_object('error', 'no_access'); end if;
  if inv.parent_email is null then return jsonb_build_object('error', 'no_email'); end if;
  if inv.revoked_at is not null or inv.declined_at is not null or inv.used_at is not null or inv.claimed_at is not null then
    return jsonb_build_object('error', 'closed');
  end if;
  if inv.expires_at <= now() then return jsonb_build_object('error', 'expired'); end if;
  if inv.email_count >= 3 then return jsonb_build_object('error', 'limit_invite'); end if;
  if inv.email_sent_at > now() - interval '60 seconds' then return jsonb_build_object('error', 'too_soon'); end if;
  if (select count(*) from public.clinic_invites
       where clinician_id = me.id and code <> inv.code and email_sent_at > now() - interval '1 day') >= 30 then
    return jsonb_build_object('error', 'limit_day');
  end if;
  -- Gönderim sınırları (bütün kliniklerden bağımsız; kötüye kullanım: sistem göndericisiyle toplu e-posta)
  delete from public.invite_email_sends where at < now() - interval '8 days';
  th := public.invite_email_to_hash(inv.parent_email);
  -- Sistem payı ikiye ayrılır: yeni açılmış hesaplar (ucuza çoğaltılabilir) yerleşik hesapların payını tüketemez.
  -- Yerleşik = uzman hesabı 7 günden eski (clinicians.created_at; uzman değiştiremez, yalnız ad ve unvan yazılabilir) YA DA
  -- davetin kliniği ücretli pakette (plan small/business/custom yönetimden, solo/clinic süresi işleyen mağaza aboneliği;
  -- bu sütunları yalnız sunucu yazar). Kabul edilmiş aile bağı ölçüt DEĞİL: saldırgan kendi ebeveyn hesabıyla kendi davetini
  -- kabul ederek ucuza üretebilir. Ücretsiz deneme (trial) yerleşik sayılmaz.
  pl := case when me.created_at <= now() - interval '7 days'
               or c.plan in ('small', 'business', 'custom')
               or (c.plan in ('solo', 'clinic') and c.period_end > now())
             then 'main' else 'new' end;
  cap := case when pl = 'main' then 200 else 60 end;
  fresh := me.created_at > now() - interval '24 hours';
  -- Sayım ve kayıt yarışsız: davet satırı kilidi yalnız aynı daveti korur; farklı davetlerden paralel gönderimler sayaçları
  -- aşmasın diye alıcı, uzman ve pay kilitlenir. Sıra sabit (davet satırı → alıcı → uzman → pay; kilitlenme yok). Pay kilidi
  -- her gönderimde alınır (gönderimler sıraya girer, hacim saatte en çok ~350; aşım payı yok). Bütün sayımlar pay kilidinden sonra.
  perform pg_advisory_xact_lock(hashtext('invite:to'), hashtext(th));
  perform pg_advisory_xact_lock(hashtext('invite:clinician'), hashtext(me.id::text));
  perform pg_advisory_xact_lock(hashtext('invite:pool'), hashtext(pl));
  select count(*) into used from public.invite_email_sends where pool = pl and at > now() - interval '1 hour';
  select count(*) into mine from public.invite_email_sends where clinician_id = me.id;
  select count(*) into mine_day from public.invite_email_sends where clinician_id = me.id and at > now() - interval '24 hours';
  -- Yeni hesap payı (60) birkaç kendi açılmış hesapla doldurulabilir: yerleşik olmayan hesabın (deneme süresindeki gerçek
  -- uzman da: 1.–7. gün) kayan 24 saatteki ilk 2 gönderimi pay dolu diye reddedilmez (gerçek yeni uzman her gün davetini
  -- gönderebilsin); paya sayılır, sert tavan saatte 150. Sonrası olağan 60. Hesap başına sınırlar (ilk 24 saatte 5, sonra
  -- 24 saatte 20) aşağıda, değişmedi.
  if used >= cap and not (pl = 'new' and mine_day < 2 and used < 150) then
    return jsonb_build_object('error', 'rate_global');
  end if;
  -- Alıcı: 24 saatte 3 (bir davet en çok 3 kez gönderilir, hepsi sığar), 7 günde 6
  if (select count(*) from public.invite_email_sends where to_hash = th and at > now() - interval '24 hours') >= 3
     or (select count(*) from public.invite_email_sends where to_hash = th and at > now() - interval '7 days') >= 6 then
    return jsonb_build_object('error', 'rate_recipient');
  end if;
  if mine_day >= 20 or (fresh and mine >= 5) then
    return jsonb_build_object('error', 'rate_clinician');
  end if;
  insert into public.invite_email_sends (clinician_id, code, to_hash, pool) values (me.id, inv.code, th, pl);
  update public.clinic_invites
     set email_count = email_count + 1, email_sent_at = now(), email_status = 'sending', channel = 'email'
   where code = inv.code;
  -- davetli aile kendi ailesine bağlamadan çocuk önerisi ve uzmanın notu e-postaya girmez
  return jsonb_build_object('attempt', inv.email_count + 1, 'code', inv.code, 'token', inv.token, 'expires_at', inv.expires_at, 'to', inv.parent_email,
                            'clinician', me.name, 'title', me.title, 'clinic', c.name, 'independent', c.personal_of is not null);
end $function$;

create or replace function public.media_trash_add(p_bucket text, p_path text, p_family uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 set search_path = ''
AS $function$
  insert into public.storage_trash (bucket, path)
  select p_bucket, p_path
   where p_family is not null and p_path is not null and char_length(p_path) <= 1024
     and left(p_path, 37) = p_family::text || '/' and position('..' in p_path) = 0
$function$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
