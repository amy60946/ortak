-- Kurumsal satış: kurum (okul, işveren, merkez, diğer), sözleşme takibi, katılım kodu, aile katılımı, Moyo Mercek
-- kurum paketi ve kuruma verilebilen toplu özet. Sözleşme: sozlesme/kurumsal.md. Test: supabase/test/test_kurumsal.sql.
--
-- Değişmez kurallar (sunucuda):
--  1. Kuruma kişisel veri gitmez: kurumun oturumu yoktur; özet 10'un altındaki sayıyı göstermez, üstünü 5'e yuvarlar.
--  2. Kurum kimin katıldığını göremez; hangi ailenin hangi kodla katıldığı da kaydedilmez. Kişiye özel (tek kullanımlık) kod
--     yoktur: kurum, birine verdiği kodu sonradan deneyip kullanıldığını anlayabilirdi.
--  3. Kod uygulamada hiçbir özelliği açmaz (Apple 3.1.1); yalnız aileyi kurumun programına ekler.
--  4. Sözleşme ve veri eki imzalanmadan (okulda ayrıca izin teyidi olmadan) pilot ya da etkin aşamaya geçilemez.
--  5. Aile istediği an ayrılır, satırı silinir; ailenin Moyo'daki verisi sözleşmeye bağlı değildir.
-- Tekrar çalıştırılabilir.

-- ---------------------------------------------------------------- 1. tablolar
create table if not exists public.orgs (
  id               uuid primary key default gen_random_uuid(),
  name             text not null check (char_length(name) between 2 and 120),
  kind             text not null check (kind in ('okul', 'isveren', 'merkez', 'diger')),
  stage            text not null default 'aday' check (stage in ('aday', 'gorusme', 'teklif', 'pilot', 'aktif', 'bitti')),
  starts_on        date,
  ends_on          date,
  family_quota     integer not null default 0 check (family_quota between 0 and 100000),
  clinician_quota  integer not null default 0 check (clinician_quota between 0 and 1000),
  annual_fee_try   numeric(12, 2) check (annual_fee_try is null or annual_fee_try >= 0),   -- KDV hariç, sözleşmedeki tutar
  contact_name     text not null default '' check (char_length(contact_name) <= 120),
  contact_email    text not null default '' check (char_length(contact_email) <= 200),
  note             text not null default '' check (char_length(note) <= 2000),
  checks           jsonb not null default '{}'::jsonb,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  ended_at         timestamptz,   -- 'bitti' olduğu an; saklama süresi buradan da işler (sonraki düzenleme geciktirmez)
  check (ends_on is null or starts_on is null or ends_on > starts_on)
);

create table if not exists public.org_codes (
  id           uuid primary key default gen_random_uuid(),
  org_id       uuid not null references public.orgs (id) on delete cascade,
  code         text not null unique check (code ~ '^[A-Z0-9]{8,16}$'),
  label        text not null default '' check (char_length(label) <= 80),
  uses         integer not null default 0,
  disabled_at  timestamptz,
  created_at   timestamptz not null default now()
);
create index if not exists org_codes_org_idx on public.org_codes (org_id);

-- Bir aile aynı anda tek programda. Kullanılan kod ve ekleyen ebeveyn bilerek kaydedilmez.
create table if not exists public.org_families (
  family_id       uuid primary key references public.families (id) on delete cascade,
  org_id          uuid not null references public.orgs (id) on delete cascade,
  notice_version  text not null check (char_length(notice_version) between 1 and 60),
  joined_at       timestamptz not null default now()
);
create index if not exists org_families_org_idx on public.org_families (org_id);

create table if not exists public.org_clinics (
  clinic_id   uuid primary key references public.clinics (id) on delete cascade,
  org_id      uuid not null references public.orgs (id) on delete cascade,
  plan_id     text not null references public.billing_plans (id),
  created_at  timestamptz not null default now()
);
create index if not exists org_clinics_org_idx on public.org_clinics (org_id);

-- Kuruma verilen özet bir kez hesaplanır ve saklanır: aynı dönemin ikinci hesabı (ör. bir aile ayrılınca) farktan kişi gösterirdi.
create table if not exists public.org_reports (
  org_id      uuid not null references public.orgs (id) on delete cascade,
  quarter     date not null,
  data        jsonb not null,
  created_at  timestamptz not null default now(),
  primary key (org_id, quarter)
);

alter table public.orgs enable row level security;
alter table public.org_codes enable row level security;
alter table public.org_families enable row level security;
alter table public.org_clinics enable row level security;
alter table public.org_reports enable row level security;
revoke all on public.orgs, public.org_codes, public.org_families, public.org_clinics, public.org_reports from anon, authenticated;

-- ---------------------------------------------------------------- 2. Moyo Mercek kurum paketleri (faturayla satılır)
-- package = 'clinic': uygulamalar Klinik paketi gibi davranır. active = false: uygulamadaki paket listesinde görünmez.
-- Fiyat sözleşmededir; boş fiyat gelir göstergelerine girmez.
alter table public.billing_plans alter column price_try drop not null;
insert into public.billing_plans (id, package, period, seat_limit, price_try, apple_product_id, sort, active) values
  ('kurum_10',  'clinic', 'yearly', 10,  null, null, 90, false),
  ('kurum_25',  'clinic', 'yearly', 25,  null, null, 91, false),
  ('kurum_50',  'clinic', 'yearly', 50,  null, null, 92, false),
  ('kurum_100', 'clinic', 'yearly', 100, null, null, 93, false)
on conflict (id) do nothing;

insert into public.feature_flags (key, enabled, description) values
  ('kurumsal', false, 'Moyo: "Kurum programı" (kurum koduyla katılma ve ayrılma) görünür')
on conflict (key) do nothing;

-- Denetim kaydı kurum işlemlerini de tutar
alter table public.admin_audit drop constraint if exists admin_audit_target_type_check;
alter table public.admin_audit add constraint admin_audit_target_type_check check (target_type in ('user', 'family', 'clinic', 'flag', 'config', 'admin', 'system', 'org'));

-- ---------------------------------------------------------------- 3. yardımcılar
create or replace function public.org_today()
returns date language sql stable set search_path = '' as $$ select (now() at time zone 'Europe/Istanbul')::date $$;

create or replace function public.org_open(o public.orgs)
returns boolean language sql stable set search_path = '' as $$
  select o.stage in ('pilot', 'aktif') and o.starts_on <= public.org_today() and o.ends_on >= public.org_today()
$$;

-- Aşama değişmeden önce işaretlenmesi zorunlu maddeler
create or replace function public.org_required_checks(p_kind text)
returns text[] language sql immutable set search_path = '' as $$
  select case when p_kind = 'okul' then array['sozlesme', 'veri', 'izin'] else array['sozlesme', 'veri'] end
$$;

-- Kuruma gösterilecek sayı: 10'un altı gizli (null), üstü 5'in katına aşağı yuvarlanır.
create or replace function public.org_mask(n bigint)
returns integer language sql immutable set search_path = '' as $$
  select case when n >= 10 then (n / 5 * 5)::integer end
$$;

create or replace function public.org_flag_on()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select enabled from public.feature_flags where key = 'kurumsal'), false)
$$;

-- İşverende kontenjan 10'dan küçük olamaz: "kontenjan doldu" iletisi küçük bir katılım sayısını ele verirdi.
create or replace function public.org_check_quota(o public.orgs)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if o.kind = 'isveren' and o.family_quota < 10 then raise exception 'İşverende aile kontenjanı en az 10 olmalı'; end if;
  if o.family_quota < (select count(*) from public.org_families where org_id = o.id) then
    raise exception 'Aile kontenjanı katılan aile sayısının altına inemez';
  end if;
  if o.clinician_quota < coalesce((select sum(p.seat_limit) from public.org_clinics c join public.billing_plans p on p.id = c.plan_id
                                    where c.org_id = o.id), 0) then
    raise exception 'Uzman kontenjanı bağlı ekiplerin paketinin altına inemez';
  end if;
end $$;

create or replace function public.org_code_clean(p_code text)
returns text language sql immutable set search_path = '' as $$
  select left(regexp_replace(upper(translate(coalesce(p_code, ''), 'ıi', 'II')), '[^A-Z0-9]', '', 'g'), 16)
$$;

-- ---------------------------------------------------------------- 4. ebeveyn
-- Katılmadan önce kurum adını gösterir.
create or replace function public.org_preview(p_code text)
returns json language plpgsql security definer set search_path = '' as $$
declare
  t json;
  o public.orgs%rowtype;
begin
  if public.my_family_id() is null then raise exception 'Yetkisiz' using errcode = '42501'; end if;
  if not public.org_flag_on() then raise exception 'Kurum programı şu an kapalı'; end if;
  t := public.code_throttled();
  if t is not null then return t; end if;
  select x.* into o from public.org_codes c join public.orgs x on x.id = c.org_id
   where c.code = public.org_code_clean(p_code) and c.disabled_at is null;
  if not found or not public.org_open(o) then
    return public.code_failed('Bu kurum kodu geçerli değil. Kodu kurumundan yeniden iste.');
  end if;
  return json_build_object('name', o.name, 'kind', o.kind, 'ends_on', o.ends_on);
end $$;

create or replace function public.org_join(p_code text, p_notice_version text)
returns json language plpgsql security definer set search_path = '' as $$
declare
  fam uuid := public.my_family_id();
  t json;
  c public.org_codes%rowtype;
  o public.orgs%rowtype;
  cur uuid;
begin
  if fam is null then raise exception 'Yetkisiz' using errcode = '42501'; end if;
  if not public.org_flag_on() then raise exception 'Kurum programı şu an kapalı'; end if;
  if char_length(trim(coalesce(p_notice_version, ''))) = 0 then raise exception 'Bilgilendirme metni onayı eksik'; end if;
  t := public.code_throttled();
  if t is not null then return t; end if;
  -- Kilit sırası her zaman kurum → kod; aynı anda gelen iki aile kotayı aşamaz
  select x.* into o from public.orgs x
   where x.id = (select k.org_id from public.org_codes k where k.code = public.org_code_clean(p_code)) for update;
  if found then select * into c from public.org_codes where code = public.org_code_clean(p_code) for update; end if;
  if o.id is null or c.id is null or c.disabled_at is not null or not public.org_open(o) then
    return public.code_failed('Bu kurum kodu geçerli değil. Kodu kurumundan yeniden iste.');
  end if;
  select org_id into cur from public.org_families where family_id = fam;
  if cur = o.id then return public.org_mine(); end if;
  if cur is not null then raise exception 'Ailen başka bir kurumun programında. Önce o programdan ayrıl.'; end if;
  if (select count(*) from public.org_families where org_id = o.id) >= o.family_quota then
    raise exception 'Kurumun aile kontenjanı doldu. Kurumuna haber ver.';
  end if;
  insert into public.org_families (family_id, org_id, notice_version) values (fam, o.id, left(trim(p_notice_version), 60));
  update public.org_codes set uses = uses + 1 where id = c.id;
  return public.org_mine();
end $$;

create or replace function public.org_mine()
returns json language sql stable security definer set search_path = '' as $$
  select json_build_object('name', o.name, 'kind', o.kind, 'joined_at', f.joined_at, 'ends_on', o.ends_on, 'open', public.org_open(o))
    from public.org_families f join public.orgs o on o.id = f.org_id
   where f.family_id = public.my_family_id()
$$;

create or replace function public.org_leave()
returns void language plpgsql security definer set search_path = '' as $$
begin
  if public.my_family_id() is null then raise exception 'Yetkisiz' using errcode = '42501'; end if;
  delete from public.org_families where family_id = public.my_family_id();
end $$;

-- ---------------------------------------------------------------- 5. yönetim paneli
create or replace function public.admin_orgs()
returns json language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['finance', 'support']);
  return coalesce((select json_agg(json_build_object(
      'id', o.id, 'name', o.name, 'kind', o.kind, 'stage', o.stage, 'starts_on', o.starts_on, 'ends_on', o.ends_on,
      'family_quota', o.family_quota, 'clinician_quota', o.clinician_quota, 'open', public.org_open(o), 'checks', o.checks,
      'families', (select count(*) from public.org_families f where f.org_id = o.id),
      'clinics', (select count(*) from public.org_clinics c where c.org_id = o.id)) order by o.updated_at desc)
    from public.orgs o), '[]'::json);
end $$;

create or replace function public.admin_org(p_id uuid)
returns json language plpgsql stable security definer set search_path = '' as $$
declare o public.orgs%rowtype;
begin
  perform public.admin_require(array['finance', 'support']);
  select * into o from public.orgs where id = p_id;
  if not found then raise exception 'Kurum bulunamadı'; end if;
  -- Katılan ailelerin listesi bilerek dönmez: yalnız sayı.
  return json_build_object(
    'org', to_jsonb(o), 'open', public.org_open(o), 'required', public.org_required_checks(o.kind),
    'families', (select count(*) from public.org_families f where f.org_id = o.id),
    'codes', coalesce((select json_agg(json_build_object('id', c.id, 'code', c.code, 'label', c.label,
                 'uses', c.uses, 'disabled_at', c.disabled_at, 'created_at', c.created_at) order by c.created_at desc, c.code)
               from public.org_codes c where c.org_id = o.id), '[]'::json),
    'clinics', coalesce((select json_agg(json_build_object('id', k.id, 'name', k.name, 'plan_id', c.plan_id, 'period_end', k.period_end,
                 'clinicians', (select count(*) from public.clinic_members m where m.clinic_id = k.id and m.status = 'active')) order by k.name)
               from public.org_clinics c join public.clinics k on k.id = c.clinic_id where c.org_id = o.id), '[]'::json));
end $$;

create or replace function public.admin_org_save(p_id uuid, p_data jsonb, p_reason text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.admin_require(array['finance']);
  old public.orgs%rowtype;
  n public.orgs%rowtype;
begin
  if p_id is not null then
    select * into old from public.orgs where id = p_id for update;
    if not found then raise exception 'Kurum bulunamadı'; end if;
    n := old;
  else
    n.id := gen_random_uuid(); n.stage := 'aday'; n.checks := '{}'; n.created_at := now();
    n.family_quota := 0; n.clinician_quota := 0; n.contact_name := ''; n.contact_email := ''; n.note := '';
  end if;
  -- Yalnız gönderilen alanlar değişir; aşama ve kontrol listesi kendi işlevlerinden
  if p_data ? 'name' then n.name := trim(p_data ->> 'name'); end if;
  if p_data ? 'kind' then n.kind := p_data ->> 'kind'; end if;
  if p_data ? 'starts_on' then n.starts_on := nullif(p_data ->> 'starts_on', '')::date; end if;
  if p_data ? 'ends_on' then n.ends_on := nullif(p_data ->> 'ends_on', '')::date; end if;
  if p_data ? 'family_quota' then n.family_quota := coalesce(nullif(p_data ->> 'family_quota', '')::integer, 0); end if;
  if p_data ? 'clinician_quota' then n.clinician_quota := coalesce(nullif(p_data ->> 'clinician_quota', '')::integer, 0); end if;
  if p_data ? 'annual_fee_try' then n.annual_fee_try := nullif(p_data ->> 'annual_fee_try', '')::numeric; end if;
  if p_data ? 'contact_name' then n.contact_name := trim(coalesce(p_data ->> 'contact_name', '')); end if;
  if p_data ? 'contact_email' then n.contact_email := lower(trim(coalesce(p_data ->> 'contact_email', ''))); end if;
  if p_data ? 'note' then n.note := trim(coalesce(p_data ->> 'note', '')); end if;
  if char_length(coalesce(n.name, '')) < 2 then raise exception 'Kurum adını yaz'; end if;
  if n.kind is null or n.kind not in ('okul', 'isveren', 'merkez', 'diger') then raise exception 'Kurum türünü seç'; end if;
  if n.ends_on is not null and n.starts_on is not null and n.ends_on <= n.starts_on then
    raise exception 'Bitiş tarihi başlangıçtan sonra olmalı';
  end if;
  if n.stage = 'bitti' and (n.kind, n.starts_on, n.ends_on) is distinct from (old.kind, old.starts_on, old.ends_on) then
    raise exception 'Biten programın türü ve tarihleri değişmez; önce yeniden aç';
  end if;
  if n.stage in ('pilot', 'aktif') then
    if n.starts_on is null or n.ends_on is null then raise exception 'Süren programın tarihleri boş bırakılamaz'; end if;
    if n.kind <> old.kind then raise exception 'Süren programın türü değişmez'; end if;
    if old.ends_on < public.org_today() and n.ends_on > old.ends_on then
      raise exception 'Süresi dolmuş sözleşme uzatılamaz; programı bitir, sonra yeni sözleşmeyle yeniden aç';
    end if;
    if old.starts_on <= public.org_today() and n.starts_on > public.org_today() then
      raise exception 'Başlamış programın başlangıcı ileri alınamaz';
    end if;
    perform public.org_check_quota(n);
  end if;
  n.updated_at := now();
  if p_id is null then
    insert into public.orgs select n.*;
  else
    update public.orgs set name = n.name, kind = n.kind, starts_on = n.starts_on, ends_on = n.ends_on, family_quota = n.family_quota,
           clinician_quota = n.clinician_quota, annual_fee_try = n.annual_fee_try, contact_name = n.contact_name,
           contact_email = n.contact_email, note = n.note, updated_at = n.updated_at where id = p_id;
    if n.stage in ('pilot', 'aktif') and n.ends_on is distinct from old.ends_on then perform public.org_sync_clinics(p_id); end if;
  end if;
  -- İletişim kişisi denetim kaydına yazılmaz
  perform public.admin_log(me, case when p_id is null then 'org.create' else 'org.update' end, 'org', n.id::text, p_reason,
    case when p_id is null then null else to_jsonb(old) - '{contact_name,contact_email,note}'::text[] end,
    to_jsonb(n) - '{contact_name,contact_email,note}'::text[]);
  return n.id;
end $$;

create or replace function public.admin_org_check(p_id uuid, p_key text, p_done boolean, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.admin_require(array['finance']);
  o public.orgs%rowtype;
begin
  if p_done is null or p_key is null or p_key not in ('yetkili', 'guvenlik', 'mali', 'sozlesme', 'veri', 'izin', 'veli', 'bordro', 'duyuru', 'egitim', 'rapor', 'yenileme') then
    raise exception 'Geçersiz kontrol maddesi';
  end if;
  select * into o from public.orgs where id = p_id for update;
  if not found then raise exception 'Kurum bulunamadı'; end if;
  if not p_done and o.stage in ('pilot', 'aktif') and p_key = any (public.org_required_checks(o.kind)) then
    raise exception 'Program sürerken zorunlu madde geri alınamaz; önce programı bitir';
  end if;
  update public.orgs set checks = case when p_done then checks || jsonb_build_object(p_key, now()) else checks - p_key end,
         updated_at = now() where id = p_id;
  perform public.admin_log(me, 'org.check', 'org', p_id::text, p_reason, null, jsonb_build_object('key', p_key, 'done', p_done));
end $$;

create or replace function public.admin_org_stage(p_id uuid, p_stage text, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.admin_require(array['finance']);
  o public.orgs%rowtype;
begin
  select * into o from public.orgs where id = p_id for update;
  if not found then raise exception 'Kurum bulunamadı'; end if;
  if p_stage is null or p_stage not in ('aday', 'gorusme', 'teklif', 'pilot', 'aktif', 'bitti') then raise exception 'Geçersiz aşama'; end if;
  if o.stage in ('pilot', 'aktif') and p_stage not in ('pilot', 'aktif', 'bitti') then
    raise exception 'Süren program geri alınamaz; bitir';
  end if;
  -- Biten kurum yeni sözleşmeyle temiz başlar: eski onaylar, kodlar, katılımlar ve ekip bağı taşınmaz.
  -- (Ekibin geçiş süresi üyelik satırında sürer; ekip yeniden bağlanır.)
  if o.stage = 'bitti' and p_stage <> 'bitti' then
    if p_stage in ('pilot', 'aktif') then raise exception 'Biten kurumu önce aday, görüşme ya da teklif aşamasına al'; end if;
    delete from public.org_codes where org_id = p_id;
    delete from public.org_families where org_id = p_id;
    delete from public.org_clinics where org_id = p_id;
    update public.orgs set checks = '{}', starts_on = null, ends_on = null, ended_at = null where id = p_id;
    o.starts_on := null; o.ends_on := null;
  end if;
  if p_stage in ('pilot', 'aktif') then
    perform public.org_check_quota(o);
    if o.starts_on is null or o.ends_on is null then raise exception 'Önce sözleşmenin başlangıç ve bitiş tarihini gir'; end if;
    if o.ends_on < public.org_today() then raise exception 'Bitiş tarihi geçmiş'; end if;
    if not (o.checks ?& public.org_required_checks(o.kind)) then
      raise exception 'Zorunlu maddeler eksik: sözleşme ve veri eki (okulda ayrıca izin teyidi) işaretlenmeli';
    end if;
  end if;
  update public.orgs set stage = p_stage, updated_at = now(),
         ended_at = case when p_stage = 'bitti' then coalesce(ended_at, now()) end,
         ends_on = case when p_stage = 'bitti' and o.stage in ('pilot', 'aktif') and o.starts_on < public.org_today()
                        then least(ends_on, public.org_today()) else ends_on end
   where id = p_id;
  if o.stage in ('pilot', 'aktif') or p_stage in ('pilot', 'aktif') then perform public.org_sync_clinics(p_id); end if;
  perform public.admin_log(me, 'org.stage', 'org', p_id::text, p_reason, jsonb_build_object('stage', o.stage), jsonb_build_object('stage', p_stage));
end $$;

-- Ortak kod: kurumdaki herkes aynı kodu kullanır; sınır aile kontenjanıdır. Kod sızarsa kapatılır, yenisi üretilir.
create or replace function public.admin_org_code_add(p_id uuid, p_label text, p_reason text)
returns text language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.admin_require(array['finance']);
  c text;
begin
  perform 1 from public.orgs where id = p_id and stage in ('pilot', 'aktif') for update;
  if not found then raise exception 'Kod yalnız pilot ya da etkin kurum için üretilir'; end if;
  loop
    c := public.random_code(10);
    insert into public.org_codes (org_id, code, label) values (p_id, c, left(trim(coalesce(p_label, '')), 80)) on conflict (code) do nothing;
    exit when found;
  end loop;
  perform public.admin_log(me, 'org.code_add', 'org', p_id::text, p_reason, null, null);
  return c;
end $$;

create or replace function public.admin_org_codes_disable(p_id uuid, p_code_id uuid, p_reason text)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.admin_require(array['finance']);
  n integer;
begin
  -- p_code_id boşsa kurumun bütün açık kodları kapanır
  update public.org_codes set disabled_at = now()
   where org_id = p_id and disabled_at is null and (p_code_id is null or id = p_code_id);
  get diagnostics n = row_count;
  if n = 0 then raise exception 'Kapatılacak açık kod yok'; end if;
  perform public.admin_log(me, 'org.codes_disable', 'org', p_id::text, p_reason, null, jsonb_build_object('count', n));
  return n;
end $$;

-- Moyo Mercek ekibini kuruma bağlar. Üyelik sözleşme bitişinden 30 gün sonrasına kadar sürer (geçiş süresi).
create or replace function public.org_sync_clinics(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  o public.orgs%rowtype;
  r record;
begin
  select * into o from public.orgs where id = p_id;
  if o.ends_on is null then return; end if;
  for r in select * from public.org_clinics where org_id = p_id loop
    perform public.billing_apply('manual', 'org:' || p_id || ':' || r.clinic_id, r.clinic_id, r.plan_id,
      case when o.stage in ('pilot', 'aktif') then 'active' else 'canceled' end,
      ((case when o.stage in ('pilot', 'aktif') then o.ends_on else least(o.ends_on, public.org_today()) end + 31)::timestamp
        at time zone 'Europe/Istanbul'), false, 'PRODUCTION', jsonb_build_object('org', p_id));
  end loop;
end $$;

create or replace function public.admin_org_clinic_attach(p_id uuid, p_clinic uuid, p_plan_id text, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.admin_require(array['finance']);
  o public.orgs%rowtype;
  seats integer;
begin
  select * into o from public.orgs where id = p_id for update;
  if not found or o.stage not in ('pilot', 'aktif') then raise exception 'Ekip yalnız pilot ya da etkin kuruma bağlanır'; end if;
  if o.kind = 'isveren' then raise exception 'İşverene ekip bağlanmaz'; end if;
  if o.starts_on > public.org_today() then raise exception 'Ekip sözleşme başlayınca bağlanır'; end if;
  if o.ends_on < public.org_today() then raise exception 'Sözleşmenin süresi dolmuş'; end if;
  select seat_limit into seats from public.billing_plans where id = p_plan_id and p_plan_id like 'kurum\_%';
  if not found then raise exception 'Kurum paketini seç'; end if;
  -- Klinik satırı kilitlenir: iki kurum aynı ekibi aynı anda bağlayamaz
  perform 1 from public.clinics where id = p_clinic for update;
  if not found then raise exception 'Klinik bulunamadı'; end if;
  if exists (select 1 from public.org_clinics where clinic_id = p_clinic and org_id <> p_id) then
    raise exception 'Bu ekip başka bir kuruma bağlı';
  end if;
  if (select count(*) from public.clinic_members where clinic_id = p_clinic and status = 'active') > seats then
    raise exception 'Ekipteki etkin uzman sayısı bu paketi aşıyor (en çok %)', seats;
  end if;
  if seats + coalesce((select sum(p.seat_limit) from public.org_clinics c join public.billing_plans p on p.id = c.plan_id
                        where c.org_id = p_id and c.clinic_id <> p_clinic), 0) > o.clinician_quota then
    raise exception 'Sözleşmedeki uzman kontenjanı aşılıyor (%)', o.clinician_quota;
  end if;
  insert into public.org_clinics (clinic_id, org_id, plan_id) values (p_clinic, p_id, p_plan_id)
  on conflict (clinic_id) do update set plan_id = excluded.plan_id;
  perform public.org_sync_clinics(p_id);
  perform public.admin_log(me, 'org.clinic_attach', 'org', p_id::text, p_reason, null, jsonb_build_object('clinic', p_clinic, 'plan', p_plan_id));
end $$;

create or replace function public.admin_org_clinic_detach(p_id uuid, p_clinic uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.admin_require(array['finance']);
  r public.org_clinics%rowtype;
  until timestamptz;
begin
  perform 1 from public.orgs where id = p_id for update;
  delete from public.org_clinics where org_id = p_id and clinic_id = p_clinic returning * into r;
  if r.clinic_id is null then raise exception 'Ekip bu kuruma bağlı değil'; end if;
  -- Süresi dolmuş ya da daha erken bitecek üyelik uzamaz
  select least(now() + interval '30 days', s.period_end) into until from public.billing_subscriptions s
   where s.source = 'manual' and s.external_id = 'org:' || p_id || ':' || p_clinic;
  perform public.billing_apply('manual', 'org:' || p_id || ':' || p_clinic, p_clinic, r.plan_id, 'canceled', until, false, 'PRODUCTION', jsonb_build_object('org', p_id));
  perform public.admin_log(me, 'org.clinic_detach', 'org', p_id::text, p_reason, jsonb_build_object('clinic', p_clinic), null);
end $$;

-- Kuruma gönderilebilen tek veri: tamamlanmış takvim çeyreği (p_quarter = çeyreğin ilk günü). Sayılar gizleme kuralından geçer.
-- Özeti gece işi çeyrek biter bitmez kaydeder (sonradan ayrılan aile sonucu değiştirmesin); iş çalışmadıysa panel ilk açılışta kaydeder.
create or replace function public.org_report_make(p_id uuid, p_quarter date)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  o public.orgs%rowtype;
  p_to date;
  d0 date;   -- ölçüm aralığı: çeyrek ile sözleşme süresinin kesişimi
  d1 date;
  t0 timestamptz;
  t1 timestamptz;
  joined bigint;
  opened bigint;
  approving bigint;
  linked bigint;
  res jsonb;
begin
  select * into o from public.orgs where id = p_id for update;
  if not found then raise exception 'Kurum bulunamadı'; end if;
  if p_quarter is null or p_quarter <> date_trunc('quarter', p_quarter::timestamp)::date
     or (p_quarter + interval '3 months')::date > public.org_today() then
    raise exception 'Özet yalnız tamamlanmış takvim çeyreği için hazırlanır';
  end if;
  select data into res from public.org_reports where org_id = p_id and quarter = p_quarter;
  if found then return res; end if;
  p_to := (p_quarter + interval '3 months')::date - 1;
  if o.stage not in ('pilot', 'aktif', 'bitti') or o.starts_on is null or o.starts_on > p_to or o.ends_on < p_quarter
     or (o.ended_at at time zone 'Europe/Istanbul')::date < greatest(p_quarter, o.starts_on) then
    raise exception 'Bu çeyrekte süren program yok';
  end if;
  d0 := greatest(p_quarter, o.starts_on);
  d1 := least(p_to, o.ends_on, (o.ended_at at time zone 'Europe/Istanbul')::date);
  t0 := d0::timestamp at time zone 'Europe/Istanbul';
  t1 := (d1 + 1)::timestamp at time zone 'Europe/Istanbul';
  select count(*) into joined from public.org_families f where f.org_id = p_id and f.joined_at < t1;
  -- activity_days.day sunucu gününü (UTC) tutar, saati tutmaz: çeyrek sınırında ilk 3 saat önceki güne sayılır (toplu sayı için yeterli)
  select count(*) into opened from public.org_families f where f.org_id = p_id and f.joined_at < t1
     and exists (select 1 from public.activity_days d join public.profiles p on p.id = d.user_id
                  where p.family_id = f.family_id and d.app = 'parent' and d.day between greatest(d0, (f.joined_at at time zone 'UTC')::date) and d1);
  select count(*) into approving from public.org_families f where f.org_id = p_id and f.joined_at < t1
     and exists (select 1 from public.completions c where c.family_id = f.family_id and c.status = 'approved'
                    and c.reviewed_at >= greatest(t0, f.joined_at) and c.reviewed_at < t1);
  -- Ekibe bağlı aile sayısı yalnız okul ve merkeze verilir (hukuk/25 md. 3.1)
  if o.kind in ('okul', 'merkez') then
    select count(distinct l.family_id) into linked from public.org_clinics k join public.clinic_links l on l.clinic_id = k.clinic_id
     where k.org_id = p_id and k.created_at < t1 and l.status = 'active' and l.created_at < t1;
  end if;
  res := jsonb_build_object('org', o.name, 'kind', o.kind, 'from', p_quarter, 'to', p_to, 'threshold', 10, 'rounding', 5,
    'family_quota', o.family_quota,
    'joined', public.org_mask(joined),
    'opened', case when joined >= 10 then public.org_mask(opened) end,
    'approving', case when joined >= 10 then public.org_mask(approving) end,
    'linked_families', public.org_mask(linked));
  insert into public.org_reports (org_id, quarter, data) values (p_id, p_quarter, res);
  return res;
end $$;

create or replace function public.admin_org_report(p_id uuid, p_quarter date)
returns json language plpgsql security definer set search_path = '' as $$
begin
  perform public.admin_require(array['finance', 'support']);
  return public.org_report_make(p_id, p_quarter)::json;
end $$;

-- Her gece: biten son çeyreğin eksik özetleri. Biri hata verirse ötekiler sürer.
create or replace function public.org_reports_close()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  q date := (date_trunc('quarter', public.org_today()::timestamp) - interval '3 months')::date;
  r record;
  n integer := 0;
begin
  for r in select o.id from public.orgs o
            where o.stage in ('pilot', 'aktif', 'bitti') and o.starts_on < (q + interval '3 months')::date and o.ends_on >= q
              and (o.ended_at is null or (o.ended_at at time zone 'Europe/Istanbul')::date >= greatest(q, o.starts_on))
              and not exists (select 1 from public.org_reports x where x.org_id = o.id and x.quarter = q) loop
    begin
      perform public.org_report_make(r.id, q);
      n := n + 1;
    exception when others then raise warning 'Kurum özeti kaydedilemedi: % (%)', r.id, sqlerrm;
    end;
  end loop;
  return n;
end $$;

-- Panelden elle üyelik: kurum paketi yalnız sözleşme kapısından (admin_org_clinic_attach) verilir, kaldırma kurum üyeliğine dokunmaz.
create or replace function public.admin_clinic_grant(p_clinic uuid, p_plan_id text, p_until timestamptz, p_reason text)
returns json language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.admin_require(array['finance']);
  res json;
begin
  if p_until is null or p_until <= now() or p_until > now() + interval '2 years' then
    raise exception 'Bitiş tarihi bugünden sonra ve en çok 2 yıl içinde olmalı';
  end if;
  if p_plan_id like 'kurum\_%' then raise exception 'Kurum paketi Kurumlar sayfasından verilir'; end if;
  res := public.billing_apply('manual', 'admin:' || gen_random_uuid()::text, p_clinic, p_plan_id, 'active', p_until, false,
                              'PRODUCTION', jsonb_build_object('admin', me));
  perform public.admin_log(me, 'clinic.grant', 'clinic', p_clinic::text, p_reason, null,
                           jsonb_build_object('plan_id', p_plan_id, 'until', p_until));
  return res;
end $$;

create or replace function public.admin_clinic_revoke(p_clinic uuid, p_reason text)
returns json language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.admin_require(array['finance']);
  s record;
  n integer := 0;
begin
  for s in select external_id, plan_id from public.billing_subscriptions
            where clinic_id = p_clinic and source = 'manual' and external_id not like 'org:%' and status in ('active', 'canceled') loop
    perform public.billing_apply('manual', s.external_id, p_clinic, s.plan_id, 'expired', now(), false);
    n := n + 1;
  end loop;
  if n = 0 then raise exception 'Elle verilmiş üyelik yok (kurum üyeliği Kurumlar sayfasından ayrılır)'; end if;
  perform public.admin_log(me, 'clinic.revoke', 'clinic', p_clinic::text, p_reason, jsonb_build_object('count', n), null);
  return json_build_object('revoked', n, 'active', public.clinic_active(p_clinic));
end $$;

-- ---------------------------------------------------------------- 6. "Verimi indir" ve saklama
create or replace function public.org_export_of(p_user uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('kurum', o.name, 'katilma', f.joined_at, 'bilgilendirme_surumu', f.notice_version)
    from public.profiles p join public.org_families f on f.family_id = p.family_id join public.orgs o on o.id = f.org_id
   where p.id = p_user
$$;

create or replace function public.my_data_export()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  app text;
begin
  if me is null or coalesce((select is_anonymous from auth.users where id = me), true) then
    raise exception 'Giriş gerekli' using errcode = '42501';
  end if;
  if (select count(*) from public.app_events where user_id = me and event = 'kvkk.data_export'
        and occurred_at > now() - interval '1 day') >= 5 then
    raise exception 'Bugün en çok 5 kez indirebilirsin; yarın yeniden dene';
  end if;
  app := case when exists (select 1 from public.clinicians where id = me) then 'clinic' else 'parent' end;
  insert into public.app_events (user_id, app, event) values (me, app, 'kvkk.data_export');
  return public.data_export_of(me) || jsonb_build_object('kurum_programi', public.org_export_of(me));
end $$;

create or replace function public.admin_user_export(p_user uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['support']); out jsonb;
begin
  out := public.data_export_of(p_user) || jsonb_build_object('kurum_programi', public.org_export_of(p_user));
  perform public.admin_log(me, 'user.data_export', 'user', p_user::text, p_reason);
  return out;
end $$;

-- Sözleşme bittikten 90 gün sonra katılım kayıtları ve kodlar silinir (kurum satırı ticari kayıt olarak kalır).
create or replace function public.org_prune()
returns integer language plpgsql security definer set search_path = '' as $$
declare n integer;
begin
  delete from public.org_families f using public.orgs o where o.id = f.org_id
     and (o.ends_on < public.org_today() - 90 or o.ended_at < now() - interval '90 days');
  get diagnostics n = row_count;
  delete from public.org_codes c using public.orgs o where o.id = c.org_id
     and (o.ends_on < public.org_today() - 90 or o.ended_at < now() - interval '90 days');
  return n;
end $$;

create or replace function public.billing_recompute(p_clinic_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  best record;
  last record;
begin
  -- Seçimden önce klinik kilitlenir: aynı anda işlenen iki abonelikten eskisi yenisini ezemez.
  -- (no key update: abonelik satırının yabancı anahtar kilidiyle çakışmaz)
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
end $$;
revoke execute on function public.billing_recompute(uuid) from public, anon, authenticated;

-- Kurum paketi kendiliğinden dolunca kliniğin başka geçerli aboneliği (ör. App Store) devreye girer.
create or replace function public.org_refresh_clinics()
returns integer language plpgsql security definer set search_path = '' as $$
declare r record; n integer := 0;
begin
  for r in select c.id from public.clinics c
            where c.plan in ('solo', 'clinic') and c.period_end <= now()
              and exists (select 1 from public.billing_subscriptions s where s.clinic_id = c.id and s.source = 'manual' and s.external_id like 'org:%')
              and exists (select 1 from public.billing_subscriptions s where s.clinic_id = c.id and s.status in ('active', 'canceled') and s.period_end > now()) loop
    perform public.billing_recompute(r.id);
    n := n + 1;
  end loop;
  return n;
end $$;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('org-refresh', '*/10 * * * *', $c$select public.org_refresh_clinics()$c$);
    perform cron.schedule('org-prune', '23 3 * * *', $c$select public.org_prune()$c$);
    perform cron.schedule('org-reports', '10 21 * * *', $c$select public.org_reports_close()$c$);   -- 00.10 İstanbul
  else
    raise warning 'pg_cron yok: kurum kayıtlarının silinmesi, çeyrek özeti ve üyelik yenileme kendiliğinden çalışmaz';
  end if;
end $$;

-- ---------------------------------------------------------------- 7. yetkiler
revoke execute on function public.org_today(), public.org_open(public.orgs), public.org_required_checks(text), public.org_mask(bigint),
  public.org_code_clean(text), public.org_sync_clinics(uuid), public.org_export_of(uuid), public.org_prune(), public.org_flag_on(), public.org_check_quota(public.orgs), public.org_refresh_clinics(),
  public.org_report_make(uuid, date), public.org_reports_close() from public, anon, authenticated;
revoke execute on function public.org_preview(text), public.org_join(text, text), public.org_mine(), public.org_leave(),
  public.admin_orgs(), public.admin_org(uuid), public.admin_org_save(uuid, jsonb, text), public.admin_org_check(uuid, text, boolean, text),
  public.admin_org_stage(uuid, text, text), public.admin_org_code_add(uuid, text, text),
  public.admin_org_codes_disable(uuid, uuid, text), public.admin_org_clinic_attach(uuid, uuid, text, text),
  public.admin_org_clinic_detach(uuid, uuid, text), public.admin_org_report(uuid, date),
  public.admin_clinic_grant(uuid, text, timestamptz, text), public.admin_clinic_revoke(uuid, text),
  public.my_data_export(), public.admin_user_export(uuid, text) from public, anon;
grant execute on function public.org_preview(text), public.org_join(text, text), public.org_mine(), public.org_leave(),
  public.admin_orgs(), public.admin_org(uuid), public.admin_org_save(uuid, jsonb, text), public.admin_org_check(uuid, text, boolean, text),
  public.admin_org_stage(uuid, text, text), public.admin_org_code_add(uuid, text, text),
  public.admin_org_codes_disable(uuid, uuid, text), public.admin_org_clinic_attach(uuid, uuid, text, text),
  public.admin_org_clinic_detach(uuid, uuid, text), public.admin_org_report(uuid, date),
  public.admin_clinic_grant(uuid, text, timestamptz, text), public.admin_clinic_revoke(uuid, text),
  public.my_data_export(), public.admin_user_export(uuid, text) to authenticated;

select public.finite_time_guard_attach();
