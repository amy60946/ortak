-- Kimliksiz analiz (20261225090000_analysis.sql): eşik, ikincil gizleme, süzgeç koruması, yetki, kapalı davranış göstergesi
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

-- 14 aile (birer çocuk): 1–12 yaş grubu A, 13–14 B; f1 destek, f2 sahip (ikisinin ailesi yönetici ailesi: analiz dışı)
create or replace function tst.u(n integer) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create or replace function tst.d() returns date language sql stable as $$ select (now() at time zone 'Europe/Istanbul')::date $$;   -- sunucu Türkiye gününü sayar
create or replace function tst.fam(n integer) returns uuid language sql security definer as $$ select family_id from public.profiles where id = tst.u(n) $$;
insert into auth.users (id, is_anonymous, email, raw_user_meta_data)
  select tst.u(n), false, 'veli' || n || '@example.com', '{"nickname":"Veli"}' from generate_series(1, 14) n;
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(901), false, 'destek@example.com', '{"nickname":"Destek"}'), (tst.u(902), false, 'sahip@example.com', '{"nickname":"Sahip"}');
update public.app_config set value = value || '{"on": true}' where key = 'analysis';   -- anahtar açık
insert into public.admin_users (user_id, role) values (tst.u(901), 'support'), (tst.u(902), 'owner');
insert into public.children (id, family_id, name, avatar, age_band)
  select tst.u(100 + n), tst.fam(n), 'Gizliad' || n, 'kedi', case when n <= 12 then 'A' else 'B' end from generate_series(1, 14) n;
insert into public.children (id, family_id, name, avatar, age_band) values (tst.u(199), tst.fam(902), 'Sahipçocuk', 'kedi', 'A');
-- her ailede her gün bir "odak" rutini, ilk 11 ailede bir de "güç"; son 10 gün. Odak yarı yarıya, güç hep yapılmış
insert into public.tasks (id, family_id, title, skill, day_part, start_date, recurring, repeat_kind, created_at, created_by)
  select tst.u(200 + n), tst.fam(n), 'Gizlibaşlık', 'focus', 'evening', tst.d() - 10, true, 'daily', now() - interval '20 days', tst.u(n) from generate_series(1, 14) n
  union all select tst.u(300 + n), tst.fam(n), 'Gizlibaşlık', 'strength', 'morning', tst.d() - 10, true, 'daily', now() - interval '20 days', tst.u(n) from generate_series(1, 11) n;
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins)
  select t.id, c.id, t.family_id, 'easy', 5 from public.tasks t join public.children c on c.family_id = t.family_id
   where not exists (select 1 from public.task_assignments a where a.task_id = t.id and a.child_id = c.id);
insert into public.completions (family_id, task_id, child_id, date, status, child_done_at)
  select t.family_id, t.id, a.child_id, tst.d() - g, case when t.skill = 'focus' and g % 2 = 0 then 'declined' else 'pending' end, now() - make_interval(days => g)
    from public.tasks t join public.task_assignments a on a.task_id = t.id cross join generate_series(1, 10) g;

create or replace function tst.cell(r jsonb, b text) returns jsonb language sql as $$ select x from jsonb_array_elements(r -> 'rows') x where x ->> 'b' = b $$;
grant execute on all functions in schema tst to anon, authenticated, service_role;

set role authenticated;
select tst.as_mfa(tst.u(901));
select tst.fails($$select public.admin_analysis('routine_rate', 'skill')$$, 'destek rolü analiz açamaz');
select tst.fails($$select public.admin_analysis_catalog()$$, 'destek rolü göstergeleri okuyamaz');
select tst.as_user(tst.u(902));
select tst.fails($$select public.admin_analysis('routine_rate', 'skill')$$, 'iki adımlı giriş yoksa açılmaz');
select tst.fails($$select * from public.internal_accounts$$, 'tablo istemciye kapalı');
select tst.fails($$select * from public.analysis_facts('routine_rate', tst.d() - 7, tst.d())$$, 'ham satırlar istemciye kapalı');

select tst.as_mfa(tst.u(902));
select tst.check((tst.cell(public.admin_analysis('routine_rate', 'skill'), 'focus') ->> 'value')::int = 50, 'odak tamamlama %50');
select tst.check((tst.cell(public.admin_analysis('routine_rate', 'skill'), 'strength') ->> 'value')::int = 100, 'güç tamamlama %100');
select tst.check((tst.cell(public.admin_analysis('routine_rate', 'skill'), 'focus') ->> 'people')::int = 10, 'aile sayısı 5''e aşağı yuvarlanır (14 → 10)');
select tst.check((tst.cell(public.admin_analysis('declined_rate', 'skill'), 'focus') ->> 'value')::int = 50, 'Yapamam oranı');
select tst.check((public.admin_analysis('routine_done', 'week') #>> '{total,value}')::int = 180, 'Yaptım toplamı (70 + 110)');
select tst.check((public.admin_analysis('routine_done', 'week') ->> 'from')::date = date_trunc('week', (public.admin_analysis('routine_done', 'week') ->> 'from')::date)::date, 'tarih haftaya yuvarlanır');

-- eşik ve ikincil gizleme
select tst.check((tst.cell(public.admin_analysis('routine_rate', 'age_band'), 'B') ->> 'hidden')::boolean, '2 aileli yaş grubu gizli');
select tst.check(tst.cell(public.admin_analysis('routine_rate', 'age_band'), 'B') ->> 'value' is null, 'gizli hücrenin değeri dönmez');
select tst.check((tst.cell(public.admin_analysis('routine_rate', 'age_band'), 'A') ->> 'hidden')::boolean, 'toplamdan bulunmasın diye öteki grup da gizli');
select tst.check((public.admin_analysis('routine_rate', 'week', null, '{"age_band":"A"}') ->> 'blocked')::boolean, 'süzgeçle de bulunamaz (dışarıda 2 aile kalıyor)');
select tst.check(jsonb_array_length(public.admin_analysis('routine_rate', 'week', null, '{"age_band":"B"}') -> 'rows') = 0, 'küçük gruba inilemez');
select tst.check(not (public.admin_analysis('routine_rate', 'part', null, '{"kids":"1"}') ->> 'blocked')::boolean, 'yeterli grupta süzgeç çalışır');
select tst.check(not exists (select 1 from jsonb_array_elements(public.admin_analysis('routine_rate', 'skill', 'age_band') -> 'rows') x
   where x ->> 's' = 'B' and not (x ->> 'hidden')::boolean), 'çift kırılımda küçük hücre gizli');
select tst.check(public.admin_analysis('routine_rate', 'skill', 'age_band')::text !~ 'Gizli', 'ad ve başlık dönmez');

-- geçersiz istekler
select tst.fails($$select public.admin_analysis('routine_rate', 'title')$$, 'izinsiz kırılım');
select tst.fails($$select public.admin_analysis('routine_rate', 'week', null, '{"name":"x"}')$$, 'izinsiz süzgeç');
select tst.fails($$select public.admin_analysis('routine_rate', 'week', null, '{"skill":"focus","part":"evening","kids":"1","tenure":"1"}')$$, 'dört süzgeç olmaz');
select tst.fails($$select public.admin_analysis('routine_rate', 'week', null, '{}', tst.d() - 800, tst.d())$$, 'bir yıldan uzun aralık olmaz');

-- test hesabı: 5 aile işaretlenince 9 aile kalır, hiçbir sayı görünmez
select tst.check((public.admin_is_internal('family', tst.fam(902)) ->> 'internal')::boolean, 'yöneticinin ailesi kendiliğinden dışarıda');
select public.admin_set_internal('family', tst.fam(n), true, 'ekip hesabı') from generate_series(1, 5) n;
select tst.check((public.admin_analysis('routine_rate', 'skill') ->> 'blocked')::boolean, '9 aileyle sonuç yok');
select tst.check(public.admin_analysis('routine_rate', 'skill') #>> '{total,value}' is null, 'toplam da gizli');
select public.admin_set_internal('family', tst.fam(n), false, 'geri alındı') from generate_series(1, 5) n;
select tst.check(not (public.admin_analysis('routine_rate', 'skill') ->> 'blocked')::boolean, 'işaret kalkınca geri gelir');
select tst.fails($$select public.admin_set_internal('family', tst.u(999), true, 'yok')$$, 'olmayan hesap');

-- davranış kaydı: kapalı; açılınca yalnız ebeveynin kendi kaydı
select tst.fails($$select public.admin_analysis('behavior_count', 'week')$$, 'davranış göstergesi kapalı');
reset role;
insert into public.abc_events (family_id, child_id, occurred_at, behavior, intensity, created_by)
  select tst.fam(n), tst.u(100 + n), now(), 'Gizlimetin', 3, tst.u(n) from generate_series(1, 12) n;
update public.app_config set value = value || '{"behavior": true}' where key = 'analysis';
set role authenticated;
select tst.check((public.admin_analysis('behavior_count', 'week') #>> '{total,value}')::int = 10, 'açılınca sayılar gelir (12 → 10)');
select tst.check(public.admin_analysis('behavior_count', 'kind')::text !~ 'Gizli', 'davranış metni dönmez');
reset role;
update public.app_config set value = value || '{"min_cell": 3}' where key = 'analysis';
select tst.check(public.analysis_min_cell() = 10, 'eşik 10''un altına inmez');

-- işlevler hassas kaynaklara hiç bakmaz
select tst.check(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname in ('analysis_facts', 'admin_analysis', 'analysis_metrics')
    and replace(p.prosrc, 'case when o.ok then x.title end', '')
        ~ 'b\.behavior\M|intake_answers|behavior_incidents|clinic_notes|clinic_shared_reports|clinic_session_records|public\.messages|audio_path|\.title|\.name'),
  'tanışma yanıtı, uzman kaydı, mesaj ve ad okunmaz; davranış yazısı hiç; rutin adı yalnız konu anahtarı açıkken');

-- hesap silinince işaret kalmaz
insert into public.families (id, name) values ('00000000-0000-4000-8000-00000000dead', 'Silinecek') on conflict do nothing;
insert into public.internal_accounts (kind, id) values ('family', '00000000-0000-4000-8000-00000000dead');
delete from public.families where id = '00000000-0000-4000-8000-00000000dead';
select tst.check(not exists (select 1 from public.internal_accounts where id = '00000000-0000-4000-8000-00000000dead'), 'silinen ailenin işareti de silinir');

-- yasal yayın SQL'i önce çalıştıysa yazdığı izin, dosya yeniden çalışınca kaybolmaz (eklemenin aynısı)
begin;
update public.app_config set value = '{"topics_routine_legal": true, "on": true}' where key = 'analysis';
insert into public.app_config (key, value) values ('analysis', '{"on": false, "min_cell": 10, "behavior": false, "topics": false, "topics_routine_legal": false}'::jsonb)
  on conflict (key) do update set value = excluded.value || public.app_config.value;
select tst.check((select value = '{"on": true, "min_cell": 10, "behavior": false, "topics": false, "topics_routine_legal": true}'::jsonb from public.app_config where key = 'analysis'), 'ayar satırı birleşir: izin kalır, eksikler tamamlanır');
rollback;
