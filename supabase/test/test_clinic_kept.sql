-- Aile ya da çocuk silinince uzman kayıtları 30 gün salt okunur (migrations/20261228190000_clinic_kept_records.sql)
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.in_clinic(c uuid) returns void language plpgsql as $$
begin perform set_config('request.headers', case when c is null then '' else json_build_object('x-clinic-id', c)::text end, false); end $$;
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
grant usage on schema tst to anon, authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;
grant all on tst.kv to authenticated, service_role;

-- Uzman d1 (klinik sahibi), aynı klinikte erişimi olmayan üye d2, aile a1 (Nazlı, Efe), aile a2 (Can)
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', false, 'ece@test.local', '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  ('00000000-0000-0000-0000-0000000000d2', false, 'ali@test.local', '{"account":"clinician","clinic_name":"Ali","name":"Ali Uzman"}'),
  ('00000000-0000-0000-0000-0000000000a1', false, 'anne@test.local', '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, 'baba@test.local', '{"nickname":"Baba"}');
insert into tst.kv select 'klinik', clinic_id::text from public.clinicians where id = '00000000-0000-0000-0000-0000000000d1';
insert into public.clinic_members (clinic_id, clinician_id, role, status)
  select v::uuid, '00000000-0000-0000-0000-0000000000d2', 'member', 'active' from tst.kv where k = 'klinik';
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c001', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'), 'Nazlı', 'kedi'),
  ('00000000-0000-0000-0000-00000000c002', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'), 'Efe', 'kedi'),
  ('00000000-0000-0000-0000-00000000c003', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a2'), 'Can', 'kedi');
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, label)
  select x.id, m.clinic_id, m.id, c.family_id, c.id, x.label
    from (values ('00000000-0000-0000-0000-0000000011a1'::uuid, '00000000-0000-0000-0000-00000000c001'::uuid, ''),
                 ('00000000-0000-0000-0000-0000000011a2'::uuid, '00000000-0000-0000-0000-00000000c002'::uuid, 'Efe K. (salı)'),
                 ('00000000-0000-0000-0000-0000000011a3'::uuid, '00000000-0000-0000-0000-00000000c003'::uuid, '')) x(id, child, label)
    join public.children c on c.id = x.child
    cross join public.clinicians m where m.id = '00000000-0000-0000-0000-0000000000d1';
insert into public.clinic_notes (link_id, clinic_id, author_id, body)
  select l.id, l.clinic_id, '00000000-0000-0000-0000-0000000000d1', 'Not ' || n from public.clinic_links l, generate_series(1, 2) n;
insert into public.clinic_goals (id, link_id, clinic_id, title, description)
  select gen_random_uuid(), l.id, l.clinic_id, 'Sırayla konuşma', 'Hedef açıklaması' from public.clinic_links l;
insert into public.goal_ratings (goal_id, clinic_id, week, rating, note)
  select g.id, g.clinic_id, date '2026-12-21', 1, 'iyi gidiyor' from public.clinic_goals g;
insert into public.clinic_sessions (id, clinic_id, link_id, starts_at, status)
  select gen_random_uuid(), l.clinic_id, l.id, s.t, s.st from public.clinic_links l,
         (values (now() - interval '7 days', 'done'), (now() + interval '7 days', 'planned')) s(t, st);
insert into public.clinic_session_records (session_id, clinic_id, observation, worked, next_step)
  select id, clinic_id, 'Gözlem', 'Çalışılan', 'Sonraki adım' from public.clinic_sessions where status = 'done';

-- 1. Çocuk silinince: kopya, uzmanın etiketiyle; aile verisine erişim (bağ) biter
delete from public.children where id = '00000000-0000-0000-0000-00000000c002';
select tst.check(not exists (select 1 from public.clinic_links where id = '00000000-0000-0000-0000-0000000011a2'), '1: bağ silindi');
select tst.check(not exists (select 1 from public.clinic_notes where link_id = '00000000-0000-0000-0000-0000000011a2'), '1: asıl notlar silindi');
select tst.check((select reason = 'child_deleted' and child_label = 'Efe' and link_label = 'Efe K. (salı)' and jsonb_array_length(notes) = 2
                    and jsonb_array_length(goals) = 1 and jsonb_array_length(sessions) = 1
                    and keep_until = deleted_at + interval '30 days'
                    and viewers = array['00000000-0000-0000-0000-0000000000d1'::uuid]
                  from public.clinic_kept_records where link_id = '00000000-0000-0000-0000-0000000011a2'),
                 '1: kopya: neden, ad ve uzmanın etiketi, 2 not, 1 hedef, yalnız geçmiş seans, 30 gün, sorumlu uzman');
select tst.check((select goals -> 0 -> 'ratings' -> 0 ->> 'note' = 'iyi gidiyor' and sessions -> 0 ->> 'next_step' = 'Sonraki adım'
                  from public.clinic_kept_records where link_id = '00000000-0000-0000-0000-0000000011a2'), '1: değerlendirme ve seans kaydı kopyada');

-- 2. Hesap silinince (ailede başka ebeveyn yok): kopya, etiket yoksa çocuğun adıyla; aileye ait hiçbir şey yok
select public.account_delete_of('00000000-0000-0000-0000-0000000000a1');
select tst.check((select reason = 'family_deleted' and child_label = 'Nazlı' and link_label = ''
                  from public.clinic_kept_records where link_id = '00000000-0000-0000-0000-0000000011a1'), '2: aile silindi, ad kopyada');
select tst.check((select count(*) from public.clinic_kept_records) = 2, '2: iki kopya');
select tst.check(not exists (select 1 from public.clinic_kept_records r
                              where (to_jsonb(r) - 'child_label' - 'link_label')::text ~ '(Anne|anne@|test\.local|Nazlı|Efe)'), '2: kopyada ebeveyn adı, e-posta, ad alanı dışında çocuk adı yok');

-- 3. Okuma: sahip ve sorumlu görür; erişimi olmayan üye, öbür klinik, aile ve anonim görmez
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(jsonb_array_length(public.clinic_kept_list()) = 2, '3: sahip iki kaydı görür');
select tst.check((select (x ->> 'notes')::int = 2 and (x ->> 'goals')::int = 1 and (x ->> 'sessions')::int = 1 and x ? 'keep_until'
                  from jsonb_array_elements(public.clinic_kept_list()) x where x ->> 'child' = 'Nazlı'), '3: listede sayılar ve süre');
insert into tst.kv select 'kopya', id::text from public.clinic_kept_list() l, jsonb_to_recordset(l) as x(id uuid, child text) where child = 'Nazlı';
select tst.check((public.clinic_kept_record((select v::uuid from tst.kv where k = 'kopya')) -> 'notes' -> 0 ->> 'author') = 'Dr. Ece', '3: kayıt: not yazarı');
select tst.check(public.clinic_kept_record(gen_random_uuid()) is null, '3: olmayan kayıt null');
select public.clinic_kept_export((select v::uuid from tst.kv where k = 'kopya'), 'pdf');
select tst.fails($$select public.clinic_kept_export(gen_random_uuid(), 'pdf')$$, '3: yetkisiz dışa aktarma reddedilir');
select tst.fails($$select public.clinic_kept_export((select v::uuid from tst.kv where k = 'kopya'), 'csv')$$, '3: geçersiz tür reddedilir');
select tst.fails('select * from public.clinic_kept_records', '3: tablo istemciye kapalı');
select tst.fails('select * from public.clinic_kept_notices', '3: e-posta kuyruğu istemciye kapalı');
select tst.fails('select public.clinic_kept_run()', '3: zamanlı iş istemciye kapalı');
select tst.fails('select public.clinic_kept_prune()', '3: süresi dolanı silme istemciye kapalı');
select tst.fails('select * from public.clinic_kept_notice_take(10)', '3: e-posta sahiplenme istemciye kapalı');
select tst.as_user('00000000-0000-0000-0000-0000000000d2');
select tst.in_clinic((select v::uuid from tst.kv where k = 'klinik'));
select tst.check(public.clinic_kept_list() = '[]'::jsonb, '3: erişimi olmayan üye görmez');
select tst.check(public.clinic_kept_record((select v::uuid from tst.kv where k = 'kopya')) is null, '3: erişimi olmayan üye kaydı açamaz');
select tst.in_clinic(null);
select tst.check(public.clinic_kept_list() = '[]'::jsonb, '3: kendi kliniğinde görmez');
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select tst.check(public.clinic_kept_list() = '[]'::jsonb, '3: ebeveyn görmez');
reset role;
set role anon;
select tst.fails('select public.clinic_kept_list()', '3: anonim çağıramaz');
reset role;
-- erişim verilen üye görür (yeni bağ, erişimle, sonra çocuk silinir)
insert into public.clinic_link_access (link_id, clinician_id, clinic_id)
  select id, '00000000-0000-0000-0000-0000000000d2', clinic_id from public.clinic_links where id = '00000000-0000-0000-0000-0000000011a3';
delete from public.children where id = '00000000-0000-0000-0000-00000000c003';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d2');
select tst.in_clinic((select v::uuid from tst.kv where k = 'klinik'));
select tst.check(jsonb_array_length(public.clinic_kept_list()) = 1, '3: erişim verilmiş üye yalnız o kaydı görür');
select tst.in_clinic(null);
reset role;

-- 3b. Erişim kaydı tablosu varsa (öneri 20261228160000) açma ve dışa aktarma yazılır; 5 dakikada bir açma satırı
insert into tst.kv select 'kayit_tablosu', (to_regclass('public.clinic_access_log') is not null)::text;   -- öneri birlikte kuruluysa gerçek tablo denenir
create table if not exists public.clinic_access_log (
  id bigint generated always as identity primary key, at timestamptz not null default now(), clinician_id uuid not null,
  clinic_id uuid, link_id uuid, child_id uuid, action text not null, area text not null, n integer not null default 1, platform text);
revoke all on public.clinic_access_log from public, anon, authenticated;
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select public.clinic_kept_record((select v::uuid from tst.kv where k = 'kopya'), 'iphone');
select public.clinic_kept_record((select v::uuid from tst.kv where k = 'kopya'));
select public.clinic_kept_export((select v::uuid from tst.kv where k = 'kopya'), 'print', 'ipad');
select tst.fails($$select public.clinic_kept_record((select v::uuid from tst.kv where k = 'kopya'), 'tv')$$, '3b: geçersiz cihaz reddedilir');
reset role;
select tst.check((select count(*) from public.clinic_access_log where action = 'open' and area = 'kept' and child_id is null
                    and link_id = '00000000-0000-0000-0000-0000000011a1') = 1, '3b: açma bir kez yazıldı (5 dakika)');
select tst.check(exists (select 1 from public.clinic_access_log where action = 'export' and area = 'kept-print' and platform = 'ipad'), '3b: dışa aktarma yazıldı');
do $$ begin if (select v from tst.kv where k = 'kayit_tablosu') = 'false' then drop table public.clinic_access_log; end if; end $$;

-- 4. Bildirim: her alıcıya bir kez; çocuk adı yok; e-posta kuyruğu
select tst.as_user(null);
-- 4a. bir alıcının bildirimi hata verirse ötekiler sürer, süresi dolanın silinmesi geri alınmaz
create function tst.bildirim_hatasi() returns trigger language plpgsql as $$ begin raise exception 'deneme hatası'; end $$;
create trigger tst_bildirim_hatasi before insert on public.notifications for each row
  when (new.user_id = '00000000-0000-0000-0000-0000000000d2' and new.kind = 'records_kept') execute function tst.bildirim_hatasi();
insert into public.clinic_kept_records (clinic_id, link_id, reason, deleted_at, keep_until)
  select v::uuid, '00000000-0000-0000-0000-0000000011af', 'family_deleted', now() - interval '31 days', now() - interval '1 day' from tst.kv where k = 'klinik';
select tst.check((public.clinic_kept_run() ->> 'hata')::int = 1, '4a: hata veren tek kayıt sayılır');
select tst.check((select count(*) from public.notifications where kind = 'records_kept') = 2
                 and (select count(*) from public.clinic_kept_records where first_notice_at is null and keep_until > now()) = 1, '4a: ötekilerin bildirimi yazıldı, hata vereninki sonraya kaldı');
select tst.check(public.clinic_kept_prune() = 1, '4a: süresi dolan bir kopya silindi');
select tst.check(not exists (select 1 from public.clinic_kept_records where keep_until <= now()), '4a: süresi dolan kopya kalmadı');
drop trigger tst_bildirim_hatasi on public.notifications;
select public.clinic_kept_run();
select tst.check((select count(*) from public.notifications where kind = 'records_kept' and user_id = '00000000-0000-0000-0000-0000000000d1') = 3,
                 '4: sahibe üç bildirim');
select tst.check((select count(*) from public.notifications where kind = 'records_kept' and user_id = '00000000-0000-0000-0000-0000000000d2') = 1,
                 '4: erişimli üyeye yalnız kendi kaydı');
select tst.check(not exists (select 1 from public.notifications where kind = 'records_kept' and (title || body) ~ '(Nazlı|Efe|Can)'), '4: bildirimde çocuk adı yok');
select tst.check((select bool_and(body like 'O çocuk için tuttuğun notlar 30 gün daha salt okunur açık;%') from public.notifications where kind = 'records_kept'), '4: yeni silmede 30 gün yazar');
select tst.check((select count(*) from public.clinic_kept_notices where stage = 'first') = 4, '4: dört ilk e-posta kuyrukta');
select public.clinic_kept_run();
select tst.check((select count(*) from public.notifications where kind = 'records_kept') = 4, '4: ikinci çalıştırma yinelemez');
-- bitime 3 gün kala son bildirim
update public.clinic_kept_records set deleted_at = now() - interval '28 days', keep_until = now() + interval '2 days'
 where id = (select v::uuid from tst.kv where k = 'kopya');
select public.clinic_kept_run();
select tst.check((select count(*) from public.notifications where kind = 'records_kept' and data ->> 'last' = 'true') = 1
                 and (select count(*) from public.clinic_kept_notices where stage = 'last') = 1, '4: bitime 3 gün kala tek son bildirim');
select tst.check((select body from public.notifications where kind = 'records_kept' and data ->> 'last' = 'true')
                 = (select case reason when 'child_deleted' then 'Çocuk profilini' else 'Hesabını' end || ' silen bir aileye ait notların 3 gün sonra silinecek; saklaman gerekenleri şimdi al.'
                      from public.clinic_kept_records where id = (select v::uuid from tst.kv where k = 'kopya')), '4: son bildirim silmenin nedenini doğru söyler');
select public.clinic_kept_run();
select tst.check((select count(*) from public.notifications where kind = 'records_kept' and data ->> 'last' = 'true') = 1, '4: son bildirim yinelenmez');

-- 5. E-posta sahiplenme ve sonuç (yalnız service_role)
set role service_role;
insert into tst.kv select 'alinan', count(*)::text from public.clinic_kept_notice_take(50);
select tst.check((select v::int from tst.kv where k = 'alinan') = 5, '5: beş e-posta sahiplenildi');
select tst.check((select count(*) from public.clinic_kept_notice_take(50)) = 0, '5: aynı satır ikinci kez verilmez');
select public.clinic_kept_notice_done(notice_id, true) from public.clinic_kept_notices where stage = 'last';
reset role;
select tst.check((select count(*) from public.clinic_kept_notices where sent_at is not null) = 1, '5: gönderilen işaretlendi');
update public.clinic_kept_notices set tried_at = now() - interval '1 hour' where sent_at is null;
set role service_role;
select tst.check((select bool_and(retry) and count(*) = 4 from public.clinic_kept_notice_take(50)), '5: belirsiz gönderim 50 dakika sonra yeniden verilir');
reset role;

-- 6. Süre dolunca silinir; okuma null; e-postası düşer
update public.clinic_kept_records set deleted_at = now() - interval '31 days', keep_until = now() - interval '1 day'
 where id = (select v::uuid from tst.kv where k = 'kopya');
select public.clinic_kept_prune();
select tst.check(not exists (select 1 from public.clinic_kept_records where id = (select v::uuid from tst.kv where k = 'kopya'))
                 and not exists (select 1 from public.clinic_kept_notices where kept_id = (select v::uuid from tst.kv where k = 'kopya')),
                 '6: süresi dolan kopya ve e-postaları silindi');
select tst.fails($$update public.clinic_kept_records set keep_until = deleted_at + interval '31 days'$$, '6: 30 günden uzun süre yazılamaz');

-- 7. Yedekten dönüş: aynı bağa ikinci kopya yok; özgün silme saati verilirse süre ondan sayılır; 30 günü geçmişse kopya yok
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c004', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a2'), 'Ada', 'kedi'),
  ('00000000-0000-0000-0000-00000000c005', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a2'), 'Ela', 'kedi');
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id)
  select x.id, m.clinic_id, m.id, c.family_id, c.id
    from (values ('00000000-0000-0000-0000-0000000011a4'::uuid, '00000000-0000-0000-0000-00000000c004'::uuid),
                 ('00000000-0000-0000-0000-0000000011a5'::uuid, '00000000-0000-0000-0000-00000000c005'::uuid)) x(id, child)
    join public.children c on c.id = x.child cross join public.clinicians m where m.id = '00000000-0000-0000-0000-0000000000d1';
-- özgün silmeden önce gelinmeyen (kaydı yazılmamış) seans kopyada durumuyla durur; silmeden sonraki seans girmez
insert into public.clinic_sessions (id, clinic_id, link_id, starts_at, status)
  select gen_random_uuid(), l.clinic_id, l.id, now() - s.once, s.st
    from public.clinic_links l, (values (interval '10 days', 'no_show'), (interval '2 days', 'planned')) s(once, st)
   where l.id = '00000000-0000-0000-0000-0000000011a4';
begin;
select set_config('leikki.kept_deleted_at', (now() - interval '5 days')::text, true);
delete from public.children where id = '00000000-0000-0000-0000-00000000c004';
select set_config('leikki.kept_deleted_at', (now() - interval '31 days')::text, true);
delete from public.children where id = '00000000-0000-0000-0000-00000000c005';
commit;
select tst.check((select keep_until < now() + interval '26 days' from public.clinic_kept_records
                   where link_id = '00000000-0000-0000-0000-0000000011a4'), '7: süre özgün silme saatinden sayılır');
select tst.check(not exists (select 1 from public.clinic_kept_records where link_id = '00000000-0000-0000-0000-0000000011a5'),
                 '7: 30 günü geçmiş silmede kopya yok');
select tst.check((select jsonb_array_length(sessions) = 1 and sessions -> 0 ->> 'status' = 'no_show' and sessions -> 0 ? 'starts_at' and sessions -> 0 ->> 'observation' is null
                    from public.clinic_kept_records where link_id = '00000000-0000-0000-0000-0000000011a4'), '7: metni boş seans tarihi ve durumuyla durur, silmeden sonraki seans girmez');
select public.clinic_kept_run();
select tst.check((select n.body like 'O çocuk için tuttuğun notlar % gününe kadar salt okunur açık;%'
                         and n.body like '%' || public.legal_date_tr((k.keep_until at time zone 'Europe/Istanbul')::date) || '%'
                    from public.clinic_kept_records k join public.notifications n on n.data ->> 'kept_id' = k.id::text
                   where k.link_id = '00000000-0000-0000-0000-0000000011a4' limit 1), '7: kalan süre 30 günden kısaysa bildirim gerçek günü yazar');
-- aynı bağ yedekten geri gelip yeniden silinirse kopya yinelenmez, süresi değişmez
insert into tst.kv select 'sure', keep_until::text from public.clinic_kept_records where link_id = '00000000-0000-0000-0000-0000000011a4';
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c004', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a2'), 'Ada', 'kedi');
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id)
  select '00000000-0000-0000-0000-0000000011a4', m.clinic_id, m.id, c.family_id, c.id
    from public.children c cross join public.clinicians m
   where c.id = '00000000-0000-0000-0000-00000000c004' and m.id = '00000000-0000-0000-0000-0000000000d1';
delete from public.children where id = '00000000-0000-0000-0000-00000000c004';
select tst.check((select count(*) = 1 and min(keep_until)::text = (select v from tst.kv where k = 'sure')
                  from public.clinic_kept_records where link_id = '00000000-0000-0000-0000-0000000011a4'), '7: yeniden silmede tek kopya, süre aynı');

-- 8. Klinik silinince (uzman hesabını sildi): yeni kopya açılmaz, var olanlar silinir
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c006', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a2'), 'Ece', 'kedi');
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id)
  select '00000000-0000-0000-0000-0000000011a6', m.clinic_id, m.id, c.family_id, c.id
    from public.children c cross join public.clinicians m
   where c.id = '00000000-0000-0000-0000-00000000c006' and m.id = '00000000-0000-0000-0000-0000000000d1';
delete from public.clinics where id = (select v::uuid from tst.kv where k = 'klinik');
select tst.check(not exists (select 1 from public.clinic_kept_records), '8: klinik silinince kopya yok');
select tst.check(exists (select 1 from public.children where id = '00000000-0000-0000-0000-00000000c006'), '8: ailenin çocuğu durur');

-- 9. Paylaşım geri alınınca bağ silinmez, kopya açılmaz (eski davranış)
select tst.check(not exists (select 1 from pg_trigger where tgname = 'clinic_links_keep' and tgtype & 16 = 16), '9: tetikleyici güncellemede çalışmaz');
