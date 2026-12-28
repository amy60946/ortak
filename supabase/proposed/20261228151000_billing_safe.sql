-- Ödeme kayıtları: Astra 6.3 incelemesi (28 Aralık 2026) bulguları. Tekrar çalıştırılabilir. Edge Function `billing-webhook` ile birlikte;
-- önce bu dosya çalıştırılır, sonra işlev yayınlanır (işlev p_as_of ve p_at alanlarını gönderir). Eski işlev bu dosyadan sonra da çalışır.
-- 1. RevenueCat'ten okunan kayıt, okunduğu anla yazılır (as_of): geç yazılan eski okuma yeni durumu (ör. iadeyi) geri çevirmez.
-- 2. Elle verilen premium, daha erken bitecek mağaza aboneliğiyle ezilmez.
-- 3. Bitmiş klinik üyeliği aynı ürünle başka klinik için yeniden alınırsa yeni kliniğe geçer; süren üyelik klinik değiştirmez.
-- 4. Tutar ve plan değişikliği olay zamanına göre yazılır: yeniden gelen eski ödeme yeni tutarı ve bekleyen değişikliği silmez.
-- 5. Aynı ödül kodu iki aileye gitmez (tekil dizin).
alter table public.family_subscriptions add column if not exists store_as_of timestamptz;
alter table public.billing_subscriptions add column if not exists as_of timestamptz;
alter table public.billing_subscriptions add column if not exists price_at timestamptz;
alter table public.billing_subscriptions add column if not exists plan_change_at timestamptz;

drop function if exists public.set_family_subscription(uuid, text, text, text, timestamptz, boolean, text, text, text);
create or replace function public.set_family_subscription(p_family uuid, p_plan text, p_billing text, p_status text, p_period_end timestamp with time zone, p_auto_renew boolean, p_product_id text, p_transaction_id text, p_source text DEFAULT 'store'::text, p_as_of timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
begin
  insert into public.family_subscriptions (family_id, plan, billing, status, period_end, auto_renew, product_id,
                                           store_transaction_id, source, started_at, updated_at, store_as_of)
  values (p_family, p_plan, p_billing, p_status, p_period_end, coalesce(p_auto_renew, true), p_product_id,
          p_transaction_id, coalesce(p_source, 'store'), now(), now(), p_as_of)
  on conflict (family_id) do update set
    plan = excluded.plan, billing = excluded.billing, status = excluded.status, period_end = excluded.period_end,
    auto_renew = excluded.auto_renew, product_id = excluded.product_id,
    store_transaction_id = coalesce(excluded.store_transaction_id, public.family_subscriptions.store_transaction_id),
    source = excluded.source,
    started_at = coalesce(public.family_subscriptions.started_at, excluded.started_at), updated_at = now(),
    store_as_of = coalesce(excluded.store_as_of, public.family_subscriptions.store_as_of)
  where excluded.source <> 'store'
     or ((family_subscriptions.store_as_of is null or excluded.store_as_of is null or excluded.store_as_of >= family_subscriptions.store_as_of)
         -- Süren elle verilmiş premium'un yerine yalnız daha geç bitecek mağaza aboneliği geçer
         and (family_subscriptions.source = 'store' or family_subscriptions.plan <> 'premium'
              or family_subscriptions.status not in ('active', 'grace', 'canceled') or family_subscriptions.period_end <= now()
              or (excluded.plan = 'premium' and family_subscriptions.period_end is not null
                  and (excluded.period_end is null or excluded.period_end > family_subscriptions.period_end))));
end $function$;
revoke execute on function public.set_family_subscription(uuid, text, text, text, timestamptz, boolean, text, text, text, timestamptz) from public, anon, authenticated;
grant execute on function public.set_family_subscription(uuid, text, text, text, timestamptz, boolean, text, text, text, timestamptz) to service_role;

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
  perform 1 from public.clinics where id = p_clinic_id for update;   -- aynı kliniğin iki aboneliği aynı anda yazılırsa sırayla hesaplanır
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
  select * into cur from public.billing_subscriptions where source = p_source and external_id = p_external_id for update;
  if found and p_as_of < cur.as_of then   -- daha yeni bir okuma yazılmış: eski kayıt geri çevirmez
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

  insert into public.billing_subscriptions (clinic_id, source, external_id, plan_id, status, period_end, auto_renew, environment, updated_at, as_of)
  values (cid, p_source, p_external_id, p_plan_id, p_status, p_period_end, coalesce(p_auto_renew, false), p_environment, clock_timestamp(), p_as_of)
  on conflict (source, external_id) do update
     set plan_id = excluded.plan_id, status = excluded.status, period_end = excluded.period_end,
         auto_renew = excluded.auto_renew, environment = coalesce(excluded.environment, billing_subscriptions.environment),
         updated_at = clock_timestamp(), clinic_id = excluded.clinic_id,
         as_of = coalesce(excluded.as_of, billing_subscriptions.as_of)
   where billing_subscriptions.as_of is null or excluded.as_of is null or excluded.as_of >= billing_subscriptions.as_of;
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
