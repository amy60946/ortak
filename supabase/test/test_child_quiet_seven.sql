-- Çocuğun sessiz saati varsayılan olarak 07.00'de biter (20261227130000_child_quiet_until_seven.sql; Oguz kararı 26 Aralık 2026).
\set ON_ERROR_STOP on
\set dosya `ls "$ORTAK_TEST_DIR"/../*/20261227130000_child_quiet_until_seven.sql`
create schema if not exists tst;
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
create table if not exists tst.kv (k text primary key, v text);
grant usage on schema tst to authenticated;
grant all on tst.kv to authenticated;
grant usage on schema tst to anon;
grant execute on all functions in schema tst to authenticated, anon;

insert into auth.users (id, is_anonymous, raw_user_meta_data) values ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}');
insert into tst.kv select 'fid', family_id::text from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
insert into public.children (id, family_id, name, avatar)
select ('00000000-0000-0000-0000-00000000c00' || n)::uuid, (select v::uuid from tst.kv where k = 'fid'), 'Çocuk ' || n, 'kedi' from generate_series(1, 5) n;

-- Canlıdaki bugünkü durum: varsayılan 08:00, dört çocuğun kaydı var
delete from public.child_push_settings;
alter table public.child_push_settings alter column quiet_to set default '08:00';
insert into public.child_push_settings (child_id, family_id, enabled, quiet_from, quiet_to, school_quiet, reminder_cap, updated_by)
select ('00000000-0000-0000-0000-00000000c00' || n)::uuid, (select v::uuid from tst.kv where k = 'fid'), acik, bas, bit, okul, sinir, '00000000-0000-0000-0000-0000000000a1'
  from (values (1, true, time '20:30', time '08:00', true, 2), (2, false, '20:30', '08:00', false, 3),
               (3, true, '21:30', '08:00', true, 2), (4, true, '20:30', '09:00', true, 2)) as x (n, acik, bas, bit, okul, sinir);
create table tst.once as select child_id, to_jsonb(s) - 'quiet_to' as j from public.child_push_settings s;
\i :dosya
select tst.check((select string_agg(to_char(quiet_to, 'HH24:MI'), ' ' order by child_id) from public.child_push_settings) = '07:00 07:00 08:00 09:00',
                 'varsayılanda duranlar 07:00; başlangıcı ya da bitişi değiştirilen korunur');
select tst.check(not exists (select 1 from public.child_push_settings s join tst.once o using (child_id) where to_jsonb(s) - 'quiet_to' <> o.j),
                 'açık/kapalı, okul saati, sınır ve son değişiklik aynı');

-- ebeveyn sonradan 08:00 seçerse ikinci çalıştırma dokunmaz
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(public.parent_set_child_push('00000000-0000-0000-0000-00000000c001', true, '20:30', '08:00', true) ->> 'quiet_to' = '08:00', 'ebeveyn 08:00 seçer');
\i :dosya
select tst.check((select quiet_to from public.child_push_settings where child_id = '00000000-0000-0000-0000-00000000c001') = '08:00', 'yeniden çalıştırma ebeveynin seçimini bozmaz');

-- yeni kayıt 07:00 ile açılır (saat verilmeden)
select tst.check(public.parent_set_child_push('00000000-0000-0000-0000-00000000c005', true) ->> 'quiet_to' = '07:00', 'yeni çocukta 07:00');
delete from public.child_push_settings where child_id = '00000000-0000-0000-0000-00000000c005';
insert into public.child_push_settings (child_id, family_id) values ('00000000-0000-0000-0000-00000000c005', (select v::uuid from tst.kv where k = 'fid'));
select tst.check((select quiet_to from public.child_push_settings where child_id = '00000000-0000-0000-0000-00000000c005') = '07:00', 'satırın varsayılanı 07:00');
select tst.check(not public.child_push_quiet('2026-11-04 04:00+00', '20:30', '07:00', true), 'Çarşamba 07:00 hatırlatma gidebilir');
select tst.check(public.child_push_quiet('2026-11-04 03:59+00', '20:30', '07:00', true), '06:59 sessiz');

-- yetkiler aynı
set role anon;
select tst.fails($$select public.parent_set_child_push('00000000-0000-0000-0000-00000000c001', true)$$, 'giriş yapmadan çağrılamaz');
reset role;
