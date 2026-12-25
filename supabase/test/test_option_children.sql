-- Seçenek 1B: çocuk bazında liste (supabase/migrations/20261225140000_option_children.sql). run.sh çalıştırır.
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
insert into public.children (id, family_id, name, avatar) values (tst.u(101), tst.fam(1), 'Ada', '🦊'), (tst.u(102), tst.fam(2), 'Efe', '🦊');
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
set role authenticated;
select tst.as_mfa(tst.u(90));
select tst.check(public.admin_panel_options() -> 'children' = '{"legal": false, "on": false}', 'seçenek kapalı gelir');
select tst.fails_with($$select public.admin_children_lists()$$, 'kapalı', 'listeler kapalı');
select tst.fails_with($$select public.admin_panel_option_set('children', true, 'aç')$$, 'yayımlanmadan', 'metinsiz açılamaz');
select tst.fails_with($$select public.admin_panel_option_set('legal_ready', true, 'aç')$$, 'Geçersiz', 'başka anahtar yazılamaz');
reset role;
update public.app_config set value = value || '{"legal_ready": true}' where key = 'panel_access';
set role authenticated;
select tst.fails_with($$select public.admin_panel_option_set('children', true, 'aç')$$, 'yayımlanmadan', 'genel metin bu seçeneği açmaz; kendi metni gerekir');
select tst.as_user(tst.u(1));
select tst.check(public.child_analysis_consent() ->> 'available' = 'false', 'metin yokken Moyo izin ekranı göstermez');
select tst.fails_with($$select public.child_analysis_consent_set(tst.u(101), true, 'cocuk-analiz-v1')$$, 'kullanılamıyor', 'metin yokken izin alınamaz');
reset role;
update public.app_config set value = '{"children": {"legal": true, "on": false, "version": "cocuk-analiz-v1"}}' where key = 'panel_options';
set role authenticated;
select tst.as_mfa(tst.u(90));
select tst.fails_with($$select public.admin_children_lists()$$, 'kapalı', 'metin yayında ama bölüm açılmadı');
select public.admin_panel_option_set('children', true, 'Seçenek 1B');

-- ------------------------------------------------ rıza
select tst.check(public.admin_children_lists() ->> 'consented' = '0', 'izin yokken hiçbir çocuk okunmaz');
select tst.check(public.admin_children_list('rate_drop', 'Bakış') ->> 'total' = '0', 'izin yokken liste boş');
select tst.fails_with($$select public.admin_child_trend(tst.u(101), 'Bakış')$$, 'geçerli izin yok', 'izin yokken gidiş görünmez');
select tst.as_user(tst.u(2));
select tst.fails_with($$select public.child_analysis_consent_set(tst.u(101), true, 'cocuk-analiz-v1')$$, 'Çocuk bulunamadı', 'başka ailenin çocuğu için izin verilemez');
select tst.as_user(tst.u(1));
select tst.fails_with($$select public.child_analysis_consent_set(tst.u(101), true, 'cocuk-analiz-v9')$$, 'metni değişti', 'güncel olmayan metne onay alınmaz');
select tst.check(jsonb_array_length(public.child_analysis_consent_set(tst.u(101), true, 'cocuk-analiz-v1', 'ios') -> 'children') = 1, 'ebeveyn izin verir');
select tst.check(public.child_analysis_consent() #>> '{children,0,active}' = 'false', 'öteki ebeveyn izin vermeden geçerli sayılmaz');
select tst.as_mfa(tst.u(90));
select tst.check(public.admin_children_lists() ->> 'consented' = '0', 'bir ebeveynin izni yetmez');
select tst.as_user(tst.u(3));
select tst.check(public.child_analysis_consent() -> 'children' = '[]', 'öteki ebeveynin izni benimki gibi görünmez');
select tst.check(public.child_analysis_consent_set(tst.u(101), true, 'cocuk-analiz-v1') #>> '{children,0,active}' = 'true', 'iki ebeveyn de izin verince geçerli');
select tst.as_user(tst.u(1));
select tst.fails($$select * from public.child_analysis_consents$$, 'defter istemciye kapalı');
select tst.fails($$select * from public.child_analysis_children()$$, 'iç işlev istemciye kapalı');
select tst.fails($$select public.admin_children_lists()$$, 'ebeveyn listeleri göremez');
select tst.as_mfa(tst.u(91));
select tst.fails_with($$select public.admin_children_lists()$$, 'rolün yetmiyor', 'destek rolü göremez');

-- ------------------------------------------------ listeler
select tst.as_mfa(tst.u(90));
select tst.check((select jsonb_object_agg(x ->> 'key', x -> 'n') from jsonb_array_elements(public.admin_children_lists() -> 'lists') x)
                 = '{"rate_drop": 1, "low_rate": 1, "declined": 0, "waiting": 1, "behavior_up": 1, "quiet": 1, "steady": 0}', 'çocuk doğru listelerde; izinsiz çocuk hiçbirinde yok');
select tst.check(public.admin_children_list('rate_drop', 'Bakış') -> 'rows' -> 0 @> '{"name": "Ada", "planned": 28, "done": 7, "planned_prev": 28, "done_prev": 28, "behaviors": 5}', 'sayılar doğru');
select tst.check(public.admin_children_list('rate_drop', 'Bakış')::text !~ 'GİZLİ|Efe', 'yazı ve izinsiz çocuk dönmez');
select tst.fails($$select public.admin_children_list('rate_drop', '')$$, 'liste için gerekçe şart');
select tst.fails_with($$select public.admin_children_list('risk', 'Bakış')$$, 'Liste bulunamadı', 'olmayan liste');
select tst.check(jsonb_array_length(public.admin_child_trend(tst.u(101), 'Bakış') -> 'weeks') = 12, '12 haftalık gidiş');
select tst.check(public.admin_child_trend(tst.u(101), 'Bakış')::text !~ 'GİZLİ', 'gidişte yazı yok');
select tst.fails_with($$select public.admin_child_trend(tst.u(102), 'Bakış')$$, 'geçerli izin yok', 'izinsiz çocuğun gidişi görünmez');
select tst.fails($$select public.admin_child_trend(tst.u(101), '')$$, 'gidiş için gerekçe şart');

-- ------------------------------------------------ geri alma, ikinci ebeveyn, metin değişikliği
select tst.as_user(tst.u(3));
select public.child_analysis_consent_set(tst.u(101), false);
select tst.as_mfa(tst.u(90));
select tst.check(public.admin_children_lists() ->> 'consented' = '0', 'ikinci ebeveyn hayır derse çocuk çıkar');
select tst.as_user(tst.u(3));
select public.child_analysis_consent_set(tst.u(101), true, 'cocuk-analiz-v1');
select tst.as_mfa(tst.u(90));
select tst.check(public.admin_children_lists() ->> 'consented' = '1', 'ikisi de izin verince döner');
reset role;
update public.app_config set value = jsonb_set(value, '{children,version}', '"cocuk-analiz-v2"') where key = 'panel_options';
set role authenticated;
select tst.check(public.admin_children_lists() ->> 'consented' = '0', 'metin değişince eski izin yetmez');
reset role;
update public.app_config set value = jsonb_set(value, '{children,version}', '"cocuk-analiz-v1"') where key = 'panel_options';
update public.app_config set value = jsonb_set(value, '{children,legal}', 'false') where key = 'panel_options';
set role authenticated;
select tst.fails_with($$select public.admin_children_lists()$$, 'kapalı', 'metin geri çekilince bölüm de kapanır');
select tst.as_user(tst.u(1));
select tst.check(public.child_analysis_consent_set(tst.u(101), false) -> 'children' = '[]', 'geri alma bölüm kapalıyken de çalışır');
reset role;
select tst.fails_with($$update public.child_analysis_consents set granted = true$$, 'değiştirilemez', 'izin defteri değiştirilemez');
select tst.fails_with($$delete from public.child_analysis_consents$$, 'değiştirilemez', 'izin defteri silinemez');
select tst.check(jsonb_array_length(public.data_export_of(tst.u(1)) -> 'cocuk_analiz_izinleri') = 2, 'KVKK dökümünde izinler');
select tst.check(not exists (select 1 from public.admin_audit where action like 'children.%' and coalesce(after::text, '') ~ 'Ada|GİZLİ'), 'denetim kaydında ad yok');
delete from public.children where id = tst.u(101);
select tst.check(not exists (select 1 from public.child_analysis_consents), 'çocuk silinince izin kaydı da silinir');
