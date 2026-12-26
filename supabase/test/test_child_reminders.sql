-- Çocuğa hatırlatma bildirimi (migrations/20261219130000_child_reminders.sql; kullanıcı kararı 19 Aralık 2026).
-- Rutin kuralı 26 Aralık 2026'da değişti (migrations/20261227120000_routine_daily_reminder.sql): rutine günde bir; ayrıntısı
-- test_routine_daily_reminder.sql'de.
-- Türkiye saati = UTC+3. 7 Kasım 2026 Cumartesi.
\set ON_ERROR_STOP on

create schema if not exists tst;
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
create table if not exists tst.kv (k text primary key, v text);
grant usage on schema tst to authenticated;
grant all on tst.kv to authenticated;
grant execute on all functions in schema tst to authenticated;

-- a1 ebeveyn, a3 başka ailenin ebeveyni, c1 çocuk cihazı
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a3', false, '{"nickname":"Komşu"}'),
  ('00000000-0000-0000-0000-0000000000c1', true, '{}');
insert into tst.kv select 'fid', family_id::text from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
insert into public.children (id, family_id, name, avatar)
  values ('00000000-0000-0000-0000-00000000c001', (select v::uuid from tst.kv where k = 'fid'), 'Nazlı', 'kedi');

-- adımlar (her gün): sabah rutini R: 08:00, 08:20, 08:45 · rutinsiz: 08:10, 18:00, 19:00 · saatsiz bir adım
insert into public.tasks (id, family_id, title, start_date, recurring, repeat_kind, requires_review, reminder,
                          routine_id, routine_title, routine_icon, routine_position)
select x.id::uuid, (select v::uuid from tst.kv where k = 'fid'), x.title, date '2026-11-01', true, 'daily', true, x.rem,
       x.rid::uuid, x.rt, x.ri, x.pos::smallint
  from (values
    ('00000000-0000-0000-0000-0000000000f1', 'Dişlerini fırçala', '08:00', '00000000-0000-0000-0000-00000000aa01', 'Güne hazır sabah', 'sun', 0),
    ('00000000-0000-0000-0000-0000000000f2', 'Yatağını topla',    '08:20', '00000000-0000-0000-0000-00000000aa01', 'Güne hazır sabah', 'sun', 1),
    ('00000000-0000-0000-0000-0000000000f3', 'Kahvaltı',          '08:45', '00000000-0000-0000-0000-00000000aa01', 'Güne hazır sabah', 'sun', 2),
    ('00000000-0000-0000-0000-0000000000f4', 'Kitap oku',         '08:10', null, null, null, null),
    ('00000000-0000-0000-0000-0000000000f5', 'Ödev',              '18:00', null, null, null, null),
    ('00000000-0000-0000-0000-0000000000f6', 'Çantanı hazırla',   '19:00', null, null, null, null),
    ('00000000-0000-0000-0000-0000000000f7', 'Su iç',             null,    null, null, null, null)
  ) as x (id, title, rem, rid, rt, ri, pos);
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins)
select t.id, '00000000-0000-0000-0000-00000000c001', t.family_id, 'easy', 5 from public.tasks t;

-- metin: gün bölümü + sayı, içerik yok
select tst.check(public.child_reminder_text('07:30', 2, '2026-11-07') = 'Hazır olunca sabah adımlarına bir göz at.', 'metin: sabah, çoğul');
select tst.check(public.child_reminder_text('18:00', 1, '2026-11-08') = 'Akşam adımın seni bekliyor.', 'metin: akşam, tekil');
select tst.check(public.child_reminder_text('12:00', 3, '2026-11-09') = 'Okti hatırlatıyor: öğle için 3 adımın var.', 'metin: öğle, sayı');

set role authenticated;
-- çocuk cihazı bağlanır, ebeveyn bildirimi açar (gece 21:00–07:00, okul saati sessiz)
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
insert into tst.kv select 'ccode', code from public.create_invite_code('child', '00000000-0000-0000-0000-00000000c001');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select public.redeem_child_code((select v from tst.kv where k = 'ccode'));
select public.register_push_token('c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1', 'child', 'ios');
select tst.fails($$select public.child_reminders_run()$$, 'çocuk gönderim işini çağıramaz');
select tst.fails($$select public.parent_set_child_reminders('00000000-0000-0000-0000-00000000c001', 3::smallint)$$, 'çocuk sınırı değiştiremez');

reset role;
update public.child_push_settings set enabled = false;   -- varsayılan açık (20261227100000); kapalı hâl
select tst.check(public.child_reminders_run('2026-11-07 05:05+00') = 0, 'kapalıyken hatırlatma gitmez');
select tst.check((select count(*) from public.child_reminder_log) = 0, 'kapalıyken kayıt da yok');

set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.parent_set_child_push('00000000-0000-0000-0000-00000000c001', true, '21:00', '07:00', true);
select tst.check((select reminder_cap from public.child_push_settings) = 2, 'varsayılan günlük sınır 2');
select tst.fails($$select public.parent_set_child_reminders('00000000-0000-0000-0000-00000000c001', 4::smallint)$$, 'sınır 3ten büyük olamaz');
select tst.fails($$select public.parent_set_child_reminders('00000000-0000-0000-0000-00000000c001', 0::smallint)$$, 'sınır 1den küçük olamaz');
select tst.fails($$select public.parent_set_child_reminders('00000000-0000-0000-0000-00000000c001', 2::smallint, current_date - 1)$$, 'geçmişe duraklatma olmaz');
select tst.as_user('00000000-0000-0000-0000-0000000000a3');
select tst.fails($$select public.parent_set_child_reminders('00000000-0000-0000-0000-00000000c001', 1::smallint)$$, 'başka aile sınırı değiştiremez');
select tst.fails($$select public.child_reminders_run()$$, 'ebeveyn gönderim işini çağıramaz');

reset role;
-- Cumartesi
select tst.check(public.child_reminders_run('2026-11-07 04:59+00') = 0, '07:59: saati gelen yok');
select tst.check(public.child_reminders_run('2026-11-07 05:05+00') = 1, '08:05: rutinin adımları tek bildirim');
select tst.check((select count(*) from public.notifications where kind = 'task_reminder') = 1, 'bir bildirim satırı');
select tst.check((select body from public.notifications where kind = 'task_reminder') = 'Hazır olunca sabah adımlarına bir göz at.',
                 'metin genel: rutin ve adım adı yok');
select tst.check((select read_at is not null and app = 'child' and push from public.notifications where kind = 'task_reminder'),
                 'satır okunmuş yazılır (oyunun haber listesine girmez), telefona gider');
select tst.check((select count(*) from public.child_reminder_log where day = '2026-11-07' and skipped is null
                   and task_id in ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000f2')) = 2,
                 'iki adım aynı bildirimle kayıtlı');
select tst.check(public.child_reminders_run('2026-11-07 05:06+00') = 0, '08:06: yeniden gönderilmez');
-- 08:10 adımı çocuk saatinden önce yaptı
insert into public.completions (task_id, child_id, family_id, date, status)
values ('00000000-0000-0000-0000-0000000000f4', '00000000-0000-0000-0000-00000000c001', (select v::uuid from tst.kv where k = 'fid'), '2026-11-07', 'pending');
select tst.check(public.child_reminders_run('2026-11-07 05:12+00') = 0, '08:12: yapılan adım için hatırlatma yok');
select tst.check(public.child_reminders_run('2026-11-07 05:22+00') = 0, '08:22: gruba giren 08:20 adımı ayrıca gitmez');

select tst.check((select skipped from public.child_reminder_log where task_id = '00000000-0000-0000-0000-0000000000f4') = 'done', 'kayıt: yapıldı');
select tst.check(public.child_reminders_run('2026-11-07 05:50+00') = 0, '08:50: aynı rutine o gün ikinci hatırlatma gitmez');
update public.child_push_settings set reminder_cap = 1;
select tst.check(public.child_reminders_run('2026-11-07 15:05+00') = 1, '18:05: rutinsiz adım, rutin hatırlatması sınıra sayılmaz');
select tst.check(public.child_reminders_run('2026-11-07 16:05+00') = 0, '19:05: rutinsiz adımların günlük sınırı (1) doldu');
select tst.check((select skipped from public.child_reminder_log where task_id = '00000000-0000-0000-0000-0000000000f6' and day = '2026-11-07') = 'cap', 'kayıt: sınır');
select tst.check((select count(*) from public.child_reminder_log where task_id = '00000000-0000-0000-0000-0000000000f7') = 0, 'saatsiz adım hiç ele alınmaz');

-- Pazartesi 08:05: okul saati sessiz
select tst.check(public.child_reminders_run('2026-11-09 05:05+00') = 0, 'Pazartesi 08:05 okul saati: gitmez');
select tst.check((select count(*) from public.child_reminder_log where day = '2026-11-09' and skipped = 'quiet') = 1, 'kayıt: sessiz saat, yalnız saati gelen adım');

-- duraklatma (bugünden yarına; test günleri bunun öncesinde → duraklatılmış sayılır)
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check((public.parent_set_child_reminders('00000000-0000-0000-0000-00000000c001', 3::smallint, current_date + 1)
                  ->> 'reminder_cap')::int = 3, 'ebeveyn sınırı 3 yapar ve duraklatır');
reset role;
select tst.check(public.child_reminders_run('2026-11-08 05:05+00') = 0, 'duraklatılmışken gitmez');
select tst.check((select count(*) from public.child_reminder_log where day = '2026-11-08') = 0, 'duraklatılmışken kayıt yok');
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.parent_set_child_reminders('00000000-0000-0000-0000-00000000c001', 3::smallint, null);
reset role;

-- seyrelme: 19:00 adımı 8–10 Kasım hatırlatıldı, yapılmadı → 11 Kasım gün aşırı + ebeveyne not
select tst.check(public.child_reminders_run('2026-11-08 16:05+00') = 1, '8 Kasım 19:05 gönderildi');
select tst.check((select count(*) from public.child_reminder_log where task_id = '00000000-0000-0000-0000-0000000000f5' and day = '2026-11-08') = 0,
                 '18:00 adımı 60 dakikayı geçti, geç gönderilmez');
select tst.check(public.child_reminders_run('2026-11-09 16:05+00') = 1, '9 Kasım gönderildi');
select tst.check(public.child_reminders_run('2026-11-10 16:05+00') = 1, '10 Kasım gönderildi');
select tst.check(public.child_reminders_run('2026-11-11 16:05+00') = 0, '11 Kasım: 3 hatırlatmaya rağmen yapılmadı, gün aşırı');
select tst.check((select skipped from public.child_reminder_log where task_id = '00000000-0000-0000-0000-0000000000f6' and day = '2026-11-11') = 'fade', 'kayıt: seyrelme');
select tst.check((select count(*) from public.notifications where kind = 'child_reminder_quiet' and app = 'parent'
                   and user_id = '00000000-0000-0000-0000-0000000000a1' and not push
                   and body like 'Nazlı, "Çantanı hazırla"%') = 1, 'ebeveyne uygulama içi not');
select tst.check(public.child_reminders_run('2026-11-12 16:05+00') = 1, '12 Kasım: gün aşırı gönderilir');
select tst.check(public.child_reminders_run('2026-11-13 16:05+00') = 0, '13 Kasım: yine atlanır');
select tst.check((select count(*) from public.notifications where kind = 'child_reminder_quiet') = 1, 'ebeveyne not bir kez');
insert into public.completions (task_id, child_id, family_id, date, status)
values ('00000000-0000-0000-0000-0000000000f6', '00000000-0000-0000-0000-00000000c001', (select v::uuid from tst.kv where k = 'fid'), '2026-11-14', 'approved');
select tst.check(public.child_reminders_run('2026-11-14 16:05+00') = 0, '14 Kasım: yapıldı, hatırlatma yok');
select tst.check(public.child_reminders_run('2026-11-15 16:05+00') = 1, '15 Kasım: yaptıktan sonra her gün hatırlatmaya döner');
-- "Tekrar dene" yapılmış sayılmaz
insert into public.completions (task_id, child_id, family_id, date, status)
values ('00000000-0000-0000-0000-0000000000f6', '00000000-0000-0000-0000-00000000c001', (select v::uuid from tst.kv where k = 'fid'), '2026-11-16', 'retry');
select tst.check(public.child_reminders_run('2026-11-16 16:05+00') = 1, '"Tekrar dene"deki adım yeniden hatırlatılır');

-- görünürlük
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check((select count(*) from public.child_reminder_log) > 0, 'ebeveyn kendi çocuğunun kaydını görür');
select tst.fails($$insert into public.child_reminder_log (child_id, family_id, task_id, day) values ('00000000-0000-0000-0000-00000000c001', public.my_family_id(), '00000000-0000-0000-0000-0000000000f7', current_date)$$, 'kayda doğrudan yazılamaz');
select tst.as_user('00000000-0000-0000-0000-0000000000a3');
select tst.check((select count(*) from public.child_reminder_log) = 0, 'başka aile kaydı göremez');
select tst.as_user('00000000-0000-0000-0000-0000000000c1');
select tst.check((select count(*) from public.child_reminder_log) = 0, 'çocuk kaydı okuyamaz');
reset role;

-- haber bildirimi hakkı ayrı: hatırlatmalar child_push_claim'i tüketmez
select tst.check(public.child_push_claim('00000000-0000-0000-0000-0000000000c1', '2026-11-16 16:10+00'), 'aynı gün haber bildirimi yine gidebilir');

-- saklama: 30 günden eski kayıt silinir
select public.child_reminders_run('2026-12-30 09:00+00');
select tst.check((select count(*) from public.child_reminder_log where day < '2026-11-30') = 0, '30 günden eski kayıt silinir');

-- kapatınca gitmez (cihaz anahtarı silinir)
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.parent_set_child_push('00000000-0000-0000-0000-00000000c001', false);
reset role;
select tst.check(public.child_reminders_run('2026-12-31 05:05+00') = 0, 'kapalıyken gitmez');
