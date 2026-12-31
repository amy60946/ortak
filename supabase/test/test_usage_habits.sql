-- Kullanım alışkanlıkları (20261225190000_usage_habits.sql): yerleştirilmiş kalıplar geri bulunuyor mu, küçük sayılar gizli mi, yetki, önbellek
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
create or replace function tst.at(p_day date, p_h numeric) returns timestamptz language sql stable as $$ select (p_day::timestamp + make_interval(mins => (p_h * 60)::integer)) at time zone 'Europe/Istanbul' $$;
create or replace function tst.item(x jsonb, k text) returns jsonb language sql immutable as $$ select i from jsonb_array_elements(x -> 'items') i where i ->> 'key' = k $$;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(901), false, 'destek@example.com', '{"nickname":"Destek"}'), (tst.u(902), false, 'sahip@example.com', '{"nickname":"Sahip"}');
insert into public.admin_users (user_id, role) values (tst.u(901), 'support'), (tst.u(902), 'owner');

-- 1. Liste: anahtarlar tek, kalıplar geçerli, uygulamaların bugün gönderdiği her ekran bir satıra düşüyor
select tst.check((select count(*) = count(distinct (i.app, i.key)) from public.usage_items() i), 'öğe anahtarları tek');
select tst.check((select count(*) = 0 from public.usage_items() i where (i.kind = 'data') <> (i.pattern is null)), 'yalnız tablo satırlarında kalıp yok');
select tst.check(not exists (select 1 from unnest(array['parent>screen.tasks', 'parent>screen.progress', 'parent>screen.family', 'parent>screen.create_task', 'parent>screen.task_details', 'parent>screen.chat',
    'parent>screen.notifications', 'parent>screen.observation', 'parent>screen.rewards', 'parent>task.review', 'parent>routine.add', 'parent>child.reminders_cap', 'parent>message.send', 'child>screen.map', 'child>act.pet_fed',
    'child>task.done', 'child>act.runner_played', 'clinic>screen.home', 'clinic>screen.client:goals', 'clinic>membership.choose', 'clinic>report.trend_open', 'clinic>rec.accept']) x(v)
  where x.v <> 'parent>screen.create_task' and not exists (select 1 from public.usage_items() i where i.app = split_part(x.v, '>', 1) and split_part(x.v, '>', 2) ~ ('^(' || i.pattern || ')$'))), 'bilinen olaylar bir satıra düşer');
select tst.check(not exists (select 1 from (values ('parent', 'task.review_undo'), ('parent', 'screen.progress_x'), ('clinic', 'screen.client:'), ('child', 'act.pet_fedx')) v(a, e) join public.usage_items() i on i.app = v.a and v.e ~ ('^(' || i.pattern || ')$')), 'benzer adlı olay karışmaz');

-- 2. Uydurma aileler. 60 aile + 1 deneme hesabı. Herkes 12 hafta boyunca pazartesi, çarşamba, cuma akşam 19'da girer.
create temp table g as select (date_trunc('week', now() at time zone 'Europe/Istanbul')::date - 84 + 7 * w + d) as day, w, d from generate_series(0, 11) w cross join generate_series(0, 6) d;
grant select on g to public;
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) select tst.u(n), false, 'v' || n || '@example.com', '{"nickname":"V"}' from generate_series(1, 61) n;
set session_replication_role = replica;
insert into public.families (id, name, created_at) select tst.u(1000 + n), 'Gizli Aile', now() - interval '200 days' from generate_series(1, 61) n;
insert into public.profiles (id, family_id, nickname) select tst.u(n), tst.u(1000 + n), 'V' from generate_series(1, 61) n on conflict (id) do update set family_id = excluded.family_id;
insert into public.children (id, family_id, name, avatar, age_band, created_at) select tst.u(2000 + n), tst.u(1000 + n), 'Gizli Çocuk', 'kedi', 'A', now() - interval '200 days' from generate_series(1, 61) n;
insert into public.activity_days (user_id, app, day) select tst.u(n), 'parent', g.day from generate_series(1, 61) n cross join g where g.d in (0, 2, 4) on conflict do nothing;
-- olaylar: açılış, Rutinler (herkes); Gelişim: son 4 haftada 1-30 (pazartesi ve çarşamba), önceki 4 haftada 1-15; Aile sekmesi yalnız 1-9 (görünmemeli)
insert into public.app_events (user_id, app, event, props, session_id, occurred_at, created_at)
  select tst.u(n), 'parent', e.ev, e.p, md5(n || '-' || g.day)::uuid, tst.at(g.day, 19 + e.o / 60.0), tst.at(g.day, 19.5)
    from generate_series(1, 61) n cross join g
    cross join lateral (values ('app.open', case when g.w >= 8 and n <= 20 then '{"cv": 2}'::jsonb else '{}'::jsonb end, 0, true), ('screen.tasks', '{}', 1, true),
      ('screen.progress', '{}', 2, (n = 61 or (g.w >= 8 and n <= 30 and g.d in (0, 2)) or (g.w between 4 and 7 and n <= 15 and g.d = 0))),
      ('screen.family', '{}', 3, n <= 9 and g.w >= 8), ('screen.me', '{}', 4, n <= 16 and g.w >= 8), ('gizli.olay', '{"x": "Gizli"}', 5, true)) e(ev, p, o, ok)
   where g.d in (0, 2, 4) and e.ok;
insert into public.tasks (id, family_id, title, emoji, skill, day_part, start_date, recurring, repeat_kind, created_at)
  select tst.u(3000 + 100 * t + n), tst.u(1000 + n), (array['Sabah dişlerini fırçala', 'Gizli kitap oku'])[t], (array['🪥', '📖'])[t], 'focus', 'evening', (select min(day) from g), true, 'daily', now() - interval '150 days'
    from generate_series(1, 60) n cross join generate_series(1, 2) t where t = 1 or n <= 24;
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins) select t.id, c.id, t.family_id, 'medium', 5 from public.tasks t join public.children c on c.family_id = t.family_id;
-- diş: 7 günde 5 yapılır; kitap: 7 günde 2. Son hafta 41-60 hiçbir şey yapmaz (rutin kullanma düşer)
insert into public.completions (family_id, task_id, child_id, date, status, reviewed_by, child_done_at, reviewed_at)
  select t.family_id, t.id, c.id, g.day, 'approved', null, tst.at(g.day, 18), tst.at(g.day, 20)
    from public.tasks t join public.children c on c.family_id = t.family_id cross join g
   where case when t.emoji = '🪥' then g.d < 5 else g.d < 2 end and not (g.w = 11 and t.family_id in (select tst.u(1000 + n) from generate_series(41, 60) n));
insert into public.internal_accounts (kind, id) values ('family', tst.u(1061));
set session_replication_role = origin;

-- 3. Yetki ve anahtar
select tst.as_mfa(tst.u(902)); set role authenticated;
select tst.fails($$select public.admin_usage('parent')$$, 'analiz kapalıyken açılmaz');
reset role; update public.app_config set value = value || '{"on": true}' where key = 'analysis';
select tst.as_mfa(tst.u(901)); set role authenticated;
select tst.fails($$select public.admin_usage('parent')$$, 'destek rolü göremez');
select tst.fails($$select * from public.usage_cache$$, 'önbellek istemciye kapalı');
select tst.as_mfa(tst.u(902));
select tst.fails($$select public.admin_usage('oyun')$$, 'olmayan uygulama');
select tst.fails($$select public.admin_usage('parent', 5)$$, 'olmayan dönem');
select tst.fails($$select public.admin_usage(null)$$, 'boş uygulama');

-- 4. Yerleştirilen kalıplar geri geliyor
create temp table r as select public.admin_usage('parent', 4) as x;
select tst.check((select tst.item(x, 'tab_progress') @> '{"state": "ok", "people": 30, "reach": 50, "prev": 25, "days_week": 2.0, "per_week": 2.0, "again": 100}' from r), 'Gelişim: ' || (select tst.item(x, 'tab_progress') from r)::text);
select tst.check((select (tst.item(x, 'tab_progress') ->> 'move_p')::numeric < 0.05 from r), 'Gelişim artışı rastlantı değil');
select tst.check((select tst.item(x, 'tab_progress') -> 'trend' = '[null, null, null, null, 25, 25, 25, 25, 50, 50, 50, 50]' from r), 'Gelişim 12 haftalık gidiş');
select tst.check((select tst.item(x, 'tab_routines') @> '{"reach": 100, "prev": 100, "days_week": 3.0, "people": 60}' and tst.item(x, 'tab_routines') -> 'move_p' = 'null' from r), 'Rutinler sekmesi herkeste, deneme hesabı sayılmadı');
select tst.check((select tst.item(x, 'tab_family') @> '{"state": "few", "people": null, "reach": null, "per_week": null}' from r), '9 ailelik satırda sayı yok');
select tst.check((select tst.item(x, 'tab_family') -> 'trend' = (select jsonb_agg(null::integer) from generate_series(1, 12)) from r), '9 ailelik satırın gidişi de boş');
select tst.check((select tst.item(x, 'gift') ->> 'state' = 'none' from r), 'hiç kaydı olmayan satır ayrı yazılır');
select tst.check((select tst.item(x, 'tab_me') @> '{"state": "ok", "reach": 80, "people": 15}' from r), 'yeni sayım yalnız güncel uygulamalara göre: 20 ailede 16: ' || (select tst.item(x, 'tab_me') from r)::text);
select tst.check((select tst.item(x, 'tab_expert') ->> 'state' = 'none' from r), 'yeni sayım başladı ama bu ekranın kaydı yok');
select tst.check((select tst.item(x, 'done') @> '{"state": "ok", "reach": 100}' from r), '"Yaptım" kendi tablomuzdan');
select tst.check((select x -> 'rhythm' @> '{"people": 60, "prev": 60, "days_week": 3.0, "visits_week": 3.0, "bins": [{"days": "1", "share": 0}, {"days": "2-3", "share": 100}, {"days": "4-5", "share": 0}, {"days": "6-7", "share": 0}]}' from r), 'giriş düzeni: ' || (select (x -> 'rhythm') - 'series' - 'heat' - 'paths' from r)::text);
select tst.check((select jsonb_array_length(x -> 'rhythm' -> 'series') = 12 and not exists (select 1 from jsonb_array_elements(x -> 'rhythm' -> 'series') s where s ->> 'people' <> '60' or s ->> 'days' <> '3.0') from r), '12 haftada da 60 aile, haftada 3 gün');
select tst.check((select (select sum((h ->> 'share')::numeric) from jsonb_array_elements(x -> 'rhythm' -> 'heat') h) between 99 and 101 and not exists (select 1 from jsonb_array_elements(x -> 'rhythm' -> 'heat') h where h ->> 'part' <> 'evening' or h ->> 'dow' not in ('1', '3', '5')) from r), 'girişler akşam, pazartesi çarşamba cuma');
select tst.check((select x -> 'rhythm' -> 'paths' @> '[{"from": "tab_routines", "to": "tab_progress"}]' and x -> 'rhythm' -> 'paths' <> '[]' and x::text not like '%tab_family", "from%' from r), 'Rutinler''den Gelişim''e geçiş: ' || (select x -> 'rhythm' -> 'paths' from r)::text);
select tst.check((select not exists (select 1 from jsonb_array_elements(x -> 'rhythm' -> 'paths') p where 'tab_family' in (p ->> 'from', p ->> 'to')) from r), '9 ailelik ekranın yolu görünmez');
-- rutin gidişi
select tst.check((select x -> 'routines' @> '{"people": 60, "names": false}' from r) and (select (s -> 10 ->> 'using')::integer = 100 and (s -> 11 ->> 'using')::integer = 67 from (select x -> 'routines' -> 'series' as s from r) q), 'son hafta rutin yapan aile yüzde 100''den 67''ye indi');
select tst.check((select t @> '{"reach": 100}' and (t ->> 'rate')::integer between 60 and 72 from r, jsonb_array_elements(x -> 'routines' -> 'topics') t where t ->> 'topic' = 'care'), 'öne çıkan konu öz bakım');
select tst.check((select t @> '{"reach": 40}' and (t ->> 'rate')::integer between 25 and 30 from r, jsonb_array_elements(x -> 'routines' -> 'topics') t where t ->> 'topic' = 'reading'), 'okuma 60 ailenin 24''ünde, tamamlama düşük');
select tst.check((select not (x -> 'routines') ? 'ready' from r), 'ad okuma kapalıyken hazır rutin adı yok');
select tst.check((select x::text not like '%Gizli%' and x::text not like '%gizli%' and x::text not like '%0000-0000%' from r), 'yanıtta ad, tanınmayan olay ya da kimlik yok');

-- 5. Ad okuma açılınca yalnız bizim hazır rutin adımız görünür
reset role; update public.app_config set value = value || '{"topics": true, "topics_routine_legal": true}' where key = 'analysis';
insert into public.app_events (user_id, app, event, props, occurred_at, created_at) select tst.u(n), 'parent', 'routine.add', case when n <= 14 then '{"id": "morning-k", "n": 3}' else '{"id": "weekend", "n": 2}' end::jsonb, tst.at((select max(day) - 9 from g), 20), now() - interval '8 days' from generate_series(1, 20) n;
set role authenticated;
create temp table r2 as select public.admin_usage('parent', 4) as x;
select tst.check((select jsonb_array_length(x -> 'routines' -> 'ready') = 1 and x -> 'routines' -> 'ready' -> 0 @> '{"label": "Sabah dişlerini fırçala", "reach": 100, "topic": "care"}' and (x -> 'routines' -> 'ready' -> 0 ->> 'rate')::integer between 60 and 72 from (select x from r2) q) , 'hazır rutin: ' || (select x -> 'routines' -> 'ready' from r2)::text);
select tst.check((select x -> 'routines' -> 'packs' = '[{"label": "Sabah rutini", "reach": 23}]' from r2), '14 ailenin eklediği paket görünür, 6 aileninki görünmez');
select tst.check((select x::text not like '%Gizli%' from r2), 'ailenin yazdığı ad yine yok');

-- 6. Önbellek: aynı gün yeniden hesaplanmaz, ayar değişince hesaplanır, "yeniden hesapla" çalışır
reset role; delete from public.app_events where event = 'screen.progress';
set role authenticated;
select tst.check(tst.item(public.admin_usage('parent', 4), 'tab_progress') ->> 'reach' = '50', 'aynı gün önbellekten');
select tst.check(tst.item(public.admin_usage('parent', 4, true), 'tab_progress') ->> 'state' = 'none', 'yeniden hesaplanınca güncel');
select tst.check(public.admin_usage('parent', 12) ->> 'weeks' = '12' and tst.item(public.admin_usage('parent', 12), 'tab_routines') ->> 'reach' = '100', '12 haftalık dönem');

-- 7. Çocuk ve uzman uygulaması; boş veri
select tst.check((public.admin_usage('child') -> 'rhythm' -> 'people') = 'null' and jsonb_array_length(public.admin_usage('child') -> 'items') > 20 and public.admin_usage('child') -> 'routines' = 'null', 'hiç çocuk girişi yok: boş ama kırılmaz');
select tst.check(public.admin_usage('clinic') -> 'rhythm' -> 'people' = 'null' and tst.item(public.admin_usage('clinic'), 'library') ->> 'state' = 'update', 'uzman uygulaması boş; yeni sayım satırı güncelleme bekler');
reset role;
-- oyun: 12 çocuk, tek satırda n = 5 besleme; n bozuksa 1 sayılır
insert into auth.users (id, is_anonymous) select tst.u(5000 + n), true from generate_series(1, 12) n;
set session_replication_role = replica;
update public.children c set user_id = tst.u(3000 + right(c.id::text, 4)::integer) where c.id in (select tst.u(2000 + n) from generate_series(1, 12) n);
set session_replication_role = origin;
insert into public.app_events (user_id, app, event, props, session_id, occurred_at, created_at)
  select tst.u(5000 + n), 'child', e.ev, e.p, md5('c' || n)::uuid, tst.at((select max(day) - 3 from g), 17 + e.o), now() - interval '2 days' from generate_series(1, 12) n
    cross join (values ('act.pet_fed', '{"n": 5}'::jsonb, 0), ('act.pet_washed', '{"n": "çok"}', 0.1), ('screen.map', '{}', 0.2)) e(ev, p, o);
insert into public.app_events (user_id, app, event, props, session_id, occurred_at, created_at)
  select tst.u(5000 + n), 'child', 'game.play', jsonb_build_object('game', e.g), md5('c' || n || case when e.g = 'cards' then 'x' else '' end)::uuid, tst.at((select max(day) - 3 from g), 18), now() - interval '2 days' from generate_series(1, 12) n
    cross join (values ('swim', 12), ('cards', 9), ('Ali oyunu', 12)) e(g, lim) where n <= e.lim;
set role authenticated;
select tst.check(tst.item(x, 'feed') @> '{"state": "ok", "reach": 100, "per_week": 5.0, "people": 10}' and tst.item(x, 'wash') @> '{"per_week": 1.0}' and x -> 'rhythm' ->> 'people' = '10', 'oyunda n toplanır: ' || tst.item(x, 'feed')::text) from public.admin_usage('child', 4, true) x;
-- ziyaret kuralı: 17.00, 17.06, 17.12 bir ziyaret; 18.00 (48 dk ara) ikinci ziyaret. Uygulamanın oturum kimliği aynı da olsa ayrı da olsa sonuç değişmez; app.open gerekmez
select tst.check(x -> 'rhythm' ->> 'visits_week' = '2.0', '30 dakikadan uzun ara yeni ziyarettir: ' || (x -> 'rhythm' ->> 'visits_week')) from public.admin_usage('child', 4, false) x;
select tst.check(x -> 'games' = '[{"key": "swim", "label": "Yüzme", "reach": 100}]', 'küçük oyunlar: 9 çocuğun oynadığı ve listede olmayan görünmez: ' || (x -> 'games')::text) from public.admin_usage('child', 4, false) x;
reset role;
select tst.check(not has_function_privilege('authenticated', 'public.usage_load(text, date, date)', 'execute') and not has_function_privilege('anon', 'public.admin_usage(text, integer, boolean)', 'execute'), 'iç işlevler kapalı');

-- 8. Mercek: Danışanlar ekranı eski sürümde her açılışta yazılıyordu; yeni sürüm gelene kadar sayı gösterilmez, gelince eskiyle kıyaslanmaz
reset role;
insert into auth.users (id, is_anonymous, email) select tst.u(6000 + n), false, 'uz' || n || '@example.com' from generate_series(1, 15) n;
insert into public.clinics (id, name, plan, created_by, created_at) values (tst.u(6900), 'Gizli Klinik', 'free', tst.u(6001), now() - interval '200 days');
insert into public.clinicians (id, clinic_id, name, created_at) select tst.u(6000 + n), tst.u(6900), 'Gizli Uzman', now() - interval '200 days' from generate_series(1, 15) n;
insert into public.app_events (user_id, app, event, props, occurred_at, created_at)
  select tst.u(6000 + n), 'clinic', e.ev, e.p, tst.at((select max(day) - e.ago from g), 10 + e.o), now() - interval '1 day' from generate_series(1, 15) n
    cross join (values ('app.open', '{}'::jsonb, 3, 0), ('screen.home', '{}', 3, 0.1), ('screen.notifications', '{}', 3, 0.2), ('screen.home', '{}', 31, 0.1), ('screen.notifications', '{}', 31, 0.2), ('screen.client', '{"tab": "notes", "sample": true}', 3, 0.3)) e(ev, p, ago, o);
set role authenticated;
select tst.check(tst.item(x, 'home') ->> 'state' = 'update' and tst.item(x, 'notifications') @> '{"state": "ok", "reach": 100, "prev": 100}' and tst.item(x, 't_notes') ->> 'state' = 'none', 'eski sürümde Danışanlar gösterilmez, öteki ekran gösterilir, örnek ailedeki kayıt sayılmaz')
  from public.admin_usage('clinic', 4, true) x;
reset role;
insert into public.app_events (user_id, app, event, props, occurred_at, created_at)
  select tst.u(6000 + n), 'clinic', e.ev, e.p, tst.at((select max(day) - 2 from g), 10 + e.o), now() - interval '1 day' from generate_series(1, 15) n
    cross join (values ('app.open', '{"cv": 2}'::jsonb, 0), ('screen.home', '{}', 0.1), ('screen.onboarding', '{}', 0.2)) e(ev, p, o) where e.ev <> 'screen.onboarding' or n <= 12;
delete from public.usage_cache;
set role authenticated;
select tst.check(tst.item(x, 'home') @> '{"state": "ok", "reach": 100, "prev": null}' and tst.item(x, 'onboarding') @> '{"state": "ok", "reach": 80, "people": 10}', 'yeni sürümle açılır, önceki dönemle kıyaslanmaz: ' || tst.item(x, 'home')::text)
  from public.admin_usage('clinic', 4, true) x;
reset role;

-- 27 Aralık 2026 hata turu (20261227210000_panel_analysis_fixes.sql)
-- önceki dönemde eklenen paket bu dönemin payına girmez; haftada bir kez açılan ekran "kullandığı haftada" en az 1; onaylayan, giren ailelerin payıdır
insert into public.app_events (user_id, app, event, props, occurred_at, created_at) select tst.u(n), 'parent', 'routine.add', '{"id": "evening", "n": 2}', tst.at((select max(day) - 35 from g), 20), now() - interval '35 days' from generate_series(1, 30) n;
delete from public.app_events where event = 'screen.me' and app = 'parent';
insert into public.app_events (user_id, app, event, session_id, occurred_at, created_at) select tst.u(n), 'parent', 'screen.me', md5('tek' || n)::uuid, tst.at((select max(day) - 20 from g), 19), now() - interval '20 days' from generate_series(1, 20) n;
create temp table me9 as select u.key from public.usage_items() u where u.app = 'parent' and 'screen.me' ~ ('^(' || u.pattern || ')$') limit 1; grant select on me9 to authenticated;
delete from public.usage_cache; select tst.as_mfa(tst.u(902));
set role authenticated;
create temp table r9 as select public.admin_usage('parent', 4, true) as x;
select tst.check((select not exists (select 1 from jsonb_array_elements(x -> 'routines' -> 'packs') p where p ->> 'label' = 'Sakin bir akşam') from r9), 'önceki dönemin paketi sayılmaz: ' || (select x -> 'routines' ->> 'packs' from r9));
select tst.check((select tst.item(x, (select key from me9)) @> '{"per_week": 1.0, "days_week": 1.0}' from r9), 'kullandığı haftada ortalama 1 kez: ' || (select tst.item(x, (select key from me9)) from r9)::text);
select tst.check((select bool_and(coalesce((s ->> 'approving')::numeric, 0) <= 100) from r9, jsonb_array_elements(x -> 'routines' -> 'series') s), 'onaylayan payı 100''ü geçmez');
reset role;

-- 11. Rutin ekleyen pay yalnız o hafta Moyo'ya giren aileler içinden: başka hafta giren ailenin (kurulum, uzmanın eklediği rutin) kaydı payı büyütmez
delete from public.activity_days where app = 'parent' and day between (select min(day) from g) and (select min(day) + 6 from g) and user_id not in (select tst.u(n) from generate_series(1, 20) n);
delete from public.app_events where app = 'parent' and (occurred_at at time zone 'Europe/Istanbul')::date between (select min(day) from g) and (select min(day) + 6 from g) and user_id not in (select tst.u(n) from generate_series(1, 20) n);
insert into public.tasks (family_id, title, emoji, skill, start_date, recurring, repeat_kind, created_at)
  select tst.fam(n), 'Yeni rutin', '⭐', 'self_care', (select min(day) from g), true, 'daily', tst.at((select min(day) + 1 from g), 12) from generate_series(11, 30) n;
set role authenticated;
create temp table r11 as select s from jsonb_array_elements(public.admin_usage('parent', 4, true) -> 'routines' -> 'series') s;
select tst.check((select (s ->> 'adding')::integer = 50 from r11 where s ->> 'week' = (select min(day)::text from g)), '20 giren aileden 10''u ekledi, girmeyen 10 aile sayılmaz: ' || (select jsonb_agg(s ->> 'adding')::text from r11));
reset role;
