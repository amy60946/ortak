-- Yarım Google / Apple kayıtlarının süreli silinmesi (migrations/20261223210000_social_signup_cleanup.sql)
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.var(n int) returns boolean language sql as $$
  select exists (select 1 from auth.users where id = ('00000000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid)
$$;

insert into auth.users (id, is_anonymous, email, raw_app_meta_data, raw_user_meta_data, created_at, last_sign_in_at) values
  ('00000000-0000-0000-0000-000000000001', false, 'g1@ornek.test', '{"provider":"google"}', '{"name":"Yarım Google"}', now() - interval '8 days', now() - interval '8 days'),
  ('00000000-0000-0000-0000-000000000002', false, 'a2@ornek.test', '{"provider":"apple"}', '{}', now() - interval '30 days', null),
  ('00000000-0000-0000-0000-000000000003', false, 'g3@ornek.test', '{"provider":"google"}', '{}', now() - interval '6 days', now() - interval '6 days'),
  ('00000000-0000-0000-0000-000000000004', false, 'g4@ornek.test', '{"provider":"google"}', '{}', now() - interval '30 days', now() - interval '1 day'),
  ('00000000-0000-0000-0000-000000000005', false, 'g5@ornek.test', '{"provider":"google"}', '{"name":"Aile"}', now() - interval '30 days', now() - interval '30 days'),
  ('00000000-0000-0000-0000-000000000006', false, 'g6@ornek.test', '{"provider":"google"}', '{"name":"Dr. Ece"}', now() - interval '30 days', now() - interval '30 days'),
  ('00000000-0000-0000-0000-000000000007', false, 'g7@ornek.test', '{"provider":"google"}', '{}', now() - interval '30 days', now() - interval '30 days'),
  ('00000000-0000-0000-0000-000000000008', false, 'e8@ornek.test', '{"provider":"email"}', '{"name":"E-posta"}', now() - interval '30 days', now() - interval '30 days'),
  ('00000000-0000-0000-0000-000000000009', true, null, '{}', '{}', now() - interval '30 days', now() - interval '30 days');
-- E-posta hesabının ailesi yoksa bile bu iş ona dokunmaz
delete from public.profiles where id = '00000000-0000-0000-0000-000000000008';
insert into public.admin_users (user_id, role) values ('00000000-0000-0000-0000-000000000007', 'viewer');
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000005', false);
select public.parent_signup_complete('Aile');
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000006', false);
select public.clinician_signup_complete('Dr. Ece');
select set_config('request.jwt.claim.sub', '', false);

select tst.check(public.social_signup_cleanup() = 2, 'yalnız iki eski yarım kayıt silinir');
select tst.check(not tst.var(1), '8 günlük yarım Google kaydı silindi');
select tst.check(not tst.var(2), 'giriş tarihi boş eski Apple kaydı silindi');
select tst.check(tst.var(3), '6 günlük yarım kayıt durur');
select tst.check(tst.var(4), 'dün yeniden giren yarım kayıt durur');
select tst.check(tst.var(5) and exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-000000000005'), 'tamamlanmış aile hesabı durur');
select tst.check(tst.var(6) and exists (select 1 from public.clinicians where id = '00000000-0000-0000-0000-000000000006'), 'tamamlanmış uzman hesabı durur');
select tst.check(tst.var(7), 'ekip hesabı durur');
select tst.check(tst.var(8), 'e-postayla açılan hesap durur');
select tst.check(tst.var(9), 'çocuk cihazı durur');
select tst.check(public.social_signup_cleanup() = 0, 'ikinci çalışma bir şey silmez');
select tst.check(not has_function_privilege('anon', 'public.social_signup_cleanup()', 'execute')
  and not has_function_privilege('authenticated', 'public.social_signup_cleanup()', 'execute'), 'uygulamalardan çağrılamaz');

select 'YARIM KAYIT TEMİZLİĞİ TESTLERİ GEÇTİ' as sonuc;
