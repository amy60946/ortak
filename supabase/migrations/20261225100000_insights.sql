-- =====================================================================
-- Öneri ve hata sistemi (Oguz, 24 Aralık 2026). sozlesme/admin.md "Öneriler".
-- Her gece veriyi okur; hatalı çalışan sistemi, kayıp riskini, ürün ve gelir fırsatını kural kural arar, sahibe liste çıkarır.
-- * Yalnız sayılar: hiçbir öneride ad, e-posta, çocuk ya da metin yok. Dış servis yok; hesabı veritabanı yapar.
-- * Az veride susar: her kuralın en az örnek sayısı var, aile içeren kurallar 10 ailenin altında hiç konuşmaz.
-- * Aynı bulgu tek satırdır; süren bulgu güncellenir, düzelen kapanır, geri gelen "yeniden" açılır, "yararsız" denen susar.
-- Bağımlılık: 20261225090000_analysis.sql (önce o). Tekrar çalıştırılabilir. Test: supabase/test/test_insights.sql
-- =====================================================================

create table if not exists public.insight_rules (
  key text primary key check (key ~ '^[a-z][a-z_]{1,39}$'),
  label text not null,
  category text not null check (category in ('fault', 'risk', 'product', 'revenue', 'good')),
  enabled boolean not null default true,
  min_n integer not null check (min_n between 1 and 100000),
  note text not null default '',
  sort integer not null default 0
);
create table if not exists public.insights (
  id uuid primary key default gen_random_uuid(),
  rule_key text not null references public.insight_rules (key) on delete cascade,
  ref text not null default '',
  level text not null check (level in ('high', 'medium', 'low')),
  title text not null check (char_length(title) <= 200),
  body text not null default '' check (char_length(body) <= 1000),
  action text not null default '' check (char_length(action) <= 600),
  evidence jsonb not null default '{}'::jsonb,
  measure jsonb,          -- işin sonucu neyle ölçülür: {metric, dim, val, dim2, val2}
  steps jsonb,            -- yapılacak adımlar
  team text,              -- hangi pencerenin işi
  gain text check (char_length(gain) <= 300),
  options jsonb,          -- çözüm seçenekleri: [{type, text, effort, team}] (platform analizi)
  rice jsonb,             -- öncelik: {reach, impact, confidence, effort, score}
  strength text check (strength in ('strong', 'medium')),
  n integer,
  score numeric not null default 0,
  link text,
  status text not null default 'new' check (status in ('new', 'planned', 'done', 'snoozed', 'dismissed')),
  note text check (char_length(note) <= 500),
  snooze_until timestamptz,
  first_seen timestamptz not null default now(),
  last_seen timestamptz not null default now(),
  seen_count integer not null default 1,
  resolved_at timestamptz,
  reopened_at timestamptz,
  status_at timestamptz,
  status_by uuid,
  unique (rule_key, ref)
);
create table if not exists public.insight_runs (
  id bigint generated always as identity primary key,
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  trigger text not null default 'cron',
  found integer not null default 0,
  resolved integer not null default 0,
  errors jsonb not null default '[]'::jsonb,
  brief jsonb,            -- haftanın özeti (yalnız gösterilebilir toplamlar)
  ms integer              -- çalışma süresi; kapasite takibi
);
alter table public.insight_rules enable row level security;
alter table public.insights enable row level security;
alter table public.insight_runs enable row level security;
revoke all on public.insight_rules, public.insights, public.insight_runs from anon, authenticated;

-- Sahibin açık/kapalı ve eşik seçimi yeniden çalıştırmada korunur
insert into public.insight_rules (key, label, category, min_n, note, sort) values
  ('health', 'Sistem sağlığı uyarısı', 'fault', 1, 'Sistem sağlığı ekranındaki sarı ve kırmızı satırlar', 10),
  ('volume_drop', 'Kayıt akışında ani düşüş', 'fault', 30, 'Dün, önceki dört haftanın aynı günlerinde genelde gelenin %40''ının altında (günde en az {n} kayıt)', 20),
  ('version_drop', 'Yeni sürümde kullanım düşüşü', 'fault', 20, 'Yeni sürümde kişi başı işlem öncekinin %60''ının altında (her sürümde en az {n} kişi)', 30),
  ('coin_missing', 'İncisi yazılmamış onaylı adım', 'fault', 1, 'Son 30 günde onaylanıp İnci hareketi görünmeyen adım', 40),
  ('coin_negative', 'Eksiye düşen İnci bakiyesi', 'fault', 1, 'Bakiyesi sıfırın altına inen çocuk', 50),
  ('link_mismatch', 'Aile kaydı uyuşmayan uzman paylaşımı', 'fault', 1, 'Paylaşımdaki aile, çocuğun ailesinden farklı', 60),
  ('support_spike', 'Destek taleplerinde artış', 'fault', 5, 'Son 7 gün, önceki dört hafta ortalamasının en az iki katı (en az {n} talep)', 70),
  ('clinic_quiet', 'Sessizleşen üye klinik', 'risk', 1, 'Üyeliği süren klinikte 14 gündür giriş yok', 110),
  ('family_quiet', 'Ayrılan aile oranı', 'risk', 30, 'Önceki iki hafta etkin olup son iki hafta hiç girmeyen (en az {n} aile)', 120),
  ('activation_gap', 'Başlangıçta en çok kaybedilen adım', 'product', 30, '7–60 gün önce kayıt olan aileler (en az {n} aile)', 210),
  ('approval_slow', 'Yavaş ebeveyn onayı', 'product', 10, 'Ortanca onay 24 saatten uzun (en az {n} aile)', 240),
  ('declined_reason', 'Öne çıkan "Yapamam" nedeni', 'product', 50, 'Bir neden %40 ve üstünde (en az {n} yanıt)', 250),
  ('feature_retention', 'Kalıcılıkla birlikte görülen özellik', 'product', 30, 'İlk hafta kullanan ve kullanmayanın 4. hafta farkı (iki grupta da en az {n} aile)', 260),
  ('suggestion_low', 'Uzman önerisinin düşük kabulü', 'product', 30, 'Kabul oranı %50''nin altında (en az {n} karar)', 270),
  ('family_limit', 'Aile sınırına gelen ücretsiz klinik', 'revenue', 1, 'Pro için aday', 310)
on conflict (key) do update set label = excluded.label, category = excluded.category, note = excluded.note, sort = excluded.sort;

create or replace function public.insight_name(p_key text)
returns text language sql immutable set search_path = '' as $$
  select coalesce(jsonb_build_object(
    'teamwork', 'Takım Çalışması', 'stamina', 'Dayanıklılık', 'knowledge', 'Bilgi', 'strength', 'Güç', 'focus', 'Odak', 'kindness', 'Nezaket',
    'morning', 'sabah', 'noon', 'öğle', 'evening', 'akşam', 'night', 'gece',
    'hard', 'zor geldi', 'no_time', 'vakti yoktu', 'did_not_want', 'istemedi', 'other', 'başka',
    'parent', 'Moyo', 'child', 'Moyo Oyun', 'clinic', 'Moyo Mercek',
    -- uygulama işlemleri (ad listesi panelde de var: admin-panel src/lib/events.ts)
    'task.create', 'rutin ekleme', 'task.review', 'rutin onaylama', 'template.custom', 'hazır rutini düzenleme', 'child.add', 'çocuk ekleme',
    'invite.create', 'davet gönderme', 'family.join', 'ikinci ebeveyn', 'message.send', 'mesaj gönderme', 'observation.create', 'gözlem yazma',
    'observation.goal', 'hedef seçme', 'reward.create', 'ödül ekleme', 'reward.update', 'ödül düzenleme', 'reward.give', 'ödül verme',
    'reward.decide', 'ödül isteğini yanıtlama', 'stones.deduct', 'İnci düşme', 'onboarding.done', 'ilk kullanım rehberini bitirme', 'first_steps.complete', 'ilk adımları tamamlama',
    'invite.accept', 'uzman davetini kabul', 'care.log', 'takip planına kayıt'
  ) ->> p_key, p_key)
$$;
revoke execute on function public.insight_name(text) from public, anon, authenticated;

-- Uygulandı denip sonucu beklenen öneri (insight_actions: 20261225105000_analysis_engine.sql)
create or replace function public.insight_measuring(p_id uuid)
returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  if to_regclass('public.insight_actions') is null then return false; end if;
  return exists (select 1 from public.insight_actions a where a.insight_id = p_id and a.verdict = 'waiting');
end $$;
revoke execute on function public.insight_measuring(uuid) from public, anon, authenticated;

-- Bulguyu yaz: aynı (kural, ref) tek satır
drop function if exists public.insight_put(text, text, text, text, text, text, jsonb, integer, numeric, text);
create or replace function public.insight_put(p_rule text, p_ref text, p_level text, p_title text, p_body text, p_action text,
                                              p_evidence jsonb, p_n integer, p_effect numeric, p_link text, p_extra jsonb default '{}'::jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare sc numeric := (case p_level when 'high' then 100 when 'medium' then 50 else 20 end) + least(40, greatest(0, coalesce(p_effect, 0)));
begin
  insert into public.insights as i (rule_key, ref, level, title, body, action, evidence, n, score, link, measure, steps, team, gain, strength, options, rice, last_seen)
  values (p_rule, coalesce(p_ref, ''), p_level, left(p_title, 200), left(p_body, 1000), left(p_action, 600), p_evidence, p_n, sc, p_link,
          p_extra -> 'measure', p_extra -> 'steps', p_extra ->> 'team', p_extra ->> 'gain', p_extra ->> 'strength', p_extra -> 'options', p_extra -> 'rice', clock_timestamp())
  on conflict (rule_key, ref) do update set
    level = excluded.level, title = excluded.title, body = excluded.body, action = excluded.action, evidence = excluded.evidence,
    n = excluded.n, score = excluded.score, link = excluded.link,
    measure = excluded.measure, steps = excluded.steps, team = excluded.team, gain = excluded.gain, strength = excluded.strength, options = excluded.options, rice = excluded.rice, last_seen = excluded.last_seen, seen_count = i.seen_count + 1,
    -- düzelip geri gelen, "bitti" denip iki günden sonra hâlâ görülen, ertelemesi dolan bulgu yeniden yeni olur; "yararsız" denen susar
    reopened_at = case when i.status <> 'dismissed' and (i.resolved_at is not null or (i.status = 'done' and i.status_at < now() - interval '2 days' and not public.insight_measuring(i.id)))
                       then now() else i.reopened_at end,
    status = case when i.status = 'dismissed' then 'dismissed'
                  when i.status = 'done' and public.insight_measuring(i.id) then 'done'   -- sonucu ölçülüyor, bekle
                  when i.resolved_at is not null and i.status <> 'planned' then 'new'
                  when i.status = 'done' and i.status_at < now() - interval '2 days' then 'new'
                  when i.status = 'snoozed' and i.snooze_until <= now() then 'new' else i.status end,
    resolved_at = null;
end $$;
revoke execute on function public.insight_put(text, text, text, text, text, text, jsonb, integer, numeric, text, jsonb) from public, anon, authenticated;

-- Tek kural. Kendi alt işlemi içinde çağrılır: biri hata verirse ötekiler sürer.
create or replace function public.insight_rule_run(p_rule text, p_min integer)
returns void language plpgsql security definer set search_path = '' as $$
declare
  tz constant text := 'Europe/Istanbul';
  d date := (now() at time zone tz)::date;
  fam_min integer := greatest(p_min, public.analysis_min_cell());
  r record; n bigint; m bigint; a numeric;
begin
  if p_rule = 'health' then
    for r in select c ->> 'key' as k, c ->> 'label' as label, c ->> 'level' as lvl, c ->> 'detail' as detail
               from jsonb_array_elements(public.ops_health() -> 'checks') c where c ->> 'level' in ('warn', 'fail') loop
      perform public.insight_put(p_rule, r.k, case r.lvl when 'fail' then 'high' else 'medium' end, r.label || ' dikkat istiyor', r.detail,
        'Sistem sağlığı ekranında satırı aç, yazan adımı uygula.', jsonb_build_object('Durum', case r.lvl when 'fail' then 'hata' else 'uyarı' end), null, 0, 'saglik');
    end loop;

  elsif p_rule = 'volume_drop' then
    for r in
      with flow as (
        select 'open_' || app as k, public.insight_name(app) || ' girişi' as label, day, count(*) as c from public.activity_days where day >= d - 29 group by app, day
        union all select 'done', '"Yaptım" kaydı', (child_done_at at time zone tz)::date, count(*) from public.completions where child_done_at >= now() - interval '31 days' group by 3
        union all select 'approve', 'Ebeveyn onayı', (reviewed_at at time zone tz)::date, count(*) from public.completions
                   where reviewed_at >= now() - interval '31 days' and reviewed_by is not null group by 3
        union all select 'notification', 'Bildirim', (created_at at time zone tz)::date, count(*) from public.notifications where created_at >= now() - interval '31 days' group by 3
        union all select 'event_' || app, public.insight_name(app) || ' kullanım kaydı', (occurred_at at time zone tz)::date, count(*) from public.app_events
                   where occurred_at >= now() - interval '31 days' group by app, 3
      ), base as (
        select f.k, f.label, coalesce((select z.c from flow z where z.k = f.k and z.day = d - 1), 0) as last,
               (select (percentile_cont(0.5) within group (order by coalesce(q.c, 0)))::numeric from generate_series(1, 4) w
                  left join flow q on q.k = f.k and q.day = d - 1 - 7 * w) as med
          from (select distinct flow.k, flow.label from flow) f
      ) select * from base where med >= p_min and last < 0.4 * med
    loop
      perform public.insight_put(p_rule, r.k, case when r.last = 0 then 'high' else 'medium' end,
        case when r.last = 0 then r.label || ' dün hiç gelmedi' else r.label || ' dün belirgin düştü' end,
        format('Dün %s kayıt geldi. Önceki dört haftanın aynı günlerinde genelde %s geliyordu.', r.last, round(r.med)),
        'Önce uygulamayı kendin dene, sonra son yayınlanan sürüme ve Sistem sağlığı ekranına bak.',
        jsonb_build_object('Dün', r.last, 'Olağan', round(r.med)), round(r.med)::integer, 100 * (1 - r.last / r.med), 'saglik');
    end loop;

  elsif p_rule = 'version_drop' then
    for r in
      with v as (
        select e.app, e.platform, e.app_version as ver, count(distinct e.user_id) as people,
               count(*)::numeric / count(distinct (e.user_id, (e.occurred_at at time zone tz)::date)) as rate, min(e.occurred_at) as first
          from public.app_events e
         where e.occurred_at >= now() - interval '14 days' and e.event <> 'app.open' and e.app_version is not null and e.platform is not null
         group by 1, 2, 3 having count(distinct e.user_id) >= p_min
      ), o as (select v.*, row_number() over (partition by v.app, v.platform order by v.first desc, v.ver desc) as rn from v)
      select c.app, c.platform, c.ver, c.people, c.rate, p.ver as old_ver, p.people as old_people, p.rate as old_rate
        from o c join o p on p.app = c.app and p.platform = c.platform and p.rn = 2 where c.rn = 1 and c.rate < 0.6 * p.rate
    loop
      perform public.insight_put(p_rule, r.app || ':' || r.platform || ':' || r.ver, 'high',
        format('%s %s sürümünde kullanım düştü', public.insight_name(r.app), r.ver),
        format('Kişi başı günlük işlem %s. Önceki %s sürümünde %s idi (%s, son 14 gün).', replace(round(r.rate, 1)::text, '.', ','), r.old_ver, replace(round(r.old_rate, 1)::text, '.', ','), r.platform),
        'Yeni sürümde çalışmayan bir ekran olabilir. Sürümü gerçek cihazda dene; gerekirse önceki sürüme dön.',
        jsonb_build_object('Yeni sürüm', r.ver, 'Kişi (yeni)', r.people, 'Kişi (önceki)', r.old_people), r.people::integer, 100 * (1 - r.rate / r.old_rate), 'huni');
    end loop;

  elsif p_rule = 'coin_missing' then
    select count(*) into n from public.completions c
      join public.task_assignments t on t.task_id = c.task_id and t.child_id = c.child_id and t.coins > 0
     where c.status = 'approved' and c.reviewed_at between now() - interval '30 days' and now() - interval '10 minutes'
       and not exists (select 1 from public.coin_ledger l where l.child_id = c.child_id and l.reason = 'task' and l.ref like c.id::text || ':%');
    if n >= p_min then
      perform public.insight_put(p_rule, '', 'high', format('Onaylı %s adımın İncisi yazılmamış olabilir', n),
        'Son 30 günde onaylanan adımların bir kısmında İnci hareketi yok. Ödülü onaydan sonra artırılan rutinler de burada sayılabilir.',
        'Geliştirme penceresine ilet: onay ve İnci defteri karşılaştırılsın.', jsonb_build_object('Adım', n), n::integer, 30, 'saglik');
    end if;

  elsif p_rule = 'coin_negative' then
    select count(*) into n from (select l.child_id from public.coin_ledger l group by l.child_id having sum(l.amount) < 0) q;
    if n >= p_min then
      perform public.insight_put(p_rule, '', 'medium', format('%s çocuğun İnci bakiyesi eksiye düşmüş', n),
        'Bakiye sıfırın altına inmemeli. Harcanan İnci sonradan geri alınmış olabilir.',
        'Geliştirme penceresine ilet: geri alma ve harcama sırası incelensin.', jsonb_build_object('Bakiye', n), n::integer, 10, 'saglik');
    end if;

  elsif p_rule = 'link_mismatch' then
    select count(*) into n from public.clinic_links l join public.children c on c.id = l.child_id where l.status = 'active' and c.family_id <> l.family_id;
    if n >= p_min then
      perform public.insight_put(p_rule, '', 'high', format('%s uzman paylaşımında aile kaydı uyuşmuyor', n),
        'Paylaşımdaki aile ile çocuğun ailesi farklı. Yanlış kişiye veri görünmemesi için hemen bakılmalı.',
        'Geliştirme penceresine hemen ilet.', jsonb_build_object('Paylaşım', n), n::integer, 40, 'saglik');
    end if;

  elsif p_rule = 'support_spike' then
    for r in
      select s.app, count(*) filter (where s.created_at >= now() - interval '7 days') as last,
             count(*) filter (where s.created_at < now() - interval '7 days') / 4.0 as avg
        from public.support_requests s where s.status <> 'spam' and s.created_at >= now() - interval '35 days' group by s.app
    loop
      if r.last >= p_min and r.last >= 2 * r.avg then
        perform public.insight_put(p_rule, coalesce(r.app, ''), 'medium', format('%s için destek talepleri arttı', public.insight_name(coalesce(r.app, 'diğer'))),
          format('Son 7 günde %s talep geldi. Önceki dört haftanın ortalaması haftada %s.', r.last, replace(round(r.avg, 1)::text, '.', ',')),
          'Son talepleri aç, ortak bir sorun varsa hazır yanıt yaz ve hatayı geliştirme penceresine ilet.',
          jsonb_build_object('Son 7 gün', r.last, 'Haftalık ortalama', replace(round(r.avg, 1)::text, '.', ',')), r.last::integer, 20, 'destek');
      end if;
    end loop;

  elsif p_rule = 'clinic_quiet' then
    select count(*) into n from public.clinics c
     where c.created_at < now() - interval '14 days' and not public.is_internal('clinic', c.id) and public.clinic_billing_state(c.id) in ('paid', 'manual')
       and not exists (select 1 from public.clinicians u join public.activity_days y on y.user_id = u.id and y.app = 'clinic' where u.clinic_id = c.id and y.day > d - 14);
    if n >= p_min then
      perform public.insight_put(p_rule, '', 'medium', format('Üyeliği süren %s klinik 14 gündür girmiyor', n),
        'Ödediği hâlde kullanmayan klinik, yenileme zamanında ayrılmaya en yakın olandır.',
        'Müşteriler › Mercek listesinde kliniği bul, destek için kısa bir e-posta yaz.', jsonb_build_object('Klinik', n), n::integer, 25, 'musteriler');
    end if;

  elsif p_rule = 'family_quiet' then
    with act as (
      select p.family_id as f, bool_or(y.day between d - 28 and d - 15) as before, bool_or(y.day > d - 14) as lately
        from public.activity_days y join public.profiles p on p.id = y.user_id
       where y.app = 'parent' and y.day >= d - 28 and not public.is_internal('family', p.family_id) group by 1)
    select count(*) filter (where before), count(*) filter (where before and not coalesce(lately, false)) into n, m from act;
    if n >= fam_min and m >= 0.3 * n then
      a := round(100.0 * m / n);
      perform public.insight_put(p_rule, '', case when a >= 50 then 'high' else 'medium' end, format('Etkin aileler geri dönmüyor (kayıp %%%s)', a),
        format('Önceki iki haftada %s aile etkindi. Bunlardan %s aile son iki haftada hiç girmedi.', n, m),
        'Analiz ekranında "Etkin aile" göstergesini Moyo''da geçen süreye göre böl; kaybın ilk haftada mı sonra mı olduğuna bak.',
        jsonb_build_object('Etkin aile', n, 'Dönmeyen', m), n::integer, a / 2, 'analiz');
    end if;

  elsif p_rule = 'activation_gap' then
    for r in
      with f as (
        select x.id, exists (select 1 from public.children c where c.family_id = x.id) as s1,
               exists (select 1 from public.children c where c.family_id = x.id and c.user_id is not null) as s2,
               exists (select 1 from public.tasks t where t.family_id = x.id) as s3,
               exists (select 1 from public.completions c where c.family_id = x.id and c.child_done_at is not null and c.status <> 'declined') as s4,
               exists (select 1 from public.completions c where c.family_id = x.id and c.reviewed_by is not null) as s5
          from public.families x where x.created_at between now() - interval '60 days' and now() - interval '7 days' and not public.is_internal('family', x.id)
      ), c as (
        select count(*) as c0, count(*) filter (where s1) as c1, count(*) filter (where s1 and s3) as c2, count(*) filter (where s1 and s3 and s2) as c3,
               count(*) filter (where s1 and s3 and s2 and s4) as c4, count(*) filter (where s1 and s3 and s2 and s4 and s5) as c5 from f)
      select q.* from c cross join lateral (values
          ('child', 'çocuk ekleme', c.c0, c.c1, 'Çocuk ekleme ekranını kısalt; yalnız ad ve simge iste.'),
          ('routine', 'ilk rutini kurma', c.c1, c.c2, 'Kayıttan sonra yaşa uygun hazır bir rutini tek dokunuşla ekletmeyi dene.'),
          ('device', 'oyunu bağlama', c.c2, c.c3, 'Oyunu indirme ve kod girme adımını ana ekranda tek kartta göster.'),
          ('done', 'ilk "Yaptım"', c.c3, c.c4, 'İlk gün çocuğa tek ve kolay bir adım göster.'),
          ('approve', 'ilk onay', c.c4, c.c5, 'İlk "Yaptım" gelince ebeveyne hemen bildirim gönder.')) q(k, label, was, went, act)
       where q.was >= fam_min and q.went <= 0.7 * q.was order by (q.was - q.went)::numeric / c.c0 desc limit 1
    loop
      a := round(100.0 * (r.was - r.went) / r.was);
      perform public.insight_put(p_rule, r.k, case when a >= 50 then 'high' else 'medium' end, format('Yeni aileler en çok %s adımında kalıyor', r.label),
        format('Bu adıma %s aile geldi, %s aile geçti (kayıp %%%s).', r.was, r.went, a), r.act,
        jsonb_build_object('Gelen', r.was, 'Geçen', r.went), r.was::integer, a / 2, 'huni');
    end loop;

  elsif p_rule = 'approval_slow' then
    select count(distinct x.who), percentile_cont(0.5) within group (order by x.num) into n, a
      from public.analysis_facts('approval_hours', d - 28, d) x where not public.is_internal('family', x.who);
    if n >= fam_min and a > 24 then
      perform public.insight_put(p_rule, '', 'medium', 'Ebeveyn onayı bir günden uzun sürüyor',
        format('Son 4 haftada onayların yarısı %s saatten uzun bekledi. Çocuk ödülü geç görünce hevesi azalabilir.', round(a)),
        'Akşam tek bildirimle "bugünün onayları" özetini dene ya da güvenilen rutinlerde onaysız tamamlamayı öner.',
        jsonb_build_object('Süre', round(a) || ' saat', 'Aile', n / 5 * 5 || '+'), n::integer, least(40, a / 2), 'analiz');
    end if;

  elsif p_rule = 'declined_reason' then
    for r in
      select x.kind, count(*) as c, count(distinct x.who) as fam, sum(count(*)) over () as total
        from public.analysis_facts('declined_reasons', d - 28, d) x where x.kind <> 'none' and not public.is_internal('family', x.who) group by x.kind
    loop
      if r.total >= p_min and r.fam >= public.analysis_min_cell() and r.c >= 0.4 * r.total and r.kind <> 'other' then
        a := round(100.0 * r.c / r.total);
        perform public.insight_put(p_rule, r.kind, 'low', format('"Yapamam" için en sık neden: %s (%%%s)', public.insight_name(r.kind), a),
          'Son 4 haftada neden belirtilen cevaplara göre.',
          case r.kind when 'hard' then 'Ebeveyne, sık zorlanılan adımı ikiye bölmeyi öneren bir ipucu göster.'
                      when 'no_time' then 'Rutin saatini erkene almayı ya da adımı kısaltmayı öneren bir ipucu göster.'
                      else 'Ebeveyne ödülü ya da adımı çocukla birlikte seçmeyi öneren bir ipucu göster.' end,
          jsonb_build_object('Pay', '%' || a), (r.total / 5 * 5)::integer, a / 2, 'analiz');
      end if;
    end loop;

  elsif p_rule = 'feature_retention' then
    -- İlk hafta zaten çok giren aile hem özelliği dener hem kalır. Bu yüzden aileler ilk haftada girilen gün sayısına göre kümelere ayrılır,
    -- fark kümelerin içinde ölçülür ve birleştirilir (Mantel-Haenszel). İstekli aile her özelliği biraz daha çok denediği için, fark öteki
    -- özelliklerin ortanca farkından da belirgin yüksek olmalı. Yalnız bu iki elemeden geçen yazılır.
    for r in
      with fam as (
        select x.id, (x.created_at at time zone tz)::date as since from public.families x
         where x.created_at between now() - interval '120 days' and now() - interval '29 days' and not public.is_internal('family', x.id)
      ), ad as (
        select f.id, count(distinct y.day) filter (where y.day between f.since and f.since + 6) as first_week,
               coalesce(bool_or(y.day between f.since + 21 and f.since + 27), false) as kept
          from fam f left join public.profiles p on p.family_id = f.id
          left join public.activity_days y on y.user_id = p.id and y.app = 'parent' and y.day between f.since and f.since + 27 group by f.id
      ), k as (
        select f.id, f.since, ad.kept, ad.first_week as band from fam f join ad on ad.id = f.id
      ), used as (
        select distinct k.id, e.event from k join public.profiles p on p.family_id = k.id
          join public.app_events e on e.user_id = p.id and e.app = 'parent' and e.event !~ '^(app|screen|notification|push|nudge)\.'
           and (e.occurred_at at time zone tz)::date between k.since and k.since + 6
      ), c as (   -- her olay ve küme için dört gözlü tablo
        select v.event, k.band, count(*) as n, count(*) filter (where u.id is not null) as n1, count(*) filter (where k.kept) as x,
               count(*) filter (where u.id is not null and k.kept) as x1
          from (select distinct u.event from used u) v cross join k left join used u on u.event = v.event and u.id = k.id group by 1, 2
      ), t as (
        select c.event, sum(c.n1) as n1, sum(c.n - c.n1) as n0,
               sum(case when c.n1 > 0 and c.n > c.n1 then (c.x1::numeric / c.n1 - (c.x - c.x1)::numeric / (c.n - c.n1)) * c.n1 * (c.n - c.n1) / c.n end)
                 / nullif(sum(c.n1 * (c.n - c.n1)::numeric / c.n), 0) as diff,
               sum(c.x1 - c.n1::numeric * c.x / c.n) / nullif(sqrt(sum(case when c.n > 1 then c.n1::numeric * (c.n - c.n1) * c.x * (c.n - c.x) / (c.n::numeric * c.n * (c.n - 1)) end)), 0) as score,
               sum(c.x1)::numeric / nullif(sum(c.n1), 0) as p1, count(*) over () as tried
          from c group by c.event), md as (select percentile_cont(0.5) within group (order by t.diff) as usual, count(*) as c from t where t.n1 >= fam_min and t.n0 >= fam_min)
      select t.* from t, md where t.n1 >= fam_min and t.n0 >= fam_min and t.diff >= 0.12 and t.score >= 3 and (md.c < 3 or (t.diff - md.usual >= 0.1 and t.score * (t.diff - md.usual) / t.diff >= 2.6)) order by t.score desc limit 3
    loop
      perform public.insight_put(p_rule, r.event, 'low', format('İlk hafta "%s" yapan aileler daha çok kalıyor', public.insight_name(r.event)),
        format('4. haftada etkin kalma: yapanlarda %%%s; aynı sıklıkta giren ama yapmayanlardan %s puan yüksek. Bu bir ilişki; neden olduğu kesin değil.', round(100 * r.p1), round(100 * r.diff)),
        'Bu özelliği ilk hafta yeni ailelerin yarısına öne çıkar, dört hafta sonra iki yarıyı karşılaştır.',
        jsonb_build_object('Yapan aile', floor(r.n1 / 5) * 5 || '+', 'Yapmayan aile', floor(r.n0 / 5) * 5 || '+', 'Fark', round(100 * r.diff) || ' puan'), (r.n1 + r.n0)::integer, 100 * r.diff, 'analiz/retention/week/-/-/26',
        jsonb_build_object('measure', jsonb_build_object('metric', 'retention'), 'team', 'Moyo', 'steps', jsonb_build_array(
          'İlk hafta ana ekranda bu özelliğe tek dokunuşla giden bir kart göster', 'Kartı ailelerin yarısına aç', 'Dört hafta sonra iki yarının kalıcılığını karşılaştır')));
    end loop;

  elsif p_rule = 'suggestion_low' then
    select count(*), count(distinct x.who), 100 * avg(x.num) into n, m, a
      from public.analysis_facts('suggestion_accept', d - 56, d) x where not public.is_internal('family', x.who);
    if n >= p_min and m >= public.analysis_min_cell() and a < 50 then
      perform public.insight_put(p_rule, '', 'medium', 'Aileler uzman önerilerinin yarısından azını kabul ediyor',
        format('Son 8 haftada kabul oranı %%%s.', round(a)),
        'Analiz ekranında zorluğa göre böl. Uzmana öneri gönderirken "kolay başla" ipucu göstermek denenebilir.',
        jsonb_build_object('Kabul', '%' || round(a), 'Karar', n / 5 * 5 || '+'), n::integer, 50 - a, 'analiz');
    end if;

  elsif p_rule = 'family_limit' then
    select coalesce((value ->> 'max_families')::integer, 3) into m from public.app_config where key = 'clinic_free';
    select count(*) into n from public.clinics c
     where not public.is_internal('clinic', c.id) and public.clinic_billing_state(c.id) = 'free'
       and (select count(distinct l.family_id) from public.clinic_links l where l.clinic_id = c.id and l.status = 'active') >= coalesce(m, 3);
    if n >= p_min then
      perform public.insight_put(p_rule, '', 'medium', format('%s ücretsiz klinik aile sınırına geldi', n),
        format('Ücretsiz plan %s aileyle sınırlı. Bu klinikler Moyo Mercek''i gerçekten kullanıyor ve Pro için en yakın aday.', coalesce(m, 3)),
        'Müşteriler › Mercek › "Sınırı aşan" listesine bak. Uygulamadaki Pro ekranının sınırda çıktığını doğrula.',
        jsonb_build_object('Klinik', n), n::integer, 30, 'musteriler');
    end if;
  elsif p_rule like 'platform\_%' then
    perform public.platform_rule_run(p_rule, p_min);     -- platform analizi (20261225170000)
  elsif to_regprocedure('public.insight_engine_run(text,integer)') is not null then
    perform public.insight_engine_run(p_rule, p_min);   -- okuma motorunun kuralları
  end if;
end $$;
revoke execute on function public.insight_rule_run(text, integer) from public, anon, authenticated;

create or replace function public.insight_run(p_trigger text default 'cron')
returns jsonb language plpgsql security definer set search_path = '' as $$
declare r record; run bigint; t0 timestamptz; errs jsonb := '[]'::jsonb; f integer := 0; z integer := 0; c integer; br jsonb; start timestamptz := clock_timestamp();
begin
  if not public.analysis_on() then return jsonb_build_object('off', true); end if;   -- ana anahtar kapalı
  if not pg_try_advisory_xact_lock(hashtext('insight_run')) then return jsonb_build_object('busy', true); end if;
  insert into public.insight_runs (trigger) values (left(coalesce(p_trigger, 'cron'), 20)) returning id into run;
  drop table if exists pg_temp.scan_read, pg_temp.scan_gap, pg_temp.pr;
  if to_regprocedure('public.insight_actions_check()') is not null then
    begin perform public.insight_actions_check(); exception when others then errs := errs || jsonb_build_array(jsonb_build_object('rule', 'actions', 'error', left(sqlerrm, 200))); end;
  end if;
  for r in select * from public.insight_rules order by sort loop
    t0 := clock_timestamp();
    begin
      if r.enabled then perform public.insight_rule_run(r.key, r.min_n); end if;
      select count(*) into c from public.insights i where i.rule_key = r.key and i.last_seen >= t0;
      f := f + c;
      -- bu turda görülmeyen bulgu düzelmiş sayılır (kapatılan kuralınki de)
      update public.insights i set resolved_at = now() where i.rule_key = r.key and i.last_seen < t0 and i.resolved_at is null;
      get diagnostics c = row_count;
      z := z + c;
    exception when others then
      errs := errs || jsonb_build_array(jsonb_build_object('rule', r.key, 'error', left(sqlerrm, 200)));
    end;
  end loop;
  if to_regprocedure('public.analysis_brief()') is not null then
    begin br := public.analysis_brief(); exception when others then errs := errs || jsonb_build_array(jsonb_build_object('rule', 'brief', 'error', left(sqlerrm, 200))); end;
  end if;
  if to_regprocedure('public.platform_signals_save()') is not null then
    begin perform public.platform_signals_save(); exception when others then errs := errs || jsonb_build_array(jsonb_build_object('rule', 'signals', 'error', left(sqlerrm, 200))); end;
  end if;
  delete from public.insights where resolved_at < now() - interval '365 days';
  delete from public.insight_runs where started_at < now() - interval '400 days';
  update public.insight_runs set finished_at = clock_timestamp(), found = f, resolved = z, errors = errs, brief = br,
         ms = extract(epoch from clock_timestamp() - start) * 1000 where id = run;
  return jsonb_build_object('found', f, 'resolved', z, 'errors', errs);
end $$;
revoke execute on function public.insight_run(text) from public, anon, authenticated;
grant execute on function public.insight_run(text) to service_role;

-- Panel (yalnız sahip). p_view: open (yeni, yapılacak) · closed (bitti, ertelendi, yararsız, düzeldi)
create or replace function public.admin_insights(p_view text default 'open')
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  perform public.analysis_gate();
  return jsonb_build_object(
    'items', coalesce((select jsonb_agg(to_jsonb(q) order by q.rank desc, q.last_seen desc) from (
      select i.id, i.rule_key, u.label as rule, u.category, i.level, i.title, i.body, i.action, i.evidence, i.n, i.link, i.status, i.note,
             i.measure, i.steps, i.team, i.gain, i.strength, i.options, i.rice, public.insight_measuring(i.id) as measuring,
             i.first_seen, i.last_seen, i.seen_count, i.resolved_at, i.reopened_at, i.snooze_until, i.score as rank
        from public.insights i join public.insight_rules u on u.key = i.rule_key
       where (i.resolved_at is null and i.status in ('new', 'planned')) = (coalesce(p_view, 'open') = 'open')
       order by case when p_view = 'closed' then extract(epoch from i.last_seen) else i.score end desc limit 200) q), '[]'::jsonb),
    'last_run', (select to_jsonb(x) from (select v.started_at, v.finished_at, v.trigger, v.found, v.resolved, v.errors, v.ms, v.brief from public.insight_runs v order by v.id desc limit 1) x),
    -- az veride neden sessiz olduğunu göstermek için
    'data', jsonb_build_object(
      'families', (select count(*) from public.families f where not public.is_internal('family', f.id)),
      'clinicians', (select count(*) from public.clinicians c where not public.is_internal('clinic', c.clinic_id)),
      'days', (select coalesce((now() at time zone 'Europe/Istanbul')::date - min(day), 0) from public.activity_days)));
end $$;
revoke execute on function public.admin_insights(text) from public, anon;
grant execute on function public.admin_insights(text) to authenticated;

create or replace function public.admin_insight_set(p_id uuid, p_status text, p_reason text, p_days integer default 14)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); old public.insights%rowtype;
begin
  if p_status is null or p_status not in ('new', 'planned', 'done', 'snoozed', 'dismissed') then raise exception 'Durum geçersiz'; end if;
  if p_status = 'snoozed' and (p_days is null or p_days not between 1 and 180) then raise exception 'Erteleme 1–180 gün olabilir'; end if;
  select * into old from public.insights where id = p_id for update;
  if not found then raise exception 'Öneri bulunamadı'; end if;
  update public.insights set status = p_status, note = left(trim(p_reason), 500), status_at = now(), status_by = me,
         snooze_until = case when p_status = 'snoozed' then now() + make_interval(days => p_days) end where id = p_id;
  perform public.admin_log(me, 'insight.set', 'system', 'insight:' || old.rule_key || case when old.ref = '' then '' else ':' || old.ref end, p_reason,
                           jsonb_build_object('status', old.status), jsonb_build_object('status', p_status));
end $$;
revoke execute on function public.admin_insight_set(uuid, text, text, integer) from public, anon;
grant execute on function public.admin_insight_set(uuid, text, text, integer) to authenticated;

create or replace function public.admin_insight_run(p_reason text)
returns jsonb language plpgsql security definer set search_path = '' set statement_timeout = '50s' as $$
declare me uuid := public.admin_require(array['owner']); res jsonb;
begin
  perform public.analysis_gate();
  if exists (select 1 from public.insight_runs where started_at > now() - interval '1 minute') then raise exception 'Az önce çalıştı, bir dakika sonra yeniden dene'; end if;
  res := public.insight_run('manual');
  perform public.admin_log(me, 'insight.run', 'system', 'insights', p_reason, null, res - 'errors');
  return res;
end $$;
revoke execute on function public.admin_insight_run(text) from public, anon;
grant execute on function public.admin_insight_run(text) to authenticated;

create or replace function public.admin_insight_rules()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  return coalesce((select jsonb_agg(jsonb_build_object('key', r.key, 'label', r.label, 'category', r.category, 'enabled', r.enabled, 'min_n', r.min_n, 'note', r.note,
      'open', (select count(*) from public.insights i where i.rule_key = r.key and i.resolved_at is null and i.status in ('new', 'planned')),
      'dismissed', (select count(*) from public.insights i where i.rule_key = r.key and i.status = 'dismissed'),
      'useful', (select count(*) from public.insights i where i.rule_key = r.key and i.status in ('planned', 'done'))) order by r.sort) from public.insight_rules r), '[]'::jsonb);
end $$;
revoke execute on function public.admin_insight_rules() from public, anon;
grant execute on function public.admin_insight_rules() to authenticated;

create or replace function public.admin_insight_rule_set(p_key text, p_enabled boolean, p_min integer, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); old public.insight_rules%rowtype;
begin
  select * into old from public.insight_rules where key = p_key for update;
  if not found then raise exception 'Kural bulunamadı'; end if;
  if p_enabled is null or p_min is null or p_min not between 1 and 100000 then raise exception 'En az örnek 1–100000 olabilir'; end if;
  update public.insight_rules set enabled = p_enabled, min_n = p_min where key = p_key;
  perform public.admin_log(me, 'insight.rule', 'config', 'insight:' || p_key, p_reason,
    jsonb_build_object('enabled', old.enabled, 'min_n', old.min_n), jsonb_build_object('enabled', p_enabled, 'min_n', p_min));
end $$;
revoke execute on function public.admin_insight_rule_set(text, boolean, integer, text) from public, anon;
grant execute on function public.admin_insight_rule_set(text, boolean, integer, text) to authenticated;

-- Her gece 04.13 (Türkiye); pg_cron yoksa yalnız elle
do $$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('insight-nightly', '13 1 * * *', $c$select public.insight_run('cron')$c$);
  end if;
end $$;

select public.finite_time_guard_attach();
