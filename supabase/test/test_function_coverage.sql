-- Başka hiçbir testin sonuna kadar çalıştırmadığı işlevler (27 Aralık 2026 taraması): her biri en az bir kez çağrılır, sonucu kaynak kayıtla karşılaştırılır
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.as_user(u uuid, aal text default 'aal2') returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
  perform set_config('request.jwt.claims', json_build_object('aal', aal)::text, false);
end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.fails(sql text, msg text, kod text default null) returns void language plpgsql as $$
begin
  begin execute sql; exception when others then
    if kod is not null and sqlerrm !~ kod then raise exception 'TEST BAŞARISIZ: % (başka hata: %)', msg, sqlerrm; end if;
    raise notice 'ok (beklenen hata): % → %', msg, sqlerrm; return; end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create or replace function tst.u(n integer) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
grant usage on schema tst to anon, authenticated;
grant execute on all functions in schema tst to anon, authenticated;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(1), false, 'sahip@example.com', '{"nickname":"Sahip"}'), (tst.u(2), false, 'izleyici@example.com', '{"nickname":"İzleyici"}'),
  (tst.u(3), false, 'anne@example.com', '{"nickname":"Anne"}'), (tst.u(4), true, null, '{}'), (tst.u(6), false, 'baba@example.com', '{"nickname":"Baba"}'),
  (tst.u(5), false, 'uzman@example.com', '{"account":"clinician","clinic_name":"Klinik","name":"Uzman"}');
insert into public.admin_users (user_id, role) values (tst.u(1), 'owner'), (tst.u(2), 'viewer');
update public.app_config set value = value || '{"on": true}' where key = 'analysis';

-- 1. Panelin yalnız okuyan işlevleri: içerik tabloyla aynı
select tst.as_user(tst.u(2)); set role authenticated;
select tst.check((select count(*) > 0 and bool_and(k like 'app.%' or k in ('billing', 'kpi')) from json_object_keys(public.admin_app_config()) k), 'ayarlar: yalnız uygulama, ödeme ve KPI');
select tst.fails('select public.admin_insight_rules()', 'izleyici öneri kurallarını göremez');
select tst.fails('select public.admin_calendar()', 'izleyici takvimi göremez');
select tst.fails('select public.admin_analysis_catalog()', 'izleyici analiz listesini göremez');
select tst.fails('select public.admin_support_fields()', 'izleyici düzeltilebilir alanları göremez');
reset role;
insert into public.user_flags (user_id, key, enabled, reason, expires_at) select tst.u(3), key, true, 'deneme', null from public.feature_flags order by key limit 1;
insert into public.user_flags (user_id, key, enabled, reason, expires_at) select tst.u(5), key, true, 'deneme', now() - interval '1 day' from public.feature_flags order by key limit 1;
select tst.check(json_array_length(public.admin_flags() -> 'flags') = (select count(*) from public.feature_flags) and (public.admin_flags() ->> 'user_overrides')::integer = 1, 'özellik anahtarları: hepsi, süresi geçen kişisel ayar sayılmaz');

-- 2. Olay sayımı: adet ve kişi ayrı, dönem ve sınır
insert into public.app_events (user_id, app, event, occurred_at) select tst.u(3), 'parent', 'deneme.a', now() - interval '1 day' from generate_series(1, 3)
  union all select tst.u(6), 'parent', 'deneme.a', now() - interval '2 days' union all select tst.u(3), 'parent', 'deneme.b', now() - interval '1 day'
  union all select tst.u(3), 'parent', 'deneme.eski', now() - interval '40 days' union all select tst.u(4), 'child', 'deneme.c', now();
select tst.check((select jsonb_agg(to_jsonb(k)) from public.admin_kpi_events('parent', 30, 30) k where k.event like 'deneme.%')
  = '[{"event": "deneme.a", "events": 4, "users": 2}, {"event": "deneme.b", "events": 1, "users": 1}]', 'olaylar: adet ve kişi doğru, eski ve başka uygulama yok');
select tst.check((select count(*) = 1 from public.admin_kpi_events('parent', 30, 1)), 'olay sınırı');

-- 3. Öneri kuralları, elle çalıştırma, takvim, analiz listesi, düzeltilebilir alanlar
select tst.as_user(tst.u(1)); set role authenticated;
select tst.check(jsonb_array_length(public.admin_analysis_catalog() -> 'metrics') > 5 and (public.admin_analysis_catalog() ->> 'min_cell')::integer >= 10 and (public.admin_analysis_catalog() -> 'on') = 'true', 'analiz listesi');
select tst.fails($$select public.admin_insight_run(' ')$$, 'gerekçesiz çalışmaz');
reset role; delete from public.insight_runs; set role authenticated;
select tst.check(public.admin_insight_run('elle deneme gerekçesi') ? 'found', 'elle çalıştırma');
select tst.fails($$select public.admin_insight_run('elle deneme gerekçesi')$$, 'bir dakika içinde ikinci kez çalışmaz', 'Az önce');
reset role;
select tst.check((select count(*) = 1 from public.admin_audit where action = 'insight.run') and (select trigger = 'manual' from public.insight_runs order by id desc limit 1), 'çalıştırma denetim kaydında, bir kez');
delete from public.insights;
insert into public.insights (rule_key, ref, level, title, body, action, evidence, n, score, status) select key, 't' || g, 'low', 'b', 'g', 'a', '{}', 1, 1, (array['new', 'planned', 'dismissed'])[g] from (select key from public.insight_rules order by sort limit 1) r, generate_series(1, 3) g;
select tst.check((select (x ->> 'open')::integer = 2 and (x ->> 'dismissed')::integer = 1 and (x ->> 'useful')::integer = 1 from jsonb_array_elements(public.admin_insight_rules()) x
  where x ->> 'key' = (select rule_key from public.insights where ref = 't1')) and jsonb_array_length(public.admin_insight_rules()) = (select count(*) from public.insight_rules), 'öneri kuralı sayıları');
create temp table tk as select public.admin_calendar_add('Deneme notu', current_date - 3, current_date, 'takvim deneme gerekçesi') as id;
select tst.check((select x ->> 'label' = 'Deneme notu' and (x ->> 'from')::date = current_date - 3 from jsonb_array_elements(public.admin_calendar()) x where (x ->> 'id')::bigint = (select id from tk)), 'takvim notu listede');
select public.admin_calendar_remove((select id from tk), 'takvim silme gerekçesi');
select tst.check(not exists (select 1 from public.analysis_calendar where id = (select id from tk)) and exists (select 1 from public.admin_audit where action = 'calendar.remove' and before ->> 'label' = 'Deneme notu'), 'takvim notu silinir, ne silindiği denetim kaydında');
select tst.fails(format('select public.admin_calendar_remove(%s, %L)', (select id from tk), 'takvim silme gerekçesi'), 'olmayan not silinmez', 'bulunamadı');
select tst.check(jsonb_array_length(public.admin_support_fields()) = (select count(*) from public.support_edit_fields()), 'düzeltilebilir alanlar');

-- 4. Rutin tamamlama kuralı (çocuk cihazı)
insert into public.children (id, family_id, name, avatar, user_id) select tst.u(40), family_id, 'Efe', 'bear', tst.u(4) from public.profiles where id = tst.u(3);
insert into public.tasks (id, family_id, title, emoji, skill, start_date, requires_review) select tst.u(50 + n), family_id, 'r' || n, '📖', 'focus', current_date, n <> 2 from public.profiles, generate_series(1, 3) n where id = tst.u(3);
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins) select t.id, tst.u(40), t.family_id, 'easy', 5 from public.tasks t where t.id in (tst.u(51), tst.u(52));
select tst.as_user(tst.u(4), 'aal1');
select tst.check(public.child_may_complete(tst.u(51), 'pending') and not public.child_may_complete(tst.u(51), 'approved'), 'onay isteyen rutini çocuk kendisi onaylayamaz');
select tst.check(public.child_may_complete(tst.u(52), 'approved') and not public.child_may_complete(tst.u(53), 'pending'), 'onaysız rutin tamamlanır, atanmamış rutin tamamlanmaz');

-- 5. Yanlış kod: deneme yazılır, istemciye 400 döner
delete from public.code_attempts;
select tst.check(public.code_failed() ->> 'error' = 'invalid_code', 'yanlış kod yanıtı');
select tst.check((select count(*) = 1 and bool_and(user_id = tst.u(4)) from public.code_attempts), 'yanlış kod denemesi sayılır');

-- 6. Takvim bağlantısı: yalnız kendi ve izinli adresler
insert into public.clinic_calendar_sources (clinician_id, clinic_id, url) select id, clinic_id, 'https://calendar.google.com/calendar/ical/a/basic.ics' from public.clinicians where id = tst.u(5);
select tst.check((select count(*) = 1 from public.calendar_import_sources(tst.u(5))) and (select count(*) = 0 from public.calendar_import_sources(tst.u(3))), 'takvim kaynağı yalnız sahibine');

-- 7. İzin kaydı ve eğitim satırı değiştirilemez; çocuk silinince izin kaydı da gider
insert into public.intake_consents (user_id, child_id, granted, text_version) values (tst.u(3), tst.u(40), true, 'tanisma-yanitlari-v1');
select tst.fails('update public.intake_consents set granted = false', 'izin kaydı değiştirilemez', 'değiştirilemez');
select tst.fails('delete from public.intake_consents', 'izin kaydı tek başına silinemez', 'değiştirilemez');
delete from public.children where id = tst.u(40);
select tst.check((select count(*) = 0 from public.intake_consents), 'çocuk silinince izin kaydı da silinir');
insert into public.children (id, family_id, name, avatar) select tst.u(41), family_id, 'Ada', 'bear' from public.profiles where id = tst.u(3);
set session_replication_role = replica;   -- paylaşım kurmadan iki eğitim; denenen yalnız satır koruması
insert into public.parent_trainings (id, family_id, child_id, parent_id, parent_name, title) select tst.u(60 + n), family_id, tst.u(41), tst.u(3), 'Anne', 'Eğitim ' || n from public.profiles, generate_series(1, 2) n where id = tst.u(3);
insert into public.parent_training_tasks (id, training_id, title, measure) values (tst.u(70), tst.u(61), 'Adım', 'none');
set session_replication_role = origin;
select tst.fails(format('update public.parent_training_tasks set training_id = %L', tst.u(62)), 'eğitim adımı başka eğitime taşınamaz', 'taşınamaz');

-- 8. Medya silme tetiği: iş yoksa ya da ağ eklentisi yoksa sessizce durur
select tst.check(not public.media_purge_kick(), 'silinecek dosya yoksa çağrı yok');
select 'KAPSAM TESTLERİ GEÇTİ' as sonuc;
