-- Güvenlik sıkılaştırma (20261021120000_security_hardening.sql).
\set ON_ERROR_STOP on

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
grant execute on all functions in schema tst to authenticated;
grant usage on schema tst to anon;
grant execute on all functions in schema tst to anon;

insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000e1', false, '{"nickname":"Yabancı"}'),
  ('00000000-0000-0000-0000-0000000000d1', false, '{"account":"clinician","clinic_name":"Mavi Klinik","name":"Dr. Ece"}');
insert into tst.kv select 'fid', family_id::text from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
insert into public.family_subscriptions (family_id, plan) values ((select v::uuid from tst.kv where k = 'fid'), 'premium');

-- girişsiz (anon) hiçbir uygulama fonksiyonunu çağıramaz
reset role;
select tst.check(not exists (
  select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and has_function_privilege('anon', p.oid, 'execute')
     and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')), 'anon hiçbir public fonksiyonu çalıştıramaz');
select tst.check(has_function_privilege('authenticated', 'public.join_family(text)', 'execute'), 'giriş yapan join_family çağırabilir');
select tst.check(has_function_privilege('authenticated', 'public.clinic_create_invite(text, text, text, text, text, text)', 'execute'), 'giriş yapan uzman davet üretebilir');
select tst.check(has_function_privilege('authenticated', 'public.register_push_token(text, text, text)', 'execute'), 'push kaydı çalışır');
select tst.check(not has_function_privilege('authenticated', 'public.notify(uuid, text, text, text, text, jsonb, uuid, uuid)', 'execute'), 'iç fonksiyon kapalı kalır');
select tst.check(not exists (select 1 from information_schema.role_table_grants where grantee in ('anon', 'authenticated') and table_schema = 'public' and privilege_type = 'TRUNCATE'), 'TRUNCATE yetkisi yok');
-- istemcinin yazabildiği her tabloda bütün tarih / zaman sütunları sonsuz değer denetiminde (yeni tablo ekleyen göç sonunda
-- public.finite_time_guard_attach() çağırır; migrations/20261121100000_security_audit_fixes.sql)
select tst.check(not exists (
  select 1 from pg_class c join pg_namespace s on s.oid = c.relnamespace
   where s.nspname = 'public' and c.relkind in ('r', 'p') and not c.relispartition
     and (has_table_privilege('authenticated', c.oid, 'INSERT') or has_table_privilege('authenticated', c.oid, 'UPDATE')
          or has_any_column_privilege('authenticated', c.oid, 'INSERT') or has_any_column_privilege('authenticated', c.oid, 'UPDATE'))
     and exists (select 1 from pg_attribute a join pg_type ty on ty.oid = a.atttypid
                  where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
                    and coalesce(nullif(ty.typbasetype, 0), ty.oid) in ('timestamptz'::regtype, 'timestamp'::regtype, 'date'::regtype)
                    and not exists (select 1 from pg_trigger t where t.tgrelid = c.oid and t.tgname = 'finite_time_guard' and t.tgenabled <> 'D'
                                      and a.attname::text = any (string_to_array(encode(t.tgargs, 'escape'), '\000'))))),
  'istemcinin yazabildiği her tarih sütunu finite_time_guard denetiminde');

set role anon;
select tst.rejects($$select public.clinic_invite_preview('ABCDEF')$$, 'anon kod önizleyemez');
select tst.fails($$select public.family_premium()$$, 'anon premium soramaz');
reset role;

-- family_premium: kendi ailesi evet, başka aile hayır
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(public.family_premium(), 'kendi ailesi premium');
select tst.as_user('00000000-0000-0000-0000-0000000000e1');
select tst.check(not public.family_premium((select v::uuid from tst.kv where k = 'fid')), 'başka ailenin durumu sızmaz');
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(not public.family_premium((select v::uuid from tst.kv where k = 'fid')), 'bağlantısız uzman soramaz');

reset role;
-- anon rolünün hiçbir public tabloda (görünüm dahil) ve dizide yetkisi yok (migrations/20261121100000_security_audit_fixes.sql)
select tst.check(not exists (select 1 from information_schema.role_table_grants where grantee = 'anon' and table_schema = 'public'),
  'anon hiçbir public tabloda yetkili değil: ' || coalesce((select string_agg(distinct table_name, ', ') from information_schema.role_table_grants
                                                            where grantee = 'anon' and table_schema = 'public'), ''));
select tst.check(not exists (select 1 from pg_sequences q where q.schemaname = 'public'
                               and has_sequence_privilege('anon', format('%I.%I', q.schemaname, q.sequencename), 'usage,select,update')),
  'anon hiçbir public diziye yetkili değil');
-- ISO/IEC 27001 A.8.3 / A.8.26 (güvenlik incelemesi 10 Aralık 2026): her public tabloda satır düzeyi güvenlik açık,
-- tanımlayıcı haklarıyla çalışan (security definer) her işlevde search_path sabit, istemciye açık görünüm RLS'yi aşmaz
select tst.check(not exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
                               where n.nspname = 'public' and c.relkind in ('r', 'p') and not c.relrowsecurity),
  'her public tabloda RLS açık: ' || coalesce((select string_agg(c.relname, ', ') from pg_class c join pg_namespace n on n.oid = c.relnamespace
                                               where n.nspname = 'public' and c.relkind in ('r', 'p') and not c.relrowsecurity), ''));
select tst.check(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                               where n.nspname = 'public' and p.prosecdef
                                 and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) cfg where cfg like 'search_path=%')
                                 and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')),
  'security definer işlevlerde search_path sabit: ' || coalesce((select string_agg(p.proname, ', ') from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                                               where n.nspname = 'public' and p.prosecdef
                                                 and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) cfg where cfg like 'search_path=%')), ''));
select tst.check(not exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
                               where n.nspname = 'public' and c.relkind = 'v'
                                 and (has_table_privilege('anon', c.oid, 'select') or has_table_privilege('authenticated', c.oid, 'select'))
                                 and not coalesce('security_invoker=true' = any(c.reloptions) or 'security_invoker=on' = any(c.reloptions), false)),
  'istemciye açık görünümler security_invoker: ' || coalesce((select string_agg(c.relname, ', ') from pg_class c join pg_namespace n on n.oid = c.relnamespace
                                               where n.nspname = 'public' and c.relkind = 'v'
                                                 and (has_table_privilege('anon', c.oid, 'select') or has_table_privilege('authenticated', c.oid, 'select'))
                                                 and not coalesce('security_invoker=true' = any(c.reloptions) or 'security_invoker=on' = any(c.reloptions), false)), ''));
select 'TÜM GÜVENLİK TESTLERİ GEÇTİ' as sonuc;
