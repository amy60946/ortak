-- Onaylanmamış şifreli kayıt: ertesi gün hatırlatma e-postası, onay gelmezse bir gün sonra aynısı bir kez daha,
-- 7. günün sonunda silme (Oguz, 26 Aralık 2026; akislar.md 33 ve 35.7).
--   1. kim girer: e-postası onaylanmamış, hiç giriş yapılmamış, içi boş şifreli kayıt (signup_waiting)
--   2. hatırlatma: kişi başına tek kayıt (signup_reminders), en çok iki e-posta; saatlik iş (Türkiye saatiyle 10.20–19.20) signup-reminder Edge Function'ını çağırır
--   3. silme: yalnız en az bir hatırlatması gitmiş ve son günü geçmiş kayıt; geride kişisiz günlük sayı kalır (signup_cleanup_daily)
-- E-posta, secret SIGNUP_REMINDERS tanımlanana kadar gitmez; hatırlatma gitmeden hiçbir kayıt silinmez. Yasal metin yayımlandıktan sonra uygulanır.
-- Ön koşul: 20261226100000_unconfirmed_signup_release.sql. Tekrar çalıştırılabilir. Test: supabase/test/test_signup_reminder.sql
do $$ begin
  if to_regprocedure('public.signup_shell_drop(uuid)') is null then
    raise exception 'Önce 20261226100000_unconfirmed_signup_release.sql uygulanmalı';
  end if;
  if to_regprocedure('public.retention_job_log(text, bigint)') is null then
    raise exception 'Önce 20261224100000_retention_job_log.sql uygulanmalı';
  end if;
end $$;

-- ---------------------------------------------------------------- 1. kim girer
-- İçi boş kayıt: ekip hesabı değil; başka ebeveyni, çocuğu, başka uzmanı ya da danışanı yok (signup_shell_drop ile aynı koşullar)
create or replace function public.signup_shell_empty(p_uid uuid)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare
  fid uuid;
  cids uuid[];
begin
  if exists (select 1 from public.admin_users where user_id = p_uid) then return false; end if;
  select family_id into fid from public.profiles where id = p_uid;
  if fid is not null and (exists (select 1 from public.profiles where family_id = fid and id <> p_uid)
                          or exists (select 1 from public.children where family_id = fid)) then
    return false;
  end if;
  select coalesce(array_agg(x.id), '{}') into cids from (
    select clinic_id as id from public.clinic_members where clinician_id = p_uid
    union select clinic_id from public.clinicians where id = p_uid
    union select id from public.clinics where personal_of = p_uid) x;
  return not exists (select 1 from public.clinic_members where clinic_id = any (cids) and clinician_id <> p_uid)
     and not exists (select 1 from public.clinicians where clinic_id = any (cids) and id <> p_uid)
     and not exists (select 1 from public.clinic_links where clinic_id = any (cids));
end $$;
revoke execute on function public.signup_shell_empty(uuid) from public, anon, authenticated;

-- Onay bekleyen şifreli kayıt. Davetle açılan (invited_at), Google / Apple ve anonim çocuk hesapları girmez.
create or replace function public.signup_waiting(p_uid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from auth.users u
                  where u.id = p_uid and u.email is not null and u.email_confirmed_at is null and u.last_sign_in_at is null
                    and u.invited_at is null and not coalesce(u.is_anonymous, false) and not public.is_social_signup(u.raw_app_meta_data))
     and not exists (select 1 from public.legal_acceptances l where l.user_id = p_uid)
     and public.signup_shell_empty(p_uid)
$$;
revoke execute on function public.signup_waiting(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------- 2. hatırlatma
-- last_day: silinmeden önceki son gün (e-postada yazmaz). round: 1 ilk, 2 ikinci ve son e-posta. sent_at: bu turun gönderimi,
-- first_sent_at: ilk gönderim. failed: son deneme kesin gitmedi. Hesap onaylanınca ya da silinince satır da silinir.
create table if not exists public.signup_reminders (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  notice_id  uuid not null default gen_random_uuid(),
  last_day   date not null,
  claimed_at timestamptz not null default now(),
  tried_at   timestamptz not null default now(),
  failed     boolean not null default false,
  sent_at    timestamptz,
  round      smallint not null default 1 check (round in (1, 2)),
  first_sent_at timestamptz
);
alter table public.signup_reminders enable row level security;
revoke all on public.signup_reminders from public, anon, authenticated;

-- Kişisiz günlük sayı: silinen kayıt huniden düştüğü için kaç kaydın hatırlatıldığı ve silindiği burada kalır
create table if not exists public.signup_cleanup_daily (
  day      date not null,
  app      text not null check (app in ('parent', 'clinic')),
  reminded integer not null default 0,
  deleted  integer not null default 0,
  primary key (day, app)
);
alter table public.signup_cleanup_daily enable row level security;
revoke all on public.signup_cleanup_daily from public, anon, authenticated;

create or replace function public.signup_cleanup_count(p_app text, p_reminded integer, p_deleted integer)
returns void language sql security definer set search_path = '' as $$
  insert into public.signup_cleanup_daily as d (day, app, reminded, deleted)
  values ((now() at time zone 'Europe/Istanbul')::date, p_app, p_reminded, p_deleted)
  on conflict (day, app) do update set reminded = d.reminded + excluded.reminded, deleted = d.deleted + excluded.deleted
$$;
revoke execute on function public.signup_cleanup_count(text, integer, integer) from public, anon, authenticated;

-- Hatırlatılacaklar: dün ya da önce açılmış, son 12 saatte onay e-postası istememiş, daha hatırlatılmamış kayıt.
-- Son gün kayıttan 7 gün sonradır; hatırlatma geç giderse hatırlatmadan 6 gün sonra.
create or replace function public.signup_reminder_due()
returns table (user_id uuid, created_at timestamptz, last_day date)
language sql stable security definer set search_path = '' as $$
  select u.id, u.created_at, greatest((u.created_at at time zone 'Europe/Istanbul')::date + 7, (now() at time zone 'Europe/Istanbul')::date + 6)
    from auth.users u
   where u.email is not null and u.email_confirmed_at is null and u.last_sign_in_at is null
     and (u.created_at at time zone 'Europe/Istanbul')::date < (now() at time zone 'Europe/Istanbul')::date
     and greatest(u.created_at, coalesce(u.confirmation_sent_at, u.created_at)) < now() - interval '12 hours'
     and not exists (select 1 from public.signup_reminders r where r.user_id = u.id)
     and public.signup_waiting(u.id)
$$;
revoke execute on function public.signup_reminder_due() from public, anon, authenticated;

-- İkinci ve son e-posta: ilki önceki bir günde gitmiş, onay gelmemiş, son 12 saatte yeni bağlantı istenmemiş, son gün geçmemiş
create or replace function public.signup_reminder_second()
returns table (user_id uuid) language sql stable security definer set search_path = '' as $$
  select r.user_id from public.signup_reminders r join auth.users u on u.id = r.user_id
   where r.round = 1 and (r.sent_at at time zone 'Europe/Istanbul')::date < (now() at time zone 'Europe/Istanbul')::date
     and r.last_day >= (now() at time zone 'Europe/Istanbul')::date
     and greatest(r.sent_at, coalesce(u.confirmation_sent_at, r.sent_at)) < now() - interval '12 hours'
     and public.signup_waiting(r.user_id)
$$;
revoke execute on function public.signup_reminder_second() from public, anon, authenticated;

-- Yeniden denenecekler: sonucu belirsiz gönderim 50 dakika, kesin gitmeyen 20 saat sonra; 10 günde gitmeyen ilk hatırlatma haftada bir
create or replace function public.signup_reminder_retry()
returns table (user_id uuid) language sql stable security definer set search_path = '' as $$
  select r.user_id from public.signup_reminders r
   where r.sent_at is null and (r.claimed_at > now() - interval '10 days' or r.round = 1)
     and (r.round = 1 or r.last_day >= (now() at time zone 'Europe/Istanbul')::date)
     and r.tried_at < now() - case when r.claimed_at <= now() - interval '10 days' then interval '7 days'
                                   when r.failed then interval '20 hours' else interval '50 minutes' end
     and public.signup_waiting(r.user_id)
$$;
revoke execute on function public.signup_reminder_retry() from public, anon, authenticated;

-- Gönderilecekleri sahiplenir: aynı satırı iki çağrı birden alamaz. notice_id yeniden denemede aynı kalır, ikinci turda yenilenir; Resend aynı anahtarı
-- 24 saat tanır, ilk e-posta gittiyse ikincisi gitmez. E-posta adresi buradan dönmez.
create or replace function public.signup_reminder_take(p_limit integer default 50)
returns table (user_id uuid, notice_id uuid, app text)
language sql volatile security definer set search_path = '' as $$
  with fresh as (
    insert into public.signup_reminders as r (user_id, last_day)
    select d.user_id, d.last_day from public.signup_reminder_due() d order by d.created_at limit least(greatest(p_limit, 1), 100)
    on conflict (user_id) do nothing
    returning r.user_id, r.notice_id
  ), second as (
    update public.signup_reminders r
       set round = 2, notice_id = gen_random_uuid(), sent_at = null, failed = false, claimed_at = now(), tried_at = now()
     where r.user_id in (select x.user_id from public.signup_reminder_second() x limit least(greatest(p_limit, 1), 100))
       and r.round = 1 and r.sent_at is not null
    returning r.user_id, r.notice_id
  ), again as (
    update public.signup_reminders r
       set tried_at = now(), failed = false,
           last_day = case when r.round = 1 then greatest(r.last_day, (now() at time zone 'Europe/Istanbul')::date + 6) else r.last_day end
     where r.user_id in (select x.user_id from public.signup_reminder_retry() x limit least(greatest(p_limit, 1), 100))
       and r.sent_at is null and r.tried_at < now() - interval '50 minutes'
    returning r.user_id, r.notice_id
  ), picked as (select * from fresh union all select * from second union all select * from again)
  select k.user_id, k.notice_id, case when u.raw_user_meta_data ->> 'account' = 'clinician' then 'clinic' else 'parent' end
    from picked k join auth.users u on u.id = k.user_id
$$;
revoke execute on function public.signup_reminder_take(integer) from public, anon, authenticated;
grant execute on function public.signup_reminder_take(integer) to service_role;

-- Sonuç: gitti → sent_at ve günlük sayı (kişi bir kez sayılır); kesin gitmedi → ertesi gün yeniden denenir. Belirsizse çağrılmaz.
create or replace function public.signup_reminder_done(p_notice uuid, p_sent boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  a text;
  k smallint;
begin
  if not p_sent then
    update public.signup_reminders set failed = true, tried_at = now() where notice_id = p_notice and sent_at is null;
    return;
  end if;
  update public.signup_reminders r set sent_at = now(), first_sent_at = coalesce(r.first_sent_at, now()), failed = false
    from auth.users u where r.notice_id = p_notice and r.sent_at is null and u.id = r.user_id
  returning case when u.raw_user_meta_data ->> 'account' = 'clinician' then 'clinic' else 'parent' end, r.round into a, k;
  if k = 1 then perform public.signup_cleanup_count(a, 1, 0); end if;
end $$;
revoke execute on function public.signup_reminder_done(uuid, boolean) from public, anon, authenticated;
grant execute on function public.signup_reminder_done(uuid, boolean) to service_role;

-- Çağırma (renewal_notice_kick ile aynı yol ve anahtar)
create or replace function public.signup_reminder_kick() returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  secret text;
begin
  if not exists (select 1 from public.signup_reminder_due()) and not exists (select 1 from public.signup_reminder_second())
     and not exists (select 1 from public.signup_reminder_retry()) then return false; end if;
  if not exists (select 1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace
                  where s.nspname = 'net' and p.proname = 'http_post') then return false; end if;
  if exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
              where n.nspname = 'vault' and c.relname = 'decrypted_secrets') then
    execute 'select decrypted_secret from vault.decrypted_secrets where name = ''push_secret'' limit 1' into secret;
  end if;
  if secret is null then return false; end if;
  execute 'select net.http_post(url := $1, body := $2, headers := $3)'
    using 'https://uhelhxqgpcjemadhsifx.supabase.co/functions/v1/signup-reminder', '{}'::jsonb,
          jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', secret);
  return true;
exception when others then
  raise warning 'signup-reminder çağrılamadı: %', sqlerrm;
  return false;
end $$;
revoke execute on function public.signup_reminder_kick() from public, anon, authenticated;

-- ---------------------------------------------------------------- 3. silme
-- Yalnız en az bir hatırlatması gitmiş ve son günü geçmiş kayıt. Son 24 saatte yeni onay bağlantısı isteyen beklenir: elindeki bağlantı çalışsın.
create or replace function public.unconfirmed_signup_cleanup()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  r record;
  n integer := 0;
  bugun date := (now() at time zone 'Europe/Istanbul')::date;
begin
  -- Onaylanan hesabın hatırlatma kaydı durmaz
  delete from public.signup_reminders s using auth.users u
   where u.id = s.user_id and (u.email_confirmed_at is not null or u.last_sign_in_at is not null);
  for r in
    select s.user_id, case when u.raw_user_meta_data ->> 'account' = 'clinician' then 'clinic' else 'parent' end as app
      from public.signup_reminders s join auth.users u on u.id = s.user_id
     where s.first_sent_at is not null and s.last_day < bugun
       and coalesce(u.confirmation_sent_at, s.first_sent_at) < now() - interval '24 hours'
       and public.signup_waiting(s.user_id)
     order by s.first_sent_at limit 500
  loop
    begin
      -- Kişi tam bu sırada onaylıyorsa satır kilitlidir: bugün atla; değilse kilit altında yeniden bak
      perform 1 from auth.users u where u.id = r.user_id for update skip locked;
      if not found then continue; end if;
      perform 1 from auth.users u where u.id = r.user_id and coalesce(u.confirmation_sent_at, u.created_at) < now() - interval '24 hours'
         and public.signup_waiting(u.id);
      if not found then continue; end if;
      if public.signup_shell_drop(r.user_id) then
        delete from auth.users where id = r.user_id;
        perform public.signup_cleanup_count(r.app, 0, 1);
        n := n + 1;
      end if;
    exception when others then
      raise warning 'unconfirmed_signup_cleanup: %', sqlstate;   -- bir kaydın hatası ötekileri durdurmaz
    end;
  end loop;
  perform public.retention_job_log('1b_unconfirmed_signup', n);
  return n;
end $$;
revoke execute on function public.unconfirmed_signup_cleanup() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('signup-reminder', '20 7-16 * * *', $c$select public.signup_reminder_kick()$c$);
    perform cron.schedule('unconfirmed-signup-cleanup', '29 1 * * *', $c$select public.unconfirmed_signup_cleanup()$c$);
  else
    raise notice 'pg_cron yok: signup-reminder ve unconfirmed-signup-cleanup zamanlanmadı';
  end if;
end $$;

select public.finite_time_guard_attach();
