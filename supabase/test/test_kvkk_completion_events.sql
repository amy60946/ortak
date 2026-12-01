-- KVKK dökümünde tamamlama iz kaydı (migrations/20261201140000_kvkk_completion_events.sql).
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create table if not exists tst.kv (k text primary key, v text);
grant usage on schema tst to anon, authenticated, service_role;
grant all on tst.kv to authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;

insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a9', false, '{"nickname":"Başka"}'),
  ('00000000-0000-0000-0000-0000000000c1', true, '{}');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into public.children (id, family_id, name, avatar) values ('00000000-0000-0000-0000-00000000c001', public.my_family_id(), 'Nazlı', 'kedi');
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, repeat_days, created_by) values
  ('00000000-0000-0000-0000-000000007a01', public.my_family_id(), 'Dişlerini fırçala', public.tr_today() - 1, true, 'daily', '{}', auth.uid());
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins)
  values ('00000000-0000-0000-0000-000000007a01', '00000000-0000-0000-0000-00000000c001', public.my_family_id(), 'easy', 5);
insert into tst.kv select 'k1', code from public.create_invite_code('child', '00000000-0000-0000-0000-00000000c001');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.redeem_child_code((select v from tst.kv where k = 'k1'));
select public.child_set_status('00000000-0000-0000-0000-000000007a01', public.tr_today(), 'pending');
select public.child_set_status('00000000-0000-0000-0000-000000007a01', public.tr_today(), 'assigned');
reset role;

select tst.check(jsonb_array_length(public.data_export_of('00000000-0000-0000-0000-0000000000a1') -> 'adim_gecmisi') = 2,
  '1: ebeveynin dökümünde iki olay (yaptım, geri al)');
select tst.check(not ((public.data_export_of('00000000-0000-0000-0000-0000000000a1') -> 'adim_gecmisi' -> 0) ? 'family_id'),
  '1: aile kimliği çıkarıldı');
select tst.check(coalesce(jsonb_array_length(public.data_export_of('00000000-0000-0000-0000-0000000000a9') -> 'adim_gecmisi'), 0) = 0,
  '1: başka ailenin dökümünde yok');
select tst.check(public.data_export_of('00000000-0000-0000-0000-0000000000a1') ? 'cocuklar', '1: öteki bölümler duruyor');
