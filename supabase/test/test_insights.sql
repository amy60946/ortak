-- Öneri ve hata sistemi (20261225100000_insights.sql): az veride sessizlik, kurallar, tekrar, düzelme, geri gelme, yetki
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
  perform set_config('request.jwt.claims', '{"aal":"aal1"}', false);
end $$;
create or replace function tst.as_mfa(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
  perform set_config('request.jwt.claims', '{"aal":"aal2"}', false);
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
grant usage on schema tst to anon, authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;

create or replace function tst.u(n integer) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create or replace function tst.d() returns date language sql stable as $$ select (now() at time zone 'Europe/Istanbul')::date $$;
create or replace function tst.fam(n integer) returns uuid language sql security definer as $$ select family_id from public.profiles where id = tst.u(n) $$;
create or replace function tst.open(rule text, r text default null) returns integer language sql security definer as $$
  select count(*)::integer from public.insights where rule_key = rule and (r is null or ref = r) and resolved_at is null and status in ('new', 'planned') $$;
grant usage on schema tst to anon, authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(901), false, 'destek@example.com', '{"nickname":"Destek"}'), (tst.u(902), false, 'sahip@example.com', '{"nickname":"Sahip"}');
update public.app_config set value = value || '{"on": true}' where key = 'analysis';   -- anahtar açık
insert into public.admin_users (user_id, role) values (tst.u(901), 'support'), (tst.u(902), 'owner');

-- boş veritabanı: yalnız sistem sağlığı konuşur, hiçbir kural hata vermez
select tst.check(public.insight_run('test') -> 'errors' = '[]'::jsonb, 'boş veride hiçbir kural hata vermez');
select tst.check(not exists (select 1 from public.insights where rule_key <> 'health'), 'veri yokken öneri çıkmaz');
select tst.check(exists (select 1 from public.insights where rule_key = 'health' and ref = 'cron'), 'sağlık uyarısı listeye düşer');

-- 40 aile, 30 gündür: odak rutini hep yapılır, güç rutini beşte bir; 3'ü ekip hesabı
insert into auth.users (id, is_anonymous, email, raw_user_meta_data, created_at)
  select tst.u(n), false, 'veli' || n || '@example.com', '{"nickname":"Veli"}', now() - interval '40 days' from generate_series(1, 40) n;
update public.families set created_at = now() - interval '40 days' where id in (select tst.fam(n) from generate_series(1, 40) n);
insert into public.children (id, family_id, name, avatar, age_band) select tst.u(100 + n), tst.fam(n), 'Gizliad', 'kedi', 'A' from generate_series(1, 40) n;
insert into public.tasks (id, family_id, title, skill, day_part, start_date, recurring, repeat_kind, created_at, created_by)
  select tst.u(1000 * k + n), tst.fam(n), 'Gizlibaşlık', case k when 1 then 'focus' else 'strength' end, case k when 1 then 'morning' else 'evening' end,
         tst.d() - 35, true, 'daily', now() - interval '36 days', tst.u(n) from generate_series(1, 40) n, generate_series(1, 2) k;
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins)
  select t.id, c.id, t.family_id, 'easy', 5 from public.tasks t join public.children c on c.family_id = t.family_id
   where not exists (select 1 from public.task_assignments a where a.task_id = t.id);
insert into public.completions (family_id, task_id, child_id, date, status, child_done_at)
  select t.family_id, t.id, a.child_id, tst.d() - g, 'pending', ((tst.d() - g)::timestamp + interval '12 hours') at time zone 'Europe/Istanbul'
    from public.tasks t join public.task_assignments a on a.task_id = t.id cross join generate_series(1, 34) g
   where t.skill = 'focus' or g % 5 = 0;
select public.insight_run('test');
select tst.check((select count(*) = 1 and bool_and(ref in ('routine_rate:part=evening', 'routine_rate:skill=strength')) from public.insights where rule_key = 'group_gap'), 'geride kalan grup bir kez yazılır (akşam ve güç aynı rutinler)');
select tst.check(tst.open('volume_drop', 'done') = 0, 'olağan günde akış uyarısı yok');
select tst.check(tst.open('activation_gap', 'device') = 1, 'başlangıçta en çok kaybedilen adım: oyunu bağlama');
select tst.check(not exists (select 1 from public.insights i where i::text ~ 'Gizli|@example'), 'öneride ad, başlık ve e-posta yok');

-- aynı bulgu tek satır kalır
select public.insight_run('test');
select tst.check((select count(*) = 1 and max(seen_count) = 2 from public.insights where rule_key = 'group_gap'), 'tekrar yeni satır açmaz, sayaç artar');

-- dünkü kayıtlar kesilince hata bildirilir; geri gelince kapanır, yeniden kesilince "yeniden" açılır
create table tst.yedek as select * from public.completions where date = tst.d() - 1;
delete from public.completions where date = tst.d() - 1;
select public.insight_run('test');
select tst.check((select level = 'high' and resolved_at is null from public.insights where rule_key = 'volume_drop' and ref = 'done'), 'kayıt kesilince yüksek uyarı');
insert into public.completions select * from tst.yedek;
select public.insight_run('test');
select tst.check((select resolved_at is not null from public.insights where rule_key = 'volume_drop' and ref = 'done'), 'düzelince kapanır');
delete from public.completions where date = tst.d() - 1;
select public.insight_run('test');
select tst.check((select resolved_at is null and reopened_at is not null and status = 'new' from public.insights where rule_key = 'volume_drop' and ref = 'done'), 'geri gelen sorun yeniden açılır');

-- İncisi yazılmamış onay
update public.completions set status = 'approved', reviewed_at = now() - interval '1 day', reviewed_by = tst.u(1) where task_id = tst.u(1001) and date = tst.d() - 2;
select public.insight_run('test');
select tst.check(tst.open('coin_missing') = 0, 'İncisi yazılan onay sorun değil');
delete from public.coin_ledger where child_id = tst.u(101);
select public.insight_run('test');
select tst.check(tst.open('coin_missing') = 1, 'İncisi yazılmayan onay bildirilir');

-- yetki
set role authenticated;
select tst.as_mfa(tst.u(901));
select tst.fails($$select public.admin_insights()$$, 'destek rolü önerileri göremez');
select tst.fails($$select public.insight_run('x')$$, 'motor istemciden çağrılamaz');
select tst.fails($$select * from public.insights$$, 'tablo istemciye kapalı');
select tst.as_user(tst.u(902));
select tst.fails($$select public.admin_insights()$$, 'iki adımlı giriş şart');
select tst.as_mfa(tst.u(902));
select tst.check(jsonb_array_length(public.admin_insights() -> 'items') > 3, 'sahip açık önerileri görür');
select tst.check((public.admin_insights() #>> '{data,families}')::int = 40, 'aile sayısı ekip hesabı olmadan');
select tst.fails($$select public.admin_insight_run('hemen')$$, 'bir dakika içinde ikinci kez çalışmaz');
create temp table x as select (i ->> 'id')::uuid as id, i ->> 'rule_key' as k from jsonb_array_elements(public.admin_insights() -> 'items') i;
select public.admin_insight_set(id, 'dismissed', 'bilerek böyle') from x where k = 'group_gap';
select public.admin_insight_set(id, 'done', 'düzeltildi') from x where k = 'activation_gap';
select tst.fails($$select public.admin_insight_set(id, 'done', '') from x where k = 'coin_missing'$$, 'gerekçesiz olmaz');
select tst.fails($$select public.admin_insight_set(id, 'olmaz', 'deneme') from x where k = 'coin_missing'$$, 'bilinmeyen durum');
select tst.check(exists (select 1 from jsonb_array_elements(public.admin_insights('closed') -> 'items') i where i ->> 'rule_key' = 'group_gap'), 'kapananlar ayrı listede');
reset role;
select public.insight_run('test');
select tst.check(tst.open('group_gap') = 0, 'yararsız denen susar');
select tst.check(tst.open('activation_gap') = 0, 'yeni "bitti" denen hemen geri gelmez');
update public.insights set status_at = now() - interval '3 days' where rule_key = 'activation_gap';
select public.insight_run('test');
select tst.check(tst.open('activation_gap') = 1, 'bitti denip süren sorun yeniden açılır');
select tst.check(exists (select 1 from public.admin_audit where action = 'insight.set' and reason = 'bilerek böyle'), 'karar denetim kaydında');

-- kapatılan kural susar, bir kuralın hatası ötekini durdurmaz
set role authenticated;
select public.admin_insight_rule_set('activation_gap', false, 30, 'şimdilik kapalı');
select tst.fails($$select public.admin_insight_rule_set('activation_gap', true, 0, 'eşik')$$, 'eşik sıfır olamaz');
reset role;
create or replace function public.ops_health() returns jsonb language plpgsql stable security definer set search_path = '' as $$ begin raise exception 'bozuk'; end $$;
select tst.check(jsonb_array_length(public.insight_run('test') -> 'errors') = 1, 'bozuk kural kaydedilir');
select tst.check(tst.open('activation_gap') = 0, 'kapalı kuralın önerisi kalkar');
select tst.check(tst.open('coin_missing') = 1, 'öteki kurallar çalışmayı sürdürür');
select tst.check(tst.open('health', 'cron') = 1, 'çalışamayan kural eski bulgusunu düzelmiş saymaz');

-- on ailenin altında aile önerisi yok
insert into public.internal_accounts (kind, id) select 'family', tst.fam(n) from generate_series(1, 31) n;
update public.insights set status = 'new';
select public.insight_run('test');
select tst.check(tst.open('group_gap') = 0, '9 aileyle öneri çıkmaz');

-- her kural en az bir kez gerçekten konuşur (tür ve metin hataları yalnız o zaman ortaya çıkar)
delete from public.internal_accounts;
insert into auth.users (id, is_anonymous, email, raw_user_meta_data, created_at)
  select tst.u(n), false, 'veli' || n || '@example.com', '{"nickname":"Veli"}', now() - interval '40 days' from generate_series(41, 80) n;
update public.families set created_at = now() - interval '40 days' where id in (select tst.fam(n) from generate_series(41, 80) n);
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(701), false, 'uzman1@example.com', '{"account":"clinician","clinic_name":"Mavi","name":"Uzman Bir"}'),
  (tst.u(702), false, 'uzman2@example.com', '{"account":"clinician","clinic_name":"Yeşil","name":"Uzman İki"}');
set session_replication_role = replica;   -- yalnız test verisi: tetikleyiciler (kota, bildirim) araya girmesin
update public.clinics set created_at = now() - interval '60 days';
insert into public.billing_subscriptions (clinic_id, source, external_id, plan_id, status, period_end)
  select clinic_id, 'manual', 'test-1', (select id from public.billing_plans order by id limit 1), 'active', now() + interval '20 days' from public.clinicians where id = tst.u(701);
insert into public.clinic_links (clinic_id, clinician_id, family_id, child_id, consent_by)
  select c.clinic_id, c.id, tst.fam(n), tst.u(100 + n), tst.u(n) from public.clinicians c, generate_series(1, 4) n where c.id = tst.u(702);
update public.clinic_links set family_id = tst.fam(40) where child_id = tst.u(104);
insert into public.clinic_task_suggestions (link_id, clinic_id, family_id, child_id, title, skill, difficulty, status, decided_at, created_by)
  select (select id from public.clinic_links limit 1), c.clinic_id, tst.fam(n), tst.u(100 + n), 'Gizlibaşlık', 'focus', 'easy', case when n <= 10 then 'accepted' else 'declined' end, now() - interval '3 days', c.id
    from public.clinicians c, generate_series(1, 40) n where c.id = tst.u(702);
update public.completions set status = 'approved', reviewed_at = child_done_at + interval '30 hours', reviewed_by = tst.u(1) where date between tst.d() - 20 and tst.d() - 5;
insert into public.completions (family_id, task_id, child_id, date, status, decline_reason, child_done_at)
  select a.family_id, a.task_id, a.child_id, tst.d() - g, 'declined', 'hard', now() from public.task_assignments a cross join generate_series(3, 4) g
   where a.task_id::text like '%2___' on conflict do nothing;
insert into public.coin_ledger (family_id, child_id, amount, reason, ref) values (tst.fam(2), tst.u(102), -100000, 'spend', 'deneme');
insert into public.support_requests (ref, app, topic, email, message, last_message_at) select 'D-TESTA' || n, 'parent', 'other', 'k' || n || '@example.com', 'Gizlimetin uzun ileti', now() from generate_series(1, 6) n;
-- 1–40 ilk hafta ödül ekledi ve kaldı, 41–80 eklemedi ve gitti; hepsi 20 gün önce etkin, sonra kimse
insert into public.activity_days (user_id, app, day) select tst.u(n), 'parent', tst.d() - 20 from generate_series(1, 80) n on conflict do nothing;
insert into public.activity_days (user_id, app, day) select tst.u(n), 'parent', tst.d() - 17 from generate_series(1, 38) n on conflict do nothing;
delete from public.activity_days where user_id in (select tst.u(n) from generate_series(41, 80) n) and app = 'parent';
insert into public.activity_days (user_id, app, day) select tst.u(n), 'parent', tst.d() - 24 from generate_series(41, 80) n on conflict do nothing;
insert into public.app_events (user_id, app, event, platform, app_version, occurred_at)
  select tst.u(n), 'parent', 'reward.create', 'ios', '1.0', now() - interval '38 days' from generate_series(1, 40) n
  union all select tst.u(n), 'parent', 'task.create', 'ios', '2.0', now() - interval '10 days' from generate_series(1, 25) n, generate_series(1, 5)
  union all select tst.u(n), 'parent', 'task.create', 'ios', '2.1', now() - interval '2 days' from generate_series(26, 50) n;
set session_replication_role = origin;
update public.insight_rules set enabled = true;
update public.insights set status = 'new', resolved_at = null;
select tst.check((select jsonb_agg(e ->> 'rule') from jsonb_array_elements(public.insight_run('test') -> 'errors') e) = '["health"]', 'bozulan sağlık dışında hata yok');
select tst.check(tst.open(k) > 0, 'kural konuşur: ' || k) from unnest(array['volume_drop', 'version_drop', 'coin_missing', 'coin_negative', 'link_mismatch', 'support_spike',
  'clinic_quiet', 'family_quiet', 'activation_gap', 'approval_slow', 'declined_reason', 'feature_retention', 'suggestion_low', 'family_limit']) k;
select tst.check(not exists (select 1 from public.insights i where i::text ~ 'Gizli|@example|Uzman Bir'), 'hiçbir öneride ad, başlık, ileti ya da e-posta yok');

-- 27 Aralık 2026 hata turu (20261227210000_panel_analysis_fixes.sql)
-- eski sürüm iki haftalık pencerede sonradan görünse de "yeni" sayılmaz; 2.10 > 2.9
delete from public.insights where rule_key = 'version_drop'; delete from public.app_events where app = 'parent' and app_version in ('1.0', '2.0', '2.1');
insert into public.app_events (user_id, app, event, platform, app_version, occurred_at)
  select tst.u(n), 'parent', 'task.create', 'ios', '2.10', now() - interval '10 days' from generate_series(1, 25) n, generate_series(1, 5)
  union all select tst.u(n), 'parent', 'task.create', 'ios', '2.9', now() - interval '2 days' from generate_series(26, 50) n;
select public.insight_rule_run('version_drop', 10);
select tst.check(tst.open('version_drop') = 0, 'eski sürümde kalanlar yeni sürüm uyarısı üretmez');
-- kapatılan hatırlatma için öneri yazılmaz
create temp table nr as select key from public.nudge_rules order by key limit 1;
insert into public.nudge_log (user_id, product, rule_key, ref, result, day, at)
  select tst.u(1 + n % 40), 'parent', (select key from nr), n::text, case when n % 3 = 0 then 'holdout' else 'sent' end, tst.d() - 8 - n / 40, now() - make_interval(days => 8 + n / 40) from generate_series(1, 1500) n on conflict do nothing;
update public.nudge_log set converted_at = at where id % 10 = 0;
delete from public.insights where rule_key = 'nudge_weak'; update public.nudge_rules set enabled = true;
select public.insight_engine_run('nudge_weak', 10);
create temp table nw as select (select count(*) from public.insights where rule_key = 'nudge_weak') as acik;
delete from public.insights where rule_key = 'nudge_weak'; update public.nudge_rules set enabled = false;
select public.insight_engine_run('nudge_weak', 10);
select tst.check((select acik from nw) = 1 and not exists (select 1 from public.insights where rule_key = 'nudge_weak'), 'zayıf hatırlatma yalnız açıkken yazılır: ' || (select acik from nw));
-- kapananlar: en son kapanan üstte (puanı düşük olsa da)
update public.insights set status = 'dismissed', status_at = now() - interval '5 days', score = 100, last_seen = now(), resolved_at = null;
update public.insights set status_at = now(), score = 1, last_seen = now() - interval '3 days' where id = (select id from public.insights order by id limit 1);
select tst.as_mfa((select user_id from public.admin_users where role = 'owner' limit 1));
select tst.check((public.admin_insights('closed') #>> '{items,0,id}')::uuid = (select id from public.insights order by id limit 1), 'en son kapanan üstte');
do $$ declare r record; begin for r in select title, body from public.insights order by rule_key loop raise notice 'metin: % | %', r.title, r.body; end loop; end $$;
