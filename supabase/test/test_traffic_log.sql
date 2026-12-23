-- Yer sağlayıcı trafik kaydı (migrations/20261222110000_traffic_log.sql).
\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;

insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}');
insert into public.children (id, family_id, name, avatar)
  select '00000000-0000-0000-0000-00000000c001', family_id, 'Nazlı', 'kedi'
    from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';

-- IP başlığı yokken açılış kaydı yazılmaz
insert into public.user_activity (user_id, app, sessions, active_days) values ('00000000-0000-0000-0000-0000000000a1', 'parent', 1, 1);
select tst.check((select count(*) from public.traffic_log) = 0, 'IP yokken kayıt yok');

-- IP başlığıyla açılış: bir kayıt; 10 dakika içinde tekrar: yeni kayıt yok
select set_config('request.headers', '{"cf-connecting-ip":"203.0.113.7"}', false);
update public.user_activity set sessions = sessions + 1 where user_id = '00000000-0000-0000-0000-0000000000a1';
update public.user_activity set sessions = sessions + 1 where user_id = '00000000-0000-0000-0000-0000000000a1';
select tst.check((select count(*) from public.traffic_log where action = 'session' and ip = '203.0.113.7') = 1, 'açılış kaydı tek');

-- 10 dakika geçince yeniden yazılır; farklı IP hemen yazılır
update public.traffic_log set at = now() - interval '11 minutes' where action = 'session';
update public.user_activity set sessions = sessions + 1 where user_id = '00000000-0000-0000-0000-0000000000a1' and app = 'parent';
select tst.check((select count(*) from public.traffic_log where action = 'session' and app = 'parent') = 2, '10 dakika sonra yeni kayıt');
select set_config('request.headers', '{"cf-connecting-ip":"203.0.113.9"}', false);
update public.user_activity set sessions = sessions + 1 where user_id = '00000000-0000-0000-0000-0000000000a1' and app = 'parent';
select tst.check((select count(*) from public.traffic_log where action = 'session' and ip = '203.0.113.9') = 1, 'farklı IP kaydı');

-- Moyo Oyun açılışı kaydedilir
-- (user_activity_guard: çocuk satırı yalnız bağlı çocuk cihazı için yazılır)
insert into auth.users (id, is_anonymous) values ('00000000-0000-0000-0000-0000000000d1', true);
update public.children set user_id = '00000000-0000-0000-0000-0000000000d1' where id = '00000000-0000-0000-0000-00000000c001';
insert into public.user_activity (user_id, app, sessions, active_days) values ('00000000-0000-0000-0000-0000000000d1', 'child', 1, 1);
select tst.check((select count(*) from public.traffic_log where app = 'child' and action = 'session' and user_id = '00000000-0000-0000-0000-0000000000d1') = 1, 'Oyun açılışı kaydı');
select set_config('request.headers', '{"cf-connecting-ip":"203.0.113.7"}', false);

-- Moyo Mercek açılışı kaydedilmez
insert into public.user_activity (user_id, app, sessions, active_days) values ('00000000-0000-0000-0000-0000000000a1', 'clinic', 1, 1);
select tst.check((select count(*) from public.traffic_log where app = 'clinic') = 0, 'Mercek açılışı kayıt dışı');

-- Mesaj: IP, zaman, mesaj kimliği; içerik yok
insert into public.messages (id, family_id, child_id, sender, sender_id, kind, body)
  select '00000000-0000-0000-0000-0000000e0001', family_id, '00000000-0000-0000-0000-00000000c001', 'parent',
         '00000000-0000-0000-0000-0000000000a1', 'text', 'Merhaba'
    from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
select tst.check((select count(*) from public.traffic_log where action = 'message' and ref = '00000000-0000-0000-0000-0000000e0001'
                  and ip = '203.0.113.7' and app = 'parent' and kind = 'text' and bytes = 7) = 1, 'mesaj kaydı (tür ve boyut, içerik yok)');
select tst.check(not exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'traffic_log' and column_name in ('body', 'media_path')), 'içerik sütunu yok');

-- İstemci okuyamaz, yazamaz
select tst.check(not has_table_privilege('authenticated', 'public.traffic_log', 'select'), 'authenticated okuyamaz');
select tst.check(not has_table_privilege('anon', 'public.traffic_log', 'select'), 'anon okuyamaz');
select tst.check(not has_table_privilege('authenticated', 'public.traffic_log', 'insert'), 'authenticated yazamaz');
select tst.check(not has_table_privilege('authenticated', 'public.traffic_log', 'delete'), 'authenticated silemez');
select tst.check(not has_function_privilege('authenticated', 'public.traffic_log_prune()', 'execute'), 'silme işlevi istemciye kapalı');

-- 1 yılden eski silinir, yeni kalır
insert into public.traffic_log (user_id, app, action, ip, at)
  values ('00000000-0000-0000-0000-0000000000a1', 'parent', 'session', '198.51.100.1', now() - interval '1 year 1 day');
select tst.check(public.traffic_log_prune() = 1, 'eski kayıt silindi');
select tst.check((select count(*) from public.traffic_log) = 5, 'yeni kayıtlar kaldı');
