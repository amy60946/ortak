-- Okuma motoru, ölçülen işler ve veri haritası (20261225105000_analysis_engine.sql): kapalı anahtar, yetki, ekili sonuçlar, küçük grup, sonuç ölçümü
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

-- 1. Anahtar kapalı gelir: hiçbir uç veri vermez, gece motoru çalışmaz
select tst.check(not public.analysis_on(), 'analiz kapalı gelir');
select tst.as_mfa(tst.u(902));
select tst.fails($$select public.admin_analysis_read('routine_rate')$$, 'kapalıyken okuma yok');
select tst.fails($$select public.admin_analysis_sources()$$, 'kapalıyken veri haritası yok');
select tst.fails($$select public.admin_insights()$$, 'kapalıyken öneri yok');
select tst.check((public.insight_run('test') ->> 'off')::boolean, 'kapalıyken gece motoru çalışmaz');
select tst.check(not exists (select 1 from public.insight_runs), 'kapalıyken iz bırakmaz');
select tst.fails($$select public.admin_analysis_switch('on', true, '')$$, 'gerekçesiz açılmaz');
select tst.as_user(tst.u(902));
select tst.fails($$select public.admin_analysis_switch('on', true, 'deneme gerekçesi')$$, 'ikinci adım olmadan açılmaz');
select tst.as_mfa(tst.u(901));
select tst.fails($$select public.admin_analysis_switch('on', true, 'deneme gerekçesi')$$, 'destek rolü açamaz');
select tst.as_mfa(tst.u(902));
select public.admin_analysis_switch('on', true, 'deneme gerekçesi');
select tst.check(public.analysis_on(), 'sahip açar');
select tst.fails($$select public.admin_analysis_switch('behavior', true, 'deneme gerekçesi')$$, 'davranış sayıları yasal metin hazır olmadan açılmaz');
select tst.as_mfa(tst.u(901));
select tst.fails($$select public.admin_analysis_read('routine_rate')$$, 'destek rolü okuyamaz');
select tst.fails($$select public.admin_analysis_sources()$$, 'destek rolü veri haritasını göremez');
select tst.fails($$select public.admin_insight_actions()$$, 'destek rolü ölçülen işleri göremez');
select tst.as_mfa(tst.u(902));
select tst.check(public.admin_analysis_read('routine_rate') ->> 'state' <> 'ok', 'veri yokken yorum yapmaz');

-- 2. 66 aile, 100 gündür. Sabah hep %70; akşam %35 iken 36 gün önce %70'e çıktı. 6 aile okul öncesi (küçük grup)
insert into auth.users (id, is_anonymous, email, raw_user_meta_data, created_at)
  select tst.u(n), false, 'veli' || n || '@example.com', '{"nickname":"Gizliveli"}', now() - interval '100 days' from generate_series(1, 66) n;
update public.families set created_at = now() - interval '100 days' where id in (select tst.fam(n) from generate_series(1, 66) n);
insert into public.children (id, family_id, name, avatar, age_band, created_at)
  select tst.u(100 + n), tst.fam(n), 'Gizliad', 'kedi', case when n > 60 then 'K' when n % 2 = 0 then 'A' else 'B' end, now() - interval '100 days' from generate_series(1, 66) n;
insert into public.tasks (id, family_id, title, skill, day_part, start_date, recurring, repeat_kind, created_at, created_by)
  select tst.u(1000 * k + n), tst.fam(n), 'Gizlibaşlık', 'focus', case k when 1 then 'morning' else 'evening' end, tst.d() - 100, true, 'daily', now() - interval '100 days', tst.u(n)
    from generate_series(1, 66) n, generate_series(1, 2) k;
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins)
  select tst.u(1000 * k + n), tst.u(100 + n), tst.fam(n), 'easy', 5 from generate_series(1, 66) n, generate_series(1, 2) k;
set session_replication_role = replica;
insert into public.completions (family_id, task_id, child_id, date, status, child_done_at, reviewed_at, reviewed_by)
  select tst.fam(n), tst.u(1000 * k + n), tst.u(100 + n), tst.d() - g, 'approved', (tst.d() - g + time '12:00') at time zone 'Europe/Istanbul', (tst.d() - g + time '13:00') at time zone 'Europe/Istanbul', tst.u(n)
    from generate_series(1, 66) n, generate_series(1, 2) k, generate_series(1, 90) g
   where tst.r(n || '-' || k || '-' || g) < case when k = 2 and g >= 36 then 0.35 else 0.7 end;
insert into public.activity_days (user_id, app, day) select tst.u(n), 'parent', tst.d() - g from generate_series(1, 66) n, generate_series(1, 90) g where tst.r('a' || n || '-' || g) < 0.5 on conflict do nothing;
set session_replication_role = origin;

create temp table o as select public.admin_analysis_read('routine_rate') as j;
select tst.check((select j ->> 'state' = 'ok' and j ->> 'size' = 'clear' and j ->> 'tone' = 'good' from o), 'gerçek yükseliş görülür');
select tst.check((select j -> 'driver' ->> 'dim' = 'part' and j -> 'driver' ->> 'val' = 'evening' from o), 'kaynağı akşam rutinleri');
select tst.check((select bool_and(abs((select sum((r ->> 'effect')::numeric + (r ->> 'mix')::numeric) from jsonb_array_elements(d -> 'rows') r where not coalesce((r ->> 'hidden')::boolean, false)) - (j ->> 'diff')::numeric) < 1.5)
                    from o, jsonb_array_elements(j -> 'dims') d where d ->> 'dim' = 'part'), 'kaynak payları toplam değişimi verir');
select tst.check((select not exists (select 1 from jsonb_array_elements(j -> 'dims') d, jsonb_array_elements(d -> 'rows') r
                   where d ->> 'dim' = 'age_band' and r ->> 'val' = 'K' and (r ->> 'now' is not null or r ->> 'effect' is not null or r ->> 'people' is not null)) from o), '6 ailelik grubun sayısı görünmez');
select tst.check((select j ->> 'p' is null and j::text !~ 'Gizli|@example' from o), 'okumada ad, başlık ya da e-posta yok');
select tst.fails($$select public.admin_analysis_read('behavior_count')$$, 'davranış göstergesi kapalıyken okunmaz');
select tst.fails($$select public.admin_analysis_read('yok')$$, 'bilinmeyen gösterge');

-- 3. Gece motoru: iyiye giden yazılır; geride kalan grup artık yok
select tst.check(public.insight_run('test') -> 'errors' = '[]'::jsonb, 'kurallar hatasız çalışır');
select tst.check((select count(*) = 1 from public.insights where rule_key = 'trend_good' and ref = 'routine_rate' and strength = 'strong'), 'iyi giden gösterge yazılır');
select tst.check((select measure is null from public.insights where rule_key = 'trend_good' and ref = 'routine_rate'), 'iyi gidiş "Bitti" ile kapanır, ölçüm istemez');
select tst.check(not exists (select 1 from public.insights where rule_key in ('group_gap', 'trend_down', 'week_break') and ref like 'routine_rate%'), 'olmayan sorun için öneri yok');
select tst.check((select brief is not null and ms is not null and brief::text !~ '"p":|Gizli' from public.insight_runs order by id desc limit 1), 'haftanın özeti ve süre kaydedilir');

-- 4. Uygulanan işin sonucu: işe yarayan, değişmeyen ve verisi yetmeyen
insert into public.insights (id, rule_key, ref, level, title, body, action, n, score, measure) values
  (tst.u(1), 'group_gap', 'a', 'medium', 'Akşam', 'x', 'x', 50, 1, '{"metric":"routine_rate","dim":"part","val":"evening"}'),
  (tst.u(2), 'group_gap', 'b', 'medium', 'Yaş', 'x', 'x', 50, 1, '{"metric":"routine_rate","dim":"age_band","val":"A"}'),
  (tst.u(3), 'group_gap', 'c', 'medium', 'Küçük', 'x', 'x', 50, 1, '{"metric":"routine_rate","dim":"age_band","val":"K"}'),
  (tst.u(4), 'group_gap', 'd', 'medium', 'Ölçüsüz', 'x', 'x', 50, 1, null),
  (tst.u(5), 'group_gap', 'e', 'medium', 'Yeni iş', 'x', 'x', 50, 1, '{"metric":"routine_rate","dim":"part","val":"evening"}');
select tst.fails($$select public.admin_insight_action(tst.u(4), tst.d(), 'deneme gerekçesi')$$, 'ölçüsü olmayan iş ölçülmez');
select tst.fails($$select public.admin_insight_action(tst.u(1), tst.d() + 1, 'deneme gerekçesi')$$, 'gelecekteki gün olmaz');
select public.admin_insight_action(tst.u(n), tst.d() - 36, 'deneme gerekçesi') from generate_series(1, 3) n;
select public.admin_insight_action(tst.u(5), tst.d() - 2, 'deneme gerekçesi');
select tst.fails($$select public.admin_insight_action(tst.u(5), tst.d() - 2, 'deneme gerekçesi')$$, 'aynı iş iki kez ölçülmez');
select tst.check(public.insight_actions_check() = 3, 'yalnız süresi dolan ölçülür');
select tst.check((select verdict = 'better' and (result ->> 'effect')::numeric between 25 and 45 from public.insight_actions where insight_id = tst.u(1)), 'işe yarayan iş: iyileşti');
select tst.check((select verdict = 'same' from public.insight_actions where insight_id = tst.u(2)), 'herkeste olan artış bu işin başarısı sayılmaz');
select tst.check((select verdict = 'no_data' and result::text !~ 'before' from public.insight_actions where insight_id = tst.u(3)), 'küçük grupta sonuç yazılmaz');
select tst.check((select verdict = 'waiting' from public.insight_actions where insight_id = tst.u(5)), 'yeni iş bekler');
select tst.check(public.insight_measuring(tst.u(5)) and not public.insight_measuring(tst.u(1)), 'ölçülen iş işaretlenir');
select public.insight_put('group_gap', 'e', 'medium', 'Yeni iş', 'x', 'x', '{}', 50, 1, null);
select tst.check((select status = 'done' from public.insights where id = tst.u(5)), 'ölçüm sürerken öneri geri açılmaz');
select tst.check(jsonb_array_length(public.admin_insight_actions()) = 4, 'ölçülen işler listelenir');
select public.admin_insight_action_cancel((select id from public.insight_actions where insight_id = tst.u(5)), 'yanlış girildi');
select tst.check((select count(*) from public.insight_actions where insight_id = tst.u(5) and verdict = 'waiting') = 0, 'ölçüm bırakılabilir');
select tst.check((select count(*) >= 5 from public.admin_audit where action like 'insight.action%'), 'her ölçüm işlemi kayda geçer');

-- 5. Takvim ve veri haritası
select tst.fails($$select public.admin_calendar_add('Yanlış', tst.d(), tst.d() - 3, 'deneme gerekçesi')$$, 'bitişi başından önce olamaz');
select public.admin_calendar_add('Kampanya', tst.d() - 10, tst.d() - 5, 'deneme gerekçesi');
select tst.check((select public.admin_analysis_read('routine_rate') -> 'context' @> '[{"label":"Kampanya"}]'), 'takvim notu okumada görünür');
create temp table h as select public.admin_analysis_sources() as j;
select tst.check((select (s ->> 'rows')::integer = 132 and (s ->> 'who')::integer = 65 from h, jsonb_array_elements(j -> 'sources') s where s ->> 'key' = 'tasks'), 'veri haritası sayıları doğru, aile sayısı 5''in katı');
select tst.check((select s ->> 'state' = 'locked' from h, jsonb_array_elements(j -> 'sources') s where s ->> 'key' = 'abc_events'), 'davranış kayıtları kilitli görünür');
select tst.check((select jsonb_array_length(j -> 'never') = 6 and (j -> 'capacity' ->> 'run_ms') is not null and j::text !~ 'Gizli|@example' from h), 'okunmayanlar ve kapasite yazılı');

-- 6. İç işlevler panelden çağrılamaz
select tst.check(not has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute'), 'kapalı: ' || f)
  from unnest(array['public.analysis_read(text)', 'public.analysis_scan()', 'public.analysis_brief()', 'public.insight_engine_run(text,integer)', 'public.insight_actions_check()', 'public.analysis_gaps(text,integer,integer)', 'public.analysis_load(text,date,date,date,date)']) f;
select tst.check(not has_table_privilege('authenticated', t, 'select'), 'tablo kapalı: ' || t) from unnest(array['public.insight_actions', 'public.analysis_calendar']) t;

-- iki kırılımlı kutu: yanında 10'dan az aile kalıyorsa yazılmaz
drop table if exists pg_temp.ax;
create temp table ax (who uuid, per integer, age_band text, part text);
insert into ax select tst.u(n), 1, 'A', case when n <= 30 then 'morning' else 'noon' end from generate_series(1, 34) n;     -- A: 30 sabah, 4 öğle
insert into ax select tst.u(n), 1, 'B', case when n <= 130 then 'morning' else 'noon' end from generate_series(101, 150) n;  -- B: 30 sabah, 20 öğle
select tst.check((select string_agg(val || '/' || val2, ' ' order by val, val2) from public.analysis_pairs_unsafe(array['age_band|part'], 10)) = 'A/morning B/noon', 'kalanı 4 aile olan iki kutu yazılmaz, ötekiler yazılır');
select tst.check(public.insight_group('part', 'night') = 'gece rutinleri', 'gece ham kodla yazılmaz');

-- düşüş ile "geçen hafta bozuldu" kuralının en az kişi sınırı farklıysa öneri iki kuralın arasında kaybolmaz
begin;
create or replace function public.analysis_scan() returns void language plpgsql security definer set search_path = '' as $$ begin null; end $$;
create temp table scan_read (metric text primary key, j jsonb) on commit drop;
insert into scan_read values ('routine_rate', '{"state": "ok", "p": 0.0001, "size": "clear", "tone": "bad", "unit": "pct", "name": "Rutin tamamlama", "who": "family", "reach": 40, "people": 40, "diff": -25,
  "now": 50, "before": 75, "text": "Düştü.", "context": [], "week": {"out": true, "week": "2026-12-14", "value": 40, "low": 60, "high": 85}}');
create function tst.oneri(p_en_az integer) returns text language plpgsql as $$
begin
  delete from public.insights where rule_key in ('trend_down', 'week_break');
  update public.insight_rules set enabled = true, min_n = case key when 'week_break' then p_en_az else 10 end where key in ('trend_down', 'week_break');
  perform public.insight_engine_run(u.key, u.min_n) from public.insight_rules u where u.key in ('trend_down', 'week_break');
  return (select string_agg(rule_key, ',' order by rule_key) from public.insights where rule_key in ('trend_down', 'week_break'));
end $$;
select tst.check(tst.oneri(10) = 'week_break', 'bir haftalık bozulma tek öneri olur');
select tst.check(tst.oneri(500) = 'trend_down', 'haftalık kural sessizse düşüş önerisi yazılır');
rollback;
