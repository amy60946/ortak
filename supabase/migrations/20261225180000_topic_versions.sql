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
