-- Aşamalı huni (20261225200000_funnel_stages.sql): ödemeye ve kalıcı kullanıcıya kadar sayım, atlanan adım, süresi dolmayan kişi, önceki dönem, çocukta gizlilik, yetki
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
create or replace function tst.s(x jsonb, k text) returns jsonb language sql immutable as $$ select i from jsonb_array_elements(x -> 'steps') i where i ->> 'key' = k $$;
create or replace function tst.n(x jsonb, k text) returns integer language sql immutable as $$ select (i ->> 'n')::integer from jsonb_array_elements(x -> 'steps') i where i ->> 'key' = k $$;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(901), false, 'destek@example.com', '{"nickname":"Destek"}'), (tst.u(902), false, 'sahip@example.com', '{"nickname":"Sahip"}');
insert into public.admin_users (user_id, role) values (tst.u(901), 'support'), (tst.u(902), 'owner');
select tst.check((select count(*) = count(distinct (p, d.key)) and count(*) = count(distinct (p, d.ord)) from unnest(array['parent', 'clinic', 'child']) p cross join lateral public.funnel_stage_defs(p) d), 'adım anahtarı ve sırası tek');
select tst.check(not exists (select 1 from public.funnel_stage_defs('parent') d where d.stage = 'Ödeme'), 'Moyo ücretsizken ödeme adımı yok');

-- 1. Uzman hunisi. 40 uzman 200 gün önce katıldı; adımlara inen sayılar bilerek seçildi. 41: hiçbir adımı yapmadan ödedi. 42: başkasının ekibinde. 43: deneme kliniği.
create temp table z as select (now() at time zone 'Europe/Istanbul')::date - 200 as d;
grant select on z to public;
insert into auth.users (id, is_anonymous, email, email_confirmed_at) select tst.u(n), false, 'k' || n || '@example.com', now() - interval '200 days' from generate_series(1, 260) n;
set session_replication_role = replica;
update public.families set created_at = now() - interval '900 days';   -- kayıt tetikleyicisinin açtığı aileler dönem dışı
insert into public.clinics (id, name, plan, created_by, created_at) select tst.u(10000 + n), 'Gizli Klinik', 'free', tst.u(n), now() - interval '200 days' from generate_series(1, 43) n where n <> 42;
insert into public.clinicians (id, clinic_id, name, created_at) select tst.u(n), tst.u(10000 + case when n = 42 then 1 else n end), 'Gizli Uzman', now() - interval '200 days' + make_interval(mins => n) from generate_series(1, 43) n;
insert into public.internal_accounts (kind, id) values ('clinic', tst.u(10043));
insert into public.families (id, name, created_at) select tst.u(20000 + n), 'Gizli Aile', now() - interval '300 days' from generate_series(1, 200) n;
insert into public.children (id, family_id, name, avatar, age_band, created_at) select tst.u(30000 + n), tst.u(20000 + n), 'Gizli Çocuk', 'kedi', 'A', now() - interval '300 days' from generate_series(1, 200) n;
insert into public.clinic_invites (code, clinic_id, clinician_id, kind, created_at) select 'K' || lpad(n::text, 7, '0'), tst.u(10000 + n), tst.u(n), 'family', now() - interval '199 days' from generate_series(1, 30) n;
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, created_at, consent_at)
  select tst.u(40000 + 10 * n + f), tst.u(10000 + n), tst.u(n), tst.u(20000 + 3 * n + f), tst.u(30000 + 3 * n + f), now() - make_interval(days => 198 - 10 * f), now() - make_interval(days => 198 - 10 * f)
    from generate_series(1, 24) n cross join generate_series(0, 2) f where f = 0 or (f = 1 and n <= 10) or (f = 2 and n <= 8);
insert into public.clinic_task_suggestions (link_id, clinic_id, family_id, child_id, title, status, created_by, created_at, decided_at)
  select tst.u(40000 + 10 * n), tst.u(10000 + n), tst.u(20000 + 3 * n), tst.u(30000 + 3 * n), 'Gizli öneri', case when n <= 16 then 'accepted' when n <= 20 then 'pending' else 'draft' end, tst.u(n), now() - interval '197 days', now() - interval '196 days' from generate_series(1, 24) n;
insert into public.activity_days (user_id, app, day) select tst.u(n), 'clinic', z.d + 9 from generate_series(1, 12) n cross join z;
insert into public.app_events (user_id, app, event, props, occurred_at, created_at) select tst.u(n), 'clinic', e.ev, '{}', now() - make_interval(days => 170 - e.o), now() - interval '160 days'
  from generate_series(1, 7) n cross join (values ('screen.membership', 1, 7), ('membership.choose', 2, 6)) e(ev, o, lim) where n <= e.lim;
insert into public.app_events (user_id, app, event, props, occurred_at, created_at) select tst.u(n), 'clinic', 'screen.membership', '{"sample": true}', now() - interval '100 days', now() - interval '100 days' from generate_series(20, 25) n;   -- örnek veride gezinme sayılmaz
-- ödeyenler: 1-5 ve 41. 1-3 hâlâ üye; 4 bir ay kalıp bıraktı; 5 iade; 41 daha 30 gün önce ödedi (90 günü dolmadı). 6: bekleyen ödeme, 7: elle verilen
insert into public.billing_subscriptions (clinic_id, source, external_id, plan_id, status, created_at, period_end) select tst.u(10000 + v.n), v.src, 'x' || v.n, v.pl, v.st, now() - make_interval(days => v.ago), now() - make_interval(days => v.ago) + make_interval(days => v.len)
  from (values (1, 'revenuecat', 'solo_monthly', 'active', 150, 180), (2, 'revenuecat', 'solo_yearly', 'active', 150, 365), (3, 'revenuecat', 'solo_monthly', 'canceled', 150, 120), (4, 'revenuecat', 'solo_monthly', 'expired', 150, 30),
               (5, 'revenuecat', 'solo_yearly', 'refunded', 150, 365), (41, 'revenuecat', 'solo_monthly', 'active', 30, 31), (6, 'revenuecat', 'solo_monthly', 'pending', 150, 30), (7, 'manual', 'solo_monthly', 'active', 150, 400)) v(n, src, pl, st, ago, len);
set session_replication_role = origin;

select tst.as_user(null); set role authenticated;
select tst.fails($$select public.admin_funnel_stages('clinic', current_date - 210, current_date)$$, 'girişsiz açılmaz');
select tst.as_mfa(tst.u(902));
select tst.fails($$select public.admin_funnel_stages('oyun', current_date - 210, current_date)$$, 'geçersiz ürün');
select tst.fails($$select public.admin_funnel_stages('clinic', current_date, current_date - 1)$$, 'ters tarih');
select tst.fails($$select public.admin_funnel_stages('clinic', current_date - 400, current_date)$$, 'bir yıldan uzun');
create temp table c as select public.admin_funnel_stages('clinic', z.d - 1, z.d + 1) as x from z;
select tst.check((select x -> 'joined' ->> 'now' = '41' and x -> 'left_out' = '{"team": 1, "internal": 1}' from c), 'ekip üyesi ve deneme kliniği huniye girmez, sayısı yazılır');
select tst.check((select array[tst.n(x, 'signup'), tst.n(x, 'first_invite'), tst.n(x, 'family_linked'), tst.n(x, 'first_suggestion'), tst.n(x, 'suggestion_taken'), tst.n(x, 'active_w2'), tst.n(x, 'second_family'), tst.n(x, 'limit_reached'),
  tst.n(x, 'membership_seen'), tst.n(x, 'plan_chosen'), tst.n(x, 'paid'), tst.n(x, 'kept')] = array[41, 31, 25, 21, 17, 13, 11, 9, 8, 7, 6, 3] from c), 'yerleştirilen sayılar adım adım geri geldi: ' || (select string_agg(s ->> 'n', ',') from c, jsonb_array_elements(x -> 'steps') s where s ->> 'main' = 'true'));
select tst.check((select tst.s(x, 'first_invite') @> '{"did": 30, "n": 31, "pass": 75.6}' from c), 'adımı atlayıp ödeyen kaybolmaz, "did" ile ayrılır');
select tst.check((select tst.s(x, 'kept') @> '{"can": 5, "pass": 60.0}' from c), '90 günü dolmayan ödeme orana girmez; iade ve erken bırakan kalıcı sayılmaz');
select tst.check((select tst.s(x, 'checkout_open') ->> 'state' = 'wait' and not (tst.s(x, 'checkout_open') ? 'n') and tst.s(x, 'paid') @> '{"can": 7}' from c), 'yeni sayımı bekleyen adım zinciri bozmaz');
select tst.check((select tst.s(x, 'store_impression') ->> 'state' = 'manual' from c), 'mağaza verisi girilmedi diye yazar');
select tst.check((select (tst.s(x, 'first_invite') ->> 'hours')::numeric between 20 and 28 from c), 'geçiş süresi ortancası yaklaşık bir gün');
select tst.check((select sum((s ->> 'stuck')::integer) = 41 from c, jsonb_array_elements(x -> 'steps') s), 'takılanların toplamı katılan sayısı');
select tst.check((select x::text not like '%Gizli%' from c), 'yanıtta ad yok');
-- kişi listesi
create temp table p as select public.admin_funnel_stage_people('clinic', 'plan_chosen', z.d - 1, z.d + 1) as x from z;
select tst.check((select jsonb_array_length(x) = 1 and x -> 0 ->> 'id' = tst.u(6)::text and x::text not like '%Gizli%' from p), 'paket seçip ödemeyen tek kişi bulunuyor');
select tst.check((select jsonb_array_length(public.admin_funnel_stage_people('clinic', 'signup', z.d - 1, z.d + 1)) = (select (tst.s(x, 'signup') ->> 'stuck')::integer from c) from z), 'liste uzunluğu huniyle tutar');
select tst.fails($$select public.admin_funnel_stage_people('clinic', 'survey_done', current_date - 210, current_date)$$, 'yan adımın takılanı olmaz');
select tst.fails($$select public.admin_funnel_stage_people('child', 'signup', current_date - 210, current_date)$$, 'çocuk için kişi listesi yok');
reset role;
insert into public.app_events (user_id, app, event, props, occurred_at, created_at) select tst.u(n), 'clinic', 'membership.checkout', '{"plan": "solo_monthly"}', now() - interval '167 days', now() - interval '160 days' from generate_series(1, 6) n;
set role authenticated;
select tst.check((select tst.s(x, 'checkout_open') @> '{"did": 6, "n": 7, "state": "ok"}' and tst.n(x, 'plan_chosen') = 7 from (select public.admin_funnel_stages('clinic', z.d - 1, z.d + 1) as x from z) q), 'yeni sayım gelince adım kendiliğinden açılır');
reset role;
-- pencere hiç açılamadan gelen hata ödeme adımına sayılmaz, ayrı görünür; örnek ailedeki kayıt hiç sayılmaz
insert into public.app_events (user_id, app, event, props, occurred_at, created_at) values
  (tst.u(8), 'clinic', 'membership.checkout_fail', '{"plan": "solo_monthly", "code": "not_connected"}', now() - interval '167 days', now() - interval '160 days'),
  (tst.u(9), 'clinic', 'membership.checkout_fail', '{"sample": true}', now() - interval '167 days', now() - interval '160 days');
set role authenticated;
select tst.check((select tst.s(x, 'checkout_open') @> '{"did": 6, "n": 7}' and tst.s(x, 'checkout_failed') @> '{"n": 1, "main": false}' and not (tst.s(x, 'checkout_failed') ? 'lift') from (select public.admin_funnel_stages('clinic', z.d - 1, z.d + 1) as x from z) q), 'açılamayan ödeme penceresi ödeme adımına sayılmaz');
reset role;

-- 2. Süresi dolmayan kişi ve önceki dönem: 30 aile 5 gün önce, 30 aile 40 gün önce katıldı; önceki dönem aynı süreyle ölçülür
set session_replication_role = replica;
insert into public.families (id, name, created_by, created_at) select tst.u(50000 + n), 'Gizli Aile', tst.u(100 + n), case when n <= 30 then now() - interval '5 days' else now() - interval '35 days' end from generate_series(1, 60) n;
insert into public.profiles (id, family_id, nickname, created_at) select tst.u(100 + n), tst.u(50000 + n), 'V', now() - interval '35 days' from generate_series(1, 60) n on conflict (id) do update set family_id = excluded.family_id;
insert into public.children (id, family_id, name, avatar, age_band, created_at) select tst.u(60000 + n), tst.u(50000 + n), 'Gizli', 'kedi', 'A', case when n <= 30 then now() - interval '5 days' when n <= 50 then now() - interval '34 days' else now() - interval '20 days' end from generate_series(1, 60) n where n <= 24 or n > 30;
insert into public.activity_days (user_id, app, day) select tst.u(100 + n), 'parent', (now() at time zone 'Europe/Istanbul')::date - 35 + 9 from generate_series(31, 45) n;
set session_replication_role = origin;
set role authenticated;
create temp table f as select public.admin_funnel_stages('parent', (now() at time zone 'Europe/Istanbul')::date - 29, (now() at time zone 'Europe/Istanbul')::date) as x;
select tst.check((select x -> 'joined' = '{"now": 30, "prev": 30}' and tst.s(x, 'child_added') @> '{"n": 24, "pass": 80.0}' from f), 'bu dönem 30 aileden 24''ü çocuk ekledi');
select tst.check((select tst.s(x, 'child_added') ->> 'prev_pass' = '66.7' from f), 'önceki dönem, kendisi 5 günlükken ölçülür: 20 gün önce ekleyenler sayılmaz: ' || (select tst.s(x, 'child_added') from f)::text);
select tst.check((select tst.s(x, 'active_w2') ->> 'state' = 'early' and not (tst.s(x, 'active_w2') ? 'pass') from f), '14 günü dolmayan dönemde "2. hafta" oranı yazılmaz');
reset role;

-- 3. Çocuk hunisi: 60 çocuk 100 gün önce. 45 oyunu bağladı, 44 açtı, 30 "Yaptım", 25 onay, 12 sekizinci haftada
set session_replication_role = replica;
insert into auth.users (id, is_anonymous, created_at) select tst.u(70000 + n), true, now() - interval '99 days' from generate_series(1, 45) n;
insert into public.families (id, name, created_at) select tst.u(80000 + n), 'Gizli', now() - interval '100 days' from generate_series(1, 60) n;
insert into public.children (id, family_id, user_id, name, avatar, age_band, created_at) select tst.u(90000 + n), tst.u(80000 + n), case when n <= 45 then tst.u(70000 + n) end, 'Gizli', 'kedi', 'A', now() - interval '100 days' from generate_series(1, 60) n;
insert into public.activity_days (user_id, app, day) select tst.u(70000 + n), 'child', (now() at time zone 'Europe/Istanbul')::date - 98 from generate_series(1, 44) n;
insert into public.tasks (id, family_id, title, emoji, skill, day_part, start_date, recurring, repeat_kind) select tst.u(110000 + n), tst.u(80000 + n), 'Gizli', '⭐', 'focus', 'evening', current_date - 100, true, 'daily' from generate_series(1, 60) n;
insert into public.completions (family_id, task_id, child_id, date, status, child_done_at, reviewed_at, reviewed_by)
  select tst.u(80000 + n), tst.u(110000 + n), tst.u(90000 + n), (now() at time zone 'Europe/Istanbul')::date - 100 + g, case when n <= 25 then 'approved' else 'pending' end, now() - make_interval(days => 100 - g), case when n <= 25 then now() - make_interval(days => 100 - g) end, case when n <= 25 then tst.u(902) end
    from generate_series(1, 30) n cross join (values (3), (24), (52)) v(g) where g = 3 or (g = 24 and n <= 20) or (g = 52 and n <= 12);
set session_replication_role = origin;
set role authenticated;
create temp table k as select public.admin_funnel_stages('child', (now() at time zone 'Europe/Istanbul')::date - 101, (now() at time zone 'Europe/Istanbul')::date - 99) as x;
select tst.check((select array[tst.n(x, 'signup'), tst.n(x, 'game_linked'), tst.n(x, 'first_done'), tst.n(x, 'first_approved'), tst.n(x, 'routine_w4'), tst.n(x, 'routine_w8')] = array[60, 45, 30, 25, 20, 10] from k), 'çocuk hunisi 5''e yuvarlanmış geldi: ' || (select string_agg(coalesce(s ->> 'n', '-'), ',') from k, jsonb_array_elements(x -> 'steps') s where s ->> 'main' = 'true'));
select tst.check((select not exists (select 1 from jsonb_array_elements(x -> 'steps') s where s ? 'did' or s ? 'stuck' or (s ->> 'n')::integer between 1 and 9 or (s ->> 'n')::integer % 5 <> 0 or (s ->> 'of_joined')::numeric % 1 <> 0) from k), 'çocukta kesin sayı, takılan sayısı ve 10''dan küçük sayı yok');
select tst.check((select not (tst.s(x, 'first_open') ? 'pass') and not (tst.s(x, 'first_approved') ? 'pass') and tst.s(x, 'game_linked') ->> 'pass' = '75' from k), 'geçemeyenler 10''dan azsa oran da gizli');
select tst.check((select not (tst.s(x, 'first_open') ? 'passed') and not (tst.s(x, 'first_approved') ? 'passed') and round(100.0 * (tst.s(x, 'game_linked') ->> 'passed')::int / (tst.s(x, 'game_linked') ->> 'can')::int) = 75 from k), 'geçen sayısı oranla aynı koşulda görünür');
select tst.check((select x::text not like '%store_%' from k), 'çocuk hunisinde mağaza adımı yok');
select tst.check((public.admin_funnel_stages('child', current_date - 2, current_date) ->> 'small')::boolean, 'küçük grupta hiç sayı yok');
reset role;
select tst.check(not has_function_privilege('authenticated', 'public.funnel_stage_load(text, date, date, date)', 'execute') and not has_function_privilege('anon', 'public.admin_funnel_stages(text, date, date)', 'execute'), 'iç işlevler kapalı');
-- 4. Ücretlendirme açılınca Moyo'da ödeme adımları gelir
update public.app_config set value = value || '{"enforce": true}' where key = 'billing';
select tst.check((select count(*) = 3 from public.funnel_stage_defs('parent') d where d.stage = 'Ödeme'), 'ücretlendirme açılınca üç ödeme adımı');

-- 27 Aralık 2026 hata turu: kişi listesi yalnız Destek ve Sahip'e (20261227210000_panel_analysis_fixes.sql)
reset role; insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values (tst.u(903), false, 'izleyici@example.com', '{"nickname":"İzleyici"}');
insert into public.admin_users (user_id, role) values (tst.u(903), 'viewer');
select set_config('request.jwt.claim.sub', tst.u(903)::text, false), set_config('request.jwt.claims', '{"aal":"aal2"}', false);
select tst.fails($$select public.admin_funnel_stage_people('clinic', 'signup', current_date - 30, current_date)$$, 'izleyici kişi listesini göremez');
select set_config('request.jwt.claim.sub', tst.u(901)::text, false);
select tst.check(jsonb_typeof(public.admin_funnel_stage_people('clinic', 'signup', current_date - 30, current_date)) = 'array', 'destek görür');
