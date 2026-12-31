-- "Aileye katıldı" bildiriminde ad: takma ad 'Ben' iken kayıttaki ad yazılır (migrations/20261230100000_parent_joined_name.sql)
\set ON_ERROR_STOP on
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if; raise notice 'ok: %', msg; end $$;
create table if not exists tst.kv (k text primary key, v text);
grant usage on schema tst to anon, authenticated; grant all on tst.kv to authenticated;
grant execute on all functions in schema tst to anon, authenticated;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, 'anne@test.local', '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, 'b@test.local', '{"name":"Deniz"}'),
  ('00000000-0000-0000-0000-0000000000a3', false, 'c@test.local', '{"nickname":"Teyze","name":"Ece"}'),
  ('00000000-0000-0000-0000-0000000000a4', false, 'd@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000000a5', false, 'e@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000000a6', false, 'f@test.local', '{}');
-- Yalnız boşluk, sekme ve satır sonundan oluşan ad boş sayılır; baştaki ve sondaki boşluk yazılmaz
update public.profiles set nickname = E'\t\n ', name = E'\n\t' where id = '00000000-0000-0000-0000-0000000000a5';
update public.profiles set nickname = E'\tBen\n', name = E' Arda Can\n' where id = '00000000-0000-0000-0000-0000000000a6';

set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'k2', code from public.create_invite_code('parent');
insert into tst.kv select 'k3', code from public.create_invite_code('parent');
insert into tst.kv select 'k4', code from public.create_invite_code('parent');
insert into tst.kv select 'k5', code from public.create_invite_code('parent');
insert into tst.kv select 'k6', code from public.create_invite_code('parent');
select tst.as_user('00000000-0000-0000-0000-0000000000a2'); select public.join_family((select v from tst.kv where k = 'k2'));
select tst.as_user('00000000-0000-0000-0000-0000000000a3'); select public.join_family((select v from tst.kv where k = 'k3'));
select tst.as_user('00000000-0000-0000-0000-0000000000a4'); select public.join_family((select v from tst.kv where k = 'k4'));
select tst.as_user('00000000-0000-0000-0000-0000000000a5'); select public.join_family((select v from tst.kv where k = 'k5'));
select tst.as_user('00000000-0000-0000-0000-0000000000a6'); select public.join_family((select v from tst.kv where k = 'k6'));
reset role;

create or replace function tst.baslik(p uuid) returns text language sql as $$
  select title from public.notifications where kind = 'parent_joined' and user_id = '00000000-0000-0000-0000-0000000000a1' and data ->> 'profile_id' = p::text $$;
select tst.check(tst.baslik('00000000-0000-0000-0000-0000000000a2') = 'Deniz aileye katıldı', 'takma ad Ben iken kayıttaki ad');
select tst.check(tst.baslik('00000000-0000-0000-0000-0000000000a3') = 'Teyze aileye katıldı', 'takma ad varsa takma ad');
select tst.check(tst.baslik('00000000-0000-0000-0000-0000000000a4') = 'Bir ebeveyn aileye katıldı', 'ad yoksa genel');
select tst.check(tst.baslik('00000000-0000-0000-0000-0000000000a5') = 'Bir ebeveyn aileye katıldı', 'yalnız boşluk karakterleri ad değildir');
select tst.check(tst.baslik('00000000-0000-0000-0000-0000000000a6') = 'Arda Can aileye katıldı', 'kenar boşlukları atılır');
-- Kendi boş aileleri kalmaz, çocukları olan aileye geçerler
select tst.check((select count(distinct family_id) from public.profiles) = 1 and (select count(*) from public.families) = 1, 'fazladan aile kalmaz');
