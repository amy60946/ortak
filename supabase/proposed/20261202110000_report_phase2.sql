-- =====================================================================
-- Rapor Aşama 2: yeni veri (ÖNERİ, 2 Aralık 2026; sozlesme/rapor.md §7 Aşama 2; kullanıcı kararları 1 Aralık 2026 "Karar 5, 7, 11"
-- ve 2 Aralık 2026 hedef davranış yönü "evet, varsayılan azalt"). Tekrar çalıştırılabilir.
--   1. Müdahale başlangıcı: clinic_behavior_phases. Uzman bir hedef davranışta müdahalenin (ya da bir değişikliğin) başladığı günü
--      ve adını işaretler; raporda kesikli dikey çizgi, önce / sonra karşılaştırması (R2, R6, örtüşmeyen hafta). İsteğe bağlı task_id:
--      müdahale bir rutin adımıysa (R15). Yalnız klinik okur ve yazar (aile görmez; adı aileye yalnız gönderilen raporla gider).
--   2. Tetikleyici ve sonuç listesi: clinic_target_behaviors.antecedent_options / consequence_options (≤ 10 kısa metin, uzman yazar);
--      olayda behavior_incidents.antecedent_choice / consequence_choice (listedeki metin ya da "Diğer"); family_incident_report iki
--      yeni isteğe bağlı parametre (eski çağrılar aynen çalışır); family_target_behaviors listeleri döndürür. Serbest metin alanları kalır.
--   3. "Bugün olmadı": behavior_none_days. Ebeveyn, bir hedef davranışın o gün hiç olmadığını tek dokunuşla işaretler
--      (family_behavior_none; bugün ve son 7 gün). O gün aynı davranış için olay bildirilirse işaret kendiliğinden kalkar.
--      Ailenin kaydıdır: paylaşım ya da davranış silinse de ailede kalır (olaylar gibi; hukuk kararı 3A).
--      Raporda eksik kayıt ile sıfır ayrılır ("bugün olmadı" ebeveyn işlem günü sayılır).
--   4. Hedef davranış yönü: clinic_target_behaviors.direction (decrease varsayılan / increase). Artırılacak davranışta raporda
--      artış olumlu yazılır. Var olan bütün hedef davranışlar "decrease" kalır.
-- "Yapamam" nedeni (Aşama 2 iş 4) sunucuda hazır (child_set_decline_reason); Oyun penceresinin işi, bu dosyada yok.
-- Önkoşul (canlıda): migrations/20261110110000_target_behaviors.sql, 20261123100000_mercek_updates.sql (log_types),
--   20261120200000_family_keeps_records.sql (behavior_title), 20261201140000_kvkk_completion_events.sql (veri dökümü),
--   20261121100000_security_audit_fixes.sql (finite_time_guard_attach).
-- Sözleşme: sozlesme/rapor.md §7, veritabani.md 48, durumlar.md P22, akislar.md 24, hukuk/46 Ek A. Test: test_report_phase2.sql.
-- =====================================================================

do $$ begin
  if to_regclass('public.clinic_target_behaviors') is null
     or not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'behavior_incidents'
                    and column_name = 'log_types') then
    raise exception 'Önce migrations/20261123100000_mercek_updates.sql çalıştırılmalı (behavior_incidents.log_types yok)';
  end if;
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'behavior_incidents'
                 and column_name = 'behavior_title') then
    raise exception 'Önce migrations/20261120200000_family_keeps_records.sql çalıştırılmalı (behavior_incidents.behavior_title yok)';
  end if;
  if to_regprocedure('public.finite_time_guard_attach()') is null then
    raise exception 'Önce migrations/20261121100000_security_audit_fixes.sql çalıştırılmalı (finite_time_guard_attach yok)';
  end if;
  if position('adim_gecmisi' in pg_get_functiondef('public.data_export_of(uuid)'::regprocedure)) = 0 then
    raise exception 'Önce migrations/20261201140000_kvkk_completion_events.sql çalıştırılmalı (veri dökümünde adim_gecmisi yok)';
  end if;
end $$;

-- =====================================================================
-- 1. Müdahale başlangıcı
-- =====================================================================
create table if not exists public.clinic_behavior_phases (
  id          uuid primary key default gen_random_uuid(),
  clinic_id   uuid not null references public.clinics (id) on delete cascade,             -- sunucu doldurur (hedef davranıştan)
  link_id     uuid not null references public.clinic_links (id) on delete cascade,        -- sunucu doldurur (hedef davranıştan)
  behavior_id uuid not null references public.clinic_target_behaviors (id) on delete cascade,
  starts_on   date not null,                                                               -- başladığı yerel gün (Europe/Istanbul)
  label       text not null check (char_length(btrim(label)) between 1 and 60),           -- uzmanın verdiği ad ("Geçiş uyarısı ve sayaç")
  kind        text not null default 'intervention' check (kind in ('intervention', 'change')),
  task_id     uuid references public.tasks (id) on delete set null,                        -- müdahale bir rutin adımıysa (çocuğa atanmış)
  created_by  uuid references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (behavior_id, starts_on)                                                          -- bir günde tek işaret (adlar birleştirilir)
);
create index if not exists clinic_behavior_phases_link_idx on public.clinic_behavior_phases (link_id, starts_on);
alter table public.clinic_behavior_phases enable row level security;
revoke all on public.clinic_behavior_phases from public, anon, authenticated;
grant select, insert, update, delete on public.clinic_behavior_phases to authenticated;

-- Sunucu doldurur ve denetler: paylaşım ve klinik hedef davranıştan; davranış değiştirilemez; gün bugünden en çok 2 yıl geri,
-- 30 gün ileri; adım bu çocuğa atanmış olmalı; davranış başına en çok 20 işaret; oluşturan ve güncelleme zamanı.
create or replace function public.clinic_behavior_phases_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare b record;
begin
  if tg_op = 'UPDATE' and new.behavior_id is distinct from old.behavior_id then
    raise exception 'İşaret başka bir hedef davranışa taşınamaz' using errcode = 'check_violation', hint = 'phase_behavior_fixed';
  end if;
  select t.link_id, t.clinic_id, l.child_id into b
    from public.clinic_target_behaviors t join public.clinic_links l on l.id = t.link_id where t.id = new.behavior_id;
  if b.link_id is null then
    raise exception 'Hedef davranış bulunamadı' using errcode = 'check_violation', hint = 'behavior_not_found';
  end if;
  new.link_id := b.link_id;
  new.clinic_id := b.clinic_id;
  new.label := btrim(new.label);
  if new.starts_on is null or new.starts_on < public.tr_today() - 730 or new.starts_on > public.tr_today() + 30 then
    raise exception 'Başlangıç günü bugünden en çok 2 yıl önce ya da 30 gün sonra olabilir'
      using errcode = 'check_violation', hint = 'phase_date_invalid';
  end if;
  if new.task_id is not null
     and not exists (select 1 from public.task_assignments a where a.task_id = new.task_id and a.child_id = b.child_id) then
    raise exception 'Bu adım bu çocuğa atanmamış' using errcode = 'check_violation', hint = 'task_not_found';
  end if;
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
end $$;
revoke execute on function public.clinic_behavior_phases_guard() from public, anon, authenticated;
drop trigger if exists clinic_behavior_phases_guard on public.clinic_behavior_phases;
create trigger clinic_behavior_phases_guard before insert or update on public.clinic_behavior_phases
  for each row execute function public.clinic_behavior_phases_guard();

-- Klinik: hedef davranışla aynı kural (seçili alanın uzmanı, paylaşım ona görünür). Aile okumaz.
drop policy if exists "müdahale işareti: klinik" on public.clinic_behavior_phases;
create policy "müdahale işareti: klinik" on public.clinic_behavior_phases for all to authenticated
  using (clinic_id = public.my_clinic_id() and public.clinician_access() and public.clinic_link_mine(link_id) and public.clinic_link_visible(link_id))
  with check (clinic_id = public.my_clinic_id() and public.clinician_access() and public.clinic_link_mine(link_id));

-- =====================================================================
-- 2. Tetikleyici ve sonuç listesi  +  4. Hedef davranış yönü
-- =====================================================================
alter table public.clinic_target_behaviors add column if not exists antecedent_options jsonb not null default '[]';
alter table public.clinic_target_behaviors add column if not exists consequence_options jsonb not null default '[]';
alter table public.clinic_target_behaviors add column if not exists direction text not null default 'decrease'
  check (direction in ('decrease', 'increase'));

-- Liste kuralı: dizi, en çok 10 öge; her öge kırpılmış 1–80 karakterlik metin; tekrar yok; "Diğer" yazılmaz (ebeveyne hep sunulur).
-- Sunucu ögeleri kırpıp yeniden yazar.
create or replace function public.behavior_options_norm(p jsonb, p_what text)
returns jsonb language plpgsql immutable set search_path = '' as $$
declare e jsonb; v text; out text[] := '{}';
begin
  if p is null or jsonb_typeof(p) <> 'array' then
    raise exception '% listesi dizi olmalı', p_what using errcode = 'check_violation', hint = 'options_invalid';
  end if;
  if jsonb_array_length(p) > 10 then
    raise exception '% listesinde en çok 10 seçenek olabilir', p_what using errcode = 'check_violation', hint = 'options_invalid';
  end if;
  for e in select x from jsonb_array_elements(p) x loop
    if jsonb_typeof(e) <> 'string' then
      raise exception '% seçeneği metin olmalı', p_what using errcode = 'check_violation', hint = 'options_invalid';
    end if;
    v := btrim(e #>> '{}');
    if char_length(v) not between 1 and 80 then
      raise exception '% seçeneği 1–80 karakter olmalı', p_what using errcode = 'check_violation', hint = 'options_invalid';
    end if;
    if v = 'Diğer' then
      raise exception '"Diğer" ebeveyne her zaman sunulur; listeye yazılmaz' using errcode = 'check_violation', hint = 'options_invalid';
    end if;
    if v = any (out) then
      raise exception '% listesinde aynı seçenek iki kez var', p_what using errcode = 'check_violation', hint = 'options_invalid';
    end if;
    out := out || v;
  end loop;
  return to_jsonb(out);
end $$;
revoke execute on function public.behavior_options_norm(jsonb, text) from public, anon, authenticated;

create or replace function public.clinic_target_behaviors_options() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  new.antecedent_options := public.behavior_options_norm(new.antecedent_options, 'Tetikleyici');
  new.consequence_options := public.behavior_options_norm(new.consequence_options, 'Sonuç');
  return new;
end $$;
revoke execute on function public.clinic_target_behaviors_options() from public, anon, authenticated;
drop trigger if exists clinic_target_behaviors_options on public.clinic_target_behaviors;
create trigger clinic_target_behaviors_options before insert or update on public.clinic_target_behaviors
  for each row execute function public.clinic_target_behaviors_options();

-- Olay: ebeveynin seçtiği tetikleyici / sonuç (listedeki metnin o anki kopyası ya da "Diğer"; liste sonra değişse de kalır)
alter table public.behavior_incidents add column if not exists antecedent_choice text
  check (antecedent_choice is null or char_length(antecedent_choice) between 1 and 80);
alter table public.behavior_incidents add column if not exists consequence_choice text
  check (consequence_choice is null or char_length(consequence_choice) between 1 and 80);

-- Aile: bildirebileceğim hedef davranışlar (önceki tanım: migrations/20261123100000_mercek_updates.sql; listeler eklendi)
create or replace function public.family_target_behaviors()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'link_id', l.id, 'child_id', l.child_id, 'child_name', c.name, 'clinic_id', l.clinic_id,
      'behaviors', coalesce((select jsonb_agg(jsonb_build_object('id', b.id, 'title', b.title, 'description', b.description,
                     'strategies', b.strategies, 'log_type', b.log_type, 'log_types', to_jsonb(b.log_types), 'status', b.status,
                     'antecedent_options', b.antecedent_options, 'consequence_options', b.consequence_options)
                     order by b.started_at)
                   from public.clinic_target_behaviors b where b.link_id = l.id and not b.archived and b.parent_logging), '[]'::jsonb)
    ) order by l.consent_at), '[]'::jsonb)
  from public.clinic_links l left join public.children c on c.id = l.child_id
  where l.status = 'active' and l.family_id = public.my_family_id()
$$;
revoke execute on function public.family_target_behaviors() from public, anon;
grant execute on function public.family_target_behaviors() to authenticated;

-- Ebeveynin seçimi geçerli mi: boş → null; "Diğer" yalnız liste doluyken; değilse listedeki metin (kırpılmış, tam eşleşme)
create or replace function public.behavior_choice_of(p_choice text, p_options jsonb, p_err text)
returns text language plpgsql immutable set search_path = '' as $$
declare v text := nullif(btrim(coalesce(p_choice, '')), '');
begin
  if v is null then return null; end if;
  if p_options is null or jsonb_typeof(p_options) <> 'array' or jsonb_array_length(p_options) = 0 then raise exception '%', p_err; end if;
  if v = 'Diğer' or exists (select 1 from jsonb_array_elements_text(p_options) o where o = v) then return v; end if;
  raise exception '%', p_err;
end $$;
revoke execute on function public.behavior_choice_of(text, jsonb, text) from public, anon, authenticated;

-- Aile: olay bildir (önceki tanım: migrations/20261123100000_mercek_updates.sql). İki yeni isteğe bağlı parametre sona eklendi;
-- eski imza kaldırılır (adlı çağrılar aynen çalışır, ikisi birlikte dursa çağrı belirsiz olurdu). Kurallar:
--   p_antecedent_choice / p_consequence_choice: hedef davranışın listesindeki metin ya da "Diğer" (liste boşsa ya da "Diğer" olayda
--   hata antecedent_choice_invalid / consequence_choice_invalid). Seçim yapıldıysa serbest metin (açıklama) davranışın türü ne olursa
--   olsun yazılır. ABC türünde öncül ve sonucun her biri için "Diğer" dışında bir seçim YA DA serbest metin yeter (abc_required).
drop function if exists public.family_incident_report(uuid, uuid, timestamptz, int, int, text, text, text, int, text);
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
revoke execute on function public.family_incident_report(uuid, uuid, timestamptz, int, int, text, text, text, int, text, text, text) from public, anon;
grant execute on function public.family_incident_report(uuid, uuid, timestamptz, int, int, text, text, text, int, text, text, text) to authenticated;

-- =====================================================================
-- 3. "Bugün olmadı"
-- =====================================================================
-- Ailenin kaydıdır (hukuk kararı 3A, family_keeps_records): paylaşım, klinik ya da hedef davranış silinince bağ boşalır, satır
-- ailede kalır (davranışın adı behavior_title'da); yalnız aile ya da çocuk silinince silinir.
create table if not exists public.behavior_none_days (
  id             uuid primary key default gen_random_uuid(),
  behavior_id    uuid references public.clinic_target_behaviors (id) on delete set null,
  behavior_title text not null default '' check (char_length(behavior_title) <= 80),     -- işaret anındaki ad (davranış silinse de kalır)
  day            date not null,                                                            -- yerel gün (Europe/Istanbul)
  link_id        uuid references public.clinic_links (id) on delete set null,
  family_id      uuid not null references public.families (id) on delete cascade,
  child_id       uuid not null references public.children (id) on delete cascade,
  created_by     uuid references auth.users (id) on delete set null,
  created_at     timestamptz not null default now(),
  unique (behavior_id, day)
);
create index if not exists behavior_none_days_link_idx on public.behavior_none_days (link_id, day);
create index if not exists behavior_none_days_family_idx on public.behavior_none_days (family_id);
alter table public.behavior_none_days enable row level security;
revoke all on public.behavior_none_days from public, anon, authenticated;
grant select on public.behavior_none_days to authenticated;

drop policy if exists "olmadı günü: aile okur" on public.behavior_none_days;
create policy "olmadı günü: aile okur" on public.behavior_none_days for select to authenticated
  using (family_id = public.my_family_id());
drop policy if exists "olmadı günü: klinik okur" on public.behavior_none_days;
create policy "olmadı günü: klinik okur" on public.behavior_none_days for select to authenticated
  using (exists (select 1 from public.clinic_links l where l.id = link_id and l.status = 'active'
                 and l.clinic_id = public.my_clinic_id() and public.clinician_access() and public.clinic_link_visible(l.id)));

-- Aile: bir hedef davranış için "bugün olmadı" işaretini koy (p_on true) ya da kaldır (false). Gün: bugün (boşsa) ya da son 7 gün,
-- davranışın başladığı günden önce olamaz. O gün aynı davranış için olay varsa işaret konmaz (incident_exists).
-- Dönen: işaretin son durumu. Hatalar: link_not_found, behavior_not_found, date_out_of_range, incident_exists.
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
revoke execute on function public.family_behavior_none(uuid, uuid, date, boolean) from public, anon;
grant execute on function public.family_behavior_none(uuid, uuid, date, boolean) to authenticated;

-- Olay bildirilince o günün "bugün olmadı" işareti kalkar (olay doğrudur)
create or replace function public.behavior_incidents_clear_none() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.behavior_id is not null then
    delete from public.behavior_none_days
     where behavior_id = new.behavior_id and day = (new.occurred_at at time zone 'Europe/Istanbul')::date;
  end if;
  return null;
end $$;
revoke execute on function public.behavior_incidents_clear_none() from public, anon, authenticated;
drop trigger if exists behavior_incidents_clear_none on public.behavior_incidents;
create trigger behavior_incidents_clear_none after insert on public.behavior_incidents
  for each row execute function public.behavior_incidents_clear_none();

-- KVKK veri dökümü (data_export_of): ailenin "bugün olmadı" günleri, adım geçmişinden sonra (bir kez eklenir)
do $$
declare
  d text;
  anchor text := $a$out := out || jsonb_build_object('adim_gecmisi', v_sec);
    end if;$a$;
  addition text := $a$
    -- "Bugün olmadı" günleri (20261202110000_report_phase2.sql): ailenin işaretlediği, hedef davranışın olmadığı günler
    if to_regclass('public.behavior_none_days') is not null then
      execute $q$select coalesce((select jsonb_agg(jsonb_build_object('child_id', n.child_id, 'behavior_id', n.behavior_id,
                                    'behavior_title', n.behavior_title, 'day', n.day, 'created_at', n.created_at) order by n.day, n.id)
                                    from public.behavior_none_days n where n.family_id = $1), '[]')$q$
        into v_sec using fam;
      out := out || jsonb_build_object('davranis_olmayan_gunler', v_sec);
    end if;$a$;
begin
  d := pg_get_functiondef('public.data_export_of(uuid)'::regprocedure);
  if position('davranis_olmayan_gunler' in d) > 0 then return; end if;   -- zaten eklenmiş
  if position(anchor in d) = 0 then
    raise exception 'data_export_of beklenen biçimde değil (adım geçmişi bölümü bulunamadı); elle güncellenmeli';
  end if;
  execute replace(d, anchor, anchor || addition);
end $$;

select public.finite_time_guard_attach();
