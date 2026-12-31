-- Uçtan uca akış: Moyo Oyun'un sunucuya yazdığı her ileti Moyo'ya (ebeveynlere) bildirim + okunabilir kayıt olarak
-- gelir; Moyo'nun kayıtları rızalı paylaşımda uzmana (Moyo Mercek) akar (17 Aralık 2026, "Oyundaki iletilerin moyoya
-- eksiksiz gelmesini sağla"). Oyunun çağırdığı işlevler: game-app claude/stoic-cannon-zxjgma (1.0.0 (46) mağaza derlemesi)
-- SupabaseGameService ve ilgili sınıflar. Harita: sozlesme/akislar.md 7 "Oyun → Moyo → uzman akış haritası".
-- Yeni davranış (migrations/20261217100000_game_messages_complete.sql):
--   * çocuk "Geri al" (child_set_status … 'assigned') → ebeveynlere task_undone; eski okunmamış task_done / task_declined /
--     retry_done okundu sayılır (Moyo'da artık olmayan bir onay beklemesin)
--   * çocuk ödül isteğini geri çekti (cancel_reward_request) → ebeveynlere reward_canceled; eski reward_request okundu
--   * çocuk "Yapamam" nedenini yazdı (child_set_decline_reason) → ebeveynin task_declined bildiriminin metni nedeni söyler
\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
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
create table if not exists tst.kv (k text primary key, v text);
create or replace function tst.v(key text) returns text language sql stable as $$ select v from tst.kv where k = key $$;
create or replace function tst.id(key text) returns uuid language sql stable as $$ select v::uuid from tst.kv where k = key $$;
create or replace function tst.u(x text) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-0000000000' || x)::uuid $$;
-- süper kullanıcı gözüyle bildirim sayısı ve son satır
create or replace function tst.n(u uuid, k text) returns bigint language sql security definer as $$
  select count(*) from public.notifications where user_id = u and kind = k $$;
create or replace function tst.unread(u uuid, k text) returns bigint language sql security definer as $$
  select count(*) from public.notifications where user_id = u and kind = k and read_at is null $$;
create or replace function tst.last(u uuid, k text) returns public.notifications language sql security definer as $$
  select * from public.notifications where user_id = u and kind = k order by created_at desc, id desc limit 1 $$;
grant usage on schema tst to anon, authenticated, service_role;
grant all on tst.kv to authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;

-- ---------------------------------------------------------------- kurulum
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  (tst.u('a1'), false, '{"nickname":"Anne"}'),
  (tst.u('a2'), false, '{"nickname":"Baba"}'),
  (tst.u('d1'), false, '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  (tst.u('c1'), true, '{}');
update public.profiles set family_id = (select family_id from public.profiles where id = tst.u('a1')) where id = tst.u('a2');
insert into tst.kv values
  ('fam', (select family_id::text from public.profiles where id = tst.u('a1'))),
  ('mira', '00000000-0000-0000-0000-00000000c001'), ('efe', '00000000-0000-0000-0000-00000000c002'),
  ('L1', '00000000-0000-0000-0000-0000000011a1'),
  ('tR', '00000000-0000-0000-0000-000000007a01'),   -- incelemeli adım
  ('tA', '00000000-0000-0000-0000-000000007a02'),   -- incelemesiz adım
  ('tE', '00000000-0000-0000-0000-000000007a03');   -- Efe'nin adımı (paylaşılmamış çocuk)
insert into public.children (id, family_id, name, avatar) values
  (tst.id('mira'), tst.id('fam'), 'Mira', 'tavşan'), (tst.id('efe'), tst.id('fam'), 'Efe', 'kedi');
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, requires_review) values
  (tst.id('tR'), tst.id('fam'), 'Dişini fırçala', public.tr_today() - 3, true, 'daily', true),
  (tst.id('tA'), tst.id('fam'), 'Çantanı hazırla', public.tr_today() - 3, true, 'daily', false),
  (tst.id('tE'), tst.id('fam'), 'Kitap oku', public.tr_today() - 3, true, 'daily', true);
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins) values
  (tst.id('tR'), tst.id('mira'), tst.id('fam'), 'easy', 5),
  (tst.id('tA'), tst.id('mira'), tst.id('fam'), 'easy', 5),
  (tst.id('tE'), tst.id('efe'), tst.id('fam'), 'easy', 5);
insert into public.rewards (id, family_id, title, cost) values ('00000000-0000-0000-0000-0000000000b1', tst.id('fam'), 'Parkta 30 dakika', 1);
-- Mira'nın cihazı koda bağlanır (oyun: redeem_child_code)
set role authenticated;
select tst.as_user(tst.u('a1'));
insert into tst.kv select 'kod', code from public.create_invite_code('child', tst.id('mira'));
select tst.as_user(tst.u('c1'));
select public.redeem_child_code(tst.v('kod'));
reset role;
select tst.check(tst.n(tst.u('a1'), 'device_linked') = 1 and tst.n(tst.u('a2'), 'device_linked') = 1,
                 'cihaz bağlandı → iki ebeveyne device_linked');
-- rızalı paylaşım: yalnız Mira
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, consent_by)
  select tst.id('L1'), m.clinic_id, m.id, tst.id('fam'), tst.id('mira'), tst.u('a1') from public.clinicians m where m.id = tst.u('d1');
insert into tst.kv values ('day', public.tr_today()::text);

-- =====================================================================
-- A. Oyun → Moyo
-- =====================================================================
set role authenticated;
select tst.as_user(tst.u('c1'));

-- A1. "Yaptım" (incelemeli) → task_done, Moyo'da onay bekler
select tst.check(public.child_set_status(tst.id('tR'), tst.v('day')::date, 'pending') = 'pending', 'oyun: Yaptım → pending');
reset role;
select tst.check(tst.n(tst.u('a1'), 'task_done') = 1 and tst.n(tst.u('a2'), 'task_done') = 1, 'A1 iki ebeveyne task_done');
select tst.check((tst.last(tst.u('a1'), 'task_done')).data ->> 'task_id' = tst.v('tR')
             and (tst.last(tst.u('a1'), 'task_done')).data ->> 'status' = 'pending'
             and (tst.last(tst.u('a1'), 'task_done')).child_id = tst.id('mira'), 'A1 bildirim verisi: adım, durum, çocuk');
select tst.check((tst.last(tst.u('a1'), 'task_done')).push = not ((tst.last(tst.u('a1'), 'task_done')).data ? 'routine_id'), 'A1 tek adım varsayılanda telefona gider, rutin adımı yalnız listede');
set role authenticated;
select tst.as_user(tst.u('a1'));
select tst.check((select status from public.completions where task_id = tst.id('tR') and child_id = tst.id('mira') and date = tst.v('day')::date) = 'pending',
                 'A1 Moyo onay bekleyen kaydı okur');

-- A2. "Geri al" → kayıt silinir, ebeveynlere task_undone; eski task_done okundu sayılır
select tst.as_user(tst.u('c1'));
select tst.check(public.child_set_status(tst.id('tR'), tst.v('day')::date, 'assigned') = 'assigned', 'oyun: Geri al');
reset role;
select tst.check(tst.n(tst.u('a1'), 'task_undone') = 1 and tst.n(tst.u('a2'), 'task_undone') = 1, 'A2 iki ebeveyne task_undone');
select tst.check((tst.last(tst.u('a1'), 'task_undone')).data ->> 'undone' = 'pending'
             and (tst.last(tst.u('a1'), 'task_undone')).data ->> 'task_id' = tst.v('tR'), 'A2 neyin geri alındığı veride');
select tst.check(tst.unread(tst.u('a1'), 'task_done') = 0 and tst.unread(tst.u('a2'), 'task_done') = 0,
                 'A2 artık onay beklemeyen adımın "Onayını bekliyor" bildirimi okundu sayılır');
select tst.check(not (tst.last(tst.u('a1'), 'task_undone')).push, 'A2 geri alma, adım bildirimi ayarına uyar (varsayılan yalnız uygulama içi)');
select tst.check(not exists (select 1 from public.completions where task_id = tst.id('tR') and date = tst.v('day')::date), 'A2 kayıt silindi');

-- A3. "Yapamam" + neden → task_declined, metin nedeni söyler; Moyo nedeni okur
set role authenticated;
select tst.as_user(tst.u('c1'));
select tst.check(public.child_set_status(tst.id('tR'), tst.v('day')::date, 'declined') = 'declined', 'oyun: Yapamam');
select public.child_set_decline_reason(tst.id('tR'), tst.v('day')::date, 'hard');
reset role;
select tst.check(tst.n(tst.u('a1'), 'task_declined') = 1 and tst.n(tst.u('a2'), 'task_declined') = 1, 'A3 iki ebeveyne task_declined');
select tst.check((tst.last(tst.u('a1'), 'task_declined')).body like '%zor geldi%'
             and (tst.last(tst.u('a2'), 'task_declined')).data ->> 'reason' = 'hard', 'A3 bildirim nedeni söyler (metin + veri)');
set role authenticated;
select tst.as_user(tst.u('a2'));
select tst.check((select decline_reason from public.completions where task_id = tst.id('tR') and child_id = tst.id('mira') and date = tst.v('day')::date) = 'hard',
                 'A3 Moyo nedeni kayıttan okur');
-- neden sonradan değişirse metin de değişir; nedensiz "Yapamam" eski metinde kalır
select tst.as_user(tst.u('c1'));
select public.child_set_decline_reason(tst.id('tR'), tst.v('day')::date, 'no_time');
reset role;
select tst.check((tst.last(tst.u('a1'), 'task_declined')).body like '%vakti yoktu%' and tst.n(tst.u('a1'), 'task_declined') = 1,
                 'A3 neden değişince aynı bildirim güncellenir, yeni satır yok');

-- A4. "Yapamam"ı geri al → task_undone (declined)
set role authenticated;
select tst.as_user(tst.u('c1'));
select public.child_set_status(tst.id('tR'), tst.v('day')::date, 'assigned');
reset role;
select tst.check((tst.last(tst.u('a1'), 'task_undone')).data ->> 'undone' = 'declined' and tst.n(tst.u('a1'), 'task_undone') = 2
             and tst.unread(tst.u('a1'), 'task_declined') = 0, 'A4 Yapamam geri alındı → task_undone, eski task_declined okundu');

-- A5. "Tekrar dene" → çocuk yeniden "Yaptım" → retry_done (task_done değil)
set role authenticated;
select tst.as_user(tst.u('c1'));
select public.child_set_status(tst.id('tR'), tst.v('day')::date, 'pending');
select tst.as_user(tst.u('a1'));
select public.review_completion(tst.id('tR'), tst.id('mira'), tst.v('day')::date, 'retry', 'Dişlerin arkasını da fırçala');
reset role;
select tst.check(exists (select 1 from public.notifications n join public.children c on c.user_id = n.user_id
                          where c.id = tst.id('mira') and n.kind = 'task_retry'), 'A5 çocuğa task_retry');
select tst.check(tst.n(tst.u('a1'), 'task_done') = 2, 'A5 ilk Yaptım bildirimi (2. task_done)');
set role authenticated;
select tst.as_user(tst.u('c1'));
select tst.check((select status from public.child_tasks(tst.v('day')::date, tst.v('day')::date) where task_id = tst.id('tR')) = 'retry',
                 'A5 oyun tekrar dene durumunu ve notu alır');
select public.child_set_status(tst.id('tR'), tst.v('day')::date, 'pending');
reset role;
select tst.check(tst.n(tst.u('a1'), 'retry_done') = 1 and tst.n(tst.u('a1'), 'task_done') = 2, 'A5 bir daha denedi → retry_done, task_done tekrarlanmaz');

-- A6. incelemesiz adım "Yaptım" → doğrudan onay + inci; geri alınamaz (ebeveyn kararı sayılır)
set role authenticated;
select tst.as_user(tst.u('c1'));
select tst.check(public.child_set_status(tst.id('tA'), tst.v('day')::date, 'pending') = 'approved', 'A6 incelemesiz adım doğrudan onaylanır');
reset role;
select tst.check((tst.last(tst.u('a1'), 'task_done')).body like '%5 tane inci%', 'A6 task_done inciyi söyler');
set role authenticated;
select tst.as_user(tst.u('c1'));
select tst.fails($$select public.child_set_status(tst.id('tA'), tst.v('day')::date, 'assigned')$$, 'A6 onaylanmış adım oyundan geri alınamaz');

-- A7. Posta: çocuk mesajı → message
select public.child_send_message('text', 'Anne bugün çok eğlendim');
reset role;
select tst.check(tst.n(tst.u('a1'), 'message') = 1 and tst.n(tst.u('a2'), 'message') = 1, 'A7 çocuğun mesajı → iki ebeveyne message');

-- A8. Ödül isteği → reward_request; geri çekme → reward_canceled, istek kartı ve eski bildirim kapanır
set role authenticated;
select tst.as_user(tst.u('c1'));
insert into tst.kv select 'rq', (public.request_reward('00000000-0000-0000-0000-0000000000b1') ->> 'request_id');
reset role;
select tst.check(tst.n(tst.u('a1'), 'reward_request') = 1 and (tst.last(tst.u('a1'), 'reward_request')).data ->> 'request_id' = tst.v('rq'),
                 'A8 ödül isteği → reward_request (istek kimliğiyle)');
set role authenticated;
select tst.as_user(tst.u('c1'));
select public.cancel_reward_request(tst.id('rq'));
reset role;
select tst.check(tst.n(tst.u('a1'), 'reward_canceled') = 1 and tst.n(tst.u('a2'), 'reward_canceled') = 1
             and (tst.last(tst.u('a1'), 'reward_canceled')).data ->> 'request_id' = tst.v('rq')
             and (tst.last(tst.u('a1'), 'reward_canceled')).title like '%geri çekti%', 'A8 geri çekme → reward_canceled');
select tst.check(tst.unread(tst.u('a1'), 'reward_request') = 0, 'A8 geri çekilen isteğin bildirimi okundu sayılır');
select tst.check(not (tst.last(tst.u('a1'), 'reward_canceled')).push, 'A8 geri çekme yalnız uygulama içi');
set role authenticated;
select tst.as_user(tst.u('a1'));
select tst.check((select status from public.reward_requests where id = tst.id('rq')) = 'canceled', 'A8 Moyo isteği geri çekilmiş okur');
select tst.fails($$select public.decide_reward_request(tst.id('rq'), true)$$, 'A8 geri çekilen isteğe karar verilemez');

-- =====================================================================
-- B. Moyo → uzman (rızalı paylaşım yalnız Mira)
-- =====================================================================
-- B1. ebeveyn incelemesi (onay + motive etme zorluğu + not) → uzman okur; iz kaydı uzmana açık
select public.review_completion(tst.id('tR'), tst.id('mira'), tst.v('day')::date, 'approved', 'Harikaydı', 2, 1);
select tst.as_user(tst.u('d1'));
select tst.check((select status || '|' || motivation || '|' || coalesce(parent_note, '') from public.completions
                   where task_id = tst.id('tR') and child_id = tst.id('mira') and date = tst.v('day')::date) = 'approved|2|Harikaydı',
                 'B1 uzman tamamlamayı, motivasyonu ve notu okur');
select tst.check((select array_agg(event order by id)::text from public.completion_events where child_id = tst.id('mira') and task_id = tst.id('tR'))
                 = '{done,undo,decline,undo,done,retry,redo,approve}', 'B1 uzman iz kaydını eksiksiz okur (geri almalar dahil)');
select tst.check((select decline_reason from public.completion_events where child_id = tst.id('mira') and event = 'decline') = 'no_time',
                 'B1 iz kaydında Yapamam nedeni');
select tst.check(not exists (select 1 from public.messages) and not exists (select 1 from public.reward_requests),
                 'B1 posta ve ödül istekleri uzmana kapalı');
select tst.check(not exists (select 1 from public.completions where child_id = tst.id('efe')), 'B1 paylaşılmayan kardeşin kaydı uzmana kapalı');

-- B2. davranış kaydı (abc_events) → uzmana abc_event + okuma
select tst.as_user(tst.u('a1'));
insert into public.abc_events (family_id, child_id, behavior) values (tst.id('fam'), tst.id('mira'), 'Ekranı kapatınca ağladı');
reset role;
select tst.check(tst.n(tst.u('d1'), 'abc_event') = 1, 'B2 davranış kaydı → uzmana abc_event');
set role authenticated;
select tst.as_user(tst.u('d1'));
select tst.check((select count(*) from public.abc_events where child_id = tst.id('mira')) = 1, 'B2 uzman davranış kaydını okur');

-- B3. hedef davranış (uzman) → aileye target_behavior_added; olay bildirimi → uzmana behavior_incident; "bugün olmadı" uzmana açık
insert into public.clinic_target_behaviors (id, clinic_id, link_id, title, log_types, started_at)
  values ('00000000-0000-0000-0000-0000000080b1', public.my_clinic_id(), tst.id('L1'), 'Ağlama', '{frequency}', now() - interval '10 days');
reset role;
select tst.check(tst.n(tst.u('a1'), 'target_behavior_added') = 1, 'B3 hedef davranış → ebeveyne target_behavior_added');
set role authenticated;
select tst.as_user(tst.u('a2'));
select public.family_incident_report(tst.id('L1'), '00000000-0000-0000-0000-0000000080b1', now(), 2);
select public.family_behavior_none(tst.id('L1'), '00000000-0000-0000-0000-0000000080b1', public.tr_today() - 1, true);
reset role;
select tst.check(tst.n(tst.u('d1'), 'behavior_incident') = 1, 'B3 olay → uzmana behavior_incident');
set role authenticated;
select tst.as_user(tst.u('d1'));
select tst.check((select count(*) from public.behavior_incidents where link_id = tst.id('L1')) = 1
             and (select count(*) from public.behavior_none_days where link_id = tst.id('L1')) = 1, 'B3 uzman olayı ve "bugün olmadı"yı okur');

-- B4. ebeveyn öneriye karar verir → uzmana suggestion_decided
insert into public.clinic_task_suggestions (link_id, clinic_id, family_id, child_id, title, emoji, difficulty, created_by)
  values (tst.id('L1'), public.my_clinic_id(), tst.id('fam'), tst.id('mira'), 'Su iç', '💧', 'easy', auth.uid());
reset role;
select tst.check(tst.n(tst.u('a1'), 'clinic_suggestion') = 1, 'B4 öneri → ebeveyne clinic_suggestion');
set role authenticated;
select tst.as_user(tst.u('a1'));
update public.clinic_task_suggestions set status = 'declined', decided_at = now() where link_id = tst.id('L1');
select public.family_suggestions_decided();   -- Moyo kararlardan sonra çağırır (kararlar uzmana tek bildirimde)
reset role;
select tst.check(tst.n(tst.u('d1'), 'suggestion_decided') = 1, 'B4 karar → uzmana suggestion_decided');

-- B5. paylaşım durdurulunca uzmana clinic_revoked ve kayıtlar kapanır
set role authenticated;
select tst.as_user(tst.u('a1'));
select public.revoke_clinic_link(tst.id('L1'));
reset role;
select tst.check(tst.n(tst.u('d1'), 'clinic_revoked') = 1, 'B5 durdurma → uzmana clinic_revoked');
set role authenticated;
select tst.as_user(tst.u('d1'));
select tst.check(not exists (select 1 from public.completions where child_id = tst.id('mira'))
             and not exists (select 1 from public.completion_events where child_id = tst.id('mira'))
             and not exists (select 1 from public.abc_events where child_id = tst.id('mira'))
             and not exists (select 1 from public.behavior_incidents), 'B5 durdurunca uzman hiçbir kaydı okuyamaz');
reset role;
