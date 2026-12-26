-- =====================================================================
-- Platform analizi (Oguz, 25 Aralık 2026). sozlesme/admin.md "Platform analizi".
-- 1) İşlev haritası: her işlevi kaç aile ya da uzman kullanıyor, geri dönüyor mu, kalıcılık ve satın almayla birlikte mi görülüyor.
-- 2) Konu kümeleri: rutinler ve davranış kayıtları konuya göre; hangi yaş hangi konuda zorlanıyor, neden (zor / vakit / istek / cevap yok).
-- 3) Eylem planı: her bulguya çözüm seçenekleri (içerik, işlev, eğitim, uzman, gelir) ve öncelik puanı (erişim × etki × güven / iş yükü).
-- 4) Haftalık konu kaydı (platform_signals): ileride öneri sisteminin kaynağı; bugün hiçbir uygulama okumaz.
-- Sınırlar analizle aynı: ana anahtar kapalıyken çalışmaz, 10 aileden küçük grup görünmez, ad ve yazı dönmez, çocuğa puan ya da tanı yok.
-- Bağımlılık (sırayla): 20261225090000, 20261225100000, 20261225105000. Tekrar çalıştırılabilir. Test: supabase/test/test_platform_analysis.sql
-- =====================================================================

-- ---------------------------------------------------------------- 1. İşlev kataloğu
-- kind: habit = düzenli kullanılması beklenir (geri dönüş ölçülür) · setup = ara sıra ya da bir kez. needs: yalnız uzmanı olan ailede açık olan işlev
create or replace function public.platform_functions()
returns table (sort integer, app text, key text, label text, kind text, needs text, pattern text)
language sql immutable set search_path = '' as $$
  values
    (10, 'parent', 'done', 'Çocuğun “Yaptım” demesi', 'habit', null::text, 'child\.done$'),
    (20, 'parent', 'approve', 'Rutin onaylama', 'habit', null, 'task\.(review|parent_done)$'),
    (30, 'parent', 'game', 'Moyo Oyun''u açma', 'habit', null, 'child\.open$'),
    (40, 'parent', 'reward_ask', 'Çocuğun ödül istemesi', 'habit', null, 'child\.reward$'),
    (50, 'parent', 'reward', 'Ödül hazırlama ve verme', 'habit', null, 'reward\.|gift\.|stones\.'),
    (60, 'parent', 'behavior', 'Davranış ve gözlem kaydı', 'habit', null, 'observation\.create$|incident\.|behavior\.'),
    (70, 'parent', 'lesson', 'Kısa dersler', 'habit', null, 'lesson\.'),
    (80, 'parent', 'message', 'Uzmanla mesajlaşma', 'habit', 'linked', 'message\.'),
    (90, 'parent', 'care', 'Takip planı kaydı', 'habit', 'linked', 'care\.'),
    (100, 'parent', 'training', 'Uzmanın verdiği eğitim', 'habit', 'linked', 'training\.'),
    (110, 'parent', 'session', 'Seans ve randevu', 'setup', 'linked', 'session\.'),
    (120, 'parent', 'routine', 'Rutin kurma ve düzenleme', 'setup', null, 'task\.(create|delete)$|routine\.|template\.'),
    (130, 'parent', 'reminder', 'Hatırlatma ayarları', 'setup', null, 'notification\.pref$|push\.|child\.(push|reminders)'),
    (140, 'parent', 'expert', 'Uzmana bağlanma', 'setup', null, 'code\.redeem$|invite\.accept$|intake\.'),
    (150, 'parent', 'invite', 'Davet ve ikinci ebeveyn', 'setup', null, 'invite\.(create|tell|code)$|family\.join$|referral\.|guest_pass\.'),
    (210, 'clinic', 'client', 'Danışan dosyası', 'habit', null, 'client\.|screen\.client$'),
    (220, 'clinic', 'behavior', 'Hedef davranış', 'habit', null, 'behavior\.|abc\.'),
    (230, 'clinic', 'plan', 'Takip planı', 'habit', null, 'plan\.'),
    (240, 'clinic', 'suggest', 'Rutin önerme', 'habit', null, 'routine\.|suggestion\.'),
    (250, 'clinic', 'calendar', 'Takvim ve seans', 'habit', null, 'calendar\.|session\.|screen\.calendar$'),
    (260, 'clinic', 'report', 'Raporlar', 'habit', null, 'report\.|summary\.'),
    (270, 'clinic', 'prep', 'Seans hazırlığı', 'habit', null, 'prep\.'),
    (280, 'clinic', 'training', 'Ebeveyne eğitim verme', 'habit', null, 'training\.'),
    (290, 'clinic', 'rec', 'Moyo önerileri', 'habit', null, 'rec\.(accept|open|hide)$'),
    (300, 'clinic', 'team', 'Ekip ve çalışma alanı', 'setup', null, 'team\.|workspace\.'),
    (310, 'clinic', 'invite', 'Aile davet etme', 'setup', null, 'invite\.|starter\.invite$'),
    (320, 'clinic', 'membership', 'Üyelik ekranı', 'setup', null, 'membership\.|screen\.membership$')
$$;
revoke execute on function public.platform_functions() from public, anon, authenticated;

-- Eğitim özelliği (kısa dersler, uzmanın verdiği eğitim) bayrakla kapatıldı (kullanıcı kararı 23 Kasım 2026). Kapalıyken haritada
-- "kapalı" yazar, öneri çıkmaz; eğitim seçenekleri "önce açılması gerekir" notuyla ve büyük iş olarak görünür.
create or replace function public.platform_training_on()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.feature_flags f where f.key = 'parent_training' and f.enabled and f.rollout_pct > 0)
$$;
revoke execute on function public.platform_training_on() from public, anon, authenticated;

create or replace function public.platform_closed(p_key text)
returns boolean language sql stable security definer set search_path = '' as $$
  select p_key in ('lesson', 'training') and not public.platform_training_on()
$$;
revoke execute on function public.platform_closed(text) from public, anon, authenticated;

-- pb: son 56 günde girmiş hesaplar (a1 = son 28 gündeki, a0 = önceki 28 gündeki gün sayısı) · pf: hesap × işlev × gün
create or replace function public.platform_load(p_app text)
returns void language plpgsql security definer set search_path = '' as $$
declare tz constant text := 'Europe/Istanbul'; e date := (now() at time zone tz)::date - 1; s date := (now() at time zone tz)::date - 56;
begin
  drop table if exists pg_temp.pb, pg_temp.pf;
  if p_app = 'parent' then
    create temp table pb on commit drop as
      with skip as materialized (
        select i.id from public.internal_accounts i where i.kind = 'family'
        union select p.family_id from public.profiles p join public.admin_users a on a.user_id = p.id where p.family_id is not null),
      act as (
        select coalesce(p.family_id, c.family_id) as who, d.day from public.activity_days d
          left join public.profiles p on p.id = d.user_id and d.app = 'parent'
          left join public.children c on c.user_id = d.user_id and d.app = 'child'
         where d.app in ('parent', 'child') and d.day between s and e group by 1, 2)
      select a.who, count(*) filter (where a.day > e - 28)::integer as a1, count(*) filter (where a.day <= e - 28)::integer as a0,
             case when e - f.since < 28 then '2' when e - f.since < 91 then '3' else '4' end as tenure,
             case when k.n >= 3 then '3+' else coalesce(k.n, 0)::text end as kids,
             case when exists (select 1 from public.clinic_links l where l.family_id = a.who and l.consent_at is not null and l.revoked_at is null) then 'yes' else 'no' end as linked,
             exists (select 1 from public.family_subscriptions u where u.family_id = a.who and u.source <> 'manual' and (u.plan = 'premium' or u.started_at is not null)) as bought
        from act a join (select x.id, (x.created_at at time zone tz)::date as since from public.families x) f on f.id = a.who
        left join (select c.family_id, count(*) as n from public.children c group by 1) k on k.family_id = a.who
       where a.who not in (select x.id from skip x) group by a.who, f.since, k.n;
    create temp table pf on commit drop as
      with names as materialized (select distinct v.event from public.app_events v where v.app = 'parent' and v.occurred_at >= s::timestamp at time zone tz),
      map as materialized (select n.event, f.key from names n join public.platform_functions() f on f.app = 'parent' and n.event ~ ('^(' || f.pattern || ')'))
      select p.family_id as who, m.key as fn, (v.occurred_at at time zone tz)::date as day
        from public.app_events v join map m on m.event = v.event join public.profiles p on p.id = v.user_id
       where v.app = 'parent' and v.occurred_at >= s::timestamp at time zone tz and v.occurred_at < (e + 1)::timestamp at time zone tz
      union select c.family_id, 'done', c.date from public.completions c where c.date between s and e and c.status <> 'declined'
      union select r.family_id, 'reward_ask', (r.created_at at time zone tz)::date from public.reward_requests r
             where r.source = 'child' and (r.created_at at time zone tz)::date between s and e
      union select c.family_id, 'game', d.day from public.activity_days d join public.children c on c.user_id = d.user_id where d.app = 'child' and d.day between s and e;
  else
    create temp table pb on commit drop as
      select d.user_id as who, count(*) filter (where d.day > e - 28)::integer as a1, count(*) filter (where d.day <= e - 28)::integer as a0,
             case when e - (c.created_at at time zone tz)::date < 28 then '2' when e - (c.created_at at time zone tz)::date < 91 then '3' else '4' end as tenure,
             null::text as kids, 'yes'::text as linked, public.clinic_billing_state(c.clinic_id) = 'paid' as bought
        from public.activity_days d join public.clinicians c on c.id = d.user_id
       where d.app = 'clinic' and d.day between s and e and not public.is_internal('clinic', c.clinic_id) group by d.user_id, c.created_at, c.clinic_id;
    create temp table pf on commit drop as
      with names as materialized (select distinct v.event from public.app_events v where v.app = 'clinic' and v.occurred_at >= s::timestamp at time zone tz),
      map as materialized (select n.event, f.key from names n join public.platform_functions() f on f.app = 'clinic' and n.event ~ ('^(' || f.pattern || ')'))
      select distinct v.user_id as who, m.key as fn, (v.occurred_at at time zone tz)::date as day
        from public.app_events v join map m on m.event = v.event
       where v.app = 'clinic' and v.occurred_at >= s::timestamp at time zone tz and v.occurred_at < (e + 1)::timestamp at time zone tz;
  end if;
  delete from pg_temp.pf f where not exists (select 1 from pg_temp.pb b where b.who = f.who);
  analyze pg_temp.pb; analyze pg_temp.pf;
end $$;
revoke execute on function public.platform_load(text) from public, anon, authenticated;

-- İşlev satırları. Kalıcılık ve satın alma farkı, benzer sıklıkta giren hesaplar karşılaştırılarak bulunur (1-3, 4-9, 10+ gün); neden değil, birliktelik.
create or replace function public.platform_map(p_app text)
returns table (sort integer, key text, label text, kind text, needs text, base integer, users integer, reach numeric, prev numeric, move_p numeric,
               again numeric, days numeric, stay_gap numeric, stay_p numeric, buy_gap numeric, buy_p numeric, place text)
language plpgsql security definer set search_path = '' as $$
declare k integer := public.analysis_min_cell(); e date := (now() at time zone 'Europe/Istanbul')::date - 1;
begin
  return query
  with fn as (select * from public.platform_functions() x where x.app = p_app),
  u as (select f.fn, f.who, count(*) filter (where f.day > e - 28) as n1, count(*) filter (where f.day <= e - 28) as n0,
               bool_or(f.day > e - 28 and f.day <= e - 14) as h1, bool_or(f.day > e - 14) as h2 from pg_temp.pf f group by 1, 2),
  g as (select fn.key as fk, b.who, (b.a1 > 0)::integer as in1, (b.a0 > 0)::integer as in0, b.a1, b.a0, b.bought,
               (coalesce(u.n1, 0) > 0 and b.a1 > 0)::integer as u1, (coalesce(u.n0, 0) > 0 and b.a0 > 0)::integer as u0, coalesce(u.n1, 0) as n1, coalesce(u.h1, false) as h1, coalesce(u.h2, false) as h2
          from fn join pg_temp.pb b on fn.needs is null or b.linked = 'yes' left join u on u.fn = fn.key and u.who = b.who),
  t as (select g.fk, sum(g.in1)::numeric as b1, sum(g.in0)::numeric as b0, sum(g.u1)::numeric as s1, sum(g.u0)::numeric as s0, count(*)::numeric as m,
               count(*) filter (where g.h1) as half, count(*) filter (where g.h1 and g.h2) as back, avg(g.n1) filter (where g.u1 = 1) as days from g group by 1),
  se as (select g.fk, sqrt(sum((g.in1 * (g.u1 - t.s1 / t.b1) / t.b1 - g.in0 * (g.u0 - t.s0 / t.b0) / t.b0) ^ 2)) as x
           from g join t on t.fk = g.fk where t.b1 > 0 and t.b0 > 0 group by 1),
  -- katman katman: işlevi kullanan / kullanmayan
  st as (select g.fk, 'stay' as what, case when g.a0 < 4 then 1 when g.a0 < 10 then 2 else 3 end as lv, g.u0 as used, count(*)::numeric as n, avg((g.a1 > 0)::integer)::numeric as r
           from g where g.a0 > 0 group by 1, 2, 3, 4
         union all
         select g.fk, 'buy', case when g.a1 < 4 then 1 when g.a1 < 10 then 2 else 3 end, g.u1, count(*)::numeric, avg(g.bought::integer)::numeric from g where g.a1 > 0 group by 1, 2, 3, 4),
  cmp as (select a.fk, a.what, sum(a.n * b.n / (a.n + b.n) * (a.r - b.r)) / sum(a.n * b.n / (a.n + b.n)) as gap,
                 sqrt(sum((a.n * b.n / (a.n + b.n)) ^ 2 * (((a.r * a.n + 1) / (a.n + 2)) * (1 - (a.r * a.n + 1) / (a.n + 2)) / a.n + ((b.r * b.n + 1) / (b.n + 2)) * (1 - (b.r * b.n + 1) / (b.n + 2)) / b.n)))
                   / sum(a.n * b.n / (a.n + b.n)) as s
            from st a join st b on b.fk = a.fk and b.what = a.what and b.lv = a.lv and a.used = 1 and b.used = 0 and a.n >= 5 and b.n >= 5
           group by 1, 2 having sum(a.n) >= k and sum(b.n) >= k)
  select fn.sort, fn.key, fn.label, fn.kind, fn.needs, t.b1::integer, case when t.s1 >= k then t.s1::integer end,
         case when t.s1 >= k then round(100 * t.s1 / t.b1) end,
         case when t.s0 >= k and t.b0 >= k then round(100 * t.s0 / t.b0) end,
         case when t.s1 >= k and t.s0 >= k then public.stat_p((t.s1 / t.b1 - t.s0 / t.b0)::numeric / nullif(se.x, 0)::numeric) end,
         case when fn.kind = 'habit' and t.half >= k then round(100.0 * t.back / t.half) end,
         case when t.s1 >= k then round(t.days, 1) end,
         round(100 * c1.gap), public.stat_p((c1.gap / nullif(c1.s, 0))::numeric), round(100 * c2.gap), public.stat_p((c2.gap / nullif(c2.s, 0))::numeric),
         case when public.platform_closed(fn.key) then 'off' when coalesce(t.b1, 0) < k then 'none' when t.s1 < k then 'few'
              when fn.kind = 'setup' then 'setup'
              when t.half < k then 'few'
              when 100 * t.s1 / t.b1 >= 40 then case when 100.0 * t.back / t.half >= 50 then 'core' else 'drop' end
              else case when 100.0 * t.back / t.half >= 50 then 'gem' else 'weak' end end
    from fn left join t on t.fk = fn.key left join se on se.fk = fn.key
    left join cmp c1 on c1.fk = fn.key and c1.what = 'stay' left join cmp c2 on c2.fk = fn.key and c2.what = 'buy'
   order by fn.sort;
end $$;
revoke execute on function public.platform_map(text) from public, anon, authenticated;

-- ---------------------------------------------------------------- 2. Neden: yapılmayan adımın dağılımı
-- pr: son 28 gün, aile × grup × neden. silent = ne "Yaptım" ne "Yapamam" (cevap yok)
create or replace function public.platform_reasons_load()
returns void language plpgsql security definer set search_path = '' as $$
declare e date := (now() at time zone 'Europe/Istanbul')::date - 1;
begin
  drop table if exists pg_temp.pr;
  create temp table pr on commit drop as
    with due as (select r.who, r.topic, r.age_band, r.part, r.skill, r.difficulty, sum(r.den) - sum(r.num) as missed
                   from public.analysis_wide('routine_rate', e - 27, e) r group by 1, 2, 3, 4, 5, 6),
    dec as (select r.who, r.topic, r.age_band, r.part, r.skill, r.difficulty, r.kind, sum(r.num) as n
              from public.analysis_wide('declined_reasons', e - 27, e) r group by 1, 2, 3, 4, 5, 6, 7),
    dt as (select d.who, d.topic, d.age_band, d.part, d.skill, d.difficulty, sum(d.n) as n from dec d group by 1, 2, 3, 4, 5, 6)
    select d.who, d.topic, d.age_band, d.part, d.skill, d.difficulty, case when d.kind in ('hard', 'no_time', 'did_not_want') then d.kind else 'other' end as reason, d.n from dec d
    union all
    select u.who, u.topic, u.age_band, u.part, u.skill, u.difficulty, 'silent', u.missed - coalesce(dt.n, 0)
      from due u left join dt on dt.who = u.who and dt.topic is not distinct from u.topic and dt.age_band is not distinct from u.age_band and dt.part is not distinct from u.part
       and dt.skill is not distinct from u.skill and dt.difficulty is not distinct from u.difficulty
     where u.missed > coalesce(dt.n, 0);
  analyze pg_temp.pr;
end $$;
revoke execute on function public.platform_reasons_load() from public, anon, authenticated;

-- Grubun öne çıkan nedeni: payı, ötekilerdeki paydan en çok fazla olan (en az 5 puan ve 10 aile). Öne çıkan yoksa null.
create or replace function public.platform_reason(p_dim text, p_val text, p_dim2 text default null, p_val2 text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare k integer := public.analysis_min_cell(); cond text; j jsonb;
begin
  if not p_dim = any (array['topic','age_band','part','skill','difficulty']) or (p_dim2 is not null and not p_dim2 = any (array['topic','age_band','part','skill','difficulty'])) then return null; end if;
  if to_regclass('pg_temp.pr') is null then perform public.platform_reasons_load(); end if;
  cond := format('coalesce(r.%I = %L, false)', p_dim, p_val) || case when p_dim2 is null then '' else format(' and coalesce(r.%I = %L, false)', p_dim2, p_val2) end;
  execute format($q$
    with x0 as materialized (select r.reason, (%s) as g, r.who, r.n from pg_temp.pr r),
    c as (select x0.reason, count(distinct x0.who) as p from x0 where x0.g group by 1),
    low as (select c.reason from c where c.p < $1),   -- 10 aileden az neden "Başka"ya katılır; o da küçük kalırsa en küçük görünen neden de
    o as (select count(distinct x0.who) as p from x0 where x0.g and (x0.reason = 'other' or x0.reason in (select low.reason from low))),
    more as (select c.reason from c cross join o where o.p between 1 and $1 - 1 and c.reason <> 'other' and c.p >= $1 order by c.p, c.reason limit 1),
    x as (select case when x0.reason in (select low.reason from low union select more.reason from more) then 'other' else x0.reason end as reason, x0.g, x0.who, x0.n from x0),
    t as (select sum(x.n) filter (where x.g) as a, sum(x.n) filter (where not x.g) as b, count(distinct x.who) filter (where x.g) as p, count(distinct x.who) filter (where not x.g) as pb from x),
    s as (select x.reason, 100 * coalesce(sum(x.n) filter (where x.g), 0) / nullif(max(t.a), 0) as a, case when max(t.pb) >= $1 then 100 * coalesce(sum(x.n) filter (where not x.g), 0) / nullif(max(t.b), 0) end as b,
                 count(distinct x.who) filter (where x.g) as p from x cross join t group by 1)
    select case when (select t.p from t) >= $1 then jsonb_build_object(
      'main', (select s.reason from s where s.reason <> 'other' and s.p >= $1 and s.a - coalesce(s.b, 0) >= 5 order by s.a - coalesce(s.b, 0) desc limit 1),
      'mix', (select jsonb_object_agg(s.reason, jsonb_build_object('share', round(s.a), 'rest', round(s.b))) from s where s.p >= $1 having bool_or(s.reason <> 'other'))) end $q$, cond) into j using k;
  return j;
end $$;
revoke execute on function public.platform_reason(text, text, text, text) from public, anon, authenticated;

-- ---------------------------------------------------------------- 3. Çözüm seçenekleri ve öncelik
-- Öncelik puanı (RICE): erişim (etkilenen hesabın yüzdesi) × etki (0,5-3) × güven (0,5-1) / iş yükü (1 küçük, 2 orta, 4 büyük)
create or replace function public.platform_rice(p_n numeric, p_base numeric, p_impact numeric, p_confidence numeric, p_effort numeric)
returns jsonb language sql immutable set search_path = '' as $$
  select jsonb_build_object('reach', q.r, 'impact', p_impact, 'confidence', p_confidence, 'effort', p_effort, 'score', round(q.r * p_impact * p_confidence / p_effort))
    from (select round(100 * least(1, p_n / nullif(greatest(p_base, p_n), 0))) as r) q where p_n > 0
$$;
revoke execute on function public.platform_rice(numeric, numeric, numeric, numeric, numeric) from public, anon, authenticated;

-- Konu başına içerik ve gelir fikri. Gelir fikri denenecek varsayımdır; paket bütün ailelere aynı biçimde sunulur, zorlanan çocuğa göre satış yapılmaz.
create or replace function public.platform_offers()
returns table (topic text, content text, offer text)
language sql immutable set search_path = '' as $$
  values
    ('screen', 'Ekranı bırakma için 3 adımlık hazır rutin', 'Premium: haftalık ekran süresi planı ve aile sözleşmesi şablonu'),
    ('care', 'Resimli diş, el ve yüz yıkama adımları', 'Marka iş birliği: diş fırçalama serisi (çocuğa reklam yok, ebeveyne sunulur)'),
    ('move', 'Yaşa göre 5 dakikalık hareket adımları', 'Premium: aylık aile hareket serisi'),
    ('homework', 'Ödeve başlama rutini: masa, malzeme, 10 dakika', 'Premium: sınav haftası planlayıcısı; okul paketine eklenebilir'),
    ('reading', 'Günde 10 dakika okuma serisi', 'Yayınevi iş birliği: aylık kitap listesi'),
    ('school', 'Akşamdan çanta hazırlama rutini', 'Okul paketi: sınıfla ortak hazırlık rutini'),
    ('pet', 'Hayvan ve bitki bakımı için haftalık adımlar', null),
    ('tidy', 'Odayı 3 küçük parçaya bölen toplama rutini', 'Premium: oda toplama serisi ve basılabilir çizelge'),
    ('chores', 'Yaşa göre ev işi listesi', 'Premium: kardeşler arası iş paylaşımı planı'),
    ('dressing', 'Sabah çıkış rutini: süreli ve resimli', 'Premium: sabah planı ve widget'),
    ('food', 'Sofrada kalma ve yeni tat deneme adımları', 'Premium: haftalık aile sofrası planı'),
    ('sleep', '4 adımlık yatma rutini', 'Premium: sesli hikâyeyle biten yatma serisi'),
    ('calm', 'Nefes ve duygu adını söyleme adımları', 'Premium: duygular ders serisi (uzman hazırlar)'),
    ('plan', 'Haftayı birlikte planlama rutini', 'Premium: harçlık ve hedef planlayıcısı'),
    ('social', 'Kardeşle paylaşma ve teşekkür adımları', 'Premium: aile etkinlik takvimi'),
    ('create', 'Haftalık yaratıcı etkinlik listesi', 'Moyo Oyun: etkinlikle açılan kostüm serisi')
$$;
revoke execute on function public.platform_offers() from public, anon, authenticated;

create or replace function public.platform_options(p_topic text, p_reason text)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_agg(jsonb_build_object('type', q.t, 'text', q.x || case when q.t = 'training' and not public.platform_training_on() then ' (eğitim özelliği kapalı; önce açılması gerekir)' else '' end,
                                      'effort', case when q.t = 'training' and not public.platform_training_on() then 4 else q.e end, 'team', q.w) order by q.o) from (
    select * from (values
      (1, 'hard', 'function', 'Üst üste yapılamayan adımda "ikiye böl" önerisi göster', 2, 'Moyo'),
      (2, 'hard', 'training', 'Ebeveyne "adımı küçültme" kısa dersini öner', 1, 'Moyo'),
      (1, 'no_time', 'function', 'Rutini boş güne ya da saate taşımayı tek dokunuşla sun', 2, 'Moyo'),
      (2, 'no_time', 'content', 'Aynı rutinin 5 dakikalık kısa sürümünü ekle', 1, 'Moyo'),
      (1, 'did_not_want', 'function', 'Çocuğa iki adım arasında seçim yaptır', 2, 'Moyo Oyun'),
      (2, 'did_not_want', 'content', 'Bu konuya özel yeni ödül ve ada eşyası dene', 2, 'Moyo Oyun'),
      (1, 'silent', 'function', 'Hatırlatmayı rutinin saatine yaklaştır', 1, 'Moyo'),
      (2, 'silent', 'function', 'Akşam tek dokunuşla "bugün ne oldu" sorusu dene', 2, 'Moyo')) v(o, r, t, x, e, w) where v.r = p_reason
    union all select 3, null, 'content', f.content || ' ekle', 1, 'Moyo' from public.platform_offers() f where f.topic = p_topic
    union all select 4, null, 'clinic', 'Bu konuyu Moyo Mercek''te rutin önerisi olarak öne çıkar', 1, 'Moyo Mercek' where p_topic is not null
    union all select 5, null, 'revenue', f.offer, 4, 'Koordinatör' from public.platform_offers() f where f.topic = p_topic and f.offer is not null) q(o, r, t, x, e, w)
$$;
revoke execute on function public.platform_options(text, text) from public, anon, authenticated;

create or replace function public.platform_base(p_app text)
returns numeric language sql stable security definer set search_path = '' as $$
  select count(distinct coalesce(p.family_id, d.user_id))::numeric from public.activity_days d left join public.profiles p on p.id = d.user_id and d.app = 'parent'
   where d.app = p_app and d.day > (now() at time zone 'Europe/Istanbul')::date - 29
$$;
revoke execute on function public.platform_base(text) from public, anon, authenticated;

-- "Geride kalan grup" bulgusuna neden, seçenek ve öncelik ekler (insight_engine_run çağırır)
create or replace function public.platform_advice(p_metric text, p_dim text, p_val text, p_dim2 text, p_val2 text, p_people integer, p_gap numeric, p_strong boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare topic text; r jsonb; o jsonb; base numeric; e numeric := 2; why text;
begin
  topic := nullif(case when p_dim = 'topic' then p_val when p_dim2 = 'topic' then p_val2 end, 'other');
  if p_metric in ('routine_rate', 'declined_rate') then
    r := public.platform_reason(p_dim, p_val, p_dim2, p_val2);
    o := public.platform_options(topic, r ->> 'main');
    why := case r ->> 'main' when 'hard' then 'Öne çıkan neden: adım zor geliyor.' when 'no_time' then 'Öne çıkan neden: vakit yetmiyor.'
             when 'did_not_want' then 'Öne çıkan neden: çocuk istemiyor.' when 'silent' then 'Öne çıkan neden: adıma hiç cevap verilmiyor, unutuluyor olabilir.' end;
    e := coalesce((select min((x ->> 'effort')::numeric) from jsonb_array_elements(o) x), 2);
  end if;
  if p_metric not in ('clinic_active') then base := public.platform_base('parent'); end if;
  return jsonb_strip_nulls(jsonb_build_object('why', why, 'options', o,
    'rice', public.platform_rice(p_people, base, case when p_gap >= 25 then 3 when p_gap >= 15 then 2 when p_gap >= 8 then 1 else 0.5 end, case when p_strong then 1 else 0.8 end, e)));
end $$;
revoke execute on function public.platform_advice(text, text, text, text, text, integer, numeric, boolean) from public, anon, authenticated;

-- ---------------------------------------------------------------- 4. Gece kuralları
insert into public.insight_rules (key, label, category, min_n, note, sort) values
  ('platform_gem', 'Az bulunan ama bırakılmayan işlev', 'product', 20, 'Ailelerin ya da uzmanların %40''ından azı kullanıyor, kullananın yarısından çoğu iki hafta sonra yine kullanıyor (en az {n} kullanan)', 230),
  ('platform_drop', 'Denenip bırakılan işlev', 'product', 20, 'Çok kişi deniyor, yarısından azı iki hafta sonra dönüyor (en az {n} kullanan)', 231),
  ('platform_fade', 'Kullanımı azalan işlev', 'risk', 20, 'Son 28 günde kullanan oranı önceki 28 güne göre en az 5 puan düştü (en az {n} kullanan)', 232),
  ('platform_unused', 'Neredeyse hiç kullanılmayan işlev', 'product', 100, 'Girenlerin %5''inden azı kullanıyor (en az {n} etkin hesap)', 233),
  ('platform_value', 'Satın almayla birlikte görülen işlev', 'revenue', 20, 'Bu işlevi kullananlar, aynı sıklıkta giren ötekilerden daha çok satın alıyor (en az {n} kullanan)', 325),
  ('platform_demand', 'Çok kurulan rutin konusu', 'revenue', 30, 'Ailelerin en çok rutin kurduğu üç konu: paket ve iş birliği adayı (en az {n} aile)', 326),
  ('platform_behavior', 'Artan davranış kaydı', 'product', 20, 'Bir yaş grubunda ya da gün bölümünde ebeveynin davranış kaydı arttı; davranış anahtarı açıkken (en az {n} aile)', 234)
on conflict (key) do update set label = excluded.label, category = excluded.category, note = excluded.note, sort = excluded.sort;

create or replace function public.platform_rule_run(p_rule text, p_min integer)
returns void language plpgsql security definer set search_path = '' as $$
declare a text; r record; k integer := greatest(p_min, public.analysis_min_cell()); base numeric; who text; whom text; tm text; idle text[]; idle_base integer; e date := (now() at time zone 'Europe/Istanbul')::date - 1;
begin
  if p_rule in ('platform_gem', 'platform_drop', 'platform_fade', 'platform_unused', 'platform_value') then
    foreach a in array array['parent', 'clinic'] loop
      who := case a when 'parent' then 'aile' else 'uzman' end; whom := case a when 'parent' then 'aileler' else 'uzmanlar' end; tm := case a when 'parent' then 'Moyo' else 'Moyo Mercek' end; idle := '{}'; idle_base := 0;
      perform public.platform_load(a);
      for r in select m.* from public.platform_map(a) m where m.place <> 'off' loop
        if p_rule = 'platform_gem' and r.place = 'gem' and r.users >= k and r.base >= 50 then
          perform public.insight_put(p_rule, a || ':' || r.key, 'medium', format('"%s" az bulunuyor ama bulan bırakmıyor', r.label),
            format('Giren %s içinde kullanan oranı %%%s. Kullananlardan iki hafta sonra yine kullanan oranı %%%s.', whom, r.reach, r.again),
            'Bu işlevi ana ekranda ya da ilk haftada görünür yap.', jsonb_build_object('Kullanan ' || who, r.users / 5 * 5 || '+'), r.users, least(40, r.again - r.reach), 'analiz/islev/' || a,
            jsonb_build_object('team', tm, 'steps', jsonb_build_array('Ana ekrana tek satırlık tanıtım koy', 'Dört hafta sonra kullanan oranına yeniden bak'),
              'options', jsonb_build_array(jsonb_build_object('type', 'function', 'text', 'Ana ekranda kısa yol ya da tek kart', 'effort', 1, 'team', tm),
                                           jsonb_build_object('type', 'revenue', 'text', 'Bağlılık yüksek: üyelik ekranında öne çıkan özellik olarak dene', 'effort', 1, 'team', tm)),
              'rice', public.platform_rice(r.base - r.users, r.base, 1, 0.8, 1)));
        elsif p_rule = 'platform_drop' and r.place = 'drop' and r.users >= k then
          perform public.insight_put(p_rule, a || ':' || r.key, 'medium', format('"%s" deneniyor ama sürmüyor', r.label),
            format('Giren %s içinde kullanan oranı %%%s. Kullananlardan iki hafta sonra dönen oranı yalnız %%%s.', whom, r.reach, r.again),
            'İlk kullanımdan sonra ne olduğuna bak ve ikinci kullanım için bir neden koy.', jsonb_build_object('Kullanan ' || who, r.users / 5 * 5 || '+'), r.users, least(40, 50 - r.again), 'analiz/islev/' || a,
            jsonb_build_object('team', tm, 'steps', jsonb_build_array('İşlevi baştan sona kendin dene, takılınan yeri yaz', 'Tek bir sadeleştirme yap'),
              'options', jsonb_build_array(jsonb_build_object('type', 'function', 'text', 'İlk kullanımın sonucunu göster ve sıradaki adımı öner', 'effort', 2, 'team', tm)),
              'rice', public.platform_rice(r.users, r.base, 2, 0.8, 2)));
        elsif p_rule = 'platform_fade' and r.users >= k and r.move_p < 0.01 and r.reach <= r.prev - 5 then
          perform public.insight_put(p_rule, a || ':' || r.key, case when r.prev - r.reach >= 15 then 'high' else 'medium' end, format('"%s" kullanımı azaldı', r.label),
            format('Giren %s içinde kullanan oranı son 28 günde %%%s, önceki 28 günde %%%s.', whom, r.reach, r.prev),
            'Bu dönemde değişen sürümü ve ekranı kontrol et.', jsonb_build_object('Kullanan ' || who, r.users / 5 * 5 || '+'), r.users, least(40, r.prev - r.reach), 'analiz/islev/' || a,
            jsonb_build_object('team', tm, 'strength', case when r.move_p < 0.001 then 'strong' else 'medium' end, 'steps', jsonb_build_array('Ekranın yerinin ya da adının değişip değişmediğine bak', 'Son sürümde işlevi dene'),
              'rice', public.platform_rice(r.base * (r.prev - r.reach) / 100, r.base, 2, 1, 1)));
        elsif p_rule = 'platform_unused' and r.base >= greatest(k, 100) and coalesce(r.reach, 0) < 5 and r.key not in ('done', 'approve', 'game', 'routine', 'client') then
          idle := idle || r.label; idle_base := greatest(idle_base, r.base);
        elsif p_rule = 'platform_value' and r.users >= k and r.buy_p < 0.005 and r.buy_gap >= 5 then
          perform public.insight_put(p_rule, a || ':' || r.key, 'medium', format('"%s" kullananlar daha çok satın alıyor', r.label),
            format('Aynı sıklıkta giren %s içinde, bu işlevi kullananlarda satın alma %s puan daha yüksek. Bu bir birliktelik; neden olduğunu ancak deneme gösterir.', case a when 'parent' then 'aileler' else 'uzmanlar' end, r.buy_gap),
            'Üyelik tanıtımını bu işlevin yanında dene ve sonucu ölç.', jsonb_build_object('Kullanan ' || who, r.users / 5 * 5 || '+'), r.users, least(40, r.buy_gap), 'analiz/islev/' || a,
            jsonb_build_object('team', tm,   -- kanıt birliktelik içindir, faydası varsayımdır: "kanıt güçlü" yazmaz
              'options', jsonb_build_array(jsonb_build_object('type', 'revenue', 'text', 'Bu işlevin gelişmiş hâlini Premium ya da Pro''da dene', 'effort', 2, 'team', tm),
                                           jsonb_build_object('type', 'function', 'text', 'İlk haftada bu işlevi bir kez denet', 'effort', 1, 'team', tm)),
              'rice', public.platform_rice(r.base - r.users, r.base, 2, 0.5, 1)));
        end if;
      end loop;
      if cardinality(idle) > 0 then   -- tek öneri: liste
        perform public.insight_put(p_rule, a, 'low', format('%s: %s işlev neredeyse hiç kullanılmıyor', tm, cardinality(idle)),
          format('Son 28 günde her birini giren %s içinde yüzde beşten azı kullandı: %s. Önce ekranda bulunup bulunmadığına, sonra gerekli olup olmadığına bak.', whom, array_to_string(idle, ', ')),
          'Her biri için karar ver: görünür yap, başka ekranla birleştir ya da kaldır.', jsonb_build_object('Etkin ' || who, idle_base / 5 * 5 || '+'), idle_base, 5, 'analiz/islev/' || a,
          jsonb_build_object('team', tm, 'options', jsonb_build_array(jsonb_build_object('type', 'function', 'text', 'Ekranı sadeleştir: işlevi ilgili ekranın içine al', 'effort', 2, 'team', tm)),
            'rice', public.platform_rice(idle_base, idle_base, 0.5, 0.5, 2)));
      end if;
    end loop;

  elsif p_rule = 'platform_demand' then
    base := public.platform_base('parent');
    for r in select q.*, t.label, f.offer from (
               select w.topic, count(distinct w.who)::integer as p from public.analysis_wide('routine_rate', e - 27, e) w where w.topic <> 'other' group by 1) q
               join public.analysis_topics() t on t.key = q.topic join public.platform_offers() f on f.topic = q.topic
              where q.p >= k and f.offer is not null order by q.p desc, q.topic limit 3 loop
      perform public.insight_put(p_rule, r.topic, 'low', format('"%s" ailelerin en çok rutin kurduğu konulardan', r.label),
        format('Son 28 günde en az %s aile bu konuda rutin kullandı. İlgi var; ödeme isteği henüz ölçülmedi.', r.p / 5 * 5),
        'Paketi yapmadan önce ilgiyi ölç: üyelik ekranında "yakında" satırı ya da kısa anket dene.', jsonb_build_object('Aile', r.p / 5 * 5 || '+'), r.p, 10, 'analiz/konu/' || r.topic,
        jsonb_build_object('team', 'Koordinatör', 'steps', jsonb_build_array('İlgiyi küçük bir denemeyle ölç', 'İlgi yeterliyse paketi hazırla'),
          'options', public.platform_options(r.topic, null), 'rice', public.platform_rice(r.p, base, 1, 0.5, 4)));
    end loop;

  elsif p_rule = 'platform_behavior' and public.analysis_behavior_on() then   -- yazı okunmaz: yalnız sayı, yaş, gün bölümü ve şiddet
    base := public.platform_base('parent');
    for r in
      with w as materialized (select q.who, q.age_band, q.part, q.num, q.day > e - 28 as cur from public.analysis_wide('behavior_count', e - 55, e) q),
      x as (select w.who, d.dim, d.val, sum(w.num) filter (where w.cur) as n1, sum(w.num) filter (where not w.cur) as n0
              from w cross join lateral (values ('age_band', w.age_band), ('part', w.part)) d(dim, val) where d.val is not null group by 1, 2, 3),
      y as (select x.dim, x.val, count(*) filter (where x.n1 > 0)::integer as p1, count(*) filter (where x.n0 > 0)::integer as p0, sum(coalesce(x.n1, 0)) as n1, sum(coalesce(x.n0, 0)) as n0,
                   sum(coalesce(x.n1, 0) - coalesce(x.n0, 0)) / nullif(sqrt(sum((coalesce(x.n1, 0) - coalesce(x.n0, 0)) ^ 2)), 0) as z from x group by 1, 2)
      select y.*, case y.val when 'K' then '5 yaş ve altı' when 'A' then '6-8 yaş' when 'B' then '9-12 yaş' when 'C' then '13 yaş ve üstü'
                             when 'morning' then 'sabah saatleri' when 'noon' then 'öğle saatleri' when 'evening' then 'akşam saatleri' when 'night' then 'gece' end as label
        from y where y.p1 >= k and y.p0 >= 10 and y.n0 >= 10 and y.n1 >= 1.25 * y.n0 and y.z >= 3 order by y.z desc, y.dim, y.val limit 1
    loop
      perform public.insight_put(p_rule, r.dim || ':' || r.val, 'medium', format('Davranış kaydı en çok burada arttı: %s', r.label),
        format('Son 28 günde kayıt sayısı önceki döneme göre yaklaşık %%%s arttı. Kayıt artışı, davranışın arttığını tek başına göstermez; daha çok kayıt tutuluyor da olabilir.', round(100 * (r.n1 / r.n0 - 1) / 5) * 5),
        'Bu gruba uygun hazır rutin öner.', jsonb_build_object('Aile', r.p1 / 5 * 5 || '+'), r.p1, 20, 'analiz/konu',
        jsonb_build_object('team', 'Moyo', 'options', jsonb_build_array(jsonb_build_object('type', 'content', 'text', 'Bu gruba uygun hazır rutin ekle', 'effort', 2, 'team', 'Moyo'),
            jsonb_build_object('type', 'function', 'text', 'Kayıt ekranına sabit konu seçimi ekle; hangi konunun arttığı ancak böyle görülür', 'effort', 2, 'team', 'Moyo')),
          'rice', public.platform_rice(r.p1, base, 1, 0.8, 2)));
    end loop;
  end if;
end $$;
revoke execute on function public.platform_rule_run(text, integer) from public, anon, authenticated;

-- ---------------------------------------------------------------- 5. Haftalık konu kaydı (ileride öneri sisteminin kaynağı)
create table if not exists public.platform_signals (
  week date not null,
  topic text not null,
  age_band text not null default '',        -- '' = bütün yaşlar
  people integer not null check (people >= 10),   -- 5'e aşağı yuvarlanmış aile sayısı
  rate integer not null check (rate between 0 and 100),
  rest integer not null check (rest between 0 and 100),
  state text not null check (state in ('behind', 'ahead', 'same')),
  reason text check (reason in ('hard', 'no_time', 'did_not_want', 'silent')),
  created_at timestamptz not null default now(),
  primary key (week, topic, age_band)
);
alter table public.platform_signals enable row level security;
revoke all on public.platform_signals from public, anon, authenticated;

-- Konu × yaş: son 28 gün; ötekilerle karşılaştırma. Çok sayıda karşılaştırma olduğu için p sınırı Benjamini-Hochberg ile.
-- Küçük kutu gizleme. Girdi pg_temp.tw (r satır, c sütun, who aile); çıktı pg_temp.tc (r, c, people, hid).
-- Her kutu ayrı ayrı en az k aile ister. Satır ya da sütun toplamından çıkarılarak bulunabilecek gizli kutu kalmasın diye,
-- gizliler tek başınaysa ya da birlikte k aileden azsa en küçük görünen kutu da gizlenir.
create or replace function public.platform_hide(k integer)
returns void language plpgsql security definer set search_path = '' as $$
declare i integer;
begin
  drop table if exists pg_temp.tc;
  create temp table tc on commit drop as select w.r, w.c, count(distinct w.who)::integer as people, count(distinct w.who) < k as hid from pg_temp.tw w group by 1, 2;
  for i in 1..100 loop
    with hw as materialized (select w.r, w.c, w.who from pg_temp.tc x join pg_temp.tw w on w.r = x.r and w.c = x.c where x.hid),
    g as (select 'r' as axis, x.r as v, count(*) filter (where x.hid) as h, (select count(distinct hw.who) from hw where hw.r = x.r) as hp, count(*) filter (where not x.hid) as vis from pg_temp.tc x group by x.r
          union all
          select 'c', x.c, count(*) filter (where x.hid), (select count(distinct hw.who) from hw where hw.c = x.c), count(*) filter (where not x.hid) from pg_temp.tc x group by x.c),
    pick as (select y.r, y.c from g join lateral (select x.r, x.c from pg_temp.tc x where not x.hid and case g.axis when 'r' then x.r = g.v else x.c = g.v end order by x.people, x.r, x.c limit 1) y on true
              where g.vis > 0 and g.h > 0 and (g.h = 1 or g.hp < k))
    update pg_temp.tc x set hid = true from pick p where x.r = p.r and x.c = p.c;
    exit when not found;
  end loop;
end $$;
revoke execute on function public.platform_hide(integer) from public, anon, authenticated;

-- Konu, konu × yaş ve konu × gün bölümü. 10 aileden az konu "Konusu bulunamayan"a katılır (o da küçükse en küçük görünen konu da).
create or replace function public.platform_topic_scan()
returns table (topic text, age_band text, part text, people integer, rate numeric, rest numeric, obs numeric, state text)
language plpgsql security definer set search_path = '' as $$
declare e date := date_trunc('week', now() at time zone 'Europe/Istanbul')::date - 1;   -- son 4 tam hafta: Sayılar ve Öneriler ile aynı dönem
  k integer := public.analysis_min_cell(); n integer;
begin
  perform public.analysis_load('routine_rate', e - 55, e, e - 55, e - 27);
  update pg_temp.ax x set topic = 'other' where x.topic <> 'other' and not x.topic in (select q.topic from pg_temp.ax q where q.per = 1 and q.topic is not null group by 1 having count(distinct q.who) >= k);
  select count(distinct x.who) into n from pg_temp.ax x where x.per = 1 and x.topic = 'other';
  if n between 1 and k - 1 then
    update pg_temp.ax x set topic = 'other' where x.topic = (select q.topic from pg_temp.ax q where q.per = 1 and q.topic <> 'other' group by 1 order by count(distinct q.who), 1 limit 1);
  end if;
  drop table if exists pg_temp.tw;
  create temp table tw on commit drop as
    select distinct x.topic || '|a' as r, 'a|' || coalesce(x.age_band, '?') as c, x.who from pg_temp.ax x where x.per = 1
    union select distinct x.topic || '|p', 'p|' || coalesce(x.part, '?'), x.who from pg_temp.ax x where x.per = 1;
  perform public.platform_hide(k);
  return query
    with s as (select x.*, public.stat_p((x.rate - x.rest) / nullif(x.se, 0)) as p from public.analysis_gap_scan(array['topic'], array['topic|age_band', 'topic|part']) x where x.people >= k and x.others >= k),
    o as (select s.*, row_number() over (order by s.p) as rn, count(*) over () as c from s where s.obs >= 50 and s.people >= 15),
    lim as (select max(o.p) as p from o where o.p <= 0.05 * o.rn / o.c)
    select s.val, case when s.dim2 = 'age_band' then s.val2 end, case when s.dim2 = 'part' then s.val2 end, s.people, round(s.rate), round(s.rest), s.obs,
           case when s.obs >= 50 and s.people >= 15 and s.p <= (select lim.p from lim) and abs(s.rate - s.rest) >= 8 then case when s.rate < s.rest then 'behind' else 'ahead' end else 'same' end
      from s where coalesce(s.dim2, '') = ''
         or exists (select 1 from pg_temp.tc x where not x.hid and x.r = s.val || case s.dim2 when 'age_band' then '|a' else '|p' end and x.c = case s.dim2 when 'age_band' then 'a|' else 'p|' end || s.val2);
end $$;
revoke execute on function public.platform_topic_scan() from public, anon, authenticated;

create or replace function public.platform_signals_save()
returns integer language plpgsql security definer set search_path = '' as $$
declare w date := date_trunc('week', now() at time zone 'Europe/Istanbul')::date; n integer;
begin
  drop table if exists pg_temp.ts;
  create temp table ts on commit drop as select * from public.platform_topic_scan() x where x.part is null and x.topic <> 'other';
  delete from public.platform_signals s where s.week = w or s.week < w - 400;
  insert into public.platform_signals (week, topic, age_band, people, rate, rest, state, reason)
    select w, t.topic, coalesce(t.age_band, ''), t.people / 5 * 5, t.rate, t.rest, t.state,
           case when t.state = 'behind' then public.platform_reason('topic', t.topic, case when t.age_band is not null then 'age_band' end, t.age_band) ->> 'main' end from pg_temp.ts t;
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.platform_signals_save() from public, anon, authenticated;

-- ---------------------------------------------------------------- 6. Panel (yalnız sahip)
create or replace function public.admin_platform(p_app text)
returns jsonb language plpgsql security definer set search_path = '' set statement_timeout = '50s' as $$
declare k integer := public.analysis_min_cell(); b integer; res jsonb; e date := (now() at time zone 'Europe/Istanbul')::date - 1;
begin
  perform public.admin_require(array['owner']);
  perform public.analysis_gate();
  if p_app is null or p_app not in ('parent', 'clinic') then raise exception 'Geçersiz istek'; end if;
  perform public.platform_load(p_app);
  select count(*) into b from pg_temp.pb x where x.a1 > 0;
  select coalesce(jsonb_agg(jsonb_build_object('key', m.key, 'label', m.label, 'kind', m.kind, 'needs', m.needs, 'place', m.place, 'people', m.users / 5 * 5, 'reach', m.reach, 'prev', m.prev,
           'moved', coalesce(m.move_p < 0.01 and abs(m.reach - m.prev) >= 5, false), 'again', m.again, 'days', m.days,
           'stay', case when m.stay_p < 0.01 and abs(m.stay_gap) >= 5 then m.stay_gap end, 'buy', case when m.buy_p < 0.01 and abs(m.buy_gap) >= 5 then m.buy_gap end)
           || case when m.place = 'off' then '{"people":null,"reach":null,"prev":null,"moved":false,"again":null,"days":null,"stay":null,"buy":null}'::jsonb else '{}'::jsonb end order by m.sort), '[]'::jsonb)
    into res from public.platform_map(p_app) m;
  return jsonb_build_object('app', p_app, 'from', e - 27, 'to', e, 'min_cell', k, 'enough', b >= k, 'people', case when b >= k then b / 5 * 5 end, 'functions', res,
    -- kullanım genişliği: önceki 28 günde kaç ayrı işlev kullandı → son 28 günde hâlâ giriyor mu
    'breadth', coalesce((select jsonb_agg(jsonb_build_object('n', q.g, 'people', case when q.p >= k then q.p / 5 * 5 end, 'stay', case when q.p >= k then round(100.0 * q.s / q.p) end) order by q.g) from (
      select case when c.n <= 1 then '1' when c.n <= 3 then '2-3' when c.n <= 5 then '4-5' else '6+' end as g, count(*) as p, count(*) filter (where c.a1 > 0) as s
        from (select x.who, x.a1, coalesce(f.n, 0) as n from pg_temp.pb x left join (select v.who, count(distinct v.fn) as n from pg_temp.pf v where v.day <= e - 28 group by 1) f on f.who = x.who where x.a0 > 0) c group by 1) q), '[]'::jsonb));
end $$;
revoke execute on function public.admin_platform(text) from public, anon;
grant execute on function public.admin_platform(text) to authenticated;

-- İşlev × grup: grubun kaçta kaçı kullanıyor. Satırda tek hücre gizliyse en küçük görünen de gizlenir.
create or replace function public.admin_platform_groups(p_app text, p_by text)
returns jsonb language plpgsql security definer set search_path = '' set statement_timeout = '50s' as $$
declare k integer := public.analysis_min_cell(); res jsonb; e date := (now() at time zone 'Europe/Istanbul')::date - 1;
begin
  perform public.admin_require(array['owner']);
  perform public.analysis_gate();
  if p_app is null or p_app not in ('parent', 'clinic') or p_by is null or not p_by = any (case p_app when 'parent' then array['tenure', 'kids', 'linked'] else array['tenure'] end) then raise exception 'Geçersiz istek'; end if;
  perform public.platform_load(p_app);
  execute format($q$
    with b as (select x.who, x.linked, x.%1$I as s from pg_temp.pb x where x.a1 > 0),
    f as (select * from public.platform_functions() q where q.app = $1 and not ($3 = 'linked' and q.needs is not null)),
    c as (select f.key, f.sort, b.s, count(*) as n, count(*) filter (where exists (select 1 from pg_temp.pf p where p.who = b.who and p.fn = f.key and p.day > $4 - 28)) as u from f join b on f.needs is null or b.linked = 'yes' where not public.platform_closed(f.key) group by 1, 2, 3),
    h as (select c.*, (c.u < $2 or c.n < $2) as hid from c),
    r as (select h.*, count(*) filter (where h.hid) over (partition by h.key) as hc, row_number() over (partition by h.key order by h.hid, h.u, h.s) as rn from h)
    select jsonb_agg(jsonb_build_object('fn', r.key, 'g', r.s, 'reach', case when r.hid or (r.hc = 1 and r.rn = 1) then null else round(100.0 * r.u / r.n) end) order by r.sort, r.s) from r $q$, p_by) into res using p_app, k, p_by, e;
  return jsonb_build_object('app', p_app, 'by', p_by, 'cells', coalesce(res, '[]'::jsonb));
end $$;
revoke execute on function public.admin_platform_groups(text, text) from public, anon;
grant execute on function public.admin_platform_groups(text, text) to authenticated;

-- Konu kartları. Rutin: tamamlama, ötekilerle fark, zorlanan yaş ve gün bölümü, neden, seçenekler. Davranış: yalnız kayıt sayısı ve yön.
create or replace function public.admin_platform_topics()
returns jsonb language plpgsql security definer set search_path = '' set statement_timeout = '50s' as $$
declare k integer := public.analysis_min_cell(); e date := date_trunc('week', now() at time zone 'Europe/Istanbul')::date - 1; res jsonb; beh jsonb; allp integer;
begin
  perform public.admin_require(array['owner']);
  perform public.analysis_gate();
  drop table if exists pg_temp.ts, pg_temp.pr;
  create temp table ts on commit drop as select * from public.platform_topic_scan();
  select count(distinct x.who) into allp from pg_temp.ax x where x.per = 1;
  select coalesce(jsonb_agg(jsonb_build_object('topic', t.topic, 'people', t.people / 5 * 5, 'reach', round(100.0 * t.people / nullif(allp, 0)), 'rate', t.rate, 'rest', t.rest, 'state', t.state, 'prev', p.v,
           'cells', (select coalesce(jsonb_agg(jsonb_build_object('age_band', c.age_band, 'part', c.part, 'rate', c.rate, 'people', c.people / 5 * 5, 'state', c.state)
                                               order by c.age_band, c.part), '[]'::jsonb) from pg_temp.ts c where c.topic = t.topic and (c.age_band is not null or c.part is not null)),
           'why', w.j, 'options', public.platform_options(nullif(t.topic, 'other'), w.j ->> 'main')) order by t.people desc, t.topic), '[]'::jsonb) into res
    from pg_temp.ts t
    left join lateral (select case when count(distinct x.who) >= k then round(100 * sum(x.n) / nullif(sum(x.d), 0)) end as v from pg_temp.ax x where x.per = 0 and x.topic = t.topic) p on true
    left join lateral (select public.platform_reason('topic', t.topic) as j) w on true
   where t.age_band is null and t.part is null;
  if public.analysis_behavior_on() then   -- yalnız sayı: yaş, gün bölümü ve şiddet; yazı okunmaz
    drop table if exists pg_temp.bh, pg_temp.tw;
    create temp table bh on commit drop as
      select w.who, w.day > e - 28 as cur, coalesce(w.age_band, '?') as a, coalesce(w.part, '?') as p, w.kind in ('4', '5') as hi, w.num from public.analysis_wide('behavior_count', e - 55, e) w;
    create temp table tw on commit drop as select distinct 'age_band' as r, b.a as c, b.who from pg_temp.bh b where b.cur union select distinct 'part', b.p, b.who from pg_temp.bh b where b.cur;
    perform public.platform_hide(k);
    select jsonb_build_object('people', q.p / 5 * 5, 'records', round(q.n / 5) * 5, 'strong', round(100 * q.hi / q.n),
             'prev', (select case when count(distinct b.who) >= k then round(sum(b.num) / 5) * 5 end from pg_temp.bh b where not b.cur),
             'cells', (select coalesce(jsonb_agg(jsonb_build_object('dim', x.r, 'val', x.c, 'people', x.people / 5 * 5, 'records', round(v.n / 5) * 5, 'strong', round(100 * v.hi / v.n)) order by x.r, x.c), '[]'::jsonb)
                         from pg_temp.tc x join lateral (select sum(b.num) as n, coalesce(sum(b.num) filter (where b.hi), 0) as hi from pg_temp.bh b where b.cur and case x.r when 'part' then b.p else b.a end = x.c) v on true
                        where not x.hid and x.c <> '?'))
      into beh from (select count(distinct b.who) as p, sum(b.num) as n, coalesce(sum(b.num) filter (where b.hi), 0) as hi from pg_temp.bh b where b.cur) q where q.p >= k;
    beh := coalesce(beh, '{"people": null}'::jsonb);
  end if;
  return jsonb_build_object('from', e - 27, 'to', e, 'min_cell', k, 'names', public.analysis_topics_on(),
    'legal', coalesce((select (c.value -> 'topics_routine_legal') = 'true'::jsonb from public.app_config c where c.key = 'analysis'), false),
    'labels', (select jsonb_object_agg(x.key, x.label) from public.analysis_topics() x), 'routines', res, 'behaviors', beh);
end $$;
revoke execute on function public.admin_platform_topics() from public, anon;
grant execute on function public.admin_platform_topics() to authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
