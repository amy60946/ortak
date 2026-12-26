-- Rutinin bütün saatlerini kaydırma (Moyo, Oguz isteği 26 Aralık 2026; akislar.md "Çocuğa hatırlatma"): family_tasks_save yalnız
-- `reminder` + `day_part` gönderir. Çocuğun o gün işaretlediği adım, onay ve taşlar değişmez; ele alınmış adıma ikinci hatırlatma gitmez.
set timezone to 'Europe/Istanbul';   -- current_date = hatırlatmanın Türkiye günü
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

-- a1 ebeveyn, a3 başka ailenin ebeveyni, c1 çocuk cihazı
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a3', false, '{"nickname":"Komşu"}'),
  ('00000000-0000-0000-0000-0000000000c1', true, '{}');
insert into tst.kv select 'fid', family_id::text from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
insert into public.children (id, family_id, name, avatar)
  values ('00000000-0000-0000-0000-00000000c001', (select v::uuid from tst.kv where k = 'fid'), 'Nazlı', 'kedi');

-- her gün: aynı rutinde 08:00, 08:20, 08:40, 09:30
insert into public.tasks (id, family_id, title, description, start_date, recurring, repeat_kind, requires_review, reminder, day_part,
                          routine_id, routine_title, routine_icon, routine_position)
select ('00000000-0000-0000-0000-0000000000f' || n)::uuid, (select v::uuid from tst.kv where k = 'fid'), 'Adım ' || n, 'Not ' || n,
       current_date - 7, true, 'daily', true, saat, 'morning', '00000000-0000-0000-0000-00000000aa01', 'Sabah rutini', 'sun', n::smallint
  from (values (1, '08:00'), (2, '08:20'), (3, '08:40'), (4, '09:30')) as x (n, saat);
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins)
select t.id, '00000000-0000-0000-0000-00000000c001', t.family_id, 'easy', 5 from public.tasks t;

select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'ccode', code from public.create_invite_code('child', '00000000-0000-0000-0000-00000000c001');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.redeem_child_code((select v from tst.kv where k = 'ccode'));
select public.register_push_token('c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1', 'child', 'ios');
-- çocuk bugün iki adımı işaretler; ebeveyn birini onaylar, öteki onay bekler
select public.child_set_status('00000000-0000-0000-0000-0000000000f1', current_date, 'pending');
select public.child_set_status('00000000-0000-0000-0000-0000000000f2', current_date, 'pending');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.review_completion('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-00000000c001', current_date, 'approved');
select public.parent_set_child_push('00000000-0000-0000-0000-00000000c001', true, '21:00', '07:00', false);

create table tst.once as select to_jsonb(c) - 'updated_at' as j from public.completions c;
create table tst.gorev as select to_jsonb(t) - 'reminder' - 'day_part' - 'updated_at' as j from public.tasks t;
create table tst.atama as select to_jsonb(a) as j from public.task_assignments a;
create table tst.saat as select (now() at time zone 'Europe/Istanbul')::date as gun;

-- 08:40 adımının hatırlatması kaydırmadan önce gider
select tst.check(public.child_reminders_run(((select gun from tst.saat) + time '08:45') at time zone 'Europe/Istanbul') = 1, 'kaydırmadan önce bir hatırlatma');

-- bütün saatler 30 dakika ileri, tek kayıtta
select tst.check(public.family_tasks_save((select jsonb_agg(jsonb_build_object('id', t.id, 'task',
         jsonb_build_object('reminder', to_char(t.reminder::time + interval '30 minutes', 'HH24:MI'), 'day_part', 'morning')))
         from public.tasks t)) = 4, 'dört adım tek kayıtta');
select tst.check((select string_agg(reminder, ' ' order by reminder) from public.tasks) = '08:30 08:50 09:10 10:00', 'saatler birlikte kaydı, aralar aynı');
select tst.check((select count(*) from public.completions) = 2
  and not exists (select 1 from public.completions c where to_jsonb(c) - 'updated_at' not in (select j from tst.once)), 'işaretler, onay ve taşlar aynen durur');
select tst.check(not exists (select 1 from public.tasks t where to_jsonb(t) - 'reminder' - 'day_part' - 'updated_at' not in (select j from tst.gorev)), 'adımın başka alanı değişmez');
select tst.check((select count(*) from public.task_assignments a where to_jsonb(a) in (select j from tst.atama)) = 4, 'atamalar aynı');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select tst.check((select string_agg(status, ' ' order by reminder) from public.child_tasks(current_date, current_date)) = 'approved pending assigned assigned', 'çocuk aynı durumları görür');

-- hatırlatma: o gün hatırlatılan rutine yeni saatlerinde ikinci kez gitmez; ertesi gün yeni saatte gider
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(public.child_reminders_run(((select gun from tst.saat) + time '09:15') at time zone 'Europe/Istanbul') = 0, 'aynı adıma ikinci hatırlatma yok');
select tst.check(public.child_reminders_run(((select gun from tst.saat) + time '09:35') at time zone 'Europe/Istanbul') = 0, 'eski saatte gitmez');
select tst.check(public.child_reminders_run(((select gun from tst.saat) + time '10:01') at time zone 'Europe/Istanbul') = 0, 'son adımın yeni saatinde de ikinci hatırlatma yok');
select tst.check(public.child_reminders_run(((select gun + 1 from tst.saat) + time '08:25') at time zone 'Europe/Istanbul') = 0, 'ertesi gün eski saatte gitmez');
select tst.check(public.child_reminders_run(((select gun + 1 from tst.saat) + time '08:35') at time zone 'Europe/Istanbul') = 1, 'ertesi gün yeni saatte gider');

-- gün dışı saat yazılamaz; biri geçersizse hiçbiri değişmez
select tst.fails($$select public.family_tasks_save('[{"id":"00000000-0000-0000-0000-0000000000f1","task":{"reminder":"23:50"}},
  {"id":"00000000-0000-0000-0000-0000000000f2","task":{"reminder":"30:20"}}]')$$, 'geçersiz saat reddedilir');
select tst.check((select string_agg(reminder, ' ' order by reminder) from public.tasks) = '08:30 08:50 09:10 10:00', 'hata olunca hiçbiri değişmedi');
