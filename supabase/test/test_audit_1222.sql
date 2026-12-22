-- 22 Aralık 2026 denetim düzeltmeleri: 20261222200000_media_cleanup.sql, 20261222210000_conflict_guards.sql,
-- 20261222220000_audit_small_fixes.sql
\set ON_ERROR_STOP on
-- Aile davet programı kapalı gelir; misafir kartı kodu denensin diye açılır
update public.app_config set value = value || '{"referral": true}' where key = 'billing';
create schema if not exists tst;
create or replace function tst.as_user(u text, aal text default 'aal1') returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(('00000000-0000-0000-0000-0000000000' || u), ''), false);
  perform set_config('request.jwt.claims', json_build_object('aal', aal)::text, false);
end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
-- Hata beklenir; h verilirse ipucu (hint), d verilirse ayrıntı (detail) da aynı olmalı
create or replace function tst.fails(sql text, msg text, h text default null, d text default null) returns void language plpgsql as $$
declare gh text; gd text;
begin
  begin execute sql; exception when others then
    get stacked diagnostics gh = pg_exception_hint, gd = pg_exception_detail;
    if (h is not null and gh is distinct from h) or (d is not null and gd is distinct from d) then
      raise exception 'TEST BAŞARISIZ (% ; beklenen ipucu % / %, gelen % / %): %', msg, h, d, gh, gd, sqlerrm;
    end if;
    raise notice 'ok (beklenen hata): % → %', msg, sqlerrm; return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create table if not exists tst.kv (k text primary key, v text);
create or replace function tst.u(x text) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-0000000000' || x)::uuid $$;
create or replace function tst.fam(x text) returns uuid language sql security definer as $$ select family_id from public.profiles where id = tst.u(x) $$;
create or replace function tst.trash() returns text[] language sql security definer as $$
  select coalesce(array_agg(bucket || ':' || path order by id), '{}') from public.storage_trash where bucket in ('mail', 'abc') $$;
grant usage on schema tst to authenticated, service_role;
grant all on tst.kv to authenticated;
grant execute on all functions in schema tst to authenticated, service_role;

insert into auth.users (id, is_anonymous, email, email_confirmed_at, raw_user_meta_data) values
  (tst.u('a1'), false, 'a1@example.com', now(), '{"nickname":"Anne"}'),
  (tst.u('a9'), false, 'a9@example.com', now(), '{"nickname":"Başka"}'),
  (tst.u('d1'), false, 'd1@example.com', now(), '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  (tst.u('d9'), false, 'd9@example.com', now(), '{"account":"clinician","clinic_name":"Yeşil","name":"Dr. Can"}'),
  (tst.u('f1'), false, 'f1@example.com', now(), '{"nickname":"Sahip"}'),
  (tst.u('f2'), false, 'f2@example.com', now(), '{"nickname":"Sahip2"}');
-- eş (aynı aile)
insert into auth.users (id, is_anonymous, email, email_confirmed_at, raw_user_meta_data) values (tst.u('a2'), false, 'a2@example.com', now(), '{"nickname":"Eş"}');
update public.profiles set family_id = tst.fam('a1') where id = tst.u('a2');
insert into public.admin_users (user_id, role) values (tst.u('f1'), 'owner'), (tst.u('f2'), 'owner');
insert into public.children (id, family_id, name, avatar) values
  (tst.u('c1'), tst.fam('a1'), 'Mira', 'kedi'), (tst.u('c2'), tst.fam('a1'), 'Ada', 'kedi'), (tst.u('c9'), tst.fam('a9'), 'Ece', 'kedi');

-- ================================================================ 1. dosya temizliği
insert into public.messages (id, family_id, child_id, sender, sender_id, kind, media_path) values
  (tst.u('e1'), tst.fam('a1'), tst.u('c1'), 'parent', tst.u('a1'), 'image', tst.fam('a1') || '/m1.jpg'),
  (tst.u('e2'), tst.fam('a1'), tst.u('c1'), 'parent', tst.u('a1'), 'image', tst.fam('a9') || '/baskasinin.jpg');
insert into public.abc_events (id, family_id, child_id, group_id, occurred_at, behavior, intensity, audio_path, duration_ms, created_by) values
  (tst.u('b1'), tst.fam('a1'), tst.u('c1'), tst.u('bb'), now(), 'x', 3, tst.fam('a1') || '/s1.m4a', 900, tst.u('a1')),
  (tst.u('b2'), tst.fam('a1'), tst.u('c2'), tst.u('bb'), now(), 'x', 3, tst.fam('a1') || '/s1.m4a', 900, tst.u('a1'));
delete from public.storage_trash;
delete from public.messages where id = tst.u('e2');
select tst.check(tst.trash() = '{}', 'başka ailenin klasöründeki yol kuyruğa girmez');
delete from public.messages where id = tst.u('e1');
select tst.check(tst.trash() = array['mail:' || tst.fam('a1') || '/m1.jpg'], 'silinen iletinin dosyası kuyrukta');
delete from public.abc_events where id = tst.u('b1');
set role service_role;
select tst.check((select count(*) from public.media_trash_take(10)) = 1, 'ortak ses hâlâ kullanımda: alınmaz');
reset role;
select tst.check(tst.trash() = array['mail:' || tst.fam('a1') || '/m1.jpg'], 'kullanımdaki ses kuyruktan düştü');
delete from public.abc_events where id = tst.u('b2');
select tst.check(('abc:' || tst.fam('a1') || '/s1.m4a') = any (tst.trash()), 'son kayıt silinince ses kuyrukta');
delete from public.storage_trash;
update public.children set avatar = 'photo:' || tst.fam('a1') || '/p1.jpg' where id = tst.u('c1');
select tst.check(tst.trash() = '{}', 'hazır resimden fotoğrafa geçiş: kuyruk boş');
update public.children set name = 'Mira2' where id = tst.u('c1');
select tst.check(tst.trash() = '{}', 'ad değişince fotoğraf silinmez');
update public.children set avatar = 'photo:' || tst.fam('a1') || '/p2.jpg' where id = tst.u('c1');
select tst.check(tst.trash() = array['mail:' || tst.fam('a1') || '/p1.jpg'], 'eski çocuk fotoğrafı kuyrukta');
delete from public.storage_trash;
-- kuyruktaki fotoğraf geri yazılırsa kuyruktan düşer; silinmekteyken geri yazılamaz; sahiplenilen satır hemen yeniden verilmez
update public.children set avatar = 'kedi' where id = tst.u('c1');
update public.children set avatar = 'photo:' || tst.fam('a1') || '/p2.jpg' where id = tst.u('c1');
select tst.check(tst.trash() = '{}', 'geri yazılan fotoğraf kuyruktan düşer');
update public.children set avatar = 'kedi' where id = tst.u('c1');
set role service_role;
select tst.check((select count(*) from public.media_trash_take(10)) = 1, 'silinmek üzere alındı');
select tst.check((select count(*) from public.media_trash_take(10)) = 0, 'sahiplenilen satır 15 dakika yeniden verilmez');
reset role;
select tst.fails($$update public.children set avatar = 'photo:' || tst.fam('a1') || '/p2.jpg' where id = tst.u('c1')$$, 'silinmekte olan dosya geri yazılamaz', 'media_gone');
update public.storage_trash set claimed_at = now() - interval '20 minutes';
set role service_role;
select tst.check((select count(*) from public.media_trash_take(10)) = 1, 'süresi dolan satır yeniden denenir');
reset role;
delete from public.storage_trash;
-- aynı dosyayı kullanan iki kayıt: her silme kendi satırını yazar; biri düşse de öteki kalır
insert into public.messages (id, family_id, child_id, sender, sender_id, kind, media_path) values
  (tst.u('5a'), tst.fam('a1'), tst.u('c1'), 'parent', tst.u('a1'), 'image', tst.fam('a1') || '/ortak.jpg'),
  (tst.u('5b'), tst.fam('a1'), tst.u('c1'), 'parent', tst.u('a1'), 'image', tst.fam('a1') || '/ortak.jpg');
delete from public.messages where id = tst.u('5a');
delete from public.messages where id = tst.u('5b');
select tst.check(cardinality(tst.trash()) = 2, 'iki silme iki satır');
delete from public.storage_trash;
-- aile silinince basamaklı silinen kayıtların dosyaları
insert into public.messages (family_id, child_id, sender, sender_id, kind, media_path) values (tst.fam('a9'), tst.u('c9'), 'parent', tst.u('a9'), 'image', tst.fam('a9') || '/z.jpg');
insert into tst.kv values ('f9', tst.fam('a9')::text);
update public.profiles set avatar = 'photo:' || tst.fam('a9') || '/ebeveyn.jpg' where id = tst.u('a9');
insert into storage.objects (bucket_id, name, created_at) values
  ('mail', tst.fam('a9') || '/z.jpg', now() - interval '3 days'), ('abc', tst.fam('a9') || '/kayitsiz.m4a', now() - interval '3 days'),
  ('mail', tst.fam('a9') || '/yeni.jpg', now()), ('mail', tst.fam('a1') || '/kayitsiz.jpg', now() - interval '30 days'),
  ('verify', tst.u('d1') || '/belge.pdf', now() - interval '30 days');
select tst.check(public.media_orphans_queue() = 0, 'ailesi yaşayan klasör süpürülmez');
select tst.check(public.media_unlinked_count() = 1, 'kaydı olmayan dosya yalnız sayılır');
delete from public.families where id = (select v::uuid from tst.kv where k = 'f9');
select tst.check(('mail:' || (select v from tst.kv where k = 'f9') || '/z.jpg') = any (tst.trash()), 'aile silinince iletinin dosyası kuyrukta');
select tst.check(('mail:' || (select v from tst.kv where k = 'f9') || '/ebeveyn.jpg') = any (tst.trash()), 'aile silinince ebeveynin fotoğrafı kuyrukta');
select tst.check((select avatar = 'erkek' and family_id is null from public.profiles where id = tst.u('a9'))
  and not public.media_in_use('mail', (select v from tst.kv where k = 'f9') || '/ebeveyn.jpg'), 'ailesi silinen profil eski fotoğrafı kullanımda tutmaz');
select tst.check(public.media_orphans_queue() = 1, 'süpürme: ailesi silinmiş, 1 günden eski kayıtsız dosya');
select tst.check(not exists (select 1 from public.storage_trash where bucket = 'verify' or path like '%yeni.jpg'), 'belge kovası ve yeni dosya süpürülmez');
select tst.check(public.media_orphans_queue() = 0, 'aynı dosya ikinci kez kuyruğa girmez');
set role authenticated;
select tst.as_user('a1');
select tst.fails($$select public.media_trash_take(1)$$, 'kuyruk istemciye kapalı');
select tst.fails($$select public.media_trash_add('mail', 'x', tst.u('a1'))$$, 'kuyruğa istemci yazamaz');
reset role;
select tst.check((select not enabled from public.feature_flags where key = 'account_media_purge'), 'hesap silme bayrağı kapalı gelir');

-- ================================================================ 2. eşzamanlı değişiklik
insert into public.tasks (id, family_id, title, start_date, recurring, created_by) values (tst.u('71'), tst.fam('a1'), 'Diş', current_date - 3, true, tst.u('a1'));
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins) values (tst.u('71'), tst.u('c1'), tst.fam('a1'), 'easy', 5);
insert into public.completions (family_id, task_id, child_id, date, status) values (tst.fam('a1'), tst.u('71'), tst.u('c1'), current_date, 'pending');
set role authenticated;
select tst.as_user('a1');
select public.review_completion(p_task_id => tst.u('71'), p_child_id => tst.u('c1'), p_date => current_date, p_status => 'approved', p_note => 'Aferin', p_expected => 'pending');
select tst.as_user('a2');
select tst.fails($$select public.review_completion(p_task_id => tst.u('71'), p_child_id => tst.u('c1'), p_date => current_date, p_status => 'rejected', p_expected => 'pending')$$,
  'ikinci ebeveyn eski pencereden karar veremez', 'review_conflict');
select tst.check((select status = 'approved' and parent_note = 'Aferin' from public.completions where task_id = tst.u('71') and date = current_date), 'ilk karar ve not korunur');
select tst.fails($$select public.review_completion(p_task_id => tst.u('71'), p_child_id => tst.u('c1'), p_date => current_date - 1, p_status => 'approved', p_expected => 'pending')$$,
  'geri çekilmiş adım onaylanmaz', 'review_conflict');
select tst.check(not exists (select 1 from public.completions where task_id = tst.u('71') and date = current_date - 1), 'silinen kayıt yeniden oluşmaz');
select public.review_completion(tst.u('71'), tst.u('c1'), current_date - 1, 'approved');
select tst.check(exists (select 1 from public.completions where task_id = tst.u('71') and date = current_date - 1), 'eski uygulama (p_expected yok) eskisi gibi');
reset role;

insert into public.sun_stone_ledger (family_id, child_id, amount, reason, ref) values (tst.fam('a1'), tst.u('c1'), 100, 'goal', 'goal:test');
insert into public.rewards (id, family_id, title, cost) values (tst.u('91'), tst.fam('a1'), 'Park', 20);
set role authenticated;
select tst.as_user('a1');
select tst.fails($$select public.give_reward(p_child_id => tst.u('c1'), p_reward_id => tst.u('91'), p_expected_cost => 5)$$, 'fiyat değişti', 'price_changed', '20');
select tst.check((public.give_reward(p_child_id => tst.u('c1'), p_reward_id => tst.u('91'), p_expected_cost => 20) ->> 'request_id') is not null, 'doğru fiyatla verilir');
select tst.check((public.give_reward(tst.u('c1'), tst.u('91')) ->> 'request_id') is not null, 'eski uygulama fiyatsız verir');
reset role;

insert into public.messages (family_id, child_id, sender, kind, body, created_at) values
  (tst.fam('a1'), tst.u('c1'), 'child', 'text', 'eski', now() - interval '2 hours'), (tst.fam('a1'), tst.u('c1'), 'child', 'text', 'yeni', now());
update public.messages set created_at = now() - interval '2 hours' where body = 'eski';   -- eklemede saati sunucu yazar
set role authenticated;
select tst.as_user('a1');
select tst.check(public.mark_messages_read(p_child_id => tst.u('c1'), p_until => now() - interval '1 hour') = 1, 'yalnız gösterilen ileti okundu');
select tst.check(public.mark_messages_read(tst.u('c1')) = 1, 'eski çağrı kalanını okur');

-- görev + atamalar tek işlemde
select tst.check(public.family_tasks_save(jsonb_build_array(jsonb_build_object('id', tst.u('72'), 'task', jsonb_build_object('title', 'Oda', 'start_date', current_date),
  'children', jsonb_build_array(jsonb_build_object('child_id', tst.u('c1'), 'difficulty', 'easy', 'coins', 5)),
  'parents', jsonb_build_array(jsonb_build_object('user_id', tst.u('a2'), 'difficulty', 'easy'))))) = 1, 'yeni görev kaydedilir');
select tst.check((select title = 'Oda' and emoji = '⭐' and repeat_kind = 'daily' and created_by = tst.u('a1') from public.tasks where id = tst.u('72')), 'varsayılanlar');
select tst.check((select count(*) from public.parent_assignments where task_id = tst.u('72')) = 1, 'ebeveyn ataması');
select public.family_tasks_save(jsonb_build_array(jsonb_build_object('id', tst.u('72'), 'task', jsonb_build_object('title', 'Odanı topla'))));
select tst.check((select title from public.tasks where id = tst.u('72')) = 'Odanı topla' and (select count(*) from public.task_assignments where task_id = tst.u('72')) = 1
  and (select count(*) from public.parent_assignments where task_id = tst.u('72')) = 1, 'atama gönderilmeyince dokunulmaz');
select public.family_tasks_save(jsonb_build_array(jsonb_build_object('id', tst.u('72'), 'children', jsonb_build_array(jsonb_build_object('child_id', tst.u('c2'), 'difficulty', 'hard', 'coins', 9)))));
select tst.check((select array_agg(child_id) from public.task_assignments where task_id = tst.u('72')) = array[tst.u('c2')], 'atama A çocuğundan B çocuğuna taşındı');
select tst.fails($$select public.family_tasks_save(jsonb_build_array(jsonb_build_object('id', tst.u('72'), 'task', jsonb_build_object('title', 'Bozuk'),
  'children', jsonb_build_array(jsonb_build_object('child_id', tst.u('c9'), 'difficulty', 'easy', 'coins', 1)))))$$, 'başka ailenin çocuğu atanamaz');
select tst.check((select title from public.tasks where id = tst.u('72')) = 'Odanı topla'
  and (select array_agg(child_id) from public.task_assignments where task_id = tst.u('72')) = array[tst.u('c2')], 'hata her şeyi geri alır');
select tst.as_user('f2');
select tst.fails($$select public.family_tasks_save(jsonb_build_array(jsonb_build_object('id', tst.u('72'), 'task', jsonb_build_object('title', 'Yabancı', 'start_date', current_date))))$$, 'başka aile görevi değiştiremez');
select tst.as_user('a1');
select tst.check(public.parent_stone_balance() = 0, 'ebeveyn taş bakiyesi');
reset role;
insert into public.parent_stone_ledger (family_id, user_id, amount, reason, ref) select tst.fam('a1'), tst.u('a1'), 1, 'lesson', 'lesson|t|' || g from generate_series(1, 600) g;
set role authenticated;
select tst.check(public.parent_stone_balance() = 600, '500 hareketten fazlası da toplanır');
reset role;

-- oyun yedeği: sunucu saati
insert into auth.users (id, is_anonymous) values (tst.u('ee'), true);
update public.children set user_id = tst.u('ee') where id = tst.u('c1');
set role authenticated;
select tst.as_user('ee');
select tst.check(public.game_save_read() is null, 'yedek yok');
insert into tst.kv select 'g1', public.game_save_sync('{"v":1}') ->> 'updated_at';
select tst.check(public.game_save_read() ->> 'updated_at' = (select v from tst.kv where k = 'g1'), 'okunan zaman yazılanla aynı');
insert into tst.kv select 'g2', public.game_save_sync('{"v":2}', (select v::timestamptz from tst.kv where k = 'g1')) ->> 'updated_at';
select tst.check((select v from tst.kv where k = 'g2') is not null and public.game_save_get() = '{"v":2}', 'gördüğü kaydın üstüne yazar');
select tst.check((public.game_save_sync('{"v":9}', (select v::timestamptz from tst.kv where k = 'g1'))) @> '{"ok":false,"data":{"v":2}}', 'eski cihaz üstüne yazamaz, güncel kaydı alır');
select tst.check((public.game_save_sync('{"v":9}')) @> '{"ok":false}' and public.game_save_get() = '{"v":2}', 'hiç okumamış cihaz üstüne yazamaz');
select tst.as_user('a1');
select tst.fails($$select public.game_save_sync('{"v":3}')$$, 'ebeveyn oyun yedeği yazamaz');
reset role;

-- seans kaydı
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, consent_by)
  select tst.u('11'), m.clinic_id, m.id, tst.fam('a1'), tst.u('c1'), tst.u('a1') from public.clinicians m where m.id = tst.u('d1');
set role authenticated;
select tst.as_user('d1');
insert into tst.kv select 's1', public.clinic_session_create(jsonb_build_object('link_id', tst.u('11'), 'starts_at', date_trunc('hour', now()) + interval '3 days', 'duration_min', 45, 'kind', 'individual'))::json -> 'ids' ->> 0;
select public.clinic_session_record_save((select v::uuid from tst.kv where k = 's1'), '{"observation":"gözlem","worked":"çalışılan","attendees":["child"]}');
select tst.check(public.clinic_session_record_patch((select v::uuid from tst.kv where k = 's1'), '{"next_step":"sonraki"}') is not null, 'kısmi yazma');
select tst.check((select observation = 'gözlem' and worked = 'çalışılan' and next_step = 'sonraki' and attendees = '{child}' from public.clinic_session_records
  where session_id = (select v::uuid from tst.kv where k = 's1')), 'gönderilmeyen alanlar korunur');
select public.clinic_session_record_patch((select v::uuid from tst.kv where k = 's1'), '{"worked":""}');
select tst.check((select worked is null and observation = 'gözlem' from public.clinic_session_records where session_id = (select v::uuid from tst.kv where k = 's1')), 'boş metin alanı siler');
select tst.fails($$select public.clinic_session_record_patch((select v::uuid from tst.kv where k = 's1'), '{}')$$, 'boş istek');
select tst.fails($$select public.clinic_session_record_patch((select v::uuid from tst.kv where k = 's1'), '{"gozlem":"x"}')$$, 'tanınmayan alan');
select tst.as_user('d9');
select tst.fails($$select public.clinic_session_record_patch((select v::uuid from tst.kv where k = 's1'), '{"worked":"x"}')$$, 'başka klinik yazamaz');

-- yönetim
select tst.as_user('f1', 'aal2');
select public.admin_set_admin('f2@example.com', null, 'ayrıldı ekipten');
select tst.fails($$select public.admin_set_admin('f1@example.com', null, 'son sahip denemesi')$$, 'son sahip kaldırılamaz');
select tst.as_user('f2', 'aal2');
select tst.fails($$select public.admin_set_admin('f1@example.com', null, 'yetkisiz deneme')$$, 'yetkisi alınan sahip işlem yapamaz');
reset role;
insert into public.offer_code_pool (code, billing, batch, expires_at) values ('AYLIK1', 'monthly', 'ocak', now() + interval '60 days'), ('YILLIK1', 'yearly', 'ocak', now() + interval '60 days');
insert into public.clinician_verifications (clinician_id, profession, status, submitted_at) values (tst.u('d1'), 'psikolog', 'approved', now()), (tst.u('d9'), 'psikolog', 'approved', now());
insert into public.support_requests (id, ref, app, topic, email, message) values (tst.u('51'), 'D-TEST01', 'parent', 'bug', 'x@example.com', 'uzunca bir ileti metni');
insert into public.kvkk_requests (id, user_id, app, kind, status, answer_note) values (tst.u('61'), tst.u('a1'), 'parent', 'info', 'in_progress', 'iç not');
insert into tst.kv select 'su', updated_at::text from public.support_requests where id = tst.u('51');
set role authenticated;
select tst.as_user('f1', 'aal2');
select tst.check(public.admin_offer_codes_remove('ocak', 'yanlış yükleme', 'monthly') = 1, 'yalnız aylık parti silinir');
select tst.check((select count(*) from public.admin_verifications(null, 200, tst.u('d1'))) = 1, 'tek uzmanın başvuruları');
select public.admin_support_update(tst.u('51'), 'in_progress', '', 'ele alındı', null, (select v::timestamptz from tst.kv where k = 'su'));
reset role;
update public.support_requests set updated_at = now() + interval '1 second', status = 'new' where id = tst.u('51');
set role authenticated;
select tst.fails($$select public.admin_support_update(tst.u('51'), 'closed', '', 'eski pencere', null, (select v::timestamptz from tst.kv where k = 'su'))$$, 'eski pencere talebi kapatamaz', 'support_conflict');
select public.admin_support_update(tst.u('51'), 'closed', '', 'eski panel sürümü');
select public.admin_kvkk_request_update(tst.u('61'), 'answered', null, 'yanıtlandı e-postayla');
reset role;
select tst.check(exists (select 1 from public.offer_code_pool where code = 'YILLIK1'), 'yıllık parti kaldı');
select tst.check((select status = 'answered' and answer_note = 'iç not' from public.kvkk_requests where id = tst.u('61')), 'KVKK iç notu korunur');

-- ================================================================ 3. küçük düzeltmeler
select tst.check(position('current_date' in pg_get_functiondef('public.child_weekly_goal()'::regprocedure)) = 0
  and position('current_date' in pg_get_functiondef('public.claim_weekly_goal()'::regprocedure)) = 0
  and position('current_date' in pg_get_functiondef('public.weekly_goal(uuid)'::regprocedure)) = 0, 'haftalık hedef Türkiye gününe göre');
insert into public.clinic_invites (code, clinic_id, clinician_id, kind, created_at)
  select 'TESTKOD1', (select clinic_id from public.clinicians where id = tst.u('d1')), tst.u('d1'), 'family', now()
  union all select 'TESTKOD2', (select clinic_id from public.clinicians where id = tst.u('d9')), tst.u('d1'), 'family', now();
set role authenticated;
select tst.as_user('d1');
select tst.check((select sent from public.clinic_invite_stats(30) where clinician_id = tst.u('d1')) = 1, 'başka kliniğin daveti sayılmaz');
select tst.as_user('f1', 'aal2');
reset role;
update public.families set trial_days = 60, trial_started_at = now() - interval '10 days', bonus_until = null where id = tst.fam('a1');
set role authenticated;
select tst.as_user('f1', 'aal2');
select tst.check(round(extract(epoch from (public.admin_extend_trial(tst.fam('a1'), 10, 'destek talebi') ->> 'trial_ends_at')::timestamptz - now()) / 86400) = 60, 'misafir kartlı ailede 50 + 10 gün');
reset role;
update public.families set bonus_until = now() + interval '90 days' where id = tst.fam('a1');
set role authenticated;
select tst.check(round(extract(epoch from (public.admin_extend_trial(tst.fam('a1'), 10, 'destek talebi') ->> 'trial_ends_at')::timestamptz - now()) / 86400) = 100, 'davet ödülünün üstüne eklenir');
select tst.as_user('a1');
select tst.check((public.create_guest_pass() ->> 'code') ~ '^[A-HJ-NP-Z2-9]{8}$', 'misafir kartı kodu biçimi');
reset role;
insert into public.clinic_task_suggestions (link_id, clinic_id, family_id, child_id, title, status, created_by)
  select tst.u('11'), clinic_id, tst.fam('a1'), tst.u('c1'), x.t, x.s, tst.u('d1') from public.clinicians, (values ('Gönderilen', 'pending'), ('Taslak', 'draft')) x(t, s) where id = tst.u('d1');
select tst.check(jsonb_array_length(public.data_export_of(tst.u('a1')) -> 'uzman_onerileri') = 1, 'dökümde gönderilen öneri var, taslak yok');
select tst.check(public.data_export_of(tst.u('a1')) ?& array['uzman_raporlari', 'seans_saat_onerileri', 'cocuk_bildirim_ayarlari', 'bildirim_tercihleri', 'uzmanin_verdigi_dersler'], 'dökümün yeni bölümleri');
select tst.check(not (public.data_export_of(tst.u('d9')) ? 'uzman_onerileri'), 'ailesi olmayan uzmanın dökümünde aile bölümü yok');
select tst.check(exists (select 1 from jsonb_array_elements((public.ops_health()::jsonb) -> 'checks') c where c ->> 'key' = 'media_unlinked'), 'sağlıkta kaydı olmayan dosyalar');
