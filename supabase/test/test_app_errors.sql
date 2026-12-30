-- Uygulama hata kaydı (migrations/20261225160000_app_errors.sql): kapalıyken yazmaz, metin yayımlanmadan açılmaz, kimlik ve serbest metin giremez,
-- sınırlar, uyarı durumları, panel ve 90 gün saklama
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.as_user(u uuid, aal text default 'aal1') returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
  perform set_config('request.jwt.claims', json_build_object('aal', aal)::text, false);
end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.fails(sql text, msg text, h text default null) returns void language plpgsql as $$
declare hint text;
begin
  begin execute sql;
  exception when others then
    get stacked diagnostics hint = pg_exception_hint;
    if h is not null and hint is distinct from h then raise exception 'TEST BAŞARISIZ: % (ipucu %)', msg, hint; end if;
    raise notice 'ok (beklenen hata): % → %', msg, sqlerrm; return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create or replace function tst.today() returns date language sql as $$ select (now() at time zone 'Europe/Istanbul')::date $$;
create or replace function tst.err(j jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_array('{"version": "1.0.0", "build": 280, "os": 27, "screen": "Routine", "kind": "screen", "cls": "TypeError", "place": "RoutineCard"}'::jsonb || j) $$;
create or replace function tst.state(p text) returns text language sql as $$
  select s.state from public.app_errors_state() s where s.fp = (select e.fp from public.app_errors e where e.place = p limit 1) $$;

grant usage on schema tst to anon, authenticated;

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000a1', 'anne@test.com'), ('00000000-0000-0000-0000-0000000000c1', 'uzman@test.com'),
  ('00000000-0000-0000-0000-0000000000d1', 'sahip@test.com'), ('00000000-0000-0000-0000-0000000000d2', 'destek@test.com'),
  ('00000000-0000-0000-0000-0000000000e1', 'yarim@test.com');
insert into public.families (id, name) values ('00000000-0000-0000-0000-00000000f001', 'Deneme');
insert into public.profiles (id, family_id) values ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000f001')
  on conflict (id) do update set family_id = excluded.family_id;
insert into public.clinics (id, name) values ('00000000-0000-0000-0000-00000000c001', 'Deneme Klinik');
insert into public.clinicians (id, clinic_id, name) values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-00000000c001', 'Uzman')
  on conflict (id) do nothing;
delete from public.profiles where id = '00000000-0000-0000-0000-0000000000e1';   -- kaydı yarım kalan hesap
insert into public.admin_users (user_id, role) values ('00000000-0000-0000-0000-0000000000d1', 'owner'), ('00000000-0000-0000-0000-0000000000d2', 'support');

-- ---------------------------------------------------------------- 1. kapalı gelir, metin yayımlanmadan açılamaz
select tst.check(not (select enabled from public.feature_flags where key = 'app_errors'), 'bayrak kapalı gelir');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
set role authenticated;
select tst.check(public.track_app_errors('parent', 'ios', tst.err()) = 0, 'kapalıyken yazılmaz');
select tst.check(coalesce((public.client_config('parent') -> 'flags' ->> 'app_errors')::boolean, false) = false, 'uygulama bayrağı kapalı görür');
reset role;
select tst.check(not exists (select 1 from public.app_errors), 'kapalıyken tablo boş kalır');
select tst.as_user('00000000-0000-0000-0000-0000000000d1', 'aal2');
select tst.fails($$select public.admin_set_flag('app_errors', true, 100, null, 'deneme')$$, 'metin yayımlanmadan bayrak açılamaz', 'legal_pending');
select tst.fails($$select public.admin_set_user_flag('00000000-0000-0000-0000-0000000000a1', 'app_errors', true, null, 'deneme')$$, 'kişiye özel istisna da açılamaz', 'legal_pending');
select tst.check(not (public.admin_health()::text like '%app_errors%'), 'kapalıyken sağlık listesinde satır yok');
select tst.check((public.admin_app_errors() ->> 'on') = 'false' and (public.admin_app_errors() ->> 'legal_ready') = 'false', 'panel kapalı olduğunu görür');
update public.app_config set value = '{"legal_ready": true}' where key = 'app_errors';
select public.admin_set_user_flag('00000000-0000-0000-0000-0000000000a1', 'app_errors', true, null, 'önce tek kişide dene');
select tst.check((public.admin_app_errors() ->> 'on') = 'true' and (public.admin_health()::text like '%app_errors%'), 'yalnız tek kişiye açıkken panel açık görür');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check((public.client_config('parent') -> 'flags' ->> 'app_errors')::boolean, 'o kişinin uygulaması bayrağı açık görür');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select tst.check(public.track_app_errors('clinic', 'web', tst.err()) = 0, 'açılmayan kişiden yazılmaz');
select tst.as_user('00000000-0000-0000-0000-0000000000d1', 'aal2');
delete from public.user_flags where key = 'app_errors';
select public.admin_set_flag('app_errors', true, 100, null, 'metin yayımlandı');
update public.app_config set value = '{"legal_ready": false}' where key = 'app_errors';
select tst.check((public.admin_app_errors() ->> 'on') = 'false', 'metin geri çekilirse bayrak açık kalsa da kayıt durur');
update public.app_config set value = '{"legal_ready": true}' where key = 'app_errors';
select tst.check((public.admin_health() -> 'checks') @> '[{"key": "app_errors", "level": "ok"}]', 'açık ve hatasız: yolunda');

-- ---------------------------------------------------------------- 2. yazma ve kimlik
select tst.as_user(null); set role anon;
select tst.fails($$select public.track_app_errors('parent', 'ios', '[]')$$, 'girişsiz çağrılamaz');
reset role;
select tst.as_user('00000000-0000-0000-0000-0000000000a1'); set role authenticated;
select tst.fails('select * from public.app_errors', 'istemci tabloyu okuyamaz');
select tst.fails($$insert into public.app_errors (day, app, platform, version, screen, kind, cls, place) values (current_date, 'parent', 'ios', '1.0', 'Routine', 'screen', 'Error', 'x')$$, 'istemci tabloya yazamaz');
select tst.fails('select * from public.app_error_marks', 'istemci işaretleri okuyamaz');
select tst.fails($$select public.admin_app_errors()$$, 'ebeveyn panel işlevini çağıramaz');
select tst.check(public.track_app_errors('parent', 'ios', tst.err()) = 1 and public.track_app_errors('parent', 'ios', tst.err()) = 1, 'iki açılışta yazılır');
select tst.check(public.track_app_errors('clinic', 'ios', tst.err()) = 0, 'ebeveyn hesabı Mercek adına yazamaz');
select tst.fails($$select public.track_app_errors('child', 'ios', '[]')$$, 'liste dışı uygulama');
select tst.fails($$select public.track_app_errors('parent', 'mac', '[]')$$, 'liste dışı platform');
select tst.fails($$select public.track_app_errors('parent', 'ios', '{}')$$, 'dizi olmayan veri');
select tst.fails($$select public.track_app_errors('parent', 'ios', (select jsonb_agg(g) from generate_series(1, 21) g))$$, '20 satırdan fazlası');
reset role;
select tst.check((select count(*) = 1 and min(n) = 2 and min(day) = tst.today() and min(build) = 280 and min(os) = 27 from public.app_errors), 'tek satır, sayaç 2');
select tst.as_user('00000000-0000-0000-0000-0000000000e1');
select tst.check(public.track_app_errors('parent', 'ios', tst.err()) = 0, 'profili olmayan hesap yazamaz');

-- Kişisel veri ve serbest metin giremez
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.track_app_errors('parent', 'ios', tst.err('{"screen": "Routine?child=Ada", "cls": "Ada Yılmaz ağladı", "place": "ada@test.com", "message": "Ada Yılmaz 0532 000 00 00", "user_id": "00000000-0000-0000-0000-0000000000a1", "ip": "10.0.0.1"}'));
select tst.check((select count(*) = 1 from public.app_errors where screen = 'other' and cls = 'other' and place = 'other'), 'liste dışı ekran, sınıf ve konum "other" olur');
select tst.check(not exists (select 1 from public.app_errors e where e::text ~* 'ada|test\.com|0532|10\.0\.0|0000000000a1'), 'hiçbir sütunda ad, e-posta, telefon, IP, kimlik yok');
select tst.check(not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name in ('app_errors', 'app_error_marks')
  and (data_type in ('uuid', 'inet', 'jsonb') or data_type like 'timestamp%' or column_name ~ 'user|family|child|client|clinic|session|device|ip$|message|email')), 'tabloda kimlik, saat, IP ya da ileti sütunu yok');
select tst.check(not exists (select 1 from public.traffic_log), 'hata kaydı trafik (IP) kaydı üretmez');
select tst.check(public.track_app_errors('parent', 'ios', '["x", 5, null, {}, {"kind": "screen"}, {"version": "1.0.0; drop", "kind": "screen"}, {"version": "1.0.0", "kind": "baska"}]') = 0, 'bozuk satırlar sessizce atlanır');

-- Gün, derleme, işletim sistemi, sunucu çağrısı
truncate public.app_errors;
select public.track_app_errors('parent', 'ios', tst.err(jsonb_build_object('place', 'dun', 'day', (tst.today() - 1)::text)) || tst.err(jsonb_build_object('place', 'eski', 'day', (tst.today() - 40)::text))
  || tst.err('{"place": "bozukgun", "day": "2026-02-30"}') || tst.err('{"place": "ileri", "day": "2999-01-01"}'));
select tst.check((select day from public.app_errors where place = 'dun') = tst.today() - 1, 'bekletilen hata kendi gününe yazılır');
select tst.check((select count(*) = 3 from public.app_errors where place in ('eski', 'bozukgun', 'ileri') and day = tst.today()), 'geçersiz gün bugüne yazılır');
select public.track_app_errors('parent', 'web', tst.err('{"place": "webde", "build": "x", "os": 14}'));
select tst.check((select build = 0 and os = 0 from public.app_errors where place = 'webde'), 'web: işletim sistemi yazılmaz, bozuk derleme 0');
select public.track_app_errors('parent', 'ios', tst.err('{"kind": "server", "cls": "missing", "place": "track_events"}') || tst.err('{"kind": "server", "cls": "server", "place": "edge_send_push"}') || tst.err('{"kind": "server", "cls": "server", "place": "ada_yilmaz"}'));
select tst.check((select array_agg(place order by place) = array['edge_send_push', 'other', 'track_events'] from public.app_errors where kind = 'server'), 'sunucu çağrısında yalnız var olan ad yazılır');
select tst.check(public.track_app_errors('parent', 'ios', tst.err('{"place": "iki"}') || tst.err('{"place": "iki"}')) = 1, 'aynı çağrıda aynı hata tek satır');
select tst.check((select n = 1 and fp ~ '^[0-9a-f]{10}$' from public.app_errors where place = 'iki'), 'aynı çağrıda aynı hata bir sayılır; parmak izi biçimi');
select public.track_app_errors('parent', 'android', tst.err('{"place": "iki", "version": "1.2.0", "build": 9, "screen": "Aile", "os": 16}'));
select tst.check((select count(distinct fp) = 1 and count(*) = 2 from public.app_errors where place = 'iki'), 'aynı hata başka sürüm, ekran ve platformda aynı parmak izi');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select tst.check(public.track_app_errors('clinic', 'web', tst.err('{"screen": "client_report", "place": "ReportCard"}')) = 1, 'uzman kendi uygulaması için yazar');
select tst.check((select screen = 'client_report' from public.app_errors where app = 'clinic'), 'uzman ekranı listeden');

-- Günlük sınır
truncate public.app_errors;
insert into public.app_errors (day, app, platform, version, screen, kind, cls, place) select tst.today(), 'parent', 'ios', '1.0.0', 'Routine', 'screen', 'Error', 'f' || g from generate_series(1, 300) g;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(public.track_app_errors('parent', 'ios', tst.err('{"place": "yeni"}')) = 0, 'günlük 300 farklı satırdan sonrası yazılmaz');
select tst.check(public.track_app_errors('parent', 'ios', tst.err('{"place": "f1", "cls": "Error", "build": 0, "os": 0}')) = 1, 'sınır dolsa da var olan satır yazılır');
select tst.check((select n = 2 from public.app_errors where place = 'f1'), 'sınır dolsa da var olanın sayacı işler');
select tst.as_user('00000000-0000-0000-0000-0000000000d2', 'aal2');
select tst.check((public.admin_app_errors() ->> 'capped') = 'true' and jsonb_array_length(public.admin_app_errors() -> 'errors') = 100, 'panel sınırın dolduğunu görür, en çok 100 satır döner');

-- ---------------------------------------------------------------- 3. uyarı durumları
truncate public.app_errors;
create or replace function tst.put(p_place text, p_ago int, p_n int, p_build int default 280, p_kind text default 'screen', p_platform text default 'ios') returns void language sql as $$
  insert into public.app_errors (day, app, platform, version, build, os, screen, kind, cls, place, n)
  values (tst.today() - p_ago, 'parent', p_platform, '1.0.0', p_build, 27, 'Routine', p_kind, 'Error', p_place, p_n) $$;
select tst.put('yeni', 2, 1);
select tst.put('bilinen', 30, 2), tst.put('bilinen', 3, 2), tst.put('bilinen', 0, 1);
select tst.put('sicrayan', 30, 2), tst.put('sicrayan', 4, 7), tst.put('sicrayan', 0, 10);
select tst.put('siniralti', 30, 2), tst.put('siniralti', 4, 14), tst.put('siniralti', 0, 10);
select tst.put('get_x', 1, 4, 280, 'server'), tst.put('get_y', 1, 5, 280, 'server');
select tst.check(tst.state('yeni') = 'new', 'ilk kez görülen hata: new');
select tst.check(tst.state('bilinen') = 'known', 'olağan düzeyde bilinen hata: known');
select tst.check(tst.state('sicrayan') = 'spike', 'önceki haftanın üç katını aşan: spike');
select tst.check(tst.state('siniralti') = 'known', 'üç katın altında: known');
select tst.check(tst.state('get_x') = 'known' and tst.state('get_y') = 'new', 'sunucu çağrısı 5 kez görülmeden uyarı vermez');
select tst.as_user('00000000-0000-0000-0000-0000000000d2', 'aal2');
select tst.check((public.admin_health() -> 'checks') @> '[{"key": "app_errors", "level": "warn", "detail": "2 yeni hata, 1 hata arttı. Son görülen: Leikki 1.0.0 (280)"}]', 'sağlık satırı uyarır');
select tst.check(public.admin_health() -> 'checks' -> 0 ->> 'key' = 'app_errors' and jsonb_array_length(public.admin_health() -> 'checks') = jsonb_array_length(public.ops_health() -> 'checks') + 1, 'satır en üstte, öteki denetimler yerinde');
select tst.check(public.admin_health() ->> 'status' in ('warn', 'fail') and not (public.ops_health()::text like '%app_errors%'), 'panel durumu sarı; saatlik dış alarm etkilenmez');
select tst.fails($$select public.admin_app_error_mark((select fp from public.app_errors where place = 'yeni'), true, 'bakıldı')$$, 'destek rolü işaretleyemez');
select tst.as_user('00000000-0000-0000-0000-0000000000d1', 'aal2');
select tst.fails($$select public.admin_app_error_mark((select fp from public.app_errors where place = 'yeni'), true, '')$$, 'gerekçesiz işaret olmaz');
select tst.fails($$select public.admin_app_error_mark('0000000000', true, 'bakıldı')$$, 'olmayan hata işaretlenemez');
select public.admin_app_error_mark((select fp from public.app_errors where place = 'yeni'), true, 'Leikki penceresine iletildi');
select public.admin_app_error_mark((select fp from public.app_errors where place = 'sicrayan' limit 1), true, 'sunucu kesintisi');
select tst.check(tst.state('yeni') = 'seen' and tst.state('sicrayan') = 'seen', 'bakılan hata uyarıdan çıkar');
select tst.put('yeni', 0, 3);
select tst.check(tst.state('yeni') = 'seen', 'aynı sürümde yeniden görülmesi uyarı vermez');
select tst.put('yeni', 0, 1, 281);
select tst.check(tst.state('yeni') = 'back', 'daha yeni derlemede görülürse uyarı geri gelir');
select tst.check((public.admin_health() -> 'checks')::text like '%1 hata yeni sürümde yine görüldü%', 'geri gelen hata sağlık satırında');
select public.admin_app_error_mark((select fp from public.app_errors where place = 'yeni' limit 1), true, 'düzeltme 282''de');
select tst.put('yeni', 0, 1, 5, 'screen', 'android');
select tst.check(tst.state('yeni') = 'back', 'işaretlenmemiş platformda görülürse uyarı gelir');
select public.admin_app_error_mark((select fp from public.app_errors where place = 'sicrayan' limit 1), false, 'yeniden açıldı');
select tst.check(tst.state('sicrayan') = 'spike', 'işaret geri alınınca durum döner');
select tst.check((select count(*) = 4 from public.admin_audit where action like 'app_error.%'), 'her işaret denetim kaydında');
select tst.check(public.app_release_key('1.10.0', 1) > public.app_release_key('1.9.9', 999), 'sürüm sayı olarak sıralanır (1.10 > 1.9)');

-- Panel yanıtı
select tst.check((public.admin_app_errors() -> 'errors' -> 0 ->> 'state') in ('new', 'back', 'spike') and (public.admin_app_errors() -> 'errors' -> -1 ->> 'state') = 'known', 'uyarı verenler önce');
select tst.check((select (x ->> 'n')::int = 10 + 7 and (x ->> 'before')::int = 0 and x ->> 'first_day' = (tst.today() - 30)::text from jsonb_array_elements(public.admin_app_errors() -> 'errors') x where x ->> 'place' = 'sicrayan'), 'dönem toplamı ve ilk gün');
select tst.check((select (x ->> 'before')::int = 0 and (x ->> 'n')::int = 19 from jsonb_array_elements(public.admin_app_errors(90) -> 'errors') x where x ->> 'place' = 'sicrayan'), '90 günlük dönem');
select tst.check((select x -> 'releases' -> 0 ->> 'build' = '281' and jsonb_array_length(x -> 'releases') = 3 from jsonb_array_elements(public.admin_app_errors() -> 'errors') x where x ->> 'place' = 'yeni'), 'sürümler yeniden eskiye');
select tst.check((select sum((x ->> 'n')::int) from jsonb_array_elements(public.admin_app_errors() -> 'releases') x) = (select sum(n) from public.app_errors where day > tst.today() - 7), 'sürüm toplamı tabloyla aynı');
select tst.fails('select public.admin_app_errors(8)', 'dönem 7, 30, 90');
select tst.as_user('00000000-0000-0000-0000-0000000000d1', 'aal1');
select tst.fails('select public.admin_app_errors()', 'iki adımlı giriş olmadan panel okuyamaz');

-- ---------------------------------------------------------------- 4. saklama: en çok 90 gün
truncate public.app_errors, public.app_error_marks;
select tst.put('a', 88, 1), tst.put('b', 89, 1), tst.put('c', 200, 1);
insert into public.app_error_marks (fp, platform, rel, marked_on) select fp, 'ios', array[1, 0, 0, 0, 280], tst.today() from public.app_errors;
select tst.check(public.app_errors_prune() = 2, '89 günü dolan iki satır silinir');
select tst.check((select array_agg(place) = array['a'] from public.app_errors), '90 gün aşılmaz, 88 günlük kalır');
select tst.check((select count(*) = 1 from public.app_error_marks), 'kaydı kalmayan işaret de silinir');
select tst.check(exists (select 1 from public.retention_runs where trigger = 'job' and results = '{"20b_app_errors": 2}'), 'silme imha kaydına yazılır');
select tst.as_user('00000000-0000-0000-0000-0000000000a1'); set role authenticated;
select tst.fails('select public.app_errors_prune()', 'istemci silme işini çağıramaz');
select tst.fails('select public.app_errors_state()', 'istemci durum işlevini çağıramaz');
reset role;
select 'test_app_errors: hepsi geçti' as sonuc;
