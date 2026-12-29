-- Onay kuyruğu (supabase/migrations/20261226210000_approval_queue.sql, migrations/20261227200000_approval_queue_fixes.sql). run.sh çalıştırır.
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
-- son açılan erişim ve taleplerin kimlikleri
create or replace function tst.acc() returns uuid language sql security definer as $$ select id from public.support_access order by (expires_at > now()) desc, opened_at desc, closed_at nulls first limit 1 $$;
create or replace function tst.req(r text) returns uuid language sql security definer as $$ select id from public.support_requests where ref = r $$;
grant execute on all functions in schema tst to anon, authenticated, service_role;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(1), false, 'veli1@example.com', '{"nickname":"Veli Bir"}'), (tst.u(2), false, 'veli2@example.com', '{"nickname":"Veli İki"}'),
  (tst.u(3), false, 'veli3@example.com', '{"nickname":"Veli Üç"}'), (tst.u(90), false, 'sahip@example.com', '{"nickname":"Sahip"}'), (tst.u(91), false, 'destek@example.com', '{"nickname":"Destek"}');
insert into public.admin_users (user_id, role) values (tst.u(90), 'owner'), (tst.u(91), 'support') on conflict do nothing;
insert into public.children (id, family_id, name, avatar, birthday) values (tst.u(101), tst.fam(1), 'Ada', '🦊', '2018-05-01'), (tst.u(102), tst.fam(2), 'Efe', '🦊', '2017-05-01');
insert into public.tasks (id, family_id, title, emoji, description, skill, start_date) values
  (tst.u(201), tst.fam(1), 'Diş fırçala', '🪥', 'Sabah', 'strength', tst.d() - 10), (tst.u(202), tst.fam(2), 'Kitap oku', '📖', '', 'focus', tst.d() - 10);
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins) values
  (tst.u(201), tst.u(101), tst.fam(1), 'easy', 5), (tst.u(202), tst.u(102), tst.fam(2), 'easy', 5);
insert into public.completions (family_id, task_id, child_id, date, status, child_done_at) values (tst.fam(1), tst.u(201), tst.u(101), tst.d() - 1, 'pending', now() - interval '1 day');
insert into public.abc_events (id, family_id, child_id, occurred_at, antecedent, behavior, consequence, intensity) values
  (tst.u(301), tst.fam(1), tst.u(101), now() - interval '2 days', 'GİZLİ-önce', 'GİZLİ-davranış', 'GİZLİ-sonra', 4);
insert into public.support_requests (id, ref, app, topic, email, message, channel, last_message_at) values
  (tst.u(401), 'D-AAAAA1', 'parent', 'other', 'Veli1@example.com', 'Çocuğumun adı yanlış yazılmış', 'email', now()),
  (tst.u(402), 'D-AAAAA2', 'parent', 'other', 'yabanci@example.com', 'Ailenin adını değiştirin', 'email', now()),
  (tst.u(403), 'D-AAAAA3', 'parent', 'other', 'veli1@example.com', 'Eski talep, çok eski talep', 'form', now() - interval '100 days');

-- ------------------------------------------------ yardımcılar
create or replace function tst.item(r text) returns jsonb language sql security definer as $$
  select x from jsonb_array_elements(public.admin_approvals() -> 'items') x where x ->> 'ref' = r $$;
create or replace function tst.st(r text) returns text language sql security definer as $$ select public.approval_state(id) ->> 'state' from public.support_requests where ref = r $$;
create or replace function tst.kd(r text) returns text language sql security definer as $$ select public.approval_state(id) ->> 'kind' from public.support_requests where ref = r $$;
create or replace function tst.seen(r text) returns timestamptz language sql security definer as $$ select last_message_at from public.support_requests where ref = r $$;
-- gelen e-posta ve giden yanıtın sonucu (gerçekte Edge Function yazar)
create or replace function tst.mail_in(p_from text, p_subject text, p_body text, p_auth text, p_ago interval) returns text language plpgsql security definer as $$
declare j jsonb; begin
  j := public.support_inbound_email(p_from => p_from, p_from_name => '', p_subject => p_subject, p_body => p_body, p_message_id => gen_random_uuid()::text, p_refs => null, p_attachments => '[]', p_auto => false, p_auth => p_auth);
  update public.support_messages set created_at = now() - p_ago where id = (select m.id from public.support_messages m where m.request_id = (j ->> 'request_id')::uuid and m.direction = 'in' order by m.created_at desc limit 1);
  return j ->> 'ref';
end $$;
create or replace function tst.mail_new(r text, p_from text, p_subject text, p_body text, p_auth text, p_ago interval) returns void language plpgsql security definer as $$
declare x text := tst.mail_in(p_from, p_subject, p_body, p_auth, p_ago); begin
  update public.support_requests set ref = r, created_at = now() - p_ago, kvkk_due_at = case when topic = 'privacy' then now() - p_ago + interval '30 days' end where ref = x;
end $$;
create or replace function tst.confirm(r text, p_from text) returns void language plpgsql security definer as $$   -- soru sorulur, "evet" gelir
begin
  perform public.admin_approval_apply('support', tst.req(r), tst.kd(r), 'ask', '{}', 'bu talebi siz mi gönderdiniz?', tst.seen(r));
  perform public.admin_support_reply(tst.req(r), 'bu talebi siz mi gönderdiniz?', false);
  perform tst.sent(r, true, '2 hours'); perform tst.mail_in(p_from, '[' || r || ']', 'evet', 'pass', '1 hour');
end $$;
create or replace function tst.sent(r text, p_ok boolean, p_ago interval) returns void language plpgsql security definer as $$
declare i uuid; begin
  select m.id into i from public.support_messages m where m.request_id = tst.req(r) and m.direction = 'out' and not m.auto order by m.created_at desc limit 1;
  perform public.support_message_sent(i, p_ok, case when p_ok then null else 'http_500' end);
  if p_ok then
    update public.support_messages set created_at = now() - p_ago, sent_at = now() - p_ago where id = i;
    update public.approval_decisions set decided_at = now() - p_ago - interval '1 second' where request_id = tst.req(r) and decided_at > now() - p_ago - interval '1 second';
  end if;
end $$;
create or replace function tst.sql(q text) returns text language plpgsql security definer as $$ declare o text; begin execute q into o; return o; end $$;
create or replace function tst.ans(r text, p_answer text) returns text language plpgsql security definer as $$   -- yanıt nasıl okunur
declare j jsonb; begin
  update public.support_messages set body = p_answer where id = (select m.id from public.support_messages m where m.request_id = tst.req(r) and m.direction = 'in' order by m.created_at desc limit 1);
  j := public.approval_state(tst.req(r));
  return case when (j ->> 'denied')::boolean then 'hayır' when (j ->> 'unclear')::boolean then 'belirsiz' else 'evet' end;
end $$;
create or replace function tst.kq(n integer) returns jsonb language sql security definer as $$ select public.approval_state_kvkk(tst.u(n)) $$;
create or replace function tst.rk(n integer) returns text language sql security definer as $$ select ref from public.support_requests where kvkk_request_id = tst.u(n) $$;
create or replace function tst.br() returns jsonb language sql security definer as $$ select x from jsonb_array_elements(public.admin_approvals() -> 'items') x where x ->> 'source' = 'breach' limit 1 $$;
grant execute on all functions in schema tst to anon, authenticated, service_role;

-- ------------------------------------------------ tür tahmini
select tst.check(public.approval_guess(t, x) = k, k || ' ← ' || x) from (values
  ('privacy', 'Kızımın doğum günü yanlış yazılmış, 2018-05-11 olmalı', 'correct'),
  ('other', 'Çocuğumun adı Ada değil Eda olacak', 'correct'),
  ('other', 'Akşam rutininin adı “Diş fırçalma” diye kalmış, düzeltir misiniz', 'correct'),
  ('other', 'Akşam rutininin adı “Diş fırçalma” diye kalmış, “Diş fırçalama” olsun.', 'correct'),
  ('other', 'Hesabımı ve bütün verilerimi silmenizi istiyorum', 'delete'),
  ('other', 'Uygulamayı artık kullanmıyoruz. Hesabımın ve çocuğumun kayıtlarının silinmesini istiyorum.', 'delete'),
  ('other', 'HESABIMI SİLİN', 'delete'),
  ('other', 'Yanlışlıkla rutini sildim, kayıtlarım silinmiş', 'reply'),
  ('privacy', 'Verilerimin bir kopyasını istiyorum', 'access'),
  ('other', 'Hakkımızda tuttuğunuz bütün verilerin bir kopyasını almak istiyorum.', 'access'),
  ('privacy', 'Verilerimin işlenmesine itiraz ediyorum', 'object'),
  ('subscription', 'Abonelik ücretinin iadesini istiyorum, itiraz ediyorum', 'reply'),
  ('bug', 'Uygulama açılmıyor, giriş yapamıyorum', 'reply'),
  ('bug', 'Rutin saatini değiştiremiyorum, yanlış hesaplıyor', 'reply'),
  ('other', 'Gün içinde çok fazla bildirim geliyor, rahatsız oluyorum.', 'reply'),
  ('other', 'Başka bir ailenin çocuğunun kayıtlarını görüyorum', 'breach'),
  ('other', 'Başka bir bilgi gelmedi, ne yapmalıyım', 'reply'),
  ('other', 'Hesabıma biri girmiş', 'breach'),
  ('clinic', 'Uzmanımızın yazdığı notu düzeltmesini istiyoruz', 'clinic'),
  ('privacy', 'Hangi verilerimizi saklıyorsunuz?', 'info'),
  ('privacy', 'Merhaba bir sorum var', 'unknown')) v(t, x, k);

-- ------------------------------------------------ yetki
insert into public.support_requests (id, ref, app, topic, email, message, channel, created_at, last_message_at) values
  (tst.u(410), 'D-FORM01', 'parent', 'privacy', 'veli1@example.com', 'Kızımın doğum günü yanlış yazılmış, 2018-05-11 olmalı', 'form', now() - interval '3 days', now() - interval '3 days');
set role authenticated;
select tst.as_mfa(tst.u(91));
select tst.fails('select public.admin_approvals()', 'destek rolü kuyruğu göremez');
select tst.fails($$select public.admin_approval_apply('support', tst.u(410), 'correct', 'ask', '{}', 'x', now())$$, 'destek rolü onaylayamaz');
select tst.as_user(tst.u(90));
select tst.fails('select public.admin_approvals()', 'iki adımlı giriş olmadan açılmaz');
select tst.as_mfa(tst.u(1));
select tst.fails('select public.admin_approvals()', 'ebeveyn göremez');
select tst.fails('select * from public.approval_decisions', 'karar tablosu doğrudan okunmaz');
select tst.fails('select * from public.breach_log', 'olay tablosu doğrudan okunmaz');
select tst.fails($$select public.approval_state(tst.u(410))$$, 'iç işlev çağrılamaz');
reset role;
select tst.check((select bool_and(relrowsecurity) from pg_class where oid in ('public.approval_decisions'::regclass, 'public.breach_log'::regclass)), 'satır düzeyi güvenlik açık');

-- ------------------------------------------------ düzeltme: formdan gelir, tek soruyla doğrulanır
update public.app_config set value = value || '{"legal_ready": true, "support": true}' where key = 'panel_access';
set role authenticated;
select tst.as_mfa(tst.u(90));
select tst.check(tst.item('D-FORM01') ->> 'state' = 'ask' and tst.item('D-FORM01') ->> 'kind' = 'correct', 'form talebi kimlik sorusu bekler');
select tst.check(not (tst.item('D-FORM01') ?| array['text', 'email', 'name', 'user_id']), 'listede kişisel veri yok');
select tst.check((tst.item('D-FORM01') ->> 'due_at')::timestamptz::date = (now() + interval '27 days')::date, '30 gün ulaştığı günden sayılır');
select tst.fails_with($$select public.admin_approval_targets(tst.u(410), 'child.birthday')$$, 'doğrulanmış', 'kimlik doğrulanmadan kayıt görünmez');
select tst.fails_with($$select public.admin_approval_apply('support', tst.u(410), 'correct', 'approve', '{}', 'Merhaba', tst.seen('D-FORM01'))$$, 'kimlik', 'doğrulanmadan onaylanamaz');
select tst.fails_with($$select public.admin_approval_apply('support', tst.u(410), 'correct', 'ask', '{}', 'Merhaba, siz misiniz?', tst.seen('D-FORM01'))$$, 'siz mi gönderdiniz', 'soru cümlesi olmadan soru gitmez');
select tst.fails_with($$select public.admin_approval_apply('support', tst.u(410), 'correct', 'ask', '{}', 'bu talebi siz mi gönderdiniz?', now())$$, 'arada değişti', 'eski ekranla karar verilemez');
select tst.fails_with($$select public.admin_approval_apply('support', tst.u(410), 'delete', 'ask', '{}', 'bu talebi siz mi gönderdiniz?', tst.seen('D-FORM01'))$$, 'arada değişti', 'başka türle karar verilemez');
select tst.check(public.admin_approval_apply('support', tst.u(410), 'correct', 'ask', '{}', 'Merhaba, bu talebi siz mi gönderdiniz?', tst.seen('D-FORM01')) ->> 'mail' like 'Merhaba, bu talebi%', 'soru onaylandı');
select tst.check(tst.item('D-FORM01') ->> 'state' = 'mail', 'e-posta gitmeden iş bitmiş sayılmaz');
select tst.fails_with($$select public.admin_approval_apply('support', tst.u(410), 'correct', 'ask', '{}', 'bu talebi siz mi gönderdiniz?', tst.seen('D-FORM01'))$$, 'yalnız e-postası', 'aynı iş iki kez yapılmaz');
select public.admin_support_reply(tst.u(410), 'Merhaba, bu talebi siz mi gönderdiniz?', false);
select tst.sent('D-FORM01', false, '0');
select tst.check(tst.item('D-FORM01') ->> 'state' = 'mail', 'gönderim hatası kuyrukta kalır');
select public.admin_support_reply(tst.u(410), 'Merhaba, bu talebi siz mi gönderdiniz?', false);
select tst.sent('D-FORM01', true, '2 days');
select tst.check(tst.item('D-FORM01') is null and (public.admin_approvals() ->> 'waiting')::int = 1, 'yanıt beklerken listeden çıkar, sayılır');
-- başkasının ya da doğrulanmamış adresin yanıtı sayılmaz
select tst.mail_in('veli1@example.com', '[D-FORM01]', 'evet', 'fail', '1 day 3 hours');
select tst.check(tst.item('D-FORM01') ->> 'state' = 'ask', 'doğrulanmamış yanıt: soru yeniden gerekir');
select tst.mail_in('Veli1@example.com', '[D-FORM01]', 'Evet, ben gönderdim', 'pass', '1 day');
select tst.check(tst.item('D-FORM01') ->> 'state' = 'ready', 'kayıtlı adresten doğrulanmış yanıtla hazır');
select tst.check(public.admin_approval_detail('support', tst.u(410)) ->> 'text' like 'Kızımın doğum%' and public.admin_approval_detail('support', tst.u(410)) ->> 'answer' like 'Evet%', 'talep ve yanıt ayrı görünür');
select tst.check(public.admin_approval_targets(tst.u(410), 'child.birthday') = jsonb_build_array(jsonb_build_object('entity', 'child', 'id', tst.u(101), 'field', 'birthday', 'label', 'Ada', 'value', '2018-05-01')), 'yalnız o alan görünür');
select tst.fails_with($$select public.admin_approval_targets(tst.u(410), 'behavior')$$, 'düzeltilemez', 'başka alan istenemez');
select tst.check(tst.sql($$select count(*) from public.admin_audit where action = 'approval.targets'$$) = '1', 'kayda bakma denetime yazılır');
select tst.fails_with($$select public.admin_approval_apply('support', tst.u(410), 'correct', 'approve', jsonb_build_object('entity', 'child', 'id', tst.u(101), 'field', 'birthday', 'old', '2018-05-01', 'new', '2018-05-11'), 'Merhaba [ad]', tst.seen('D-FORM01'))$$, 'doldurulmamış', 'yer tutucu kalırsa gitmez');
select tst.fails_with($$select public.admin_approval_apply('support', tst.u(410), 'correct', 'approve', jsonb_build_object('entity', 'child', 'id', tst.u(102), 'field', 'birthday', 'old', '2017-05-01', 'new', '2018-05-11'), 'Merhaba', tst.seen('D-FORM01'))$$, '', 'başka ailenin çocuğu düzeltilemez');
select tst.fails_with($$select public.admin_approval_apply('support', tst.u(410), 'correct', 'approve', jsonb_build_object('entity', 'child', 'id', tst.u(101), 'field', 'birthday', 'old', '2018-05-02', 'new', '2018-05-11'), 'Merhaba', tst.seen('D-FORM01'))$$, '', 'değer arada değiştiyse yazılmaz');
select tst.check(tst.sql($$select birthday::text || count(*) over () from public.children where id = tst.u(101)$$) = '2018-05-011' and tst.sql('select count(*) from public.approval_decisions where decision = ''approve''') = '0', 'hatada hiçbir iz kalmaz');
select public.admin_approval_apply('support', tst.u(410), 'correct', 'approve', jsonb_build_object('entity', 'child', 'id', tst.u(101), 'field', 'birthday', 'old', '2018-05-01', 'new', '2018-05-11'), 'Merhaba, düzeltildi.', tst.seen('D-FORM01'));
select tst.check(tst.sql($$select birthday::text from public.children where id = tst.u(101)$$) = '2018-05-11', 'kayıt düzeldi');
select tst.check(tst.sql($$select count(*) from public.notifications where title = 'Kaydın düzeltildi'$$) = '0', 'işaretlenmeden uygulama bildirimi gitmez');
select tst.check(tst.sql($$select count(*) from public.support_access where closed_at is null and expires_at > now()$$) = '0', 'destek erişimi açık kalmaz');
select tst.check(tst.item('D-FORM01') ->> 'state' = 'mail' and public.admin_approval_detail('support', tst.u(410)) -> 'decision' ->> 'mail' = 'Merhaba, düzeltildi.', 'onaylanan e-posta saklı');
select public.admin_support_reply(tst.u(410), 'Merhaba, düzeltildi.', false);
select tst.sent('D-FORM01', true, '20 hours');
select tst.check(tst.item('D-FORM01') is null, 'e-posta gidince kapanır');
select tst.check((select x ->> 'done' = 'Kayıt düzeltildi' and (x ->> 'mailed')::boolean from jsonb_array_elements(public.admin_approvals() -> 'done') x where x ->> 'ref' = 'D-FORM01' and x ->> 'decision' = 'approve'), 'yapılanlarda görünür');
-- aynı konuşmaya yeni istek: yeni tur, kimlik yeniden sorulur
select tst.mail_in('veli1@example.com', '[D-FORM01]', 'Bir de çocuğumun adı Ada değil Eda olacak', 'pass', '1 hour');
select tst.check(tst.item('D-FORM01') ->> 'state' = 'ask', 'yeni istekte kimlik yeniden sorulur');
select public.admin_approval_apply('support', tst.u(410), 'correct', 'ask', '{}', 'bu talebi siz mi gönderdiniz?', tst.seen('D-FORM01'));
select public.admin_support_reply(tst.u(410), 'bu talebi siz mi gönderdiniz?', false);
select tst.sent('D-FORM01', true, '50 minutes');
select tst.mail_in('veli1@example.com', '[D-FORM01]', 'Hayır, ben göndermedim', 'pass', '40 minutes');
select tst.check((tst.item('D-FORM01') ->> 'denied')::boolean, '“ben göndermedim” yanıtı anlaşılır');
select tst.fails_with($$select public.admin_approval_apply('support', tst.u(410), 'correct', 'approve', jsonb_build_object('entity', 'child', 'id', tst.u(101), 'field', 'name', 'old', 'Ada', 'new', 'Eda'), 'Merhaba', tst.seen('D-FORM01'))$$, 'göndermediğini', 'göndermedim denen iş yapılmaz');
select public.admin_approval_apply('support', tst.u(410), 'correct', 'reject', '{}', 'Talep sizden gelmediği için işlem yapmadık.', tst.seen('D-FORM01'));
select public.admin_support_reply(tst.u(410), 'Talep sizden gelmediği için işlem yapmadık.', false);
select tst.sent('D-FORM01', true, '30 minutes');
select tst.check(tst.sql($$select name from public.children where id = tst.u(101)$$) = 'Ada' and tst.item('D-FORM01') is null, 'ret: kayıt değişmez, talep kapanır');

-- bildirim işaretlenirse gider; doğrudan destek düzeltmesi de artık kendiliğinden bildirmez
select tst.sql($$insert into public.support_requests (id, ref, app, topic, email, message, channel, created_at, last_message_at) values (tst.u(411), 'D-NOTIF1', 'parent', 'other', 'veli2@example.com', 'Çocuğumun adı Efe değil Ege olacak', 'form', now() - interval '3 days', now() - interval '3 days') returning ref$$);
select public.admin_approval_apply('support', tst.u(411), 'correct', 'ask', '{}', 'bu talebi siz mi gönderdiniz?', tst.seen('D-NOTIF1'));
select public.admin_support_reply(tst.u(411), 'bu talebi siz mi gönderdiniz?', false);
select tst.sent('D-NOTIF1', true, '2 days');
select tst.mail_in('veli2@example.com', '[D-NOTIF1]', 'evet', 'pass', '1 day');
select public.admin_approval_apply('support', tst.u(411), 'correct', 'approve', jsonb_build_object('entity', 'child', 'id', tst.u(102), 'field', 'name', 'old', 'Efe', 'new', 'Ege', 'notify', true), 'Düzeltildi.', tst.seen('D-NOTIF1'));
select tst.check(tst.sql($$select count(*) from public.notifications where title = 'Kaydın düzeltildi' and user_id = tst.u(2)$$) = '1', 'işaretlenirse bir bildirim gider');
select public.admin_support_access_open(tst.fam(2), 'D-NOTIF1', false, 'ikinci düzeltme');
select public.admin_support_edit(tst.acc(), 'child', tst.u(102), 'name', 'Ege', 'Efe', true, 'geri alındı');
select tst.check(tst.sql($$select count(*) from public.notifications where title = 'Kaydın düzeltildi'$$) = '1', 'destek kaydından düzeltme kendiliğinden bildirmez');

-- ------------------------------------------------ veri kopyası
select tst.mail_new('D-KOPYA1', 'veli3@example.com', 'Kopya', 'Hakkımızda tuttuğunuz bütün verilerin bir kopyasını almak istiyorum.', 'pass', '3 days');
select tst.check(tst.item('D-KOPYA1') ->> 'kind' = 'access' and tst.item('D-KOPYA1') ->> 'state' = 'ask', 'kopya talebi: önce kimlik');
select tst.confirm('D-KOPYA1', 'veli3@example.com');
select tst.fails_with($$select public.admin_approval_export(tst.req('D-KOPYA1'))$$, 'onaylanmış', 'onaydan önce kopya çıkmaz');
select tst.check((public.admin_approval_apply('support', tst.req('D-KOPYA1'), 'access', 'approve', '{}', 'Kopya ektedir.', tst.seen('D-KOPYA1')) ->> 'attach')::boolean, 'ek istenir');
select tst.check(jsonb_typeof(public.admin_approval_export(tst.req('D-KOPYA1'))) = 'object', 'onaydan sonra kopya hazırlanır');
select tst.sql($$update auth.users set email = 'yeni3@example.com' where id = tst.u(3) returning 1$$);
select tst.fails_with($$select public.admin_approval_export(tst.req('D-KOPYA1'))$$, 'adresi değişmiş', 'adres değiştiyse kopya çıkmaz');
select tst.sql($$update auth.users set email = 'veli3@example.com' where id = tst.u(3) returning 1$$);
-- araya giren sıradan yanıt kopyanın yerine geçmez (Astra 6.3, 28 Aralık)
select public.admin_support_reply(tst.req('D-KOPYA1'), 'Dosyanı hazırlıyoruz.', false);
select tst.sent('D-KOPYA1', true, '1 minute');
select tst.check(tst.item('D-KOPYA1') ->> 'state' = 'mail', 'sıradan yanıttan sonra kopya hâlâ bekliyor');
select public.admin_support_reply(tst.req('D-KOPYA1'), 'Kopya ektedir.', false, (public.admin_approval_export(tst.req('D-KOPYA1')) ->> '_op')::uuid);
select tst.sent('D-KOPYA1', true, '1 minute');
select tst.fails_with($$select public.admin_approval_export(tst.req('D-KOPYA1'))$$, 'gönderilmiş', 'gönderildikten sonra yeniden çıkmaz');

-- ------------------------------------------------ yanıtın okunması, ara yanıt ve sonradan yazılanlar
select tst.mail_new('D-YANIT1', 'veli3@example.com', 'Kopya', 'Verilerimin bir kopyasını istiyorum', 'pass', '3 days');
select tst.confirm('D-YANIT1', 'veli3@example.com');
select tst.check(tst.ans('D-YANIT1', x) = y, 'yanıt "' || left(replace(x, E'\n', ' '), 40) || '" → ' || y) from (values
  ('Evet', 'evet'), ('Evet, hayırlı günler', 'evet'), ('evet ben gönderdim', 'evet'), ('Onaylıyorum', 'evet'), ('Hayır', 'hayır'), ('Merhaba, bu talebi ben göndermedim', 'hayır'),
  ('Bu nedir, anlamadım', 'belirsiz'), (E'Bu nedir?\n\nMoyo Destek şunu yazdı:\n> bu talebi siz mi gönderdiniz? “evet” diye yanıtlayın', 'belirsiz'), (E'> “evet” diye yanıtlayın\nHayır', 'hayır')) v(x, y);
select tst.check(tst.ans('D-YANIT1', 'evet') = 'evet' and tst.item('D-YANIT1') ->> 'state' = 'ready', 'evet: hazır');
select tst.mail_in('veli3@example.com', '[D-YANIT1]', 'Bir de hesabımı silin', 'fail', '10 minutes');
select tst.check(public.admin_approval_detail('support', tst.req('D-YANIT1')) ->> 'later' = 'Bir de hesabımı silin' and tst.item('D-YANIT1') ->> 'kind' = 'access', 'teyitten sonra yazılan ayrı görünür, türü değiştirmez');
-- ara yanıt: süre ve talep metni korunur, kimlik yeniden sorulur
select tst.mail_new('D-ARAYA1', 'veli3@example.com', 'Kayıt', 'Çocuğumun doğum tarihini düzeltin', 'pass', '20 days');
select public.admin_support_reply(tst.req('D-ARAYA1'), 'Hangi tarih olmalı?', false);
select tst.sent('D-ARAYA1', true, '10 days');
select tst.mail_in('veli3@example.com', '[D-ARAYA1]', '2018-05-11', 'pass', '9 days');
select tst.check(tst.item('D-ARAYA1') ->> 'kind' = 'correct' and public.admin_approval_detail('support', tst.req('D-ARAYA1')) ->> 'text' like '%doğum tarihini düzeltin%2018-05-11', 'ara yanıttan sonra talep bütün görünür');
select tst.check((tst.item('D-ARAYA1') ->> 'due_at')::timestamptz::date = (now() + interval '10 days')::date, 'ara yanıt 30 günü yeniden başlatmaz');
-- tür seçimi yalnız o talep için: karar verilince sonraki talebe taşınmaz
select public.admin_approval_kind_set('support', tst.req('D-ARAYA1'), 'info');
select public.admin_approval_apply('support', tst.req('D-ARAYA1'), 'info', 'approve', '{}', 'Bilgi.', tst.seen('D-ARAYA1'));
select public.admin_support_reply(tst.req('D-ARAYA1'), 'Bilgi.', false);
select tst.sent('D-ARAYA1', true, '2 days');
select tst.sql($$update public.support_requests set approval_kind_at = now() - interval '3 days' where ref = 'D-ARAYA1' returning 1$$);
select tst.mail_in('veli3@example.com', '[D-ARAYA1]', 'Hesabımı silin', 'pass', '1 day');
select tst.check(tst.item('D-ARAYA1') ->> 'kind' = 'delete' and tst.item('D-ARAYA1') ->> 'state' = 'ask' and (tst.item('D-ARAYA1') ->> 'due_at')::timestamptz::date = (now() + interval '29 days')::date, 'karardan sonraki istek yeni taleptir');
select tst.check(public.admin_approval_detail('support', tst.req('D-ARAYA1')) ->> 'text' = 'Hesabımı silin', 'eski talebin metni karışmaz');
select tst.sql($$update public.support_requests set status = 'closed' where ref in ('D-YANIT1', 'D-ARAYA1') returning 1$$);

-- ------------------------------------------------ itiraz: ilgili ayar kapanır
select tst.mail_new('D-ITIRA1', 'veli3@example.com', 'İtiraz', 'Verilerimin işlenmesine itiraz ediyorum', 'pass', '2 days');
select tst.check(tst.item('D-ITIRA1') ->> 'kind' = 'object' and tst.item('D-ITIRA1') ->> 'state' = 'ready' and (public.admin_approval_detail('support', tst.req('D-ITIRA1')) ->> 'suggestions_on')::boolean, 'itiraz doğrulanmış adresten doğrudan hazır');
select tst.fails_with($$select public.admin_approval_apply('support', tst.req('D-ITIRA1'), 'object', 'approve', '{}', 'Kapattık.', tst.seen('D-ITIRA1'))$$, 'ayarı seç', 'ayar seçilmeden onaylanmaz');
select public.admin_approval_apply('support', tst.req('D-ITIRA1'), 'object', 'approve', '{"setting": "suggestions"}', 'Kapattık.', tst.seen('D-ITIRA1'));
select tst.check(tst.sql('select count(*) from public.support_suggestion_optouts where user_id = tst.u(3)') = '1', 'destek önerileri kapanır');
select tst.mail_new('D-ITIRA2', 'veli3@example.com', 'İtiraz', 'Verilerimin işlenmesine itiraz ediyorum', 'fail', '2 days');
select tst.check(tst.item('D-ITIRA2') ->> 'state' = 'ask', 'doğrulanmamış adresten itiraz: önce kimlik');

-- ------------------------------------------------ tür seçme ve ihlal şüphesi
select tst.mail_new('D-SORU01', 'yabanci@example.com', 'Merhaba', 'Kişisel verilerimle ilgili bir sorum var', 'pass', '1 day');
select tst.sql($$update public.support_requests set topic = 'privacy' where ref = 'D-SORU01' returning 1$$);
select tst.check(tst.item('D-SORU01') ->> 'state' = 'choose', 'tür anlaşılmazsa owner seçer');
select tst.fails_with($$select public.admin_approval_apply('support', tst.req('D-SORU01'), 'unknown', 'reject', '{}', 'Merhaba', tst.seen('D-SORU01'))$$, 'türünü seç', 'türsüz karar yok');
select tst.fails($$select public.admin_approval_kind_set('support', tst.req('D-SORU01'), 'unknown')$$, 'geçersiz tür seçilemez');
select public.admin_approval_kind_set('support', tst.req('D-SORU01'), 'breach');
select tst.check(tst.item('D-SORU01') ->> 'state' = 'ready' and abs(extract(epoch from (tst.item('D-SORU01') ->> 'due_at')::timestamptz - (now() + interval '2 days'))) < 60, 'ihlal şüphesinde 72 saat');
select tst.fails_with($$select public.admin_approval_apply('support', tst.req('D-SORU01'), 'breach', 'approve', '{}', 'İnceliyoruz.', tst.seen('D-SORU01'))$$, 'kısaca yaz', 'olay anlatılmadan kayıt açılmaz');
select public.admin_approval_apply('support', tst.req('D-SORU01'), 'breach', 'approve', '{"what": "Bir kişi başka hesabı gördüğünü yazdı"}', 'İnceliyoruz.', tst.seen('D-SORU01'));
select public.admin_support_reply(tst.req('D-SORU01'), 'İnceliyoruz.', false);
select tst.sent('D-SORU01', true, '1 minute');
select tst.check(tst.br() ->> 'ref' ~ '^İ-[0-9]{4}-01$' and tst.item('D-SORU01') is null, 'olay, kapanana kadar listede kalır');
select tst.fails_with($$select public.admin_breach_save((tst.br() ->> 'id')::uuid, '{}', 'not_needed', '', (public.admin_approval_detail('breach', (tst.br() ->> 'id')::uuid) ->> 'seen_at')::timestamptz)$$, 'gerekçesini', 'bildirim gerekmediyse gerekçe ister');
select tst.fails_with($$select public.admin_breach_save((tst.br() ->> 'id')::uuid, '{}', null, null, now() - interval '1 day')$$, 'arada değişti', 'eski ekranla olay yazılmaz');
select public.admin_breach_save((tst.br() ->> 'id')::uuid, '{"people": "3", "severity": "low", "measures": "Oturumlar kapatıldı"}', null, null, (public.admin_approval_detail('breach', (tst.br() ->> 'id')::uuid) ->> 'seen_at')::timestamptz);
select tst.check(public.admin_approval_detail('breach', (tst.br() ->> 'id')::uuid) -> 'breach' ->> 'people' = '3', 'olay ayrıntısı kaydedilir');
select public.admin_breach_save((tst.br() ->> 'id')::uuid, '{}', 'reported', 'Kurul formu gönderildi', (public.admin_approval_detail('breach', (tst.br() ->> 'id')::uuid) ->> 'seen_at')::timestamptz);
select tst.check(tst.br() is null, 'olay kapanınca listeden çıkar');

-- ------------------------------------------------ uygulama içi KVKK başvurusu
select tst.sql($$insert into public.kvkk_requests (id, user_id, email, app, channel, kind, detail, received_at) values
  (tst.u(701), tst.u(1), 'veli1@example.com', 'parent', 'app', 'access', '', now() - interval '5 days'), (tst.u(702), tst.u(1), 'veli1@example.com', 'parent', 'app', 'correct', 'Adımı düzeltin', now() - interval '5 days') returning 1$$);
select tst.check(tst.kq(701) ->> 'state' = 'ready' and tst.kq(702) ->> 'state' = 'ask', 'uygulama içi: kopya hazır, düzeltme yazılı teyit ister');
select tst.check(exists (select 1 from jsonb_array_elements(public.admin_approvals() -> 'items') x where x ->> 'source' = 'kvkk' and x ->> 'id' = tst.u(701)::text), 'uygulama içi başvuru listede');
select public.admin_approval_apply('kvkk', tst.u(701), 'access', 'approve', '{}', 'Kopya ektedir.', (tst.kq(701) ->> 'seen_at')::timestamptz);
select tst.check(tst.sql('select status from public.kvkk_requests where id = tst.u(701)') = 'answered' and tst.sql('select count(*) from public.support_requests where kvkk_request_id = tst.u(701)') = '1', 'başvuru yanıtlandı, e-posta konuşması açıldı');
select tst.check(not exists (select 1 from jsonb_array_elements(public.admin_approvals() -> 'items') x where x ->> 'source' = 'kvkk' and x ->> 'id' = tst.u(701)::text)
             and exists (select 1 from jsonb_array_elements(public.admin_approvals() -> 'items') x where x ->> 'state' = 'mail' and x ->> 'channel' = 'app'), 'ikinci kart olmaz, e-postası beklenir');
select public.admin_approval_apply('kvkk', tst.u(702), 'correct', 'ask', '{}', 'bu talebi siz mi gönderdiniz?', (tst.kq(702) ->> 'seen_at')::timestamptz);
select tst.check(tst.sql('select status from public.kvkk_requests where id = tst.u(702)') = 'in_progress', 'soru sorulunca başvuru açık kalır');
select tst.fails_with($$select public.admin_approval_apply('kvkk', tst.u(702), 'correct', 'ask', '{}', 'bu talebi siz mi gönderdiniz?', (tst.kq(702) ->> 'seen_at')::timestamptz)$$, 'konuşması açık', 'ikinci konuşma açılmaz');

-- ------------------------------------------------ düzeltmeler (27 Aralık 2026, 20261227200000_approval_queue_fixes.sql)
-- 1. elle yazılan KVKK başvurusu (e-posta, yazılı, KEP): soru gitti diye doğrulanmış sayılmaz
select tst.sql($$insert into public.kvkk_requests (id, user_id, email, app, channel, kind, detail, received_at) values
  (tst.u(711), tst.u(1), 'veli1@example.com', 'parent', 'email', 'access', 'Verilerimin kopyasını istiyorum', now() - interval '26 days') returning 1$$);
select tst.check(tst.kq(711) ->> 'state' = 'ask', 'e-postayla gelen başvuru kimlik sorusu ister');
select public.admin_approval_apply('kvkk', tst.u(711), 'access', 'ask', '{}', 'bu talebi siz mi gönderdiniz?', (tst.kq(711) ->> 'seen_at')::timestamptz);
select tst.check(tst.st(tst.rk(711)) = 'mail', 'sorunun e-postası beklenir');
select public.admin_support_reply(tst.req(tst.rk(711)), 'bu talebi siz mi gönderdiniz?', false);
select tst.sent(tst.rk(711), true, '2 hours');
select tst.check(tst.item(tst.rk(711)) ->> 'state' = 'asked' and tst.item(tst.rk(711)) ->> 'channel' = 'email', 'yanıt beklenir, listede kalır, kanalı doğru');
select tst.fails_with($$select public.admin_approval_apply('support', tst.req(tst.rk(711)), 'access', 'approve', '{}', 'Kopya ektedir.', tst.seen(tst.rk(711)))$$, 'kimlik sorusuna', 'yanıt gelmeden kopya gitmez');
select tst.mail_in('veli1@example.com', '[' || tst.rk(711) || ']', 'evet', 'fail', '90 minutes');
select tst.check(tst.st(tst.rk(711)) <> 'ready', 'doğrulanamayan gönderenin yanıtı yetmez');
select tst.mail_in('veli1@example.com', '[' || tst.rk(711) || ']', 'evet', 'pass', '1 hour');
select tst.check(tst.st(tst.rk(711)) = 'ready', 'kayıtlı adresten yanıt gelince hazır');

-- 2. yanıtsız kaldığı için reddedilen talep listeye dönmez
select tst.mail_new('D-RET001', 'veli2@example.com', 'Kopya', 'Verilerimin bir kopyasını istiyorum', 'pass', '26 days');
select public.admin_approval_apply('support', tst.req('D-RET001'), 'access', 'ask', '{}', 'bu talebi siz mi gönderdiniz?', tst.seen('D-RET001'));
select public.admin_support_reply(tst.req('D-RET001'), 'bu talebi siz mi gönderdiniz?', false);
select tst.sent('D-RET001', true, '20 days');
select tst.check(tst.item('D-RET001') ->> 'state' = 'asked', 'son 7 günde yanıtsız soru listede');
select public.admin_approval_apply('support', tst.req('D-RET001'), 'access', 'reject', '{}', 'Yerine getiremiyoruz.', tst.seen('D-RET001'));
select public.admin_support_reply(tst.req('D-RET001'), 'Yerine getiremiyoruz.', false);
select tst.sent('D-RET001', true, '1 hour');
select tst.check(tst.item('D-RET001') is null, 'reddedilen talep listeden çıkar');
select tst.fails_with($$select public.admin_approval_apply('support', tst.req('D-RET001'), 'access', 'reject', '{}', 'Yerine getiremiyoruz.', tst.seen('D-RET001'))$$, 'kapanmış', 'ikinci kez reddedilmez');
select tst.mail_in('veli2@example.com', '[D-RET001]', 'Verilerimin kopyasını yeniden istiyorum', 'pass', '10 minutes');
select tst.check(tst.item('D-RET001') ->> 'state' = 'ask', 'yeni yazılan talep yeniden listeye gelir');

-- 3. eski konuşmada sonradan gelen ihlal bildirimi: olay kaydının süresi karttakiyle aynı
select tst.mail_new('D-IHLAL9', 'veli2@example.com', 'Giriş', 'Uygulamaya giriş yapamıyorum', 'pass', '10 days');
select public.admin_support_reply(tst.req('D-IHLAL9'), 'Uygulamayı güncelleyin.', false);
select tst.sent('D-IHLAL9', true, '9 days');
select tst.mail_in('veli2@example.com', '[D-IHLAL9]', 'Başka bir ailenin çocuğunun kayıtlarını görüyorum', 'pass', '5 hours');
select tst.check(tst.item('D-IHLAL9') ->> 'kind' = 'breach' and (tst.item('D-IHLAL9') ->> 'due_at')::timestamptz between now() + interval '66 hours' and now() + interval '68 hours', 'kartta 72 saat bildirimden sayılır');
select public.admin_approval_apply('support', tst.req('D-IHLAL9'), 'breach', 'approve', '{"what": "Başka ailenin kaydı görünmüş"}', 'İnceliyoruz.', tst.seen('D-IHLAL9'));
select tst.check(tst.sql($$select (due_at between now() + interval '66 hours' and now() + interval '68 hours' and learned_at between now() - interval '6 hours' and now() - interval '4 hours')::text from public.breach_log where request_id = tst.req('D-IHLAL9')$$) = 'true', 'olay kaydının süresi bildirimden başlar');
select tst.sql($$delete from public.breach_log where request_id = tst.req('D-IHLAL9') returning 1$$);

-- 4. kimlik sorusu beklerken türü değişen talep onaylanabilir kalır
select tst.mail_new('D-TUR001', 'veli2@example.com', 'Silme', 'Hesabımın silinmesini istiyorum', 'pass', '26 days');
select public.admin_approval_apply('support', tst.req('D-TUR001'), 'delete', 'ask', '{}', 'bu talebi siz mi gönderdiniz?', tst.seen('D-TUR001'));
select public.admin_support_reply(tst.req('D-TUR001'), 'bu talebi siz mi gönderdiniz?', false);
select tst.sent('D-TUR001', true, '20 days');
select public.admin_approval_kind_set('support', tst.req('D-TUR001'), 'info');
select tst.check(tst.item('D-TUR001') ->> 'state' = 'ready', 'türü değişen talep listede kalır');
select tst.check(public.admin_approval_apply('support', tst.req('D-TUR001'), 'info', 'approve', '{}', 'Bilgi: …', tst.seen('D-TUR001')) ? 'decision_id', 'türü değişen talep onaylanır');

-- ------------------------------------------------ silme
select tst.mail_new('D-SILME1', 'veli3@example.com', 'Hesap', 'Hesabımın ve çocuğumun kayıtlarının silinmesini istiyorum.', 'pass', '25 days');
select tst.confirm('D-SILME1', 'veli3@example.com');
select tst.check((public.admin_approval_detail('support', tst.req('D-SILME1')) ->> 'only_parent')::boolean, 'tek ebeveyn olduğu görünür');
select tst.fails_with($$select public.admin_approval_apply('support', tst.req('D-SILME1'), 'delete', 'approve', '{"confirm": "sil"}', 'Silindi.', tst.seen('D-SILME1'))$$, 'SİL yaz', 'SİL yazılmadan silinmez');
select tst.check(tst.sql('select count(*) from auth.users where id = tst.u(3)') = '1', 'hesap duruyor');
select tst.check((public.admin_approval_apply('support', tst.req('D-SILME1'), 'delete', 'approve', '{"confirm": "SİL"}', 'Silindi.', tst.seen('D-SILME1')) ->> 'close')::boolean, 'silme onaylandı');
select tst.check(tst.sql('select count(*) from auth.users where id = tst.u(3)') = '0' and tst.item('D-SILME1') ->> 'state' = 'mail', 'hesap silindi, e-postası beklenir');
select tst.check(public.admin_support_reply(tst.req('D-SILME1'), 'Silindi.', true) ->> 'to' = 'veli3@example.com', 'silinen hesabın adresine sonuç gider');
select tst.sent('D-SILME1', true, '1 minute');
select tst.check(tst.item('D-SILME1') is null, 'silme kapanır');
-- yönetici hesabı bu yolla silinemez
select tst.mail_new('D-SILME2', 'destek@example.com', 'Hesap', 'Hesabımı silin', 'pass', '1 day');
select tst.confirm('D-SILME2', 'destek@example.com');
select tst.fails($$select public.admin_approval_apply('support', tst.req('D-SILME2'), 'delete', 'approve', '{"confirm": "SİL"}', 'Silindi.', tst.seen('D-SILME2'))$$, 'yönetici hesabı silinemez');

-- ------------------------------------------------ sıradan destek yanıtı ve istenmeyen
select tst.mail_new('D-GENEL1', 'yabanci@example.com', 'Bildirim', 'Gün içinde çok fazla bildirim geliyor', 'pass', '1 day');
select tst.check(tst.item('D-GENEL1') ->> 'kind' = 'reply' and tst.item('D-GENEL1') ->> 'due_at' is null and tst.item('D-GENEL1') ->> 'state' = 'ready', 'sıradan e-posta: yasal süre yok');
select public.admin_support_update(tst.req('D-GENEL1'), 'spam', null, 'istenmeyen');
select tst.check(tst.item('D-GENEL1') is null, 'istenmeyen listeye girmez');
reset role;
select tst.check((select count(*) from public.admin_audit where action like 'approval.%' and (coalesce(before::text, '') || coalesce(after::text, '') || reason) ~ 'example\.com|\mAda\M|\mEge\M|2018-05') = 0, 'denetim kaydında kişisel veri yok');

-- temizlik: kapanmış olay 5 yıl sonra silinir, açık olan kalır
update public.breach_log set closed_at = now() - interval '61 months';
insert into public.breach_log (no, what, admin_id, created_at) values ('İ-TEST', 'Açık olay', tst.u(90), now() - interval '70 months');
select public.support_access_prune();
select tst.check((select array_agg(no) from public.breach_log) = array['İ-TEST'], 'yalnız kapanmış ve 5 yılı dolmuş olay silinir');
\echo 'approval_queue: tamam'
