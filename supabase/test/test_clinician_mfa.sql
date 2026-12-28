-- Mercek girişinde ikinci adım (proposed/20261228150000_clinician_mfa.sql)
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

-- 1) bayrak kapalı: tek adımla her şey bugünkü gibi
select tst.check((public.clinician_mfa_state() ->> 'required')::boolean = false and (public.clinician_mfa_state() ->> 'ok')::boolean, 'bayrak kapalı: ikinci adım istenmez');
select tst.check((select count(*) from public.clinic_clients()) = 2, 'bayrak kapalı: iki danışan görünür');
select tst.check(tst.cnt('public.abc_events') = 2 and tst.cnt('public.clinic_notes') = 1, 'bayrak kapalı: kayıtlar okunur');
insert into tst.kv select 'd1_once', tst.gorunen()::text;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'a1_once', tst.gorunen()::text;

-- 2) yalnız d1'e açılır (deneme): başkası etkilenmez
reset role;
insert into public.user_flags (user_id, key, enabled, reason) values ('00000000-0000-0000-0000-0000000000d1', 'clinician_mfa', true, 'deneme');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check((public.clinician_mfa_state() ->> 'required')::boolean and not (public.clinician_mfa_state() ->> 'ok')::boolean, 'tek uzmana açık: ikinci adım istenir');

-- 3) herkese açık, d1 tek adımlı: hiçbir klinik ve danışan kaydı yok
reset role;
delete from public.user_flags where key = 'clinician_mfa';
update public.feature_flags set enabled = true where key = 'clinician_mfa';
set role authenticated;
select tst.check(public.my_clinic_id() is null and not public.clinician_access(), 'tek adım: klinik kapısı kapalı');
select tst.check((select count(*) from public.clinic_clients()) = 0, 'tek adım: danışan listesi boş');
select tst.check((select count(*) from public.clinic_invites_list()) = 0, 'tek adım: davet listesi (aile adı, e-posta) boş');
select tst.check((select count(*) from public.clinic_attention_summary()) = 0, 'tek adım: özet boş');
select tst.check(not public.clinic_sees_child_any('00000000-0000-0000-0000-00000000c001'), 'tek adım: ses dosyası kapısı kapalı');
select tst.fails(format('insert into public.clinic_notes (clinic_id, link_id, author_id, body) values (%L, %L, auth.uid(), %L)',
  (select v from tst.kv where k = 'clinic'), (select v from tst.kv where k = 'linkN'), 'x'), 'tek adım: not yazılamaz');
insert into tst.kv select 'd1_sonra', tst.gorunen()::text;
do $$ declare k text; begin
  -- yalnız kişinin kendi hesap satırları ve herkese açık içerik kalabilir; danışan, davet, takvim ve klinik kayıtları kalamaz
  for k in select jsonb_object_keys((select v::jsonb from tst.kv where tst.kv.k = 'd1_sonra')) loop
    raise notice 'tek adımda görünen tablo: %', k;
    if k ~ '^(clinic_|care_|goal_|abc_|behavior_|completion|children|task|parent_|families|profiles|intake|messages|child_)' and k not in ('clinic_members', 'task_templates') then   -- kendi üyelik satırı; herkese açık görev şablonları
      raise exception 'TEST BAŞARISIZ: tek adımla görünen tablo %', k;
    end if;
  end loop;
end $$;
select tst.check(tst.cnt('public.clinic_calendar_feeds') = 0, 'tek adım: takvim aboneliği belirteci okunmaz');
select tst.check(tst.cnt($$public.notifications where app = 'clinic'$$) = 0, 'tek adım: Mercek bildirimleri okunmaz');

-- 4) kişiye özel "kapalı" kaydı kapıyı açmaz
reset role;
insert into public.user_flags (user_id, key, enabled, reason) values ('00000000-0000-0000-0000-0000000000d1', 'clinician_mfa', false, 'deneme');
set role authenticated;
select tst.check(public.my_clinic_id() is null, 'herkese açıkken kişiye özel kapatma işe yaramaz');
reset role;
delete from public.user_flags where key = 'clinician_mfa';

-- 5) ikinci adım geçilince her şey geri gelir
set role authenticated;
select tst.fails('select public.clinician_mfa_recovery_create()', 'kurtarma kodu ikinci adımdan önce üretilemez');
select tst.aal('aal2');
select tst.check(tst.gorunen() = (select v::jsonb from tst.kv where k = 'd1_once'), 'iki adım: görünen kayıtlar bayrak öncesiyle aynı');
insert into tst.kv select 'kodlar', array_to_string(public.clinician_mfa_recovery_create(), ',');
select tst.check((select count(distinct x) = 8 and bool_and(x ~ '^[A-HJ-NP-Z2-9]{5}-[A-HJ-NP-Z2-9]{5}$') from unnest(string_to_array((select v from tst.kv where k = 'kodlar'), ',')) x), 'sekiz ayrı kurtarma kodu');
select tst.check((public.clinician_mfa_state() ->> 'recovery_left')::integer = 8, 'kalan kod sayısı 8');
select tst.fails('select * from public.clinician_mfa_recovery', 'kod özetleri istemciye kapalı');
select tst.fails('select * from public.clinician_mfa_review', 'inceleme izni istemciye kapalı');

-- 6) ebeveyn etkilenmez, uzman işlevlerini kullanamaz
select tst.aal('aal1');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(tst.gorunen() = (select v::jsonb from tst.kv where k = 'a1_once'), 'ebeveyn: görünen kayıtlar değişmez');
select tst.check(not (public.clinician_mfa_state() ->> 'required')::boolean, 'ebeveyn: ikinci adım istenmez');
select tst.fails($$select public.clinician_mfa_recover('AAAAA-AAAAA')$$, 'ebeveyn kurtarma işlevini kullanamaz');
select tst.fails($$select public.admin_clinician_mfa_reset('00000000-0000-0000-0000-0000000000d1', 'deneme')$$, 'yönetici olmayan sıfırlayamaz');
select tst.fails($$select public.clinician_mfa_review_set('ece@test.local', 'anne@test.local')$$, 'inceleme izni istemciden verilemez');

-- 7) kurtarma: yanlış kod reddedilir, doğru kod doğrulamayı ve oturumları siler, kod ikinci kez geçmez
reset role;
insert into auth.mfa_factors (user_id) values ('00000000-0000-0000-0000-0000000000d1'), ('00000000-0000-0000-0000-0000000000ad');
insert into auth.sessions (user_id) values ('00000000-0000-0000-0000-0000000000d1'), ('00000000-0000-0000-0000-0000000000a1');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.rejects($$select public.clinician_mfa_recover('AAAAA-AAAAA')$$, 'yanlış kurtarma kodu');
select tst.check((public.clinician_mfa_recover(lower(split_part((select v from tst.kv where k = 'kodlar'), ',', 1))) ->> 'ok')::boolean, 'doğru kod küçük harfle de geçer');
select tst.rejects(format('select public.clinician_mfa_recover(%L)', split_part((select v from tst.kv where k = 'kodlar'), ',', 1)), 'aynı kod ikinci kez');
select tst.check(public.my_clinic_id() is null, 'kurtarma tek başına kayıtları açmaz');
reset role;
select tst.check((select count(*) from auth.mfa_factors where user_id = '00000000-0000-0000-0000-0000000000d1') = 0
             and (select count(*) from auth.sessions where user_id = '00000000-0000-0000-0000-0000000000d1') = 0, 'eski doğrulama ve oturumlar silindi');
select tst.check((select count(*) from auth.sessions) = 1 and (select count(*) from auth.mfa_factors) = 1, 'başkasının oturumu ve doğrulaması durur');

-- 8) çok denemede kilit
set role authenticated;
do $$ begin for i in 1..12 loop perform public.clinician_mfa_recover('BBBBB-BBBB' || i); end loop; end $$;
select tst.check(public.clinician_mfa_recover('BBBBB-BBBBB') ->> 'error' = 'too_many_attempts', 'art arda yanlış kodda bekletilir');

-- 9) panel sıfırlaması: gerekçe ve iki adım ister, denetim kaydına yazılır
reset role;
insert into auth.mfa_factors (user_id) values ('00000000-0000-0000-0000-0000000000d1');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000ad');
select tst.fails($$select public.admin_clinician_mfa_reset('00000000-0000-0000-0000-0000000000d1', 'kimlik doğrulandı')$$, 'panel: tek adımla sıfırlanamaz');
select tst.aal('aal2');
select tst.fails($$select public.admin_clinician_mfa_reset('00000000-0000-0000-0000-0000000000d1', '')$$, 'panel: gerekçesiz sıfırlanamaz');
select tst.fails($$select public.admin_clinician_mfa_reset('00000000-0000-0000-0000-0000000000a1', 'kimlik doğrulandı')$$, 'panel: uzman olmayan hesap reddedilir');
select public.admin_clinician_mfa_reset('00000000-0000-0000-0000-0000000000d1', 'kimlik doğrulandı');
reset role;
select tst.check((select count(*) from auth.mfa_factors where user_id = '00000000-0000-0000-0000-0000000000d1') = 0
             and exists (select 1 from public.admin_audit where action = 'clinician.mfa_reset' and target_id = '00000000-0000-0000-0000-0000000000d1'), 'panel: sıfırlandı ve kayda geçti');

-- 10) mağaza inceleme hesabı: ikinci adımsız yalnız deneme ailesi (Nazlı), öteki danışan (Can) görünmez; süre dolunca kapanır
select tst.fails($$select public.clinician_mfa_review_set('ece@test.local', 'anne@test.local', 61)$$, 'süre en çok 60 gün');
select tst.fails($$select public.clinician_mfa_review_set('yok@test.local', 'anne@test.local')$$, 'olmayan uzman reddedilir');
select public.clinician_mfa_review_set('ece@test.local', 'anne@test.local', 30);
set role authenticated;
select tst.aal('aal1');
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check((public.clinician_mfa_state() ->> 'ok')::boolean, 'inceleme hesabı: ikinci adım sorulmaz');
select tst.check((select array_agg(child_name) from public.clinic_clients()) = array['Nazlı'], 'inceleme hesabı: yalnız deneme ailesinin çocuğu');
select tst.check(tst.cnt('public.abc_events') = 1 and tst.cnt('public.children') = 1, 'inceleme hesabı: öteki ailenin kaydı görünmez');
reset role;
update public.clinician_mfa_review set until = now() - interval '1 minute';
set role authenticated;
select tst.check(public.my_clinic_id() is null, 'inceleme izni süresi dolunca kapanır');
reset role;
select tst.check(public.clinician_mfa_review_off('ece@test.local'), 'inceleme izni kaldırılır');

-- 11) çocuk cihazı ve silme: uzman hesabı silinince kodlar da gider
insert into public.clinician_mfa_recovery (clinician_id, code_hash) values ('00000000-0000-0000-0000-0000000000d1', 'x');
-- doğrulaması olan uzman ikinci adımsız silemez; klinik ve kayıtlar yerinde kalır
insert into auth.mfa_factors (user_id) select '00000000-0000-0000-0000-0000000000d1' where not exists (select 1 from auth.mfa_factors where user_id = '00000000-0000-0000-0000-0000000000d1');
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.aal('aal1');
select tst.fails($$select public.account_delete_of('00000000-0000-0000-0000-0000000000d1')$$, 'ikinci adımsız hesap silinmez');
select tst.fails($$delete from auth.users where id = '00000000-0000-0000-0000-0000000000d1'$$, 'kliniği başkasıyla paylaşan uzmanın yolu da kapalı');
select tst.check(exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000d1')
  and exists (select 1 from public.clinicians where id = '00000000-0000-0000-0000-0000000000d1') and (select count(*) from public.clinic_links) > 0, 'reddedilince hiçbir şey silinmez');
update auth.mfa_factors set status = 'unverified' where user_id = '00000000-0000-0000-0000-0000000000d1';
begin;
select public.account_delete_of('00000000-0000-0000-0000-0000000000d1');
select tst.check(not exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000d1'), 'yarım kurulum silmeyi engellemez');
rollback;
update auth.mfa_factors set status = 'verified' where user_id = '00000000-0000-0000-0000-0000000000d1';
select tst.aal('aal2');
select public.account_delete_of('00000000-0000-0000-0000-0000000000d1');
select tst.check((select count(*) from public.clinician_mfa_recovery) = 0, 'hesap silinince kurtarma kodları silinir');
