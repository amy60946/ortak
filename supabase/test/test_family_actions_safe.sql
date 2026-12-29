-- Ailenin işlemleri: yeniden denenen, geç gelen ve çelişen istekler (20261228100000_family_actions_safe.sql). Aynı anda gelenler: es_zamanli.sh
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if; raise notice 'ok: %', msg; end $$;
create or replace function tst.fails(sql text, msg text, h text default null) returns void language plpgsql as $$
declare gh text;
begin
  begin execute sql; exception when others then
    get stacked diagnostics gh = pg_exception_hint;
    if sqlerrm like 'TEST BAŞARISIZ%' or (h is not null and gh is distinct from h) then raise exception 'TEST BAŞARISIZ (gelen % / %): %', sqlerrm, gh, msg; end if;
    raise notice 'ok (beklenen hata): % → %', msg, sqlerrm; return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create or replace function tst.u(x text) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(x, 12, '0'))::uuid $$;
create or replace function tst.as_user(x text) returns void language sql as $$ select set_config('request.jwt.claim.sub', tst.u(x)::text, false) $$;
create or replace function tst.led(r uuid) returns text language sql security definer as $$
  select coalesce(sum(amount), 0) || '/' || count(*) from public.sun_stone_ledger where split_part(ref, ':', 1) = r::text $$;
create or replace function tst.comp(d date) returns public.completions language sql security definer as $$ select c from public.completions c where task_id = tst.u('701') and date = d $$;
create or replace function tst.n(q text) returns integer language plpgsql security definer as $$ declare n integer; begin execute q into n; return n; end $$;
create table if not exists tst.kv (k text primary key, v text);
grant usage on schema tst to authenticated;
grant all on tst.kv to authenticated;
grant execute on all functions in schema tst to authenticated;

insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  (tst.u('a01'), false, '{"nickname":"Anne"}'), (tst.u('d01'), false, '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'), (tst.u('0c1'), true, '{}');
insert into public.children (id, family_id, name, avatar, user_id)
  select tst.u(c), p.family_id, n, 'kedi', case when c = 'c01' then tst.u('0c1') end from (values ('c01', 'Mira'), ('c02', 'Can')) v(c, n) join public.profiles p on p.id = tst.u('a01');
insert into public.tasks (id, family_id, created_by, title, start_date, recurring, repeat_kind)
  select tst.u(x), p.family_id, p.id, x, public.tr_today(), false, 'daily' from public.profiles p, (values ('701'), ('702')) v(x) where p.id = tst.u('a01');
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins) select t.id, tst.u('c01'), t.family_id, 'easy', 5 from public.tasks t where t.id = tst.u('701');
insert into public.parent_assignments (task_id, user_id, family_id, difficulty) select t.id, tst.u('a01'), t.family_id, 'hard' from public.tasks t where t.id = tst.u('702');
insert into public.sun_stone_ledger (family_id, child_id, amount, reason, ref) select family_id, id, 20 - public.stone_balance(id), 'goal', 'deneme' from public.children where id = tst.u('c01');
insert into public.rewards (id, family_id, title, cost) select tst.u('301'), family_id, 'Park', 5 from public.children where id = tst.u('c01');

-- 1. Ödül: aynı istek yeniden gelirse taş bir kez düşer; kimlik başka ödül için kullanılamaz; kimliksiz eski çağrı çalışır
set role authenticated; select tst.as_user('a01');
select tst.check((public.give_reward(tst.u('c01'), tst.u('301'), 1, 5, tst.u('901')) ->> 'balance')::integer = 15, 'ödül verildi');
select tst.check((public.give_reward(tst.u('c01'), tst.u('301'), 1, 5, tst.u('901')) ->> 'balance')::integer = 15, 'aynı istek yeniden gelirse taş düşmez');
select tst.check(tst.n('select count(*) from public.reward_requests') = 1, 'tek ödül kaydı');
select tst.fails($$select public.give_reward(tst.u('c01'), tst.u('301'), 2, 10, tst.u('901'))$$, 'aynı kimlik başka adetle kullanılamaz');
select tst.check((public.give_reward(tst.u('c01'), tst.u('301')) ->> 'balance')::integer = 10, 'eski sürümün çağrısı çalışır');
reset role; select tst.check((select count(*) = 1 from pg_proc where proname = 'give_reward' and pronamespace = 'public'::regnamespace), 'tek imza'); set role authenticated;

-- 2. Onay: taş 2 → 6 → 1 düzeltilince net 1 kalır; aynı değer yeniden gelirse satır eklenmez; taş gönderilmezse önceki korunur
select public.review_completion(tst.u('701'), tst.u('c01'), public.tr_today(), 'approved', p_stones => 2);
insert into tst.kv select 'c', (tst.comp(public.tr_today())).id::text;
select tst.check(tst.led((select v::uuid from tst.kv where k = 'c')) = '2/1', 'ilk onay 2 taş');
select public.review_completion(tst.u('701'), tst.u('c01'), public.tr_today(), 'approved', p_stones => 6, p_expected => 'approved');
select tst.check(tst.led((select v::uuid from tst.kv where k = 'c')) = '6/2', '6''ya çıkınca fark yazılır');
select public.review_completion(tst.u('701'), tst.u('c01'), public.tr_today(), 'approved', p_stones => 1);
select public.review_completion(tst.u('701'), tst.u('c01'), public.tr_today(), 'approved', p_stones => 1);
select tst.check(tst.led((select v::uuid from tst.kv where k = 'c')) = '1/3', '1''e inince fark geri alınır, tekrar satır eklemez');
select public.review_completion(tst.u('701'), tst.u('c01'), public.tr_today(), 'approved', 'Harika');
select tst.check(tst.led((select v::uuid from tst.kv where k = 'c')) = '1/3' and (tst.comp(public.tr_today())).stones = 1, 'yalnız not eklenince verilen taş değişmez');
-- adımın ataması kaldırıldıktan sonra verilen taş düzeltilirse kayıt ile bakiye aynı kalır
reset role;
create table tst.atama as select * from public.task_assignments where task_id = tst.u('701') and child_id = tst.u('c01');
delete from public.task_assignments where task_id = tst.u('701') and child_id = tst.u('c01');
set role authenticated;
select public.review_completion(tst.u('701'), tst.u('c01'), public.tr_today(), 'approved', p_stones => 5, p_expected => 'approved');
select tst.check(tst.led((select v::uuid from tst.kv where k = 'c')) = '5/4' and (tst.comp(public.tr_today())).stones = 5, 'ataması kalkmış adımda düzeltilen taş bakiyeye de yazılır');
reset role;
insert into public.task_assignments select * from tst.atama;
set role authenticated;
select public.review_completion(tst.u('701'), tst.u('c01'), public.tr_today(), 'pending');
select tst.check(tst.led((select v::uuid from tst.kv where k = 'c')) = '0/5', 'onay geri alınınca net sıfır');

-- 3. O gün olmayan ya da çocuğa atanmamış adım onaylanamaz; var olan eski kayıt geri alınabilir
select tst.fails($$select public.review_completion(tst.u('701'), tst.u('c01'), public.tr_today() + 1, 'approved', p_stones => 3, p_expected => 'none')$$, 'tek günlük adım ertesi gün onaylanamaz', 'not_on_date');
select tst.fails($$select public.review_completion(tst.u('701'), tst.u('c02'), public.tr_today(), 'approved')$$, 'atanmamış çocuk için onaylanamaz', 'not_on_date');
select tst.check(tst.n('select count(*) from public.completions') = 1, 'fazladan kayıt yok');
select public.review_completion(tst.u('701'), tst.u('c01'), public.tr_today(), 'approved', p_stones => 2);
update public.tasks set start_date = public.tr_today() + 1 where id = tst.u('701');
select public.review_completion(tst.u('701'), tst.u('c01'), public.tr_today(), 'pending');
select tst.check(tst.led((select v::uuid from tst.kv where k = 'c')) like '0/%', 'günü değişen adımın eski onayı geri alınır');

-- 4. Ebeveyn adımı: günü değişince de geri alınır; olmayan güne yeni işaret konmaz
insert into tst.kv select 'p', public.parent_task_done(tst.u('702'), public.tr_today())::text;
-- önceki ailesinde yaptığı adımı yeni ailesindeyken geri almak iki ailenin de kaydına dokunmaz
reset role;
insert into public.families (id) values (tst.u('f99'));
create table tst.aile as select family_id from public.parent_completions;
update public.parent_completions set family_id = tst.u('f99');
set role authenticated;
select tst.check(public.parent_task_done(tst.u('702'), public.tr_today(), false) = (select v::integer from tst.kv where k = 'p'), 'başka ailede yapılmış adımın taşı geri alınmaz');
reset role;
select tst.check((select count(*) = 1 from public.parent_completions), 'önceki ailenin işareti durur');
update public.parent_completions set family_id = (select family_id from tst.aile);
set role authenticated;
update public.tasks set start_date = public.tr_today() + 1 where id = tst.u('702');
select tst.check(public.parent_task_done(tst.u('702'), public.tr_today(), false) = (select v::integer - public.stones_for_difficulty('hard') from tst.kv where k = 'p'), 'verilen taş geri alındı');
select tst.check(tst.n('select count(*) from public.parent_completions') = 0, 'işaret kalktı');
select tst.fails($$select public.parent_task_done(tst.u('702'), public.tr_today())$$, 'adım o gün yok', 'not_on_date');

-- 5. Oyun kaydı: eşitlenen kayıttan sonra gelen eski sürüm yazması kaydı ezmez; eski sürüm tek başına çalışır
select tst.as_user('0c1');
select public.game_save_put('{"level": 3}'); select public.game_save_put('{"level": 4}');
select tst.check(tst.n('select (data ->> ''level'')::integer from public.game_saves') = 4, 'eski sürüm kendi kaydını günceller');
select tst.check((public.game_save_sync('{"level": 6}', (select (public.game_save_sync('{"level": 6}', null) ->> 'updated_at')::timestamptz)) ->> 'ok')::boolean, 'yeni sürüm eşitler');
select public.game_save_put('{"level": 4}');
select tst.check(tst.n('select (data ->> ''level'')::integer from public.game_saves') = 6, 'geç gelen eski yazma ileri kaydı ezmez');

-- 6. Uzman daveti: planın çocuğu zaten paylaşılıyorsa plan kardeşe gitmez, davet harcanmaz
select tst.as_user('d01');
insert into tst.kv values ('i1', public.clinic_create_invite('family', '') ->> 'code'), ('i2', public.clinic_create_invite('family', '') ->> 'code');
reset role;
insert into public.clinic_goals (clinic_id, title, created_by, invite_code) select clinic_id, 'Plan hedefi', tst.u('d01'), code from public.clinic_invites where code = (select v from tst.kv where k = 'i2');
set role authenticated; select tst.as_user('a01');
select public.redeem_clinic_invite_children((select v from tst.kv where k = 'i1'), array[tst.u('c01')]);
select tst.fails($$select public.redeem_clinic_invite_children((select v from tst.kv where k = 'i2'), array[tst.u('c01'), tst.u('c02')], p_plan_child => tst.u('c01'))$$, 'plan başka çocuğa uygulanmaz', 'plan_child');
select tst.check(tst.n('select count(*) from public.clinic_links') = 1 and tst.n('select count(*) from public.clinic_goals where link_id is null') = 1
  and tst.n('select count(*) from public.clinic_invites where used_at is null') = 1, 'davet ve taslak plan duruyor');
select public.redeem_clinic_invite_children((select v from tst.kv where k = 'i2'), array[tst.u('c02')], p_plan_child => tst.u('c02'));
select tst.check(tst.n('select count(*) from public.clinic_goals g join public.clinic_links l on l.id = g.link_id where l.child_id = tst.u(''c02'')') = 1, 'doğru çocuk seçilince plan gelir');

-- 7. Yeniden denenen davranış kaydı ikinci satır açmaz; saati, sayısı ya da kişisi farklı kayıt ayrı durur
reset role;
insert into public.clinic_target_behaviors (id, clinic_id, link_id, title, parent_logging, log_type, log_types, created_by)
  select tst.u('b01'), clinic_id, id, 'Yere yatma', true, 'frequency', array['frequency'], tst.u('d01') from public.clinic_links where child_id = tst.u('c01');
create or replace function tst.olay(dk integer, kac integer) returns uuid language sql as $$
  select public.family_incident_report((select id from public.clinic_links where child_id = tst.u('c01')), tst.u('b01'), date_trunc('hour', now()) - make_interval(mins => dk), p_count => kac, p_strategy => 'Bekledim', p_response => 3) $$;
grant execute on function tst.olay to authenticated;
set role authenticated; select tst.as_user('a01');
insert into tst.kv select 'o', tst.olay(5, 2)::text;
select tst.check(tst.olay(5, 2)::text = (select v from tst.kv where k = 'o') and tst.n('select count(*) from public.behavior_incidents') = 1, 'aynı kayıt yeniden gelirse ilk kayıt döner');
select tst.check(tst.olay(6, 2) <> tst.olay(5, 3) and tst.n('select count(*) from public.behavior_incidents') = 3, 'farklı saat ya da sayı ayrı kayıttır');

-- 8. Kilitler ve gün sınırı: aynı anda gelen isteklerin sonucu es_zamanli.sh'te denenir
reset role;
select tst.check(bool_and(pg_get_functiondef(p.oid) ~* 'for update|pg_advisory_xact_lock'), 'kilitli: ' || string_agg(proname, ', ')) from pg_proc p
 where pronamespace = 'public'::regnamespace and proname in ('join_family', 'account_delete_of', 'clinic_leave', 'family_session_change_withdraw', 'family_training_module_complete', 'family_behavior_none', 'behavior_incidents_clear_none', 'child_record_boost', 'family_incident_report', 'family_training_log');
select tst.check(not exists (select 1 from pg_proc p where pronamespace = 'public'::regnamespace and proname in ('child_record_boost', 'child_set_status', 'parent_task_done', 'review_completion', 'tasks_free_limit') and pg_get_functiondef(p.oid) ~* 'current_date'),
  'gün sınırı İstanbul gününe göre');
