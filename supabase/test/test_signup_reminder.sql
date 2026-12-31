-- Onaylanmamış kayıt: ertesi gün hatırlatma, bir gün sonra ikincisi, son gün geçince silme (proposed/20261226120000_signup_reminder.sql)
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.id(n int) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create or replace function tst.bugun() returns date language sql stable as $$ select (now() at time zone 'Europe/Istanbul')::date $$;
-- Şifreli kayıt, e-posta onaysız
create or replace function tst.kayit(n int, meta jsonb, gun int default 1) returns void language sql as $$
  insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, created_at, confirmation_sent_at)
  values (tst.id(n), 'k' || n || '@ornek.test', '{"provider":"email","providers":["email"]}', meta, now() - make_interval(days => gun), now() - make_interval(days => gun))
$$;
create or replace function tst.sira() returns text language sql as $$
  select coalesce(string_agg(right(user_id::text, 2), ',' order by user_id), '') from public.signup_reminder_due()
$$;
create or replace function tst.var(n int) returns boolean language sql as $$ select exists (select 1 from auth.users where id = tst.id(n)) $$;
-- Zamanı ileri al: kayıt, onay e-postası ve hatırlatma g gün geriye gider
create or replace function tst.gec(g int) returns void language sql as $$
  update auth.users set created_at = created_at - make_interval(days => g), confirmation_sent_at = confirmation_sent_at - make_interval(days => g) where email_confirmed_at is null;
  update public.signup_reminders set last_day = last_day - g, claimed_at = claimed_at - make_interval(days => g), tried_at = tried_at - make_interval(days => g), sent_at = sent_at - make_interval(days => g), first_sent_at = first_sent_at - make_interval(days => g);
$$;

-- 1) Kim girer
select tst.kayit(1, '{"name":"Ayşe"}');
select tst.kayit(2, '{"account":"clinician","name":"Dr. Ece","clinic_name":"Mavi Klinik"}');
select tst.kayit(3, '{"name":"Bugün"}', 0);
select tst.kayit(4, '{"name":"Eski"}', 30);
select tst.kayit(10, '{"name":"Onaylı"}');
update auth.users set email_confirmed_at = now() where id = tst.id(10);
select tst.kayit(11, '{"name":"Girmiş"}');
update auth.users set last_sign_in_at = now() where id = tst.id(11);
select tst.kayit(12, '{"name":"Davetli"}');
update auth.users set invited_at = now() - interval '1 day' where id = tst.id(12);
select tst.kayit(13, '{"name":"Google"}');
update auth.users set raw_app_meta_data = '{"provider":"google","providers":["google"]}' where id = tst.id(13);
select tst.kayit(14, '{"name":"Çocuklu"}');
insert into public.children (family_id, name, avatar) select family_id, 'Nazlı', 'kiz' from public.profiles where id = tst.id(14);
select tst.kayit(15, '{"name":"Ekip"}');
insert into public.admin_users (user_id, role) values (tst.id(15), 'viewer');
select tst.kayit(16, '{"name":"Az önce yeniden istemiş"}', 3);
update auth.users set confirmation_sent_at = now() - interval '1 hour' where id = tst.id(16);
insert into auth.users (id, is_anonymous, created_at) values (tst.id(17), true, now() - interval '3 days');
select tst.check(tst.sira() = '01,02,04', 'yalnız dün ya da önce açılmış, onaysız, boş şifreli kayıt: ' || tst.sira());
select tst.check((select bool_and(public.signup_shell_empty(u.id) = (u.id not in (tst.id(14), tst.id(15)))) from auth.users u where not u.is_anonymous), 'çocuklu aile ve ekip hesabı boş sayılmaz');
select tst.check(public.signup_reminder_kick() is false, 'net / anahtar yokken çağrı sessizce atlanır');

-- 2) Bir kez alınır; son gün kayıttan 7, geç kalan hatırlatmada hatırlatmadan 6 gün sonra
create temp table t1 as select * from public.signup_reminder_take();
select tst.check((select count(*) from t1) = 3 and (select count(*) from public.signup_reminder_take()) = 0 and tst.sira() = '', 'aynı kayıt ikinci kez alınmaz');
select tst.check((select app from t1 where user_id = tst.id(1)) = 'parent' and (select app from t1 where user_id = tst.id(2)) = 'clinic', 'uygulama hesabın türünden');
select tst.check((select last_day = tst.bugun() + 6 from public.signup_reminders where user_id = tst.id(1)), 'dün açılan kaydın son günü 7. gün');
select tst.check((select last_day = tst.bugun() + 6 from public.signup_reminders where user_id = tst.id(4)), 'eski kayda da hatırlatmadan sonra 6 gün tanınır');

-- Gitti / kesin gitmedi / belirsiz
select public.signup_reminder_done(notice_id, true) from t1 where user_id = tst.id(1);
select public.signup_reminder_done(notice_id, true) from t1 where user_id = tst.id(1);
select public.signup_reminder_done(notice_id, false) from t1 where user_id = tst.id(4);
select tst.check((select reminded = 1 and deleted = 0 from public.signup_cleanup_daily where day = tst.bugun() and app = 'parent'), 'gönderim bir kez sayılır');
update public.signup_reminders set tried_at = now() - interval '1 hour';
create temp table t2 as select * from public.signup_reminder_take();
select tst.check((select string_agg(right(user_id::text, 2), ',') from t2) = '02' and (select t2.notice_id = t1.notice_id from t2 join t1 using (user_id)), 'belirsiz gönderim aynı anahtarla yeniden; kesin gitmeyen ertesi güne; giden bir daha gitmez');
update public.signup_reminders set tried_at = now() - interval '21 hours' where user_id = tst.id(4);
select tst.check((select count(*) from public.signup_reminder_take() where user_id = tst.id(4)) = 1, 'kesin gitmeyen ertesi gün yeniden denenir');
select public.signup_reminder_done(notice_id, true) from t1 where user_id = tst.id(2);
select public.signup_reminder_done(notice_id, false) from t1 where user_id = tst.id(4);

-- İkinci e-posta: ertesi gün bir kez; yeni bağlantı isteyen ve onaylayan almaz
select tst.kayit(6, '{"name":"Yeni istemiş"}');
select tst.kayit(7, '{"name":"Onaylayacak"}');
create temp table t5 as select * from public.signup_reminder_take();
select public.signup_reminder_done(notice_id, true) from t5 where user_id in (tst.id(6), tst.id(7));
select tst.check(not exists (select 1 from public.signup_reminder_second()), 'ikinci e-posta aynı gün gitmez');
select tst.gec(1);
update auth.users set confirmation_sent_at = now() - interval '1 hour' where id = tst.id(6);
update auth.users set email_confirmed_at = now() where id = tst.id(7);
create temp table t4 as select * from public.signup_reminder_take();
select tst.check((select string_agg(right(user_id::text, 2), ',' order by user_id) from t4 where user_id in (tst.id(1), tst.id(2), tst.id(6), tst.id(7))) = '01,02' and (select t4.notice_id <> t1.notice_id from t4 join t1 using (user_id) where user_id = tst.id(1)), 'onay gelmezse ertesi gün ikinci e-posta, yeni anahtarla');
select tst.check((select round = 2 and sent_at is null and first_sent_at is not null and last_day = tst.bugun() + 5 from public.signup_reminders where user_id = tst.id(1)), 'ikinci tur son günü uzatmaz');
select public.signup_reminder_done(notice_id, true) from t4 where user_id = tst.id(2);
select tst.check((select reminded = 3 from public.signup_cleanup_daily where day = tst.bugun() and app = 'parent') and (select reminded = 1 from public.signup_cleanup_daily where day = tst.bugun() and app = 'clinic'), 'ikinci e-posta kişiyi yeniden saydırmaz');
select tst.gec(1);
select tst.check(not exists (select 1 from public.signup_reminder_take() where user_id = tst.id(2)), 'üçüncü e-posta gitmez');
delete from auth.users where id in (tst.id(6), tst.id(7));

-- 3) Son gün boyunca silinmez, geçince silinir (ikinci e-posta gitmemiş olsa da); hiç hatırlatması gitmeyen silinmez
select tst.gec(4);
select tst.check(public.unconfirmed_signup_cleanup() = 0 and tst.var(1), 'son gün içinde silinmez');
select tst.gec(1);
update auth.users set confirmation_sent_at = now() - interval '2 hours' where id = tst.id(2);
select set_config('tst.aile', (select family_id::text from public.profiles where id = tst.id(1)), false);
select tst.check(public.unconfirmed_signup_cleanup() = 1 and not tst.var(1), 'son gün geçince kayıt silinir');
select tst.check(not exists (select 1 from public.profiles where id = tst.id(1)) and not exists (select 1 from public.families where id = current_setting('tst.aile')::uuid)
             and not exists (select 1 from public.signup_reminders where user_id = tst.id(1)), 'profil, boş aile ve hatırlatma kaydı da gider');
select tst.check(tst.var(2), 'az önce yeni bağlantı isteyen bir gün daha bekler');
select tst.check(tst.var(4) and (select sent_at is null from public.signup_reminders where user_id = tst.id(4)), 'hatırlatması gönderilemeyen kayıt silinmez');
select tst.check(tst.var(3) and tst.var(10) and tst.var(11) and tst.var(12) and tst.var(13) and tst.var(14) and tst.var(15) and tst.var(16) and tst.var(17), 'hatırlatılmamış ve kapsam dışı hesaplar durur');
select tst.check((select deleted = 1 from public.signup_cleanup_daily where day = tst.bugun() and app = 'parent'), 'silinen günlük sayıya yazılır');
select tst.check(exists (select 1 from public.retention_runs where results ->> '1b_unconfirmed_signup' = '1'), 'silme saklama günlüğüne düşer');

-- Hatırlatmadan sonra onaylayan kalır, hatırlatma kaydı durmaz
update auth.users set email_confirmed_at = now(), confirmation_sent_at = now() - interval '3 days' where id = tst.id(2);
select tst.check(public.unconfirmed_signup_cleanup() = 0, 'onaylayan hesap silinmez');
select tst.check(tst.var(2) and not exists (select 1 from public.signup_reminders where user_id = tst.id(2)), 'onaylayan hesap durur, hatırlatma kaydı silinir');
select tst.check(exists (select 1 from public.clinicians where id = tst.id(2)), 'onaylanan uzman hesabı bozulmaz');

-- Hatırlatmadan sonra içi dolan kayıt silinmez
select tst.kayit(5, '{"name":"Dolan"}');
create temp table t3 as select * from public.signup_reminder_take();
select public.signup_reminder_done(notice_id, true) from t3 where user_id = tst.id(5);
insert into public.children (family_id, name, avatar) select family_id, 'Can', 'oglan' from public.profiles where id = tst.id(5);
select tst.gec(8);
select tst.check((select count(*) from t3 where user_id = tst.id(5)) = 1, 'yeni kayıt hatırlatmaya girer');
select public.unconfirmed_signup_cleanup();
select tst.check(tst.var(5), 'çocuğu olan kayıt silinmez');

select tst.check(not has_function_privilege('anon', f, 'execute') and not has_function_privilege('authenticated', f, 'execute'), f || ' dışarıya kapalı')
from unnest(array['public.signup_shell_empty(uuid)', 'public.signup_waiting(uuid)', 'public.signup_reminder_due()', 'public.signup_reminder_second()', 'public.signup_reminder_retry()', 'public.signup_reminder_take(integer)',
  'public.signup_reminder_done(uuid, boolean)', 'public.signup_reminder_kick()', 'public.signup_cleanup_count(text, integer, integer)', 'public.unconfirmed_signup_cleanup()']) f;
select tst.check(not has_table_privilege('authenticated', t, 'select') and not has_table_privilege('anon', t, 'select'), t || ' dışarıya kapalı')
from unnest(array['public.signup_reminders', 'public.signup_cleanup_daily']) t;
