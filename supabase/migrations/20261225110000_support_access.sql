-- =====================================================================
-- Panel: aile grupları ve destek erişimi (KAPALI gelir)
-- Kullanıcı isteği 24 Aralık 2026; plan https://claude.ai/artifact/1yL5g3P6Pey14H4gvat1g4
-- Kural (sozlesme/admin.md "Aile grupları ve destek erişimi"):
--   * Hiçbiri, yeni yasal metinler yayımlanmadan açılamaz: app_config.panel_access.legal_ready yalnız metin yayın SQL'inde true olur.
--   * Destek: yalnız owner, talep numarası + gerekçe, 60 dakika, talebi yazan kişi o ailenin ebeveyni olmalı.
--   * Düzeltme: kayıtlı adresten doğrulanmış e-posta + "bu talebi siz mi gönderdiniz" sorusuna aynı adresten yanıt.
--   * Mesaj, ses, fotoğraf, tanışma yanıtları ve uzman kaydı burada hiç dönmez.
-- Önce 20261225090000_analysis.sql. Tekrar çalıştırılabilir. Test: supabase/test/test_support_access.sql
-- =====================================================================

-- ---------------------------------------------------------------- 1. anahtar
insert into public.app_config (key, value)
values ('panel_access', '{"legal_ready": false, "segments": false, "support": false, "clinician": false}'::jsonb) on conflict (key) do nothing;

create or replace function public.panel_gate_open(p_key text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select (c.value -> 'legal_ready') = 'true'::jsonb and (c.value -> p_key) = 'true'::jsonb
                     from public.app_config c where c.key = 'panel_access'), false)
$$;
revoke execute on function public.panel_gate_open(text) from public, anon, authenticated;

create or replace function public.panel_gate(p_key text)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.panel_gate_open(p_key) then
    raise exception 'Bu bölüm kapalı: yeni yasal metinler yayımlanınca açılır' using errcode = 'P0001', hint = 'legal_pending';
  end if;
end $$;
revoke execute on function public.panel_gate(text) from public, anon, authenticated;

create or replace function public.admin_panel_access()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  return (select jsonb_build_object('legal_ready', (c.value -> 'legal_ready') = 'true'::jsonb, 'segments', public.panel_gate_open('segments'),
                                    'support', public.panel_gate_open('support'), 'clinician', public.panel_gate_open('clinician'))
            from public.app_config c where c.key = 'panel_access');
end $$;
revoke execute on function public.admin_panel_access() from public, anon;
grant execute on function public.admin_panel_access() to authenticated;

create or replace function public.admin_panel_access_set(p_key text, p_on boolean, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); v jsonb;
begin
  if p_key is null or p_key not in ('segments', 'support', 'clinician') or p_on is null then raise exception 'Geçersiz istek'; end if;
  select value into v from public.app_config where key = 'panel_access' for update;
  if p_on and (v -> 'legal_ready') is distinct from 'true'::jsonb then
    raise exception 'Yeni yasal metinler yayımlanmadan açılamaz' using errcode = 'P0001', hint = 'legal_pending';
  end if;
  update public.app_config set value = jsonb_set(v, array[p_key], to_jsonb(p_on)), updated_at = now() where key = 'panel_access';
  perform public.admin_log(me, 'panel_access.set', 'config', 'panel_access.' || p_key, p_reason, jsonb_build_object('on', v -> p_key), jsonb_build_object('on', p_on));
end $$;
revoke execute on function public.admin_panel_access_set(text, boolean, text) from public, anon;
grant execute on function public.admin_panel_access_set(text, boolean, text) to authenticated;

-- ---------------------------------------------------------------- 2. aile grupları
-- Yalnız aile düzeyi: kayıt tarihi, ebeveynin girdiği günler, çocuk eklendi mi, oyun bağlandı mı.
-- Uzman bağlantısı, davranış, tanışma yanıtı, çocuğun yaşı ve rutin içeriği bilerek YOK.
create or replace function public.family_segments()
returns table (family_id uuid, segment text, since date, last_day date, days28 integer)
language sql stable security definer set search_path = '' as $$
  with t as (select (now() at time zone 'Europe/Istanbul')::date as d),
  f as (
    select x.id, (x.created_at at time zone 'Europe/Istanbul')::date as since, a.last_day, coalesce(a.days28, 0)::integer as days28,
           exists (select 1 from public.children c where c.family_id = x.id and c.user_id is not null) as linked, t.d
      from public.families x cross join t
      left join lateral (select max(y.day) as last_day, count(distinct y.day) filter (where y.day > t.d - 28) as days28
                           from public.activity_days y join public.profiles p on p.id = y.user_id
                          where p.family_id = x.id and y.app = 'parent') a on true
     where not public.is_internal('family', x.id))
  select f.id, case when f.since > f.d - 14 then 'new'
                    when f.last_day is null or f.last_day < f.d - 42 then 'lost'
                    when f.last_day < f.d - 14 then 'at_risk'
                    when not f.linked then 'setup'
                    when f.days28 >= 16 then 'loyal'
                    when f.days28 >= 4 then 'steady'
                    else 'light' end, f.since, f.last_day, f.days28 from f
$$;
revoke execute on function public.family_segments() from public, anon, authenticated;

create or replace function public.admin_segments()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  perform public.panel_gate('segments');
  return (
    with s as (select segment, count(*) as n from public.family_segments() group by 1)
    select jsonb_agg(jsonb_build_object('key', k.key, 'label', k.label, 'meaning', k.meaning, 'action', k.action, 'families', coalesce(s.n, 0)) order by k.ord)
      from (values
        (1, 'new', 'Yeni', 'Son 14 günde kayıt oldu', 'İlk adımları tamamlamasına yardım et: çocuk ekleme, oyunu bağlama, ilk rutin.'),
        (2, 'setup', 'Kurulumu yarım', '14 günden eski, giriyor ama oyun bağlı değil', 'Bağlama adımını kolaylaştır; destek talebi varsa öne al.'),
        (3, 'loyal', 'Düzenli kullanan', 'Son 28 günün en az 16''sında girdi', 'Görüşünü sor: yeni işlevleri önce bu grupla dene.'),
        (4, 'steady', 'Ara ara kullanan', 'Son 28 günde 4–15 gün girdi', 'Hazır rutin ve ödül önerisi göster; alışkanlık haftada üç günle başlar.'),
        (5, 'light', 'Seyrek kullanan', 'Son 14 günde girdi, 28 günde 4 günden az', 'Tek bir kısa rutinle başlamayı öner.'),
        (6, 'at_risk', 'Uzaklaşan', '15–42 gündür girmiyor', 'Neden bıraktığını öğren: açık talebi ya da yarım kalan kurulumu var mı?'),
        (7, 'lost', 'Ayrılan', '42 günden uzun süredir girmiyor', 'Geri çağırma iletisi yalnız tanıtım izni verenlere gider.')
      ) k(ord, key, label, meaning, action) left join s on s.segment = k.key);
end $$;
revoke execute on function public.admin_segments() from public, anon;
grant execute on function public.admin_segments() to authenticated;

create or replace function public.admin_segment_families(p_segment text, p_limit integer default 50, p_offset integer default 0)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); lim integer := least(greatest(coalesce(p_limit, 50), 1), 200); off integer := greatest(coalesce(p_offset, 0), 0);
begin
  perform public.panel_gate('segments');
  if p_segment is null or p_segment not in ('new', 'setup', 'loyal', 'steady', 'light', 'at_risk', 'lost') then raise exception 'Grup bulunamadı'; end if;
  if off = 0 then perform public.admin_log(me, 'segment.view', 'system', 'segment:' || p_segment, 'Grup listesi açıldı'); end if;
  return jsonb_build_object('total', (select count(*) from public.family_segments() where segment = p_segment),
    'rows', coalesce((select jsonb_agg(to_jsonb(q)) from (
      select g.family_id, f.name, g.since, g.last_day, g.days28 from public.family_segments() g join public.families f on f.id = g.family_id
       where g.segment = p_segment order by g.last_day desc nulls last, g.family_id limit lim offset off) q), '[]'::jsonb));
end $$;
revoke execute on function public.admin_segment_families(text, integer, integer) from public, anon;
grant execute on function public.admin_segment_families(text, integer, integer) to authenticated;

-- ---------------------------------------------------------------- 3. destek erişimi
create table if not exists public.support_access (
  id         uuid primary key default gen_random_uuid(),
  family_id  uuid not null references public.families (id) on delete cascade,
  request_id uuid references public.support_requests (id) on delete set null,
  request_ref text not null,
  parent_id  uuid not null,                      -- talebi yazan ebeveyn
  behavior   boolean not null default false,     -- talep davranış kaydıyla ilgili: metinler görünür
  admin_id   uuid not null,
  reason     text not null check (char_length(reason) between 3 and 500),
  opened_at  timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '60 minutes',
  closed_at  timestamptz
);
create index if not exists support_access_family_idx on public.support_access (family_id, opened_at desc);
alter table public.support_access enable row level security;
revoke all on public.support_access from anon, authenticated;

-- Düzeltme defteri: yalnız eklenir, 3 yıl. Hesap silinince değerler ve kimlikler boşalır, "ne zaman, hangi alan" kalır.
create table if not exists public.support_edits (
  id          bigint generated always as identity primary key,
  access_id   uuid,
  family_id   uuid,
  parent_id   uuid,
  request_id  uuid,
  request_ref text not null,
  entity      text not null,
  record_id   uuid,
  field       text not null,
  old_value   text,
  new_value   text,
  reason      text not null check (char_length(reason) between 3 and 500),
  confirm_message uuid,                          -- "evet, ben gönderdim" yanıtı (support_messages.id)
  admin_id    uuid not null,
  edited_at   timestamptz not null default now()
);
create index if not exists support_edits_family_idx on public.support_edits (family_id, edited_at desc);
alter table public.support_edits enable row level security;
revoke all on public.support_edits from anon, authenticated;

create or replace function public.support_edits_locked()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  -- yalnız hesap silinince boşaltma ve süre dolunca silme (ikisi de bu dosyadaki işlevlerden)
  if coalesce(current_setting('moyo.support_edits_maintenance', true), '') = 'on' then return coalesce(new, old); end if;
  raise exception 'Düzeltme defteri değiştirilemez';
end $$;
revoke execute on function public.support_edits_locked() from public, anon, authenticated;
drop trigger if exists support_edits_append_only on public.support_edits;
create trigger support_edits_append_only before update or delete on public.support_edits for each row execute function public.support_edits_locked();

create or replace function public.support_edits_wipe()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform set_config('moyo.support_edits_maintenance', 'on', true);
  update public.support_edits set old_value = null, new_value = null, record_id = null, family_id = null, parent_id = null, access_id = null,
         reason = 'Hesap silindi', confirm_message = null where family_id = old.id;
  perform set_config('moyo.support_edits_maintenance', '', true);
  return null;
end $$;
revoke execute on function public.support_edits_wipe() from public, anon, authenticated;
drop trigger if exists families_support_edits_wipe on public.families;
create trigger families_support_edits_wipe after delete on public.families for each row execute function public.support_edits_wipe();

create or replace function public.support_access_prune()
returns integer language plpgsql security definer set search_path = '' as $$
declare n integer; k integer;
begin
  perform set_config('moyo.support_edits_maintenance', 'on', true);
  delete from public.support_edits where edited_at < now() - interval '3 years';
  get diagnostics n = row_count;
  perform set_config('moyo.support_edits_maintenance', '', true);
  delete from public.support_access where opened_at < now() - interval '3 years';
  get diagnostics k = row_count;
  return n + k;
end $$;
revoke execute on function public.support_access_prune() from public, anon, authenticated;
grant execute on function public.support_access_prune() to service_role;

-- Destek düzeltti işareti: Moyo ve Moyo Mercek "Destek tarafından düzeltildi (tarih)" yazar
alter table public.abc_events add column if not exists support_edited_at timestamptz;
alter table public.behavior_incidents add column if not exists support_edited_at timestamptz;

-- Yazışmanın durumu (saklanmaz, iletilerden okunur): kayıtlı adresten doğrulanmış yazı → "siz mi gönderdiniz" sorusu → aynı adresten yanıt
create or replace function public.support_edit_state(p_request uuid, p_email text)
returns jsonb language sql stable security definer set search_path = '' as $$
  with m as (select x.id, x.created_at, coalesce(x.sent_at, x.created_at) as at, x.direction, x.body,
                    x.direction = 'in' and x.auth = 'pass' and lower(btrim(x.from_email)) = lower(btrim(p_email)) as own,
                    x.direction = 'out' and not x.auto and x.send_status = 'sent' and x.body ilike '%bu talebi siz mi gönderdiniz%' as ask
               from public.support_messages x where x.request_id = p_request),
  w as (select min(created_at) as at from m where own),
  a as (select max(m.at) as at from m, w where m.ask and m.at > w.at),          -- son sorulan soru geçerlidir
  c as (select m.id, m.created_at as at from m, a where m.own and m.created_at > a.at order by m.created_at limit 1)
  select jsonb_build_object('written_at', (select at from w), 'asked_at', (select at from a), 'answered_at', (select at from c), 'answer_id', (select id from c))
$$;
revoke execute on function public.support_edit_state(uuid, text) from public, anon, authenticated;

create or replace function public.admin_support_access_open(p_family uuid, p_ref text, p_behavior boolean, p_reason text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); r public.support_requests%rowtype; who uuid; aid uuid;
begin
  perform public.panel_gate('support');
  if not exists (select 1 from public.families where id = p_family) then raise exception 'Aile bulunamadı'; end if;
  select * into r from public.support_requests where ref = upper(btrim(coalesce(p_ref, '')));
  if not found then raise exception 'Talep bulunamadı: numarayı "D-" ile yaz'; end if;
  if r.status = 'spam' then raise exception 'İstenmeyen talep ile açılamaz'; end if;
  if r.last_message_at < now() - interval '90 days' then raise exception 'Talep 90 günden eski'; end if;
  select p.id into who from public.profiles p join auth.users u on u.id = p.id
   where p.family_id = p_family and lower(u.email::text) = lower(btrim(r.email)) limit 1;
  if who is null then raise exception 'Bu talep bu ailenin kayıtlı bir ebeveyn adresinden gelmemiş' using errcode = 'P0001', hint = 'not_parent'; end if;
  update public.support_access set closed_at = now() where family_id = p_family and admin_id = me and closed_at is null and expires_at > now();
  insert into public.support_access (family_id, request_id, request_ref, parent_id, behavior, admin_id, reason)
  values (p_family, r.id, r.ref, who, coalesce(p_behavior, false), me, left(btrim(coalesce(p_reason, '')), 500)) returning id into aid;
  perform public.admin_log(me, 'support.access_open', 'family', p_family::text, p_reason, null,
                           jsonb_build_object('ref', r.ref, 'behavior', coalesce(p_behavior, false), 'access', aid));
  -- ailedeki her ebeveyne haber (aydınlatma 5.9: "her açılış size bildirilir"); gerekçe yazılmaz
  insert into public.notifications (user_id, app, kind, title, body, data, family_id)
  select p.id, 'parent', 'admin_message', 'Destek ekibi kayıtlarını açtı',
         'Bir destek talebi için ailenin kayıtlarına 60 dakikalığına bakılıyor. Talep no: ' || r.ref || '. Sorun varsa destek@moyoapp.com.tr adresine yaz.',
         '{"from": "admin"}'::jsonb, p_family from public.profiles p where p.family_id = p_family;
  return aid;
end $$;
revoke execute on function public.admin_support_access_open(uuid, text, boolean, text) from public, anon;
grant execute on function public.admin_support_access_open(uuid, text, boolean, text) to authenticated;

-- Geçerli erişim: açan kişi, süresi dolmamış, kapatılmamış, bölüm hâlâ açık, talebi yazan hâlâ o ailede
create or replace function public.support_access_of(p_access uuid)
returns public.support_access language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); a public.support_access%rowtype;
begin
  perform public.panel_gate('support');
  select * into a from public.support_access where id = p_access and admin_id = me;
  if not found or a.closed_at is not null or a.expires_at <= now()
     or not exists (select 1 from public.profiles p where p.id = a.parent_id and p.family_id = a.family_id) then
    raise exception 'Destek erişiminin süresi doldu; yeniden aç' using errcode = 'P0001', hint = 'access_expired';
  end if;
  return a;
end $$;
revoke execute on function public.support_access_of(uuid) from public, anon, authenticated;

create or replace function public.admin_support_access_close(p_access uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']);
begin
  update public.support_access set closed_at = now() where id = p_access and admin_id = me and closed_at is null;
end $$;
revoke execute on function public.admin_support_access_close(uuid) from public, anon;
grant execute on function public.admin_support_access_close(uuid) to authenticated;

-- ---------------------------------------------------------------- 4. destek görünümü (son 90 gün)
create or replace function public.admin_support_data(p_access uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare a public.support_access%rowtype; since date := (now() at time zone 'Europe/Istanbul')::date - 89; mail text;
begin
  a := public.support_access_of(p_access);
  select u.email::text into mail from auth.users u where u.id = a.parent_id;
  return jsonb_build_object(
    'access', jsonb_build_object('id', a.id, 'family_id', a.family_id, 'ref', a.request_ref, 'request_id', a.request_id, 'behavior', a.behavior, 'expires_at', a.expires_at),
    'edit', public.support_edit_state(a.request_id, mail),
    'parent', (select jsonb_build_object('id', p.id, 'name', p.name, 'nickname', p.nickname, 'email', mail) from public.profiles p where p.id = a.parent_id),
    'from', since,
    'children', coalesce((select jsonb_agg(jsonb_build_object(
        'id', c.id, 'name', c.name, 'birthday', c.birthday, 'linked', c.user_id is not null,
        'balance', (select coalesce(sum(l.amount), 0) from public.coin_ledger l where l.child_id = c.id),
        'coins', coalesce((select jsonb_agg(to_jsonb(q)) from (select l.created_at, l.amount, l.reason from public.coin_ledger l
                             where l.child_id = c.id and l.created_at >= since order by l.id desc limit 60) q), '[]'::jsonb),
        'routines', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'title', t.title, 'description', t.description, 'start_date', t.start_date,
                                 'end_date', t.end_date, 'reminder', t.reminder, 'day_part', t.day_part, 'repeat', t.repeat_kind, 'coins', s.coins,
                                 'days', coalesce((select jsonb_agg(jsonb_build_object('date', m.date, 'status', m.status, 'reason', m.decline_reason,
                                                                                      'done_at', m.child_done_at, 'reviewed_at', m.reviewed_at) order by m.date desc)
                                                     from public.completions m where m.task_id = t.id and m.child_id = c.id and m.date >= since), '[]'::jsonb))
                               order by t.start_date desc, t.id)
                        from public.task_assignments s join public.tasks t on t.id = s.task_id
                       where s.child_id = c.id and (t.end_date is null or t.end_date >= since)), '[]'::jsonb),
        'requests', coalesce((select jsonb_agg(to_jsonb(q)) from (select r.created_at, r.title, r.quantity, r.cost, r.status, r.decided_at from public.reward_requests r
                                where r.child_id = c.id and r.created_at >= since order by r.created_at desc limit 60) q), '[]'::jsonb),
        -- metin yalnız talep davranış kaydıyla ilgiliyse; ses dosyası hiç
        'behaviors', coalesce((select jsonb_agg(to_jsonb(q)) from (
              select e.id, e.occurred_at, e.intensity, e.support_edited_at, case when a.behavior then e.antecedent end as antecedent,
                     case when a.behavior then e.behavior end as behavior, case when a.behavior then e.consequence end as consequence
                from public.abc_events e where e.child_id = c.id and e.family_id = a.family_id and e.occurred_at >= since order by e.occurred_at desc limit 200) q), '[]'::jsonb),
        'incidents', coalesce((select jsonb_agg(to_jsonb(q)) from (
              select i.id, i.occurred_at, i.count, i.duration_min, i.support_edited_at, case when a.behavior then i.other_behavior end as other_behavior,
                     case when a.behavior then i.behavior_title end as behavior_title, case when a.behavior then i.antecedent_choice end as antecedent_choice,
                     case when a.behavior then i.consequence_choice end as consequence_choice,
                     case when a.behavior then i.antecedent end as antecedent, case when a.behavior then i.consequence end as consequence
                from public.behavior_incidents i where i.child_id = c.id and i.family_id = a.family_id and i.occurred_at >= since order by i.occurred_at desc limit 200) q), '[]'::jsonb)
      ) order by c.created_at) from public.children c where c.family_id = a.family_id), '[]'::jsonb),
    'rewards', coalesce((select jsonb_agg(to_jsonb(q)) from (select w.title, w.kind, w.cost, w.active from public.rewards w
                           where w.family_id = a.family_id order by w.active desc, w.created_at desc limit 100) q), '[]'::jsonb),
    'edits', coalesce((select jsonb_agg(to_jsonb(q)) from (select d.id, d.entity, d.record_id, d.field, d.old_value, d.new_value, d.reason, d.request_ref, d.edited_at
                         from public.support_edits d where d.family_id = a.family_id order by d.id desc limit 100) q), '[]'::jsonb));
end $$;
revoke execute on function public.admin_support_data(uuid) from public, anon;
grant execute on function public.admin_support_data(uuid) to authenticated;

-- ---------------------------------------------------------------- 5. düzeltme
-- Düzeltilebilen alanlar (başka hiçbir alan yok): tablo, sütun, tür, boş bırakılabilir mi
create or replace function public.support_edit_fields()
returns table (entity text, field text, tbl text, typ text, nullable boolean)
language sql immutable set search_path = '' as $$
  values ('child', 'name', 'children', 'text', false), ('child', 'birthday', 'children', 'date', true),
         ('parent', 'name', 'profiles', 'text', false), ('parent', 'nickname', 'profiles', 'text', false),
         ('routine', 'title', 'tasks', 'text', false), ('routine', 'description', 'tasks', 'text', false),
         ('routine', 'start_date', 'tasks', 'date', false), ('routine', 'end_date', 'tasks', 'date', true), ('routine', 'reminder', 'tasks', 'text', true),
         ('behavior', 'occurred_at', 'abc_events', 'timestamptz', false), ('behavior', 'antecedent', 'abc_events', 'text', false),
         ('behavior', 'behavior', 'abc_events', 'text', false), ('behavior', 'consequence', 'abc_events', 'text', false), ('behavior', 'intensity', 'abc_events', 'smallint', false),
         ('incident', 'occurred_at', 'behavior_incidents', 'timestamptz', false), ('incident', 'other_behavior', 'behavior_incidents', 'text', false),
         ('incident', 'antecedent', 'behavior_incidents', 'text', false), ('incident', 'consequence', 'behavior_incidents', 'text', false),
         ('incident', 'count', 'behavior_incidents', 'integer', true), ('incident', 'duration_min', 'behavior_incidents', 'integer', true)
$$;
revoke execute on function public.support_edit_fields() from public, anon, authenticated;

-- p_old: ekranda görülen eski değer; arada değiştiyse yazılmaz. p_read: "yanıtı okudum, talebi doğruluyor".
create or replace function public.admin_support_edit(p_access uuid, p_entity text, p_id uuid, p_field text, p_old text, p_new text, p_read boolean, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare a public.support_access%rowtype; f record; st jsonb; cur text; val text := nullif(btrim(coalesce(p_new, '')), ''); own boolean; mail text; first boolean;
begin
  a := public.support_access_of(p_access);
  select * into f from public.support_edit_fields() x where x.entity = p_entity and x.field = p_field;
  if not found then raise exception 'Bu alan destekten düzeltilemez'; end if;
  if p_entity in ('behavior', 'incident') and not a.behavior then raise exception 'Talep davranış kaydıyla ilgili değil; erişimi o seçenekle yeniden aç'; end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Gerekçe yaz (en az 3 harf)'; end if;

  select u.email::text into mail from auth.users u where u.id = a.parent_id;
  st := public.support_edit_state(a.request_id, mail);
  if st ->> 'written_at' is null then
    raise exception 'Düzeltme için talep, kayıtlı adresten doğrulanmış e-posta olarak gelmeli' using errcode = 'P0001', hint = 'needs_email';
  elsif st ->> 'answered_at' is null then
    raise exception 'Önce "Bu talebi siz mi gönderdiniz?" sorusuna aynı adresten yanıt gelmeli' using errcode = 'P0001', hint = 'needs_confirm';
  elsif p_read is not true then
    raise exception 'Yanıtı okuduğunu ve talebi doğruladığını işaretle';
  end if;

  own := case p_entity
    when 'child' then exists (select 1 from public.children x where x.id = p_id and x.family_id = a.family_id)
    when 'parent' then p_id = a.parent_id
    when 'routine' then exists (select 1 from public.tasks x where x.id = p_id and x.family_id = a.family_id)
    when 'behavior' then exists (select 1 from public.abc_events x where x.id = p_id and x.family_id = a.family_id)
    when 'incident' then exists (select 1 from public.behavior_incidents x where x.id = p_id and x.family_id = a.family_id) end;
  if own is not true then raise exception 'Kayıt bu ailede bulunamadı'; end if;

  if val is null and not f.nullable and f.typ <> 'text' then raise exception 'Bu alan boş bırakılamaz'; end if;
  if val is null and p_entity || '.' || p_field in ('child.name', 'routine.title', 'behavior.behavior', 'parent.name') then raise exception 'Bu alan boş bırakılamaz'; end if;
  if val is null and f.typ = 'text' and not f.nullable then val := ''; end if;
  if p_entity = 'child' and p_field = 'birthday' and val is not null and (val::date > current_date or val::date < current_date - 20 * 366) then raise exception 'Doğum tarihi geçersiz'; end if;
  if p_field = 'occurred_at' and val::timestamptz > now() then raise exception 'Kayıt zamanı ileri tarihte olamaz'; end if;

  execute format('select x.%I::text from public.%I x where x.id = $1 for update', f.field, f.tbl) into cur using p_id;
  if f.typ in ('timestamptz') then
    if cur::timestamptz is distinct from nullif(p_old, '')::timestamptz then raise exception 'Kayıt arada değişti; sayfayı yenile' using errcode = 'P0001', hint = 'edit_conflict'; end if;
  elsif coalesce(cur, '') is distinct from coalesce(p_old, '') then
    raise exception 'Kayıt arada değişti; sayfayı yenile' using errcode = 'P0001', hint = 'edit_conflict';
  end if;
  if coalesce(cur, '') = coalesce(val, '') then raise exception 'Değer aynı; değişiklik yok'; end if;

  execute format('update public.%I set %I = $1::%s where id = $2', f.tbl, f.field, f.typ) using val, p_id;
  if p_entity = 'behavior' then update public.abc_events set support_edited_at = now() where id = p_id; end if;
  if p_entity = 'incident' then update public.behavior_incidents set support_edited_at = now() where id = p_id; end if;

  first := not exists (select 1 from public.support_edits d where d.access_id = a.id);
  insert into public.support_edits (access_id, family_id, parent_id, request_id, request_ref, entity, record_id, field, old_value, new_value, reason, confirm_message, admin_id)
  values (a.id, a.family_id, a.parent_id, a.request_id, a.request_ref, p_entity, p_id, p_field, cur, val, left(btrim(p_reason), 500), (st ->> 'answer_id')::uuid, a.admin_id);
  -- denetim kaydına değer yazılmaz (değerler yalnız düzeltme defterinde; hesap silinince oradan silinir)
  perform public.admin_log(a.admin_id, 'support.edit', 'family', a.family_id::text, p_reason, null,
                           jsonb_build_object('ref', a.request_ref, 'entity', p_entity, 'field', p_field, 'record', p_id));
  if first then
    insert into public.notifications (user_id, app, kind, title, body, data, family_id)
    values (a.parent_id, 'parent', 'admin_message', 'Kaydın düzeltildi', 'Destek ekibi, yazılı isteğin üzerine kaydını düzeltti. Talep no: ' || a.request_ref || '. Ayrıntı e-postanda.',
            '{"from": "admin"}'::jsonb, a.family_id);
  end if;
end $$;
revoke execute on function public.admin_support_edit(uuid, text, uuid, text, text, text, boolean, text) from public, anon;
grant execute on function public.admin_support_edit(uuid, text, uuid, text, text, text, boolean, text) to authenticated;

-- Panel düğmeleri bununla çizer: hangi alan düzeltilebilir
create or replace function public.admin_support_fields()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  return (select jsonb_agg(jsonb_build_object('entity', x.entity, 'field', x.field, 'type', x.typ, 'nullable', x.nullable)) from public.support_edit_fields() x);
end $$;
revoke execute on function public.admin_support_fields() from public, anon;
grant execute on function public.admin_support_fields() to authenticated;

-- 3 yılı dolan erişim ve düzeltme kayıtları (her gece 04.23, Türkiye)
do $$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('support-access-prune', '23 1 * * *', $c$select public.support_access_prune()$c$);
  end if;
end $$;

-- KVKK veri dökümü (data_export_of): destek ekibinin görüntülemeleri ve yazılı istekle yaptığı düzeltmeler (bir kez eklenir)
do $$
declare
  d text := pg_get_functiondef('public.data_export_of(uuid)'::regprocedure);
  anchor text := E'\n  return out;\nend';
  addition text := $a$
  -- destek ekibinin görüntülemeleri ve yazılı istekle yaptığı düzeltmeler
  out := out || jsonb_build_object('destek_duzeltmeleri', jsonb_build_object(
    'goruntulemeler', coalesce((select jsonb_agg(jsonb_build_object('talep', s.request_ref, 'zaman', s.opened_at) order by s.opened_at)
                                  from public.support_access s where s.family_id = fam), '[]'),
    'duzeltmeler', coalesce((select jsonb_agg(jsonb_build_object('talep', e.request_ref, 'kayit', e.entity, 'alan', e.field, 'eski', e.old_value, 'yeni', e.new_value,
                                                                'zaman', e.edited_at) order by e.id) from public.support_edits e where e.parent_id = p_user), '[]'),
    'diger_ebeveynin_istegiyle', (select count(*) from public.support_edits e where e.family_id = fam and e.parent_id <> p_user)));$a$;
begin
  if position('destek_duzeltmeleri' in d) > 0 then return; end if;
  if (length(d) - length(replace(d, anchor, ''))) <> length(anchor) then
    raise exception 'data_export_of beklenen biçimde değil; elle güncellenmeli';
  end if;
  execute replace(d, anchor, addition || anchor);
end $$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
