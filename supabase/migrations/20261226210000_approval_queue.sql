-- =====================================================================
-- Onay kuyruğu: yazılı talep gelince panel işi ve e-postayı hazırlar, owner onaylamadan hiçbir şey değişmez ve gitmez
-- Oguz kararı 26 Aralık 2026 (14.31 istek, 14.53 önizleme onayı: "uygundur devam birleştir").
-- İkinci bir liste yoktur: kuyruk, açık destek taleplerinden (support_requests) ve uygulama içi KVKK başvurularından
--   (kvkk_requests) her okumada hesaplanır. Yalnız kararlar (approval_decisions) ve ihlal envanteri (breach_log) yazılır.
-- Akış: panel admin_approval_apply → (işi yapar, kararı yazar) → Edge Function `support` (/reply ya da /export) e-postayı gönderir.
--   E-posta gitmezse talep "e-posta gitmedi" olarak kuyrukta kalır.
-- Süre: yasal taleplerde ulaştığı andan 30 gün (KVKK md. 13/2), ihlal şüphesinde öğrenmeden 72 saat (hukuk/43).
-- Kimlik: düzeltme, silme ve kopya için "Bu talebi siz mi gönderdiniz?" sorusuna kayıtlı adresten doğrulanmış (auth=pass) yanıt
--   gerekir. Formdan gelen talepte tek soru yeter: yanıt hem yazılı istek hem teyittir (eskiden ikinci soru gerekiyordu).
-- "Kaydın düzeltildi" uygulama bildirimi artık kendiliğinden gitmez; owner onayda işaretlerse gider.
-- Dış yapay zekâ yok: tür, talebin konusundan ve metindeki sözcüklerden anlaşılır; owner değiştirebilir.
-- Önce 20261226190000_support_access_no_notice.sql. Tekrar çalıştırılabilir. Test: supabase/test/test_approval_queue.sql
-- =====================================================================

do $$ begin
  if to_regclass('public.support_suggestion_optouts') is null or to_regprocedure('public.clinic_report_system_part(jsonb)') is null then
    raise exception 'Önce 20261226160000 … 20261226190000 dosyaları çalışmalı';
  end if;
end $$;

-- =====================================================================
-- 1. Alanlar ve tablolar
-- =====================================================================
alter table public.support_requests add column if not exists approval_kind text;
alter table public.support_requests add column if not exists approval_kind_at timestamptz;   -- seçim yalnız o talep için geçerli
alter table public.kvkk_requests add column if not exists approval_kind text;
do $$ declare t text; begin
  foreach t in array array['support_requests', 'kvkk_requests'] loop
    execute format('alter table public.%I drop constraint if exists %I', t, t || '_approval_kind_check');
    execute format('alter table public.%I add constraint %I check (approval_kind in (''correct'', ''delete'', ''access'', ''info'', ''object'', ''clinic'', ''breach'', ''reply''))', t, t || '_approval_kind_check');
  end loop;
end $$;
-- Uygulama içi başvurunun e-posta konuşması (yanıt ya da kimlik sorusu gidince açılır)
alter table public.support_requests add column if not exists kvkk_request_id uuid references public.kvkk_requests (id) on delete set null;
create unique index if not exists support_requests_kvkk_request_key on public.support_requests (kvkk_request_id) where kvkk_request_id is not null;

create table if not exists public.approval_decisions (
  id          uuid primary key default gen_random_uuid(),
  request_id  uuid references public.support_requests (id) on delete cascade,
  ref         text not null check (char_length(ref) <= 20),
  kind        text not null check (kind in ('correct', 'delete', 'access', 'info', 'object', 'clinic', 'breach', 'reply')),
  decision    text not null check (decision in ('approve', 'reject', 'ask')),
  done        text not null check (char_length(done) <= 200),     -- yapılan iş, kişisel veri yazılmaz
  mail        text not null check (char_length(mail) between 1 and 20000),
  attach      boolean not null default false,                      -- veri kopyası e-postaya eklenir
  subject_user uuid,                                               -- kopyası verilecek kişi (yalnız attach)
  admin_id    uuid not null,
  decided_at  timestamptz not null default now()
);
create index if not exists approval_decisions_request on public.approval_decisions (request_id, decided_at desc);
create index if not exists approval_decisions_recent on public.approval_decisions (decided_at desc);
alter table public.approval_decisions enable row level security;
revoke all on public.approval_decisions from public, anon, authenticated;

-- İhlal envanteri (hukuk/43 §9): bildirim gerekmese bile her olay yazılır; 5 yıl saklanır
create sequence if not exists public.breach_log_no;
revoke all on sequence public.breach_log_no from public, anon, authenticated;
create table if not exists public.breach_log (
  id           uuid primary key default gen_random_uuid(),
  no           text not null unique,
  request_id   uuid references public.support_requests (id) on delete set null,
  learned_at   timestamptz not null default now(),
  due_at       timestamptz not null default now() + interval '72 hours',
  what         text not null default '' check (char_length(what) <= 3000),
  data_kinds   text not null default '' check (char_length(data_kinds) <= 1000),
  people       integer check (people between 0 and 10000000),
  severity     text not null default 'high' check (severity in ('high', 'medium', 'low')),
  measures     text not null default '' check (char_length(measures) <= 3000),
  outcome      text check (outcome in ('reported', 'not_needed')),
  outcome_note text check (char_length(outcome_note) <= 1000),
  closed_at    timestamptz,
  admin_id     uuid not null,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  constraint breach_log_closed check ((closed_at is null) = (outcome is null))
);
create index if not exists breach_log_open on public.breach_log (due_at) where closed_at is null;
alter table public.breach_log enable row level security;
revoke all on public.breach_log from public, anon, authenticated;

-- =====================================================================
-- 2. Tür tahmini ve kimlik durumu
-- =====================================================================
create or replace function public.approval_plain(p text)
returns text language sql immutable set search_path = '' as $$
  select translate(lower(replace(replace(coalesce(p, ''), 'İ', 'i'), 'I', 'ı')), 'çğıöşüâî', 'cgiosuai')
$$;
revoke execute on function public.approval_plain(text) from public, anon, authenticated;

-- 'unknown': KVKK konulu ama türü anlaşılmadı, owner seçer. Yasal olmayan her şey 'reply'.
create or replace function public.approval_guess(p_topic text, p_text text)
returns text language plpgsql immutable set search_path = '' as $$
declare t text := regexp_replace(public.approval_plain(p_text), '\s+', ' ', 'g'); kvkk boolean := p_topic = 'privacy';
begin
  if t ~ '(\mveri[a-z]*.{0,20}\msiz(d|int)|\msizinti|ele gecir|hesab[a-z]*.{0,20}\mcalin|hesabima (biri|baskasi|izinsiz)|\mbaska(si|lari|\s+(bir\s+)?(aile|cocu|kisi|kullanici|ebeveyn))[a-z]*.{0,40}\m(veri|kayd|kayit|cocu|bilgi)[a-z]*.{0,20}\m(gor(uyor|unuyor|dum|duk|ebiliyor)|gel(di|iyor|mis)|cik(ti|iyor|mis))|izinsiz (giris|gir|eris)|yetkisiz)' then
    return 'breach';
  elsif t ~ '\muzman[a-z]*.{0,12}\m(not|kayd|kayit|rapor|yazdi)' and (kvkk or t ~ '\m(sil|duzelt|kopya|gormek)') then
    return 'clinic';
  elsif t ~ '\m(hesab|hesap|uyelig|veri|kayit|kayd|bilgi)[a-z]*.{0,80}\m(silin(mesi|sin|ebil)|silme(k|niz|sini)|sil(er|ebilir|ip|elim|in)?\M|kaldirilma|kaldirin|kaldirir)'
        and t !~ '(silinmis|silindi|yanlislikla sil|kayboldu)' then
    return 'delete';
  elsif t ~ '(\mverileri[a-z]*.{0,60}(\mkopya|\mdokum|\mgonder|\malmak|\mindir)|(\mkopya|\mdokum)[a-z]*.{0,40}(\misti|\mgonder|\malmak|\mrica))' then
    return 'access';
  elsif t ~ '(\mitiraz|\mriza[a-z]*.{0,30}\mgeri|\mizn[a-z]*.{0,30}\m(geri|iptal|kaldir)|islenmesi[a-z]* isteme|\m(istatisti|oneri)[a-z]*.{0,40}\m(isteme|kapat|cikar))' and (kvkk or t !~ '\miade') then
    return 'object';
  elsif t ~ '(\myanlis(?!likla)[a-z]*.{0,20}\m(yaz|gir|kayd|kayit|ol)|\mduzelt|\mdegil\M.{0,80}\mol(acak|mali|sun)|\myerine\M.{0,60}\mol(acak|mali|sun)|\mdiye kalmis\M.{0,80}\mol(acak|mali|sun))'
        and (kvkk or t ~ '(\mdogum|\mad(i|ini|im)\M|\misim|\mismi|\mrutin|\mtarih)') then
    return 'correct';
  elsif kvkk and t ~ '(hangi (veri|bilgi)|\mkime(lere)? aktar|\mkimlerle payla|\mne kadar sakl)' then
    return 'info';
  end if;
  return case when kvkk then 'unknown' else 'reply' end;
end $$;
revoke execute on function public.approval_guess(text, text) from public, anon, authenticated;

create or replace function public.approval_legal(p_kind text)
returns boolean language sql immutable set search_path = '' as $$ select p_kind in ('correct', 'delete', 'access', 'info', 'object', 'clinic', 'unknown') $$;
revoke execute on function public.approval_legal(text) from public, anon, authenticated;

create or replace function public.approval_ask_line(p_body text)
returns boolean language sql immutable set search_path = '' as $$ select coalesce(p_body, '') ilike '%bu talebi siz mi gönderdiniz%' $$;
revoke execute on function public.approval_ask_line(text) from public, anon, authenticated;

-- Kimlik durumu (var olan işlev): soru, ilk gelen iletiden sonra sorulmuşsa sayılır; formdan gelen talepte tek soru yeter.
create or replace function public.support_edit_state(p_request uuid, p_email text)
returns jsonb language sql stable security definer set search_path = '' as $$
  with m as (select x.id, x.created_at, coalesce(x.sent_at, x.created_at) as at, x.direction,
                    x.direction = 'in' and x.auth = 'pass' and lower(btrim(x.from_email)) = lower(btrim(p_email)) as own,
                    x.direction = 'out' and not x.auto and x.send_status = 'sent' and public.approval_ask_line(x.body) as ask
               from public.support_messages x where x.request_id = p_request),
  f as (select min(created_at) as at from m where direction = 'in'),
  w as (select min(created_at) as at from m where own),
  a as (select max(m.at) as at from m, f where m.ask and m.at > f.at),          -- son sorulan soru geçerlidir
  c as (select m.id, m.created_at as at from m, a where m.own and m.created_at > a.at order by m.created_at limit 1)
  select jsonb_build_object('written_at', (select at from w), 'asked_at', (select at from a), 'answered_at', (select at from c), 'answer_id', (select id from c))
$$;
revoke execute on function public.support_edit_state(uuid, text) from public, anon, authenticated;

-- Bir destek talebinin kuyruktaki hâli.
--   Talep = son karardan (onay ya da ret) sonra gelen iletiler; süre onların ilk yasal olanından işler, ara yanıt süreyi yenilemez.
--   Kimlik = son yanıtımızdan sonraki iletiler için sorulur; ara yanıttan sonra yeni ileti gelirse yeniden sorulur.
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
   where m.request_id = r.id and m.direction = 'out' and not m.auto and m.send_status = 'sent' and public.approval_ask_line(m.body) and coalesce(m.sent_at, m.created_at) > first_in;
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
                   when k = 'access' then ans.id is not null or q.id is not null
                   when k = 'object' then own or q.id is not null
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
  return jsonb_build_object('source', 'support', 'id', r.id, 'ref', r.ref, 'app', r.app, 'channel', case when q.id is not null then 'app' else r.channel end,
    'kind', k, 'guess', guess, 'state', st, 'created_at', base_in, 'due_at', due, 'seen_at', r.last_message_at, 'status', r.status,
    'user_id', uid, 'account', acc, 'family_id', fam, 'own', own, 'asked_at', asked, 'answered_at', ans.created_at, 'denied', denied, 'unclear', unclear, 'unproven', unproven,
    'text', body, 'answer', left(ans.body, 1000), 'later', later, 'email', r.email, 'name', nullif(r.name, ''), 'subject', r.subject,
    'decision', case when pending then jsonb_build_object('id', d.id, 'kind', d.kind, 'decision', d.decision, 'done', d.done, 'mail', d.mail, 'attach', d.attach, 'decided_at', d.decided_at) end);
end $$;
revoke execute on function public.approval_state(uuid) from public, anon, authenticated;

-- Uygulama içi KVKK başvurusu (kişi giriş yapmış durumda yazar). E-posta konuşması açıldıysa kuyrukta o görünür.
create or replace function public.approval_state_kvkk(p_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare q public.kvkk_requests%rowtype; guess text; k text; acc text; fam uuid; mail text;
begin
  select * into q from public.kvkk_requests where id = p_id;
  if not found then return null; end if;
  guess := case q.kind when 'third_parties' then 'info' when 'damages' then 'unknown' when 'other' then public.approval_guess('privacy', q.detail) else q.kind end;
  k := coalesce(q.approval_kind, guess);
  acc := case when q.user_id is null then 'none' else public.account_kind(q.user_id) end;
  if acc = 'parent' then select p.family_id into fam from public.profiles p where p.id = q.user_id; end if;
  mail := coalesce((select u.email::text from auth.users u where u.id = q.user_id), q.email);
  return jsonb_build_object('source', 'kvkk', 'id', q.id, 'ref', 'K-' || upper(left(q.id::text, 6)), 'app', q.app, 'channel', q.channel,
    'kind', k, 'guess', guess, 'state', case when k = 'unknown' then 'choose' when k in ('correct', 'delete') then 'ask' when q.channel <> 'app' and k in ('access', 'object') then 'ask' else 'ready' end,
    'created_at', q.received_at, 'due_at', case when k = 'breach' then q.received_at + interval '72 hours' else q.due_at end, 'seen_at', q.updated_at, 'status', q.status,
    'user_id', q.user_id, 'account', acc, 'family_id', fam, 'own', q.channel = 'app', 'asked_at', null, 'answered_at', null, 'denied', false, 'unclear', false, 'unproven', false,
    'text', coalesce(nullif(btrim(q.detail), ''), '(Açıklama yazılmamış)'), 'answer', null, 'later', null, 'email', mail, 'name', null,
    'subject', case q.kind when 'info' then 'Bilgi talebi' when 'access' then 'Verinin kopyası' when 'correct' then 'Düzeltme talebi' when 'delete' then 'Silme talebi'
                    when 'object' then 'İtiraz' when 'third_parties' then 'Aktarılan kişiler' when 'damages' then 'Zarar giderimi' else 'Başvuru' end, 'decision', null);
end $$;
revoke execute on function public.approval_state_kvkk(uuid) from public, anon, authenticated;

create or replace function public.approval_of(p_source text, p_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare s jsonb;
begin
  if p_source = 'support' then s := public.approval_state(p_id);
  elsif p_source = 'kvkk' then s := public.approval_state_kvkk(p_id);
  else raise exception 'Geçersiz kaynak'; end if;
  if s is null then raise exception 'Talep bulunamadı'; end if;
  return s;
end $$;
revoke execute on function public.approval_of(text, uuid) from public, anon, authenticated;

-- =====================================================================
-- 3. Panel: liste ve ayrıntı (yalnız owner, iki adımlı giriş)
-- =====================================================================
create or replace function public.admin_approvals()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); items jsonb; waiting integer; done jsonb; breaches jsonb;
begin
  with s as (
    select public.approval_state(r.id) as x from public.support_requests r
     where r.status in ('new', 'in_progress')
        or (r.status in ('answered', 'closed') and r.last_message_at > now() - interval '45 days'
            and exists (select 1 from public.support_messages m where m.request_id = r.id and m.direction = 'out' and public.approval_ask_line(m.body)))
        or exists (select 1 from public.approval_decisions d where d.request_id = r.id and d.decided_at > now() - interval '45 days' and r.status <> 'spam'
                     and not exists (select 1 from public.support_messages m where m.request_id = r.id and m.direction = 'out' and not m.auto
                                       and m.send_status = 'sent' and m.created_at >= d.decided_at))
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
           exists (select 1 from public.support_messages m where m.request_id = d.request_id and m.direction = 'out' and not m.auto and m.send_status = 'sent' and m.created_at >= d.decided_at) as mailed
      from public.approval_decisions d order by d.decided_at desc limit 50) z;
  select coalesce(jsonb_agg(x order by (x ->> 'due_at')::timestamptz nulls last, x ->> 'created_at'), '[]'::jsonb) into items from jsonb_array_elements(breaches || items) x;
  return jsonb_build_object('items', items, 'waiting', waiting, 'done', done, 'support_open', public.panel_gate_open('support'));
end $$;
revoke execute on function public.admin_approvals() from public, anon;
grant execute on function public.admin_approvals() to authenticated;

create or replace function public.admin_approval_detail(p_source text, p_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); s jsonb; uid uuid; fam uuid;
begin
  if p_source = 'breach' then
    return (select jsonb_build_object('source', 'breach', 'id', b.id, 'ref', b.no, 'kind', 'breach', 'state', 'open', 'created_at', b.learned_at, 'due_at', b.due_at, 'seen_at', b.updated_at,
                    'request_id', b.request_id, 'breach', to_jsonb(b) - 'admin_id') from public.breach_log b where b.id = p_id);
  end if;
  s := public.approval_of(p_source, p_id); uid := (s ->> 'user_id')::uuid; fam := (s ->> 'family_id')::uuid;
  return s || jsonb_build_object(
    'support_open', public.panel_gate_open('support'),
    'request_id', case when p_source = 'support' then p_id end,
    'only_parent', fam is not null and not exists (select 1 from public.profiles p where p.family_id = fam and p.id <> uid),
    'paid', fam is not null and coalesce(public.family_access_of(fam) ->> 'state', '') = 'premium',
    'suggestions_on', uid is not null and not exists (select 1 from public.support_suggestion_optouts o where o.user_id = uid),
    'marketing_on', uid is not null and public.marketing_consent_state(uid, case when s ->> 'account' = 'clinician' then 'clinic' else 'parent' end));
end $$;
revoke execute on function public.admin_approval_detail(text, uuid) from public, anon;
grant execute on function public.admin_approval_detail(text, uuid) to authenticated;

-- Düzeltilebilecek kayıtlar: yalnız seçilen alan, yalnız kimliği doğrulanmış düzeltme talebinde; her okuma denetim kaydına yazılır.
-- Davranış kayıtları burada yoktur, aile sayfasındaki destek kaydından düzeltilir.
create or replace function public.admin_approval_targets(p_id uuid, p_field text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); s jsonb := public.approval_of('support', p_id); fam uuid; uid uuid; o jsonb;
begin
  perform public.panel_gate('support');
  if s ->> 'kind' <> 'correct' or s ->> 'state' <> 'ready' or (s ->> 'denied')::boolean then raise exception 'Kayıtlar yalnız kimliği doğrulanmış düzeltme talebinde görünür'; end if;
  fam := (s ->> 'family_id')::uuid; uid := (s ->> 'user_id')::uuid;
  if fam is null then raise exception 'Bu adres kayıtlı bir ebeveyne ait değil'; end if;
  o := case p_field
    when 'child.name' then (select jsonb_agg(jsonb_build_object('entity', 'child', 'id', c.id, 'field', 'name', 'label', c.name, 'value', c.name) order by c.name) from public.children c where c.family_id = fam)
    when 'child.birthday' then (select jsonb_agg(jsonb_build_object('entity', 'child', 'id', c.id, 'field', 'birthday', 'label', c.name, 'value', c.birthday) order by c.name) from public.children c where c.family_id = fam)
    when 'parent.name' then (select jsonb_agg(jsonb_build_object('entity', 'parent', 'id', p.id, 'field', 'name', 'label', 'Ebeveyn', 'value', p.name)) from public.profiles p where p.id = uid)
    when 'routine.title' then (select jsonb_agg(jsonb_build_object('entity', 'routine', 'id', t.id, 'field', 'title', 'label', t.title, 'value', t.title) order by t.title) from public.tasks t where t.family_id = fam)
  end;
  if p_field not in ('child.name', 'child.birthday', 'parent.name', 'routine.title') then raise exception 'Bu alan buradan düzeltilemez'; end if;
  perform public.admin_log(me, 'approval.targets', 'family', fam::text, 'Ebeveynin yazılı düzeltme talebi ' || (s ->> 'ref'), null, jsonb_build_object('ref', s ->> 'ref', 'field', p_field));
  return coalesce(o, '[]'::jsonb);
end $$;
revoke execute on function public.admin_approval_targets(uuid, text) from public, anon;
grant execute on function public.admin_approval_targets(uuid, text) to authenticated;

create or replace function public.admin_approval_kind_set(p_source text, p_id uuid, p_kind text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); s jsonb := public.approval_of(p_source, p_id);
begin
  if p_kind is null or p_kind not in ('correct', 'delete', 'access', 'info', 'object', 'clinic', 'breach', 'reply') then raise exception 'Türü seç'; end if;
  if p_source = 'support' then update public.support_requests set approval_kind = p_kind, approval_kind_at = now() where id = p_id;
  else update public.kvkk_requests set approval_kind = p_kind where id = p_id; end if;
  perform public.admin_log(me, 'approval.kind', 'system', s ->> 'ref', 'Talebin türü seçildi', jsonb_build_object('kind', s ->> 'kind'), jsonb_build_object('kind', p_kind));
end $$;
revoke execute on function public.admin_approval_kind_set(text, uuid, text) from public, anon;
grant execute on function public.admin_approval_kind_set(text, uuid, text) to authenticated;

-- =====================================================================
-- 4. Karar: işi yapar ve yazar; e-postayı panel ardından Edge Function ile gönderir
-- =====================================================================
-- p_work: düzeltme {entity, id, field, old, new, notify} · silme {confirm: 'SİL'} · itiraz {setting: 'suggestions' | 'marketing' | 'none'}
--         ihlal {what} · ötekiler {}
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
    values (public.support_new_ref(), s ->> 'app', 'privacy', lower(s ->> 'email'), '', left('Uygulama içi başvuru: ' || (s ->> 'text'), 3000), 'in_progress', 'form',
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
      values (bno, rid, (s ->> 'created_at')::timestamptz, (s ->> 'created_at')::timestamptz + interval '72 hours', left(btrim(w ->> 'what'), 3000), me);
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
revoke execute on function public.admin_approval_apply(text, uuid, text, text, jsonb, text, timestamptz) from public, anon;
grant execute on function public.admin_approval_apply(text, uuid, text, text, jsonb, text, timestamptz) to authenticated;

-- Veri kopyası: Edge Function `support` /export çağırır (owner'ın oturumuyla). Yalnız onaylanmış ve e-postası henüz gitmemiş kararda.
create or replace function public.admin_approval_export(p_request uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); d public.approval_decisions%rowtype;
begin
  select * into d from public.approval_decisions where request_id = p_request order by decided_at desc limit 1;
  if d.id is null or not d.attach or d.subject_user is null then raise exception 'Bu talepte onaylanmış veri kopyası yok'; end if;
  if exists (select 1 from public.support_messages m where m.request_id = p_request and m.direction = 'out' and not m.auto and m.send_status = 'sent' and m.created_at >= d.decided_at) then
    raise exception 'Kopya gönderilmiş'; end if;
  if not exists (select 1 from public.support_requests r join auth.users u on lower(u.email::text) = lower(btrim(r.email)) where r.id = p_request and u.id = d.subject_user) then
    raise exception 'Hesabın adresi değişmiş; kopya gönderilmez'; end if;
  return public.admin_user_export(d.subject_user, 'Yazılı talep ' || d.ref || ' (onay kuyruğu)');
end $$;
revoke execute on function public.admin_approval_export(uuid) from public, anon;
grant execute on function public.admin_approval_export(uuid) to authenticated;

-- =====================================================================
-- 5. İhlal envanteri: ayrıntıyı doldurma ve kapatma
-- =====================================================================
create or replace function public.admin_breach_save(p_id uuid, p_fields jsonb, p_outcome text, p_outcome_note text, p_seen timestamptz)
returns void language plpgsql security definer set search_path = '' as $$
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
    measures = left(btrim(coalesce(f ->> 'measures', measures)), 3000), outcome = p_outcome, outcome_note = left(nullif(btrim(coalesce(p_outcome_note, '')), ''), 1000),
    closed_at = case when p_outcome is not null then now() end, admin_id = me, updated_at = clock_timestamp()
   where id = p_id;
  perform public.admin_log(me, case when p_outcome is null then 'breach.save' else 'breach.close' end, 'system', b.no, coalesce(nullif(btrim(p_outcome_note), ''), 'Olay kaydı güncellendi'), null, jsonb_build_object('outcome', p_outcome));
end $$;
revoke execute on function public.admin_breach_save(uuid, jsonb, text, text, timestamptz) from public, anon;
grant execute on function public.admin_breach_save(uuid, jsonb, text, text, timestamptz) to authenticated;

-- =====================================================================
-- 6. Var olan işlevler: düzeltmede kendiliğinden bildirim yok; gece temizliği
-- =====================================================================
do $$
declare d text := pg_get_functiondef('public.admin_support_edit(uuid, text, uuid, text, text, text, boolean, text)'::regprocedure); i integer; j integer;
begin
  i := position(E'\n  if first then' in d);
  if i = 0 then
    if position('Kaydın düzeltildi' in d) > 0 then raise exception 'admin_support_edit beklenen biçimde değil; elle güncellenmeli'; end if;
    return;   -- önceden uygulanmış
  end if;
  j := position('end if;' in substr(d, i));
  if position('Kaydın düzeltildi' in substr(d, i, j)) = 0 then raise exception 'admin_support_edit beklenen biçimde değil; elle güncellenmeli'; end if;
  d := left(d, i - 1) || substr(d, i + j + 6);
  execute d;
end $$;

create or replace function public.support_access_prune()
returns integer language plpgsql security definer set search_path = '' as $$
declare n integer; k integer; b integer;
begin
  perform set_config('moyo.support_edits_maintenance', 'on', true);
  delete from public.support_edits where edited_at < now() - interval '3 years';
  get diagnostics n = row_count;
  perform set_config('moyo.support_edits_maintenance', '', true);
  delete from public.support_access where opened_at < now() - interval '3 years';
  get diagnostics k = row_count;
  delete from public.breach_log where closed_at < now() - interval '5 years';   -- hukuk/42 satır 26
  get diagnostics b = row_count;
  return n + k + b;
end $$;
revoke execute on function public.support_access_prune() from public, anon, authenticated;
grant execute on function public.support_access_prune() to service_role;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
