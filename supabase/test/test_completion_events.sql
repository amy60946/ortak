-- Tamamlama iz kaydı (migrations/20261130100000_completion_events.sql): her durum değişimi bir olay; "Geri al" satırı siler ama iz kalır;
-- not güncellemesi olay yazmaz; silme zinciri (adım, çocuk, aile) hatasız ve olaysız; yalnız aile ve bağlı uzman okur, kimse yazamaz.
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
-- Yalnız YETKİ hatası sayılır (başka hata testi geçirmez)
create or replace function tst.denied(sql text, msg text) returns void language plpgsql as $$
begin
  begin
    execute sql;
  exception when insufficient_privilege then
    raise notice 'ok (yetki yok): % → %', msg, sqlerrm;
    return;
  end;
  raise exception 'TEST BAŞARISIZ (yetki hatası bekleniyordu): %', msg;
end $$;
-- Bir adımın bir günündeki olaylar, sırayla: "olay/kim/eski>yeni" (çağıranın yetkisiyle okur: RLS geçerli)
create or replace function tst.ev(p_task uuid, p_day date default current_date) returns text language sql stable as $$
  select coalesce(string_agg(e.event || '/' || e.actor || '/' || coalesce(e.old_status, '-') || '>' || coalesce(e.new_status, '-'),
                             ' ' order by e.id), '')
    from public.completion_events e where e.task_id = p_task and e.day = p_day
$$;
create or replace function tst.n(p_where text default 'true') returns integer language plpgsql as $$
declare n integer;
begin
  execute 'select count(*) from public.completion_events where ' || p_where into n;
  return n;
end $$;
create table if not exists tst.kv (k text primary key, v integer);
grant usage on schema tst to authenticated, anon;
grant all on tst.kv to authenticated;
grant execute on all functions in schema tst to authenticated, anon;

-- a1 Anne (Efe: cihazı c1; Ela: cihazsız), e1 başka aile (Can), d1 bağlı klinik (yalnız Efe), d9 bağlantısız klinik
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000c1', true, '{}'),
  ('00000000-0000-0000-0000-0000000000e1', false, '{"nickname":"Yabancı"}'),
  ('00000000-0000-0000-0000-0000000000d1', false, '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  ('00000000-0000-0000-0000-0000000000d9', false, '{"account":"clinician","clinic_name":"Başka","name":"Dr. Can"}');
insert into public.family_subscriptions (family_id, plan)
  select family_id, 'premium' from public.profiles where id in ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000e1');
set role authenticated;

-- ---------------------------------------------------------------- kurulum
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c0de', public.my_family_id(), 'Efe', 'kedi'),
  ('00000000-0000-0000-0000-00000000c0d2', public.my_family_id(), 'Ela', 'kedi');
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, requires_review) values
  ('00000000-0000-0000-0000-000000007a51', public.my_family_id(), 'Odanı topla', current_date - 3, true, 'daily', true),
  ('00000000-0000-0000-0000-000000007a52', public.my_family_id(), 'Dişlerini fırçala', current_date - 3, true, 'daily', true),
  ('00000000-0000-0000-0000-000000007a53', public.my_family_id(), 'Su iç', current_date - 3, true, 'daily', false),
  ('00000000-0000-0000-0000-000000007a54', public.my_family_id(), 'Çantanı hazırla', current_date - 3, true, 'daily', true),
  ('00000000-0000-0000-0000-000000007a55', public.my_family_id(), 'Kitap oku', current_date - 3, true, 'daily', true);
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins) values
  ('00000000-0000-0000-0000-000000007a51', '00000000-0000-0000-0000-00000000c0de', public.my_family_id(), 'medium', 10),
  ('00000000-0000-0000-0000-000000007a52', '00000000-0000-0000-0000-00000000c0de', public.my_family_id(), 'easy', 5),
  ('00000000-0000-0000-0000-000000007a53', '00000000-0000-0000-0000-00000000c0de', public.my_family_id(), 'easy', 5),
  ('00000000-0000-0000-0000-000000007a54', '00000000-0000-0000-0000-00000000c0de', public.my_family_id(), 'easy', 5),
  ('00000000-0000-0000-0000-000000007a55', '00000000-0000-0000-0000-00000000c0d2', public.my_family_id(), 'easy', 5);
create temp table codes as select * from public.create_invite_code('child', '00000000-0000-0000-0000-00000000c0de');
grant select on codes to authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.redeem_child_code((select code from codes));

select tst.as_user('00000000-0000-0000-0000-0000000000e1');
insert into public.children (id, family_id, name, avatar) values ('00000000-0000-0000-0000-00000000c0e1', public.my_family_id(), 'Can', 'kedi');
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, requires_review) values
  ('00000000-0000-0000-0000-000000007ae1', public.my_family_id(), 'Bitkiyi sula', current_date - 3, true, 'daily', true);
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins) values
  ('00000000-0000-0000-0000-000000007ae1', '00000000-0000-0000-0000-00000000c0e1', public.my_family_id(), 'easy', 5);

reset role;
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, consent_by)
  select '00000000-0000-0000-0000-0000000011a1', m.clinic_id, m.id, c.family_id, c.id, '00000000-0000-0000-0000-0000000000a1'
  from public.clinicians m, public.children c where m.id = '00000000-0000-0000-0000-0000000000d1' and c.id = '00000000-0000-0000-0000-00000000c0de';
select tst.check((select count(*) from public.completion_events) = 0, 'başlangıçta olay yok (geçmiş doldurulmaz)');
set role authenticated;

-- ---------------------------------------------------------------- 1. Yaptım → Geri al → Yaptım
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_status('00000000-0000-0000-0000-000000007a51', current_date, 'pending');
select tst.check(tst.n() = 0, 'çocuk cihazı olay tablosunu okuyamaz (politika yok)');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(tst.ev('00000000-0000-0000-0000-000000007a51') = 'done/child/->pending', 'Yaptım → done (çocuk); ebeveyn okur');
select tst.check((select family_id = public.my_family_id() and child_id = '00000000-0000-0000-0000-00000000c0de' and day = current_date
                         and decline_reason is null and at > now() - interval '1 minute' from public.completion_events),
  'olay satırı: aile, çocuk, gün, zaman');

select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_status('00000000-0000-0000-0000-000000007a51', current_date, 'pending');
select public.child_set_status('00000000-0000-0000-0000-000000007a51', current_date, 'assigned');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check((select count(*) from public.completions where task_id = '00000000-0000-0000-0000-000000007a51') = 0, 'Geri al: tamamlama satırı silinir');
select tst.check(tst.ev('00000000-0000-0000-0000-000000007a51') = 'done/child/->pending undo/child/pending>-',
  'Geri al → undo olayı kalır; ikinci kez basılan Yaptım (durum aynı) olay yazmaz');

select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_status('00000000-0000-0000-0000-000000007a51', current_date, 'pending');

-- ---------------------------------------------------------------- 2. Tekrar dene → yeniden Yaptım; not; onay; karar geri alma; ret
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.review_completion('00000000-0000-0000-0000-000000007a51', '00000000-0000-0000-0000-00000000c0de', current_date, 'retry', 'Yatağı da topla');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_status('00000000-0000-0000-0000-000000007a51', current_date, 'pending');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(tst.ev('00000000-0000-0000-0000-000000007a51') =
  'done/child/->pending undo/child/pending>- done/child/->pending retry/parent/pending>retry redo/child/retry>pending',
  'Tekrar dene → retry (ebeveyn); sonra Yaptım → redo (çocuk)');

insert into tst.kv values ('n', tst.n());
with u as (update public.completions set parent_note = 'Aferin', motivation = 2
            where task_id = '00000000-0000-0000-0000-000000007a51' returning 1)
  select tst.check((select count(*) from u) = 1, 'ebeveyn notu ve motivasyonu günceller');
select tst.check(tst.n() = (select v from tst.kv where k = 'n'), 'not / motivasyon güncellemesi olay yazmaz');

select public.review_completion(p_task_id => '00000000-0000-0000-0000-000000007a51', p_child_id => '00000000-0000-0000-0000-00000000c0de',
  p_date => current_date, p_status => 'approved', p_note => 'Harika', p_motivation => 4, p_stones => 2);
select public.review_completion('00000000-0000-0000-0000-000000007a51', '00000000-0000-0000-0000-00000000c0de', current_date, 'approved', 'Çok iyi');
select tst.check(tst.n() = (select v from tst.kv where k = 'n') + 1, 'onay bir olay; aynı durumla yeniden karar (yalnız not) olay yazmaz');
select public.review_completion('00000000-0000-0000-0000-000000007a51', '00000000-0000-0000-0000-00000000c0de', current_date, 'pending');
select public.review_completion('00000000-0000-0000-0000-000000007a51', '00000000-0000-0000-0000-00000000c0de', current_date, 'rejected', 'Yarın birlikte');
select tst.check(tst.ev('00000000-0000-0000-0000-000000007a51') =
  'done/child/->pending undo/child/pending>- done/child/->pending retry/parent/pending>retry redo/child/retry>pending '
  || 'approve/parent/pending>approved reopen/parent/approved>pending reject/parent/pending>rejected',
  'onay → approve, karar geri alma → reopen, ret → reject (hepsi ebeveyn)');
reset role;
select tst.check((select string_agg(column_name, ',' order by ordinal_position) from information_schema.columns
                   where table_schema = 'public' and table_name = 'completion_events')
                 = 'id,family_id,child_id,task_id,day,event,actor,old_status,new_status,decline_reason,at',
  'serbest metin (not, başlık) ve kişi kimliği sütunu yok');
set role authenticated;

-- ---------------------------------------------------------------- 3. Yapamam + neden (oyun iki çağrı yapar)
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_status('00000000-0000-0000-0000-000000007a52', current_date, 'declined');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(tst.ev('00000000-0000-0000-0000-000000007a52') = 'decline/child/->declined', 'Yapamam → decline (çocuk)');
select tst.check((select decline_reason is null from public.completion_events where task_id = '00000000-0000-0000-0000-000000007a52'), 'neden henüz yok');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_decline_reason('00000000-0000-0000-0000-000000007a52', current_date, 'hard');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check((select count(*) = 1 and min(decline_reason) = 'hard' from public.completion_events where task_id = '00000000-0000-0000-0000-000000007a52'),
  'neden aynı decline satırına işlenir (yeni satır yok)');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.child_set_decline_reason('00000000-0000-0000-0000-000000007a52', current_date, 'no_time');
select public.child_set_status('00000000-0000-0000-0000-000000007a52', current_date, 'assigned');
select public.child_set_status('00000000-0000-0000-0000-000000007a52', current_date, 'declined');
select public.child_set_status('00000000-0000-0000-0000-000000007a52', current_date, 'pending');
select tst.fails($$select public.child_set_decline_reason('00000000-0000-0000-0000-000000007a52', current_date, 'other')$$, 'Yapamam kaydı yokken neden yazılamaz');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(tst.ev('00000000-0000-0000-0000-000000007a52') =
  'decline/child/->declined undo/child/declined>- decline/child/->declined done/child/declined>pending',
  'Yapamam geri alınır (undo, eski durum declined); yeniden Yapamam; vazgeçip Yaptım → done (eski durum declined)');
select tst.check((select string_agg(coalesce(decline_reason, '-'), ' ' order by id) from public.completion_events
                   where task_id = '00000000-0000-0000-0000-000000007a52') = 'no_time - - -',
  'değişen neden ilk decline satırında; geri alınınca da kalır; sonraki olaylara taşınmaz');

-- ---------------------------------------------------------------- 4. incelemesiz adım: çocuğun Yaptım'ı doğrudan onaylıdır
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select tst.check(public.child_set_status('00000000-0000-0000-0000-000000007a53', current_date, 'pending') = 'approved', 'incelemesiz adım approved yazılır');
select tst.fails($$select public.child_set_status('00000000-0000-0000-0000-000000007a53', current_date, 'assigned')$$, 'onaylı kayıt geri alınamaz');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(tst.ev('00000000-0000-0000-0000-000000007a53') = 'done/child/->approved', 'çocuğun incelemesiz Yaptım''ı done sayılır (approve değil)');

-- ---------------------------------------------------------------- 5. ebeveynin doğrudan yazımı; oturumsuz sunucu işi
insert into public.completions (family_id, task_id, child_id, date, status)
  values (public.my_family_id(), '00000000-0000-0000-0000-000000007a54', '00000000-0000-0000-0000-00000000c0de', current_date - 1, 'pending');
delete from public.completions where task_id = '00000000-0000-0000-0000-000000007a54' and date = current_date - 1;
select tst.check(tst.ev('00000000-0000-0000-0000-000000007a54', current_date - 1) = 'done/parent/->pending undo/parent/pending>-',
  'ebeveyn çocuk adına işaretler / siler: aynı olaylar, kim = parent');
reset role;
select tst.as_user(null);
insert into public.completions (family_id, task_id, child_id, date, status)
  select family_id, '00000000-0000-0000-0000-000000007a54', '00000000-0000-0000-0000-00000000c0de', current_date - 2, 'approved'
    from public.children where id = '00000000-0000-0000-0000-00000000c0de';
select tst.check(tst.ev('00000000-0000-0000-0000-000000007a54', current_date - 2) = 'approve/system/->approved', 'oturumsuz yazım: kim = system');
-- İleride eklenecek bir durum bu tetikleyici güncellenmeden gelirse tamamlama yazımı bozulmaz: olay other
alter table public.completions drop constraint completions_status_check;
update public.completions set status = 'paused' where task_id = '00000000-0000-0000-0000-000000007a54' and date = current_date - 2;
select tst.check(tst.ev('00000000-0000-0000-0000-000000007a54', current_date - 2) = 'approve/system/->approved other/system/approved>paused',
  'bilinmeyen durum: olay other, yazım bozulmaz');
update public.completions set status = 'approved' where task_id = '00000000-0000-0000-0000-000000007a54' and date = current_date - 2;
alter table public.completions add constraint completions_status_check check (status in ('pending', 'approved', 'declined', 'rejected', 'retry'));
set role authenticated;

-- ---------------------------------------------------------------- 6. kim okur, kim yazar
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.review_completion('00000000-0000-0000-0000-000000007a55', '00000000-0000-0000-0000-00000000c0d2', current_date, 'approved');
select tst.check(tst.ev('00000000-0000-0000-0000-000000007a55') = 'approve/parent/->approved', 'kayıt yokken ebeveyn onayı → approve');
select tst.as_user('00000000-0000-0000-0000-0000000000e1');
select public.review_completion('00000000-0000-0000-0000-000000007ae1', '00000000-0000-0000-0000-00000000c0e1', current_date, 'approved');
select public.review_completion('00000000-0000-0000-0000-000000007ae1', '00000000-0000-0000-0000-00000000c0e1', current_date - 1, 'rejected', 'Olmadı');
select tst.check(tst.n() = 2 and tst.n('family_id <> public.my_family_id()') = 0, 'başka aile yalnız kendi olaylarını görür');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(tst.n() = 19 and tst.n($$child_id = '00000000-0000-0000-0000-00000000c0e1'$$) = 0, 'aile kendi 19 olayını görür (Efe 18 + Ela 1), öteki aileninkini görmez');

select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(tst.n($$child_id = '00000000-0000-0000-0000-00000000c0de'$$) = 18, 'bağlı uzman paylaşılan çocuğun olaylarını okur');
select tst.check(tst.n($$child_id <> '00000000-0000-0000-0000-00000000c0de'$$) = 0, 'paylaşılmayan kardeşi ve başka aileyi okuyamaz');
select tst.as_user('00000000-0000-0000-0000-0000000000d9');
select tst.check(tst.n() = 0, 'bağlantısı (rızası) olmayan klinik okuyamaz');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select tst.check(tst.n() = 0, 'çocuk cihazı okuyamaz');

-- kimse elle ekleyemez, değiştiremez, silemez (ebeveyn, çocuk cihazı, bağlı uzman)
do $$
declare u uuid;
begin
  foreach u in array array['00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000d1']::uuid[] loop
    perform tst.as_user(u);
    perform tst.denied($q$insert into public.completion_events (family_id, child_id, task_id, day, event, actor, new_status)
      select family_id, id, null, current_date, 'approve', 'parent', 'approved' from public.children limit 1$q$, 'elle olay eklenemez: ' || u);
    perform tst.denied($q$update public.completion_events set event = 'approve'$q$, 'olay değiştirilemez: ' || u);
    perform tst.denied($q$delete from public.completion_events$q$, 'olay silinemez: ' || u);
  end loop;
end $$;
select tst.fails($$select public.completions_events_trigger()$$, 'tetikleyici işlevi çağrılamaz');
set role anon;
select tst.denied($$select count(*) from public.completion_events$$, 'anon okuyamaz');
select tst.denied($$insert into public.completion_events (family_id, child_id, day, event, actor, new_status)
  values (gen_random_uuid(), gen_random_uuid(), current_date, 'done', 'child', 'pending')$$, 'anon yazamaz');
reset role;
select tst.check((select relrowsecurity from pg_class where oid = 'public.completion_events'::regclass), 'olay tablosunda RLS açık');
select tst.check(not has_table_privilege('authenticated', 'public.completion_events', 'INSERT, UPDATE, DELETE, TRUNCATE')
                 and has_table_privilege('authenticated', 'public.completion_events', 'SELECT')
                 and not has_table_privilege('anon', 'public.completion_events', 'SELECT'),
  'yetkiler: giriş yapan yalnız okur, anon hiçbir şey yapamaz');
select tst.check(not has_function_privilege('authenticated', 'public.completions_events_trigger()', 'execute')
                 and not has_function_privilege('anon', 'public.completions_events_trigger()', 'execute'), 'tetikleyici işlevi istemciye kapalı');
select tst.check(exists (select 1 from pg_trigger where tgrelid = 'public.completion_events'::regclass and tgname = 'finite_time_guard'),
  'sonsuz tarih koruması takılı');

-- paylaşım (rıza) bitince uzman okuyamaz
update public.clinic_links set status = 'revoked', revoked_at = now() where id = '00000000-0000-0000-0000-0000000011a1';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(tst.n() = 0, 'rıza geri alınınca uzman okuyamaz');

-- ---------------------------------------------------------------- 7. silme zinciri: hatasız, "undo" yazmadan
-- adım silinir: tamamlamaları zincirleme silinir; olayları kalır, adım bağı boşalır
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
delete from public.tasks where id in ('00000000-0000-0000-0000-000000007a51', '00000000-0000-0000-0000-000000007a53');
select tst.check((select count(*) from public.completions where child_id = '00000000-0000-0000-0000-00000000c0de') = 2,
  'adım silinince tamamlamaları da silindi (kalan: öteki iki adımınki)');
select tst.check(tst.n() = 19 and tst.n('task_id is null') = 9 and tst.n($$event = 'undo'$$) = 3,
  'adım silme: olay sayısı aynı (yeni undo yok), 8 + 1 olayın adım bağı boşaldı');
-- çocuk silinir: tamamlamaları ve olayları da
delete from public.children where id = '00000000-0000-0000-0000-00000000c0d2';
select tst.check(tst.n() = 18 and tst.n($$child_id = '00000000-0000-0000-0000-00000000c0d2'$$) = 0, 'çocuk silinince olayları da silinir, hata yok');
-- aile silinir (hesap silme): hepsi
select tst.as_user('00000000-0000-0000-0000-0000000000e1');
select public.delete_account();
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.delete_account();
reset role;
select tst.check((select count(*) from public.completion_events) = 0 and (select count(*) from public.completions) = 0
                 and (select count(*) from public.profiles) = 0,
  'hesap (aile) silinince olaylar ve tamamlamalar kalmaz, hata yok');
select 'TAMAMLAMA İZ KAYDI TESTLERİ GEÇTİ' as sonuc;
