-- =====================================================================
-- Ücret kuralları (ÖNERİ, 1 Aralık 2026; kullanıcı kararları 30 Kasım 2026: Moyo Mercek 17, 20; Moyo Ebeveyn 7). Tekrar çalıştırılabilir.
-- 7 Aralık 2026 (kullanıcı kararı): ücretsiz plan sınırı 5 → 3 AİLE; deneme düzeni tümüyle kalkar (süren denemeler de ücretsiz plana geçer).
--   A. Moyo Mercek ücretsiz plan, deneme yok:
--      1. Yeni klinik "free" planla açılır (14 günlük deneme kalkar). Ücretsiz planda her özellik açık, sınır 3 AİLE (çocuk sayısı
--         fark etmez; aynı ailenin iki çocuğu bir aile). Ekip hesabında sınır kliniğin toplamıdır (uzman başına değil).
--      2. 4. aile için doğrudan ücretli paket (Pro ya da Klinik): ücretsiz planda 3 aile varken yeni aile daveti açılmaz
--         (family_limit). Dışarıda bekleyen davetlerle ya da ailenin kendi "Uzman bağla" koduyla 3'ü aşan aile bağlanabilir ama kilitli olur.
--      3. "Açık 3 aile" = klinikte paylaşımı süren aileler, ilk bağlanma sırasıyla ilk 3'ü. Ötekiler KİLİTLİ: uzman verisini göremez
--         (clinic_link_visible), aileden uzmana bildirim gitmez; adları ve sayıları clinic_plan_status() ile görünür (kilitli satır).
--         Veri silinmez; Premium alınınca hepsi hemen açılır.
--      4. Premium (solo / clinic) biterse klinik ücretsiz plana düşer: ilk 3 aile açık kalır, ötekiler kilitlenir. Bireysel paketin
--         koltuğu 1 olduğundan ekip üyesi erişimi eskisi gibi pakete bağlı (seat_limit).
--      5. Deneme yok: bu göç uygulanınca süren ve bitmiş denemeler (plan 'trial') ücretsiz plana geçer (bir kez). "Deneme bitiyor"
--         otomatik hatırlatmaları kapanır. Plan değeri 'trial' yalnız yönetim panelinden verilen SÜRELİ SINIRSIZ ERİŞİM için kalır
--         (admin_clinic_extend_trial; destek aracı, uygulamada sayaç gösterilmez).
--   B. Moyo Ebeveyn ücretsiz: sunucu kısıtı zaten kapalı (billing.enforce = false) ve öyle kalır; aile davet ödülü kapanır
--      (billing.referral = false: yeni davet kartı ve kod kullanımı reddedilir, hint referral_off). Üyelik ekranı, deneme bandı ve
--      kilitler Moyo'da uzaktan ayar bayrağı parent_paywall ile gizlenir (yoksa KAPALI; admin.md). App Store abonelikleri satıştan
--      kalkar (App Store Connect, kullanıcı).
-- Önkoşul (hepsi canlıda): migrations/20261105090000_workspaces.sql, 20261120230000_nudge_engine.sql,
--   20261121110000_support_invite_limits.sql, 20261121100000_security_audit_fixes.sql.
-- Sözleşme: sozlesme/ekonomi.md 9, admin.md (bayrak, ayar), akislar.md 5.8a, veritabani.md 46, durumlar.md P24. Test: test_free_plans.sql.
-- =====================================================================

do $$ begin
  if to_regclass('public.nudge_rules') is null then
    raise exception 'Önce migrations/20261120230000_nudge_engine.sql çalıştırılmalı';
  end if;
  if to_regprocedure('public.clinic_invite_email_take(text, uuid)') is null then
    raise exception 'Önce migrations/20261121110000_support_invite_limits.sql çalıştırılmalı';
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 0. Plan değeri ve ayarlar
-- ---------------------------------------------------------------------
alter table public.clinics drop constraint if exists clinics_plan_check;
alter table public.clinics add constraint clinics_plan_check
  check (plan in ('free', 'trial', 'solo', 'clinic', 'small', 'business', 'custom', 'inactive'));
alter table public.clinics alter column plan set default 'free';

insert into public.app_config (key, value) values ('clinic_free', '{"max_families": 3}') on conflict (key) do nothing;
update public.app_config set value = value || '{"referral": false}', updated_at = now()
 where key = 'billing' and not (value ? 'referral');

-- Deneme hatırlatmaları kapanır (deneme yok); panelden yeniden açılabilir
update public.nudge_rules set enabled = false, updated_at = now()
 where key in ('parent_trial_ending', 'clinic_trial_ending') and enabled;

-- Süren ve bitmiş denemeler ücretsiz plana geçer (kullanıcı kararı 7 Aralık 2026: deneme düzeni kalkar). BİR KEZ yapılır:
-- sonradan panelden verilen süreli sınırsız erişim (plan 'trial') göç yeniden çalıştırılınca geri alınmasın.
do $$ begin
  if not coalesce((select (value ->> 'trials_converted')::boolean from public.app_config where key = 'clinic_free'), false) then
    update public.clinics set plan = 'free' where plan = 'trial';
    update public.app_config set value = value || '{"trials_converted": true}', updated_at = now() where key = 'clinic_free';
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 1. Yardımcılar
-- ---------------------------------------------------------------------
create or replace function public.clinic_free_max_families()
returns int language sql stable security definer set search_path = '' as $$
  select coalesce((select (value ->> 'max_families')::int from public.app_config where key = 'clinic_free'), 3)
$$;
revoke execute on function public.clinic_free_max_families() from public, anon, authenticated;

-- Klinik kullanılabilir mi (ücretsiz plan dahil). Yalnız elle kapatılan (inactive) klinik kullanılamaz.
-- clinic_active() anlamını korur: sınırsız erişim (ücretli paket, panelden verilen süreli sınırsız erişim, elle verilen plan).
create or replace function public.clinic_usable(p_clinic_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.clinics c where c.id = p_clinic_id and c.plan <> 'inactive')
$$;
revoke execute on function public.clinic_usable(uuid) from public, anon, authenticated;

-- Açık aileler: sınırsız klinikte paylaşımı süren bütün aileler; ücretsizde ilk bağlanma sırasıyla ilk N aile.
create or replace function public.clinic_open_families(p_clinic_id uuid)
returns setof uuid language sql stable security definer set search_path = '' as $$
  select x.family_id from public.clinic_links x
   where x.clinic_id = p_clinic_id and x.status = 'active'
   group by x.family_id
   order by min(x.created_at), x.family_id
   limit case when public.clinic_active(p_clinic_id) then null else public.clinic_free_max_families() end
$$;
revoke execute on function public.clinic_open_families(uuid) from public, anon, authenticated;

-- Bağlantı kilitsiz mi (bitmiş paylaşım kilitlenmez: uzmanın kendi kayıtları eskisi gibi)
create or replace function public.clinic_link_unlocked(p_link_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select l.status <> 'active' or public.clinic_active(l.clinic_id)
                          or l.family_id in (select public.clinic_open_families(l.clinic_id))
                     from public.clinic_links l where l.id = p_link_id), false)
$$;
revoke execute on function public.clinic_link_unlocked(uuid) from public, anon, authenticated;

-- Klinikte paylaşımı süren aile sayısı
create or replace function public.clinic_family_count(p_clinic_id uuid)
returns int language sql stable security definer set search_path = '' as $$
  select count(distinct family_id)::int from public.clinic_links where clinic_id = p_clinic_id and status = 'active'
$$;
revoke execute on function public.clinic_family_count(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 2. Erişim kuralları (önceki tanımlar: migrations/20261105090000_workspaces.sql)
-- ---------------------------------------------------------------------
create or replace function public.clinician_access()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.clinic_members m join public.clinics c on c.id = m.clinic_id
    where m.clinician_id = auth.uid() and m.status = 'active' and m.clinic_id = public.my_clinic_id()
      and public.clinic_usable(c.id) and (m.role = 'owner' or c.seat_limit > 1)
  )
$$;

-- Üyelik görünürlüğü (sahip, sorumlu, erişim verilen) + ücretsiz planda açık aile
create or replace function public.clinic_link_visible(p_link_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.clinic_links l
    join public.clinic_members m on m.clinician_id = auth.uid() and m.clinic_id = l.clinic_id and m.status = 'active'
    where l.id = p_link_id
      and (m.role = 'owner' or l.clinician_id = m.clinician_id
           or exists (select 1 from public.clinic_link_access a where a.link_id = l.id and a.clinician_id = m.clinician_id))
  ) and public.clinic_link_unlocked(p_link_id)
$$;

create or replace function public.clinic_sees_child_any(p_child_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.clinic_links l
    join public.clinic_members m on m.clinician_id = auth.uid() and m.clinic_id = l.clinic_id and m.status = 'active'
    join public.clinics c on c.id = l.clinic_id
    where l.child_id = p_child_id and l.status = 'active'
      and public.clinic_usable(c.id) and (m.role = 'owner' or c.seat_limit > 1)
      and public.clinic_link_visible(l.id)
  )
$$;
revoke execute on function public.clinic_sees_child_any(uuid) from public, anon;
grant execute on function public.clinic_sees_child_any(uuid) to authenticated;

-- Kilitli ailenin olayları uzmana bildirim olarak gitmez
create or replace function public.clinic_link_recipients(p_link_id uuid)
returns setof uuid language sql stable security definer set search_path = '' as $$
  with l as (select * from public.clinic_links where id = p_link_id and public.clinic_link_unlocked(p_link_id)),
  act as (select m.clinician_id, m.role from l join public.clinic_members m on m.clinic_id = l.clinic_id and m.status = 'active'),
  r as (
    select a.clinician_id as id from l join act a on a.clinician_id = l.clinician_id
    union
    select x.clinician_id from public.clinic_link_access x join act a on a.clinician_id = x.clinician_id where x.link_id = p_link_id
  )
  select id from r
  union
  select a.clinician_id from act a where a.role = 'owner' and not exists (select 1 from r)
$$;

-- Ücretsiz planda 3 aile varken yeni aile daveti açılmaz (4. aile için ücretli paket)
create or replace function public.clinic_invites_family_limit() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.kind = 'family' and not public.clinic_active(new.clinic_id)
     and public.clinic_family_count(new.clinic_id) >= public.clinic_free_max_families() then
    raise exception 'family_limit' using errcode = 'P0001', hint = 'premium_required';
  end if;
  return new;
end $$;
revoke execute on function public.clinic_invites_family_limit() from public, anon, authenticated;
drop trigger if exists clinic_invites_family_limit on public.clinic_invites;
create trigger clinic_invites_family_limit before insert on public.clinic_invites
  for each row execute function public.clinic_invites_family_limit();

-- Davet e-postası ücretsiz planda da gider (önceki tanım: migrations/20261121110000_support_invite_limits.sql; tek değişiklik:
-- erişim denetimi clinic_active yerine clinic_usable). Tanım veritabanından okunup yalnız o ifade değiştirilir.
do $$
declare d text;
begin
  d := pg_get_functiondef('public.clinic_invite_email_take(text, uuid)'::regprocedure);
  if position('public.clinic_usable(c.id) and (rl' in d) = 0 then
    if position('public.clinic_active(c.id) and (rl' in d) = 0 then
      raise exception 'clinic_invite_email_take beklenen biçimde değil; elle güncellenmeli';
    end if;
    execute replace(d, 'public.clinic_active(c.id) and (rl', 'public.clinic_usable(c.id) and (rl');
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 3. Uzmanın üyelik durumu
-- ---------------------------------------------------------------------
-- clinician_me (önceki tanım: migrations/20261105090000_workspaces.sql): access ücretsiz planda da açık; status 'free' eklendi;
-- tier, family_limit, family_count, locked_count eklendi.
create or replace function public.clinician_me()
returns json language sql stable security definer set search_path = '' as $$
  with ws as (select public.my_clinic_id() as cid),
  mem as (select cm.* from public.clinic_members cm, ws
           where cm.clinic_id = ws.cid and cm.clinician_id = auth.uid() and cm.status = 'active')
  select json_build_object(
    'id', m.id, 'name', m.name, 'title', m.title, 'role', mem.role,
    'clinic_id', c.id, 'clinic', c.name, 'plan', c.plan, 'seat_limit', c.seat_limit,
    'trial_ends_at', c.trial_ends_at, 'active', case when c.id is null then false else public.clinic_active(c.id) end,
    'access', coalesce(public.clinic_usable(c.id) and (mem.role = 'owner' or c.seat_limit > 1), false),
    'status', case when c.id is null then null
                   when c.plan = 'trial' and c.trial_ends_at > now() then 'trial'
                   when public.clinic_active(c.id) then 'active'
                   when public.clinic_usable(c.id) then 'free' else 'expired' end,
    'tier', case when c.id is null then null when public.clinic_active(c.id) then 'premium' else 'free' end,
    'family_limit', case when c.id is not null and not public.clinic_active(c.id) then public.clinic_free_max_families() end,
    'family_count', case when c.id is not null then public.clinic_family_count(c.id) end,
    'locked_count', case when c.id is not null and not public.clinic_active(c.id)
                         then greatest(public.clinic_family_count(c.id) - public.clinic_free_max_families(), 0) else 0 end,
    'billing_period', c.billing_period, 'period_end', c.period_end,
    'billing_source', c.billing_source, 'auto_renew', c.auto_renew,
    'member_count', (select count(*) from public.clinic_members x where x.clinic_id = c.id and x.status = 'active'),
    'joined_at', coalesce(mem.joined_at, m.created_at),
    'owner_name', (select o.name from public.clinic_members x join public.clinicians o on o.id = x.clinician_id
                    where x.clinic_id = c.id and x.role = 'owner' and x.status = 'active' order by x.joined_at limit 1),
    'invited_by_name', coalesce((select i.name from public.clinicians i where i.id = mem.invited_by),
                                (select i.name from public.clinic_invites v join public.clinicians i on i.id = v.clinician_id
                                  where v.used_by = m.id and v.kind = 'clinician' and v.clinic_id = c.id
                                  order by v.used_at desc limit 1)),
    'personal', coalesce(c.personal_of = m.id, false),
    'members_can_invite', coalesce(c.members_can_invite, true),
    'default_clinic_id', m.clinic_id,
    'workspace_invalid', c.id is null,
    'workspaces', (select count(*) from public.clinic_members x where x.clinician_id = m.id and x.status = 'active'),
    'has_personal', exists (select 1 from public.clinics p where p.personal_of = m.id),
    'requests', (select count(*) from public.clinic_member_requests q
                  where q.clinician_id = m.id and q.status = 'pending' and q.expires_at > now()))
  from public.clinicians m
  cross join ws
  left join public.clinics c on c.id = ws.cid
  left join mem on true
  where m.id = auth.uid()
$$;

-- clinician_workspaces (önceki tanım: migrations/20261105090000_workspaces.sql): access ücretsiz planda da açık; tier eklendi
create or replace function public.clinician_workspaces()
returns json language sql stable security definer set search_path = '' as $$
  select coalesce(json_agg(json_build_object(
      'clinic_id', c.id, 'name', c.name, 'role', x.role, 'personal', coalesce(c.personal_of = x.clinician_id, false),
      'active', public.clinic_active(c.id),
      'access', public.clinic_usable(c.id) and (x.role = 'owner' or c.seat_limit > 1),
      'tier', case when public.clinic_active(c.id) then 'premium' else 'free' end,
      'default', c.id = m.clinic_id,
      'members', (select count(*) from public.clinic_members y where y.clinic_id = c.id and y.status = 'active'),
      'joined_at', x.joined_at)
    order by coalesce(c.personal_of = x.clinician_id, false) desc, x.joined_at), '[]')
  from public.clinic_members x
  join public.clinics c on c.id = x.clinic_id
  join public.clinicians m on m.id = x.clinician_id
  where x.clinician_id = auth.uid() and x.status = 'active'
$$;
revoke execute on function public.clinician_workspaces() from public, anon;
grant execute on function public.clinician_workspaces() to authenticated;

-- Plan durumu ve kilitli aileler (Mercek: pano, üyelik ekranı). Kilitli satırda yalnız çocuğun adı ve bağlanma tarihi;
-- uzman yalnız normalde göreceği bağlantıları (sahip hepsini, üye kendisininkileri) görür.
create or replace function public.clinic_plan_status()
returns json language plpgsql stable security definer set search_path = '' as $$
declare k uuid := public.my_clinic_id(); prem boolean;
begin
  if k is null or not public.clinician_access() then raise exception 'no_access' using errcode = '42501'; end if;
  prem := public.clinic_active(k);
  return json_build_object(
    'tier', case when prem then 'premium' else 'free' end,
    'family_limit', case when prem then null else public.clinic_free_max_families() end,
    'family_count', public.clinic_family_count(k),
    'can_invite', prem or public.clinic_family_count(k) < public.clinic_free_max_families(),
    'locked', coalesce((
      select json_agg(json_build_object('link_id', l.id, 'child_id', l.child_id, 'child', public.child_name(l.child_id),
                                        'since', l.created_at) order by l.created_at)
        from public.clinic_links l
        join public.clinic_members m on m.clinician_id = auth.uid() and m.clinic_id = l.clinic_id and m.status = 'active'
       where l.clinic_id = k and l.status = 'active' and not public.clinic_link_unlocked(l.id)
         and (m.role = 'owner' or l.clinician_id = m.clinician_id
              or exists (select 1 from public.clinic_link_access a where a.link_id = l.id and a.clinician_id = m.clinician_id))),
      '[]'));
end $$;
revoke execute on function public.clinic_plan_status() from public, anon;
grant execute on function public.clinic_plan_status() to authenticated;

-- Yönetim KPI'sı: ücretsiz plandaki klinik 'free' (önceki tanım: migrations/20261120220000_funnel_analytics.sql; 'expired' yerine)
create or replace function public.clinic_billing_state(p_clinic uuid)
returns text language sql stable security definer set search_path = '' as $$
  select case when x.src is not null and x.src <> 'manual' then 'paid'
              when x.src = 'manual' then 'manual'
              when c.plan = 'trial' and c.trial_ends_at > now() then 'trial'
              when public.clinic_active(c.id) then 'paid'
              when public.clinic_usable(c.id) then 'free'
              else 'expired' end
    from public.clinics c
    left join lateral (select s.source as src from public.billing_subscriptions s
                        where s.clinic_id = c.id and s.status in ('active', 'canceled') and s.period_end > now()
                        order by (s.source = 'manual'), s.period_end desc limit 1) x on true
   where c.id = p_clinic
$$;
revoke execute on function public.clinic_billing_state(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 4. Moyo Ebeveyn: aile davet ödülü kapalı (billing.referral = false)
-- ---------------------------------------------------------------------
create or replace function public.guest_passes_program_gate() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if coalesce((public.billing_config() ->> 'referral')::boolean, false) then return new; end if;
  if tg_op = 'INSERT' or (new.redeemed_family is not null and old.redeemed_family is null) then
    raise exception 'Aile davet programı şu an kapalı' using errcode = 'P0001', hint = 'referral_off';
  end if;
  return new;
end $$;
revoke execute on function public.guest_passes_program_gate() from public, anon, authenticated;
drop trigger if exists guest_passes_program_gate on public.guest_passes;
create trigger guest_passes_program_gate before insert or update on public.guest_passes
  for each row execute function public.guest_passes_program_gate();

-- ---------------------------------------------------------------------
-- 5. Yönetim: ücretsiz plandaki kliniğe süreli sınırsız erişim (önceki tanım: migrations/20261023000000_admin.sql; "deneme uzat"
--    artık free plandaki kliniğe de verilir: plan 'trial' olur, süre bugünden başlar; süre bitince yine ücretsiz plan)
-- ---------------------------------------------------------------------
create or replace function public.admin_clinic_extend_trial(p_clinic uuid, p_days integer, p_reason text)
returns json language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.admin_require(array['support', 'finance']);
  k public.clinics%rowtype;
  v_from timestamptz;
begin
  if p_days is null or p_days not between 1 and 90 then raise exception 'Gün 1–90 arası olmalı'; end if;
  select * into k from public.clinics where id = p_clinic for update;
  if not found then raise exception 'Klinik bulunamadı'; end if;
  if k.plan not in ('trial', 'free') then raise exception 'Klinik denemede değil (%)', k.plan; end if;
  v_from := case when k.plan = 'trial' then greatest(k.trial_ends_at, now()) else now() end;
  update public.clinics set plan = 'trial', trial_ends_at = v_from + make_interval(days => p_days) where id = p_clinic;
  perform public.admin_log(me, 'clinic.trial_extend', 'clinic', p_clinic::text, p_reason,
                           jsonb_build_object('plan', k.plan, 'trial_ends_at', k.trial_ends_at),
                           jsonb_build_object('plan', 'trial', 'trial_ends_at', v_from + make_interval(days => p_days)));
  return json_build_object('active', public.clinic_active(p_clinic));
end $$;
