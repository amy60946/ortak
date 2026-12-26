-- Toplu öneri bildirimi ve "bir daha denedi" bildirimi (migrations/20261201110000_grouped_notifications.sql).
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
create or replace function tst.v(key text) returns text language sql as $$ select v from tst.kv where k = key $$;
-- bildirim sayısı (süper kullanıcı gözüyle)
create or replace function tst.n(u text, kind text) returns bigint language sql security definer as $$
  select count(*) from public.notifications where user_id = u::uuid and notifications.kind = n.kind $$;
grant usage on schema tst to anon, authenticated, service_role;
grant all on tst.kv to authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;

insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', false, '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000c1', true, '{}');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c001', public.my_family_id(), 'Nazlı', 'kedi'),
  ('00000000-0000-0000-0000-00000000c002', public.my_family_id(), 'Efe', 'kedi');
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, repeat_days, requires_review) values
  ('00000000-0000-0000-0000-000000007a01', public.my_family_id(), 'Dişlerini fırçala', public.tr_today() - 3, true, 'daily', '{}', true),
  ('00000000-0000-0000-0000-000000007a02', public.my_family_id(), 'Çantanı hazırla', public.tr_today() - 3, true, 'daily', '{}', true);
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins) values
  ('00000000-0000-0000-0000-000000007a01', '00000000-0000-0000-0000-00000000c001', public.my_family_id(), 'easy', 5),
  ('00000000-0000-0000-0000-000000007a02', '00000000-0000-0000-0000-00000000c001', public.my_family_id(), 'easy', 5);
insert into tst.kv select 'k1', code from public.create_invite_code('child', '00000000-0000-0000-0000-00000000c001');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.redeem_child_code(tst.v('k1'));
reset role;
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, consent_by)
  select x.l::uuid, m.clinic_id, m.id, c.family_id, c.id, '00000000-0000-0000-0000-0000000000a1'
  from public.clinicians m, public.children c,
    (values ('00000000-0000-0000-0000-0000000011a1', '00000000-0000-0000-0000-00000000c001'),
            ('00000000-0000-0000-0000-0000000011a2', '00000000-0000-0000-0000-00000000c002')) as x(l, ch)
  where m.id = '00000000-0000-0000-0000-0000000000d1' and c.id = x.ch::uuid;

-- ---------------------------------------------------------------------
-- 1. Rutin paketi (5 adım) + aynı eklemede kardeşe 2 adım → ebeveyne çocuk başına tek bildirim
-- ---------------------------------------------------------------------
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
insert into public.clinic_task_suggestions (link_id, clinic_id, family_id, child_id, title, emoji, difficulty, routine_group,
    routine_title, routine_icon, routine_position, routine_key, created_by)
  select l.id, l.clinic_id, l.family_id, l.child_id, 'Adım ' || g, '⭐', 'easy', '00000000-0000-0000-0000-0000000077a1'::uuid,
         'Güne hazır sabah', 'sunny-outline', g, 'morning', auth.uid()
  from public.clinic_links l, generate_series(1, 5) g where l.id = '00000000-0000-0000-0000-0000000011a1'
  union all
  select l.id, l.clinic_id, l.family_id, l.child_id, x, '📚', 'easy', null::uuid, null, null, null::int, null, auth.uid()
  from public.clinic_links l, unnest(array['Kitap oku', 'Masayı kur']) x where l.id = '00000000-0000-0000-0000-0000000011a2';
reset role;
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', 'clinic_suggestion') = 2, '1: 7 öneri, çocuk başına bir = 2 bildirim');
select tst.check((select title = 'Uzmanın Nazlı için rutin önerdi' and body = 'Güne hazır sabah · 5 adım'
                    and jsonb_array_length(data -> 'suggestion_ids') = 5 and data ->> 'routine_group' = '00000000-0000-0000-0000-0000000077a1'
                  from public.notifications where kind = 'clinic_suggestion' and child_id = '00000000-0000-0000-0000-00000000c001'),
  '1: rutin metni, beş kimlik, rutin grubu');
select tst.check((select title = 'Uzmanın Efe için 2 adım önerdi' and body in ('📚 Kitap oku · 📚 Masayı kur', '📚 Masayı kur · 📚 Kitap oku') and data ? 'suggestion_id'
                  from public.notifications where kind = 'clinic_suggestion' and child_id = '00000000-0000-0000-0000-00000000c002'),
  '1: karışık adımlar metni, eski suggestion_id alanı duruyor');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
insert into public.clinic_task_suggestions (link_id, clinic_id, family_id, child_id, title, emoji, difficulty, created_by)
  select l.id, l.clinic_id, l.family_id, l.child_id, 'Bitkiyi sula', '🌱', 'easy', auth.uid()
  from public.clinic_links l where l.id = '00000000-0000-0000-0000-0000000011a2';
insert into public.clinic_task_suggestions (link_id, clinic_id, family_id, child_id, title, difficulty, status, created_by)
  select l.id, l.clinic_id, l.family_id, l.child_id, 'Taslak', 'easy', 'draft', auth.uid()
  from public.clinic_links l where l.id = '00000000-0000-0000-0000-0000000011a2';
reset role;
select tst.check((select count(*) from public.notifications where kind = 'clinic_suggestion' and body = '🌱 Bitkiyi sula'
                    and title = 'Uzmanın Efe için adım önerdi') = 1, '1: tek öneri eskisi gibi');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', 'clinic_suggestion') = 3, '1: taslak bildirim üretmez');

-- ---------------------------------------------------------------------
-- 2. Ebeveyn paketi teker teker karara bağlar → uzmana tek bildirim (Moyo çağrısıyla hemen)
-- ---------------------------------------------------------------------
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
update public.clinic_task_suggestions set status = 'accepted', decided_at = now() where routine_position in (1, 2, 3, 4);
select tst.check((select read_at is null from public.notifications where kind = 'clinic_suggestion'
  and data ->> 'routine_group' = '00000000-0000-0000-0000-0000000077a1'), '2: son öneri beklerken paket açık');
update public.clinic_task_suggestions set status = 'declined', decided_at = now() where routine_position = 5;
select tst.check((select read_at is not null from public.notifications where kind = 'clinic_suggestion'
  and data ->> 'routine_group' = '00000000-0000-0000-0000-0000000077a1'), '2: son kararla paket okundu');
reset role;
select tst.check(tst.n('00000000-0000-0000-0000-0000000000d1', 'suggestion_decided') = 0, '2: kararlar sırada, uzmana henüz bildirim yok');
select tst.check((select count(*) from public.suggestion_decision_queue) = 5, '2: beş karar sırada');
set role authenticated;
select tst.fails($$select count(*) from public.suggestion_decision_queue$$, '2: sıra tablosu okunamaz');
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.family_suggestions_decided() = 0, '2: uzman hesabı ailenin sırasını boşaltamaz');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(public.family_suggestions_decided() = 1, '2: Moyo çağırınca tek bildirim');
reset role;
select tst.check((select title = 'Rutin kararı: Güne hazır sabah' and body = 'Nazlı · 4 eklendi, 1 eklenmedi'
                    and (data ->> 'accepted')::int = 4 and jsonb_array_length(data -> 'suggestion_ids') = 5
                  from public.notifications where kind = 'suggestion_decided'), '2: rutin kararı metni');
select tst.check((select count(*) from public.suggestion_decision_queue) = 0, '2: sıra boşaldı');

-- ---------------------------------------------------------------------
-- 3. Moyo çağırmazsa: süre işi gruplar (eski sürüm), tek karar eski metinle
-- ---------------------------------------------------------------------
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
update public.clinic_task_suggestions set status = 'accepted', decided_at = now() where title in ('Kitap oku', 'Masayı kur');
reset role;
select tst.check(public.suggestion_decisions_flush() = 0, '3: 2 dakikadan genç kararlar beklenir');
update public.suggestion_decision_queue set queued_at = now() - interval '3 minutes';
select tst.check(public.suggestion_decisions_flush() = 1, '3: süre işi iki kararı tek bildirimle gönderdi');
select tst.check((select count(*) from public.notifications where kind = 'suggestion_decided' and title = 'Ebeveyn 2 öneriye karar verdi'
                    and body = 'Efe · 2 eklendi') = 1, '3: karışık kararlar metni');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
update public.clinic_task_suggestions set status = 'declined', decided_at = now() where title = 'Bitkiyi sula';
select public.family_suggestions_decided();
reset role;
select tst.check((select count(*) from public.notifications where kind = 'suggestion_decided'
                    and title = 'Öneri şimdilik eklenmedi: Bitkiyi sula' and body = 'Efe') = 1, '3: tek karar eski metinle');

-- ---------------------------------------------------------------------
-- 4. Paylaşım bittiyse karar bildirimi yok
-- ---------------------------------------------------------------------
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
insert into public.clinic_task_suggestions (link_id, clinic_id, family_id, child_id, title, difficulty, created_by)
  select l.id, l.clinic_id, l.family_id, l.child_id, 'Son öneri', 'easy', auth.uid()
  from public.clinic_links l where l.id = '00000000-0000-0000-0000-0000000011a2';
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.revoke_clinic_link('00000000-0000-0000-0000-0000000011a2');
reset role;
update public.clinic_task_suggestions set status = 'declined' where title = 'Son öneri';
select tst.check((select count(*) from public.suggestion_decision_queue) = 0 and
                 (select count(*) from public.notifications where kind = 'suggestion_decided' and title like '%Son öneri%') = 0,
  '4: paylaşım bitince sıraya girmez');

-- ---------------------------------------------------------------------
-- 5. "Bir daha denedi" (Moyo Ebeveyn 3)
-- ---------------------------------------------------------------------
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_status('00000000-0000-0000-0000-000000007a01', public.tr_today(), 'pending');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.review_completion('00000000-0000-0000-0000-000000007a01', '00000000-0000-0000-0000-00000000c001', public.tr_today(), 'retry', 'Arka dişler');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_status('00000000-0000-0000-0000-000000007a02', public.tr_today(), 'pending');   -- gün tamamlanmadı (7a01 retry)
reset role;
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', 'day_complete') = 0, '5: tekrar denenecek adım varken gün tamamlanmadı');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_status('00000000-0000-0000-0000-000000007a01', public.tr_today(), 'pending');   -- bir daha denedi, günü de bitirdi
reset role;
select tst.check((select count(*) from public.notifications where kind = 'retry_done' and title = 'Nazlı bir daha denedi: Dişlerini fırçala'
                    and body = 'Onayını bekliyor. Bugünün adımları da bitti.' and push and (data ->> 'retry')::boolean) = 1, '5: ayrı bildirim, push açık (varsayılan)');
select tst.check((select count(*) from public.notifications where kind = 'day_complete' and push) = 0
                 and (select count(*) from public.notifications where kind = 'day_complete') = 1, '5: aynı anda gün bildirimi telefona gitmez, yalnız bu (gün özeti listede)');
select tst.check((select day_complete_on = public.tr_today() from public.children where id = '00000000-0000-0000-0000-00000000c001'),
  '5: gün yine tamamlandı sayılır');
select tst.check((select count(*) from public.notifications where kind = 'task_done' and title like '%Dişlerini fırçala%') = 1,
  '5: ikinci "Yaptım" ayrıca "adımı tamamladı" üretmez');
-- aynı adım aynı gün ikinci kez: yok
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.review_completion('00000000-0000-0000-0000-000000007a01', '00000000-0000-0000-0000-00000000c001', public.tr_today(), 'retry', 'Bir daha');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_status('00000000-0000-0000-0000-000000007a01', public.tr_today(), 'pending');
reset role;
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1', 'retry_done') = 1, '5: aynı adım ve gün için en çok bir');
-- ayar
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(public.parent_notification_prefs()::jsonb @> '{"step_done": true, "day_complete": true, "tips": true, "retry_done": true}',
  '5: yeni ayar varsayılan açık');
select tst.check(public.parent_notification_prefs_set('retry_done', false)::jsonb ->> 'retry_done' = 'false', '5: ayar kapanır');
select public.review_completion('00000000-0000-0000-0000-000000007a02', '00000000-0000-0000-0000-00000000c001', public.tr_today(), 'retry', null);
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_status('00000000-0000-0000-0000-000000007a02', public.tr_today(), 'pending');
reset role;
select tst.check((select count(*) from public.notifications where kind = 'retry_done' and not push) = 1,
  '5: ayar kapalıyken bildirim yalnız uygulama içi');

-- ---------------------------------------------------------------------
-- 6. "inci" metni
-- ---------------------------------------------------------------------
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.review_completion('00000000-0000-0000-0000-000000007a02', '00000000-0000-0000-0000-00000000c001', public.tr_today(), 'approved', null);
reset role;
select tst.check((select count(*) from public.notifications where kind = 'task_approved' and body = '+5 tane inci kazandın.') = 1,
  '6: çocuğa "inci" metni');
select tst.check((select count(*) from public.notifications where body like '%coin%') = 0, '6: hiçbir bildirimde "coin" yok');
