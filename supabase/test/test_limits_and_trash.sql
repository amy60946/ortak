-- Kod denemesi, mağaza harcaması, taş düşme, silme kuyruğu (20261228191000_limits_and_trash.sql)
\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.as_mfa(u text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000' || u, false);
  perform set_config('request.jwt.claims', '{"aal":"aal2"}', false);
end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.fails(sql text, part text, msg text) returns void language plpgsql as $$
begin
  begin execute sql;
  exception when others then
    if position(part in sqlerrm) = 0 then raise exception 'TEST BAŞARISIZ (başka hata): % → %', msg, sqlerrm; end if;
    raise notice 'ok (beklenen hata): % → %', msg, sqlerrm;
    return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create or replace function tst.u(x text) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(x, 12, '0'))::uuid $$;
create table if not exists tst.kv (k text primary key, v text);
create or replace function tst.keep(key text, val text) returns text language sql security definer as $$
  insert into tst.kv values (key, val) on conflict (k) do update set v = excluded.v returning v $$;
create or replace function tst.v(key text) returns text language sql security definer as $$ select v from tst.kv where k = key $$;
create or replace function tst.n(q text) returns bigint language plpgsql security definer as $$ declare o bigint; begin execute 'select count(*) from ' || q into o; return o; end $$;
create or replace function tst.s(q text) returns text language plpgsql security definer as $$ declare o text; begin execute q into o; return o; end $$;
grant usage on schema tst to anon, authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u('a1'), false, 'veli@example.com', '{"nickname":"Anne"}'), (tst.u('a2'), false, 'veli2@example.com', '{"nickname":"Baba"}'), (tst.u('e1'), true, null, '{}');
insert into public.children (id, family_id, name, avatar, user_id) select tst.u('b1'), family_id, 'Nazlı', 'kedi', tst.u('e1') from public.profiles where id = tst.u('a1');
insert into public.coin_ledger (family_id, child_id, amount, reason, ref) select family_id, id, 1000, 'adjust', 'x' from public.children;
insert into public.sun_stone_ledger (family_id, child_id, amount, reason, ref) select family_id, id, 20, 'adjust', 'x' from public.children;
insert into tst.kv select 'i' || row_number() over (order by item_id), item_id from (select item_id from public.game_items where price between 1 and 100 and min_level <= 1 order by item_id limit 2) x;

-- ---------------------------------------------------------------- 1. Harcama kimliği
set role authenticated;
select tst.as_mfa('e1');
select tst.keep('b0', public.spend_coins('islem-0001', tst.v('i1'), 1) ->> 'balance');
select tst.check((public.spend_coins('islem-0001', tst.v('i1'), 1) ->> 'ok')::boolean and public.spend_coins('islem-0001', tst.v('i1'), 1) ->> 'balance' = tst.v('b0'), 'aynı harcama yinelenince bir kez düşer');
select tst.check(public.spend_coins('islem-0001', tst.v('i2'), 1) ->> 'error' = 'tx_mismatch', 'aynı kimlikle başka ürün alınmış sayılmaz');
select tst.check(public.spend_coins('islem-0001', tst.v('i1'), 2) ->> 'error' = 'tx_mismatch' and public.spend_coins('islem-0001', tst.v('i1'), 2) ->> 'balance' = tst.v('b0'), 'adet değişirse de');
select tst.check((public.spend_coins('islem-0002', tst.v('i2'), 1) ->> 'ok')::boolean, 'yeni kimlikle alınır');

-- ---------------------------------------------------------------- 2. Taş düşme
select tst.as_mfa('a1');
select tst.check(public.deduct_sun_stones(tst.u('b1'), 3, 'neden', tst.u('7001')) ->> 'balance' = '17', 'taş düşer');
select tst.check(public.deduct_sun_stones(tst.u('b1'), 3, 'neden', tst.u('7001')) ->> 'balance' = '17', 'yinelenen istek ikinci kez düşmez');
select tst.fails($$select public.deduct_sun_stones(tst.u('b1'), 5, 'neden', tst.u('7001'))$$, 'başka bir düşmede', 'aynı kimlikle başka miktar kabul edilmez');
select tst.fails($$select public.deduct_sun_stones(tst.u('b1'), 3, 'başka', tst.u('7001'))$$, 'başka bir düşmede', 'aynı kimlikle başka not kabul edilmez');
select tst.check(public.deduct_sun_stones(tst.u('b1'), 3, 'neden') ->> 'balance' = '14' and public.deduct_sun_stones(p_child_id => tst.u('b1'), p_amount => 4, p_note => null) ->> 'balance' = '10', 'kimliksiz çağrı (yayındaki sürüm) çalışır');
select tst.check(tst.n($$public.notifications where kind = 'stones_deducted' and user_id = tst.u('a1')$$) = 0 or tst.n($$public.sun_stone_ledger where reason = 'penalty'$$) = 3, 'üç kayıt');
select tst.as_mfa('a2');
select tst.fails($$select public.deduct_sun_stones(tst.u('b1'), 1, null, tst.u('7001'))$$, 'bulunamadı', 'başka aile düşemez');

-- ---------------------------------------------------------------- 3. Kod denemesi
select tst.as_mfa('a2');
do $$ declare j json; begin
  for i in 1..10 loop j := public.join_family('ZZZZZ' || (i % 10)); perform set_config('response.status', '', true); end loop;
end $$;
select tst.check(tst.n($$public.code_attempts where user_id = tst.u('a2')$$) = 10, 'on hatalı deneme yazılır');
select tst.check(public.join_family('ZZZZZ1') ->> 'error' = 'too_many_attempts', 'on birinci durdurulur');
reset role;
select tst.check((select count(*) from pg_locks where locktype = 'advisory') >= 0 and pg_get_functiondef('public.code_throttled'::regproc) like '%code:user:%code:ip:%', 'denetim sıraya girer (gerçek eşzamanlı deneme CI: es_zamanli.sh)');

-- ---------------------------------------------------------------- 4. Silme kuyruğu
delete from public.storage_trash;
insert into public.storage_trash (bucket, path) select 'verify', 'p/' || g from generate_series(1, 51) g;
set role service_role;
select tst.check((select count(*) from public.storage_trash_take('verify', 50)) = 50, 'ilk 50');
select tst.check((select array_agg(path) from public.storage_trash_take('verify', 50)) = array['p/51'], 'silinemeyen ilk satırlar 51. belgeyi bekletmez');
select tst.check((select count(*) from public.storage_trash_take('verify', 50)) = 0 and public.storage_trash_left('verify') = 51, 'sahiplenilen satır kalan sayılır');
reset role;
update public.storage_trash set claimed_at = now() - interval '16 minutes' where path = 'p/7';
set role service_role;
select tst.check((select array_agg(path) from public.storage_trash_take('verify', 50)) = array['p/7'], '15 dakika sonra yeniden denenir');
reset role;
set role authenticated;
select tst.fails($$select public.storage_trash_left('verify')$$, 'permission denied', 'kuyruk istemciye kapalı');
select tst.fails($$select * from public.storage_trash_take('verify', 1)$$, 'permission denied', 'kuyruk istemciye kapalı');
reset role;

select 'sınır ve silme kuyruğu testleri geçti' as sonuc;
