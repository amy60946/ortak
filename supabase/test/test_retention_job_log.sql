-- Günlük silme işleri imha kaydına yazar (migrations/20261224100000_retention_job_log.sql)
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.jobs(p_step text) returns bigint language sql as $$
  select coalesce(sum((results ->> p_step)::bigint), 0)::bigint from public.retention_runs where trigger = 'job' and results ? p_step
$$;

insert into auth.users (id, is_anonymous, email, raw_app_meta_data, raw_user_meta_data, created_at, last_sign_in_at) values
  ('00000000-0000-0000-0000-000000000001', false, 'g1@ornek.test', '{"provider":"google"}', '{"name":"Yarım"}', now() - interval '8 days', now() - interval '8 days'),
  ('00000000-0000-0000-0000-000000000002', false, 'a2@ornek.test', '{"provider":"apple"}', '{}', now() - interval '30 days', null),
  ('00000000-0000-0000-0000-000000000003', false, 'g3@ornek.test', '{"provider":"google"}', '{}', now() - interval '1 day', now() - interval '1 day');

select tst.check(public.social_signup_cleanup() = 2, 'silme davranışı aynı: iki eski yarım kayıt');
select tst.check(tst.jobs('1a_social_signup') = 2, 'silinen sayısı imha kaydında');
select tst.check((select count(*) from public.retention_runs where trigger = 'job' and not dry and ok and finished_at is not null) = 1, 'tek, bitmiş, gerçek satır');
select tst.check(public.social_signup_cleanup() = 0, 'ikinci çalışma bir şey silmez');
select tst.check((select count(*) from public.retention_runs where trigger = 'job') = 1, 'silinen yoksa satır eklenmez');
select tst.check(not exists (select 1 from public.retention_runs where results::text ~ '@|Yarım|0000-0000'), 'kayıtta kişisel veri yok');

select tst.check(public.traffic_log_prune() = 0, 'silme işi çalıştı');
select tst.check(tst.jobs('17a_traffic_log') = 0, 'trafik kaydı: eski satır yoksa yazılmaz');
insert into public.traffic_log (user_id, app, action, ip, at)
  values ('00000000-0000-0000-0000-000000000003', 'parent', 'session', '198.51.100.1', now() - interval '1 year 1 day');
select tst.check(public.traffic_log_prune() = 1, 'silme işi çalıştı');
select tst.check(tst.jobs('17a_traffic_log') = 1, 'trafik kaydı: silinen sayısı imha kaydında');
select tst.check((public.nudge_log_prune() ->> 'live')::boolean = false, 'silme işi çalıştı');
select tst.check(tst.jobs('19a_nudge_log') = 0, 'hatırlatma kaydı: kuru kipte yazılmaz');
select tst.check(pg_get_functiondef('public.traffic_log_prune()'::regprocedure) like '%17a_traffic_log%'
             and pg_get_functiondef('public.nudge_log_prune()'::regprocedure) like '%19a_nudge_log%', 'iki iş de kayda bağlı');

-- Sağlık denetimi yalnız 'cron' satırına bakar
select tst.check(not exists (select 1 from public.retention_runs where trigger = 'cron'), 'günlük iş gece imha işi gibi görünmez');
do $$ begin
  insert into public.retention_runs (trigger, dry) values ('baska', false);
  raise exception 'TEST BAŞARISIZ: bilinmeyen tetik kabul edildi';
exception when check_violation then raise notice 'ok: bilinmeyen tetik reddedilir'; end $$;
select tst.check(not has_function_privilege('anon', 'public.retention_job_log(text, bigint)', 'execute')
  and not has_function_privilege('authenticated', 'public.retention_job_log(text, bigint)', 'execute')
  and not has_function_privilege('authenticated', 'public.social_signup_cleanup()', 'execute')
  and not has_function_privilege('authenticated', 'public.traffic_log_prune()', 'execute')
  and not has_function_privilege('authenticated', 'public.nudge_log_prune()', 'execute'), 'uygulamalardan çağrılamaz');

select 'İMHA KAYDI TESTLERİ GEÇTİ' as sonuc;
