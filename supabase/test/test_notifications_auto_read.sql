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
  (tst.u('d1'), false, '{"account":"clinician","practice":"clinic","clinic_name":"Mavi","name":"Dr. Ece"}'),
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
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  (tst.u('d2'), false, '{"account":"clinician","practice":"solo","name":"Ada","clinic_name":"Ada"}');

-- Aynı kullanıcı, uygulama ve türde farklı bir olay da kutuda kalsın.
-- Önce gerçek üreticinin bir satırını doğrula. Sonra o satırın silinmediğini ve okunduğunu denetle.
create or replace function tst.expect(k text, expected int, who text default null, match_data jsonb default '{}')
returns void language plpgsql security definer as $$
declare
  u uuid;
  row_ public.notifications;
  total int;
  unread int;
  other jsonb;
begin
  foreach u in array case when who is null then array[tst.u('a1'),tst.u('a2')] else array[tst.u(who)] end loop
    select count(*), count(*) filter (where read_at is null) into total, unread
      from public.notifications where user_id = u and kind = k and title <> 'Kontrol' and data @> match_data;
    perform tst.check(total >= 1 and unread = expected, format('%s %s okunmamış %s (beklenen %s)', u,k,unread,expected));
    if expected = 1 and not exists (select 1 from public.notifications where user_id = u and kind = k and title = 'Kontrol') then
      select * into strict row_ from public.notifications
        where user_id = u and kind = k and title <> 'Kontrol' and data @> match_data and read_at is null;
      other := case
        when k in ('task_done','task_declined','retry_done','day_complete') then jsonb_build_object('date',public.tr_today()-2)
        when k = 'clinic_suggestion' then jsonb_build_object('suggestion_id',tst.u('ff'),'suggestion_ids',jsonb_build_array(tst.u('ff')))
        when k = 'message' then jsonb_build_object('message_id',tst.u('ff'))
        when k = 'report_shared' then jsonb_build_object('report_id',tst.u('ff'))
        when k = 'nudge' then jsonb_build_object('ref','başka','code','başka')
        when k like 'session_%' then jsonb_build_object('session_id',tst.u('ff'))
        else jsonb_build_object('request_id',tst.u('ff')) end;
      insert into public.notifications(user_id,app,kind,title,data,family_id,child_id)
        values(u,row_.app,k,'Kontrol',row_.data || other,row_.family_id,row_.child_id);
    end if;
    perform tst.check(exists (select 1 from public.notifications where user_id = u and kind = k
      and title = 'Kontrol' and read_at is null), k || ' diğer kayıt açık');
  end loop;
end $$;

set role authenticated;
select tst.as_user(tst.u('c1'));
select public.child_set_status(tst.id('tR'),public.tr_today(),'declined');
select tst.expect('task_declined',1);
select public.child_set_status(tst.id('tR'),public.tr_today(),'assigned');
select tst.expect('task_declined',0);

select public.child_set_status(tst.id('tR'),public.tr_today(),'pending');
select tst.expect('task_done',1);
select public.child_set_status(tst.id('tA'),public.tr_today(),'pending');
select tst.expect('day_complete',1);
reset role;
-- Motorun zaman penceresini beklemeden aynı ref biçimini kullan.
insert into public.notifications(user_id,app,kind,title,data,family_id)
  select tst.u('a1'),'parent','nudge','Onay',jsonb_build_object('nudge','review_waiting','ref',id::text),family_id
  from public.completions where task_id = tst.id('tR');
select tst.expect('nudge',1,'a1');
set role authenticated;
select tst.as_user(tst.u('a1'));
select public.review_completion(tst.id('tR'),tst.id('mira'),public.tr_today(),'retry','Tekrar dene');
select tst.expect('task_done',0,null,jsonb_build_object('task_id',tst.id('tR')));
select tst.expect('task_done',1,null,jsonb_build_object('task_id',tst.id('tA')));
select tst.expect('day_complete',0);
select tst.expect('nudge',0,'a1');
select tst.as_user(tst.u('c1'));
select public.child_set_status(tst.id('tR'),public.tr_today(),'pending');
select tst.expect('retry_done',1);
select tst.as_user(tst.u('a2'));
select public.review_completion(tst.id('tR'),tst.id('mira'),public.tr_today(),'approved');
select tst.expect('retry_done',0);
reset role;

-- Diğer görev aynı çocuk ve gün için açık kalır.
insert into public.task_assignments(task_id,child_id,family_id,difficulty,coins)
  values(tst.id('tE'),tst.id('mira'),tst.id('fam'),'easy',5);
set role authenticated;
select tst.as_user(tst.u('c1'));
select public.child_set_status(tst.id('tE'),public.tr_today(),'pending');
select tst.expect('task_done',1,null,jsonb_build_object('task_id',tst.id('tE')));
select tst.as_user(tst.u('a1'));
select public.review_completion(tst.id('tE'),tst.id('mira'),public.tr_today(),'rejected');
select tst.expect('task_done',0,null,jsonb_build_object('task_id',tst.id('tE')));
select tst.expect('task_done',1,null,jsonb_build_object('task_id',tst.id('tA')));

select tst.as_user(tst.u('c1'));
insert into tst.kv select 'rq',public.request_reward(tst.u('b1'))->>'request_id';
select tst.expect('reward_request',1);
select tst.as_user(tst.u('a1'));
select public.decide_reward_request(tst.id('rq'),false);
select tst.expect('reward_request',0);

select tst.as_user(tst.u('c1'));
insert into tst.kv select 'rq2',public.request_reward(tst.u('b1'))->>'request_id';
select tst.expect('reward_request',1);
select tst.as_user(tst.u('a2'));
select public.decide_reward_request(tst.id('rq2'),true);
select tst.expect('reward_request',0);

select tst.as_user(tst.u('c1'));
select public.child_send_message('text','Merhaba');
select tst.expect('message',1);
select tst.as_user(tst.u('a2'));
select public.mark_messages_read(tst.id('mira'));
-- yalnız okuyan ebeveynin (a2) posta bildirimi kapanır; öteki ebeveyn çocuğun mesajını henüz görmedi
select tst.expect('message',0,'a2');
select tst.expect('message',1,'a1');
insert into public.messages(id,family_id,child_id,sender,sender_id,kind,body)
  values(tst.u('aa'),tst.id('fam'),tst.id('mira'),'parent',auth.uid(),'text','Merhaba Mira');
select tst.expect('message',1,'c1');
select tst.as_user(tst.u('c1'));
select public.mark_messages_read();
select tst.expect('message',0,'c1');

select tst.as_user(tst.u('d1'));
insert into public.clinic_task_suggestions(link_id,clinic_id,family_id,child_id,title,difficulty,created_by)
  select id,clinic_id,family_id,child_id,'Adım ' || g,'easy',auth.uid()
  from public.clinic_links cross join generate_series(1,2) g where id = tst.id('L1');
select tst.expect('clinic_suggestion',1);
select tst.as_user(tst.u('a1'));
update public.clinic_task_suggestions set status = 'accepted', decided_at = now() where title = 'Adım 1';
select tst.expect('clinic_suggestion',1);
update public.clinic_task_suggestions set status = 'declined', decided_at = now() where title = 'Adım 2';
select tst.expect('clinic_suggestion',0);

select tst.as_user(tst.u('d1'));
-- Plan yayınından gelen bildirim yalnız link_id taşır.
insert into public.clinic_task_suggestions(link_id,clinic_id,family_id,child_id,title,difficulty,status,created_by)
  select id,clinic_id,family_id,child_id,'Taslak öneri','easy','draft',auth.uid()
  from public.clinic_links where id = tst.id('L1');
select public.care_plan_publish(tst.id('L1'));
select tst.expect('clinic_suggestion',1,null,jsonb_build_object('link_id',tst.id('L1')));
select tst.as_user(tst.u('a2'));
update public.clinic_task_suggestions set status = 'declined', decided_at = now() where title = 'Taslak öneri';
select tst.expect('clinic_suggestion',0,null,jsonb_build_object('link_id',tst.id('L1')));

select tst.as_user(tst.u('d1'));
insert into tst.kv select 'report',public.clinic_report_share(tst.id('L1'),'Ev rutini',null,null,
  '{"v":1,"child":{"name":"Mira"},"sections":[{"type":"text","body":"Haftalık özet."}]}'::jsonb)::text;
select tst.expect('report_shared',1);
select tst.as_user(tst.u('a1'));
select public.family_report(tst.id('report'));
select tst.expect('report_shared',0);

select tst.as_user(tst.u('d2'));
insert into tst.kv select 'code2',public.clinician_personal_code();
select tst.as_user(tst.u('d1'));
insert into tst.kv select 'team',public.clinic_member_request(tst.v('code2'))->>'id';
select tst.expect('team_request',1,'d2');
select tst.as_user(tst.u('d2'));
select public.clinic_member_respond(tst.id('team'),false);
select tst.expect('team_request',0,'d2');
reset role;

insert into public.clinic_invites(code,clinic_id,clinician_id,kind)
  select 'ABCDEF',clinic_id,id,'family' from public.clinicians where id = tst.u('d1');
insert into public.notifications(user_id,app,kind,title,data) values
  (tst.u('d1'),'clinic','nudge','Davet','{"nudge":"invite_expiring","ref":"ABCDEF","code":"ABCDEF"}');
select tst.expect('nudge',1,'d1');
set role authenticated;
select tst.as_user(tst.u('a1'));
select public.claim_clinic_invite('ABCDEF');
select tst.expect('nudge',0,'d1');
select public.family_decline_invite('ABCDEF');
select tst.check(tst.unread(tst.u('d1'),'invite_declined') = 1,'yeni ret haberi açık');

select tst.as_user(tst.u('d1'));
insert into tst.kv select 'wait',public.clinic_waitlist_save(tst.id('L1'),'Salı')::text;
insert into tst.kv select 'offer',public.clinic_waitlist_offer(tst.id('wait'),now()+interval '5 days',45,null,12)::text;
select tst.expect('session_offer',1);
select tst.as_user(tst.u('a1'));
select public.family_offer_respond(tst.id('offer'),false);
select tst.expect('session_offer',0);

select tst.as_user(tst.u('d1'));
insert into tst.kv select 's1',public.clinic_session_create(jsonb_build_object('link_id',tst.id('L1'),
  'starts_at',now()+interval '6 days','visible_to_family',true))->'ids'->>0;
select tst.expect('session_scheduled',1);
select tst.as_user(tst.u('a2'));
select public.family_session_respond(tst.id('s1'),'unavailable');
select tst.expect('session_scheduled',0);
select tst.expect('session_family_response',1,'d1');
select tst.as_user(tst.u('d1'));
select public.clinic_session_update(tst.id('s1'),jsonb_build_object('starts_at',now()+interval '7 days'));
select tst.expect('session_family_response',0,'d1');
select tst.expect('session_changed',1);
select tst.as_user(tst.u('a1'));
select public.family_session_respond(tst.id('s1'),'ok');
select tst.expect('session_changed',0);
insert into tst.kv select 'q1',public.family_session_change_request(tst.id('s1'),
  jsonb_build_array(jsonb_build_object('date',public.tr_today()+3,'time','11:00')))->>'id';
select tst.expect('session_change_requested',1,'d1');
select tst.as_user(tst.u('d1'));
select public.clinic_session_request_answer(tst.id('q1'),'keep');
select tst.expect('session_change_requested',0,'d1');
insert into tst.kv select 's2',public.clinic_session_create(jsonb_build_object('link_id',tst.id('L1'),
  'starts_at',now()+interval '9 days','visible_to_family',true))->'ids'->>0;
select tst.expect('session_scheduled',1);
select public.clinic_session_delete(tst.id('s2'));
select tst.expect('session_scheduled',0);
select tst.check(tst.unread(tst.u('a1'),'session_cancelled') = 1,'iptal haberi açık');
reset role;
select tst.check(not has_function_privilege('anon','public.notifications_auto_read()','execute')
  and not has_function_privilege('authenticated','public.notifications_auto_read()','execute'),'tetikleyici istemciye kapalı');
select 'BAŞARILI: bildirimler yalnız ilgili aksiyonla okundu' as sonuc;
