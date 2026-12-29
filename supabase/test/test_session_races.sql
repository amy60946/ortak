-- Aynı anda gelen iki istek (migrations/20261227220000_session_races.sql): bu dosya kilitlerin alındığını denetler ve
-- es_zamanli.sh'in iki ayrı bağlantıyla kullanacağı veriyi bırakır (boş saat, tek ödüllük Güneş Taşı, bekleyen teklif).
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false), set_config('request.jwt.claims', '{"aal":"aal2"}', false);
end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.u(n integer) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create table if not exists tst.kv (k text primary key, v text);
grant usage on schema tst to anon, authenticated;
grant all on tst.kv to authenticated;
grant execute on all functions in schema tst to anon, authenticated;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(1), false, 'uzman@example.com', '{"account":"clinician","clinic_name":"Mavi","name":"Uzman"}'),
  (tst.u(2), false, 'anne2@example.com', '{"nickname":"Anne"}'), (tst.u(3), false, 'anne3@example.com', '{"nickname":"Anne"}');
insert into public.children (id, family_id, name, avatar) select tst.u(10 + n), p.family_id, 'Çocuk', 'bear' from generate_series(2, 3) n join public.profiles p on p.id = tst.u(n);
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, label, consent_by)
  select tst.u(20 + n), m.clinic_id, tst.u(1), p.family_id, tst.u(10 + n), '', tst.u(n) from generate_series(2, 3) n join public.profiles p on p.id = tst.u(n) cross join (select clinic_id from public.clinicians where id = tst.u(1)) m;
select tst.as_user(tst.u(1)); set role authenticated;
select public.clinic_session_settings_save('{"booking_enabled":true,"booking_notice_hours":24,"slot_minutes":45}');
insert into public.clinic_availability (clinic_id, clinician_id, weekday, start_time, end_time, bookable) select public.my_clinic_id(), auth.uid(), d, '09:00', '12:00', true from generate_series(1, 7) d;

-- 1. Randevu alınırken kliniğin saat kilidi tutulur; aynı saat ikinci kez verilmez
select tst.as_user(tst.u(2));
insert into tst.kv select 'slot', public.family_booking_slots(tst.u(22)) -> 0 ->> 'starts_at';
insert into tst.kv select 'slot2', public.family_booking_slots(tst.u(22)) -> 7 ->> 'starts_at';
select tst.check((select count(v) from tst.kv where k in ('slot', 'slot2')) = 2, 'boş saat var');
do $$
declare s timestamptz := (select v::timestamptz from tst.kv where k = 'slot'); v uuid;
begin
  begin
    v := public.family_book_slot(tst.u(22), s);
    perform tst.check(exists (select 1 from pg_locks where locktype = 'advisory' and pid = pg_backend_pid() and granted), 'randevu alınırken saat kilidi tutulur');
    perform tst.as_user(tst.u(3));
    begin v := public.family_book_slot(tst.u(23), s); v := null; exception when others then perform tst.check(sqlerrm = 'slot_not_available', 'aynı saat ikinci aileye verilmez'); end;
    perform tst.check(v is not null, 'ikinci randevu yazılmadı');
    raise exception 'geri al';
  exception when others then if sqlerrm <> 'geri al' then raise; end if; end;
end $$;
reset role;
select tst.check(not exists (select 1 from public.clinic_sessions), 'es_zamanli.sh için saat boş kaldı');

-- 2. Seansın durumunu değiştiren her işlev satırı kilitleyerek okur
select tst.check(bool_and(pg_get_functiondef(p.oid) ~ 'for update'), 'seans işlevleri satırı kilitler: ' || string_agg(proname, ', '))
  from pg_proc p where pronamespace = 'public'::regnamespace and proname in ('family_offer_respond', 'family_session_cancel', 'family_session_respond', 'family_session_change_request', 'clinic_session_set_status', 'clinic_session_update', 'clinic_session_delete', 'clinic_session_request_answer');

-- 3. es_zamanli.sh verisi: tek ödüle yetecek Güneş Taşı ve yanıt bekleyen boş saat teklifi
insert into public.sun_stone_ledger (family_id, child_id, amount, reason, ref) select family_id, id, 10 - public.stone_balance(id), 'goal', 'es-zamanli' from public.children where id = tst.u(12);
insert into public.rewards (id, family_id, title, cost) select tst.u(30), family_id, 'Park', 7 from public.children where id = tst.u(12);
insert into public.clinic_sessions (id, clinic_id, clinician_id, link_id, starts_at, duration_min, status, visible_to_family, offer_expires_at, created_by)
  select tst.u(40), clinic_id, tst.u(1), id, now() + interval '9 days', 45, 'offered', true, now() + interval '1 day', tst.u(1) from public.clinic_links where id = tst.u(22);
select tst.check(public.stone_balance(tst.u(12)) = 10, 'tek ödüllük Güneş Taşı');
-- aynı ailedeki iki ebeveyn (4 ve 5), geçecekleri iki aile (6 ve 7), hesabını silecek iki ebeveyn (8 ve 9)
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) select tst.u(n), false, 'veli' || n || '@example.com', '{"nickname":"Veli"}' from generate_series(4, 9) n;
update public.profiles p set family_id = q.family_id from public.profiles q where (p.id, q.id) in ((tst.u(5), tst.u(4)), (tst.u(9), tst.u(8)));
insert into public.children (id, family_id, name, avatar) select tst.u(10 + n), family_id, 'Çocuk', 'bear' from public.profiles, (values (4), (8)) v(n) where id = tst.u(n);
insert into public.invite_codes (code, family_id, kind, created_by, expires_at) select v.k, p.family_id, 'parent', p.id, now() + interval '1 hour' from (values ('AAAAA6', 6), ('AAAAA7', 7)) v(k, n) join public.profiles p on p.id = tst.u(v.n);
-- ailenin kaydettiği iki davranış ve yanıt bekleyen randevu değişikliği isteği
insert into public.clinic_target_behaviors (id, clinic_id, link_id, title, parent_logging, log_type, log_types, created_by)
  select tst.u(x), clinic_id, id, 'Davranış ' || x, true, 'frequency', array['frequency'], tst.u(1) from public.clinic_links, (values (60), (61)) v(x) where id = tst.u(22);
insert into public.clinic_sessions (id, clinic_id, clinician_id, link_id, starts_at, duration_min, status, visible_to_family, created_by)
  select tst.u(41), clinic_id, tst.u(1), id, now() + interval '12 days', 45, 'planned', true, tst.u(1) from public.clinic_links where id = tst.u(23);
insert into public.clinic_session_requests (id, session_id, clinic_id, family_id, options, status, expires_at, created_by)
  select tst.u(42), tst.u(41), clinic_id, family_id, '[]', 'pending', now() + interval '1 day', tst.u(3) from public.clinic_links where id = tst.u(23);
select 'SEANS YARIŞ TESTLERİ GEÇTİ' as sonuc;
