-- Moyo Mercek yıllık üyelik yenileme bilgisi (Oguz, 25 Aralık 2026: yeni onay istenmez, yenilemeden 30 gün önce tek e-posta; akislar.md 35.6).
-- Üyelik yalnız App Store / Google Play'den satılır ve kendiliğinden yenilenir. Burada:
--   1. son ödenen tutar ve bekleyen plan değişikliği (billing-webhook yazar; RevenueCat'in durum yanıtında tutar yok)
--   2. aynı abonelik için 180 günde en çok bir e-posta (renewal_notices)
--   3. saatlik iş (Türkiye saatiyle 10.10–19.10) renewal-notice Edge Function'ını yalnız gönderilecek kayıt varken çağırır
-- E-posta, secret RENEWAL_EMAILS tanımlanana kadar gitmez. Ön koşul yok. Tekrar çalıştırılabilir.

-- ---------------------------------------------------------------- 1. tutar ve bekleyen plan
alter table public.billing_subscriptions add column if not exists paid_amount numeric(12, 2) check (paid_amount > 0);
alter table public.billing_subscriptions add column if not exists paid_currency text check (paid_currency ~ '^[A-Z]{3}$');
alter table public.billing_subscriptions add column if not exists next_plan_id text references public.billing_plans (id);

-- p_next_product null: ödeme olayı (tutar yazılır, bekleyen değişiklik biter). Dolu: plan değişikliği (yalnız bekleyen plan yazılır).
create or replace function public.billing_price_note(p_external_id text, p_amount numeric, p_currency text, p_next_product text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_next_product is null then
    update public.billing_subscriptions
       set paid_amount = case when p_amount > 0 and p_currency ~ '^[A-Z]{3}$' then p_amount end,
           paid_currency = case when p_amount > 0 and p_currency ~ '^[A-Z]{3}$' then p_currency end,
           next_plan_id = null
     where source = 'revenuecat' and external_id = p_external_id;
  else
    update public.billing_subscriptions s
       set next_plan_id = (select p.id from public.billing_plans p
                            where p.apple_product_id = split_part(p_next_product, ':', 1) and p.id <> s.plan_id)
     where s.source = 'revenuecat' and s.external_id = p_external_id;
  end if;
end $$;
revoke execute on function public.billing_price_note(text, numeric, text, text) from public, anon, authenticated;
grant execute on function public.billing_price_note(text, numeric, text, text) to service_role;

-- ---------------------------------------------------------------- 2. gönderim kaydı (abonelik başına tek satır; abonelik silinince silinir)
create table if not exists public.renewal_notices (
  subscription_id uuid primary key references public.billing_subscriptions (id) on delete cascade,
  notice_id       uuid not null default gen_random_uuid(),
  period_end      timestamptz not null,
  claimed_at      timestamptz not null default now(),
  tried_at        timestamptz not null default now(),
  sent_at         timestamptz
);
alter table public.renewal_notices enable row level security;
revoke all on public.renewal_notices from public, anon, authenticated;
grant all on public.renewal_notices to service_role;

-- Bilgi gidecek abonelikler: yıllık, süren, kendiliğinden yenilenecek, yenilemesine 2–30 gün kalan, son 180 günde e-posta almamış.
-- İptal edilen (auto_renew kapalı), aylık olan ve sonraki dönemi aylığa dönecek abonelik girmez.
-- Deneme (SANDBOX) satın almaları yalnız p_sandbox ile; onlarda yıllık dönem bir saat sürdüğü için alt sınır yok.
create or replace function public.renewal_notice_due(p_sandbox boolean default false)
returns setof public.billing_subscriptions language sql stable security definer set search_path = '' as $$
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
                      where r.subscription_id = s.id and r.claimed_at >= now() - interval '180 days')
$$;
revoke execute on function public.renewal_notice_due(boolean) from public, anon, authenticated;

-- Gönderilecekleri sahiplenir: aynı satırı iki çağrı birden alamaz. Sonucu belirsiz kalan gönderim (zaman aşımı) 20 saat içinde aynı
-- notice_id ile yeniden denenir; Resend aynı anahtarı 24 saat tanır, ikinci e-posta gitmez. 20 saatten sonra bir daha denenmez.
create or replace function public.renewal_notice_take(p_limit integer default 50, p_sandbox boolean default false)
returns table (subscription_id uuid, notice_id uuid, retry boolean, user_id text, product_id text,
               amount numeric, currency text, plan_changed boolean)
language sql volatile security definer set search_path = '' as $$
  with fresh as (
    insert into public.renewal_notices as r (subscription_id, period_end)
    select d.id, d.period_end from public.renewal_notice_due(p_sandbox) d order by d.period_end
     limit least(greatest(p_limit, 1), 200)
    on conflict (subscription_id) do update
       set notice_id = gen_random_uuid(), period_end = excluded.period_end, claimed_at = now(), tried_at = now(), sent_at = null
     where r.claimed_at < now() - interval '180 days'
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
$$;
revoke execute on function public.renewal_notice_take(integer, boolean) from public, anon, authenticated;
grant execute on function public.renewal_notice_take(integer, boolean) to service_role;

-- Sonuç: gitti → sent_at; kesin gitmedi → kayıt bırakılır, sonraki çağrıda yeniden bakılır
create or replace function public.renewal_notice_done(p_notice uuid, p_sent boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_sent then update public.renewal_notices set sent_at = now() where notice_id = p_notice;
  else delete from public.renewal_notices where notice_id = p_notice and sent_at is null;
  end if;
end $$;
revoke execute on function public.renewal_notice_done(uuid, boolean) from public, anon, authenticated;
grant execute on function public.renewal_notice_done(uuid, boolean) to service_role;

-- ---------------------------------------------------------------- 3. çağırma (media_purge_kick ile aynı yol ve anahtar)
create or replace function public.renewal_notice_kick() returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  secret text;
begin
  if not exists (select 1 from public.renewal_notice_due(true))
     and not exists (select 1 from public.renewal_notices where sent_at is null and claimed_at > now() - interval '20 hours') then return false; end if;
  if not exists (select 1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace
                  where s.nspname = 'net' and p.proname = 'http_post') then return false; end if;
  if exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
              where n.nspname = 'vault' and c.relname = 'decrypted_secrets') then
    execute 'select decrypted_secret from vault.decrypted_secrets where name = ''push_secret'' limit 1' into secret;
  end if;
  if secret is null then return false; end if;
  execute 'select net.http_post(url := $1, body := $2, headers := $3)'
    using 'https://uhelhxqgpcjemadhsifx.supabase.co/functions/v1/renewal-notice', '{}'::jsonb,
          jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', secret);
  return true;
exception when others then
  raise warning 'renewal-notice çağrılamadı: %', sqlerrm;
  return false;
end $$;
revoke execute on function public.renewal_notice_kick() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('renewal-notice', '10 7-16 * * *', $c$select public.renewal_notice_kick()$c$);
  else
    raise notice 'pg_cron yok: renewal-notice zamanlanmadı';
  end if;
end $$;

select public.finite_time_guard_attach();
