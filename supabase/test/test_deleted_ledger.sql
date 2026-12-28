-- Silinenler listesi (proposed/20261228170000_deleted_ledger.sql)
\set ON_ERROR_STOP on

create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.fails(sql text, msg text) returns void language plpgsql as $$
begin
  begin
    execute sql;
  exception when others then
    raise notice 'ok (beklenen hata): % → %', msg, sqlerrm;
    return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create or replace function tst.cnt(t text) returns bigint language plpgsql as $$
declare n bigint;
begin
  execute format('select count(*) from %s', t) into n;
  return n;
exception when insufficient_privilege then return 0;
end $$;
create table if not exists tst.kv (k text primary key, v text);
grant usage on schema tst to anon, authenticated;
grant all on tst.kv to authenticated;
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, 'anne@test.local', '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, 'baba@test.local', '{"nickname":"Baba"}');
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c001', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'), 'Nazlı', 'kedi'),
  ('00000000-0000-0000-0000-00000000c002', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'), 'Efe', 'kedi'),
  ('00000000-0000-0000-0000-00000000c003', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a2'), 'Can', 'kedi');
select tst.check(public.deleted_ledger_export() = '[]'::jsonb, 'silinen yokken liste boş');

-- hesap silinince hesap ve çocuğu, tek çocuk silinince yalnız o çocuk yazılır
select public.account_delete_of('00000000-0000-0000-0000-0000000000a2');
delete from public.children where id = '00000000-0000-0000-0000-00000000c002';
select tst.check((select count(*) from public.deleted_ledger where kind = 'account') = 1 and (select count(*) from public.deleted_ledger where kind = 'child') = 2, 'bir hesap, iki çocuk listede');
insert into tst.kv select 'liste', public.deleted_ledger_export()::text;
select tst.check((select v from tst.kv where k = 'liste') !~ '(Can|Efe|baba|test\.local)', 'listede ad ve e-posta yok');

-- yedekten dönülmüş gibi: aynı kimlikler geri gelir, liste yeniden siler, kalanlara dokunmaz
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values ('00000000-0000-0000-0000-0000000000a2', false, 'baba@test.local', '{"nickname":"Baba"}');
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c002', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'), 'Efe', 'kedi'),
  ('00000000-0000-0000-0000-00000000c003', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a2'), 'Can', 'kedi');
select tst.check((public.deleted_replay((select v::jsonb from tst.kv where k = 'liste')) ->> 'hesap')::integer = 1, 'dönen hesap yeniden silindi');
select tst.check(not exists (select 1 from public.children where id in ('00000000-0000-0000-0000-00000000c002', '00000000-0000-0000-0000-00000000c003')), 'dönen çocuklar yeniden silindi');
select tst.check(exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000a1') and exists (select 1 from public.children where id = '00000000-0000-0000-0000-00000000c001'), 'silinmemiş aile ve çocuk durur');
select tst.check(public.deleted_replay((select v::jsonb from tst.kv where k = 'liste')) = '{"hesap": 0, "cocuk": 0}'::jsonb, 'ikinci çalıştırma bir şey silmez');
select tst.fails($$select public.deleted_replay('{}'::jsonb)$$, 'liste olmayan veri reddedilir');

-- istemciye kapalı; 30 gün sonra silinir
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.fails('select * from public.deleted_ledger', 'liste istemciye kapalı');
select tst.fails('select public.deleted_ledger_export()', 'dışa alma istemciye kapalı');
select tst.fails($$select public.deleted_replay('[]'::jsonb)$$, 'yeniden silme istemciye kapalı');
reset role;
update public.deleted_ledger set deleted_at = now() - interval '31 days' where kind = 'account';
select tst.check(public.deleted_ledger_prune() = 1 and exists (select 1 from public.deleted_ledger where kind = 'child'), '30 günü dolan silindi, yenisi durur');
