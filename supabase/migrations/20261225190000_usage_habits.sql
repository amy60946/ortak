-- =====================================================================
-- Kullanım alışkanlıkları (Oguz, 25 Aralık 2026: "En çok kullanılan ... yetersiz olacağını düşünüyorum ... ebeveynin rutin kullanma
--   trendini, rutinlerden hangilerinin öne çıktığını, gelişim sekmesinin ne sıklıkla bakıldığını görebilmek istiyorum").
-- Her uygulama için: kaç hesap kullanıyor (yaygınlık), kullanan ne kadar kullanıyor (derinlik), haftada kaç gün (sıklık), tekrar geliyor mu,
--   12 haftalık gidiş, önceki döneme göre değişim, giriş düzeni (gün ve saat), ekrandan ekrana yol. Moyo'da ayrıca rutin kullanma gidişi.
-- Hesap = Moyo'da aile, Moyo Oyun'da çocuk, Moyo Mercek'te uzman. 10 hesaptan küçük hiçbir sayı görünmez; kişi listesi yoktur.
-- Kayıtlar 21 Ekim 2026'dan beri tutuluyor; "yeni sayım" (cv 2) satırları uygulamalar yeni sayımı gönderince kendiliğinden dolar:
--   app.open olayında cv >= 2 gönderen hesaplar taban alınır; eski sürümde kalan hesap oranı düşürmez (akislar.md §9.2).
-- Önce 20261225181000_topic_data.sql. Tekrar çalıştırılabilir. Test: supabase/test/test_usage_habits.sql
-- =====================================================================

-- Sonuç önbelleği: yalnız toplamlar (kişi yok). Aynı gün ikinci açılışta yeniden hesaplanmaz.
create table if not exists public.usage_cache (
  app         text not null check (app in ('parent', 'child', 'clinic')),
  weeks       integer not null check (weeks in (4, 12)),
  sign        text not null,                      -- ayar imzası: eşik, konu anahtarı ya da kural sürümü değişirse eski sonuç kullanılmaz
  day         date not null,
  computed_at timestamptz not null default now(),
  result      jsonb not null,
  primary key (app, weeks)
);
alter table public.usage_cache enable row level security;
revoke all on public.usage_cache from anon, authenticated;

-- ---------------------------------------------------------------------
-- 1. Neler ölçülüyor. pattern olay adına bakar; danışan ekranında ad + ':' + sekme.
--    kind: screen = ekrana bakma · act = iş yapma · data = kendi tablolarımızdan. cv: hangi sayım sürümünden beri kaydediliyor
-- ---------------------------------------------------------------------
create or replace function public.usage_items()
returns table (sort integer, app text, grp text, key text, label text, kind text, cv integer, pattern text)
language sql immutable set search_path = '' as $$
  values
    (10, 'parent', 'Sekmeler', 'tab_me', 'Ben sekmesi', 'screen', 2, 'screen\.me'),
    (20, 'parent', 'Sekmeler', 'tab_expert', 'Uzmanım sekmesi', 'screen', 2, 'screen\.expert'),
    (30, 'parent', 'Sekmeler', 'tab_routines', 'Rutinler sekmesi', 'screen', 1, 'screen\.tasks'),
    (40, 'parent', 'Sekmeler', 'tab_progress', 'Gelişim sekmesi', 'screen', 1, 'screen\.progress'),
    (50, 'parent', 'Sekmeler', 'tab_family', 'Aile sekmesi', 'screen', 1, 'screen\.family'),
    (110, 'parent', 'Rutin', 'done', 'Çocuğun “Yaptım” demesi', 'data', 1, null),
    (120, 'parent', 'Rutin', 'approve', 'Rutin onaylama', 'act', 1, 'task\.review'),
    (130, 'parent', 'Rutin', 'parent_done', 'Ebeveynin kendisinin işaretlemesi', 'act', 1, 'task\.parent_done'),
    (140, 'parent', 'Rutin', 'review_screen', 'Onay ekranı', 'screen', 2, 'screen\.review'),
    (150, 'parent', 'Rutin', 'create', 'Yeni rutin ekleme', 'act', 1, 'task\.create'),
    (160, 'parent', 'Rutin', 'pack', 'Hazır rutin paketi ekleme', 'act', 1, 'routine\.(add|pack_accept)'),
    (170, 'parent', 'Rutin', 'details', 'Rutin ayrıntısına bakma', 'screen', 1, 'screen\.(task_details|routine)'),
    (180, 'parent', 'Rutin', 'chart', 'Rutin tablosu', 'screen', 2, 'screen\.routine_chart'),
    (190, 'parent', 'Rutin', 'delete', 'Rutin silme', 'act', 1, 'task\.delete'),
    (210, 'parent', 'Gelişim', 'week', 'Gelişim''de hafta değiştirme', 'act', 2, 'progress\.week'),
    (310, 'parent', 'Ödül', 'rewards', 'Ödüller ekranı', 'screen', 1, 'screen\.rewards'),
    (320, 'parent', 'Ödül', 'reward_ask', 'Çocuğun ödül istemesi', 'data', 1, null),
    (330, 'parent', 'Ödül', 'reward_give', 'Ödül verme ya da karar', 'act', 1, 'reward\.(give|decide)'),
    (340, 'parent', 'Ödül', 'gift', 'Hediye ve taş', 'act', 1, 'gift\.send|stones\.deduct'),
    (410, 'parent', 'Davranış', 'observe', 'Davranış ve gözlem kaydı', 'act', 1, 'observation\.create|incident\.report|behavior\.none'),
    (420, 'parent', 'Davranış', 'observe_screen', 'Gözlem ekranı', 'screen', 1, 'screen\.(observation|incident)'),
    (510, 'parent', 'Uzman', 'chat', 'Sohbet ekranı', 'screen', 1, 'screen\.chat'),
    (520, 'parent', 'Uzman', 'message', 'Uzmana mesaj yazma', 'act', 1, 'message\.send'),
    (530, 'parent', 'Uzman', 'care', 'Takip planı kaydı', 'act', 1, 'care\.log'),
    (540, 'parent', 'Uzman', 'care_screen', 'Takip planı ekranı', 'screen', 2, 'screen\.care_plan'),
    (545, 'parent', 'Uzman', 'report', 'Uzman raporu', 'screen', 2, 'screen\.report'),
    (550, 'parent', 'Uzman', 'session', 'Seans ve randevu', 'act', 1, 'session\.[a-z_]+'),
    (560, 'parent', 'Uzman', 'training', 'Uzmanın verdiği eğitim', 'act', 1, 'training\.[a-z_]+'),
    (570, 'parent', 'Uzman', 'link', 'Uzmana bağlanma', 'act', 1, 'code\.redeem|invite\.accept'),
    (610, 'parent', 'Diğer', 'lesson', 'Kısa dersler', 'act', 1, 'lesson\.[a-z_]+'),
    (620, 'parent', 'Diğer', 'game', 'Çocuğun Moyo Oyun''u açması', 'data', 1, null),
    (630, 'parent', 'Diğer', 'notifications', 'Bildirimler ekranı', 'screen', 1, 'screen\.notifications'),
    (640, 'parent', 'Diğer', 'push_open', 'Bildirimden açma', 'act', 1, 'notification\.open'),
    (650, 'parent', 'Diğer', 'reminders', 'Hatırlatma ayarı', 'act', 1, 'notification\.pref|child\.(push|reminders_[a-z]+)'),
    (660, 'parent', 'Diğer', 'invite', 'Davet etme', 'act', 1, 'invite\.(create|tell|code)|guest_pass\.share|referral\.redeem'),
    (670, 'parent', 'Diğer', 'plans', 'Üyelik ekranı', 'screen', 1, 'screen\.paywall'),
    (680, 'parent', 'Diğer', 'delete_account', 'Hesap silme ekranı', 'screen', 2, 'screen\.delete_account'),

    (10, 'child', 'Ekranlar', 'map', 'Ada', 'screen', 1, 'screen\.map'),
    (20, 'child', 'Ekranlar', 'tasks', 'Görevler ekranı', 'screen', 1, 'screen\.tasks'),
    (30, 'child', 'Ekranlar', 'home', 'Ev', 'screen', 1, 'screen\.(home|decorate)'),
    (40, 'child', 'Ekranlar', 'shop', 'Mağaza', 'screen', 1, 'screen\.shop'),
    (50, 'child', 'Ekranlar', 'wardrobe', 'Dolap', 'screen', 1, 'screen\.wardrobe'),
    (60, 'child', 'Ekranlar', 'garden', 'Bahçe', 'screen', 1, 'screen\.garden'),
    (70, 'child', 'Ekranlar', 'mail', 'Posta', 'screen', 1, 'screen\.mail'),
    (80, 'child', 'Ekranlar', 'album', 'Albüm ve günlük', 'screen', 1, 'screen\.(album|friend)'),
    (90, 'child', 'Ekranlar', 'cards', 'Kart oyunu ekranı', 'screen', 1, 'screen\.cards'),
    (95, 'child', 'Ekranlar', 'places', 'Festival ve deniz feneri', 'screen', 1, 'screen\.(festival|lighthouse)'),
    (110, 'child', 'Gerçek görev', 'done', '“Yaptım” deme', 'act', 1, 'task\.done'),
    (120, 'child', 'Gerçek görev', 'cant', '“Yapamam” deme', 'act', 1, 'task\.cant'),
    (130, 'child', 'Gerçek görev', 'reward', 'Ödül isteme', 'act', 1, 'act\.reward_requested'),
    (140, 'child', 'Gerçek görev', 'self', 'Kendi başlattığı rutin', 'act', 1, 'act\.self_started'),
    (210, 'child', 'Pofi''ye bakım', 'feed', 'Besleme', 'act', 1, 'act\.pet_fed'),
    (220, 'child', 'Pofi''ye bakım', 'wash', 'Yıkama', 'act', 1, 'act\.pet_washed'),
    (230, 'child', 'Pofi''ye bakım', 'play', 'Birlikte oynama ve okşama', 'act', 1, 'act\.(pet_played|pet_petted)'),
    (240, 'child', 'Pofi''ye bakım', 'tidy', 'Evi toplama', 'act', 1, 'act\.home_tidied'),
    (310, 'child', 'Oyun', 'mini', 'Küçük oyunlar', 'act', 1, 'act\.(minigames_played|swim_runs|coconuts_caught)'),
    (320, 'child', 'Oyun', 'runner', 'Koşu oyunu', 'act', 1, 'act\.runner_played'),
    (330, 'child', 'Oyun', 'cards_play', 'Kart oyunu', 'act', 1, 'act\.card_games_played'),
    (340, 'child', 'Oyun', 'quest', 'Oyun görevi ödülü alma', 'act', 1, 'quest\.claim'),
    (350, 'child', 'Oyun', 'buy', 'Coin harcama', 'act', 1, 'act\.item_bought'),
    (360, 'child', 'Oyun', 'wear', 'Giydirme', 'act', 1, 'act\.item_equipped'),
    (370, 'child', 'Oyun', 'garden_do', 'Bahçe işleri', 'act', 1, 'act\.(plants_watered|harvests|gathered)'),
    (380, 'child', 'Oyun', 'story', 'Ada hikâyesi (kulübe, ateş, taş, yolculuk)', 'act', 1, 'act\.(hut_built|fire_stoked|stone_placed|voyage_sent|voyage_done|lighthouse_lit|festival_lit)'),
    (390, 'child', 'Oyun', 'send_mail', 'Mektup gönderme', 'act', 1, 'act\.mail_sent'),

    -- cv 2 olanlar: Danışanlar ekranı eskiden açılışta her zaman yazılıyordu; Seanslar ve Danışan bilgileri telefonda hiç yazılmıyordu. Eski sürümle kıyaslanmaz.
    (10, 'clinic', 'Ana ekranlar', 'home', 'Danışanlar', 'screen', 2, 'screen\.home'),
    (15, 'clinic', 'Ana ekranlar', 'onboarding', 'Karşılama ve anket', 'screen', 2, 'screen\.onboarding'),
    (20, 'clinic', 'Ana ekranlar', 'calendar', 'Takvim', 'screen', 1, 'screen\.calendar'),
    (30, 'clinic', 'Ana ekranlar', 'notifications', 'Bildirimler', 'screen', 1, 'screen\.notifications'),
    (40, 'clinic', 'Ana ekranlar', 'library', 'Kütüphane', 'screen', 2, 'screen\.library'),
    (50, 'clinic', 'Ana ekranlar', 'settings', 'Ayarlar', 'screen', 2, 'screen\.settings'),
    (110, 'clinic', 'Danışan sekmeleri', 't_summary', 'Özet', 'screen', 1, 'screen\.client:summary'),
    (120, 'clinic', 'Danışan sekmeleri', 't_routine', 'Ev rutinleri', 'screen', 1, 'screen\.client:(routine|suggestions)'),
    (130, 'clinic', 'Danışan sekmeleri', 't_behaviors', 'Davranışlar', 'screen', 1, 'screen\.client:behaviors'),
    (140, 'clinic', 'Danışan sekmeleri', 't_goals', 'Takip planı', 'screen', 1, 'screen\.client:goals'),
    (150, 'clinic', 'Danışan sekmeleri', 't_sessions', 'Seanslar', 'screen', 2, 'screen\.client:sessions'),
    (160, 'clinic', 'Danışan sekmeleri', 't_notes', 'Notlar', 'screen', 1, 'screen\.client:notes'),
    (170, 'clinic', 'Danışan sekmeleri', 't_report', 'Rapor', 'screen', 1, 'screen\.client:report'),
    (180, 'clinic', 'Danışan sekmeleri', 't_training', 'Ebeveyn eğitimi', 'screen', 1, 'screen\.client:training'),
    (190, 'clinic', 'Danışan sekmeleri', 't_details', 'Danışan bilgileri', 'screen', 2, 'screen\.client:details'),
    (210, 'clinic', 'Yapılan iş', 'suggest', 'Rutin önerme', 'act', 1, 'suggestion\.(send|routine|pick|change|update)'),
    (220, 'clinic', 'Yapılan iş', 'plan', 'Takip planı yazma', 'act', 1, 'plan\.(goal|goal_note|module|package|publish|evaluate|routine_goal|template_apply|template_save)'),
    (230, 'clinic', 'Yapılan iş', 'behavior', 'Hedef davranış ekleme ve düzenleme', 'act', 1, 'behavior\.(add_open|suggest[a-z_]*|phase_link|archive)'),
    (240, 'clinic', 'Yapılan iş', 'session', 'Seans kaydı', 'act', 1, 'session\.[a-z_]+'),
    (250, 'clinic', 'Yapılan iş', 'prep', 'Seans hazırlığı', 'act', 1, 'prep\.[a-z_]+'),
    (260, 'clinic', 'Yapılan iş', 'report', 'Rapor yazdırma ve paylaşma', 'act', 1, 'report\.(print|share|note_copy)'),
    (270, 'clinic', 'Yapılan iş', 'trend', 'Davranış trendi', 'act', 1, '(report|summary)\.trend_[a-z]+'),
    (280, 'clinic', 'Yapılan iş', 'training', 'Eğitim verme', 'act', 1, 'training\.(create|modules|task|todo|remind|status)'),
    (290, 'clinic', 'Yapılan iş', 'rec', 'Moyo önerisini uygulama', 'act', 1, 'rec\.(accept|open)'),
    (310, 'clinic', 'Büyüme', 'invite', 'Aile davet etme', 'act', 1, 'invite\.(family|share|email)|starter\.invite'),
    (320, 'clinic', 'Büyüme', 'team', 'Ekip ve çalışma alanı', 'act', 1, 'team\.[a-z_]+|workspace\.[a-z_]+|invite\.team'),
    (330, 'clinic', 'Büyüme', 'membership', 'Üyelik ekranı', 'screen', 1, 'screen\.membership'),
    (340, 'clinic', 'Büyüme', 'plan_choose', 'Paket seçme', 'act', 1, 'membership\.choose')
$$;
revoke execute on function public.usage_items() from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 2. Ham satırlar (geçici tablolar)
--    ua: hesap × hafta (d = girilen gün) · uv: olay satırları · uk: hesap × hafta × öğe (d = gün, n = kez, f = ilk gün) · uc: yeni sayımı gönderen hesap ve ilk haftası
--    w = p_from'dan beri kaçıncı hafta. p_from pazartesi, p_to pazar; dönemler hep tam haftadır, bu yüzden günlük satır taşınmaz (hız).
-- ---------------------------------------------------------------------
create or replace function public.usage_load(p_app text, p_from date, p_to date)
returns void language plpgsql security definer set search_path = '' as $$
declare tz constant text := 'Europe/Istanbul'; a timestamptz := p_from::timestamp at time zone tz; b timestamptz := (p_to + 1)::timestamp at time zone tz;
begin
  drop table if exists pg_temp.uw, pg_temp.ua, pg_temp.uv, pg_temp.uk, pg_temp.uc;
  -- giriş kimliği -> hesap; ekip ve deneme hesapları dışarıda
  if p_app = 'parent' then
    create temp table uw on commit drop as
      with skip as materialized (select i.id from public.internal_accounts i where i.kind = 'family'
                                 union select p.family_id from public.profiles p join public.admin_users x on x.user_id = p.id where p.family_id is not null)
      select p.id as uid, p.family_id as who, (f.created_at at time zone tz)::date as since from public.profiles p join public.families f on f.id = p.family_id
       where p.family_id not in (select s.id from skip s);
  elsif p_app = 'child' then
    create temp table uw on commit drop as
      with skip as materialized (select i.id from public.internal_accounts i where i.kind = 'family'
                                 union select p.family_id from public.profiles p join public.admin_users x on x.user_id = p.id where p.family_id is not null)
      select c.user_id as uid, c.id as who, (c.created_at at time zone tz)::date as since from public.children c where c.user_id is not null and c.family_id not in (select s.id from skip s);
  else
    create temp table uw on commit drop as
      select c.id as uid, c.id as who, (c.created_at at time zone tz)::date as since from public.clinicians c where not public.is_internal('clinic', c.clinic_id);
  end if;
  create temp table uv on commit drop as
    with raw as materialized (
      select w.who, w.uid, w.since, (v.occurred_at at time zone tz) as at, case when v.event = 'screen.client' then v.event || ':' || coalesce(v.props ->> 'tab', '') else v.event end as nm, v.id,
             case when p_app = 'child' and jsonb_typeof(v.props -> 'n') = 'number' then least(greatest((v.props ->> 'n')::numeric, 1), 1000) else 1 end as n,   -- oyun aynı eylemi tek satırda n ile yazar
             case when v.event = 'app.open' and jsonb_typeof(v.props -> 'cv') = 'number' then (v.props ->> 'cv')::numeric end as cv
        from public.app_events v join pg_temp.uw w on w.uid = v.user_id
       where v.app = p_app and v.occurred_at >= a and v.occurred_at < b and v.created_at >= a - interval '1 hour' and (v.props -> 'sample') is distinct from 'true'::jsonb),
    -- Ziyaret üç uygulamada aynı kuralla burada bulunur: aynı hesabın iki kaydı arasında 30 dakikadan uzun ara varsa yeni ziyaret.
    -- Uygulamaların kendi oturum kimliği kullanılmaz (Moyo 60 saniye, Oyun 5 dakika sonra yeniliyor; kıyaslanamaz).
    gap as materialized (select r.*, coalesce(r.at - lag(r.at) over (partition by r.uid order by r.at, r.id) > interval '30 minutes', true) as fresh from raw r),
    vis as materialized (select g.*, count(*) filter (where g.fresh) over (order by g.uid, g.at, g.id) as sid from gap g),   -- sıra numarası bütün hesaplarda tek
    names as materialized (select distinct r.nm from raw r),
    map as materialized (select distinct on (n.nm) n.nm, i.key, i.kind from names n join public.usage_items() i on i.app = p_app and i.pattern is not null and n.nm ~ ('^(' || i.pattern || ')$') order by n.nm, i.sort)
    select r.who, r.since, r.at, r.at::date as day, r.sid, r.id, r.n, r.cv, r.nm, m.key, m.kind = 'screen' as scr from vis r left join map m on m.nm = r.nm;
  create temp table ua on commit drop as
    select z.who, (z.day - p_from) / 7 as w, count(*)::integer as d, min(z.since) as since
      from (select w.who, d.day, w.since from public.activity_days d join pg_temp.uw w on w.uid = d.user_id where d.app = p_app and d.day between p_from and p_to
            union select v.who, v.day, v.since from pg_temp.uv v) z group by 1, 2;
  create temp table uk on commit drop as
    select z.who, z.key, (z.day - p_from) / 7 as w, sum(z.n) as n, count(*)::integer as d, min(z.day) as f
      from (select v.who, v.key, v.day, sum(v.n) as n from pg_temp.uv v where v.key is not null group by 1, 2, 3) z group by 1, 2, 3;
  if p_app = 'parent' then   -- çocuğun yaptıkları kendi tablolarımızdan: aile o hafta Moyo'yu açmasa da görünür, ama oran açan ailelere göredir
    insert into pg_temp.uk
      select z.who, z.key, (z.day - p_from) / 7, sum(z.n), count(*)::integer, min(z.day) from (
      select c.family_id as who, 'done' as key, c.date as day, count(*) as n from public.completions c where c.date between p_from and p_to and c.status <> 'declined' and c.family_id in (select w.who from pg_temp.uw w) group by 1, 3
      union all select r.family_id, 'reward_ask', (r.created_at at time zone tz)::date, count(*) from public.reward_requests r
                 where r.source = 'child' and r.created_at >= a and r.created_at < b and r.family_id in (select w.who from pg_temp.uw w) group by 1, 3
      union all select c.family_id, 'game', d.day, count(*) from public.activity_days d join public.children c on c.user_id = d.user_id
                 where d.app = 'child' and d.day between p_from and p_to and c.family_id in (select w.who from pg_temp.uw w) group by 1, 3) z group by 1, 2, 3;
  end if;
  create temp table uc on commit drop as select v.who, (min(v.day) - p_from) / 7 as w from pg_temp.uv v where v.cv >= 2 group by 1;
  analyze pg_temp.ua; analyze pg_temp.uv; analyze pg_temp.uk; analyze pg_temp.uc;
end $$;
revoke execute on function public.usage_load(text, date, date) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 3. Öğe satırları. state: ok · few (10 hesaba ulaşınca görünür) · none (henüz kayıt yok) · update (uygulama güncellemesi bekliyor)
--    Oranın tabanı: dönemde uygulamaya giren hesaplar; yeni sayımda yalnız yeni sayımı gönderenler. Yalnız tabandaki hesaplar sayılır.
-- ---------------------------------------------------------------------
create or replace function public.usage_rows(p_app text, p_to date, p_weeks integer)
returns table (sort integer, grp text, key text, label text, kind text, state text, people integer, reach numeric, prev numeric, move_p numeric,
               per_week numeric, days_week numeric, again numeric, first_days numeric, exits numeric, trend jsonb)
language plpgsql security definer set search_path = '' as $$
declare k integer := public.analysis_min_cell(); s1 date := p_to - 7 * p_weeks + 1; t0 date := p_to - greatest(84, 14 * p_weeks) + 1;
        h integer := greatest(12, 2 * p_weeks); w1 integer := h - p_weeks; w0 integer := h - 2 * p_weeks;   -- h: yüklenen hafta sayısı
begin
  return query
  with it as (select * from public.usage_items() i where i.app = p_app),
  ac as materialized (select a.who, a.w, a.since, coalesce(c.w <= a.w, false) as v2 from pg_temp.ua a left join pg_temp.uc c on c.who = a.who),
  -- taban: dönem ve hesap başına (1 = bu dönem, 0 = önceki)
  bs as materialized (select a.who, (a.w >= w1)::integer as per, bool_or(a.v2) as v2, count(*) as wk from ac a where a.w >= w0 group by 1, 2),
  bn as (select v.cv, b.per, count(*)::numeric as n from bs b cross join (values (1), (2)) v(cv) where v.cv = 1 or b.v2 group by 1, 2),
  us as materialized (select u.key, u.who, (u.w >= w1)::integer as per, sum(u.n) as n, sum(u.d) as d, count(*) as w from pg_temp.uk u where u.w >= w0 group by 1, 2, 3),
  un as (select i.key, x.per, count(*)::numeric as n, sum(x.n) as uses, sum(x.d) as days, sum(b.wk) as wk, count(*) filter (where x.w >= 2) as again, count(*) filter (where b.wk >= 2) as could
           from it i join us x on x.key = i.key join bs b on b.who = x.who and b.per = x.per and (i.cv = 1 or b.v2) group by 1, 2),
  ever as (select distinct u.key from pg_temp.uk u),
  -- ilk kullanım: yalnız bu pencerede kaydolan ve öğeyi kullanan hesaplar
  fs as (select z.key, count(*) as n, percentile_cont(0.5) within group (order by z.d) as med
           from (select u.key, u.who, min(u.f) - min(a.since) as d from pg_temp.uk u join (select distinct x.who, x.since from pg_temp.ua x where x.since >= t0) a on a.who = u.who where u.f >= a.since group by 1, 2) z group by 1),
  -- ekrandan çıkış: oturumun son ekranı bu muydu (yalnız ekran satırları)
  se as materialized (select v.who, v.sid, v.key, row_number() over (partition by v.sid order by v.at desc, v.id desc) as r from pg_temp.uv v where v.scr and v.sid is not null and v.day >= s1),
  ex as (select z.key, count(*) as sess, count(*) filter (where z.last) as outs, count(distinct z.who) filter (where z.last) as people from (select x.key, x.sid, x.who, bool_or(x.r = 1) as last from se x group by 1, 2, 3) z group by 1),
  -- 12 haftanın gidişi: o hafta uygulamaya girenlerin yüzde kaçı kullandı
  ww as materialized (select a.who, a.w - h + 12 as w, a.v2 from ac a where a.w >= h - 12),
  wb as (select v.cv, g.w, count(x.who)::numeric as n from (values (1), (2)) v(cv) cross join generate_series(0, 11) g(w) left join ww x on x.w = g.w and (v.cv = 1 or x.v2) group by 1, 2),
  wu as (select i.key, z.w, count(*)::numeric as n from it i join (select u.key, u.who, u.w - h + 12 as w from pg_temp.uk u where u.w >= h - 12) z on z.key = i.key join ww x on x.who = z.who and x.w = z.w and (i.cv = 1 or x.v2) group by 1, 2),
  tr as (select i.key, jsonb_agg(case when wb.n >= k and coalesce(wu.n, 0) >= k then round(100 * wu.n / wb.n) end order by wb.w) as t from it i join wb on wb.cv = i.cv left join wu on wu.key = i.key and wu.w = wb.w group by 1),
  j as (select i.*, coalesce(b1.n, 0) as b1, coalesce(b0.n, 0) as b0, coalesce(u1.n, 0) as n1, coalesce(u0.n, 0) as n0, u1.uses, u1.days, u1.wk, u1.again as ag, u1.could,
               case when i.cv = 2 and not exists (select 1 from pg_temp.uc) then 'update' when not exists (select 1 from ever e where e.key = i.key) then 'none'
                    when coalesce(b1.n, 0) < k or coalesce(u1.n, 0) < k then 'few' else 'ok' end as st
          from it i left join bn b1 on b1.cv = i.cv and b1.per = 1 left join bn b0 on b0.cv = i.cv and b0.per = 0
          left join un u1 on u1.key = i.key and u1.per = 1 left join un u0 on u0.key = i.key and u0.per = 0)
  select j.sort, j.grp, j.key, j.label, j.kind, j.st, case when j.st = 'ok' then (j.n1::integer / 5) * 5 end, case when j.st = 'ok' then round(100 * j.n1 / j.b1) end,
         case when j.st = 'ok' and j.b0 >= k and j.n0 >= k then round(100 * j.n0 / j.b0) end,
         case when j.st = 'ok' and j.b0 >= k and j.n0 >= k and (j.n1 + j.n0) < (j.b1 + j.b0)
              then public.stat_p((j.n1 / j.b1 - j.n0 / j.b0) / nullif(sqrt((j.n1 + j.n0) / (j.b1 + j.b0) * (1 - (j.n1 + j.n0) / (j.b1 + j.b0)) * (1 / j.b1 + 1 / j.b0)), 0)) end,
         case when j.st = 'ok' then round(j.uses / j.wk, 1) end, case when j.st = 'ok' then round(j.days / j.wk, 1) end,
         case when j.st = 'ok' and j.could >= k then round(100.0 * j.ag / j.could) end, case when j.st = 'ok' and fs.n >= k then round(fs.med::numeric) end,
         case when j.st = 'ok' and j.kind = 'screen' and ex.people >= k then round(100.0 * ex.outs / ex.sess) end, case when j.st in ('ok', 'few') then tr.t end
    from j left join fs on fs.key = j.key left join ex on ex.key = j.key left join tr on tr.key = j.key
   order by j.sort;
end $$;
revoke execute on function public.usage_rows(text, date, integer) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 4. Giriş düzeni: haftalık etkin hesap, giriş sayısı, süre, haftada kaç gün, gün × saat, ekrandan ekrana yol
-- ---------------------------------------------------------------------
create or replace function public.usage_part(p_hour integer)
returns text language sql immutable set search_path = '' as $$
  select case when p_hour between 6 and 11 then 'morning' when p_hour between 12 and 16 then 'afternoon' when p_hour between 17 and 21 then 'evening' else 'night' end
$$;
revoke execute on function public.usage_part(integer) from public, anon, authenticated;

create or replace function public.usage_rhythm(p_to date, p_weeks integer)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare k integer := public.analysis_min_cell(); s1 date := p_to - 7 * p_weeks + 1; w0 date := p_to - 83; h integer := greatest(12, 2 * p_weeks); w1 integer := h - p_weeks; w00 integer := h - 2 * p_weeks; res jsonb; bins numeric[]; i integer; tot numeric;
        lab text[] := array['1', '2-3', '4-5', '6-7']; heat jsonb; n1 integer;
begin
  drop table if exists pg_temp.us, pg_temp.tw;
  create temp table us on commit drop as   -- oturum = uygulamanın öne gelişi
    select v.sid, v.who, min(v.at) as a, max(v.at) as z, count(*) as c from pg_temp.uv v where v.sid is not null group by 1, 2;
  select count(distinct a.who) into n1 from pg_temp.ua a where a.w >= w1;
  if n1 < k then
    return jsonb_build_object('people', null, 'series', '[]'::jsonb);
  end if;
  select jsonb_build_object(
    'people', n1 / 5 * 5,
    'prev', (select case when count(distinct a.who) >= k then count(distinct a.who) / 5 * 5 end from pg_temp.ua a where a.w >= w00 and a.w < w1),
    'days_week', (select round(sum(a.d)::numeric / count(*), 1) from pg_temp.ua a where a.w >= w1),
    'visits_week', (select case when count(distinct x.who) >= k then round(count(*)::numeric / count(distinct (x.who, (x.a::date - w0 + 840) / 7)), 1) end from pg_temp.us x where x.a::date >= s1),
    'minutes', (select case when count(distinct x.who) >= k then round((percentile_cont(0.5) within group (order by least(extract(epoch from x.z - x.a), 7200)) / 60)::numeric, 1) end from pg_temp.us x where x.a::date >= s1 and x.c > 1),
    'items', (select case when count(distinct u.who) >= k then round(count(distinct (u.who, u.key))::numeric / count(distinct u.who), 1) end from pg_temp.uk u where u.w >= w1),
    'series', (select jsonb_agg(jsonb_build_object('week', w0 + 7 * g.w, 'people', case when q.p >= k then q.p / 5 * 5 end, 'days', case when q.p >= k then round(q.d::numeric / q.p, 1) end, 'visits', case when v.p >= k then round(v.c::numeric / v.p, 1) end) order by g.w)
                 from generate_series(0, 11) g(w)
                 left join (select a.w - h + 12 as w, count(*) as p, sum(a.d) as d from pg_temp.ua a where a.w >= h - 12 group by 1) q on q.w = g.w
                 left join (select (x.a::date - w0) / 7 as w, count(distinct x.who) as p, count(*) as c from pg_temp.us x where x.a::date >= w0 group by 1) v on v.w = g.w)) into res;
  -- haftada kaç gün giriliyor: hesabın ortalamasına göre dört dilim; 1-9 hesaplı dilim komşusuna katılır
  select array[count(*) filter (where q.d < 1.5), count(*) filter (where q.d >= 1.5 and q.d < 3.5), count(*) filter (where q.d >= 3.5 and q.d < 5.5), count(*) filter (where q.d >= 5.5)] into bins
    from (select a.who, avg(a.d) as d from pg_temp.ua a where a.w >= w1 group by 1) q;
  loop
    select min(g) into i from generate_subscripts(bins, 1) g where bins[g] between 1 and k - 1;
    exit when i is null or array_length(bins, 1) = 1;
    if i > 1 then   -- solundakiyle birleş
      bins[i - 1] := bins[i - 1] + bins[i]; lab[i - 1] := split_part(lab[i - 1], '-', 1) || '-' || case when position('-' in lab[i]) > 0 then split_part(lab[i], '-', 2) else lab[i] end;
      bins := bins[1:i - 1] || bins[i + 1:]; lab := lab[1:i - 1] || lab[i + 1:];
    else
      bins[2] := bins[2] + bins[1]; lab[2] := split_part(lab[1], '-', 1) || '-' || split_part(lab[2], '-', 2);
      bins := bins[2:]; lab := lab[2:];
    end if;
  end loop;
  tot := (select sum(x) from unnest(bins) x);
  res := res || jsonb_build_object('bins', case when array_length(bins, 1) > 1 then (select jsonb_agg(jsonb_build_object('days', lab[g], 'share', round(100 * bins[g] / tot)) order by g) from generate_subscripts(bins, 1) g) else '[]'::jsonb end);
  -- gün × saat dilimi: girişlerin payı; küçük hücre ve toplamdan çıkarılabilecek komşusu gizli
  create temp table tw on commit drop as select distinct extract(isodow from x.a)::integer::text as r, public.usage_part(extract(hour from x.a)::integer) as c, x.who from pg_temp.us x where x.a::date >= s1;
  perform public.platform_hide(k);
  select jsonb_agg(jsonb_build_object('dow', t.r::integer, 'part', t.c, 'share', case when not t.hid then round(100.0 * s.n / s.tot, 1) end) order by t.r, t.c) into heat
    from pg_temp.tc t join (select extract(isodow from x.a)::integer::text as r, public.usage_part(extract(hour from x.a)::integer) as c, count(*) as n, sum(count(*)) over () as tot from pg_temp.us x where x.a::date >= s1 group by 1, 2) s on s.r = t.r and s.c = t.c;
  res := res || jsonb_build_object('heat', coalesce(heat, '[]'::jsonb));
  -- yol: bir ekrandan sonra aynı girişte hangi ekrana geçiliyor
  return res || jsonb_build_object('paths', coalesce((
    select jsonb_agg(jsonb_build_object('from', q.f, 'to', q.t, 'share', round(100.0 * q.c / q.tot)) order by q.c desc, q.f, q.t)
      from (select y.f, y.t, count(*) as c, sum(count(*)) over (partition by y.f) as tot, count(distinct y.who) as p
              from (select v.who, v.key as f, lead(v.key) over (partition by v.sid order by v.at, v.id) as t from pg_temp.uv v where v.scr and v.sid is not null and v.day >= s1) y
             where y.t is not null and y.t <> y.f group by 1, 2) q where q.p >= k), '[]'::jsonb));
end $$;
revoke execute on function public.usage_rhythm(date, integer) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 5. Moyo'da rutin kullanma gidişi ve öne çıkan rutinler
--    Rutin adı hiç gösterilmez. Konu: sürümlü sınıflama (ad okuma kapalıysa yalnız simge). "Hazır rutin" satırında görünen ad bizim yazdığımız
--    hazır rutinin adıdır ve yalnız ad okuma açıkken eşleşir. Paket satırı uygulamanın gönderdiği paket kimliğinden gelir; ad okunmaz.
-- ---------------------------------------------------------------------
create or replace function public.usage_routines(p_to date, p_weeks integer)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare k integer := public.analysis_min_cell(); s1 date := p_to - 7 * p_weeks + 1; s0 date := p_to - 14 * p_weeks + 1; w0 date := p_to - 83; tz constant text := 'Europe/Istanbul';
        h integer := greatest(12, 2 * p_weeks); w1 integer := h - p_weeks; w00 integer := h - 2 * p_weeks; tot integer; res jsonb; top jsonb; small integer; nm boolean := public.analysis_topics_on();
begin
  drop table if exists pg_temp.rf, pg_temp.rt;
  create temp table rt on commit drop as select x.id, x.topic from public.topic_tasks() x;
  create temp table rf on commit drop as   -- aile × hafta × konu: planlanan ve yapılan (Sayılar ile aynı tanım)
    select f.who, (f.day - (p_to - 7 * h + 1)) / 7 as w, f.topic, sum(f.num) as n, sum(f.den) as d from public.analysis_facts('routine_rate', least(w0, s0), p_to) f where f.who in (select w.who from pg_temp.uw w) group by 1, 2, 3;
  select count(distinct r.who) into tot from pg_temp.rf r where r.w >= w1;
  if tot < k then return jsonb_build_object('people', null); end if;
  res := jsonb_build_object('people', tot / 5 * 5, 'names', nm,
    'prev', (select case when count(distinct r.who) >= k then count(distinct r.who) / 5 * 5 end from pg_temp.rf r where r.w >= w00 and r.w < w1),
    'series', (select jsonb_agg(jsonb_build_object('week', w0 + 7 * g.w,
                  'using', case when b.p >= k and q.did >= k then round(100.0 * q.did / b.p) end,                      -- Moyo'ya giren ailelerin yüzde kaçında en az bir rutin yapıldı
                  'per', case when q.did >= k then round(q.n / q.did, 1) end,                                          -- yapan aile başına yapılan rutin
                  'rate', case when q.p >= k then round(100 * q.n / nullif(q.d, 0)) end,                               -- tamamlama
                  'adding', case when b.p >= k and c.p >= k then round(100.0 * c.p / b.p) end,                         -- yeni rutin ekleyen aile
                  'approving', case when q.did >= k and a.p >= k then round(100.0 * least(a.p, q.did) / q.did) end) order by g.w)   -- onaylayan aile
                 from generate_series(0, 11) g(w)
                 left join (select x.w - h + 12 as w, count(*) as p from pg_temp.ua x where x.w >= h - 12 group by 1) b on b.w = g.w
                 left join (select r.w - h + 12 as w, count(distinct r.who) as p, count(distinct r.who) filter (where r.n > 0 and x.who is not null) as did, sum(r.n) as n, sum(r.d) as d
                              from pg_temp.rf r left join pg_temp.ua x on x.who = r.who and x.w = r.w where r.w >= h - 12 group by 1) q on q.w = g.w
                 left join (select ((t.created_at at time zone tz)::date - w0) / 7 as w, count(distinct t.family_id) as p from public.tasks t
                             where (t.created_at at time zone tz)::date between w0 and p_to and t.family_id in (select x.who from pg_temp.ua x) group by 1) c on c.w = g.w
                 left join (select u.w - h + 12 as w, count(distinct u.who) as p from pg_temp.uk u where u.key in ('approve', 'parent_done') and u.w >= h - 12 group by 1) a on a.w = g.w));
  -- konu satırları: 10 aileden az konu "Konusu bulunamayan"a katılır
  update pg_temp.rf r set topic = 'other' where r.topic <> 'other' and r.topic not in (select q.topic from pg_temp.rf q where q.w >= w1 group by 1 having count(distinct q.who) >= k);
  select count(distinct r.who) into small from pg_temp.rf r where r.topic = 'other' and r.w >= w1;
  if small between 1 and k - 1 then
    update pg_temp.rf r set topic = 'other' where r.topic = (select q.topic from pg_temp.rf q where q.w >= w1 and q.topic <> 'other' group by 1 order by count(distinct q.who), 1 limit 1);
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('topic', q.topic, 'reach', round(100.0 * q.p / tot), 'prev', case when o.p >= k and o.t >= k then round(100.0 * o.p / o.t) end, 'rate', round(100 * q.n / nullif(q.d, 0)),
           'per_week', round(q.n / nullif(q.wk, 0), 1), 'trend', h.t) order by q.p desc, q.topic), '[]'::jsonb) into top
    from (select r.topic, count(distinct r.who) as p, sum(r.n) as n, sum(r.d) as d, count(distinct (r.who, r.w)) as wk from pg_temp.rf r where r.w >= w1 group by 1) q
    left join lateral (select count(distinct r.who) filter (where r.topic = q.topic) as p, count(distinct r.who) as t from pg_temp.rf r where r.w >= w00 and r.w < w1) o on true
    left join lateral (select jsonb_agg(case when z.p >= k and z.t >= k then round(100.0 * z.p / z.t) end order by g.w) as t from generate_series(0, 11) g(w)
                         left join (select r.w - h + 12 as w, count(distinct r.who) filter (where r.topic = q.topic) as p, count(distinct r.who) as t from pg_temp.rf r where r.w >= h - 12 group by 1) z on z.w = g.w) h on true;
  res := res || jsonb_build_object('topics', top, 'labels', (select jsonb_object_agg(l.key, l.label) from public.topic_labels('routine') l));
  -- hazır rutin paketleri (uygulamanın gönderdiği paket kimliği)
  res := res || jsonb_build_object('packs', coalesce((
    select jsonb_agg(jsonb_build_object('label', q.l, 'reach', round(100.0 * q.p / tot)) order by q.p desc, q.l)
      from (select l.l, count(distinct w.who) as p from public.app_events v join pg_temp.uw w on w.uid = v.user_id
              join (values ('morning', 'Sabah rutini'), ('afterschool', 'Okul dönüşü'), ('evening', 'Sakin bir akşam'), ('chores', 'Haftalık ev işleri'), ('family', 'Ailece bir hafta'), ('weekend', 'Hafta sonu keyfi')) l(k, l)
                on l.k = regexp_replace(v.props ->> 'id', '-(k|ka|c)$', '')
             where v.app = 'parent' and v.event = 'routine.add' and v.occurred_at >= s0::timestamp at time zone tz and v.occurred_at < (p_to + 1)::timestamp at time zone tz group by 1) q where q.p >= k), '[]'::jsonb));
  -- bizim hazır rutinlerimizden en yaygınları (yalnız ad okuma açıkken)
  if nm then
    res := res || jsonb_build_object('ready', coalesce((
      select jsonb_agg(jsonb_build_object('label', z.l, 'topic', z.topic, 'reach', round(100.0 * z.p / tot), 'rate', z.rate) order by z.p desc, z.l)
        from (select g.l, min(g.topic) as topic, count(distinct t.family_id) as p, round(100 * sum(f.n) / nullif(sum(f.d), 0)) as rate
                from (select public.topic_plain(x.text) as x, min(x.text) as l, min(x.topic) as topic from public.topic_gold x where x.kind = 'routine' and x.part = 'library' group by 1) g
                join (select y.id, y.family_id, public.topic_plain(y.title) as x from public.tasks y where y.family_id in (select w.who from pg_temp.uw w)) t on t.x = g.x
                join (select a.task_id, count(*) filter (where c.status in ('pending', 'approved')) as n, count(*) as d from public.task_assignments a
                        join public.tasks y on y.id = a.task_id
                        cross join lateral generate_series(greatest(s1, y.start_date, (y.created_at at time zone tz)::date)::timestamp, least(p_to, coalesce(y.end_date, p_to))::timestamp, interval '1 day') e(d)
                        left join public.completions c on c.task_id = y.id and c.child_id = a.child_id and c.date = e.d::date
                       where (y.recurring and y.repeat_kind = 'daily') or public.task_occurs_on(y, e.d::date) group by 1) f on f.task_id = t.id
               group by 1 having count(distinct t.family_id) >= k order by 3 desc, 1 limit 20) z), '[]'::jsonb));
  end if;
  return res;
end $$;
revoke execute on function public.usage_routines(date, integer) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 6. Panel
-- Moyo Oyun: hangi küçük oyun kaç çocuk tarafından oynandı (akislar.md §9.2 `game.play`). Yalnız bilinen kimlikler; en az 10 çocuk.
create or replace function public.usage_games(p_to date, p_weeks integer)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare k integer := greatest(public.analysis_min_cell(), 10); tot integer; res jsonb; tz constant text := 'Europe/Istanbul';
begin
  select count(distinct a.who) into tot from pg_temp.ua a where a.w >= greatest(12, 2 * p_weeks) - p_weeks;
  if tot < k then return '[]'::jsonb; end if;
  select jsonb_agg(jsonb_build_object('key', q.g, 'label', q.l, 'reach', least(round(100.0 * q.p / tot), 100)) order by q.p desc, q.l) into res
    from (select l.g, l.l, count(distinct w.who) as p from public.app_events v join pg_temp.uw w on w.uid = v.user_id
            join (values ('runner', 'Koşu'), ('cards', 'Kart oyunu'), ('coconut', 'Hindistan cevizi'), ('cave', 'Mağara'), ('swim', 'Yüzme'), ('dive', 'Dalış'), ('hike', 'Doğa yürüyüşü'), ('ski', 'Kayak'),
                         ('surf', 'Sörf'), ('fishing', 'Balık tutma'), ('sand', 'Kum'), ('lighthouse', 'Deniz feneri'), ('festival', 'Festival')) l(g, l) on l.g = v.props ->> 'game'
           where v.app = 'child' and v.event = 'game.play' and v.occurred_at >= (p_to - 7 * p_weeks + 1)::timestamp at time zone tz and v.occurred_at < (p_to + 1)::timestamp at time zone tz
           group by 1, 2) q where q.p >= k;
  return coalesce(res, '[]'::jsonb);
end $$;
revoke execute on function public.usage_games(date, integer) from public, anon, authenticated;

-- ---------------------------------------------------------------------
create or replace function public.admin_usage(p_app text, p_weeks integer default 4, p_fresh boolean default false)
returns jsonb language plpgsql security definer set search_path = '' set statement_timeout = '55s' as $$
declare e date := date_trunc('week', now() at time zone 'Europe/Istanbul')::date - 1; today date := (now() at time zone 'Europe/Istanbul')::date; res jsonb; sg text;
begin
  perform public.admin_require(array['owner']);
  perform public.analysis_gate();
  if p_app is null or p_app not in ('parent', 'child', 'clinic') or p_weeks is null or p_weeks not in (4, 12) then raise exception 'Geçersiz istek'; end if;
  sg := concat_ws('|', '1', public.analysis_min_cell(), public.analysis_topics_on(), public.topic_active('routine'), (select md5(string_agg(i.kind || i.id::text, ',' order by i.kind, i.id)) from public.internal_accounts i));
  if not coalesce(p_fresh, false) then
    select c.result || jsonb_build_object('computed_at', c.computed_at) into res from public.usage_cache c where c.app = p_app and c.weeks = p_weeks and c.day = today and c.sign = sg;
    if res is not null then return res; end if;
  end if;
  perform public.usage_load(p_app, e - greatest(84, 14 * p_weeks) + 1, e);
  res := jsonb_build_object('app', p_app, 'weeks', p_weeks, 'from', e - 7 * p_weeks + 1, 'to', e, 'min_cell', public.analysis_min_cell(),
    'rhythm', public.usage_rhythm(e, p_weeks),
    'items', (select coalesce(jsonb_agg(to_jsonb(r) order by r.sort), '[]'::jsonb) from public.usage_rows(p_app, e, p_weeks) r),
    'routines', case when p_app = 'parent' then public.usage_routines(e, p_weeks) end,
    'games', case when p_app = 'child' then public.usage_games(e, p_weeks) end);
  insert into public.usage_cache (app, weeks, sign, day, computed_at, result) values (p_app, p_weeks, sg, today, now(), res)
    on conflict (app, weeks) do update set sign = excluded.sign, day = excluded.day, computed_at = excluded.computed_at, result = excluded.result;
  return res || jsonb_build_object('computed_at', now());
end $$;
revoke execute on function public.admin_usage(text, integer, boolean) from public, anon;
grant execute on function public.admin_usage(text, integer, boolean) to authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
