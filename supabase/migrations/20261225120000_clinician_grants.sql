-- =====================================================================
-- Panel: uzmanın süreli izniyle uzman kaydı (KAPALI gelir)
-- Kullanıcı isteği 24 Aralık 2026 (plan: https://claude.ai/artifact/1yL5g3P6Pey14H4gvat1g4, karar 2, önerilen seçenek A).
-- Kural (sozlesme/admin.md "Uzman kaydına süreli izin"):
--   * İzni kaydı YAZAN uzman verir (klinik sahibi değil), Moyo Mercek'teki düğmeyle, tek kayıt için, 72 saat; istediği an geri alır.
--   * Düzeltme ayrıca seçilir ve içeriği uzmanın kayıtlı adresinden doğrulanmış e-postayla yazılı gelir. Aileye gönderilmiş rapor yalnız okunur.
--   * Her açılış ve düzeltme denetim kaydında (içerik yazılmaz) ve uzmanın kendi listesinde görünür.
-- Bölüm app_config.panel_access.clinician ve legal_ready ikisi de true olmadan çalışmaz.
-- Önce 20261225110000_support_access.sql. Tekrar çalıştırılabilir. Test: supabase/test/test_clinician_grants.sql
-- =====================================================================

create table if not exists public.clinic_support_grants (
  id           uuid primary key default gen_random_uuid(),
  clinic_id    uuid not null references public.clinics (id) on delete cascade,
  clinician_id uuid not null references auth.users (id) on delete cascade,
  kind         text not null check (kind in ('note', 'session', 'report')),
  record_id    uuid not null,
  can_edit     boolean not null default false,
  request_id   uuid references public.support_requests (id) on delete set null,
  request_ref  text not null,
  granted_at   timestamptz not null default now(),
  expires_at   timestamptz not null default now() + interval '72 hours',
  revoked_at   timestamptz,
  viewed_at    timestamptz,
  constraint clinic_support_grants_report_view check (kind <> 'report' or not can_edit)
);
create index if not exists clinic_support_grants_mine_idx on public.clinic_support_grants (clinician_id, granted_at desc);
alter table public.clinic_support_grants enable row level security;
revoke all on public.clinic_support_grants from anon, authenticated;

-- Düzeltme defteri: yalnız eklenir, 3 yıl; kayıt ya da klinik silinince değerler boşalır
create table if not exists public.clinic_support_edits (
  id           bigint generated always as identity primary key,
  grant_id     uuid,
  clinic_id    uuid,
  clinician_id uuid,
  kind         text not null,
  record_id    uuid,
  field        text not null,
  old_value    text,
  new_value    text,
  request_ref  text not null,
  reason       text not null check (char_length(reason) between 3 and 500),
  admin_id     uuid not null,
  edited_at    timestamptz not null default now()
);
create index if not exists clinic_support_edits_record_idx on public.clinic_support_edits (record_id);
alter table public.clinic_support_edits enable row level security;
revoke all on public.clinic_support_edits from anon, authenticated;
drop trigger if exists clinic_support_edits_append_only on public.clinic_support_edits;
create trigger clinic_support_edits_append_only before update or delete on public.clinic_support_edits for each row execute function public.support_edits_locked();

create or replace function public.clinic_support_edits_wipe()
returns trigger language plpgsql security definer set search_path = '' as $$
declare rid uuid := case tg_table_name when 'clinic_session_records' then (to_jsonb(old) ->> 'session_id')::uuid else (to_jsonb(old) ->> 'id')::uuid end;
begin
  perform set_config('moyo.support_edits_maintenance', 'on', true);
  update public.clinic_support_edits set old_value = null, new_value = null, record_id = null, grant_id = null, clinic_id = null, clinician_id = null, reason = 'Kayıt silindi'
   where case when tg_table_name = 'clinics' then clinic_id = rid else record_id = rid end;
  perform set_config('moyo.support_edits_maintenance', '', true);
  return null;
end $$;
revoke execute on function public.clinic_support_edits_wipe() from public, anon, authenticated;
drop trigger if exists clinic_notes_support_wipe on public.clinic_notes;
create trigger clinic_notes_support_wipe after delete on public.clinic_notes for each row execute function public.clinic_support_edits_wipe();
drop trigger if exists clinic_session_records_support_wipe on public.clinic_session_records;
create trigger clinic_session_records_support_wipe after delete on public.clinic_session_records for each row execute function public.clinic_support_edits_wipe();
drop trigger if exists clinics_support_wipe on public.clinics;
create trigger clinics_support_wipe after delete on public.clinics for each row execute function public.clinic_support_edits_wipe();

-- "Destek tarafından düzeltildi" işareti (Moyo Mercek yazar)
alter table public.clinic_notes add column if not exists support_edited_at timestamptz;
alter table public.clinic_session_records add column if not exists support_edited_at timestamptz;

-- Kaydı yazan uzman ve kliniği (kayıt yoksa ya da yazanı boşsa satır yok)
create or replace function public.clinic_record_author(p_kind text, p_record uuid)
returns table (author uuid, clinic uuid) language sql stable security definer set search_path = '' as $$
  select x.author, x.clinic from (
    select n.author_id as author, n.clinic_id as clinic from public.clinic_notes n where p_kind = 'note' and n.id = p_record
    union all select s.author_id, s.clinic_id from public.clinic_session_records s where p_kind = 'session' and s.session_id = p_record
    union all select r.sent_by, r.clinic_id from public.clinic_shared_reports r where p_kind = 'report' and r.id = p_record) x
   where x.author is not null and exists (select 1 from public.clinicians c where c.id = x.author and c.clinic_id = x.clinic)
$$;
revoke execute on function public.clinic_record_author(text, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------- Moyo Mercek (uzman)
create or replace function public.support_grant_create(p_ref text, p_kind text, p_record uuid, p_edit boolean default false)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); r public.support_requests%rowtype; w record; gid uuid;
begin
  if me is null then raise exception 'Giriş yapman gerekiyor' using errcode = '42501'; end if;
  perform public.panel_gate('clinician');
  if p_kind is null or p_kind not in ('note', 'session', 'report') then raise exception 'Geçersiz kayıt türü'; end if;
  select * into w from public.clinic_record_author(p_kind, p_record);
  if not found or w.author <> me then raise exception 'İzni yalnız kaydı yazan uzman verebilir' using errcode = '42501', hint = 'not_author'; end if;
  if p_kind = 'report' and coalesce(p_edit, false) then raise exception 'Aileye gönderilmiş rapor düzeltilemez; yalnız görüntüleme izni verilebilir'; end if;
  select * into r from public.support_requests where ref = upper(btrim(coalesce(p_ref, '')));
  if not found or r.status = 'spam' or lower(btrim(r.email)) is distinct from (select lower(u.email::text) from auth.users u where u.id = me) then
    raise exception 'Bu numarada, hesabının e-posta adresinden açılmış bir destek talebi yok' using errcode = 'P0001', hint = 'request_not_found';
  end if;
  update public.clinic_support_grants set revoked_at = now()
   where clinician_id = me and kind = p_kind and record_id = p_record and revoked_at is null and expires_at > now();
  insert into public.clinic_support_grants (clinic_id, clinician_id, kind, record_id, can_edit, request_id, request_ref)
  values (w.clinic, me, p_kind, p_record, coalesce(p_edit, false), r.id, r.ref) returning id into gid;
  return gid;
end $$;
revoke execute on function public.support_grant_create(text, text, uuid, boolean) from public, anon;
grant execute on function public.support_grant_create(text, text, uuid, boolean) to authenticated;

-- Geri alma ve liste bölüm kapansa da çalışır: uzman iznini her zaman görür ve geri alabilir
create or replace function public.support_grant_revoke(p_grant uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.clinic_support_grants set revoked_at = now() where id = p_grant and clinician_id = auth.uid() and revoked_at is null;
  if not found then raise exception 'İzin bulunamadı'; end if;
end $$;
revoke execute on function public.support_grant_revoke(uuid) from public, anon;
grant execute on function public.support_grant_revoke(uuid) to authenticated;

create or replace function public.support_grants_mine()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'kind', g.kind, 'record_id', g.record_id, 'can_edit', g.can_edit, 'ref', g.request_ref,
           'granted_at', g.granted_at, 'expires_at', g.expires_at, 'revoked_at', g.revoked_at, 'viewed_at', g.viewed_at,
           'active', g.revoked_at is null and g.expires_at > now(),
           'edits', coalesce((select jsonb_agg(jsonb_build_object('field', e.field, 'old', e.old_value, 'new', e.new_value, 'at', e.edited_at) order by e.id)
                                from public.clinic_support_edits e where e.grant_id = g.id), '[]'::jsonb)) order by g.granted_at desc, g.revoked_at desc nulls first), '[]'::jsonb)
    from public.clinic_support_grants g where g.clinician_id = auth.uid()
$$;
revoke execute on function public.support_grants_mine() from public, anon;
grant execute on function public.support_grants_mine() to authenticated;

-- ---------------------------------------------------------------- panel (yalnız owner)
create or replace function public.clinic_grant_of(p_grant uuid)
returns public.clinic_support_grants language plpgsql stable security definer set search_path = '' as $$
declare g public.clinic_support_grants%rowtype;
begin
  perform public.admin_require(array['owner']);
  perform public.panel_gate('clinician');
  select * into g from public.clinic_support_grants where id = p_grant;
  if not found or g.revoked_at is not null or g.expires_at <= now()
     or not exists (select 1 from public.clinic_record_author(g.kind, g.record_id) w where w.author = g.clinician_id and w.clinic = g.clinic_id) then
    raise exception 'Uzmanın izni yok ya da süresi doldu' using errcode = 'P0001', hint = 'grant_expired';
  end if;
  return g;
end $$;
revoke execute on function public.clinic_grant_of(uuid) from public, anon, authenticated;

create or replace function public.admin_clinic_grants(p_ref text default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  perform public.panel_gate('clinician');
  return coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'kind', g.kind, 'can_edit', g.can_edit, 'ref', g.request_ref, 'clinic_id', g.clinic_id,
           'clinic', k.name, 'clinician', c.name, 'granted_at', g.granted_at, 'expires_at', g.expires_at, 'viewed_at', g.viewed_at) order by g.granted_at desc)
    from public.clinic_support_grants g join public.clinics k on k.id = g.clinic_id join public.clinicians c on c.id = g.clinician_id
   where g.revoked_at is null and g.expires_at > now() and (p_ref is null or g.request_ref = upper(btrim(p_ref)))), '[]'::jsonb);
end $$;
revoke execute on function public.admin_clinic_grants(text) from public, anon;
grant execute on function public.admin_clinic_grants(text) to authenticated;

create or replace function public.admin_clinic_record(p_grant uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare g public.clinic_support_grants%rowtype; res jsonb; mail text;
begin
  g := public.clinic_grant_of(p_grant);
  res := case g.kind
    when 'note' then (select jsonb_build_object('body', n.body, 'at', n.created_at) from public.clinic_notes n where n.id = g.record_id)
    when 'session' then (select jsonb_build_object('observation', s.observation, 'worked', s.worked, 'next_step', s.next_step, 'at', s.updated_at)
                           from public.clinic_session_records s where s.session_id = g.record_id)
    else (select jsonb_build_object('title', r.title, 'period_start', r.period_start, 'period_end', r.period_end, 'content', r.content, 'at', r.created_at)
            from public.clinic_shared_reports r where r.id = g.record_id) end;
  update public.clinic_support_grants set viewed_at = coalesce(viewed_at, now()) where id = g.id;
  perform public.admin_log(auth.uid(), 'clinician_record.view', 'clinic', g.clinic_id::text, p_reason, null,
                           jsonb_build_object('ref', g.request_ref, 'kind', g.kind, 'record', g.record_id, 'grant', g.id));
  select u.email::text into mail from auth.users u where u.id = g.clinician_id;
  return jsonb_build_object('id', g.id, 'kind', g.kind, 'can_edit', g.can_edit, 'ref', g.request_ref, 'expires_at', g.expires_at,
                            'written_at', public.support_edit_state(g.request_id, mail) -> 'written_at', 'record', res);
end $$;
revoke execute on function public.admin_clinic_record(uuid, text) from public, anon;
grant execute on function public.admin_clinic_record(uuid, text) to authenticated;

create or replace function public.admin_clinic_record_edit(p_grant uuid, p_field text, p_old text, p_new text, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare g public.clinic_support_grants%rowtype; tbl text; pk text; cur text; val text := nullif(btrim(coalesce(p_new, '')), ''); mail text;
begin
  g := public.clinic_grant_of(p_grant);
  if not g.can_edit then raise exception 'Uzman yalnız görüntüleme izni verdi'; end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Gerekçe yaz (en az 3 harf)'; end if;
  if g.kind = 'note' and p_field = 'body' then tbl := 'clinic_notes'; pk := 'id';
  elsif g.kind = 'session' and p_field in ('observation', 'worked', 'next_step') then tbl := 'clinic_session_records'; pk := 'session_id';
  else raise exception 'Bu alan destekten düzeltilemez'; end if;
  if val is null and g.kind = 'note' then raise exception 'Bu alan boş bırakılamaz'; end if;
  select u.email::text into mail from auth.users u where u.id = g.clinician_id;
  if public.support_edit_state(g.request_id, mail) ->> 'written_at' is null then
    raise exception 'Düzeltmenin içeriği, uzmanın kayıtlı adresinden doğrulanmış e-posta olarak gelmeli' using errcode = 'P0001', hint = 'needs_email';
  end if;
  execute format('select x.%I from public.%I x where x.%I = $1 for update', p_field, tbl, pk) into cur using g.record_id;
  if coalesce(cur, '') is distinct from coalesce(p_old, '') then raise exception 'Kayıt arada değişti; sayfayı yenile' using errcode = 'P0001', hint = 'edit_conflict'; end if;
  if coalesce(cur, '') = coalesce(val, '') then raise exception 'Değer aynı; değişiklik yok'; end if;
  execute format('update public.%I set %I = $1, support_edited_at = now() where %I = $2', tbl, p_field, pk) using val, g.record_id;
  insert into public.clinic_support_edits (grant_id, clinic_id, clinician_id, kind, record_id, field, old_value, new_value, request_ref, reason, admin_id)
  values (g.id, g.clinic_id, g.clinician_id, g.kind, g.record_id, p_field, cur, val, g.request_ref, left(btrim(p_reason), 500), auth.uid());
  perform public.admin_log(auth.uid(), 'clinician_record.edit', 'clinic', g.clinic_id::text, p_reason, null,
                           jsonb_build_object('ref', g.request_ref, 'kind', g.kind, 'field', p_field, 'record', g.record_id, 'grant', g.id));
  insert into public.notifications (user_id, app, kind, title, body, data)
  values (g.clinician_id, 'clinic', 'admin_message', 'Kaydın düzeltildi', 'Destek ekibi, iznin ve yazılı isteğin üzerine bir kaydını düzeltti. Talep no: ' || g.request_ref || '.', '{"from": "admin"}'::jsonb);
end $$;
revoke execute on function public.admin_clinic_record_edit(uuid, text, text, text, text) from public, anon;
grant execute on function public.admin_clinic_record_edit(uuid, text, text, text, text) to authenticated;

-- 3 yıl kuralı bu tabloları da kapsar
create or replace function public.support_access_prune()
returns integer language plpgsql security definer set search_path = '' as $$
declare n integer := 0; k integer; q text;
begin
  perform set_config('moyo.support_edits_maintenance', 'on', true);
  foreach q in array array['support_edits', 'clinic_support_edits'] loop
    execute format('delete from public.%I where edited_at < now() - interval ''3 years''', q);
    get diagnostics k = row_count; n := n + k;
  end loop;
  perform set_config('moyo.support_edits_maintenance', '', true);
  delete from public.support_access where opened_at < now() - interval '3 years';
  get diagnostics k = row_count; n := n + k;
  delete from public.clinic_support_grants where granted_at < now() - interval '3 years';
  get diagnostics k = row_count; n := n + k;
  return n;
end $$;
revoke execute on function public.support_access_prune() from public, anon, authenticated;
grant execute on function public.support_access_prune() to service_role;

-- KVKK veri dökümü (data_export_of): uzmanın desteğe verdiği süreli izinler (bir kez eklenir)
do $$
declare
  d text := pg_get_functiondef('public.data_export_of(uuid)'::regprocedure);
  anchor text := E'\n  return out;\nend';
  addition text := $a$
  -- uzmanın desteğe verdiği süreli izinler
  out := out || jsonb_build_object('destek_izinleri', coalesce((select jsonb_agg(jsonb_build_object('talep', g.request_ref, 'tur', g.kind, 'duzeltme', g.can_edit,
      'verildi', g.granted_at, 'bitis', g.expires_at, 'geri_alindi', g.revoked_at, 'acildi', g.viewed_at,
      'duzeltmeler', (select count(*) from public.clinic_support_edits e where e.grant_id = g.id)) order by g.granted_at)
    from public.clinic_support_grants g where g.clinician_id = p_user), '[]'));$a$;
begin
  if position('destek_izinleri' in d) > 0 then return; end if;
  if (length(d) - length(replace(d, anchor, ''))) <> length(anchor) then
    raise exception 'data_export_of beklenen biçimde değil; elle güncellenmeli';
  end if;
  execute replace(d, anchor, addition || anchor);
end $$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
