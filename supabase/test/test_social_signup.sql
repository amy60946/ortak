-- Google / Apple ile kayıt (migrations/20261223100000_social_signup.sql): tetikleyici hesap açmaz; tür ve onaydan sonra işlev açar;
-- roller karışmaz; vazgeçen yarım kayıt silinir; e-postayla kayıt eskisi gibi.
\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.hint(sql text) returns text language plpgsql as $$
declare h text;
begin
  begin execute sql; exception when others then get stacked diagnostics h = pg_exception_hint; return coalesce(nullif(h, ''), sqlerrm); end;
  return 'NO_ERROR';
end $$;
grant usage on schema tst to authenticated;
grant execute on all functions in schema tst to authenticated;

insert into auth.users (id, is_anonymous, email, email_confirmed_at, raw_app_meta_data, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, 'anne@ornek.test', now(), '{"provider":"google","providers":["google"]}', '{"name":"Google Adı","email":"anne@ornek.test"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, 'uzman@ornek.test', now(), '{"provider":"google","providers":["google"]}', '{"name":"Dr. Ece"}'),
  ('00000000-0000-0000-0000-0000000000a3', false, 'vazgec@ornek.test', now(), '{"provider":"apple","providers":["apple"]}', '{}'),
  ('00000000-0000-0000-0000-0000000000a4', false, 'klinik@ornek.test', now(), '{"provider":"google","providers":["google"]}', '{}'),
  ('00000000-0000-0000-0000-0000000000b1', false, 'eski@ornek.test', now(), '{"provider":"email","providers":["email","google"]}', '{"nickname":"Baba","name":"Baba"}'),
  ('00000000-0000-0000-0000-0000000000d1', false, 'eskiuzman@ornek.test', now(), '{"provider":"email","providers":["email"]}', '{"account":"clinician","name":"Dr. Ali"}'),
  ('00000000-0000-0000-0000-0000000000c1', true, null, null, '{}', '{}');

-- 1. tetikleyici
select tst.check(not exists (select 1 from public.profiles where id in ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-0000000000a3')), 'Google / Apple: aile kendiliğinden açılmaz');
select tst.check(exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-0000000000b1'), 'e-postayla kayıt: aile eskisi gibi açılır');
select tst.check(exists (select 1 from public.clinicians where id = '00000000-0000-0000-0000-0000000000d1'), 'e-postayla uzman kaydı eskisi gibi');

-- doğrulanmış e-postaya yazılmış uzman daveti
insert into public.clinic_invites (code, clinic_id, clinician_id, kind, parent_email, expires_at)
select 'GGL234', clinic_id, id, 'family', 'Anne@ornek.test', now() + interval '3 days' from public.clinicians where id = '00000000-0000-0000-0000-0000000000d1';

-- 2. ebeveyn
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(public.account_kind() = 'none', 'yarım kayıt: none');
select tst.check(tst.hint($$select public.parent_signup_complete('  ')$$) = 'name_required', 'ad boşsa reddedilir');
select public.parent_signup_complete(' Ayşe ');
select public.parent_signup_complete('Başka');
select tst.check(public.account_kind() = 'parent', 'tamamlanınca: parent');
select tst.check(tst.hint($$select public.clinician_signup_complete('Ayşe')$$) = 'parent_account', 'ebeveyn hesabı uzman olamaz');
select tst.check(not public.signup_cancel(), 'tamamlanmış hesap vazgeçle silinmez');
reset role;
select tst.check((select name from public.profiles where id = '00000000-0000-0000-0000-0000000000a1') = 'Ayşe', 'ad kırpılır, ikinci çağrı değiştirmez');
select tst.check((select count(*) from public.families where created_by = '00000000-0000-0000-0000-0000000000a1') = 1, 'tek aile');
select tst.check((select trial_started_at is not null from public.families where created_by = '00000000-0000-0000-0000-0000000000a1'), 'aile tetikleyicileri çalışır');
select tst.check((select raw_user_meta_data ->> 'account' from auth.users where id = '00000000-0000-0000-0000-0000000000a1') = 'parent', 'hesap türü oturuma yazılır');
select tst.check((select claimed_family is not null from public.clinic_invites where code = 'GGL234'), 'doğrulanmış e-postaya yazılmış davet bağlanır');

-- 3. uzman
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select tst.check(tst.hint($$select public.clinician_signup_complete('Ece', '', 'başka')$$) = 'practice_required', 'çalışma biçimi denetlenir');
select public.clinician_signup_complete('Dr. Ece', 'Psikolog', 'solo');
select public.clinician_signup_complete('Dr. Ece', 'Psikolog', 'solo');
select tst.check(public.account_kind() = 'clinician', 'tamamlanınca: clinician');
select tst.check(tst.hint($$select public.parent_signup_complete('Ece')$$) = 'clinician_account', 'uzman hesabı ebeveyn olamaz');
select tst.check(public.clinician_me() ->> 'name' = 'Dr. Ece' and (public.clinician_me() ->> 'personal')::boolean, 'bireysel alan açılır');
select tst.as_user('00000000-0000-0000-0000-0000000000a4');
select public.clinician_signup_complete('Dr. Can', '', 'clinic', 'Mavi Klinik');
select tst.check(public.clinician_me() ->> 'clinic' = 'Mavi Klinik' and not (public.clinician_me() ->> 'personal')::boolean, 'klinik adıyla açılır');
reset role;
select tst.check((select count(*) from public.clinics where created_by = '00000000-0000-0000-0000-0000000000a2') = 1, 'tek klinik');
select tst.check(not exists (select 1 from public.families where created_by = '00000000-0000-0000-0000-0000000000a2'), 'uzmana aile açılmaz');

-- 4. vazgeçme
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a3');
select tst.check(public.signup_cancel(), 'yarım kayıt silinir');
reset role;
select tst.check(not exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000a3'), 'yarım kayıt kalmaz');

-- 5. e-posta, çocuk ve oturumsuz çağrılar bu yolu kullanamaz
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000b1');
select tst.check(tst.hint('select public.signup_cancel()') = 'not_social_signup', 'e-posta hesabı vazgeçle silinmez');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select tst.check(tst.hint($$select public.parent_signup_complete('Çocuk')$$) = 'not_social_signup', 'çocuk cihazı aile açamaz');
select tst.as_user(null);
select tst.check(tst.hint($$select public.parent_signup_complete('Kimse')$$) <> 'NO_ERROR', 'oturumsuz çağrı reddedilir');
reset role;
select tst.check(not has_function_privilege('anon', 'public.parent_signup_complete(text, text)', 'execute')
  and not has_function_privilege('anon', 'public.account_kind()', 'execute')
  and not has_function_privilege('authenticated', 'public.social_signup_lock(uuid)', 'execute'), 'yetkiler');

select 'GOOGLE / APPLE KAYIT TESTLERİ GEÇTİ' as sonuc;
