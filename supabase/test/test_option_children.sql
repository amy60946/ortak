-- Destek önerileri (1B): çocuk bazında liste, kapatma modeli (20261225140000_option_children.sql + 20261226160000 + 20261226170000). run.sh çalıştırır.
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


-- beklenen hata metniyle: yanlış nedenle düşen test geçmiş sayılmasın
create or replace function tst.fails_with(sql text, part text, msg text) returns void language plpgsql as $$
begin
  begin execute sql;
  exception when others then
    if position(part in sqlerrm) = 0 then raise exception 'TEST BAŞARISIZ (başka hata): % → %', msg, sqlerrm; end if;
    raise notice 'ok (beklenen hata): % → %', msg, sqlerrm;
    return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create or replace function tst.u(n integer) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create or replace function tst.fam(n integer) returns uuid language sql security definer as $$ select family_id from public.profiles where id = tst.u(n) $$;
create or replace function tst.d() returns date language sql stable as $$ select (now() at time zone 'Europe/Istanbul')::date $$;
grant execute on all functions in schema tst to anon, authenticated, service_role;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(1), false, 'veli1@example.com', '{"nickname":"Veli Bir"}'), (tst.u(2), false, 'veli2@example.com', '{"nickname":"Veli İki"}'),
  (tst.u(3), false, 'veli3@example.com', '{"nickname":"Veli Üç"}'), (tst.u(90), false, 'sahip@example.com', '{"nickname":"Sahip"}'), (tst.u(91), false, 'destek@example.com', '{"nickname":"Destek"}');
insert into public.admin_users (user_id, role) values (tst.u(90), 'owner'), (tst.u(91), 'support') on conflict do nothing;
-- Veli Üç, Veli Bir'in ailesinde ikinci ebeveyn
set session_replication_role = replica;   -- yalnız test verisi
update public.profiles set family_id = tst.fam(1) where id = tst.u(3);
insert into public.children (id, family_id, name, avatar, birthday, age_band) values
  (tst.u(101), tst.fam(1), 'Ada', '🦊', (tst.d() - interval '10 years 2 months')::date, null),   -- doğum gününden B
  (tst.u(102), tst.fam(2), 'Efe', '🦊', null, null),                                              -- yaş bilinmiyor
  (tst.u(103), tst.fam(1), 'Can', '🦊', (tst.d() - interval '10 years 2 months')::date, 'A');     -- ebeveynin seçtiği grup önde
insert into public.tasks (id, family_id, title, emoji, description, skill, start_date, recurring, repeat_kind, created_at) values
  (tst.u(201), tst.fam(1), 'GİZLİ rutin', '🪥', 'GİZLİ açıklama', 'strength', tst.d() - 56, true, 'daily', now() - interval '57 days'),
  (tst.u(202), tst.fam(2), 'GİZLİ rutin 2', '🪥', '', 'strength', tst.d() - 56, true, 'daily', now() - interval '57 days');
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins) values (tst.u(201), tst.u(101), tst.fam(1), 'easy', 5), (tst.u(202), tst.u(102), tst.fam(2), 'easy', 5);
-- Ada: önceki 28 günün hepsi, son 28 günün 7'si; Efe: hepsi
insert into public.completions (family_id, task_id, child_id, date, status, child_done_at)
  select tst.fam(1), tst.u(201), tst.u(101), tst.d() - g, case when g between 23 and 28 then 'pending' else 'approved' end, now() - make_interval(days => g) from generate_series(22, 56) g;
insert into public.completions (family_id, task_id, child_id, date, status, child_done_at)
  select tst.fam(2), tst.u(202), tst.u(102), tst.d() - g, 'approved', now() - make_interval(days => g) from generate_series(1, 56) g;
insert into public.abc_events (family_id, child_id, occurred_at, antecedent, behavior, consequence, intensity)
  select tst.fam(1), tst.u(101), now() - make_interval(days => g), 'GİZLİ', 'GİZLİ', 'GİZLİ', 3 from generate_series(1, 5) g;
set session_replication_role = origin;

-- ------------------------------------------------ kapalı gelir, kendi metnini ister
select tst.check((select value -> 'children' from public.app_config where key = 'panel_options') = '{"legal": false, "on": false, "model": "optout"}', 'kapatma modeli, kapalı gelir');
set role authenticated;
select tst.as_mfa(tst.u(90));
select tst.check(public.admin_panel_options() -> 'children' = '{"legal": false, "on": false}', 'seçenek kapalı gelir');
select tst.fails_with($$select public.admin_children_lists()$$, 'kapalı', 'listeler kapalı');
select tst.fails_with($$select public.admin_child_trend(tst.u(101), 'Bakış')$$, 'kapalı', 'gidiş kapalı');
select tst.fails_with($$select public.admin_panel_option_set('children', true, 'aç')$$, 'yayımlanmadan', 'metinsiz açılamaz');
select tst.fails_with($$select public.admin_panel_option_set('legal_ready', true, 'aç')$$, 'Geçersiz', 'başka anahtar yazılamaz');
reset role;
select tst.check((select count(*) from public.child_analysis_children()) = 0, 'metin yokken içeride de hiçbir çocuk okunmaz');
update public.app_config set value = value || '{"legal_ready": true}' where key = 'panel_access';
set role authenticated;
select tst.fails_with($$select public.admin_panel_option_set('children', true, 'aç')$$, 'yayımlanmadan', 'genel metin bu seçeneği açmaz; kendi metni gerekir');
reset role;
select tst.check((select count(*) from public.child_analysis_children()) = 0, 'genel metin tek başına çocuk okutmaz');
-- yayın SQL'inin yapacağı: yalnız kapatma modeli kuruluysa
update public.app_config set value = jsonb_set(value, '{children,legal}', 'true') where key = 'panel_options' and value #>> '{children,model}' = 'optout';
set role authenticated;
select tst.fails_with($$select public.admin_children_lists()$$, 'kapalı', 'metin yayında ama bölüm açılmadı');
select tst.as_user(tst.u(1));
select tst.check(public.support_suggestions() ->> 'available' = 'true', 'bölüm açılmadan önce ebeveyn ayarı görür');
select tst.as_mfa(tst.u(90));
select public.admin_panel_option_set('children', true, 'Destek önerileri');

-- ------------------------------------------------ kim görür
select tst.check(public.admin_children_lists() @> '{"open": 3, "children": 3}', 'onay aranmaz: kapatan yokken bütün çocuklar');
select tst.as_user(tst.u(1));
select tst.fails($$select * from public.child_analysis_children()$$, 'iç işlev istemciye kapalı');
select tst.fails($$select public.child_analysis_age(tst.u(101))$$, 'yaş işlevi istemciye kapalı');
select tst.fails($$select public.admin_children_lists()$$, 'ebeveyn listeleri göremez');
select tst.as_mfa(tst.u(91));
select tst.fails_with($$select public.admin_children_lists()$$, 'rolün yetmiyor', 'destek rolü listeleri göremez');
select tst.fails_with($$select public.admin_child_trend(tst.u(101), 'Bakış')$$, 'rolün yetmiyor', 'destek rolü gidişi göremez');

-- ------------------------------------------------ listeler: yalnız rutin sayıları, ad yerine yaş grubu
select tst.as_mfa(tst.u(90));
select tst.check((select jsonb_object_agg(x ->> 'key', x -> 'n') from jsonb_array_elements(public.admin_children_lists() -> 'lists') x)
                 = '{"rate_drop": 1, "low_rate": 1, "declined": 0, "waiting": 1, "quiet": 1}', 'çocuk doğru listelerde; davranış ve "düzenli giden" listesi yok');
select tst.check(public.admin_children_list('rate_drop', 'Bakış') -> 'rows' -> 0 @> '{"age_band": "B", "planned": 28, "done": 7, "planned_prev": 28, "done_prev": 28}', 'sayılar ve yaş grubu doğru');
select tst.check((select array_agg(k order by k) from jsonb_object_keys(public.admin_children_list('rate_drop', 'Bakış') -> 'rows' -> 0) k)
                 = array['age_band','answered','child_id','declined','done','done_prev','family','family_id','last_done','planned','planned_prev','waiting'], 'satırda metindekinden başka bilgi yok');
select tst.check(public.admin_children_list('rate_drop', 'Bakış')::text !~ 'GİZLİ|Ada|Efe|Can|behavior', 'ad, yazı ve davranış dönmez');
select tst.fails($$select public.admin_children_list('rate_drop', '')$$, 'liste için gerekçe şart');
select tst.fails_with($$select public.admin_children_list('behavior_up', 'Bakış')$$, 'Liste bulunamadı', 'davranış listesi kalktı');
select tst.fails_with($$select public.admin_children_list('steady', 'Bakış')$$, 'Liste bulunamadı', 'düzenli giden listesi kalktı');
select tst.check(jsonb_array_length(public.admin_child_trend(tst.u(101), 'Bakış') -> 'weeks') = 12, '12 haftalık gidiş');
select tst.check((select array_agg(k order by k) from jsonb_object_keys(public.admin_child_trend(tst.u(101), 'Bakış')) k) = array['age_band','child_id','family_id','weeks'], 'gidişte ad yok');
select tst.check((select array_agg(k order by k) from jsonb_object_keys(public.admin_child_trend(tst.u(101), 'Bakış') #> '{weeks,0}') k) = array['declined','done','planned','week'], 'haftada davranış sayısı yok');
select tst.check(public.admin_child_trend(tst.u(101), 'Bakış')::text !~ 'GİZLİ|Ada', 'gidişte yazı ve ad yok');
select tst.check(public.admin_child_trend(tst.u(103), 'Bakış') ->> 'age_band' = 'A', 'ebeveynin seçtiği yaş grubu önde');
select tst.check(public.admin_child_trend(tst.u(102), 'Bakış') -> 'age_band' = 'null', 'yaş bilinmiyorsa uydurulmaz');
select tst.fails($$select public.admin_child_trend(tst.u(101), '')$$, 'gidiş için gerekçe şart');

-- haftalık, aylık, tek seferlik, bitmiş ve sonradan başlayan rutin: planlı sayı task_occurs_on ile gün gün aynı
reset role;
set session_replication_role = replica;
insert into public.tasks (id, family_id, title, emoji, description, skill, start_date, end_date, recurring, repeat_kind, repeat_days, created_at) values
  (tst.u(211), tst.fam(2), 'h', '🪥', '', 'strength', tst.d() - 50, null, true, 'weekly', '{1,3,7}', now() - interval '57 days'),
  (tst.u(212), tst.fam(2), 'a', '🪥', '', 'strength', tst.d() - 56, null, true, 'monthly', '{1,15,31}', now() - interval '57 days'),
  (tst.u(213), tst.fam(2), 't', '🪥', '', 'strength', tst.d() - 5, null, false, 'daily', '{}', now() - interval '57 days'),
  (tst.u(214), tst.fam(2), 'b', '🪥', '', 'strength', tst.d() - 40, tst.d() - 10, true, 'daily', '{}', now() - interval '57 days'),
  (tst.u(215), tst.fam(2), 's', '🪥', '', 'strength', tst.d() + 3, null, true, 'daily', '{}', now() - interval '57 days');
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins) select tst.u(n), tst.u(102), tst.fam(2), 'easy', 5 from generate_series(211, 215) n;
select tst.check((select (f.planned, f.planned_prev) from public.child_analysis_facts() f where f.child_id = tst.u(102)) =
  (select (count(*) filter (where d > tst.d() - 29)::integer, count(*) filter (where d <= tst.d() - 29)::integer) from public.task_assignments a join public.tasks s on s.id = a.task_id
     cross join lateral (select tst.d() - g as d from generate_series(1, 56) g) x where a.child_id = tst.u(102) and public.task_occurs_on(s, x.d)), 'planlı sayı takvim kuralıyla aynı');
delete from public.task_assignments where task_id in (select tst.u(n) from generate_series(211, 215) n);
delete from public.tasks where id in (select tst.u(n) from generate_series(211, 215) n);
set session_replication_role = origin;
set role authenticated;

-- ------------------------------------------------ kapatma: hemen, ailenin bütün çocukları, yalnız kendi ailesi
select tst.as_user(tst.u(3));
select public.support_suggestions_set(false, 'ios');
select tst.as_mfa(tst.u(90));
select tst.check(public.admin_children_lists() @> '{"open": 1, "children": 3}', 'bir ebeveyn kapatınca ailenin iki çocuğu da çıkar, öteki aile kalır');
select tst.check(public.admin_children_list('rate_drop', 'Bakış') ->> 'total' = '0', 'kapatan ailenin çocuğu listede yok');
select tst.fails_with($$select public.admin_child_trend(tst.u(101), 'Bakış')$$, 'kapatılmış', 'kapatan ailenin çocuğunun gidişi görünmez');
select tst.fails_with($$select public.admin_child_trend(tst.u(103), 'Bakış')$$, 'kapatılmış', 'kardeşinin gidişi de görünmez');
select tst.as_user(tst.u(1));
select public.support_suggestions_set(true);
select tst.as_mfa(tst.u(90));
select tst.check(public.admin_children_lists() ->> 'open' = '1', 'öteki ebeveyn onun yerine açamaz');
select tst.as_user(tst.u(3));
select public.support_suggestions_set(true);
select tst.as_mfa(tst.u(90));
select tst.check(public.admin_children_lists() ->> 'open' = '3', 'kapatan yeniden açınca döner');
reset role;
update public.app_config set value = jsonb_set(value, '{children,legal}', 'false') where key = 'panel_options';
set role authenticated;
select tst.fails_with($$select public.admin_children_lists()$$, 'kapalı', 'metin geri çekilince bölüm de kapanır');
reset role;
select tst.check((select count(*) from public.child_analysis_children()) = 0, 'metin geri çekilince çocuk okunmaz');

-- ------------------------------------------------ eski izin modeli kalktı
select tst.check(to_regclass('public.child_analysis_consents') is null, 'kullanılmayan izin defteri kalktı');
select tst.check(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in
  ('child_analysis_consent', 'child_analysis_consent_set', 'child_analysis_version', 'child_analysis_consents_guard')), 'eski izin işlevleri kalktı');
select tst.check(public.data_export_of(tst.u(1)) ? 'destek_onerileri_kapali' and not public.data_export_of(tst.u(1)) ? 'cocuk_analiz_izinleri', 'KVKK dökümünde yalnız yeni kayıt');
select tst.check((select count(*) from public.admin_audit where action in ('children.list_view', 'children.trend_view')) >= 8, 'her bakış denetim kaydında');
select tst.check(not exists (select 1 from public.admin_audit where action like 'children.%' and coalesce(after::text, '') ~ 'Ada|Efe|Can|GİZLİ'), 'denetim kaydında ad yok');
