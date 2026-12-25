-- kullanim: 4 dosya, tek işlem. ÜRETİLEN DOSYA, elle değiştirilmez (tools/birlesik_sql.py).
-- Bir yerde hata çıkarsa hiçbiri uygulanmaz. Tekrar çalıştırılabilir.
begin;
set local lock_timeout = '15s';   -- meşgul tabloda uzun beklemez, hata verip geri alır

-- ==== 1/4 20261225180000_topic_versions.sql ====
-- =====================================================================
-- Konu sınıflaması sürümlü ve ölçülen bir sisteme geçer (Oguz, 25 Aralık 2026: "Konu rutinin simgesinden bulunması yetmez ...
--   yanlış analiz çıktısını en aza indirecek versiyonlar sistemi geliştir").
--   * Kurallar sürüm sürüm saklanır; bir sürüm yazıldıktan sonra değişmez, düzeltme yeni sürümdür.
--   * Her sürüm elle etiketlenmiş deneme setiyle ölçülür (metinleri biz yazdık; ailelerin yazısı bu tabloya girmez).
--   * Bir sürüm ancak ölçüsü yeterliyse ve bugünkünden kötü değilse yayına alınır; önceki sürüme tek adımda dönülür.
--   * Emin değilse konu vermez ("Bilinmiyor"): iki konu yakın puan alırsa ya da yalnız zayıf iz varsa.
--   * Davranış konusu (Oguz, 25 Aralık 2026: "Konuyu ebeveyne gösterme, arkada sistemlerimizde biz tanımlayıp assign edelim mass
--     datamıza"): konu arka planda bulunur, yalnız toplamlara yazılır; kayda, çocuğa ya da aileye bağlanmaz; ebeveyne, uzmana ve
--     çocuğa hiçbir yerde gösterilmez. Kurallar ve deneme seti hazır, canlı kayda henüz UYGULANMAZ: kilit
--     analysis.topics_behavior_legal = "consent" değerini yalnız bunu açıkça anlatan yasal metnin yayın SQL'i yazar; başka her değer
--     (true dahil) kapalıdır. Yazıyı okumak ayrı açık rıza ister (KVKK md. 6; anonimleştirmeden önceki okuma md. 28/1-b istisnasına
--     girmez; hukuk_notlari AD): yalnız topic_behavior_children() çocuklarının kayıtları okunur. Bu izin analiz izninden (1B) ayrıdır.
-- Önce 20261225170000_platform_analysis.sql; ardından 20261225181000_topic_data.sql (kurallar ve deneme seti).
-- Tekrar çalıştırılabilir. Test: supabase/test/test_topic_versions.sql
-- =====================================================================

do $$ begin
  if to_regclass('public.platform_signals') is null then raise exception 'Önce analiz paketini kurun (sayfadaki "Hepsini kur" adımı)'; end if;
end $$;

create table if not exists public.topic_versions (
  kind         text not null check (kind in ('routine', 'behavior')),
  no           integer not null check (no > 0),
  status       text not null default 'draft' check (status in ('draft', 'active', 'retired')),
  title        text not null check (char_length(title) between 1 and 120),
  note         text check (char_length(note) <= 600),
  rules        jsonb not null check (jsonb_typeof(rules) = 'array'),       -- [{"t": konu, "p": puan, "re": kalıp}]
  dict         jsonb not null default '{}' check (jsonb_typeof(dict) = 'object'),   -- kendi hazır rutinlerimiz: sade ad -> konu
  icons        jsonb not null default '{}' check (jsonb_typeof(icons) = 'object'),  -- simge -> konu
  icon_alone   boolean not null default false,                             -- ad bir şey söylemiyorsa simge tek başına yeter mi
  created_at   timestamptz not null default now(),
  activated_at timestamptz,
  activated_by uuid references auth.users (id) on delete set null,
  primary key (kind, no)
);
create unique index if not exists topic_versions_one_active on public.topic_versions (kind) where status = 'active';
alter table public.topic_versions enable row level security;
revoke all on public.topic_versions from anon, authenticated;

create table if not exists public.topic_gold (
  id    bigserial primary key,
  kind  text not null check (kind in ('routine', 'behavior')),
  part  text not null check (part in ('check', 'tune', 'library')),   -- check: kural yazılırken bakılmayan yarı; ölçü budur
  text  text not null check (char_length(text) between 1 and 160),
  icon  text not null default '' check (char_length(icon) <= 16),
  topic text not null check (topic ~ '^[a-z_]{2,20}$'),               -- 'other' = konusu belli değil
  unique (kind, part, text, icon)
);
alter table public.topic_gold enable row level security;
revoke all on public.topic_gold from anon, authenticated;
revoke all on sequence public.topic_gold_id_seq from anon, authenticated;

-- Yazılan sürüm değişmez: yalnız durumu ve yayına alma bilgisi güncellenir
create or replace function public.topic_version_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if (new.kind, new.no, new.rules, new.dict, new.icons, new.icon_alone) is distinct from (old.kind, old.no, old.rules, old.dict, old.icons, old.icon_alone) then
    raise exception 'Yazılmış sürüm değiştirilemez; yeni sürüm ekleyin';
  end if;
  return new;
end $$;
revoke execute on function public.topic_version_guard() from public, anon, authenticated;
drop trigger if exists topic_versions_guard on public.topic_versions;
create trigger topic_versions_guard before update on public.topic_versions for each row execute function public.topic_version_guard();

create or replace function public.topic_active(p_kind text)
returns integer language sql stable security definer set search_path = '' as $$
  select x.no from public.topic_versions x where x.kind = p_kind and x.status = 'active'
$$;
revoke execute on function public.topic_active(text) from public, anon, authenticated;

create or replace function public.topic_plain(p_text text)
returns text language sql immutable set search_path = '' as $$
  select btrim(regexp_replace(public.analysis_plain(p_text), '[^a-z0-9]+', ' ', 'g'))
$$;
revoke execute on function public.topic_plain(text) from public, anon, authenticated;

-- Toplu sınıflama. p_texts içindeki null = ad okunmuyor (izin yok): yalnız simgeye bakılır.
--   conf: high (ad açık) · medium (ad, daha az fark) · icon (yalnız simge) · low (iz var ama emin değil) · none (iz yok)
--   why: dict (kendi hazır rutinimiz) · name · clash (iki konu yakın) · weak · icon · none
-- Konunun puanı: uyan kalıplardan en yükseği; eksi puanlar (yanıltan söz) düşer. Eş anlamlı iki sözcük puanı şişirmez.
-- Her kalıp bir kez derlenir (kural dış döngüde); satır satır çağırmaktan çok daha hızlı.
create or replace function public.topic_classify(p_kind text, p_no integer, p_texts text[], p_icons text[], p_dict boolean default true)
returns table (n integer, topic text, conf text, why text)
language sql stable security definer set search_path = '' as $$
  with v as materialized (select x.* from public.topic_versions x where x.kind = p_kind and x.no = p_no),
  i as materialized (select u.ord::integer as n, u.t is null as closed, public.topic_plain(u.t) as x, replace(coalesce(u.i, ''), U&'\FE0F', '') as icon
                       from unnest(p_texts, p_icons) with ordinality u(t, i, ord)),
  d as materialized (select distinct i.x from i where i.x <> ''),
  dk as materialized (select e.key, e.value from v, jsonb_each_text(v.dict) e where p_dict),
  ik as materialized (select replace(e.key, U&'\FE0F', '') as key, min(e.value) as value from v, jsonb_each_text(v.icons) e group by 1),
  r as materialized (select e.value ->> 't' as t, (e.value ->> 'p')::numeric as p, e.value ->> 're' as re from v, jsonb_array_elements(v.rules) e),
  m as materialized (select q.x, r.t, coalesce(max(r.p) filter (where r.p > 0), 0) + coalesce(sum(r.p) filter (where r.p < 0), 0) as p from r cross join lateral (select d.x from d where d.x ~ r.re offset 0) q group by 1, 2),
  sc as (select i.n, m.t, m.p + (ik.key is not null)::integer as p
           from i join m on m.x = i.x left join ik on ik.key = i.icon and ik.value = m.t where m.p > 0 and not i.closed),
  rk as (select sc.n, (array_agg(sc.t order by sc.p desc, sc.t))[1] as t1, max(sc.p) as s1, coalesce((array_agg(sc.p order by sc.p desc, sc.t))[2], 0) as s2 from sc group by sc.n),
  z as (select i.n, i.closed, dk.value as dv, ik.value as iv, rk.t1, rk.s1, rk.s2, v.icon_alone,
               case when i.closed then null when dk.value is not null then 'high'
                    when rk.s1 >= 3 and rk.s1 - rk.s2 >= 2 then 'high' when rk.s1 >= 2 and rk.s1 - rk.s2 >= 1 then 'medium' end as c
          from i cross join v left join dk on dk.key = i.x and i.x <> '' left join ik on ik.key = i.icon left join rk on rk.n = i.n)
  select z.n,
         case when z.closed then coalesce(z.iv, 'other') when z.dv is not null then z.dv when z.c is not null then z.t1
              when z.t1 is null and z.icon_alone then coalesce(z.iv, 'other') else 'other' end,
         case when z.closed then case when z.iv is null then 'none' else 'icon' end when z.c is not null then z.c
              when z.t1 is null and z.icon_alone and z.iv is not null then 'icon' when z.t1 is null and z.iv is null then 'none' else 'low' end,
         case when z.closed then case when z.iv is null then 'none' else 'icon' end when z.dv is not null then 'dict' when z.c is not null then 'name'
              when z.t1 is null then case when z.iv is null then 'none' else 'icon' end when z.s1 - z.s2 < 1 then 'clash' else 'weak' end
    from z
$$;
revoke execute on function public.topic_classify(text, integer, text[], text[], boolean) from public, anon, authenticated;

-- Tek ad (deneme kutusu ve testler)
create or replace function public.analysis_topic(p_text text, p_icon text)
returns text language sql stable security definer set search_path = '' as $$
  select coalesce((select c.topic from public.topic_classify('routine', public.topic_active('routine'), array[p_text], array[p_icon]) c), 'other')
$$;
revoke execute on function public.analysis_topic(text, text) from public, anon, authenticated;

-- Canlı rutinler. Aynı ad ve simge bir kez sınıflanır; ad yalnız topics_routine_legal ve topics açıkken okunur.
create or replace function public.topic_tasks()
returns table (id uuid, topic text, conf text)
language sql stable security definer set search_path = '' as $$
  with o as materialized (select public.analysis_topics_on() as ok, public.topic_active('routine') as no),
  k as materialized (select row_number() over ()::integer as n, q.title, q.emoji
                       from (select distinct case when o.ok then t.title end as title, coalesce(t.emoji, '') as emoji from public.tasks t cross join o) q),
  c as materialized (select y.* from (select array_agg(k.title order by k.n) as a, array_agg(k.emoji order by k.n) as b from k) z cross join o
                       cross join lateral public.topic_classify('routine', o.no, z.a, z.b) y)
  select t.id, coalesce(c.topic, 'other'), coalesce(c.conf, 'none')
    from public.tasks t cross join o
    join k on coalesce(k.title, '') = coalesce(case when o.ok then t.title end, '') and k.emoji = coalesce(t.emoji, '')
    left join c on c.n = k.n
$$;
revoke execute on function public.topic_tasks() from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- Ölçü: deneme setinde ne kadar doğru, ne kadarında emin
-- ---------------------------------------------------------------------
create or replace function public.topic_measure(p_kind text, p_no integer, p_part text default 'check')
returns jsonb language sql stable security definer set search_path = '' as $$
  with g as materialized (select row_number() over (order by x.id)::integer as n, x.text, x.icon, x.topic from public.topic_gold x where x.kind = p_kind and x.part = p_part),
  c as materialized (select y.* from (select array_agg(g.text order by g.n) as a, array_agg(g.icon order by g.n) as b from g) z
                       cross join lateral public.topic_classify(p_kind, p_no, z.a, z.b, p_part <> 'library') y),   -- hazır rutinler sözlüksüz ölçülür
  j as materialized (select g.*, c.topic as got, c.conf, c.why from g join c on c.n = g.n),
  s as (select count(*) as n, count(*) filter (where topic <> 'other') as labelled, count(*) filter (where got <> 'other') as said,
               count(*) filter (where got <> 'other' and got = topic) as good, count(*) filter (where conf = 'high' and got <> 'other') as high,
               count(*) filter (where conf = 'high' and got <> 'other' and got = topic) as high_good, count(*) filter (where topic = 'other' and got <> 'other') as false_topic from j)
  select jsonb_build_object('n', s.n, 'labelled', s.labelled, 'said', s.said, 'good', s.good, 'high', s.high, 'false_topic', s.false_topic,
    'precision', round(100.0 * s.good / nullif(s.said, 0), 1), 'coverage', round(100.0 * s.good / nullif(s.labelled, 0), 1),
    'high_precision', round(100.0 * s.high_good / nullif(s.high, 0), 1),
    'topics', (select coalesce(jsonb_agg(jsonb_build_object('topic', q.t, 'labelled', q.a, 'said', q.b, 'good', q.c) order by q.t), '[]'::jsonb)
                 from (select u.t, count(*) filter (where j.topic = u.t) as a, count(*) filter (where j.got = u.t) as b, count(*) filter (where j.got = u.t and j.topic = u.t) as c
                         from (select j.topic as t from j union select j.got from j) u join j on u.t in (j.topic, j.got) where u.t <> 'other' group by u.t) q),
    'misses', (select coalesce(jsonb_agg(jsonb_build_object('text', q.text, 'icon', q.icon, 'want', q.topic, 'got', q.got, 'conf', q.conf, 'why', q.why) order by q.got = 'other', q.n), '[]'::jsonb)
                 from (select * from j where j.got <> j.topic order by j.got = 'other', j.n limit 40) q))
    from s
$$;
revoke execute on function public.topic_measure(text, integer, text) from public, anon, authenticated;

-- Yayına alma ölçütü. null = uygun; değilse nedeni. Önce yayında olmuş sürüme dönüş serbest (geri alma her zaman mümkün).
create or replace function public.topic_blocked(p_kind text, p_no integer)
returns text language plpgsql stable security definer set search_path = '' as $$
declare v public.topic_versions%rowtype; m jsonb; a jsonb; cur integer := public.topic_active(p_kind);
begin
  select * into v from public.topic_versions x where x.kind = p_kind and x.no = p_no;
  if not found then return 'Bu sürüm yok'; end if;
  if v.status = 'active' then return 'Bu sürüm zaten kullanılıyor'; end if;
  if v.activated_at is not null then return null; end if;
  m := public.topic_measure(p_kind, p_no);
  if coalesce((m ->> 'said')::integer, 0) < 50 then return 'Deneme seti ölçmek için küçük'; end if;
  if (m ->> 'precision')::numeric < 90 then return 'Verdiği konuların yüzde 90''ı doğru değil'; end if;
  if (m ->> 'coverage')::numeric < 60 then return 'Konusu belli olanların yüzde 60''ını bulamıyor'; end if;
  if cur is not null then
    a := public.topic_measure(p_kind, cur);
    if (m ->> 'precision')::numeric < (a ->> 'precision')::numeric - 1 then return 'Bugünkü sürümden daha çok yanılıyor'; end if;
  end if;
  return null;
end $$;
revoke execute on function public.topic_blocked(text, integer) from public, anon, authenticated;

create or replace function public.topic_put_active(p_kind text, p_no integer, p_by uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.topic_versions set status = 'retired' where kind = p_kind and status = 'active' and no <> p_no;
  update public.topic_versions set status = 'active', activated_at = now(), activated_by = coalesce(p_by, activated_by) where kind = p_kind and no = p_no;
end $$;
revoke execute on function public.topic_put_active(text, integer, uuid) from public, anon, authenticated;

create or replace function public.admin_topic_activate(p_kind text, p_no integer, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); cur integer; why text;
begin
  perform pg_advisory_xact_lock(hashtext('topic_versions'));
  why := public.topic_blocked(p_kind, p_no);
  if why is not null then raise exception '%', why using errcode = 'P0001', hint = 'topic_blocked'; end if;
  cur := public.topic_active(p_kind);
  perform public.topic_put_active(p_kind, p_no, me);
  perform public.admin_log(me, 'topic.activate', 'config', p_kind, p_reason, jsonb_build_object('no', cur), jsonb_build_object('no', p_no));
end $$;
revoke execute on function public.admin_topic_activate(text, integer, text) from public, anon;
grant execute on function public.admin_topic_activate(text, integer, text) to authenticated;

-- ---------------------------------------------------------------------
-- Davranış konusu: ayrı kilit ve ayrı anahtar. Kilidi panel açamaz; yalnız yasal metnin yayın SQL'i yazar.
-- ---------------------------------------------------------------------
create or replace function public.topics_behavior_on()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select public.analysis_behavior_on() and c.value -> 'topics_behavior' = 'true'::jsonb and c.value ->> 'topics_behavior_legal' = 'consent' from public.app_config c where c.key = 'analysis'), false)
$$;
revoke execute on function public.topics_behavior_on() from public, anon, authenticated;

-- Davranış konusu için ayrı açık rızası geçerli çocuklar (metin davranis-konu-v1). Rıza defteri ve Moyo ekranı henüz yok: kimse yok.
-- Defter kurulunca yalnız bu işlev değişir. Genel analiz izni (child_analysis_children) burada KULLANILMAZ.
create or replace function public.topic_behavior_children()
returns table (child_id uuid) language sql stable security definer set search_path = '' as $$
  select c.id from public.children c where false
$$;
revoke execute on function public.topic_behavior_children() from public, anon, authenticated;

create or replace function public.admin_analysis_switch(p_key text, p_on boolean, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); v jsonb;
begin
  if p_key is null or p_key not in ('on', 'behavior', 'topics', 'topics_behavior') or p_on is null then raise exception 'Geçersiz istek'; end if;
  if p_key = 'behavior' and p_on and not coalesce((select (value -> 'legal_ready') = 'true'::jsonb from public.app_config where key = 'panel_access'), false) then
    raise exception 'Yeni yasal metinler yayımlanmadan açılamaz' using errcode = 'P0001', hint = 'legal_pending';
  end if;
  if p_key in ('topics', 'topics_behavior') and p_on
     and not coalesce((select case p_key when 'topics' then value -> 'topics_routine_legal' = 'true'::jsonb else value ->> 'topics_behavior_legal' = 'consent' end from public.app_config where key = 'analysis'), false) then
    raise exception 'Konu sınıflamasını anlatan yasal metin yayımlanmadan açılamaz' using errcode = 'P0001', hint = 'legal_pending';
  end if;
  select value into v from public.app_config where key = 'analysis' for update;
  update public.app_config set value = v || jsonb_build_object(p_key, p_on), updated_at = now() where key = 'analysis';
  perform public.admin_log(me, 'analysis.switch', 'config', 'analysis.' || p_key, p_reason, jsonb_build_object('on', v -> p_key), jsonb_build_object('on', p_on));
end $$;
revoke execute on function public.admin_analysis_switch(text, boolean, text) from public, anon;
grant execute on function public.admin_analysis_switch(text, boolean, text) to authenticated;

create or replace function public.topic_labels(p_kind text)
returns table (sort integer, key text, label text) language sql immutable set search_path = '' as $$
  select t.sort, t.key, t.label from public.analysis_topics() t where p_kind = 'routine'
  union all
  select v.* from (values (10, 'b_upset', 'Öfke ve ağlama'), (20, 'b_harm', 'Vurma ve zarar verme'), (30, 'b_talk', 'Bağırma ve kaba söz'),
    (40, 'b_rule', 'Söyleneni yapmama ve direnme'), (50, 'b_screen', 'Ekran ve oyunu bırakma'), (60, 'b_sleep', 'Uyku ve yatma'), (70, 'b_food', 'Yemek'),
    (80, 'b_homework', 'Ders ve ödev'), (90, 'b_ready', 'Hazırlanma ve oyalanma'), (100, 'b_care', 'Öz bakım'), (110, 'b_social', 'Paylaşma, sıra ve kardeş'),
    (120, 'b_calm', 'Duygusunu anlatma ve yardım isteme'), (130, 'b_habit', 'Tırnak yeme, parmak emme')) v(sort, key, label) where p_kind = 'behavior'
$$;
revoke execute on function public.topic_labels(text) from public, anon, authenticated;

-- Davranış yazısının okunduğu TEK yer. Yazı dönmez; yalnız konusu döner ve hiçbir tabloda kayda ya da kişiye bağlanmaz.
-- Kilit kapalıysa hiçbir kayıt okunmaz; açıkken de ayrı izni olmayan çocuğun kaydı sorguya hiç girmez.
create or replace function public.topic_behavior_rows(p_from date, p_to date)
returns table (who uuid, day date, age_band text, part text, hi boolean, topic text)
language sql stable security definer set search_path = '' as $$
  with o as materialized (select public.topics_behavior_on() as acik, public.topic_active('behavior') as no),
  ok as materialized (select x.child_id from o cross join lateral (select y.child_id from public.topic_behavior_children() y where o.acik) x),
  b as materialized (select x.family_id as who, (x.occurred_at at time zone 'Europe/Istanbul')::date as day, c.age_band, x.day_part as part, x.intensity in (4, 5) as hi, coalesce(x.behavior, '') as t
                       from public.abc_events x join public.children c on c.id = x.child_id cross join o
                      where o.acik and x.child_id in (select ok.child_id from ok)
                        and x.occurred_at >= p_from::timestamp at time zone 'Europe/Istanbul' and x.occurred_at < (p_to + 1)::timestamp at time zone 'Europe/Istanbul'
                        and not public.is_internal('family', x.family_id)),
  q as materialized (select row_number() over ()::integer as n, y.t from (select distinct b.t from b) y),
  k as materialized (select z.* from (select array_agg(q.t order by q.n) as a, array_agg(''::text order by q.n) as i from q) l cross join o cross join lateral public.topic_classify('behavior', o.no, l.a, l.i) z)
  select b.who, b.day, b.age_band, b.part, b.hi, coalesce(k.topic, 'other') from b join q on q.t = b.t left join k on k.n = q.n
$$;
revoke execute on function public.topic_behavior_rows(date, date) from public, anon, authenticated;

-- Toplu veri: hafta × konu. En az 10 aile, 5'in katına yuvarlı; kişi, çocuk ve yazı yok.
create table if not exists public.behavior_topic_weeks (
  week    date not null check (extract(isodow from week) = 1),
  topic   text not null check (topic ~ '^[a-z_]{2,20}$'),
  people  integer not null check (people >= 10 and people % 5 = 0),
  records integer not null check (records % 5 = 0),
  strong  integer not null check (strong between 0 and 100),           -- 4 ve 5 şiddetindekilerin yüzdesi
  rule_no integer not null,
  made_at timestamptz not null default now(),
  primary key (week, topic)
);
alter table public.behavior_topic_weeks enable row level security;
revoke all on public.behavior_topic_weeks from anon, authenticated;

-- Son 12 tam haftayı bugünkü kural sürümüyle yeniden yazar (sürüm değişince gidiş çizgisi karışmasın); daha eski haftalar olduğu gibi kalır.
create or replace function public.topic_behavior_roll()
returns integer language plpgsql security definer set search_path = '' as $$
declare e date := date_trunc('week', now() at time zone 'Europe/Istanbul')::date - 1; n integer;
begin
  if not public.topics_behavior_on() then return 0; end if;
  perform pg_advisory_xact_lock(hashtext('topic_behavior_roll'));
  drop table if exists pg_temp.br, pg_temp.tw;
  create temp table br on commit drop as select x.who, date_trunc('week', x.day)::date as week, x.hi, x.topic from public.topic_behavior_rows(e - 83, e) x;
  create temp table tw on commit drop as select distinct x.week::text as r, x.week || '|' || x.topic as c, x.who from pg_temp.br x;   -- haftanın toplamından tek gizli konu çıkarılamasın
  perform public.platform_hide(greatest(public.analysis_min_cell(), 10));
  delete from public.behavior_topic_weeks w where w.week between e - 83 and e;
  insert into public.behavior_topic_weeks (week, topic, people, records, strong, rule_no)
    select v.week, v.topic, v.p / 5 * 5, round(v.n / 5.0) * 5, round(100.0 * v.h / v.n), public.topic_active('behavior')
      from (select b.week, b.topic, count(distinct b.who) as p, count(*) as n, count(*) filter (where b.hi) as h from pg_temp.br b group by 1, 2) v
      join pg_temp.tc t on t.c = v.week || '|' || v.topic where not t.hid;
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.topic_behavior_roll() from public, anon, authenticated;

do $$ begin   -- her pazartesi 04.33 (Türkiye); kilit kapalıyken hiçbir şey okumaz
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('behavior-topic-weekly', '33 1 * * 1', $c$select public.topic_behavior_roll()$c$);
  end if;
end $$;

-- Davranış konusundan, o konuda sunabileceğimiz işlere (platform_options) köprü
create or replace function public.topic_behavior_link(p_topic text)
returns text language sql immutable set search_path = '' as $$
  select case p_topic when 'b_screen' then 'screen' when 'b_sleep' then 'sleep' when 'b_food' then 'food' when 'b_homework' then 'homework' when 'b_ready' then 'dressing' when 'b_care' then 'care'
                      when 'b_social' then 'social' when 'b_upset' then 'calm' when 'b_harm' then 'calm' when 'b_talk' then 'calm' when 'b_calm' then 'calm' end
$$;
revoke execute on function public.topic_behavior_link(text) from public, anon, authenticated;

-- Panel: davranış konuları (yalnız sayı, son 4 tam hafta + 12 haftalık gidiş)
create or replace function public.admin_topic_behaviors()
returns jsonb language plpgsql security definer set search_path = '' set statement_timeout = '50s' as $$
declare k integer := greatest(public.analysis_min_cell(), 10); e date := date_trunc('week', now() at time zone 'Europe/Istanbul')::date - 1; res jsonb; tot integer; bolum jsonb;
begin
  perform public.admin_require(array['owner']);
  perform public.analysis_gate();
  if not public.topics_behavior_on() then
    return jsonb_build_object('on', false, 'legal', coalesce((select c.value ->> 'topics_behavior_legal' = 'consent' from public.app_config c where c.key = 'analysis'), false));
  end if;
  perform public.topic_behavior_roll();
  drop table if exists pg_temp.bt, pg_temp.tw, pg_temp.t1;
  create temp table bt on commit drop as select x.*, x.day > e - 28 as cur from public.topic_behavior_rows(e - 55, e) x;
  select count(distinct x.who) into tot from pg_temp.bt x where x.cur;
  if tot < k then return jsonb_build_object('on', true, 'people', null, 'min_cell', k); end if;
  create temp table tw on commit drop as select distinct 'konu' as r, x.topic as c, x.who from pg_temp.bt x where x.cur;
  perform public.platform_hide(k);
  create temp table t1 on commit drop as select t.c as topic, t.people from pg_temp.tc t where not t.hid;
  -- konu × yaş ve konu × gün bölümü: yalnız görünen konularda
  drop table if exists pg_temp.tw;
  create temp table tw on commit drop as
    select distinct x.topic || '|a' as r, 'a|' || coalesce(x.age_band, '?') as c, x.who from pg_temp.bt x join pg_temp.t1 on t1.topic = x.topic where x.cur
    union select distinct x.topic || '|p', 'p|' || coalesce(x.part, '?'), x.who from pg_temp.bt x join pg_temp.t1 on t1.topic = x.topic where x.cur;
  perform public.platform_hide(k);
  select jsonb_object_agg(q.topic, q.j) into bolum from (
    select split_part(t.r, '|', 1) as topic, jsonb_agg(jsonb_build_object('dim', case split_part(t.r, '|', 2) when 'a' then 'age_band' else 'part' end, 'val', split_part(t.c, '|', 2), 'people', t.people / 5 * 5) order by t.r, t.c) as j
      from pg_temp.tc t where not t.hid and split_part(t.c, '|', 2) <> '?' group by 1) q;
  select coalesce(jsonb_agg(jsonb_build_object('topic', t.topic, 'people', t.people / 5 * 5, 'reach', round(100.0 * t.people / tot), 'records', round(v.n / 5.0) * 5, 'strong', round(100.0 * v.hi / v.n),
           'prev', case when v.p0 >= k then round(v.n0 / 5.0) * 5 end, 'cells', coalesce(bolum -> t.topic, '[]'::jsonb),
           'trend', (select jsonb_agg(w.records order by g.w) from generate_series(e - 83, e, interval '7 days') g(w) left join public.behavior_topic_weeks w on w.week = g.w::date and w.topic = t.topic),
           'link', public.topic_behavior_link(t.topic), 'options', case when public.topic_behavior_link(t.topic) is not null then public.platform_options(public.topic_behavior_link(t.topic), null) end)
           order by v.n desc, t.topic), '[]'::jsonb) into res
    from pg_temp.t1 t cross join lateral (select count(*) filter (where b.cur) as n, count(*) filter (where b.cur and b.hi) as hi, count(*) filter (where not b.cur) as n0, count(distinct b.who) filter (where not b.cur) as p0
                                            from pg_temp.bt b where b.topic = t.topic) v;
  return jsonb_build_object('on', true, 'people', tot / 5 * 5, 'min_cell', k, 'from', e - 27, 'to', e, 'cells', res, 'labels', (select jsonb_object_agg(l.key, l.label) from public.topic_labels('behavior') l));
end $$;
revoke execute on function public.admin_topic_behaviors() from public, anon;
grant execute on function public.admin_topic_behaviors() to authenticated;

-- ---------------------------------------------------------------------
-- Panel: sürümler, ölçü ve canlı rutinlerde ne kadarının konusu bulunuyor
-- ---------------------------------------------------------------------
create or replace function public.admin_topic_quality(p_kind text)
returns jsonb language plpgsql security definer set search_path = '' set statement_timeout = '50s' as $$
declare k integer := public.analysis_min_cell(); live jsonb; cur integer; cfg jsonb;
begin
  perform public.admin_require(array['owner']);
  if p_kind is null or p_kind not in ('routine', 'behavior') then raise exception 'Geçersiz istek'; end if;
  cur := public.topic_active(p_kind);
  select value into cfg from public.app_config where key = 'analysis';
  if p_kind = 'routine' and public.analysis_on() and public.analysis_topics_on() then
    with j as materialized (select t.family_id as who, c.conf, c.topic <> 'other' as found from public.topic_tasks() c join public.tasks t on t.id = c.id where not public.is_internal('family', t.family_id)),
    g as (select j.found, count(*) as n, count(distinct j.who) as p from j group by 1)
    select case when (select count(distinct j.who) from j) < k then jsonb_build_object('routines', null)
                else jsonb_build_object('routines', round((select sum(g.n) from g) / 10.0) * 10,
                       'found', case when not exists (select 1 from g where g.p < k) then round(100.0 * coalesce((select g.n from g where g.found), 0) / (select sum(g.n) from g)) end) end into live;
  end if;
  return jsonb_build_object('kind', p_kind, 'active', cur, 'min_cell', k, 'live', live,
    'on', case p_kind when 'routine' then public.analysis_topics_on() else public.topics_behavior_on() end,
    'legal', coalesce(case p_kind when 'routine' then cfg -> 'topics_routine_legal' = 'true'::jsonb else cfg ->> 'topics_behavior_legal' = 'consent' end, false),
    'labels', (select jsonb_object_agg(l.key, l.label) from public.topic_labels(p_kind) l),
    'versions', (select coalesce(jsonb_agg(jsonb_build_object('no', v.no, 'title', v.title, 'note', v.note, 'status', v.status, 'created_at', v.created_at, 'activated_at', v.activated_at,
                   'blocked', case when v.status <> 'active' then public.topic_blocked(p_kind, v.no) end, 'check', public.topic_measure(p_kind, v.no) - 'topics' - 'misses') order by v.no desc), '[]'::jsonb)
                   from public.topic_versions v where v.kind = p_kind),
    'detail', public.topic_measure(p_kind, coalesce(cur, (select max(v.no) from public.topic_versions v where v.kind = p_kind))));
end $$;
revoke execute on function public.admin_topic_quality(text) from public, anon;
grant execute on function public.admin_topic_quality(text) to authenticated;

-- Deneme kutusu: yazılan ad saklanmaz, günlüğe düşmez
create or replace function public.admin_topic_try(p_kind text, p_text text, p_icon text default '')
returns jsonb language plpgsql security definer set search_path = '' as $$
declare res jsonb;
begin
  perform public.admin_require(array['owner']);
  if p_kind is null or p_kind not in ('routine', 'behavior') or char_length(coalesce(p_text, '')) not between 1 and 160 or char_length(coalesce(p_icon, '')) > 16 then raise exception 'Geçersiz istek'; end if;
  select jsonb_agg(jsonb_build_object('no', v.no, 'status', v.status, 'topic', c.topic, 'conf', c.conf, 'why', c.why) order by v.no desc) into res
    from public.topic_versions v cross join lateral public.topic_classify(p_kind, v.no, array[p_text], array[coalesce(p_icon, '')]) c where v.kind = p_kind;
  return coalesce(res, '[]'::jsonb);
end $$;
revoke execute on function public.admin_topic_try(text, text, text) from public, anon;
grant execute on function public.admin_topic_try(text, text, text) to authenticated;

-- Göstergelerin ham satırları: konu artık sürümlü sınıflamadan (önceki tanım 20261225090000_analysis.sql; başka fark yok)
create or replace function public.analysis_facts(p_metric text, p_from date, p_to date)
returns table (who uuid, child uuid, day date, hr integer, num numeric, den numeric,
               skill text, difficulty text, part text, kind text, app text, platform text, version text, topic text)
language plpgsql stable security definer set search_path = '' as $$
declare tz constant text := 'Europe/Istanbul';
begin
  if p_metric = 'routine_rate' then   -- bugün sayılmaz: gün bitmeden oran düşük görünür
    return query
      with tk as materialized (select x.id, x.topic from public.topic_tasks() x)
      select a.family_id, a.child_id, g.d::date, null::integer,
             (case when c.status in ('pending', 'approved') then 1 else 0 end)::numeric, 1::numeric,
             t.skill, a.difficulty, t.day_part, null::text, null::text, null::text, null::text, tk.topic
        from public.tasks t
        join tk on tk.id = t.id
        join public.task_assignments a on a.task_id = t.id
        cross join lateral generate_series(greatest(p_from, t.start_date, (t.created_at at time zone tz)::date)::timestamp,
                                           least(p_to, coalesce(t.end_date, p_to), (now() at time zone tz)::date - 1)::timestamp, interval '1 day') g(d)
        left join public.completions c on c.task_id = t.id and c.child_id = a.child_id and c.date = g.d::date
       where (t.recurring and t.repeat_kind = 'daily') or public.task_occurs_on(t, g.d::date);   -- her gün olanda başlangıç/bitiş yukarıda; işlev çağrısı pahalı
  elsif p_metric in ('routine_done', 'declined_rate', 'declined_reasons', 'approval_hours', 'approval_late') then
    return query
      with tk as materialized (select x.id, x.topic from public.topic_tasks() x)
      select c.family_id, c.child_id, c.date, extract(hour from c.child_done_at at time zone tz)::integer,
             case p_metric when 'declined_rate' then (c.status = 'declined')::integer::numeric
                           when 'approval_hours' then (extract(epoch from c.reviewed_at - c.child_done_at) / 3600)::numeric
                           when 'approval_late' then (c.reviewed_at - c.child_done_at > interval '24 hours')::integer::numeric
                           else 1::numeric end,
             1::numeric, t.skill, a.difficulty, t.day_part,
             case when p_metric = 'declined_reasons' then coalesce(c.decline_reason, 'none') end, null::text, null::text, null::text, tk.topic
        from public.completions c
        join public.tasks t on t.id = c.task_id
        join tk on tk.id = t.id
        left join public.task_assignments a on a.task_id = c.task_id and a.child_id = c.child_id
       where c.date between p_from and p_to
         and case p_metric when 'routine_done' then c.status in ('pending', 'approved')
                           when 'declined_reasons' then c.status = 'declined'
                           when 'approval_hours' then c.reviewed_by is not null and c.reviewed_at >= c.child_done_at
                           when 'approval_late' then c.reviewed_by is not null and c.reviewed_at >= c.child_done_at
                           else true end;
  elsif p_metric = 'reward_requests' then
    return query
      select r.family_id, r.child_id, (r.created_at at time zone tz)::date, null::integer, r.quantity::numeric, 1::numeric,
             null::text, null::text, null::text, r.status, null::text, null::text, null::text, null::text
        from public.reward_requests r
       where (r.created_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'coin_flow' then   -- kazanılan ve harcanan İnci; miktarın kendisi, yön kind'da
    return query
      select l.family_id, l.child_id, (l.created_at at time zone tz)::date, null::integer, abs(l.amount)::numeric, 1::numeric,
             null::text, null::text, null::text, l.reason, null::text, null::text, null::text, null::text
        from public.coin_ledger l where (l.created_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'new_families' then
    return query
      select f.id, null::uuid, (f.created_at at time zone tz)::date, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, null::text, null::text, null::text, null::text, null::text
        from public.families f where (f.created_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'activation' then   -- gün = kayıt günü; yalnız ilk 7 günü dolan aile. Adımlar birbirinden bağımsız sayılır
    return query
      select f.id, null::uuid, f.since, null::integer, s.ok::integer::numeric, 1::numeric,
             null::text, null::text, null::text, s.k, null::text, null::text, null::text, null::text
        from (select x.id, x.created_at, (x.created_at at time zone tz)::date as since from public.families x) f
       cross join lateral (values
         ('1_child', exists (select 1 from public.children c where c.family_id = f.id and c.created_at < f.created_at + interval '7 days')),
         ('2_routine', exists (select 1 from public.tasks t where t.family_id = f.id and t.created_at < f.created_at + interval '7 days')),
         ('3_game', exists (select 1 from public.children c join public.activity_days y on y.user_id = c.user_id and y.app = 'child'
                             where c.family_id = f.id and y.day <= f.since + 6)),
         ('4_done', exists (select 1 from public.completions c where c.family_id = f.id and c.status <> 'declined' and c.child_done_at < f.created_at + interval '7 days')),
         ('5_approve', exists (select 1 from public.completions c where c.family_id = f.id and c.reviewed_by is not null and c.reviewed_at < f.created_at + interval '7 days'))) s(k, ok)
       where f.since between p_from and least(p_to, (now() at time zone tz)::date - 8);
  elsif p_metric = 'retention' then   -- gün = kayıt günü; o hafta içinde Moyo'yu en az bir gün açan aile. Yalnız haftası dolan aile
    return query
      select f.id, null::uuid, f.since, null::integer,
             (exists (select 1 from public.profiles p join public.activity_days y on y.user_id = p.id and y.app = 'parent'
                       where p.family_id = f.id and y.day between f.since + 7 * w.n - 7 and f.since + 7 * w.n - 1))::integer::numeric, 1::numeric,
             null::text, null::text, null::text, 'w' || lpad(w.n::text, 2, '0'), null::text, null::text, null::text, null::text
        from (select x.id, (x.created_at at time zone tz)::date as since from public.families x) f
       cross join (values (2), (4), (8), (12)) w(n)
       where f.since between p_from and p_to and f.since + 7 * w.n - 1 < (now() at time zone tz)::date;
  elsif p_metric = 'premium_rate' then   -- gün = kayıt günü; mağazadan ya da webden üyelik başlatmış aile (elle verilen sayılmaz). Kayıttan 14 gün geçmiş olmalı
    return query
      select f.id, null::uuid, f.since, null::integer,
             (exists (select 1 from public.family_subscriptions s where s.family_id = f.id and s.source <> 'manual' and (s.plan = 'premium' or s.started_at is not null)))::integer::numeric,
             1::numeric, null::text, null::text, null::text, null::text, null::text, null::text, null::text, null::text
        from (select x.id, (x.created_at at time zone tz)::date as since from public.families x) f
       where f.since between p_from and least(p_to, (now() at time zone tz)::date - 14);
  elsif p_metric = 'nudge_open' then
    return query
      select p.family_id, null::uuid, l.day, null::integer, (l.opened_at is not null)::integer::numeric, 1::numeric,
             null::text, null::text, null::text, l.rule_key, null::text, null::text, null::text, null::text
        from public.nudge_log l join public.profiles p on p.id = l.user_id
       where l.product = 'parent' and l.result = 'sent' and l.day between p_from and least(p_to, (now() at time zone tz)::date - 2);
  elsif p_metric = 'active_families' then
    return query
      select coalesce(p.family_id, c.family_id), c.id, d.day, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, null::text, d.app, u.platform, u.app_version, null::text
        from public.activity_days d
        left join public.profiles p on p.id = d.user_id and d.app = 'parent'
        left join public.children c on c.user_id = d.user_id and d.app = 'child'
        left join public.user_activity u on u.user_id = d.user_id and u.app = d.app
       where d.app in ('parent', 'child') and d.day between p_from and p_to and coalesce(p.family_id, c.family_id) is not null;
  elsif p_metric = 'feature_use' then
    return query
      select p.family_id, null::uuid, (e.occurred_at at time zone tz)::date, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, e.event, e.app, e.platform, e.app_version, null::text
        from public.app_events e join public.profiles p on p.id = e.user_id
       where e.app = 'parent' and e.event <> 'app.open' and (e.occurred_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'suggestion_accept' then
    return query
      select s.family_id, s.child_id, (s.decided_at at time zone tz)::date, null::integer,
             (s.status = 'accepted')::integer::numeric, 1::numeric, s.skill, s.difficulty, null::text, null::text, null::text, null::text, null::text, null::text
        from public.clinic_task_suggestions s
       where s.status in ('accepted', 'declined') and (s.decided_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'clinic_active' then
    return query
      select d.user_id, null::uuid, d.day, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, null::text, d.app, u.platform, u.app_version, null::text
        from public.activity_days d
        join public.clinicians c on c.id = d.user_id
        left join public.user_activity u on u.user_id = d.user_id and u.app = d.app
       where d.app = 'clinic' and d.day between p_from and p_to;
  elsif p_metric = 'clinic_feature_use' then
    return query
      select e.user_id, null::uuid, (e.occurred_at at time zone tz)::date, null::integer, 1::numeric, 1::numeric,
             null::text, null::text, null::text, e.event, e.app, e.platform, e.app_version, null::text
        from public.app_events e join public.clinicians c on c.id = e.user_id
       where e.app = 'clinic' and e.event <> 'app.open' and (e.occurred_at at time zone tz)::date between p_from and p_to;
  elsif p_metric = 'behavior_count' and public.analysis_behavior_on() then
    -- yalnız ebeveynin kendi kaydı; metin alanları ve ses okunmaz
    return query
      select b.family_id, b.child_id, (b.occurred_at at time zone tz)::date, extract(hour from b.occurred_at at time zone tz)::integer,
             1::numeric, 1::numeric, null::text, null::text, b.day_part, b.intensity::text, null::text, null::text, null::text, null::text   -- davranış yazısı hiç okunmaz (hukuk_notlari AD)
        from public.abc_events b
       where (b.occurred_at at time zone tz)::date between p_from and p_to;
  end if;
end $$;
revoke execute on function public.analysis_facts(text, date, date) from public, anon, authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 2/4 20261225181000_topic_data.sql ====
-- =====================================================================
-- Konu sınıflamasının kural sürümleri ve deneme seti. ÜRETİLEN DOSYA: python3 tools/konu_sql.py
-- Kaynak: veri/konu_kurallari.json, veri/konu_deneme_seti.json. Deneme setindeki bütün metinler bizim yazdığımız örneklerdir;
-- hiçbir ailenin yazısı yoktur. Önce 20261225180000_topic_versions.sql. Tekrar çalıştırılabilir.
-- =====================================================================
insert into public.topic_gold (kind, part, text, icon, topic) values
  ('routine', 'library', 'Akşam yemeğinden sonra toplamaya yardım et', '🍽️', 'chores'),
  ('routine', 'library', 'Akşam yemeğini hazırlamaya yardım et', '🍲', 'chores'),
  ('routine', 'library', 'Anne ya da babana bugün neye yardım edebileceğini sor', '🙋', 'chores'),
  ('routine', 'library', 'Annen ya da baban isteyince yardım et', '🙋', 'chores'),
  ('routine', 'library', 'Annen ya da babanla bahçedeki yaprakları topla', '🍁', 'chores'),
  ('routine', 'library', 'Araba yıkamaya yardım et', '🚗', 'chores'),
  ('routine', 'library', 'Arabayı yıka', '🚗', 'chores'),
  ('routine', 'library', 'Ayakkabılarını yerine koy', '👟', 'tidy'),
  ('routine', 'library', 'Bahçe işlerine yardım et', '🌳', 'chores'),
  ('routine', 'library', 'Bahçede yardım et', '🌱', 'chores'),
  ('routine', 'library', 'Bahçedeki yaprakları tırmıkla', '🍂', 'chores'),
  ('routine', 'library', 'Banyo çöp kutusunu boşalt', '🗑️', 'chores'),
  ('routine', 'library', 'Banyodaki havluları as', '🧻', 'chores'),
  ('routine', 'library', 'Banyoyu temizle', '🛁', 'chores'),
  ('routine', 'library', 'Basit bir yemeği hazırlamaya yardım et', '🥘', 'chores'),
  ('routine', 'library', 'Başkası konuşurken sözünü kesmeden bekle', '✋', 'social'),
  ('routine', 'library', 'Bulaşık makinesini boşalt', '🍽️', 'chores'),
  ('routine', 'library', 'Bulaşık makinesini doldur', '🍽️', 'chores'),
  ('routine', 'library', 'Bulaşıkları yıka', '🧽', 'chores'),
  ('routine', 'library', 'Büyüklerinin söylediğini tartışmadan yap', '👂', 'other'),
  ('routine', 'library', 'Camları sil', '🪟', 'chores'),
  ('routine', 'library', 'Elektrik süpürgesi çekmeye yardım et', '🧹', 'chores'),
  ('routine', 'library', 'Ev işlerine yardım etmeyi teklif et', '🙌', 'chores'),
  ('routine', 'library', 'Evcil hayvanına mama ve su ver', '🐾', 'pet'),
  ('routine', 'library', 'Evdeki küçük tamirlere yardım et', '🔨', 'chores'),
  ('routine', 'library', 'Eve gelince arabadan eşyaları taşı', '🚙', 'chores'),
  ('routine', 'library', 'Evin genel düzenine yardım et', '🏠', 'chores'),
  ('routine', 'library', 'Garajı ya da depoyu temizlemeye yardım et', '🧰', 'chores'),
  ('routine', 'library', 'Geri dönüşüm kutusunu çıkar', '♻️', 'chores'),
  ('routine', 'library', 'Geri dönüşüm ve çöpü ayır', '♻️', 'chores'),
  ('routine', 'library', 'Hafif market poşetlerini taşımaya yardım et', '🛍️', 'chores'),
  ('routine', 'library', 'Haftalık ev temizliğine yardım et', '🧽', 'chores'),
  ('routine', 'library', 'Her yemekten sonra tabağını lavaboya bırak', '🥣', 'chores'),
  ('routine', 'library', 'Kahvaltı için çay hazırlığına yardım et', '🫖', 'chores'),
  ('routine', 'library', 'Kahvaltıdan sonra toplamaya yardım et', '🍳', 'chores'),
  ('routine', 'library', 'Kardeşine ödevinde yardım et', '📖', 'other'),
  ('routine', 'library', 'Kendinin komik bir fotoğrafını çek', '🤳', 'create'),
  ('routine', 'library', 'Kimseyi şikâyet etmeden kendi işine odaklan', '🤫', 'other'),
  ('routine', 'library', 'Kirli kıyafetlerini sepete at', '🧺', 'chores'),
  ('routine', 'library', 'Market alışverişine yardım et', '🛒', 'chores'),
  ('routine', 'library', 'Market alışverişini yerleştirmeye yardım et', '🧃', 'chores'),
  ('routine', 'library', 'Mobilyaların tozunu almaya yardım et', '🪶', 'chores'),
  ('routine', 'library', 'Mutfak masasını kur', '🍴', 'chores'),
  ('routine', 'library', 'Mutfak masasını sil', '🧽', 'chores'),
  ('routine', 'library', 'Odanı topla (oyuncak, kıyafet, yatak)', '🧹', 'tidy'),
  ('routine', 'library', 'Oyuncaklarını düzenle', '🧸', 'tidy'),
  ('routine', 'library', 'Oyundan sonra ortalığı topla', '🧸', 'tidy'),
  ('routine', 'library', 'Plastik bulaşıkları yıka (bir büyüğünle)', '🧽', 'chores'),
  ('routine', 'library', 'Posta kutusundaki mektupları getir', '📬', 'chores'),
  ('routine', 'library', 'Sofrayı kurmaya yardım et', '🍴', 'chores'),
  ('routine', 'library', 'Sofrayı toplamaya yardım et', '🍽️', 'chores'),
  ('routine', 'library', 'Söylenmeden annene ya da babana yardım et', '⭐', 'chores'),
  ('routine', 'library', 'Söylenmeden oyuncaklarını topla', '🧸', 'tidy'),
  ('routine', 'library', 'Temiz tabakları yerleştir (kesici aletler hariç!)', '🍽️', 'chores'),
  ('routine', 'library', 'Temiz çamaşırları yerleştir', '👕', 'chores'),
  ('routine', 'library', 'Tuvalet kâğıdını değiştir', '🧻', 'chores'),
  ('routine', 'library', 'Yatak çarşafını değiştir', '🛏️', 'chores'),
  ('routine', 'library', 'Yatmadan önce oyuncaklarını topla', '🧸', 'tidy'),
  ('routine', 'library', 'Yeni bir selamlaşma uydur', '✋', 'social'),
  ('routine', 'library', 'Yerleri süpür', '🧹', 'chores'),
  ('routine', 'library', 'Çamaşır makinesini çalıştırmaya yardım et', '🧺', 'chores'),
  ('routine', 'library', 'Çamaşırları ayırmaya yardım et', '👕', 'chores'),
  ('routine', 'library', 'Çiçekleri sula', '🪴', 'pet'),
  ('routine', 'library', 'Çöpü çıkar', '🗑️', 'chores'),
  ('routine', 'library', 'Çöpü çıkarmaya yardım et', '🗑️', 'chores'),
  ('routine', 'library', '1 dakika derin nefes egzersizi yap', '🌬️', 'calm'),
  ('routine', 'library', '10 dakika meditasyon yap', '🧘', 'calm'),
  ('routine', 'library', '15 dakika meditasyon yap', '🧘', 'calm'),
  ('routine', 'library', '2 dakika dans et', '🕺', 'move'),
  ('routine', 'library', '5 kez derin nefes al', '🌬️', 'calm'),
  ('routine', 'library', 'Ailene bir not yaz', '📝', 'social'),
  ('routine', 'library', 'Ailene nasıl hissettiğini anlatan bir not yaz', '💌', 'calm'),
  ('routine', 'library', 'Bir büyüğünle doğa yürüyüşünde yaprak ya da taş topla', '🍂', 'move'),
  ('routine', 'library', 'Bir duygu çizelgesi yap ve bugün doldur', '🌈', 'calm'),
  ('routine', 'library', 'Bir resim çiz ve annene ya da babana göster', '🖍️', 'create'),
  ('routine', 'library', 'Bu hafta minnet duyduğun şeyleri yaz', '🙏', 'calm'),
  ('routine', 'library', 'Bugün olumlu ol', '😊', 'calm'),
  ('routine', 'library', 'Bugünün 3 güzel şeyini yaz', '✨', 'calm'),
  ('routine', 'library', 'Cevap vermeden önce sakinleşmek için 5–10 dakika ara ver', '⏸️', 'calm'),
  ('routine', 'library', 'Duygularını annen ya da babanla konuş', '💭', 'calm'),
  ('routine', 'library', 'En çok neden korktuğunu yaz', '🫂', 'calm'),
  ('routine', 'library', 'Evinin haritasını çiz ve ailene göster', '🗺️', 'create'),
  ('routine', 'library', 'Günlük tutmaya başla', '📓', 'calm'),
  ('routine', 'library', 'Gününü günlüğüne yaz', '📓', 'calm'),
  ('routine', 'library', 'Havalı bir şey boya!', '🎨', 'create'),
  ('routine', 'library', 'Kendine yapacak bir iş bul ve bitir', '💡', 'other'),
  ('routine', 'library', 'Minnet defteri tutmaya başla', '📔', 'calm'),
  ('routine', 'library', 'Minnet defterine yeni bir şey yaz', '📔', 'calm'),
  ('routine', 'library', 'Odanda dans partisi yap', '🎶', 'move'),
  ('routine', 'library', 'Sabah 5–10 dakika esne', '🌅', 'move'),
  ('routine', 'library', 'Seni mutlu eden şeyleri yaz', '😊', 'calm'),
  ('routine', 'library', 'Tebeşirle kaldırımı süsle', '🖍️', 'create'),
  ('routine', 'library', 'Yeni bir dans hareketi uydur', '💃', 'move'),
  ('routine', 'library', 'Üzüldüğünde 5 kez derin nefes al', '🌬️', 'calm'),
  ('routine', 'library', '''B'' harfiyle başlayan 5 şey bul', '🔤', 'homework'),
  ('routine', 'library', '10 dakika kitap oku', '📖', 'reading'),
  ('routine', 'library', '100 parçalı yapboz yap', '🧩', 'create'),
  ('routine', 'library', '15 dakika enstrüman çal', '🎹', 'create'),
  ('routine', 'library', '15 dakika kendi başına kitap oku', '📖', 'reading'),
  ('routine', 'library', '20 dakika kitap oku', '📖', 'reading'),
  ('routine', 'library', 'Ailene bugünle ilgili bir hikâye anlat', '📖', 'social'),
  ('routine', 'library', 'Akşam yemeği için bir fıkra yaz', '😂', 'create'),
  ('routine', 'library', 'Alfabeyi söylemeyi çalış', '🔠', 'homework'),
  ('routine', 'library', 'Alfabeyi yazmayı çalış', '✍️', 'homework'),
  ('routine', 'library', 'Bir kitabı baştan sona oku', '📚', 'reading'),
  ('routine', 'library', 'Bir matematik çalışma sayfası çöz', '➗', 'homework'),
  ('routine', 'library', 'Bir ödevini yap', '✏️', 'homework'),
  ('routine', 'library', 'Birine yeni bir şey öğret', '🧑‍🏫', 'social'),
  ('routine', 'library', 'Bisiklet sürmeyi öğren (kask ve destek tekerleriyle)', '🚲', 'move'),
  ('routine', 'library', 'Bitkileri tanımayı öğren', '🌿', 'other'),
  ('routine', 'library', 'Bütün ödevlerini bitir', '📚', 'homework'),
  ('routine', 'library', 'Dijital haritayla yol bulmayı öğren', '📱', 'other'),
  ('routine', 'library', 'Ev adresini ezberle', '🏡', 'other'),
  ('routine', 'library', 'Farklı düğümler atmayı öğren', '🪢', 'other'),
  ('routine', 'library', 'Gelecek haftanın ödevine başla', '📚', 'homework'),
  ('routine', 'library', 'Gününü çiz ya da yaz', '📝', 'calm'),
  ('routine', 'library', 'Kesik ya da yarayı temizlemeyi öğren', '🩹', 'other'),
  ('routine', 'library', 'Kravat bağlamayı öğren', '👔', 'dressing'),
  ('routine', 'library', 'Küçük bir resim sergisi hazırla', '🖼️', 'create'),
  ('routine', 'library', 'Okula git', '🏫', 'school'),
  ('routine', 'library', 'Satranç öğren', '♟️', 'create'),
  ('routine', 'library', 'Sayıları yazmayı çalış', '🔢', 'homework'),
  ('routine', 'library', 'Temel ilk yardımı öğren', '⛑️', 'other'),
  ('routine', 'library', 'Yaklaşan bir sınava ya da yazılıya hazırlan', '📖', 'homework'),
  ('routine', 'library', 'Yapman gereken ödevleri bir listeye yaz', '📋', 'homework'),
  ('routine', 'library', 'Yatmadan önce ailene 3 ilginç bilgi anlat', '🦉', 'social'),
  ('routine', 'library', 'Yatmadan önce kitap oku', '📖', 'reading'),
  ('routine', 'library', 'Yemek yaparken malzemeleri ölçmeye yardım et', '🥄', 'chores'),
  ('routine', 'library', 'Yeni bir dil öğrenmeye başla', '🌍', 'homework'),
  ('routine', 'library', 'Yeni bir enstrümana başla', '🎸', 'create'),
  ('routine', 'library', 'Yeni bir oyun öğren', '🎲', 'create'),
  ('routine', 'library', 'Yeni bir sandviç tarifi uydur', '🥪', 'other'),
  ('routine', 'library', 'Zehirli bitki ve hayvanları tanımayı öğren', '⚠️', 'other'),
  ('routine', 'library', 'Çarpım tablosunu tekrar et', '✖️', 'homework'),
  ('routine', 'library', 'Ödevini saat 17.00''den önce bitir', '⏰', 'homework'),
  ('routine', 'library', 'Öğrendiğin bir şeyi paylaş', '💡', 'social'),
  ('routine', 'library', '1 dakika esneme yap', '🙆', 'move'),
  ('routine', 'library', '1 dakika yerinde koş', '🏃', 'move'),
  ('routine', 'library', '10 burpee yap', '🏋️', 'move'),
  ('routine', 'library', '10 dakika esneme yap', '🧘', 'move'),
  ('routine', 'library', '10 zıplama hareketi (jumping jack) yap', '🤸', 'move'),
  ('routine', 'library', '20 mekik çek', '🏃', 'move'),
  ('routine', 'library', '20 şınav çek', '💪', 'move'),
  ('routine', 'library', '3 km koş (süreni tut!)', '🏃', 'move'),
  ('routine', 'library', '3 şınav çek', '💪', 'move'),
  ('routine', 'library', '30 dakika spor yap', '🏅', 'move'),
  ('routine', 'library', '30 dakika spor çalış', '🏀', 'move'),
  ('routine', 'library', '5 farklı meyve ve sebze ye', '🥕', 'food'),
  ('routine', 'library', '5 mekik çek', '🏃', 'move'),
  ('routine', 'library', '5 şınav çek', '💪', 'move'),
  ('routine', 'library', 'Annen ya da babanla doğa yürüyüşüne çık', '🥾', 'move'),
  ('routine', 'library', 'Annen ya da babanla koşuya çık', '🏃', 'move'),
  ('routine', 'library', 'Annen ya da babanla köpeği yürüyüşe çıkar', '🐕', 'pet'),
  ('routine', 'library', 'Annen ya da babanla top yakalama oyna', '⚾', 'move'),
  ('routine', 'library', 'Annen ya da babanın yardımıyla banyo yap', '🛁', 'care'),
  ('routine', 'library', 'Ayakkabılarını kendin giy', '👟', 'dressing'),
  ('routine', 'library', 'Az şekerli bir öğün ye', '🍎', 'food'),
  ('routine', 'library', 'Bisiklet sür', '🚲', 'move'),
  ('routine', 'library', 'Bol su iç', '💧', 'food'),
  ('routine', 'library', 'Deodorant kullan', '🧴', 'care'),
  ('routine', 'library', 'Diş ipi kullan', '🦷', 'care'),
  ('routine', 'library', 'Dışarıda oyna!', '🌞', 'move'),
  ('routine', 'library', 'Endişelendiğinde bile cesur ol', '🦁', 'calm'),
  ('routine', 'library', 'Gün boyunca 8 bardak su iç', '💧', 'food'),
  ('routine', 'library', 'Günde 3 öğün ye', '🍽️', 'food'),
  ('routine', 'library', 'Havuzda 1 tur yüz', '🏊', 'move'),
  ('routine', 'library', 'Kahvaltını yap', '🥣', 'food'),
  ('routine', 'library', 'Köpeği yürüyüşe çıkar', '🐕', 'pet'),
  ('routine', 'library', 'Sabah dişlerini fırçala', '🪥', 'care'),
  ('routine', 'library', 'Sabah ve akşam dişlerini fırçala', '🪥', 'care'),
  ('routine', 'library', 'Saçını tara', '💇', 'care'),
  ('routine', 'library', 'Sağlıklı bir akşam yemeği ye', '🥗', 'food'),
  ('routine', 'library', 'Sağlıklı bir öğle yemeği ye', '🥪', 'food'),
  ('routine', 'library', 'Sebzelerini ye', '🥦', 'food'),
  ('routine', 'library', 'Vitaminini ya da ilacını al (bir büyüğünle)', '💊', 'care'),
  ('routine', 'library', 'Yatmadan önce dişlerini fırçala', '🪥', 'care'),
  ('routine', 'library', 'Yemekten önce ellerini yıka', '🧼', 'care'),
  ('routine', 'library', 'Yemeğini söylenmeden ye', '😋', 'food'),
  ('routine', 'library', 'Yeni bir spor öğren', '⚽', 'move'),
  ('routine', 'library', 'Yüzme kulaçlarını çalış', '🏊', 'move'),
  ('routine', 'library', 'Yüzmeyi öğren', '🏊', 'move'),
  ('routine', 'library', 'Yüzünü yıka', '🫧', 'care'),
  ('routine', 'library', 'İp atlamayı çalış (bir büyüğünle)', '🪢', 'move'),
  ('routine', 'library', 'İstemediğin eğlenceli bir etkinliği dene', '🎢', 'other'),
  ('routine', 'library', '''Hayır'' cevabını tartışmadan kabul et', '🙂', 'other'),
  ('routine', 'library', '5 dakikadan kısa sürede giyin', '⏱️', 'dressing'),
  ('routine', 'library', '6 kelimelik bir hikâye yaz', '📜', 'create'),
  ('routine', 'library', 'Adını süslü harflerle yaz', '✒️', 'create'),
  ('routine', 'library', 'Aile için bir yemek hazırla (bir büyüğünle)', '👩‍🍳', 'chores'),
  ('routine', 'library', 'Akşam uyku hazırlığını kendin yap', '🌙', 'sleep'),
  ('routine', 'library', 'Alarmla kendin uyan', '⏰', 'dressing'),
  ('routine', 'library', 'Ayakkabı bağlamayı çalış', '👟', 'dressing'),
  ('routine', 'library', 'Bir aile üyeni çiz ve resmi ona hediye et', '🎨', 'create'),
  ('routine', 'library', 'Bir fikrin için küçük bir iş planı yaz', '💼', 'plan'),
  ('routine', 'library', 'Bir işi büyüklerinden yardım almadan bitir', '💪', 'other'),
  ('routine', 'library', 'Bir yapbozu vazgeçmeden bitir', '🧩', 'create'),
  ('routine', 'library', 'Biriktirmek istediğin bir şey seç', '🎯', 'plan'),
  ('routine', 'library', 'Bu ay için 5 hedef yaz ve ailene göster', '🎯', 'plan'),
  ('routine', 'library', 'Bugün ne yapmak istediğini ailene anlat', '🗣️', 'other'),
  ('routine', 'library', 'Bütün gece kendi yatağında uyu', '🛏️', 'sleep'),
  ('routine', 'library', 'Büyüklerin telefondayken sessizce bekle', '🤫', 'social'),
  ('routine', 'library', 'Büyüyünce ne olmak istediğini yaz', '🌟', 'other'),
  ('routine', 'library', 'Büyüyünce ne olmak istediğini çiz', '🌟', 'create'),
  ('routine', 'library', 'Evde bozuk bir şeyi onar (bir büyüğünle)', '🔧', 'chores'),
  ('routine', 'library', 'Eşyalarını topla', '🎒', 'tidy'),
  ('routine', 'library', 'Günün bütün maceralarını bitir', '🎯', 'other'),
  ('routine', 'library', 'Gününü planla', '📅', 'plan'),
  ('routine', 'library', 'Hafta sonu için 3 dilek yaz', '🌈', 'plan'),
  ('routine', 'library', 'Haftalık ders çalışma planı yap', '🗓️', 'other'),
  ('routine', 'library', 'Haftalık hedeflerini belirle!', '🎯', 'plan'),
  ('routine', 'library', 'Haftanın planını yap', '🗓️', 'plan'),
  ('routine', 'library', 'Harçlığın için küçük bir bütçe yap', '💰', 'plan'),
  ('routine', 'library', 'Kalkınca odanı topla', '🛏️', 'tidy'),
  ('routine', 'library', 'Kendi kendine giyinmeyi dene!', '👕', 'dressing'),
  ('routine', 'library', 'Kendi çamaşırını yıka', '🧺', 'chores'),
  ('routine', 'library', 'Kendine bir atıştırmalık hazırla', '🍎', 'food'),
  ('routine', 'library', 'Kumbara edin', '🐷', 'plan'),
  ('routine', 'library', 'Kumbarana biraz para at', '🐷', 'plan'),
  ('routine', 'library', 'Kâğıttan uçak yap', '✈️', 'create'),
  ('routine', 'library', 'Market listesi yap', '📝', 'chores'),
  ('routine', 'library', 'Mızıkçılık yapmadan uyu', '😴', 'sleep'),
  ('routine', 'library', 'Odanı bugün çok iyi temizle', '✨', 'tidy'),
  ('routine', 'library', 'Odanın perdesini aç', '🪟', 'tidy'),
  ('routine', 'library', 'Okul yemeğini hazırlamaya yardım et', '🥪', 'school'),
  ('routine', 'library', 'Okul yemeğini kendin hazırla', '🍱', 'school'),
  ('routine', 'library', 'Okul çantanı düzenle', '🎒', 'school'),
  ('routine', 'library', 'Okul çantanı hazırla', '🎒', 'school'),
  ('routine', 'library', 'Okula giyinerek hazırlan', '🎒', 'school'),
  ('routine', 'library', 'Oyuna girmeden önce bugünkü maceralarını bitir', '✅', 'other'),
  ('routine', 'library', 'Pijamanı kendin giy', '🩳', 'dressing'),
  ('routine', 'library', 'Saat 21.00''den önce yat', '🌙', 'sleep'),
  ('routine', 'library', 'Saat 8.00''de hazır ol', '🚪', 'dressing'),
  ('routine', 'library', 'Sabah 6.45''te kendi kendine kalk', '⏰', 'dressing'),
  ('routine', 'library', 'Sabah hazırlığını kendin yap', '☀️', 'dressing'),
  ('routine', 'library', 'Sabah kontrol listeni tamamla', '☑️', 'dressing'),
  ('routine', 'library', 'Söylenmeden ödevine başla', '📝', 'homework'),
  ('routine', 'library', 'Süre bitince oyun konsolunu kapat', '🎮', 'screen'),
  ('routine', 'library', 'Yarın sabah için alarm kur', '⏰', 'other'),
  ('routine', 'library', 'Yarını planla', '📅', 'plan'),
  ('routine', 'library', 'Yarının kıyafetlerini seç', '👚', 'school'),
  ('routine', 'library', 'Yatağını topla', '🛏️', 'tidy'),
  ('routine', 'library', 'Yatmadan 20 dakika önce ekranları kapat', '📵', 'screen'),
  ('routine', 'library', 'Yatmaya hazırlan', '🛌', 'sleep'),
  ('routine', 'library', 'Çalışma masanı düzenle', '🗂️', 'tidy'),
  ('routine', 'library', 'Ödeve başlamadan bütün malzemeni hazırla', '✏️', 'homework'),
  ('routine', 'library', 'İçeride alçak sesle konuş', '🔉', 'other'),
  ('routine', 'library', '3 kişiye iltifat et', '🌼', 'social'),
  ('routine', 'library', 'Ailece film gecesi yap', '🎬', 'social'),
  ('routine', 'library', 'Ailen için eğlenceli bir hafta sonu etkinliği planla', '🎡', 'social'),
  ('routine', 'library', 'Ailende sevdiğin 3 şeyi yaz!', '💖', 'social'),
  ('routine', 'library', 'Ailenin onayladığı bir arkadaşınla buluşma planla', '📆', 'social'),
  ('routine', 'library', 'Ailenle film izle', '🍿', 'social'),
  ('routine', 'library', 'Ailenle günübirlik bir geziye çık', '🚗', 'social'),
  ('routine', 'library', 'Ailenle kart oyunu oyna', '🃏', 'social'),
  ('routine', 'library', 'Ailenle kutu oyunu oyna', '🎲', 'social'),
  ('routine', 'library', 'Ailenle yürüyüşe çık', '🚶', 'move'),
  ('routine', 'library', 'Annen ya da babanla kısa bir kitap oku', '📚', 'reading'),
  ('routine', 'library', 'Annen ya da babanla nazik davranmayı çalış', '🎩', 'social'),
  ('routine', 'library', 'Annen ya da babanla parka git', '🌳', 'other'),
  ('routine', 'library', 'Annen ya da babanla sarılarak dinlen', '🧸', 'social'),
  ('routine', 'library', 'Annene ya da babana gününün nasıl geçtiğini sor', '💬', 'social'),
  ('routine', 'library', 'Annene ya da babana sarıl', '🤗', 'social'),
  ('routine', 'library', 'Arkadaşlarına saygılı davran (patronluk taslamadan)', '🤝', 'social'),
  ('routine', 'library', 'Arkadaşlarını annen ya da babanla konuş', '👫', 'social'),
  ('routine', 'library', 'Bağırmadan nasıl hissettiğini anlat', '💬', 'calm'),
  ('routine', 'library', 'Bir aile büyüğünü arayıp hâlini sor', '📞', 'social'),
  ('routine', 'library', 'Bir aile üyenle satranç oyna', '♟️', 'social'),
  ('routine', 'library', 'Bir arkadaşına mektup yaz', '✉️', 'social'),
  ('routine', 'library', 'Bir arkadaşınla vakit geçir', '👫', 'social'),
  ('routine', 'library', 'Bir teşekkür notu yaz', '💐', 'social'),
  ('routine', 'library', 'Biri için güzel bir şey yap', '💝', 'social'),
  ('routine', 'library', 'Birine günaydın de!', '🌞', 'social'),
  ('routine', 'library', 'Birine iltifat et', '🌸', 'social'),
  ('routine', 'library', 'Birine neden onu sevdiğini anlatan bir kart yap', '💌', 'social'),
  ('routine', 'library', 'Birini kibarca selamlamayı çalış', '👋', 'social'),
  ('routine', 'library', 'Birini mutlu edecek bir sürpriz not bırak', '💌', 'social'),
  ('routine', 'library', 'Bugün birini gülümset', '😄', 'social'),
  ('routine', 'library', 'Bugün kardeşine hiç vurma, itme', '🤝', 'social'),
  ('routine', 'library', 'En sevdiğin kitabı paylaş', '📕', 'other'),
  ('routine', 'library', 'Eğlenceli bir anını paylaş', '📸', 'social'),
  ('routine', 'library', 'Gurur duyduğun 3 şeyi bul', '🏆', 'calm'),
  ('routine', 'library', 'Kardeşin ya da arkadaşlarınla paylaş', '🤲', 'social'),
  ('routine', 'library', 'Kardeşine iyi davran', '💛', 'social'),
  ('routine', 'library', 'Kardeşinle açık havada piknik yap', '🧺', 'social'),
  ('routine', 'library', 'Kardeşinle eğlenceli bir şey yap', '🎈', 'social'),
  ('routine', 'library', 'Kardeşinle kavga etme', '🕊️', 'social'),
  ('routine', 'library', 'Kardeşinle oyun oyna', '🎮', 'social'),
  ('routine', 'library', 'Komik bir canavar yüzü yap', '👾', 'create'),
  ('routine', 'library', 'Konuşurken söylenmeden göz teması kur', '👀', 'social'),
  ('routine', 'library', 'Küçük kardeşine göz kulak ol (bir büyüğün yanındayken)', '👶', 'social'),
  ('routine', 'library', 'Lütfen ve teşekkür ederim de', '🙏', 'social'),
  ('routine', 'library', 'Okulda bütün gün güzel davran', '🏫', 'other'),
  ('routine', 'library', 'Oyunlarda sıranı bekle', '⏳', 'social'),
  ('routine', 'library', 'Rastgele bir iyilik yap', '🎁', 'social'),
  ('routine', 'library', 'Teşekkür ettiğin bir şeyi çiz', '🙏', 'other'),
  ('routine', 'library', 'Yeni bir arkadaşla oyna', '🧒', 'social'),
  ('routine', 'library', 'İki farklı kişiye güzel bir söz söyleyip onları gülümset', '😊', 'social'),
  ('routine', 'library', 'İyi arkadaş nasıl olur, ailenle konuş', '🤗', 'social'),
  ('behavior', 'library', 'Öfke nöbeti (ağlayıp yere atılma)', '', 'b_upset'),
  ('behavior', 'library', 'İstediği olmayınca ağlama', '', 'b_upset'),
  ('behavior', 'library', 'Bağırarak konuşma', '', 'b_talk'),
  ('behavior', 'library', 'Başkasına vurma', '', 'b_harm'),
  ('behavior', 'library', 'Kardeşine vurma', '', 'b_harm'),
  ('behavior', 'library', 'Isırma', '', 'b_harm'),
  ('behavior', 'library', 'Eşya fırlatma', '', 'b_harm'),
  ('behavior', 'library', 'Kaba söz söyleme', '', 'b_talk'),
  ('behavior', 'library', 'Yönergeye uymama', '', 'b_rule'),
  ('behavior', 'library', 'Ekranı kapatırken ağlama', '', 'b_screen'),
  ('behavior', 'library', 'Yatma saatinde yatağa gitmeme', '', 'b_sleep'),
  ('behavior', 'library', 'Sabah hazırlanırken oyalanma', '', 'b_ready'),
  ('behavior', 'library', 'Ödeve oturmayı erteleme', '', 'b_homework'),
  ('behavior', 'library', 'Yemek sırasında sofradan kalkma', '', 'b_food'),
  ('behavior', 'library', 'Yeni yiyeceği reddetme', '', 'b_food'),
  ('behavior', 'library', 'Dışarıda elinden kaçma', '', 'b_rule'),
  ('behavior', 'library', 'Sırasını beklememe', '', 'b_social'),
  ('behavior', 'library', 'Konuşanın sözünü kesme', '', 'other'),
  ('behavior', 'library', 'Oyuncağını paylaşmama', '', 'b_social'),
  ('behavior', 'library', 'İzin almadan eşya alma', '', 'other'),
  ('behavior', 'library', 'Tırnak yeme', '', 'b_habit'),
  ('behavior', 'library', 'Banyo yapmaya direnme', '', 'b_care'),
  ('behavior', 'library', 'Oyunu kaybedince kızma', '', 'b_upset'),
  ('behavior', 'library', 'Kardeşiyle tartışıp kavga etme', '', 'b_social'),
  ('behavior', 'library', 'Eşyalara zarar verme', '', 'b_harm'),
  ('behavior', 'library', 'Kendine vurma ya da başını çarpma', '', 'b_harm'),
  ('behavior', 'library', 'Olanı farklı anlatma (yalan söyleme)', '', 'other'),
  ('behavior', 'library', 'Büyüklerine ters cevap verme', '', 'b_talk'),
  ('behavior', 'library', 'Ekranı belirlenen süreden uzun kullanma', '', 'b_screen'),
  ('behavior', 'library', 'Etkinlik değişirken direnme', '', 'b_rule'),
  ('behavior', 'library', 'Okulda vedalaşırken ağlama', '', 'b_upset'),
  ('behavior', 'library', 'Yemek yerken oyalanma', '', 'b_food'),
  ('behavior', 'library', 'Derste yerinden kalkma', '', 'other'),
  ('behavior', 'library', 'Parmak emme', '', 'b_habit'),
  ('behavior', 'library', 'Zorlanınca yardım isteme', '', 'b_calm'),
  ('behavior', 'library', 'Sırasını bekleme', '', 'b_social'),
  ('behavior', 'library', 'Oyuncağını paylaşma', '', 'b_social'),
  ('behavior', 'library', 'Yönergeyi ilk söyleyişte yapma', '', 'b_rule'),
  ('behavior', 'library', 'Duygusunu sözle anlatma', '', 'b_calm'),
  ('behavior', 'library', 'Lütfen ve teşekkür ederim deme', '', 'other'),
  ('behavior', 'library', 'Kızınca sakinleşme yolunu kullanma', '', 'b_upset'),
  ('behavior', 'library', 'Başladığı işi bitirene kadar sürdürme', '', 'other'),
  ('behavior', 'library', 'İsteğini sözle ya da işaretle söyleme', '', 'b_calm'),
  ('behavior', 'library', 'Tanıdığı kişileri selamlama', '', 'other'),
  ('behavior', 'library', 'Kısa süre tek başına oynama', '', 'other'),
  ('behavior', 'library', 'Akranlarıyla oyuna katılma', '', 'b_social'),
  ('behavior', 'library', 'Tuvalet ihtiyacını söyleme', '', 'b_care'),
  ('behavior', 'library', 'Kendi kendine yemek yeme', '', 'b_food'),
  ('routine', 'tune', 'tablet süresi 30 dk', '⭐', 'screen'),
  ('routine', 'check', 'Ekranı kapat', '📵', 'screen'),
  ('routine', 'tune', 'televizyonu kapatma saati', '📺', 'screen'),
  ('routine', 'check', 'günde 1 saat tablet', '⭐', 'screen'),
  ('routine', 'tune', 'telefonu bırak artık', '⭐', 'screen'),
  ('routine', 'check', 'youtube en fazla 2 video', '▶️', 'screen'),
  ('routine', 'tune', 'playstation süresi bitince kapat', '🎮', 'screen'),
  ('routine', 'check', 'tableti salona bırak', '⭐', 'screen'),
  ('routine', 'tune', 'ekransız 1 saat', '🚀', 'screen'),
  ('routine', 'check', 'yemekte telefon yok', '📵', 'screen'),
  ('routine', 'tune', 'bilgisayar oyununu 19.00da bitir', '⭐', 'screen'),
  ('routine', 'check', 'cizgi film bitince tv kapat', '⭐', 'screen'),
  ('routine', 'tune', 'yatmadan önce tablet yok', '📱', 'screen'),
  ('routine', 'check', 'Ekran suresine uy', '⏳', 'screen'),
  ('routine', 'tune', 'oglum telefonu 20.00 de teslim etsin', '⭐', 'screen'),
  ('routine', 'check', 'dis fircala', '🌈', 'care'),
  ('routine', 'tune', 'sabah akşam diş', '🦷', 'care'),
  ('routine', 'check', 'duş al', '⭐', 'care'),
  ('routine', 'tune', 'ellerini sabunla yıka', '⭐', 'care'),
  ('routine', 'check', 'tırnaklarını kes (cumartesi)', '✂️', 'care'),
  ('routine', 'tune', 'saç tarama', '💇', 'care'),
  ('routine', 'check', 'tuvalete gidince sifonu çek', '⭐', 'care'),
  ('routine', 'tune', 'banyo günü', '🐙', 'care'),
  ('routine', 'check', 'okuldan gelince el yüz yıka', '🧼', 'care'),
  ('routine', 'tune', 'yemekten sonra diş', '⭐', 'care'),
  ('routine', 'check', 'kızım saçını kendi toplasın', '⭐', 'care'),
  ('routine', 'tune', 'burnunu temizle', '🤧', 'care'),
  ('routine', 'check', 'güneş kremi sür', '🧴', 'care'),
  ('routine', 'tune', 'yatmadan çişini yap', '⭐', 'care'),
  ('routine', 'check', 'dişlerni fırçla 2 dk', '⭐', 'care'),
  ('routine', 'tune', '20 dk bisiklet', '🚲', 'move'),
  ('routine', 'check', 'yüzme kursu', '🏊', 'move'),
  ('routine', 'tune', 'ip atla 50 tane', '⭐', 'move'),
  ('routine', 'check', 'basket antrenmanı', '⭐', 'move'),
  ('routine', 'tune', 'biraz dışarı çık hareket et', '🌳', 'move'),
  ('routine', 'check', 'parkta koş', '🏃', 'move'),
  ('routine', 'tune', 'jimnastik hareketleri', '⭐', 'move'),
  ('routine', 'check', 'futbol antremanı salı', '✏️', 'move'),
  ('routine', 'tune', 'asansör yerine merdiven', '🪜', 'move'),
  ('routine', 'check', 'kalkınca esneme hareketi', '⭐', 'move'),
  ('routine', 'tune', 'gunluk spor', '⭐', 'move'),
  ('routine', 'check', 'annesiyle akşam yürüyüşü', '🚶', 'move'),
  ('routine', 'tune', 'paten sür', '🪥', 'move'),
  ('routine', 'check', 'trambolinde zıpla', '⭐', 'move'),
  ('routine', 'tune', 'ödev yap', '📚', 'homework'),
  ('routine', 'check', 'matematik testi çöz', '➗', 'homework'),
  ('routine', 'tune', 'odevini bitir', '⭐', 'homework'),
  ('routine', 'check', 'ingilizce kelime çalış', '⭐', 'homework'),
  ('routine', 'tune', 'çarpım tablosu 7ler', '✖️', 'homework'),
  ('routine', 'check', 'türkçe çalışma kağıdı', '📄', 'homework'),
  ('routine', 'tune', '20 dk ders', '⭐', 'homework'),
  ('routine', 'check', 'okuldan gelince ödeve otur', '📱', 'homework'),
  ('routine', 'tune', 'sınava çalış fen', '🔬', 'homework'),
  ('routine', 'check', 'yazı yazma alıştırması', '⭐', 'homework'),
  ('routine', 'tune', 'hece çalışması', '⭐', 'homework'),
  ('routine', 'check', 'proje ödevini tamamla', '🗂️', 'homework'),
  ('routine', 'tune', 'oyundan önce ödevv', '📚', 'homework'),
  ('routine', 'check', 'dersini tekrar et', '⭐', 'homework'),
  ('routine', 'tune', 'oğlum test kitabından 2 sayfa yapsın', '⭐', 'homework'),
  ('routine', 'check', 'kitap oku', '📖', 'reading'),
  ('routine', 'tune', '15 dk okuma saati', '🦄', 'reading'),
  ('routine', 'check', 'yatmadan masal kitabı oku', '⭐', 'reading'),
  ('routine', 'tune', 'hikaye kitabından 5 sayfa', '📗', 'reading'),
  ('routine', 'check', 'kitabını bitir', '📚', 'reading'),
  ('routine', 'tune', 'kutuphaneden aldigi kitabi oku', '⭐', 'reading'),
  ('routine', 'check', 'sesli okuma yap', '🪥', 'reading'),
  ('routine', 'tune', 'dergi oku', '📰', 'reading'),
  ('routine', 'check', '20 sayfa oku', '⭐', 'reading'),
  ('routine', 'tune', 'kızım kardeşine kitap okusun', '⭐', 'reading'),
  ('routine', 'check', 'okuma köşesinde 10 dk', '🛋️', 'reading'),
  ('routine', 'tune', 'akşam 20.00 kitap saati', '📚', 'reading'),
  ('routine', 'check', 'çizgi roman oku biraz', '⭐', 'reading'),
  ('routine', 'tune', 'hergun 10 syf okuma', '⭐', 'reading'),
  ('routine', 'check', 'öğretmenin verdiği kitabı oku', '📘', 'reading'),
  ('routine', 'tune', 'çantanı hazırla', '🎒', 'school'),
  ('routine', 'check', 'sınav kağıdını imzalat', '⭐', 'school'),
  ('routine', 'tune', 'kitabını çantana koy', '⭐', 'school'),
  ('routine', 'check', 'okul cantasi aksamdan', '🎒', 'school'),
  ('routine', 'tune', 'formanı akşamdan hazırla', '👔', 'school'),
  ('routine', 'check', 'beslenme çantanı koy', '⭐', 'school'),
  ('routine', 'tune', 'kalemlerini aç, kalem kutunu hazırla', '📺', 'school'),
  ('routine', 'check', 'veli mektubunu öğretmene ver', '✉️', 'school'),
  ('routine', 'tune', 'ders programına göre çanta düzeni', '⭐', 'school'),
  ('routine', 'check', 'yarın için spor kıyafetini çantaya koy', '🥦', 'school'),
  ('routine', 'tune', 'mataranı çantana koy', '🥤', 'school'),
  ('routine', 'check', 'servise vaktinde in', '⭐', 'school'),
  ('routine', 'tune', 'kütüphane kitabını okula götür', '⭐', 'school'),
  ('routine', 'check', 'okul icin hersey hazir mi kontrol', '✅', 'school'),
  ('routine', 'tune', 'defterlerini kapla, etiketle', '📓', 'school'),
  ('routine', 'check', 'köpeği yıka', '⭐', 'pet'),
  ('routine', 'tune', 'çiçekleri sula', '⭐', 'pet'),
  ('routine', 'check', 'kediye mama ver', '🐱', 'pet'),
  ('routine', 'tune', 'kedi kumunu temizle', '🚀', 'pet'),
  ('routine', 'check', 'balıkları besle', '⭐', 'pet'),
  ('routine', 'tune', 'kopek gezdirme', '🐕', 'pet'),
  ('routine', 'check', 'muhabbet kuşunun suyunu değiştir', '🦜', 'pet'),
  ('routine', 'tune', 'saksıya su dök', '⭐', 'pet'),
  ('routine', 'check', 'kaplumbağanın kabını temizle', '⭐', 'pet'),
  ('routine', 'tune', 'sokak kedilerine su koy', '🐾', 'pet'),
  ('routine', 'check', 'tavşana havuç', '🐰', 'pet'),
  ('routine', 'tune', 'hamsterin kafesini topla', '⭐', 'pet'),
  ('routine', 'check', 'fasulye bitkine bak', '⭐', 'pet'),
  ('routine', 'tune', 'köpeğin tüylerini tara', '🐩', 'pet'),
  ('routine', 'check', 'oyun hamurunu topla', '🧸', 'tidy'),
  ('routine', 'tune', 'yatağını düzelt', '⭐', 'tidy'),
  ('routine', 'check', 'odanı topla', '⭐', 'tidy'),
  ('routine', 'tune', 'oyuncaklar kutuya', '🧸', 'tidy'),
  ('routine', 'check', 'legolari topla', '🧱', 'tidy'),
  ('routine', 'tune', 'dolabını düzenle', '⭐', 'tidy'),
  ('routine', 'check', 'ayakkabılarını ayakkabılığa koy', '⭐', 'tidy'),
  ('routine', 'tune', 'çalışma masasını topla', '🗂️', 'tidy'),
  ('routine', 'check', 'yatmadan önce oda toplama', '🍎', 'tidy'),
  ('routine', 'tune', 'yerdeki kıyafetlerini kaldır', '⭐', 'tidy'),
  ('routine', 'check', 'kitaplarını rafa diz', '📚', 'tidy'),
  ('routine', 'tune', 'oda toplmaa', '🧹', 'tidy'),
  ('routine', 'check', 'boya kalemlerini kutusuna koy', '⭐', 'tidy'),
  ('routine', 'tune', 'montunu as', '⭐', 'tidy'),
  ('routine', 'check', 'salondaki oyuncaklarını odana götür', '🧺', 'tidy'),
  ('routine', 'tune', 'sofrayı kur', '🍽️', 'chores'),
  ('routine', 'check', 'çöpü at', '⭐', 'chores'),
  ('routine', 'tune', 'bulaşık mak. boşalt', '⭐', 'chores'),
  ('routine', 'check', 'anneye yemek yaparken yardım', '🍲', 'chores'),
  ('routine', 'tune', 'çamaşırları katla', '🧺', 'chores'),
  ('routine', 'check', 'masayı sil', '⭐', 'chores'),
  ('routine', 'tune', 'süpürge tut', '⭐', 'chores'),
  ('routine', 'check', 'ekmek al gel', '🥖', 'chores'),
  ('routine', 'tune', 'tabağını mutfağa götür', '🍽️', 'chores'),
  ('routine', 'check', 'ev işi yardım', '⭐', 'chores'),
  ('routine', 'tune', 'pazar poşetlerini taşı', '⭐', 'chores'),
  ('routine', 'check', 'salata yapmaya yardım et', '🥗', 'chores'),
  ('routine', 'tune', 'camasir asmaya yardim', '🐶', 'chores'),
  ('routine', 'check', 'kahvaltı masasını topla', '⭐', 'chores'),
  ('routine', 'tune', 'balkonu süpür', '🧹', 'chores'),
  ('routine', 'check', 'giyin', '👕', 'dressing'),
  ('routine', 'tune', 'üstünü değiştir', '⭐', 'dressing'),
  ('routine', 'check', '7.15 kalk ve giyin', '⭐', 'dressing'),
  ('routine', 'tune', 'sabah hazırlığı', '☀️', 'dressing'),
  ('routine', 'check', 'kendin giyin yardımsız', '👖', 'dressing'),
  ('routine', 'tune', 'çoraplarını giy', '⭐', 'dressing'),
  ('routine', 'check', 'ayakkabı bağcığını bağla', '⭐', 'dressing'),
  ('routine', 'tune', 'mont ve bere giy', '🧥', 'dressing'),
  ('routine', 'check', 'sabah uyanınca oyalanmadan hazırlan', '🌅', 'dressing'),
  ('routine', 'tune', 'ustunu giyin kahvaltidan once', '⭐', 'dressing'),
  ('routine', 'check', 'fermuarını kendi çeksin', '🐙', 'dressing'),
  ('routine', 'tune', 'alarm çalınca kalk', '⏰', 'dressing'),
  ('routine', 'check', 'kızım elbisesini kendi seçsin', '⭐', 'dressing'),
  ('routine', 'tune', '08.00 kapıda hazır ol', '⭐', 'dressing'),
  ('routine', 'check', 'su iç', '💧', 'food'),
  ('routine', 'tune', 'kahvaltını bitir', '🍳', 'food'),
  ('routine', 'check', 'sebze ye', '⭐', 'food'),
  ('routine', 'tune', 'günde 6 bardak su', '⭐', 'food'),
  ('routine', 'check', 'meyve saati', '🍎', 'food'),
  ('routine', 'tune', 'tabagindakini bitir', '🚿', 'food'),
  ('routine', 'check', 'sütünü iç', '⭐', 'food'),
  ('routine', 'tune', 'akşam yemeğini sofrada ye', '🍲', 'food'),
  ('routine', 'check', 'okulda beslenmeni ye', '🥪', 'food'),
  ('routine', 'tune', 'yeni bir yemeğin tadına bak', '⭐', 'food'),
  ('routine', 'check', '1 yumurta', '⭐', 'food'),
  ('routine', 'tune', 'şekerli şey yok bugün', '🍬', 'food'),
  ('routine', 'check', 'kahvalti', '🥣', 'food'),
  ('routine', 'tune', 'yemeğini kendi yesin', '⭐', 'food'),
  ('routine', 'check', 'ara öğün yoğurt', '⭐', 'food'),
  ('routine', 'tune', '20.30 yatak', '🛏️', 'sleep'),
  ('routine', 'check', 'uyku saati', '😴', 'sleep'),
  ('routine', 'tune', 'erken yat', '⭐', 'sleep'),
  ('routine', 'check', 'kendi odasında uyusun', '⭐', 'sleep'),
  ('routine', 'tune', 'yatma saati 21:00', '🕘', 'sleep'),
  ('routine', 'check', 'ışıkları kapat ve yat', '🌜', 'sleep'),
  ('routine', 'tune', 'ogle uykusu', '⭐', 'sleep'),
  ('routine', 'check', '9da uykuda ol', '💰', 'sleep'),
  ('routine', 'tune', 'uyku öncesi rutin', '🌜', 'sleep'),
  ('routine', 'check', 'yatakta kal kalkma', '⭐', 'sleep'),
  ('routine', 'tune', 'pijamalı yatakta olma saati', '⭐', 'sleep'),
  ('routine', 'check', 'oglum gece yanımıza gelmeden uyusun', '😴', 'sleep'),
  ('routine', 'tune', 'yarın okul var erken uyku', '🌙', 'sleep'),
  ('routine', 'check', 'uyumaya hazırlan', '⭐', 'sleep'),
  ('routine', 'tune', 'tam zamaninda yatmak', '⭐', 'sleep'),
  ('routine', 'check', 'derin nefes al', '🌬️', 'calm'),
  ('routine', 'tune', 'duygu günlüğü', '📔', 'calm'),
  ('routine', 'check', 'bugün nasıl hissettin yaz', '⭐', 'calm'),
  ('routine', 'tune', 'sinirlenince 10a kadar say', '🗑️', 'calm'),
  ('routine', 'check', 'sakinleşme köşesi', '🧸', 'calm'),
  ('routine', 'tune', 'nefes egzersizi', '⭐', 'calm'),
  ('routine', 'check', 'kızınca mola ver', '⚽', 'calm'),
  ('routine', 'tune', 'balon nefesi', '🎈', 'calm'),
  ('routine', 'check', '5 dk sessiz oturma', '⭐', 'calm'),
  ('routine', 'tune', 'duygu kartini sec', '⭐', 'calm'),
  ('routine', 'check', 'seni mutlu eden 3 şey', '😊', 'calm'),
  ('routine', 'tune', 'üzülünce anlat', '💬', 'calm'),
  ('routine', 'check', 'uyumadan nefes çalışması', '⭐', 'calm'),
  ('routine', 'tune', 'korkularını çiz anlat', '⭐', 'calm'),
  ('routine', 'check', 'haftalık plan yap', '🌙', 'plan'),
  ('routine', 'tune', 'harçlığını kumbaraya at', '🐷', 'plan'),
  ('routine', 'check', 'yarının programını yaz', '📅', 'plan'),
  ('routine', 'tune', 'para biriktir', '⭐', 'plan'),
  ('routine', 'check', 'günlük yapılacaklar listesi', '⭐', 'plan'),
  ('routine', 'tune', 'harcliktan 5 tl ayir', '🪙', 'plan'),
  ('routine', 'check', 'hafta sonu planı', '📆', 'plan'),
  ('routine', 'tune', 'ajandasını doldur', '⭐', 'plan'),
  ('routine', 'check', 'kumbara', '⭐', 'plan'),
  ('routine', 'tune', 'takvime bak günü planla', '📅', 'plan'),
  ('routine', 'check', 'harçlık defteri tut', '💵', 'plan'),
  ('routine', 'tune', 'oyuncak için para ayır', '⭐', 'plan'),
  ('routine', 'check', 'pazar akşamı haftayı planla', '⭐', 'plan'),
  ('routine', 'tune', 'sabah günün planını konuşalım', '🦄', 'plan'),
  ('routine', 'check', 'kardeşinle oyna', '👫', 'social'),
  ('routine', 'tune', 'anneanneyi ara', '📞', 'social'),
  ('routine', 'check', 'tesekkur et', '⭐', 'social'),
  ('routine', 'tune', 'kardeşine nazik ol', '⭐', 'social'),
  ('routine', 'check', 'akşam aile sohbeti', '🗑️', 'social'),
  ('routine', 'tune', 'arkadaşına mesaj at hatrını sor', '💬', 'social'),
  ('routine', 'check', 'kutu oyunu gecesi ailecek', '🎲', 'social'),
  ('routine', 'tune', 'babaya sarıl', '⭐', 'social'),
  ('routine', 'check', 'oyuncağını kardeşiyle paylaş', '⭐', 'social'),
  ('routine', 'tune', 'misafirlere merhaba de', '🪴', 'social'),
  ('routine', 'check', 'birine güzel söz söyle', '🌸', 'social'),
  ('routine', 'tune', 'dedeyle vakit gecir', '👴', 'social'),
  ('routine', 'check', 'arkadaş buluşması', '⭐', 'social'),
  ('routine', 'tune', 'sırayla konuş', '⭐', 'social'),
  ('routine', 'check', 'özür dilemesi gerekiyorsa dilesin', '🤝', 'social'),
  ('routine', 'tune', 'resim yap', '🎨', 'create'),
  ('routine', 'check', 'lego zamanı', '⭐', 'create'),
  ('routine', 'tune', 'piyano çalış', '⭐', 'create'),
  ('routine', 'check', 'boyama', '⚽', 'create'),
  ('routine', 'tune', 'serbest oyun 30 dk', '🧸', 'create'),
  ('routine', 'check', 'hamurla oyna', '🎨', 'create'),
  ('routine', 'tune', 'puzzle yap', '⭐', 'create'),
  ('routine', 'check', 'el isi kagidi ile bir sey yap', '⭐', 'create'),
  ('routine', 'tune', 'hikaye uydur', '📝', 'create'),
  ('routine', 'check', 'gitar 15 dk', '🎸', 'create'),
  ('routine', 'tune', 'kutudan ev yap', '⭐', 'create'),
  ('routine', 'check', 'kendi başına oyun oyna', '⭐', 'create'),
  ('routine', 'tune', 'kukla yap', '🎭', 'create'),
  ('routine', 'check', 'slaym yapma', '🧪', 'create'),
  ('routine', 'tune', 'şarkı söyle', '⚽', 'create'),
  ('routine', 'check', 'özel görev', '⭐', 'other'),
  ('routine', 'tune', 'haftalık hedef', '⭐', 'other'),
  ('routine', 'check', 'abla ile konuştuğumuz şey', '💬', 'other'),
  ('routine', 'tune', 'dişini fırçala ve pijamanı giy', '✅', 'other'),
  ('routine', 'check', 'bugünkü iş', '⭐', 'other'),
  ('routine', 'tune', 'söz verdiğin şey', '⭐', 'other'),
  ('routine', 'check', 'sürpriz', '🎁', 'other'),
  ('routine', 'tune', 'görev 1', '1️⃣', 'other'),
  ('routine', 'check', 'Uslu ol', '🚀', 'other'),
  ('routine', 'tune', 'büyük çocuk işi', '⭐', 'other'),
  ('routine', 'check', 'yapılacak', '⭐', 'other'),
  ('routine', 'tune', 'her zamanki', '🔁', 'other'),
  ('routine', 'check', 'ödev ve oda toplama', '✅', 'other'),
  ('routine', 'tune', 'kitap oku sonra duş', '⭐', 'other'),
  ('routine', 'check', 'akşam rutini', '⭐', 'other'),
  ('routine', 'tune', 'babanla anlaştığımız', '🤝', 'other'),
  ('routine', 'check', 'sozunu tut', '🤞', 'other'),
  ('routine', 'tune', 'kahvaltı yap giyin çanta', '⭐', 'other'),
  ('routine', 'check', 'ekranı kapat ödevini yap', '⭐', 'other'),
  ('routine', 'tune', 'cumartesi işi', '🌈', 'other'),
  ('routine', 'check', 'öğretmenin söylediği', '👩‍🏫', 'other'),
  ('routine', 'tune', 'sorumluluk', '🏅', 'other'),
  ('routine', 'check', 'bunu yap', '⭐', 'other'),
  ('routine', 'tune', 'uzmanın verdiği alıştırma', '⭐', 'other'),
  ('routine', 'check', 'dikkatli ol', '⚠️', 'other'),
  ('behavior', 'tune', 'tırnağını yedi', '', 'b_habit'),
  ('behavior', 'check', 'yine tırnaklarını kemirdi', '', 'b_habit'),
  ('behavior', 'tune', 'parmak emerek uyudu', '', 'b_habit'),
  ('behavior', 'check', 'tv izlerken parmağını emdi', '', 'b_habit'),
  ('behavior', 'tune', 'tirnak yeme', '', 'b_habit'),
  ('behavior', 'check', 'ödev yaparken tırnak yiyor', '', 'b_habit'),
  ('behavior', 'tune', 'parmağı hep ağzında', '', 'b_habit'),
  ('behavior', 'check', 'baş parmağını emmeyi bırakamıyor', '', 'b_habit'),
  ('behavior', 'tune', 'tırnak etlerini koparıp yiyor', '', 'b_habit'),
  ('behavior', 'check', 'bugün hiç tırnak yemedi', '', 'b_habit'),
  ('behavior', 'tune', 'gergin olunca tırnaklarını ısırıyor', '', 'b_habit'),
  ('behavior', 'check', 'oglum gece parmak emiyo', '', 'b_habit'),
  ('behavior', 'tune', 'tırnaklarını dişleriyle kopardı', '', 'b_habit'),
  ('behavior', 'check', 'parmak emme azaldı ama sürüyor', '', 'b_habit'),
  ('behavior', 'tune', 'kardeşine vurdu', '', 'b_harm'),
  ('behavior', 'check', 'arkadaşını itti parkta', '', 'b_harm'),
  ('behavior', 'tune', 'beni ısırdı', '', 'b_harm'),
  ('behavior', 'check', 'kumandayı yere fırlattı', '', 'b_harm'),
  ('behavior', 'tune', 'kendi kafasına vurdu', '', 'b_harm'),
  ('behavior', 'check', 'sinirlenip oyuncağı duvara attı', '', 'b_harm'),
  ('behavior', 'tune', 'kardesinin sacini cekti', '', 'b_harm'),
  ('behavior', 'check', 'tekme attı', '', 'b_harm'),
  ('behavior', 'tune', 'kapıyı tekmeleyip çizdi', '', 'b_harm'),
  ('behavior', 'check', 'başını duvara çarpıyor kızınca', '', 'b_harm'),
  ('behavior', 'tune', 'ablasını tırmaladı', '', 'b_harm'),
  ('behavior', 'check', 'tabağı fırlatıp kırdı', '', 'b_harm'),
  ('behavior', 'tune', 'okulda bir çocuğa vurmuş', '', 'b_harm'),
  ('behavior', 'check', 'kitabının sayfalarını yırttı öfkeyle', '', 'b_harm'),
  ('behavior', 'tune', 'tableti vermek istemedi', '', 'b_screen'),
  ('behavior', 'check', 'tv kapanınca kıyamet koptu', '', 'b_screen'),
  ('behavior', 'tune', 'telefonu elinden alınca ağladı', '', 'b_screen'),
  ('behavior', 'check', 'oyunu bırakmadı', '', 'b_screen'),
  ('behavior', 'tune', 'süre doldu hala oynuyordu tablette', '', 'b_screen'),
  ('behavior', 'check', 'ekrani kapatmiyor', '', 'b_screen'),
  ('behavior', 'tune', 'gizlice telefonla oynamış', '', 'b_screen'),
  ('behavior', 'check', 'youtubeu kapat deyince kızdı', '', 'b_screen'),
  ('behavior', 'tune', 'bir bölüm daha izlicem diye tutturdu', '', 'b_screen'),
  ('behavior', 'check', 'bilgisayar başından kalkmadı', '', 'b_screen'),
  ('behavior', 'tune', 'süresi bitince tableti kendi kapattı', '', 'b_screen'),
  ('behavior', 'check', 'playstation yüzünden kavga ettik', '', 'b_screen'),
  ('behavior', 'tune', 'sabah kalkar kalkmaz tablet istiyor', '', 'b_screen'),
  ('behavior', 'check', 'tlf bırakma sorunu', '', 'b_screen'),
  ('behavior', 'tune', 'yatmak istemedi', '', 'b_sleep'),
  ('behavior', 'check', 'gece 11e kadar uyumadı', '', 'b_sleep'),
  ('behavior', 'tune', 'yatağından 5 kez kalktı', '', 'b_sleep'),
  ('behavior', 'check', 'tek başına uyumuyor', '', 'b_sleep'),
  ('behavior', 'tune', 'yatma saatinde kaçtı', '', 'b_sleep'),
  ('behavior', 'check', 'gece bizim yatağa geldi', '', 'b_sleep'),
  ('behavior', 'tune', 'uyumamak için su istedi durdu', '', 'b_sleep'),
  ('behavior', 'check', 'yataga gitmiyor', '', 'b_sleep'),
  ('behavior', 'tune', 'ışık açık olmadan uyumuyor', '', 'b_sleep'),
  ('behavior', 'check', 'uyku vakti ağladı', '', 'b_sleep'),
  ('behavior', 'tune', 'ugraşa ugraşa zor uyuttuk', '', 'b_sleep'),
  ('behavior', 'check', 'bu gece kendi odasında uyudu', '', 'b_sleep'),
  ('behavior', 'tune', 'masal üstüne masal istedi uyumadı', '', 'b_sleep'),
  ('behavior', 'check', 'öğlen uykusuna direndi', '', 'b_sleep'),
  ('behavior', 'tune', 'ödev yapmak istemedi', '', 'b_homework'),
  ('behavior', 'check', 'ödevin başına 1 saatte oturdu', '', 'b_homework'),
  ('behavior', 'tune', 'odev yuzunden kavga', '', 'b_homework'),
  ('behavior', 'check', 'ders çalışırken sürekli kalktı', '', 'b_homework'),
  ('behavior', 'tune', 'matematik ödevini yarım bıraktı', '', 'b_homework'),
  ('behavior', 'check', 'ders dedikçe defteri açmadı bile', '', 'b_homework'),
  ('behavior', 'tune', 'ödevim yok dedi ama varmış', '', 'b_homework'),
  ('behavior', 'check', 'okuma ödevinde sızlandı', '', 'b_homework'),
  ('behavior', 'tune', 'testi çözmeden kalktı', '', 'b_homework'),
  ('behavior', 'check', 'ödevini bana yaptırmak istiyor', '', 'b_homework'),
  ('behavior', 'tune', 'odevi son dakikaya birakti', '', 'b_homework'),
  ('behavior', 'check', 'ödevini söylemeden yaptı bugün', '', 'b_homework'),
  ('behavior', 'tune', 'yazı yazarken dikkati dağıldı bıraktı', '', 'b_homework'),
  ('behavior', 'check', 'sınava çalışmayı reddetti', '', 'b_homework'),
  ('behavior', 'tune', 'yemeğini yemedi', '', 'b_food'),
  ('behavior', 'check', 'sofradan kalkıp durdu', '', 'b_food'),
  ('behavior', 'tune', 'sebzeyi görünce tabağı itti', '', 'b_food'),
  ('behavior', 'check', 'sadece makarna yiyor', '', 'b_food'),
  ('behavior', 'tune', 'yemekte 1 saat oyalandı', '', 'b_food'),
  ('behavior', 'check', 'kahvaltı etmeden çıktı', '', 'b_food'),
  ('behavior', 'tune', 'agzinda lokmayi bekletti', '', 'b_food'),
  ('behavior', 'check', 'yeni yemeği tatmadı bile', '', 'b_food'),
  ('behavior', 'tune', 'ben yedirmezsem yemiyor', '', 'b_food'),
  ('behavior', 'check', 'aç değilim deyip çikolata istedi', '', 'b_food'),
  ('behavior', 'tune', 'okulda beslenmesini yememiş', '', 'b_food'),
  ('behavior', 'check', 'tabağını bitirdi kendi kendine', '', 'b_food'),
  ('behavior', 'tune', 'yemek seciyor', '', 'b_food'),
  ('behavior', 'check', 'çorbayı içmem diye ağladı', '', 'b_food'),
  ('behavior', 'tune', 'oyuncağını paylaşmadı', '', 'b_social'),
  ('behavior', 'check', 'sırasını beklemedi', '', 'b_social'),
  ('behavior', 'tune', 'kardeşiyle kavga etti', '', 'b_social'),
  ('behavior', 'check', 'kardesini kiskandi', '', 'b_social'),
  ('behavior', 'tune', 'kaydırakta sıraya girmedi', '', 'b_social'),
  ('behavior', 'check', 'hep ben önce diyor', '', 'b_social'),
  ('behavior', 'tune', 'kardeşinin oyuncağını elinden aldı', '', 'b_social'),
  ('behavior', 'check', 'kuzeniyle bisikleti paylaşamadı', '', 'b_social'),
  ('behavior', 'tune', 'oyunda sıra ona gelmeden atladı', '', 'b_social'),
  ('behavior', 'check', 'kardeşini oyuna almadı', '', 'b_social'),
  ('behavior', 'tune', 'bugün topunu arkadaşıyla paylaştı', '', 'b_social'),
  ('behavior', 'check', 'ablasıyla koltuk kavgası', '', 'b_social'),
  ('behavior', 'tune', 'arkadaşlarıyla oynarken hep kendi dediği olsun istiyor', '', 'b_social'),
  ('behavior', 'check', 'kardesiyle surekli didisiyor', '', 'b_social'),
  ('behavior', 'tune', 'canı sıkılınca söylemiyor içine atıyor', '', 'b_calm'),
  ('behavior', 'check', 'neden üzüldüğünü anlatmadı', '', 'b_calm'),
  ('behavior', 'tune', 'yardım istemek yerine pes etti', '', 'b_calm'),
  ('behavior', 'check', 'ne istediğini söylemedi', '', 'b_calm'),
  ('behavior', 'tune', 'sorunca hep bilmiyorum diyor', '', 'b_calm'),
  ('behavior', 'check', 'kızdım dedi ağlamadan anlattı', '', 'b_calm'),
  ('behavior', 'tune', 'yardım istemeye çekindi', '', 'b_calm'),
  ('behavior', 'check', 'duygusunu soyleyemiyor', '', 'b_calm'),
  ('behavior', 'tune', 'okulda üzülmüş akşam anlattı', '', 'b_calm'),
  ('behavior', 'check', 'korktuğunu söyleyemedi', '', 'b_calm'),
  ('behavior', 'tune', 'yapamayınca benden yardım istedi', '', 'b_calm'),
  ('behavior', 'check', 'istediğini parmağıyla gösterdi konuşmadı', '', 'b_calm'),
  ('behavior', 'tune', 'bir şeye bozuldu ama söylemiyor', '', 'b_calm'),
  ('behavior', 'check', 'dişini fırçalamadı', '', 'b_care'),
  ('behavior', 'tune', 'banyoya girmek istemedi', '', 'b_care'),
  ('behavior', 'check', 'saçını taratmıyor', '', 'b_care'),
  ('behavior', 'tune', 'ellerini yıkamadan oturdu sofraya', '', 'b_care'),
  ('behavior', 'check', 'altına kaçırdı', '', 'b_care'),
  ('behavior', 'tune', 'tuvaletini söylemedi', '', 'b_care'),
  ('behavior', 'check', 'tırnak kestirmiyor', '', 'b_care'),
  ('behavior', 'tune', 'dis fircalarken kavga', '', 'b_care'),
  ('behavior', 'check', 'duştan kaçtı', '', 'b_care'),
  ('behavior', 'tune', 'yüzünü yıkatmadı', '', 'b_care'),
  ('behavior', 'check', 'çişini tutuyor gitmiyor', '', 'b_care'),
  ('behavior', 'tune', 'saç yıkarken çığlık attı', '', 'b_care'),
  ('behavior', 'check', 'dişini kendi fırçaladı', '', 'b_care'),
  ('behavior', 'tune', 'diş macununu bahane edip fırçalamıyor', '', 'b_care'),
  ('behavior', 'check', 'vurmadı ama çok bağırdı', '', 'b_talk'),
  ('behavior', 'tune', 'bana aptal dedi', '', 'b_talk'),
  ('behavior', 'check', 'büyüklere ters cevap verdi', '', 'b_talk'),
  ('behavior', 'tune', 'bağırarak konuşuyor', '', 'b_talk'),
  ('behavior', 'check', 'kotu kelime soyledi', '', 'b_talk'),
  ('behavior', 'tune', 'anneannesine bağırdı', '', 'b_talk'),
  ('behavior', 'check', 'sus dedi babasına', '', 'b_talk'),
  ('behavior', 'tune', 'küfür etti', '', 'b_talk'),
  ('behavior', 'check', 'markette avaz avaz bağırdı', '', 'b_talk'),
  ('behavior', 'tune', 'kardeşine salak dedi', '', 'b_talk'),
  ('behavior', 'check', 'dil çıkarıp alay etti', '', 'b_talk'),
  ('behavior', 'tune', 'terbiyesiz konustu', '', 'b_talk'),
  ('behavior', 'check', 'odasından bağırıp durdu', '', 'b_talk'),
  ('behavior', 'tune', 'seni sevmiyorum diye bağırdı', '', 'b_talk'),
  ('behavior', 'check', 'öfke nöbeti geçirdi', '', 'b_upset'),
  ('behavior', 'tune', 'markette kendini yere attı ağladı', '', 'b_upset'),
  ('behavior', 'check', 'istediği olmayınca ağladı', '', 'b_upset'),
  ('behavior', 'tune', 'yarım saat susmadı ağladı', '', 'b_upset'),
  ('behavior', 'check', 'çok sinirlendi', '', 'b_upset'),
  ('behavior', 'tune', 'oyunda yenilince ağladı', '', 'b_upset'),
  ('behavior', 'check', 'agladi', '', 'b_upset'),
  ('behavior', 'tune', 'sinir krizi', '', 'b_upset'),
  ('behavior', 'check', 'okul kapısında ağladı bırakmadı beni', '', 'b_upset'),
  ('behavior', 'tune', 'her şeye kızıyor bugün', '', 'b_upset'),
  ('behavior', 'check', 'öfkesi geçmedi bir türlü', '', 'b_upset'),
  ('behavior', 'tune', 'ufacık şeye ağlama', '', 'b_upset'),
  ('behavior', 'check', 'balonu patlayınca ağlama krizi', '', 'b_upset'),
  ('behavior', 'tune', 'hayır deyince tepindi ağladı', '', 'b_upset'),
  ('behavior', 'check', 'sabah giyinmedi', '', 'b_ready'),
  ('behavior', 'tune', 'hazırlanırken oyalandı', '', 'b_ready'),
  ('behavior', 'check', 'servisi kaçırdık yine', '', 'b_ready'),
  ('behavior', 'tune', 'ayakkabısını giymesi 20 dk sürdü', '', 'b_ready'),
  ('behavior', 'check', 'sabah yataktan kalkmadı', '', 'b_ready'),
  ('behavior', 'tune', 'evden cikamadik oyalaniyor', '', 'b_ready'),
  ('behavior', 'check', 'çorap giymem diye tutturdu', '', 'b_ready'),
  ('behavior', 'tune', 'okula geç kaldık hazırlanmadı', '', 'b_ready'),
  ('behavior', 'check', 'montunu giymiyor', '', 'b_ready'),
  ('behavior', 'tune', 'hadi demeden hazırlanmıyor', '', 'b_ready'),
  ('behavior', 'check', 'çantasını hazırlamadı yine', '', 'b_ready'),
  ('behavior', 'tune', 'giyinirken oyuncağa daldı', '', 'b_ready'),
  ('behavior', 'check', 'bugün zamanında hazırlandı', '', 'b_ready'),
  ('behavior', 'tune', 'söyleneni yapmadı', '', 'b_rule'),
  ('behavior', 'check', 'sözümü dinlemedi', '', 'b_rule'),
  ('behavior', 'tune', 'hayır yapmam dedi', '', 'b_rule'),
  ('behavior', 'check', 'on kere söyledim yapmadı', '', 'b_rule'),
  ('behavior', 'tune', 'kurala uymadı', '', 'b_rule'),
  ('behavior', 'check', 'her dediğime itiraz ediyor', '', 'b_rule'),
  ('behavior', 'tune', 'parktan gitmek istemedi direndi', '', 'b_rule'),
  ('behavior', 'check', 'soz dinlemiyor', '', 'b_rule'),
  ('behavior', 'tune', 'gel dedim gelmedi', '', 'b_rule'),
  ('behavior', 'check', 'inat etti', '', 'b_rule'),
  ('behavior', 'tune', 'duymazdan geldi', '', 'b_rule'),
  ('behavior', 'check', 'ilk söyleyişte yaptı', '', 'b_rule'),
  ('behavior', 'tune', 'yapma dedikçe yaptı', '', 'b_rule'),
  ('behavior', 'check', 'dışarıda elimi bırakıp kaçtı', '', 'b_rule'),
  ('behavior', 'tune', 'ağlamadan odasına gitti', '', 'other'),
  ('behavior', 'check', 'kötü bir gündü', '', 'other'),
  ('behavior', 'tune', 'yalan söyledi', '', 'other'),
  ('behavior', 'check', 'yine aynı şey oldu', '', 'other'),
  ('behavior', 'tune', 'çok hareketliydi', '', 'other'),
  ('behavior', 'check', 'bugün sessizdi', '', 'other'),
  ('behavior', 'tune', 'izinsiz çantamdan para almış', '', 'other'),
  ('behavior', 'check', 'keyifsizdi', '', 'other'),
  ('behavior', 'tune', 'bağırdı ve vurdu', '', 'other'),
  ('behavior', 'check', 'okuldan şikayet geldi', '', 'other'),
  ('behavior', 'tune', 'hem yemek yemedi hem uyumadı', '', 'other'),
  ('behavior', 'check', 'bunu konuşalım', '', 'other'),
  ('behavior', 'tune', 'arkadasiyla gorusmek istemedi', '', 'other'),
  ('behavior', 'check', 'sürekli soru soruyor', '', 'other'),
  ('behavior', 'tune', 'garip davrandı', '', 'other'),
  ('behavior', 'check', 'misafirin yanında saklandı', '', 'other'),
  ('behavior', 'tune', 'her şey yolundaydı', '', 'other'),
  ('behavior', 'check', 'kendi kendine konuşuyor', '', 'other'),
  ('behavior', 'tune', 'sandalyede duramıyor sallanıyor', '', 'other'),
  ('behavior', 'check', 'öğretmeniyle görüştük', '', 'other')
on conflict (kind, part, text, icon) do update set topic = excluded.topic;

insert into public.topic_versions (kind, no, title, note, icon_alone, rules, icons, dict) select 'routine', 1, 'İlk kurallar', 'Adda ilk uyan kalıp; ad bir şey söylemiyorsa simge.', true,
  $k$[{"t": "screen", "p": 990, "re": "\\m(ekran|tablet|televizyon|konsol)|telefonu (birak|kapat)|\\moyun(u|dan)? (konsol|suresi)|sure bitince"},
   {"t": "care", "p": 980, "re": "\\mdis(ler|ini|i|lerini)?\\M.*(fircala|ip)|\\mdis fir|\\meller(ini|i)? yika|\\melini yika|yuzunu yika|\\mdus\\M|\\mdus al|\\mbanyo (yap|al)|\\msac(ini|larini)|deodorant|\\mtirnak|tuvalete|krem"},
   {"t": "move", "p": 970, "re": "sinav cek|mekik|\\mspor|\\mkos(u|uya|mak)?\\M|yerinde kos|\\mesne|burpee|ziplama|\\mip atla|bisiklet|yuzme|havuz|yuruyus|yuruyuse|\\mtop yakala|disarida oyna|acik hava|\\mfutbol|basketbol|\\mdans"},
   {"t": "homework", "p": 960, "re": "\\modev|\\mders|\\msinav|\\myazili|carpim|matematik|alfabe|sayilari yaz|harf|calisma sayfa|yeni bir dil|ezberle"},
   {"t": "reading", "p": 950, "re": "\\mkitap|\\mkitab|\\moku(ma|mak)?\\M"},
   {"t": "school", "p": 940, "re": "\\mokul|\\mcanta"},
   {"t": "pet", "p": 930, "re": "\\mkopeg|\\mkopek|\\mkedi|evcil|\\mmama|cicek|\\mbitki"},
   {"t": "tidy", "p": 920, "re": "\\modan|oyuncak|yatag(ini|i)? (topla|duzelt|yap)|calisma masa|esyalarini|ortalig|dolabini|ayakkabilarini yerine|kiyafetlerini (sepet|yerine|topla)"},
   {"t": "chores", "p": 910, "re": "bulasik|camasir|\\mcop|supur|\\msofra|masa(yi|sini)? (kur|sil|topla)|market|temizl|\\mtoz|\\mcam(lari|i)\\M|araba|bahce|garaj|ev is|geri donusum|perde|havlu|posta kutu|tamir|carsaf|tuvalet kagid|mutfak|yemeg?i?n?i? (hazirla|yap)|yardim et"},
   {"t": "dressing", "p": 900, "re": "giyin|ayakkabi|kiyafet|kravat|\\malarm|\\muyan|\\msabah|hazir ol|pijama"},
   {"t": "food", "p": 890, "re": "yemeg|yemek|kahvalti|\\msu ic|bardak su|sebze|meyve|atistir|vitamin|\\milac|\\mogun|sandvic|tabag"},
   {"t": "sleep", "p": 880, "re": "\\myatma|\\muyku|\\muyu|yatag|\\myat\\M|butun gece"},
   {"t": "calm", "p": 870, "re": "nefes|meditasyon|sakin|duygu|\\mhisse|minnet|gunluk|gunlug|endise|olumlu|uzul|kork|mutlu|guzel sey"},
   {"t": "plan", "p": 860, "re": "\\mplan|\\mhedef|\\mliste|kumbara|harclig|biriktir|takvim"},
   {"t": "social", "p": 850, "re": "arkadas|kardes|\\manne|\\mbaba|\\maile|tesekkur|\\mlutfen|nazik|iltifat|selam|paylas|buyuk(ler|un)|\\mozur|\\miyilik|gulumse"},
   {"t": "create", "p": 840, "re": "resim|resm|\\mciz|\\mboya|muzik|enstruman|piyano|gitar|yapboz|satranc|\\moyun|\\moyna|\\mfilm|\\mkart|\\mhikaye|lego"}]$k$::jsonb,
  '{"📺": "screen", "🎮": "screen", "📱": "screen", "📵": "screen", "🩹": "care", "🚿": "care", "🛁": "care", "💇": "care", "🧴": "care", "🫧": "care", "🧼": "care", "🦷": "care", "🪥": "care", "💃": "move", "🕺": "move", "🙆": "move", "🚶": "move", "🥾": "move", "⚾": "move", "⚽": "move", "🏀": "move", "🏅": "move", "🤸": "move", "🏋️": "move", "🚲": "move", "🏊": "move", "💪": "move", "🏃": "move", "📋": "homework", "📚": "homework", "✍️": "homework", "🔠": "homework", "🔤": "homework", "🔢": "homework", "✖️": "homework", "➗": "homework", "✏️": "homework", "📕": "reading", "📖": "reading", "🍱": "school", "🏫": "school", "🎒": "school", "🐟": "pet", "🐈": "pet", "🪴": "pet", "🐾": "pet", "🐕": "pet", "🧹": "tidy", "🛏️": "tidy", "🗂️": "tidy", "🧸": "tidy", "🔧": "chores", "🙋": "chores", "🥘": "chores", "🍲": "chores", "👕": "chores", "🌱": "chores", "📬": "chores", "🪶": "chores", "🧃": "chores", "🛒": "chores", "🛍️": "chores", "🧰": "chores", "🏠": "chores", "🔨": "chores", "🙌": "chores", "🍴": "chores", "♻️": "chores", "🪟": "chores", "🧻": "chores", "🍁": "chores", "🍂": "chores", "🌳": "chores", "🚗": "chores", "🗑️": "chores", "🧺": "chores", "🧽": "chores", "🍽️": "chores", "🩳": "dressing", "🚪": "dressing", "🌅": "dressing", "👚": "dressing", "☑️": "dressing", "☀️": "dressing", "👔": "dressing", "⏰": "dressing", "👟": "dressing", "👩‍🍳": "food", "🥄": "food", "🍳": "food", "😋": "food", "💊": "food", "🥦": "food", "🥗": "food", "🥕": "food", "💧": "food", "🍎": "food", "🥣": "food", "🥪": "food", "🦉": "sleep", "😴": "sleep", "🛌": "sleep", "🌙": "sleep", "🙏": "calm", "🦁": "calm", "🫂": "calm", "💭": "calm", "⏸️": "calm", "✨": "calm", "📔": "calm", "📓": "calm", "🌈": "calm", "😊": "calm", "🧘": "calm", "🌬️": "calm", "📆": "plan", "✅": "plan", "💼": "plan", "💰": "plan", "🐷": "plan", "🗓️": "plan", "📅": "plan", "🎯": "plan", "🔉": "social", "⏳": "social", "🤫": "social", "✋": "social", "🧒": "social", "🎁": "social", "👶": "social", "🕊️": "social", "🎈": "social", "💛": "social", "🤲": "social", "😄": "social", "👋": "social", "🌸": "social", "💝": "social", "💐": "social", "✉️": "social", "📞": "social", "💖": "social", "👂": "social", "🌼": "social", "💬": "social", "👫": "social", "🤝": "social", "🤗": "social", "💌": "social", "✒️": "create", "📜": "create", "👾": "create", "✈️": "create", "🎬": "create", "🍿": "create", "🃏": "create", "🖼️": "create", "🎶": "create", "🎸": "create", "🎹": "create", "🎲": "create", "♟️": "create", "🧩": "create", "🖍️": "create", "🎨": "create"}'::jsonb,
  '{}'::jsonb
on conflict (kind, no) do nothing;

insert into public.topic_versions (kind, no, title, note, icon_alone, rules, icons, dict) select 'routine', 2, 'Puanlı kurallar', 'Her konu puan toplar; iki konu yakınsa ya da iz zayıfsa "Bilinmiyor". Kendi hazır rutinlerimiz elle etiketlendi. Simge tek başına konu vermez, yalnız eşitliği bozar.', false,
  $k$[{"t": "screen", "p": 3, "re": "\\m(ekran|tablet|televizyon|tv\\M|konsol|playstation|xbox|bilgisayar|youtube)|\\mtelefon(u|unu)?\\M.*(birak|kapat|teslim|yok)|telefonu birak"},
   {"t": "care", "p": 3, "re": "\\mdis(ler|lerini|ini|i|leri)?\\M|\\mdisci|\\mel(ler)?(ini|lerini|i)? (\\S+ )?yika|\\mel yika|\\myuz(unu|u)? (\\S+ )?yika|\\mdus(a|unu)?\\M|\\mbanyo\\M|\\msac(ini|larini|lari|i)?\\M|deodorant|\\mtirnak|\\mtuvalet|\\mcis(ini)?\\M|\\mkrem|\\mburnunu|\\milac|\\mvitamin|\\mhijyen"},
   {"t": "care", "p": -9, "re": "tuvalet kagid|banyo cop"},
   {"t": "move", "p": 3, "re": "\\msinav cek|\\msinav \\d|\\d+ sinav\\M|mekik|\\mspor|\\mkos(u|uya|mak|usu)?\\M|\\mesne|burpee|\\mzipla|\\mip atla|bisiklet|\\myuzme|\\myuz\\M|havuz|\\myuruyus|\\myuru\\M|\\mtop (yakala|oyna|sur)|futbol|basketbol|voleybol|\\mtenis|\\mdans|jimnastik|\\mmerdiven|\\mpaten|kaykay|scooter|hareket et|\\mdisari(da|ya)? (oyna|cik)|\\macik hava|\\mantrenman|\\myoga"},
   {"t": "move", "p": 1, "re": "\\megzersiz|\\mhareket|\\mpark(a|ta)\\M"},
   {"t": "homework", "p": 3, "re": "\\modev|\\mders(ini|lerini|ler|e|i|ine)?\\M|\\msinav(a|ina|lara)\\M|\\myazili(ya|si|sina)?\\M|carpim|matematik|alfabe|\\mhece|\\mharf|\\mtest (coz|kitab)|\\mtest\\M|calisma (sayfa|kagid)|fasikul|\\mezber|\\msayilari|yeni bir dil|ingilizce|\\metut|konu tekrar"},
   {"t": "homework", "p": -9, "re": "\\mimza|canta|ders program|\\madres"},
   {"t": "reading", "p": 3, "re": "\\moku(ma|mak|maya|sun|yor|yalim|masi|yup)?\\M|\\mkitap\\M|hikaye kitab|\\mdergi|\\mroman"},
   {"t": "reading", "p": -9, "re": "canta|\\mpaylas"},
   {"t": "school", "p": 3, "re": "\\mcanta|\\mforma(ni|si|sini|lar)?\\M|kalem(lik|ler|lerini| kutu)|\\mmatara|\\mimza|\\mbeslenme|\\mokul (yemeg|canta|esya|malzeme|kiyafet)|\\mokula (hazir|git|gotur|giy)|\\mdefter(ler)?(ini|i)? (kapla|etiket|hazir)|\\myarinin? (kiyafet|esya|hazir)|\\mservis|ders program|\\mkarne"},
   {"t": "school", "p": 1, "re": "\\mokul"},
   {"t": "pet", "p": 6, "re": "\\mkope[gk]|\\mkedi|evcil|\\mmama(si|sini)?\\M|\\mcicek\\S* (\\S+ )?(sula|su )|\\mbitki\\S* (\\S+ )?(sula|su )|\\msaksi|hamster|\\mkus(u|un|a|lar|larin|lara|un)\\M|\\mbalig|akvaryum|\\mtavsan|kaplumbaga|\\msula\\M|veteriner"},
   {"t": "tidy", "p": 3, "re": "\\moda\\S* (\\S+ ){0,3}(topla|toplm|top|duzen|duzelt|temiz|perde)|oyuncak(lar|larini|lari|ini|i)?\\M.*(topla|kutu|yerine|duzen|kaldir|yerles)|oyun hamur|\\myatag(ini|i) (topla|duzelt|duzenle|yap)|calisma masa|\\mmasa(ni|sini) (topla|duzen)|\\mesya\\S* (\\S+ )?(topla|yerine|kaldir|duzen)|\\mortalig|\\mdolab|\\mcekmece|ayakkabi\\S* (yerine|diz|dolab|kaldir)|\\mkiyafet\\S* (kaldir|yerine|topla|as\\M|katla)|\\mmont(unu|u)? as\\M|\\mlego\\S* topla"},
   {"t": "chores", "p": 3, "re": "bulasik|camasir|\\mcop(u|ler|leri|unu|e)?\\M|\\msupur|\\msofra(yi|si|nin)? (kur|topla|hazir|kaldir)|\\mmasa(yi|sini)? (kur|sil|hazir)|\\mmarket|\\mpazar (poset|alis)|\\mposet|alisveris|\\mtoz(unu|u|larini)?\\M|\\mcam(lari|i|lar)\\M|\\maraba|\\mbahce|\\mgaraj|\\mev is|geri donusum|\\mhavlu|posta kutu|\\mtamir|\\mcarsaf|tuvalet kagid|\\mmutfa|yemek (yap|hazir)|yemeg(i|ini) (hazir|yap)|\\mlavabo|temizlig|\\mkatla|\\msepet|\\mbalkon|\\monar|\\mutu\\M|cay hazir|(yemeg|yemek|kahvalti)\\S* sonra topla|\\mtabaklari"},
   {"t": "chores", "p": 2, "re": "(banyo(yu)?|tuvaleti|evi) temizle|anne\\S* (\\S+ ){0,3}yardim"},
   {"t": "chores", "p": 1, "re": "\\mtemizle|yardim et|yardima"},
   {"t": "dressing", "p": 3, "re": "\\mgiyin|\\mgiy(sin|me|mek)?\\M|ustunu (degis|cikar)|\\mcorap|\\mayakkabi\\S* bagla|\\mkravat|\\malarm|\\muyan|\\mkalk(ma|sin)?\\M|\\msabah (hazir|rutin|kontrol|kalk)|\\mhazir ol|\\mpijama(ni|sini)\\M|\\mfermuar|\\mdugme"},
   {"t": "food", "p": 3, "re": "\\mkahvalti(ni|sini|yi)?\\M|\\msu(yu|yunu)? ic|bardak su|litre su|\\msebze|\\mmeyve|atistir|\\mogun|sandvic|\\mtabag\\S* bitir|\\myeme(k|gi|gini|gin)\\M (\\S+ ){0,3}(ye|bitir|yesin|bak|dene)\\M|\\mtadina|\\msekerli|abur cubur|\\msut\\M|\\mcorba|\\mye\\M|\\myesin\\M"},
   {"t": "sleep", "p": 3, "re": "\\myatma (saat|vakt|zaman)|\\myatmak\\M|yatmaya hazir|\\muyku|\\muyu(sun|ma|mak)?\\M|\\myat\\M|\\myataginda (uyu|yat)|yataga (git|gir)|\\myatakta|butun gece"},
   {"t": "sleep", "p": 2, "re": "\\myatak\\M"},
   {"t": "calm", "p": 3, "re": "\\mnefes|meditasyon|\\msakin|\\mduygu|\\mhisse|\\mminnet|\\mgunlu[kg]\\S* (yaz|tut|defter)|\\mgunlugune|\\mendise|\\molumlu|\\muzul|\\mkork|guzel seyi|sinirlen|kadar say|\\mofke|\\mgurur|\\mrahatla"},
   {"t": "calm", "p": 2, "re": "\\mmutlu"},
   {"t": "plan", "p": 3, "re": "\\mplan(i|ini|la|lama|ini)?\\M|\\mhedef\\S* (yaz|belirle|koy)|\\mliste\\S* (yap|hazir|yaz)|kumbara|harcli[kg]|\\mbiriktir|\\mbutce|\\mtakvim|\\majanda|\\mpara (ayir|birik|say)|\\mtl\\M|tasarruf"},
   {"t": "social", "p": 3, "re": "anneanne|babaanne|\\mdede|\\mteyze|\\mamca|\\mkuzen|\\mmisafir|\\msaril|tesekkur|\\mlutfen|\\mnazik|iltifat|\\mselam|merhaba|gunaydin|\\mpaylas|\\mozur|\\miyilik|gulumse|\\msirayla|\\msirani|\\mmektup|hatrini|hatir sor|\\mkomsu|mesaj at|\\msohbet"},
   {"t": "social", "p": 2, "re": "arkadas|kardes|\\maile"},
   {"t": "create", "p": 3, "re": "\\mresim|\\mresmi|\\mcizim|\\mboya|enstruman|piyano|\\mgitar|\\mkeman|\\mflut|\\mdavul|puzzle|yapboz|satranc|hikaye (uydur|yaz)|\\mkukla|\\msarki|\\mmuzik|\\mel isi|origami|\\mkagittan|serbest oyun|\\mfikra|\\mfotograf|\\mtebesir|\\msiir|kutudan|tasarla|\\mkodlama|\\mmaket|\\mdeney"},
   {"t": "create", "p": 2, "re": "\\mciz\\M"}]$k$::jsonb,
  '{"📺": "screen", "🎮": "screen", "📱": "screen", "📵": "screen", "🩹": "care", "🚿": "care", "🛁": "care", "💇": "care", "🧴": "care", "🫧": "care", "🧼": "care", "🦷": "care", "🪥": "care", "💃": "move", "🕺": "move", "🙆": "move", "🚶": "move", "🥾": "move", "⚾": "move", "⚽": "move", "🏀": "move", "🏅": "move", "🤸": "move", "🏋️": "move", "🚲": "move", "🏊": "move", "💪": "move", "🏃": "move", "📋": "homework", "📚": "homework", "✍️": "homework", "🔠": "homework", "🔤": "homework", "🔢": "homework", "✖️": "homework", "➗": "homework", "✏️": "homework", "📕": "reading", "📖": "reading", "🍱": "school", "🏫": "school", "🎒": "school", "🐟": "pet", "🐈": "pet", "🪴": "pet", "🐾": "pet", "🐕": "pet", "🧹": "tidy", "🛏️": "tidy", "🗂️": "tidy", "🧸": "tidy", "🔧": "chores", "🙋": "chores", "🥘": "chores", "🍲": "chores", "👕": "chores", "🌱": "chores", "📬": "chores", "🪶": "chores", "🧃": "chores", "🛒": "chores", "🛍️": "chores", "🧰": "chores", "🏠": "chores", "🔨": "chores", "🙌": "chores", "🍴": "chores", "♻️": "chores", "🪟": "chores", "🧻": "chores", "🍁": "chores", "🍂": "chores", "🌳": "chores", "🚗": "chores", "🗑️": "chores", "🧺": "chores", "🧽": "chores", "🍽️": "chores", "🩳": "dressing", "🚪": "dressing", "🌅": "dressing", "👚": "dressing", "☑️": "dressing", "☀️": "dressing", "👔": "dressing", "⏰": "dressing", "👟": "dressing", "👩‍🍳": "food", "🥄": "food", "🍳": "food", "😋": "food", "💊": "food", "🥦": "food", "🥗": "food", "🥕": "food", "💧": "food", "🍎": "food", "🥣": "food", "🥪": "food", "🦉": "sleep", "😴": "sleep", "🛌": "sleep", "🌙": "sleep", "🙏": "calm", "🦁": "calm", "🫂": "calm", "💭": "calm", "⏸️": "calm", "✨": "calm", "📔": "calm", "📓": "calm", "🌈": "calm", "😊": "calm", "🧘": "calm", "🌬️": "calm", "📆": "plan", "✅": "plan", "💼": "plan", "💰": "plan", "🐷": "plan", "🗓️": "plan", "📅": "plan", "🎯": "plan", "🔉": "social", "⏳": "social", "🤫": "social", "✋": "social", "🧒": "social", "🎁": "social", "👶": "social", "🕊️": "social", "🎈": "social", "💛": "social", "🤲": "social", "😄": "social", "👋": "social", "🌸": "social", "💝": "social", "💐": "social", "✉️": "social", "📞": "social", "💖": "social", "👂": "social", "🌼": "social", "💬": "social", "👫": "social", "🤝": "social", "🤗": "social", "💌": "social", "✒️": "create", "📜": "create", "👾": "create", "✈️": "create", "🎬": "create", "🍿": "create", "🃏": "create", "🖼️": "create", "🎶": "create", "🎸": "create", "🎹": "create", "🎲": "create", "♟️": "create", "🧩": "create", "🖍️": "create", "🎨": "create"}'::jsonb,
  (select coalesce(jsonb_object_agg(public.topic_plain(g.text), g.topic), '{}'::jsonb) from public.topic_gold g where g.kind = 'routine' and g.part = 'library')
on conflict (kind, no) do nothing;

insert into public.topic_versions (kind, no, title, note, icon_alone, rules, icons, dict) select 'routine', 3, 'Geniş sözcük listesi', '2. sürümden daha çok adın konusunu bulur ama daha çok yanılır; bu yüzden taslakta kalır.', false,
  $k$[{"t": "screen", "p": 3, "re": "\\m(ekran|tablet|televizyon|tv\\M|konsol|playstation|xbox|bilgisayar|youtube)|\\mtelefon(u|unu)?\\M.*(birak|kapat|teslim|yok)|telefonu birak"},
   {"t": "care", "p": 3, "re": "\\mdis(ler|lerini|ini|i|leri)?\\M|\\mdisci|\\mel(ler)?(ini|lerini|i)? (\\S+ )?yika|\\mel yika|\\myuz(unu|u)? (\\S+ )?yika|\\mdus(a|unu)?\\M|\\mbanyo\\M|\\msac(ini|larini|lari|i)?\\M|deodorant|\\mtirnak|\\mtuvalet|\\mcis(ini)?\\M|\\mkrem|\\mburnunu|\\milac|\\mvitamin|\\mhijyen"},
   {"t": "care", "p": -9, "re": "tuvalet kagid|banyo cop"},
   {"t": "move", "p": 3, "re": "\\msinav cek|\\msinav \\d|\\d+ sinav\\M|mekik|\\mspor|\\mkos(u|uya|mak|usu)?\\M|\\mesne|burpee|\\mzipla|\\mip atla|bisiklet|\\myuzme|\\myuz\\M|havuz|\\myuruyus|\\myuru\\M|\\mtop (yakala|oyna|sur)|futbol|basketbol|voleybol|\\mtenis|\\mdans|jimnastik|\\mmerdiven|\\mpaten|kaykay|scooter|hareket et|\\mdisari(da|ya)? (oyna|cik)|\\macik hava|\\mantrenman|\\myoga"},
   {"t": "move", "p": 1, "re": "\\megzersiz|\\mhareket|\\mpark(a|ta)\\M"},
   {"t": "homework", "p": 3, "re": "\\modev|\\mders(ini|lerini|ler|e|i|ine)?\\M|\\msinav(a|ina|lara)\\M|\\myazili(ya|si|sina)?\\M|carpim|matematik|alfabe|\\mhece|\\mharf|\\mtest (coz|kitab)|\\mtest\\M|calisma (sayfa|kagid)|fasikul|\\mezber|\\msayilari|yeni bir dil|ingilizce|\\metut|konu tekrar"},
   {"t": "homework", "p": -9, "re": "\\mimza|canta|ders program|\\madres"},
   {"t": "reading", "p": 3, "re": "\\moku(ma|mak|maya|sun|yor|yalim|masi|yup)?\\M|\\mkitap\\M|hikaye kitab|\\mdergi|\\mroman"},
   {"t": "reading", "p": -9, "re": "canta|\\mpaylas"},
   {"t": "school", "p": 3, "re": "\\mcanta|\\mforma(ni|si|sini|lar)?\\M|kalem(lik|ler|lerini| kutu)|\\mmatara|\\mimza|\\mbeslenme|\\mokul (yemeg|canta|esya|malzeme|kiyafet)|\\mokula (hazir|git|gotur|giy)|\\mdefter(ler)?(ini|i)? (kapla|etiket|hazir)|\\myarinin? (kiyafet|esya|hazir)|\\mservis|ders program|\\mkarne"},
   {"t": "school", "p": 1, "re": "\\mokul"},
   {"t": "pet", "p": 6, "re": "\\mkope[gk]|\\mkedi|evcil|\\mmama(si|sini)?\\M|\\mcicek\\S* (\\S+ )?(sula|su )|\\mbitki\\S* (\\S+ )?(sula|su )|\\msaksi|hamster|\\mkus(u|un|a|lar|larin|lara|un)\\M|\\mbalig|akvaryum|\\mtavsan|kaplumbaga|\\msula\\M|veteriner"},
   {"t": "tidy", "p": 3, "re": "\\moda\\S* (\\S+ ){0,3}(topla|toplm|top|duzen|duzelt|temiz|perde)|oyuncak(lar|larini|lari|ini|i)?\\M.*(topla|kutu|yerine|duzen|kaldir|yerles)|oyun hamur|\\myatag(ini|i) (topla|duzelt|duzenle|yap)|calisma masa|\\mmasa(ni|sini) (topla|duzen)|\\mesya\\S* (\\S+ )?(topla|yerine|kaldir|duzen)|\\mortalig|\\mdolab|\\mcekmece|ayakkabi\\S* (yerine|diz|dolab|kaldir)|\\mkiyafet\\S* (kaldir|yerine|topla|as\\M|katla)|\\mmont(unu|u)? as\\M|\\mlego\\S* topla"},
   {"t": "chores", "p": 3, "re": "bulasik|camasir|\\mcop(u|ler|leri|unu|e)?\\M|\\msupur|\\msofra(yi|si|nin)? (kur|topla|hazir|kaldir)|\\mmasa(yi|sini)? (kur|sil|hazir)|\\mmarket|\\mpazar (poset|alis)|\\mposet|alisveris|\\mtoz(unu|u|larini)?\\M|\\mcam(lari|i|lar)\\M|\\maraba|\\mbahce|\\mgaraj|\\mev is|geri donusum|\\mhavlu|posta kutu|\\mtamir|\\mcarsaf|tuvalet kagid|\\mmutfa|yemek (yap|hazir)|yemeg(i|ini) (hazir|yap)|\\mlavabo|temizlig|\\mkatla|\\msepet|\\mbalkon|\\monar|\\mutu\\M|cay hazir|(yemeg|yemek|kahvalti)\\S* sonra topla|\\mtabaklari"},
   {"t": "chores", "p": 2, "re": "(banyo(yu)?|tuvaleti|evi) temizle|anne\\S* (\\S+ ){0,3}yardim"},
   {"t": "chores", "p": 1, "re": "\\mtemizle|yardim et|yardima"},
   {"t": "dressing", "p": 3, "re": "\\mgiyin|\\mgiy(sin|me|mek)?\\M|ustunu (degis|cikar)|\\mcorap|\\mayakkabi\\S* bagla|\\mkravat|\\malarm|\\muyan|\\mkalk(ma|sin)?\\M|\\msabah (hazir|rutin|kontrol|kalk)|\\mhazir ol|\\mpijama(ni|sini)\\M|\\mfermuar|\\mdugme"},
   {"t": "food", "p": 3, "re": "\\mkahvalti(ni|sini|yi)?\\M|\\msu(yu|yunu)? ic|bardak su|litre su|\\msebze|\\mmeyve|atistir|\\mogun|sandvic|\\mtabag\\S* bitir|\\myeme(k|gi|gini|gin)\\M (\\S+ ){0,3}(ye|bitir|yesin|bak|dene)\\M|\\mtadina|\\msekerli|abur cubur|\\msut\\M|\\mcorba|\\mye\\M|\\myesin\\M"},
   {"t": "sleep", "p": 3, "re": "\\myatma (saat|vakt|zaman)|\\myatmak\\M|yatmaya hazir|\\muyku|\\muyu(sun|ma|mak)?\\M|\\myat\\M|\\myataginda (uyu|yat)|yataga (git|gir)|\\myatakta|butun gece"},
   {"t": "sleep", "p": 2, "re": "\\myatak\\M"},
   {"t": "calm", "p": 3, "re": "\\mnefes|meditasyon|\\msakin|\\mduygu|\\mhisse|\\mminnet|\\mgunlu[kg]\\S* (yaz|tut|defter)|\\mgunlugune|\\mendise|\\molumlu|\\muzul|\\mkork|guzel seyi|sinirlen|kadar say|\\mofke|\\mgurur|\\mrahatla"},
   {"t": "calm", "p": 2, "re": "\\mmutlu"},
   {"t": "plan", "p": 3, "re": "\\mplan(i|ini|la|lama|ini)?\\M|\\mhedef\\S* (yaz|belirle|koy)|\\mliste\\S* (yap|hazir|yaz)|kumbara|harcli[kg]|\\mbiriktir|\\mbutce|\\mtakvim|\\majanda|\\mpara (ayir|birik|say)|\\mtl\\M|tasarruf"},
   {"t": "social", "p": 3, "re": "anneanne|babaanne|\\mdede|\\mteyze|\\mamca|\\mkuzen|\\mmisafir|\\msaril|tesekkur|\\mlutfen|\\mnazik|iltifat|\\mselam|merhaba|gunaydin|\\mpaylas|\\mozur|\\miyilik|gulumse|\\msirayla|\\msirani|\\mmektup|hatrini|hatir sor|\\mkomsu|mesaj at|\\msohbet"},
   {"t": "social", "p": 2, "re": "arkadas|kardes|\\maile"},
   {"t": "create", "p": 3, "re": "\\mresim|\\mresmi|\\mcizim|\\mboya|enstruman|piyano|\\mgitar|\\mkeman|\\mflut|\\mdavul|puzzle|yapboz|satranc|hikaye (uydur|yaz)|\\mkukla|\\msarki|\\mmuzik|\\mel isi|origami|\\mkagittan|serbest oyun|\\mfikra|\\mfotograf|\\mtebesir|\\msiir|kutudan|tasarla|\\mkodlama|\\mmaket|\\mdeney"},
   {"t": "create", "p": 2, "re": "\\mciz\\M"},
   {"t": "screen", "p": 3, "re": "\\mcizgi film|\\mdijital|\\minternet|\\mipad|\\mvideo (izle|sure)|\\mnetflix|\\mfilm (izle|sure)|\\mkumanda|\\mroblox|\\mminecraft|\\moyun(u)? (sure|saat)"},
   {"t": "screen", "p": 2, "re": "\\mtelefon(suz|la|dan|una)?\\M"},
   {"t": "care", "p": 3, "re": "\\mdis(ler)?ini\\M|\\myikan|\\msampuan|\\mtara(k|gi)\\M|\\magzini|\\mkulak|\\mterli|\\mlosyon|\\mpeceteyle|\\mduslan|\\msac tara"},
   {"t": "move", "p": 3, "re": "\\mvolta|\\mkulac|\\mbasket|\\mmac(a|i)?\\M|\\mtop(a|la|unu)?\\M (vur|oyna|sek)|\\mkarate|\\mtekvando|\\mjudo|\\mbale|\\mtrambolin|\\mhulahop|\\msek sek|\\mtirman|\\mjog|\\msalincak|\\mbahcede oyna|\\msokakta oyna|\\mtemiz hava|\\madim at|\\d+ adim"},
   {"t": "homework", "p": 3, "re": "\\mdersine|\\mcalisma kitab|\\mdeneme (sinav|coz)|\\msoru coz|\\msoru\\M|\\mparagraf|\\mkelime (calis|ezber)|\\mfen bil|\\msosyal bil|\\mhayat bilgisi|\\mokuma yazma|\\mtoplama cikarma|\\mproblem coz|\\mproje odev|\\mbolme islem|\\mkesir"},
   {"t": "reading", "p": 3, "re": "\\mkitab(i|ini|indan) (\\S+ ){0,2}(oku\\M|okusun|bitir)|\\msayfa oku|\\mmasal|\\mcizgi roman|\\mgazete"},
   {"t": "school", "p": 3, "re": "\\mokul(un)? icin|\\mokul esya|\\msuluk|\\mkalem(tiras|leri)|\\msilgi|\\mokul servis|\\mokuldan gelince|\\modevlerini cantaya|\\mveli|\\mkitaplarini (hazirla|yerlestir)|\\mhazirlik cantasi|\\mogretmen"},
   {"t": "pet", "p": 6, "re": "\\mhayvan(i|a|ina|imiz|larin|lari)?\\M (\\S+ )?(besle|bak|sev|su|mama)|\\mpati|\\mkafes|\\mtasma|\\mfidan|\\mtohum|\\mbitki(ye|lere|lerin)? bak|\\mcicek(lere|lerin)? bak|\\mtavuk|\\markadasim kopek"},
   {"t": "tidy", "p": 3, "re": "\\modasini|\\mdaginik|\\mkutusuna|\\myorgan|\\myastik|\\myatak topla|\\myatagi topla|\\mkitaplig|\\mraf(i|lari|a)|\\moyuncak topla|\\mtoparla|\\moyuncak (kutu|sepet)|\\mterlik\\S* yerine|\\mcantani yerine|\\mmasani"},
   {"t": "chores", "p": 3, "re": "\\msofra(yi)?\\M|\\mtabak|\\mbardak(lari|larini)|\\mcatal|\\msilme|\\mmoplama|\\mpaspas|\\mcop kutu|\\mdusler|\\mgeri donustur|\\mkapinin onu|\\mfaras|\\melektrik supur|\\mevi (topla|duzen|temizle)|\\mekmek al|\\mbakkal|\\myemek hazirl|\\mkurabiye|\\mkek yap|\\msalata yap"},
   {"t": "dressing", "p": 3, "re": "\\mkiyafetini giy|\\muzerini (degis|giy)|\\mayakkabi(lar)?(ini|i)? giy|\\mbagcik|\\mpantolon|\\mtisort|\\mhirka|\\msapka|\\meldiven|\\mbere\\M|\\muyandirma|\\mhazirlan|\\mevden cik"},
   {"t": "food", "p": 3, "re": "\\mkahvaltini|\\mkahvalti (yap|et)|\\msofrada|\\mogle yeme|\\maksam yeme|\\mara ogun|\\mbeslen|\\msu ic|\\msu (tuket|bardag)|\\mayran|\\myogurt|\\msaglikli (ye|bes|atis)|\\mlokma|\\mcigne|\\myavas ye|\\mkasik|\\mtuzlu|\\mcikolata|\\mseker yeme"},
   {"t": "sleep", "p": 3, "re": "\\muyku saati|\\myatis|\\muykuya|\\mgece lamba|\\mogle uyku|\\merken yat|\\muyanmadan|\\muyutma|\\mkendi yatag|\\mninni|\\myatma rutin|\\mdinlenme"},
   {"t": "calm", "p": 3, "re": "\\msinir|\\mhislerini|\\mic(ini)? dok|\\mustesinden|\\msabir|\\msabirli|\\mteneffus|\\mkaygi|\\mfarkindalik|\\msukur|\\molumsuz|\\mkendine guven|\\mcesaret|\\mkendini (sakin|ifade|anlat)|\\mmola ver|\\mderin"},
   {"t": "plan", "p": 3, "re": "\\mprogram(i|ini|a)? (yap|hazir|yaz)|\\myapilacak|\\mprograma uy|\\mtakip ciz|\\mbirikim|\\mharcama|\\mhesap (tut|yap)|\\mzaman yonet|\\myarini hazir|\\moncelik"},
   {"t": "social", "p": 3, "re": "\\mhala(yi|ni|na|m)?\\M (ara|sor)|\\mbuyuk(anne|baba)|\\mzarif|\\mrica|\\mkibar|\\mailece|\\maile (zaman|oyun|saat|toplan)|\\moyun arkadas|\\myardimlas|\\mempati|\\mhediye|\\mziyaret|\\mtebrik|\\mgorgu|\\mbayram|\\mgoruntulu ara|\\msirasini bekle"},
   {"t": "create", "p": 3, "re": "\\mresmini|\\mboyama|\\mfirca ile|\\mhamur|\\mcizgi ciz|\\mlego|\\mblok(lar)?\\M|\\mkeman|\\msaz\\M|\\mbaglama\\M|\\menstruman|\\mritim|\\mbeste|\\mtiyatro|\\mdrama|\\mel becer|\\msulu boya|\\mhayal|\\mkes yapistir|\\myapistir|\\mkolaj|\\mbulmaca|\\mzeka oyun|\\mkutu oyun|\\moyun kur|\\morgu|\\mmandala"}]$k$::jsonb,
  '{"📺": "screen", "🎮": "screen", "📱": "screen", "📵": "screen", "🩹": "care", "🚿": "care", "🛁": "care", "💇": "care", "🧴": "care", "🫧": "care", "🧼": "care", "🦷": "care", "🪥": "care", "💃": "move", "🕺": "move", "🙆": "move", "🚶": "move", "🥾": "move", "⚾": "move", "⚽": "move", "🏀": "move", "🏅": "move", "🤸": "move", "🏋️": "move", "🚲": "move", "🏊": "move", "💪": "move", "🏃": "move", "📋": "homework", "📚": "homework", "✍️": "homework", "🔠": "homework", "🔤": "homework", "🔢": "homework", "✖️": "homework", "➗": "homework", "✏️": "homework", "📕": "reading", "📖": "reading", "🍱": "school", "🏫": "school", "🎒": "school", "🐟": "pet", "🐈": "pet", "🪴": "pet", "🐾": "pet", "🐕": "pet", "🧹": "tidy", "🛏️": "tidy", "🗂️": "tidy", "🧸": "tidy", "🔧": "chores", "🙋": "chores", "🥘": "chores", "🍲": "chores", "👕": "chores", "🌱": "chores", "📬": "chores", "🪶": "chores", "🧃": "chores", "🛒": "chores", "🛍️": "chores", "🧰": "chores", "🏠": "chores", "🔨": "chores", "🙌": "chores", "🍴": "chores", "♻️": "chores", "🪟": "chores", "🧻": "chores", "🍁": "chores", "🍂": "chores", "🌳": "chores", "🚗": "chores", "🗑️": "chores", "🧺": "chores", "🧽": "chores", "🍽️": "chores", "🩳": "dressing", "🚪": "dressing", "🌅": "dressing", "👚": "dressing", "☑️": "dressing", "☀️": "dressing", "👔": "dressing", "⏰": "dressing", "👟": "dressing", "👩‍🍳": "food", "🥄": "food", "🍳": "food", "😋": "food", "💊": "food", "🥦": "food", "🥗": "food", "🥕": "food", "💧": "food", "🍎": "food", "🥣": "food", "🥪": "food", "🦉": "sleep", "😴": "sleep", "🛌": "sleep", "🌙": "sleep", "🙏": "calm", "🦁": "calm", "🫂": "calm", "💭": "calm", "⏸️": "calm", "✨": "calm", "📔": "calm", "📓": "calm", "🌈": "calm", "😊": "calm", "🧘": "calm", "🌬️": "calm", "📆": "plan", "✅": "plan", "💼": "plan", "💰": "plan", "🐷": "plan", "🗓️": "plan", "📅": "plan", "🎯": "plan", "🔉": "social", "⏳": "social", "🤫": "social", "✋": "social", "🧒": "social", "🎁": "social", "👶": "social", "🕊️": "social", "🎈": "social", "💛": "social", "🤲": "social", "😄": "social", "👋": "social", "🌸": "social", "💝": "social", "💐": "social", "✉️": "social", "📞": "social", "💖": "social", "👂": "social", "🌼": "social", "💬": "social", "👫": "social", "🤝": "social", "🤗": "social", "💌": "social", "✒️": "create", "📜": "create", "👾": "create", "✈️": "create", "🎬": "create", "🍿": "create", "🃏": "create", "🖼️": "create", "🎶": "create", "🎸": "create", "🎹": "create", "🎲": "create", "♟️": "create", "🧩": "create", "🖍️": "create", "🎨": "create"}'::jsonb,
  (select coalesce(jsonb_object_agg(public.topic_plain(g.text), g.topic), '{}'::jsonb) from public.topic_gold g where g.kind = 'routine' and g.part = 'library')
on conflict (kind, no) do nothing;

insert into public.topic_versions (kind, no, title, note, icon_alone, rules, icons, dict) select 'behavior', 1, 'Puanlı kurallar', 'Olay (ekran, uyku, ödev) duygudan önce gelir; iki olay yakınsa "Bilinmiyor".', false,
  $k$[{"t": "b_habit", "p": 6, "re": "\\mtirnak|\\mtirnag|\\mparma\\S* (\\S+ ){0,2}(em|agz)|\\msac\\S* (yol|kopar)|\\memzik"},
   {"t": "b_harm", "p": 3, "re": "\\mvur|\\misir|firlat|\\mtekme|\\mitti|\\mitme|\\mitip|\\mcarp|\\mtukur|tirmala|\\msac(ini|imi) cek|zarar|\\mkir(di|ma|mis)\\M|\\mcimdik|parcala|\\myirt|\\mdov(du|us)"},
   {"t": "b_harm", "p": -9, "re": "\\mvurma(di|dan|yinca)|\\misirma(di|dan)|\\mtabag\\S* it"},
   {"t": "b_screen", "p": 4, "re": "\\mekran|tablet|telefon|televizyon|\\mtv\\M|youtube|\\mkonsol|playstation|bilgisayar|cizgi film|\\mvideo|bolum daha|\\moyunu (birak|kapat)"},
   {"t": "b_sleep", "p": 4, "re": "\\myat(mak|ma|maya|madi|agindan|agina|aga|iyor|mi|ti)|\\muyku|\\muyu"},
   {"t": "b_homework", "p": 4, "re": "\\modev|\\mders(i|e|ini|ine)?\\M|\\mtest(i|ini)?\\M|\\myazi yaz|matematik"},
   {"t": "b_food", "p": 4, "re": "\\myeme(k|g|di|ye|mis|den|m)|\\myemiyor|yiyece|\\msebze|\\mlokma|\\mtabag|beslenme|kahvalti|\\mcorba|yedir"},
   {"t": "b_food", "p": 3, "re": "\\msofra"},
   {"t": "b_social", "p": 3, "re": "\\mpaylas|\\msira(ya|sini|yi|da)?\\M|\\mkavga|arkadas|\\makran|kendi dedigi|oyuncag\\S* (\\S+ )?al(di|ma)\\M"},
   {"t": "b_social", "p": 1, "re": "kardes"},
   {"t": "b_calm", "p": 3, "re": "yardim iste|icine at|soylemiyor|bilmiyorum|\\mduygu|\\mpes et|sakinles|\\mcekin|uzulmus|istegini soz"},
   {"t": "b_care", "p": 4, "re": "\\mdis(ler|ini|lerini|i)?\\M|tuvalet|\\maltina|\\mcis|\\mbanyo|\\mdus\\M|\\mel(ler)?ini yika|\\myuzunu|\\msac\\S* (yika|tara)|fircala"},
   {"t": "b_talk", "p": 3, "re": "\\mbagir|\\mkaba\\M|\\mkufur|ters cevap|\\maptal|\\msalak|terbiyesiz|hakaret|\\malay et|sevmiyorum|kotu soz"},
   {"t": "b_talk", "p": -9, "re": "\\mbagirma(dan|di)"},
   {"t": "b_upset", "p": 2, "re": "\\mofke|\\mnobet|\\magla|\\mkriz|\\mtepin|\\msinir|\\mkiz(di|iyor|gin|ma|inca)\\M|vedalas|\\myere at|\\mcigli|\\msusma"},
   {"t": "b_upset", "p": -9, "re": "\\maglama(dan|di)"},
   {"t": "b_ready", "p": 4, "re": "\\mhazirlan|\\mgiyin|\\mgiyme|\\mgec kal|evden cik|\\mservis"},
   {"t": "b_ready", "p": 2, "re": "\\moyalan"},
   {"t": "b_rule", "p": 2, "re": "yonerge|soylenen|soz dinle|\\mdinlem|\\minat|\\mitiraz|\\mdiren|karsi gel|\\mkural|\\myapmam|duymazdan|\\mgelmedi|dedikce|gitmek istemedi|\\mkacti\\M|elinden kac"}]$k$::jsonb,
  '{}'::jsonb,
  (select coalesce(jsonb_object_agg(public.topic_plain(g.text), g.topic), '{}'::jsonb) from public.topic_gold g where g.kind = 'behavior' and g.part = 'library')
on conflict (kind, no) do nothing;

-- İlk kurulumda: 1. sürüm (bugünkü kurallar) yayına alınır, ölçüyü geçen en yeni sürüm yerine geçer. Panelden yapılan seçim bozulmaz.
do $$
declare x text; n integer;
begin
  foreach x in array array['routine', 'behavior'] loop
    if public.topic_active(x) is null then
      if x = 'routine' then perform public.topic_put_active(x, 1, null); end if;
      for n in select v.no from public.topic_versions v where v.kind = x and v.status = 'draft' order by v.no loop
        if public.topic_blocked(x, n) is null then perform public.topic_put_active(x, n, null); end if;
      end loop;
    end if;
  end loop;
end $$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 3/4 20261225190000_usage_habits.sql ====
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

-- ==== 4/4 20261225200000_funnel_stages.sql ====
-- =====================================================================
-- Aşamalı huni (Oguz, 25 Aralık 2026: "Adım sayısı az ... Moyo Mercek'te ödeme yapan müşteriye kadar bile detaylandırılmamış,
--   bunları optimize et hepsi için"). Üç ürün: Moyo (aile), Moyo Mercek (uzman), Moyo Oyun (çocuk).
-- Eski huniden farkları:
--   * Ödemeye ve kalıcı müşteriye (ödemeden 90 gün sonra) kadar iner; Moyo ve Moyo Oyun'da son adım 8. haftada hâlâ rutin yapılması.
--   * Sıra zorunlu değil: "n" = bu adıma YA DA sonrasına ulaşan, "did" = adımı kendisi yapan. Bir adımı atlayıp ödeyen kaybolmaz.
--   * Süresi dolmamış kişi oranı düşürmez: "2. haftada etkin" yalnız 14 günü dolmuş kişilerde ölçülür (eligible).
--   * Yan adımlar ayrı durur: sırası olmayan ama işe yarayıp yaramadığı merak edilen işler (hazır paket, bildirim izni, rapor ...).
--   * Aynı uzunluktaki önceki dönemle yan yana. Deneme hesapları ve başkasının ekibine katılan uzmanlar (kendileri ödeyemez) sayılmaz.
--   * Moyo Oyun çocuk uygulamasıdır: yalnız toplam; 10 çocuktan az sayı gizli, kişi listesi yok.
-- Eski admin_funnel, admin_kpi_funnel durur (panel yeni işlev yoksa onu gösterir). Önce 20261225190000_usage_habits.sql.
-- Tekrar çalıştırılabilir. Test: supabase/test/test_funnel_stages.sql
-- =====================================================================

-- due: adımın ölçülebilmesi için geçmesi gereken gün (base adımından sayılır). wait: uygulamanın yeni sayımı gerekiyor (akislar.md §9.2)
create or replace function public.funnel_stage_defs(p_product text)
returns table (ord integer, stage text, key text, label text, main boolean, due integer, base text, wait boolean, hint text)
language sql stable security definer set search_path = '' as $$
  select v.ord, v.stage, v.key, v.label, v.main, v.due, v.base, v.wait, v.hint from (values
    ('parent', 10, 'Kazanım', 'store_impression', 'App Store gösterimi', true, 0, null::text, false, 'Mağaza verisi elle girilir'),
    ('parent', 20, 'Kazanım', 'store_page_view', 'Ürün sayfası', true, 0, null, false, null),
    ('parent', 30, 'Kazanım', 'store_download', 'İndirme', true, 0, null, false, null),
    ('parent', 40, 'Kayıt', 'signup', 'Kayıt', true, 0, null, false, null),
    ('parent', 50, 'Kayıt', 'email_verified', 'E-posta onaylandı', true, 0, null, false, null),
    ('parent', 60, 'Kurulum', 'child_added', 'Çocuk eklendi', true, 0, null, false, null),
    ('parent', 70, 'Kurulum', 'first_routine', 'İlk rutin eklendi', true, 0, null, false, null),
    ('parent', 80, 'Kurulum', 'game_linked', 'Moyo Oyun bağlandı', true, 0, null, false, 'Oyunsuz da ilerlenebilir; o aileler sonraki adımda sayılır'),
    ('parent', 90, 'İlk değer', 'first_done', 'Çocuğun ilk "Yaptım"ı', true, 0, null, false, null),
    ('parent', 100, 'İlk değer', 'first_approved', 'İlk onay', true, 0, null, false, null),
    ('parent', 110, 'İlk değer', 'five_done', 'Beş rutin tamamlandı', true, 0, null, false, null),
    ('parent', 120, 'Alışkanlık', 'active_w2', '2. haftada geri geldi', true, 14, null, false, '7–13. günlerde Moyo''yu açtı'),
    ('parent', 130, 'Alışkanlık', 'routine_w4', '4. haftada rutin yapıldı', true, 28, null, false, '21–27. günlerde en az bir rutin'),
    ('parent', 140, 'Ödeme', 'paywall_seen', 'Üyelik ekranını gördü', true, 0, null, false, null),
    ('parent', 150, 'Ödeme', 'paid', 'İlk ödeme', true, 0, null, false, null),
    ('parent', 160, 'Ödeme', 'renewed', 'Yenileme', false, 0, null, false, 'Dönem sonundan tahmin'),
    ('parent', 170, 'Kalıcı aile', 'routine_w8', '8. haftada hâlâ rutin yapıyor', true, 56, null, false, '49–55. günlerde en az bir rutin. Moyo''nun hedefi budur'),
    ('parent', 210, 'Yan adımlar', 'pack', 'Hazır rutin paketi ekledi', false, 0, null, false, null),
    ('parent', 220, 'Yan adımlar', 'reward_set', 'Ödül tanımladı', false, 0, null, false, null),
    ('parent', 230, 'Yan adımlar', 'reward_given', 'Çocuk ödülünü aldı', false, 0, null, false, null),
    ('parent', 240, 'Yan adımlar', 'push_on', 'Bildirime izin verdi', false, 0, null, false, null),
    ('parent', 250, 'Yan adımlar', 'progress_seen', 'Gelişim sekmesine baktı', false, 0, null, false, null),
    ('parent', 260, 'Yan adımlar', 'second_parent', 'İkinci ebeveyn katıldı', false, 0, null, false, null),
    ('parent', 270, 'Yan adımlar', 'expert_linked', 'Uzmanla paylaşım açtı', false, 0, null, false, null),

    ('clinic', 10, 'Kazanım', 'store_impression', 'App Store gösterimi', true, 0, null, false, 'Mağaza verisi elle girilir'),
    ('clinic', 20, 'Kazanım', 'store_page_view', 'Ürün sayfası', true, 0, null, false, null),
    ('clinic', 30, 'Kazanım', 'store_download', 'İndirme', true, 0, null, false, null),
    ('clinic', 40, 'Kayıt', 'signup', 'Kayıt', true, 0, null, false, null),
    ('clinic', 50, 'Kurulum', 'first_invite', 'İlk aile daveti', true, 0, null, false, null),
    ('clinic', 60, 'Kurulum', 'family_linked', 'İlk aile bağlandı', true, 0, null, false, null),
    ('clinic', 70, 'İlk değer', 'first_suggestion', 'İlk rutin önerisi gitti', true, 0, null, false, null),
    ('clinic', 80, 'İlk değer', 'suggestion_taken', 'Aile öneriyi kabul etti', true, 0, null, false, null),
    ('clinic', 90, 'Alışkanlık', 'active_w2', '2. haftada geri geldi', true, 14, null, false, '7–13. günlerde Moyo Mercek''i açtı'),
    ('clinic', 100, 'Alışkanlık', 'second_family', 'İkinci aile bağlandı', true, 0, null, false, null),
    ('clinic', 110, 'Ödeme', 'limit_reached', 'Ücretsiz aile sınırına geldi', true, 0, null, false, null),
    ('clinic', 120, 'Ödeme', 'membership_seen', 'Üyelik ekranını gördü', true, 0, null, false, null),
    ('clinic', 130, 'Ödeme', 'plan_chosen', 'Paket seçti', true, 0, null, false, null),
    ('clinic', 140, 'Ödeme', 'checkout_open', 'Mağaza ödeme penceresi açıldı', true, 0, null, true, null),
    ('clinic', 150, 'Ödeme', 'paid', 'İlk ödeme', true, 0, null, false, null),
    ('clinic', 160, 'Kalıcı müşteri', 'kept', 'Ödemeden 90 gün sonra hâlâ üye', true, 90, 'paid', false, null),
    ('clinic', 210, 'Yan adımlar', 'survey_done', 'Karşılama anketini doldurdu', false, 0, null, false, null),
    ('clinic', 220, 'Yan adımlar', 'plan_published', 'Takip planı yayımladı', false, 0, null, false, null),
    ('clinic', 230, 'Yan adımlar', 'session_added', 'Seans ekledi', false, 0, null, false, null),
    ('clinic', 240, 'Yan adımlar', 'report_used', 'Rapor yazdırdı ya da paylaştı', false, 0, null, false, null),
    ('clinic', 250, 'Yan adımlar', 'team_invited', 'Ekip arkadaşı çağırdı', false, 0, null, false, null),
    ('clinic', 260, 'Yan adımlar', 'checkout_left', 'Ödeme penceresinden vazgeçti', false, 0, null, true, null),
    ('clinic', 265, 'Yan adımlar', 'checkout_failed', 'Ödeme penceresi açılamadı ya da hata verdi', false, 0, null, true, 'Pencere hiç açılmadan da olabilir; ödeme adımına sayılmaz'),
    ('clinic', 270, 'Yan adımlar', 'renewed', 'Üyelik yenilendi', false, 0, null, false, 'Yıllık üyelikte bir yıl sonra görünür'),
    ('clinic', 280, 'Yan adımlar', 'cancel_opened', 'İptal ekranını açtı', false, 0, null, false, null),

    ('child', 40, 'Kurulum', 'signup', 'Ebeveyn çocuğu ekledi', true, 0, null, false, null),
    ('child', 50, 'Kurulum', 'game_linked', 'Oyun bağlandı', true, 0, null, false, null),
    ('child', 60, 'İlk oyun', 'first_open', 'Oyunu açtı', true, 0, null, false, null),
    ('child', 70, 'İlk oyun', 'first_care', 'Pofi''yi besledi', true, 0, null, false, 'Rehberin ilk adımı'),
    ('child', 80, 'İlk oyun', 'guide_quests', 'İlk oyun görevini bitirdi', true, 0, null, false, 'Rehberin ilk bölümünün sonu'),
    ('child', 90, 'İlk değer', 'first_done', 'Gerçek hayatta ilk "Yaptım"', true, 0, null, false, null),
    ('child', 100, 'İlk değer', 'first_approved', 'Ebeveyn ilk kez onayladı', true, 0, null, false, null),
    ('child', 110, 'İlk değer', 'first_spend', 'Kazandığı coini harcadı', true, 0, null, false, null),
    ('child', 120, 'Alışkanlık', 'active_w2', '2. haftada geri geldi', true, 14, null, false, '7–13. günlerde oyunu açtı'),
    ('child', 130, 'Alışkanlık', 'routine_w4', '4. haftada gerçek görev yaptı', true, 28, null, false, '21–27. günler'),
    ('child', 140, 'Kalıcı alışkanlık', 'routine_w8', '8. haftada hâlâ gerçek görev yapıyor', true, 56, null, false, '49–55. günler. Oyunda geçen süre değil, yapılan rutin hedeftir'),
    ('child', 210, 'Yan adımlar', 'guide_done', 'Rehberi sonuna kadar bitirdi', false, 0, null, false, null),
    ('child', 220, 'Yan adımlar', 'reward_asked', 'Ödül istedi', false, 0, null, false, null),
    ('child', 230, 'Yan adımlar', 'mail_sent', 'Mektup gönderdi', false, 0, null, false, null),
    ('child', 240, 'Yan adımlar', 'said_cant', '"Yapamam" dedi', false, 0, null, false, null)
  ) v(product, ord, stage, key, label, main, due, base, wait, hint)
  where v.product = p_product
    -- Moyo ücretsiz: ödeme adımları yalnız ücretlendirme açılınca görünür
    and (v.product <> 'parent' or v.stage <> 'Ödeme' or coalesce((public.billing_config() ->> 'enforce')::boolean, false))
$$;
revoke execute on function public.funnel_stage_defs(text) from public, anon, authenticated;

create or replace function public.funnel_stage_check(p_product text, p_from date, p_to date)
returns void language plpgsql immutable set search_path = '' as $$
begin
  if p_product is null or p_product not in ('parent', 'clinic', 'child') then raise exception 'Geçersiz ürün'; end if;
  if p_from is null or p_to is null or p_to < p_from then raise exception 'Tarih aralığı geçersiz'; end if;
  if p_to - p_from > 366 then raise exception 'Tarih aralığı en çok 1 yıl'; end if;
end $$;
revoke execute on function public.funnel_stage_check(text, date, date) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- Kişi × adım × ilk zaman, tek seferde (kişi kişi değil). fc: dönemde katılanlar (per 1 bu dönem, 0 önceki) · fs: adımlar
-- ---------------------------------------------------------------------
create or replace function public.funnel_stage_load(p_product text, p_from date, p_to date, p_prev date)
returns void language plpgsql security definer set search_path = '' as $$
declare tz constant text := 'Europe/Istanbul'; a timestamptz := p_prev::timestamp at time zone tz; b timestamptz := (p_to + 1)::timestamp at time zone tz; m timestamptz := p_from::timestamp at time zone tz; lim integer;
begin
  drop table if exists pg_temp.fc, pg_temp.fs, pg_temp.fu, pg_temp.fd;
  create temp table fs (id uuid, key text, at timestamptz) on commit drop;
  if p_product = 'parent' then
    create temp table fc on commit drop as
      select f.id, f.created_at as at, (f.created_at at time zone tz)::date as d0, (f.created_at >= m)::integer as per, f.created_by, f.trial_started_at from public.families f
       where f.created_at >= a and f.created_at < b and not exists (select 1 from public.internal_accounts i where i.kind = 'family' and i.id = f.id)
         and not exists (select 1 from public.profiles p join public.admin_users x on x.user_id = p.id where p.family_id = f.id);
    create temp table fu on commit drop as select p.id as uid, c.id from pg_temp.fc c join public.profiles p on p.family_id = c.id;
    create temp table fd on commit drop as   -- yapılan rutinler
      select x.family_id as id, x.date as day, x.child_done_at, case when x.status = 'approved' and x.reviewed_by is not null then coalesce(x.reviewed_at, x.created_at) end as ok_at, x.created_at
        from public.completions x join pg_temp.fc c on c.id = x.family_id where x.status <> 'declined';
    insert into pg_temp.fs
      select c.id, 'email_verified', coalesce((select u.email_confirmed_at from auth.users u where u.id = c.created_by), (select min(u.email_confirmed_at) from pg_temp.fu z join auth.users u on u.id = z.uid where z.id = c.id), c.trial_started_at) from pg_temp.fc c
      union all select h.family_id, 'child_added', min(h.created_at) from public.children h join pg_temp.fc c on c.id = h.family_id group by 1
      union all select h.family_id, 'game_linked', min(greatest(h.created_at, coalesce(u.created_at, h.created_at))) from public.children h join pg_temp.fc c on c.id = h.family_id left join auth.users u on u.id = h.user_id where h.user_id is not null group by 1
      union all select t.family_id, 'first_routine', min(t.created_at) from public.tasks t join pg_temp.fc c on c.id = t.family_id group by 1
      union all select d.id, 'first_approved', min(d.ok_at) from pg_temp.fd d group by 1
      union all select z.id, 'five_done', z.at from (select d.id, coalesce(d.child_done_at, d.created_at) as at, row_number() over (partition by d.id order by coalesce(d.child_done_at, d.created_at)) as n from pg_temp.fd d) z where z.n = 5
      union all select c.id, 'active_w2', min(g.day)::timestamp at time zone tz from pg_temp.fc c join pg_temp.fu z on z.id = c.id join public.activity_days g on g.user_id = z.uid and g.app = 'parent' and g.day between c.d0 + 7 and c.d0 + 13 group by 1
      union all select r.family_id, 'reward_set', min(r.created_at) from public.rewards r join pg_temp.fc c on c.id = r.family_id group by 1
      union all select r.family_id, 'reward_given', min(coalesce(r.decided_at, r.created_at)) from public.reward_requests r join pg_temp.fc c on c.id = r.family_id where r.status = 'approved' group by 1
      union all select z.id, 'second_parent', z.at from (select f.id, p.created_at as at, row_number() over (partition by f.id order by p.created_at) as n from pg_temp.fu f join public.profiles p on p.id = f.uid) z where z.n = 2
      union all select l.family_id, 'expert_linked', min(l.consent_at) from public.clinic_links l join pg_temp.fc c on c.id = l.family_id group by 1
      union all select u.family_id, 'paid', u.started_at from public.family_subscriptions u join pg_temp.fc c on c.id = u.family_id where u.source in ('store', 'web')
      union all select u.family_id, 'renewed', u.started_at + z.per from public.family_subscriptions u join pg_temp.fc c on c.id = u.family_id
                 cross join lateral (select case when u.billing = 'yearly' then interval '1 year' else interval '1 month' end as per) z
                 where u.source in ('store', 'web') and u.period_end >= u.started_at + z.per * 2 - interval '3 days'
      union all select z.id, e.key, min(v.occurred_at) from public.app_events v join pg_temp.fu z on z.uid = v.user_id
                 join (values ('routine.add', 'pack'), ('routine.pack_accept', 'pack'), ('screen.progress', 'progress_seen'), ('screen.paywall', 'paywall_seen')) e(ev, key) on e.ev = v.event where v.app = 'parent' group by 1, 2
      union all select z.id, 'push_on', min(v.occurred_at) from public.app_events v join pg_temp.fu z on z.uid = v.user_id where v.app = 'parent' and v.event = 'push.ask' and v.props -> 'yes' = 'true'::jsonb group by 1;
  elsif p_product = 'child' then
    create temp table fc on commit drop as
      select h.id, h.created_at as at, (h.created_at at time zone tz)::date as d0, (h.created_at >= m)::integer as per, h.user_id from public.children h
       where h.created_at >= a and h.created_at < b and not exists (select 1 from public.internal_accounts i where i.kind = 'family' and i.id = h.family_id)
         and not exists (select 1 from public.profiles p join public.admin_users x on x.user_id = p.id where p.family_id = h.family_id);
    create temp table fu on commit drop as select c.user_id as uid, c.id from pg_temp.fc c where c.user_id is not null;
    create temp table fd on commit drop as
      select x.child_id as id, x.date as day, x.child_done_at, case when x.status = 'approved' and x.reviewed_by is not null then coalesce(x.reviewed_at, x.created_at) end as ok_at, x.created_at
        from public.completions x join pg_temp.fc c on c.id = x.child_id where x.status <> 'declined';
    insert into pg_temp.fs
      select c.id, 'game_linked', greatest(c.at, coalesce(u.created_at, c.at)) from pg_temp.fc c left join auth.users u on u.id = c.user_id where c.user_id is not null
      union all select z.id, 'first_open', min(g.day)::timestamp at time zone tz from pg_temp.fu z join public.activity_days g on g.user_id = z.uid and g.app = 'child' group by 1
      union all select d.id, 'first_approved', min(d.ok_at) from pg_temp.fd d group by 1
      union all select c.id, 'active_w2', min(g.day)::timestamp at time zone tz from pg_temp.fc c join public.activity_days g on g.user_id = c.user_id and g.app = 'child' and g.day between c.d0 + 7 and c.d0 + 13 group by 1
      union all select r.child_id, 'reward_asked', min(r.created_at) from public.reward_requests r join pg_temp.fc c on c.id = r.child_id where r.source = 'child' group by 1
      union all select x.child_id, 'said_cant', min(x.created_at) from public.completions x join pg_temp.fc c on c.id = x.child_id where x.status = 'declined' group by 1
      union all select z.id, e.key, min(v.occurred_at) from public.app_events v join pg_temp.fu z on z.uid = v.user_id
                 join (values ('act.pet_fed', null, 'first_care'), ('guide.step', 'feed', 'first_care'), ('guide.step', 'quests', 'guide_quests'), ('quest.claim', null, 'guide_quests'), ('act.item_bought', null, 'first_spend'),
                              ('act.wear_bought', null, 'first_spend'), ('guide.step', 'stone', 'guide_done'), ('act.mail_sent', null, 'mail_sent')) e(ev, step, key)
                   on e.ev = v.event and (e.step is null or v.props ->> 'step' = e.step) where v.app = 'child' group by 1, 2;
  else
    lim := public.clinic_free_max_families();
    create temp table fc on commit drop as
      select c.id, c.created_at as at, (c.created_at at time zone tz)::date as d0, (c.created_at >= m)::integer as per, array(select k.id from public.clinics k where k.created_by = c.id) as owned from public.clinicians c
       where c.created_at >= a and c.created_at < b and not public.is_internal('clinic', c.clinic_id) and exists (select 1 from public.clinics k where k.created_by = c.id);
    create temp table fu on commit drop as select c.id as uid, c.id from pg_temp.fc c;
    create temp table fd on commit drop as   -- bağlanan aileler: aynı aile bir kez
      select z.id, z.at, row_number() over (partition by z.id order by z.at) as n from (
        select c.id, l.family_id, min(l.created_at) as at from pg_temp.fc c join public.clinic_links l on l.clinician_id = c.id or l.clinic_id = any (c.owned) group by 1, 2) z;
    insert into pg_temp.fs
      select s.clinician_id, 'survey_done', s.created_at from public.clinician_surveys s join pg_temp.fc c on c.id = s.clinician_id where not s.skipped
      union all select i.clinician_id, case i.kind when 'family' then 'first_invite' else 'team_invited' end, min(i.created_at) from public.clinic_invites i join pg_temp.fc c on c.id = i.clinician_id group by 1, i.kind
      union all select d.id, 'family_linked', d.at from pg_temp.fd d where d.n = 1
      union all select d.id, 'second_family', d.at from pg_temp.fd d where d.n = 2
      union all select d.id, 'limit_reached', d.at from pg_temp.fd d where d.n = greatest(lim, 1)
      union all select c.id, 'first_suggestion', min(x.created_at) from pg_temp.fc c join public.clinic_task_suggestions x on x.status <> 'draft' and (x.created_by = c.id or x.clinic_id = any (c.owned)) group by 1
      union all select c.id, 'suggestion_taken', min(coalesce(x.decided_at, x.created_at)) from pg_temp.fc c join public.clinic_task_suggestions x on x.status = 'accepted' and (x.created_by = c.id or x.clinic_id = any (c.owned)) group by 1
      union all select c.id, 'active_w2', min(g.day)::timestamp at time zone tz from pg_temp.fc c join public.activity_days g on g.user_id = c.id and g.app = 'clinic' and g.day between c.d0 + 7 and c.d0 + 13 group by 1
      union all select c.id, 'plan_published', min(l.plan_published_at) from pg_temp.fc c join public.clinic_links l on l.clinician_id = c.id or l.clinic_id = any (c.owned) group by 1
      union all select s.clinician_id, 'session_added', min(s.created_at) from public.clinic_sessions s join pg_temp.fc c on c.id = s.clinician_id group by 1
      union all select c.id, 'paid', min(y.created_at) from pg_temp.fc c join public.billing_subscriptions y on y.clinic_id = any (c.owned) and y.source <> 'manual' and y.status <> 'pending' group by 1
      union all select c.id, 'renewed', min(coalesce(
                   (select min(e.created_at) from public.billing_events e where e.source = y.source and e.external_id = y.external_id and e.kind = 'apply:active' and e.payload ->> 'type' = 'RENEWAL'),
                   case when y.period_end >= y.created_at + z.per * 2 - interval '3 days' then y.created_at + z.per end))
                 from pg_temp.fc c join public.billing_subscriptions y on y.clinic_id = any (c.owned) and y.source <> 'manual' and y.status <> 'pending' join public.billing_plans p on p.id = y.plan_id
                 cross join lateral (select case when p.period = 'yearly' then interval '1 year' else interval '1 month' end as per) z group by 1
      -- 90. günde dönemi süren bir üyeliği var
      union all select z.id, 'kept', z.at + interval '90 days' from (select c.id, c.owned, min(y.created_at) as at from pg_temp.fc c join public.billing_subscriptions y on y.clinic_id = any (c.owned) and y.source <> 'manual' and y.status <> 'pending' group by 1, 2) z
                 where exists (select 1 from public.billing_subscriptions y where y.clinic_id = any (z.owned) and y.source <> 'manual' and y.status <> 'pending' and y.status <> 'refunded' and y.created_at <= z.at + interval '90 days' and y.period_end > z.at + interval '90 days')
      union all select z.id, e.key, min(v.occurred_at) from public.app_events v join pg_temp.fu z on z.uid = v.user_id
                 join (values ('screen.membership', 'membership_seen'), ('membership.choose', 'plan_chosen'), ('membership.checkout', 'checkout_open'), ('membership.checkout_cancel', 'checkout_left'), ('membership.checkout_fail', 'checkout_failed'),
                              ('membership.cancel_open', 'cancel_opened'), ('report.print', 'report_used'), ('report.share', 'report_used')) e(ev, key) on e.ev = v.event
                 where v.app = 'clinic' and (v.props -> 'sample') is distinct from 'true'::jsonb group by 1, 2;
  end if;
  if p_product in ('parent', 'child') then
    insert into pg_temp.fs
      select d.id, 'first_done', min(d.child_done_at) from pg_temp.fd d group by 1
      union all select c.id, 'routine_w4', min(d.day)::timestamp at time zone tz from pg_temp.fc c join pg_temp.fd d on d.id = c.id and d.day between c.d0 + 21 and c.d0 + 27 group by 1
      union all select c.id, 'routine_w8', min(d.day)::timestamp at time zone tz from pg_temp.fc c join pg_temp.fd d on d.id = c.id and d.day between c.d0 + 49 and c.d0 + 55 group by 1;
  end if;
  insert into pg_temp.fs select c.id, 'signup', c.at from pg_temp.fc c;
  delete from pg_temp.fs s where s.at is null or not isfinite(s.at) or s.at > now();
  -- önceki dönem bugün değil, o dönem kendisi bu kadar yeniyken ölçülür: iki dönem de aynı süre izlenmiş olur
  delete from pg_temp.fs s using pg_temp.fc c where c.id = s.id and c.per = 0 and s.at > now() - make_interval(days => p_from - p_prev);
  analyze pg_temp.fc; analyze pg_temp.fs;
end $$;
revoke execute on function public.funnel_stage_load(text, date, date, date) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- Adım satırları. n: bu adıma ya da sonrasına ulaşan · did: adımı yapan · can/from_prev: önceki adıma ulaşıp bu adım için süresi dolanlar
--   ve onların kaçının geçtiği (oran = from_prev / can) · hours: önceki ana adımdan geçiş süresinin ortancası
-- ---------------------------------------------------------------------
create or replace function public.funnel_stage_rows(p_product text, p_len integer)
returns table (per integer, ord integer, key text, n integer, did integer, can integer, from_prev integer, hours numeric, stuck integer)
language plpgsql security definer set search_path = '' as $$
begin
  return query
  with defs as materialized (select * from public.funnel_stage_defs(p_product) d where d.key not like 'store\_%'),
  -- yeni sayımı bekleyen adım, hiç kaydı yoksa zincirde yer almaz (yoksa herkes orada takılmış görünür)
  live as materialized (select d.* from defs d where not d.wait or exists (select 1 from pg_temp.fs s where s.key = d.key)),
  mains as materialized (select l.*, lag(l.ord) over (order by l.ord) as prev_ord, lag(l.key) over (order by l.ord) as prev_key from live l where l.main),
  depth as materialized (select s.id, max(m.ord) as d from pg_temp.fs s join mains m on m.key = s.key group by 1),
  p as materialized (select c.id, c.per, c.at, d.d from pg_temp.fc c join depth d on d.id = c.id),
  g as (   -- kişi × ana adım
    select p.per, p.id, m.ord, m.key, p.d >= m.ord as reached, p.d >= m.prev_ord as had, p.d = m.ord as last, s.at as did_at, z.at as prev_at,
           m.due = 0 or coalesce(q.at, case when m.base is null then p.at end) + make_interval(days => m.due + case when p.per = 0 then p_len else 0 end) <= now() as ripe
      from p cross join mains m left join pg_temp.fs s on s.id = p.id and s.key = m.key left join pg_temp.fs z on z.id = p.id and z.key = m.prev_key left join pg_temp.fs q on q.id = p.id and q.key = m.base)
  select g.per, g.ord, g.key, count(*) filter (where g.reached)::integer, count(g.did_at)::integer, count(*) filter (where g.had and coalesce(g.ripe, true))::integer, count(*) filter (where g.had and coalesce(g.ripe, true) and g.reached)::integer,
         round((percentile_cont(0.5) within group (order by greatest(extract(epoch from g.did_at - g.prev_at), 0) / 3600) filter (where g.did_at is not null and g.prev_at is not null))::numeric, 1),
         count(*) filter (where g.last)::integer
    from g group by 1, 2, 3
  union all
  select c.per, l.ord, l.key, count(s.at)::integer, count(s.at)::integer, count(*)::integer, count(s.at)::integer, null, null
    from live l cross join pg_temp.fc c left join pg_temp.fs s on s.id = c.id and s.key = l.key where not l.main group by 1, 2, 3;
end $$;
revoke execute on function public.funnel_stage_rows(text, integer) from public, anon, authenticated;

create or replace function public.admin_funnel_stages(p_product text, p_from date, p_to date)
returns jsonb language plpgsql security definer set search_path = '' set statement_timeout = '50s' as $$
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
end $$;
revoke execute on function public.admin_funnel_stages(text, date, date) from public, anon;
grant execute on function public.admin_funnel_stages(text, date, date) to authenticated;

-- Bir adımda kalanlar (son ulaştığı ana adım bu olanlar): Moyo ve Moyo Mercek. Çocuk için kişi listesi yoktur.
create or replace function public.admin_funnel_stage_people(p_product text, p_step text, p_from date, p_to date, p_limit integer default 50)
returns jsonb language plpgsql security definer set search_path = '' set statement_timeout = '50s' as $$
declare lim integer := least(greatest(coalesce(p_limit, 50), 1), 500); o integer; res jsonb;
begin
  perform public.admin_require();
  perform public.funnel_stage_check(p_product, p_from, p_to);
  if p_product = 'child' then raise exception 'Çocuk uygulamasında kişi listesi yoktur'; end if;
  select d.ord into o from public.funnel_stage_defs(p_product) d where d.key = p_step and d.main and d.key not like 'store\_%';
  if o is null then raise exception 'Geçersiz adım'; end if;
  perform public.funnel_stage_load(p_product, p_from, p_to, p_from);
  with dp as (select s.id, max(d.ord) as d from pg_temp.fs s join public.funnel_stage_defs(p_product) d on d.key = s.key and d.main group by 1),
  y as materialized (select c.id, c.at, z.at as reached from pg_temp.fc c join dp on dp.id = c.id left join pg_temp.fs z on z.id = c.id and z.key = p_step where c.per = 1 and dp.d = o)
  select coalesce(jsonb_agg(q.j order by q.seen desc nulls last, q.at desc), '[]'::jsonb) into res from (
    select y.at, (t.j ->> 'last_seen')::timestamptz as seen,
           jsonb_build_object('id', y.id, 'id_short', left(y.id::text, 8), 'kind', case when p_product = 'parent' then 'family' else 'user' end, 'joined_at', y.at, 'reached', y.reached,
             'last_event', t.j ->> 'last_event', 'last_screen', t.j ->> 'last_screen', 'last_seen', (t.j ->> 'last_seen')::timestamptz,
             'state', case when p_product = 'parent' then public.family_access_of(y.id) ->> 'state' else public.clinic_billing_state((select c.clinic_id from public.clinicians c where c.id = y.id)) end) as j
      from y cross join lateral (select public.funnel_person_trace(p_product, y.id) as j) t
     order by 2 desc nulls last, 1 desc limit lim) q;
  return res;
end $$;
revoke execute on function public.admin_funnel_stage_people(text, text, date, date, integer) from public, anon;
grant execute on function public.admin_funnel_stage_people(text, text, date, date, integer) to authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

commit;
select 'Tamam: 4 dosyanın hepsi uygulandı' as sonuc;
