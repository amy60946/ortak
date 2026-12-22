-- Moyo Mercek kurum paketi (proposed/20261222120000_kurum_mercek_uyelik.sql): clinic_org_plan yalnız ekibin üyesine, paket adı ve bitişle
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.as_user(u uuid, aal text default 'aal1') returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
  perform set_config('request.jwt.claims', json_build_object('aal', aal)::text, false);
end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.fails(sql text, needle text, msg text) returns void language plpgsql as $$
begin
  begin execute sql; exception when others then
    if sqlerrm not ilike '%' || needle || '%' then raise exception 'TEST BAŞARISIZ (yanlış hata): % → %', msg, sqlerrm; end if;
    return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create or replace function tst.u(n integer) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create table tst.kv (k text primary key, v text);
grant usage on schema tst to authenticated, anon;
grant all on tst.kv to authenticated;
grant execute on all functions in schema tst to authenticated, anon;


-- 90 finans, d1 kurumdaki ekibin sahibi, d2 başka klinikte uzman, 1 ebeveyn
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(90), false, 'fin@example.com', '{}'),
  (tst.u(1), false, 'veli@example.com', '{"nickname":"Veli"}'),
  ('00000000-0000-0000-0000-0000000000d1', false, 'd1@example.com', '{"account":"clinician","clinic_name":"Rehberlik","name":"Dr. Ece"}'),
  ('00000000-0000-0000-0000-0000000000d2', false, 'd2@example.com', '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Can"}');
insert into public.admin_users (user_id, role) values (tst.u(90), 'finance');
insert into tst.kv values ('c1', (select clinic_id::text from public.clinicians where id = '00000000-0000-0000-0000-0000000000d1'));

set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.clinic_org_plan() is null, 'kuruma bağlı olmayan ekip boş alır');

select tst.as_user(tst.u(90), 'aal2');
insert into tst.kv values ('o', public.admin_org_save(null, '{"name":"Örnek Merkez","kind":"merkez","clinician_quota":25}', 'görüşme')::text);
select public.admin_org_save((select v::uuid from tst.kv where k='o'), jsonb_build_object('starts_on', current_date - 10, 'ends_on', current_date + 300), 'tarihler');
select public.admin_org_check((select v::uuid from tst.kv where k='o'), 'sozlesme', true, 'imzalandı');
select public.admin_org_check((select v::uuid from tst.kv where k='o'), 'veri', true, 'imzalandı');
select public.admin_org_stage((select v::uuid from tst.kv where k='o'), 'aktif', 'başla');
select public.admin_org_clinic_attach((select v::uuid from tst.kv where k='o'), (select v::uuid from tst.kv where k='c1'), 'kurum_25', 'bağla');

select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.clinic_org_plan() ->> 'plan_id' = 'kurum_25' and (public.clinic_org_plan() ->> 'seat_limit')::int = 25,
                 'üye paketi ve kontenjanı görür');
select tst.check(public.clinic_org_plan() ->> 'org' = 'Örnek Merkez' and public.clinic_org_plan() ->> 'stage' = 'aktif'
                 and (public.clinic_org_plan() ->> 'ends_on')::date = current_date + 300, 'kurum adı, aşama ve sözleşme bitişi');
select tst.check((public.clinic_org_plan() ->> 'access_until')::timestamptz::date >= current_date + 330, 'erişim bitişi geçiş süresiyle');
select tst.check((public.clinician_me() ->> 'seat_limit')::int = 25 and public.clinician_me() ->> 'tier' = 'premium', 'clinician_me 25 kişilik ve ücretli');
select tst.check(public.clinic_org_plan()::text not like '%quota%' and public.clinic_org_plan()::text not like '%fee%'
                 and public.clinic_org_plan()::text not like '%contact%', 'kontenjan, fiyat ve iletişim dönmez');

select tst.check((public.clinic_org_plan() ->> 'active')::boolean and not (public.clinic_org_plan() ->> 'ended')::boolean,
                 'süren anlaşma: etkin, bitmemiş');

-- Aynı klinikte daha geç biten ve daha çok koltuklu başka bir abonelik: billing_recompute onu seçer (clinics.period_end +800 gün),
-- clinic_org_plan yine kurumun kendi satırının tarihini döndürmeli
reset role;
select public.billing_apply('manual', 'baska:1', (select v::uuid from tst.kv where k='c1'), 'kurum_50', 'active',
                            now() + interval '800 days', false);
select tst.check((select period_end from public.clinics where id = (select v::uuid from tst.kv where k='c1')) > now() + interval '700 days',
                 'ön koşul: klinik bitişi öteki abonelikten');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check((public.clinic_org_plan() ->> 'access_until')::timestamptz < now() + interval '400 days',
                 'access_until başka aboneliğin tarihini almaz');
reset role;
select public.billing_apply('manual', 'baska:1', (select v::uuid from tst.kv where k='c1'), 'kurum_50', 'expired',
                            now() - interval '1 day', false);
set role authenticated;

select tst.as_user('00000000-0000-0000-0000-0000000000d2');
select tst.check(public.clinic_org_plan() is null, 'başka klinikteki uzman görmez');
-- başka kliniğin kimliğini x-clinic-id başlığıyla seçmek işe yaramaz (üye değil)
select set_config('request.headers', json_build_object('x-clinic-id', (select v from tst.kv where k='c1'))::text, false);
select tst.check(public.clinic_org_plan() is null, 'üyesi olmadığı kliniği başlıkla seçen uzman görmez');
select set_config('request.headers', '', false);
select tst.as_user(tst.u(1));
select tst.check(public.clinic_org_plan() is null, 'ebeveyn görmez');
set role anon;
select tst.fails('select public.clinic_org_plan()', 'permission denied', 'anon çağıramaz');
set role authenticated;

select tst.as_user(tst.u(90), 'aal2');
select public.admin_org_stage((select v::uuid from tst.kv where k='o'), 'bitti', 'erken bitiş');
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.clinic_org_plan() ->> 'stage' = 'bitti'
                 and (public.clinic_org_plan() ->> 'access_until')::timestamptz between now() + interval '29 days' and now() + interval '32 days',
                 'bitişte aşama ve 30 günlük geçiş görünür');
select tst.check((public.clinic_org_plan() ->> 'ended')::boolean and (public.clinic_org_plan() ->> 'active')::boolean,
                 'geçiş döneminde: bitti, erişim sürüyor');
reset role;
