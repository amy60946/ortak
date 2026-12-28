-- Yönetim paneli müşteri listeleri (migrations/20261026600000_admin_customers.sql; ücretsiz plan ve ekip üyeliği:
-- migrations/20261202120000_admin_customers_free.sql)
\set ON_ERROR_STOP on
-- Bu test 1 Aralık 2026 göçünden (migrations/20261201120000_free_plans.sql, uygulandı 7 Aralık 2026) önceki deneme düzenini dener: yeni klinik denemeyle açılır
alter table public.clinics alter column plan set default 'trial';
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
create or replace function tst.fails(sql text, msg text) returns void language plpgsql as $$
begin
  begin execute sql; exception when others then raise notice 'ok (beklenen hata): % → %', msg, sqlerrm; return; end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create or replace function tst.c(app text, seg text default 'all', q text default '', srt text default 'created_at', dsc boolean default true)
returns json language sql as $$ select public.admin_customers(app, seg, q, srt, dsc, 50, 0) $$;
grant usage on schema tst to authenticated;
grant execute on all functions in schema tst to authenticated;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000f1', false, 'owner@example.com', '{"nickname":"Owner"}'),
  ('00000000-0000-0000-0000-0000000000a1', false, 'anne@example.com', '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000b1', false, 'baba@example.com', '{"nickname":"Baba"}'),
  ('00000000-0000-0000-0000-0000000000c9', true, null, '{}'),
  ('00000000-0000-0000-0000-0000000000d1', false, 'uzman@example.com', '{"account":"clinician","clinic_name":"Mavi Klinik","name":"Dr. Ece"}');
insert into public.admin_users (user_id, role) values ('00000000-0000-0000-0000-0000000000f1', 'viewer');
update public.families set name = 'Yılmaz ailesi' where id = (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1');
update public.families set name = 'Kaya ailesi', created_at = now() - interval '20 days'
 where id = (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000b1');
insert into public.family_subscriptions (family_id, plan, source, period_end)
select family_id, 'premium', 'manual', now() + interval '30 days' from public.profiles where id = '00000000-0000-0000-0000-0000000000b1';
insert into public.children (id, family_id, name, avatar, user_id)
select '00000000-0000-0000-0000-00000000c001', family_id, 'Efe', 'bear', '00000000-0000-0000-0000-0000000000c9'
  from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
insert into public.children (id, family_id, name, avatar)
select '00000000-0000-0000-0000-00000000c002', family_id, 'Zeynep', 'cat' from public.profiles where id = '00000000-0000-0000-0000-0000000000b1';
insert into public.user_activity (user_id, app, last_seen_at) values
  ('00000000-0000-0000-0000-0000000000a1', 'parent', now()),
  ('00000000-0000-0000-0000-0000000000c9', 'child', now() - interval '1 day');
insert into public.coin_ledger (family_id, child_id, amount, reason, ref)
select family_id, id, 25, 'task', 'test-1' from public.children where id = '00000000-0000-0000-0000-00000000c001';

set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1', 'aal2');
select tst.fails($$select tst.c('parent')$$, 'admin olmayan göremez');
select tst.as_user('00000000-0000-0000-0000-0000000000f1', 'aal1');
select tst.fails($$select tst.c('parent')$$, 'iki adımlı doğrulama olmadan göremez');
select tst.as_user('00000000-0000-0000-0000-0000000000f1', 'aal2');
select tst.fails($$select tst.c('baska')$$, 'geçersiz uygulama');
select tst.fails($$select tst.c('parent', 'all', '', 'email')$$, 'sıralama yalnız izinli alanlarla');
select tst.fails($$select tst.c('parent', 'yok')$$, 'geçersiz kesim');

-- ParentApp
select tst.check((tst.c('parent') ->> 'total')::int = 3, 'bütün aileler (yöneticinin, annenin, babanın)');
select tst.check((tst.c('parent', 'premium') ->> 'total')::int = 1, 'premium kesimi');
select tst.check((tst.c('parent') -> 'segments' ->> 'premium')::int = 1, 'kesim sayıları');
select tst.check((tst.c('parent', 'all', 'ANNE@example') -> 'rows' -> 0 ->> 'name') = 'Yılmaz ailesi', 'e-postayla arama (büyük/küçük harf)');
select tst.check((tst.c('parent', 'all', '%') ->> 'total')::int = 0, '% joker sayılmaz');
select tst.check((tst.c('parent', 'all', 'Yılmaz') -> 'rows' -> 0 ->> 'children')::int = 1, 'çocuk sayısı');
select tst.check((tst.c('parent', 'all', 'Yılmaz') -> 'rows' -> 0 ->> 'linked')::int = 1, 'bağlı cihaz');
select tst.check((tst.c('parent', 'all', 'Yılmaz') -> 'rows' -> 0 -> 'parents' -> 0 ->> 'email') = 'anne@example.com', 'ebeveyn e-postası');
select tst.check((tst.c('parent', 'no_device') ->> 'total')::int = 1, 'cihazı bağlanmamış aile');
select tst.check((tst.c('parent', 'new', 'ailesi') ->> 'total')::int = 1, 'son 7 günde açılan (20 günlük aile değil)');
select tst.check((tst.c('parent', 'all', 'ailesi', 'name', false) -> 'rows' -> 0 ->> 'name') = 'Kaya ailesi', 'ada göre artan');
select tst.check((tst.c('parent', 'inactive', 'ailesi') -> 'rows' -> 0 ->> 'name') = 'Kaya ailesi', 'pasif (14 gün görünmeyen)');

-- GameApp
select tst.check((tst.c('child') ->> 'total')::int = 2, 'bütün çocuklar');
select tst.check((tst.c('child', 'linked') -> 'rows' -> 0 ->> 'name') = 'Efe', 'bağlı çocuk');
select tst.check((tst.c('child', 'unlinked') -> 'rows' -> 0 ->> 'name') = 'Zeynep', 'bağlanmamış çocuk');
select tst.check((tst.c('child', 'active_7') -> 'rows' -> 0 ->> 'coins')::int = 25, 'coin bakiyesi');
select tst.check((tst.c('child', 'all', 'baba@') -> 'rows' -> 0 ->> 'name') = 'Zeynep', 'ebeveyn e-postasıyla çocuk arama');
-- uzman bağlantısı listelerde yok (hukuk_notlari AD)
select tst.check(not (tst.c('child')::jsonb -> 'segments' ? 'clinic') and not (tst.c('child')::jsonb -> 'rows' -> 0 ? 'clinic'), 'çocuk listesinde uzman bağlantısı yok');
select tst.check(not (tst.c('parent')::jsonb -> 'rows' -> 0 ? 'clinic_links') and tst.c('parent')::jsonb -> 'segments' ? 'clinic', 'aile listesinde uzman sayısı yok, üyelik durumu kalır');

-- ClinicApp
select tst.check((tst.c('clinic') ->> 'total')::int = 1, 'bütün klinikler');
select tst.check((tst.c('clinic') -> 'rows' -> 0 -> 'owner' ->> 'email') = 'uzman@example.com', 'sahip e-postası');
select tst.check((tst.c('clinic', 'no_clients') ->> 'total')::int = 1, 'danışanı olmayan klinik');
select tst.check((tst.c('clinic', 'trial') ->> 'total')::int = 1, 'denemedeki klinik');
select tst.check((tst.c('clinic') -> 'rows' -> 0 ->> 'families')::int = 0 and (tst.c('clinic') -> 'rows' -> 0 ->> 'locked')::int = 0
                 and tst.c('clinic') -> 'rows' -> 0 ->> 'family_limit' is null, 'denemedeki klinikte aile sınırı yok');
reset role;

-- Ücretsiz plan (migrations/20261202120000_admin_customers_free.sql; durum clinic_billing_state'ten, ücretsiz plan SQL'i uygulanmış)
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000e1', false, 'yesil@example.com', '{"account":"clinician","clinic_name":"Yeşil Klinik","name":"Dr. Can"}'),
  ('00000000-0000-0000-0000-0000000000e2', false, 'ekip@example.com', '{"account":"clinician","clinic_name":"Ada","name":"Dr. Ada"}');
update public.clinics set plan = 'free', trial_ends_at = now() - interval '1 day'
 where id = (select clinic_id from public.clinicians where id = '00000000-0000-0000-0000-0000000000e1');
update public.clinics set plan = 'inactive'
 where id = (select clinic_id from public.clinicians where id = '00000000-0000-0000-0000-0000000000e2');
-- Dr. Ada Yeşil Klinik'e kodla katılır (varsayılan kliniği kendi alanı kalır: clinicians.clinic_id değişmez)
insert into public.clinic_members (clinic_id, clinician_id, role)
select clinic_id, '00000000-0000-0000-0000-0000000000e2', 'member' from public.clinicians where id = '00000000-0000-0000-0000-0000000000e1';
insert into public.user_activity (user_id, app, last_seen_at) values ('00000000-0000-0000-0000-0000000000e2', 'clinic', now());
-- Yeşil Klinik'e 7 aile (bir ailenin iki çocuğu)
do $$
declare u uuid; c uuid; k uuid := (select clinic_id from public.clinicians where id = '00000000-0000-0000-0000-0000000000e1');
begin
  for n in 1..7 loop
    u := ('00000000-0000-0000-0000-0000000001' || lpad(n::text, 2, '0'))::uuid;
    insert into auth.users (id, is_anonymous, raw_user_meta_data) values (u, false, jsonb_build_object('nickname', 'Veli ' || n));
    c := gen_random_uuid();
    insert into public.children (id, family_id, name, avatar) values (c, (select family_id from public.profiles where id = u), 'Çocuk ' || n, 'kedi');
    insert into public.clinic_links (clinic_id, clinician_id, family_id, child_id, consent_by, created_at)
    values (k, '00000000-0000-0000-0000-0000000000e1', (select family_id from public.profiles where id = u), c, u, now() - make_interval(mins => 100 - n));
    if n = 1 then
      c := gen_random_uuid();
      insert into public.children (id, family_id, name, avatar) values (c, (select family_id from public.profiles where id = u), 'Kardeş', 'kedi');
      insert into public.clinic_links (clinic_id, clinician_id, family_id, child_id, consent_by)
      values (k, '00000000-0000-0000-0000-0000000000e1', (select family_id from public.profiles where id = u), c, u);
    end if;
  end loop;
end $$;

create table tst.k (who text primary key, id uuid);
insert into tst.k select 'yesil', clinic_id from public.clinicians where id = '00000000-0000-0000-0000-0000000000e1';
insert into tst.k select 'mavi', clinic_id from public.clinicians where id = '00000000-0000-0000-0000-0000000000d1';
grant select on tst.k to authenticated;
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000f1', 'aal2');
select tst.check((tst.c('clinic') ->> 'total')::int = 3, 'üç klinik');
select tst.check((tst.c('clinic', 'free') ->> 'total')::int = 1 and tst.c('clinic', 'free') -> 'rows' -> 0 ->> 'name' = 'Yeşil Klinik'
                 and tst.c('clinic', 'free') -> 'rows' -> 0 ->> 'state' = 'free', 'ücretsiz plandaki klinik "free" (expired değil)');
select tst.check((tst.c('clinic', 'free') -> 'rows' -> 0 ->> 'families')::int = 7
                 and (tst.c('clinic', 'free') -> 'rows' -> 0 ->> 'clients')::int = 8, 'aile 7, danışan (çocuk) 8');
select tst.check((tst.c('clinic', 'free') -> 'rows' -> 0 ->> 'family_limit')::int = 3
                 and (tst.c('clinic', 'free') -> 'rows' -> 0 ->> 'locked')::int = 4, 'sınır 3, kilitli 4 aile');
select tst.check((tst.c('clinic', 'over_limit') ->> 'total')::int = 1 and (tst.c('clinic') -> 'segments' ->> 'over_limit')::int = 1,
  'sınırı aşan kesimi');
select tst.check((tst.c('clinic', 'expired') ->> 'total')::int = 1 and tst.c('clinic', 'expired') -> 'rows' -> 0 ->> 'name' = 'Ada',
  'elle kapatılan klinik "expired"');
select tst.check((tst.c('clinic', 'all', '', 'locked') -> 'rows' -> 0 ->> 'name') = 'Yeşil Klinik', 'kilitli aileye göre sıralama');
select tst.check((tst.c('clinic', 'all', '', 'families', false) -> 'rows' -> 2 ->> 'name') = 'Yeşil Klinik', 'aile sayısına göre artan');
-- Ekip üyeliği clinic_members'tan
select tst.check((tst.c('clinic', 'free') -> 'rows' -> 0 ->> 'members')::int = 2, 'kodla katılan uzman sayılır');
select tst.check((tst.c('clinic', 'free') -> 'rows' -> 0 -> 'owner' ->> 'email') = 'yesil@example.com', 'sahip üyelik rolünden');
select tst.check((tst.c('clinic', 'all', 'ekip@example') ->> 'total')::int = 2, 'üyenin e-postası iki klinikte de bulunur');
select tst.check((tst.c('clinic', 'free') -> 'rows' -> 0 ->> 'last_seen') is not null, 'son görülme üyelerden');
select tst.check((tst.c('clinic', 'free') -> 'rows' -> 0 ->> 'active_days_30')::int = 0, 'aktif gün (kayıt yok)');
-- Klinik kartı
select tst.check(public.admin_clinic((select id from tst.k where who = 'yesil')) ->> 'state' = 'free'
  and (public.admin_clinic((select id from tst.k where who = 'yesil')) ->> 'locked')::int = 4
  and (public.admin_clinic((select id from tst.k where who = 'yesil')) ->> 'families')::int = 7
  and (public.admin_clinic((select id from tst.k where who = 'yesil')) ->> 'family_limit')::int = 3,
  'klinik kartında durum, aile, sınır, kilitli');
select tst.check(json_array_length(public.admin_clinic((select id from tst.k where who = 'yesil')) -> 'members') = 2
  and public.admin_clinic((select id from tst.k where who = 'yesil')) -> 'members' -> 0 ->> 'role' = 'owner'
  and public.admin_clinic((select id from tst.k where who = 'yesil')) -> 'members' -> 1 ->> 'role' = 'member',
  'klinik kartında üyeler (sahip önce, kodla katılan üye)');
select tst.check(public.admin_clinic((select id from tst.k where who = 'mavi')) ->> 'state' = 'trial'
  and (public.admin_clinic((select id from tst.k where who = 'mavi')) ->> 'locked')::int = 0,
  'denemedeki klinikte kilit yok');
select tst.as_user('00000000-0000-0000-0000-0000000000a1', 'aal2');
select tst.fails($$select public.admin_clinic((select id from tst.k where who = 'mavi'))$$, 'admin olmayan klinik kartını göremez');
reset role;

-- 27 Aralık 2026 hata turu (20261227210000_panel_analysis_fixes.sql)
update public.profiles set name = 'Ayşe Demir', nickname = 'Anne' where id = '00000000-0000-0000-0000-0000000000a1';
insert into public.activity_days (user_id, app, day) select '00000000-0000-0000-0000-0000000000a1', 'parent', current_date - n from generate_series(0, 45) n on conflict do nothing;
select tst.as_user('00000000-0000-0000-0000-0000000000f1', 'aal2');
set role authenticated;
select tst.check((tst.c('parent', 'all', '', 'period_end', false) -> 'rows' -> 0 ->> 'period_end') is not null, 'artan sıralamada boş tarih başa geçmez');
select tst.check((tst.c('parent', 'all', '', 'period_end', true) -> 'rows' -> 0 ->> 'period_end') is not null, 'azalan sıralamada da');
select tst.check((tst.c('parent', 'all', 'ayşe') ->> 'total')::int = 1 and (tst.c('parent', 'all', 'anne@') ->> 'total')::int = 1, 'takma adı olan ebeveyn gerçek adıyla da bulunur');
select tst.check((tst.c('parent', 'all', 'ayşe') -> 'rows' -> 0 ->> 'active_days_30')::int = 30, 'her gün giren ailede aktif gün 30');
select tst.check((select bool_and((r ->> 'ends_at') is not distinct from (case when r ->> 'state' = 'trial' then r ->> 'trial_ends_at' else r ->> 'period_end' end))
                    from json_array_elements(tst.c('clinic', 'all', '', 'ends_at', false) -> 'rows') r), 'klinik görünen bitiş tarihine göre sıralanır');
reset role;
select 'MÜŞTERİ LİSTESİ TESTLERİ GEÇTİ' as sonuc;
