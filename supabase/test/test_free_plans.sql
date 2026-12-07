-- Ücret kuralları: Moyo Mercek ücretsiz plan (3 aile), deneme yok; Moyo Ebeveyn davet ödülü kapalı
-- (migrations/20261201120000_free_plans.sql, uygulandı 7 Aralık 2026).
\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.fails(sql text, msg text, code text default null) returns void language plpgsql as $$
begin
  begin
    execute sql;
  exception when others then
    if code is not null and sqlerrm <> code then raise exception 'TEST BAŞARISIZ (% bekleniyordu, gelen %): %', code, sqlerrm, msg; end if;
    raise notice 'ok (beklenen hata): % → %', msg, sqlerrm;
    return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create table if not exists tst.kv (k text primary key, v text);
grant usage on schema tst to anon, authenticated, service_role;
grant all on tst.kv to authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;
-- kliniğe n. aileyi bağla (aile ve çocuğu kurar)
create or replace function tst.link(n int) returns uuid language plpgsql as $$
declare u uuid := ('00000000-0000-0000-0000-0000000000' || lpad(to_hex(160 + n), 2, '0'))::uuid; c uuid := gen_random_uuid(); l uuid;
begin
  insert into auth.users (id, is_anonymous, raw_user_meta_data) values (u, false, jsonb_build_object('nickname', 'Ebeveyn ' || n))
    on conflict (id) do nothing;
  insert into public.children (id, family_id, name, avatar) values (c, (select family_id from public.profiles where id = u), 'Çocuk ' || n, 'kedi');
  insert into public.clinic_links (clinic_id, clinician_id, family_id, child_id, consent_by, created_at)
    select m.clinic_id, m.id, (select family_id from public.profiles where id = u), c, u, now() - make_interval(mins => 100 - n)
      from public.clinicians m where m.id = '00000000-0000-0000-0000-0000000000d1'
    returning id into l;
  return l;
end $$;

insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', false, '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}');

-- ---------------------------------------------------------------------
-- 1. Yeni klinik ücretsiz planda, deneme yok
-- ---------------------------------------------------------------------
select tst.check((select plan from public.clinics c join public.clinicians m on m.clinic_id = c.id
                   where m.id = '00000000-0000-0000-0000-0000000000d1') = 'free', '1: yeni klinik free planda');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check((public.clinician_me() ->> 'access')::boolean and public.clinician_me() ->> 'status' = 'free'
                 and public.clinician_me() ->> 'tier' = 'free' and (public.clinician_me() ->> 'family_limit')::int = 3,
  '1: panel açık, durum ücretsiz, sınır 3 aile');
select tst.check((public.clinician_workspaces() -> 0 ->> 'access')::boolean and public.clinician_workspaces() -> 0 ->> 'tier' = 'free',
  '1: hesap seçicide erişim açık');
reset role;

-- ---------------------------------------------------------------------
-- 2. 3 aile: aynı ailenin ikinci çocuğu sayılmaz; 4. aile için davet açılmaz
-- ---------------------------------------------------------------------
insert into tst.kv select 'l' || g, tst.link(g)::text from generate_series(1, 2) g;
-- 1. ailenin ikinci çocuğu
insert into public.children (id, family_id, name, avatar)
  values ('00000000-0000-0000-0000-00000000c0b2', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'), 'Kardeş', 'kedi');
insert into public.clinic_links (clinic_id, clinician_id, family_id, child_id, consent_by)
  select m.clinic_id, m.id, (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'),
         '00000000-0000-0000-0000-00000000c0b2', '00000000-0000-0000-0000-0000000000a1'
    from public.clinicians m where m.id = '00000000-0000-0000-0000-0000000000d1';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check((public.clinic_plan_status() ->> 'family_count')::int = 2, '2: iki çocuklu aile tek aile sayılır');
select tst.check(public.clinic_create_invite('family', '') is not null, '2: 2 aileyle davet açılır');
reset role;
insert into tst.kv values ('l3', tst.link(3)::text);
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(not (public.clinic_plan_status() ->> 'can_invite')::boolean, '2: 3 aileyle can_invite kapalı');
select tst.fails($$select public.clinic_create_invite('family', '')$$, '2: 4. aile için davet açılmaz', 'family_limit');
select tst.check(public.clinic_create_invite('clinician', '') is not null, '2: ekip daveti sınırdan etkilenmez');
reset role;

-- ---------------------------------------------------------------------
-- 3. 4. aile yine de bağlanırsa (bekleyen davet, ailenin kodu) kilitli
-- ---------------------------------------------------------------------
insert into tst.kv values ('l4', tst.link(4)::text);
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.clinic_link_visible((select v::uuid from tst.kv where k = 'l1'))
                 and public.clinic_link_visible((select v::uuid from tst.kv where k = 'l3')), '3: ilk 3 aile açık');
select tst.check(not public.clinic_link_visible((select v::uuid from tst.kv where k = 'l4')), '3: 4. aile kilitli');
select tst.check(json_array_length(public.clinic_plan_status() -> 'locked') = 1
                 and public.clinic_plan_status() -> 'locked' -> 0 ->> 'child' = 'Çocuk 4', '3: kilitli satır adıyla listede');
select tst.check((public.clinician_me() ->> 'locked_count')::int = 1, '3: clinician_me kilitli sayısı');
select tst.check((select count(*) from public.clinic_links where id = (select v::uuid from tst.kv where k = 'l4')) = 0,
  '3: kilitli bağlantı tablodan okunmaz');
reset role;
select tst.check((select count(*) from public.clinic_link_recipients((select v::uuid from tst.kv where k = 'l4'))) = 0
                 and (select count(*) from public.clinic_link_recipients((select v::uuid from tst.kv where k = 'l1'))) = 1,
  '3: kilitli aileden uzmana bildirim gitmez');
select tst.check(public.clinic_billing_state((select clinic_id from public.clinicians where id = '00000000-0000-0000-0000-0000000000d1')) = 'free',
  '3: yönetim durumu free');

-- ---------------------------------------------------------------------
-- 4. Ücretli paket: hepsi açık; paket bitince ilk 3 açık, veri silinmez
-- ---------------------------------------------------------------------
update public.clinics set plan = 'solo', period_end = now() + interval '30 days'
 where id = (select clinic_id from public.clinicians where id = '00000000-0000-0000-0000-0000000000d1');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.clinic_link_visible((select v::uuid from tst.kv where k = 'l4')), '4: ücretli paketle 4. aile açık');
select tst.check(public.clinician_me() ->> 'tier' = 'premium' and public.clinician_me() ->> 'family_limit' is null
                 and json_array_length(public.clinic_plan_status() -> 'locked') = 0, '4: ücretli paket sınırsız');
select tst.check(public.clinic_create_invite('family', '') is not null, '4: ücretli paketle 5. aile daveti açılır');
reset role;
update public.clinics set period_end = now() - interval '1 day'
 where id = (select clinic_id from public.clinicians where id = '00000000-0000-0000-0000-0000000000d1');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check((public.clinician_me() ->> 'access')::boolean and public.clinician_me() ->> 'status' = 'free',
  '4: ücretli paket bitince panel açık (ücretsiz plan)');
select tst.check(public.clinic_link_visible((select v::uuid from tst.kv where k = 'l3'))
                 and not public.clinic_link_visible((select v::uuid from tst.kv where k = 'l4')), '4: ilk 3 açık, 4. kilitli');
reset role;
select tst.check((select count(*) from public.clinic_links) = 5, '4: veri silinmedi');
-- 1. aile paylaşımı bitirirse sıradaki aile açılır
update public.clinic_links set status = 'revoked', revoked_at = now() where id = (select v::uuid from tst.kv where k = 'l2');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.clinic_link_visible((select v::uuid from tst.kv where k = 'l4')), '4: bir aile ayrılınca 4. aile açılır');
select tst.check(public.clinic_link_visible((select v::uuid from tst.kv where k = 'l2')), '4: bitmiş paylaşım kilitlenmez (uzmanın kayıtları)');
reset role;

-- ---------------------------------------------------------------------
-- 5. Deneme yok; panelden verilen süreli sınırsız erişim; elle kapatılan klinik kullanılamaz
-- ---------------------------------------------------------------------
update public.clinic_links set status = 'active', revoked_at = null where id = (select v::uuid from tst.kv where k = 'l2');
select tst.check((select (value ->> 'trials_converted')::boolean from public.app_config where key = 'clinic_free')
                 and not exists (select 1 from public.clinics where plan = 'trial'), '5: denemeler ücretsiz plana geçti (bir kez), deneme yok');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.clinician_me() ->> 'status' = 'free' and not public.clinic_link_visible((select v::uuid from tst.kv where k = 'l4')),
  '5: ücretsiz planda 4. aile yeniden kilitli');
reset role;
-- yönetim panelinden süreli sınırsız erişim (destek aracı; plan 'trial', uygulamada sayaç yok)
update public.clinics set plan = 'trial', trial_ends_at = now() + interval '3 days'
 where id = (select clinic_id from public.clinicians where id = '00000000-0000-0000-0000-0000000000d1');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.clinician_me() ->> 'status' = 'trial' and public.clinic_link_visible((select v::uuid from tst.kv where k = 'l4')),
  '5: süreli sınırsız erişim bitene kadar bütün aileler açık');
reset role;
update public.clinics set plan = 'inactive'
 where id = (select clinic_id from public.clinicians where id = '00000000-0000-0000-0000-0000000000d1');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(not (public.clinician_me() ->> 'access')::boolean, '5: elle kapatılan klinik kullanılamaz');
reset role;

-- ---------------------------------------------------------------------
-- 6. Deneme hatırlatmaları kapalı; Moyo davet ödülü kapalı
-- ---------------------------------------------------------------------
select tst.check(not exists (select 1 from public.nudge_rules where key in ('parent_trial_ending', 'clinic_trial_ending') and enabled),
  '6: deneme hatırlatmaları kapalı');
select tst.check((public.billing_config() ->> 'referral')::boolean = false and (public.billing_config() ->> 'enforce')::boolean = false,
  '6: davet programı kapalı, Moyo kısıtı kapalı');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.fails($$select public.create_guest_pass()$$, '6: yeni aile davet kartı açılmaz', 'Aile davet programı şu an kapalı');
select tst.check((public.family_access() ->> 'full')::boolean, '6: Moyo ailesi bütün özelliklere erişir');
reset role;
