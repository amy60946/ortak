-- Oyunda görevi veren ebeveyn: child_tasks from_name / from_avatar (migrations/20261201130000_child_tasks_from.sql).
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
  ('00000000-0000-0000-0000-0000000000a2', false, '{"nickname":"Baba"}'),
  ('00000000-0000-0000-0000-0000000000c1', true, '{}');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'pcode', code from public.create_invite_code('parent', null);
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select public.join_family((select v from tst.kv where k = 'pcode'));
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into public.children (id, family_id, name, avatar) values ('00000000-0000-0000-0000-00000000c001', public.my_family_id(), 'Nazlı', 'kedi');
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, repeat_days, created_by) values
  ('00000000-0000-0000-0000-000000007a01', public.my_family_id(), 'Dişlerini fırçala', public.tr_today() - 1, true, 'daily', '{}', auth.uid()),
  ('00000000-0000-0000-0000-000000007a03', public.my_family_id(), 'Bitkiyi sula', public.tr_today() - 1, true, 'daily', '{}', null);
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, repeat_days, created_by) values
  ('00000000-0000-0000-0000-000000007a02', public.my_family_id(), 'Çantanı hazırla', public.tr_today() - 1, true, 'daily', '{}', auth.uid());
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins)
  select t, '00000000-0000-0000-0000-00000000c001', public.my_family_id(), 'easy', 5
  from unnest(array['00000000-0000-0000-0000-000000007a01', '00000000-0000-0000-0000-000000007a02',
                    '00000000-0000-0000-0000-000000007a03']::uuid[]) t;
insert into tst.kv select 'k1', code from public.create_invite_code('child', '00000000-0000-0000-0000-00000000c001');
reset role;
update public.profiles set avatar = 'okti_anne_2' where id = '00000000-0000-0000-0000-0000000000a1';
update public.profiles set avatar = 'okti_baba_3' where id = '00000000-0000-0000-0000-0000000000a2';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.redeem_child_code((select v from tst.kv where k = 'k1'));

select tst.check((select from_name = 'Anne' and from_avatar = 'okti_anne_2' from public.child_tasks(public.tr_today(), public.tr_today())
                   where task_id = '00000000-0000-0000-0000-000000007a01'), '1: Anne''nin adımı Anne''nin adı ve avatarıyla');
select tst.check((select from_name = 'Baba' and from_avatar = 'okti_baba_3' from public.child_tasks(public.tr_today(), public.tr_today())
                   where task_id = '00000000-0000-0000-0000-000000007a02'), '1: Baba''nın adımı Baba''nın adı ve avatarıyla');
select tst.check((select from_name is null and from_avatar is null from public.child_tasks(public.tr_today(), public.tr_today())
                   where task_id = '00000000-0000-0000-0000-000000007a03'), '1: ekleyen bilinmiyorsa ikisi de boş');
select tst.check((select count(*) from public.child_tasks(public.tr_today() - 1, public.tr_today())) = 6, '1: liste aynı (2 gün × 3 adım)');
reset role;
-- Baba aileden ayrılırsa (başka aileye geçerse) adı gösterilmez
insert into auth.users (id, is_anonymous, raw_user_meta_data) values ('00000000-0000-0000-0000-0000000000a3', false, '{"nickname":"Komşu"}');
update public.profiles set family_id = (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a3')
 where id = '00000000-0000-0000-0000-0000000000a2';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select tst.check((select from_name is null and from_avatar is null from public.child_tasks(public.tr_today(), public.tr_today())
                   where task_id = '00000000-0000-0000-0000-000000007a02'), '2: ailede olmayan ebeveynin adı ve yüzü gösterilmez');
reset role;
select tst.check(not has_function_privilege('anon', 'public.child_tasks(date, date)', 'execute'), '3: anon çağıramaz');
