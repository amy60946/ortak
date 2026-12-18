\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create table if not exists tst.kv (k text primary key, v text);
create or replace function tst.v(key text) returns text language sql stable as $$ select v from tst.kv where k = key $$;
create or replace function tst.id(key text) returns uuid language sql stable as $$ select v::uuid from tst.kv where k = key $$;
create or replace function tst.u(x text) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-0000000000' || x)::uuid $$;

-- Yalnız beklenen iş hatasını kabul et. Eksik işlev veya sütun testi geçiremez.
create function tst.fails(stmt text, expected text, msg text) returns void language plpgsql as $$
begin
  begin
    execute stmt;
  exception when others then
    if sqlstate <> expected then raise; end if;
    raise notice 'ok: %', msg;
    return;
  end;
  raise exception 'Hata bekleniyordu: %', msg;
end $$;

-- Sadece bildirim dağıtımını tüm alıcılar üzerinden denetleyen yardımcılar yetkili.
-- Her türün son denetiminden sonraki satırlar, yinelenen ve fazladan alıcılar dahil.
create function tst.sent(event_kind text, destination text default 'parent', payload jsonb default '{}')
returns void language plpgsql security definer set search_path = '' as $$
declare
  recipients uuid[] := case destination when 'parent' then array[tst.u('a1'),tst.u('a2')]
    when 'child' then array[tst.u('c1')] when 'clinic' then array[tst.u('d1')]
    when 'anne' then array[tst.u('a1')] end;
  last_id bigint;
  matches boolean;
begin
  select max(id), array_agg(user_id order by user_id) = recipients
    and bool_and(app = case when destination = 'anne' then 'parent' else destination end
                 and read_at is null and coalesce(data,'{}') @> payload)
  into last_id, matches from public.notifications
  where kind = event_kind and id > coalesce(tst.v('son_'||event_kind)::bigint,0);
  perform tst.check(matches, 'Okunmamış bildirim ve alıcılar doğru · '||event_kind);
  insert into tst.kv values ('son_'||event_kind,last_id::text)
    on conflict (k) do update set v = excluded.v;
end $$;

create function tst.closed(event_kind text) returns boolean language sql security definer set search_path = '' as $$
  select count(distinct user_id) = 2 and bool_and(read_at is not null)
  from public.notifications where app = 'parent' and kind = event_kind
    and user_id in (tst.u('a1'), tst.u('a2'))
$$;
grant usage on schema tst to authenticated;
grant all on tst.kv to authenticated;
grant execute on all functions in schema tst to authenticated;

-- A. Kayıt tetikleyicisi aileleri ve iki ayrı uzman çalışma alanını kurar.
-- Tek işlem boyunca Türkiye günü ve now() sabit kalır.
begin;
set local time zone 'Europe/Istanbul';
insert into auth.users(id,is_anonymous,raw_user_meta_data) values
  (tst.u('a1'),false,'{"nickname":"Anne"}'),
  (tst.u('a2'),false,'{"nickname":"Baba"}'),
  (tst.u('a3'),false,'{"nickname":"Komşu"}'),
  (tst.u('c1'),true,'{}'),
  (tst.u('d1'),false,'{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  (tst.u('d2'),false,'{"account":"clinician","clinic_name":"Yeşil","name":"Dr. Can"}'),
  (tst.u('f1'),false,'{"nickname":"Destek"}');
insert into public.admin_users(user_id,role) values (tst.u('f1'),'owner');
set local role authenticated;
select tst.as_user(tst.u('a1'));
insert into tst.kv values ('aile',public.my_family_id()::text);
insert into tst.kv select 'davet',code from public.create_invite_code('parent',null);
select tst.as_user(tst.u('a2'));
select tst.check(public.my_family_id() <> tst.id('aile'),'Başlangıçta aileler ayrı');
-- ParentApp CodeEntry önce uzman kodu olasılığını eler.
select tst.check(public.claim_clinic_invite(tst.v('davet'))->>'reason'='not_found','Aile kodu uzman daveti değil');
select tst.check(public.join_family(tst.v('davet'))->>'family_id' = tst.v('aile'),'Baba aileye katıldı');
select tst.sent('parent_joined','anne',jsonb_build_object('profile_id',tst.u('a2')));
select tst.check(public.my_family_id() = tst.id('aile') and
  (select count(*) from public.profiles where family_id=tst.id('aile'))=2,'Ailede iki ebeveyn var');
select tst.as_user(tst.u('a1'));
insert into public.children(id,family_id,name,avatar) values (tst.u('b1'),tst.id('aile'),'Mira','kedi');
insert into tst.kv select 'cihaz',code from public.create_invite_code('child',tst.u('b1'));
select tst.as_user(tst.u('c1'));
select tst.check(public.redeem_child_code(tst.v('cihaz'))->>'child_id'=tst.u('b1')::text,'Oyun Mira’ya bağlandı');
select tst.sent('device_linked');
select tst.check(public.child_me()->>'name'='Mira','Oyun profili okudu');
select tst.check((public.claim_welcome_coins()->>'coins')::int=20,'İlk girişte 20 inci');
select tst.as_user(tst.u('a1'));
select tst.check((select count(*) from public.invite_codes where used_at is not null and
  ((code=tst.v('davet') and used_by=tst.u('a2')) or (code=tst.v('cihaz') and used_by=tst.u('c1'))))=2,
  'İki kod da doğru hesapça kullanıldı');
select tst.check((select user_id=tst.u('c1') from public.children where id=tst.u('b1'))
  and (select count(*) from public.notifications where kind='device_linked')=1,'Cihaz bağlı, anne kendi bildirimini görüyor');

-- B. Tek görev ve rutin. Ücretsiz planda üçüncü adımı ret için ayır.
insert into public.tasks(id,family_id,title,start_date,recurring,repeat_kind,requires_review,
                         routine_id,routine_title,routine_icon,routine_position) values
  (tst.u('71'),tst.id('aile'),'Kitap oku',current_date,false,'daily',true,null,null,null,null),
  (tst.u('72'),tst.id('aile'),'Diş fırçala',current_date-35,true,'daily',false,tst.u('70'),'Sabah','sun',0);
insert into public.task_assignments(task_id,child_id,family_id,difficulty,coins)
  values(tst.u('71'),tst.u('b1'),tst.id('aile'),'easy',5);
select tst.sent('task_assigned','child',jsonb_build_object('task_id',tst.u('71')));
insert into public.task_assignments(task_id,child_id,family_id,difficulty,coins)
  values(tst.u('72'),tst.u('b1'),tst.id('aile'),'easy',5);
select tst.sent('task_assigned','child',jsonb_build_object('task_id',tst.u('72')));
select tst.as_user(tst.u('c1'));
select tst.check((select count(*)=2 and bool_and(status='assigned') and
  count(*) filter(where routine_id=tst.u('70') and not requires_review)=1
  from public.child_tasks(current_date,current_date)),'Oyunda iki adım ve bir rutin var');
select tst.check(public.child_set_status(tst.u('71'),current_date,'pending')='pending','Kitap onay bekliyor');
select tst.sent('task_done','parent',jsonb_build_object('task_id',tst.u('71'),'status','pending'));
select tst.as_user(tst.u('a2'));
select tst.check((select array_agg(task_id)=array[tst.u('71')] from public.completions
  where family_id=tst.id('aile') and status='pending'),'Onay listesinde yalnız kitap var');
select tst.as_user(tst.u('c1'));
select tst.check(public.child_set_status(tst.u('71'),current_date,'assigned')='assigned','Çocuk geri aldı');
select tst.sent('task_undone','parent','{"undone":"pending"}');
select tst.check(tst.closed('task_done'),'İki onay bildirimi kapandı');
select tst.as_user(tst.u('a1'));
select tst.check(not exists(select from public.completions where task_id=tst.u('71')),'Geri alınan kayıt silindi');
select tst.as_user(tst.u('c1'));
select tst.check(public.child_set_status(tst.u('71'),current_date,'declined')='declined','Çocuk yapamadı');
select public.child_set_decline_reason(tst.u('71'),current_date,'hard');
select tst.sent('task_declined','parent','{"reason":"hard"}');
select tst.as_user(tst.u('a1'));
select tst.check((select status='declined' and decline_reason='hard' from public.completions where task_id=tst.u('71'))
  and exists(select from public.notifications where kind='task_declined' and body like '%zor geldi%'),'Anne nedeni okudu');
select tst.as_user(tst.u('c1'));
select tst.check(public.child_set_status(tst.u('71'),current_date,'assigned')='assigned','Yapamam geri alındı');
select tst.sent('task_undone','parent','{"undone":"declined"}');
select tst.check(tst.closed('task_declined'),'Yapamam bildirimi kapandı');
select tst.check(public.child_set_status(tst.u('71'),current_date,'pending')='pending','Kitap yeniden bekliyor');
select tst.sent('task_done');
select tst.as_user(tst.u('a1'));
select public.review_completion(tst.u('71'),tst.u('b1'),current_date,'retry','Son sayfayı da oku');
select tst.sent('task_retry','child');
select tst.as_user(tst.u('c1'));
select tst.check((select status='retry' and parent_note='Son sayfayı da oku'
  from public.child_tasks(current_date,current_date) where task_id=tst.u('71')),'Oyunda tekrar notu var');
select tst.check(public.child_set_status(tst.u('71'),current_date,'pending')='pending','Çocuk yeniden denedi');
select tst.sent('retry_done');
select tst.as_user(tst.u('a1'));
select tst.check(public.child_balance(tst.u('b1'))=20,'Onaydan önce kazanç yok');
select public.review_completion(tst.u('71'),tst.u('b1'),current_date,'approved','Harika',2,1);
select tst.sent('task_approved','child');
select tst.check((select status='approved' and motivation=2 and stones=1 and reviewed_by=auth.uid()
  from public.completions where task_id=tst.u('71')),'Onay ve değerlendirme kaydedildi');
select tst.as_user(tst.u('c1'));
select tst.check(public.child_me()::jsonb @> '{"balance":25,"sun_stones":1,"sun_stones_spendable":1}','Onayla beş inci ve bir taş');
select tst.check(public.child_set_status(tst.u('72'),current_date,'pending')='approved','Rutin doğrudan onaylandı');
-- task_done bilgi verir, onay istemez. Günün son adımı ayrıca day_complete üretir.
select tst.sent('task_done','parent',jsonb_build_object('task_id',tst.u('72'),'status','approved'));
select tst.sent('day_complete','parent','{"steps":2,"pending":0}');
select tst.check(public.child_me()::jsonb @> '{"balance":30,"sun_stones":2,"sun_stones_spendable":2}','Rutinle otuz inci ve iki taş');
-- XP cihazda tutulur. RealTaskRewards için sunucudan gelen onaylı zorlukların karşılığı.
select tst.check((select sum(case difficulty when 'easy' then 6 when 'medium' then 10 when 'hard' then 14 end)=12
  from public.child_tasks(current_date,current_date) where status='approved'),'Oyun verisi on iki XP karşılığı');
select tst.fails($$select public.child_set_status(tst.u('72'),current_date,'assigned')$$,'P0001','Otomatik onay geri alınamaz');
select tst.as_user(tst.u('a2'));
select tst.check(not exists(select from public.completions where status='pending' and family_id=tst.id('aile'))
  and (select bool_and(body like '%5 tane inci%') from public.notifications
       where kind='task_done' and data->>'task_id'=tst.u('72')::text),'Rutin yalnız kazancı bildiriyor');
insert into public.tasks(id,family_id,title,start_date,recurring,repeat_kind,requires_review)
  values(tst.u('73'),tst.id('aile'),'Masayı topla',current_date,false,'daily',true);
insert into public.task_assignments(task_id,child_id,family_id,difficulty,coins)
  values(tst.u('73'),tst.u('b1'),tst.id('aile'),'easy',5);
select tst.sent('task_assigned','child',jsonb_build_object('task_id',tst.u('73')));
select tst.as_user(tst.u('c1'));
select tst.check(public.child_set_status(tst.u('73'),current_date,'pending')='pending','Masa için onay istendi');
select tst.sent('task_done');
select tst.as_user(tst.u('a2'));
select public.review_completion(tst.u('73'),tst.u('b1'),current_date,'rejected','Yarın birlikte yapalım');
select tst.sent('task_rejected','child');
select tst.check((select status='rejected' from public.completions where task_id=tst.u('73'))
  and public.child_balance(tst.u('b1'))=30,'Ret kazanç sağlamadı');

-- C. Aynı ödül için üç ayrı istek. Yalnız verilen ödül harcanabilir taşı azaltır.
select tst.as_user(tst.u('a1'));
insert into public.rewards(id,family_id,title,cost) values(tst.u('81'),tst.id('aile'),'Park gezisi',1);
select tst.as_user(tst.u('c1'));
select tst.check((select cost=1 and title='Park gezisi' from public.rewards where id=tst.u('81')),'Ödül oyunda görünüyor');
insert into tst.kv select 'iptal', public.request_reward(tst.u('81'),1)::text;
select tst.check(tst.v('iptal')::jsonb @> '{"first":true,"status":"pending"}','İlk istek bekliyor');
insert into tst.kv select 'istek1',tst.v('iptal')::json->>'request_id';
select tst.sent('reward_request','parent',jsonb_build_object('request_id',tst.id('istek1'),'first',true));
select public.cancel_reward_request(tst.id('istek1'));
select tst.sent('reward_canceled','parent',jsonb_build_object('request_id',tst.id('istek1')));
select tst.check(tst.closed('reward_request'),'Geri çekilen istek kapandı');
select tst.as_user(tst.u('a2'));
select tst.check((select status='canceled' from public.reward_requests where id=tst.id('istek1')),'Baba iptali gördü');
select tst.as_user(tst.u('c1'));
insert into tst.kv select 'istek2',public.request_reward(tst.u('81'))->>'request_id';
select tst.sent('reward_request','parent',jsonb_build_object('request_id',tst.id('istek2')));
select tst.as_user(tst.u('a1'));
select tst.check((select status='pending' and cost=1 from public.reward_requests where id=tst.id('istek2')),'Anne isteği görüyor');
select tst.check(public.decide_reward_request(tst.id('istek2'),false,'Yarın')::jsonb
  @> '{"status":"rejected","balance":2}','Rette taş düşmedi');
select tst.sent('reward_decided','child',jsonb_build_object('request_id',tst.id('istek2'),'approved',false));
select tst.as_user(tst.u('c1'));
select tst.check((select status='rejected' and note='Yarın' from public.reward_requests where id=tst.id('istek2')),'Oyun ret notunu aldı');
insert into tst.kv select 'istek3',public.request_reward(tst.u('81'))->>'request_id';
select tst.sent('reward_request','parent',jsonb_build_object('request_id',tst.id('istek3')));
select tst.as_user(tst.u('a2'));
select tst.check(public.decide_reward_request(tst.id('istek3'),true)::jsonb
  @> '{"status":"approved","balance":1}','Ödüle bir taş harcandı');
select tst.sent('reward_decided','child',jsonb_build_object('request_id',tst.id('istek3'),'approved',true));
select tst.as_user(tst.u('c1'));
select tst.check((select status='approved' and decided_by=tst.u('a2') from public.reward_requests where id=tst.id('istek3'))
  and public.child_me()::jsonb @> '{"balance":30,"sun_stones":2,"sun_stones_spendable":1}','Toplam taş ve inci korundu');

-- D. Posta ve bildirim okundu işaretleri ayrı ayrı güncellenir.
select tst.as_user(tst.u('a1'));
insert into public.messages(family_id,child_id,sender,sender_id,kind,body)
  values(tst.id('aile'),tst.u('b1'),'parent',auth.uid(),'text','Park için hazır mısın?');
select tst.sent('message','child');
select tst.as_user(tst.u('c1'));
select tst.check(public.child_messages(100)->0->>'body'='Park için hazır mısın?','Oyun postayı açtı');
select tst.check(public.mark_messages_read()=1,'Çocuk bir mesaj okudu');
insert into tst.kv select 'posta',public.child_send_message('text','Hazırım')->>'id';
select tst.sent('message');
select tst.as_user(tst.u('a1'));
select tst.check((select read_at is not null from public.messages where sender='parent')
  and (select sender='child' and body='Hazırım' and read_at is null from public.messages where id=tst.id('posta')),
  'Anne oyun yanıtını gördü');
select tst.check(public.mark_messages_read(tst.u('b1'))=1,'Anne bir mesaj okudu');
-- migrations/20261218100000_notifications_auto_read.sql: mesaj okununca posta bildirimi kendiliğinden okundu olur
select tst.check(not exists (select 1 from public.notifications where kind='message' and read_at is null),
  'Anne mesajı okuyunca posta bildirimi kendiliğinden okundu');
select tst.check(public.mark_notifications_read(array(select id from public.notifications where kind='message'))=0,
  'Okundu işaretlenecek posta bildirimi kalmadı');
select tst.check((select read_at is not null from public.notifications where kind='message')
  and (select bool_and(read_at is not null) from public.messages),'İki mesaj da okundu');
select tst.as_user(tst.u('a2'));
select tst.check((select read_at is null from public.notifications where kind='message'),'Babanın bildirimi bağımsız');

-- E. Uzman kodu, mevcut çocuk için açık rıza, kayıtlar, öneri ve seans.
select tst.as_user(tst.u('d1'));
select tst.check(public.my_clinic_id() is not null and public.clinician_access(),'Uzmanın kliniği etkin');
insert into tst.kv select 'uzman',public.clinic_create_invite('family','Mira')->>'code';
select tst.as_user(tst.u('a1'));
select tst.check(public.claim_clinic_invite(tst.v('uzman'))->>'clinician'='Dr. Ece','Anne davette uzmanı tanıdı');
select tst.sent('invite_claimed','clinic');
select tst.check((select code=tst.v('uzman') from public.family_pending_invites()),'Davet rıza bekliyor');
select tst.as_user(tst.u('d1'));
select tst.check(not exists(select from public.clinic_clients()) and not exists(select from public.children)
  and not exists(select from public.completions),'Kod tek başına erişim vermedi');
select tst.as_user(tst.u('a1'));
insert into tst.kv select 'bag',public.family_accept_invite(tst.v('uzman'),null,array[tst.u('b1')],
  false,'uzman-paylasim-v1',null)->'link_ids'->>0;
select tst.sent('clinic_shared','clinic');
select tst.check(not exists(select from public.family_pending_invites()),'Bekleyen davet kalmadı');
select tst.check(exists(select from public.family_clinic_links() where link_id=tst.id('bag') and child_id=tst.u('b1')),
  'Anne etkin paylaşımı gördü');
select tst.as_user(tst.u('d1'));
select tst.check((select child_name='Mira' and child_id=tst.u('b1') from public.clinic_clients() where link_id=tst.id('bag'))
  and (select count(*) from public.completions where child_id=tst.u('b1'))=3,'Uzman çocuğu ve üç sonucu gördü');
select tst.check((select array_agg(event order by id)::text from public.completion_events where task_id=tst.u('71'))
  ='{done,undo,decline,undo,done,retry,redo,approve}','Uzman tekrar geçmişini okudu');
select tst.check(not exists(select from public.messages) and not exists(select from public.reward_requests),
  'Posta ve ödül istekleri uzmana kapalı');
insert into public.clinic_target_behaviors(id,clinic_id,link_id,title,log_types,started_at)
  values(tst.u('91'),public.my_clinic_id(),tst.id('bag'),'Ağlama','{frequency}',now()-interval '35 days');
select tst.sent('target_behavior_added');
select tst.as_user(tst.u('a2'));
select tst.check(jsonb_array_length(public.family_target_behaviors()->0->'behaviors')=1,'Aile tek hedef görüyor');
-- Geçen cumartesi iki olay, pazar açık sıfır. Bugünkü olay kapalı dönemlere girmemeli.
insert into tst.kv values ('pazar',(current_date-extract(isodow from current_date)::int)::text);
-- Önce geçmişsiz haftayı ölç, sonra ebeveyn geçen pazarın eksik adımını girsin.
select tst.as_user(tst.u('c1'));
select tst.check(public.child_weekly_goal()::jsonb @> '{"done":2,"target":null}','Geçmiş yokken haftalık hedef yok');
select tst.check(public.claim_weekly_goal()->>'error'='no_goal','Hedef olmadan ödül yok');
select tst.as_user(tst.u('a2'));
select public.review_completion(tst.u('72'),tst.u('b1'),tst.v('pazar')::date,'approved');
select tst.sent('task_approved','child',jsonb_build_object('date',tst.v('pazar')));
insert into tst.kv select 'olay',public.family_incident_report(tst.id('bag'),tst.u('91'),
  (tst.v('pazar')::date-1)+time '12:00',2)::text;
select tst.sent('behavior_incident','clinic');
select tst.check(public.family_behavior_none(tst.id('bag'),tst.u('91'),tst.v('pazar')::date,true),'Pazar olay olmadı');
insert into tst.kv select 'bugun',public.family_incident_report(tst.id('bag'),tst.u('91'),now(),3)::text;
select tst.sent('behavior_incident','clinic');
insert into public.abc_events(family_id,child_id,behavior) values(tst.id('aile'),tst.u('b1'),'Oyun bitince ağladı');
select tst.sent('abc_event','clinic');
select tst.as_user(tst.u('d1'));
select tst.check((select count=2 from public.behavior_incidents where id=tst.id('olay'))
  and (select count=3 from public.behavior_incidents where id=tst.id('bugun'))
  and exists(select from public.abc_events where behavior='Oyun bitince ağladı'),'Uzman sıklıkları ve davranış kaydını gördü');
insert into public.clinic_task_suggestions(link_id,clinic_id,family_id,child_id,title,emoji,difficulty,created_by)
  values(tst.id('bag'),public.my_clinic_id(),tst.id('aile'),tst.u('b1'),'Su iç','💧','easy',auth.uid());
select tst.sent('clinic_suggestion');
select tst.as_user(tst.u('a1'));
select tst.check((select status='pending' from public.clinic_task_suggestions where link_id=tst.id('bag')),'Öneri karar bekliyor');
update public.clinic_task_suggestions set status='declined',decided_at=now() where link_id=tst.id('bag');
select tst.check(public.family_suggestions_decided()=1,'Bir karar iletildi');
select tst.sent('suggestion_decided','clinic');
select tst.as_user(tst.u('d1'));
select tst.check((select status='declined' from public.clinic_task_suggestions where link_id=tst.id('bag')),'Uzman reddi gördü');
insert into tst.kv select 'seans',public.clinic_session_create(jsonb_build_object(
  'link_id',tst.id('bag'),'starts_at',date_trunc('hour',now())+interval '3 days',
  'duration_min',45,'visible_to_family',true,'kind','individual'))->'ids'->>0;
select tst.sent('session_scheduled');
select tst.as_user(tst.u('a1'));
select tst.check(public.family_sessions()->0->>'id'=tst.v('seans'),'Aile randevuyu gördü');
select public.family_session_respond(tst.id('seans'),'unavailable','Okul gezisi');
select tst.sent('session_family_response','clinic',jsonb_build_object('session_id',tst.id('seans')));
select tst.as_user(tst.u('d1'));
select tst.check((select family_response='unavailable' and family_note='Okul gezisi'
  from public.clinic_sessions where id=tst.id('seans')),'Uzman seans yanıtını okudu');

-- F. Mercek trendCore ve prepCore sayımları istemcide yapar. Aynı RLS okumalarını
-- kullan, yalnız R1'in aile sürümünü paylaş. R2 uzmana özeldir.
-- Her iki dönem için de planlanan günler paydada kalır, boş günler onay sayılmaz.
with periods(label,last_day,n,expected) as (
  values ('R1',tst.v('pazar')::date,28,4), ('R2',current_date-1,14,7),
         ('R2 önceki',current_date-15,14,0)
), rates as (
  select p.label,p.n,p.expected,count(*) planned,
    count(*) filter(where c.status='approved') approved
  from periods p cross join lateral generate_series(0,p.n-1) g(i)
  join public.tasks t on t.routine_id=tst.u('70') and t.recurring and t.repeat_kind='daily'
  join public.task_assignments a on a.task_id=t.id and a.child_id=tst.u('b1')
  left join public.completions c on c.task_id=t.id and c.child_id=a.child_id and c.date=p.last_day-g.i
  where p.last_day-g.i between t.start_date and coalesce(t.end_date,p.last_day)
  group by p.label,p.n,p.expected
)
select tst.check(count(*)=3 and bool_and(planned=n and round(100.0*approved/planned)=expected),
  'Rutin oranları R1 %4, R2 %7 ve önceki dönem %0') from rates;
insert into tst.kv
select 'r1',sum(coalesce(i.count,1))::text from public.behavior_incidents i
where i.link_id=tst.id('bag') and i.behavior_id=tst.u('91')
  and i.occurred_at::date between tst.v('pazar')::date-27 and tst.v('pazar')::date;
select tst.check(tst.v('r1')='2' and
  (select count(*) from public.behavior_none_days where link_id=tst.id('bag') and behavior_id=tst.u('91')
    and day=tst.v('pazar')::date)=1,'R1 dört tam haftada iki olay ve bir sıfır günü');
select tst.check(not exists(select from public.clinic_sessions where link_id=tst.id('bag') and status='done'),
  'R2 için tamamlanan seans yok');
select tst.check((select sum(coalesce(i.count,1)) filter(where occurred_at::date>=current_date-14)=2
    and count(*) filter(where occurred_at::date<current_date-14)=0
  from public.behavior_incidents i where link_id=tst.id('bag') and behavior_id=tst.u('91')
    and occurred_at::date between current_date-28 and current_date-1),'R2 son 14 günde iki olay, önceki dönemde kayıt yok');
-- İşlem günü için olayın kaydedildiği tarih kullanılır. Geriye dönük girilen olay bugün yazıldı.
with activity(d) as (
  select created_at::date from public.behavior_incidents where link_id=tst.id('bag')
  union select day from public.behavior_none_days where link_id=tst.id('bag')
  union select created_at::date from public.abc_events where child_id=tst.u('b1')
  union select reviewed_at::date from public.completions where child_id=tst.u('b1')
  union select at::date from public.completion_events where child_id=tst.u('b1') and actor='parent'
)
select tst.check(count(*)=1,'R2 döneminde tek işlem günü var') from activity where d between current_date-14 and current_date-1;
insert into tst.kv select 'icerik',jsonb_build_object('v',1,'child',jsonb_build_object('name','Mira'),
  'period',jsonb_build_object('start',tst.v('pazar')::date-27,'end',tst.v('pazar')::date),
  'footer','Ailenin uygulamada bıraktığı kayıtların özetidir; tanı ya da değerlendirme değildir.',
  'sections',jsonb_build_array(jsonb_build_object('type','text','title','Ağlama','body',tst.v('r1')||' olay')) )::text;
insert into tst.kv select 'rapor',public.clinic_report_share(tst.id('bag'),'Davranış trendi',
  tst.v('pazar')::date-27,tst.v('pazar')::date,tst.v('icerik')::jsonb)::text;
select tst.sent('report_shared','parent',jsonb_build_object('report_id',tst.id('rapor')));
select tst.check(jsonb_array_length(public.clinic_reports_sent(tst.id('bag')))=1
  and public.clinic_reports_sent(tst.id('bag'))->0->>'seen_at' is null,'Tek rapor gönderildi, henüz açılmadı');
select tst.as_user(tst.u('a1'));
select tst.check(jsonb_array_length(public.family_reports(tst.u('b1')))=1,'Ailede yalnız R1 var');
select tst.check(public.family_report(tst.id('rapor'))->'content'=tst.v('icerik')::jsonb,'Aile doğru raporu açtı');
select tst.as_user(tst.u('d1'));
select tst.check(public.clinic_reports_sent(tst.id('bag'))->0->>'seen_at' is not null,'Uzman açılış bilgisini aldı');

-- G. Cihaz ayarı, haftalık hedef ve tek alıcılı yönetici mesajı.
select tst.as_user(tst.u('c1'));
select tst.check(public.child_push_settings_me() @> '{"enabled":false}','Çocuk bildirimi başta kapalı');
select tst.as_user(tst.u('a1'));
select tst.check(public.parent_set_child_push(tst.u('b1'),true,'21:00','07:30',true)->>'quiet_from'='21:00',
  'Anne sessiz saatleri ayarladı');
select tst.as_user(tst.u('c1'));
select tst.check(public.child_push_settings_me() @> '{"enabled":true,"quiet_from":"21:00","quiet_to":"07:30"}',
  'Oyun bildirim ayarını aldı');
select tst.check(public.child_weekly_goal()::jsonb @> '{"assigned":9,"done":2,"auto":1,"target":3}',
  'Dokuz adımda otomatik hedef en az üç');
select tst.check(public.claim_weekly_goal()->>'error'='not_reached','Erken haftalık ödül yok');
select tst.as_user(tst.u('a1'));
select public.set_weekly_goal_cap(tst.u('b1'),2);
select tst.check(public.weekly_goal(tst.u('b1'))::jsonb @> '{"target":2,"cap":2}','Anne hedefi ikiye indirdi');
select tst.as_user(tst.u('c1'));
select tst.check(public.claim_weekly_goal()::jsonb @> '{"ok":true,"stones":2}','Haftalık ödül iki taş');
select tst.sent('weekly_goal','parent','{"target":2}');
select tst.check(public.child_weekly_goal()::jsonb @> '{"claimed":true}' and
  public.child_me()::jsonb @> '{"balance":35,"sun_stones":5,"sun_stones_spendable":4}','Pazar onayı ve hedef ödülü bakiyede');
select tst.check(public.claim_weekly_goal()->>'error'='already_claimed','Haftalık ödül tekrarlanamaz');
select tst.as_user(tst.u('f1'));
-- yönetim işlemleri iki adımlı oturum ister (test_admin.sql kalıbı)
select set_config('request.jwt.claims','{"aal":"aal2"}',false);
insert into tst.kv select 'destek',public.admin_notify(tst.u('a1'),'Merhaba','Sorununuz çözüldü','Destek talebi')::text;
select tst.sent('admin_message','anne');
select set_config('request.jwt.claims','',false);
select tst.as_user(tst.u('a1'));
select tst.check((select body='Sorununuz çözüldü' from public.notifications where id=tst.v('destek')::bigint),
  'Anne destek mesajını aldı');
select tst.check(public.mark_notifications_read(array[tst.v('destek')::bigint])=1,'Destek mesajı okundu');
select tst.check((select read_at is not null from public.notifications where id=tst.v('destek')::bigint),
  'Destek mesajının okunma zamanı var');

-- H. Paylaşım hâlâ açıkken başka klinik ve başka aileyle sınırları dene.
select tst.as_user(tst.u('d2'));
select tst.check(public.clinician_access() and not exists(select from public.clinic_clients())
  and not exists(select from public.children) and not exists(select from public.completions)
  and not exists(select from public.clinic_sessions) and not exists(select from public.behavior_incidents)
  and not exists(select from public.clinic_target_behaviors) and not exists(select from public.abc_events)
  and not exists(select from public.notifications where user_id<>auth.uid()),'Diğer uzman kayıtları göremedi');
select tst.fails($$select public.clinic_reports_sent(tst.id('bag'))$$,'42501','Diğer uzman raporları listeleyemez');
select tst.as_user(tst.u('a3'));
select tst.check(public.my_family_id()<>tst.id('aile') and not exists(select from public.children)
  and not exists(select from public.tasks) and not exists(select from public.task_assignments)
  and not exists(select from public.completions) and not exists(select from public.completion_events)
  and not exists(select from public.messages) and not exists(select from public.rewards)
  and not exists(select from public.reward_requests) and not exists(select from public.coin_ledger)
  and not exists(select from public.sun_stone_ledger) and not exists(select from public.notifications where user_id<>auth.uid()),
  'Diğer aile oyun ve posta kayıtlarını göremedi');
select tst.check(not exists(select from public.abc_events) and not exists(select from public.behavior_incidents)
  and not exists(select from public.behavior_none_days) and not exists(select from public.clinic_task_suggestions)
  and not exists(select from public.family_clinic_links()) and public.family_target_behaviors()='[]'::jsonb
  and json_array_length(public.family_sessions())=0 and public.family_reports()='[]'::jsonb,
  'Diğer aile uzman kayıtlarını göremedi');
with changed as (update public.tasks set title='Başka başlık' where id=tst.u('71') returning id)
select tst.check(count(*)=0,'Başka aile görevi değiştiremedi') from changed;
select tst.fails($$select public.review_completion(tst.u('71'),tst.u('b1'),current_date,'rejected')$$,
  '42501','Yabancı onay veremez');
select tst.fails($$select public.parent_set_child_push(tst.u('b1'),false)$$,'42501','Yabancı bildirimi kapatamaz');
select tst.fails($$select public.mark_messages_read(tst.u('b1'))$$,'42501','Yabancı postayı işaretleyemez');
select tst.fails($$select public.family_session_respond(tst.id('seans'),'ok')$$,'P0002','Yabancı seansı yanıtlayamaz');
select tst.fails($$select public.family_report(tst.id('rapor'))$$,'P0002','Yabancı raporu açamaz');
insert into public.children(id,family_id,name,avatar) values(tst.u('b2'),public.my_family_id(),'Efe','kedi');
insert into public.tasks(id,family_id,title,start_date,recurring,repeat_kind,requires_review)
  values(tst.u('74'),public.my_family_id(),'Su iç',current_date,false,'daily',true);
insert into public.task_assignments(task_id,child_id,family_id,difficulty,coins)
  values(tst.u('74'),tst.u('b2'),public.my_family_id(),'easy',5);
select tst.as_user(tst.u('c1'));
select tst.check(not exists(select from public.child_tasks(current_date,current_date) where task_id=tst.u('74')),
  'Oyun başka ailenin görevini göremedi');
select tst.fails($$select public.child_set_status(tst.u('74'),current_date,'pending')$$,'P0001','Çocuk yabancı görevi işaretleyemez');
select tst.as_user(tst.u('a3'));
select tst.check(not exists(select from public.completions) and not exists(select from public.notifications where kind='task_done'),
  'Yabancı görevde kayıt ve bildirim yok');

-- E sonu. Geçmiş rapor ailede kalır, canlı erişim ve yeni gönderim kapanır.
select tst.as_user(tst.u('a1'));
select public.revoke_clinic_link(tst.id('bag'));
select tst.sent('clinic_revoked','clinic');
select tst.check(not exists(select from public.family_clinic_links()) and public.family_target_behaviors()='[]'::jsonb
  and public.family_report(tst.id('rapor'))->'content'=tst.v('icerik')::jsonb,'Paylaşım kapandı, aile raporu korundu');
select tst.as_user(tst.u('d1'));
select tst.check(not exists(select from public.clinic_clients()) and not exists(select from public.children)
  and not exists(select from public.completions) and not exists(select from public.completion_events)
  and not exists(select from public.abc_events) and not exists(select from public.behavior_incidents)
  and not exists(select from public.behavior_none_days),'Rıza bitince uzman çocuk kayıtlarını göremedi');
select tst.fails($$select public.clinic_report_share(tst.id('bag'),'Davranış trendi',
  tst.v('pazar')::date-27,tst.v('pazar')::date,tst.v('icerik')::jsonb)$$,'42501','Rıza olmadan rapor gönderilemez');
reset role;
select tst.check(not exists(select from public.notifications where app='parent' and kind='task_approved')
  and (select count(*) from public.notifications where kind='task_done' and data->>'task_id'=tst.u('72')::text)=2,
  'Otomatik adımda fazladan onay bildirimi yok');
select tst.check(not exists(select from public.completions where task_id=tst.u('74'))
  and (select count(*) from public.completions where child_id=tst.u('b1') and date=current_date and status='approved')=2,
  'Aile sınırları ve iki onay korundu');
commit;
do $$ begin raise notice 'E2E TAMAM'; end $$;
