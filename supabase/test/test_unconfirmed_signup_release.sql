-- Onaylanmamış şifreli kayıt (migrations/20261226100000_unconfirmed_signup_release.sql)
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.id(n int) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create or replace function tst.tur(n int) returns text language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', tst.id(n)::text, true);
  return public.account_kind();
end $$;
-- Şifreli kayıt, e-posta onaysız
create or replace function tst.kayit(n int, meta jsonb, gun int default 0) returns void language sql as $$
  insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, created_at, confirmation_sent_at)
  values (tst.id(n), 'k' || n || '@ornek.test', '{"provider":"email","providers":["email"]}', meta, now() - make_interval(days => gun), now() - make_interval(days => gun))
$$;
-- Supabase'in sırası: önce eski kimlik silinir (sağlayıcı yalnız Google kalır, bilgi üstüne yazılır), sonra adres onaylanır
create or replace function tst.google(n int) returns void language plpgsql as $$
begin
  update auth.users set raw_app_meta_data = '{"provider":"google","providers":["google"]}', raw_user_meta_data = '{"full_name":"Deniz"}' where id = tst.id(n);
  update auth.users set email_confirmed_at = now() where id = tst.id(n);
  update auth.users set last_sign_in_at = now() where id = tst.id(n);
end $$;

-- Daveti gönderen uzman (onaylı, giriş yapmış)
insert into auth.users (id, email, email_confirmed_at, last_sign_in_at, raw_app_meta_data, raw_user_meta_data)
values (tst.id(90), 'uzman@ornek.test', now(), now(), '{"provider":"email","providers":["email"]}', '{"account":"clinician","name":"Dr. Ece"}');
insert into public.clinic_invites (code, clinic_id, clinician_id, kind)
select 'ABC234', clinic_id, id, 'family' from public.clinicians where id = tst.id(90);

-- 1) Moyo'da yarım kalan şifreli kayıt, sonra Google
select tst.kayit(1, '{"name":"Eski Ad","clinic_invite":"ABC234"}');
select tst.check(tst.tur(1) = 'parent', 'onaysız kayıt bugün de aileyi hemen açar');
select tst.check((select claimed_family is not null from public.clinic_invites where code = 'ABC234'), 'davet onaysız aileye bağlandı');
select set_config('tst.aile', (select family_id::text from public.profiles where id = tst.id(1)), false);
select tst.google(1);
select tst.check(tst.tur(1) = 'none', 'Google onaylayınca boş aile hesabı kalkar');
select tst.check(not exists (select 1 from public.families where id = current_setting('tst.aile')::uuid), 'boş aile silindi');
select tst.check((select claimed_at is null and claimed_family is null from public.clinic_invites where code = 'ABC234'), 'davet serbest kaldı');
select set_config('request.jwt.claim.sub', tst.id(1)::text, false);
select public.clinician_signup_complete('Dr. Deniz');
select tst.check(tst.tur(1) = 'clinician', 'aynı adres Mercek''te uzman hesabı açabilir');

-- 2) Mercek'te yarım kalan şifreli kayıt, sonra Moyo'da Google
select tst.kayit(2, '{"account":"clinician","name":"Dr. Can"}');
select tst.check(tst.tur(2) = 'clinician', 'onaysız uzman kaydı');
select tst.google(2);
select tst.check(tst.tur(2) = 'none', 'boş uzman hesabı kalkar');
select tst.check(not exists (select 1 from public.clinics where created_by = tst.id(2)), 'boş klinik silindi');
select set_config('request.jwt.claim.sub', tst.id(2)::text, false);
select public.parent_signup_complete('Can', 'ABC234');
select tst.check(tst.tur(2) = 'parent', 'aynı adres Moyo''da aile açabilir');
select tst.check((select claimed_family = (select family_id from public.profiles where id = tst.id(2)) from public.clinic_invites where code = 'ABC234'), 'serbest kalan davet yeni aileye bağlanır');

-- 3) Dokunulmayanlar
select tst.kayit(3, '{"name":"E-postayla"}');
update auth.users set email_confirmed_at = now() where id = tst.id(3);
select tst.check(tst.tur(3) = 'parent', 'e-postadaki bağlantıyla onaylanan aile durur');
update auth.users set raw_app_meta_data = '{"provider":"email","providers":["email","google"]}' where id = tst.id(3);
select tst.check(tst.tur(3) = 'parent', 'onaylı hesaba Google bağlanınca aile durur');

select tst.kayit(4, '{"name":"Çocuklu"}', 30);
insert into public.children (family_id, name, avatar) select family_id, 'Nazlı', 'kiz' from public.profiles where id = tst.id(4);
select tst.kayit(5, '{"name":"İki ebeveynli"}', 30);
select tst.kayit(6, '{"name":"Öteki ebeveyn"}', 30);
update public.profiles set family_id = (select family_id from public.profiles where id = tst.id(5)) where id = tst.id(6);
select tst.kayit(7, '{"account":"clinician","name":"Dr. Ekip"}', 30);
insert into public.clinic_members (clinic_id, clinician_id, role) select clinic_id, tst.id(90), 'member' from public.clinicians where id = tst.id(7);
select tst.kayit(8, '{"name":"Giriş yapmış"}', 30);
update auth.users set last_sign_in_at = now() - interval '20 days' where id = tst.id(8);
select tst.kayit(9, '{"name":"Ekip"}', 30);
insert into public.admin_users (user_id, role) values (tst.id(9), 'viewer');

-- Çocuklu onaysız aile Google ile onaylansa da kalkmaz
select tst.google(4);
select tst.check(tst.tur(4) = 'parent', 'çocuklu aileye Google onayında dokunulmaz');
select tst.google(8);
select tst.check(tst.tur(8) = 'parent', 'daha önce giriş yapılmış hesaba dokunulmaz');
select tst.google(5);
select tst.google(7);
select tst.google(9);
select tst.check(tst.tur(5) = 'parent' and tst.tur(6) = 'parent' and tst.tur(7) = 'clinician', 'iki ebeveynli aile ve ekipli klinik durur');
select tst.check(tst.tur(9) = 'parent', 'ekip hesabına dokunulmaz');

select tst.check(not has_function_privilege('anon', f, 'execute') and not has_function_privilege('authenticated', f, 'execute'), f || ' dışarıya kapalı')
from unnest(array['public.signup_shell_drop(uuid)', 'public.auth_user_claimed()']) f;
