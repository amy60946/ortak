-- Aileye seans hatırlatması varsayılanı tek (migrations/20261201150000_session_reminder_default.sql).
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
grant usage on schema tst to anon, authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;

insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', false, '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}');
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c001', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'), 'Nazlı', 'kedi');
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, consent_by)
  select '00000000-0000-0000-0000-0000000011a1', m.clinic_id, m.id, c.family_id, c.id, '00000000-0000-0000-0000-0000000000a1'
  from public.clinicians m, public.children c where m.id = '00000000-0000-0000-0000-0000000000d1' and c.id = '00000000-0000-0000-0000-00000000c001';

set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check((public.clinic_session_settings() -> 'reminders')::jsonb = '[120]', '1: ayarı kaydedilmemiş klinikte tek hatırlatma (2 saat)');
select public.clinic_session_create(jsonb_build_object('link_id', '00000000-0000-0000-0000-0000000011a1',
  'starts_at', now() + interval '3 days', 'visible_to_family', true));
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check((public.family_sessions() -> 0 -> 'reminders')::jsonb = '[120]', '1: aile yalnız 2 saat önce hatırlatma kurar');
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select public.clinic_session_settings_save('{"reminders": [60]}'::jsonb);
select tst.check((public.clinic_session_settings() -> 'reminders')::jsonb = '[60]', '2: uzmanın tek seçimi kaydedilir');
reset role;
select tst.check((select reminders from public.clinic_session_settings limit 1) = '{60}'::int[], '2: tabloda tek değer');
insert into public.clinic_session_settings (clinic_id) select id from public.clinics where id <> (select clinic_id from public.clinic_session_settings limit 1) limit 1;
select tst.check(coalesce((select bool_and(reminders = '{120}'::int[]) from public.clinic_session_settings where reminders <> '{60}'::int[]), true),
  '3: yeni satırın varsayılanı {120}');
