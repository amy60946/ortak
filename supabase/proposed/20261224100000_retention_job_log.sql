-- Günlük silme işleri de imha kaydına yazar (24 Aralık 2026; hukuk/42: "Her imha işlemi … imha kaydına yazılır").
-- Gece imha işi (retention_run) zaten yazıyordu; ayrı çalışan üç iş yazmıyordu:
--   social_signup_cleanup (1a: tamamlanmayan Google / Apple kaydı, 7 gün), traffic_log_prune (17a: trafik kaydı, 1 yıl),
--   nudge_log_prune (19a: hatırlatma kaydı, 12 ay; yalnız imha işi "gerçek" kipteyken siler).
-- Neyin, ne zaman silindiği DEĞİŞMEZ; yalnız silinen sayısı yazılır (kişisel veri yok). Hiç kayıt silinmeyen günde satır eklenmez.
-- Tetik değeri 'job': ops_health yalnız 'cron' satırına bakar, bu yüzden bu satırlar gece imha işinin durduğunu gizlemez.
-- Tekrar çalıştırılabilir. Önkoşul: 20261223210000_social_signup_cleanup.sql.

do $$ begin
  if to_regprocedure('public.social_signup_cleanup()') is null then
    raise exception 'Önce 20261223210000_social_signup_cleanup.sql uygulanmalı';
  end if;
end $$;

alter table public.retention_runs drop constraint if exists retention_runs_trigger_check;
alter table public.retention_runs add constraint retention_runs_trigger_check check (trigger in ('cron', 'admin', 'job'));

create or replace function public.retention_job_log(p_step text, p_rows bigint)
returns void language sql security definer set search_path = '' as $$
  insert into public.retention_runs (trigger, dry, finished_at, results, ok)
  select 'job', false, now(), jsonb_build_object(p_step, p_rows), true where p_rows > 0
$$;
revoke execute on function public.retention_job_log(text, bigint) from public, anon, authenticated;

-- Önceki tanım 20261223210000; tek fark retention_job_log satırı
create or replace function public.social_signup_cleanup()
returns int language plpgsql security definer set search_path = '' as $$
declare
  r record;
  n int := 0;
  sinir timestamptz := now() - interval '7 days';
begin
  for r in
    select u.id from auth.users u
    where public.is_social_signup(u.raw_app_meta_data)
      and not coalesce(u.is_anonymous, false)
      and greatest(u.created_at, coalesce(u.last_sign_in_at, u.created_at)) < sinir
      and not exists (select 1 from public.profiles p where p.id = u.id)
      and not exists (select 1 from public.clinicians c where c.id = u.id)
      and not exists (select 1 from public.admin_users a where a.user_id = u.id)
      and not exists (select 1 from public.legal_acceptances l where l.user_id = u.id)
    order by u.created_at
    limit 500
  loop
    -- Tamamlama işlevleri de bu satırı kilitler (social_signup_lock). Kilitliyse bugün atla; değilse kilit altında yeniden bak.
    perform 1 from auth.users u where u.id = r.id for update skip locked;
    if not found then continue; end if;
    delete from auth.users u
    where u.id = r.id
      and greatest(u.created_at, coalesce(u.last_sign_in_at, u.created_at)) < sinir
      and not exists (select 1 from public.profiles p where p.id = u.id)
      and not exists (select 1 from public.clinicians c where c.id = u.id)
      and not exists (select 1 from public.admin_users a where a.user_id = u.id)
      and not exists (select 1 from public.legal_acceptances l where l.user_id = u.id);
    if found then n := n + 1; end if;
  end loop;
  perform public.retention_job_log('1a_social_signup', n);
  return n;
end $$;
revoke execute on function public.social_signup_cleanup() from public, anon, authenticated;

-- Önceki tanım 20261222110000; tek fark retention_job_log satırı
create or replace function public.traffic_log_prune()
returns integer language plpgsql security definer set search_path = '' as $$
declare n integer;
begin
  delete from public.traffic_log where at < now() - interval '1 year';
  get diagnostics n = row_count;
  perform public.retention_job_log('17a_traffic_log', n);
  return n;
end $$;
revoke execute on function public.traffic_log_prune() from public, anon, authenticated;

-- Önceki tanım 20261120231000; tek fark retention_job_log satırı
create or replace function public.nudge_log_prune()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  cfg jsonb := coalesce((select value from public.app_config where key = 'retention'), '{}'::jsonb);
  live boolean := coalesce((cfg ->> 'live')::boolean, false);
  d integer := greatest(30, coalesce(nullif(cfg ->> 'nudge_log_days', '')::integer, 365));
  n bigint;
begin
  if live then
    delete from public.nudge_log where at < now() - make_interval(days => d);
    get diagnostics n = row_count;
    perform public.retention_job_log('19a_nudge_log', n);
  else
    select count(*) into n from public.nudge_log where at < now() - make_interval(days => d);
  end if;
  return jsonb_build_object('live', live, 'days', d, 'rows', n);
end $$;
revoke execute on function public.nudge_log_prune() from public, anon, authenticated;

select 'İMHA KAYDI HAZIR' as sonuc;
