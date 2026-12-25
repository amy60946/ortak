-- Platform analizi (20261225170000_platform_analysis.sql): konu kümeleri, işlev haritası, neden, seçenek, öncelik, gizlilik ve yetki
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
create or replace function tst.r(k text) returns numeric language sql immutable as $$ select ('x' || substr(md5(k), 1, 8))::bit(32)::bigint / 4294967296.0 $$;   -- 0..1, hep aynı
grant usage on schema tst to anon, authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(901), false, 'destek@example.com', '{"nickname":"Destek"}'), (tst.u(902), false, 'sahip@example.com', '{"nickname":"Sahip"}');
insert into public.admin_users (user_id, role) values (tst.u(901), 'support'), (tst.u(902), 'owner');

-- 1. Konu bulma
select tst.check(public.analysis_topic('Dişlerini fırçala', '⭐') = 'care' and public.analysis_topic('YATAĞINI TOPLA', '⭐') = 'tidy'
  and public.analysis_topic('20 şınav çek', '⭐') = 'move' and public.analysis_topic('Sınava hazırlan', '⭐') = 'homework', 'ad konuya düşer (Türkçe harf, büyük harf, şınav ve sınav ayrı)');
select tst.check(public.analysis_topic(null, '🪥') = 'care' and public.analysis_topic(null, '🛏️') = 'tidy' and public.analysis_topic(null, '⭐') = 'other', 'ad okunmadan simgeden');
select tst.check(not exists (select 1 from public.analysis_topics() t where t.key like 'b\_%'), 'davranış için konu listesi yok');
select tst.check((select count(*) = count(distinct t.key) from public.analysis_topics() t) and not exists (select 1 from public.platform_offers() f where not exists (select 1 from public.analysis_topics() t where t.key = f.topic)), 'konu anahtarları tek; her fikir var olan bir konuya');

-- 2. Uydurma aileler: 60 aile, yarısı 7-9 yaş (A), yarısı 10-12 (B); 60 gündür kayıtlı
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) select tst.u(n), false, 'v' || n || '@example.com', '{"nickname":"V"}' from generate_series(1, 61) n;
set session_replication_role = replica;
insert into public.families (id, name, created_at) select tst.u(1000 + n), 'Gizli Aile', now() - interval '60 days' from generate_series(1, 61) n;
insert into public.profiles (id, family_id, nickname) select tst.u(n), tst.u(1000 + n), 'V' from generate_series(1, 61) n on conflict (id) do update set family_id = excluded.family_id;
insert into public.children (id, family_id, name, avatar, age_band, created_at) select tst.u(2000 + n), tst.u(1000 + n), 'Gizli Çocuk', 'kedi', case when n % 2 = 0 then 'A' else 'B' end, now() - interval '60 days' from generate_series(1, 61) n;
insert into public.tasks (id, family_id, title, emoji, skill, day_part, start_date, recurring, repeat_kind, created_at)
  select tst.u(3000 + 100 * t + n), tst.u(1000 + n), (array['Gizli ödev adı', 'Gizli kitap oku', 'Gizli diş fırçala'])[t], (array['✏️', '📖', '⭐'])[t], 'focus', 'evening', tst.d() - 56, true, 'daily', now() - interval '57 days'
    from generate_series(1, 61) n cross join generate_series(1, 3) t;
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins) select t.id, c.id, t.family_id, 'medium', 5 from public.tasks t join public.children c on c.family_id = t.family_id;
-- ödev: A yaşında 5 günde 1 yapıldı, 5 günde 3 "zor geldi"; ötekiler 5 günde 4 yapıldı, 5 günde 1 cevapsız
insert into public.completions (family_id, task_id, child_id, date, status, decline_reason, child_done_at)
  select t.family_id, t.id, c.id, tst.d() - g, case when x.bad and g % 5 <> 0 then 'declined' else 'approved' end, case when x.bad and g % 5 <> 0 then 'hard' end, now() - make_interval(days => g)
    from public.tasks t join public.children c on c.family_id = t.family_id cross join generate_series(1, 56) g cross join lateral (select t.emoji = '✏️' and c.age_band = 'A' as bad) x
   where g % 5 <> 4;
insert into public.activity_days (user_id, app, day) select tst.u(n), 'parent', tst.d() - g from generate_series(1, 61) n cross join generate_series(1, 56) g where (n + g) % 3 = 0;
-- ders: 12 aile hep; mesaj: 4 aile; ekip ailesi 61 her şeyi kullanır
insert into public.app_events (user_id, app, event, platform, app_version, occurred_at)
  select tst.u(n), 'parent', 'lesson.finish', 'ios', '1.0', now() - make_interval(days => g) from generate_series(1, 61) n cross join generate_series(1, 56) g where (n <= 12 or n = 61) and (n + g) % 3 = 0
  union all select tst.u(n), 'parent', 'referral.redeem', 'ios', '1.0', now() - make_interval(days => 3) from generate_series(1, 4) n
  union all select tst.u(n), 'parent', 'incident.report', 'ios', '1.0', now() - make_interval(days => 20) from generate_series(1, 40) n;
insert into public.internal_accounts (kind, id) values ('family', tst.u(1061));
set session_replication_role = origin;

-- 3. Anahtar ve yetki
select tst.as_mfa(tst.u(902));
select tst.fails($$select public.admin_platform('parent')$$, 'analiz kapalıyken işlev haritası yok');
select tst.fails($$select public.admin_platform_topics()$$, 'analiz kapalıyken konu yok');
select public.admin_analysis_switch('on', true, 'deneme gerekçesi');
select tst.fails($$select public.admin_analysis_switch('topics', true, 'deneme gerekçesi')$$, 'ad sınıflaması yasal metin olmadan açılmaz');
update public.app_config set value = value || '{"topics_legal": true, "topics_behavior_legal": true}' where key = 'analysis';
select tst.fails($$select public.admin_analysis_switch('topics', true, 'deneme gerekçesi')$$, 'eski tek kilit ve davranış kilidi rutin adını açmaz');
update public.app_config set value = value - 'topics_legal' - 'topics_behavior_legal' where key = 'analysis';
select tst.as_mfa(tst.u(901));
select tst.fails($$select public.admin_platform('parent')$$, 'destek rolü göremez');
select tst.fails($$select public.admin_platform_groups('parent', 'tenure')$$, 'destek rolü grupları göremez');
select tst.fails($$select public.admin_platform_topics()$$, 'destek rolü konuları göremez');
select tst.as_mfa(tst.u(902));
select tst.fails($$select public.admin_platform('child')$$, 'bilinmeyen uygulama yok');
select tst.fails($$select public.admin_platform_groups('parent', 'who')$$, 'izinsiz kırılım yok');
set role authenticated;
select tst.fails($$select public.platform_map('parent')$$, 'iç işlev çağrılamaz');
select tst.fails($$select public.platform_topic_scan()$$, 'iç tarama çağrılamaz');
select tst.fails($$select * from public.platform_signals$$, 'konu kaydı okunamaz');
reset role;

-- 4. İşlev haritası: sayılar elle hesaplananla aynı
select tst.check((select v ->> 'place' = 'off' and v ->> 'reach' is null and v ->> 'people' is null from jsonb_array_elements(public.admin_platform('parent') -> 'functions') v where v ->> 'key' = 'lesson'), 'eğitim bayrağı kapalıyken dersler "kapalı" görünür');
select tst.check((select not exists (select 1 from jsonb_array_elements(public.admin_platform_groups('parent', 'tenure') -> 'cells') c where c ->> 'fn' in ('lesson', 'training'))), 'kapalı işlev grup tablosunda yok');
select tst.check((select bool_and(o ->> 'text' like '%önce açılması gerekir%' and (o ->> 'effort')::integer = 4) from jsonb_array_elements(public.platform_options('homework', 'hard')) o where o ->> 'type' = 'training'), 'eğitim kapalıyken eğitim seçeneği notlu ve büyük iş');
insert into public.feature_flags (key, enabled, rollout_pct) values ('parent_training', true, 100) on conflict (key) do update set enabled = true, rollout_pct = 100;
create temp table j as select public.admin_platform('parent') as x;
create temp view f as select q.v ->> 'key' as key, q.v from j cross join lateral jsonb_array_elements(j.x -> 'functions') q(v);
select tst.check((select (x ->> 'people')::integer = 60 and (x ->> 'enough')::boolean from j), 'taban 60 aile; ekip ailesi sayılmaz');
select tst.check((select (v ->> 'reach')::integer = 20 and (v ->> 'again')::integer = 100 and v ->> 'place' = 'gem' and (v ->> 'people')::integer = 10 from f where key = 'lesson'), 'ders: 60 ailenin 12''si, hepsi dönüyor; sayı 5''e aşağı yuvarlanır');
select tst.check((select (v ->> 'reach')::integer = 67 and (v ->> 'again')::integer = 0 and v ->> 'place' = 'drop' from f where key = 'behavior'), 'davranış: 60 ailenin 40''ı denedi, hiçbiri dönmedi');
select tst.check((select v ->> 'reach' is null and v ->> 'people' is null and v ->> 'place' = 'few' from f where key = 'invite'), '4 ailenin kullandığı işlevin sayısı gizli');
select tst.check((select v ->> 'place' = 'none' from f where key = 'message'), 'uzmanı olan aile yokken uzman işlevleri boş');
select tst.check((select (v ->> 'reach')::integer = 100 and v ->> 'place' = 'core' from f where key = 'done'), 'çocuğun Yaptım demesi: hepsi');
select tst.check((select q ->> 'n' = '2-3' and (q ->> 'people')::integer = 10 from j cross join lateral jsonb_array_elements(x -> 'breadth') q order by q ->> 'n' desc limit 1), 'kullanım genişliği: 12 aile iki işlev');
select tst.check((select bool_and((c ->> 'reach') is null) from jsonb_array_elements(public.admin_platform_groups('parent', 'tenure') -> 'cells') c where c ->> 'fn' = 'invite'), 'grup tablosunda küçük hücre gizli');

-- 5. Konular: ad okunmadan
create temp table t as select public.admin_platform_topics() as x;
create temp view r as select q.v ->> 'topic' as topic, q.v from t cross join lateral jsonb_array_elements(t.x -> 'routines') q(v);
select tst.check((select array_agg(topic order by topic) = array['homework', 'other', 'reading'] from r), 'adı "diş" olan ama simgesi yıldız olan rutin, ad okunmadığı için "öteki"');
select tst.check((select (x ->> 'names')::boolean = false and x -> 'behaviors' = 'null'::jsonb from t), 'davranış konuları kapalı');
select tst.check((select (v ->> 'rate')::numeric = (select round(100.0 * count(*) filter (where c.status = 'approved') / (60 * 28)) from public.tasks k left join public.completions c on c.task_id = k.id and c.date between date_trunc('week', tst.d())::date - 28 and date_trunc('week', tst.d())::date - 1
    where k.emoji = '✏️' and k.family_id <> tst.u(1061)) from r where topic = 'homework'), 'konunun oranı doğrudan sayımla aynı');
select tst.check((select c ->> 'state' = 'behind' and (c ->> 'people')::integer = 30 from r cross join lateral jsonb_array_elements(v -> 'cells') c where topic = 'homework' and c ->> 'age_band' = 'A'), '7-9 yaş ödevde geride');
select tst.check((select c ->> 'state' = 'ahead' or c ->> 'state' = 'same' from r cross join lateral jsonb_array_elements(v -> 'cells') c where topic = 'homework' and c ->> 'age_band' = 'B'), '10-12 yaş ödevde geride değil');
select tst.check((select v #>> '{why,main}' = 'hard' from r where topic = 'homework') and public.platform_reason('topic', 'reading') ->> 'main' = 'silent', 'neden: ödevde zor geliyor, okumada cevap yok');
select tst.check((select exists (select 1 from jsonb_array_elements(v -> 'options') o where o ->> 'type' = 'revenue') and exists (select 1 from jsonb_array_elements(v -> 'options') o where o ->> 'text' like '%ikiye böl%') from r where topic = 'homework'), 'seçenekler: çözüm ve gelir fikri');
select tst.check((select x::text !~* 'gizli' from t) and (select x::text !~* 'gizli' from j), 'ad, aile ve çocuk adı dönmez');
select tst.check(public.platform_reason('who', 'x') is null, 'izinsiz sütunla neden sorulmaz');

-- 6. Gece: öneri, neden, seçenek, öncelik, haftalık kayıt
select tst.check(public.platform_rice(30, 60, 3, 1, 1) ->> 'score' = '150' and public.platform_rice(90, 60, 1, 0.5, 2) ->> 'reach' = '100', 'öncelik: erişim × etki × güven / iş yükü; erişim 100''ü aşmaz');
select tst.check(public.insight_run('test') -> 'errors' = '[]'::jsonb, 'kurallar hatasız çalışır');
select tst.check((select i.body like '%adım zor geliyor%' and (i.rice ->> 'score')::integer > 0 and jsonb_array_length(i.options) >= 4 and i.measure ->> 'dim' = 'topic' from public.insights i where i.rule_key = 'group_gap' and i.ref like 'routine_rate:topic=homework%'), 'bulgu: konu ve yaş, neden, seçenekler, öncelik, ölçüm');
select tst.check((select count(*) = 1 from public.insights i where i.rule_key = 'platform_drop' and i.ref = 'parent:behavior'), 'denenip bırakılan işlev önerisi');
select tst.check(not exists (select 1 from public.insights i where (i.title || i.body || i.action) ~* 'gizli'), 'öneride ad yok');
select tst.check((select count(*) > 0 and min(s.people) >= 10 and bool_and(s.people % 5 = 0) and bool_and(s.topic <> 'other') from public.platform_signals s), 'haftalık kayıt: 10 aileden küçük grup yok');
select tst.check((select s.state = 'behind' and s.reason = 'hard' from public.platform_signals s where s.topic = 'homework' and s.age_band = 'A'), 'haftalık kayıtta sorun ve nedeni');
select tst.check((select count(*) from public.platform_signals) = (select public.platform_signals_save()), 'aynı hafta ikinci kez yazılınca çoğalmaz');
select tst.check((public.admin_insights() -> 'items')::text like '%"rice"%', 'panel önceliği alır');

-- 7. Yasal metin yayımlanınca: rutin adı sınıflanır. Davranış yalnız sayıyla: yaş, gün bölümü, şiddet; yazı hiç okunmaz
insert into public.abc_events (family_id, child_id, occurred_at, behavior, intensity, day_part)
  select tst.u(1000 + n), tst.u(2000 + n), (date_trunc('week', tst.d()::timestamp) + interval '12 hours') at time zone 'Europe/Istanbul' - make_interval(days => g), 'Gizli: kardeşine vurdu', 4, 'evening' from generate_series(1, 14) n cross join generate_series(2, 4) g;
insert into public.abc_events (family_id, child_id, occurred_at, behavior, intensity, day_part)
  select tst.u(1000 + n), tst.u(2000 + n), (date_trunc('week', tst.d()::timestamp) + interval '12 hours') at time zone 'Europe/Istanbul' - make_interval(days => 2), 'Gizli tırnak yeme', 2, 'morning' from generate_series(1, 6) n;
update public.app_config set value = value || '{"topics_routine_legal": true}' where key = 'analysis';
select public.admin_analysis_switch('topics', true, 'deneme gerekçesi');
select tst.check(public.admin_platform_topics() -> 'behaviors' = 'null'::jsonb, 'davranış anahtarı ayrıca açılmalı');
update public.app_config set value = value || '{"behavior": true}' where key = 'analysis';
drop view r; drop table t;
create temp table t as select public.admin_platform_topics() as x;
select tst.check((select exists (select 1 from jsonb_array_elements(x -> 'routines') q where q ->> 'topic' = 'care') from t), 'ad okununca diş rutini Öz bakım''a gider');
select tst.check((select x #>> '{behaviors,people}' = '10' and x #>> '{behaviors,records}' = '50' from t), 'davranış: 14 aile 10, 48 kayıt 50 görünür');
select tst.check((select not exists (select 1 from jsonb_array_elements(x #> '{behaviors,cells}') c where c ->> 'dim' = 'part' and c ->> 'val' = 'morning') from t), '6 ailelik sabah gizli');
select tst.check((select not exists (select 1 from jsonb_array_elements(x #> '{behaviors,cells}') c where (c ->> 'people')::integer < 10) from t), 'görünen her kutuda en az 10 aile');
select tst.check((select x::text !~* 'gizli' from t), 'davranış yazısı dönmez');
select tst.check(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and (p.proname like 'platform\_%' or p.proname like 'admin\_platform%' or p.proname like 'analysis\_%')
  and p.prosrc ~ '\mb\.(behavior|antecedent|consequence|audio_path)\M'), 'hiçbir analiz işlevi davranış yazısını okumaz');

-- 8. Küçük kutu gizleme: toplamdan çıkarılarak bulunamaz
begin;   -- tc "on commit drop": aynı işlemde okunur
drop table if exists pg_temp.tw;
create temp table tw (r text, c text, who uuid);
insert into tw select 'x', 'a', tst.u(n) from generate_series(1, 40) n;
insert into tw select 'x', 'b', tst.u(n) from generate_series(101, 115) n;
insert into tw select 'x', 'c', tst.u(n) from generate_series(201, 204) n;
insert into tw select 'y', v.c, tst.u(300 + n) from generate_series(1, 20) n cross join (values ('d'), ('e')) v(c);
insert into tw select 'z', 'f', tst.u(n) from generate_series(401, 420) n;
insert into tw select 'z', v.c, tst.u(n) from generate_series(501, 506) n cross join (values ('g'), ('h')) v(c);
select public.platform_hide(10);
select tst.check((select string_agg(c, '' order by c) from tc where hid and r = 'x') = 'bc', 'tek gizli kutu varsa en küçük görünen de gizlenir');
select tst.check((select count(*) from tc where hid and r = 'y') = 0, 'küçük kutu yoksa hiçbir şey gizlenmez');
select tst.check((select string_agg(c, '' order by c) from tc where hid and r = 'z') = 'fgh', 'iki gizli kutu aynı 6 aileyse birlikte de küçük sayılır');
drop table tw;
commit;

-- 9. Uzman gerektiren işlevde taban yalnız uzmanı olan aileler (harita ile grup tablosu aynı)
insert into public.app_events (user_id, app, event, platform, app_version, occurred_at)
  select tst.u(n), 'parent', 'message.send', 'ios', '1.0', now() - make_interval(days => 2) from generate_series(1, 60) n;
select tst.check((select v ->> 'place' = 'none' and v ->> 'reach' is null from jsonb_array_elements(public.admin_platform('parent') -> 'functions') v where v ->> 'key' = 'message'), 'uzmanı olan 10 aile yokken mesajlaşma sayısı gizli');
select tst.check((select not exists (select 1 from jsonb_array_elements(public.admin_platform_groups('parent', 'tenure') -> 'cells') c where c ->> 'fn' = 'message' and c ->> 'reach' is not null)), 'grup tablosu da aynı tabanı kullanır');
