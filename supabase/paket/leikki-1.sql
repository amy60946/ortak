-- leikki-1: 22 dosya, tek işlem. ÜRETİLEN DOSYA, elle değiştirilmez (tools/birlesik_sql.py).
-- Bir yerde hata çıkarsa hiçbiri uygulanmaz. Tekrar çalıştırılabilir.
begin;
set local lock_timeout = '15s';   -- meşgul tabloda uzun beklemez, hata verip geri alır

-- ==== 1/22 20261227200000_approval_queue_fixes.sql ====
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

-- ==== 2/22 20261227210000_panel_analysis_fixes.sql ====
-- Yönetim paneli hata turu, 2. bölüm (27 Aralık 2026): Müşteriler, Huni, Öneriler, Analiz.
-- Yalnız var olan işlevlerin gövdesi değişir; imza, tablo ve yetki aynı kalır. Tekrar çalıştırılabilir. Test: test_panel_analysis_fixes.sql.

-- 1. Müşteriler: boş değer her sıralamada sonda; aktif gün en çok 30; ebeveyn, takma adı varken gerçek adıyla da bulunur; klinikte "Bitiş" görünen tarihe göre
--    Uzman bağlantısı listelerden çıktı: çocuğun uzmana bağlı olması dolaylı sağlık bilgisidir (hukuk_notlari AD); yalnız tek ailenin ekranında görünür.
create or replace function public.admin_customers(p_app text, p_segment text default 'all', p_q text default '',
                                                  p_sort text default 'created_at', p_desc boolean default true,
                                                  p_limit integer default 50, p_offset integer default 0)
returns json language plpgsql stable security definer set search_path = '' as $$
declare
  q text := lower(btrim(coalesce(p_q, '')));
  qq text;
  lim integer := least(greatest(coalesce(p_limit, 50), 1), 500);
  off integer := greatest(coalesce(p_offset, 0), 0);
  seg text := coalesce(nullif(p_segment, ''), 'all');
  srt text := coalesce(nullif(p_sort, ''), 'created_at');
  allowed text[];
  segs text[];
  d30 timestamptz := now() - interval '30 days';
  lim_free integer := coalesce((select (c.value ->> 'max_families')::int from public.app_config c where c.key = 'clinic_free'), 5);
  rows jsonb;
begin
  perform public.admin_require();
  if p_app not in ('parent', 'child', 'clinic') then raise exception 'Geçersiz uygulama'; end if;
  qq := '%' || replace(replace(replace(q, '\', '\\'), '%', '\%'), '_', '\_') || '%';

  if p_app = 'parent' then
    allowed := array['created_at', 'name', 'state', 'trial_ends_at', 'period_end', 'children', 'linked', 'last_seen',
                     'active_days_30', 'tasks_30', 'approved_30', 'pending_reviews'];
    segs := array['all', 'new', 'trial', 'trial_ending', 'premium', 'clinic', 'expired', 'pending', 'inactive', 'at_risk', 'no_child', 'no_device'];
    with f as materialized (
      select fa.id, fa.name, fa.created_at, public.family_access_of(fa.id) as acc,
             (select jsonb_agg(jsonb_build_object('id', p.id, 'name', coalesce(nullif(p.nickname, ''), p.name), 'email', u.email::text)
                                order by p.created_at)
                from public.profiles p left join auth.users u on u.id = p.id where p.family_id = fa.id) as parents,
              (select string_agg(p.name, ' ') from public.profiles p where p.family_id = fa.id and nullif(p.nickname, '') is not null) as parents_hay,
             (select count(*) from public.children c where c.family_id = fa.id) as children,
             (select count(*) from public.children c where c.family_id = fa.id and c.user_id is not null) as linked,
             (select max(a.last_seen_at) from public.user_activity a join public.profiles p on p.id = a.user_id
               where p.family_id = fa.id and a.app = 'parent') as last_seen,
             (select count(distinct d.day) from public.activity_days d join public.profiles p on p.id = d.user_id
               where p.family_id = fa.id and d.app = 'parent' and d.day > current_date - 30) as active_days_30,
             (select count(*) from public.tasks t where t.family_id = fa.id and t.created_at >= d30) as tasks_30,
             (select count(*) from public.completions c where c.family_id = fa.id and c.status = 'approved' and c.created_at >= d30) as approved_30,
             (select count(*) from public.completions c where c.family_id = fa.id and c.status = 'pending') as pending_reviews,
             exists (select 1 from public.push_tokens t join public.profiles p on p.id = t.user_id
                      where p.family_id = fa.id and t.app = 'parent') as push
        from public.families fa
    ), r as (
      select jsonb_build_object(
               'id', f.id, 'name', f.name, 'created_at', f.created_at, 'parents', coalesce(f.parents, '[]'::jsonb),
               'state', f.acc ->> 'state', 'plan', f.acc ->> 'plan', 'trial_ends_at', f.acc -> 'trial_ends_at',
               'days_left', f.acc -> 'days_left', 'period_end', f.acc -> 'period_end', 'auto_renew', f.acc -> 'auto_renew',
               'children', f.children, 'linked', f.linked, 'last_seen', f.last_seen, 'active_days_30', f.active_days_30,
               'tasks_30', f.tasks_30, 'approved_30', f.approved_30, 'pending_reviews', f.pending_reviews,
               'push', f.push) as j,
             array_remove(array[
               'all',
               case when f.created_at >= now() - interval '7 days' then 'new' end,
               case when f.acc ->> 'state' = 'trial' then 'trial' end,
               case when f.acc ->> 'state' = 'trial' and coalesce((f.acc ->> 'days_left')::int, 99) <= 3 then 'trial_ending' end,
               case when f.acc ->> 'state' = 'premium' then 'premium' end,
               case when f.acc ->> 'state' = 'clinic' then 'clinic' end,
               case when f.acc ->> 'state' = 'expired' then 'expired' end,
               case when f.acc ->> 'state' = 'pending' then 'pending' end,
               case when f.last_seen is null or f.last_seen < now() - interval '14 days' then 'inactive' end,
               case when f.acc ->> 'state' in ('trial', 'premium') and (f.last_seen is null or f.last_seen < now() - interval '7 days') then 'at_risk' end,
               case when f.children = 0 then 'no_child' end,
               case when f.children > 0 and f.linked = 0 then 'no_device' end], null) as tags,
             lower(coalesce(f.name, '') || ' ' || f.id::text || ' ' ||
                   coalesce((select string_agg(coalesce(x ->> 'name', '') || ' ' || coalesce(x ->> 'email', ''), ' ')
                               from jsonb_array_elements(f.parents) x), '') || ' ' || coalesce(f.parents_hay, '')) as hay
        from f
    )
    select jsonb_build_object(
      'total', (select count(*) from r where seg = any(r.tags) and (q = '' or r.hay like qq)),
      'segments', (select jsonb_object_agg(s, coalesce(z.n, 0)) from unnest(segs) s left join (select t, count(*) as n from r, unnest(r.tags) t where q = '' or r.hay like qq group by 1) z on z.t = s),
      'rows', coalesce((select jsonb_agg(x.j) from (
          select r.j from r where seg = any(r.tags) and (q = '' or r.hay like qq)
           order by case when p_desc then nullif(r.j -> srt, 'null'::jsonb) end desc nulls last, case when not p_desc then nullif(r.j -> srt, 'null'::jsonb) end asc nulls last, r.j ->> 'id'
           limit lim offset off) x), '[]'::jsonb))
      into rows;

  elsif p_app = 'child' then
    allowed := array['created_at', 'name', 'family', 'age_band', 'last_seen', 'active_days_30', 'level', 'coins', 'done_30', 'approved_30'];
    segs := array['all', 'new', 'linked', 'unlinked', 'active_7', 'inactive'];
    with c as materialized (
      select ch.id, ch.name, ch.avatar, ch.age_band, ch.created_at, ch.family_id, fa.name as family, ch.user_id is not null as linked,
             (select a.last_seen_at from public.user_activity a where a.user_id = ch.user_id and a.app = 'child') as last_seen,
             (select a.app_version from public.user_activity a where a.user_id = ch.user_id and a.app = 'child') as app_version,
             (select count(distinct d.day) from public.activity_days d where d.user_id = ch.user_id and d.app = 'child' and d.day > current_date - 30) as active_days_30,
             public.child_level(ch.id) as level,
             (select coalesce(sum(l.amount), 0) from public.coin_ledger l where l.child_id = ch.id) as coins,
             (select count(*) from public.completions m where m.child_id = ch.id and m.child_done_at >= d30) as done_30,
             (select count(*) from public.completions m where m.child_id = ch.id and m.status = 'approved' and m.created_at >= d30) as approved_30,
             (select string_agg(coalesce(u.email::text, '') || ' ' || coalesce(p.nickname, '') || ' ' || coalesce(p.name, ''), ' ')
                from public.profiles p left join auth.users u on u.id = p.id where p.family_id = ch.family_id) as parents_hay
        from public.children ch join public.families fa on fa.id = ch.family_id
    ), r as (
      select jsonb_build_object(
               'id', c.id, 'name', c.name, 'avatar', c.avatar, 'age_band', c.age_band, 'created_at', c.created_at,
               'family_id', c.family_id, 'family', c.family, 'linked', c.linked, 'last_seen', c.last_seen, 'app_version', c.app_version,
               'active_days_30', c.active_days_30, 'level', c.level, 'coins', c.coins, 'done_30', c.done_30,
               'approved_30', c.approved_30) as j,
             array_remove(array[
               'all',
               case when c.created_at >= now() - interval '7 days' then 'new' end,
               case when c.linked then 'linked' else 'unlinked' end,
               case when c.last_seen >= now() - interval '7 days' then 'active_7' end,
               case when c.linked and (c.last_seen is null or c.last_seen < now() - interval '14 days') then 'inactive' end], null) as tags,
             lower(coalesce(c.name, '') || ' ' || coalesce(c.family, '') || ' ' || c.id::text || ' ' || coalesce(c.parents_hay, '')) as hay
        from c
    )
    select jsonb_build_object(
      'total', (select count(*) from r where seg = any(r.tags) and (q = '' or r.hay like qq)),
      'segments', (select jsonb_object_agg(s, coalesce(z.n, 0)) from unnest(segs) s left join (select t, count(*) as n from r, unnest(r.tags) t where q = '' or r.hay like qq group by 1) z on z.t = s),
      'rows', coalesce((select jsonb_agg(x.j) from (
          select r.j from r where seg = any(r.tags) and (q = '' or r.hay like qq)
           order by case when p_desc then nullif(r.j -> srt, 'null'::jsonb) end desc nulls last, case when not p_desc then nullif(r.j -> srt, 'null'::jsonb) end asc nulls last, r.j ->> 'id'
           limit lim offset off) x), '[]'::jsonb))
      into rows;

  else
    allowed := array['created_at', 'name', 'state', 'trial_ends_at', 'period_end', 'ends_at', 'members', 'clients', 'families', 'locked',
                     'invites_30', 'shared_30', 'suggestions_30', 'notes_30', 'last_seen', 'active_days_30'];
    segs := array['all', 'new', 'trial', 'trial_ending', 'paid', 'manual', 'free', 'over_limit', 'expired', 'no_clients',
                  'inactive', 'at_risk'];
    with k as materialized (
      select cl.id, cl.name, cl.plan, cl.seat_limit, cl.created_at, cl.trial_ends_at, cl.period_end,
             public.clinic_billing_state(cl.id) as state,
             (select jsonb_build_object('id', m.id, 'name', m.name, 'email', u.email::text)
                from public.clinic_members cm join public.clinicians m on m.id = cm.clinician_id
                left join auth.users u on u.id = m.id
               where cm.clinic_id = cl.id and cm.status = 'active' order by (cm.role <> 'owner'), cm.joined_at limit 1) as owner,
             (select count(*) from public.clinic_members cm where cm.clinic_id = cl.id and cm.status = 'active') as members,
             (select count(*) from public.clinic_members cm join public.clinicians m on m.id = cm.clinician_id
               where cm.clinic_id = cl.id and cm.status = 'active' and m.verified_at is not null) as verified,
             (select count(distinct l.child_id) from public.clinic_links l where l.clinic_id = cl.id and l.status = 'active') as clients,
             (select count(distinct l.family_id) from public.clinic_links l where l.clinic_id = cl.id and l.status = 'active') as families,
             (select count(*) from public.clinic_invites i where i.clinic_id = cl.id and i.kind = 'family' and i.created_at >= d30) as invites_30,
             (select count(*) from public.clinic_invites i where i.clinic_id = cl.id and i.kind = 'family' and i.used_at >= d30) as shared_30,
             (select count(*) from public.clinic_task_suggestions s where s.clinic_id = cl.id and s.created_at >= d30) as suggestions_30,
             (select count(*) from public.clinic_notes n where n.clinic_id = cl.id and n.created_at >= d30) as notes_30,
             (select max(a.last_seen_at) from public.user_activity a join public.clinic_members cm on cm.clinician_id = a.user_id
               where cm.clinic_id = cl.id and cm.status = 'active' and a.app = 'clinic') as last_seen,
             (select count(distinct d.day) from public.activity_days d join public.clinic_members cm on cm.clinician_id = d.user_id
               where cm.clinic_id = cl.id and cm.status = 'active' and d.app = 'clinic' and d.day > current_date - 30) as active_days_30,
             (select string_agg(coalesce(m.name, '') || ' ' || coalesce(u.email::text, ''), ' ')
                from public.clinic_members cm join public.clinicians m on m.id = cm.clinician_id
                left join auth.users u on u.id = m.id where cm.clinic_id = cl.id and cm.status = 'active') as members_hay
        from public.clinics cl
    ), k2 as (
      select k.*, case when k.state = 'free' then lim_free end as family_limit,
             case when k.state = 'free' then greatest(k.families - lim_free, 0) else 0 end as locked
        from k
    ), r as (
      select jsonb_build_object(
               'id', k2.id, 'name', k2.name, 'plan', k2.plan, 'state', k2.state, 'created_at', k2.created_at,
               'trial_ends_at', k2.trial_ends_at, 'period_end', k2.period_end,
                'ends_at', case when k2.state = 'trial' then k2.trial_ends_at else k2.period_end end, 'seat_limit', k2.seat_limit,
               'owner', k2.owner, 'members', k2.members, 'verified', k2.verified, 'clients', k2.clients,
               'families', k2.families, 'locked', k2.locked, 'family_limit', k2.family_limit,
               'invites_30', k2.invites_30, 'shared_30', k2.shared_30, 'suggestions_30', k2.suggestions_30,
               'notes_30', k2.notes_30, 'last_seen', k2.last_seen, 'active_days_30', k2.active_days_30) as j,
             array_remove(array[
               'all',
               case when k2.created_at >= now() - interval '7 days' then 'new' end,
               case when k2.state = 'trial' then 'trial' end,
               case when k2.state = 'trial' and k2.trial_ends_at <= now() + interval '3 days' then 'trial_ending' end,
               case when k2.state = 'paid' then 'paid' end,
               case when k2.state = 'manual' then 'manual' end,
               case when k2.state = 'free' then 'free' end,
               case when k2.locked > 0 then 'over_limit' end,
               case when k2.state = 'expired' then 'expired' end,
               case when k2.clients = 0 then 'no_clients' end,
               case when k2.last_seen is null or k2.last_seen < now() - interval '14 days' then 'inactive' end,
               case when k2.state in ('trial', 'paid') and (k2.last_seen is null or k2.last_seen < now() - interval '7 days') then 'at_risk' end], null) as tags,
             lower(coalesce(k2.name, '') || ' ' || k2.id::text || ' ' || coalesce(k2.members_hay, '')) as hay
        from k2
    )
    select jsonb_build_object(
      'total', (select count(*) from r where seg = any(r.tags) and (q = '' or r.hay like qq)),
      'segments', (select jsonb_object_agg(s, coalesce(z.n, 0)) from unnest(segs) s left join (select t, count(*) as n from r, unnest(r.tags) t where q = '' or r.hay like qq group by 1) z on z.t = s),
      'rows', coalesce((select jsonb_agg(x.j) from (
          select r.j from r where seg = any(r.tags) and (q = '' or r.hay like qq)
           order by case when p_desc then nullif(r.j -> srt, 'null'::jsonb) end desc nulls last, case when not p_desc then nullif(r.j -> srt, 'null'::jsonb) end asc nulls last, r.j ->> 'id'
           limit lim offset off) x), '[]'::jsonb))
      into rows;
  end if;

  if not (srt = any(allowed)) then raise exception 'Geçersiz sıralama: %', srt; end if;
  if not (seg = any(segs)) then raise exception 'Geçersiz kesim: %', seg; end if;
  return rows::json;
end $$;

-- 2. Özet sayıları: "aktif çocuk" seçilen gün sayısı kadar sayılır (bir gün fazla değil), DAU/WAU/MAU ile aynı ölçü
create or replace function public.admin_kpi_summary(p_days integer default 30)
returns json language plpgsql stable security definer set search_path = '' as $$
declare
  d integer := least(greatest(coalesce(p_days, 30), 1), 365);
  since timestamptz := now() - make_interval(days => d);
  cfg jsonb := coalesce((select value from public.app_config where key = 'kpi'), '{}'::jsonb);
  bcfg jsonb := public.billing_config();
  fee numeric := 1 - coalesce((cfg ->> 'store_fee_pct')::numeric, 15) / 100;
  rc numeric := 1 - coalesce((cfg ->> 'revenuecat_pct')::numeric, 1) / 100;
  pm integer; py integer; mrr_parent numeric; mrr_clinic numeric;
  trial_ended integer; trial_paid integer;
begin
  perform public.admin_require();
  select count(*) filter (where billing = 'monthly'), count(*) filter (where billing = 'yearly') into pm, py
    from public.family_subscriptions
   where source = 'store' and plan = 'premium' and status in ('active', 'grace', 'canceled') and (period_end is null or period_end > now());
  mrr_parent := pm * coalesce((cfg ->> 'parent_monthly_try')::numeric, 0) + py * coalesce((cfg ->> 'parent_yearly_try')::numeric, 0) / 12;
  select coalesce(sum(case when p.period = 'monthly' then p.price_try else p.price_try / 12 end), 0) into mrr_clinic
    from public.billing_subscriptions s join public.billing_plans p on p.id = s.plan_id
   where s.source <> 'manual' and s.status in ('active', 'canceled') and s.period_end > now();
  -- Denemesi son d günde biten aileler ve bunlardan bugün mağaza premium olanlar
  select count(*), count(*) filter (where exists (select 1 from public.family_subscriptions s where s.family_id = f.id
                                                    and s.source = 'store' and s.plan = 'premium'))
    into trial_ended, trial_paid
    from public.families f
   where f.trial_started_at is not null
     and f.trial_started_at + make_interval(days => (bcfg ->> 'trial_days')::int) between since and now();

  return json_build_object(
    'days', d,
    'totals', json_build_object(
      'families', (select count(*) from public.families),
      'parents', (select count(*) from public.profiles),
      'children', (select count(*) from public.children),
      'children_linked', (select count(*) from public.children where user_id is not null),
      'clinics', (select count(*) from public.clinics),
      'clinicians', (select count(*) from public.clinicians)),
    'active', (select coalesce(json_object_agg(x.app, json_build_object('dau', x.dau, 'wau', x.wau, 'mau', x.mau,
                 'stickiness', case when x.mau > 0 then round(x.dau::numeric / x.mau, 3) end)), '{}')
                 from (select a.app,
                              count(distinct a.user_id) filter (where a.day = current_date) as dau,
                              count(distinct a.user_id) filter (where a.day > current_date - 7) as wau,
                              count(distinct a.user_id) filter (where a.day > current_date - 30) as mau
                         from public.activity_days a where a.day > current_date - 30 group by a.app) x),
    'new', json_build_object(
      'families', (select count(*) from public.families where created_at >= since),
      'children_linked', (select count(*) from public.user_activity where app = 'child' and first_seen_at >= since),
      'clinics', (select count(*) from public.clinics where created_at >= since),
      'clinicians', (select count(*) from public.clinicians where created_at >= since)),
    'revenue', json_build_object(
      'parent_monthly', pm, 'parent_yearly', py,
      'parent_manual', (select count(*) from public.family_subscriptions where source = 'manual' and plan = 'premium'
                          and (period_end is null or period_end > now())),
      'clinic_paid', (select count(distinct s.clinic_id) from public.billing_subscriptions s
                        where s.source <> 'manual' and s.status in ('active', 'canceled') and s.period_end > now()),
      'clinic_manual', (select count(distinct s.clinic_id) from public.billing_subscriptions s
                          where s.source = 'manual' and s.status in ('active', 'canceled') and s.period_end > now()),
      'clinic_trial', (select count(*) from public.clinics where plan = 'trial' and trial_ends_at > now()),
      'mrr_gross_try', round(mrr_parent + mrr_clinic, 2),
      'mrr_net_try', round((mrr_parent + mrr_clinic) * fee * rc, 2),
      'parent_prices_set', coalesce((cfg ->> 'parent_monthly_try')::numeric, 0) > 0),
    'trial', json_build_object(
      'families_in_trial', (select count(*) from public.families f where f.trial_started_at is not null
                              and f.trial_started_at + make_interval(days => (bcfg ->> 'trial_days')::int) > now()),
      'ended', trial_ended, 'converted', trial_paid,
      'conversion', case when trial_ended > 0 then round(trial_paid::numeric / trial_ended, 3) end),
    'churn', json_build_object(
      'parent', (select count(*) from public.family_subscriptions where source = 'store' and status in ('expired', 'refunded')
                   and updated_at >= since),
      'parent_refunds', (select count(*) from public.family_subscriptions where source = 'store' and status = 'refunded'
                           and updated_at >= since),
      'clinic', (select count(distinct clinic_id) from public.billing_events where kind in ('apply:expired', 'apply:refunded')
                   and source <> 'manual' and created_at >= since)),
    'engagement', json_build_object(
      'tasks_created', (select count(*) from public.tasks where created_at >= since),
      'completions', (select count(*) from public.completions where created_at >= since),
      'approved', (select count(*) from public.completions where created_at >= since and status = 'approved'),
      'approval_rate', (select case when count(*) > 0 then round(count(*) filter (where status = 'approved')::numeric / count(*), 3) end
                          from public.completions where created_at >= since),
      'median_review_minutes', (select round((percentile_cont(0.5) within group (
                                   order by extract(epoch from reviewed_at - coalesce(child_done_at, created_at)) / 60))::numeric, 1)
                                  from public.completions where reviewed_at is not null and created_at >= since
                                   and isfinite(reviewed_at) and isfinite(created_at) and (child_done_at is null or isfinite(child_done_at))),
      'active_children', (select count(distinct user_id) from public.activity_days where app = 'child' and day > current_date - d),
      'notifications_read_rate', (select case when count(*) > 0 then round(count(read_at)::numeric / count(*), 3) end
                                    from public.notifications where created_at >= since),
      'push_users', (select count(distinct user_id) from public.push_tokens)),
    'clinic', json_build_object(
      'active_links', (select count(*) from public.clinic_links where status = 'active'),
      'clinics_with_clients', (select count(distinct clinic_id) from public.clinic_links where status = 'active'),
      'suggestions', (select count(*) from public.clinic_task_suggestions where created_at >= since),
      'notes', (select count(*) from public.clinic_notes where created_at >= since),
      'consent_revoked', (select count(*) from public.clinic_links where revoked_at >= since))
  );
end $$;

-- 3. Uygulama kartları: aynı düzeltme
create or replace function public.admin_kpi_apps(p_days integer default 30)
returns json language plpgsql stable security definer set search_path = '' as $$
declare
  d integer := least(greatest(coalesce(p_days, 30), 1), 365);
  since timestamptz := now() - make_interval(days => d);
  cfg jsonb := coalesce((select value from public.app_config where key = 'kpi'), '{}'::jsonb);
  bcfg jsonb := public.billing_config();
  net numeric := (1 - coalesce((cfg ->> 'store_fee_pct')::numeric, 15) / 100) * (1 - coalesce((cfg ->> 'revenuecat_pct')::numeric, 1) / 100);
  pm integer; py integer; mrr_p numeric; mrr_c numeric; t_end integer; t_paid integer;
begin
  perform public.admin_require();
  select count(*) filter (where billing = 'monthly'), count(*) filter (where billing = 'yearly') into pm, py
    from public.family_subscriptions
   where source = 'store' and plan = 'premium' and status in ('active', 'grace', 'canceled') and (period_end is null or period_end > now());
  mrr_p := pm * coalesce((cfg ->> 'parent_monthly_try')::numeric, 0) + py * coalesce((cfg ->> 'parent_yearly_try')::numeric, 0) / 12;
  select coalesce(sum(case when p.period = 'monthly' then p.price_try else p.price_try / 12 end), 0) into mrr_c
    from public.billing_subscriptions s join public.billing_plans p on p.id = s.plan_id
   where s.source <> 'manual' and s.status in ('active', 'canceled') and s.period_end > now();
  select count(*), count(*) filter (where exists (select 1 from public.family_subscriptions s where s.family_id = f.id
                                                    and s.source = 'store' and s.plan = 'premium'))
    into t_end, t_paid
    from public.families f
   where f.trial_started_at is not null
     and f.trial_started_at + make_interval(days => (bcfg ->> 'trial_days')::int) between since and now();

  return json_build_object(
    'days', d,
    'parent', json_build_object(
      'families', (select count(*) from public.families),
      'parents', (select count(*) from public.profiles),
      'new_families', (select count(*) from public.families where created_at >= since),
      'in_trial', (select count(*) from public.families f where f.trial_started_at is not null
                     and f.trial_started_at + make_interval(days => (bcfg ->> 'trial_days')::int) > now()),
      'trial_ended', t_end, 'trial_converted', t_paid,
      'trial_conversion', case when t_end > 0 then round(t_paid::numeric / t_end, 3) end,
      'subscribers_monthly', pm, 'subscribers_yearly', py,
      'manual_premium', (select count(*) from public.family_subscriptions where source = 'manual' and plan = 'premium'
                           and (period_end is null or period_end > now())),
      'mrr_gross_try', round(mrr_p, 2), 'mrr_net_try', round(mrr_p * net, 2),
      'prices_set', coalesce((cfg ->> 'parent_monthly_try')::numeric, 0) > 0,
      'churn', (select count(*) from public.family_subscriptions where source = 'store' and status in ('expired', 'refunded') and updated_at >= since),
      'refunds', (select count(*) from public.family_subscriptions where source = 'store' and status = 'refunded' and updated_at >= since),
      'tasks_created', (select count(*) from public.tasks where created_at >= since),
      'approved', (select count(*) from public.completions where created_at >= since and status = 'approved'),
      'approval_rate', (select case when count(*) > 0 then round(count(*) filter (where status = 'approved')::numeric / count(*), 3) end
                          from public.completions where created_at >= since),
      'median_review_minutes', (select round((percentile_cont(0.5) within group (
                                   order by extract(epoch from reviewed_at - coalesce(child_done_at, created_at)) / 60))::numeric, 1)
                                  from public.completions where reviewed_at is not null and created_at >= since
                                   and isfinite(reviewed_at) and isfinite(created_at) and (child_done_at is null or isfinite(child_done_at))),
      'rewards_given', (select count(*) from public.reward_requests where status = 'approved' and decided_at >= since),
      'families_with_clinic', (select count(distinct family_id) from public.clinic_links where status = 'active'),
      'notifications_read_rate', (select case when count(*) > 0 then round(count(read_at)::numeric / count(*), 3) end
                                    from public.notifications where app = 'parent' and created_at >= since),
      'push_users', (select count(distinct user_id) from public.push_tokens where app = 'parent')),
    'child', json_build_object(
      'children', (select count(*) from public.children),
      'linked', (select count(*) from public.children where user_id is not null),
      'new_linked', (select count(*) from public.user_activity where app = 'child' and first_seen_at >= since),
      'active', (select count(distinct user_id) from public.activity_days where app = 'child' and day > current_date - d),
      'done_marked', (select count(*) from public.completions where child_done_at >= since),
      'approved', (select count(*) from public.completions where created_at >= since and status = 'approved'),
      'reward_requests', (select count(*) from public.reward_requests where created_at >= since),
      'notifications_read_rate', (select case when count(*) > 0 then round(count(read_at)::numeric / count(*), 3) end
                                    from public.notifications where app = 'child' and created_at >= since),
      'push_users', (select count(distinct user_id) from public.push_tokens where app = 'child')),
    'clinic', json_build_object(
      'clinics', (select count(*) from public.clinics),
      'clinicians', (select count(*) from public.clinicians),
      'new_clinics', (select count(*) from public.clinics where created_at >= since),
      'new_clinicians', (select count(*) from public.clinicians where created_at >= since),
      'paid', (select count(distinct s.clinic_id) from public.billing_subscriptions s
                 where s.source <> 'manual' and s.status in ('active', 'canceled') and s.period_end > now()),
      'manual', (select count(distinct s.clinic_id) from public.billing_subscriptions s
                   where s.source = 'manual' and s.status in ('active', 'canceled') and s.period_end > now()),
      'in_trial', (select count(*) from public.clinics where plan = 'trial' and trial_ends_at > now()),
      'mrr_gross_try', round(mrr_c, 2), 'mrr_net_try', round(mrr_c * net, 2),
      'churn', (select count(distinct clinic_id) from public.billing_events where kind in ('apply:expired', 'apply:refunded')
                  and source <> 'manual' and created_at >= since),
      'active_links', (select count(*) from public.clinic_links where status = 'active'),
      'clinics_with_clients', (select count(distinct clinic_id) from public.clinic_links where status = 'active'),
      'suggestions', (select count(*) from public.clinic_task_suggestions where created_at >= since),
      'notes', (select count(*) from public.clinic_notes where created_at >= since),
      'consent_revoked', (select count(*) from public.clinic_links where revoked_at >= since),
      'notifications_read_rate', (select case when count(*) > 0 then round(count(read_at)::numeric / count(*), 3) end
                                    from public.notifications where app = 'clinic' and created_at >= since),
      'push_users', (select count(distinct user_id) from public.push_tokens where app = 'clinic')),
    'total', json_build_object('mrr_gross_try', round(mrr_p + mrr_c, 2), 'mrr_net_try', round((mrr_p + mrr_c) * net, 2))
  );
end $$;

-- 4. Huni kişi listesi: eski huniyle aynı yetki (Destek ve Sahip)
create or replace function public.admin_funnel_stage_people(p_product text, p_step text, p_from date, p_to date, p_limit integer default 50)
returns jsonb language plpgsql security definer set search_path = '' set statement_timeout = '50s' as $$
declare lim integer := least(greatest(coalesce(p_limit, 50), 1), 500); o integer; res jsonb;
begin
  perform public.admin_require(array['support']);
  perform public.funnel_stage_check(p_product, p_from, p_to);
  if p_product = 'child' then raise exception 'Çocuk uygulamasında kişi listesi yoktur'; end if;
  select d.ord into o from public.funnel_stage_defs(p_product) d where d.key = p_step and d.main and d.key not like 'store\_%';
  if o is null then raise exception 'Geçersiz adım'; end if;
  perform public.funnel_stage_load(p_product, p_from, p_to, p_from);
  with dp as (select s.id, max(d.ord) as d from pg_temp.fs s join public.funnel_stage_defs(p_product) d on d.key = s.key and d.main group by 1),
  y as materialized (select c.id, c.at, z.at as reached from pg_temp.fc c join dp on dp.id = c.id left join pg_temp.fs z on z.id = c.id and z.key = p_step where c.per = 1 and dp.d = o)
  select coalesce(jsonb_agg(q.j order by q.seen desc nulls last, q.at desc), '[]'::jsonb) into res from (
    select y.at, (t.j ->> 'last_seen')::timestamptz as seen,
           jsonb_build_object('id', y.id, 'id_short', left(y.id::text, 8), 'kind', case when p_product = 'parent' then 'family' else 'user' end, 'joined_at', y.at, 'reached', y.reached,
             'last_event', t.j ->> 'last_event', 'last_screen', t.j ->> 'last_screen', 'last_seen', (t.j ->> 'last_seen')::timestamptz,
             'state', case when p_product = 'parent' then public.family_access_of(y.id) ->> 'state' else public.clinic_billing_state((select c.clinic_id from public.clinicians c where c.id = y.id)) end) as j
      from y cross join lateral (select public.funnel_person_trace(p_product, y.id) as j) t
     order by 2 desc nulls last, 1 desc limit lim) q;
  return res;
end $$;

-- 5. Mağaza sayısı: "bugün" Türkiye gününe göre (gece 00.00–03.00 arası reddedilmez)
create or replace function public.admin_store_funnel_set(p_product text, p_day date, p_impressions integer, p_page_views integer,
                                                         p_downloads integer, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.admin_require(array['owner']);
  old jsonb;
begin
  if p_product is null or p_product not in ('parent', 'clinic') then raise exception 'Geçersiz ürün (parent / clinic)'; end if;
  if p_day is null or p_day > (now() at time zone 'Europe/Istanbul')::date or p_day < (now() at time zone 'Europe/Istanbul')::date - 730 then raise exception 'Gün bugünden ileri ya da 2 yıldan eski olamaz'; end if;
  if p_impressions < 0 or p_page_views < 0 or p_downloads < 0 then raise exception 'Değerler negatif olamaz'; end if;
  if char_length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Gerekçe yaz (en az 3 harf)'; end if;
  select to_jsonb(s) - 'updated_by' into old from public.store_funnel_daily s where s.product = p_product and s.day = p_day;
  if p_impressions is null and p_page_views is null and p_downloads is null then
    delete from public.store_funnel_daily where product = p_product and day = p_day;
  else
    insert into public.store_funnel_daily (product, day, impressions, page_views, downloads, source, updated_by, updated_at)
    values (p_product, p_day, p_impressions, p_page_views, p_downloads, 'manual', me, now())
    on conflict (product, day) do update set impressions = excluded.impressions, page_views = excluded.page_views,
      downloads = excluded.downloads, source = 'manual', updated_by = me, updated_at = now();
  end if;
  perform public.admin_log(me, 'store_funnel.set', 'config', 'store_funnel:' || p_product || ':' || p_day, p_reason, old,
                           jsonb_build_object('impressions', p_impressions, 'page_views', p_page_views, 'downloads', p_downloads));
end $$;

-- 6. Kapananlar: en son kapanan üstte
create or replace function public.admin_insights(p_view text default 'open')
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  perform public.analysis_gate();
  return jsonb_build_object(
    'items', coalesce((select jsonb_agg(to_jsonb(q) order by case when p_view = 'closed' then extract(epoch from q.closed_at) else q.rank end desc nulls last, q.last_seen desc) from (
      select i.id, i.rule_key, u.label as rule, u.category, i.level, i.title, i.body, i.action, i.evidence, i.n, i.link, i.status, i.note,
             i.measure, i.steps, i.team, i.gain, i.strength, i.options, i.rice, public.insight_measuring(i.id) as measuring,
             i.first_seen, i.last_seen, i.seen_count, i.resolved_at, i.reopened_at, i.snooze_until, i.score as rank,
              greatest(i.resolved_at, i.status_at) as closed_at
        from public.insights i join public.insight_rules u on u.key = i.rule_key
       where (i.resolved_at is null and i.status in ('new', 'planned')) = (coalesce(p_view, 'open') = 'open')
       order by case when p_view = 'closed' then extract(epoch from greatest(i.resolved_at, i.status_at)) else i.score end desc nulls last limit 200) q), '[]'::jsonb),
    'last_run', (select to_jsonb(x) from (select v.started_at, v.finished_at, v.trigger, v.found, v.resolved, v.errors, v.ms, v.brief from public.insight_runs v order by v.id desc limit 1) x),
    -- az veride neden sessiz olduğunu göstermek için
    'data', jsonb_build_object(
      'families', (select count(*) from public.families f where not public.is_internal('family', f.id)),
      'clinicians', (select count(*) from public.clinicians c where not public.is_internal('clinic', c.clinic_id)),
      'days', (select coalesce((now() at time zone 'Europe/Istanbul')::date - min(day), 0) from public.activity_days)));
end $$;

-- 7. Öneri motoru: düşüş önerisi yalnız "geçen hafta bozuldu" gerçekten yazılacaksa susar; iyi gidiş ölçüm istemez; kapalı hatırlatma için öneri yok
create or replace function public.insight_engine_run(p_rule text, p_min integer)
returns void language plpgsql security definer set search_path = '' as $$
declare
  tz constant text := 'Europe/Istanbul';
  d date := (now() at time zone tz)::date; k integer := public.analysis_min_cell(); mn integer := greatest(p_min, k);
  r record; g record; adv jsonb; n bigint; m bigint; a numeric; b numeric; name text; holiday boolean; wide boolean; gain numeric;
begin
  if p_rule in ('group_gap', 'trend_down', 'trend_good', 'week_break') then perform public.analysis_scan(); end if;

  if p_rule = 'group_gap' then
    for r in select s.*, q.name as metric_name, q.better, q.gap from pg_temp.scan_gap s join public.analysis_goals() q on q.metric = s.metric
              where s.people >= mn and not (s.metric = 'declined_rate' and exists (select 1 from pg_temp.scan_gap o where o.metric = 'routine_rate' and o.dim = s.dim and o.val = s.val)) loop
      name := public.insight_group(r.dim, r.val) || case when r.dim2 is not null then ', ' || public.insight_group(r.dim2, r.val2) else '' end;
      adv := public.insight_advice(r.metric, r.dim, r.val);
      if to_regprocedure('public.platform_advice(text,text,text,text,text,integer,numeric,boolean)') is not null then
        adv := adv || coalesce(public.platform_advice(r.metric, r.dim, r.val, r.dim2, r.val2, r.people, abs(r.rest - r.rate), r.p < 0.001), '{}'::jsonb);
      end if;
      gain := abs(r.rest - r.rate) / 100 * r.obs;
      perform public.insight_put(p_rule, r.metric || ':' || r.dim || '=' || r.val || case when r.dim2 is not null then ';' || r.dim2 || '=' || r.val2 else '' end,
        case when abs(r.rest - r.rate) >= 2.5 * r.gap then 'high' else 'medium' end,
        format(case r.better when 'up' then '%s en çok burada geride: %s' else '%s en çok burada yüksek: %s' end, r.metric_name, name),
        format('Son 4 tam haftada bu grupta %%%s, ötekilerde %%%s. ', round(r.rate), round(r.rest))
          || case when r.prev is null then '' when abs(r.rate - r.prev) >= r.gap / 2 and (r.rate < r.prev) = (r.better = 'up') then format('Sorun yeni: önceki 4 haftada %%%s idi. ', round(r.prev))
                  when abs(r.rate - r.prev) >= r.gap / 2 then format('Toparlanıyor: önceki 4 haftada %%%s idi. ', round(r.prev)) else format('Yeni değil: önceki 4 haftada da %%%s idi. ', round(r.prev)) end
          || coalesce((adv ->> 'why') || ' ', '') || format('%s grup karşılaştırıldı; farkı en iyi bu açıklıyor.', r.tested),
        adv ->> 'action', jsonb_build_object('Aile', r.people / 5 * 5 || '+'),
        r.people, least(40, abs(r.rest - r.rate)), 'analiz/' || r.metric || '/' || r.dim || '/' || coalesce(r.dim2, '-') || '/-/4',
        jsonb_strip_nulls(jsonb_build_object('measure', jsonb_strip_nulls(jsonb_build_object('metric', r.metric, 'dim', r.dim, 'val', r.val, 'dim2', r.dim2, 'val2', r.val2)),
          'steps', adv -> 'steps', 'team', adv ->> 'team', 'options', adv -> 'options', 'rice', adv -> 'rice', 'strength', case when r.p < 0.001 then 'strong' else 'medium' end,
          'gain', case when r.metric = 'routine_rate' and gain >= 10 then format('Bu grup ötekilerin düzeyine gelirse 4 haftada yaklaşık %s adım daha tamamlanır.', floor(gain / 10) * 10) end)));
    end loop;

  elsif p_rule in ('trend_down', 'trend_good') then
    for r in
      with t as (select s.metric, s.j, (s.j ->> 'p')::numeric as p from pg_temp.scan_read s where s.j ->> 'state' = 'ok'),
      o as (select t.*, row_number() over (order by t.p) as rn, count(*) over () as c from t),
      bh as (select o.*, max(o.p) filter (where o.p <= 0.05 * o.rn / o.c) over () as crit from o)
      select bh.* from bh where bh.p <= bh.crit and bh.j ->> 'size' = 'clear' and bh.j ->> 'tone' = case p_rule when 'trend_down' then 'bad' else 'good' end and (bh.j ->> 'reach')::integer >= mn / 5 * 5
         -- tek haftalık bozulma week_break'te; "Yapamam" artışı tamamlama düşüşünün öteki yüzü
         and not (p_rule = 'trend_down' and coalesce((bh.j -> 'week' ->> 'out')::boolean, false)
                   and exists (select 1 from public.insight_rules u where u.key = 'week_break' and u.enabled and (bh.j ->> 'people')::integer >= greatest(u.min_n, k) / 5 * 5)
                   and exists (select 1 from public.analysis_goals() q where q.metric = bh.metric and ((bh.j -> 'week' ->> 'value')::numeric < (bh.j -> 'week' ->> 'low')::numeric) = (q.better = 'up')))
         and not (bh.metric = 'declined_rate' and exists (select 1 from bh o where o.metric = 'routine_rate' and o.j ->> 'size' = 'clear' and o.j ->> 'tone' = bh.j ->> 'tone'))
    loop
      holiday := exists (select 1 from jsonb_array_elements(r.j -> 'context') q where q ->> 'kind' in ('school', 'holiday'));
      adv := public.insight_advice(r.metric, r.j -> 'driver' ->> 'dim', r.j -> 'driver' ->> 'val');
      perform public.insight_put(p_rule, r.metric, case when p_rule = 'trend_good' or holiday then 'low' when abs((r.j ->> 'diff')::numeric) >= 20 then 'high' else 'medium' end,
        format('%s %s: %s, önce %s', r.j ->> 'name', case when (r.j ->> 'diff')::numeric > 0 then 'yükseldi' else 'düştü' end,
               public.analysis_fmt(r.j ->> 'unit', (r.j ->> 'now')::numeric), public.analysis_fmt(r.j ->> 'unit', (r.j ->> 'before')::numeric)),
        r.j ->> 'text',
        case when p_rule = 'trend_good' then 'Neyin işe yaradığını not al ve öteki gruplarda da dene.'
             when holiday then 'Dönemde tatil var. İki hafta bekle, sürerse şunu yap: ' || (adv ->> 'action') else adv ->> 'action' end,
        jsonb_build_object(case r.j ->> 'who' when 'family' then 'Aile' else 'Uzman' end, (r.j ->> 'reach') || '+'),
        (r.j ->> 'people')::integer, least(40, abs((r.j ->> 'diff')::numeric)), 'analiz/' || r.metric || '/week/-/-/12',
        jsonb_strip_nulls(jsonb_build_object('measure', case when p_rule = 'trend_down' then jsonb_strip_nulls(jsonb_build_object('metric', r.metric, 'dim', case when r.j ->> 'unit' = 'pct' then r.j -> 'driver' ->> 'dim' end, 'val', case when r.j ->> 'unit' = 'pct' then r.j -> 'driver' ->> 'val' end)) end,
          'steps', case when p_rule = 'trend_down' then adv -> 'steps' end, 'team', case when p_rule = 'trend_down' then adv ->> 'team' end,
          'strength', case when r.p < 0.001 then 'strong' else 'medium' end)));
    end loop;

  elsif p_rule = 'week_break' then
    for r in select s.metric, s.j from pg_temp.scan_read s join public.analysis_goals() q on q.metric = s.metric
              where s.j ->> 'state' = 'ok' and (s.j -> 'week' ->> 'out')::boolean and (s.j ->> 'people')::integer >= mn / 5 * 5
                and ((s.j -> 'week' ->> 'value')::numeric < (s.j -> 'week' ->> 'low')::numeric) = (q.better = 'up')
                and not (s.metric = 'declined_rate' and exists (select 1 from pg_temp.scan_read o where o.metric = 'routine_rate' and (o.j -> 'week' ->> 'out')::boolean)) loop
      -- az kayıtta beklenen aralık çok genişler: 40 puanı aşınca "Yüksek" yazmaz
      wide := r.j ->> 'unit' = 'pct' and least(100, (r.j -> 'week' ->> 'high')::numeric) - greatest(0, (r.j -> 'week' ->> 'low')::numeric) > 40;
      name := format('%s ile %s arası', public.analysis_fmt(r.j ->> 'unit', (r.j -> 'week' ->> 'low')::numeric),
                     public.analysis_fmt(r.j ->> 'unit', case when r.j ->> 'unit' = 'pct' then least(100, (r.j -> 'week' ->> 'high')::numeric) else (r.j -> 'week' ->> 'high')::numeric end));
      holiday := exists (select 1 from jsonb_array_elements(r.j -> 'context') q where q ->> 'kind' in ('school', 'holiday') and (q ->> 'to')::date >= (r.j -> 'week' ->> 'week')::date);
      perform public.insight_put(p_rule, r.metric, case when holiday then 'low' when wide then 'medium' else 'high' end, format('%s geçen hafta beklenmedik biçimde bozuldu', r.j ->> 'name'),
        format('Geçen hafta %s; önceki 8 haftadan beklenen %s.%s', public.analysis_fmt(r.j ->> 'unit', (r.j -> 'week' ->> 'value')::numeric), name,
               case when holiday then ' O hafta okul tatili ya da bayram vardı.' when wide then ' Önceki haftalar da çok oynaktı; tek haftaya göre karar verme.' else '' end),
        case when holiday then 'Tatil bitince kendiliğinden düzelmesi beklenir; gelecek hafta yeniden bak.' else 'Önce uygulamayı kendin dene, sonra Sistem sağlığı ekranına ve o hafta çıkan sürüme bak.' end,
        jsonb_build_object(case r.j ->> 'who' when 'family' then 'Aile' else 'Uzman' end, (r.j ->> 'people') || '+'),
        (r.j ->> 'people')::integer, 30, 'analiz/' || r.metric || '/week/-/-/12',
        jsonb_build_object('team', 'Koordinatör', 'steps', jsonb_build_array('Uygulamayı gerçek cihazda baştan sona dene', 'Sistem sağlığında o haftanın uyarılarına bak', 'O hafta çıkan sürümle önceki sürümü Analiz ekranında karşılaştır')));
    end loop;

  elsif p_rule = 'segment_risk' then
    if to_regprocedure('public.panel_gate_open(text)') is null or not public.panel_gate_open('segments') then return; end if;
    select count(*) filter (where s.segment = 'at_risk'), count(*) filter (where s.segment not in ('new', 'lost')) into n, m from public.family_segments() s;
    if n >= mn and m > 0 and n >= 0.15 * m then
      a := round(100.0 * n / m);
      perform public.insight_put(p_rule, '', case when a >= 30 then 'high' else 'medium' end, format('%s aile uzaklaşıyor', n),
        format('15 ile 42 gün arasında girmeyen %s aile var; yeni ve ayrılanlar dışındaki ailelerin %%%s kadarı.', n, a),
        'Aile grupları ekranında "Uzaklaşan" listesini aç; açık destek talebi ya da yarım kurulumu olanlardan başla.',
        jsonb_build_object('Uzaklaşan', n, 'Pay', '%' || a), n::integer, a / 2, 'gruplar',
        jsonb_build_object('measure', jsonb_build_object('metric', 'active_families'), 'team', 'Koordinatör',
          'steps', jsonb_build_array('Listede açık destek talebi olanı öne al', 'Oyunu bağlamamış olana kurulumda yardım et', 'En sık görülen bırakma nedenini not al')));
    end if;

  elsif p_rule = 'nudge_weak' then
    for r in
      select l.rule_key, u.label, count(*) filter (where l.result = 'sent') as s, count(*) filter (where l.result = 'sent' and l.converted_at is not null) as sc,
             count(*) filter (where l.result = 'holdout') as h, count(*) filter (where l.result = 'holdout' and l.converted_at is not null) as hc
        from public.nudge_log l join public.nudge_rules u on u.key = l.rule_key
       where u.enabled and l.result in ('sent', 'holdout') and l.day between d - 90 and d - 7 group by 1, 2
    loop
      if r.s >= p_min and r.h >= 30 then
        a := 100.0 * r.sc / r.s; b := 100.0 * r.hc / r.h;
        -- yeterli örnekte üst sınır bile 5 puanlık katkıya ulaşmıyorsa "etkisi görünmüyor"
        if a - b + 1.96 * 100 * sqrt((r.sc::numeric / r.s) * (1 - r.sc::numeric / r.s) / r.s + greatest((r.hc::numeric / r.h) * (1 - r.hc::numeric / r.h), 0.01) / r.h) < 5 then
          perform public.insight_put(p_rule, r.rule_key, 'low', format('"%s" hatırlatmasının etkisi görünmüyor', r.label),
            format('Son 3 ayda hatırlatma alanların %%%s kadarı adımı attı; hiç almayan karşılaştırma grubunda %%%s.', round(a), round(b)),
            'Hatırlatmanın metnini ya da zamanını değiştir; değişmezse kapat, gereksiz bildirim azalsın.',
            jsonb_build_object('Alan', '%' || round(a), 'Almayan', '%' || round(b), 'Gönderim', r.s / 5 * 5 || '+'), r.s::integer, 10, 'huni',
            jsonb_build_object('team', 'Moyo', 'steps', jsonb_build_array('Metni tek işe indir ve saatini değiştir', 'Dört hafta sonra karşılaştırma grubuyla yeniden bak', 'Fark yoksa hatırlatmayı kapat')));
        end if;
      end if;
    end loop;

  elsif p_rule = 'coin_balance' then
    select count(distinct x.who), coalesce(sum(x.num) filter (where x.kind = 'task'), 0), coalesce(sum(x.num) filter (where x.kind = 'spend'), 0) into n, a, b
      from public.analysis_wide('coin_flow', d - 28, d - 1) x;
    if n >= mn and a >= 1000 and b < a / 3 then
      perform public.insight_put(p_rule, '', 'medium', 'Çocuklar kazandığı İnciyi harcamıyor',
        format('Son 4 haftada kazanılan her 100 İnciden %s kadarı harcandı. Harcanmayan İnci zamanla ödül olma gücünü yitirir.', round(100 * b / a)),
        'Mağazaya orta fiyatlı yeni eşyalar ekle ve ebeveyne küçük ödüller önermeyi dene.',
        jsonb_build_object('Harcanan pay', '%' || round(100 * b / a), 'Aile', n / 5 * 5 || '+'), n::integer, 20, 'analiz/coin_flow/kind/week/-/12',
        jsonb_build_object('team', 'Moyo Oyun', 'steps', jsonb_build_array('Üç günlük kazançla alınabilen yeni eşyalar ekle', 'Ebeveyne hazır küçük ödül listesi sun', 'Dört hafta sonra harcanan paya yeniden bak')));
    end if;

  elsif p_rule = 'expert_lift' then
    for r in select * from (values ('retention', '4. hafta kalıcılığı', 180), ('routine_rate', 'rutin tamamlama', 28)) v(metric, label, days) loop
      with f as (select x.who, x.linked, sum(x.num) as n, sum(x.den) as d from public.analysis_wide(r.metric, d - r.days, d - 1) x
                  where r.metric <> 'retention' or x.kind = 'w04' group by 1, 2),
      t as (select f.linked, sum(f.n) / nullif(sum(f.d), 0) as rate, sum(f.d) as d, count(*) as c from f group by 1),
      e as (select f.linked, sqrt(sum(((f.n - t.rate * f.d) / t.d) ^ 2)) as se from f join t on t.linked = f.linked group by 1)
      select y.c as c1, o.c as c0, 100 * y.rate as r1, 100 * o.rate as r0, 100 * sqrt(ey.se ^ 2 + eo.se ^ 2) as se into g
        from t y join t o on o.linked = 'no' join e ey on ey.linked = 'yes' join e eo on eo.linked = 'no' where y.linked = 'yes';
      if coalesce(g.c1, 0) >= mn and g.c0 >= mn and g.r1 - g.r0 >= 10 and (g.r1 - g.r0) / nullif(g.se, 0) >= 3 then
        perform public.insight_put(p_rule, r.metric, 'medium', format('Uzmanı olan ailelerde %s daha yüksek', r.label),
          format('Uzmanı olanlarda %%%s, olmayanlarda %%%s. Bu bir ilişki; uzmana giden aile zaten daha istekli olabilir.', round(g.r1), round(g.r0)),
          'Moyo Mercek''e yeni uzman kazandırmayı büyüme önceliği yap; uzmanın ilk aile davetini kolaylaştır.',
          jsonb_build_object('Uzmanı var', '%' || round(g.r1), 'Uzmanı yok', '%' || round(g.r0), 'Aile (var)', g.c1 / 5 * 5 || '+'), (g.c1 + g.c0)::integer, g.r1 - g.r0,
          'analiz/' || r.metric || '/linked/-/-/' || case r.metric when 'retention' then '26' else '4' end,
          jsonb_build_object('measure', jsonb_build_object('metric', r.metric), 'team', 'Marketing', 'steps', jsonb_build_array('Uzmanlara yönelik tanıtımda bu farkı ilişki olarak anlat, sonuç vaadi verme', 'Moyo Mercek''te ilk aile davetini tek adıma indir', 'Yeni uzman sayısını ve davet edilen aileyi haftalık izle')));
      end if;
    end loop;

  elsif p_rule = 'membership_gap' then
    select count(distinct e.user_id) filter (where e.event = 'screen.membership'), count(distinct e.user_id) filter (where e.event = 'membership.purchased') into n, m
      from public.app_events e join public.clinicians c on c.id = e.user_id
     where e.app = 'clinic' and e.event in ('screen.membership', 'membership.purchased') and e.occurred_at >= now() - interval '56 days' and not public.is_internal('clinic', c.clinic_id);
    if n >= mn and m < 0.1 * n then
      perform public.insight_put(p_rule, '', 'medium', case when m = 0 then 'Üyelik ekranını açan uzmanlardan hiçbiri satın almadı' else format('Üyelik ekranını açan uzmanların çoğu satın almadan dönüyor (%%%s aldı)', round(100.0 * m / n)) end,
        format('Son 8 haftada %s uzman üyelik ekranını açtı.', n / 5 * 5 || '+'), 'Üyelik ekranında tek bir şeyi değiştirip dene: ya ilk cümle ya da öne çıkan paket.',
        jsonb_build_object('Uzman', n / 5 * 5 || '+'), n::integer, 25, 'huni',
        jsonb_build_object('measure', jsonb_build_object('metric', 'clinic_active'), 'team', 'Moyo Mercek', 'steps', jsonb_build_array('Ekranın ilk cümlesini uzmanın kazanacağı süre üzerine yaz', 'Yıllık ve aylık paketi yan yana, tek düğmeyle göster', 'Dört hafta sonra alan payı karşılaştır')));
    end if;

  elsif p_rule = 'rule_noise' then
    for r in select u.key, u.label, count(*) as c, count(*) filter (where i.status = 'dismissed') as x from public.insight_rules u join public.insights i on i.rule_key = u.key
              where i.status in ('planned', 'done', 'dismissed') and u.enabled and u.key <> 'rule_noise' group by 1, 2 loop
      if r.c >= p_min and 2 * r.x > r.c then
        perform public.insight_put(p_rule, r.key, 'low', format('"%s" kuralı çoğunlukla işine yaramıyor', r.label), format('Karar verdiğin %s öneriden %s tanesini yararsız buldun.', r.c, r.x),
          'Kurallar bölümünde bu kuralın en az örnek sayısını yükselt ya da kuralı kapat.', jsonb_build_object('Karar', r.c, 'Yararsız', r.x), r.c::integer, 0, null);
      end if;
    end loop;
  end if;
end $$;

-- 8. Sürüm karşılaştırması: "yeni sürüm" ilk görüldüğü güne göre değil, sürüm numarasına göre
create or replace function public.insight_rule_run(p_rule text, p_min integer)
returns void language plpgsql security definer set search_path = '' as $$
declare
  tz constant text := 'Europe/Istanbul';
  d date := (now() at time zone tz)::date;
  fam_min integer := greatest(p_min, public.analysis_min_cell());
  r record; n bigint; m bigint; a numeric;
begin
  if p_rule = 'health' then
    for r in select c ->> 'key' as k, c ->> 'label' as label, c ->> 'level' as lvl, c ->> 'detail' as detail
               from jsonb_array_elements(public.ops_health() -> 'checks') c where c ->> 'level' in ('warn', 'fail') loop
      perform public.insight_put(p_rule, r.k, case r.lvl when 'fail' then 'high' else 'medium' end, r.label || ' dikkat istiyor', r.detail,
        'Sistem sağlığı ekranında satırı aç, yazan adımı uygula.', jsonb_build_object('Durum', case r.lvl when 'fail' then 'hata' else 'uyarı' end), null, 0, 'saglik');
    end loop;

  elsif p_rule = 'volume_drop' then
    for r in
      with flow as (
        select 'open_' || app as k, public.insight_name(app) || ' girişi' as label, day, count(*) as c from public.activity_days where day >= d - 29 group by app, day
        union all select 'done', '"Yaptım" kaydı', (child_done_at at time zone tz)::date, count(*) from public.completions where child_done_at >= now() - interval '31 days' group by 3
        union all select 'approve', 'Ebeveyn onayı', (reviewed_at at time zone tz)::date, count(*) from public.completions
                   where reviewed_at >= now() - interval '31 days' and reviewed_by is not null group by 3
        union all select 'notification', 'Bildirim', (created_at at time zone tz)::date, count(*) from public.notifications where created_at >= now() - interval '31 days' group by 3
        union all select 'event_' || app, public.insight_name(app) || ' kullanım kaydı', (occurred_at at time zone tz)::date, count(*) from public.app_events
                   where occurred_at >= now() - interval '31 days' group by app, 3
      ), base as (
        select f.k, f.label, coalesce((select z.c from flow z where z.k = f.k and z.day = d - 1), 0) as last,
               (select (percentile_cont(0.5) within group (order by coalesce(q.c, 0)))::numeric from generate_series(1, 4) w
                  left join flow q on q.k = f.k and q.day = d - 1 - 7 * w) as med
          from (select distinct flow.k, flow.label from flow) f
      ) select * from base where med >= p_min and last < 0.4 * med
    loop
      perform public.insight_put(p_rule, r.k, case when r.last = 0 then 'high' else 'medium' end,
        case when r.last = 0 then r.label || ' dün hiç gelmedi' else r.label || ' dün belirgin düştü' end,
        format('Dün %s kayıt geldi. Önceki dört haftanın aynı günlerinde genelde %s geliyordu.', r.last, round(r.med)),
        'Önce uygulamayı kendin dene, sonra son yayınlanan sürüme ve Sistem sağlığı ekranına bak.',
        jsonb_build_object('Dün', r.last, 'Olağan', round(r.med)), round(r.med)::integer, 100 * (1 - r.last / r.med), 'saglik');
    end loop;

  elsif p_rule = 'version_drop' then
    for r in
      with v as (
        select e.app, e.platform, e.app_version as ver, count(distinct e.user_id) as people,
               count(*)::numeric / count(distinct (e.user_id, (e.occurred_at at time zone tz)::date)) as rate, min(e.occurred_at) as first
          from public.app_events e
         where e.occurred_at >= now() - interval '14 days' and e.event <> 'app.open' and e.app_version is not null and e.platform is not null
         group by 1, 2, 3 having count(distinct e.user_id) >= p_min
      ), o as (select v.*, row_number() over (partition by v.app, v.platform order by case when v.ver ~ '^[0-9]{1,6}([.][0-9]{1,6}){0,3}$' then public.app_release_key(v.ver, 0) end desc nulls last, v.first desc, v.ver desc) as rn from v)
      select c.app, c.platform, c.ver, c.people, c.rate, p.ver as old_ver, p.people as old_people, p.rate as old_rate
        from o c join o p on p.app = c.app and p.platform = c.platform and p.rn = 2 where c.rn = 1 and c.rate < 0.6 * p.rate
    loop
      perform public.insight_put(p_rule, r.app || ':' || r.platform || ':' || r.ver, 'high',
        format('%s %s sürümünde kullanım düştü', public.insight_name(r.app), r.ver),
        format('Kişi başı günlük işlem %s. Önceki %s sürümünde %s idi (%s, son 14 gün).', replace(round(r.rate, 1)::text, '.', ','), r.old_ver, replace(round(r.old_rate, 1)::text, '.', ','), r.platform),
        'Yeni sürümde çalışmayan bir ekran olabilir. Sürümü gerçek cihazda dene; gerekirse önceki sürüme dön.',
        jsonb_build_object('Yeni sürüm', r.ver, 'Kişi (yeni)', r.people, 'Kişi (önceki)', r.old_people), r.people::integer, 100 * (1 - r.rate / r.old_rate), 'huni');
    end loop;

  elsif p_rule = 'coin_missing' then
    select count(*) into n from public.completions c
      join public.task_assignments t on t.task_id = c.task_id and t.child_id = c.child_id and t.coins > 0
     where c.status = 'approved' and c.reviewed_at between now() - interval '30 days' and now() - interval '10 minutes'
       and not exists (select 1 from public.coin_ledger l where l.child_id = c.child_id and l.reason = 'task' and l.ref like c.id::text || ':%');
    if n >= p_min then
      perform public.insight_put(p_rule, '', 'high', format('Onaylı %s adımın İncisi yazılmamış olabilir', n),
        'Son 30 günde onaylanan adımların bir kısmında İnci hareketi yok. Ödülü onaydan sonra artırılan rutinler de burada sayılabilir.',
        'Geliştirme penceresine ilet: onay ve İnci defteri karşılaştırılsın.', jsonb_build_object('Adım', n), n::integer, 30, 'saglik');
    end if;

  elsif p_rule = 'coin_negative' then
    select count(*) into n from (select l.child_id from public.coin_ledger l group by l.child_id having sum(l.amount) < 0) q;
    if n >= p_min then
      perform public.insight_put(p_rule, '', 'medium', format('%s çocuğun İnci bakiyesi eksiye düşmüş', n),
        'Bakiye sıfırın altına inmemeli. Harcanan İnci sonradan geri alınmış olabilir.',
        'Geliştirme penceresine ilet: geri alma ve harcama sırası incelensin.', jsonb_build_object('Bakiye', n), n::integer, 10, 'saglik');
    end if;

  elsif p_rule = 'link_mismatch' then
    select count(*) into n from public.clinic_links l join public.children c on c.id = l.child_id where l.status = 'active' and c.family_id <> l.family_id;
    if n >= p_min then
      perform public.insight_put(p_rule, '', 'high', format('%s uzman paylaşımında aile kaydı uyuşmuyor', n),
        'Paylaşımdaki aile ile çocuğun ailesi farklı. Yanlış kişiye veri görünmemesi için hemen bakılmalı.',
        'Geliştirme penceresine hemen ilet.', jsonb_build_object('Paylaşım', n), n::integer, 40, 'saglik');
    end if;

  elsif p_rule = 'support_spike' then
    for r in
      select s.app, count(*) filter (where s.created_at >= now() - interval '7 days') as last,
             count(*) filter (where s.created_at < now() - interval '7 days') / 4.0 as avg
        from public.support_requests s where s.status <> 'spam' and s.created_at >= now() - interval '35 days' group by s.app
    loop
      if r.last >= p_min and r.last >= 2 * r.avg then
        perform public.insight_put(p_rule, coalesce(r.app, ''), 'medium', format('%s için destek talepleri arttı', public.insight_name(coalesce(r.app, 'diğer'))),
          format('Son 7 günde %s talep geldi. Önceki dört haftanın ortalaması haftada %s.', r.last, replace(round(r.avg, 1)::text, '.', ',')),
          'Son talepleri aç, ortak bir sorun varsa hazır yanıt yaz ve hatayı geliştirme penceresine ilet.',
          jsonb_build_object('Son 7 gün', r.last, 'Haftalık ortalama', replace(round(r.avg, 1)::text, '.', ',')), r.last::integer, 20, 'destek');
      end if;
    end loop;

  elsif p_rule = 'clinic_quiet' then
    select count(*) into n from public.clinics c
     where c.created_at < now() - interval '14 days' and not public.is_internal('clinic', c.id) and public.clinic_billing_state(c.id) in ('paid', 'manual')
       and not exists (select 1 from public.clinicians u join public.activity_days y on y.user_id = u.id and y.app = 'clinic' where u.clinic_id = c.id and y.day > d - 14);
    if n >= p_min then
      perform public.insight_put(p_rule, '', 'medium', format('Üyeliği süren %s klinik 14 gündür girmiyor', n),
        'Ödediği hâlde kullanmayan klinik, yenileme zamanında ayrılmaya en yakın olandır.',
        'Müşteriler › Mercek listesinde kliniği bul, destek için kısa bir e-posta yaz.', jsonb_build_object('Klinik', n), n::integer, 25, 'musteriler');
    end if;

  elsif p_rule = 'family_quiet' then
    with act as (
      select p.family_id as f, bool_or(y.day between d - 28 and d - 15) as before, bool_or(y.day > d - 14) as lately
        from public.activity_days y join public.profiles p on p.id = y.user_id
       where y.app = 'parent' and y.day >= d - 28 and not public.is_internal('family', p.family_id) group by 1)
    select count(*) filter (where before), count(*) filter (where before and not coalesce(lately, false)) into n, m from act;
    if n >= fam_min and m >= 0.3 * n then
      a := round(100.0 * m / n);
      perform public.insight_put(p_rule, '', case when a >= 50 then 'high' else 'medium' end, format('Etkin aileler geri dönmüyor (kayıp %%%s)', a),
        format('Önceki iki haftada %s aile etkindi. Bunlardan %s aile son iki haftada hiç girmedi.', n, m),
        'Analiz ekranında "Etkin aile" göstergesini Moyo''da geçen süreye göre böl; kaybın ilk haftada mı sonra mı olduğuna bak.',
        jsonb_build_object('Etkin aile', n, 'Dönmeyen', m), n::integer, a / 2, 'analiz');
    end if;

  elsif p_rule = 'activation_gap' then
    for r in
      with f as (
        select x.id, exists (select 1 from public.children c where c.family_id = x.id) as s1,
               exists (select 1 from public.children c where c.family_id = x.id and c.user_id is not null) as s2,
               exists (select 1 from public.tasks t where t.family_id = x.id) as s3,
               exists (select 1 from public.completions c where c.family_id = x.id and c.child_done_at is not null and c.status <> 'declined') as s4,
               exists (select 1 from public.completions c where c.family_id = x.id and c.reviewed_by is not null) as s5
          from public.families x where x.created_at between now() - interval '60 days' and now() - interval '7 days' and not public.is_internal('family', x.id)
      ), c as (
        select count(*) as c0, count(*) filter (where s1) as c1, count(*) filter (where s1 and s3) as c2, count(*) filter (where s1 and s3 and s2) as c3,
               count(*) filter (where s1 and s3 and s2 and s4) as c4, count(*) filter (where s1 and s3 and s2 and s4 and s5) as c5 from f)
      select q.* from c cross join lateral (values
          ('child', 'çocuk ekleme', c.c0, c.c1, 'Çocuk ekleme ekranını kısalt; yalnız ad ve simge iste.'),
          ('routine', 'ilk rutini kurma', c.c1, c.c2, 'Kayıttan sonra yaşa uygun hazır bir rutini tek dokunuşla ekletmeyi dene.'),
          ('device', 'oyunu bağlama', c.c2, c.c3, 'Oyunu indirme ve kod girme adımını ana ekranda tek kartta göster.'),
          ('done', 'ilk "Yaptım"', c.c3, c.c4, 'İlk gün çocuğa tek ve kolay bir adım göster.'),
          ('approve', 'ilk onay', c.c4, c.c5, 'İlk "Yaptım" gelince ebeveyne hemen bildirim gönder.')) q(k, label, was, went, act)
       where q.was >= fam_min and q.went <= 0.7 * q.was order by (q.was - q.went)::numeric / c.c0 desc limit 1
    loop
      a := round(100.0 * (r.was - r.went) / r.was);
      perform public.insight_put(p_rule, r.k, case when a >= 50 then 'high' else 'medium' end, format('Yeni aileler en çok %s adımında kalıyor', r.label),
        format('Bu adıma %s aile geldi, %s aile geçti (kayıp %%%s).', r.was, r.went, a), r.act,
        jsonb_build_object('Gelen', r.was, 'Geçen', r.went), r.was::integer, a / 2, 'huni');
    end loop;

  elsif p_rule = 'approval_slow' then
    select count(distinct x.who), percentile_cont(0.5) within group (order by x.num) into n, a
      from public.analysis_facts('approval_hours', d - 28, d) x where not public.is_internal('family', x.who);
    if n >= fam_min and a > 24 then
      perform public.insight_put(p_rule, '', 'medium', 'Ebeveyn onayı bir günden uzun sürüyor',
        format('Son 4 haftada onayların yarısı %s saatten uzun bekledi. Çocuk ödülü geç görünce hevesi azalabilir.', round(a)),
        'Akşam tek bildirimle "bugünün onayları" özetini dene ya da güvenilen rutinlerde onaysız tamamlamayı öner.',
        jsonb_build_object('Süre', round(a) || ' saat', 'Aile', n / 5 * 5 || '+'), n::integer, least(40, a / 2), 'analiz');
    end if;

  elsif p_rule = 'declined_reason' then
    for r in
      select x.kind, count(*) as c, count(distinct x.who) as fam, sum(count(*)) over () as total
        from public.analysis_facts('declined_reasons', d - 28, d) x where x.kind <> 'none' and not public.is_internal('family', x.who) group by x.kind
    loop
      if r.total >= p_min and r.fam >= public.analysis_min_cell() and r.c >= 0.4 * r.total and r.kind <> 'other' then
        a := round(100.0 * r.c / r.total);
        perform public.insight_put(p_rule, r.kind, 'low', format('"Yapamam" için en sık neden: %s (%%%s)', public.insight_name(r.kind), a),
          'Son 4 haftada neden belirtilen cevaplara göre.',
          case r.kind when 'hard' then 'Ebeveyne, sık zorlanılan adımı ikiye bölmeyi öneren bir ipucu göster.'
                      when 'no_time' then 'Rutin saatini erkene almayı ya da adımı kısaltmayı öneren bir ipucu göster.'
                      else 'Ebeveyne ödülü ya da adımı çocukla birlikte seçmeyi öneren bir ipucu göster.' end,
          jsonb_build_object('Pay', '%' || a), (r.total / 5 * 5)::integer, a / 2, 'analiz');
      end if;
    end loop;

  elsif p_rule = 'feature_retention' then
    -- İlk hafta zaten çok giren aile hem özelliği dener hem kalır. Bu yüzden aileler ilk haftada girilen gün sayısına göre kümelere ayrılır,
    -- fark kümelerin içinde ölçülür ve birleştirilir (Mantel-Haenszel). İstekli aile her özelliği biraz daha çok denediği için, fark öteki
    -- özelliklerin ortanca farkından da belirgin yüksek olmalı. Yalnız bu iki elemeden geçen yazılır.
    for r in
      with fam as (
        select x.id, (x.created_at at time zone tz)::date as since from public.families x
         where x.created_at between now() - interval '120 days' and now() - interval '29 days' and not public.is_internal('family', x.id)
      ), ad as (
        select f.id, count(distinct y.day) filter (where y.day between f.since and f.since + 6) as first_week,
               coalesce(bool_or(y.day between f.since + 21 and f.since + 27), false) as kept
          from fam f left join public.profiles p on p.family_id = f.id
          left join public.activity_days y on y.user_id = p.id and y.app = 'parent' and y.day between f.since and f.since + 27 group by f.id
      ), k as (
        select f.id, f.since, ad.kept, ad.first_week as band from fam f join ad on ad.id = f.id
      ), used as (
        select distinct k.id, e.event from k join public.profiles p on p.family_id = k.id
          join public.app_events e on e.user_id = p.id and e.app = 'parent' and e.event !~ '^(app|screen|notification|push|nudge)\.'
           and (e.occurred_at at time zone tz)::date between k.since and k.since + 6
      ), c as (   -- her olay ve küme için dört gözlü tablo
        select v.event, k.band, count(*) as n, count(*) filter (where u.id is not null) as n1, count(*) filter (where k.kept) as x,
               count(*) filter (where u.id is not null and k.kept) as x1
          from (select distinct u.event from used u) v cross join k left join used u on u.event = v.event and u.id = k.id group by 1, 2
      ), t as (
        select c.event, sum(c.n1) as n1, sum(c.n - c.n1) as n0,
               sum(case when c.n1 > 0 and c.n > c.n1 then (c.x1::numeric / c.n1 - (c.x - c.x1)::numeric / (c.n - c.n1)) * c.n1 * (c.n - c.n1) / c.n end)
                 / nullif(sum(c.n1 * (c.n - c.n1)::numeric / c.n), 0) as diff,
               sum(c.x1 - c.n1::numeric * c.x / c.n) / nullif(sqrt(sum(case when c.n > 1 then c.n1::numeric * (c.n - c.n1) * c.x * (c.n - c.x) / (c.n::numeric * c.n * (c.n - 1)) end)), 0) as score,
               sum(c.x1)::numeric / nullif(sum(c.n1), 0) as p1, count(*) over () as tried
          from c group by c.event), md as (select percentile_cont(0.5) within group (order by t.diff) as usual, count(*) as c from t where t.n1 >= fam_min and t.n0 >= fam_min)
      select t.* from t, md where t.n1 >= fam_min and t.n0 >= fam_min and t.diff >= 0.12 and t.score >= 3 and (md.c < 3 or (t.diff - md.usual >= 0.1 and t.score * (t.diff - md.usual) / t.diff >= 2.6)) order by t.score desc limit 3
    loop
      perform public.insight_put(p_rule, r.event, 'low', format('İlk hafta "%s" yapan aileler daha çok kalıyor', public.insight_name(r.event)),
        format('4. haftada etkin kalma: yapanlarda %%%s; aynı sıklıkta giren ama yapmayanlardan %s puan yüksek. Bu bir ilişki; neden olduğu kesin değil.', round(100 * r.p1), round(100 * r.diff)),
        'Bu özelliği ilk hafta yeni ailelerin yarısına öne çıkar, dört hafta sonra iki yarıyı karşılaştır.',
        jsonb_build_object('Yapan aile', floor(r.n1 / 5) * 5 || '+', 'Yapmayan aile', floor(r.n0 / 5) * 5 || '+', 'Fark', round(100 * r.diff) || ' puan'), (r.n1 + r.n0)::integer, 100 * r.diff, 'analiz/retention/week/-/-/26',
        jsonb_build_object('measure', jsonb_build_object('metric', 'retention'), 'team', 'Moyo', 'steps', jsonb_build_array(
          'İlk hafta ana ekranda bu özelliğe tek dokunuşla giden bir kart göster', 'Kartı ailelerin yarısına aç', 'Dört hafta sonra iki yarının kalıcılığını karşılaştır')));
    end loop;

  elsif p_rule = 'suggestion_low' then
    select count(*), count(distinct x.who), 100 * avg(x.num) into n, m, a
      from public.analysis_facts('suggestion_accept', d - 56, d) x where not public.is_internal('family', x.who);
    if n >= p_min and m >= public.analysis_min_cell() and a < 50 then
      perform public.insight_put(p_rule, '', 'medium', 'Aileler uzman önerilerinin yarısından azını kabul ediyor',
        format('Son 8 haftada kabul oranı %%%s.', round(a)),
        'Analiz ekranında zorluğa göre böl. Uzmana öneri gönderirken "kolay başla" ipucu göstermek denenebilir.',
        jsonb_build_object('Kabul', '%' || round(a), 'Karar', n / 5 * 5 || '+'), n::integer, 50 - a, 'analiz');
    end if;

  elsif p_rule = 'family_limit' then
    select coalesce((value ->> 'max_families')::integer, 3) into m from public.app_config where key = 'clinic_free';
    select count(*) into n from public.clinics c
     where not public.is_internal('clinic', c.id) and public.clinic_billing_state(c.id) = 'free'
       and (select count(distinct l.family_id) from public.clinic_links l where l.clinic_id = c.id and l.status = 'active') >= coalesce(m, 3);
    if n >= p_min then
      perform public.insight_put(p_rule, '', 'medium', format('%s ücretsiz klinik aile sınırına geldi', n),
        format('Ücretsiz plan %s aileyle sınırlı. Bu klinikler Moyo Mercek''i gerçekten kullanıyor ve Pro için en yakın aday.', coalesce(m, 3)),
        'Müşteriler › Mercek › "Sınırı aşan" listesine bak. Uygulamadaki Pro ekranının sınırda çıktığını doğrula.',
        jsonb_build_object('Klinik', n), n::integer, 30, 'musteriler');
    end if;
  elsif p_rule like 'platform\_%' then
    perform public.platform_rule_run(p_rule, p_min);     -- platform analizi (20261225170000)
  elsif to_regprocedure('public.insight_engine_run(text,integer)') is not null then
    perform public.insight_engine_run(p_rule, p_min);   -- okuma motorunun kuralları
  end if;
end $$;

-- 9. Alışkanlıklar: paket payı yalnız bu dönemde rutini olan aileler ve bu dönem; onaylayan payı grafikteki öteki çizgilerle aynı tabanda; aile başına rutin yalnız Moyo'ya giren ailelerden
create or replace function public.usage_routines(p_to date, p_weeks integer)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare k integer := public.analysis_min_cell(); s1 date := p_to - 7 * p_weeks + 1; s0 date := p_to - 14 * p_weeks + 1; w0 date := p_to - 83; tz constant text := 'Europe/Istanbul';
        h integer := greatest(12, 2 * p_weeks); w1 integer := h - p_weeks; w00 integer := h - 2 * p_weeks; tot integer; res jsonb; top jsonb; small integer; nm boolean := public.analysis_topics_on();
begin
  drop table if exists pg_temp.rf, pg_temp.rt;
  create temp table rt on commit drop as select x.id, x.topic from public.topic_tasks() x;
  create temp table rf on commit drop as   -- aile × hafta × konu: planlanan ve yapılan (Sayılar ile aynı tanım)
    select f.who, (f.day - (p_to - 7 * h + 1)) / 7 as w, f.topic, sum(f.num) as n, sum(f.den) as d from public.analysis_facts('routine_rate', least(w0, s0), p_to) f where f.who in (select w.who from pg_temp.uw w) group by 1, 2, 3;
  select count(distinct r.who) into tot from pg_temp.rf r where r.w >= w1;
  if tot < k then return jsonb_build_object('people', null); end if;
  res := jsonb_build_object('people', tot / 5 * 5, 'names', nm,
    'prev', (select case when count(distinct r.who) >= k then count(distinct r.who) / 5 * 5 end from pg_temp.rf r where r.w >= w00 and r.w < w1),
    'series', (select jsonb_agg(jsonb_build_object('week', w0 + 7 * g.w,
                  'using', case when b.p >= k and q.did >= k then round(100.0 * q.did / b.p) end,                      -- Moyo'ya giren ailelerin yüzde kaçında en az bir rutin yapıldı
                  'per', case when q.did >= k then round(q.nin / q.did, 1) end,                                          -- yapan aile başına yapılan rutin
                  'rate', case when q.p >= k then round(100 * q.n / nullif(q.d, 0)) end,                               -- tamamlama
                  'adding', case when b.p >= k and c.p >= k then round(100.0 * c.p / b.p) end,                          -- yeni rutin ekleyen aile (o hafta Moyo'ya girenlerden)
                  'approving', case when b.p >= k and a.p >= k then round(100.0 * least(a.p, b.p) / b.p) end) order by g.w)   -- onaylayan aile
                 from generate_series(0, 11) g(w)
                 left join (select x.w - h + 12 as w, count(*) as p from pg_temp.ua x where x.w >= h - 12 group by 1) b on b.w = g.w
                 left join (select r.w - h + 12 as w, count(distinct r.who) as p, count(distinct r.who) filter (where r.n > 0 and x.who is not null) as did, sum(r.n) as n, sum(r.d) as d, sum(r.n) filter (where x.who is not null) as nin
                              from pg_temp.rf r left join pg_temp.ua x on x.who = r.who and x.w = r.w where r.w >= h - 12 group by 1) q on q.w = g.w
                 left join (select ((t.created_at at time zone tz)::date - w0) / 7 as w, count(distinct t.family_id) as p from public.tasks t
                             join pg_temp.ua x on x.who = t.family_id and x.w = h - 12 + ((t.created_at at time zone tz)::date - w0) / 7
                             where (t.created_at at time zone tz)::date between w0 and p_to group by 1) c on c.w = g.w
                 left join (select u.w - h + 12 as w, count(distinct u.who) as p from pg_temp.uk u where u.key in ('approve', 'parent_done') and u.w >= h - 12 group by 1) a on a.w = g.w));
  -- konu satırları: 10 aileden az konu "Konusu bulunamayan"a katılır
  update pg_temp.rf r set topic = 'other' where r.topic <> 'other' and r.topic not in (select q.topic from pg_temp.rf q where q.w >= w1 group by 1 having count(distinct q.who) >= k);
  select count(distinct r.who) into small from pg_temp.rf r where r.topic = 'other' and r.w >= w1;
  if small between 1 and k - 1 then
    update pg_temp.rf r set topic = 'other' where r.topic = (select q.topic from pg_temp.rf q where q.w >= w1 and q.topic <> 'other' group by 1 order by count(distinct q.who), 1 limit 1);
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('topic', q.topic, 'reach', round(100.0 * q.p / tot), 'prev', case when o.p >= k and o.t >= k then round(100.0 * o.p / o.t) end, 'rate', round(100 * q.n / nullif(q.d, 0)),
           'per_week', round(q.n / nullif(q.wk, 0), 1), 'trend', h.t) order by q.p desc, q.topic), '[]'::jsonb) into top
    from (select r.topic, count(distinct r.who) as p, sum(r.n) as n, sum(r.d) as d, count(distinct (r.who, r.w)) as wk from pg_temp.rf r where r.w >= w1 group by 1) q
    left join lateral (select count(distinct r.who) filter (where r.topic = q.topic) as p, count(distinct r.who) as t from pg_temp.rf r where r.w >= w00 and r.w < w1) o on true
    left join lateral (select jsonb_agg(case when z.p >= k and z.t >= k then round(100.0 * z.p / z.t) end order by g.w) as t from generate_series(0, 11) g(w)
                         left join (select r.w - h + 12 as w, count(distinct r.who) filter (where r.topic = q.topic) as p, count(distinct r.who) as t from pg_temp.rf r where r.w >= h - 12 group by 1) z on z.w = g.w) h on true;
  res := res || jsonb_build_object('topics', top, 'labels', (select jsonb_object_agg(l.key, l.label) from public.topic_labels('routine') l));
  -- hazır rutin paketleri (uygulamanın gönderdiği paket kimliği)
  res := res || jsonb_build_object('packs', coalesce((
    select jsonb_agg(jsonb_build_object('label', q.l, 'reach', round(100.0 * q.p / tot)) order by q.p desc, q.l)
      from (select l.l, count(distinct w.who) as p from public.app_events v join pg_temp.uw w on w.uid = v.user_id
              join (values ('morning', 'Sabah rutini'), ('afterschool', 'Okul dönüşü'), ('evening', 'Sakin bir akşam'), ('chores', 'Haftalık ev işleri'), ('family', 'Ailece bir hafta'), ('weekend', 'Hafta sonu keyfi')) l(k, l)
                on l.k = regexp_replace(v.props ->> 'id', '-(k|ka|c)$', '')
             where v.app = 'parent' and v.event = 'routine.add' and w.who in (select r.who from pg_temp.rf r where r.w >= w1) and v.occurred_at >= s1::timestamp at time zone tz and v.occurred_at < (p_to + 1)::timestamp at time zone tz group by 1) q where q.p >= k), '[]'::jsonb));
  -- bizim hazır rutinlerimizden en yaygınları (yalnız ad okuma açıkken)
  if nm then
    res := res || jsonb_build_object('ready', coalesce((
      select jsonb_agg(jsonb_build_object('label', z.l, 'topic', z.topic, 'reach', round(100.0 * z.p / tot), 'rate', z.rate) order by z.p desc, z.l)
        from (select g.l, min(g.topic) as topic, count(distinct t.family_id) as p, round(100 * sum(f.n) / nullif(sum(f.d), 0)) as rate
                from (select public.topic_plain(x.text) as x, min(x.text) as l, min(x.topic) as topic from public.topic_gold x where x.kind = 'routine' and x.part = 'library' group by 1) g
                join (select y.id, y.family_id, public.topic_plain(y.title) as x from public.tasks y where y.family_id in (select w.who from pg_temp.uw w)) t on t.x = g.x
                join (select a.task_id, count(*) filter (where c.status in ('pending', 'approved')) as n, count(*) as d from public.task_assignments a
                        join public.tasks y on y.id = a.task_id
                        cross join lateral generate_series(greatest(s1, y.start_date, (y.created_at at time zone tz)::date)::timestamp, least(p_to, coalesce(y.end_date, p_to))::timestamp, interval '1 day') e(d)
                        left join public.completions c on c.task_id = y.id and c.child_id = a.child_id and c.date = e.d::date
                       where (y.recurring and y.repeat_kind = 'daily') or public.task_occurs_on(y, e.d::date) group by 1) f on f.task_id = t.id
               group by 1 having count(distinct t.family_id) >= k order by 3 desc, 1 limit 20) z), '[]'::jsonb));
  end if;
  return res;
end $$;

-- 10. Alışkanlıklar: "kullandığı haftada" ortalaması kullanılan haftalara bölünür
create or replace function public.usage_rows(p_app text, p_to date, p_weeks integer)
returns table (sort integer, grp text, key text, label text, kind text, state text, people integer, reach numeric, prev numeric, move_p numeric,
               per_week numeric, days_week numeric, again numeric, first_days numeric, exits numeric, trend jsonb)
language plpgsql security definer set search_path = '' as $$
declare k integer := public.analysis_min_cell(); s1 date := p_to - 7 * p_weeks + 1; t0 date := p_to - greatest(84, 14 * p_weeks) + 1;
        h integer := greatest(12, 2 * p_weeks); w1 integer := h - p_weeks; w0 integer := h - 2 * p_weeks;   -- h: yüklenen hafta sayısı
begin
  return query
  with it as (select * from public.usage_items() i where i.app = p_app),
  ac as materialized (select a.who, a.w, a.since, coalesce(c.w <= a.w, false) as v2 from pg_temp.ua a left join pg_temp.uc c on c.who = a.who),
  -- taban: dönem ve hesap başına (1 = bu dönem, 0 = önceki)
  bs as materialized (select a.who, (a.w >= w1)::integer as per, bool_or(a.v2) as v2, count(*) as wk from ac a where a.w >= w0 group by 1, 2),
  bn as (select v.cv, b.per, count(*)::numeric as n from bs b cross join (values (1), (2)) v(cv) where v.cv = 1 or b.v2 group by 1, 2),
  us as materialized (select u.key, u.who, (u.w >= w1)::integer as per, sum(u.n) as n, sum(u.d) as d, count(*) as w from pg_temp.uk u where u.w >= w0 group by 1, 2, 3),
  un as (select i.key, x.per, count(*)::numeric as n, sum(x.n) as uses, sum(x.d) as days, sum(x.w) as wk, count(*) filter (where x.w >= 2) as again, count(*) filter (where b.wk >= 2) as could
           from it i join us x on x.key = i.key join bs b on b.who = x.who and b.per = x.per and (i.cv = 1 or b.v2) group by 1, 2),
  ever as (select distinct u.key from pg_temp.uk u),
  -- ilk kullanım: yalnız bu pencerede kaydolan ve öğeyi kullanan hesaplar
  fs as (select z.key, count(*) as n, percentile_cont(0.5) within group (order by z.d) as med
           from (select u.key, u.who, min(u.f) - min(a.since) as d from pg_temp.uk u join (select distinct x.who, x.since from pg_temp.ua x where x.since >= t0) a on a.who = u.who where u.f >= a.since group by 1, 2) z group by 1),
  -- ekrandan çıkış: oturumun son ekranı bu muydu (yalnız ekran satırları)
  se as materialized (select v.who, v.sid, v.key, row_number() over (partition by v.sid order by v.at desc, v.id desc) as r from pg_temp.uv v where v.scr and v.sid is not null and v.day >= s1),
  ex as (select z.key, count(*) as sess, count(*) filter (where z.last) as outs, count(distinct z.who) filter (where z.last) as people from (select x.key, x.sid, x.who, bool_or(x.r = 1) as last from se x group by 1, 2, 3) z group by 1),
  -- 12 haftanın gidişi: o hafta uygulamaya girenlerin yüzde kaçı kullandı
  ww as materialized (select a.who, a.w - h + 12 as w, a.v2 from ac a where a.w >= h - 12),
  wb as (select v.cv, g.w, count(x.who)::numeric as n from (values (1), (2)) v(cv) cross join generate_series(0, 11) g(w) left join ww x on x.w = g.w and (v.cv = 1 or x.v2) group by 1, 2),
  wu as (select i.key, z.w, count(*)::numeric as n from it i join (select u.key, u.who, u.w - h + 12 as w from pg_temp.uk u where u.w >= h - 12) z on z.key = i.key join ww x on x.who = z.who and x.w = z.w and (i.cv = 1 or x.v2) group by 1, 2),
  tr as (select i.key, jsonb_agg(case when wb.n >= k and coalesce(wu.n, 0) >= k then round(100 * wu.n / wb.n) end order by wb.w) as t from it i join wb on wb.cv = i.cv left join wu on wu.key = i.key and wu.w = wb.w group by 1),
  j as (select i.*, coalesce(b1.n, 0) as b1, coalesce(b0.n, 0) as b0, coalesce(u1.n, 0) as n1, coalesce(u0.n, 0) as n0, u1.uses, u1.days, u1.wk, u1.again as ag, u1.could,
               case when i.cv = 2 and not exists (select 1 from pg_temp.uc) then 'update' when not exists (select 1 from ever e where e.key = i.key) then 'none'
                    when coalesce(b1.n, 0) < k or coalesce(u1.n, 0) < k then 'few' else 'ok' end as st
          from it i left join bn b1 on b1.cv = i.cv and b1.per = 1 left join bn b0 on b0.cv = i.cv and b0.per = 0
          left join un u1 on u1.key = i.key and u1.per = 1 left join un u0 on u0.key = i.key and u0.per = 0)
  select j.sort, j.grp, j.key, j.label, j.kind, j.st, case when j.st = 'ok' then (j.n1::integer / 5) * 5 end, case when j.st = 'ok' then round(100 * j.n1 / j.b1) end,
         case when j.st = 'ok' and j.b0 >= k and j.n0 >= k then round(100 * j.n0 / j.b0) end,
         case when j.st = 'ok' and j.b0 >= k and j.n0 >= k and (j.n1 + j.n0) < (j.b1 + j.b0)
              then public.stat_p((j.n1 / j.b1 - j.n0 / j.b0) / nullif(sqrt((j.n1 + j.n0) / (j.b1 + j.b0) * (1 - (j.n1 + j.n0) / (j.b1 + j.b0)) * (1 / j.b1 + 1 / j.b0)), 0)) end,
         case when j.st = 'ok' then round(j.uses / j.wk, 1) end, case when j.st = 'ok' then round(j.days / j.wk, 1) end,
         case when j.st = 'ok' and j.could >= k then round(100.0 * j.ag / j.could) end, case when j.st = 'ok' and fs.n >= k then round(fs.med::numeric) end,
         case when j.st = 'ok' and j.kind = 'screen' and ex.people >= k then round(100.0 * ex.outs / ex.sess) end, case when j.st in ('ok', 'few') then tr.t end
    from j left join fs on fs.key = j.key left join ex on ex.key = j.key left join tr on tr.key = j.key
   order by j.sort;
end $$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 3/22 20261227220000_session_races.sql ====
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

-- ==== 4/22 20261227230000_rls_speed.sql ====
-- Erişim kuralları (RLS) büyük tabloda hızlı çalışsın (27 Aralık 2026 stres denemesi: 6 bin aile, 325 bin tamamlama).
-- Kim neyi görür DEĞİŞMEZ. Eskiden "bu satırı görebilir mi" işlevi her satırda yeniden çalışıyordu; süzgeçsiz tek bir okuma
-- 12 sn işlemci harcıyordu. Şimdi kişinin kendi listesi sorgu başında bir kez çıkarılır, tablo dizinle okunur.
-- Eşitlik denetimi: test/after_each_isolation.sql her testten sonra bütün uzman, ebeveyn ve çocuklar için iki yolu karşılaştırır.
-- Yalnız okuma (USING) ifadeleri değişir; yazma koşulları (WITH CHECK) aynı kalır. Tekrar çalıştırılabilir.

-- Uzmanın bu klinikte gördüğü çocuklar: clinic_sees_child ile aynı kural, tek seferde
create or replace function public.clinic_child_ids() returns uuid[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct l.child_id), '{}')
    from public.clinic_links l
    join public.clinic_members m on m.clinician_id = auth.uid() and m.clinic_id = l.clinic_id and m.status = 'active'
   where l.status = 'active' and l.clinic_id = (select public.my_clinic_id()) and (select public.clinician_access())
     and (m.role = 'owner' or l.clinician_id = m.clinician_id
          or exists (select 1 from public.clinic_link_access a where a.link_id = l.id and a.clinician_id = m.clinician_id))
     and ((select public.clinic_active((select public.my_clinic_id())))
          or l.family_id in (select public.clinic_open_families((select public.my_clinic_id()))))
$$;
create or replace function public.clinic_task_ids() returns uuid[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct a.task_id), '{}') from public.task_assignments a where a.child_id = any ((select public.clinic_child_ids())::uuid[])
$$;
-- Çocuk cihazına atanmış rutinler: task_assigned_to_me ile aynı kural
create or replace function public.my_task_ids() returns uuid[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct a.task_id), '{}') from public.task_assignments a join public.children c on c.id = a.child_id where c.user_id = auth.uid()
$$;
revoke execute on function public.clinic_child_ids(), public.clinic_task_ids(), public.my_task_ids() from public, anon;
grant execute on function public.clinic_child_ids(), public.clinic_task_ids(), public.my_task_ids() to authenticated;

alter policy "tamamlama: bağlı klinik okur" on public.completions using (child_id = any ((select public.clinic_child_ids())::uuid[]));
alter policy "tamamlama: ebeveyn" on public.completions using (family_id = (select public.my_family_id()));
alter policy "tamamlama: çocuk okur" on public.completions using (child_id = (select public.my_child_id()));
alter policy "tamamlama olayı: bağlı klinik okur" on public.completion_events using (child_id = any ((select public.clinic_child_ids())::uuid[]));
alter policy "tamamlama olayı: aile okur" on public.completion_events using (family_id = (select public.my_family_id()));
alter policy "abc: bağlı klinik okur" on public.abc_events using (child_id = any ((select public.clinic_child_ids())::uuid[]));
alter policy "abc: aile" on public.abc_events using (family_id = (select public.my_family_id()));
alter policy "atama: bağlı klinik okur" on public.task_assignments using (child_id = any ((select public.clinic_child_ids())::uuid[]));
alter policy "atama: ebeveyn" on public.task_assignments using (family_id = (select public.my_family_id()));
alter policy "atama: çocuk okur" on public.task_assignments using (child_id = (select public.my_child_id()));
alter policy "görev: bağlı klinik okur" on public.tasks using (id = any ((select public.clinic_task_ids())::uuid[]));
alter policy "görev: ebeveyn" on public.tasks using (family_id = (select public.my_family_id()));
alter policy "görev: çocuk okur" on public.tasks using (id = any ((select public.my_task_ids())::uuid[]));
alter policy "çocuk: bağlı klinik okur" on public.children using (id = any ((select public.clinic_child_ids())::uuid[]));
alter policy "çocuk: ebeveyn" on public.children using (family_id = (select public.my_family_id()));
alter policy "çocuk: kendi kaydı" on public.children using (user_id = (select auth.uid()));
alter policy "mesaj: ebeveyn okur" on public.messages using (family_id = (select public.my_family_id()));
alter policy "mesaj: ebeveyn siler" on public.messages using (family_id = (select public.my_family_id()));
alter policy "mesaj: çocuk okur" on public.messages using (child_id = (select public.my_child_id()));
alter policy "coin: ebeveyn okur" on public.coin_ledger using (family_id = (select public.my_family_id()));
alter policy "coin: çocuk okur" on public.coin_ledger using (child_id = (select public.my_child_id()));
alter policy "taş: ebeveyn okur" on public.sun_stone_ledger using (family_id = (select public.my_family_id()));
alter policy "taş: çocuk okur" on public.sun_stone_ledger using (child_id = (select public.my_child_id()));
alter policy "istek: ebeveyn okur" on public.reward_requests using (family_id = (select public.my_family_id()));
alter policy "istek: çocuk okur" on public.reward_requests using (child_id = (select public.my_child_id()));
alter policy "bildirim: kendi okur" on public.notifications using (user_id = (select auth.uid()));
alter policy "bildirim: kendi okundu" on public.notifications using (user_id = (select auth.uid()));
alter policy "bildirim: kendi siler" on public.notifications using (user_id = (select auth.uid()));

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 5/22 20261227240000_analysis_speed.sql ====
-- Analiz satırları daha hızlı (27 Aralık 2026 stres denemesi: 6 bin aile). Sonuç değişmez.
-- Haftanın günü, hafta ve ay yazıları satır başına değil gün başına bir kez hesaplanır.
-- Rutin oranında yapılan günler rutin başına bir kez toplanır; eskiden her gün için bütün geçmiş taranıyordu. Tekrar çalıştırılabilir.

create or replace function public.analysis_wide(p_metric text, p_from date, p_to date)
returns table (who uuid, child uuid, day date, num numeric, den numeric, week text, month text, weekday text, hour text, part text, skill text,
               difficulty text, kind text, app text, platform text, version text, age_band text, kids text, tenure text, linked text, plan text, topic text)
language plpgsql stable security definer set search_path = '' as $$
declare
  tz constant text := 'Europe/Istanbul';
  w text := (select x.who from public.analysis_metrics() x where x.metric = p_metric);
  need_plan boolean := (select 'plan' = any (x.dims) from public.analysis_metrics() x where x.metric = p_metric);
begin
  if w = 'family' then
    return query
      with gun as materialized (   -- gün başına bir kez; milyonlarca satırda yeniden hesaplanmasın
        select x.d::date as day, (x.d::date - (extract(isodow from x.d)::integer - 1))::text as week, to_char(x.d, 'YYYY-MM') as month, extract(isodow from x.d)::text as weekday
          from generate_series(p_from::timestamp, p_to::timestamp, interval '1 day') x(d)
      ), skip as materialized (
        select i.id from public.internal_accounts i where i.kind = 'family'
        union select p.family_id from public.profiles p join public.admin_users a on a.user_id = p.id where p.family_id is not null
      ), fam as materialized (
        select f.id, (f.created_at at time zone tz)::date as since, case when k.n >= 3 then '3+' else coalesce(k.n, 0)::text end as kids, l.spans,
               case when need_plan then public.family_access_of(f.id) ->> 'state' end as plan
          from public.families f
          left join (select c.family_id, count(*) as n from public.children c group by 1) k on k.family_id = f.id
          left join (select x.family_id, range_agg(daterange((x.consent_at at time zone tz)::date, (x.revoked_at at time zone tz)::date)) as spans
                       from public.clinic_links x where x.consent_at is not null and (x.revoked_at is null or x.revoked_at >= x.consent_at) group by 1) l on l.family_id = f.id
         where f.id not in (select s.id from skip s)
      ), kid as materialized (select c.id, coalesce(c.age_band, case when c.birthday is not null then public.suggest_age_band(c.birthday) end) as band from public.children c)
      select r.who, r.child, r.day, r.num, r.den, g.week, g.month, g.weekday,
             public.analysis_hour(r.hr), r.part, r.skill, r.difficulty, r.kind, r.app, r.platform, r.version, kid.band, fam.kids,
             case when r.day - fam.since < 7 then '1' when r.day - fam.since < 28 then '2' when r.day - fam.since < 91 then '3' else '4' end,
             case when coalesce(fam.spans @> r.day, false) then 'yes' else 'no' end, fam.plan, r.topic
        from public.analysis_facts(p_metric, p_from, p_to) r left join gun g on g.day = r.day join fam on fam.id = r.who left join kid on kid.id = r.child;
  else
    return query
      with gun as materialized (   -- gün başına bir kez; milyonlarca satırda yeniden hesaplanmasın
        select x.d::date as day, (x.d::date - (extract(isodow from x.d)::integer - 1))::text as week, to_char(x.d, 'YYYY-MM') as month, extract(isodow from x.d)::text as weekday
          from generate_series(p_from::timestamp, p_to::timestamp, interval '1 day') x(d)
      ), ok as materialized (
        select c.id, (c.created_at at time zone tz)::date as since from public.clinicians c where not public.is_internal('clinic', c.clinic_id))
      select r.who, r.child, r.day, r.num, r.den, g.week, g.month, g.weekday,
             public.analysis_hour(r.hr), r.part, r.skill, r.difficulty, r.kind, r.app, r.platform, r.version, null::text, null::text,
             case when r.day - ok.since < 7 then '1' when r.day - ok.since < 28 then '2' when r.day - ok.since < 91 then '3' else '4' end, null::text, null::text, null::text
        from public.analysis_facts(p_metric, p_from, p_to) r left join gun g on g.day = r.day join ok on ok.id = r.who;
  end if;
end $$;

create or replace function public.analysis_facts(p_metric text, p_from date, p_to date)
returns table (who uuid, child uuid, day date, hr integer, num numeric, den numeric,
               skill text, difficulty text, part text, kind text, app text, platform text, version text, topic text)
language plpgsql stable security definer set search_path = '' as $$
declare tz constant text := 'Europe/Istanbul';
begin
  if p_metric = 'routine_rate' then   -- bugün sayılmaz: gün bitmeden oran düşük görünür
    return query
      with tk as materialized (select x.id, x.topic from public.topic_tasks() x),
      dn as materialized (   -- rutin ve çocuk başına yapılan günler, bir kez; geçmiş uzadıkça yavaşlamasın
        select c.task_id, c.child_id, array_agg(c.date) as days from public.completions c
         where c.date between p_from and p_to and c.status in ('pending', 'approved') group by 1, 2
      )
      select a.family_id, a.child_id, g.d::date, null::integer,
             (case when g.d::date = any (dn.days) then 1 else 0 end)::numeric, 1::numeric,
             t.skill, a.difficulty, t.day_part, null::text, null::text, null::text, null::text, tk.topic
        from public.tasks t
        join tk on tk.id = t.id
        join public.task_assignments a on a.task_id = t.id
        left join dn on dn.task_id = a.task_id and dn.child_id = a.child_id
        cross join lateral generate_series(greatest(p_from, t.start_date, (t.created_at at time zone tz)::date)::timestamp,
                                           least(p_to, coalesce(t.end_date, p_to), (now() at time zone tz)::date - 1)::timestamp, interval '1 day') g(d)
       where (t.recurring and t.repeat_kind = 'daily') or public.task_occurs_on(t, g.d::date);   -- her gün olanda başlangıç/bitiş yukarıda; işlev çağrısı pahalı
  elsif p_metric in ('routine_done', 'declined_rate', 'declined_reasons', 'approval_hours', 'approval_late') then
    return query
      with tk as materialized (select x.id, x.topic from public.topic_tasks() x)
      select c.family_id, c.child_id, c.date, extract(hour from c.child_done_at at time zone tz)::integer,
             case p_metric when 'declined_rate' then (c.status = 'declined')::integer::numeric
                           when 'approval_hours' then (extract(epoch from c.reviewed_at - c.child_done_at) / 3600)::numeric
                           when 'approval_late' then (c.reviewed_at - c.child_done_at > interval '24 hours')::integer::numeric
                           else 1::numeric end,
             1::numeric, t.skill, a.difficulty, t.day_part,
             case when p_metric = 'declined_reasons' then coalesce(c.decline_reason, 'none') end, null::text, null::text, null::text, tk.topic
        from public.completions c
        join public.tasks t on t.id = c.task_id
        join tk on tk.id = t.id
        left join public.task_assignments a on a.task_id = c.task_id and a.child_id = c.child_id
       where c.date between p_from and p_to
         and case p_metric when 'routine_done' then c.status in ('pending', 'approved')
                           when 'declined_reasons' then c.status = 'declined'
                           when 'approval_hours' then c.reviewed_by is not null and c.reviewed_at >= c.child_done_at
                           when 'approval_late' then c.reviewed_by is not null and c.reviewed_at >= c.child_done_at
                           else true end;
  elsif p_metric = 'reward_requests' then
    return query
      select r.family_id, r.child_id, (r.created_at at time zone tz)::date, null::integer, r.quantity::numeric, 1::numeric,
             null::text, null::text, null::text, r.status, null::text, null::text, null::text, null::text
        from public.reward_requests r
       where (r.created_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'coin_flow' then   -- kazanılan ve harcanan İnci; miktarın kendisi, yön kind'da
    return query
      select l.family_id, l.child_id, (l.created_at at time zone tz)::date, null::integer, abs(l.amount)::numeric, 1::numeric,
             null::text, null::text, null::text, l.reason, null::text, null::text, null::text, null::text
        from public.coin_ledger l where (l.created_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'new_families' then
    return query
      select f.id, null::uuid, (f.created_at at time zone tz)::date, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, null::text, null::text, null::text, null::text, null::text
        from public.families f where (f.created_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'activation' then   -- gün = kayıt günü; yalnız ilk 7 günü dolan aile. Adımlar birbirinden bağımsız sayılır
    return query
      select f.id, null::uuid, f.since, null::integer, s.ok::integer::numeric, 1::numeric,
             null::text, null::text, null::text, s.k, null::text, null::text, null::text, null::text
        from (select x.id, x.created_at, (x.created_at at time zone tz)::date as since from public.families x) f
       cross join lateral (values
         ('1_child', exists (select 1 from public.children c where c.family_id = f.id and c.created_at < f.created_at + interval '7 days')),
         ('2_routine', exists (select 1 from public.tasks t where t.family_id = f.id and t.created_at < f.created_at + interval '7 days')),
         ('3_game', exists (select 1 from public.children c join public.activity_days y on y.user_id = c.user_id and y.app = 'child'
                             where c.family_id = f.id and y.day <= f.since + 6)),
         ('4_done', exists (select 1 from public.completions c where c.family_id = f.id and c.status <> 'declined' and c.child_done_at < f.created_at + interval '7 days')),
         ('5_approve', exists (select 1 from public.completions c where c.family_id = f.id and c.reviewed_by is not null and c.reviewed_at < f.created_at + interval '7 days'))) s(k, ok)
       where f.since between p_from and least(p_to, (now() at time zone tz)::date - 8);
  elsif p_metric = 'retention' then   -- gün = kayıt günü; o hafta içinde Moyo'yu en az bir gün açan aile. Yalnız haftası dolan aile
    return query
      select f.id, null::uuid, f.since, null::integer,
             (exists (select 1 from public.profiles p join public.activity_days y on y.user_id = p.id and y.app = 'parent'
                       where p.family_id = f.id and y.day between f.since + 7 * w.n - 7 and f.since + 7 * w.n - 1))::integer::numeric, 1::numeric,
             null::text, null::text, null::text, 'w' || lpad(w.n::text, 2, '0'), null::text, null::text, null::text, null::text
        from (select x.id, (x.created_at at time zone tz)::date as since from public.families x) f
       cross join (values (2), (4), (8), (12)) w(n)
       where f.since between p_from and p_to and f.since + 7 * w.n - 1 < (now() at time zone tz)::date;
  elsif p_metric = 'premium_rate' then   -- gün = kayıt günü; mağazadan ya da webden üyelik başlatmış aile (elle verilen sayılmaz). Kayıttan 14 gün geçmiş olmalı
    return query
      select f.id, null::uuid, f.since, null::integer,
             (exists (select 1 from public.family_subscriptions s where s.family_id = f.id and s.source <> 'manual' and (s.plan = 'premium' or s.started_at is not null)))::integer::numeric,
             1::numeric, null::text, null::text, null::text, null::text, null::text, null::text, null::text, null::text
        from (select x.id, (x.created_at at time zone tz)::date as since from public.families x) f
       where f.since between p_from and least(p_to, (now() at time zone tz)::date - 14);
  elsif p_metric = 'nudge_open' then
    return query
      select p.family_id, null::uuid, l.day, null::integer, (l.opened_at is not null)::integer::numeric, 1::numeric,
             null::text, null::text, null::text, l.rule_key, null::text, null::text, null::text, null::text
        from public.nudge_log l join public.profiles p on p.id = l.user_id
       where l.product = 'parent' and l.result = 'sent' and l.day between p_from and least(p_to, (now() at time zone tz)::date - 2);
  elsif p_metric = 'active_families' then
    return query
      select coalesce(p.family_id, c.family_id), c.id, d.day, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, null::text, d.app, u.platform, u.app_version, null::text
        from public.activity_days d
        left join public.profiles p on p.id = d.user_id and d.app = 'parent'
        left join public.children c on c.user_id = d.user_id and d.app = 'child'
        left join public.user_activity u on u.user_id = d.user_id and u.app = d.app
       where d.app in ('parent', 'child') and d.day between p_from and p_to and coalesce(p.family_id, c.family_id) is not null;
  elsif p_metric = 'feature_use' then
    return query
      select p.family_id, null::uuid, (e.occurred_at at time zone tz)::date, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, e.event, e.app, e.platform, e.app_version, null::text
        from public.app_events e join public.profiles p on p.id = e.user_id
       where e.app = 'parent' and e.event <> 'app.open' and (e.occurred_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'suggestion_accept' then
    return query
      select s.family_id, s.child_id, (s.decided_at at time zone tz)::date, null::integer,
             (s.status = 'accepted')::integer::numeric, 1::numeric, s.skill, s.difficulty, null::text, null::text, null::text, null::text, null::text, null::text
        from public.clinic_task_suggestions s
       where s.status in ('accepted', 'declined') and (s.decided_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'clinic_active' then
    return query
      select d.user_id, null::uuid, d.day, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, null::text, d.app, u.platform, u.app_version, null::text
        from public.activity_days d
        join public.clinicians c on c.id = d.user_id
        left join public.user_activity u on u.user_id = d.user_id and u.app = d.app
       where d.app = 'clinic' and d.day between p_from and p_to;
  elsif p_metric = 'clinic_feature_use' then
    return query
      select e.user_id, null::uuid, (e.occurred_at at time zone tz)::date, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, e.event, e.app, e.platform, e.app_version, null::text
        from public.app_events e join public.clinicians c on c.id = e.user_id
       where e.app = 'clinic' and e.event <> 'app.open' and (e.occurred_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'behavior_count' and public.analysis_behavior_on() then
    -- yalnız ebeveynin kendi kaydı; metin alanları ve ses okunmaz
    return query
      select b.family_id, b.child_id, (b.occurred_at at time zone tz)::date, extract(hour from b.occurred_at at time zone tz)::integer,
             1::numeric, 1::numeric, null::text, null::text, b.day_part, b.intensity::text, null::text, null::text, null::text, null::text   -- davranış yazısı hiç okunmaz (hukuk_notlari AD)
        from public.abc_events b
       where (b.occurred_at at time zone tz)::date between p_from and p_to;
  end if;
end $$;

notify pgrst, 'reload schema';

-- ==== 6/22 20261227250000_template_wording.sql ====
-- Hazır rutin yazımı: "Anne ya da babana" yerine "Annene ya da babana" (27 Aralık 2026; Moyo penceresinin bulgusu).
-- Yalnız bizim hazır şablonumuz ve konu deneme setindeki örneği değişir; ailelerin kaydettiği rutinlere dokunulmaz. Tekrar çalıştırılabilir.
-- Kaynak: veri/gorev_sablonlari.json (gs_home_003), veri/konu_deneme_seti.json.

update public.task_templates set title = 'Annene ya da babana bugün neye yardım edebileceğini sor'
 where key = 'gs_home_003' and title = 'Anne ya da babana bugün neye yardım edebileceğini sor';

update public.topic_gold g set text = 'Annene ya da babana bugün neye yardım edebileceğini sor'
 where g.text = 'Anne ya da babana bugün neye yardım edebileceğini sor'
   and not exists (select 1 from public.topic_gold o where o.kind = g.kind and o.part = g.part and o.icon = g.icon and o.text = 'Annene ya da babana bugün neye yardım edebileceğini sor');

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 7/22 20261227260000_family_one_step.sql ====
-- Ailenin iki işlemi tek adımda biter: ya hepsi olur ya hiçbiri (27 Aralık 2026; Moyo penceresinin bulgusu). Tekrar çalıştırılabilir.
-- 1. Öneriyi kabul: bugün önce "kabul edildi" yazılıyor, rutin ayrı istekle ekleniyor. İkinci istek düşerse uzman "kabul etti" görür,
--    ailenin listesinde rutin yoktur. Artık rutin, çocuk ataması ve karar aynı işlemde yazılır; iki ebeveyn aynı anda kabul ederse rutin bir kez eklenir.
-- 2. Uzmandan ayrılma: birden çok çocuk tek tek ayrılıyor. Yarıda kalırsa bir çocuğun verisi paylaşılmaya devam eder. Artık hepsi birlikte ayrılır.
-- Eski uygulama sürümleri etkilenmez: bugünkü yollar aynen çalışır.

-- Karar verilmiş değişiklik önerisi, hedef rutin silinince kaybolmaz: uzman kararı görmeye devam eder. Bekleyen öneri eskisi gibi rutinle birlikte gider.
alter table public.clinic_task_suggestions drop constraint if exists cts_kind_check;
alter table public.clinic_task_suggestions add constraint cts_kind_check check (
  (kind = 'new' and target_task_id is null and not change_remove)
  or (kind = 'change' and (target_task_id is not null or status in ('accepted', 'declined'))));
create or replace function public.cts_change_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.kind = 'change' and not (tg_op = 'UPDATE' and new.target_task_id is null) and not exists (
       select 1 from public.tasks t join public.task_assignments a on a.task_id = t.id
        where t.id = new.target_task_id and t.family_id = new.family_id and a.child_id = new.child_id) then
    raise exception 'Değişiklik önerisi yalnız bu çocuğun adımına yapılır';
  end if;
  return new;
end $$;
revoke execute on function public.cts_change_guard() from public, anon, authenticated;
create or replace function public.tasks_keep_decided_suggestions() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.clinic_task_suggestions set target_task_id = null where target_task_id = old.id and status in ('accepted', 'declined');
  return old;
end $$;
revoke execute on function public.tasks_keep_decided_suggestions() from public, anon, authenticated;
drop trigger if exists tasks_keep_decided_suggestions on public.tasks;
create trigger tasks_keep_decided_suggestions before delete on public.tasks for each row execute function public.tasks_keep_decided_suggestions();

-- p_accept: [{ "suggestion_id": …, "id": rutin kimliği, "task": {…}, "children": […], "parents": […] }]; suggestion_id dışındaki alanlar family_tasks_save ile aynı.
--   Yeni rutin önerisinde id uygulamanın ürettiği kimliktir; değişiklik önerisinde önerinin hedef rutinidir. "Artık yapılmasın" önerisinde yalnız suggestion_id yeter.
-- p_decline: "şimdilik değil" denen önerilerin kimlikleri. Dönen: bu çağrıda karar verilen öneri sayısı (aynı istek yeniden gelirse 0).
create or replace function public.family_suggestions_accept(p_accept jsonb default '[]', p_decline uuid[] default '{}') returns integer
language plpgsql security invoker set search_path = '' as $$
declare
  fam uuid := public.my_family_id();
  yes uuid[]; no uuid[] := coalesce(p_decline, '{}');
  s public.clinic_task_suggestions%rowtype;
  it jsonb; save jsonb := '[]'; tid uuid; fresh uuid[] := '{}'; n integer := 0; today date := public.tr_today();
begin
  if fam is null then raise exception 'Önce giriş yapmalısın' using errcode = '42501'; end if;
  if p_accept is null or jsonb_typeof(p_accept) <> 'array' then raise exception 'Öneri listesi geçersiz' using errcode = '22023'; end if;
  select coalesce(array_agg((x ->> 'suggestion_id')::uuid), '{}') into yes from jsonb_array_elements(p_accept) x;
  if cardinality(yes) + cardinality(no) not between 1 and 50 or array_position(yes || no, null) is not null
     or (select count(distinct u) from unnest(yes || no) u) <> cardinality(yes || no) then
    raise exception 'Öneri listesi geçersiz' using errcode = '22023';
  end if;
  -- önce rutinler, sonra öneriler: rutin silme ve düzenleme de bu sırayla kilitler, karşılıklı bekleme olmaz
  perform 1 from public.tasks t where t.family_id = fam
     and (t.id in (select c.target_task_id from public.clinic_task_suggestions c where c.id = any (yes || no) and c.family_id = fam)
          or t.id in (select (x ->> 'id')::uuid from jsonb_array_elements(p_accept) x))
   order by t.id for update;
  -- hep aynı sırada kilitlenir: iki ebeveyn aynı anda karar verirse ikincisi ilkinin sonucunu görür
  for s in select * from public.clinic_task_suggestions c where c.id = any (yes || no) and c.family_id = fam and c.status <> 'draft' order by c.id for update loop
    n := n + 1;
    it := (select x from jsonb_array_elements(p_accept) x where (x ->> 'suggestion_id')::uuid = s.id);
    tid := case when s.kind = 'change' then s.target_task_id else (it ->> 'id')::uuid end;
    if s.status <> 'pending' then
      -- yanıtı kaybolan isteğin tekrarı: aynı karar, aynı rutin → sorun yok
      if (s.id = any (yes) and s.status = 'accepted' and (s.kind = 'change' or s.task_id = tid)) or (s.id = any (no) and s.status = 'declined') then continue; end if;
      raise exception 'Bu öneriye daha önce karar verilmiş' using errcode = '55000', hint = 'already_decided';
    end if;
    fresh := fresh || s.id;
    if s.id = any (yes) and not s.change_remove then
      if tid is null or (it ->> 'id') is not null and (it ->> 'id')::uuid <> tid then raise exception 'Görev kimliği geçersiz' using errcode = '22023'; end if;
      save := save || jsonb_build_array((it - 'suggestion_id') || jsonb_build_object('id', tid));
    end if;
  end loop;
  if n <> cardinality(yes || no) then raise exception 'Öneri bulunamadı' using errcode = '42501'; end if;

  if jsonb_array_length(save) > 0 then
    perform public.family_tasks_save(save);
    -- kabul edilen rutin önerinin çocuğuna atanmış olmalı; yoksa uzman "kabul etti" görür, çocuk rutini görmez
    if exists (select 1 from public.clinic_task_suggestions c join jsonb_array_elements(p_accept) x on (x ->> 'suggestion_id')::uuid = c.id
                where c.id = any (fresh) and not c.change_remove
                  and not exists (select 1 from public.task_assignments a where a.task_id = coalesce(c.target_task_id, (x ->> 'id')::uuid) and a.child_id = c.child_id)) then
      raise exception 'Rutin, önerinin yapıldığı çocuğa atanmalı' using errcode = '22023';
    end if;
  end if;
  update public.clinic_task_suggestions c
     set status = case when c.id = any (yes) then 'accepted' else 'declined' end, decided_at = now(),
         task_id = case when c.id = any (yes) and c.kind = 'new' then (select (x ->> 'id')::uuid from jsonb_array_elements(p_accept) x where (x ->> 'suggestion_id')::uuid = c.id) else c.task_id end
   where c.id = any (fresh);
  -- "artık yapılmasın": başlamamış rutin silinir, başlamış olan bugün biter (uygulamadaki kural)
  update public.tasks t set end_date = least(coalesce(t.end_date, today), today)
   where t.family_id = fam and t.start_date <= today and t.id in (select c.target_task_id from public.clinic_task_suggestions c where c.id = any (fresh) and c.change_remove and c.status = 'accepted');
  delete from public.tasks t
   where t.family_id = fam and t.start_date > today and t.id in (select c.target_task_id from public.clinic_task_suggestions c where c.id = any (fresh) and c.change_remove and c.status = 'accepted');
  return cardinality(fresh);
end $$;
revoke execute on function public.family_suggestions_accept(jsonb, uuid[]) from public, anon;
grant execute on function public.family_suggestions_accept(jsonb, uuid[]) to authenticated;

-- Ailenin seçtiği paylaşımlar birlikte biter. Zaten bitmiş olan sayılmaz; listede ailenin olmayan bir paylaşım varsa hiçbiri değişmez.
create or replace function public.family_links_revoke(p_link_ids uuid[]) returns integer
language plpgsql security definer set search_path = '' as $$
declare fam uuid := public.my_family_id(); ids uuid[]; n integer;
begin
  if fam is null then raise exception 'Önce giriş yapmalısın' using errcode = '42501'; end if;
  select array_agg(distinct u) into ids from unnest(p_link_ids) u;
  if coalesce(cardinality(ids), 0) not between 1 and 50 or array_position(ids, null) is not null then raise exception 'Paylaşım listesi geçersiz' using errcode = '22023'; end if;
  perform 1 from public.clinic_links l where l.id = any (ids) and l.family_id = fam order by l.id for update;
  get diagnostics n = row_count;
  if n <> cardinality(ids) then raise exception 'Paylaşım bulunamadı' using errcode = '42501'; end if;
  update public.clinic_links l set status = 'revoked', revoked_at = now(), revoked_by = auth.uid() where l.id = any (ids) and l.family_id = fam and l.status = 'active';
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.family_links_revoke(uuid[]) from public, anon;
grant execute on function public.family_links_revoke(uuid[]) to authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 8/22 20261228100000_family_actions_safe.sql ====
-- Ailenin işlemleri: aynı anda gelen, yarıda kalan ya da yeniden denenen istekler (28 Aralık 2026 derin inceleme). Tekrar çalıştırılabilir.
-- Var olan işlevlerin gövdesi değişir; give_reward isteğe bağlı bir alan, game_saves bir sütun kazanır. Test: test_family_actions_safe.sql, es_zamanli.sh.

-- 1. Aileden ayrılma: iki ebeveyn aynı anda başka ailelere geçerse ikisi de ötekini "hâlâ ailede" görüyor, aile çocuklarıyla birlikte siliniyordu.
CREATE OR REPLACE FUNCTION public.join_family(p_code text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  uid uuid := auth.uid();
  inv public.invite_codes%rowtype;
  old_fid uuid;
  t json;
begin
  if uid is null or not exists (select 1 from public.profiles where id = uid) then
    raise exception 'Önce giriş yapmalısın' using errcode = '42501';
  end if;
  t := public.code_throttled();
  if t is not null then return t; end if;

  select * into inv from public.invite_codes
    where code = upper(trim(p_code)) and kind = 'parent'
    for update;
  if not found then return public.code_rejected('not_found'); end if;
  if public.code_problem(inv.used_at, inv.expires_at) is not null then
    return public.code_rejected(public.code_problem(inv.used_at, inv.expires_at));
  end if;

  select family_id into old_fid from public.profiles where id = uid for update;
  perform 1 from public.families where id = old_fid for update;   -- son kalan ebeveyn denetimi sırayla yapılır
  if old_fid = inv.family_id then
    raise exception 'Zaten bu ailedesin';
  end if;
  if old_fid is not null
     and not exists (select 1 from public.profiles where family_id = old_fid and id <> uid)
     and (exists (select 1 from public.children where family_id = old_fid)
          or exists (select 1 from public.tasks where family_id = old_fid)) then
    raise exception 'Kendi hesabında kayıtlı çocuk ya da rutin var; katılırsan silinir. Önce onları sil ya da başka bir e-postayla katıl.';
  end if;

  update public.profiles set family_id = inv.family_id, invited_by = inv.created_by where id = uid;
  update public.invite_codes set used_at = now(), used_by = uid where code = inv.code;
  if old_fid is not null and not exists (select 1 from public.profiles where family_id = old_fid) then
    delete from public.families where id = old_fid;
  end if;
  return json_build_object('family_id', inv.family_id);
end $function$

;

-- parent_assignments_guard (önceki tanım: migrations/20261105210000_macera_server_texts.sql)
create or replace function public.parent_assignments_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and (new.task_id <> old.task_id or new.user_id <> old.user_id or new.family_id <> old.family_id) then
    raise exception 'Atama değiştirilemez; silip yeniden ekle';
  end if;
  if public.task_family(new.task_id) is distinct from new.family_id then
    raise exception 'Adım bu ailenin değil';
  end if;
  if not exists (select 1 from public.profiles p where p.id = new.user_id and p.family_id = new.family_id) then
    raise exception 'Yalnız ailedeki bir ebeveyne atanabilir' using hint = 'not_family_parent';
  end if;
  return new;
end $$;

-- 1b. Hesap silme: son iki ebeveyn aynı anda silerse çocukların kaydı sahipsiz kalıyordu; klinikte de sahip silerken yerine geçecek uzman aynı anda ayrılabiliyordu.
create or replace function public.account_delete_of(p_uid uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  fid uuid;
  r record;
  heir uuid;
  sole uuid[] := '{}';
begin
  select family_id into fid from public.profiles where id = p_uid;
  perform 1 from public.families where id = fid for update;   -- join_family ile aynı kilit
  perform 1 from public.clinics c where c.id in (select x.clinic_id from public.clinic_members x where x.clinician_id = p_uid and x.status = 'active') order by c.id for update;
  if fid is not null and not exists (select 1 from public.profiles where family_id = fid and id <> p_uid) then
    delete from public.families where id = fid;
  end if;
  if exists (select 1 from public.clinicians where id = p_uid) then
    for r in select x.clinic_id, x.role from public.clinic_members x where x.clinician_id = p_uid and x.status = 'active' loop
      select y.clinician_id into heir from public.clinic_members y
       where y.clinic_id = r.clinic_id and y.status = 'active' and y.clinician_id <> p_uid
       order by (y.role <> 'owner'), y.joined_at limit 1;
      if heir is null then
        sole := sole || r.clinic_id;
      elsif r.role = 'owner' then
        update public.clinic_members set role = 'owner' where clinic_id = r.clinic_id and clinician_id = heir;
        update public.clinicians set role = 'owner' where id = heir and clinic_id = r.clinic_id;
        update public.clinic_links set clinician_id = heir where clinic_id = r.clinic_id and clinician_id = p_uid;
      else
        update public.clinic_links set clinician_id = null where clinic_id = r.clinic_id and clinician_id = p_uid;
      end if;
    end loop;
    -- kimsenin varsayılan alanı silinecek alanda kalmasın (başka uzmanın satırı silinmesin)
    update public.clinicians m set clinic_id = public.clinician_personal_workspace_for(m.id), role = 'owner'
     where m.id <> p_uid and m.clinic_id = any (sole);
    delete from public.clinics where id = any (sole) or personal_of = p_uid;
  end if;
  delete from auth.users where id = p_uid;
end $$;
create or replace function public.clinic_leave()
returns void language plpgsql security definer set search_path = '' as $$
declare
  cid uuid := public.my_clinic_id();
  nm text := coalesce(nullif((select name from public.clinicians where id = auth.uid()), ''), 'Bir uzman');
  r record;
begin
  if cid is null then raise exception 'not_member'; end if;
  if (select personal_of from public.clinics where id = cid) is not null then raise exception 'personal_workspace'; end if;
  perform 1 from public.clinics where id = cid for update;   -- account_delete_of ile aynı kilit
  if public.my_clinic_role() = 'owner' then raise exception 'owner_cannot_leave'; end if;
  perform public.clinic_member_end(cid, auth.uid());
  for r in select clinician_id from public.clinic_members where clinic_id = cid and role = 'owner' and status = 'active' loop
    perform public.notify(r.clinician_id, 'clinic', 'team_left', nm || ' ekipten ayrıldı', '',
      jsonb_build_object('clinic_id', cid, 'clinician_id', auth.uid()));
  end loop;
end $$;

-- 2. Uzman daveti: planın hazırlandığı çocuk zaten paylaşılıyorsa plan kardeşine uygulanıyordu. Artık davet harcanmadan açık hata verilir.
create or replace function public.redeem_clinic_invite_children(p_code text, p_child_ids uuid[], p_share_history boolean default false,
                                                               p_consent_version text default null, p_plan_child uuid default null,
                                                               p_share_consent text default null)
returns json language plpgsql security definer set search_path = '' as $$
declare
  fid uuid := public.my_family_id();
  inv public.clinic_invites%rowtype;
  ids uuid[] := '{}';
  plan_links uuid[];
  lid uuid;
  t json;
  why text;
  visible integer := 0;
begin
  if fid is null then raise exception 'Önce ebeveyn olarak giriş yapmalısın'; end if;
  if coalesce(array_length(p_child_ids, 1), 0) = 0 then raise exception 'En az bir çocuk seç'; end if;
  if exists (select 1 from unnest(p_child_ids) x where not exists (
    select 1 from public.children c where c.id = x and c.family_id = fid)) then
    raise exception 'Çocuk bulunamadı';
  end if;
  t := public.code_throttled();
  if t is not null then return t; end if;
  inv := public.clinic_family_invite_find(p_code);
  if inv.code is null then return public.clinic_invite_rejected('not_found'); end if;
  select * into inv from public.clinic_invites where code = inv.code for update;
  why := public.clinic_invite_problem(inv, fid);
  if why is not null then return public.clinic_invite_rejected(why); end if;
  with ins as (
    insert into public.clinic_links (clinic_id, clinician_id, family_id, child_id, label, consent_by, consent_version)
    select inv.clinic_id, inv.clinician_id, fid, x, inv.label, auth.uid(), left(nullif(btrim(p_share_consent), ''), 40)
      from (select distinct unnest(p_child_ids) as x) u
     where not exists (select 1 from public.clinic_links l where l.clinic_id = inv.clinic_id and l.child_id = u.x and l.status = 'active')
    returning id, child_id)
  select coalesce(array_agg(id), '{}'), coalesce(array_agg(id) filter (where p_plan_child is null or child_id = p_plan_child), '{}')
    into ids, plan_links from ins;
  -- hepsi zaten bu uzmanla paylaşılıyorsa davet harcanmaz (taslak plan kaybolmasın)
  if coalesce(array_length(ids, 1), 0) = 0 then
    raise exception 'Seçtiğin çocuklar bu uzmanla zaten paylaşılıyor';
  end if;
  if p_plan_child is not null and cardinality(plan_links) = 0 then
    raise exception 'Planın hazırlandığı çocuk seçilmedi ya da bu uzmanla zaten paylaşılıyor; plan başka çocuğa uygulanmaz' using errcode = '22023', hint = 'plan_child';
  end if;
  foreach lid in array plan_links loop
    insert into public.clinic_goals (link_id, clinic_id, title, description, created_by, domain, measure, baseline, target, weeks,
                                     home_support, shared, status, position, template_key)
    select lid, clinic_id, title, description, created_by, domain, measure, baseline, target, weeks, home_support, shared, status, position, template_key
      from public.clinic_goals where invite_code = inv.code;
    insert into public.care_modules (link_id, clinic_id, title, aim, practice, checklist, position, status, template_key, created_by)
    select lid, clinic_id, title, aim, practice, checklist, position, status, template_key, created_by
      from public.care_modules where invite_code = inv.code;
    visible := visible + public.care_plan_snapshot(lid);   -- davet taslağı paylaşımla birlikte aileye gönderilir
  end loop;
  if p_share_history then
    foreach lid in array ids loop perform public.clinic_link_history_set(lid, true, p_consent_version); end loop;
  end if;
  delete from public.clinic_goals where invite_code = inv.code;
  delete from public.care_modules where invite_code = inv.code;
  update public.clinic_invites
     set used_at = now(), used_by = auth.uid(), claimed_at = coalesce(claimed_at, now()), claimed_family = coalesce(claimed_family, fid),
         child_name = null, child_age_group = null
   where code = inv.code;
  if visible > 0 then
    perform public.notify_parents(fid, 'care_plan_shared', 'Takip planın hazır',
      'Uzmanının hazırladığı hedefler ve aile programı Uzmanım bölümünde.', jsonb_build_object('link_ids', to_jsonb(plan_links)), null);
  end if;
  return json_build_object('link_ids', ids, 'clinic_id', inv.clinic_id);
end $$;

-- 3. Ödül verme: bağlantı koptuğu için yeniden denenen istek Güneş Taşı'nı iki kez düşürüyordu. p_request_id isteğe bağlıdır; bugünkü sürümler aynen çalışır.
drop function if exists public.give_reward(uuid, uuid, integer, integer);
create or replace function public.give_reward(p_child_id uuid, p_reward_id uuid, p_quantity integer DEFAULT 1, p_expected_cost integer DEFAULT NULL::integer, p_request_id uuid default null)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  fid uuid := public.my_family_id();
  rw public.rewards%rowtype;
  rid uuid := coalesce(p_request_id, gen_random_uuid());
  old public.reward_requests%rowtype;
  q integer := coalesce(p_quantity, 1);
  label text;
  bal integer;
begin
  if fid is null or public.child_family(p_child_id) is distinct from fid then
    raise exception 'Çocuk bulunamadı' using errcode = '42501';
  end if;
  perform 1 from public.children where id = p_child_id for update;
  if p_request_id is not null then   -- yanıtı kaybolan isteğin tekrarı: ikinci ödül yazılmaz, taş ikinci kez düşmez
    select * into old from public.reward_requests where id = p_request_id;
    if found then
      if old.family_id is distinct from fid or old.child_id is distinct from p_child_id or old.reward_id is distinct from p_reward_id
         or old.quantity is distinct from q or old.source is distinct from 'parent' then
        raise exception 'Ödül kimliği geçersiz' using errcode = '22023';
      end if;
      return json_build_object('request_id', old.id, 'balance', public.stone_balance(p_child_id));
    end if;
  end if;
  perform public.require_full_access(fid, 'ödül verme');
  select * into rw from public.rewards where id = p_reward_id and family_id = fid and active for share;
  if not found or (cardinality(rw.child_ids) > 0 and not p_child_id = any (rw.child_ids)) then raise exception 'Ödül bulunamadı'; end if;
  if q not between 1 and 20 or (rw.kind = 'item' and q <> 1) then raise exception 'Geçersiz adet'; end if;
  if p_expected_cost is not null and p_expected_cost <> rw.cost * q then
    raise exception 'Ödülün fiyatı değişti: % Güneş Taşı', rw.cost * q
      using hint = 'price_changed', detail = (rw.cost * q)::text;   -- detail: güncel toplam, yalnız sayı
  end if;
  label := public.reward_label(rw.title, rw.unit, rw.unit_amount * q);
  bal := public.stone_spend(p_child_id, fid, rw.cost * q, 'reward', rid::text, label);
  insert into public.reward_requests (id, family_id, child_id, reward_id, title, quantity, cost, unit, amount, source, status, decided_at, decided_by)
  values (rid, fid, p_child_id, rw.id, rw.title, q, rw.cost * q, rw.unit, rw.unit_amount * q, 'parent', 'approved', now(), auth.uid());
  perform public.notify_child(p_child_id, 'reward_given', 'Ödül kazandın: ' || label,
                              (rw.cost * q) || ' Güneş Taşı karşılığında', jsonb_build_object('request_id', rid));
  perform public.notify_parents(fid, 'reward_given', public.child_name(p_child_id) || ' ödül aldı', label,
                                jsonb_build_object('request_id', rid, 'child_id', p_child_id), p_child_id);
  return json_build_object('request_id', rid, 'balance', bal);
end $$;
revoke execute on function public.give_reward(uuid, uuid, integer, integer, uuid) from public, anon;
grant execute on function public.give_reward(uuid, uuid, integer, integer, uuid) to authenticated;

-- 4–5. Onay: onaylanmış adımın Güneş Taşı sonradan değişince fark deftere yazılır (eskiden ekranda 6 görünür, 2 verilmiş olurdu); o gün olmayan adım onaylanamaz.
create or replace function public.review_completion(p_task_id uuid, p_child_id uuid, p_date date, p_status text, p_note text DEFAULT NULL::text, p_motivation integer DEFAULT NULL::integer, p_stones integer DEFAULT NULL::integer, p_expected text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  fam uuid := public.my_family_id();
  cur text;
begin
  if fam is null or public.child_family(p_child_id) is distinct from fam or public.task_family(p_task_id) is distinct from fam then
    raise exception 'Yetki yok' using errcode = '42501';
  end if;
  if p_status not in ('approved', 'rejected', 'pending', 'retry') then
    raise exception 'Geçersiz durum';
  end if;
  if p_motivation is not null and p_motivation not between 1 and 5 then
    raise exception 'Zorluk 1 ile 5 arasında olmalı';
  end if;
  if p_stones is not null and p_stones not between 0 and 6 then
    raise exception 'Güneş Taşı 0 ile 6 arasında olmalı';
  end if;
  if p_status = 'retry' and (p_date < public.tr_today() - 1 or p_date > public.tr_today() + 1) then
    raise exception 'Yalnız bugünün adımı tekrar denenebilir' using hint = 'retry_past';
  end if;
  -- Ekranda görülen durum ('none': kayıt yok). Çocuk geri aldıysa ya da öteki ebeveyn karar verdiyse yazılmaz.
  -- Kilit: kayıt henüz yokken iki ebeveyn aynı anda karar verirse ikincisi birincinin sonucunu görür.
  perform pg_advisory_xact_lock(hashtext('completion:' || p_task_id || p_child_id || p_date));
  if p_expected is not null then
    select c.status into cur from public.completions c
     where c.task_id = p_task_id and c.child_id = p_child_id and c.date = p_date for update;
    if coalesce(cur, 'none') <> p_expected then
      raise exception 'Bu adım bu arada değişti' using hint = 'review_conflict';
    end if;
  end if;
  if not exists (select 1 from public.completions c where c.task_id = p_task_id and c.child_id = p_child_id and c.date = p_date)
     and not exists (select 1 from public.tasks t join public.task_assignments a on a.task_id = t.id and a.child_id = p_child_id
                      where t.id = p_task_id and public.task_occurs_on(t, p_date)) then
    raise exception 'Bu adım o gün yok' using hint = 'not_on_date';
  end if;
  insert into public.completions (family_id, task_id, child_id, date, status, parent_note, reviewed_at, reviewed_by, motivation, stones)
  values (fam, p_task_id, p_child_id, p_date, p_status, nullif(trim(p_note), ''), now(), auth.uid(), p_motivation,
          case when p_status = 'approved' then p_stones end)
  on conflict (task_id, child_id, date) do update
    set status = excluded.status, parent_note = excluded.parent_note, reviewed_at = now(), reviewed_by = auth.uid(),
        motivation = excluded.motivation, stones = case when excluded.status = 'approved' and completions.status = 'approved' then coalesce(excluded.stones, completions.stones) else excluded.stones end;
end $$;
create or replace function public.completions_sun_stone_trigger()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  n integer;
  diff text;
  amt integer;
  was_approved boolean := tg_op in ('UPDATE', 'DELETE') and old.status = 'approved';
  is_approved boolean := tg_op in ('INSERT', 'UPDATE') and new.status = 'approved';
  row_ public.completions%rowtype;
begin
  if tg_op = 'DELETE' then row_ := old; else row_ := new; end if;
  if is_approved and was_approved and new.stones is distinct from old.stones then   -- verilen taş düzeltildi: yalnız fark yazılır
    select a.difficulty into diff from public.task_assignments a where a.task_id = row_.task_id and a.child_id = row_.child_id;
    -- Ataması sonradan kaldırılmış adımda da ebeveynin yazdığı taş geçerli; zorluk yalnız taş yazılmamışsa gerekir
    if not found and new.stones is null then return null; end if;
    select coalesce(sum(l.amount), 0) into n from public.sun_stone_ledger l
      where l.child_id = row_.child_id and l.reason in ('task', 'task_undo') and split_part(l.ref, ':', 1) = row_.id::text;
    amt := coalesce(new.stones, public.stones_for_difficulty(diff)) - n;
    if amt <> 0 then
      insert into public.sun_stone_ledger (family_id, child_id, amount, reason, ref)
      values (row_.family_id, row_.child_id, amt, case when amt > 0 then 'task' else 'task_undo' end, row_.id::text || ':' || extract(epoch from clock_timestamp())::text)
      on conflict do nothing;
    end if;
    return null;
  end if;
  if is_approved = was_approved then
    return null;
  end if;
  if is_approved then
    select a.difficulty into diff from public.task_assignments a where a.task_id = row_.task_id and a.child_id = row_.child_id;
    if not found then
      return null;
    end if;
    amt := coalesce(row_.stones, public.stones_for_difficulty(diff));
    if amt <= 0 then
      return null;
    end if;
    insert into public.sun_stone_ledger (family_id, child_id, amount, reason, ref)
    values (row_.family_id, row_.child_id, amt, 'task',
            row_.id::text || ':' || extract(epoch from clock_timestamp())::text)
    on conflict do nothing;
  else
    select coalesce(sum(l.amount), 0) into n from public.sun_stone_ledger l
      where l.child_id = row_.child_id and l.reason in ('task', 'task_undo') and split_part(l.ref, ':', 1) = row_.id::text;
    if n <= 0 then
      return null;
    end if;
    insert into public.sun_stone_ledger (family_id, child_id, amount, reason, ref)
    values (row_.family_id, row_.child_id, -n, 'task_undo', row_.id::text || ':' || extract(epoch from clock_timestamp())::text)
    on conflict do nothing;
  end if;
  return null;
end $$;
drop trigger if exists completions_sun_stone on public.completions;
create trigger completions_sun_stone after insert or delete or update of status, stones on public.completions
  for each row execute function public.completions_sun_stone_trigger();

-- 6. Oyun kaydı: eski sürümün zamansız yazması, yeni sürümün eşitlediği daha ileri kaydı ezemez.
alter table public.game_saves add column if not exists synced boolean not null default false;
create or replace function public.game_save_put(p_data jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me public.children%rowtype;
begin
  select * into me from public.children where user_id = auth.uid();
  if not found then
    raise exception 'Bağlantı yok' using errcode = '42501';
  end if;
  if pg_column_size(p_data) > 262144 then
    raise exception 'Kayıt çok büyük';
  end if;
  insert into public.game_saves (child_id, family_id, data) values (me.id, me.family_id, p_data)
  on conflict (child_id) do update set data = excluded.data, updated_at = now() where not game_saves.synced;
end $$;
create or replace function public.game_save_sync(p_data jsonb, p_seen timestamptz default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me public.children%rowtype;
  g public.game_saves%rowtype;
  at timestamptz;
begin
  select * into me from public.children where user_id = auth.uid();
  if not found then raise exception 'Bağlantı yok' using errcode = '42501'; end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' then raise exception 'Kayıt geçersiz' using errcode = '22023'; end if;
  if pg_column_size(p_data) > 262144 then raise exception 'Kayıt çok büyük'; end if;
  insert into public.game_saves (child_id, family_id, data, updated_at, synced) values (me.id, me.family_id, p_data, clock_timestamp(), true)
  on conflict (child_id) do nothing returning updated_at into at;
  if at is null then
    select * into g from public.game_saves where child_id = me.id for update;
    if g.updated_at is distinct from p_seen then
      return jsonb_build_object('ok', false, 'updated_at', g.updated_at, 'data', g.data);
    end if;
    update public.game_saves set data = p_data, synced = true, updated_at = greatest(clock_timestamp(), g.updated_at + interval '1 microsecond')
     where child_id = me.id returning updated_at into at;
  end if;
  return jsonb_build_object('ok', true, 'updated_at', at);
end $$;

-- 7. Randevu değişikliği isteğini geri çekme: uzman o anda kabul ettiyse kabul ezilmez.
create or replace function public.family_session_change_withdraw(p_request uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare q public.clinic_session_requests;
begin
  select r.* into q from public.clinic_session_requests r
    join public.clinic_sessions x on x.id = r.session_id
    join public.clinic_links l on l.id = x.link_id and l.status = 'active' and l.family_id = public.my_family_id()
   where r.id = p_request for update of r;
  if q.id is null then raise exception 'request_not_found' using errcode = 'P0002'; end if;
  if q.status <> 'pending' or q.expires_at <= now() then raise exception 'request_not_pending' using errcode = '22023'; end if;
  update public.clinic_session_requests set status = 'withdrawn', closed_at = now() where id = p_request;
end $$;

-- 8. Ebeveyn adımında geri alma: rutinin günü sonradan değişse de verilen taş geri alınabilir.
create or replace function public.parent_task_done(p_task_id uuid, p_date date, p_done boolean default true)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  fam uuid := public.my_family_id();
  t public.tasks%rowtype;
  diff text;
  k text := p_task_id::text || '|' || p_date::text;
  n integer;
begin
  if uid is null or fam is null then
    raise exception 'Önce ebeveyn olarak giriş yapmalısın' using errcode = '42501';
  end if;
  select a.difficulty into diff from public.parent_assignments a where a.task_id = p_task_id and a.user_id = uid and a.family_id = fam;
  if not found and p_done then
    raise exception 'Bu adım sana atanmamış' using hint = 'not_assigned';
  end if;
  select * into t from public.tasks where id = p_task_id;
  if p_done and not public.task_occurs_on(t, p_date) then
    raise exception 'Adım o gün yok' using hint = 'not_on_date';
  end if;
  if p_date > public.tr_today() + 1 or p_date < public.tr_today() - 7 then
    raise exception 'Yalnız son bir haftanın adımı işaretlenebilir' using hint = 'date_range';
  end if;
  if p_done then
    insert into public.parent_completions (task_id, user_id, date, family_id) values (p_task_id, uid, p_date, fam)
    on conflict do nothing;
    if found then
      insert into public.parent_stone_ledger (family_id, user_id, amount, reason, ref)
      values (fam, uid, public.stones_for_difficulty(diff), 'task', k || ':' || extract(epoch from clock_timestamp())::text);
    end if;
  else
    delete from public.parent_completions where task_id = p_task_id and user_id = uid and date = p_date and family_id = fam;   -- önceki ailede yapılmış adım yeni ailenin taşından düşülmez
    if found then
      select coalesce(sum(amount), 0) into n from public.parent_stone_ledger
        where user_id = uid and family_id = fam and reason in ('task', 'task_undo') and split_part(ref, ':', 1) = k;
      if n > 0 then
        insert into public.parent_stone_ledger (family_id, user_id, amount, reason, ref)
        values (fam, uid, -n, 'task_undo', k || ':' || extract(epoch from clock_timestamp())::text);
      end if;
    end if;
  end if;
  return public.parent_stone_balance(uid);
end $$;

-- 9. "Bugün olmadı" ile aynı günün davranış kaydı birlikte duramaz: ikisi de aynı kilitle yazılır.
create or replace function public.family_behavior_none(p_link uuid, p_behavior uuid, p_day date default null, p_on boolean default true)
returns boolean language plpgsql security definer set search_path = '' as $$
declare l record; b record; v_day date := coalesce(p_day, public.tr_today());
begin
  select * into l from public.clinic_links where id = p_link and status = 'active' and family_id = public.my_family_id();
  if l.id is null then raise exception 'link_not_found'; end if;
  select t.id, t.title, t.started_at into b from public.clinic_target_behaviors t
   where t.id = p_behavior and t.link_id = l.id and not t.archived and t.parent_logging;
  if b.id is null then raise exception 'behavior_not_found'; end if;
  if v_day > public.tr_today() or v_day < public.tr_today() - 7 or v_day < (b.started_at at time zone 'Europe/Istanbul')::date then
    raise exception 'date_out_of_range';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('behavior_day:' || b.id::text || v_day::text, 0));
  if coalesce(p_on, true) then
    if exists (select 1 from public.behavior_incidents i
                where i.behavior_id = b.id and (i.occurred_at at time zone 'Europe/Istanbul')::date = v_day) then
      raise exception 'incident_exists';
    end if;
    insert into public.behavior_none_days (behavior_id, behavior_title, day, link_id, family_id, child_id, created_by)
    values (b.id, left(b.title, 80), v_day, l.id, l.family_id, l.child_id, auth.uid())
    on conflict (behavior_id, day) do nothing;
    return true;
  end if;
  delete from public.behavior_none_days where behavior_id = b.id and day = v_day;
  return false;
end $$;
create or replace function public.behavior_incidents_clear_none() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.behavior_id is not null then
    perform pg_advisory_xact_lock(hashtextextended('behavior_day:' || new.behavior_id::text || ((new.occurred_at at time zone 'Europe/Istanbul')::date)::text, 0));
    delete from public.behavior_none_days
     where behavior_id = new.behavior_id and day = (new.occurred_at at time zone 'Europe/Istanbul')::date;
  end if;
  return null;
end $$;

-- 10, 12. Gün sınırı İstanbul gününe göre; haftalık teklif sınırı aynı anda gelen iki istekte de tutar.
create or replace function public.child_record_boost(p_task_id uuid, p_date date, p_choice text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.my_child_id();
  fam uuid;
  t public.tasks%rowtype;
begin
  if me is null then
    raise exception 'Bağlantı yok' using errcode = '42501';
  end if;
  if p_choice not in ('accepted', 'skipped') then
    raise exception 'Geçersiz seçim';
  end if;
  select tk.* into t from public.tasks tk
    join public.task_assignments a on a.task_id = tk.id and a.child_id = me
    where tk.id = p_task_id;
  if not found or not public.task_occurs_on(t, p_date) then
    raise exception 'Macera bulunamadı';
  end if;
  if p_date > public.tr_today() + 1 or p_date < public.tr_today() - 1 then
    raise exception 'Bu günün macerası için teklif kaydedilemez';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('boost:' || me::text, 0));
  if (select count(*) from public.task_boosts b
       where b.child_id = me and b.offered_at > now() - interval '7 days'
         and not (b.task_id = p_task_id and b.date = p_date)) >= 3 then
    raise exception 'Çok fazla teklif' using errcode = 'P0001';
  end if;
  select family_id into fam from public.children where id = me;
  insert into public.task_boosts (child_id, task_id, date, family_id, choice)
  values (me, p_task_id, p_date, fam, p_choice)
  on conflict (child_id, task_id, date) do update set choice = excluded.choice;
end $$;
create or replace function public.child_set_status(p_task_id uuid, p_date date, p_status text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  me uuid := public.my_child_id();
  t public.tasks%rowtype;
  cur public.completions%rowtype;
  target text := p_status;
begin
  if me is null then
    raise exception 'Bağlantı yok' using errcode = '42501';
  end if;
  if p_status not in ('pending', 'declined', 'assigned') then
    raise exception 'Geçersiz durum';
  end if;
  -- for share: ebeveyn o anda "onay gereksin" ayarını değiştiriyorsa bitmesi beklenir, eski ayarla onaylanmaz
  select tk.* into t from public.tasks tk
    join public.task_assignments a on a.task_id = tk.id and a.child_id = me
    where tk.id = p_task_id for share of tk, a;
  if not found or not public.task_occurs_on(t, p_date) then
    raise exception 'Macera bulunamadı';
  end if;
  if p_date > public.tr_today() + 1 then
    raise exception 'Gelecek günün macerası işaretlenemez';
  end if;
  if p_date < public.tr_today() - 1 then
    raise exception 'Geçmiş günün macerası işaretlenemez';
  end if;

  -- review_completion ile aynı kilit: kayıt henüz yokken aynı anda gelen ebeveyn kararı ezilmez
  perform pg_advisory_xact_lock(hashtext('completion:' || p_task_id || me || p_date));
  select * into cur from public.completions where task_id = p_task_id and child_id = me and date = p_date for update;
  if found and cur.status in ('approved', 'rejected') then
    raise exception 'Ebeveyn karar verdi' using errcode = 'P0001';
  end if;

  if p_status = 'assigned' then
    delete from public.completions where task_id = p_task_id and child_id = me and date = p_date;
    return 'assigned';
  end if;
  if p_status = 'pending' and not t.requires_review then
    target := 'approved';
  end if;
  insert into public.completions (family_id, task_id, child_id, date, status)
  values (t.family_id, p_task_id, me, p_date, target)
  on conflict (task_id, child_id, date) do update set status = excluded.status, created_at = now();
  return target;
end $function$;;

-- 11. Eğitim bölümü: aynı bölümü iki ebeveyn aynı anda bitirirse ilk yanıt kalır.
create or replace function public.family_training_module_complete(p_module uuid, p_answers jsonb default null, p_correct int default null, p_total int default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare m record;
begin
  select * into m from public.parent_training_modules where id = p_module and not archived for update;
  if m.id is null or not public.training_family_actor(m.training_id) then raise exception 'training_not_found'; end if;
  if m.completed_at is not null then return m.id; end if;
  if p_answers is not null and (jsonb_typeof(p_answers) <> 'array' or exists (
       select 1 from jsonb_array_elements(p_answers) e where char_length(coalesce(e->>'text', '')) > 1000)) then
    raise exception 'answers_invalid';
  end if;
  if p_total is not null and (p_total < 0 or p_total > 50 or coalesce(p_correct, 0) < 0 or coalesce(p_correct, 0) > p_total) then
    raise exception 'score_invalid';
  end if;
  perform set_config('ortak.training_family_write', 'on', true);
  update public.parent_training_modules set completed_at = now(), completed_by = auth.uid(), answers = p_answers,
    correct = case when p_total is null then null else coalesce(p_correct, 0) end, total = p_total
  where id = m.id;
  perform set_config('ortak.training_family_write', 'off', true);
  return m.id;
end $$;

-- 13. Yeniden denenen kayıt: bağlantı koptuğunda aynı davranış kaydı ya da uygulama kaydı ikinci kez gelirse rapora iki kez girmez.
create or replace function public.family_incident_report(p_link uuid, p_behavior uuid default null, p_occurred_at timestamptz default null,
  p_count int default null, p_duration_min int default null, p_antecedent text default '', p_consequence text default '',
  p_strategy text default '', p_response int default null, p_other_behavior text default '',
  p_antecedent_choice text default null, p_consequence_choice text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  l record; v_bid uuid; v_types text[]; v_aopts jsonb; v_copts jsonb; v_at timestamptz := coalesce(p_occurred_at, now()); v_id uuid;
  v_name text; v_freq boolean; v_abc boolean; v_dur boolean; v_ach text; v_cch text;
  v_atext text := btrim(coalesce(p_antecedent, '')); v_ctext text := btrim(coalesce(p_consequence, ''));
begin
  select * into l from public.clinic_links where id = p_link and status = 'active' and family_id = public.my_family_id();
  if l.id is null then raise exception 'link_not_found'; end if;
  if v_at > now() + interval '5 minutes' or v_at < now() - interval '30 days' then raise exception 'date_out_of_range'; end if;
  if p_response is not null and (p_response < 1 or p_response > 5) then raise exception 'response_invalid'; end if;
  if p_behavior is not null then
    select b.id, b.log_types, b.antecedent_options, b.consequence_options into v_bid, v_types, v_aopts, v_copts
      from public.clinic_target_behaviors b
     where b.id = p_behavior and b.link_id = l.id and not b.archived and b.parent_logging;
    if v_bid is null then raise exception 'behavior_not_found'; end if;
    v_ach := public.behavior_choice_of(p_antecedent_choice, v_aopts, 'antecedent_choice_invalid');
    v_cch := public.behavior_choice_of(p_consequence_choice, v_copts, 'consequence_choice_invalid');
    v_freq := 'frequency' = any (v_types);
    v_abc := 'abc' = any (v_types);
    v_dur := 'duration' = any (v_types);
    if v_freq and (p_count is null or p_count < 1) then raise exception 'count_required'; end if;
    if v_abc and ((coalesce(v_ach, 'Diğer') = 'Diğer' and v_atext = '') or (coalesce(v_cch, 'Diğer') = 'Diğer' and v_ctext = '')) then
      raise exception 'abc_required';
    end if;
    if v_dur and p_duration_min is null then raise exception 'duration_required'; end if;
  else
    if nullif(btrim(coalesce(p_antecedent_choice, '')), '') is not null then raise exception 'antecedent_choice_invalid'; end if;
    if nullif(btrim(coalesce(p_consequence_choice, '')), '') is not null then raise exception 'consequence_choice_invalid'; end if;
    if char_length(btrim(coalesce(p_other_behavior, ''))) = 0 then raise exception 'behavior_required'; end if;
  end if;
  select coalesce(nullif(trim(p.name), ''), p.nickname) into v_name from public.profiles p where p.id = auth.uid();
  perform pg_advisory_xact_lock(hashtextextended('retry:' || auth.uid()::text, 0));   -- yanıtı kaybolan kayıt yeniden gönderilirse ikinci satır açılmaz
  select x.id into v_id from public.behavior_incidents x where x.created_at > now() - interval '10 minutes'
     and x.link_id is not distinct from l.id
     and x.behavior_id is not distinct from v_bid
     and x.other_behavior is not distinct from (case when v_bid is null then left(btrim(p_other_behavior), 120) else '' end)
     and x.occurred_at is not distinct from v_at
     and x.count is not distinct from (case when v_bid is null or v_freq then p_count end)
     and x.duration_min is not distinct from (case when v_bid is null or v_dur then p_duration_min end)
     and x.antecedent is not distinct from (case when v_bid is null or v_abc or v_ach is not null then left(v_atext, 500) else '' end)
     and x.consequence is not distinct from (case when v_bid is null or v_abc or v_cch is not null then left(v_ctext, 500) else '' end)
     and x.antecedent_choice is not distinct from v_ach
     and x.consequence_choice is not distinct from v_cch
     and x.strategy is not distinct from left(btrim(coalesce(p_strategy, '')), 200)
     and x.response is not distinct from p_response
     and x.reporter_id is not distinct from auth.uid()
   order by x.created_at limit 1;
  if v_id is not null then return v_id; end if;
  insert into public.behavior_incidents (link_id, family_id, child_id, behavior_id, log_type, log_types, other_behavior, occurred_at,
                                         count, duration_min, antecedent, consequence, antecedent_choice, consequence_choice,
                                         strategy, response, reporter_id, reporter_name)
  values (l.id, l.family_id, l.child_id, v_bid, v_types[1], v_types,
          case when v_bid is null then left(btrim(p_other_behavior), 120) else '' end, v_at,
          case when v_bid is null or v_freq then p_count end,
          case when v_bid is null or v_dur then p_duration_min end,
          case when v_bid is null or v_abc or v_ach is not null then left(v_atext, 500) else '' end,
          case when v_bid is null or v_abc or v_cch is not null then left(v_ctext, 500) else '' end,
          v_ach, v_cch,
          left(btrim(coalesce(p_strategy, '')), 200), p_response, auth.uid(), left(coalesce(v_name, ''), 80))
  returning id into v_id;
  return v_id;
end $$;
create or replace function public.family_training_log(p_task uuid, p_day date default null, p_count int default null,
  p_successes int default null, p_attempts int default null, p_minutes int default null, p_reflection text default '')
returns uuid language plpgsql security definer set search_path = '' as $$
declare k record; v_day date := coalesce(p_day, (now() at time zone 'Europe/Istanbul')::date); v_id uuid;
begin
  select * into k from public.parent_training_tasks where id = p_task and not archived;
  if k.id is null or not public.training_family_actor(k.training_id) then raise exception 'training_not_found'; end if;
  if v_day > (now() at time zone 'Europe/Istanbul')::date or v_day < (now() at time zone 'Europe/Istanbul')::date - 14 then
    raise exception 'day_out_of_range';
  end if;
  if k.measure = 'frequency' and p_count is null then raise exception 'count_required'; end if;
  if k.measure = 'accuracy' and (p_successes is null or p_attempts is null) then raise exception 'attempts_required'; end if;
  if k.measure = 'duration' and p_minutes is null then raise exception 'minutes_required'; end if;
  perform pg_advisory_xact_lock(hashtextextended('retry:' || auth.uid()::text, 0));   -- yanıtı kaybolan kayıt yeniden gönderilirse ikinci satır açılmaz
  select x.id into v_id from public.parent_training_logs x
   where x.task_id = k.id and x.created_by = auth.uid() and x.day = v_day and x.created_at > now() - interval '2 minutes'
     and x.count is not distinct from case when k.measure = 'frequency' then p_count end
     and x.successes is not distinct from case when k.measure = 'accuracy' then p_successes end
     and x.attempts is not distinct from case when k.measure = 'accuracy' then p_attempts end
     and x.minutes is not distinct from case when k.measure = 'duration' then p_minutes end
     and x.reflection = left(coalesce(p_reflection, ''), 255) limit 1;
  if v_id is not null then return v_id; end if;
  insert into public.parent_training_logs (task_id, training_id, family_id, day, count, successes, attempts, minutes, reflection, created_by)
  values (k.id, k.training_id, public.my_family_id(), v_day,
          case when k.measure = 'frequency' then p_count end,
          case when k.measure = 'accuracy' then p_successes end,
          case when k.measure = 'accuracy' then p_attempts end,
          case when k.measure = 'duration' then p_minutes end,
          left(coalesce(p_reflection, ''), 255), auth.uid())
  returning id into v_id;
  return v_id;
end $$;

-- 14. Ücretsiz plandaki etkin adım sınırı İstanbul gününe göre: gece 00.00 ile 03.00 arasında dünün tek günlük adımı sayılmaz.
create or replace function public.tasks_free_limit() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  cfg jsonb := public.billing_config();
begin
  if not ((new.end_date is null or new.end_date >= public.tr_today()) and (new.recurring or new.start_date >= public.tr_today())) then
    return new;
  end if;
  if tg_op = 'UPDATE' and new.family_id = old.family_id and (old.end_date is null or old.end_date >= public.tr_today())
     and (old.recurring or old.start_date >= public.tr_today()) then
    return new;
  end if;
  if public.family_full_access(new.family_id) then return new; end if;
  perform pg_advisory_xact_lock(hashtextextended('tasks_free:' || new.family_id::text, 0));
  if (select count(*) from public.tasks t where t.family_id = new.family_id and t.id <> new.id
        and (t.end_date is null or t.end_date >= public.tr_today())
        and (t.recurring or t.start_date >= public.tr_today())) >= (cfg ->> 'free_max_tasks')::int then
    raise exception 'Ücretsiz planda en çok % etkin adım olabilir', cfg ->> 'free_max_tasks'
      using errcode = 'P0001', hint = 'premium_required';
  end if;
  return new;
end $$;

-- 15. Uzmanın randevuyu değiştirmesi ya da silmesi: satır kilitli okunur; aynı anda gelen ikinci değişiklik eski bilgiyle yazmaz.
create or replace function public.clinic_session_update(p_id uuid, p jsonb, p_scope text default 'one')
returns json language plpgsql security definer set search_path = '' as $$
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
  for r in select x.* from public.clinic_sessions x
            where x.id = p_id or (p_scope = 'following' and s.series_id is not null and x.series_id = s.series_id
                                  and x.starts_at > s.starts_at and x.status = 'planned')
            order by x.starts_at for update loop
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
create or replace function public.clinic_session_delete(p_id uuid, p_scope text default 'one')
returns int language plpgsql security definer set search_path = '' as $$
declare s public.clinic_sessions; v_n int;
begin
  select * into s from public.clinic_sessions where id = p_id for update;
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

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 9/22 20261228140000_send_gift_once.sql ====
-- Hediye: gösterilen fiyatla onay ve tek gönderim (Moyo kapsamlı kontrolü, 28 Aralık 2026).
-- Sorun: yanıt yolda kaybolunca ebeveyn yeniden dokunuyor, ikinci hediye gidip Güneş Taşı ikinci kez düşebiliyordu;
-- fiyat ekran açıkken değişirse gösterilenden farklı fiyat düşüyordu.
-- send_gift iki isteğe bağlı alan alır:
--   p_expected_stones: ekranda gösterilen fiyat. Farklıysa hediye gitmez: error 'price_changed', price = güncel fiyat.
--   p_gift_id: uygulamanın ürettiği kimlik. Aynı kimlikle yinelenen istek ilk hediyenin sonucunu döndürür, taş düşmez.
-- Eski uygulama sürümleri üç alanla çağırmayı sürdürür (yeni alanlar varsayılan null). Tablo değişmez.
-- Tekrar çalıştırılabilir.

drop function if exists public.send_gift(uuid, text, text);

create or replace function public.send_gift(p_child_id uuid, p_item_id text, p_note text default null,
  p_expected_stones integer default null, p_gift_id uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  fam uuid := public.my_family_id();
  price integer;
  bal integer;
  nm text;
  gid uuid;
  old public.child_gifts;
  note_ text := nullif(left(trim(coalesce(p_note, '')), 140), '');
begin
  if uid is null or fam is null then
    raise exception 'Önce ebeveyn olarak giriş yapmalısın' using errcode = '42501';
  end if;
  if public.child_family(p_child_id) is distinct from fam then
    raise exception 'Yetki yok' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtext('parent_stones:' || uid::text));
  bal := public.parent_stone_balance(uid);
  -- Yinelenen istek: fiyat ve bakiye denetiminden önce, çünkü ilk hediye gitmiş ve taşı düşmüştür
  if p_gift_id is not null then
    select * into old from public.child_gifts where id = p_gift_id;
    if found then
      if old.from_user is distinct from uid or old.child_id <> p_child_id or old.item_id <> p_item_id then
        raise exception 'Yetki yok' using errcode = '42501';
      end if;
      return jsonb_build_object('ok', true, 'balance', bal, 'gift_id', old.id, 'error', null);
    end if;
  end if;
  select stones into price from public.gift_items where item_id = p_item_id;
  if not found then
    return jsonb_build_object('ok', false, 'balance', bal, 'gift_id', null, 'error', 'unknown_item');
  end if;
  if p_expected_stones is not null and p_expected_stones <> price then
    return jsonb_build_object('ok', false, 'balance', bal, 'gift_id', null, 'error', 'price_changed', 'price', price);
  end if;
  if bal < price then
    return jsonb_build_object('ok', false, 'balance', bal, 'gift_id', null, 'error', 'not_enough_stones');
  end if;
  select coalesce(nullif(trim(nickname), ''), nullif(trim(name), ''), 'Ailen') into nm from public.profiles where id = uid;
  insert into public.child_gifts (id, family_id, child_id, item_id, from_user, from_name, note, stones)
  values (coalesce(p_gift_id, gen_random_uuid()), fam, p_child_id, p_item_id, uid, nm, note_, price) returning id into gid;
  insert into public.parent_stone_ledger (family_id, user_id, amount, reason, ref, item_id, child_id)
  values (fam, uid, -price, 'gift', gid::text, p_item_id, p_child_id);
  perform public.notify_child(p_child_id, 'gift', nm || ' sana bir hediye gönderdi!', coalesce(note_, 'Posta kutuna bak.'),
    jsonb_build_object('gift_id', gid, 'item_id', p_item_id));
  return jsonb_build_object('ok', true, 'balance', bal - price, 'gift_id', gid, 'error', null);
end $$;

revoke execute on function public.send_gift(uuid, text, text, integer, uuid) from public, anon;
grant execute on function public.send_gift(uuid, text, text, integer, uuid) to authenticated;

-- ==== 10/22 20261228150000_account_mfa.sql ====
-- =====================================================================
-- Hesapta iki adımlı doğrulama, İSTEĞE BAĞLI (ÖNERİ, 28 Aralık 2026). Tekrar çalıştırılabilir.
--   Oguz 28 Aralık 2026: "İki adımlı doğrulama entegre edilebilir, leikki mercek ve leikki için ancak hesap ayarlarında aktif edilme süreci olsun".
--   Uzman (Leikki Uzman) ve ebeveyn (Leikki) hesap ayarlarından açar (Supabase TOTP). Açan kişi yeni girişte 6 haneli kodu da yazar;
--   açmayan bugünkü gibi girer. Çocuk (Leikki Oyun) girişi değişmez.
--   Kural SUNUCUDA: doğrulaması olan hesabın ikinci adımı geçmemiş oturumu (aal1) aile, klinik ve danışan kaydı okuyamaz, yazamaz.
--   Kapı: my_clinic_id(), clinic_link_visible(), my_family_id(), my_any_family_id(); ayrıca bildirimler, takvim adresi, veri indirme, profil, hesap silme.
--   Bayrak `account_mfa` KAPALI gelir: kapalıyken ayar görünmez ve hiçbir hesap etkilenmez. Panel yöneticilerinin doğrulaması aynı hesapta durduğu
--   için bu gereklidir: bayrak, iki uygulamanın kod soran sürümü çıkmadan açılırsa yönetici kendi Leikki hesabını eski sürümde boş görür.
--   Telefonunu kaybeden: tek kullanımlık 8 kurtarma kodu (yalnız özeti saklanır) ya da panelden sıfırlama (owner / support, gerekçeli).
-- Önkoşul (canlıda): 20261105090000_workspaces.sql, 20261201120000_free_plans.sql, 20261023000000_admin.sql,
--   20261224190000_child_intake_profile.sql.
-- Sözleşme: sozlesme/uzman-guvenligi.md. Test: test_account_mfa.sql.
-- =====================================================================

do $$ begin
  if to_regprocedure('public.my_clinic_id()') is null or to_regprocedure('public.clinic_link_unlocked(uuid)') is null
     or to_regprocedure('public.flag_on(uuid, text)') is null or to_regprocedure('public.code_throttled()') is null then
    raise exception 'Önce workspaces, free_plans, admin ve codes_15min göçleri çalıştırılmalı';
  end if;
  -- Kurtarma, doğrulama kaydını siler; yetki yoksa kurulum burada dursun (yarım kurulmasın)
  -- (virgüllü yetki listesi "herhangi biri" demektir, bu yüzden tek tek bakılır)
  if to_regclass('auth.mfa_factors') is not null and not (has_table_privilege('auth.mfa_factors', 'select') and has_table_privilege('auth.mfa_factors', 'delete')) then
    raise exception 'auth.mfa_factors üzerinde silme yetkisi yok; kurtarma çalışmaz';
  end if;
  if to_regclass('auth.sessions') is not null and not (has_table_privilege('auth.sessions', 'select') and has_table_privilege('auth.sessions', 'delete')) then
    raise exception 'auth.sessions üzerinde silme yetkisi yok; kurtarma çalışmaz';
  end if;
end $$;

insert into public.feature_flags (key, enabled, description) values
  ('account_mfa', false, 'Hesap ayarlarında iki adımlı doğrulama, isteğe bağlı (kapalı: önce kod soran Leikki ve Leikki Uzman sürümleri yayınlanır)')
on conflict (key) do nothing;

-- ---------------------------------------------------------------- tablo (istemciye tamamen kapalı)
create table if not exists public.account_mfa_recovery (
  user_id    uuid not null references auth.users (id) on delete cascade,
  code_hash  text not null,
  created_at timestamptz not null default now(),
  used_at    timestamptz,
  primary key (user_id, code_hash)
);
alter table public.account_mfa_recovery enable row level security;
revoke all on public.account_mfa_recovery from public, anon, authenticated;

-- ---------------------------------------------------------------- denetim
create or replace function public.account_mfa_enabled(p_user uuid)
returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  if p_user is null or to_regclass('auth.mfa_factors') is null then return false; end if;
  return exists (select 1 from auth.mfa_factors f where f.user_id = p_user and f.status::text = 'verified');
end $$;
-- Özellik açık mı? Herkese açıksa kişiye özel kapatma sayılmaz (doğrulamayı aşmanın yolu olmasın).
create or replace function public.account_mfa_available(p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.feature_flags f where f.key = 'account_mfa' and f.enabled and f.rollout_pct = 100)
      or public.flag_on(p_user, 'account_mfa')
$$;
revoke execute on function public.account_mfa_enabled(uuid), public.account_mfa_available(uuid) from public, anon, authenticated;

-- Bu oturum kayıtlara geçebilir mi? Yalnız kendi oturumunu söyler.
create or replace function public.account_mfa_ok()
returns boolean language sql stable security definer set search_path = '' as $$
  select case
    when coalesce(auth.jwt() ->> 'aal', '') = 'aal2' then true
    when not public.account_mfa_enabled(auth.uid()) then true
    else not public.account_mfa_available(auth.uid())
  end
$$;
revoke execute on function public.account_mfa_ok() from public, anon;
grant execute on function public.account_mfa_ok() to authenticated;   -- satır kuralları çağırır

create or replace function public.account_mfa_require()
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.account_mfa_ok() then raise exception 'Önce doğrulama kodunu gir' using errcode = '42501', hint = 'mfa_required'; end if;
end $$;
revoke execute on function public.account_mfa_require() from public, anon, authenticated;

-- Uygulama girişten hemen sonra ve ayar ekranında sorar. ok = false ise başka çağrı yapmadan kod ekranını açar.
-- Doğrulama kapatılmışsa kalan kurtarma kodlarını siler (bu yüzden "stable" değildir).
create or replace function public.account_mfa_state()
returns json language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  v boolean := public.account_mfa_enabled(uid);
begin
  if uid is null then raise exception 'Önce giriş yapmalısın' using errcode = '42501'; end if;
  if not v then delete from public.account_mfa_recovery where user_id = uid; end if;
  return json_build_object(
    'available', public.account_mfa_available(uid),
    'enabled', v,
    'ok', public.account_mfa_ok(),
    'aal2', coalesce(auth.jwt() ->> 'aal', '') = 'aal2',
    'recovery_left', (select count(*) from public.account_mfa_recovery r where r.user_id = uid and r.used_at is null));
end $$;
revoke execute on function public.account_mfa_state() from public, anon;
grant execute on function public.account_mfa_state() to authenticated;

-- ---------------------------------------------------------------- kapılar: uzman
-- Önceki tanım: migrations/20261105090000_workspaces.sql; yalnız ikinci adım satırı eklendi
create or replace function public.my_clinic_id()
returns uuid language plpgsql stable security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  h text;
  cid uuid;
begin
  if uid is null then return null; end if;
  if not public.account_mfa_ok() then return null; end if;
  begin
    h := nullif(current_setting('request.headers', true), '')::json ->> 'x-clinic-id';
  exception when others then h := null;
  end;
  if coalesce(btrim(h), '') <> '' then
    begin
      cid := btrim(h)::uuid;
    exception when others then return null;
    end;
    if exists (select 1 from public.clinic_members where clinic_id = cid and clinician_id = uid and status = 'active') then
      return cid;
    end if;
    return null;
  end if;
  select m.clinic_id into cid from public.clinicians m
   where m.id = uid
     and exists (select 1 from public.clinic_members x where x.clinic_id = m.clinic_id and x.clinician_id = uid and x.status = 'active');
  return cid;
end $$;

-- Önceki tanım: migrations/20261201120000_free_plans.sql; yalnız ikinci adım koşulu eklendi
create or replace function public.clinic_link_visible(p_link_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.clinic_links l
    join public.clinic_members m on m.clinician_id = auth.uid() and m.clinic_id = l.clinic_id and m.status = 'active'
    where l.id = p_link_id
      and (m.role = 'owner' or l.clinician_id = m.clinician_id
           or exists (select 1 from public.clinic_link_access a where a.link_id = l.id and a.clinician_id = m.clinician_id))
  ) and public.account_mfa_ok() and public.clinic_link_unlocked(p_link_id)
$$;

-- Takvim aboneliği belirteci gizli bir adrestir (seans saatleri, isteğe bağlı baş harf): o da ikinci adımdan sonra okunur
drop policy if exists "takvim beslemesi: ikinci adım" on public.clinic_calendar_feeds;
create policy "takvim beslemesi: ikinci adım" on public.clinic_calendar_feeds as restrictive for select to authenticated
  using ((select public.account_mfa_ok()));

-- ---------------------------------------------------------------- kapılar: ebeveyn
-- Önceki tanım: migrations/20261013000000_init.sql; yalnız ikinci adım koşulu eklendi
create or replace function public.my_family_id()
returns uuid language sql stable security definer set search_path = '' as $$
  select family_id from public.profiles where id = auth.uid() and public.account_mfa_ok()
$$;
create or replace function public.my_any_family_id()
returns uuid language sql stable security definer set search_path = '' as $$
  select coalesce(public.my_family_id(), (select family_id from public.children where user_id = auth.uid()))
$$;

-- Önceki tanım: migrations/20261224190000_child_intake_profile.sql; aileyi profilden doğrudan okuyordu, artık aile kapısından geçer
create or replace function public.child_recommendation_profile(p_child uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null or not exists (select 1 from public.children c where c.id = p_child and c.family_id = public.my_family_id()) then
    raise exception 'Çocuk bulunamadı' using errcode = '42501';
  end if;
  if not public.flag_on(auth.uid(), 'intake_recommendations') then return null; end if;
  return public.child_intake_profile_of(p_child, true);
end $$;
revoke execute on function public.child_recommendation_profile(uuid) from public, anon;
grant execute on function public.child_recommendation_profile(uuid) to authenticated;

-- Bildirim metni çocuğun adını taşıyabilir (Leikki ve Leikki Uzman). Okuma gibi silme ve okundu yapma da kapalı ("for all")
drop policy if exists "bildirim: ikinci adım" on public.notifications;
create policy "bildirim: ikinci adım" on public.notifications as restrictive for all to authenticated
  using ((select public.account_mfa_ok()));

-- Kendi profilini değiştirme, başka aileye (join_family) ve başka kliniğe (clinic_join_team) katılma kişinin kendi satırından geçer
create or replace function public.account_mfa_profile_guard()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() = new.id then perform public.account_mfa_require(); end if;
  return new;
end $$;
revoke execute on function public.account_mfa_profile_guard() from public, anon, authenticated;
drop trigger if exists account_mfa_profile_guard on public.profiles;
create trigger account_mfa_profile_guard before update on public.profiles for each row execute function public.account_mfa_profile_guard();
drop trigger if exists account_mfa_profile_guard on public.clinicians;
create trigger account_mfa_profile_guard before update on public.clinicians for each row execute function public.account_mfa_profile_guard();

-- Ekip üyeliği, ekip isteği ve uzmanın kişisel kodu: kişi bunları kendi hesabıyla (auth.uid()) yazar, klinik kapısından geçmez.
-- Koruma tabloda durur; sonradan eklenen işlevi de kapsar. Sunucu işi (auth.uid() boş) ve kayıt etkilenmez.
create or replace function public.account_mfa_row_guard()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is not null then perform public.account_mfa_require(); end if;
  return new;
end $$;
revoke execute on function public.account_mfa_row_guard() from public, anon, authenticated;
do $$ declare t text; begin
  foreach t in array array['clinic_members', 'clinic_member_requests', 'clinician_codes'] loop
    execute format('drop trigger if exists account_mfa_row_guard on public.%I', t);
    execute format('create trigger account_mfa_row_guard before insert or update on public.%I for each row execute function public.account_mfa_row_guard()', t);
  end loop;
end $$;

-- "Hepsini okundu yap" satır kuralını atlar (security definer): ikinci adım koşulu gövdede, hata yerine 0 döner
create or replace function public.mark_notifications_read(p_ids bigint[] default null)
returns integer language sql security definer set search_path = '' as $$
  with u as (
    update public.notifications set read_at = now()
     where user_id = auth.uid() and read_at is null and (p_ids is null or id = any (p_ids)) and public.account_mfa_ok()
    returning 1)
  select count(*)::integer from u
$$;
revoke execute on function public.mark_notifications_read(bigint[]) from public, anon;
grant execute on function public.mark_notifications_read(bigint[]) to authenticated;

-- Veri indirme (ebeveynde çocuk kayıtlarını içerir): günlük sayaç satırı yazılırken denetlenir, işlevin gövdesi değişmez
create or replace function public.account_mfa_export_guard()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() = new.user_id then perform public.account_mfa_require(); end if;
  return new;
end $$;
revoke execute on function public.account_mfa_export_guard() from public, anon, authenticated;
drop trigger if exists account_mfa_export_guard on public.app_events;
create trigger account_mfa_export_guard before insert on public.app_events for each row
  when (new.event = 'kvkk.data_export') execute function public.account_mfa_export_guard();

-- Hesap silme geri alınamaz: doğrulaması olan kişi kendi hesabını ikinci adımsız silemez. Panel ve SQL Editor etkilenmez; reddedince her şey geri alınır.
create or replace function public.account_mfa_delete_guard()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() = old.id and not public.account_mfa_ok() then
    raise exception 'Hesabı silmek için doğrulama kodunu gir' using errcode = '42501', hint = 'mfa_required';
  end if;
  return old;
end $$;
revoke execute on function public.account_mfa_delete_guard() from public, anon, authenticated;
drop trigger if exists account_mfa_delete_guard on auth.users;
create trigger account_mfa_delete_guard before delete on auth.users for each row execute function public.account_mfa_delete_guard();

-- ---------------------------------------------------------------- kurtarma kodları
-- 8 yeni kod üretir, eskileri geçersiz kılar. Kodlar yalnız bu yanıtta görünür; sunucuda özeti durur.
create or replace function public.account_mfa_recovery_create()
returns text[] language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';   -- 32 harf ve rakam; I, O, 0, 1 yok
  codes text[] := '{}';
  b bytea;
  c text;
  k integer;
begin
  if uid is null or not public.account_mfa_enabled(uid) then
    raise exception 'Önce iki adımlı doğrulamayı aç' using errcode = '42501';
  end if;
  if coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
    raise exception 'Önce doğrulama kodunu gir' using errcode = '42501', hint = 'mfa_required';
  end if;
  -- Panel yöneticisinin doğrulaması paneli de korur; kodla kaldırılamaz
  if public.admin_role_of(uid) is not null then
    raise exception 'Yönetici hesabında kurtarma kodu kullanılmaz' using errcode = '42501', hint = 'admin_account';
  end if;
  delete from public.account_mfa_recovery where user_id = uid;
  while cardinality(codes) < 8 loop
    b := decode(replace(gen_random_uuid()::text, '-', ''), 'hex');
    c := '';
    foreach k in array array[0, 1, 2, 3, 4, 5, 9, 10, 11, 12] loop   -- uuid'nin sabit bitli baytları (6, 8) kullanılmaz
      c := c || substr(alphabet, (get_byte(b, k) & 31) + 1, 1);
    end loop;
    insert into public.account_mfa_recovery (user_id, code_hash)
    values (uid, encode(sha256(convert_to(uid::text || ':' || c, 'UTF8')), 'hex')) on conflict do nothing;
    if found then codes := codes || (left(c, 5) || '-' || right(c, 5)); end if;
  end loop;
  return codes;
end $$;
revoke execute on function public.account_mfa_recovery_create() from public, anon;
grant execute on function public.account_mfa_recovery_create() to authenticated;

-- Doğrulamayı ve o kişinin bütün oturumlarını kaldırır (iç işlev)
create or replace function public.account_mfa_clear(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if to_regclass('auth.mfa_factors') is not null then delete from auth.mfa_factors where user_id = p_user; end if;
  if to_regclass('auth.sessions') is not null then delete from auth.sessions where user_id = p_user; end if;
  delete from public.account_mfa_recovery where user_id = p_user;
end $$;
revoke execute on function public.account_mfa_clear(uuid) from public, anon, authenticated;

-- Şifresiyle girmiş kişi kurtarma kodunu yazar: doğrulama kapanır, bütün cihazlardan çıkılır; yeniden girer, isterse yeniden açar.
create or replace function public.account_mfa_recover(p_code text)
returns json language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  t json;
  h text;
begin
  if uid is null or not public.account_mfa_enabled(uid) then
    raise exception 'Bu hesapta iki adımlı doğrulama açık değil' using errcode = '42501';
  end if;
  if public.admin_role_of(uid) is not null then
    raise exception 'Yönetici hesabında kurtarma kodu kullanılmaz' using errcode = '42501', hint = 'admin_account';
  end if;
  t := public.code_throttled();
  if t is not null then return t; end if;
  h := encode(sha256(convert_to(uid::text || ':' || upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')), 'UTF8')), 'hex');
  update public.account_mfa_recovery set used_at = now() where user_id = uid and code_hash = h and used_at is null;
  if not found then return public.code_failed('Kurtarma kodu geçersiz'); end if;
  delete from public.code_attempts where user_id = uid;
  perform public.account_mfa_clear(uid);
  return json_build_object('ok', true);
end $$;
revoke execute on function public.account_mfa_recover(text) from public, anon;
grant execute on function public.account_mfa_recover(text) to authenticated;

-- Panel: telefonunu ve kodlarını kaybeden uzman ya da ebeveyn. Kimlik denetimi yönergesi sozlesme/uzman-guvenligi.md 4.
create or replace function public.admin_account_mfa_reset(p_user uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner', 'support']);
begin
  if p_user = me then raise exception 'Kendi doğrulamanı buradan sıfırlayamazsın'; end if;
  if public.admin_role_of(p_user) is not null then raise exception 'Yönetici hesabının doğrulaması buradan sıfırlanamaz'; end if;
  if not public.account_mfa_enabled(p_user) then raise exception 'Bu hesapta iki adımlı doğrulama açık değil'; end if;
  perform public.admin_log(me, 'account.mfa_reset', 'user', p_user::text, p_reason);
  perform public.account_mfa_clear(p_user);
end $$;
revoke execute on function public.admin_account_mfa_reset(uuid, text) from public, anon;
grant execute on function public.admin_account_mfa_reset(uuid, text) to authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- Sonuç: kapalı gelir.
select f.key as bayrak, f.enabled as acik from public.feature_flags f where f.key = 'account_mfa';

-- ==== 11/22 20261228151000_billing_safe.sql ====
-- Ödeme kayıtları: Astra 6.3 incelemesi (28 Aralık 2026) bulguları. Tekrar çalıştırılabilir. Edge Function `billing-webhook` ile birlikte;
-- önce bu dosya çalıştırılır, sonra işlev yayınlanır (işlev p_as_of ve p_at alanlarını gönderir). Eski işlev bu dosyadan sonra da çalışır.
-- 1. RevenueCat'ten okunan kayıt, okunduğu anla yazılır (as_of): geç yazılan eski okuma yeni durumu (ör. iadeyi) geri çevirmez.
-- 2. Elle verilen premium ile mağaza aboneliği ayrı ayrı saklanır (`family_entitlements`); ailenin satırı ikisinden türetilir: süreni,
--    ikisi de sürüyorsa geç biteni. Biri iade edilince ya da geri alınınca öteki kaybolmaz.
-- 3. Bitmiş klinik üyeliği aynı ürünle başka klinik için yeniden alınırsa yeni kliniğe geçer; süren üyelik klinik değiştirmez.
-- 4. Tutar ve plan değişikliği olay zamanına göre yazılır: yeniden gelen eski ödeme yeni tutarı ve bekleyen değişikliği silmez.
-- 5. Aynı ödül kodu iki aileye gitmez (tekil dizin). Ücretsiz deneme, eski dönemden kalan işlem kimliğiyle davet ödülü doğurmaz.
create table if not exists public.family_entitlements (
  family_id uuid not null references public.families(id) on delete cascade,
  source text not null check (source in ('store', 'web', 'manual')),
  plan text not null check (plan in ('free', 'premium')),
  billing text, status text not null, period_end timestamptz, auto_renew boolean not null default false,
  product_id text, store_transaction_id text,
  as_of timestamptz,   -- mağaza kaydının okunduğu an; eski işlev göndermez
  updated_at timestamptz not null default clock_timestamp(),
  primary key (family_id, source));
alter table public.family_entitlements enable row level security;   -- politika yok: yalnız sunucu işlevleri okur ve yazar
revoke all on public.family_entitlements from public, anon, authenticated;
insert into public.family_entitlements (family_id, source, plan, billing, status, period_end, auto_renew, product_id, store_transaction_id, updated_at)
select family_id, source, plan, billing, status, period_end, auto_renew, product_id, store_transaction_id, updated_at from public.family_subscriptions
on conflict do nothing;
alter table public.billing_subscriptions add column if not exists as_of timestamptz;
alter table public.billing_subscriptions add column if not exists price_at timestamptz;
alter table public.billing_subscriptions add column if not exists plan_change_at timestamptz;
-- Bu sütunlardan önce yazılmış tutar ve bekleyen değişiklik, satırın son yazıldığı andan sayılır: yeniden gelen eski olay silmez
update public.billing_subscriptions set price_at = updated_at where price_at is null and paid_amount is not null;
update public.billing_subscriptions set plan_change_at = updated_at where plan_change_at is null and next_plan_id is not null;

drop function if exists public.set_family_subscription(uuid, text, text, text, timestamptz, boolean, text, text, text);
create or replace function public.set_family_subscription(p_family uuid, p_plan text, p_billing text, p_status text, p_period_end timestamp with time zone, p_auto_renew boolean, p_product_id text, p_transaction_id text, p_source text DEFAULT 'store'::text, p_as_of timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  src text := coalesce(p_source, 'store');
  b public.family_entitlements%rowtype;
begin
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('family_subscription:' || p_family, 0));   -- aynı ailenin yazımları sırayla
  insert into public.family_entitlements as e (family_id, source, plan, billing, status, period_end, auto_renew, product_id, store_transaction_id, as_of, updated_at)
  values (p_family, src, p_plan, p_billing, p_status, p_period_end, coalesce(p_auto_renew, true), p_product_id, p_transaction_id, p_as_of, clock_timestamp())
  on conflict (family_id, source) do update set
    plan = excluded.plan, billing = excluded.billing, status = excluded.status, period_end = excluded.period_end, auto_renew = excluded.auto_renew,
    product_id = excluded.product_id, store_transaction_id = excluded.store_transaction_id,
    as_of = coalesce(excluded.as_of, e.as_of), updated_at = excluded.updated_at
  -- Okuma zamanı göndermeyen eski işlev, zamanlı bir kayıttan hemen sonra yazamaz (yayın anında yarım kalan istek iadeyi geri çevirmesin)
  where e.as_of is null or excluded.as_of >= e.as_of or (excluded.as_of is null and e.as_of < now() - interval '10 minutes');
  if not found then return; end if;

  -- Süren hak, ikisi de sürüyorsa geç biteni; süren yoksa son yazılan
  select e.* into b
    from public.family_entitlements e
   cross join lateral (select e.plan = 'premium' and e.status in ('active', 'grace', 'canceled') and (e.period_end is null or e.period_end > now()) as running) r
   where e.family_id = p_family
   order by r.running desc, case when r.running then coalesce(e.period_end, 'infinity'::timestamptz) end desc nulls last, e.updated_at desc
   limit 1;

  insert into public.family_subscriptions (family_id, plan, billing, status, period_end, auto_renew, product_id,
                                           store_transaction_id, source, started_at, updated_at)
  values (p_family, b.plan, b.billing, b.status, b.period_end, b.auto_renew, b.product_id, b.store_transaction_id, b.source, now(), now())
  on conflict (family_id) do update set
    plan = excluded.plan, billing = excluded.billing, status = excluded.status, period_end = excluded.period_end,
    auto_renew = excluded.auto_renew, product_id = excluded.product_id,
    -- Son bilinen kimlik satırda kalır: aynı işlem başka bir ailede davet ödülü doğurmasın (referral_on_paid)
    store_transaction_id = coalesce(excluded.store_transaction_id, public.family_subscriptions.store_transaction_id),
    source = excluded.source,
    started_at = coalesce(public.family_subscriptions.started_at, excluded.started_at), updated_at = now();
end $function$;
revoke execute on function public.set_family_subscription(uuid, text, text, text, timestamptz, boolean, text, text, text, timestamptz) from public, anon, authenticated;
grant execute on function public.set_family_subscription(uuid, text, text, text, timestamptz, boolean, text, text, text, timestamptz) to service_role;

-- Geri alınan yalnız elle verilen haktır; mağaza aboneliği sürüyorsa aile onunla devam eder (önceki: migrations/20261023000000_admin.sql)
create or replace function public.admin_revoke_premium(p_family uuid, p_reason text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  me uuid := public.admin_require(array['finance']);
  cur public.family_entitlements%rowtype;
begin
  select * into cur from public.family_entitlements where family_id = p_family and source = 'manual';
  if not found or cur.plan <> 'premium' or (cur.period_end is not null and cur.period_end <= now()) then
    raise exception 'Elle verilmiş premium yok';
  end if;
  perform public.set_family_subscription(p_family, 'free', null, 'expired', now(), false, null, null, 'manual');
  perform public.admin_log(me, 'family.premium_revoke', 'family', p_family::text, p_reason, to_jsonb(cur), null);
  return public.family_access_of(p_family);
end $function$;
revoke execute on function public.admin_revoke_premium(uuid, text) from public, anon;
grant execute on function public.admin_revoke_premium(uuid, text) to authenticated;

-- Önceki: migrations/20261121100000_security_audit_fixes.sql; yalnız "son mağaza kaydında kimlik yoksa" denetimi eklendi
create or replace function public.referral_on_paid()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  g public.guest_passes%rowtype;
  f public.families%rowtype;
  paying boolean;
  n int;
  until timestamptz;
  st text;
  rid uuid;
  sent text;
  tx text;
begin
  if not (new.plan = 'premium' and new.status in ('active', 'grace') and new.source = 'store') then return new; end if;
  -- Zaten ödenen abonelikte yeni olay yalnız işlem kimliği değiştiyse (ilk olayda kimlik yoktu, sonra geldi) bakılır;
  -- çift ödülü rewarded_at ve referral_paid_transactions birincil anahtarı engeller.
  if tg_op = 'UPDATE' and old.plan = 'premium' and old.status in ('active', 'grace')
     and nullif(btrim(coalesce(old.store_transaction_id, '')), '') is not distinct from nullif(btrim(coalesce(new.store_transaction_id, '')), '') then
    return new;
  end if;
  select * into g from public.guest_passes where redeemed_family = new.family_id and rewarded_at is null for update;
  if not found then return new; end if;
  -- Ödül yalnız mağaza işlem kimliği olan, başka bir aileye bağlı olmayan ve daha önce ödül üretmemiş aboneliğe.
  -- Kimlik yoksa davet ödülsüz bekler (kimlikli bir sonraki olayda verilir).
  tx := nullif(btrim(coalesce(new.store_transaction_id, '')), '');
  -- Satırda duran kimlik eski dönemden olabilir (süresi bitmiş abonelikten sonra ücretsiz deneme): son mağaza kaydında kimlik yoksa ödeme yoktur
  if exists (select 1 from public.family_entitlements e where e.family_id = new.family_id and e.source = 'store'
              and nullif(btrim(coalesce(e.store_transaction_id, '')), '') is null) then tx := null; end if;
  if tx is null then return new; end if;
  if exists (select 1 from public.family_subscriptions s where s.store_transaction_id = tx and s.family_id <> new.family_id) then
    return new;
  end if;
  insert into public.referral_paid_transactions (store_transaction_id, family_id, pass_code) values (tx, new.family_id, g.code)
  on conflict do nothing;
  if not found then return new; end if;
  update public.guest_passes set rewarded_at = now() where code = g.code;
  select * into f from public.families where id = g.family_id for update;
  if not found then return new; end if;
  select count(*) into n from public.referral_rewards where family_id = g.family_id and created_at > now() - interval '365 days' and status <> 'capped';
  -- Mağaza satırından: uzun süreli elle verilen hak, ödeyen aileyi "abone değil" göstermesin (ödülü boşa giderdi)
  paying := exists (select 1 from public.family_entitlements s where s.family_id = g.family_id and s.plan = 'premium'
                      and s.status in ('active', 'grace') and s.source = 'store' and (s.period_end is null or s.period_end > now()));
  if n >= 12 then
    st := 'capped';
  elsif paying then
    st := 'code_pending';
  else
    -- Davet eden abone değil: kalan ücretsiz süresinin (deneme ya da önceki ödül) sonuna 30 gün; süresi bittiyse bugünden
    until := greatest(now(), coalesce(f.bonus_until, now()),
                      coalesce(f.trial_started_at + make_interval(days => coalesce(f.trial_days::int, (public.billing_config() ->> 'trial_days')::int)), now()))
             + interval '30 days';
    update public.families set bonus_until = until where id = g.family_id;
    st := 'applied';
  end if;
  insert into public.referral_rewards (family_id, pass_code, status, bonus_until) values (g.family_id, g.code, st, until)
  returning id into rid;
  if st = 'code_pending' then sent := public.referral_assign(rid, null, false); end if;
  if st = 'applied' then
    perform public.notify_parents(g.family_id, 'referral_reward', '1 ay hediye kazandın',
      'Davet ettiğin aile Moyo''ya abone oldu. Moyo 1 ay daha ücretsiz. Teşekkürler!', jsonb_build_object('status', st), null);
  elsif sent is not null then
    perform public.notify_parents(g.family_id, 'referral_reward', '1 ay hediye kazandın',
      'Davet ettiğin aile abone oldu. 1 aylık App Store hediye kodun hazır: davet sayfasında "Kodu kullan"a dokun.',
      jsonb_build_object('status', 'code_sent'), null);
  elsif st = 'code_pending' then
    perform public.notify_parents(g.family_id, 'referral_reward', '1 ay hediye kazandın',
      'Davet ettiğin aile abone oldu. Aboneliğin App Store''da olduğu için 1 aylık hediye kodunu birkaç gün içinde buradan göndereceğiz.',
      jsonb_build_object('status', st), null);
  end if;
  return new;
end $$;
revoke execute on function public.referral_on_paid() from public, anon, authenticated;

create or replace function public.billing_recompute(p_clinic_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  best record;
  last record;
begin
  -- Aynı kliniğin iki aboneliği aynı anda yazılırsa sırayla hesaplanır. `no key`: abonelik satırının yabancı anahtar kilidiyle çakışmaz
  perform 1 from public.clinics where id = p_clinic_id for no key update;
  select s.*, p.package, p.period, p.seat_limit into best
    from public.billing_subscriptions s join public.billing_plans p on p.id = s.plan_id
   where s.clinic_id = p_clinic_id and s.status in ('active', 'canceled') and s.period_end > now()
   order by p.seat_limit desc, s.period_end desc limit 1;
  if found then
    update public.clinics set plan = best.package, seat_limit = best.seat_limit, billing_period = best.period,
           period_end = best.period_end, billing_source = best.source,
           auto_renew = (best.status = 'active' and best.auto_renew)
     where id = p_clinic_id;
    return;
  end if;
  -- Etkin abonelik yok: ücretli plandaysa süresi geçmiş olarak kalır (erişim kapanır)
  select s.*, p.package, p.period into last
    from public.billing_subscriptions s join public.billing_plans p on p.id = s.plan_id
   where s.clinic_id = p_clinic_id order by s.updated_at desc, s.created_at desc limit 1;
  if found and not exists (select 1 from public.clinics where id = p_clinic_id and plan = 'trial' and trial_ends_at > now()) then
    update public.clinics set plan = last.package, billing_period = last.period,
           period_end = least(coalesce(last.period_end, now()), now()), billing_source = last.source, auto_renew = false
     where id = p_clinic_id and plan in ('trial', 'solo', 'clinic');
  end if;
end $function$;

drop function if exists public.billing_apply(text, text, uuid, text, text, timestamptz, boolean, text, jsonb);
create or replace function public.billing_apply(p_source text, p_external_id text, p_clinic_id uuid, p_plan_id text, p_status text, p_period_end timestamp with time zone, p_auto_renew boolean, p_environment text DEFAULT NULL::text, p_payload jsonb DEFAULT '{}'::jsonb, p_as_of timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  cur public.billing_subscriptions%rowtype;
  cid uuid;
  old_cid uuid;
begin
  if p_source not in ('revenuecat', 'app_store', 'iyzico', 'manual') then raise exception 'Geçersiz kaynak'; end if;
  if not exists (select 1 from public.billing_plans where id = p_plan_id) then raise exception 'Geçersiz paket'; end if;
  -- Satır henüz yokken gelen iki ilk alım da sırayla: klinik bağı denetimi ikisinde de çalışır
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('billing:' || p_source || ':' || p_external_id, 0));
  select * into cur from public.billing_subscriptions where source = p_source and external_id = p_external_id for update;
  -- Daha yeni bir okuma yazılmış: eski kayıt geri çevirmez. Zaman göndermeyen eski işlev de zamanlı kayıttan hemen sonra yazamaz
  if found and (p_as_of < cur.as_of or (p_as_of is null and cur.as_of > now() - interval '10 minutes')) then
    return (select json_build_object('clinic_id', c.id, 'plan', c.plan, 'period_end', c.period_end, 'active', public.clinic_active(c.id), 'stale', true)
              from public.clinics c where c.id = cur.clinic_id);
  end if;
  if cur.id is not null and p_clinic_id is not null and cur.clinic_id <> p_clinic_id then
    -- Aynı mağaza aboneliği başka bir kliniğe taşınamaz (makbuz yeniden kullanımı). Tek istisna: bitmiş abonelik yeniden alındı.
    if p_source = 'revenuecat' and p_status in ('active', 'canceled')
       and (cur.status not in ('active', 'canceled') or cur.period_end <= now()) then
      old_cid := cur.clinic_id;
    else
      raise exception 'Bu abonelik başka bir kliniğe bağlı' using errcode = 'P0409';
    end if;
  end if;
  cid := case when old_cid is not null then p_clinic_id else coalesce(cur.clinic_id, p_clinic_id) end;
  if cid is null or not exists (select 1 from public.clinics where id = cid) then raise exception 'Klinik bulunamadı'; end if;

  perform 1 from public.clinics where id in (cid, old_cid) order by id for no key update;   -- iki klinik hep aynı sırayla kilitlenir
  insert into public.billing_subscriptions (clinic_id, source, external_id, plan_id, status, period_end, auto_renew, environment, updated_at, as_of)
  values (cid, p_source, p_external_id, p_plan_id, p_status, p_period_end, coalesce(p_auto_renew, false), p_environment, clock_timestamp(), p_as_of)
  on conflict (source, external_id) do update
     set plan_id = excluded.plan_id, status = excluded.status, period_end = excluded.period_end,
         auto_renew = excluded.auto_renew, environment = coalesce(excluded.environment, billing_subscriptions.environment),
         updated_at = clock_timestamp(), clinic_id = excluded.clinic_id,
         as_of = coalesce(excluded.as_of, billing_subscriptions.as_of);
  insert into public.billing_events (clinic_id, source, kind, external_id, payload)
  values (cid, p_source, 'apply:' || p_status, p_external_id, coalesce(p_payload, '{}'::jsonb));
  perform public.billing_recompute(cid);
  if old_cid is not null then perform public.billing_recompute(old_cid); end if;
  return (select json_build_object('clinic_id', c.id, 'plan', c.plan, 'period_end', c.period_end, 'active', public.clinic_active(c.id))
            from public.clinics c where c.id = cid);
end $function$;
revoke execute on function public.billing_apply(text, text, uuid, text, text, timestamptz, boolean, text, jsonb, timestamptz) from public, anon, authenticated;
grant execute on function public.billing_apply(text, text, uuid, text, text, timestamptz, boolean, text, jsonb, timestamptz) to service_role;

drop function if exists public.billing_price_note(text, numeric, text, text);
create or replace function public.billing_price_note(p_external_id text, p_amount numeric, p_currency text, p_next_product text default null, p_at timestamptz default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_next_product is null then
    update public.billing_subscriptions
       set paid_amount = case when p_amount > 0 and p_currency ~ '^[A-Z]{3}$' then p_amount end,
           paid_currency = case when p_amount > 0 and p_currency ~ '^[A-Z]{3}$' then p_currency end,
           next_plan_id = case when p_at < plan_change_at then next_plan_id end,   -- ödemeden sonra istenen değişiklik bekler
           price_at = coalesce(p_at, price_at)
     where source = 'revenuecat' and external_id = p_external_id and (p_at is null or price_at is null or p_at >= price_at);
  else
    update public.billing_subscriptions s
       set next_plan_id = (select p.id from public.billing_plans p
                            where p.apple_product_id = split_part(p_next_product, ':', 1) and p.id <> s.plan_id),
           plan_change_at = coalesce(p_at, plan_change_at)
     where s.source = 'revenuecat' and s.external_id = p_external_id
       and (p_at is null or ((s.plan_change_at is null or p_at >= s.plan_change_at) and (s.price_at is null or p_at >= s.price_at)));
  end if;
end $$;
revoke execute on function public.billing_price_note(text, numeric, text, text, timestamptz) from public, anon, authenticated;
grant execute on function public.billing_price_note(text, numeric, text, text, timestamptz) to service_role;

create unique index if not exists referral_rewards_offer_code_key on public.referral_rewards (offer_code) where offer_code is not null;
create or replace function public.referral_assign(p_reward uuid, p_code text DEFAULT NULL::text, p_notify boolean DEFAULT true)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  rw public.referral_rewards%rowtype;
  bill text;
  c text := upper(regexp_replace(coalesce(p_code, ''), '\s', '', 'g'));
begin
  select * into rw from public.referral_rewards where id = p_reward for update;
  if not found or rw.status <> 'code_pending' then return null; end if;
  if c = '' then
    select coalesce(s.billing, 'monthly') into bill from public.family_subscriptions s where s.family_id = rw.family_id;
    update public.offer_code_pool set assigned_at = now()
     where code = (select p.code from public.offer_code_pool p
                    where p.assigned_at is null and p.billing = coalesce(bill, 'monthly') and p.expires_at > now() + interval '14 days'
                    order by p.expires_at, p.added_at limit 1 for update skip locked)
    returning code into c;
    if c is null then return null; end if;
  else
    if c !~ '^[A-Z0-9]{4,64}$' then raise exception 'Kod yalnız harf ve rakam olmalı (4–64)'; end if;
    if exists (select 1 from public.referral_rewards where offer_code = c) then raise exception 'Bu kod başka bir aileye gönderildi'; end if;
    if exists (select 1 from public.offer_code_pool where code = c and assigned_at is not null) then
      raise exception 'Bu kod havuzda kullanılmış görünüyor';
    end if;
    update public.offer_code_pool set assigned_at = now() where code = c;
  end if;
  begin
    update public.referral_rewards set status = 'code_sent', offer_code = c, code_sent_at = now() where id = p_reward;
  exception when unique_violation then
    raise exception 'Bu kod başka bir aileye gönderildi';   -- aynı anda iki ödüle aynı kod
  end;
  if p_notify then
    perform public.notify_parents(rw.family_id, 'referral_reward', 'Hediye kodun hazır',
      'Davet ödülün olan 1 aylık App Store kodu hazır. Davet sayfasında "Kodu kullan"a dokun.',
      jsonb_build_object('status', 'code_sent'), null);
  end if;
  return c;
end $function$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 12/22 20261228160000_clinic_access_log.sql ====
-- =====================================================================
-- Leikki Uzman: uzman erişim kaydı (ÖNERİ, 28 Aralık 2026; kullanıcı 28 Aralık 2026: "Basla"). Tekrar çalıştırılabilir.
--   Hangi uzman, hangi çocuğun kaydını, ne zaman açtı, değiştirdi ya da dışa aktardı? Kayıt yalnız sunucuda durur; aileye ve uzmana
--   gösterilmez, panelden yalnız owner gerekçe yazarak okur. Kayıtta çocuğun adı, not ya da davranış metni YOKTUR (yalnız kimlik numarası).
--   Üç yol:
--     1) Değişiklik: klinik tablolarındaki ekleme / değiştirme / silme tetikleyiciyle yazılır (uygulama atlayamaz). Kurulunca çalışır.
--     2) Açma: uygulama danışan dosyasını açarken clinic_child_open çağırır. Bayrak `clinic_access_required` açılınca notlar, davranış
--        kayıtları, olaylar, yapılan görevler ve önceki uzman kayıtları bu çağrı olmadan OKUNAMAZ (12 saat geçerli): kayıtsız okuma kalmaz.
--     3) Dışa aktarma: PDF, CSV, yazdırma, paylaşma başlayınca uygulama clinic_access_export çağırır (cihazda olduğu için bildirime dayanır).
--   Bayrak KAPALI gelir; kapalıyken okuma davranışı bugünküyle aynıdır.
-- Sınır: danışan listesi, özet ve takvim ekranı "açma" sayılmaz; seans kaydı okuması bayrağın dışında kalır (takvim topluca okur).
-- Önkoşul: 20261228150000_account_mfa.sql.
-- Sözleşme: sozlesme/uzman-guvenligi.md. Test: test_clinic_access_log.sql.
-- =====================================================================

do $$ begin
  if to_regprocedure('public.account_mfa_ok()') is null then raise exception 'Önce 20261228150000_account_mfa.sql çalıştırılmalı'; end if;
end $$;

insert into public.feature_flags (key, enabled, description) values
  ('clinic_access_required', false, 'Leikki Uzman danışan kayıtları yalnız dosya açma kaydıyla okunur (kapalı: önce açmayı bildiren Leikki Uzman sürümü yayınlanır)')
on conflict (key) do nothing;

-- ---------------------------------------------------------------- tablolar (istemciye tamamen kapalı)
-- Yabancı anahtar bilerek yok: çocuk, bağ ya da uzman silinince kayıt kimlik numarasıyla kalır, ad kalmaz.
create table if not exists public.clinic_access_log (
  id           bigint generated always as identity primary key,
  at           timestamptz not null default now(),
  clinician_id uuid not null,
  clinic_id    uuid,
  link_id      uuid,
  child_id     uuid,
  action       text not null check (action in ('open', 'export', 'create', 'update', 'delete')),
  area         text not null check (char_length(area) between 1 and 40),
  n            integer not null default 1 check (n > 0),
  platform     text check (platform in ('iphone', 'ipad', 'android', 'web'))
);
create index if not exists clinic_access_log_child on public.clinic_access_log (child_id, at desc);
create index if not exists clinic_access_log_clinician on public.clinic_access_log (clinician_id, at desc);
create index if not exists clinic_access_log_at on public.clinic_access_log (at);
create table if not exists public.clinic_open_grants (
  clinician_id uuid not null references public.clinicians (id) on delete cascade,
  link_id      uuid not null references public.clinic_links (id) on delete cascade,
  opened_at    timestamptz not null default now(),
  primary key (clinician_id, link_id)
);
alter table public.clinic_access_log enable row level security;
alter table public.clinic_open_grants enable row level security;
revoke all on public.clinic_access_log, public.clinic_open_grants from public, anon, authenticated;

-- Kayıt değiştirilemez; yalnız süresi dolanı silen gece işi silebilir (en az 1 yıl eski kesim)
create or replace function public.clinic_access_immutable()
returns trigger language plpgsql set search_path = '' as $$
declare cutoff timestamptz := nullif(current_setting('ortak.access_purge_before', true), '')::timestamptz;
begin
  if tg_op = 'DELETE' and cutoff is not null and cutoff <= now() - interval '365 days' and old.at < cutoff then return old; end if;
  raise exception 'Erişim kaydı değiştirilemez' using errcode = '42501';
end $$;
revoke execute on function public.clinic_access_immutable() from public, anon, authenticated;
drop trigger if exists clinic_access_immutable on public.clinic_access_log;
create trigger clinic_access_immutable before update or delete on public.clinic_access_log
  for each row execute function public.clinic_access_immutable();

-- ---------------------------------------------------------------- 1) değişiklik kaydı (tetikleyici)
-- Yalnız uzmanın kendi kliniğindeki işlemi yazılır; ebeveynin kararı, zamanlı işler ve zincirleme silme yazılmaz.
-- Aynı danışanın aynı bölümünde art arda "değiştirme" 5 dakikada bir satırdır (yazarken kendiliğinden kaydetme).
create or replace function public.clinic_access_change()
returns trigger language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null or not exists (select 1 from public.clinicians c where c.id = uid) then return null; end if;
  insert into public.clinic_access_log (clinician_id, clinic_id, link_id, child_id, action, area, n)
  select uid, l.clinic_id, l.id, l.child_id, case tg_op when 'INSERT' then 'create' when 'UPDATE' then 'update' else 'delete' end, tg_argv[0], d.n
    from (select x.link_id, count(*)::integer as n from degisen x where x.link_id is not null group by 1) d
    join public.clinic_links l on l.id = d.link_id
   where exists (select 1 from public.clinic_members m where m.clinician_id = uid and m.clinic_id = l.clinic_id and m.status = 'active')
     and not (tg_op = 'UPDATE' and exists (
           select 1 from public.clinic_access_log g
            where g.clinician_id = uid and g.at > now() - interval '5 minutes' and g.link_id = l.id and g.action = 'update' and g.area = tg_argv[0]));
  return null;
end $$;
create or replace function public.clinic_access_change_session()
returns trigger language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null or not exists (select 1 from public.clinicians c where c.id = uid) then return null; end if;
  insert into public.clinic_access_log (clinician_id, clinic_id, link_id, child_id, action, area, n)
  select uid, l.clinic_id, l.id, l.child_id, case tg_op when 'INSERT' then 'create' when 'UPDATE' then 'update' else 'delete' end, tg_argv[0], d.n
    from (select s.link_id, count(*)::integer as n from degisen x join public.clinic_sessions s on s.id = x.session_id
           where s.link_id is not null group by 1) d
    join public.clinic_links l on l.id = d.link_id
   where exists (select 1 from public.clinic_members m where m.clinician_id = uid and m.clinic_id = l.clinic_id and m.status = 'active')
     and not (tg_op = 'UPDATE' and exists (
           select 1 from public.clinic_access_log g
            where g.clinician_id = uid and g.at > now() - interval '5 minutes' and g.link_id = l.id and g.action = 'update' and g.area = tg_argv[0]));
  return null;
end $$;
revoke execute on function public.clinic_access_change(), public.clinic_access_change_session() from public, anon, authenticated;

do $$
declare r record; o text;
begin
  for r in select * from (values
      ('clinic_notes', 'note', 'clinic_access_change'), ('clinic_goals', 'goal', 'clinic_access_change'),
      ('clinic_target_behaviors', 'target', 'clinic_access_change'), ('clinic_behavior_phases', 'phase', 'clinic_access_change'),
      ('behavior_incidents', 'incident', 'clinic_access_change'), ('care_modules', 'module', 'clinic_access_change'),
      ('clinic_task_suggestions', 'suggestion', 'clinic_access_change'), ('parent_trainings', 'training', 'clinic_access_change'),
      ('clinic_shared_reports', 'report', 'clinic_access_change'), ('clinic_sessions', 'session', 'clinic_access_change'),
      ('clinic_session_records', 'session_record', 'clinic_access_change_session')) v(tablo, alan, islev) loop
    foreach o in array array['insert', 'update', 'delete'] loop
      execute format('drop trigger if exists %I on public.%I', 'erisim_kaydi_' || o, r.tablo);
      execute format('create trigger %I after %s on public.%I referencing %s table as degisen for each statement execute function public.%I(%L)',
                     'erisim_kaydi_' || o, o, r.tablo, case o when 'delete' then 'old' else 'new' end, r.islev, r.alan);
    end loop;
  end loop;
end $$;

-- ---------------------------------------------------------------- 2) açma kaydı
-- Uzman bu bağı görebiliyor mu? (biten paylaşım dahil: kendi eski notlarını açması da kayda geçer)
create or replace function public.clinic_access_link(p_link_id uuid)
returns public.clinic_links language sql stable security definer set search_path = '' as $$
  select l from public.clinic_links l
   where l.id = p_link_id and l.clinic_id = public.my_clinic_id() and public.clinician_access() and public.clinic_link_visible(l.id)
$$;
revoke execute on function public.clinic_access_link(uuid) from public, anon, authenticated;

-- Danışan dosyası açılırken bir kez çağrılır; aynı danışan 5 dakika içinde yeniden açılırsa ikinci satır yazılmaz. Dönen: ne zamana kadar açık.
create or replace function public.clinic_child_open(p_link_id uuid, p_platform text default null)
returns timestamptz language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  l public.clinic_links%rowtype;
begin
  select * into l from public.clinic_access_link(p_link_id);
  if l.id is null then raise exception 'Bu danışana erişimin yok' using errcode = '42501'; end if;
  if p_platform is not null and p_platform not in ('iphone', 'ipad', 'android', 'web') then raise exception 'Geçersiz cihaz türü'; end if;
  if not exists (select 1 from public.clinic_access_log g
                  where g.clinician_id = uid and g.at > now() - interval '5 minutes' and g.link_id = l.id and g.action = 'open') then
    insert into public.clinic_access_log (clinician_id, clinic_id, link_id, child_id, action, area, platform)
    values (uid, l.clinic_id, l.id, l.child_id, 'open', 'client', p_platform);
  end if;
  insert into public.clinic_open_grants (clinician_id, link_id) values (uid, l.id)
  on conflict (clinician_id, link_id) do update set opened_at = now();
  return now() + interval '12 hours';
end $$;

-- 3) dışa aktarma başlarken çağrılır
create or replace function public.clinic_access_export(p_link_id uuid, p_kind text, p_platform text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare l public.clinic_links%rowtype;
begin
  if p_kind is null or p_kind not in ('pdf', 'csv', 'print', 'share') then raise exception 'Geçersiz dışa aktarma türü'; end if;
  if p_platform is not null and p_platform not in ('iphone', 'ipad', 'android', 'web') then raise exception 'Geçersiz cihaz türü'; end if;
  select * into l from public.clinic_access_link(p_link_id);
  if l.id is null then raise exception 'Bu danışana erişimin yok' using errcode = '42501'; end if;
  insert into public.clinic_access_log (clinician_id, clinic_id, link_id, child_id, action, area, platform)
  values (auth.uid(), l.clinic_id, l.id, l.child_id, 'export', p_kind, p_platform);
end $$;
revoke execute on function public.clinic_child_open(uuid, text), public.clinic_access_export(uuid, text, text) from public, anon;
grant execute on function public.clinic_child_open(uuid, text), public.clinic_access_export(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------- bayrak açılınca: açma kaydı olmadan okuma yok
-- Uzman olmayan (ebeveyn, çocuk) için ve bayrak kapalıyken kural devrede değildir; sorgu başına bir kez hesaplanır.
create or replace function public.clinic_open_free()
returns boolean language sql stable security definer set search_path = '' as $$
  select case
    when not exists (select 1 from public.clinicians c where c.id = auth.uid()) then true
    when exists (select 1 from public.feature_flags f where f.key = 'clinic_access_required' and f.enabled and f.rollout_pct = 100) then false
    else not public.flag_on(auth.uid(), 'clinic_access_required')
  end
$$;
create or replace function public.clinic_opened_link(p_link_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.clinic_open_grants g
                  where g.clinician_id = auth.uid() and g.link_id = p_link_id and g.opened_at > now() - interval '12 hours')
$$;
-- Hem ebeveyn hem uzman olan kişi kendi çocuğunu bu kural olmadan görür
create or replace function public.clinic_opened_child(p_child_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.clinic_open_grants g join public.clinic_links l on l.id = g.link_id
                  where g.clinician_id = auth.uid() and l.child_id = p_child_id and g.opened_at > now() - interval '12 hours')
      or exists (select 1 from public.children c where c.id = p_child_id and c.family_id = public.my_family_id())
$$;
revoke execute on function public.clinic_open_free(), public.clinic_opened_link(uuid), public.clinic_opened_child(uuid) from public, anon;
grant execute on function public.clinic_open_free(), public.clinic_opened_link(uuid), public.clinic_opened_child(uuid) to authenticated;

do $$
declare r record;
begin
  for r in select * from (values
      ('clinic_notes', 'public.clinic_opened_link(link_id)'), ('abc_events', 'public.clinic_opened_child(child_id)'),
      ('behavior_incidents', 'public.clinic_opened_child(child_id)'), ('behavior_none_days', 'public.clinic_opened_child(child_id)'),
      ('completions', 'public.clinic_opened_child(child_id)'), ('completion_events', 'public.clinic_opened_child(child_id)')) v(tablo, kosul) loop
    execute format('drop policy if exists "uzman: önce dosya açılır" on public.%I', r.tablo);
    execute format('create policy "uzman: önce dosya açılır" on public.%I as restrictive for select to authenticated using ((select public.clinic_open_free()) or %s)',
                   r.tablo, r.kosul);
  end loop;
end $$;

-- Önceki uzman kayıtları (adları gizli notlar): önceki tanım aynen; yalnız "önce dosya açılır" satırı eklendi
create or replace function public.clinic_inherited_records(p_link_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  res jsonb := '[]'::jsonb;
  o public.clinic_links%rowtype;
  nm text[];
  seen uuid[] := '{}';
  k integer;
  upto timestamptz;
begin
  if not public.clinic_link_mine(p_link_id) then return res; end if;
  if not (public.clinic_open_free() or public.clinic_opened_link(p_link_id)) then return res; end if;   -- 28 Aralık 2026: önce danışan açılır
  for o in select ol.* from public.clinic_link_history h join public.clinic_links ol on ol.id = h.from_link_id
            where h.link_id = p_link_id and ol.status <> 'active' order by ol.consent_at loop
    -- aynı klinik aynı numara
    if not (o.clinic_id = any(seen)) then seen := seen || o.clinic_id; end if;
    k := array_position(seen, o.clinic_id);
    upto := coalesce(o.revoked_at, now());
    nm := public.clinic_redact_names(o.clinic_id, o.clinician_id, o.child_id);
    res := res || jsonb_build_array(jsonb_build_object(
      'n', k,
      'label', 'Önceki uzman ' || k,
      'from', to_char(o.consent_at, 'YYYY-MM'),
      'to', case when o.revoked_at is null then null else to_char(o.revoked_at, 'YYYY-MM') end,
      'notes', coalesce((select jsonb_agg(jsonb_build_object('body', public.clinic_redact(x.body, nm), 'created_at', x.created_at)
                                          order by x.created_at desc)
                           from public.clinic_notes x where x.link_id = o.id and x.created_at <= upto), '[]'::jsonb),
      'suggestions', coalesce((select jsonb_agg(jsonb_build_object(
                                 'title', public.clinic_redact(x.title, nm), 'emoji', x.emoji, 'skill', x.skill, 'category', x.category,
                                 'description', public.clinic_redact(x.description, nm), 'note', public.clinic_redact(x.note, nm),
                                 'recurring', x.recurring, 'status', x.status, 'created_at', x.created_at, 'decided_at', x.decided_at)
                                 order by x.created_at desc)
                           from public.clinic_task_suggestions x where x.link_id = o.id and x.created_at <= upto), '[]'::jsonb),
      'goals', coalesce((select jsonb_agg(jsonb_build_object(
                           'title', public.clinic_redact(g.title, nm), 'description', public.clinic_redact(g.description, nm),
                           'domain', g.domain, 'measure', g.measure, 'baseline', public.clinic_redact(g.baseline, nm),
                           'target', public.clinic_redact(g.target, nm), 'weeks', g.weeks,
                           'home_support', public.clinic_redact(g.home_support, nm), 'status', g.status, 'archived', g.archived,
                           'created_at', g.created_at,
                           'ratings', coalesce((select jsonb_agg(jsonb_build_object('week', r.week, 'rating', r.rating) order by r.week)
                                                  from public.goal_ratings r where r.goal_id = g.id), '[]'::jsonb))
                           order by g.position, g.created_at)
                     from public.clinic_goals g where g.link_id = o.id and g.created_at <= upto), '[]'::jsonb),
      'modules', coalesce((select jsonb_agg(jsonb_build_object(
                             'title', public.clinic_redact(m.title, nm), 'aim', public.clinic_redact(m.aim, nm),
                             'practice', public.clinic_redact(m.practice, nm),
                             'checklist', coalesce((select jsonb_agg(public.clinic_redact(c, nm)) from jsonb_array_elements_text(m.checklist) c), '[]'::jsonb),
                             'status', m.status, 'created_at', m.created_at,
                             'logs', coalesce((select jsonb_agg(jsonb_build_object('day', x.day, 'practiced', x.practiced,
                                                 'difficulty', x.difficulty, 'barrier', x.barrier) order by x.day desc)
                                                from public.care_module_logs x where x.module_id = m.id and x.created_at <= upto), '[]'::jsonb))
                             order by m.position, m.created_at)
                       from public.care_modules m where m.link_id = o.id and m.created_at <= upto), '[]'::jsonb)
    ));
  end loop;
  return res;
end $function$;

-- ---------------------------------------------------------------- panel: yalnız owner, gerekçeyle; her bakış denetim kaydına yazılır
create or replace function public.admin_clinic_access(p_reason text, p_child uuid default null, p_clinician uuid default null, p_days integer default 90)
returns table (at timestamptz, clinician_id uuid, clinician text, clinic text, child_id uuid, action text, area text, n integer, platform text)
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare me uuid := public.admin_require(array['owner']);
begin
  if p_child is null and p_clinician is null then raise exception 'Çocuk ya da uzman seç'; end if;
  if p_days is null or p_days not between 1 and 1830 then raise exception 'Dönem 1 ile 1830 gün arasında olmalı'; end if;
  perform public.admin_log(me, 'clinic_access.view', 'user', coalesce(p_clinician, p_child)::text, p_reason, null,
                           jsonb_build_object('days', p_days, 'clinician', p_clinician, 'child', p_child));
  return query
    select g.at, g.clinician_id, coalesce(m.name, ''), coalesce(c.name, ''), g.child_id, g.action, g.area, g.n, g.platform
      from public.clinic_access_log g
      left join public.clinicians m on m.id = g.clinician_id
      left join public.clinics c on c.id = g.clinic_id
     where (p_child is null or g.child_id = p_child) and (p_clinician is null or g.clinician_id = p_clinician)
       and g.at > now() - make_interval(days => p_days)
     order by g.at desc, g.id desc limit 1000;
end $$;
revoke execute on function public.admin_clinic_access(text, uuid, uuid, integer) from public, anon;
grant execute on function public.admin_clinic_access(text, uuid, uuid, integer) to authenticated;

-- ---------------------------------------------------------------- süre: 5 yıl (hukuk/42 satır 22 denetim kaydıyla aynı; app_config retention.clinic_access_days)
create or replace function public.clinic_access_prune()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  cfg jsonb := coalesce((select value from public.app_config where key = 'retention'), '{}'::jsonb);
  cut timestamptz := now() - make_interval(days => public.retention_cfg_int(cfg, 'clinic_access_days', 1825, 366));
  k integer;
begin
  perform set_config('ortak.access_purge_before', cut::text, true);
  delete from public.clinic_access_log where at < cut;
  get diagnostics k = row_count;
  perform set_config('ortak.access_purge_before', '', true);
  delete from public.clinic_open_grants where opened_at < now() - interval '7 days';
  perform public.retention_job_log('22a_clinic_access', k);
  return k;
end $$;
revoke execute on function public.clinic_access_prune() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('clinic-access-prune', '53 3 * * *', $c$select public.clinic_access_prune()$c$);
  else
    raise notice 'pg_cron yok: clinic_access_prune zamanlanmadı';
  end if;
exception when others then
  raise notice 'clinic_access_prune zamanlanamadı: %', sqlerrm;
end $$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- Sonuç: değişiklik kaydı çalışır, okuma kuralı kapalı gelir.
select f.key as bayrak, f.enabled as acik from public.feature_flags f where f.key = 'clinic_access_required';

-- ==== 13/22 20261228161000_access_end.sql ====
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

-- ==== 14/22 20261228170000_deleted_ledger.sql ====
-- =====================================================================
-- Silinenler listesi: yedekten dönülürse yeniden silmek için (ÖNERİ, 28 Aralık 2026). Tekrar çalıştırılabilir.
--   hukuk/42 "İmha kaydı" sözü: silinen hesapların rastgele kimlikleri yedek süresi kadar (30 gün) ayrı listede tutulur. Bugüne kadar yoktu:
--   yedekten dönülseydi o arada hesabını silen ailenin kayıtları geri gelirdi.
--   Listede yalnız rastgele kimlik numarası ve saat var; ad, e-posta, içerik yok. İstemciye kapalı.
--   Kullanım (yalnız SQL Editor; adımlar yerel/yedekten-donme.md):
--     dönmeden önce : select public.deleted_ledger_export();          → çıkan metni kopyala
--     döndükten sonra: select public.deleted_replay('<kopyalanan metin>');
--   Her satırın özgün silme saati de taşınır: yeniden silinen kaydın süreleri (bu liste ve uzmanın 30 gün salt okunur kayıtları,
--   20261228190000_clinic_kept_records.sql) dönüş gününden değil ilk silme anından sayılır.
--   Aile satırı listeye yazılmaz: ebeveyn başka aileye katılınca boş kalan ailesi silinir, dönüşte onu silmek ebeveynin verisini götürürdü.
-- Önkoşul: account_delete_of ve retention_job_log göçleri. Test: test_deleted_ledger.sql.
-- =====================================================================

create table if not exists public.deleted_ledger (
  kind       text not null check (kind in ('account', 'child', 'family', 'clinic')),
  id         uuid not null,
  deleted_at timestamptz not null default now(),
  primary key (kind, id)
);
create index if not exists deleted_ledger_at on public.deleted_ledger (deleted_at);
alter table public.deleted_ledger enable row level security;
revoke all on public.deleted_ledger from public, anon, authenticated;

create or replace function public.deleted_ledger_add()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.deleted_ledger (kind, id, deleted_at)
  values (tg_argv[0], old.id, coalesce(nullif(current_setting('leikki.kept_deleted_at', true), '')::timestamptz, now()))
  on conflict (kind, id) do update set deleted_at = excluded.deleted_at;
  return null;
exception when others then
  raise warning 'silinenler listesine yazılamadı: %', sqlerrm;   -- silme hiçbir koşulda durmaz
  begin perform public.retention_job_log('29b_deleted_ledger_hata', 1); exception when others then null; end;   -- iz kalsın: dönüşte bu silme listede yoktur
  return null;
end $$;
revoke execute on function public.deleted_ledger_add() from public, anon, authenticated;
drop trigger if exists deleted_ledger_account on auth.users;
create trigger deleted_ledger_account after delete on auth.users for each row execute function public.deleted_ledger_add('account');
drop trigger if exists deleted_ledger_child on public.children;
create trigger deleted_ledger_child after delete on public.children for each row execute function public.deleted_ledger_add('child');
-- Aile ve klinik satırı yeniden silinmez; yalnız "bu aile / klinik gerçekten silindi" kanıtıdır (deleted_replay buna bakar)
drop trigger if exists deleted_ledger_family on public.families;
create trigger deleted_ledger_family after delete on public.families for each row execute function public.deleted_ledger_add('family');
drop trigger if exists deleted_ledger_clinic on public.clinics;
create trigger deleted_ledger_clinic after delete on public.clinics for each row execute function public.deleted_ledger_add('clinic');

create or replace function public.deleted_ledger_export()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('kind', kind, 'id', id, 'at', deleted_at) order by deleted_at), '[]'::jsonb) from public.deleted_ledger
$$;
revoke execute on function public.deleted_ledger_export() from public, anon, authenticated;

create or replace function public.deleted_replay(p_rows jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  r record;
  a integer := 0;
  c integer := 0;
  kalan integer;
  bak uuid[] := '{}';
begin
  if jsonb_typeof(p_rows) is distinct from 'array' then raise exception 'Liste bekleniyor'; end if;
  if exists (select 1 from jsonb_array_elements(p_rows) x
              where coalesce(x ->> 'kind', '') not in ('account', 'child', 'family', 'clinic') or x ->> 'id' is null or x ->> 'at' is null) then
    raise exception 'Listede türü, kimliği ya da silme saati eksik satır var; hiçbir şey silinmedi';
  end if;
  -- Aynı anda silinen hesap, çocuğundan önce işlenir: uzmana kalan kopyanın nedeni "aile silindi" olarak kalsın
  for r in select x ->> 'kind' as kind, (x ->> 'id')::uuid as id, least((x ->> 'at')::timestamptz, now()) as at
             from jsonb_array_elements(p_rows) x where x ->> 'kind' in ('account', 'child') order by 3, 1, 2 loop
    perform set_config('leikki.kept_deleted_at', r.at::text, true);   -- tetikleyiciler özgün silme saatini buradan okur
    if r.kind = 'account' and exists (select 1 from auth.users where id = r.id) then
      -- Yedekte tek ebeveyn (tek uzman) görünen kişi, yedekten sonra başkası katıldığı için ailesini (kliniğini) silmemiş olabilir.
      -- Aile ya da klinik listede yoksa hesap silinmez, elle bakılsın diye bildirilir: silinmemiş ailenin kayıtları gitmesin.
      if exists (select 1 from public.profiles p where p.id = r.id and p.family_id is not null
                    and not exists (select 1 from public.profiles o where o.family_id = p.family_id and o.id <> p.id)
                    and not exists (select 1 from jsonb_array_elements(p_rows) x where x ->> 'kind' = 'family' and (x ->> 'id')::uuid = p.family_id))
         or exists (select 1 from public.clinic_members m where m.clinician_id = r.id and m.status = 'active'
                    and not exists (select 1 from public.clinic_members o where o.clinic_id = m.clinic_id and o.status = 'active' and o.clinician_id <> m.clinician_id)
                    and not exists (select 1 from jsonb_array_elements(p_rows) x where x ->> 'kind' = 'clinic' and (x ->> 'id')::uuid = m.clinic_id)) then
        bak := bak || r.id;
        continue;
      end if;
      perform public.account_delete_of(r.id);
      a := a + 1;
    elsif r.kind = 'child' then
      delete from public.children where id = r.id;
      if found then c := c + 1; end if;
    end if;
  end loop;
  perform set_config('leikki.kept_deleted_at', '', true);
  select count(*) into kalan from jsonb_array_elements(p_rows) x
   where (x ->> 'kind' = 'account' and exists (select 1 from auth.users u where u.id = (x ->> 'id')::uuid))
      or (x ->> 'kind' = 'child' and exists (select 1 from public.children h where h.id = (x ->> 'id')::uuid));
  return jsonb_build_object('hesap', a, 'cocuk', c, 'kalan', kalan, 'bakilacak', to_jsonb(bak));
end $$;
revoke execute on function public.deleted_replay(jsonb) from public, anon, authenticated;

create or replace function public.deleted_ledger_prune()
returns integer language plpgsql security definer set search_path = '' as $$
declare k integer;
begin
  delete from public.deleted_ledger where deleted_at < now() - interval '29 days';   -- günde bir çalışır: hiçbir satır 30 günü aşmaz
  get diagnostics k = row_count;
  perform public.retention_job_log('29a_deleted_ledger', k);
  return k;
end $$;
revoke execute on function public.deleted_ledger_prune() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('deleted-ledger-prune', '57 3 * * *', $c$select public.deleted_ledger_prune()$c$);
  else
    raise notice 'pg_cron yok: deleted_ledger_prune zamanlanmadı';
  end if;
exception when others then
  raise notice 'deleted_ledger_prune zamanlanamadı: %', sqlerrm;
end $$;

select public.finite_time_guard_attach();

select count(*) as listedeki_kayit from public.deleted_ledger;

-- ==== 15/22 20261228171000_appointments_safe.sql ====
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

-- ==== 16/22 20261228180000_family_leave.sql ====
-- =====================================================================
-- Ebeveyn aileden kendisi ayrılır (ÖNERİ, 28 Aralık 2026). Tekrar çalıştırılabilir.
--   Oguz 28 Aralık 2026: "App içinde kullanıcı kendi yapabilsin/çıkabilsin". Destek ekibi ve öteki ebeveyni çıkarma YOK.
--   Ayrılan: hesabı açık kalır, kendi yeni ve boş ailesine geçer; eski ailenin çocuklarına, kayıtlarına, dosyalarına, bildirimlerine erişimi o an biter.
--   Kalan aile: hiçbir çocuk kaydı silinmez; ayrılanın yazdıkları, çocuğun oyunu ve uzman paylaşımı aynen sürer.
--   Tek ebeveyn ayrılamaz (çocuklar ebeveynsiz kalmasın): hint = last_parent.
--   En sonda: hata kaydının ekran listesine Leikki'nin iki yeni ekranı eklenir (app_error_screens).
--   Sözleşme: sozlesme/aileden-ayrilma.md. Test: test_family_leave.sql.
-- Önkoşul: profiles, families, invite_codes, notify_parents (canlıda). İki adımlı doğrulama önerisinden bağımsızdır; o varsa kendiliğinden uyar.
-- =====================================================================

-- Tanışma yanıtları kişiyle taşınabilsin: koruyucu (önceki tanım 20261224200000_intake_consent.sql) aile değişimini hep geri alıyordu,
-- ayrılanın yanıtları eski ailede kalıyor ve orada okunuyordu (29 Aralık 2026)
create or replace function public.intake_answers_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v jsonb;
  who uuid := case when tg_op = 'INSERT' then auth.uid() else old.user_id end;
  kid uuid := case when tg_op = 'INSERT' then new.child_id else old.child_id end;
begin
  if tg_op = 'UPDATE' then new.question_key := old.question_key; end if;
  -- Kaldırılan sağlık soruları: satır yazılmaz, hata da verilmez
  if new.question_key in ('child_diagnosis', 'child_medication') then return null; end if;
  new.consent_version := null;
  if public.intake_sensitive(new.question_key) then
    -- Geri alma ile aynı anda gelen yanıt silmeden sonra yazılıp kalmasın
    perform pg_advisory_xact_lock_shared(hashtextextended('intake_consent:' || coalesce(who::text, '') || ':' || coalesce(kid::text, ''), 0));
    new.consent_version := public.intake_consent_version(who, kid);
    if new.consent_version is null and public.flag_on(who, 'intake_sensitive_consent') then return null; end if;
  end if;
  if tg_op = 'INSERT' then
    new.user_id := auth.uid();
    new.family_id := public.my_family_id();
    new.created_at := now();
  else
    new.user_id := old.user_id;
    -- Aile yalnız kişinin kendi güncel ailesine, yalnız çocuğa bağlı olmayan yanıtta değişir (family_leave, join_family)
    if new.family_id is distinct from old.family_id and (old.child_id is not null
       or new.family_id is distinct from (select p.family_id from public.profiles p where p.id = old.user_id)) then
      new.family_id := old.family_id;
    end if;
    new.child_id := old.child_id;
    new.created_at := old.created_at;
  end if;
  if new.user_id is null or new.family_id is null then
    raise exception 'Önce ebeveyn olarak giriş yapmalısın' using errcode = '42501';
  end if;
  if new.child_id is not null and not exists (
    select 1 from public.children c where c.id = new.child_id and c.family_id = new.family_id) then
    raise exception 'Çocuk bulunamadı';
  end if;
  for v in select * from jsonb_array_elements(new.answer) loop
    if jsonb_typeof(v) <> 'string' or (v #>> '{}') !~ '^[a-z0-9_]{1,40}$' then
      raise exception 'Geçersiz yanıt';
    end if;
  end loop;
  new.updated_at := now();
  return new;
end $$;
revoke execute on function public.intake_answers_guard() from public, anon, authenticated;

-- Ayrılan ebeveynin geride bıraktığı aile: kalan ebeveyn varken ayrılma (family_leave) ve kodla başka aileye geçme (join_family)
-- aynı temizliği yapar. Çağıran, aile satırını kilitlemiş ve kişinin profilini yeni aileye geçirmiş olmalı.
create or replace function public.family_left_behind(p_family uuid, p_user uuid, p_name text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  -- Eski ailede geriye erişim yolu kalmasın: kullanılmamış bütün kodlar (öteki ebeveyn ve çocuk cihazı) kapanır
  update public.invite_codes set expires_at = now() where family_id = p_family and used_at is null and expires_at > now();
  update public.support_access set closed_at = now() where family_id = p_family and parent_id = p_user and closed_at is null;
  delete from public.notifications where user_id = p_user and family_id = p_family;

  -- Ona verilmiş rutinler ve eğitimler: kayıt ailede kalır, kişi bağı kalkar (hesap silmedeki gibi)
  delete from public.parent_assignments where user_id = p_user and family_id = p_family;
  update public.parent_trainings set parent_id = null where family_id = p_family and parent_id = p_user;

  -- Aileyi kuran ayrıldıysa kuruculuk en eski ebeveyne geçer
  update public.families f set created_by = (select p.id from public.profiles p where p.family_id = p_family order by p.created_at, p.id limit 1)
   where f.id = p_family and f.created_by = p_user;

  perform public.notify_parents(p_family, 'parent_left', coalesce(p_name, 'Bir ebeveyn') || ' aileden ayrıldı',
    'Çocuk kayıtları ve varsa uzman paylaşımı sende sürüyor.', jsonb_build_object('profile_id', p_user));
end $$;
revoke execute on function public.family_left_behind(uuid, uuid, text) from public, anon, authenticated;

create or replace function public.family_leave()
returns json language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  fid uuid := public.my_family_id();
  yeni uuid;
  ad text;
begin
  if fid is null then
    if exists (select 1 from public.profiles where id = uid) then   -- profil var, aile kapısı kapalı: iki adımlı doğrulama geçilmemiş
      raise exception 'Önce doğrulama kodunu gir' using errcode = '42501', hint = 'mfa_required';
    end if;
    raise exception 'Önce ebeveyn olarak giriş yapmalısın' using errcode = '42501';
  end if;
  -- İki ebeveyn aynı anda ayrılırsa ikincisi burada bekler, sonra aşağıda tek kaldığı görülür
  perform 1 from public.families where id = fid for update;
  select nullif(btrim(nickname), '') into ad from public.profiles where id = uid and family_id = fid for update;
  if not found then raise exception 'Bu ailede değilsin' using errcode = '42501'; end if;
  if not exists (select 1 from public.profiles where family_id = fid and id <> uid) then
    raise exception 'Ailedeki tek ebeveyn sensin, bu yüzden ayrılamazsın.' using errcode = 'P0001', hint = 'last_parent';
  end if;

  insert into public.families (created_by) values (uid) returning id into yeni;
  update public.profiles set family_id = yeni, invited_by = null, setup_completed_at = null where id = uid;

  perform public.family_left_behind(fid, uid, ad);

  -- Kendi ders ilerlemesi ve taşları onunla gider
  update public.parent_lesson_progress set family_id = yeni, assignment_id = null where user_id = uid and family_id = fid;
  update public.parent_lesson_practice set family_id = yeni where user_id = uid and family_id = fid;
  update public.parent_stone_ledger set family_id = yeni where user_id = uid and family_id = fid;

  -- Çocuğa bağlı olmayan tanışma yanıtları kişinindir; çocuk hakkındakiler ailede kalır
  update public.intake_answers set family_id = yeni where user_id = uid and family_id = fid and child_id is null;

  insert into public.app_events (user_id, app, event) values (uid, 'parent', 'family.left');
  return json_build_object('family_id', yeni);
end $$;
revoke execute on function public.family_leave() from public, anon;
grant execute on function public.family_leave() to authenticated;


-- Davetle katılma: aile kilidi 20261228100000_family_actions_safe.sql ile aynı; ek olarak kişisel kayıtlar yeni aileye taşınır (29 Aralık 2026 incelemesi)
CREATE OR REPLACE FUNCTION public.join_family(p_code text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  uid uuid := auth.uid();
  inv public.invite_codes%rowtype;
  old_fid uuid;
  ad text;
  t json;
begin
  if uid is null or not exists (select 1 from public.profiles where id = uid) then
    raise exception 'Önce giriş yapmalısın' using errcode = '42501';
  end if;
  t := public.code_throttled();
  if t is not null then return t; end if;

  select * into inv from public.invite_codes
    where code = upper(trim(p_code)) and kind = 'parent'
    for update;
  if not found then return public.code_rejected('not_found'); end if;
  if public.code_problem(inv.used_at, inv.expires_at) is not null then
    return public.code_rejected(public.code_problem(inv.used_at, inv.expires_at));
  end if;

  select family_id, nullif(btrim(nickname), '') into old_fid, ad from public.profiles where id = uid for update;
  perform 1 from public.families where id = old_fid for update;   -- son kalan ebeveyn denetimi sırayla yapılır
  if old_fid = inv.family_id then
    raise exception 'Zaten bu ailedesin';
  end if;
  if old_fid is not null
     and not exists (select 1 from public.profiles where family_id = old_fid and id <> uid)
     and (exists (select 1 from public.children where family_id = old_fid)
          or exists (select 1 from public.tasks where family_id = old_fid)) then
    raise exception 'Kendi hesabında kayıtlı çocuk ya da rutin var; katılırsan silinir. Önce onları sil ya da başka bir e-postayla katıl.';
  end if;

  update public.profiles set family_id = inv.family_id, invited_by = inv.created_by where id = uid;
  update public.invite_codes set used_at = now(), used_by = uid where code = inv.code;
  -- Kişisel kayıtlar kişiyle gider (family_leave ile aynı dört tablo): eski aile aşağıda silinince ders, taş ve tanışma yanıtları kaybolmasın
  update public.parent_lesson_progress set family_id = inv.family_id, assignment_id = null where user_id = uid and family_id = old_fid;
  update public.parent_lesson_practice set family_id = inv.family_id where user_id = uid and family_id = old_fid;
  update public.parent_stone_ledger set family_id = inv.family_id where user_id = uid and family_id = old_fid;
  update public.intake_answers set family_id = inv.family_id where user_id = uid and family_id = old_fid and child_id is null;
  if old_fid is not null then
    if exists (select 1 from public.profiles where family_id = old_fid) then
      perform public.family_left_behind(old_fid, uid, ad);   -- öteki ebeveyn kaldı: ayrılmayla aynı (açık kodlar kapanır, kuruculuk geçer, haber gider)
    else
      delete from public.families where id = old_fid;
    end if;
  end if;
  return json_build_object('family_id', inv.family_id);
end $function$;
revoke execute on function public.join_family(text) from public, anon;
grant execute on function public.join_family(text) to authenticated;

-- ---------------------------------------------------------------- hesap silme: aynı aile kilidi
-- Bir ebeveyn ayrılırken öteki hesabını silerse (ya da ikisi birden silerse) çocuklar ebeveynsiz kalıyordu: iki işlem de ötekini "hâlâ ailede" görür.
-- Önceki tanım: migrations/20261105090000_workspaces.sql; yalnız kilit satırı eklendi.
create or replace function public.account_delete_of(p_uid uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  fid uuid;
  r record;
  heir uuid;
  sole uuid[] := '{}';
begin
  select family_id into fid from public.profiles where id = p_uid;
  perform 1 from public.families where id = fid for update;   -- aileden ayrılma ya da öteki ebeveynin silmesiyle aynı anda çalışmasın
  -- Aynı klinikteki iki uzman aynı anda silinirse klinik sahipsiz kalmasın (20261228100000_family_actions_safe.sql ile aynı satır)
  perform 1 from public.clinics c where c.id in (select x.clinic_id from public.clinic_members x where x.clinician_id = p_uid and x.status = 'active') order by c.id for update;
  if fid is not null and not exists (select 1 from public.profiles where family_id = fid and id <> p_uid) then
    delete from public.families where id = fid;
  end if;
  if exists (select 1 from public.clinicians where id = p_uid) then
    for r in select x.clinic_id, x.role from public.clinic_members x where x.clinician_id = p_uid and x.status = 'active' loop
      select y.clinician_id into heir from public.clinic_members y
       where y.clinic_id = r.clinic_id and y.status = 'active' and y.clinician_id <> p_uid
       order by (y.role <> 'owner'), y.joined_at limit 1;
      if heir is null then
        sole := sole || r.clinic_id;
      elsif r.role = 'owner' then
        update public.clinic_members set role = 'owner' where clinic_id = r.clinic_id and clinician_id = heir;
        update public.clinicians set role = 'owner' where id = heir and clinic_id = r.clinic_id;
        update public.clinic_links set clinician_id = heir where clinic_id = r.clinic_id and clinician_id = p_uid;
      else
        update public.clinic_links set clinician_id = null where clinic_id = r.clinic_id and clinician_id = p_uid;
      end if;
    end loop;
    -- kimsenin varsayılan alanı silinecek alanda kalmasın (başka uzmanın satırı silinmesin)
    update public.clinicians m set clinic_id = public.clinician_personal_workspace_for(m.id), role = 'owner'
     where m.id <> p_uid and m.clinic_id = any (sole);
    delete from public.clinics where id = any (sole) or personal_of = p_uid;
  end if;
  delete from auth.users where id = p_uid;
end $$;
revoke execute on function public.account_delete_of(uuid) from public, anon, authenticated;

-- Uygulama hata kaydının ekran listesi: Leikki'nin iki yeni ekranı (LeaveFamily, Security)
-- Önceki tanım: migrations/20261225160000_app_errors.sql; başka değişiklik yok
create or replace function public.app_error_screens(p_app text)
returns text[] language sql immutable set search_path = '' as $$
  select case p_app
    when 'parent' then array['Abc', 'Aile', 'Ben', 'CarePlan', 'Chat', 'Clinician', 'CreateTask', 'DeleteAccount', 'DeviceSetup', 'ExpertAsk',
      'ExpertCode', 'FinishSignUp', 'Forgot', 'Gelisim', 'GiftShop', 'GuestPass', 'Incident', 'Intake', 'Invite', 'Kvkk', 'LeaveFamily', 'LegalDocs', 'LegalText',
      'LegalUpdate', 'Lesson', 'Login', 'Maceralar', 'NotificationSettings', 'Notifications', 'PasswordChange', 'Report', 'Review', 'Rewards',
      'Routine', 'RoutineChart', 'Security', 'Setup', 'SignUp', 'Stones', 'Tabs', 'TaskDetails', 'Training', 'TrainingPlayer', 'TrainingTask', 'TrainingTodo',
      'Uzmanim', 'Welcome']
    when 'clinic' then array['auth', 'onboarding', 'clients', 'calendar', 'library', 'settings', 'membership', 'sample', 'notifications', 'invite',
      'verification', 'client_training', 'client_behaviors', 'client_summary', 'client_routine', 'client_goals', 'client_sessions', 'client_notes',
      'client_suggestions', 'client_report', 'client_details']
    else array[]::text[] end
$$;
revoke execute on function public.app_error_screens(text) from public, anon, authenticated;

notify pgrst, 'reload schema';

select to_regprocedure('public.family_leave()') is not null as hazir;


-- Kod üretme ile ayrılma aynı anda: gövde 20261022100000_codes_15min.sql ile aynı, yalnız aile kilidi ve yeniden denetim eklendi
CREATE OR REPLACE FUNCTION public.create_invite_code(p_kind text DEFAULT 'parent'::text, p_child_id uuid DEFAULT NULL::uuid) RETURNS TABLE(code text, expires_at timestamp with time zone)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
#variable_conflict use_column
declare
  fid uuid := public.my_family_id();
  new_code text;
  exp timestamptz := now() + interval '15 minutes';
begin
  if fid is null then
    raise exception 'Önce giriş yapmalısın' using errcode = '42501';
  end if;
  -- Aynı anda aileden ayrılıyorsa ayrılmanın bitmesi beklenir; kapatma adımından sonra eski aileye açık kod yazılmaz
  perform 1 from public.families where id = fid for share;
  if public.my_family_id() is distinct from fid then raise exception 'Ailen değişti, sayfayı yenile' using errcode = '42501'; end if;
  if p_kind not in ('parent', 'child') then
    raise exception 'Geçersiz kod türü';
  end if;
  if p_kind = 'child' then
    if p_child_id is null or not exists (
      select 1 from public.children c where c.id = p_child_id and c.family_id = fid
    ) then
      raise exception 'Çocuk bulunamadı';
    end if;
    -- Aynı çocuğun kullanılmamış eski kodlarının süresi biter (kullanılırsa "süresi doldu" denir)
    update public.invite_codes i set expires_at = now()
      where i.child_id = p_child_id and i.used_at is null and i.expires_at > now();
  else
    p_child_id := null;
  end if;
  delete from public.invite_codes i
    where i.family_id = fid and i.used_at is null and i.expires_at < now() - interval '1 day';
  loop
    new_code := public.random_code();
    exit when not exists (select 1 from public.invite_codes ic where ic.code = new_code)
          and not exists (select 1 from public.clinic_invites ci where ci.code = new_code);
  end loop;
  insert into public.invite_codes (code, family_id, kind, child_id, created_by, expires_at)
  values (new_code, fid, p_kind, p_child_id, auth.uid(), exp);
  return query select new_code, exp;
end $$;

-- Veri dökümü: ayrılan ebeveynin dosyasında eski ailenin kaydı olmaz (sozlesme/aileden-ayrilma.md). Gövde canlıdakiyle aynı;
-- kişiye göre süzülen ebeveyn rutini, eğitim, davranış olayı ve destek düzeltmesi artık bulunduğu aileyle de süzülür.
CREATE OR REPLACE FUNCTION public.data_export_of(p_user uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $_$
declare
  u record;
  fam uuid;
  kids uuid[];
  cl record;
  out jsonb;
  v_sec jsonb;
  v_n bigint;
begin
  select id, email, created_at, last_sign_in_at, email_confirmed_at, is_anonymous into u from auth.users where id = p_user;
  if not found or u.is_anonymous then raise exception 'Hesap bulunamadı'; end if;

  out := jsonb_build_object(
    'bicim', 'veri-disa-aktarma-v1',
    'olusturulma', now(),
    'aciklama', 'Hesabına ve velisi olduğun çocuklara ait kayıtların dökümüdür. Diğer ebeveynin yazdıkları ayıklanmış, '
             || 'yalnız sayıları yazılmıştır. Fotoğraf ve ses dosyaları "dosyalar" listesindedir. Sorular için KVKK başvuru '
             || 'yolunu kullanabilirsin.',
    'hesap', jsonb_build_object('id', u.id, 'eposta', u.email, 'kayit', u.created_at,
                                'eposta_dogrulama', u.email_confirmed_at, 'son_giris', u.last_sign_in_at));

  -- Ebeveyn: profil, aile, çocuklar ve aile kayıtları
  select family_id into fam from public.profiles where id = p_user;
  if fam is not null then
    select coalesce(array_agg(id), '{}') into kids from public.children where family_id = fam;
    out := out || jsonb_build_object(
      'profil', (select to_jsonb(p) - 'family_id' from public.profiles p where p.id = p_user),
      'aile', (select jsonb_build_object('id', f.id, 'ad', f.name, 'olusturulma', f.created_at, 'deneme_baslangici', f.trial_started_at,
                                         'diger_ebeveyn_sayisi', (select count(*) from public.profiles x where x.family_id = fam and x.id <> p_user))
                 from public.families f where f.id = fam),
      'abonelik', (select to_jsonb(s) - 'family_id' - 'store_transaction_id' from public.family_subscriptions s where s.family_id = fam),
      'cocuklar', coalesce((select jsonb_agg(to_jsonb(c) - 'family_id' - 'user_id' || jsonb_build_object('oyun_cihazi_bagli', c.user_id is not null)
                                             order by c.created_at) from public.children c where c.family_id = fam), '[]'),
      'gorevler', coalesce((select jsonb_agg(to_jsonb(t) - 'family_id'
                                             || jsonb_build_object('atamalar', coalesce((select jsonb_agg(to_jsonb(a) - 'family_id' - 'task_id')
                                                                                          from public.task_assignments a where a.task_id = t.id), '[]'))
                                             order by t.created_at) from public.tasks t where t.family_id = fam), '[]'),
      'tamamlamalar', coalesce((select jsonb_agg(case when c.reviewed_by is not null and c.reviewed_by <> p_user
                                                      then to_jsonb(c) - 'family_id' - 'parent_note' - 'decline_reason'
                                                      else to_jsonb(c) - 'family_id' end order by c.date, c.created_at)
                                  from public.completions c where c.family_id = fam), '[]'),
      'oduller', coalesce((select jsonb_agg(to_jsonb(r) - 'family_id' order by r.created_at) from public.rewards r where r.family_id = fam), '[]'),
      'odul_istekleri', coalesce((select jsonb_agg(to_jsonb(r) - 'family_id' order by r.created_at) from public.reward_requests r where r.family_id = fam), '[]'),
      'coin_defteri', coalesce((select jsonb_agg(to_jsonb(l) - 'family_id' order by l.created_at) from public.coin_ledger l where l.family_id = fam), '[]'),
      'gunes_tasi_defteri', coalesce((select jsonb_agg(case when l.created_by is not null and l.created_by <> p_user
                                                            then to_jsonb(l) - 'family_id' - 'note' else to_jsonb(l) - 'family_id' end
                                                       order by l.created_at) from public.sun_stone_ledger l where l.family_id = fam), '[]'),
      'haftalik_hedefler', coalesce((select jsonb_agg(to_jsonb(w) - 'family_id' order by w.week_start) from public.weekly_goal_claims w where w.family_id = fam), '[]'),
      'oyun_kayitlari', coalesce((select jsonb_agg(jsonb_build_object('child_id', g.child_id, 'guncelleme', g.updated_at, 'veri', g.data))
                                    from public.game_saves g where g.family_id = fam), '[]'),
      'mesajlar', coalesce((select jsonb_agg(to_jsonb(m) - 'family_id' order by m.created_at) from public.messages m
                             where m.family_id = fam and (m.sender = 'child' or m.sender_id = p_user)), '[]'),
      'davranis_kayitlari', coalesce((select jsonb_agg(to_jsonb(e) - 'family_id' order by e.occurred_at) from public.abc_events e
                                       where e.family_id = fam and (e.created_by is null or e.created_by = p_user)), '[]'),
      'ev_programi_kayitlari', coalesce((select jsonb_agg(to_jsonb(l) - 'family_id' order by l.day) from public.care_module_logs l
                                          where l.family_id = fam and (l.created_by is null or l.created_by = p_user)), '[]'),
      'uzman_paylasimlari', coalesce((select jsonb_agg(jsonb_build_object('child_id', k.child_id, 'klinik', cl2.name, 'durum', k.status,
                                                                         'riza_surumu', k.consent_version, 'riza_zamani', k.consent_at,
                                                                         'geri_alinma', k.revoked_at, 'olusturulma', k.created_at) order by k.created_at)
                                         from public.clinic_links k left join public.clinics cl2 on cl2.id = k.clinic_id
                                        where k.family_id = fam), '[]'),
      'ayiklanan', jsonb_build_object(
        'diger_ebeveynin_mesajlari', (select count(*) from public.messages m where m.family_id = fam and m.sender <> 'child' and m.sender_id is distinct from p_user),
        'diger_ebeveynin_davranis_kayitlari', (select count(*) from public.abc_events e where e.family_id = fam and e.created_by is not null and e.created_by <> p_user),
        'diger_ebeveynin_ev_programi_kayitlari', (select count(*) from public.care_module_logs l where l.family_id = fam and l.created_by is not null and l.created_by <> p_user),
        'diger_ebeveynin_tanisma_yanitlari', (select count(*) from public.intake_answers a where a.family_id = fam and a.user_id <> p_user),
        'diger_ebeveynin_hediye_notlari', (select count(*) from public.child_gifts g where g.family_id = fam and g.from_user is distinct from p_user
                                                                                    and (g.note <> '' or g.from_name <> ''))),
      'dosyalar', coalesce((select jsonb_agg(x order by x ->> 'yol') from (
          select jsonb_build_object('kova', 'mail', 'yol', m.media_path, 'tur', m.kind, 'kaynak', 'mesaj') x
            from public.messages m where m.family_id = fam and m.media_path is not null and (m.sender = 'child' or m.sender_id = p_user)
          union all
          select jsonb_build_object('kova', 'abc', 'yol', e.audio_path, 'tur', 'audio', 'kaynak', 'davranis_kaydi')
            from public.abc_events e where e.family_id = fam and e.audio_path is not null and (e.created_by is null or e.created_by = p_user)) s), '[]'));

    -- Ebeveynin kendi kayıtları ve ailenin öteki tabloları (9 Kasım 2026)
    out := out || jsonb_build_object(
      'tanisma_yanitlari', coalesce((select jsonb_agg(to_jsonb(a) - 'family_id' - 'user_id' order by a.created_at, a.question_key)
                                       from public.intake_answers a where a.family_id = fam and a.user_id = p_user), '[]'),
      'ebeveyn_gorevleri', coalesce((select jsonb_agg(to_jsonb(a) - 'family_id' - 'user_id' order by a.created_at)
                                       from public.parent_assignments a where a.user_id = p_user and a.family_id = fam), '[]'),
      'ebeveyn_tamamlamalari', coalesce((select jsonb_agg(to_jsonb(c) - 'family_id' - 'user_id' order by c.date, c.done_at)
                                           from public.parent_completions c where c.user_id = p_user and c.family_id = fam), '[]'),
      'ebeveyn_tasi_defteri', coalesce((select jsonb_agg(to_jsonb(l) - 'family_id' - 'user_id' order by l.created_at, l.id)
                                          from public.parent_stone_ledger l where l.user_id = p_user), '[]'),
      'ebeveyn_dersleri', jsonb_build_object(
        'dersler', coalesce((select jsonb_agg(to_jsonb(p) - 'family_id' - 'user_id' || jsonb_build_object('baslik', l.title) order by p.started_at)
                               from public.parent_lesson_progress p left join public.parent_lessons l on l.key = p.lesson_key
                              where p.user_id = p_user), '[]'),
        'uygulama_gunleri', coalesce((select jsonb_agg(to_jsonb(p) - 'family_id' - 'user_id' order by p.day, p.lesson_key)
                                        from public.parent_lesson_practice p where p.user_id = p_user), '[]')),
      'hediyeler', coalesce((select jsonb_agg(case when g.from_user is distinct from p_user
                                                   then to_jsonb(g) - 'family_id' - 'note' - 'from_name' || jsonb_build_object('gonderen', 'diğer ebeveyn')
                                                   else to_jsonb(g) - 'family_id' end order by g.created_at)
                               from public.child_gifts g where g.family_id = fam), '[]'),
      'haftalik_hedef_ayarlari', coalesce((select jsonb_agg(to_jsonb(s) - 'family_id' order by s.child_id)
                                             from public.child_goal_settings s where s.family_id = fam), '[]'),
      'gorev_hatirlatmalari', coalesce((select jsonb_agg(to_jsonb(b) - 'family_id' order by b.date, b.offered_at)
                                          from public.task_boosts b where b.family_id = fam), '[]'),
      'kayitli_sablonlar', coalesce((select jsonb_agg(to_jsonb(t) - 'family_id' order by t.created_at)
                                       from public.saved_templates t where t.family_id = fam), '[]'),
      'misafir_gecisleri', coalesce((select jsonb_agg(to_jsonb(g) - 'family_id' - 'redeemed_family'
                                                      || jsonb_build_object('kullanildi', g.redeemed_at is not null) order by g.created_at)
                                       from public.guest_passes g where g.family_id = fam), '[]'),
      'kullanilan_misafir_gecisi', coalesce((select jsonb_agg(jsonb_build_object('kod', g.code, 'kullanilma', g.redeemed_at) order by g.redeemed_at)
                                               from public.guest_passes g where g.redeemed_family = fam), '[]'),
      'davet_odulleri', coalesce((select jsonb_agg(to_jsonb(r) - 'family_id' order by r.created_at)
                                    from public.referral_rewards r where r.family_id = fam), '[]'));

    -- Ebeveyn eğitimi (20261110100000_parent_trainings.sql uygulanınca): yalnız kendi tamamladığı modüller, uygulama
    -- kayıtları ve yapılacaklar; her birinde eğitimin adı (egitim), uygulama kaydında görevin adı (uygulama), paylaşım kaydı
    -- silinip eğitim ailede kaldıysa ailede_kalan = true (20261120200000_family_keeps_records.sql). Eğitimin öteki alanları,
    -- uygulama görevlerinin tanımı ve uzmanın gözlem verisi kliniğin kaydıdır.
    if to_regclass('public.parent_training_modules') is not null and to_regclass('public.parent_training_logs') is not null
       and to_regclass('public.parent_training_todos') is not null and to_regclass('public.parent_trainings') is not null
       and to_regclass('public.parent_training_tasks') is not null then
      execute $q$select jsonb_build_object(
          'moduller', coalesce((select jsonb_agg(to_jsonb(m) - 'completed_by'
                                                 || jsonb_build_object('egitim', t.title, 'ailede_kalan', t.link_id is null)
                                                 order by m.completed_at, m.id)
                                  from public.parent_training_modules m join public.parent_trainings t on t.id = m.training_id
                                 where m.completed_by = $1 and t.family_id = $2), '[]'),
          'uygulama_kayitlari', coalesce((select jsonb_agg(to_jsonb(l) - 'family_id' - 'created_by'
                                                           || jsonb_build_object('egitim', t.title, 'uygulama', k.title, 'ailede_kalan', t.link_id is null)
                                                           order by l.day, l.created_at)
                                            from public.parent_training_logs l join public.parent_trainings t on t.id = l.training_id
                                            join public.parent_training_tasks k on k.id = l.task_id
                                           where l.created_by = $1 and t.family_id = $2), '[]'),
          'yapilacaklar', coalesce((select jsonb_agg(to_jsonb(d) - 'done_by'
                                                     || jsonb_build_object('egitim', t.title, 'ailede_kalan', t.link_id is null)
                                                     order by d.done_at, d.id)
                                      from public.parent_training_todos d join public.parent_trainings t on t.id = d.training_id
                                     where d.done_by = $1 and t.family_id = $2), '[]'))$q$
        into v_sec using p_user, fam;
      out := out || jsonb_build_object('ebeveyn_egitimi', v_sec);
    end if;

    -- Davranış olayları (20261110110000_target_behaviors.sql uygulanınca): yalnız kendi bildirdikleri; öteki ebeveyninkiler
    -- sayı. Hedef davranışın tanımı kliniğin kaydıdır; adı olayda behavior_title, paylaşım kaydı silindiyse link_id boş.
    if to_regclass('public.behavior_incidents') is not null then
      execute $q$select coalesce((select jsonb_agg(to_jsonb(i) - 'family_id' - 'reporter_id' order by i.occurred_at, i.created_at)
                                    from public.behavior_incidents i where i.reporter_id = $1 and i.family_id = $2), '[]'),
                        (select count(*) from public.behavior_incidents i where i.family_id = $2 and i.reporter_id <> $1)$q$
        into v_sec, v_n using p_user, fam;
      out := out || jsonb_build_object('davranis_olaylari', v_sec)
                 || jsonb_build_object('ayiklanan', (out -> 'ayiklanan') || jsonb_build_object('diger_ebeveynin_davranis_olaylari', v_n));
    end if;
    -- Tamamlama iz kaydı (20261130100000_completion_events.sql uygulanınca): ailenin çocuklarının adım durum değişimleri
    if to_regclass('public.completion_events') is not null then
      execute $q$select coalesce((select jsonb_agg(to_jsonb(e) - 'family_id' order by e.id)
                                    from public.completion_events e where e.family_id = $1), '[]')$q$
        into v_sec using fam;
      out := out || jsonb_build_object('adim_gecmisi', v_sec);
    end if;
    -- "Bugün olmadı" günleri (20261202110000_report_phase2.sql): ailenin işaretlediği, hedef davranışın olmadığı günler
    if to_regclass('public.behavior_none_days') is not null then
      execute $q$select coalesce((select jsonb_agg(jsonb_build_object('child_id', n.child_id, 'behavior_id', n.behavior_id,
                                    'behavior_title', n.behavior_title, 'day', n.day, 'created_at', n.created_at) order by n.day, n.id)
                                    from public.behavior_none_days n where n.family_id = $1), '[]')$q$
        into v_sec using fam;
      out := out || jsonb_build_object('davranis_olmayan_gunler', v_sec);
    end if;
  end if;

  -- Uzmanın aileye gönderdikleri ve ailenin ayarları (22 Aralık 2026). Uzmanın taslağı ('draft') aileye gönderilmemiştir, girmez.
  if fam is not null then
    out := out || jsonb_build_object(
      'uzman_onerileri', coalesce((select jsonb_agg(to_jsonb(s) - 'clinic_id' - 'created_by' - 'decided_by' order by s.created_at)
                                     from public.clinic_task_suggestions s join public.clinic_links k on k.id = s.link_id
                                    where k.family_id = fam and s.status <> 'draft'), '[]'),
      'uzman_raporlari', coalesce((select jsonb_agg(to_jsonb(r) - 'family_id' - 'clinic_id' - 'sent_by' order by r.created_at)
                                     from public.clinic_shared_reports r where r.family_id = fam), '[]'),
      'seans_saat_onerileri', coalesce((select jsonb_agg(to_jsonb(q) - 'family_id' - 'clinic_id' - 'created_by' - 'answered_by'
                                                         || jsonb_build_object('ben_yanitladim', q.answered_by is not distinct from p_user) order by q.created_at)
                                          from public.clinic_session_requests q where q.family_id = fam), '[]'),
      'cocuk_bildirim_ayarlari', coalesce((select jsonb_agg(to_jsonb(s) - 'family_id' - 'updated_by' order by s.child_id)
                                             from public.child_push_settings s where s.family_id = fam), '[]'),
      'bildirim_tercihleri', coalesce((select jsonb_agg(to_jsonb(s) - 'user_id') from public.parent_notification_prefs s where s.user_id = p_user), '[]'),
      'uzmanin_verdigi_dersler', coalesce((select jsonb_agg(to_jsonb(a) - 'family_id' - 'clinic_id' - 'assigned_by')
                                             from public.parent_lesson_assignments a where a.link_id in (select id from public.clinic_links where family_id = fam)), '[]'));
  end if;

  -- Uzman: kendi hesabı, kliniği, belge incelemesi, anket (danışan kayıtları kliniğin kaydıdır, ayrı dışa aktarılır)
  select c.*, k.name as clinic_name, k.plan as clinic_plan, k.created_by as clinic_owner into cl
    from public.clinicians c left join public.clinics k on k.id = c.clinic_id where c.id = p_user;
  if found then
    out := out || jsonb_build_object(
      'uzman', jsonb_build_object('ad', cl.name, 'unvan', cl.title, 'rol', cl.role, 'kayit', cl.created_at,
                                  'dogrulanan_meslek', cl.verified_profession, 'dogrulama', cl.verified_at,
                                  'klinik', jsonb_build_object('id', cl.clinic_id, 'ad', cl.clinic_name, 'plan', cl.clinic_plan,
                                                               'sahibi_benim', cl.clinic_owner = p_user)),
      'klinik_uyeligi', case when cl.clinic_owner = p_user then
                          coalesce((select jsonb_agg(jsonb_build_object('plan', b.plan_id, 'durum', b.status, 'bitis', b.period_end,
                                                                        'kaynak', b.source, 'olusturulma', b.created_at) order by b.created_at)
                                      from public.billing_subscriptions b where b.clinic_id = cl.clinic_id), '[]') end,
      'belge_incelemeleri', coalesce((select jsonb_agg(to_jsonb(v) - 'clinician_id' - 'file_path' - 'decided_by' order by v.created_at)
                                        from public.clinician_verifications v where v.clinician_id = p_user), '[]'),
      'karsilama_anketi', (select to_jsonb(s) - 'clinician_id' from public.clinician_surveys s where s.clinician_id = p_user),
      'danisan_kayitlari_notu', 'Ailelerle ilgili notlar, hedefler ve takip planı uzmanın kendi mesleki kaydıdır ve bu dosyaya girmez; rapor ve CSV Leikki Uzman''dan indirilir.');
  end if;

  -- Herkes: bildirimler, otomatik hatırlatma kaydı, yasal onaylar, KVKK başvuruları, kullanım özeti, cihazlar, ekip işlemleri
  out := out || jsonb_build_object(
    'bildirimler', coalesce((select jsonb_agg(jsonb_build_object('uygulama', n.app, 'tur', n.kind, 'baslik', n.title, 'metin', n.body,
                                                                 'zaman', n.created_at, 'okunma', n.read_at) order by n.created_at)
                               from public.notifications n where n.user_id = p_user), '[]'),
    'hatirlatmalar', coalesce((select jsonb_agg(jsonb_build_object('uygulama', l.product, 'kural', l.rule_key, 'sonuc', l.result,
                                                                  'zaman', l.at, 'acilma', l.opened_at, 'hedefe_gecis', l.converted_at) order by l.at)
                                 from public.nudge_log l where l.user_id = p_user), '[]'),
    'yasal_onaylar', coalesce((select jsonb_agg(jsonb_build_object('metin', a.doc_key, 'surum', a.version, 'uygulama', a.app, 'zaman', a.accepted_at)
                                                order by a.accepted_at) from public.legal_acceptances a where a.user_id = p_user), '[]'),
    'tanitim_izinleri', coalesce((select jsonb_agg(jsonb_build_object('uygulama', m.app, 'kanal', m.channel, 'izin', m.granted, 'eposta', m.email,
                                                                      'metin_surumu', m.text_version, 'metin', t.title || ': ' || t.body,
                                                                      'yer', m.source, 'platform', m.platform, 'zaman', m.created_at) order by m.id)
                                    from public.marketing_consents m
                                    join public.marketing_consent_texts t on t.app = m.app and t.version = m.text_version
                                   where m.user_id = p_user), '[]'),
    'tanisma_izinleri', coalesce((select jsonb_agg(jsonb_build_object('cocuk', c.child_id, 'izin', c.granted, 'metin_surumu', c.text_version,
                                                                      'platform', c.platform, 'zaman', c.created_at) order by c.id)
                                    from public.intake_consents c where c.user_id = p_user), '[]'),
    'kvkk_basvurulari', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'tur', r.kind, 'kanal', r.channel, 'ayrinti', r.detail,
                                                                      'durum', r.status, 'alinis', r.received_at, 'son_gun', r.due_at,
                                                                      'yanit', r.answered_at) order by r.received_at)
                                    from public.kvkk_requests r where r.user_id = p_user), '[]'),
    'kullanim', jsonb_build_object(
      'uygulamalar', coalesce((select jsonb_agg(to_jsonb(a) - 'user_id') from public.user_activity a where a.user_id = p_user), '[]'),
      'olaylar', coalesce((select jsonb_agg(jsonb_build_object('uygulama', e.app, 'olay', e.event, 'sayi', e.n, 'ilk', e.first_at, 'son', e.last_at)
                                            order by e.app, e.event)
                             from (select app, event, count(*) n, min(occurred_at) first_at, max(occurred_at) last_at
                                     from public.app_events where user_id = p_user group by app, event) e), '[]'),
      'acilis_gunleri', coalesce((select jsonb_agg(jsonb_build_object('uygulama', d.app, 'gun', d.day) order by d.day, d.app)
                                    from public.activity_days d where d.user_id = p_user), '[]'),
      'aciklama', 'Uygulama açma günleri ve ekran/özellik olay adları; içerik yok. Satır satır döküm KVKK başvurusuyla istenebilir.'),
    'cihazlar', coalesce((select jsonb_agg(jsonb_build_object('uygulama', t.app, 'platform', t.platform, 'guncelleme', t.updated_at))
                            from public.push_tokens t where t.user_id = p_user), '[]'),
    'ozel_ayarlar', coalesce((select jsonb_agg(jsonb_build_object('anahtar', f.key, 'acik', f.enabled, 'bitis', f.expires_at))
                                from public.user_flags f where f.user_id = p_user), '[]'),
    'ekip_islemleri', coalesce((select jsonb_agg(jsonb_build_object('islem', a.action, 'zaman', a.at) order by a.at)
                                  from public.admin_audit a where a.target_type = 'user' and a.target_id = p_user::text), '[]'));
  -- destek ekibinin görüntülemeleri ve yazılı istekle yaptığı düzeltmeler
  out := out || jsonb_build_object('destek_duzeltmeleri', jsonb_build_object(
    'goruntulemeler', coalesce((select jsonb_agg(jsonb_build_object('talep', s.request_ref, 'zaman', s.opened_at) order by s.opened_at)
                                  from public.support_access s where s.family_id = fam), '[]'),
    'duzeltmeler', coalesce((select jsonb_agg(jsonb_build_object('talep', e.request_ref, 'kayit', e.entity, 'alan', e.field, 'eski', e.old_value, 'yeni', e.new_value,
                                                                'zaman', e.edited_at) order by e.id) from public.support_edits e where e.parent_id = p_user and e.family_id = fam), '[]'),
    'diger_ebeveynin_istegiyle', (select count(*) from public.support_edits e where e.family_id = fam and e.parent_id <> p_user)));
  -- uzmanın desteğe verdiği süreli izinler
  out := out || jsonb_build_object('destek_izinleri', coalesce((select jsonb_agg(jsonb_build_object('talep', g.request_ref, 'tur', g.kind, 'duzeltme', g.can_edit,
      'verildi', g.granted_at, 'bitis', g.expires_at, 'geri_alindi', g.revoked_at, 'acildi', g.viewed_at,
      'duzeltmeler', (select count(*) from public.clinic_support_edits e where e.grant_id = g.id)) order by g.granted_at)
    from public.clinic_support_grants g where g.clinician_id = p_user), '[]'));
  -- destek önerilerini kapatma
  out := out || jsonb_build_object('destek_onerileri_kapali', (select o.created_at from public.support_suggestion_optouts o where o.user_id = p_user));
  return out;
end $_$;

-- ==== 17/22 20261228181000_admin_support_safe.sql ====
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

-- ==== 18/22 20261228190000_clinic_kept_records.sql ====
-- =====================================================================
-- Aile ya da çocuk silinince uzmanın kendi kayıtları 30 gün salt okunur (ÖNERİ, 28 Aralık 2026). Tekrar çalıştırılabilir.
--   Karar: Oguz, 28 Aralık 2026 (yasal son rapor Karar 5, "Ok"). 20 Kasım B.8'in ("aile silinince uzman kayıtları da hemen
--   silinir") yerine geçer. Metinler: hukuk 01 §13, 10 §7, 12, 22 Kısaca ve 6.4-b, 23 13.2-c, 42 satır 9, 50.
--   - Aile verisine erişim eskisi gibi hemen biter: bağ (clinic_links) ve ona bağlı her şey silinir.
--   - Bağ silinmeden hemen önce uzmanın KENDİ kayıtlarının bir kopyası clinic_kept_records'a alınır: notlar, hedefler (haftalık
--     değerlendirmeleriyle) ve seans kayıtları (gözlem, çalışılan, sonraki adım). Aileye ait hiçbir şey kopyalanmaz: ebeveyn adı,
--     e-posta, davranış olayları, rutinler, aileye giden metinler, ailenin yanıtları, ses ve fotoğraf.
--   - Çocuk kopyada yalnız uzmanın gördüğü adla durur, yanında uzmanın kendi etiketi (clinic_link_labels): uzman kaydı kendi
--     arşiviyle eşleştirsin. Soyadı, doğum tarihi, fotoğraf yok.
--   - Kopya 30 gün yalnız o bağı görebilen uzmanlara (sorumlu uzman, erişim verilenler) ve klinik sahibine salt okunur açıktır.
--     Uzmana uygulamada ve e-postayla haber verilir: hemen ve bitime 3 gün kala. Süre dolunca kopya silinir.
--   - Klinik silinirse (uzman hesabını silerse) kopya da silinir. Ebeveyn paylaşımı geri alınca bağ silinmez; bu dosya o
--     yolu değiştirmez.
--   - Silme hiçbir koşulda durmaz: kopya alınamazsa uyarı yazılır, silme sürer.
--   Yedekten dönüş (yerel/yedekten-donme.md, silinenler listesi deleted_ledger):
--   - Aynı bağ için ikinci kopya açılmaz (link_id tek).
--   - deleted_replay silmeden önce set_config('leikki.kept_deleted_at', <özgün silme saati>, true) verirse süre o saatten
--     sayılır; 30 günü geçmişse kopya açılmaz. Ayar yoksa süre dönüşte yeniden silindiği andan başlar.
--   - Yedekten gelen, süresi dolmuş kopyaları ilk zamanlı iş siler (süre keep_until'e göre, oluşturma saatine göre değil).
-- Ekranlar: Leikki Uzman clinic_kept_list / clinic_kept_record (sozlesme/akislar.md 37). E-posta: functions/kept-notice.
-- Önkoşul: notifications, retention_job_log, finite_time_guard_attach. Test: test_clinic_kept.sql.
-- =====================================================================

-- ---------------------------------------------------------------- 1. tablolar (istemciye kapalı; okuma yalnız işlevlerle)
create table if not exists public.clinic_kept_records (
  id              uuid primary key default gen_random_uuid(),
  clinic_id       uuid not null references public.clinics (id) on delete cascade,
  link_id         uuid not null unique,                    -- silinen bağ (yabancı anahtar yok: bağ artık yok)
  reason          text not null check (reason in ('family_deleted', 'child_deleted')),
  child_label     text not null default '' check (char_length(child_label) <= 60),   -- çocuğun uzmanın gördüğü adı
  link_label      text not null default '' check (char_length(link_label) <= 60),    -- uzmanın kendi etiketi
  viewers         uuid[] not null default '{}',             -- bağı görebilen uzmanlar; klinik sahibi her zaman görür
  deleted_at      timestamptz not null default now(),
  keep_until      timestamptz not null,
  notes           jsonb not null default '[]',
  goals           jsonb not null default '[]',
  sessions        jsonb not null default '[]',
  first_notice_at timestamptz,                              -- uygulama içi ilk bildirim yazıldı
  last_notice_at  timestamptz,                              -- bitime 3 gün kala bildirim yazıldı (ya da ilk bildirim zaten bu aralıktaydı)
  constraint clinic_kept_records_window check (keep_until > deleted_at and keep_until <= deleted_at + interval '30 days')
);
create index if not exists clinic_kept_records_clinic_idx on public.clinic_kept_records (clinic_id, keep_until);
create index if not exists clinic_kept_records_until_idx on public.clinic_kept_records (keep_until);
alter table public.clinic_kept_records enable row level security;
revoke all on public.clinic_kept_records from public, anon, authenticated;

-- E-posta kuyruğu: her alıcıya her aşamada bir e-posta (renewal_notices ile aynı sahiplenme yolu)
create table if not exists public.clinic_kept_notices (
  kept_id    uuid not null references public.clinic_kept_records (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  stage      text not null check (stage in ('first', 'last')),
  notice_id  uuid not null default gen_random_uuid() unique,   -- Resend aynı anahtarı 24 saat tanır
  created_at timestamptz not null default now(),
  claimed_at timestamptz,
  tried_at   timestamptz,
  sent_at    timestamptz,
  primary key (kept_id, user_id, stage)
);
create index if not exists clinic_kept_notices_open_idx on public.clinic_kept_notices (created_at) where sent_at is null;
alter table public.clinic_kept_notices enable row level security;
revoke all on public.clinic_kept_notices from public, anon, authenticated;

-- ---------------------------------------------------------------- 2. kopya
-- Bağın uzman kayıtlarını kopyalar. Çağıran: bağ ve çocuk satırlarının silme tetikleyicileri.
create or replace function public.clinic_kept_take(p_link uuid, p_reason text, p_child_name text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  l public.clinic_links;
  at timestamptz := now();
  s text;
begin
  select * into l from public.clinic_links where id = p_link;
  if not found or not exists (select 1 from public.clinics where id = l.clinic_id) then return; end if;
  begin
    s := nullif(current_setting('leikki.kept_deleted_at', true), '');
    if s is not null then at := least(s::timestamptz, now()); end if;
  exception when others then at := now();
  end;
  if at + interval '30 days' <= now() then return; end if;   -- yedekten dönüşte: süresi zaten dolmuş
  insert into public.clinic_kept_records (clinic_id, link_id, reason, child_label, link_label, viewers, deleted_at, keep_until, notes, goals, sessions)
  select l.clinic_id, l.id, p_reason,
         left(coalesce(btrim(p_child_name), ''), 60),
         coalesce((select left(btrim(b.label), 60) from public.clinic_link_labels b where b.link_id = l.id), ''),
         array(select v from (select l.clinician_id as v
                              union select a.clinician_id from public.clinic_link_access a where a.link_id = l.id) x
                where v is not null),
         at, at + interval '30 days',
         (select coalesce(jsonb_agg(jsonb_build_object('body', n.body, 'created_at', n.created_at, 'author', coalesce(c.name, ''))
                                    order by n.created_at), '[]'::jsonb)
            from public.clinic_notes n left join public.clinicians c on c.id = n.author_id
           where n.link_id = l.id),
         (select coalesce(jsonb_agg(jsonb_build_object('title', g.title, 'description', g.description, 'created_at', g.created_at,
                    'ratings', (select coalesce(jsonb_agg(jsonb_build_object('week', r.week, 'rating', r.rating, 'note', r.note)
                                                          order by r.week), '[]'::jsonb)
                                  from public.goal_ratings r where r.goal_id = g.id))
                                    order by g.created_at), '[]'::jsonb)
            from public.clinic_goals g
           where g.link_id = l.id),
         (select coalesce(jsonb_agg(jsonb_build_object('starts_at', x.starts_at, 'status', x.status,
                    'observation', r.observation, 'worked', r.worked, 'next_step', r.next_step)
                                    order by x.starts_at), '[]'::jsonb)
            from public.clinic_sessions x left join public.clinic_session_records r on r.session_id = x.id
           where x.link_id = l.id and (x.starts_at <= at or r.session_id is not null))
  on conflict (link_id) do nothing;
exception when others then
  raise warning 'uzman kayıtlarının kopyası alınamadı: %', sqlerrm;   -- silme hiçbir koşulda durmaz
end $$;
revoke execute on function public.clinic_kept_take(uuid, text, text) from public, anon, authenticated;

-- Bağ silinirken: klinik duruyor ve aile ya da çocuk silinmişse kopyala. Klinik silindiyse kopya yok.
-- Aile ve çocuk duruyorsa (bugün böyle bir yol yok) kopya açılmaz.
create or replace function public.clinic_links_keep() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  why text;
begin
  if not exists (select 1 from public.clinics where id = old.clinic_id) then return old; end if;
  if not exists (select 1 from public.families where id = old.family_id) then why := 'family_deleted';
  elsif not exists (select 1 from public.children where id = old.child_id) then why := 'child_deleted';
  else return old;
  end if;
  perform public.clinic_kept_take(old.id, why, (select name from public.children where id = old.child_id));
  return old;
exception when others then
  raise warning 'uzman kayıtlarının kopyası alınamadı: %', sqlerrm;
  return old;
end $$;
revoke execute on function public.clinic_links_keep() from public, anon, authenticated;
drop trigger if exists clinic_links_keep on public.clinic_links;
create trigger clinic_links_keep before delete on public.clinic_links
  for each row execute function public.clinic_links_keep();

-- Çocuk silinirken (çocuk satırı henüz görünür): bağları çocuğun adıyla kopyala. Aile silinirken çocuklar bağlardan önce
-- silinirse çocuğun adı burada alınır; bağlar önce silinirse yukarıdaki tetikleyici adı çocuk satırından okur.
create or replace function public.children_keep_clinic() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  r record;
  why text;
begin
  why := case when exists (select 1 from public.families where id = old.family_id) then 'child_deleted' else 'family_deleted' end;
  for r in select id from public.clinic_links where child_id = old.id loop
    perform public.clinic_kept_take(r.id, why, old.name);
  end loop;
  return old;
exception when others then
  raise warning 'uzman kayıtlarının kopyası alınamadı: %', sqlerrm;
  return old;
end $$;
revoke execute on function public.children_keep_clinic() from public, anon, authenticated;
drop trigger if exists children_keep_clinic on public.children;
create trigger children_keep_clinic before delete on public.children
  for each row execute function public.children_keep_clinic();

-- ---------------------------------------------------------------- 3. okuma (Leikki Uzman; seçili çalışma alanı x-clinic-id)
-- Görebilen: kliniğin etkin üyesi olup klinik sahibi olan ya da bağı görebilen (viewers). Süresi dolan görünmez.
create or replace function public.clinic_kept_list()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', k.id, 'child', k.child_label, 'label', k.link_label, 'reason', k.reason, 'deleted_at', k.deleted_at, 'keep_until', k.keep_until,
           'notes', jsonb_array_length(k.notes), 'goals', jsonb_array_length(k.goals), 'sessions', jsonb_array_length(k.sessions))
           order by k.keep_until), '[]'::jsonb)
    from public.clinic_kept_records k
    join public.clinic_members m on m.clinic_id = k.clinic_id and m.clinician_id = auth.uid() and m.status = 'active'
   where k.clinic_id = public.my_clinic_id() and k.keep_until > now()
     and (m.role = 'owner' or m.clinician_id = any (k.viewers))
$$;
revoke execute on function public.clinic_kept_list() from public, anon;
grant execute on function public.clinic_kept_list() to authenticated;

-- Görme yetkisi olan kopya (yoksa, süresi dolduysa ya da yetki yoksa satır yok)
create or replace function public.clinic_kept_visible(p_id uuid)
returns setof public.clinic_kept_records language sql stable security definer set search_path = '' as $$
  select k.*
    from public.clinic_kept_records k
    join public.clinic_members m on m.clinic_id = k.clinic_id and m.clinician_id = auth.uid() and m.status = 'active'
   where k.id = p_id and k.clinic_id = public.my_clinic_id() and k.keep_until > now()
     and (m.role = 'owner' or m.clinician_id = any (k.viewers))
$$;
revoke execute on function public.clinic_kept_visible(uuid) from public, anon, authenticated;

-- Erişim kaydı (öneri 20261228160000_clinic_access_log.sql, Oguz 28 Aralık 2026 "aç"): tablo varsa açma ve dışa aktarma yazılır
-- (link_id var, child_id yok; alan 'kept'); tablo yoksa işlevler yine çalışır. Aynı kopya 5 dakika içinde yeniden açılırsa ikinci satır yok.
create or replace function public.clinic_kept_log(p_k public.clinic_kept_records, p_action text, p_area text, p_platform text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_platform is not null and p_platform not in ('iphone', 'ipad', 'android', 'web') then raise exception 'Geçersiz cihaz türü'; end if;
  if to_regclass('public.clinic_access_log') is null then return; end if;
  execute 'insert into public.clinic_access_log (clinician_id, clinic_id, link_id, child_id, action, area, platform)
           select $1, $2, $3, null, $4, $5, $6
            where $4 <> ''open'' or not exists (select 1 from public.clinic_access_log g
                                                where g.clinician_id = $1 and g.link_id = $3 and g.action = ''open'' and g.area = $5
                                                  and g.at > now() - interval ''5 minutes'')'
    using auth.uid(), p_k.clinic_id, p_k.link_id, p_action, p_area, p_platform;
end $$;
revoke execute on function public.clinic_kept_log(public.clinic_kept_records, text, text, text) from public, anon, authenticated;

-- Tek kayıt; yoksa, süresi dolduysa ya da görme yetkisi yoksa null (ekran "Bu kayıtlar silindi" der). Açma erişim kaydına yazılır.
drop function if exists public.clinic_kept_record(uuid);
create or replace function public.clinic_kept_record(p_id uuid, p_platform text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare k public.clinic_kept_records;
begin
  select * into k from public.clinic_kept_visible(p_id);
  if k.id is null then return null; end if;
  perform public.clinic_kept_log(k, 'open', 'kept', p_platform);
  return jsonb_build_object('id', k.id, 'child', k.child_label, 'label', k.link_label, 'reason', k.reason, 'deleted_at', k.deleted_at,
                            'keep_until', k.keep_until, 'notes', k.notes, 'goals', k.goals, 'sessions', k.sessions);
end $$;
revoke execute on function public.clinic_kept_record(uuid, text) from public, anon;
grant execute on function public.clinic_kept_record(uuid, text) to authenticated;

-- Yazdırma ya da PDF başlarken çağrılır (erişim kaydı: dışa aktarma). Yetki yoksa hata.
create or replace function public.clinic_kept_export(p_id uuid, p_kind text, p_platform text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare k public.clinic_kept_records;
begin
  if p_kind is null or p_kind not in ('pdf', 'print', 'share') then raise exception 'Geçersiz dışa aktarma türü'; end if;
  select * into k from public.clinic_kept_visible(p_id);
  if k.id is null then raise exception 'Bu kayda erişimin yok' using errcode = '42501'; end if;
  perform public.clinic_kept_log(k, 'export', 'kept-' || p_kind, p_platform);
end $$;
revoke execute on function public.clinic_kept_export(uuid, text, text) from public, anon;
grant execute on function public.clinic_kept_export(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------- 4. bildirim, e-posta kuyruğu ve silme (zamanlı iş)
-- Alıcılar: kliniğin etkin üyelerinden sahip ya da bağı görebilenler
create or replace function public.clinic_kept_recipients(p_kept uuid)
returns setof uuid language sql stable security definer set search_path = '' as $$
  select distinct m.clinician_id
    from public.clinic_kept_records k
    join public.clinic_members m on m.clinic_id = k.clinic_id and m.status = 'active'
   where k.id = p_kept and (m.role = 'owner' or m.clinician_id = any (k.viewers))
$$;
revoke execute on function public.clinic_kept_recipients(uuid) from public, anon, authenticated;


-- Süresi dolanı siler. Bildirimden ayrı iş ve ayrı işlem: bildirim ya da e-posta kuyruğu hata verse de 30 günlük silme geri alınmaz.
create or replace function public.clinic_kept_prune()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  n integer;
begin
  delete from public.clinic_kept_records where keep_until <= now();
  get diagnostics n = row_count;
  begin
    perform public.retention_job_log('29b_clinic_kept', n);
  exception when others then
    raise warning 'silme günlüğü yazılamadı: %', sqlerrm;
  end;
  return n;
end $$;
revoke execute on function public.clinic_kept_prune() from public, anon, authenticated;

-- Bildirimde ve e-postada çocuğun adı yok.
create or replace function public.clinic_kept_run()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  k record;
  u uuid;
  first_n integer := 0;
  last_n integer := 0;
  bad_n integer := 0;
begin
  for k in select id, clinic_id, reason, keep_until from public.clinic_kept_records
            where first_notice_at is null and keep_until > now() order by deleted_at for update skip locked loop
    begin
    for u in select public.clinic_kept_recipients(k.id) loop
      perform public.notify(u, 'clinic', 'records_kept',
        case k.reason when 'child_deleted' then 'Bir aile çocuk profilini sildi' else 'Bir aile hesabını sildi' end,
        'O çocuk için tuttuğun notlar '
          || case when k.keep_until >= now() + interval '29 days' then '30 gün daha'   -- yedekten dönüşte ya da iş gecikince kalan süre kısadır: gerçek gün yazılır
                  else public.legal_date_tr((k.keep_until at time zone 'Europe/Istanbul')::date) || ' gününe kadar' end
          || ' salt okunur açık; saklaman gerekenleri bu sürede kendin al.',
        jsonb_build_object('kept_id', k.id, 'clinic_id', k.clinic_id));
      insert into public.clinic_kept_notices (kept_id, user_id, stage) values (k.id, u, 'first') on conflict do nothing;
    end loop;
    update public.clinic_kept_records
       set first_notice_at = now(),
           last_notice_at = case when keep_until <= now() + interval '3 days' then now() else last_notice_at end
     where id = k.id;
    first_n := first_n + 1;
    exception when others then   -- biri takılınca ötekiler sürer; bu kayıt sonraki çalışmada yeniden denenir
      bad_n := bad_n + 1;
      raise warning 'uzman kaydı bildirimi yazılamadı: %', sqlerrm;
    end;
  end loop;

  for k in select id, clinic_id, reason from public.clinic_kept_records
            where first_notice_at is not null and last_notice_at is null and keep_until > now() and keep_until <= now() + interval '3 days'
            order by keep_until for update skip locked loop
    begin
    for u in select public.clinic_kept_recipients(k.id) loop
      perform public.notify(u, 'clinic', 'records_kept', 'Notların 3 gün sonra silinecek',
        case k.reason when 'child_deleted' then 'Çocuk profilini' else 'Hesabını' end || ' silen bir aileye ait notların 3 gün sonra silinecek; saklaman gerekenleri şimdi al.',
        jsonb_build_object('kept_id', k.id, 'clinic_id', k.clinic_id, 'last', true));
      insert into public.clinic_kept_notices (kept_id, user_id, stage) values (k.id, u, 'last') on conflict do nothing;
    end loop;
    update public.clinic_kept_records set last_notice_at = now() where id = k.id;
    last_n := last_n + 1;
    exception when others then
      bad_n := bad_n + 1;
      raise warning 'uzman kaydı son bildirimi yazılamadı: %', sqlerrm;
    end;
  end loop;

  perform public.clinic_kept_notice_kick();
  return jsonb_build_object('ilk', first_n, 'son', last_n, 'hata', bad_n);
end $$;
revoke execute on function public.clinic_kept_run() from public, anon, authenticated;

-- E-posta: sahiplen (aynı satırı iki çağrı alamaz) → gönder → sonuç. Sonucu belirsiz gönderim 50 dakika sonra aynı notice_id ile
-- yeniden verilir; 20 saatten sonra bir daha denenmez. Süresi dolan kaydın e-postası gitmez (kayıtla birlikte silinir).
create or replace function public.clinic_kept_notice_take(p_limit integer default 50)
returns table (notice_id uuid, user_id uuid, stage text, keep_until timestamptz, retry boolean)
language sql volatile security definer set search_path = '' as $$
  with fresh as (
    update public.clinic_kept_notices n set claimed_at = now(), tried_at = now()
     where n.notice_id in (select x.notice_id from public.clinic_kept_notices x
                            where x.claimed_at is null order by x.created_at
                            limit least(greatest(p_limit, 1), 200) for update skip locked)
    returning n.notice_id, n.user_id, n.stage, n.kept_id, false as retry
  ), again as (
    update public.clinic_kept_notices n set tried_at = now()
     where n.sent_at is null and n.claimed_at is not null
       and n.tried_at < now() - interval '50 minutes' and n.claimed_at > now() - interval '20 hours'
    returning n.notice_id, n.user_id, n.stage, n.kept_id, true as retry
  )
  select p.notice_id, p.user_id, p.stage, k.keep_until, p.retry
    from (select * from fresh union all select * from again) p
    join public.clinic_kept_records k on k.id = p.kept_id and k.keep_until > now()
$$;
revoke execute on function public.clinic_kept_notice_take(integer) from public, anon, authenticated;
grant execute on function public.clinic_kept_notice_take(integer) to service_role;

create or replace function public.clinic_kept_notice_done(p_notice uuid, p_sent boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_sent then update public.clinic_kept_notices set sent_at = now() where notice_id = p_notice; end if;
  -- kesin gitmediyse satır bırakılır: 50 dakika sonra yeniden denenir (20 saat boyunca)
end $$;
revoke execute on function public.clinic_kept_notice_done(uuid, boolean) from public, anon, authenticated;
grant execute on function public.clinic_kept_notice_done(uuid, boolean) to service_role;

-- Gönderilecek varken kept-notice'i çağırır (renewal_notice_kick ile aynı yol ve anahtar)
create or replace function public.clinic_kept_notice_kick() returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  secret text;
begin
  if not exists (select 1 from public.clinic_kept_notices n join public.clinic_kept_records k on k.id = n.kept_id
                  where k.keep_until > now() and n.sent_at is null
                    and (n.claimed_at is null
                         or (n.tried_at < now() - interval '50 minutes' and n.claimed_at > now() - interval '20 hours'))) then
    return false;
  end if;
  if not exists (select 1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace
                  where s.nspname = 'net' and p.proname = 'http_post') then return false; end if;
  if exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
              where n.nspname = 'vault' and c.relname = 'decrypted_secrets') then
    execute 'select decrypted_secret from vault.decrypted_secrets where name = ''push_secret'' limit 1' into secret;
  end if;
  if secret is null then return false; end if;
  execute 'select net.http_post(url := $1, body := $2, headers := $3)'
    using 'https://uhelhxqgpcjemadhsifx.supabase.co/functions/v1/kept-notice', '{}'::jsonb,
          jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', secret);
  return true;
exception when others then
  raise warning 'kept-notice çağrılamadı: %', sqlerrm;
  return false;
end $$;
revoke execute on function public.clinic_kept_notice_kick() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('clinic-kept-prune', '7-59/15 * * * *', $c$select public.clinic_kept_prune()$c$);
    perform cron.schedule('clinic-kept-run', '*/15 * * * *', $c$select public.clinic_kept_run()$c$);
  else
    raise notice 'pg_cron yok: clinic_kept_prune ve clinic_kept_run zamanlanmadı';
  end if;
exception when others then
  raise notice 'clinic_kept_prune ve clinic_kept_run zamanlanamadı: %', sqlerrm;
end $$;

select public.finite_time_guard_attach();

-- ==== 19/22 20261228191000_limits_and_trash.sql ====
-- Kod denemesi, mağaza harcaması, taş düşme ve silme kuyruğu: Astra 6.3 incelemesi (28 Aralık 2026) bulguları. Tekrar çalıştırılabilir.
-- Edge Function `verify-doc` ve `clinician-verify`'dan önce çalıştırılır (eski işlevler bu dosyadan sonra da çalışır).
-- 1. Kod deneme sınırı aynı anda gelen isteklerle aşılamaz: denetim ile hatalı denemenin kaydı hesap ve ağ adresi başına sıraya girer.
-- 2. Aynı harcama kimliği başka bir ürün ya da adetle gelirse "alındı" denmez (hata `tx_mismatch`; oyunda genel red).
-- 3. Taş düşme isteğe bağlı işlem kimliği alır: yanıtı kaybolan istek yinelenince ikinci kez düşmez.
-- 4. Belge silme kuyruğu: alınan satır 15 dakika sahiplenilir, silinemeyen belge sonrakileri bekletmez; kalan sayısı ayrı sorulur.

create or replace function public.code_throttled()
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  v_ip text := public.request_ip();
begin
  -- Sıra hep aynı: önce hesap, sonra ağ adresi (kilit işlem bitince kalkar)
  perform pg_advisory_xact_lock(hashtextextended('code:user:' || coalesce(auth.uid()::text, ''), 0));
  if v_ip is not null then perform pg_advisory_xact_lock(hashtextextended('code:ip:' || v_ip, 0)); end if;
  delete from public.code_attempts where at < now() - interval '1 day';
  if (select count(*) from public.code_attempts where user_id = auth.uid() and at > now() - interval '15 minutes') >= 10
     or (v_ip is not null and (select count(*) from public.code_attempts where ip = v_ip and at > now() - interval '15 minutes') >= 30) then
    perform set_config('response.status', '429', true);
    return json_build_object('error', 'too_many_attempts', 'hint', 'too_many_attempts',
                             'message', 'Çok fazla hatalı deneme. 15 dakika sonra tekrar dene.');
  end if;
  return null;
end $function$;

create or replace function public.spend_coins(p_tx text, p_item_id text, p_quantity integer)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  me public.children%rowtype;
  it public.game_items%rowtype;
  total integer;
  bal integer;
  old public.coin_ledger%rowtype;
begin
  select * into me from public.children where user_id = auth.uid() for update;   -- aynı çocuğun eşzamanlı harcamaları sıraya girer
  if not found then
    raise exception 'Bağlantı yok' using errcode = '42501';
  end if;
  if p_tx is null or char_length(p_tx) not between 8 and 64 then
    raise exception 'Geçersiz işlem kimliği';
  end if;
  select * into old from public.coin_ledger where child_id = me.id and reason = 'spend' and ref = p_tx;
  if found then
    if old.item_id is not null and (old.item_id is distinct from p_item_id or old.quantity is distinct from p_quantity) then
      return json_build_object('ok', false, 'error', 'tx_mismatch', 'balance', public.coin_balance(me.id));
    end if;
    return json_build_object('ok', true, 'error', null, 'balance', public.coin_balance(me.id));
  end if;
  select * into it from public.game_items where item_id = p_item_id;
  if not found or p_quantity is null or p_quantity not between 1 and 20 then
    return json_build_object('ok', false, 'error', 'unknown_item', 'balance', public.coin_balance(me.id));
  end if;
  if it.min_level > public.child_level(me.id) then
    return json_build_object('ok', false, 'error', 'level_locked', 'balance', public.coin_balance(me.id));
  end if;
  total := it.price * p_quantity;
  bal := public.coin_balance(me.id);
  if total > bal then
    return json_build_object('ok', false, 'error', 'not_enough_coins', 'balance', bal);
  end if;
  if total > 0 then
    insert into public.coin_ledger (family_id, child_id, amount, reason, ref, item_id, quantity)
    values (me.family_id, me.id, -total, 'spend', p_tx, p_item_id, p_quantity);
  end if;
  return json_build_object('ok', true, 'error', null, 'balance', bal - total);
end $function$;

drop function if exists public.deduct_sun_stones(uuid, integer, text);
create or replace function public.deduct_sun_stones(p_child_id uuid, p_amount integer, p_note text DEFAULT NULL::text, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  fid uuid := public.my_family_id();
  bal integer;
  n text := nullif(left(trim(coalesce(p_note, '')), 200), '');
  old public.sun_stone_ledger%rowtype;
begin
  if fid is null or public.child_family(p_child_id) is distinct from fid then
    raise exception 'Çocuk bulunamadı' using errcode = '42501';
  end if;
  if p_amount is null or p_amount not between 1 and 100 then raise exception 'Düşülecek taş 1–100 arası olmalı'; end if;
  if p_request_id is not null then
    perform 1 from public.children where id = p_child_id for update;
    select * into old from public.sun_stone_ledger where child_id = p_child_id and reason = 'penalty' and ref = p_request_id::text;
    if found then
      -- Yinelenen istek: işlem zaten yapılmış, premium bu arada bitmiş olsa da aynı yanıt. Aynı kimlikle başka bir düşme kabul edilmez
      if old.amount <> -p_amount or old.note is distinct from n or old.created_by is distinct from auth.uid() then
        raise exception 'Bu işlem kimliği başka bir düşmede kullanıldı' using errcode = 'P0001', hint = 'tx_mismatch';
      end if;
      return json_build_object('balance', public.stone_balance(p_child_id));
    end if;
  end if;
  perform public.require_full_access(fid, 'Güneş Taşı düşme');
  bal := public.stone_spend(p_child_id, fid, p_amount, 'penalty', coalesce(p_request_id, gen_random_uuid())::text, n);
  perform public.notify_child(p_child_id, 'stones_deducted', p_amount || ' Güneş Taşı düşüldü',
                              coalesce(n, ''), jsonb_build_object('amount', p_amount));
  perform public.notify_parents(fid, 'stones_deducted', public.child_name(p_child_id) || ': ' || p_amount || ' Güneş Taşı düşüldü',
                                coalesce(n, ''), jsonb_build_object('child_id', p_child_id, 'amount', p_amount), p_child_id);
  return json_build_object('balance', bal);
end $function$;
revoke execute on function public.deduct_sun_stones(uuid, integer, text, uuid) from public, anon;
grant execute on function public.deduct_sun_stones(uuid, integer, text, uuid) to authenticated;

create or replace function public.storage_trash_take(p_bucket text, p_limit integer default 50) returns table (id bigint, path text)
language sql volatile security definer set search_path = '' as $function$
  update public.storage_trash t set claimed_at = now()
    from (select s.id from public.storage_trash s
           where s.bucket = p_bucket and (s.claimed_at is null or s.claimed_at < now() - interval '15 minutes')
           order by s.claimed_at nulls first, s.id limit greatest(1, least(coalesce(p_limit, 50), 200)) for update skip locked) x
   where t.id = x.id
  returning t.id, t.path
$function$;
revoke execute on function public.storage_trash_take(text, integer) from public, anon, authenticated;
grant execute on function public.storage_trash_take(text, integer) to service_role;

create or replace function public.storage_trash_left(p_bucket text) returns bigint
language sql stable security definer set search_path = '' as $function$
  select count(*) from public.storage_trash where bucket = p_bucket
$function$;
revoke execute on function public.storage_trash_left(text) from public, anon, authenticated;
grant execute on function public.storage_trash_left(text) to service_role;

-- Önceki: migrations/20261105090000_workspaces.sql; yalnız kilit sırası değişti
create or replace function public.clinic_member_request(p_code text)
returns json language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  cid uuid := public.my_clinic_id();
  c public.clinics%rowtype;
  target public.clinicians%rowtype;
  rq public.clinic_member_requests%rowtype;
  t json;
  k text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  if uid is null then raise exception 'Giriş gerekli' using errcode = '42501'; end if;
  if cid is null or not public.clinic_is_owner() then raise exception 'only_owner' using errcode = '42501'; end if;
  -- Deneme sayacının kilidi kurum kilidinden önce: aynı ağdan katılan uzmanla (clinic_join_team) karşılıklı beklemez
  t := public.code_throttled();
  if t is not null then return t; end if;
  select * into c from public.clinics where id = cid for update;
  if c.personal_of is not null then return json_build_object('error', 'personal_workspace'); end if;
  select m.* into target from public.clinician_codes x join public.clinicians m on m.id = x.clinician_id where x.code = k;
  if not found then return public.code_rejected('not_found'); end if;
  if target.id = uid then return json_build_object('error', 'self'); end if;
  if public.clinic_member_role(cid, target.id) is not null then
    return json_build_object('error', 'already_member', 'name', target.name);
  end if;
  update public.clinic_member_requests set status = 'cancelled', decided_at = now()
   where clinic_id = cid and clinician_id = target.id and status = 'pending' and expires_at <= now();
  select * into rq from public.clinic_member_requests where clinic_id = cid and clinician_id = target.id and status = 'pending';
  if found then
    return json_build_object('status', 'pending', 'id', rq.id, 'name', target.name, 'title', target.title, 'expires_at', rq.expires_at);
  end if;
  if (select count(*) from public.clinic_members where clinic_id = cid and status = 'active')
     + (select count(*) from public.clinic_member_requests where clinic_id = cid and status = 'pending' and expires_at > now())
     >= c.seat_limit then
    return json_build_object('error', 'seat_full');
  end if;
  insert into public.clinic_member_requests (clinic_id, clinician_id, requested_by)
  values (cid, target.id, uid) returning * into rq;
  perform public.notify(target.id, 'clinic', 'team_request', left(c.name, 80) || ' seni ekibine eklemek istiyor',
    coalesce((select name from public.clinicians where id = uid), ''), jsonb_build_object('request_id', rq.id));
  return json_build_object('status', 'sent', 'id', rq.id, 'name', target.name, 'title', target.title, 'expires_at', rq.expires_at);
end $$;
revoke execute on function public.clinic_member_request(text) from public, anon;
grant execute on function public.clinic_member_request(text) to authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 20/22 20261228192000_internal_safe.sql ====
-- =====================================================================
-- Sunucu içi işler: silinen hesabın izi, yarıda kalan e-postalar, aynı anda çalışan işler (ÖNERİ, 28 Aralık 2026). Tekrar çalıştırılabilir.
--   1) Davet eden uzmanın "davetini kabul etti" bildirimi aileye bağlanır: aile hesabını silince bildirimdeki ad da silinir.
--   2) Kabul edilmiş ama hiç kullanılmamış davette ebeveynin adı ve e-postası saklama süresi sonunda silinir (önce süresiz kalıyordu).
--   3) Ortak klinikte sayısal hedef yazmış uzman hesabını silebilir (koruma silmeyi durduruyordu); kalan beş tür kayıtta silinmiş kişiye bağ kalmaz.
--   4) İlk hatırlatması 10 gün boyunca gönderilemeyen kayıt haftada bir yeniden denenir (önce ne yazılıyor ne siliniyordu).
--   5) Yenileme bilgisi gönderilirken iş yarıda kesilirse 20 saat sonra yeniden alınır (önce o yıl hiç gitmiyordu).
--   6) Saklama işi aynı anda iki kez çalışmaz; bekleme listesi ve hedef davranış bildirimi aynı anda gelen iki işlemde eksik kalmaz.
--   7) Takvimden alınan, kimliği çok uzun etkinlikte "yok say" işareti korunur; aynı doğrulama belgesi silme sırasına iki kez girmez.
--   8) İş bitince kendiliğinden kapanan hatırlatma "açıldı" sayılmaz.
--   9) Panel: gitmiş yanıt "Gönder ve kapat" ile yinelenirse talep gerçekten kapanır (kişi yeniden yazdıysa kapanmaz) ve gerçek durum döner.
--      Huni, süre isteyen adımda geçen sayısını da verir (panel yuvarlanmış yüzdeden geri hesaplamasın).
-- Önkoşul: 20261228191000_limits_and_trash.sql. Test: test_internal_safe.sql.
-- =====================================================================

-- ---------------------------------------------------------------- 1) davet bildirimi aileye bağlı
create or replace function public.clinic_invite_claim_for(p_code text, p_family uuid, p_user uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  inv public.clinic_invites%rowtype;
  who text;
begin
  select * into inv from public.clinic_invites where code = p_code for update;
  if not found or inv.claimed_at is not null then return; end if;
  update public.clinic_invites set claimed_at = now(), claimed_family = p_family where code = inv.code;
  select coalesce(nullif(trim(name), ''), nullif(trim(nickname), ''), 'Bir ebeveyn') into who from public.profiles where id = p_user;
  perform public.notify(inv.clinician_id, 'clinic', 'invite_claimed',
    left(coalesce(who, 'Bir ebeveyn') || ' davetini kabul etti', 120),
    case when inv.label <> '' then inv.label || ' · ' else '' end || 'Çocuğunu paylaşınca danışan listende görünür.',
    jsonb_build_object('code', inv.code), p_family);   -- aileye bağlı: hesap silinince bildirim de silinir
end $function$;

update public.notifications n set family_id = i.claimed_family
  from public.clinic_invites i
 where n.app = 'clinic' and n.kind = 'invite_claimed' and n.family_id is null and i.claimed_family is not null and i.code = n.data ->> 'code';
delete from public.notifications n   -- ailesi silinmiş davetin eski bildirimi
 where n.app = 'clinic' and n.kind = 'invite_claimed' and n.family_id is null
   and not exists (select 1 from public.clinic_invites i where i.code = n.data ->> 'code' and i.claimed_family is not null);

-- ---------------------------------------------------------------- 2) ve 6) saklama işi
create or replace function public.retention_run(p_trigger text DEFAULT 'cron'::text, p_dry boolean DEFAULT NULL::boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  cfg jsonb := coalesce((select value from public.app_config where key = 'retention'), '{}'::jsonb);
  dry boolean := coalesce(p_dry, not coalesce((cfg ->> 'live')::boolean, false));
  run_id bigint;
  res jsonb := '{}'::jsonb;
  errs jsonb := '[]'::jsonb;
  n bigint;
  m bigint;
  d integer;
  cut date;
  step text;
begin
  if p_trigger not in ('cron', 'admin') then raise exception 'Geçersiz tetikleyici'; end if;
  perform pg_advisory_xact_lock(hashtextextended('retention_run', 0));   -- iki çalışma aynı kullanım satırını iki kez saymasın
  insert into public.retention_runs (trigger, dry) values (p_trigger, dry) returning id into run_id;

  -- 10 biten davetlerde ebeveyn adı ve e-postası (çocuk alanlarını clinic_invites_expire zaten boşaltır)
  step := '10_invite_parent_fields';
  begin
    d := public.retention_cfg_int(cfg, 'invite_pii_days', 30, 3);
    if dry then
      select count(*) into n from public.clinic_invites
       where (parent_name <> '' or parent_email is not null)
         and coalesce(used_at, revoked_at, declined_at, case when claimed_at is null then expires_at else claimed_at + interval '30 days' end) < now() - make_interval(days => d);
    else
      update public.clinic_invites set parent_name = '', parent_email = null
       where (parent_name <> '' or parent_email is not null)
         and coalesce(used_at, revoked_at, declined_at, case when claimed_at is null then expires_at else claimed_at + interval '30 days' end) < now() - make_interval(days => d);
      get diagnostics n = row_count;
    end if;
    res := res || jsonb_build_object(step, n);
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 16 deneme geçmişi (e-posta özeti)
  step := '16_trial_history';
  begin
    d := public.retention_cfg_int(cfg, 'trial_history_days', 730, 30);
    res := res || jsonb_build_object(step, public.retention_step(dry, 'public.trial_history',
             format('started_at < now() - interval %L', d || ' days')));
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 17 kod deneme kayıtları
  step := '17_code_attempts';
  begin
    d := least(48, public.retention_cfg_int(cfg, 'code_attempts_hours', 24, 1));
    res := res || jsonb_build_object(step, public.retention_step(dry, 'public.code_attempts',
             format('at < now() - interval %L', d || ' hours')));
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 19 uygulama içi bildirimler
  step := '19_notifications';
  begin
    d := public.retention_cfg_int(cfg, 'notifications_days', 365, 30);
    res := res || jsonb_build_object(step, public.retention_step(dry, 'public.notifications',
             format('created_at < now() - interval %L', d || ' days')));
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 20 kullanım kayıtları: kesimden eski günler önce günlük toplamlara eklenir, sonra kişi bazlı satırlar silinir
  step := '20_usage';
  begin
    d := public.retention_cfg_int(cfg, 'usage_days', 760, 400);
    cut := (now() at time zone 'Europe/Istanbul')::date - d;
    if dry then
      select (select count(*) from public.activity_days where day < cut)
           + (select count(*) from public.app_events where (occurred_at at time zone 'Europe/Istanbul')::date < cut) into n;
    else
      insert into public.usage_daily_totals (day, app, metric, users, events)
      select day, app, 'active', count(*), 0 from public.activity_days where day < cut group by day, app
      on conflict (day, app, metric) do update set users = public.usage_daily_totals.users + excluded.users;
      insert into public.usage_daily_totals (day, app, metric, users, events)
      select (occurred_at at time zone 'Europe/Istanbul')::date, app, 'event:' || event, count(distinct user_id), count(*)
        from public.app_events where (occurred_at at time zone 'Europe/Istanbul')::date < cut group by 1, 2, 3
      on conflict (day, app, metric) do update set users = public.usage_daily_totals.users + excluded.users,
                                                   events = public.usage_daily_totals.events + excluded.events;
      delete from public.activity_days where day < cut;
      get diagnostics n = row_count;
      delete from public.app_events where (occurred_at at time zone 'Europe/Istanbul')::date < cut;
      get diagnostics m = row_count;
      n := n + m;
    end if;
    res := res || jsonb_build_object(step, n);
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 21 hiçbir çocuğa bağlı olmayan, uzun süredir girişsiz anonim oyun oturumları (bağlı tablolar zincirleme silinir)
  step := '21_anon_orphans';
  begin
    d := public.retention_cfg_int(cfg, 'anon_orphan_days', 30, 7);
    res := res || jsonb_build_object(step, public.retention_step(dry, 'auth.users u',
             format('u.is_anonymous and coalesce(u.last_sign_in_at, u.created_at) < now() - interval %L
                     and not exists (select 1 from public.children c where c.user_id = u.id)
                     and not exists (select 1 from public.admin_users a where a.user_id = u.id)', d || ' days')));
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 22 denetim kaydı (tetikleyici yalnız bu kesimden eskiyi ve yalnız bu işlem içinde siler)
  step := '22_admin_audit';
  begin
    d := public.retention_cfg_int(cfg, 'audit_days', 1825, 365);
    perform set_config('ortak.audit_purge_before', (now() - make_interval(days => d))::text, true);
    res := res || jsonb_build_object(step, public.retention_step(dry, 'public.admin_audit',
             format('at < now() - interval %L', d || ' days')));
    perform set_config('ortak.audit_purge_before', '', true);
  exception when others then
    perform set_config('ortak.audit_purge_before', '', true);
    errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 24 kapanmış KVKK başvuruları
  step := '24_kvkk_requests';
  begin
    d := public.retention_cfg_int(cfg, 'kvkk_closed_days', 1095, 365);
    res := res || jsonb_build_object(step, public.retention_step(dry, 'public.kvkk_requests',
             format('status in (''answered'', ''rejected'') and coalesce(answered_at, updated_at) < now() - interval %L', d || ' days')));
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 25 destek talepleri (20261102210000_support.sql uygulanmışsa): kapanan/yanıtlanan süre sonunda, spam 30 günde
  if to_regclass('public.support_requests') is not null then
    step := '25_support_requests';
    begin
      d := public.retention_cfg_int(cfg, 'support_days', 730, 30);
      res := res || jsonb_build_object(step, public.retention_step(dry, 'public.support_requests',
               format('(status in (''answered'', ''closed'') and updated_at < now() - interval %L)
                       or (status = ''spam'' and updated_at < now() - interval ''30 days'')', d || ' days')));
    exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
    end;
  end if;

  -- 27 imha kayıtları (en az 3 yıl; bu çalışmanın satırı hiç silinmez)
  step := '27_retention_runs';
  begin
    d := public.retention_cfg_int(cfg, 'runs_days', 1095, 1095);
    res := res || jsonb_build_object(step, public.retention_step(dry, 'public.retention_runs',
             format('started_at < now() - interval %L and id <> %s', d || ' days', run_id)));
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- zamanlayıcının kendi çalışma geçmişi (cron.job_run_details kendiliğinden temizlenmez; Supabase önerisi: 7 gün).
  -- Yalnız iş adı/zaman/durum tutar; imha kaydı ayrı (retention_runs). pg_cron yoksa adım atlanır.
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    step := 'cron_history';
    begin
      res := res || jsonb_build_object(step, public.retention_step(dry, 'cron.job_run_details', 'end_time < now() - interval ''7 days'''));
    exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
    end;
  end if;

  update public.retention_runs set finished_at = now(), results = res, errors = errs, ok = jsonb_array_length(errs) = 0
   where id = run_id;
  return jsonb_build_object('id', run_id, 'dry', dry, 'results', res, 'errors', errs);
end $function$;

-- ---------------------------------------------------------------- 3) silinen uzmana bağ kalmaz
create or replace function public.clinic_routines_check()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare x jsonb;
begin
  -- Yazan uzmanın hesabı silinince yabancı anahtar bağı boşaltır: denetime takılmadan geçer, eski değer geri yazılmaz
  if tg_op = 'UPDATE' and pg_trigger_depth() > 1 and new.created_by is null and old.created_by is not null then return new; end if;
  if tg_op = 'INSERT' then
    new.clinic_id := public.my_clinic_id();
    new.created_by := auth.uid();
  else
    new.clinic_id := old.clinic_id;
    new.created_by := old.created_by;
    new.created_at := old.created_at;
  end if;
  new.updated_at := now();
  if jsonb_typeof(new.items) <> 'array' or jsonb_array_length(new.items) not between 1 and 12 then
    raise exception 'Rutinde 1–12 adım olmalı' using errcode = '23514';
  end if;
  for x in select * from jsonb_array_elements(new.items) loop
    if jsonb_typeof(x) <> 'object'
       or exists (select 1 from jsonb_object_keys(x) k
                  where k not in ('key', 'title', 'emoji', 'skill', 'category', 'difficulty', 'coins', 'time', 'days'))
       or char_length(coalesce(x ->> 'title', '')) not between 1 and 120
       or char_length(coalesce(x ->> 'emoji', '')) > 16
       or coalesce(x ->> 'difficulty', 'easy') not in ('easy', 'medium', 'hard')
       or (x ? 'coins' and (jsonb_typeof(x -> 'coins') <> 'number' or (x ->> 'coins')::numeric not between 0 and 50))
       or (x ? 'time' and coalesce(x ->> 'time', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$')
       or (x ? 'days' and (jsonb_typeof(x -> 'days') <> 'array'
           or exists (select 1 from jsonb_array_elements_text(x -> 'days') d where d !~ '^[1-7]$')))
       or char_length(coalesce(x ->> 'key', '')) > 60 or char_length(coalesce(x ->> 'skill', '')) > 40
       or char_length(coalesce(x ->> 'category', '')) > 20 then
      raise exception 'Rutindeki adım geçersiz' using errcode = '23514';
    end if;
  end loop;
  return new;
end $function$;

create or replace function public.clinic_plan_templates_check()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare c jsonb := new.content; g jsonb; x jsonb;
begin
  -- Yazan uzmanın hesabı silinince yabancı anahtar bağı boşaltır: denetime takılmadan geçer, eski değer geri yazılmaz
  if tg_op = 'UPDATE' and pg_trigger_depth() > 1 and new.created_by is null and old.created_by is not null then return new; end if;
  if tg_op = 'INSERT' then
    new.clinic_id := public.my_clinic_id();
    new.created_by := auth.uid();
    if new.clinic_id is null then raise exception 'Uzman hesabı gerekli'; end if;
  else
    new.clinic_id := old.clinic_id;
    new.created_by := old.created_by;
  end if;
  new.updated_at := now();
  if jsonb_typeof(c) <> 'object' or octet_length(c::text) > 20000 then raise exception 'Şablon içeriği geçersiz'; end if;
  g := c -> 'goal';
  if jsonb_typeof(g) <> 'object' or coalesce(char_length(g ->> 'title'), 0) not between 1 and 120
     or coalesce(char_length(g ->> 'home_support'), 0) > 600 or coalesce(char_length(g ->> 'description'), 0) > 600
     or (g ? 'weeks' and coalesce((g ->> 'weeks')::int, 0) not between 1 and 52) then
    raise exception 'Şablonun hedefi geçersiz';
  end if;
  if jsonb_typeof(coalesce(c -> 'modules', '[]')) <> 'array' or jsonb_array_length(coalesce(c -> 'modules', '[]')) > 12 then
    raise exception 'Şablonda en çok 12 program olur';
  end if;
  for x in select * from jsonb_array_elements(coalesce(c -> 'modules', '[]')) loop
    if jsonb_typeof(x) <> 'object' or coalesce(char_length(x ->> 'title'), 0) not between 1 and 120
       or (x ? 'checklist' and (jsonb_typeof(x -> 'checklist') <> 'array' or jsonb_array_length(x -> 'checklist') > 8)) then
      raise exception 'Şablondaki program geçersiz';
    end if;
  end loop;
  if jsonb_typeof(coalesce(c -> 'routines', '[]')) <> 'array' or jsonb_array_length(coalesce(c -> 'routines', '[]')) > 6 then
    raise exception 'Şablonda en çok 6 rutin olur';
  end if;
  for x in select * from jsonb_array_elements(coalesce(c -> 'routines', '[]')) loop
    if jsonb_typeof(x) <> 'object' or coalesce(char_length(x ->> 'key'), 0) not between 1 and 60
       or coalesce(char_length(x ->> 'title'), 0) not between 1 and 60 then
      raise exception 'Şablondaki rutin geçersiz';
    end if;
  end loop;
  return new;
end $function$;

create or replace function public.clinic_behavior_phases_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  b record;
  child uuid;
  added uuid[];
begin
  -- Yazan uzmanın hesabı silinince yabancı anahtar bağı boşaltır: denetime takılmadan geçer, eski değer geri yazılmaz
  if tg_op = 'UPDATE' and pg_trigger_depth() > 1 and new.created_by is null and old.created_by is not null then return new; end if;
  if tg_op = 'UPDATE' and new.behavior_id is distinct from old.behavior_id then
    raise exception 'İşaret başka bir hedef davranışa taşınamaz' using errcode = 'check_violation', hint = 'phase_behavior_fixed';
  end if;

  -- Paylaşım ve klinik: eklemede hedef davranıştan; düzeltmede değişmez
  if tg_op = 'INSERT' then
    select t.link_id, t.clinic_id into b from public.clinic_target_behaviors t where t.id = new.behavior_id;
    if b.link_id is null then
      raise exception 'Hedef davranış bulunamadı' using errcode = 'check_violation', hint = 'behavior_not_found';
    end if;
    new.link_id := b.link_id;
    new.clinic_id := b.clinic_id;
  else
    new.link_id := old.link_id;
    new.clinic_id := old.clinic_id;
  end if;
  new.label := btrim(new.label);

  -- Gün: eklemede ya da değişince
  if (tg_op = 'INSERT' or new.starts_on is distinct from old.starts_on)
     and (new.starts_on is null or new.starts_on < public.tr_today() - 730 or new.starts_on > public.tr_today() + 30) then
    raise exception 'Başlangıç günü bugünden en çok 2 yıl önce ya da 30 gün sonra olabilir'
      using errcode = 'check_violation', hint = 'phase_date_invalid';
  end if;

  -- Bağlı adımlar: task_ids ile task_id eş tutulur
  new.task_ids := coalesce(new.task_ids, '{}');
  if tg_op = 'INSERT' then
    if cardinality(new.task_ids) = 0 and new.task_id is not null then
      new.task_ids := array[new.task_id];                                   -- eski sürüm yalnız task_id yazar
    end if;
  elsif new.task_ids is not distinct from old.task_ids and new.task_id is distinct from old.task_id then
    if new.task_id is null then
      new.task_ids := array_remove(old.task_ids, old.task_id);              -- adım silindi ya da eski sürüm bağı kaldırdı
    else
      new.task_ids := array[new.task_id];                                   -- eski sürüm başka adım seçti
    end if;
  end if;
  -- yinelenen ve boş düşer, sıra korunur
  select coalesce(array_agg(s.x order by s.o), '{}') into new.task_ids
    from (select u.x, min(u.o) as o from unnest(new.task_ids) with ordinality u(x, o) where u.x is not null group by u.x) s;
  if cardinality(new.task_ids) > 12 then
    raise exception 'Bir döneme en çok 12 adım bağlanabilir' using errcode = 'check_violation', hint = 'too_many_phase_tasks';
  end if;
  -- yeni eklenen adımlar bu çocuğa atanmış olmalı
  if tg_op = 'INSERT' then
    added := new.task_ids;
  else
    select coalesce(array_agg(x), '{}') into added from unnest(new.task_ids) x
     where x <> all (old.task_ids) and x is distinct from old.task_id;      -- zaten bağlı olan yeniden denetlenmez
  end if;
  if cardinality(added) > 0 then
    select l.child_id into child from public.clinic_links l where l.id = new.link_id;
    if exists (select 1 from unnest(added) x
                where not exists (select 1 from public.task_assignments a where a.task_id = x and a.child_id = child)) then
      raise exception 'Bu adım bu çocuğa atanmamış' using errcode = 'check_violation', hint = 'task_not_found';
    end if;
  end if;
  -- silinmiş adımlar listeden düşer (task_id yabancı anahtarı ilk adımı korur; ötekiler burada temizlenir)
  if cardinality(new.task_ids) > 0 then
    select coalesce(array_agg(u.x order by u.o), '{}') into new.task_ids
      from unnest(new.task_ids) with ordinality u(x, o) where exists (select 1 from public.tasks t where t.id = u.x);
  end if;
  new.task_id := new.task_ids[1];

  if tg_op = 'INSERT' then
    perform pg_advisory_xact_lock(hashtextextended('behavior_phases:' || new.behavior_id::text, 0));
    if (select count(*) from public.clinic_behavior_phases where behavior_id = new.behavior_id) >= 20 then
      raise exception 'Bir hedef davranışta en çok 20 işaret olabilir' using errcode = 'check_violation', hint = 'too_many_phases';
    end if;
    new.created_by := auth.uid();
    new.created_at := now();
  else
    new.created_by := old.created_by;
    new.created_at := old.created_at;
  end if;
  new.updated_at := now();
  return new;
end $function$;

create or replace function public.clinic_report_targets_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  b record;
  -- Bu işlev tabloları sahibi olarak okur: yetkisi olmayan kullanıcı, kaydın var olup olmadığını hatadan öğrenmesin
  allowed boolean;
begin
  -- Yazan uzmanın hesabı silinince yabancı anahtar bağı boşaltır: denetime takılmadan geçer, eski değer geri yazılmaz
  if tg_op = 'UPDATE' and pg_trigger_depth() > 1 and new.created_by is null and old.created_by is not null then return new; end if;
  if tg_op = 'UPDATE' and (new.behavior_id is distinct from old.behavior_id or new.routine_id is distinct from old.routine_id
                           or new.task_id is distinct from old.task_id
                           or new.link_id is distinct from old.link_id) then
    raise exception 'Sayısal hedef başka bir konuya taşınamaz' using errcode = 'check_violation', hint = 'target_topic_fixed';
  end if;
  if new.behavior_id is not null then
    select t.link_id, t.clinic_id into b from public.clinic_target_behaviors t where t.id = new.behavior_id;
    allowed := auth.uid() is null or (public.clinician_access() and public.clinic_link_mine(b.link_id) and public.clinic_link_visible(b.link_id));
    if b.link_id is null or allowed is not true then
      raise exception 'Hedef davranış bulunamadı' using errcode = 'check_violation', hint = 'behavior_not_found';
    end if;
    new.link_id := b.link_id;
    new.clinic_id := b.clinic_id;
  elsif new.routine_id is not null or new.task_id is not null then
    select l.id as link_id, l.clinic_id, l.child_id into b from public.clinic_links l where l.id = new.link_id;
    allowed := auth.uid() is null or (public.clinician_access() and public.clinic_link_mine(b.link_id) and public.clinic_link_visible(b.link_id));
    if b.link_id is null or allowed is not true then
      raise exception 'Paylaşım bulunamadı' using errcode = 'check_violation', hint = 'link_not_found';
    end if;
    new.clinic_id := b.clinic_id;
    if tg_op = 'INSERT' and new.routine_id is not null and not exists (
      select 1 from public.task_assignments a join public.tasks t on t.id = a.task_id
       where a.child_id = b.child_id and t.routine_id = new.routine_id) then
      raise exception 'Bu rutin bu çocuğa atanmamış' using errcode = 'check_violation', hint = 'routine_not_found';
    end if;
    if tg_op = 'INSERT' and new.task_id is not null and not exists (
      select 1 from public.task_assignments a where a.child_id = b.child_id and a.task_id = new.task_id) then
      raise exception 'Bu adım bu çocuğa atanmamış' using errcode = 'check_violation', hint = 'task_not_found';
    end if;
  end if;
  -- Gün yalnız yazılırken denetlenir: günü geçmiş hedefin öteki alanları düzeltilebilir
  if (tg_op = 'INSERT' or new.review_on is distinct from old.review_on)
     and (new.review_on is null or new.review_on < public.tr_today() or new.review_on > public.tr_today() + 730) then
    raise exception 'Bakılacak gün bugün ya da sonrası olmalı (en çok 2 yıl)' using errcode = 'check_violation', hint = 'target_date_invalid';
  end if;
  if tg_op = 'INSERT' then
    new.created_by := auth.uid();
    new.created_at := now();
  else
    new.created_by := old.created_by;
    new.created_at := old.created_at;
  end if;
  new.updated_at := now();
  return new;
end $function$;

create or replace function public.clinic_target_behaviors_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
begin
  -- Yazan uzmanın hesabı silinince yabancı anahtar bağı boşaltır: denetime takılmadan geçer, eski değer geri yazılmaz
  if tg_op = 'UPDATE' and pg_trigger_depth() > 1 and new.created_by is null and old.created_by is not null then return new; end if;
  if (select clinic_id from public.clinic_links where id = new.link_id) is distinct from new.clinic_id then
    raise exception 'Hedef davranış bu kliniğin paylaşımına ait değil' using errcode = 'check_violation';
  end if;
  if exists (select 1 from jsonb_array_elements(new.strategies) e
             where jsonb_typeof(e) <> 'string' or char_length(trim(e #>> '{}')) = 0 or char_length(e #>> '{}') > 200) then
    raise exception 'Strateji 1–200 karakterlik metin olmalı' using errcode = 'check_violation';
  end if;
  new.title := trim(new.title);
  if tg_op = 'INSERT' then
    new.created_by := auth.uid();
  else
    if new.link_id is distinct from old.link_id or new.clinic_id is distinct from old.clinic_id then
      raise exception 'Hedef davranış başka bir danışana taşınamaz' using errcode = 'check_violation';
    end if;
    new.created_by := old.created_by;
  end if;
  new.updated_at := now();
  return new;
end $function$;

-- Önceki silmelerden kalan bağlar boşaltılır (yalnız artık var olmayan kişiyi gösterenler)
do $$
declare r record; v_var boolean;
begin
  for r in select c.conrelid::regclass as t, c.confrelid::regclass as hedef, k.attname as anahtar
             from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
             join pg_attribute k on k.attrelid = c.confrelid and k.attnum = c.confkey[1]
            where c.contype = 'f' and a.attname = 'created_by' and cardinality(c.conkey) = 1
              and c.conrelid in ('public.clinic_routines'::regclass, 'public.clinic_plan_templates'::regclass, 'public.clinic_behavior_phases'::regclass,
                                 'public.clinic_report_targets'::regclass, 'public.clinic_target_behaviors'::regclass)
  loop
    execute format('select exists (select 1 from %s x where x.created_by is not null and not exists (select 1 from %s h where h.%I = x.created_by))',
                   r.t, r.hedef, r.anahtar) into v_var;
    if v_var then
      execute format('alter table %s disable trigger user', r.t);
      execute format('update %s x set created_by = null where x.created_by is not null and not exists (select 1 from %s h where h.%I = x.created_by)',
                     r.t, r.hedef, r.anahtar);
      execute format('alter table %s enable trigger user', r.t);
    end if;
  end loop;
end $$;

-- 4) Gönderilemeyen ilk hatırlatma: 20261226120000_signup_reminder.sql içinde (o öneri henüz uygulanmadı; bu dosya ona bağlı değil)

-- ---------------------------------------------------------------- 5) yarıda kalan yenileme bilgisi
create or replace function public.renewal_notice_due(p_sandbox boolean DEFAULT false)
 RETURNS SETOF billing_subscriptions
 LANGUAGE sql
 STABLE SECURITY DEFINER
 set search_path = ''
AS $function$
  select s.*
    from public.billing_subscriptions s
    join public.billing_plans p on p.id = s.plan_id
    left join public.billing_plans n on n.id = s.next_plan_id
   where s.source = 'revenuecat' and s.status = 'active' and s.auto_renew
     and p.period = 'yearly' and coalesce(n.period, 'yearly') = 'yearly'
     and s.period_end <= now() + interval '30 days'
     and case when s.environment = 'SANDBOX' then p_sandbox and s.period_end > now()
              else s.period_end > now() + interval '2 days' end
     and not exists (select 1 from public.renewal_notices r
                      where r.subscription_id = s.id
                        and r.claimed_at >= now() - case when r.sent_at is null then interval '20 hours' else interval '180 days' end)
$function$;

create or replace function public.renewal_notice_take(p_limit integer DEFAULT 50, p_sandbox boolean DEFAULT false)
 RETURNS TABLE(subscription_id uuid, notice_id uuid, retry boolean, user_id text, product_id text, amount numeric, currency text, plan_changed boolean)
 LANGUAGE sql
 SECURITY DEFINER
 set search_path = ''
AS $function$
  with fresh as (
    insert into public.renewal_notices as r (subscription_id, period_end)
    select d.id, d.period_end from public.renewal_notice_due(p_sandbox) d order by d.period_end
     limit least(greatest(p_limit, 1), 200)
    on conflict (subscription_id) do update
       set notice_id = case when r.sent_at is null and r.period_end = excluded.period_end then r.notice_id else gen_random_uuid() end,   -- aynı dönemin yarıda kalan e-postası aynı kimlikle: ikinci kopya çıkmaz
           period_end = excluded.period_end, claimed_at = now(), tried_at = now(), sent_at = null
     where r.claimed_at < now() - case when r.sent_at is null then interval '20 hours' else interval '180 days' end   -- yarıda kalan gönderim yeniden alınır
    returning r.subscription_id, r.notice_id
  ), again as (
    update public.renewal_notices r set tried_at = now()
     where r.sent_at is null and r.tried_at < now() - interval '50 minutes' and r.claimed_at > now() - interval '20 hours'
    returning r.subscription_id, r.notice_id
  ), picked as (
    select f.subscription_id, f.notice_id, false as retry from fresh f
    union all
    select a.subscription_id, a.notice_id, true from again a
  )
  select k.subscription_id, k.notice_id, k.retry, split_part(s.external_id, ':', 1), substr(s.external_id, 38),
         s.paid_amount, s.paid_currency, s.next_plan_id is not null
    from picked k join public.billing_subscriptions s on s.id = k.subscription_id
$function$;

-- ---------------------------------------------------------------- 6) aynı anda gelen işlemler
create or replace function public.clinic_sessions_waitlist_sync()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare w uuid := old.waitlist_id;
begin
  if tg_op = 'UPDATE' and new.status = 'planned' then
    -- Öneri alındı: aynı kaydın öteki açık önerileri kapanır
    update public.clinic_waitlist set status = 'booked', updated_at = now() where id = w and status = 'offered';
    update public.clinic_sessions set status = 'cancelled', status_at = now(), cancel_reason = 'Aile başka saati aldı', offer_expires_at = null, updated_at = now()
     where waitlist_id = w and status = 'offered' and id <> new.id;
  else
    -- Öneri geri çevrildi, iptal edildi ya da silindi: başka açık öneri yoksa aile listeye döner
    perform 1 from public.clinic_waitlist where id = w for update;   -- son iki öneri aynı anda kapanırsa ikincisi birinciyi görsün
    update public.clinic_waitlist set status = 'waiting', updated_at = now()
     where id = w and status = 'offered'
       and not exists (select 1 from public.clinic_sessions x where x.waitlist_id = w and x.status = 'offered' and x.offer_expires_at > now()
                                                                and x.id <> old.id);
  end if;
  return null;
end
$function$;

create or replace function public.clinic_target_behaviors_notify_family()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare l record; p record; n record; v_child text; v_ids jsonb; v_count integer;
begin
  -- işareti yalnız sunucu yazar: uzman sıfırlayıp aileye yeniden bildirim gönderemez, doldurup bildirimi bastıramaz
  if tg_op = 'INSERT' then new.family_notified_at := null; else new.family_notified_at := old.family_notified_at; end if;
  if new.family_notified_at is not null or new.archived or not new.parent_logging then return new; end if;
  select k.id, k.status, k.family_id, k.child_id into l from public.clinic_links k where k.id = new.link_id;
  if l.id is null or l.status <> 'active' then return new; end if;
  v_child := public.child_name(l.child_id);
  perform pg_advisory_xact_lock(hashtextextended('target_behavior:' || new.link_id::text, 0));   -- aynı anda eklenen iki davranış tek bildirimde toplansın
  for p in select id from public.profiles where family_id = l.family_id loop
    select x.id, x.data into n from public.notifications x
     where x.user_id = p.id and x.app = 'parent' and x.kind = 'target_behavior_added' and x.read_at is null
       and x.created_at > now() - interval '10 minutes' and x.data ->> 'link_id' = new.link_id::text
     order by x.id desc limit 1 for update;
    if n.id is not null then
      v_ids := coalesce(n.data -> 'behavior_ids', '[]'::jsonb) || to_jsonb(new.id);
      v_count := jsonb_array_length(v_ids);
      update public.notifications
         set title = left(format('Uzmanın %s için %s hedef davranış ekledi', v_child, v_count), 120),
             data = n.data || jsonb_build_object('behavior_ids', v_ids, 'count', v_count)
       where id = n.id;
    else
      perform public.notify(p.id, 'parent', 'target_behavior_added',
        format('Uzmanın %s için bir hedef davranış ekledi', v_child), 'Olay olduğunda Moyo''dan bildirebilirsin.',
        jsonb_build_object('behavior_id', new.id, 'behavior_ids', jsonb_build_array(new.id), 'link_id', new.link_id, 'count', 1),
        l.family_id, l.child_id);
    end if;
  end loop;
  new.family_notified_at := now();
  return new;
end $function$;

-- ---------------------------------------------------------------- 7) takvim kimliği ve belge silme sırası
create or replace function public.calendar_import_store(p_source uuid, p_events jsonb, p_from timestamp with time zone, p_to timestamp with time zone, p_error text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare src public.clinic_calendar_sources; v_n int := 0;
begin
  select * into src from public.clinic_calendar_sources where id = p_source;
  if src.id is null then return 0; end if;
  if p_error is not null then
    update public.clinic_calendar_sources set last_error = left(p_error, 200), last_synced_at = now() where id = p_source;
    return 0;
  end if;
  delete from public.clinic_external_events e
   where e.source_id = p_source and e.starts_at >= p_from and e.starts_at < p_to and e.session_id is null
     and not exists (select 1 from jsonb_array_elements(p_events) x
                     where left(x ->> 'uid', 300) = e.uid and (x ->> 'start')::timestamptz = e.starts_at);
  insert into public.clinic_external_events (source_id, clinician_id, clinic_id, uid, starts_at, ends_at, summary, synced_at)
  select p_source, src.clinician_id, src.clinic_id, left(x ->> 'uid', 300), (x ->> 'start')::timestamptz,
         greatest((x ->> 'end')::timestamptz, (x ->> 'start')::timestamptz), left(x ->> 'summary', 200), now()
  from jsonb_array_elements(p_events) x
  where x ->> 'uid' is not null and (x ->> 'start') is not null
  limit 1000
  on conflict (source_id, uid, starts_at) do update set ends_at = excluded.ends_at, summary = excluded.summary, synced_at = now();
  get diagnostics v_n = row_count;
  update public.clinic_calendar_sources set last_synced_at = now(), last_error = null where id = p_source;
  return v_n;
end $function$;

create or replace function public.clinician_verifications_trash()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
begin
  if tg_op = 'DELETE' then
    if old.status = 'pending' or old.file_path is not null then
      insert into public.storage_trash (bucket, path)
      select 'verify', y.yol from (select coalesce(old.file_path, old.clinician_id::text || '/' || old.id::text || '.pdf') as yol) y
       where not exists (select 1 from public.storage_trash s where s.bucket = 'verify' and s.path = y.yol);   -- onayda sıraya girmiş olabilir
    end if;
    return old;
  end if;
  if old.status = 'pending' and new.status <> 'pending' then
    insert into public.storage_trash (bucket, path)
    values ('verify', coalesce(old.file_path, old.clinician_id::text || '/' || old.id::text || '.pdf'));
    if new.status in ('auto_rejected', 'withdrawn') then new.file_path := null; end if;
  end if;
  return new;
end $function$;

-- ---------------------------------------------------------------- 8) kendiliğinden kapanan hatırlatma
create or replace function public.notifications_nudge_read()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
begin
  -- İş bitince bildirimi kendiliğinden kapatan tetikleyici (notifications_auto_read) açma sayılmaz
  if new.kind = 'nudge' and old.read_at is null and new.read_at is not null and pg_trigger_depth() = 1 then
    update public.nudge_log set opened_at = new.read_at where notification_id = new.id and opened_at is null;
  end if;
  return null;
end $function$;

-- ---------------------------------------------------------------- 9) panel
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
  wrote boolean := false;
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
    -- Konuşmadaki "Yeniden gönder" yalnız metni yollar: veri kopyası eksik gider ve gönderilmiş sayılırdı
    if old.op_id is distinct from p_op and exists (select 1 from public.approval_decisions d where d.id = old.op_id and d.attach) then
      raise exception 'Bu ileti veri kopyasıyla gider; "Onay bekleyenler" sayfasındaki karttan yeniden gönder'; end if;
    -- Kişi o iletiden sonra yazdıysa yeniden deneme talebin durumunu değiştirmez: yeni iletisi açık kalır
    wrote := exists (select 1 from public.support_messages m where m.request_id = r.id and m.direction = 'in' and m.created_at > old.created_at);
    if old.send_status = 'sent' then
      if coalesce(p_close, false) and r.status = 'answered' and not wrote then   -- yanıt gitmiş, kişi o günden beri yazmamış: kapatma isteği yerine gelir
        update public.support_requests set status = 'closed', handled_by = me, updated_at = now() where id = r.id;
        perform public.admin_log(me, 'support.reply', 'system', 'support:' || r.ref, 'Yanıt gitmişti, talep kapatıldı', jsonb_build_object('status', r.status), jsonb_build_object('status', 'closed'));
        r.status := 'closed';
      end if;
      return jsonb_build_object('message_id', old.id, 'to', r.email, 'subject', public.support_reply_subject(r.subject, r.ref),
                                'ref', r.ref, 'body', old.body, 'name', nullif(r.name, ''), 'already', true, 'status', r.status);
    end if;
    update public.support_messages set send_status = 'pending', send_error = null where id = old.id;
    mid := old.id; b := old.body;
    if wrote then st := r.status; end if;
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
                            'ref', r.ref, 'body', b, 'name', nullif(r.name, ''), 'status', st);
end $function$;

create or replace function public.admin_funnel_stages(p_product text, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
 SET statement_timeout TO '50s'
AS $function$
declare len integer := p_to - p_from + 1; k integer := case when p_product = 'child' then greatest(public.analysis_min_cell(), 10) else 1 end; res jsonb; st jsonb; big boolean; team integer; inner_n integer; lift jsonb;
begin
  perform public.admin_require();
  perform public.funnel_stage_check(p_product, p_from, p_to);
  perform public.funnel_stage_load(p_product, p_from, p_to, p_from - len);
  drop table if exists pg_temp.fr;
  create temp table fr on commit drop as select * from public.funnel_stage_rows(p_product, len);
  if p_product = 'child' and (select count(*) from pg_temp.fc c where c.per = 1) < k then
    return jsonb_build_object('product', p_product, 'from', p_from, 'to', p_to, 'min', k, 'small', true, 'steps', '[]'::jsonb);
  end if;
  select jsonb_build_object('store_impression', sum(s.impressions), 'store_page_view', sum(s.page_views), 'store_download', sum(s.downloads)) into st
    from public.store_funnel_daily s where s.product = p_product and s.day between p_from and p_to;
  -- yan adımın yanındaki fark: adımı ilk 14 günde yapanlarla yapmayanların son alışkanlık adımına ulaşma oranı (birliktelik; neden değil)
  with goal as (select case when p_product = 'clinic' then 'paid' else 'routine_w4' end as key, case when p_product = 'clinic' then 30 else 28 end as due),
  b as materialized (select c.id, c.at, exists (select 1 from pg_temp.fs s where s.id = c.id and s.key = goal.key) as hit from pg_temp.fc c cross join goal
          where c.at + make_interval(days => goal.due + case when c.per = 0 then len else 0 end) <= now()
            and not exists (select 1 from pg_temp.fs s where s.id = c.id and s.key = goal.key and s.at <= c.at + interval '14 days')),   -- ilk 14 günde zaten ulaşan karşılaştırmaya girmez
  x as (select d.key, s.id is not null as y, count(*)::numeric as n, count(*) filter (where b.hit)::numeric as h
          from public.funnel_stage_defs(p_product) d cross join b left join pg_temp.fs s on s.id = b.id and s.key = d.key and s.at <= b.at + interval '14 days' where not d.main and d.key not in ('renewed', 'cancel_opened', 'checkout_left', 'checkout_failed') group by 1, 2),
  z as (select y.key, y.n as n1, y.h as h1, w.n as n0, w.h as h0 from x y join x w on w.key = y.key and not w.y where y.y and y.n >= 20 and w.n >= 20 and (k = 1 or (y.h >= k and w.h >= k)))
  select coalesce(jsonb_object_agg(z.key, jsonb_build_object('with', round(100 * z.h1 / z.n1), 'without', round(100 * z.h0 / z.n0),
           'sure', coalesce(public.stat_p((z.h1 / z.n1 - z.h0 / z.n0) / nullif(sqrt((z.h1 + z.h0) / (z.n1 + z.n0) * (1 - (z.h1 + z.h0) / (z.n1 + z.n0)) * (1 / z.n1 + 1 / z.n0)), 0)), 1) < 0.01)), '{}'::jsonb) into lift from z;
  if p_product = 'clinic' then
    select count(*) filter (where not public.is_internal('clinic', c.clinic_id)), count(*) filter (where public.is_internal('clinic', c.clinic_id)) into team, inner_n from public.clinicians c
     where c.created_at >= p_from::timestamp at time zone 'Europe/Istanbul' and c.created_at < (p_to + 1)::timestamp at time zone 'Europe/Istanbul' and c.id not in (select x.id from pg_temp.fc x);
  end if;
  select jsonb_build_object('product', p_product, 'from', p_from, 'to', p_to, 'min', k, 'joined', jsonb_build_object('now', w.a / z.r * z.r, 'prev', case when w.b >= k then w.b / z.r * z.r end),
    'left_out', case when p_product = 'clinic' then jsonb_build_object('team', team, 'internal', inner_n) end,
    'steps', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key', d.key, 'stage', d.stage, 'label', d.label, 'main', d.main, 'hint', d.hint, 'due', nullif(d.due, 0),
        'state', case when d.key like 'store\_%' then case when st -> d.key = 'null'::jsonb then 'manual' else 'ok' end when f.ord is null then 'wait' when d.main and d.due > 0 and f.can = 0 then 'early' when f.n between 1 and k - 1 then 'few' else 'ok' end,
        'n', case when d.key like 'store\_%' then (st ->> d.key)::integer when f.n = 0 or f.n >= k then f.n / z.r * z.r end,
        'did', case when p_product <> 'child' then f.did end,
        'of_joined', case when d.key not like 'store\_%' and w.a > 0 and (f.n = 0 or f.n >= k) then case when k = 1 then round(100.0 * f.n / w.a, 1) else round(100.0 * (f.n / z.r) / (w.a / z.r)) end end,   -- çocukta yuvarlanmış sayılardan
        -- geçiş oranı: yalnız süresi dolanlar; çocukta geçemeyenler de 10'dan azsa gizli (fark çıkarılamasın)
        'passed', case when k = 1 and d.main and f.can >= 1 then f.from_prev end,   -- çocukta yalnız oran: sayılar yuvarlanır, tam sayı onlarla çelişirdi
        'pass', case when d.main and f.can >= greatest(k, 1) and (k = 1 or (f.from_prev >= k and (f.can - f.from_prev >= k or f.can = f.from_prev))) then round(100.0 * f.from_prev / f.can, case when k = 1 then 1 else 0 end) end,
        'can', case when d.main and f.can >= k then f.can / z.r * z.r end,
        'prev_pass', case when d.main and q.can >= greatest(k, 10) and (k = 1 or (q.from_prev >= k and (q.can - q.from_prev >= k or q.can = q.from_prev))) then round(100.0 * q.from_prev / q.can, case when k = 1 then 1 else 0 end) end,
        'prev_can', case when d.main and q.can >= greatest(k, 10) then q.can / z.r * z.r end,
        'prev_of_joined', case when not d.main and w.b >= greatest(k, 10) and (q.n = 0 or q.n >= k) then case when k = 1 then round(100.0 * q.n / w.b, 1) else round(100.0 * (q.n / z.r) / (w.b / z.r)) end end,
        'hours', case when f.did >= greatest(k, 3) then f.hours end,
        'stuck', case when k = 1 then f.stuck end, 'lift', lift -> d.key)) order by d.ord)
      from public.funnel_stage_defs(p_product) d left join pg_temp.fr f on f.key = d.key and f.per = 1 left join pg_temp.fr q on q.key = d.key and q.per = 0
     where p_product <> 'child' or d.key not like 'store\_%'),
    'cancel_reasons', case when p_product = 'clinic' then (select coalesce(jsonb_agg(jsonb_build_object('reason', y.reason, 'count', y.n) order by y.n desc, y.reason), '[]'::jsonb)
         from (select coalesce(nullif(e.props ->> 'reason', ''), 'none') as reason, count(distinct e.user_id) as n from public.app_events e
                where e.app = 'clinic' and e.event = 'membership.cancel_reason' and e.occurred_at >= p_from::timestamp at time zone 'Europe/Istanbul' and e.occurred_at < (p_to + 1)::timestamp at time zone 'Europe/Istanbul' group by 1) y) end) into res
    from (select count(*) filter (where c.per = 1)::integer as a, count(*) filter (where c.per = 0)::integer as b from pg_temp.fc c) w cross join (select case when k = 1 then 1 else 5 end as r) z;
  return res;
end $function$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 21/22 20261228200000_intake_therapists_removed.sql ====
-- "Çocuk şu uzmanlardan biriyle çalışıyor mu?" sorusu kalkar (Oguz, 28 Aralık 2026: "Hangi uzmanla çalışıyor > önerini uygula").
-- Neden: öneri sistemi bu yanıtı okumuyor (parent-app src/lib/recommendCore.ts), uzmana ve istatistiğe gitmiyor;
-- kullanılmayan çocuk verisini sormak KVKK md. 4/2 ölçülülük ilkesine ters. Yanıtların hepsi deneme hesaplarında.
-- 1) Var olan child_therapists yanıtları silinir.
-- 2) Eski bir uygulama sürümü yine gönderirse satır yazılmaz, hata da verilmez (kaldırılan sağlık sorularıyla aynı yol).
--    Tetikleyici intake_answers_guard'dan önce çalışır (ad sırası); null dönünce satır yazılmaz.
-- Çocuk profilindeki works_with alanı bundan sonra hep boş kalır; işlevlerdeki anahtar listeleri zararsızdır,
-- bir sonraki profil değişikliğinde temizlenir. Tekrar çalıştırılabilir.

create or replace function public.intake_answers_drop_removed() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (tg_op = 'INSERT' and new.question_key = 'child_therapists')
     or (tg_op = 'UPDATE' and old.question_key = 'child_therapists') then
    return null;
  end if;
  return new;
end $$;
revoke execute on function public.intake_answers_drop_removed() from public, anon, authenticated;

drop trigger if exists intake_answers_drop_removed on public.intake_answers;
create trigger intake_answers_drop_removed before insert or update on public.intake_answers
  for each row execute function public.intake_answers_drop_removed();

delete from public.intake_answers where question_key = 'child_therapists';

-- ==== 22/22 20261228900000_leikki_name.sql ====
-- Ürün adı Leikki oldu (Oguz, 28 Aralık 2026): bildirim, hatırlatma, hazır yanıt ve panel metinlerinde görünen ad ve adres.
-- Moyo → Leikki · Moyo Mercek → Leikki Uzman · Moyo Oyun → Leikki Oyun · moyoapp.com.tr → leikki.com.tr; ekler ünlü uyumuna göre
-- (Moyo'da → Leikki'de, Mercek'te → Uzman'da).
-- İç adlar değişmez: site anahtarları 'moyo' ve 'mercek', moyo.* oturum ayarları, x-moyo-* başlıkları, tablo, işlev ve bayrak adları.
-- Geçmiş kayıtlara (gönderilmiş bildirim, destek yazışması, günlük) dokunulmaz. legal_documents yasal metin paketinde değişir.
-- En son çalıştırılır. Tekrar çalıştırılabilir: sonradan eski adla gelen bir işlev olursa yeniden çalıştırmak yeter.

create or replace function pg_temp.yeni_ad(s text) returns text language plpgsql immutable as $$
declare
  e text[];
begin
  if s is null or s !~ 'Moyo|Mercek|moyoapp\.com\.tr' then return s; end if;
  s := regexp_replace(s, '\m(Moyo |Leikki )?Mercek\M', 'Leikki Mercek', 'g');   -- yalın "Mercek" de tam adıyla
  foreach e slice 1 in array array[
    ['te','da'], ['ten','dan'], ['in','ın'], ['i','ı'], ['e','a'], ['teki','daki'], ['tekiler','dakiler'], ['le','la'], ['ti','dı']] loop
    s := regexp_replace(s, '\mMercek(''''|''|’)' || e[1] || '\M', 'Uzman\1' || e[2], 'g');
  end loop;
  s := regexp_replace(s, '\mMercek\M', 'Uzman', 'g');
  foreach e slice 1 in array array[
    ['ya','ye'], ['da','de'], ['dan','den'], ['nun','nin'], ['yu','yi'], ['daki','deki'], ['dakiler','dekiler'], ['yla','yle'], ['ydu','ydi']] loop
    s := regexp_replace(s, '\mMoyo(''''|''|’)' || e[1] || '\M', 'Leikki\1' || e[2], 'g');
  end loop;
  s := regexp_replace(s, '\mMoyo Ebeveyn\M', 'Leikki', 'g');
  s := regexp_replace(s, '\mMoyo\M', 'Leikki', 'g');
  return replace(s, 'moyoapp.com.tr', 'leikki.com.tr');
end $$;

do $$
declare
  f record;
  n integer := 0;
begin
  for f in
    select p.oid, pg_get_functiondef(p.oid) as def
    from pg_proc p
    where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.prosrc ~ 'Moyo|Mercek|moyoapp\.com\.tr'
      and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
    order by p.proname
  loop
    execute pg_temp.yeni_ad(f.def);
    n := n + 1;
  end loop;
  raise notice 'Adı değişen işlev: %', n;
end $$;

-- Bizim alan adlarımız (yeni ve eski, alt alan adlarıyla): otomatik yanıt ve ekip uyarısı buraya gitmez (döngü)
create or replace function public.support_own_domain(p_email text)
returns boolean language sql immutable set search_path = '' as $$
  select coalesce(rtrim(lower(btrim(p_email)), '.') ~ '@([a-z0-9-]+\.)*(leikki|moyoapp)\.com\.tr$', false)
$$;

update public.nudge_rules set title = pg_temp.yeni_ad(title), body = pg_temp.yeni_ad(body)
  where title ~ 'Moyo|Mercek|moyoapp' or body ~ 'Moyo|Mercek|moyoapp';
update public.support_canned_replies set title = pg_temp.yeni_ad(title), body = pg_temp.yeni_ad(body)
  where title ~ 'Moyo|Mercek|moyoapp' or body ~ 'Moyo|Mercek|moyoapp';
update public.insight_rules set note = pg_temp.yeni_ad(note) where note ~ 'Moyo|Mercek|moyoapp';
update public.feature_flags set description = left(pg_temp.yeni_ad(description), 200) where description ~ 'Moyo|Mercek|moyoapp';

notify pgrst, 'reload schema';

commit;
select 'Tamam: 22 dosyanın hepsi uygulandı' as sonuc;
