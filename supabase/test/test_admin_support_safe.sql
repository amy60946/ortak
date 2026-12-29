-- Yönetici işlemleri, destek yanıtı, davet e-postası (20261228181000_admin_support_safe.sql)
\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.as_mfa(u text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000' || u, false);
  perform set_config('request.jwt.claims', '{"aal":"aal2"}', false);
end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.fails(sql text, part text, msg text) returns void language plpgsql as $$
begin
  begin execute sql;
  exception when others then
    if position(part in sqlerrm) = 0 then raise exception 'TEST BAŞARISIZ (başka hata): % → %', msg, sqlerrm; end if;
    raise notice 'ok (beklenen hata): % → %', msg, sqlerrm;
    return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create or replace function tst.u(x text) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(x, 12, '0'))::uuid $$;
create table if not exists tst.kv (k text primary key, v text);
create or replace function tst.keep(key text, val text) returns text language sql security definer as $$
  insert into tst.kv values (key, val) on conflict (k) do update set v = excluded.v returning v $$;
create or replace function tst.v(key text) returns text language sql security definer as $$ select v from tst.kv where k = key $$;
create or replace function tst.n(q text) returns bigint language plpgsql security definer as $$ declare o bigint; begin execute 'select count(*) from ' || q into o; return o; end $$;
create or replace function tst.s(q text) returns text language plpgsql security definer as $$ declare o text; begin execute q into o; return o; end $$;
grant usage on schema tst to anon, authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u('f1'), false, 'owner@example.com', '{"nickname":"Owner"}'),
  (tst.u('f2'), false, 'destek@example.com', '{"nickname":"Destek"}'),
  (tst.u('a1'), false, 'veli@example.com', '{"nickname":"Anne"}'),
  (tst.u('c1'), false, 'uzman@example.com', '{"account":"clinician","clinic_name":"Mavi Klinik","name":"Dr. Ece"}');
insert into public.admin_users (user_id, role) values (tst.u('f1'), 'owner'), (tst.u('f2'), 'support');
insert into public.support_requests (id, ref, app, topic, email, message, channel, note) values
  (tst.u('501'), 'D-TEST01', 'parent', 'bug', 'veli@example.com', 'Yardım', 'email', 'İade bakılıyor'),
  (tst.u('502'), 'D-TEST02', 'parent', 'bug', 'baska@example.com', 'Yardım', 'email', null);

-- ---------------------------------------------------------------- 1. Aynı yanıt iki kez gitmez
set role authenticated;
select tst.as_mfa('f2');
select tst.keep('m1', public.admin_support_reply(tst.u('501'), 'Merhaba', false, tst.u('9001')) ->> 'message_id');
select tst.check(public.admin_support_reply(tst.u('501'), 'Merhaba', false, tst.u('9001')) ->> 'message_id' = tst.v('m1'), 'aynı işlem aynı iletiyi tamamlar');
select tst.check(tst.n($$public.support_messages where request_id = tst.u('501') and direction = 'out' and not auto$$) = 1, 'ikinci ileti açılmaz');
select tst.fails($$select public.admin_support_reply(tst.u('502'), 'Merhaba', false, tst.u('9001'))$$, 'işlem kimliği', 'kimlik başka talepte kullanılamaz');
reset role;
select public.support_message_sent(tst.v('m1')::uuid, false, 'timeout');
select tst.check((select status from public.support_requests where id = tst.u('501')) = 'in_progress', 'gönderilemeyen yanıt işlemde kalır');
set role authenticated;
select tst.check((public.admin_support_reply(tst.u('501'), 'Merhaba', false, tst.v('m1')::uuid) ->> 'message_id') = tst.v('m1'), 'yeniden gönder: iletinin kendi kimliği');
select tst.check(tst.s($$select send_status from public.support_messages where id = tst.v('m1')::uuid$$) = 'pending', 'yeniden bekliyor');
reset role;
select public.support_message_sent(tst.v('m1')::uuid, true, null);
set role authenticated;
select tst.check((public.admin_support_reply(tst.u('501'), 'Merhaba', false, tst.u('9001')) ->> 'already')::boolean, 'giden yanıt yeniden istenmez');
select tst.check(tst.s($$select send_status from public.support_messages where id = tst.v('m1')::uuid$$) = 'sent', 'giden kayıt değişmez');
select tst.check(public.admin_support_reply(tst.u('501'), 'Merhaba', true, tst.u('9001')) ->> 'status' = 'closed', 'gitmiş yanıt "Gönder ve kapat" ile yinelenince talep kapanır');
select tst.check(tst.s($$select status from public.support_requests where id = tst.u('501')$$) = 'closed', 'talep gerçekten kapandı');
reset role;
update public.support_requests set status = 'in_progress' where id = tst.u('501');   -- kişi yeniden yazdı
set role authenticated;
select tst.check(public.admin_support_reply(tst.u('501'), 'Merhaba', true, tst.u('9001')) ->> 'status' = 'in_progress', 'kişi yeniden yazdıysa eski yanıtın yinelenmesi talebi kapatmaz');
select tst.check(public.admin_support_reply(tst.u('501'), 'Merhaba') ->> 'message_id' <> tst.v('m1'), 'kimliksiz çağrı (eski işlev) yeni ileti açar');
-- Yanıt gitmeden kişi yeniden yazdı: eski yanıtın "Gönder ve kapat" ile yinelenmesi talebi kapatmaz, yeni iletisi görünür kalır
select tst.keep('y1', public.admin_support_reply(tst.u('502'), 'Bakıyoruz', true, tst.u('9002')) ->> 'message_id');
reset role;
update public.support_messages set created_at = now() - interval '1 hour' where id = tst.v('y1')::uuid;
insert into public.support_messages (request_id, direction, body) values (tst.u('502'), 'in', 'Bir şey daha var');
update public.support_requests set status = 'in_progress' where id = tst.u('502');
set role authenticated;
select tst.check(public.admin_support_reply(tst.u('502'), 'Bakıyoruz', true, tst.u('9002')) ->> 'status' = 'in_progress' and tst.s($$select status from public.support_requests where id = tst.u('502')$$) = 'in_progress', 'gitmemiş yanıtın yinelenmesi yeni iletiyi kapatmaz');
reset role;
select public.support_message_sent(tst.v('y1')::uuid, true, null);
update public.support_requests set status = 'answered' where id = tst.u('502');   -- başka yönetici yanıtladı
set role authenticated;
select tst.check(public.admin_support_reply(tst.u('502'), 'Bakıyoruz', true, tst.u('9002')) ->> 'status' = 'answered', 'gitmiş yanıtın yinelenmesi de kapatmaz');
-- Kararın e-postası: araya giren sıradan yanıt kararı gitmiş göstermez; veri kopyası konuşmadan yeniden gönderilemez
reset role;
insert into public.approval_decisions (id, request_id, ref, kind, decision, done, mail, attach, admin_id, decided_at) values
  (tst.u('9101'), tst.u('502'), 'D-TEST02', 'reply', 'reject', '', 'Karar metni', false, tst.u('f1'), now() - interval '1 minute'),
  (tst.u('9102'), tst.u('502'), 'D-TEST02', 'access', 'approve', '', 'Kopya ektedir', true, tst.u('f1'), now() - interval '1 minute');
insert into public.support_messages (id, request_id, direction, body, send_status, sent_at, op_id) values
  (tst.u('9201'), tst.u('502'), 'out', 'Sıradan yanıt', 'sent', now(), null), (tst.u('9202'), tst.u('502'), 'out', 'Kopya ektedir', 'failed', null, tst.u('9102'));
select tst.check(not public.approval_mailed(tst.u('9101')) and not public.approval_mailed(tst.u('9102')), 'sıradan yanıt karar e-postası sayılmaz');
insert into public.support_messages (request_id, direction, body, send_status, sent_at) values (tst.u('502'), 'out', 'Karar metni', 'sent', now());
select tst.check(public.approval_mailed(tst.u('9101')), 'eski işlevin kimliksiz gönderdiği karar metni sayılır');
set role authenticated;
select tst.fails($$select public.admin_support_reply(tst.u('502'), 'Kopya ektedir', false, tst.u('9202'))$$, 'veri kopyasıyla gider', 'kopya iletisi konuşmadan yeniden gönderilmez');
select tst.check(public.admin_support_reply(tst.u('502'), 'Kopya ektedir', false, tst.u('9102')) ->> 'message_id' = tst.u('9202')::text, 'karttan yeniden gönderilir');
reset role;
-- eşzamanlı iki denemede önce hata, sonra başarı yazılırsa ileti gitmiş sayılır
insert into public.support_messages (id, request_id, direction, author, body, send_status) values (tst.u('9100'), tst.u('501'), 'out', tst.u('f2'), 'x', 'pending');
select public.support_message_sent(tst.u('9100'), false, 'resend_409'), public.support_message_sent(tst.u('9100'), true, null), public.support_message_sent(tst.u('9100'), false, 'error');
select tst.check((select send_status = 'sent' and send_error is null from public.support_messages where id = tst.u('9100')), 'başarı hatanın üstüne yazar, tersi olmaz');

-- ---------------------------------------------------------------- 2. Yarıda kalan "alındı" yanıtı
select tst.keep('in1', public.support_inbound_email(p_from => 'yeni@example.com', p_from_name => '', p_subject => 'Soru', p_body => 'Merhaba', p_message_id => '<a1@example.com>', p_refs => null, p_attachments => '[]', p_auto => false, p_auth => 'pass')::text);
select tst.keep('in2', public.support_inbound_email(p_from => 'yeni@example.com', p_from_name => '', p_subject => 'Soru', p_body => 'Merhaba', p_message_id => '<a1@example.com>', p_refs => null, p_attachments => '[]', p_auto => false, p_auth => 'pass')::text);
select tst.check((tst.v('in2')::jsonb ->> 'duplicate')::boolean and (tst.v('in2')::jsonb ->> 'ack')::boolean and tst.v('in2')::jsonb ->> 'ack_message_id' = tst.v('in1')::jsonb ->> 'ack_message_id'
                  and not (tst.v('in2')::jsonb ->> 'notify')::boolean, 'yeniden teslimde bekleyen yanıt aynı kimlikle döner');
select public.support_message_sent((tst.v('in1')::jsonb ->> 'ack_message_id')::uuid, true, null);
select tst.check(not (public.support_inbound_email(p_from => 'yeni@example.com', p_from_name => '', p_subject => 'Soru', p_body => 'Merhaba', p_message_id => '<a1@example.com>', p_refs => null, p_attachments => '[]', p_auto => false, p_auth => 'pass') ->> 'ack')::boolean, 'giden "alındı" bir daha istenmez');

-- ---------------------------------------------------------------- 3. Ayarlar ve not
set role authenticated;
select tst.as_mfa('f1');
select public.admin_set_retention_config('{"live":false}', 'test');
select public.admin_set_retention_config('{"support_days":120}', 'test');
select tst.check(tst.s($$select value::text from public.app_config where key = 'retention'$$)::jsonb @> '{"live":false,"support_days":120}', 'saklama ayarının iki değişikliği de durur');
select tst.check(tst.s($$select before::text from public.admin_audit where action = 'config.retention' order by id desc limit 1$$)::jsonb ->> 'live' = 'false', 'günlükte gerçek önceki değer');
select tst.as_mfa('f2');
select public.admin_support_update(tst.u('501'), 'in_progress', null, 'Bakmaya başladım');
select tst.check(tst.s($$select note from public.support_requests where id = tst.u('501')$$) = 'İade bakılıyor', 'gönderilmeyen not silinmez');
select public.admin_support_update(tst.u('501'), 'in_progress', '', 'Notu sildim');
select tst.check(tst.s($$select note from public.support_requests where id = tst.u('501')$$) is null, 'boş not siler');
reset role;

-- ---------------------------------------------------------------- 4. KVKK kararı, olay numarası, ihlal notu
insert into public.kvkk_requests (id, user_id, app, kind, status) values (tst.u('601'), tst.u('a1'), 'parent', 'info', 'in_progress');
set role authenticated;
select public.admin_kvkk_request_update(tst.u('601'), 'answered', 'Yanıtlandı', 'yanıt');
select tst.fails($$select public.admin_kvkk_request_update(tst.u('601'), 'rejected', 'Reddedildi', 'ret')$$, 'değiştirilemez', 'sonuçlanmış karar öteki sonuca çevrilemez');
select public.admin_kvkk_request_update(tst.u('601'), 'answered', 'Yanıtlandı, ek', 'not düzeltme');
select tst.check(tst.s($$select answer_note from public.kvkk_requests where id = tst.u('601')$$) = 'Yanıtlandı, ek', 'aynı sonuçta not düzeltilir');
select tst.check(tst.s($$select body from public.notifications where user_id = tst.u('a1') and kind = 'kvkk_answered'$$) = 'Yanıtını e-posta adresine gönderiyoruz.', 'gitmeden "gönderdik" denmez');
reset role;
select tst.check(to_char(7::bigint, 'FM999900') = '07' and to_char(100::bigint, 'FM999900') = '100' and pg_get_functiondef('public.admin_approval_apply'::regproc) not like '%lpad(nextval%', 'olay numarası 100''den sonra kesilmez');
insert into public.breach_log (id, no, due_at, what, severity, outcome_note, admin_id) values (tst.u('701'), 'İ-2026-99', now() + interval '3 days', 'Deneme olayı', 'low', 'Dış görüş bekleniyor', tst.u('f1'));
set role authenticated;
select tst.as_mfa('f1');
select public.admin_breach_save(tst.u('701'), '{"severity":"high"}', null, null, (tst.s($$select updated_at::text from public.breach_log where id = tst.u('701')$$))::timestamptz);
select tst.check(tst.s($$select severity || ':' || outcome_note from public.breach_log where id = tst.u('701')$$) = 'high:Dış görüş bekleniyor', 'taslak kaydı sonuç notunu silmez');
reset role;

-- ---------------------------------------------------------------- 5. Destek erişimi, ölçüm, rozet
insert into public.support_access (id, family_id, request_id, request_ref, parent_id, behavior, admin_id, reason, expires_at)
select tst.u('801'), family_id, tst.u('501'), 'D-TEST01', id, false, tst.u('f1'), 'deneme', now() + interval '1 hour' from public.profiles where id = tst.u('a1');
insert into public.insight_actions (id, rule_key, title, measure, done_on, check_days, verdict, result) values
  (tst.u('901'), 'x', 'Biten', '{}', current_date - 30, 14, 'better', '{"n":1}'), (tst.u('902'), 'x', 'Bekleyen', '{}', current_date, 14, 'waiting', null);
insert into public.clinician_verifications (clinician_id, profession, status, submitted_at) values (tst.u('c1'), 'psikolog', 'approved', now());
update public.clinicians set verified_at = now(), verified_profession = 'psikolog' where id = tst.u('c1');
set role authenticated;
select public.admin_support_access_close(tst.u('801'));
select public.admin_support_access_close(tst.u('801'));
select tst.check(tst.n($$public.admin_audit where action = 'support.access_close' and target_type = 'family'$$) = 1, 'erişim kapanışı günlükte, bir kez');
select tst.fails($$select public.admin_insight_action_cancel(tst.u('901'), 'vazgeçtim')$$, 'Ölçümü bitmiş', 'biten ölçüm silinmez');
select public.admin_insight_action_cancel(tst.u('902'), 'vazgeçtim');
select tst.check(tst.n('public.insight_actions') = 1, 'bekleyen ölçüm bırakılır');
select tst.as_mfa('f2');
select public.admin_verification_suspend(tst.u('c1'), 'Belge süresi doldu', 'süre');
select tst.fails($$select public.admin_verification_suspend(tst.u('c1'), 'Belge süresi doldu', 'süre')$$, 'rozeti yok', 'ikinci askıya alma olmaz');
select tst.check(tst.n($$public.notifications where user_id = tst.u('c1') and kind = 'verification_suspended'$$) = 1, 'tek bildirim');
select tst.fails($$select public.approval_mailed(tst.u('1'))$$, 'permission denied', 'iç işlev dışarıdan çağrılmaz');
reset role;

-- ---------------------------------------------------------------- 6. Davet: başarısız deneme aynı numarayı yeniden kullanır
set role authenticated;
select tst.as_mfa('c1');
select tst.keep('code', public.clinic_create_invite('family', 'not', '', 'davetli@example.com', 'Efe', 'A') ->> 'code');
reset role;
select tst.keep('t1', public.clinic_invite_email_take(tst.v('code'), tst.u('c1'))::text);
select tst.check((tst.v('t1')::jsonb ->> 'attempt')::integer = 1, 'ilk deneme 1');
select public.clinic_invite_email_done(tst.v('code'), false);
update public.clinic_invites set email_sent_at = now() - interval '2 minutes' where code = tst.v('code');
select tst.check((public.clinic_invite_email_take(tst.v('code'), tst.u('c1')) ->> 'attempt')::integer = 1, 'sonucu belirsiz deneme aynı numarayla yinelenir (aynı anahtar)');
select public.clinic_invite_email_done(tst.v('code'), true);
update public.clinic_invites set email_sent_at = now() - interval '2 minutes' where code = tst.v('code');
select tst.check((public.clinic_invite_email_take(tst.v('code'), tst.u('c1')) ->> 'attempt')::integer = 2, 'gönderilen davetin tekrarı yeni numara alır');

-- ---------------------------------------------------------------- 7. Uzun dosya yolu çöpe girer
insert into tst.kv select 'yol', family_id::text || '/' || repeat('a', 600) || '.m4a' from public.profiles where id = tst.u('a1');
select public.media_trash_add('abc-media', tst.v('yol'), (select family_id from public.profiles where id = tst.u('a1')));
select tst.check(exists (select 1 from public.storage_trash where path = tst.v('yol')), '500 karakterden uzun yol da silinir');

select 'yönetici ve destek testleri geçti' as sonuc;
