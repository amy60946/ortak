-- =====================================================================
-- Sunucu içi işler: silinen hesabın izi, yarıda kalan e-postalar, aynı anda çalışan işler (ÖNERİ, 28 Aralık 2026). Tekrar çalıştırılabilir.
--   1) Davet eden uzmanın "davetini kabul etti" bildirimi aileye bağlanır: aile hesabını silince bildirimdeki ad da silinir.
--   2) Kabul edilmiş ama hiç kullanılmamış davette ebeveynin adı ve e-postası saklama süresi sonunda silinir (önce süresiz kalıyordu).
--   3) Ortak klinikte sayısal hedef yazmış uzman hesabını silebilir (koruma silmeyi durduruyordu); kalan beş tür kayıtta silinmiş kişiye bağ kalmaz.
--   4) İlk hatırlatması 10 gün boyunca gönderilemeyen kayıt haftada bir yeniden denenir (önce ne yazılıyor ne siliniyordu).
--   5) Yenileme bilgisi gönderilirken iş yarıda kesilirse 20 saat sonra yeniden alınır (önce o yıl hiç gitmiyordu).
--   6) Saklama işi aynı anda iki kez çalışmaz; bekleme listesi ve hedef davranış bildirimi aynı anda gelen iki işlemde eksik kalmaz.
--   7) Takvimden alınan, kimliği çok uzun etkinlikte "yok say" işareti korunur; aynı doğrulama belgesi silme sırasına iki kez girmez.
--   8) İş bitince kendiliğinden kapanan hatırlatma "açıldı" sayılmaz.
--   9) Panel: gitmiş yanıt "Gönder ve kapat" ile yinelenirse talep gerçekten kapanır (kişi yeniden yazdıysa kapanmaz) ve gerçek durum döner.
--      Huni, süre isteyen adımda geçen sayısını da verir (panel yuvarlanmış yüzdeden geri hesaplamasın).
-- Önkoşul: 20261228191000_limits_and_trash.sql. Test: test_internal_safe.sql.
-- =====================================================================

-- ---------------------------------------------------------------- 1) davet bildirimi aileye bağlı
create or replace function public.clinic_invite_claim_for(p_code text, p_family uuid, p_user uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  inv public.clinic_invites%rowtype;
  who text;
begin
  select * into inv from public.clinic_invites where code = p_code for update;
  if not found or inv.claimed_at is not null then return; end if;
  update public.clinic_invites set claimed_at = now(), claimed_family = p_family where code = inv.code;
  select coalesce(nullif(trim(name), ''), nullif(trim(nickname), ''), 'Bir ebeveyn') into who from public.profiles where id = p_user;
  perform public.notify(inv.clinician_id, 'clinic', 'invite_claimed',
    left(coalesce(who, 'Bir ebeveyn') || ' davetini kabul etti', 120),
    case when inv.label <> '' then inv.label || ' · ' else '' end || 'Çocuğunu paylaşınca danışan listende görünür.',
    jsonb_build_object('code', inv.code), p_family);   -- aileye bağlı: hesap silinince bildirim de silinir
end $function$;

update public.notifications n set family_id = i.claimed_family
  from public.clinic_invites i
 where n.app = 'clinic' and n.kind = 'invite_claimed' and n.family_id is null and i.claimed_family is not null and i.code = n.data ->> 'code';
delete from public.notifications n   -- ailesi silinmiş davetin eski bildirimi
 where n.app = 'clinic' and n.kind = 'invite_claimed' and n.family_id is null
   and not exists (select 1 from public.clinic_invites i where i.code = n.data ->> 'code' and i.claimed_family is not null);

-- ---------------------------------------------------------------- 2) ve 6) saklama işi
create or replace function public.retention_run(p_trigger text DEFAULT 'cron'::text, p_dry boolean DEFAULT NULL::boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  cfg jsonb := coalesce((select value from public.app_config where key = 'retention'), '{}'::jsonb);
  dry boolean := coalesce(p_dry, not coalesce((cfg ->> 'live')::boolean, false));
  run_id bigint;
  res jsonb := '{}'::jsonb;
  errs jsonb := '[]'::jsonb;
  n bigint;
  m bigint;
  d integer;
  cut date;
  step text;
begin
  if p_trigger not in ('cron', 'admin') then raise exception 'Geçersiz tetikleyici'; end if;
  perform pg_advisory_xact_lock(hashtextextended('retention_run', 0));   -- iki çalışma aynı kullanım satırını iki kez saymasın
  insert into public.retention_runs (trigger, dry) values (p_trigger, dry) returning id into run_id;

  -- 10 biten davetlerde ebeveyn adı ve e-postası (çocuk alanlarını clinic_invites_expire zaten boşaltır)
  step := '10_invite_parent_fields';
  begin
    d := public.retention_cfg_int(cfg, 'invite_pii_days', 30, 3);
    if dry then
      select count(*) into n from public.clinic_invites
       where (parent_name <> '' or parent_email is not null)
         and coalesce(used_at, revoked_at, declined_at, case when claimed_at is null then expires_at else claimed_at + interval '30 days' end) < now() - make_interval(days => d);
    else
      update public.clinic_invites set parent_name = '', parent_email = null
       where (parent_name <> '' or parent_email is not null)
         and coalesce(used_at, revoked_at, declined_at, case when claimed_at is null then expires_at else claimed_at + interval '30 days' end) < now() - make_interval(days => d);
      get diagnostics n = row_count;
    end if;
    res := res || jsonb_build_object(step, n);
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 16 deneme geçmişi (e-posta özeti)
  step := '16_trial_history';
  begin
    d := public.retention_cfg_int(cfg, 'trial_history_days', 730, 30);
    res := res || jsonb_build_object(step, public.retention_step(dry, 'public.trial_history',
             format('started_at < now() - interval %L', d || ' days')));
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 17 kod deneme kayıtları
  step := '17_code_attempts';
  begin
    d := least(48, public.retention_cfg_int(cfg, 'code_attempts_hours', 24, 1));
    res := res || jsonb_build_object(step, public.retention_step(dry, 'public.code_attempts',
             format('at < now() - interval %L', d || ' hours')));
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 19 uygulama içi bildirimler
  step := '19_notifications';
  begin
    d := public.retention_cfg_int(cfg, 'notifications_days', 365, 30);
    res := res || jsonb_build_object(step, public.retention_step(dry, 'public.notifications',
             format('created_at < now() - interval %L', d || ' days')));
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 20 kullanım kayıtları: kesimden eski günler önce günlük toplamlara eklenir, sonra kişi bazlı satırlar silinir
  step := '20_usage';
  begin
    d := public.retention_cfg_int(cfg, 'usage_days', 760, 400);
    cut := (now() at time zone 'Europe/Istanbul')::date - d;
    if dry then
      select (select count(*) from public.activity_days where day < cut)
           + (select count(*) from public.app_events where (occurred_at at time zone 'Europe/Istanbul')::date < cut) into n;
    else
      insert into public.usage_daily_totals (day, app, metric, users, events)
      select day, app, 'active', count(*), 0 from public.activity_days where day < cut group by day, app
      on conflict (day, app, metric) do update set users = public.usage_daily_totals.users + excluded.users;
      insert into public.usage_daily_totals (day, app, metric, users, events)
      select (occurred_at at time zone 'Europe/Istanbul')::date, app, 'event:' || event, count(distinct user_id), count(*)
        from public.app_events where (occurred_at at time zone 'Europe/Istanbul')::date < cut group by 1, 2, 3
      on conflict (day, app, metric) do update set users = public.usage_daily_totals.users + excluded.users,
                                                   events = public.usage_daily_totals.events + excluded.events;
      delete from public.activity_days where day < cut;
      get diagnostics n = row_count;
      delete from public.app_events where (occurred_at at time zone 'Europe/Istanbul')::date < cut;
      get diagnostics m = row_count;
      n := n + m;
    end if;
    res := res || jsonb_build_object(step, n);
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 21 hiçbir çocuğa bağlı olmayan, uzun süredir girişsiz anonim oyun oturumları (bağlı tablolar zincirleme silinir)
  step := '21_anon_orphans';
  begin
    d := public.retention_cfg_int(cfg, 'anon_orphan_days', 30, 7);
    res := res || jsonb_build_object(step, public.retention_step(dry, 'auth.users u',
             format('u.is_anonymous and coalesce(u.last_sign_in_at, u.created_at) < now() - interval %L
                     and not exists (select 1 from public.children c where c.user_id = u.id)
                     and not exists (select 1 from public.admin_users a where a.user_id = u.id)', d || ' days')));
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 22 denetim kaydı (tetikleyici yalnız bu kesimden eskiyi ve yalnız bu işlem içinde siler)
  step := '22_admin_audit';
  begin
    d := public.retention_cfg_int(cfg, 'audit_days', 1825, 365);
    perform set_config('ortak.audit_purge_before', (now() - make_interval(days => d))::text, true);
    res := res || jsonb_build_object(step, public.retention_step(dry, 'public.admin_audit',
             format('at < now() - interval %L', d || ' days')));
    perform set_config('ortak.audit_purge_before', '', true);
  exception when others then
    perform set_config('ortak.audit_purge_before', '', true);
    errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 24 kapanmış KVKK başvuruları
  step := '24_kvkk_requests';
  begin
    d := public.retention_cfg_int(cfg, 'kvkk_closed_days', 1095, 365);
    res := res || jsonb_build_object(step, public.retention_step(dry, 'public.kvkk_requests',
             format('status in (''answered'', ''rejected'') and coalesce(answered_at, updated_at) < now() - interval %L', d || ' days')));
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- 25 destek talepleri (20261102210000_support.sql uygulanmışsa): kapanan/yanıtlanan süre sonunda, spam 30 günde
  if to_regclass('public.support_requests') is not null then
    step := '25_support_requests';
    begin
      d := public.retention_cfg_int(cfg, 'support_days', 730, 30);
      res := res || jsonb_build_object(step, public.retention_step(dry, 'public.support_requests',
               format('(status in (''answered'', ''closed'') and updated_at < now() - interval %L)
                       or (status = ''spam'' and updated_at < now() - interval ''30 days'')', d || ' days')));
    exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
    end;
  end if;

  -- 27 imha kayıtları (en az 3 yıl; bu çalışmanın satırı hiç silinmez)
  step := '27_retention_runs';
  begin
    d := public.retention_cfg_int(cfg, 'runs_days', 1095, 1095);
    res := res || jsonb_build_object(step, public.retention_step(dry, 'public.retention_runs',
             format('started_at < now() - interval %L and id <> %s', d || ' days', run_id)));
  exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
  end;

  -- zamanlayıcının kendi çalışma geçmişi (cron.job_run_details kendiliğinden temizlenmez; Supabase önerisi: 7 gün).
  -- Yalnız iş adı/zaman/durum tutar; imha kaydı ayrı (retention_runs). pg_cron yoksa adım atlanır.
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    step := 'cron_history';
    begin
      res := res || jsonb_build_object(step, public.retention_step(dry, 'cron.job_run_details', 'end_time < now() - interval ''7 days'''));
    exception when others then errs := errs || jsonb_build_array(jsonb_build_object('step', step, 'error', sqlstate || ' ' || left(sqlerrm, 200)));
    end;
  end if;

  update public.retention_runs set finished_at = now(), results = res, errors = errs, ok = jsonb_array_length(errs) = 0
   where id = run_id;
  return jsonb_build_object('id', run_id, 'dry', dry, 'results', res, 'errors', errs);
end $function$;

-- ---------------------------------------------------------------- 3) silinen uzmana bağ kalmaz
create or replace function public.clinic_routines_check()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare x jsonb;
begin
  -- Yazan uzmanın hesabı silinince yabancı anahtar bağı boşaltır: denetime takılmadan geçer, eski değer geri yazılmaz
  if tg_op = 'UPDATE' and pg_trigger_depth() > 1 and new.created_by is null and old.created_by is not null then return new; end if;
  if tg_op = 'INSERT' then
    new.clinic_id := public.my_clinic_id();
    new.created_by := auth.uid();
  else
    new.clinic_id := old.clinic_id;
    new.created_by := old.created_by;
    new.created_at := old.created_at;
  end if;
  new.updated_at := now();
  if jsonb_typeof(new.items) <> 'array' or jsonb_array_length(new.items) not between 1 and 12 then
    raise exception 'Rutinde 1–12 adım olmalı' using errcode = '23514';
  end if;
  for x in select * from jsonb_array_elements(new.items) loop
    if jsonb_typeof(x) <> 'object'
       or exists (select 1 from jsonb_object_keys(x) k
                  where k not in ('key', 'title', 'emoji', 'skill', 'category', 'difficulty', 'coins', 'time', 'days'))
       or char_length(coalesce(x ->> 'title', '')) not between 1 and 120
       or char_length(coalesce(x ->> 'emoji', '')) > 16
       or coalesce(x ->> 'difficulty', 'easy') not in ('easy', 'medium', 'hard')
       or (x ? 'coins' and (jsonb_typeof(x -> 'coins') <> 'number' or (x ->> 'coins')::numeric not between 0 and 50))
       or (x ? 'time' and coalesce(x ->> 'time', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$')
       or (x ? 'days' and (jsonb_typeof(x -> 'days') <> 'array'
           or exists (select 1 from jsonb_array_elements_text(x -> 'days') d where d !~ '^[1-7]$')))
       or char_length(coalesce(x ->> 'key', '')) > 60 or char_length(coalesce(x ->> 'skill', '')) > 40
       or char_length(coalesce(x ->> 'category', '')) > 20 then
      raise exception 'Rutindeki adım geçersiz' using errcode = '23514';
    end if;
  end loop;
  return new;
end $function$;

create or replace function public.clinic_plan_templates_check()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare c jsonb := new.content; g jsonb; x jsonb;
begin
  -- Yazan uzmanın hesabı silinince yabancı anahtar bağı boşaltır: denetime takılmadan geçer, eski değer geri yazılmaz
  if tg_op = 'UPDATE' and pg_trigger_depth() > 1 and new.created_by is null and old.created_by is not null then return new; end if;
  if tg_op = 'INSERT' then
    new.clinic_id := public.my_clinic_id();
    new.created_by := auth.uid();
    if new.clinic_id is null then raise exception 'Uzman hesabı gerekli'; end if;
  else
    new.clinic_id := old.clinic_id;
    new.created_by := old.created_by;
  end if;
  new.updated_at := now();
  if jsonb_typeof(c) <> 'object' or octet_length(c::text) > 20000 then raise exception 'Şablon içeriği geçersiz'; end if;
  g := c -> 'goal';
  if jsonb_typeof(g) <> 'object' or coalesce(char_length(g ->> 'title'), 0) not between 1 and 120
     or coalesce(char_length(g ->> 'home_support'), 0) > 600 or coalesce(char_length(g ->> 'description'), 0) > 600
     or (g ? 'weeks' and coalesce((g ->> 'weeks')::int, 0) not between 1 and 52) then
    raise exception 'Şablonun hedefi geçersiz';
  end if;
  if jsonb_typeof(coalesce(c -> 'modules', '[]')) <> 'array' or jsonb_array_length(coalesce(c -> 'modules', '[]')) > 12 then
    raise exception 'Şablonda en çok 12 program olur';
  end if;
  for x in select * from jsonb_array_elements(coalesce(c -> 'modules', '[]')) loop
    if jsonb_typeof(x) <> 'object' or coalesce(char_length(x ->> 'title'), 0) not between 1 and 120
       or (x ? 'checklist' and (jsonb_typeof(x -> 'checklist') <> 'array' or jsonb_array_length(x -> 'checklist') > 8)) then
      raise exception 'Şablondaki program geçersiz';
    end if;
  end loop;
  if jsonb_typeof(coalesce(c -> 'routines', '[]')) <> 'array' or jsonb_array_length(coalesce(c -> 'routines', '[]')) > 6 then
    raise exception 'Şablonda en çok 6 rutin olur';
  end if;
  for x in select * from jsonb_array_elements(coalesce(c -> 'routines', '[]')) loop
    if jsonb_typeof(x) <> 'object' or coalesce(char_length(x ->> 'key'), 0) not between 1 and 60
       or coalesce(char_length(x ->> 'title'), 0) not between 1 and 60 then
      raise exception 'Şablondaki rutin geçersiz';
    end if;
  end loop;
  return new;
end $function$;

create or replace function public.clinic_behavior_phases_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  b record;
  child uuid;
  added uuid[];
begin
  -- Yazan uzmanın hesabı silinince yabancı anahtar bağı boşaltır: denetime takılmadan geçer, eski değer geri yazılmaz
  if tg_op = 'UPDATE' and pg_trigger_depth() > 1 and new.created_by is null and old.created_by is not null then return new; end if;
  if tg_op = 'UPDATE' and new.behavior_id is distinct from old.behavior_id then
    raise exception 'İşaret başka bir hedef davranışa taşınamaz' using errcode = 'check_violation', hint = 'phase_behavior_fixed';
  end if;

  -- Paylaşım ve klinik: eklemede hedef davranıştan; düzeltmede değişmez
  if tg_op = 'INSERT' then
    select t.link_id, t.clinic_id into b from public.clinic_target_behaviors t where t.id = new.behavior_id;
    if b.link_id is null then
      raise exception 'Hedef davranış bulunamadı' using errcode = 'check_violation', hint = 'behavior_not_found';
    end if;
    new.link_id := b.link_id;
    new.clinic_id := b.clinic_id;
  else
    new.link_id := old.link_id;
    new.clinic_id := old.clinic_id;
  end if;
  new.label := btrim(new.label);

  -- Gün: eklemede ya da değişince
  if (tg_op = 'INSERT' or new.starts_on is distinct from old.starts_on)
     and (new.starts_on is null or new.starts_on < public.tr_today() - 730 or new.starts_on > public.tr_today() + 30) then
    raise exception 'Başlangıç günü bugünden en çok 2 yıl önce ya da 30 gün sonra olabilir'
      using errcode = 'check_violation', hint = 'phase_date_invalid';
  end if;

  -- Bağlı adımlar: task_ids ile task_id eş tutulur
  new.task_ids := coalesce(new.task_ids, '{}');
  if tg_op = 'INSERT' then
    if cardinality(new.task_ids) = 0 and new.task_id is not null then
      new.task_ids := array[new.task_id];                                   -- eski sürüm yalnız task_id yazar
    end if;
  elsif new.task_ids is not distinct from old.task_ids and new.task_id is distinct from old.task_id then
    if new.task_id is null then
      new.task_ids := array_remove(old.task_ids, old.task_id);              -- adım silindi ya da eski sürüm bağı kaldırdı
    else
      new.task_ids := array[new.task_id];                                   -- eski sürüm başka adım seçti
    end if;
  end if;
  -- yinelenen ve boş düşer, sıra korunur
  select coalesce(array_agg(s.x order by s.o), '{}') into new.task_ids
    from (select u.x, min(u.o) as o from unnest(new.task_ids) with ordinality u(x, o) where u.x is not null group by u.x) s;
  if cardinality(new.task_ids) > 12 then
    raise exception 'Bir döneme en çok 12 adım bağlanabilir' using errcode = 'check_violation', hint = 'too_many_phase_tasks';
  end if;
  -- yeni eklenen adımlar bu çocuğa atanmış olmalı
  if tg_op = 'INSERT' then
    added := new.task_ids;
  else
    select coalesce(array_agg(x), '{}') into added from unnest(new.task_ids) x
     where x <> all (old.task_ids) and x is distinct from old.task_id;      -- zaten bağlı olan yeniden denetlenmez
  end if;
  if cardinality(added) > 0 then
    select l.child_id into child from public.clinic_links l where l.id = new.link_id;
    if exists (select 1 from unnest(added) x
                where not exists (select 1 from public.task_assignments a where a.task_id = x and a.child_id = child)) then
      raise exception 'Bu adım bu çocuğa atanmamış' using errcode = 'check_violation', hint = 'task_not_found';
    end if;
  end if;
  -- silinmiş adımlar listeden düşer (task_id yabancı anahtarı ilk adımı korur; ötekiler burada temizlenir)
  if cardinality(new.task_ids) > 0 then
    select coalesce(array_agg(u.x order by u.o), '{}') into new.task_ids
      from unnest(new.task_ids) with ordinality u(x, o) where exists (select 1 from public.tasks t where t.id = u.x);
  end if;
  new.task_id := new.task_ids[1];

  if tg_op = 'INSERT' then
    perform pg_advisory_xact_lock(hashtextextended('behavior_phases:' || new.behavior_id::text, 0));
    if (select count(*) from public.clinic_behavior_phases where behavior_id = new.behavior_id) >= 20 then
      raise exception 'Bir hedef davranışta en çok 20 işaret olabilir' using errcode = 'check_violation', hint = 'too_many_phases';
    end if;
    new.created_by := auth.uid();
    new.created_at := now();
  else
    new.created_by := old.created_by;
    new.created_at := old.created_at;
  end if;
  new.updated_at := now();
  return new;
end $function$;

create or replace function public.clinic_report_targets_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  b record;
  -- Bu işlev tabloları sahibi olarak okur: yetkisi olmayan kullanıcı, kaydın var olup olmadığını hatadan öğrenmesin
  allowed boolean;
begin
  -- Yazan uzmanın hesabı silinince yabancı anahtar bağı boşaltır: denetime takılmadan geçer, eski değer geri yazılmaz
  if tg_op = 'UPDATE' and pg_trigger_depth() > 1 and new.created_by is null and old.created_by is not null then return new; end if;
  if tg_op = 'UPDATE' and (new.behavior_id is distinct from old.behavior_id or new.routine_id is distinct from old.routine_id
                           or new.task_id is distinct from old.task_id
                           or new.link_id is distinct from old.link_id) then
    raise exception 'Sayısal hedef başka bir konuya taşınamaz' using errcode = 'check_violation', hint = 'target_topic_fixed';
  end if;
  if new.behavior_id is not null then
    select t.link_id, t.clinic_id into b from public.clinic_target_behaviors t where t.id = new.behavior_id;
    allowed := auth.uid() is null or (public.clinician_access() and public.clinic_link_mine(b.link_id) and public.clinic_link_visible(b.link_id));
    if b.link_id is null or allowed is not true then
      raise exception 'Hedef davranış bulunamadı' using errcode = 'check_violation', hint = 'behavior_not_found';
    end if;
    new.link_id := b.link_id;
    new.clinic_id := b.clinic_id;
  elsif new.routine_id is not null or new.task_id is not null then
    select l.id as link_id, l.clinic_id, l.child_id into b from public.clinic_links l where l.id = new.link_id;
    allowed := auth.uid() is null or (public.clinician_access() and public.clinic_link_mine(b.link_id) and public.clinic_link_visible(b.link_id));
    if b.link_id is null or allowed is not true then
      raise exception 'Paylaşım bulunamadı' using errcode = 'check_violation', hint = 'link_not_found';
    end if;
    new.clinic_id := b.clinic_id;
    if tg_op = 'INSERT' and new.routine_id is not null and not exists (
      select 1 from public.task_assignments a join public.tasks t on t.id = a.task_id
       where a.child_id = b.child_id and t.routine_id = new.routine_id) then
      raise exception 'Bu rutin bu çocuğa atanmamış' using errcode = 'check_violation', hint = 'routine_not_found';
    end if;
    if tg_op = 'INSERT' and new.task_id is not null and not exists (
      select 1 from public.task_assignments a where a.child_id = b.child_id and a.task_id = new.task_id) then
      raise exception 'Bu adım bu çocuğa atanmamış' using errcode = 'check_violation', hint = 'task_not_found';
    end if;
  end if;
  -- Gün yalnız yazılırken denetlenir: günü geçmiş hedefin öteki alanları düzeltilebilir
  if (tg_op = 'INSERT' or new.review_on is distinct from old.review_on)
     and (new.review_on is null or new.review_on < public.tr_today() or new.review_on > public.tr_today() + 730) then
    raise exception 'Bakılacak gün bugün ya da sonrası olmalı (en çok 2 yıl)' using errcode = 'check_violation', hint = 'target_date_invalid';
  end if;
  if tg_op = 'INSERT' then
    new.created_by := auth.uid();
    new.created_at := now();
  else
    new.created_by := old.created_by;
    new.created_at := old.created_at;
  end if;
  new.updated_at := now();
  return new;
end $function$;

create or replace function public.clinic_target_behaviors_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
begin
  -- Yazan uzmanın hesabı silinince yabancı anahtar bağı boşaltır: denetime takılmadan geçer, eski değer geri yazılmaz
  if tg_op = 'UPDATE' and pg_trigger_depth() > 1 and new.created_by is null and old.created_by is not null then return new; end if;
  if (select clinic_id from public.clinic_links where id = new.link_id) is distinct from new.clinic_id then
    raise exception 'Hedef davranış bu kliniğin paylaşımına ait değil' using errcode = 'check_violation';
  end if;
  if exists (select 1 from jsonb_array_elements(new.strategies) e
             where jsonb_typeof(e) <> 'string' or char_length(trim(e #>> '{}')) = 0 or char_length(e #>> '{}') > 200) then
    raise exception 'Strateji 1–200 karakterlik metin olmalı' using errcode = 'check_violation';
  end if;
  new.title := trim(new.title);
  if tg_op = 'INSERT' then
    new.created_by := auth.uid();
  else
    if new.link_id is distinct from old.link_id or new.clinic_id is distinct from old.clinic_id then
      raise exception 'Hedef davranış başka bir danışana taşınamaz' using errcode = 'check_violation';
    end if;
    new.created_by := old.created_by;
  end if;
  new.updated_at := now();
  return new;
end $function$;

-- Önceki silmelerden kalan bağlar boşaltılır (yalnız artık var olmayan kişiyi gösterenler)
do $$
declare r record; v_var boolean;
begin
  for r in select c.conrelid::regclass as t, c.confrelid::regclass as hedef, k.attname as anahtar
             from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
             join pg_attribute k on k.attrelid = c.confrelid and k.attnum = c.confkey[1]
            where c.contype = 'f' and a.attname = 'created_by' and cardinality(c.conkey) = 1
              and c.conrelid in ('public.clinic_routines'::regclass, 'public.clinic_plan_templates'::regclass, 'public.clinic_behavior_phases'::regclass,
                                 'public.clinic_report_targets'::regclass, 'public.clinic_target_behaviors'::regclass)
  loop
    execute format('select exists (select 1 from %s x where x.created_by is not null and not exists (select 1 from %s h where h.%I = x.created_by))',
                   r.t, r.hedef, r.anahtar) into v_var;
    if v_var then
      execute format('alter table %s disable trigger user', r.t);
      execute format('update %s x set created_by = null where x.created_by is not null and not exists (select 1 from %s h where h.%I = x.created_by)',
                     r.t, r.hedef, r.anahtar);
      execute format('alter table %s enable trigger user', r.t);
    end if;
  end loop;
end $$;

-- ---------------------------------------------------------------- 4) gönderilemeyen ilk hatırlatma
create or replace function public.signup_reminder_retry()
 RETURNS TABLE(user_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 set search_path = ''
AS $function$
  select r.user_id from public.signup_reminders r
   where r.sent_at is null and (r.claimed_at > now() - interval '10 days' or r.round = 1)
     and (r.round = 1 or r.last_day >= (now() at time zone 'Europe/Istanbul')::date)
     and r.tried_at < now() - case when r.claimed_at <= now() - interval '10 days' then interval '7 days'   -- 10 günde gitmediyse haftada bir
                                   when r.failed then interval '20 hours' else interval '50 minutes' end
     and public.signup_waiting(r.user_id)
$function$;

-- ---------------------------------------------------------------- 5) yarıda kalan yenileme bilgisi
create or replace function public.renewal_notice_due(p_sandbox boolean DEFAULT false)
 RETURNS SETOF billing_subscriptions
 LANGUAGE sql
 STABLE SECURITY DEFINER
 set search_path = ''
AS $function$
  select s.*
    from public.billing_subscriptions s
    join public.billing_plans p on p.id = s.plan_id
    left join public.billing_plans n on n.id = s.next_plan_id
   where s.source = 'revenuecat' and s.status = 'active' and s.auto_renew
     and p.period = 'yearly' and coalesce(n.period, 'yearly') = 'yearly'
     and s.period_end <= now() + interval '30 days'
     and case when s.environment = 'SANDBOX' then p_sandbox and s.period_end > now()
              else s.period_end > now() + interval '2 days' end
     and not exists (select 1 from public.renewal_notices r
                      where r.subscription_id = s.id
                        and r.claimed_at >= now() - case when r.sent_at is null then interval '20 hours' else interval '180 days' end)
$function$;

create or replace function public.renewal_notice_take(p_limit integer DEFAULT 50, p_sandbox boolean DEFAULT false)
 RETURNS TABLE(subscription_id uuid, notice_id uuid, retry boolean, user_id text, product_id text, amount numeric, currency text, plan_changed boolean)
 LANGUAGE sql
 SECURITY DEFINER
 set search_path = ''
AS $function$
  with fresh as (
    insert into public.renewal_notices as r (subscription_id, period_end)
    select d.id, d.period_end from public.renewal_notice_due(p_sandbox) d order by d.period_end
     limit least(greatest(p_limit, 1), 200)
    on conflict (subscription_id) do update
       set notice_id = case when r.sent_at is null and r.period_end = excluded.period_end then r.notice_id else gen_random_uuid() end,   -- aynı dönemin yarıda kalan e-postası aynı kimlikle: ikinci kopya çıkmaz
           period_end = excluded.period_end, claimed_at = now(), tried_at = now(), sent_at = null
     where r.claimed_at < now() - case when r.sent_at is null then interval '20 hours' else interval '180 days' end   -- yarıda kalan gönderim yeniden alınır
    returning r.subscription_id, r.notice_id
  ), again as (
    update public.renewal_notices r set tried_at = now()
     where r.sent_at is null and r.tried_at < now() - interval '50 minutes' and r.claimed_at > now() - interval '20 hours'
    returning r.subscription_id, r.notice_id
  ), picked as (
    select f.subscription_id, f.notice_id, false as retry from fresh f
    union all
    select a.subscription_id, a.notice_id, true from again a
  )
  select k.subscription_id, k.notice_id, k.retry, split_part(s.external_id, ':', 1), substr(s.external_id, 38),
         s.paid_amount, s.paid_currency, s.next_plan_id is not null
    from picked k join public.billing_subscriptions s on s.id = k.subscription_id
$function$;

-- ---------------------------------------------------------------- 6) aynı anda gelen işlemler
create or replace function public.clinic_sessions_waitlist_sync()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare w uuid := old.waitlist_id;
begin
  if tg_op = 'UPDATE' and new.status = 'planned' then
    -- Öneri alındı: aynı kaydın öteki açık önerileri kapanır
    update public.clinic_waitlist set status = 'booked', updated_at = now() where id = w and status = 'offered';
    update public.clinic_sessions set status = 'cancelled', status_at = now(), cancel_reason = 'Aile başka saati aldı', offer_expires_at = null, updated_at = now()
     where waitlist_id = w and status = 'offered' and id <> new.id;
  else
    -- Öneri geri çevrildi, iptal edildi ya da silindi: başka açık öneri yoksa aile listeye döner
    perform 1 from public.clinic_waitlist where id = w for update;   -- son iki öneri aynı anda kapanırsa ikincisi birinciyi görsün
    update public.clinic_waitlist set status = 'waiting', updated_at = now()
     where id = w and status = 'offered'
       and not exists (select 1 from public.clinic_sessions x where x.waitlist_id = w and x.status = 'offered' and x.offer_expires_at > now()
                                                                and x.id <> old.id);
  end if;
  return null;
end
$function$;

create or replace function public.clinic_target_behaviors_notify_family()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare l record; p record; n record; v_child text; v_ids jsonb; v_count integer;
begin
  -- işareti yalnız sunucu yazar: uzman sıfırlayıp aileye yeniden bildirim gönderemez, doldurup bildirimi bastıramaz
  if tg_op = 'INSERT' then new.family_notified_at := null; else new.family_notified_at := old.family_notified_at; end if;
  if new.family_notified_at is not null or new.archived or not new.parent_logging then return new; end if;
  select k.id, k.status, k.family_id, k.child_id into l from public.clinic_links k where k.id = new.link_id;
  if l.id is null or l.status <> 'active' then return new; end if;
  v_child := public.child_name(l.child_id);
  perform pg_advisory_xact_lock(hashtextextended('target_behavior:' || new.link_id::text, 0));   -- aynı anda eklenen iki davranış tek bildirimde toplansın
  for p in select id from public.profiles where family_id = l.family_id loop
    select x.id, x.data into n from public.notifications x
     where x.user_id = p.id and x.app = 'parent' and x.kind = 'target_behavior_added' and x.read_at is null
       and x.created_at > now() - interval '10 minutes' and x.data ->> 'link_id' = new.link_id::text
     order by x.id desc limit 1 for update;
    if n.id is not null then
      v_ids := coalesce(n.data -> 'behavior_ids', '[]'::jsonb) || to_jsonb(new.id);
      v_count := jsonb_array_length(v_ids);
      update public.notifications
         set title = left(format('Uzmanın %s için %s hedef davranış ekledi', v_child, v_count), 120),
             data = n.data || jsonb_build_object('behavior_ids', v_ids, 'count', v_count)
       where id = n.id;
    else
      perform public.notify(p.id, 'parent', 'target_behavior_added',
        format('Uzmanın %s için bir hedef davranış ekledi', v_child), 'Olay olduğunda Moyo''dan bildirebilirsin.',
        jsonb_build_object('behavior_id', new.id, 'behavior_ids', jsonb_build_array(new.id), 'link_id', new.link_id, 'count', 1),
        l.family_id, l.child_id);
    end if;
  end loop;
  new.family_notified_at := now();
  return new;
end $function$;

-- ---------------------------------------------------------------- 7) takvim kimliği ve belge silme sırası
create or replace function public.calendar_import_store(p_source uuid, p_events jsonb, p_from timestamp with time zone, p_to timestamp with time zone, p_error text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare src public.clinic_calendar_sources; v_n int := 0;
begin
  select * into src from public.clinic_calendar_sources where id = p_source;
  if src.id is null then return 0; end if;
  if p_error is not null then
    update public.clinic_calendar_sources set last_error = left(p_error, 200), last_synced_at = now() where id = p_source;
    return 0;
  end if;
  delete from public.clinic_external_events e
   where e.source_id = p_source and e.starts_at >= p_from and e.starts_at < p_to and e.session_id is null
     and not exists (select 1 from jsonb_array_elements(p_events) x
                     where left(x ->> 'uid', 300) = e.uid and (x ->> 'start')::timestamptz = e.starts_at);
  insert into public.clinic_external_events (source_id, clinician_id, clinic_id, uid, starts_at, ends_at, summary, synced_at)
  select p_source, src.clinician_id, src.clinic_id, left(x ->> 'uid', 300), (x ->> 'start')::timestamptz,
         greatest((x ->> 'end')::timestamptz, (x ->> 'start')::timestamptz), left(x ->> 'summary', 200), now()
  from jsonb_array_elements(p_events) x
  where x ->> 'uid' is not null and (x ->> 'start') is not null
  limit 1000
  on conflict (source_id, uid, starts_at) do update set ends_at = excluded.ends_at, summary = excluded.summary, synced_at = now();
  get diagnostics v_n = row_count;
  update public.clinic_calendar_sources set last_synced_at = now(), last_error = null where id = p_source;
  return v_n;
end $function$;

create or replace function public.clinician_verifications_trash()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
begin
  if tg_op = 'DELETE' then
    if old.status = 'pending' or old.file_path is not null then
      insert into public.storage_trash (bucket, path)
      select 'verify', y.yol from (select coalesce(old.file_path, old.clinician_id::text || '/' || old.id::text || '.pdf') as yol) y
       where not exists (select 1 from public.storage_trash s where s.bucket = 'verify' and s.path = y.yol);   -- onayda sıraya girmiş olabilir
    end if;
    return old;
  end if;
  if old.status = 'pending' and new.status <> 'pending' then
    insert into public.storage_trash (bucket, path)
    values ('verify', coalesce(old.file_path, old.clinician_id::text || '/' || old.id::text || '.pdf'));
    if new.status in ('auto_rejected', 'withdrawn') then new.file_path := null; end if;
  end if;
  return new;
end $function$;

-- ---------------------------------------------------------------- 8) kendiliğinden kapanan hatırlatma
create or replace function public.notifications_nudge_read()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
begin
  -- İş bitince bildirimi kendiliğinden kapatan tetikleyici (notifications_auto_read) açma sayılmaz
  if new.kind = 'nudge' and old.read_at is null and new.read_at is not null and pg_trigger_depth() = 1 then
    update public.nudge_log set opened_at = new.read_at where notification_id = new.id and opened_at is null;
  end if;
  return null;
end $function$;

-- ---------------------------------------------------------------- 9) panel
create or replace function public.admin_support_reply(p_id uuid, p_body text, p_close boolean DEFAULT false, p_op uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  me uuid := public.admin_require(array['support']);
  b text := public.support_clean_body(p_body, 20001);
  r public.support_requests%rowtype;
  st text := case when coalesce(p_close, false) then 'closed' else 'answered' end;
  mid uuid;
  old public.support_messages%rowtype;
  wrote boolean := false;
begin
  if b = '' then raise exception 'Yanıt boş olamaz'; end if;
  if char_length(b) > 20000 then raise exception 'Yanıt en çok 20 000 karakter'; end if;
  select * into r from public.support_requests where id = p_id for update;
  if not found then raise exception 'Talep bulunamadı'; end if;
  if r.status = 'spam' then raise exception 'İstenmeyen olarak işaretli talebe yanıt gönderilmez; önce durumunu değiştir'; end if;
  -- "Yeniden gönder" iletinin kendi kimliğini yollar
  if p_op is not null then select * into old from public.support_messages where op_id = p_op or id = p_op limit 1; end if;
  if old.id is not null then   -- aynı işlemin yeniden denenmesi
    if old.request_id <> r.id or old.direction <> 'out' or old.auto then raise exception 'Geçersiz işlem kimliği'; end if;
    -- Konuşmadaki "Yeniden gönder" yalnız metni yollar: veri kopyası eksik gider ve gönderilmiş sayılırdı
    if old.op_id is distinct from p_op and exists (select 1 from public.approval_decisions d where d.id = old.op_id and d.attach) then
      raise exception 'Bu ileti veri kopyasıyla gider; "Onay bekleyenler" sayfasındaki karttan yeniden gönder'; end if;
    -- Kişi o iletiden sonra yazdıysa yeniden deneme talebin durumunu değiştirmez: yeni iletisi açık kalır
    wrote := exists (select 1 from public.support_messages m where m.request_id = r.id and m.direction = 'in' and m.created_at > old.created_at);
    if old.send_status = 'sent' then
      if coalesce(p_close, false) and r.status = 'answered' and not wrote then   -- yanıt gitmiş, kişi o günden beri yazmamış: kapatma isteği yerine gelir
        update public.support_requests set status = 'closed', handled_by = me, updated_at = now() where id = r.id;
        perform public.admin_log(me, 'support.reply', 'system', 'support:' || r.ref, 'Yanıt gitmişti, talep kapatıldı', jsonb_build_object('status', r.status), jsonb_build_object('status', 'closed'));
        r.status := 'closed';
      end if;
      return jsonb_build_object('message_id', old.id, 'to', r.email, 'subject', public.support_reply_subject(r.subject, r.ref),
                                'ref', r.ref, 'body', old.body, 'name', nullif(r.name, ''), 'already', true, 'status', r.status);
    end if;
    update public.support_messages set send_status = 'pending', send_error = null where id = old.id;
    mid := old.id; b := old.body;
    if wrote then st := r.status; end if;
  else
    insert into public.support_messages (request_id, direction, author, body, send_status, op_id)
    values (r.id, 'out', me, b, 'pending', p_op) returning id into mid;
  end if;
  update public.support_requests
     set status = st, answered_at = coalesce(answered_at, now()), handled_by = me, updated_at = now(), last_message_at = now()
   where id = r.id;
  perform public.admin_log(me, 'support.reply', 'system', 'support:' || r.ref, case when old.id is null then 'Destek yanıtı gönderildi' else 'Destek yanıtı yeniden denendi' end,
                           jsonb_build_object('status', r.status), jsonb_build_object('status', st));
  return jsonb_build_object('message_id', mid, 'to', r.email, 'subject', public.support_reply_subject(r.subject, r.ref),
                            'ref', r.ref, 'body', b, 'name', nullif(r.name, ''), 'status', st);
end $function$;

create or replace function public.admin_funnel_stages(p_product text, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
 SET statement_timeout TO '50s'
AS $function$
declare len integer := p_to - p_from + 1; k integer := case when p_product = 'child' then greatest(public.analysis_min_cell(), 10) else 1 end; res jsonb; st jsonb; big boolean; team integer; inner_n integer; lift jsonb;
begin
  perform public.admin_require();
  perform public.funnel_stage_check(p_product, p_from, p_to);
  perform public.funnel_stage_load(p_product, p_from, p_to, p_from - len);
  drop table if exists pg_temp.fr;
  create temp table fr on commit drop as select * from public.funnel_stage_rows(p_product, len);
  if p_product = 'child' and (select count(*) from pg_temp.fc c where c.per = 1) < k then
    return jsonb_build_object('product', p_product, 'from', p_from, 'to', p_to, 'min', k, 'small', true, 'steps', '[]'::jsonb);
  end if;
  select jsonb_build_object('store_impression', sum(s.impressions), 'store_page_view', sum(s.page_views), 'store_download', sum(s.downloads)) into st
    from public.store_funnel_daily s where s.product = p_product and s.day between p_from and p_to;
  -- yan adımın yanındaki fark: adımı ilk 14 günde yapanlarla yapmayanların son alışkanlık adımına ulaşma oranı (birliktelik; neden değil)
  with goal as (select case when p_product = 'clinic' then 'paid' else 'routine_w4' end as key, case when p_product = 'clinic' then 30 else 28 end as due),
  b as materialized (select c.id, c.at, exists (select 1 from pg_temp.fs s where s.id = c.id and s.key = goal.key) as hit from pg_temp.fc c cross join goal
          where c.at + make_interval(days => goal.due + case when c.per = 0 then len else 0 end) <= now()
            and not exists (select 1 from pg_temp.fs s where s.id = c.id and s.key = goal.key and s.at <= c.at + interval '14 days')),   -- ilk 14 günde zaten ulaşan karşılaştırmaya girmez
  x as (select d.key, s.id is not null as y, count(*)::numeric as n, count(*) filter (where b.hit)::numeric as h
          from public.funnel_stage_defs(p_product) d cross join b left join pg_temp.fs s on s.id = b.id and s.key = d.key and s.at <= b.at + interval '14 days' where not d.main and d.key not in ('renewed', 'cancel_opened', 'checkout_left', 'checkout_failed') group by 1, 2),
  z as (select y.key, y.n as n1, y.h as h1, w.n as n0, w.h as h0 from x y join x w on w.key = y.key and not w.y where y.y and y.n >= 20 and w.n >= 20 and (k = 1 or (y.h >= k and w.h >= k)))
  select coalesce(jsonb_object_agg(z.key, jsonb_build_object('with', round(100 * z.h1 / z.n1), 'without', round(100 * z.h0 / z.n0),
           'sure', coalesce(public.stat_p((z.h1 / z.n1 - z.h0 / z.n0) / nullif(sqrt((z.h1 + z.h0) / (z.n1 + z.n0) * (1 - (z.h1 + z.h0) / (z.n1 + z.n0)) * (1 / z.n1 + 1 / z.n0)), 0)), 1) < 0.01)), '{}'::jsonb) into lift from z;
  if p_product = 'clinic' then
    select count(*) filter (where not public.is_internal('clinic', c.clinic_id)), count(*) filter (where public.is_internal('clinic', c.clinic_id)) into team, inner_n from public.clinicians c
     where c.created_at >= p_from::timestamp at time zone 'Europe/Istanbul' and c.created_at < (p_to + 1)::timestamp at time zone 'Europe/Istanbul' and c.id not in (select x.id from pg_temp.fc x);
  end if;
  select jsonb_build_object('product', p_product, 'from', p_from, 'to', p_to, 'min', k, 'joined', jsonb_build_object('now', w.a / z.r * z.r, 'prev', case when w.b >= k then w.b / z.r * z.r end),
    'left_out', case when p_product = 'clinic' then jsonb_build_object('team', team, 'internal', inner_n) end,
    'steps', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key', d.key, 'stage', d.stage, 'label', d.label, 'main', d.main, 'hint', d.hint, 'due', nullif(d.due, 0),
        'state', case when d.key like 'store\_%' then case when st -> d.key = 'null'::jsonb then 'manual' else 'ok' end when f.ord is null then 'wait' when d.main and d.due > 0 and f.can = 0 then 'early' when f.n between 1 and k - 1 then 'few' else 'ok' end,
        'n', case when d.key like 'store\_%' then (st ->> d.key)::integer when f.n = 0 or f.n >= k then f.n / z.r * z.r end,
        'did', case when p_product <> 'child' then f.did end,
        'of_joined', case when d.key not like 'store\_%' and w.a > 0 and (f.n = 0 or f.n >= k) then case when k = 1 then round(100.0 * f.n / w.a, 1) else round(100.0 * (f.n / z.r) / (w.a / z.r)) end end,   -- çocukta yuvarlanmış sayılardan
        -- geçiş oranı: yalnız süresi dolanlar; çocukta geçemeyenler de 10'dan azsa gizli (fark çıkarılamasın)
        'passed', case when k = 1 and d.main and f.can >= 1 then f.from_prev end,   -- çocukta yalnız oran: sayılar yuvarlanır, tam sayı onlarla çelişirdi
        'pass', case when d.main and f.can >= greatest(k, 1) and (k = 1 or (f.from_prev >= k and (f.can - f.from_prev >= k or f.can = f.from_prev))) then round(100.0 * f.from_prev / f.can, case when k = 1 then 1 else 0 end) end,
        'can', case when d.main and f.can >= k then f.can / z.r * z.r end,
        'prev_pass', case when d.main and q.can >= greatest(k, 10) and (k = 1 or (q.from_prev >= k and (q.can - q.from_prev >= k or q.can = q.from_prev))) then round(100.0 * q.from_prev / q.can, case when k = 1 then 1 else 0 end) end,
        'prev_can', case when d.main and q.can >= greatest(k, 10) then q.can / z.r * z.r end,
        'prev_of_joined', case when not d.main and w.b >= greatest(k, 10) and (q.n = 0 or q.n >= k) then case when k = 1 then round(100.0 * q.n / w.b, 1) else round(100.0 * (q.n / z.r) / (w.b / z.r)) end end,
        'hours', case when f.did >= greatest(k, 3) then f.hours end,
        'stuck', case when k = 1 then f.stuck end, 'lift', lift -> d.key)) order by d.ord)
      from public.funnel_stage_defs(p_product) d left join pg_temp.fr f on f.key = d.key and f.per = 1 left join pg_temp.fr q on q.key = d.key and q.per = 0
     where p_product <> 'child' or d.key not like 'store\_%'),
    'cancel_reasons', case when p_product = 'clinic' then (select coalesce(jsonb_agg(jsonb_build_object('reason', y.reason, 'count', y.n) order by y.n desc, y.reason), '[]'::jsonb)
         from (select coalesce(nullif(e.props ->> 'reason', ''), 'none') as reason, count(distinct e.user_id) as n from public.app_events e
                where e.app = 'clinic' and e.event = 'membership.cancel_reason' and e.occurred_at >= p_from::timestamp at time zone 'Europe/Istanbul' and e.occurred_at < (p_to + 1)::timestamp at time zone 'Europe/Istanbul' group by 1) y) end) into res
    from (select count(*) filter (where c.per = 1)::integer as a, count(*) filter (where c.per = 0)::integer as b from pg_temp.fc c) w cross join (select case when k = 1 then 1 else 5 end as r) z;
  return res;
end $function$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
