-- Destek önerilerini kapatma (supabase/proposed/20261226160000_support_suggestions_optout.sql). run.sh çalıştırır.
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
  perform set_config('request.jwt.claims', '{"aal":"aal1"}', false);
end $$;
create or replace function tst.as_mfa(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
  perform set_config('request.jwt.claims', '{"aal":"aal2"}', false);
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
grant usage on schema tst to anon, authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;


-- beklenen hata metniyle: yanlış nedenle düşen test geçmiş sayılmasın
create or replace function tst.fails_with(sql text, part text, msg text) returns void language plpgsql as $$
begin
  begin execute sql;
  exception when others then
    if position(part in sqlerrm) = 0 then raise exception 'TEST BAŞARISIZ (başka hata): % → %', msg, sqlerrm; end if;
    raise notice 'ok (beklenen hata): % → %', msg, sqlerrm;
    return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create or replace function tst.u(n integer) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create or replace function tst.fam(n integer) returns uuid language sql security definer as $$ select family_id from public.profiles where id = tst.u(n) $$;
create or replace function tst.d() returns date language sql stable as $$ select (now() at time zone 'Europe/Istanbul')::date $$;
grant execute on all functions in schema tst to anon, authenticated, service_role;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(1), false, 'veli1@example.com', '{"nickname":"Veli Bir"}'), (tst.u(2), false, 'veli2@example.com', '{"nickname":"Veli İki"}'),
  (tst.u(3), false, 'veli3@example.com', '{"nickname":"Veli Üç"}'), (tst.u(90), false, 'sahip@example.com', '{"nickname":"Sahip"}'), (tst.u(91), false, 'destek@example.com', '{"nickname":"Destek"}');
insert into public.admin_users (user_id, role) values (tst.u(90), 'owner'), (tst.u(91), 'support') on conflict do nothing;
-- Veli Üç, Veli Bir'in ailesinde ikinci ebeveyn
set session_replication_role = replica;   -- yalnız test verisi
update public.profiles set family_id = tst.fam(1) where id = tst.u(3);
insert into public.children (id, family_id, name, avatar) values (tst.u(101), tst.fam(1), 'Ada', '🦊'), (tst.u(102), tst.fam(2), 'Efe', '🦊');
set session_replication_role = origin;

set role authenticated;
select tst.as_user(tst.u(1));
select tst.check(public.support_suggestions() = '{"available": false, "on": true, "other_off": false}', 'metin yayımlanmadan ayar görünmez');
select tst.fails($$select * from public.support_suggestion_optouts$$, 'tablo istemciye kapalı');
reset role;
update public.app_config set value = value || '{"legal_ready": true}' where key = 'panel_access';
update public.app_config set value = '{"children": {"legal": true, "on": true, "version": "cocuk-analiz-v1"}}' where key = 'panel_options';
insert into public.child_analysis_consents (user_id, child_id, granted, text_version) values
  (tst.u(1), tst.u(101), true, 'cocuk-analiz-v1'), (tst.u(3), tst.u(101), true, 'cocuk-analiz-v1'), (tst.u(2), tst.u(102), true, 'cocuk-analiz-v1');
select tst.check((select count(*) from public.child_analysis_children()) = 2, 'kapatan yokken iki çocuk da okunur');

set role authenticated;
select tst.as_user(tst.u(1));
select tst.check(public.support_suggestions_set(false, 'ios') = '{"available": true, "on": false, "other_off": false}', 'ebeveyn kapatır');
select tst.check(public.support_suggestions_set(false, 'ios') ->> 'on' = 'false', 'ikinci kez kapatmak hata vermez');
select tst.as_user(tst.u(3));
select tst.check(public.support_suggestions() = '{"available": true, "on": true, "other_off": true}', 'öteki ebeveyn kapatıldığını görür');
select tst.check(public.support_suggestions_set(true) ->> 'other_off' = 'true', 'öteki ebeveyn onun yerine açamaz');
select tst.as_user(tst.u(2));
select tst.check(public.support_suggestions() = '{"available": true, "on": true, "other_off": false}', 'başka aile etkilenmez');
reset role;
select tst.check((select array_agg(child_id) from public.child_analysis_children()) = array[tst.u(102)], 'bir ebeveyn kapatınca ailenin çocuğu okunmaz');
select tst.check(public.data_export_of(tst.u(1)) ->> 'destek_onerileri_kapali' is not null, 'KVKK dökümünde kapatma kaydı');
update public.app_config set value = '{"children": {"legal": false, "on": false, "version": null}}' where key = 'panel_options';
set role authenticated;
select tst.as_user(tst.u(1));
select tst.check(public.support_suggestions() ->> 'on' = 'false', 'metin kapansa da kapatma durur');
select tst.check(public.support_suggestions_set(true) ->> 'on' = 'true', 'ebeveyn yeniden açar');
reset role;
update public.app_config set value = value || '{"legal_ready": true}' where key = 'panel_access';
update public.app_config set value = '{"children": {"legal": true, "on": true, "version": "cocuk-analiz-v1"}}' where key = 'panel_options';
select tst.check((select count(*) from public.child_analysis_children()) = 2, 'yeniden açılınca okunur');
set role authenticated;
select set_config('request.jwt.claim.sub', '', false), set_config('request.jwt.claims', '{}', false);
select tst.fails($$select public.support_suggestions()$$, 'oturumsuz okunamaz');
select tst.fails($$select public.support_suggestions_set(false)$$, 'oturumsuz yazılamaz');
reset role;
