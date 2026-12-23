-- Yarım kalan Google / Apple kayıtlarının süreli silinmesi (Oguz'un sorusu 23 Aralık 2026; akislar.md 33; KVKK m. 7).
-- "Kaydını tamamla" ekranını bitirmeyen kişinin adı ve e-postası auth.users'ta kalıyordu. Her gün, 7 gündür tamamlanmamış
-- ve bu sürede yeniden giriş yapılmamış yarım kayıtlar KALICI olarak silinir. Kişi isterse yeniden kayıt olur.
-- Dokunulmayanlar: e-postayla açılan hesaplar, çocuk cihazları, ailesi ya da uzman hesabı olanlar, ekip (yönetim paneli)
-- hesapları, koşul kabul kaydı olanlar.
-- Tekrar çalıştırılabilir. Geri almak: select cron.unschedule('social-signup-cleanup');

do $$ begin
  if to_regprocedure('public.is_social_signup(jsonb)') is null then
    raise exception 'Önce 20261223100000_social_signup.sql uygulanmalı';
  end if;
end $$;

-- Silinen kayıt sayısını döndürür. Süre sabittir; bir çalışmada en çok 500 kayıt (kalan ertesi gün).
create or replace function public.social_signup_cleanup()
returns int language plpgsql security definer set search_path = '' as $$
declare
  r record;
  n int := 0;
  sinir timestamptz := now() - interval '7 days';
begin
  for r in
    select u.id from auth.users u
    where public.is_social_signup(u.raw_app_meta_data)
      and not coalesce(u.is_anonymous, false)
      and greatest(u.created_at, coalesce(u.last_sign_in_at, u.created_at)) < sinir
      and not exists (select 1 from public.profiles p where p.id = u.id)
      and not exists (select 1 from public.clinicians c where c.id = u.id)
      and not exists (select 1 from public.admin_users a where a.user_id = u.id)
      and not exists (select 1 from public.legal_acceptances l where l.user_id = u.id)
    order by u.created_at
    limit 500
  loop
    -- Tamamlama işlevleri de bu satırı kilitler (social_signup_lock). Kilitliyse bugün atla; değilse kilit altında yeniden bak.
    perform 1 from auth.users u where u.id = r.id for update skip locked;
    if not found then continue; end if;
    delete from auth.users u
    where u.id = r.id
      and greatest(u.created_at, coalesce(u.last_sign_in_at, u.created_at)) < sinir
      and not exists (select 1 from public.profiles p where p.id = u.id)
      and not exists (select 1 from public.clinicians c where c.id = u.id)
      and not exists (select 1 from public.admin_users a where a.user_id = u.id)
      and not exists (select 1 from public.legal_acceptances l where l.user_id = u.id);
    if found then n := n + 1; end if;
  end loop;
  return n;
end $$;
revoke execute on function public.social_signup_cleanup() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('social-signup-cleanup', '23 1 * * *', $c$select public.social_signup_cleanup()$c$);
  else
    raise notice 'pg_cron yok: social-signup-cleanup zamanlanmadı';
  end if;
end $$;
