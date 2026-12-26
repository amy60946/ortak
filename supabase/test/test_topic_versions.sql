-- Konu sınıflaması sürümleri (20261225180000_topic_versions.sql, 20261225181000_topic_data.sql): kural, ölçü, yayına alma, geri dönüş, kilit, gizlilik, yük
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
create or replace function tst.k(p_kind text, p_text text, p_icon text default '') returns text language sql stable security definer set search_path = '' as $$
  select c.topic || '/' || c.conf || '/' || c.why from public.topic_classify(p_kind, public.topic_active(p_kind), array[p_text], array[p_icon]) c $$;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(901), false, 'destek@example.com', '{"nickname":"Destek"}'), (tst.u(902), false, 'sahip@example.com', '{"nickname":"Sahip"}');
insert into public.admin_users (user_id, role) values (tst.u(901), 'support'), (tst.u(902), 'owner');

-- 1. Kurulum: ölçüyü geçen sürüm yayında, geçemeyen taslakta
select tst.check(public.topic_active('routine') = 2 and public.topic_active('behavior') = 1, 'yayındaki sürümler: rutin 2, davranış 1');
select tst.check((select status = 'retired' and activated_at is not null from public.topic_versions where kind = 'routine' and no = 1), 'ilk kurallar emekli, geri dönülebilir');
select tst.check((select status = 'draft' from public.topic_versions where kind = 'routine' and no = 3) and public.topic_blocked('routine', 3) is not null, '3. sürüm daha çok yanıldığı için taslakta');
select tst.check(not exists (select 1 from public.topic_versions v, jsonb_array_elements(v.rules) r where not exists (select 1 from public.topic_labels(v.kind) l where l.key = r ->> 't')), 'her kuralın konusu listede');
select tst.check(not exists (select 1 from public.topic_gold g where g.topic <> 'other' and not exists (select 1 from public.topic_labels(g.kind) l where l.key = g.topic)), 'deneme setindeki her konu listede');
select tst.check(not exists (select 1 from public.topic_gold a join public.topic_gold b on a.kind = b.kind and a.part = 'check' and b.part = 'tune' and public.topic_plain(a.text) = public.topic_plain(b.text) and a.icon = b.icon), 'ölçü yarısı ile ayar yarısı örtüşmez');

-- 2. Ölçü (kural değişirse bu sayılar düşmemeli)
select tst.check((m ->> 'precision')::numeric >= 97 and (m ->> 'coverage')::numeric >= 70 and (m ->> 'high_precision')::numeric >= 97, 'rutin 2. sürüm: ' || (m - 'topics' - 'misses')::text) from public.topic_measure('routine', 2) m;
select tst.check((m ->> 'precision')::numeric < 85, 'rutin 1. sürüm daha çok yanılıyor: ' || (m ->> 'precision')) from public.topic_measure('routine', 1) m;
select tst.check((m ->> 'precision')::numeric >= 92 and (m ->> 'coverage')::numeric >= 70, 'davranış 1. sürüm: ' || (m - 'topics' - 'misses')::text) from public.topic_measure('behavior', 1) m;
select tst.check((m ->> 'n')::integer = (select count(*) from public.topic_gold where kind = 'routine' and part = 'check')
  and (select sum((t ->> 'labelled')::integer) from jsonb_array_elements(m -> 'topics') t) = (m ->> 'labelled')::integer
  and (select sum((t ->> 'good')::integer) from jsonb_array_elements(m -> 'topics') t) = (m ->> 'good')::integer, 'konu toplamları genel sayıyla tutar') from public.topic_measure('routine', 2) m;

-- 3. Tek tek örnekler
select tst.check(tst.k('routine', 'DİŞLERİNİ FIRÇALA!!') like 'care/high/%' and tst.k('routine', '20 şınav çek') like 'move/%' and tst.k('routine', 'Sınava hazırlan') like 'homework/%', 'büyük harf, noktalama, şınav ve sınav');
select tst.check(tst.k('routine', 'asdf qwer') = 'other/none/none' and tst.k('routine', '') = 'other/none/none' and tst.k('routine', '⭐⭐⭐') = 'other/none/none', 'anlamsız ve boş ad konu almaz');
select tst.check(split_part(tst.k('routine', 'asdf qwer', '🪥'), '/', 1) = 'other', 'ad okunup bir şey söylemiyorsa simge tek başına konu vermez');
select tst.check(tst.k('routine', null, '🪥') = 'care/icon/icon' and tst.k('routine', null, '🛏️') = 'tidy/icon/icon' and tst.k('routine', null, '⭐') = 'other/none/none', 'ad okunmuyorsa yalnız simge');
select tst.check((select count(*) from public.topic_classify('routine', 2, array['Diş fırçala', null, 'x']::text[], array['', '🪥', '']::text[])) = 3, 'girdi kadar satır döner');
select tst.check((select count(*) from public.topic_classify('routine', 2, null, null)) = 0 and (select count(*) from public.topic_classify('routine', 99, array['a'], array[''])) = 0, 'boş girdi ve olmayan sürüm boş döner');
select tst.check(public.analysis_topic(E'a''; drop table public.tasks; --', '⭐') = 'other' and public.analysis_topic(repeat('(', 200), '') = 'other' and to_regclass('public.tasks') is not null, 'yazı komut ya da kalıp olarak çalışmaz');

-- 4. Yazılmış sürüm değişmez; yetki; ölçüyü geçemeyen açılmaz; geri dönüş
select tst.fails($$update public.topic_versions set rules = '[]' where kind = 'routine' and no = 2$$, 'yayındaki kural değiştirilemez');
select tst.fails($$insert into public.topic_versions (kind, no, status, title, rules) values ('routine', 50, 'active', 'x', '[]')$$, 'aynı anda iki sürüm yayında olamaz');
select tst.as_mfa(tst.u(901)); set role authenticated;
select tst.fails($$select public.admin_topic_quality('routine')$$, 'destek rolü ölçüyü göremez');
select tst.fails($$select public.admin_topic_try('routine', 'a')$$, 'destek rolü deneme kutusunu kullanamaz');
select tst.fails($$select public.admin_topic_activate('routine', 1, 'deneme gerekçesi')$$, 'destek rolü sürüm değiştiremez');
select tst.fails($$select public.admin_topic_behaviors()$$, 'destek rolü davranış konusunu göremez');
select tst.fails($$select * from public.topic_versions$$, 'tablo istemciye kapalı');
select tst.fails($$select * from public.topic_gold$$, 'deneme seti istemciye kapalı');
select tst.fails($$select * from public.behavior_topic_weeks$$, 'davranış toplamları istemciye kapalı');
select tst.as_user(tst.u(902));
select tst.fails($$select public.admin_topic_quality('routine')$$, 'iki adımlı giriş yoksa açılmaz');
select tst.as_mfa(tst.u(902));
select tst.fails($$select public.admin_topic_activate('routine', 3, 'deneme gerekçesi')$$, 'ölçüyü geçemeyen sürüm açılmaz');
select tst.fails($$select public.admin_topic_activate('routine', 99, 'deneme gerekçesi')$$, 'olmayan sürüm açılmaz');
select tst.fails($$select public.admin_topic_activate('routine', 1, '')$$, 'gerekçesiz sürüm değişmez');
select tst.fails($$select public.admin_topic_quality('baska')$$, 'geçersiz tür');
select tst.fails($$select public.admin_topic_quality(null)$$, 'boş tür');
select public.admin_topic_activate('routine', 1, 'geri dönüş denemesi');
reset role;
select tst.check(public.topic_active('routine') = 1 and public.analysis_topic('asdf qwer', '🪥') = 'care', 'önceki sürüme dönüldü ve hemen uygulanıyor');
select tst.check((select count(*) = 1 from public.topic_versions where kind = 'routine' and status = 'active'), 'tek sürüm yayında');
set role authenticated; select public.admin_topic_activate('routine', 2, 'yeniden yeni kurallar'); reset role;
select tst.check(public.topic_active('routine') = 2 and (select count(*) = 2 from public.admin_audit where action = 'topic.activate'), 'geri alındı, iki değişiklik de günlükte');
select tst.check((select before = '{"no": 1}' and after = '{"no": 2}' from public.admin_audit where action = 'topic.activate' order by id desc limit 1), 'günlük önceki ve yeni sürümü yazar');

-- 5. Deneme kutusu iz bırakmaz
create temp table say as select (select count(*) from public.admin_audit) as a, (select count(*) from public.topic_gold) as g;
set role authenticated;
select tst.check(x @> '[{"no": 2, "status": "active", "topic": "care"}]' and jsonb_array_length(x) = 3, 'deneme kutusu her sürümün sonucunu verir') from public.admin_topic_try('routine', 'Diş fırçala', '') x;
select tst.fails($$select public.admin_topic_try('routine', '')$$, 'boş ad denenmez');
select tst.fails($$select public.admin_topic_try('routine', repeat('a', 161))$$, 'çok uzun ad denenmez');
reset role;
select tst.check((select s.a = (select count(*) from public.admin_audit) and s.g = (select count(*) from public.topic_gold) from say s), 'denenen ad saklanmaz');

-- 6. Canlı rutinler: 60 aile; kilit kapalıyken yalnız simge
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) select tst.u(n), false, 'v' || n || '@example.com', '{"nickname":"V"}' from generate_series(1, 60) n;
set session_replication_role = replica;
insert into public.families (id, name, created_at) select tst.u(1000 + n), 'Gizli Aile', now() - interval '60 days' from generate_series(1, 60) n;
insert into public.profiles (id, family_id, nickname) select tst.u(n), tst.u(1000 + n), 'V' from generate_series(1, 60) n on conflict (id) do update set family_id = excluded.family_id;
insert into public.children (id, family_id, name, avatar, age_band, created_at) select tst.u(2000 + n), tst.u(1000 + n), 'Gizli Çocuk', 'kedi', 'A', now() - interval '60 days' from generate_series(1, 60) n;
insert into public.tasks (id, family_id, title, emoji, skill, day_part, start_date, recurring, repeat_kind, created_at)
  select tst.u(3000 + 100 * t + n), tst.u(1000 + n), (array['Matematik ödevi yap', 'Gizli bir iş', 'Diş fırçala'])[t], (array['⭐', '🪥', '📖'])[t], 'focus', 'evening', tst.d() - 56, true, 'daily', now() - interval '57 days'
    from generate_series(1, 60) n cross join generate_series(1, 3) t;
insert into public.abc_events (family_id, child_id, occurred_at, antecedent, behavior, consequence, intensity, day_part)
  select tst.u(1000 + n), tst.u(2000 + n), date_trunc('week', now() at time zone 'Europe/Istanbul') at time zone 'Europe/Istanbul' - make_interval(days => 3 + g), 'Gizli önce', case when n <= 30 then 'Tableti bırakmadı' when n <= 55 then 'Gizli çok bağırdı ağladı' else 'Tırnağını yedi' end, 'Gizli sonra', 2 + g % 4, 'evening'
    from generate_series(1, 60) n cross join generate_series(1, 4) g;
set session_replication_role = origin;
select tst.check((select count(*) from public.topic_tasks()) = 180 and (select count(*) = count(distinct x.id) from public.topic_tasks() x), 'her rutin bir kez');
select tst.check((select jsonb_object_agg(q.k, q.n) from (select t.title || '>' || x.topic as k, count(*) as n from public.topic_tasks() x join public.tasks t on t.id = x.id group by 1) q)
  = '{"Diş fırçala>reading": 60, "Gizli bir iş>care": 60, "Matematik ödevi yap>other": 60}', 'kilit kapalı: ad okunmaz, yalnız simge konuşur');
set role authenticated;
select tst.fails($$select public.admin_analysis_switch('topics', true, 'deneme gerekçesi')$$, 'rutin adı yasal metin olmadan okunmaz');
select tst.fails($$select public.admin_analysis_switch('topics_behavior', true, 'deneme gerekçesi')$$, 'davranış yazısı yasal metin olmadan okunmaz');
reset role;
update public.app_config set value = value || '{"topics_routine_legal": true}' where key = 'analysis';
set role authenticated;
select public.admin_analysis_switch('topics', true, 'deneme gerekçesi');
select tst.fails($$select public.admin_analysis_switch('topics_behavior', true, 'deneme gerekçesi')$$, 'rutin izni davranış yazısını açmaz');
select tst.fails($$select public.admin_topic_behaviors()$$, 'ana anahtar kapalıyken davranış konusu yok');
reset role;
select tst.check((select jsonb_object_agg(q.k, q.n) from (select t.title || '>' || x.topic as k, count(*) as n from public.topic_tasks() x join public.tasks t on t.id = x.id group by 1) q)
  = '{"Diş fırçala>care": 60, "Gizli bir iş>other": 60, "Matematik ödevi yap>homework": 60}', 'kilit açık: ad konuyu düzeltir, belirsiz ad Bilinmiyor kalır');
update public.app_config set value = value || '{"on": true}' where key = 'analysis';
set role authenticated;
select tst.check(q -> 'live' = '{"found": 67, "routines": 180}' and (q ->> 'active')::integer = 2 and jsonb_array_length(q -> 'versions') = 3 and q::text not like '%Gizli%', 'canlı pay: 180 rutinin yüzde 67''si') from public.admin_topic_quality('routine') q;
select tst.check(q -> 'live' = 'null'::jsonb and not (q ->> 'on')::boolean and not (q ->> 'legal')::boolean, 'davranış ölçüsü yalnız deneme setinden') from public.admin_topic_quality('behavior') q;

-- 7. Davranış konusu: üç anahtar birlikte gerekir; kapsamı yasal metin söyler; yalnız toplam yazılır
select tst.check(public.admin_topic_behaviors() = '{"on": false, "legal": false}', 'kilit kapalı: tek sayı bile yok');
reset role;
update public.app_config set value = value || '{"topics_behavior": true, "behavior": true}' where key = 'analysis';
select tst.check(not public.topics_behavior_on(), 'yasal kilit olmadan ayar tek başına yetmez');
update public.app_config set value = value || '{"topics_behavior_legal": true}' where key = 'analysis';
select tst.check(not public.topics_behavior_on() and public.topic_behavior_roll() = 0 and not exists (select 1 from public.topic_behavior_rows(current_date - 90, current_date)), 'kapsamı yazılmamış kilit (true) kapalı sayılır, kayıt okunmaz');
update public.app_config set value = value || '{"topics_behavior_legal": "all"}' where key = 'analysis';
select tst.check(not public.topics_behavior_on(), '"all" diye bir kapsam yok: kapalı');
update public.app_config set value = value || '{"topics_behavior_legal": "consent", "behavior": false}' where key = 'analysis';
select tst.check(not public.topics_behavior_on(), 'davranış sayıları kapalıysa konu da kapalı');
update public.app_config set value = value || '{"behavior": true, "topics_behavior": false}' where key = 'analysis';
select tst.check(not public.topics_behavior_on(), 'kendi anahtarı kapalıysa kapalı');
set role authenticated; select public.admin_analysis_switch('topics_behavior', true, 'deneme gerekçesi');
select tst.check((select x ->> 'on' = 'true' and x -> 'people' = 'null' from public.admin_topic_behaviors() x), 'izin defteri yokken kilit açılsa bile kimse girmez');
reset role;
select tst.check(not exists (select 1 from public.topic_behavior_rows(current_date - 90, current_date)) and not exists (select 1 from public.behavior_topic_weeks), 'defter yokken hiçbir yazı okunmaz, hiçbir toplam yazılmaz');
-- defter kurulmuş gibi: izinli çocuklar geçici tablodan (yalnız bu test)
create table tst.izin (child_id uuid primary key);
insert into tst.izin select c.id from public.children c;
create or replace function public.topic_behavior_children() returns table (child_id uuid) language sql stable security definer set search_path = '' as $$ select i.child_id from tst.izin i $$;
set role authenticated;
create temp table b as select public.admin_topic_behaviors() as x;
select tst.check((select x ->> 'people' = '60' and x::text not like '%Gizli%' and x::text not like '%bağırdı%' and x::text not like '%Tablet%' from b), 'yalnız sayı döner: ' || left((select x -> 'cells' from b)::text, 300));
select tst.check((select not exists (select 1 from jsonb_array_elements(x -> 'cells') c where (c ->> 'people')::integer < 10 or c ->> 'topic' = 'b_habit') from b), '5 ailelik konu görünmez');
select tst.check((select count(*) = 1 from b, jsonb_array_elements(b.x -> 'cells') c), 'gizli konu toplamdan çıkarılamaz: bir konu daha gizlenir');
select tst.check((select c @> '{"topic": "b_screen", "people": 30, "reach": 50, "records": 120, "link": "screen"}' and jsonb_array_length(c -> 'options') > 0 and c -> 'cells' @> '[{"dim": "age_band", "val": "A", "people": 30}]' from b, jsonb_array_elements(b.x -> 'cells') c), 'ekran konusu: 30 aile, 120 kayıt, yapılabilecek işler');
reset role;
-- toplu veri: hafta × konu; kişi yok
select tst.check((select count(*) >= 1 and min(people) >= 10 and bool_and(records % 5 = 0 and rule_no = 1) from public.behavior_topic_weeks), 'haftalık toplamlar yazıldı');
select tst.check((select string_agg(c.column_name, ',' order by c.ordinal_position) = 'week,topic,people,records,strong,rule_no,made_at' from information_schema.columns c where c.table_schema = 'public' and c.table_name = 'behavior_topic_weeks'), 'toplam tablosunda kişi, çocuk ya da yazı sütunu yok');
select tst.check(not exists (select 1 from information_schema.columns c where c.table_schema = 'public' and c.table_name = 'abc_events' and c.column_name ~ 'topic|konu'), 'konu davranış kaydına yazılmaz');
-- ebeveyn, uzman ve çocuk konuyu hiçbir yerden alamaz
select tst.check(not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname not like 'admin\_%' and p.prosrc ~ 'topic_classify|topic_tasks|topic_behavior|topics_behavior|behavior_topic_weeks'
  and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))), 'konuyu veren işlevlerin hiçbiri uygulamalardan çağrılamaz');
select tst.check(not has_table_privilege('authenticated', 'public.behavior_topic_weeks', 'select') and not has_table_privilege('anon', 'public.behavior_topic_weeks', 'select'), 'toplam tablosu istemciye kapalı');
create or replace function tst.nerede() returns text language sql stable as $$ select coalesce(string_agg(p.proname, ', '), '-') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosrc ~ 'topics_behavior_on\(\)' and p.prosrc ~ 'abc_events' $$;
select tst.check(tst.nerede() = 'topic_behavior_rows', 'davranış yazısı tek yerde okunur: ' || tst.nerede());
-- yalnız ayrı izni olanlar; genel analiz izni (1B) bu yazıyı açmaz; izin geri alınınca kayıt hemen ve toplamdan da çıkar
delete from tst.izin; insert into tst.izin select tst.u(2000 + n) from generate_series(1, 24) n;
select tst.check((select count(distinct x.who) = 24 and count(distinct x.topic) = 1 from public.topic_behavior_rows(current_date - 90, current_date) x), 'yalnız izinli 24 ailenin kayıtları okunur');
set role authenticated;
select tst.check(x -> 'cells' -> 0 @> '{"people": 20, "reach": 100}', 'panelde yalnız izinliler: ' || left((x -> 'cells' -> 0)::text, 90)) from public.admin_topic_behaviors() x;
reset role;
select tst.check((select bool_and(people <= 20) from public.behavior_topic_weeks), 'izin azalınca son 12 haftanın toplamı da yeniden yazılır');
delete from tst.izin where child_id in (select tst.u(2000 + n) from generate_series(1, 20) n);
select tst.check((select count(distinct x.who) = 4 from public.topic_behavior_rows(current_date - 90, current_date) x), 'izin geri alınınca kayıt hemen çıkar');
select tst.check(public.topic_behavior_roll() = 0, '4 aile için toplam yazılmaz');
select tst.check(not exists (select 1 from public.behavior_topic_weeks), 'eski toplam da silinir');
select tst.check((select p.prosrc !~ 'child_analysis_children' from pg_proc p where p.proname = 'topic_behavior_rows'), 'genel analiz izni bu yazıyı açmaz');
set role authenticated;
select public.admin_analysis_switch('topics_behavior', false, 'deneme gerekçesi');
select tst.check(public.admin_topic_behaviors() ->> 'on' = 'false', 'anahtar kapanınca hemen kapanır');
reset role;

-- 8. Yük: 60.000 farklı ad
create temp table yuk as select array_agg(g.text || ' ' || n) as t, array_agg(g.icon) as i from public.topic_gold g cross join generate_series(1, 75) n;
do $$ declare t0 timestamptz := clock_timestamp(); n integer; ms numeric; begin
  select count(*) into n from yuk y cross join lateral public.topic_classify('routine', 2, y.t, y.i) c;
  ms := extract(epoch from clock_timestamp() - t0) * 1000;
  raise notice 'yük: % ad, % ms', n, round(ms);
  if n < 60000 or ms > 45000 then raise exception 'TEST BAŞARISIZ: sınıflama yavaş (% ad, % ms)', n, round(ms); end if;
end $$;
