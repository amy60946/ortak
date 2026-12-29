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
