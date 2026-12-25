-- Onaylanmamış şifreli kayıt e-postayı süresiz tutmasın (akislar.md 33 "Onaylanmamış kayıt"; 26 Aralık 2026).
-- Kayıt tetikleyicisi aileyi / kliniği e-posta onayından önce yazar. Kişi onaylamayıp sonra öteki uygulamaya aynı adresle
-- Google / Apple ile girerse Supabase onu bu kullanıcıya bağlar ve hesap yanlış türde görünürdü. İki kural:
--   1) Adres ilk kez Google / Apple ile onaylanınca, hiç giriş yapılmamış BOŞ hesap kaldırılır; kişi "Kaydını tamamla"yı görür.
--   2) 7 gündür onaylanmamış, hiç giriş yapılmamış boş şifreli kayıtlar her gün KALICI olarak silinir.
-- İçinde çocuk, başka ebeveyn, başka uzman ya da danışan olan hesaba dokunulmaz. "Confirm email" açık kalmalıdır.
-- Tekrar çalıştırılabilir. Geri almak: drop trigger on_auth_user_claimed on auth.users; select cron.unschedule('unconfirmed-signup-cleanup');

do $$ begin
  if to_regprocedure('public.is_social_signup(jsonb)') is null then
    raise exception 'Önce 20261223100000_social_signup.sql uygulanmalı';
  end if;
end $$;

-- Boş hesabı (aile + profil ya da klinik + uzman) kaldırır; auth.users satırı durur. false: içi boş değil, hiçbir şey silinmedi.
create or replace function public.signup_shell_drop(p_uid uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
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
  if exists (select 1 from public.clinic_members where clinic_id = any (cids) and clinician_id <> p_uid)
     or exists (select 1 from public.clinicians where clinic_id = any (cids) and id <> p_uid)
     or exists (select 1 from public.clinic_links where clinic_id = any (cids)) then
    return false;
  end if;
  if fid is not null then
    -- Kayıtta bağlanan uzman daveti serbest kalır: adresin gerçek sahibi aynı bağlantıyı kullanabilsin
    update public.clinic_invites set claimed_at = null, claimed_family = null where claimed_family = fid and used_at is null;
    delete from public.families where id = fid;
  end if;
  delete from public.profiles where id = p_uid;
  delete from public.clinics where id = any (cids);
  delete from public.clinicians where id = p_uid;
  return true;
end $$;
revoke execute on function public.signup_shell_drop(uuid) from public, anon, authenticated;

-- 1) Onay Google / Apple'dan geldiyse Supabase eski şifreyi ve e-posta kimliğini önceden silmiştir (providers içinde 'email' kalmaz).
--    E-postadaki bağlantıyla onaylanan kayıt bu kurala girmez. Hata girişi engellemez: hesap bugünkü gibi kalır.
create or replace function public.auth_user_claimed()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if public.is_social_signup(new.raw_app_meta_data)
     and not coalesce(new.raw_app_meta_data -> 'providers', '[]'::jsonb) ? 'email'
     and not coalesce(new.is_anonymous, false) and old.last_sign_in_at is null then
    begin
      perform public.signup_shell_drop(new.id);
    exception when others then
      raise warning 'signup_shell_drop: %', sqlstate;
    end;
  end if;
  return new;
end $$;
revoke execute on function public.auth_user_claimed() from public, anon, authenticated;
-- Aynı olaydaki öteki tetikleyicilerden (on_auth_user_confirmed, on_auth_user_email_confirmed) ada göre önce çalışır:
-- davet kaldırılacak aileye bağlanmasın.
drop trigger if exists on_auth_user_claimed on auth.users;
create trigger on_auth_user_claimed after update of email_confirmed_at on auth.users
  for each row when (old.email_confirmed_at is null and new.email_confirmed_at is not null)
  execute function public.auth_user_claimed();

-- 2) Silinen kayıt sayısını döndürür. Süre son onay e-postasından sayılır; bir çalışmada en çok 500 kayıt.
create or replace function public.unconfirmed_signup_cleanup()
returns int language plpgsql security definer set search_path = '' as $$
declare
  r record;
  n int := 0;
  sinir timestamptz := now() - interval '7 days';
begin
  for r in
    select u.id from auth.users u
    where u.email is not null and u.email_confirmed_at is null and u.last_sign_in_at is null and u.invited_at is null
      and not coalesce(u.is_anonymous, false) and not public.is_social_signup(u.raw_app_meta_data)
      and greatest(u.created_at, coalesce(u.confirmation_sent_at, u.created_at)) < sinir
      and not exists (select 1 from public.legal_acceptances l where l.user_id = u.id)
    order by u.created_at
    limit 500
  loop
    -- Kişi tam bu sırada onaylıyorsa satır kilitlidir: bugün atla; değilse kilit altında yeniden bak
    perform 1 from auth.users u where u.id = r.id for update skip locked;
    if not found then continue; end if;
    perform 1 from auth.users u where u.id = r.id and u.email_confirmed_at is null and u.last_sign_in_at is null
      and greatest(u.created_at, coalesce(u.confirmation_sent_at, u.created_at)) < sinir;
    if not found then continue; end if;
    if public.signup_shell_drop(r.id) then
      delete from auth.users where id = r.id;
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;
revoke execute on function public.unconfirmed_signup_cleanup() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('unconfirmed-signup-cleanup', '29 1 * * *', $c$select public.unconfirmed_signup_cleanup()$c$);
  else
    raise notice 'pg_cron yok: unconfirmed-signup-cleanup zamanlanmadı';
  end if;
end $$;
