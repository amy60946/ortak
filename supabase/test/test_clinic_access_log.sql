-- Uzman erişim kaydı (migrations/20261228160000_clinic_access_log.sql)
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
-- istek belirteci: oturumun doğrulama düzeyi
create or replace function tst.aal(p text) returns void language plpgsql as $$
begin perform set_config('request.jwt.claims', json_build_object('aal', p)::text, false); end $$;
-- giriş yapanın bütün public tablolarda gördüğü satırlar (tablo → sayı; boşlar yazılmaz)
create or replace function tst.gorunen() returns jsonb language plpgsql as $$
declare t text; n bigint; res jsonb := '{}';
begin
  for t in select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v')
            and has_table_privilege('authenticated', c.oid, 'select') order by 1 loop
    begin
      execute format('select count(*) from public.%I', t) into n;
      if n > 0 then res := res || jsonb_build_object(t, n); end if;
    exception when insufficient_privilege then null;
    end;
  end loop;
  return res;
end $$;
grant execute on all functions in schema tst to anon, authenticated;
create table if not exists auth.mfa_factors (id uuid primary key default gen_random_uuid(), user_id uuid not null, status text not null default 'verified');
create table if not exists auth.sessions (id uuid primary key default gen_random_uuid(), user_id uuid not null);

-- d1 klinik sahibi; a1 ailesi: Nazlı (d1'in danışanı), a2 ailesi: Can (d1'in danışanı); ad = panel sahibi, d9 = yönetici olmayan
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', false, 'ece@test.local', '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  ('00000000-0000-0000-0000-0000000000a1', false, 'anne@test.local', '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, 'baba@test.local', '{"nickname":"Baba"}'),
  ('00000000-0000-0000-0000-0000000000ad', false, 'panel@test.local', '{"nickname":"Panel"}');
insert into public.admin_users (user_id, role) values ('00000000-0000-0000-0000-0000000000ad', 'owner');
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c001', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'), 'Nazlı', 'kedi'),
  ('00000000-0000-0000-0000-00000000c003', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a2'), 'Can', 'kedi');
set role authenticated;
select tst.aal('aal1');
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
insert into tst.kv select 'famN', public.clinic_create_invite('family', 'N') ->> 'code';
insert into tst.kv select 'famC', public.clinic_create_invite('family', 'C') ->> 'code';
insert into tst.kv select 'famX', public.clinic_create_invite('family', 'X') ->> 'code';   -- açık kalan davet
select public.clinic_calendar_feed('get');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.redeem_clinic_invite_children((select v from tst.kv where k = 'famN'), array['00000000-0000-0000-0000-00000000c001'::uuid]);
insert into public.abc_events (family_id, child_id, antecedent, behavior, consequence)
  select family_id, '00000000-0000-0000-0000-00000000c001', 'a', 'b', 'c' from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select public.redeem_clinic_invite_children((select v from tst.kv where k = 'famC'), array['00000000-0000-0000-0000-00000000c003'::uuid]);
insert into public.abc_events (family_id, child_id, antecedent, behavior, consequence)
  select family_id, '00000000-0000-0000-0000-00000000c003', 'a', 'b', 'c' from public.profiles where id = '00000000-0000-0000-0000-0000000000a2';
reset role;
insert into tst.kv select 'linkN', id::text from public.clinic_links where child_id = '00000000-0000-0000-0000-00000000c001';
insert into tst.kv select 'clinic', clinic_id::text from public.clinic_links where child_id = '00000000-0000-0000-0000-00000000c001';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
insert into public.clinic_notes (clinic_id, link_id, author_id, body)
  values ((select v::uuid from tst.kv where k = 'clinic'), (select v::uuid from tst.kv where k = 'linkN'), '00000000-0000-0000-0000-0000000000d1', 'not');

reset role;
create or replace function tst.kayit(p_action text, p_area text) returns bigint language sql security definer as $$
  select count(*) from public.clinic_access_log where action = p_action and area = p_area $$;
grant execute on function tst.kayit(text, text) to authenticated;
set role authenticated;

-- 1) bayrak kapalı: okuma bugünkü gibi, değişiklik kaydı çalışır
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(tst.cnt('public.abc_events') = 2 and tst.cnt('public.clinic_notes') = 1, 'bayrak kapalı: açma çağrısı olmadan okunur');
select tst.check(tst.kayit('create', 'note') = 1, 'not ekleme kayda geçti');
update public.clinic_notes set body = 'not 2';
update public.clinic_notes set body = 'not 3';
select tst.check(tst.kayit('update', 'note') = 1, 'beş dakika içindeki değişiklikler tek satır');
insert into tst.kv select 'd1_once', tst.gorunen()::text;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'a1_once', tst.gorunen()::text;

-- 2) kayıt istemciye kapalı ve değiştirilemez
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.fails('select * from public.clinic_access_log', 'kayıt istemciye kapalı');
select tst.fails('select * from public.clinic_open_grants', 'açma izni istemciye kapalı');
select tst.fails('delete from public.clinic_access_log', 'uzman kaydı silemez');
reset role;
select tst.fails($$update public.clinic_access_log set area = 'x'$$, 'kayıt değiştirilemez');
select tst.fails('delete from public.clinic_access_log', 'kayıt silinemez');
select tst.check(not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'clinic_access_log'
                              and column_name not in ('id', 'at', 'clinician_id', 'clinic_id', 'link_id', 'child_id', 'action', 'area', 'n', 'platform')), 'kayıtta ad ya da metin sütunu yok');

-- 3) bayrak açık: dosya açılmadan ayrıntı okunmaz, liste ekranı çalışır
update public.feature_flags set enabled = true where key = 'clinic_access_required';
set role authenticated;
select tst.check((select count(*) from public.clinic_clients()) = 2, 'bayrak açık: danışan listesi çalışır');
select tst.check(tst.cnt('public.abc_events') = 0 and tst.cnt('public.clinic_notes') = 0, 'bayrak açık: açılmamış dosya okunmaz');
select tst.fails($$select public.clinic_child_open((select v::uuid from tst.kv where k = 'linkN'), 'saat')$$, 'geçersiz cihaz türü');
select tst.fails($$select public.clinic_child_open(gen_random_uuid(), 'ipad')$$, 'olmayan bağ açılamaz');
select tst.check(public.clinic_child_open((select v::uuid from tst.kv where k = 'linkN'), 'ipad') > now() + interval '11 hours', 'dosya açıldı, 12 saat geçerli');
select tst.check(tst.cnt('public.abc_events') = 1 and tst.cnt('public.clinic_notes') = 1, 'yalnız açılan danışanın kayıtları okunur');
select public.clinic_child_open((select v::uuid from tst.kv where k = 'linkN'), 'ipad');
select tst.check(tst.kayit('open', 'client') = 1, 'hemen yeniden açma ikinci satır yazmaz');

-- 4) izin süresi dolar
reset role;
update public.clinic_open_grants set opened_at = now() - interval '13 hours';
set role authenticated;
select tst.check(tst.cnt('public.abc_events') = 0 and tst.cnt('public.clinic_notes') = 0, '12 saat sonra yeniden açmak gerekir');
select public.clinic_child_open((select v::uuid from tst.kv where k = 'linkN'), 'web');

-- 5) dışa aktarma
select public.clinic_access_export((select v::uuid from tst.kv where k = 'linkN'), 'pdf', 'ipad');
select tst.check(tst.kayit('export', 'pdf') = 1, 'dışa aktarma kayda geçti');
select tst.fails($$select public.clinic_access_export((select v::uuid from tst.kv where k = 'linkN'), 'zip')$$, 'geçersiz dışa aktarma türü');

-- 6) aile etkilenmez; açma ve dışa aktarma işlevlerini kullanamaz; ailenin yazdığı uzman kaydı sayılmaz
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(tst.gorunen() = (select v::jsonb from tst.kv where k = 'a1_once'), 'ebeveyn: görünen kayıtlar değişmez');
select tst.fails($$select public.clinic_child_open((select v::uuid from tst.kv where k = 'linkN'), 'iphone')$$, 'ebeveyn dosya açma çağıramaz');
select tst.fails($$select public.clinic_access_export((select v::uuid from tst.kv where k = 'linkN'), 'pdf')$$, 'ebeveyn dışa aktarma çağıramaz');
reset role;
select tst.check(not exists (select 1 from public.clinic_access_log where clinician_id <> '00000000-0000-0000-0000-0000000000d1'), 'yalnız uzman işlemi yazılır');

-- 7) panel: yalnız owner, iki adım ve gerekçeyle; bakışın kendisi de denetim kaydına geçer
set role authenticated;
select tst.fails($$select * from public.admin_clinic_access('aile sordu', '00000000-0000-0000-0000-00000000c001')$$, 'yönetici olmayan bakamaz');
select tst.as_user('00000000-0000-0000-0000-0000000000ad');
select tst.fails($$select * from public.admin_clinic_access('aile sordu', '00000000-0000-0000-0000-00000000c001')$$, 'panel: tek adımla bakılamaz');
select tst.aal('aal2');
select tst.fails($$select * from public.admin_clinic_access('', '00000000-0000-0000-0000-00000000c001')$$, 'panel: gerekçesiz bakılamaz');
select tst.fails($$select * from public.admin_clinic_access('aile sordu')$$, 'panel: çocuk ya da uzman seçilmeli');
select tst.check((select count(*) from public.admin_clinic_access('aile sordu', '00000000-0000-0000-0000-00000000c001')) >= 4, 'panel: çocuğun kaydı görünür');
select tst.check((select count(*) from public.admin_clinic_access('aile sordu', '00000000-0000-0000-0000-00000000c003')) = 0, 'panel: başka çocuğun kaydı karışmaz');
reset role;
select tst.check((select count(*) from public.admin_audit where action = 'clinic_access.view') = 2, 'panel: her bakış denetim kaydında');

-- 8) süre: 5 yıl dolunca silinir, yenisi durur
alter table public.clinic_access_log disable trigger clinic_access_immutable;
update public.clinic_access_log set at = now() - interval '1826 days' where action = 'export';
alter table public.clinic_access_log enable trigger clinic_access_immutable;
select tst.check(public.clinic_access_prune() = 1, 'süresi dolan tek satır silindi');
select tst.check(tst.kayit('open', 'client') >= 1 and tst.kayit('export', 'pdf') = 0, 'yeni kayıtlar durur');
select tst.fails('delete from public.clinic_access_log', 'temizlikten sonra kayıt yine silinemez');

-- 9) çocuk silinince kayıt kimlik numarasıyla kalır
delete from public.children where id = '00000000-0000-0000-0000-00000000c001';
select tst.check((select count(*) from public.clinic_access_log where child_id = '00000000-0000-0000-0000-00000000c001') >= 1, 'çocuk silinince erişim kaydı kalır');
