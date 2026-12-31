-- Hesapta isteğe bağlı iki adımlı doğrulama: uzman ve ebeveyn (migrations/20261228150000_account_mfa.sql)
\set ON_ERROR_STOP on

create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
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
create or replace function tst.cnt(t text) returns bigint language plpgsql as $$
declare n bigint;
begin
  execute format('select count(*) from %s', t) into n;
  return n;
exception when insufficient_privilege then return 0;
end $$;
create table if not exists tst.kv (k text primary key, v text);
grant usage on schema tst to anon, authenticated;
grant all on tst.kv to authenticated;
-- istek belirteci: oturumun doğrulama düzeyi
create or replace function tst.aal(p text) returns void language plpgsql as $$
begin perform set_config('request.jwt.claims', json_build_object('aal', p)::text, false); end $$;
-- giriş yapanın bütün public tablolarda gördüğü satırlar (tablo → sayı; boşlar yazılmaz)
create or replace function tst.gorunen() returns jsonb language plpgsql as $$
declare t text; n bigint; res jsonb := '{}';
begin
  for t in select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v')
            and has_table_privilege('authenticated', c.oid, 'select') order by 1 loop
    begin
      execute format('select count(*) from public.%I', t) into n;
      if n > 0 then res := res || jsonb_build_object(t, n); end if;
    exception when insufficient_privilege then null;
    end;
  end loop;
  return res;
end $$;
create or replace function tst.rejects(sql text, msg text) returns void language plpgsql as $$
declare r json;
begin
  execute sql into r;
  if (r ->> 'error') is null then raise exception 'TEST BAŞARISIZ (ret bekleniyordu): % → %', msg, r; end if;
  raise notice 'ok (ret): % → %', msg, r ->> 'error';
end $$;
create or replace function tst.hint(sql text) returns text language plpgsql as $$
declare h text;
begin
  execute sql;
  return 'hata yok';
exception when others then
  get stacked diagnostics h = pg_exception_hint;
  return h;
end $$;
grant execute on all functions in schema tst to anon, authenticated;
create table if not exists auth.mfa_factors (id uuid primary key default gen_random_uuid(), user_id uuid not null, status text not null default 'verified');
create table if not exists auth.sessions (id uuid primary key default gen_random_uuid(), user_id uuid not null);

-- d1 klinik sahibi; a1 ailesi: Nazlı (d1'in danışanı), a2 ailesi: Can (d1'in danışanı); ad = panel sahibi, d9 = yönetici olmayan
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', false, 'ece@test.local', '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
  ('00000000-0000-0000-0000-0000000000a1', false, 'anne@test.local', '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, 'baba@test.local', '{"nickname":"Baba"}'),
  ('00000000-0000-0000-0000-0000000000ad', false, 'panel@test.local', '{"nickname":"Panel"}');
insert into public.admin_users (user_id, role) values ('00000000-0000-0000-0000-0000000000ad', 'owner');
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c001', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'), 'Nazlı', 'kedi'),
  ('00000000-0000-0000-0000-00000000c003', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a2'), 'Can', 'kedi');
set role authenticated;
select tst.aal('aal1');
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
insert into tst.kv select 'famN', public.clinic_create_invite('family', 'N') ->> 'code';
insert into tst.kv select 'famC', public.clinic_create_invite('family', 'C') ->> 'code';
insert into tst.kv select 'famX', public.clinic_create_invite('family', 'X') ->> 'code';   -- açık kalan davet
select public.clinic_calendar_feed('get');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.redeem_clinic_invite_children((select v from tst.kv where k = 'famN'), array['00000000-0000-0000-0000-00000000c001'::uuid]);
insert into public.abc_events (family_id, child_id, antecedent, behavior, consequence)
  select family_id, '00000000-0000-0000-0000-00000000c001', 'a', 'b', 'c' from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select public.redeem_clinic_invite_children((select v from tst.kv where k = 'famC'), array['00000000-0000-0000-0000-00000000c003'::uuid]);
insert into public.abc_events (family_id, child_id, antecedent, behavior, consequence)
  select family_id, '00000000-0000-0000-0000-00000000c003', 'a', 'b', 'c' from public.profiles where id = '00000000-0000-0000-0000-0000000000a2';
reset role;
insert into tst.kv select 'linkN', id::text from public.clinic_links where child_id = '00000000-0000-0000-0000-00000000c001';
insert into tst.kv select 'clinic', clinic_id::text from public.clinic_links where child_id = '00000000-0000-0000-0000-00000000c001';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
insert into public.clinic_notes (clinic_id, link_id, author_id, body)
  values ((select v::uuid from tst.kv where k = 'clinic'), (select v::uuid from tst.kv where k = 'linkN'), '00000000-0000-0000-0000-0000000000d1', 'not');

-- 0) çocuk kaydı okuyan, istemciye açık her işlev bir kapıdan geçer (aileyi ya da kliniği auth.uid() ile doğrudan bulan işlev ikinci adımı atlar)
do $$ declare v text; begin
  select string_agg(p.proname, ', ') into v from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.prosecdef and has_function_privilege('authenticated', p.oid, 'execute') and p.proname !~ '^admin_'
     and p.prosrc ~ 'auth\.uid\(\)' and p.prosrc ~ 'public\.(children|clinic_links|tasks|completions|abc_events|messages)\M'
     and p.prosrc ~ 'public\.(profiles|clinicians|clinic_members)\M'
     and p.prosrc !~ '(my_family_id|my_any_family_id|my_clinic_id|my_child_id|clinic_link_visible|clinician_access|clinic_link_mine|account_mfa_)'
     and p.proname not in ('join_family', 'clinic_join_team',   -- kişinin kendi satırındaki korumadan geçer
                           'redeem_child_code',                 -- çocuk cihazının (anonim) işi
                           'family_book_slot',                  -- family_link_active → my_family_id
                           'kvkk_request_create');              -- yalnız başvuru yazar, çocuk verisi döndürmez
  perform tst.check(v is null, 'kapısız işlev yok: ' || coalesce(v, '-'));
end $$;

-- 1) bayrak kapalı, doğrulaması olan hesap da (panel yöneticisi gibi) etkilenmez
reset role;
insert into public.clinic_calendar_feeds (clinician_id, clinic_id, token) select '00000000-0000-0000-0000-0000000000d1', (select v::uuid from tst.kv where k = 'clinic'), 'belirtec-belirtec-belirtec-belirtec'
 where not exists (select 1 from public.clinic_calendar_feeds);
insert into public.notifications (user_id, app, kind, title, family_id) select '00000000-0000-0000-0000-0000000000a1', 'parent', 'task_done', 'Nazlı bitirdi', family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
insert into public.notifications (user_id, app, kind, title) values ('00000000-0000-0000-0000-0000000000d1', 'clinic', 'nudge', 'Nazlı');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(not (public.account_mfa_state() ->> 'available')::boolean and not (public.account_mfa_state() ->> 'enabled')::boolean and (public.account_mfa_state() ->> 'ok')::boolean, 'bayrak kapalı: ayar görünmez, giriş bugünkü gibi');
select tst.check((select count(*) from public.clinic_clients()) = 2 and tst.cnt('public.abc_events') = 2 and tst.cnt('public.clinic_notes') = 1, 'bayrak kapalı: uzman kayıtları okur');
insert into tst.kv select 'd1_once', tst.gorunen()::text;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'a1_once', tst.gorunen()::text;
reset role;
insert into auth.mfa_factors (user_id) values ('00000000-0000-0000-0000-0000000000a1'), ('00000000-0000-0000-0000-0000000000d1');
set role authenticated;
select tst.check(tst.gorunen() = (select v::jsonb from tst.kv where k = 'a1_once'), 'bayrak kapalı: doğrulaması olan hesap da bugünkü gibi okur');

-- 2) bayrak açık, doğrulaması OLMAYAN uzman ve ebeveyn etkilenmez (isteğe bağlı)
reset role;
delete from auth.mfa_factors;
update public.feature_flags set enabled = true where key = 'account_mfa';
set role authenticated;
select tst.check((public.account_mfa_state() ->> 'available')::boolean and (public.account_mfa_state() ->> 'ok')::boolean, 'ebeveyn: ayar görünür, açmadan girer');
select tst.check(tst.gorunen() = (select v::jsonb from tst.kv where k = 'a1_once'), 'açmayan ebeveyn: görünen kayıtlar değişmez');
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(tst.gorunen() = (select v::jsonb from tst.kv where k = 'd1_once'), 'açmayan uzman: görünen kayıtlar değişmez');
select tst.fails('select public.account_mfa_recovery_create()', 'doğrulama açılmadan kurtarma kodu üretilmez');
reset role;
insert into auth.mfa_factors (user_id, status) values ('00000000-0000-0000-0000-0000000000d1', 'unverified'), ('00000000-0000-0000-0000-0000000000a1', 'unverified');
set role authenticated;
select tst.check(tst.gorunen() = (select v::jsonb from tst.kv where k = 'd1_once') and not (public.account_mfa_state() ->> 'enabled')::boolean, 'yarım kalan kurulum kimseyi dışarıda bırakmaz');

-- 3) ikisi de açtı; tek adımlı oturum (aal1) uzmanda hiçbir klinik ve danışan kaydı görmez
reset role;
update auth.mfa_factors set status = 'verified';
set role authenticated;
select tst.check((public.account_mfa_state() ->> 'enabled')::boolean and not (public.account_mfa_state() ->> 'ok')::boolean, 'açan uzman: kod istenir');
select tst.check(public.my_clinic_id() is null and not public.clinician_access(), 'tek adım: klinik kapısı kapalı');
select tst.check((select count(*) from public.clinic_clients()) = 0, 'tek adım: danışan listesi boş');
select tst.check((select count(*) from public.clinic_invites_list()) = 0, 'tek adım: davet listesi (aile adı, e-posta) boş');
select tst.check((select count(*) from public.clinic_attention_summary()) = 0, 'tek adım: özet boş');
select tst.check(not public.clinic_sees_child_any('00000000-0000-0000-0000-00000000c001'), 'tek adım: ses dosyası kapısı kapalı');
select tst.fails(format('insert into public.clinic_notes (clinic_id, link_id, author_id, body) values (%L, %L, auth.uid(), %L)',
  (select v from tst.kv where k = 'clinic'), (select v from tst.kv where k = 'linkN'), 'x'), 'tek adım: not yazılamaz');
select tst.check(tst.hint($$update public.clinicians set name = 'x' where id = auth.uid()$$) is distinct from 'hata yok' or not exists (select 1 from public.clinicians where name = 'x'), 'tek adım: uzman kendi satırını değiştiremez');
insert into tst.kv select 'd1_sonra', tst.gorunen()::text;
do $$ declare k text; begin
  -- yalnız kişinin kendi hesap satırları ve herkese açık içerik kalabilir; danışan, davet, takvim ve klinik kayıtları kalamaz
  for k in select jsonb_object_keys((select v::jsonb from tst.kv where tst.kv.k = 'd1_sonra')) loop
    raise notice 'tek adımda görünen tablo: %', k;
    if k ~ '^(clinic_|care_|goal_|abc_|behavior_|completion|children|task|parent_|families|profiles|intake|messages|child_)' and k not in ('clinic_members', 'task_templates') then   -- kendi üyelik satırı; herkese açık görev şablonları
      raise exception 'TEST BAŞARISIZ: tek adımla görünen tablo %', k;
    end if;
  end loop;
end $$;
select tst.check(tst.cnt('public.clinic_calendar_feeds') = 0, 'tek adım: takvim aboneliği belirteci okunmaz');
select tst.check(tst.cnt('public.notifications') = 0, 'tek adım: bildirimler okunmaz');
do $$ declare n bigint; begin
  delete from public.notifications; get diagnostics n = row_count;
  perform tst.check(n = 0, 'tek adım: bildirimler silinemez');
  update public.notifications set read_at = now(); get diagnostics n = row_count;
  perform tst.check(n = 0, 'tek adım: bildirimler okundu yapılamaz');
end $$;
select tst.check(public.mark_notifications_read() = 0, 'tek adım: "hepsini okundu yap" da işlemez');
select tst.check(tst.hint('select public.clinician_personal_code(true)') = 'mfa_required', 'tek adım: kişisel kod yenilenemez');
select tst.check(tst.hint('select public.clinic_workspace_create(''Yeni'')') = 'mfa_required', 'tek adım: çalışma alanı açılamaz');
select tst.check(tst.hint('select public.clinician_personal_workspace()') = 'mfa_required', 'tek adım: kişisel çalışma alanı açılamaz');

-- 4) tek adımlı ebeveyn oturumu: çocuk ve aile kaydı yok, yazamaz, başka aileye geçemez, veri indiremez
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(public.my_family_id() is null and public.my_any_family_id() is null, 'tek adım: aile kapısı kapalı');
select tst.check(tst.cnt('public.children') = 0 and tst.cnt('public.abc_events') = 0 and tst.cnt('public.tasks') = 0 and tst.cnt('public.notifications') = 0 and tst.cnt('public.clinic_links') = 0,
  'tek adım: çocuk, davranış kaydı, rutin, bildirim ve uzman paylaşımı görünmez');
insert into tst.kv select 'a1_sonra', tst.gorunen()::text;
do $$ declare t text; begin
  -- yalnız kendi hesap satırları ve herkese açık içerik kalabilir
  for t in select jsonb_object_keys((select v::jsonb from tst.kv where tst.kv.k = 'a1_sonra')) loop
    raise notice 'tek adımda ebeveynin gördüğü tablo: %', t;
    if not exists (select 1 from tst.kv where tst.kv.k = 'd1_sonra' and v::jsonb ? t) and t not in ('profiles') then
      raise exception 'TEST BAŞARISIZ: tek adımla ebeveyne görünen tablo %', t;
    end if;
  end loop;
end $$;
select tst.fails($$select public.child_recommendation_profile('00000000-0000-0000-0000-00000000c001')$$, 'tek adım: çocuğun öneri profili okunamaz');
select tst.check(tst.hint('select public.my_data_export()') = 'mfa_required', 'tek adım: veri indirilemez');
select tst.check(tst.hint('select public.parent_setup_complete()') = 'mfa_required', 'tek adım: profil değişmez');
select tst.check(tst.hint($$select public.account_delete_of('00000000-0000-0000-0000-0000000000a1')$$) is distinct from 'hata yok', 'tek adım: istemci silme işlevini doğrudan çağıramaz');
select tst.fails($$insert into public.children (family_id, name, avatar) values ((select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'), 'X', 'kedi')$$, 'tek adım: çocuk eklenemez');
-- başka ailenin koduyla geçiş (kod gerçek)
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
insert into tst.kv select 'kodA2', code from public.create_invite_code('parent', null);
reset role;
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values ('00000000-0000-0000-0000-0000000000a4', false, 'yeni@test.local', '{"nickname":"Yeni"}');
insert into auth.mfa_factors (user_id) values ('00000000-0000-0000-0000-0000000000a4');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a4');
select tst.check(tst.hint(format('select public.join_family(%L)', (select v from tst.kv where k = 'kodA2'))) = 'mfa_required', 'tek adım: başka aileye geçilemez');
reset role;
select tst.as_user(null);
delete from auth.users where id = '00000000-0000-0000-0000-0000000000a4';
delete from auth.mfa_factors where user_id = '00000000-0000-0000-0000-0000000000a4';
set role authenticated;

-- 5) kişiye özel "kapalı" kaydı kapıyı açmaz
reset role;
insert into public.user_flags (user_id, key, enabled, reason) values ('00000000-0000-0000-0000-0000000000d1', 'account_mfa', false, 'deneme');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(public.my_clinic_id() is null, 'herkese açıkken kişiye özel kapatma işe yaramaz');
reset role;
delete from public.user_flags where key = 'account_mfa';

-- 6) ikinci adım geçilince her şey geri gelir
set role authenticated;
select tst.check(tst.hint('select public.account_mfa_recovery_create()') = 'mfa_required', 'kurtarma kodu ikinci adımdan önce üretilemez');
select tst.aal('aal2');
select tst.check(tst.gorunen() = (select v::jsonb from tst.kv where k = 'd1_once'), 'iki adım: uzmanın gördükleri öncekiyle aynı');
insert into tst.kv select 'kodlar', array_to_string(public.account_mfa_recovery_create(), ',');
select tst.check((select count(distinct x) = 8 and bool_and(x ~ '^[A-HJ-NP-Z2-9]{5}-[A-HJ-NP-Z2-9]{5}$') from unnest(string_to_array((select v from tst.kv where k = 'kodlar'), ',')) x), 'sekiz ayrı kurtarma kodu');
select tst.check((public.account_mfa_state() ->> 'recovery_left')::integer = 8, 'kalan kod sayısı 8');
select tst.fails('select * from public.account_mfa_recovery', 'kod özetleri istemciye kapalı');
select tst.fails($$select public.account_mfa_enabled('00000000-0000-0000-0000-0000000000a2')$$, 'başkasının doğrulaması açık mı sorulamaz');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(tst.gorunen() = (select v::jsonb from tst.kv where k = 'a1_once'), 'iki adım: ebeveynin gördükleri öncekiyle aynı');
select tst.check(public.my_data_export() is not null, 'iki adım: veri indirilir');
insert into tst.kv select 'kodlarA', array_to_string(public.account_mfa_recovery_create(), ',');

-- 7) çocuk cihazı ve doğrulaması olmayan öteki ebeveyn etkilenmez
reset role;
insert into auth.users (id, is_anonymous) values ('00000000-0000-0000-0000-0000000000cc', true);
update public.children set user_id = '00000000-0000-0000-0000-0000000000cc' where id = '00000000-0000-0000-0000-00000000c001';
set role authenticated;
select tst.aal('aal1');
select tst.as_user('00000000-0000-0000-0000-0000000000cc');
select tst.check(public.my_any_family_id() is not null, 'çocuk cihazı: ebeveynin doğrulaması çocuğu etkilemez');
select tst.fails('select public.account_mfa_recovery_create()', 'çocuk cihazı kurtarma kodu üretemez');
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select tst.check(tst.cnt('public.children') = 1 and public.my_family_id() is not null, 'doğrulaması olmayan ebeveyn tek adımla okur');
select tst.fails($$select public.account_mfa_recover('AAAAA-AAAAA')$$, 'doğrulaması olmayan hesapta kurtarma yok');
select tst.fails($$select public.admin_account_mfa_reset('00000000-0000-0000-0000-0000000000d1', 'deneme')$$, 'yönetici olmayan sıfırlayamaz');

-- 8) kurtarma: yanlış kod ve başkasının kodu reddedilir; doğru kod doğrulamayı kapatır, oturumları siler, zorunlu yeniden kurulum yoktur
reset role;
insert into auth.sessions (user_id) values ('00000000-0000-0000-0000-0000000000d1'), ('00000000-0000-0000-0000-0000000000a1'), ('00000000-0000-0000-0000-0000000000a2');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.rejects($$select public.account_mfa_recover('AAAAA-AAAAA')$$, 'yanlış kurtarma kodu');
select tst.rejects(format('select public.account_mfa_recover(%L)', split_part((select v from tst.kv where k = 'kodlarA'), ',', 1)), 'başka hesabın kodu');
select tst.check((public.account_mfa_recover(lower(split_part((select v from tst.kv where k = 'kodlar'), ',', 1))) ->> 'ok')::boolean, 'doğru kod küçük harfle de geçer');
select tst.fails(format('select public.account_mfa_recover(%L)', split_part((select v from tst.kv where k = 'kodlar'), ',', 1)), 'doğrulama kapandıktan sonra kod işe yaramaz');
select tst.check(tst.gorunen() = (select v::jsonb from tst.kv where k = 'd1_once') and (public.account_mfa_state() ->> 'ok')::boolean, 'kurtarmadan sonra şifresiyle girer, yeniden kurmak zorunda değildir');
reset role;
select tst.check(not exists (select 1 from auth.mfa_factors where user_id = '00000000-0000-0000-0000-0000000000d1') and not exists (select 1 from auth.sessions where user_id = '00000000-0000-0000-0000-0000000000d1')
             and not exists (select 1 from public.account_mfa_recovery where user_id = '00000000-0000-0000-0000-0000000000d1'), 'doğrulama, oturumlar ve kalan kodlar silindi');
select tst.check((select count(*) from auth.sessions) = 2 and exists (select 1 from auth.mfa_factors where user_id = '00000000-0000-0000-0000-0000000000a1')
             and (select count(*) from public.account_mfa_recovery where user_id = '00000000-0000-0000-0000-0000000000a1') = 8, 'başkasının oturumu, doğrulaması ve kodları durur');

-- 9) kullanıcı ayardan kapatınca (etken silinir) kodlar da gider; yeniden açınca eski kod geçmez
delete from auth.mfa_factors where user_id = '00000000-0000-0000-0000-0000000000a1';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check((public.account_mfa_state() ->> 'recovery_left')::integer = 0 and (public.account_mfa_state() ->> 'ok')::boolean, 'kapatınca kurtarma kodları silinir');
reset role;
insert into auth.mfa_factors (user_id) values ('00000000-0000-0000-0000-0000000000a1');
set role authenticated;
select tst.rejects(format('select public.account_mfa_recover(%L)', split_part((select v from tst.kv where k = 'kodlarA'), ',', 2)), 'yeniden açınca eski kod');

-- 10) çok denemede kilit
do $$ begin for i in 1..12 loop perform public.account_mfa_recover('BBBBB-BBBB' || i); end loop; end $$;
select tst.check(public.account_mfa_recover('BBBBB-BBBBB') ->> 'error' = 'too_many_attempts', 'art arda yanlış kodda bekletilir');

-- 11) panel: gerekçe ve iki adım ister, denetim kaydına yazılır; ebeveyni de sıfırlar; yöneticiler bu yoldan sıfırlanamaz
reset role;
insert into auth.mfa_factors (user_id) values ('00000000-0000-0000-0000-0000000000d1'), ('00000000-0000-0000-0000-0000000000ad');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000ad');
select tst.fails($$select public.admin_account_mfa_reset('00000000-0000-0000-0000-0000000000a1', 'kimlik doğrulandı')$$, 'panel: tek adımla sıfırlanamaz');
select tst.aal('aal2');
select tst.fails($$select public.admin_account_mfa_reset('00000000-0000-0000-0000-0000000000a1', '')$$, 'panel: gerekçesiz sıfırlanamaz');
select tst.fails($$select public.admin_account_mfa_reset('00000000-0000-0000-0000-0000000000ad', 'kendim')$$, 'panel: yönetici kendini sıfırlayamaz');
select tst.fails($$select public.admin_account_mfa_reset('00000000-0000-0000-0000-0000000000a2', 'kimlik doğrulandı')$$, 'panel: doğrulaması olmayan hesap');
select tst.check(tst.hint('select public.account_mfa_recovery_create()') = 'admin_account', 'yönetici hesabında kurtarma kodu üretilmez');
select public.admin_account_mfa_reset('00000000-0000-0000-0000-0000000000a1', 'telefonunu kaybetti, iki kanıt alındı');
select public.admin_account_mfa_reset('00000000-0000-0000-0000-0000000000d1', 'telefonunu kaybetti, iki kanıt alındı');
select tst.aal('aal1');
select tst.check(tst.hint($$select public.account_mfa_recover('AAAAA-AAAAA')$$) = 'admin_account', 'yönetici hesabı kurtarma koduyla açılmaz');
reset role;
select tst.check((select count(*) from auth.mfa_factors) = 1, 'sıfırlanan iki hesabın doğrulaması silindi, yöneticininki durur');
select tst.check((select count(*) from public.admin_audit where action = 'account.mfa_reset') = 2, 'sıfırlamalar denetim kaydında');

-- 12) hesap silme: doğrulaması olan kişi ikinci adımsız silemez, reddedince hiçbir şey silinmez
insert into auth.mfa_factors (user_id) values ('00000000-0000-0000-0000-0000000000d1'), ('00000000-0000-0000-0000-0000000000a1');
insert into public.account_mfa_recovery (user_id, code_hash) values ('00000000-0000-0000-0000-0000000000d1', 'x');
select tst.aal('aal1');
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.check(tst.hint($$select public.account_delete_of('00000000-0000-0000-0000-0000000000d1')$$) = 'mfa_required', 'uzman ikinci adımsız hesabını silemez');
select tst.check(tst.hint($$delete from auth.users where id = '00000000-0000-0000-0000-0000000000d1'$$) = 'mfa_required', 'doğrudan silme yolu da kapalı');
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(tst.hint($$select public.account_delete_of('00000000-0000-0000-0000-0000000000a1')$$) = 'mfa_required', 'ebeveyn ikinci adımsız hesabını silemez');
select tst.check(exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000d1') and exists (select 1 from public.clinicians where id = '00000000-0000-0000-0000-0000000000d1')
  and exists (select 1 from public.children where id = '00000000-0000-0000-0000-00000000c001') and (select count(*) from public.clinic_links) = 2, 'reddedilince hiçbir şey silinmez');
begin;
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select public.account_delete_of('00000000-0000-0000-0000-0000000000a2');
select tst.check(not exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000a2'), 'doğrulaması olmayan hesap bugünkü gibi silinir');
rollback;
begin;
update public.feature_flags set enabled = false where key = 'account_mfa';
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(public.my_family_id() is not null, 'geri alma: bayrak kapanınca tek adım yeter');
rollback;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
select tst.aal('aal2');
select public.account_delete_of('00000000-0000-0000-0000-0000000000d1');
select tst.check(not exists (select 1 from public.account_mfa_recovery where user_id = '00000000-0000-0000-0000-0000000000d1'), 'hesap silinince kurtarma kodları silinir');
