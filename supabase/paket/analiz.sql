-- analiz: 9 dosya, tek işlem. ÜRETİLEN DOSYA, elle değiştirilmez (tools/birlesik_sql.py).
-- Bir yerde hata çıkarsa hiçbiri uygulanmaz. Tekrar çalıştırılabilir.
begin;
set local lock_timeout = '15s';   -- meşgul tabloda uzun beklemez, hata verip geri alır

-- ==== 1/9 20261225090000_analysis.sql ====
-- =====================================================================
-- Analiz ekranı: kimliksiz toplamlar, en alt kırılıma kadar (Oguz, 24 Aralık 2026). sozlesme/admin.md "Analiz".
-- * Yalnız sahip. Yalnız sayı, oran ve ortanca döner; ad, başlık, açıklama, not, mesaj ve medya hiç okunmaz.
-- * 10'dan az farklı aile (Mercek göstergelerinde uzman) içeren hücre gizli; geri hesaplanabilen ikinci hücre de gizli;
--   sayılar 5'e yuvarlanır, tarih haftaya yuvarlanır, en çok üç süzgeç; süzgecin dışında kalan küçük grup da korunur.
-- * Tanışma yanıtları ve uzmana bildirilen davranış olayları (behavior_incidents) hiç okunmaz.
-- * Ebeveynin kendi davranış kaydı (abc_events) yalnız app_config.analysis.behavior = true iken (metin v7 yayımlanınca).
-- * KAPALI gelir: app_config.analysis.on = true olana kadar hiçbir sorgu çalışmaz (panel › Ayarlar › Bölümler).
-- Uygulama: Supabase → SQL Editor → tamamı → Run. Tekrar çalıştırılabilir. Test: supabase/test/test_analysis.sql
-- =====================================================================

-- Test ve ekip hesapları: analiz ve önerilerden çıkar (müşteri listesi ve KPI değişmez)
create table if not exists public.internal_accounts (
  kind text not null check (kind in ('family', 'clinic')),
  id uuid not null,
  added_by uuid,
  created_at timestamptz not null default now(),
  primary key (kind, id)
);
alter table public.internal_accounts enable row level security;
revoke all on public.internal_accounts from anon, authenticated;

create or replace function public.admin_set_internal(p_kind text, p_id uuid, p_on boolean, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']);
begin
  if p_kind not in ('family', 'clinic') or p_id is null or p_on is null then raise exception 'Geçersiz istek'; end if;
  if (p_kind = 'family' and not exists (select 1 from public.families where id = p_id))
     or (p_kind = 'clinic' and not exists (select 1 from public.clinics where id = p_id)) then
    raise exception 'Hesap bulunamadı';
  end if;
  if p_on then
    insert into public.internal_accounts (kind, id, added_by) values (p_kind, p_id, me) on conflict do nothing;
  else
    delete from public.internal_accounts where kind = p_kind and id = p_id;
  end if;
  perform public.admin_log(me, 'internal.set', p_kind, p_id::text, p_reason, null, jsonb_build_object('internal', p_on));
end $$;
revoke execute on function public.admin_set_internal(text, uuid, boolean, text) from public, anon;
grant execute on function public.admin_set_internal(text, uuid, boolean, text) to authenticated;

-- İşaretli hesap ya da üyesi panel yöneticisi olan aile / klinik
create or replace function public.is_internal(p_kind text, p_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.internal_accounts i where i.kind = p_kind and i.id = p_id)
      or (p_kind = 'family' and exists (select 1 from public.profiles p join public.admin_users a on a.user_id = p.id where p.family_id = p_id))
      or (p_kind = 'clinic' and exists (select 1 from public.clinicians c join public.admin_users a on a.user_id = c.id where c.clinic_id = p_id))
$$;
revoke execute on function public.is_internal(text, uuid) from public, anon, authenticated;

create or replace function public.admin_is_internal(p_kind text, p_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require();
  return jsonb_build_object('marked', exists (select 1 from public.internal_accounts where kind = p_kind and id = p_id),
                            'internal', public.is_internal(p_kind, p_id));
end $$;
revoke execute on function public.admin_is_internal(text, uuid) from public, anon;
grant execute on function public.admin_is_internal(text, uuid) to authenticated;

-- Hesap silinince işareti de silinir
create or replace function public.internal_account_drop()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  delete from public.internal_accounts where kind = tg_argv[0] and id = old.id;
  return null;
end $$;
revoke execute on function public.internal_account_drop() from public, anon, authenticated;
drop trigger if exists families_internal_drop on public.families;
create trigger families_internal_drop after delete on public.families for each row execute function public.internal_account_drop('family');
drop trigger if exists clinics_internal_drop on public.clinics;
create trigger clinics_internal_drop after delete on public.clinics for each row execute function public.internal_account_drop('clinic');

insert into public.app_config (key, value) values ('analysis', '{"on": false, "min_cell": 10, "behavior": false, "topics": false, "topics_routine_legal": false}'::jsonb)
  on conflict (key) do update set value = excluded.value || public.app_config.value;   -- yasal yayın SQL'i önce çalıştıysa yazdığı izin korunur

-- Eşik ayardan yükseltilebilir, 10'un altına inemez
create or replace function public.analysis_min_cell()
returns integer language sql stable security definer set search_path = '' as $$
  select greatest(10, coalesce((select (value ->> 'min_cell')::integer from public.app_config where key = 'analysis'), 10))
$$;
revoke execute on function public.analysis_min_cell() from public, anon, authenticated;

create or replace function public.analysis_behavior_on()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select (value ->> 'behavior')::boolean from public.app_config where key = 'analysis'), false)
$$;
revoke execute on function public.analysis_behavior_on() from public, anon, authenticated;

-- Ana anahtar: kapalıyken ekranlar, okuma ve gece motoru çalışmaz
create or replace function public.analysis_on()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select (value -> 'on') = 'true'::jsonb from public.app_config where key = 'analysis'), false)
$$;
revoke execute on function public.analysis_on() from public, anon, authenticated;
create or replace function public.analysis_gate()
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.analysis_on() then
    raise exception 'Analiz kapalı: Ayarlar''dan açılır' using errcode = 'P0001', hint = 'analysis_off';
  end if;
end $$;
revoke execute on function public.analysis_gate() from public, anon, authenticated;

-- on: ekranlar ve gece motoru. behavior: davranış kaydı sayıları; yalnız yeni yasal metin yayındaysa (panel_access.legal_ready)
create or replace function public.admin_analysis_switch(p_key text, p_on boolean, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); v jsonb;
begin
  if p_key is null or p_key not in ('on', 'behavior', 'topics') or p_on is null then raise exception 'Geçersiz istek'; end if;
  if p_key = 'behavior' and p_on and not coalesce((select (value -> 'legal_ready') = 'true'::jsonb from public.app_config where key = 'panel_access'), false) then
    raise exception 'Yeni yasal metinler yayımlanmadan açılamaz' using errcode = 'P0001', hint = 'legal_pending';
  end if;
  if p_key = 'topics' and p_on and not coalesce((select (value -> 'topics_routine_legal') = 'true'::jsonb from public.app_config where key = 'analysis'), false) then
    raise exception 'Konu sınıflamasını anlatan yasal metin yayımlanmadan açılamaz' using errcode = 'P0001', hint = 'legal_pending';
  end if;
  select value into v from public.app_config where key = 'analysis' for update;
  update public.app_config set value = v || jsonb_build_object(p_key, p_on), updated_at = now() where key = 'analysis';
  perform public.admin_log(me, 'analysis.switch', 'config', 'analysis.' || p_key, p_reason, jsonb_build_object('on', v -> p_key), jsonb_build_object('on', p_on));
end $$;
revoke execute on function public.admin_analysis_switch(text, boolean, text) from public, anon;
grant execute on function public.admin_analysis_switch(text, boolean, text) to authenticated;

-- Konu kümeleri: serbest yazılan rutin ve davranış kayıtları aynı konuda toplanır ("diş fırçala", "dişlerini fırçala" → Öz bakım).
-- Sabit sözlük; dış servis ve yapay zekâ yok. Yazı hiçbir yere kopyalanmaz, dışarı yalnız konu adı çıkar.
-- * Rutinde konu, anahtar kapalıyken yalnız seçilen simgeden bulunur (yazı okunmaz). app_config.analysis.topics açılınca ad da sınıflanır.
-- * Davranış kaydında simge yok: topics kapalıyken konu boş kalır.
-- * topics, bunu anlatan yasal metin yayımlanınca (topics_routine_legal = true) açılabilir.
create or replace function public.analysis_topics_on()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select (value -> 'topics') = 'true'::jsonb and (value -> 'topics_routine_legal') = 'true'::jsonb from public.app_config where key = 'analysis'), false)
$$;
revoke execute on function public.analysis_topics_on() from public, anon, authenticated;

-- words: sadeleştirilmiş (küçük harf, Türkçe harfsiz) ad üzerinde kalıp; ilk uyan konu alınır (sıra önemli)
create or replace function public.analysis_topics()
returns table (sort integer, key text, label text, words text, icons text)
language sql immutable set search_path = '' as $$
  values
    (10, 'screen', 'Ekran süresi', '\m(ekran|tablet|televizyon|konsol)|telefonu (birak|kapat)|\moyun(u|dan)? (konsol|suresi)|sure bitince', '📵 📱 🎮 📺'),
    (20, 'care', 'Öz bakım', '\mdis(ler|ini|i|lerini)?\M.*(fircala|ip)|\mdis fir|\meller(ini|i)? yika|\melini yika|yuzunu yika|\mdus\M|\mdus al|\mbanyo (yap|al)|\msac(ini|larini)|deodorant|\mtirnak|tuvalete|krem', '🪥 🦷 🧼 🫧 🧴 💇 🛁 🚿 🩹'),
    (30, 'move', 'Hareket ve spor', 'sinav cek|mekik|\mspor|\mkos(u|uya|mak)?\M|yerinde kos|\mesne|burpee|ziplama|\mip atla|bisiklet|yuzme|havuz|yuruyus|yuruyuse|\mtop yakala|disarida oyna|acik hava|\mfutbol|basketbol|\mdans', '🏃 💪 🏊 🚲 🏋️ 🤸 🏅 🏀 ⚽ ⚾ 🥾 🚶 🙆 🕺 💃'),
    (40, 'homework', 'Ders ve ödev', '\modev|\mders|\msinav|\myazili|carpim|matematik|alfabe|sayilari yaz|harf|calisma sayfa|yeni bir dil|ezberle', '✏️ ➗ ✖️ 🔢 🔤 🔠 ✍️ 📚 📋'),
    (50, 'reading', 'Okuma', '\mkitap|\mkitab|\moku(ma|mak)?\M', '📖 📕'),
    (60, 'school', 'Okul hazırlığı', '\mokul|\mcanta', '🎒 🏫 🍱'),
    (70, 'pet', 'Hayvan ve bitki bakımı', '\mkopeg|\mkopek|\mkedi|evcil|\mmama|cicek|\mbitki', '🐕 🐾 🪴 🐈 🐟'),
    (80, 'tidy', 'Oda ve eşya toplama', '\modan|oyuncak|yatag(ini|i)? (topla|duzelt|yap)|calisma masa|esyalarini|ortalig|dolabini|ayakkabilarini yerine|kiyafetlerini (sepet|yerine|topla)', '🧸 🗂️ 🛏️ 🧹'),
    (90, 'chores', 'Ev işleri', 'bulasik|camasir|\mcop|supur|\msofra|masa(yi|sini)? (kur|sil|topla)|market|temizl|\mtoz|\mcam(lari|i)\M|araba|bahce|garaj|ev is|geri donusum|perde|havlu|posta kutu|tamir|carsaf|tuvalet kagid|mutfak|yemeg?i?n?i? (hazirla|yap)|yardim et', '🍽️ 🧽 🧺 🗑️ 🚗 🌳 🍂 🍁 🧻 🪟 ♻️ 🍴 🙌 🔨 🏠 🧰 🛍️ 🛒 🧃 🪶 📬 🌱 👕 🍲 🥘 🙋 🔧'),
    (100, 'dressing', 'Sabah hazırlığı ve giyinme', 'giyin|ayakkabi|kiyafet|kravat|\malarm|\muyan|\msabah|hazir ol|pijama', '👟 ⏰ 👔 ☀️ ☑️ 👚 🌅 🚪 🩳'),
    (110, 'food', 'Yemek ve su', 'yemeg|yemek|kahvalti|\msu ic|bardak su|sebze|meyve|atistir|vitamin|\milac|\mogun|sandvic|tabag', '🥪 🥣 🍎 💧 🥕 🥗 🥦 💊 😋 🍳 🥄 👩‍🍳'),
    (120, 'sleep', 'Uyku ve yatma', '\myatma|\muyku|\muyu|yatag|\myat\M|butun gece', '🌙 🛌 😴 🦉'),
    (130, 'calm', 'Duygular ve sakinleşme', 'nefes|meditasyon|sakin|duygu|\mhisse|minnet|gunluk|gunlug|endise|olumlu|uzul|kork|mutlu|guzel sey', '🌬️ 🧘 😊 🌈 📓 📔 ✨ ⏸️ 💭 🫂 🦁 🙏'),
    (140, 'plan', 'Planlama ve para', '\mplan|\mhedef|\mliste|kumbara|harclig|biriktir|takvim', '🎯 📅 🗓️ 🐷 💰 💼 ✅ 📆'),
    (150, 'social', 'Aile ve arkadaşlık', 'arkadas|kardes|\manne|\mbaba|\maile|tesekkur|\mlutfen|nazik|iltifat|selam|paylas|buyuk(ler|un)|\mozur|\miyilik|gulumse', '💌 🤗 🤝 👫 💬 🌼 👂 💖 📞 ✉️ 💐 💝 🌸 👋 😄 🤲 💛 🎈 🕊️ 👶 🎁 🧒 ✋ 🤫 ⏳ 🔉'),
    (160, 'create', 'Yaratıcılık ve oyun', 'resim|resm|\mciz|\mboya|muzik|enstruman|piyano|gitar|yapboz|satranc|\moyun|\moyna|\mfilm|\mkart|\mhikaye|lego', '🎨 🖍️ 🧩 ♟️ 🎲 🎹 🎸 🎶 🖼️ 🃏 🍿 🎬 ✈️ 👾 📜 ✒️')
$$;
revoke execute on function public.analysis_topics() from public, anon, authenticated;

create or replace function public.analysis_plain(p_text text)
returns text language sql immutable set search_path = '' as $$
  select lower(translate(coalesce(p_text, ''), 'İIıŞşĞğÜüÖöÇçÂâÎîÛû', 'iiissgguuooccaaiiuu'))
$$;
revoke execute on function public.analysis_plain(text) from public, anon, authenticated;

create or replace function public.analysis_topic(p_text text, p_icon text)
returns text language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select t.key from public.analysis_topics() t, (select public.analysis_plain(p_text) as x) q where q.x <> '' and q.x ~ t.words order by t.sort limit 1),
    (select t.key from public.analysis_topics() t where replace(p_icon, U&'\FE0F', '') = any (string_to_array(replace(t.icons, U&'\FE0F', ''), ' ')) order by t.sort limit 1),
    'other')
$$;
revoke execute on function public.analysis_topic(text, text) from public, anon, authenticated;

-- Göstergeler ve izinli kırılımlar (panel ve sunucu aynı listeyi kullanır)
create or replace function public.analysis_metrics()
returns table (metric text, label text, unit text, agg text, who text, dims text[])
language sql immutable set search_path = '' as $$
  values
    ('routine_rate', 'Rutin tamamlama oranı', 'pct', 'ratio', 'family',
      array['week','month','weekday','part','age_band','topic','skill','difficulty','kids','tenure','linked','plan']),
    ('routine_done', '"Yaptım" sayısı', 'count', 'sum', 'family',
      array['week','month','weekday','hour','part','age_band','topic','skill','difficulty','kids','tenure','linked','plan']),
    ('declined_rate', '"Yapamam" oranı', 'pct', 'ratio', 'family',
      array['week','month','weekday','part','age_band','topic','skill','difficulty','kids','tenure','linked']),
    ('declined_reasons', '"Yapamam" nedenleri', 'count', 'sum', 'family',
      array['kind','week','month','weekday','part','age_band','topic','skill','difficulty','kids','tenure']),
    ('approval_hours', 'Onay süresi (ortanca)', 'hours', 'median', 'family',
      array['week','month','weekday','hour','part','topic','skill','kids','tenure']),
    ('approval_late', 'Bir günden geç onay oranı', 'pct', 'ratio', 'family',
      array['week','month','weekday','hour','part','topic','skill','kids','tenure']),
    ('reward_requests', 'Ödül istekleri', 'count', 'sum', 'family',
      array['week','month','weekday','kind','age_band','kids','tenure']),
    ('coin_flow', 'İnci hareketi', 'count', 'sum', 'family',
      array['kind','week','month','age_band','kids','tenure','plan']),
    ('new_families', 'Yeni aile', 'people', 'people', 'family',
      array['week','month','weekday','kids','linked','plan']),
    ('activation', 'İlk 7 günde kurulum', 'pct', 'ratio', 'family',
      array['kind','week','month','kids']),
    ('retention', 'Kalıcılık (geri dönen aile)', 'pct', 'ratio', 'family',
      array['kind','month','week','kids','linked','plan']),
    ('premium_rate', 'Satın alan aile oranı', 'pct', 'ratio', 'family',
      array['month','week','kids','linked']),
    ('active_families', 'Etkin aile', 'people', 'people', 'family',
      array['week','month','weekday','app','platform','version','kids','tenure','linked','plan']),
    ('feature_use', 'Moyo özellik kullanımı', 'people', 'people', 'family',
      array['kind','week','month','platform','version','kids','tenure','plan']),
    ('nudge_open', 'Hatırlatmaya dokunma oranı', 'pct', 'ratio', 'family',
      array['kind','week','month','weekday','kids','tenure']),
    ('suggestion_accept', 'Uzman önerisinin kabul oranı', 'pct', 'ratio', 'family',
      array['week','month','skill','difficulty','age_band','kids','tenure']),
    ('clinic_active', 'Etkin uzman', 'people', 'people', 'clinician',
      array['week','month','weekday','platform','version','tenure']),
    ('clinic_feature_use', 'Moyo Mercek özellik kullanımı', 'people', 'people', 'clinician',
      array['kind','week','month','platform','version','tenure']),
    ('behavior_count', 'Ebeveynin davranış kaydı sayısı', 'count', 'sum', 'family',
      array['week','month','weekday','hour','part','kind','topic','age_band','kids','tenure'])
$$;
revoke execute on function public.analysis_metrics() from public, anon, authenticated;

create or replace function public.admin_analysis_catalog()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  return jsonb_build_object('on', public.analysis_on(), 'min_cell', public.analysis_min_cell(),
    'topics', (select jsonb_object_agg(t.key, t.label) from public.analysis_topics() t), 'topics_on', public.analysis_topics_on(),
    'topics_routine_legal', coalesce((select (c.value -> 'topics_routine_legal') = 'true'::jsonb from public.app_config c where c.key = 'analysis'), false),
    'nudges', (select jsonb_object_agg(r.key, r.label) from public.nudge_rules r where r.product = 'parent'), 'metrics', (
    select jsonb_agg(jsonb_build_object('metric', m.metric, 'label', m.label, 'unit', m.unit, 'who', m.who, 'dims', m.dims,
                                        'locked', m.metric = 'behavior_count' and not public.analysis_behavior_on()))
      from public.analysis_metrics() m));
end $$;
revoke execute on function public.admin_analysis_catalog() from public, anon;
grant execute on function public.admin_analysis_catalog() to authenticated;

-- Göstergenin ham satırları (istemciye kapalı). who = aile ya da uzman kimliği; yalnız eşik sayımı için.
create or replace function public.analysis_facts(p_metric text, p_from date, p_to date)
returns table (who uuid, child uuid, day date, hr integer, num numeric, den numeric,
               skill text, difficulty text, part text, kind text, app text, platform text, version text, topic text)
language plpgsql stable security definer set search_path = '' as $$
declare tz constant text := 'Europe/Istanbul';
begin
  if p_metric = 'routine_rate' then   -- bugün sayılmaz: gün bitmeden oran düşük görünür
    return query
      with tk as materialized (select x.id, public.analysis_topic(case when o.ok then x.title end, x.emoji) as topic from public.tasks x cross join (select public.analysis_topics_on() as ok) o)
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
      with tk as materialized (select x.id, public.analysis_topic(case when o.ok then x.title end, x.emoji) as topic from public.tasks x cross join (select public.analysis_topics_on() as ok) o)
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

create or replace function public.analysis_hour(p_hr integer)
returns text language sql immutable set search_path = '' as $$
  select case when p_hr is null then null when p_hr < 6 then '00-06' when p_hr < 9 then '06-09' when p_hr < 12 then '09-12'
              when p_hr < 15 then '12-15' when p_hr < 18 then '15-18' when p_hr < 21 then '18-21' else '21-24' end
$$;
revoke execute on function public.analysis_hour(integer) from public, anon, authenticated;

-- Ham satır + bütün kırılımlar (istemciye kapalı). Ekip ve deneme hesapları burada düşer. Aile bilgisi bir kez hesaplanır, satıra eklenir.
create or replace function public.analysis_wide(p_metric text, p_from date, p_to date)
returns table (who uuid, child uuid, day date, num numeric, den numeric, week text, month text, weekday text, hour text, part text, skill text,
               difficulty text, kind text, app text, platform text, version text, age_band text, kids text, tenure text, linked text, plan text, topic text)
language plpgsql stable security definer set search_path = '' as $$
declare
  tz constant text := 'Europe/Istanbul';
  w text := (select x.who from public.analysis_metrics() x where x.metric = p_metric);
  need_plan boolean := (select 'plan' = any (x.dims) from public.analysis_metrics() x where x.metric = p_metric);
begin
  if w = 'family' then
    return query
      with skip as materialized (
        select i.id from public.internal_accounts i where i.kind = 'family'
        union select p.family_id from public.profiles p join public.admin_users a on a.user_id = p.id where p.family_id is not null
      ), fam as materialized (
        select f.id, (f.created_at at time zone tz)::date as since, case when k.n >= 3 then '3+' else coalesce(k.n, 0)::text end as kids, l.spans,
               case when need_plan then public.family_access_of(f.id) ->> 'state' end as plan
          from public.families f
          left join (select c.family_id, count(*) as n from public.children c group by 1) k on k.family_id = f.id
          left join (select x.family_id, range_agg(daterange((x.consent_at at time zone tz)::date, (x.revoked_at at time zone tz)::date)) as spans
                       from public.clinic_links x where x.consent_at is not null and (x.revoked_at is null or x.revoked_at >= x.consent_at) group by 1) l on l.family_id = f.id
         where f.id not in (select s.id from skip s)
      ), kid as materialized (select c.id, coalesce(c.age_band, case when c.birthday is not null then public.suggest_age_band(c.birthday) end) as band from public.children c)
      select r.who, r.child, r.day, r.num, r.den, (r.day - (extract(isodow from r.day)::integer - 1))::text, to_char(r.day, 'YYYY-MM'), extract(isodow from r.day)::text,
             public.analysis_hour(r.hr), r.part, r.skill, r.difficulty, r.kind, r.app, r.platform, r.version, kid.band, fam.kids,
             case when r.day - fam.since < 7 then '1' when r.day - fam.since < 28 then '2' when r.day - fam.since < 91 then '3' else '4' end,
             case when coalesce(fam.spans @> r.day, false) then 'yes' else 'no' end, fam.plan, r.topic
        from public.analysis_facts(p_metric, p_from, p_to) r join fam on fam.id = r.who left join kid on kid.id = r.child;
  else
    return query
      with ok as materialized (
        select c.id, (c.created_at at time zone tz)::date as since from public.clinicians c where not public.is_internal('clinic', c.clinic_id))
      select r.who, r.child, r.day, r.num, r.den, (r.day - (extract(isodow from r.day)::integer - 1))::text, to_char(r.day, 'YYYY-MM'), extract(isodow from r.day)::text,
             public.analysis_hour(r.hr), r.part, r.skill, r.difficulty, r.kind, r.app, r.platform, r.version, null::text, null::text,
             case when r.day - ok.since < 7 then '1' when r.day - ok.since < 28 then '2' when r.day - ok.since < 91 then '3' else '4' end, null::text, null::text, null::text
        from public.analysis_facts(p_metric, p_from, p_to) r join ok on ok.id = r.who;
  end if;
end $$;
revoke execute on function public.analysis_wide(text, date, date) from public, anon, authenticated;

-- Sorgu. Dönüş: {metric, label, unit, who, by, split, from, to, min_cell, blocked, total {value, people, hidden}, rows [{b, s, value, people, hidden}]}
-- people 5'e aşağı yuvarlanır. blocked = süzgeç küçük bir grubu ele verir ya da toplamda yeterli aile yok (rows boş).
create or replace function public.admin_analysis(p_metric text, p_by text, p_split text default null,
                                                 p_filters jsonb default '{}'::jsonb, p_from date default null, p_to date default null)
returns jsonb language plpgsql security definer set search_path = '' set statement_timeout = '50s' as $$   -- varsayılan 8 sn büyük tabloda yetmez
declare
  m record;
  f jsonb := coalesce(p_filters, '{}'::jsonb);
  k integer := public.analysis_min_cell();
  today date := (now() at time zone 'Europe/Istanbul')::date;
  d0 date; d1 date; key text; keys text[]; n integer; i integer; tot numeric; res jsonb; blocked boolean := false;
begin
  perform public.admin_require(array['owner']);
  perform public.analysis_gate();
  select * into m from public.analysis_metrics() x where x.metric = p_metric;
  if not found then raise exception 'Gösterge bulunamadı'; end if;
  if p_metric = 'behavior_count' and not public.analysis_behavior_on() then
    raise exception 'Bu gösterge yeni yasal metin yayımlanınca açılır' using errcode = 'P0001', hint = 'legal_pending';
  end if;
  if p_by is null or not p_by = any (m.dims) or (p_split is not null and (p_split = p_by or not p_split = any (m.dims))) then
    raise exception 'Bu kırılım bu göstergede yok';
  end if;
  if jsonb_typeof(f) <> 'object' then raise exception 'Süzgeç geçersiz'; end if;
  select count(*) into n from jsonb_object_keys(f);
  if n > 3 then raise exception 'En çok üç süzgeç seçilebilir'; end if;
  for key in select jsonb_object_keys(f) loop
    if not key = any (m.dims) or jsonb_typeof(f -> key) <> 'string' then raise exception 'Süzgeç geçersiz'; end if;
  end loop;
  -- tam haftalar (pazartesi–pazar); en az bir, en çok 53 hafta
  d1 := least(coalesce(p_to, today), today);
  d0 := coalesce(p_from, d1 - 83);
  if d0 > d1 then raise exception 'Başlangıç bitişten sonra olamaz'; end if;
  d0 := d0 - (extract(isodow from d0)::integer - 1);
  d1 := least(d1 + (7 - extract(isodow from d1)::integer), today);
  if d1 - d0 > 371 then raise exception 'Aralık en çok bir yıl olabilir'; end if;

  -- en çok üç süzgeç f1..f3 sütununda; kırılım adları yukarıda izinli listeyle doğrulandı
  select array_agg(x.dim order by x.dim) into keys from jsonb_object_keys(f) x(dim);
  drop table if exists pg_temp.analysis_rows;
  create temp table analysis_rows (who uuid, num numeric, den numeric, b text, s text, f1 text, f2 text, f3 text) on commit drop;
  execute format('insert into pg_temp.analysis_rows select r.who, %s, %s, coalesce(r.%I, ''-''), %s, %s, %s, %s from public.analysis_wide($1, $2, $3) r %s',
      case when m.agg = 'median' then 'r.num' else 'sum(r.num)' end, case when m.agg = 'median' then 'r.den' else 'sum(r.den)' end, p_by,
      case when p_split is null then '''''::text' else format('coalesce(r.%I, ''-'')', p_split) end,
      case when keys[1] is null then 'null::text' else format('coalesce(r.%I, '''')', keys[1]) end,
      case when keys[2] is null then 'null::text' else format('coalesce(r.%I, '''')', keys[2]) end,
      case when keys[3] is null then 'null::text' else format('coalesce(r.%I, '''')', keys[3]) end,
      case when m.agg = 'median' then '' else 'group by 1, 4, 5, 6, 7, 8' end) using p_metric, d0, d1;

  -- süzgecin dışında kalan 1..k-1 aile varsa sonuç o küçük grubu ele verir
  for i in 1..coalesce(array_length(keys, 1), 0) loop
    select count(distinct r.who) into n from pg_temp.analysis_rows r
     where (keys[1] is null or (r.f1 = f ->> keys[1]) = (i <> 1)) and (keys[2] is null or (r.f2 = f ->> keys[2]) = (i <> 2))
       and (keys[3] is null or (r.f3 = f ->> keys[3]) = (i <> 3));
    if n between 1 and k - 1 then blocked := true; end if;
  end loop;
  delete from pg_temp.analysis_rows r where r.f1 <> f ->> keys[1] or r.f2 <> f ->> keys[2] or r.f3 <> f ->> keys[3];
  select count(distinct r.who) into n from pg_temp.analysis_rows r;
  if n < k then blocked := true; end if;

  drop table if exists pg_temp.analysis_cells;
  create temp table analysis_cells on commit drop as
    select r.b, r.s,
           count(distinct r.who)::integer as people,
           case m.agg when 'ratio' then round(100 * sum(r.num) / nullif(sum(r.den), 0))
                      when 'sum' then round(sum(r.num) / 5) * 5
                      when 'median' then round((percentile_cont(0.5) within group (order by r.num))::numeric, 1)
                      else floor(count(distinct r.who) / 5.0) * 5 end as value,
           count(distinct r.who) < k as hidden
      from pg_temp.analysis_rows r where not blocked group by 1, 2;
  -- ikincil gizleme: satır ya da sütun toplamından bulunabilen tek (ya da birlikte küçük) gizli hücre varsa en küçük görünen de gizlenir
  drop table if exists pg_temp.analysis_who;
  create temp table analysis_who on commit drop as select distinct r.b, r.s, r.who from pg_temp.analysis_rows r where not blocked;
  for i in 1..50 loop
    with hw as materialized (select w.b, w.s, w.who from pg_temp.analysis_cells c join pg_temp.analysis_who w on w.b is not distinct from c.b and w.s is not distinct from c.s where c.hidden),
    g as (   -- hp: gizli kutulardaki ayrı aile sayısı (aynı aile iki kutuda olabilir)
      select 'b' as axis, c.b as v, count(*) filter (where c.hidden) as h, (select count(distinct hw.who) from hw where hw.b = c.b) as hp,
             count(*) filter (where not c.hidden) as vis from pg_temp.analysis_cells c where p_split is not null group by c.b
      union all
      select 's', c.s, count(*) filter (where c.hidden), (select count(distinct hw.who) from hw where hw.s = c.s),
             count(*) filter (where not c.hidden) from pg_temp.analysis_cells c group by c.s
    ), pick as (
      select x.b, x.s from g join lateral (
        select c.b, c.s from pg_temp.analysis_cells c
         where not c.hidden and case g.axis when 'b' then c.b = g.v else c.s = g.v end
         order by c.people, c.b, c.s limit 1) x on true
       where g.vis > 0 and g.h > 0 and (g.h = 1 or g.hp < k)
    )
    update pg_temp.analysis_cells c set hidden = true from pick p where c.b = p.b and c.s = p.s;
    exit when not found;
  end loop;

  select case m.agg when 'ratio' then round(100 * sum(r.num) / nullif(sum(r.den), 0))
                    when 'sum' then round(sum(r.num) / 5) * 5
                    when 'median' then round((percentile_cont(0.5) within group (order by r.num))::numeric, 1)
                    else floor(count(distinct r.who) / 5.0) * 5 end into tot
    from pg_temp.analysis_rows r;
  res := jsonb_build_object('metric', m.metric, 'label', m.label, 'unit', m.unit, 'who', m.who, 'by', p_by, 'split', p_split,
    'from', d0, 'to', d1, 'min_cell', k, 'blocked', blocked,
    'total', jsonb_build_object('value', case when blocked then null else tot end,
                                'people', case when n >= k then n / 5 * 5 end, 'hidden', blocked),
    'rows', coalesce((select jsonb_agg(jsonb_build_object('b', c.b, 's', nullif(c.s, ''), 'hidden', c.hidden,
                               'value', case when not c.hidden then c.value end, 'people', case when not c.hidden then c.people / 5 * 5 end)
                             order by c.b, c.s) from pg_temp.analysis_cells c), '[]'::jsonb));
  drop table pg_temp.analysis_rows;
  drop table pg_temp.analysis_cells;
  return res;
end $$;
revoke execute on function public.admin_analysis(text, text, text, jsonb, date, date) from public, anon;
grant execute on function public.admin_analysis(text, text, text, jsonb, date, date) to authenticated;

select public.finite_time_guard_attach();

-- ==== 2/9 20261225100000_insights.sql ====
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

-- ==== 3/9 20261225105000_analysis_engine.sql ====
-- =====================================================================
-- Okuma motoru (Oguz, 25 Aralık 2026). sozlesme/admin.md "Okuma motoru".
-- Sayıyı anlama, anlamı adıma, adımı ölçülen sonuca çevirir:
--   1) değişim gerçek mi (aile bazında sınama), 2) nereden geliyor (kırılım payı), 3) hangi grup geride (en açıklayıcı grup),
--   4) hafta olağan mı (önceki 8 haftadan beklenen aralık), 5) uygulanan iş işe yaradı mı (önce/sonra, ötekilerle karşılaştırarak).
-- * Yalnız toplam, oran ve grup adı; aile, çocuk ya da uzman kimliği hiçbir sonuçta ve kalıcı tabloda yok. En az 10 aile kuralı burada da geçerli.
-- * Dış servis ve yapay zekâ servisi yok; bütün hesap veritabanında, aynı veri aynı sonucu verir.
-- * Yanlış alarm: her aile tek gözlem sayılır (aynı ailenin yüzlerce adımı kanıtı şişirmez); çok sayıda karşılaştırma Benjamini-Hochberg ile düzeltilir.
-- Önce 20261225090000_analysis.sql ve 20261225100000_insights.sql. Tekrar çalıştırılabilir. Test: supabase/test/test_analysis_engine.sql
-- =====================================================================

-- ---------------------------------------------------------------- 1. Takvim: okul, bayram ve ekip notları
create table if not exists public.analysis_calendar (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('school', 'holiday', 'note')),
  label text not null check (char_length(label) between 2 and 80),
  day_from date not null,
  day_to date not null,
  created_by uuid,
  created_at timestamptz not null default now(),
  check (day_to >= day_from and day_to - day_from <= 120),
  unique (label, day_from)
);
alter table public.analysis_calendar enable row level security;
revoke all on public.analysis_calendar from anon, authenticated;
-- MEB 2026-2027 çalışma takvimi (genelge 13 Haziran 2026) ve 2027 dini bayramları
insert into public.analysis_calendar (kind, label, day_from, day_to) values
  ('school', 'Okulların açıldığı hafta', '2026-09-14', '2026-09-20'),
  ('school', 'Birinci dönem ara tatili', '2026-11-16', '2026-11-20'),
  ('school', 'Yarıyıl tatili', '2027-01-25', '2027-02-05'),
  ('school', 'İkinci dönem ara tatili', '2027-03-08', '2027-03-12'),
  ('holiday', 'Ramazan Bayramı', '2027-03-08', '2027-03-11'),
  ('holiday', 'Kurban Bayramı', '2027-05-15', '2027-05-19'),
  ('school', 'Yaz tatilinin başı', '2027-06-26', '2027-07-25')
on conflict (label, day_from) do nothing;

create or replace function public.admin_calendar()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'kind', c.kind, 'label', c.label, 'from', c.day_from, 'to', c.day_to) order by c.day_from desc)
                     from public.analysis_calendar c), '[]'::jsonb);
end $$;
revoke execute on function public.admin_calendar() from public, anon;
grant execute on function public.admin_calendar() to authenticated;

create or replace function public.admin_calendar_add(p_label text, p_from date, p_to date, p_reason text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); r bigint;
begin
  if p_from is null or char_length(trim(coalesce(p_label, ''))) not between 2 and 80 then raise exception 'Ad (2-80 harf) ve başlangıç günü gerekli'; end if;
  if coalesce(p_to, p_from) < p_from or coalesce(p_to, p_from) - p_from > 120 then raise exception 'Bitiş, başlangıçtan sonra ve en çok 120 gün olabilir'; end if;
  insert into public.analysis_calendar (kind, label, day_from, day_to, created_by) values ('note', trim(p_label), p_from, coalesce(p_to, p_from), me) returning id into r;
  perform public.admin_log(me, 'calendar.add', 'system', 'calendar:' || r, p_reason, null, jsonb_build_object('label', trim(p_label), 'from', p_from, 'to', coalesce(p_to, p_from)));
  return r;
exception when unique_violation then raise exception 'Bu not zaten var';
end $$;
revoke execute on function public.admin_calendar_add(text, date, date, text) from public, anon;
grant execute on function public.admin_calendar_add(text, date, date, text) to authenticated;

create or replace function public.admin_calendar_remove(p_id bigint, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); old public.analysis_calendar%rowtype;
begin
  delete from public.analysis_calendar where id = p_id returning * into old;
  if old.id is null then raise exception 'Kayıt bulunamadı'; end if;
  perform public.admin_log(me, 'calendar.remove', 'system', 'calendar:' || p_id, p_reason, jsonb_build_object('label', old.label, 'from', old.day_from, 'to', old.day_to), null);
end $$;
revoke execute on function public.admin_calendar_remove(bigint, text) from public, anon;
grant execute on function public.admin_calendar_remove(bigint, text) to authenticated;

-- ---------------------------------------------------------------- 2. Hesap yardımcıları
-- İki yönlü olasılık (Abramowitz-Stegun 26.2.17); erf() eski sürümlerde yok
create or replace function public.stat_p(p_z numeric)
returns numeric language sql immutable set search_path = '' as $$
  select case when p_z is null then 1 else least(1, greatest(0, (2 * exp(-x * x / 2) / sqrt(2 * pi())
           * (0.319381530 * t - 0.356563782 * t ^ 2 + 1.781477937 * t ^ 3 - 1.821255978 * t ^ 4 + 1.330274429 * t ^ 5))::numeric)) end
    from (select y.x, 1 / (1 + 0.2316419 * y.x) as t from (select least(abs(coalesce(p_z, 0)), 30)::double precision as x) y) q
$$;
revoke execute on function public.stat_p(numeric) from public, anon, authenticated;

-- Motorun okuduğu göstergeler. better: hangi yön iyi · gap: grubun geride sayılacağı en az fark (puan) · change: anlamlı değişim (oranda puan, sayıda yüzde)
-- dims: değişimin kaynağı aranan kırılımlar. Kişi ve toplam göstergelerinde kullanım süresi (tenure) yok: hesap eskidikçe grup değiştirir, kaynak gibi görünür.
-- lag: gün = kayıt günü olan göstergede dolması gereken süre · trend: gece değişim aranır · scan: gece geride kalan grup aranır
create or replace function public.analysis_goals()
returns table (metric text, name text, better text, gap numeric, change numeric, lag integer, only_kind text, trend boolean, scan boolean, dims text[], pairs text[])
language sql immutable set search_path = '' as $$
  values
    ('routine_rate', 'Rutin tamamlama', 'up', 10, 5, 0, null, true, true, array['topic','part','skill','difficulty','weekday','age_band','kids','tenure'],
       array['topic|age_band','topic|part','part|age_band','part|skill','skill|age_band','difficulty|age_band','part|weekday']),
    ('declined_rate', '"Yapamam" oranı', 'down', 8, 5, 0, null, true, true, array['topic','part','skill','difficulty','age_band','kids','tenure'], array['topic|age_band','skill|age_band']),
    ('approval_late', 'Geç onay oranı', 'down', 15, 8, 0, null, true, true, array['part','weekday','hour','kids','tenure'], array[]::text[]),
    ('nudge_open', 'Hatırlatmaya dokunma', 'up', 10, 8, 0, null, true, true, array['kind','weekday','tenure'], array[]::text[]),
    ('suggestion_accept', 'Uzman önerisi kabulü', 'up', 15, 10, 0, null, true, true, array['skill','difficulty','age_band'], array[]::text[]),
    ('activation', 'İlk hafta kurulumu', 'up', 15, 8, 8, null, true, false, array['kind','kids'], array[]::text[]),
    ('retention', '4. hafta kalıcılığı', 'up', 15, 8, 28, 'w04', true, false, array['kids','linked'], array[]::text[]),
    ('premium_rate', 'Satın alan aile oranı', 'up', 10, 3, 14, null, true, false, array['kids','linked'], array[]::text[]),
    ('active_families', 'Etkin aile', 'up', null, 10, 0, null, true, false, array['app','platform','version','kids'], array[]::text[]),
    ('new_families', 'Yeni aile', 'up', null, 20, 0, null, true, false, array[]::text[], array[]::text[]),
    ('clinic_active', 'Etkin uzman', 'up', null, 10, 0, null, true, false, array['platform','version'], array[]::text[]),
    ('routine_done', '"Yaptım" sayısı', 'up', null, 10, 0, null, false, false, array['topic','part','skill','age_band','difficulty'], array[]::text[]),
    ('reward_requests', 'Ödül istekleri', 'up', null, 15, 0, null, false, false, array['age_band','kids'], array[]::text[]),
    ('declined_reasons', '"Yapamam" cevapları', 'down', null, 15, 0, null, false, false, array['kind','topic','part','skill','difficulty','age_band'], array[]::text[]),
    ('coin_flow', 'İnci hareketi', 'up', null, 15, 0, null, false, false, array['kind','age_band'], array[]::text[]),
    ('feature_use', 'Özellik kullanan aile', 'up', null, 10, 0, null, false, false, array['kind','platform','version'], array[]::text[]),
    ('clinic_feature_use', 'Özellik kullanan uzman', 'up', null, 10, 0, null, false, false, array['kind','platform','version'], array[]::text[]),
    ('behavior_count', 'Davranış kaydı sayısı', 'none', null, 15, 0, null, false, false, array['part','age_band','kids'], array[]::text[])
$$;
revoke execute on function public.analysis_goals() from public, anon, authenticated;

-- Grup adı, cümle içinde (panelde de aynı değerler: admin-panel src/lib/analysis.ts)
create or replace function public.insight_group(p_dim text, p_val text)
returns text language sql stable security definer set search_path = '' as $$
  select coalesce(case
    when p_dim is null then ''
    when p_dim = 'part' then public.insight_name(p_val) || ' rutinleri'
    when p_dim = 'topic' then coalesce('"' || (select t.label from public.analysis_topics() t where t.key = p_val) || '" konusu', 'konusu bulunamayan kayıtlar')
    when p_dim = 'skill' then public.insight_name(p_val) || ' adımları'
    when p_dim = 'difficulty' then case p_val when 'easy' then 'kolay adımlar' when 'medium' then 'orta zorlukta adımlar' when 'hard' then 'zor adımlar' end
    when p_dim = 'weekday' then (array['pazartesi günleri','salı günleri','çarşamba günleri','perşembe günleri','cuma günleri','cumartesi günleri','pazar günleri'])[p_val::integer]
    when p_dim = 'hour' then p_val || ' saatleri'
    when p_dim = 'age_band' then case p_val when 'K' then '5 yaş ve altı' when 'A' then '6-8 yaş' when 'B' then '9-12 yaş' when 'C' then '13 yaş ve üstü' end
    when p_dim = 'kids' then case p_val when '1' then 'tek çocuklu aileler' when '2' then 'iki çocuklu aileler' when '3+' then 'üç ve daha çok çocuklu aileler' else 'çocuk eklememiş aileler' end
    when p_dim = 'tenure' then case p_val when '1' then 'ilk haftasındaki hesaplar' when '2' then '2-4. haftasındaki hesaplar' when '3' then '2-3. ayındaki hesaplar' else '3 aydan eski hesaplar' end
    when p_dim = 'linked' then case p_val when 'yes' then 'uzmanı olan aileler' else 'uzmanı olmayan aileler' end
    when p_dim = 'platform' then case p_val when 'ios' then 'iPhone ve iPad' when 'android' then 'Android' when 'web' then 'web' end
    when p_dim = 'version' then p_val || ' sürümü'
    when p_dim = 'app' then public.insight_name(p_val)
    when p_dim = 'kind' then coalesce((select r.label from public.nudge_rules r where r.key = p_val) || ' hatırlatması',
      case p_val when '1_child' then 'çocuk ekleme' when '2_routine' then 'ilk rutini kurma' when '3_game' then 'oyunu bağlama' when '4_done' then 'ilk "Yaptım"' when '5_approve' then 'ilk onay'
                 when 'task' then 'kazanılan İnci' when 'spend' then 'harcanan İnci' when 'adjust' then 'elle düzeltilen İnci' when 'task_undo' then 'geri alınan İnci' when 'welcome' then 'hoş geldin İncisi' end, public.insight_name(p_val)) end, 'bilinmeyen')
$$;
revoke execute on function public.insight_group(text, text) from public, anon, authenticated;

-- Bir göstergenin aile bazında toplanmış satırları, geçici tabloda. per: 1 = son dönem, 0 = önceki dönem, -1 = daha eski (yalnız hafta aralığı için)
create or replace function public.analysis_load(p_metric text, p_from date, p_to date, p_prev date, p_cut date)
returns void language plpgsql security definer set search_path = '' as $$
declare g record;
begin
  select * into g from public.analysis_goals() x where x.metric = p_metric;
  drop table if exists pg_temp.ax;
  create temp table ax on commit drop as
    select r.who, case when r.day >= p_cut then 1 when r.day >= p_prev then 0 else -1 end as per, r.week::date as wk, r.weekday, r.hour, r.part, r.skill, r.difficulty, r.kind,
           r.app, r.platform, r.version, r.age_band, r.kids, r.tenure, r.linked, r.plan, r.topic, sum(r.num) as n, sum(r.den) as d, false as gone
      from public.analysis_wide(p_metric, p_from, p_to) r where g.only_kind is null or r.kind = g.only_kind
     group by 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18;
  analyze pg_temp.ax;
end $$;
revoke execute on function public.analysis_load(text, date, date, date, date) from public, anon, authenticated;

-- Son dönem / önceki dönem. Oranda her ailenin iki dönemdeki sapması birlikte alınır (aynı aile iki dönemde de vardır, bağımsız sayılmaz).
create or replace function public.analysis_change(p_agg text)
returns table (v0 numeric, v1 numeric, diff numeric, se numeric, z numeric, people0 integer, people1 integer)
language plpgsql security definer set search_path = '' as $$
begin
  if p_agg = 'ratio' then
    return query
      with f as (select a.who, coalesce(sum(a.n) filter (where a.per = 0), 0) as n0, coalesce(sum(a.d) filter (where a.per = 0), 0) as d0,
                        coalesce(sum(a.n) filter (where a.per = 1), 0) as n1, coalesce(sum(a.d) filter (where a.per = 1), 0) as d1 from pg_temp.ax a where a.per >= 0 group by a.who),
      t as (select sum(n0) / nullif(sum(d0), 0) as r0, sum(n1) / nullif(sum(d1), 0) as r1, sum(d0) as s0, sum(d1) as s1,
                   count(*) filter (where d0 > 0) as p0, count(*) filter (where d1 > 0) as p1, count(*) as m from f)
      select 100 * t.r0, 100 * t.r1, 100 * (t.r1 - t.r0), q.se, 100 * (t.r1 - t.r0) / nullif(q.se, 0), t.p0::integer, t.p1::integer
        from t cross join lateral (select 100 * sqrt(sum(((f.n1 - t.r1 * f.d1) / nullif(t.s1, 0) - (f.n0 - t.r0 * f.d0) / nullif(t.s0, 0)) ^ 2) * t.m / greatest(t.m - 1, 1)) as se from f) q;
  else
    return query
      with f as (select a.who, case when p_agg = 'people' then (count(*) filter (where a.per = 0) > 0)::integer::numeric else coalesce(sum(a.n) filter (where a.per = 0), 0) end as x0,
                        case when p_agg = 'people' then (count(*) filter (where a.per = 1) > 0)::integer::numeric else coalesce(sum(a.n) filter (where a.per = 1), 0) end as x1,
                        count(*) filter (where a.per = 0) as c0, count(*) filter (where a.per = 1) as c1 from pg_temp.ax a where a.per >= 0 group by a.who)
      select sum(f.x0), sum(f.x1), sum(f.x1 - f.x0), sqrt(sum((f.x1 - f.x0) ^ 2)), sum(f.x1 - f.x0) / nullif(sqrt(sum((f.x1 - f.x0) ^ 2)), 0),
             count(*) filter (where f.c0 > 0)::integer, count(*) filter (where f.c1 > 0)::integer from f;
  end if;
end $$;
revoke execute on function public.analysis_change(text) from public, anon, authenticated;

-- Değişimin kaynağı. Oranda: rate = grubun kendi oranı değişti, mix = grubun payı değişti; ikisinin toplamı değişimin tamamıdır.
-- zd: grubun değişimi ötekilerin değişiminden farklı mı
create or replace function public.analysis_drivers(p_agg text, p_dims text[])
returns table (dim text, val text, v0 numeric, v1 numeric, rate numeric, mix numeric, weight numeric, weight0 numeric, zd numeric, people0 integer, people1 integer)
language plpgsql security definer set search_path = '' as $$
declare k text;
begin
  foreach k in array coalesce(p_dims, array[]::text[]) loop
    if p_agg = 'ratio' then
      return query execute format($q$
        with u as (select a.who, coalesce(a.%1$I, '-') as v, coalesce(sum(a.n) filter (where a.per = 0), 0) as n0, coalesce(sum(a.d) filter (where a.per = 0), 0) as d0,
                          coalesce(sum(a.n) filter (where a.per = 1), 0) as n1, coalesce(sum(a.d) filter (where a.per = 1), 0) as d1 from pg_temp.ax a where a.per >= 0 group by 1, 2),
        f as (select u.who, sum(u.n0) as n0, sum(u.d0) as d0, sum(u.n1) as n1, sum(u.d1) as d1 from u group by 1),
        t as (select nullif(sum(f.d0), 0) as d0, nullif(sum(f.d1), 0) as d1, sum(f.n0) as n0, sum(f.n1) as n1 from f),
        g as (select u.v, sum(u.n0) as n0, sum(u.d0) as d0, sum(u.n1) as n1, sum(u.d1) as d1, count(*) filter (where u.d0 > 0) as p0, count(*) filter (where u.d1 > 0) as p1 from u group by 1),
        e as (select g.v, sqrt(sum((
                 (coalesce(u.n1, 0) - g.n1 / nullif(g.d1, 0) * coalesce(u.d1, 0)) / nullif(g.d1, 0) - (coalesce(u.n0, 0) - g.n0 / nullif(g.d0, 0) * coalesce(u.d0, 0)) / nullif(g.d0, 0)
                 - (f.n1 - coalesce(u.n1, 0) - (t.n1 - g.n1) / nullif(t.d1 - g.d1, 0) * (f.d1 - coalesce(u.d1, 0))) / nullif(t.d1 - g.d1, 0)
                 + (f.n0 - coalesce(u.n0, 0) - (t.n0 - g.n0) / nullif(t.d0 - g.d0, 0) * (f.d0 - coalesce(u.d0, 0))) / nullif(t.d0 - g.d0, 0)) ^ 2)) as se
                from g cross join t cross join f left join u on u.who = f.who and u.v = g.v group by g.v)
        select %1$L::text, g.v, 100 * g.n0 / nullif(g.d0, 0), 100 * g.n1 / nullif(g.d1, 0),
               case when g.d0 > 0 and g.d1 > 0 then 100 * g.d1 / t.d1 * (g.n1 / g.d1 - g.n0 / g.d0) else 0 end,
               case when g.d0 > 0 and g.d1 > 0 then 100 * (g.d1 / t.d1 - g.d0 / t.d0) * (g.n0 / g.d0 - t.n0 / t.d0)
                    when g.d1 > 0 then 100 * g.d1 / t.d1 * (g.n1 / g.d1 - t.n0 / t.d0) when g.d0 > 0 then -100 * g.d0 / t.d0 * (g.n0 / g.d0 - t.n0 / t.d0) else 0 end,
               g.d1 / t.d1, g.d0 / t.d0,
               ((g.n1 / nullif(g.d1, 0) - g.n0 / nullif(g.d0, 0)) - ((t.n1 - g.n1) / nullif(t.d1 - g.d1, 0) - (t.n0 - g.n0) / nullif(t.d0 - g.d0, 0))) / nullif(e.se, 0),
               g.p0::integer, g.p1::integer from g cross join t join e on e.v = g.v $q$, k);
    else
      return query execute format($q$
        with u as (select a.who, coalesce(a.%1$I, '-') as v, case when %2$L = 'people' then (count(*) filter (where a.per = 0) > 0)::integer::numeric else coalesce(sum(a.n) filter (where a.per = 0), 0) end as x0,
                          case when %2$L = 'people' then (count(*) filter (where a.per = 1) > 0)::integer::numeric else coalesce(sum(a.n) filter (where a.per = 1), 0) end as x1,
                          count(*) filter (where a.per = 0) as c0, count(*) filter (where a.per = 1) as c1 from pg_temp.ax a where a.per >= 0 group by 1, 2),
        t as (select nullif(sum(u.x0), 0) as x0, nullif(sum(u.x1), 0) as x1 from u)
        select %1$L::text, u.v, sum(u.x0), sum(u.x1), sum(u.x1 - u.x0), 0::numeric, sum(u.x0) / max(t.x0), sum(u.x0) / max(t.x0),
               -- beklenen: toplamla aynı oranda değişmesi
               (sum(u.x1) - sum(u.x0) * max(t.x1) / max(t.x0)) / nullif(sqrt(sum((u.x1 - u.x0 * t.x1 / t.x0) ^ 2)), 0),
               count(*) filter (where u.c0 > 0)::integer, count(*) filter (where u.c1 > 0)::integer from u cross join t group by u.v $q$, k, p_agg);
    end if;
  end loop;
end $$;
revoke execute on function public.analysis_drivers(text, text[]) from public, anon, authenticated;

-- Geride kalan grup adayları: her grup, kendisi dışındaki kayıtlarla karşılaştırılır (son dönem, "gone" olmayan satırlar)
create or replace function public.analysis_gap_scan(p_dims text[], p_pairs text[])
returns table (dim text, val text, dim2 text, val2 text, people integer, others integer, rate numeric, rest numeric, obs numeric, se numeric)
language plpgsql security definer set search_path = '' as $$
declare k text; a text; b text;
begin
  foreach k in array coalesce(p_dims, array[]::text[]) || coalesce(p_pairs, array[]::text[]) loop
    a := split_part(k, '|', 1); b := nullif(split_part(k, '|', 2), '');
    return query execute format($q$
      with u as (select x.who, x.%1$I as v, %2$s as w, sum(x.n) as n, sum(x.d) as d from pg_temp.ax x where x.per = 1 and not x.gone group by 1, 2, 3),
      f as (select u.who, sum(u.n) as n, sum(u.d) as d from u group by 1),
      t as (select sum(f.n) as n, sum(f.d) as d, count(*) as m from f),
      g as (select u.v, u.w, sum(u.n) as n, sum(u.d) as d, count(*) as p from u where u.v is not null and u.w is not null group by 1, 2),
      e as (select g.v, g.w, sum(((coalesce(u.n, 0) - g.n / g.d * coalesce(u.d, 0)) / g.d
                       - (f.n - coalesce(u.n, 0) - (t.n - g.n) / (t.d - g.d) * (f.d - coalesce(u.d, 0))) / (t.d - g.d)) ^ 2) as q, count(*) filter (where f.d > coalesce(u.d, 0)) as o
              from g cross join t cross join f left join u on u.who = f.who and u.v = g.v and u.w = g.w where g.d > 0 and t.d > g.d and g.p >= 10 group by 1, 2)
      select %3$L::text, g.v, %4$L::text, nullif(g.w, ''), g.p::integer, e.o::integer, 100 * g.n / g.d, 100 * (t.n - g.n) / (t.d - g.d), g.d, 100 * sqrt(e.q * t.m / greatest(t.m - 1, 1))
        from g join e on e.v = g.v and e.w = g.w cross join t $q$, a, case when b is null then '''''::text' else format('x.%I', b) end, a, b);
  end loop;
end $$;
revoke execute on function public.analysis_gap_scan(text[], text[]) from public, anon, authenticated;

-- İki kırılımlı kutunun yanında 10'dan az ailelik kalan varsa (aynı satırda ya da sütunda) kutu yazılmaz: kalan, toplamdan çıkarılarak bulunurdu
create or replace function public.analysis_pairs_unsafe(p_pairs text[], p_min integer)
returns table (dim text, val text, dim2 text, val2 text)
language plpgsql security definer set search_path = '' as $$
declare k text;
begin
  foreach k in array coalesce(p_pairs, array[]::text[]) loop
    return query execute format($q$
      with q as (select distinct x.who, coalesce(x.%1$I::text, '?') as v, coalesce(x.%2$I::text, '?') as w from pg_temp.ax x where x.per = 1),
      o as (select q.*, count(*) over (partition by q.who, q.v) as nr, count(*) over (partition by q.who, q.w) as nc from q),
      rt as (select q.v, count(distinct q.who) as n from q group by 1), ct as (select q.w, count(distinct q.who) as n from q group by 1),
      c as (select o.v, o.w, rt.n - count(*) filter (where o.nr = 1) as rr, ct.n - count(*) filter (where o.nc = 1) as cr
              from o join rt on rt.v = o.v join ct on ct.w = o.w group by o.v, o.w, rt.n, ct.n)
      select %1$L::text, c.v, %2$L::text, c.w from c where c.rr between 1 and $1 - 1 or c.cr between 1 and $1 - 1 $q$, split_part(k, '|', 1), split_part(k, '|', 2)) using p_min;
  end loop;
end $$;
revoke execute on function public.analysis_pairs_unsafe(text[], integer) from public, anon, authenticated;

-- En açıklayıcı gruplar: en güçlü bulgu alınır, satırları çıkarılır, kalan yeniden taranır. Böylece aynı sorunun yan görünümleri ayrı öneri olmaz.
create or replace function public.analysis_gaps(p_metric text, p_min integer, p_max integer default 3)
returns table (dim text, val text, dim2 text, val2 text, people integer, others integer, rate numeric, rest numeric, obs numeric, p numeric, tested integer, prev numeric)
language plpgsql security definer set search_path = '' as $$
declare g record; c record; k integer := greatest(p_min, public.analysis_min_cell()); m integer; i integer; b record;
begin
  select * into g from public.analysis_goals() x where x.metric = p_metric;
  update pg_temp.ax set gone = false where gone;
  drop table if exists pg_temp.gu;
  create temp table gu on commit drop as select * from public.analysis_pairs_unsafe(g.pairs, k);
  for i in 1..p_max loop
    drop table if exists pg_temp.gx;
    create temp table gx on commit drop as
      select s.*, public.stat_p((s.rate - s.rest) / nullif(s.se, 0)) as p, (case g.better when 'up' then s.rest - s.rate else s.rate - s.rest end) as worse
        from public.analysis_gap_scan(g.dims, g.pairs) s where s.people >= k and s.others >= k and s.obs >= 50 and s.val <> 'other'   -- konusu bulunamayan kayıtlar bir grup değildir
          and not exists (select 1 from pg_temp.gu u where u.dim = s.dim and u.val = s.val and u.dim2 = s.dim2 and u.val2 = s.val2);
    select count(*) into m from pg_temp.gx;
    if i = 1 then drop table if exists pg_temp.gx1; create temp table gx1 on commit drop as select * from pg_temp.gx; end if;
    -- Benjamini-Hochberg: p <= 0,02 * sıra / sayı koşulunu sağlayan en büyük p'ye kadar
    select q.* into c from (
      select x.*, max(x.p) filter (where x.p <= 0.02 * x.r / m) over () as crit from (select y.*, row_number() over (order by y.p) as r from pg_temp.gx y) x) q
     where q.p <= q.crit and q.worse >= g.gap order by abs(q.rate - q.rest) / nullif(q.se, 0) desc nulls first limit 1;
    exit when not found;
    -- yazılan sayılar Analiz tablosundakiyle aynı olsun diye ilk taramadan
    select * into b from pg_temp.gx1 x where x.dim = c.dim and x.val = c.val and x.dim2 is not distinct from c.dim2 and x.val2 is not distinct from c.val2;
    if (case g.better when 'up' then b.rest - b.rate else b.rate - b.rest end) >= g.gap then
      dim := c.dim; val := c.val; dim2 := c.dim2; val2 := c.val2; people := b.people; others := b.others; rate := b.rate; rest := b.rest; obs := b.obs; p := c.p; tested := m;
      execute format('select case when count(distinct x.who) >= $1 then 100 * sum(x.n) / nullif(sum(x.d), 0) end from pg_temp.ax x where x.per = 0 and x.%I = $2 and %s', c.dim,
        case when c.dim2 is null then '$3::text is null' else format('x.%I = $3', c.dim2) end) into prev using k, c.val, c.val2;
      return next;
    end if;
    execute format('update pg_temp.ax set gone = true where %I = %L %s', c.dim, c.val, case when c.dim2 is null then '' else format('and %I = %L', c.dim2, c.val2) end);
  end loop;
end $$;
revoke execute on function public.analysis_gaps(text, integer, integer) from public, anon, authenticated;

-- Haftalar: değer ve önceki haftalardan beklenen aralık (ortanca eğim + ortanca sapma; tek tuhaf hafta beklentiyi bozmaz)
create or replace function public.analysis_weeks(p_agg text)
returns table (wk date, people integer, value numeric, se numeric, expected numeric, low numeric, high numeric)
language plpgsql security definer set search_path = '' as $$
declare k integer := public.analysis_min_cell();
begin
  return query
    with f as (select a.wk, a.who, sum(a.n) as n, sum(a.d) as d from pg_temp.ax a group by 1, 2),
    s as (select f.wk, count(*)::integer as people, case p_agg when 'ratio' then 100 * sum(f.n) / nullif(sum(f.d), 0) when 'sum' then sum(f.n) else count(*)::numeric end as v, sum(f.d) as d, sum(f.n) as n from f group by 1),
    w as (select s.wk, s.people, s.v, row_number() over (order by s.wk) as x,
                 case p_agg when 'ratio' then (select 100 * sqrt(sum(((f.n - s.v / 100 * f.d) / nullif(s.d, 0)) ^ 2)) from f where f.wk = s.wk)
                            when 'sum' then (select sqrt(sum(f.n ^ 2)) from f where f.wk = s.wk) / 2 else sqrt(s.v) / 2 end as e from s),
    slope as (select t.wk, coalesce((select percentile_cont(0.5) within group (order by (b.v - a.v) / (b.x - a.x)) from w a join w b on b.x > a.x and b.x < t.x and a.x >= t.x - 8)::numeric, 0) as m from w t),
    fit as (select t.wk, t.x, l.m, (select percentile_cont(0.5) within group (order by a.v - l.m * a.x) from w a where a.x < t.x and a.x >= t.x - 8)::numeric as c,
                   (select count(*) from w a where a.x < t.x and a.x >= t.x - 8 and a.people >= k) as hist from w t join slope l on l.wk = t.wk),
    res as (select i.wk, i.m * i.x + i.c as exp, i.hist, 1.4826 * (select percentile_cont(0.5) within group (order by abs(a.v - i.m * a.x - i.c)) from w a where a.x < i.x and a.x >= i.x - 8)::numeric as sd from fit i)
    select w.wk, w.people, w.v, w.e, case when r.hist >= 6 then greatest(0, r.exp) end,
           case when r.hist >= 6 then greatest(0, r.exp - 3.5 * sqrt(r.sd ^ 2 + 1.5 * w.e ^ 2)) end, case when r.hist >= 6 then r.exp + 3.5 * sqrt(r.sd ^ 2 + 1.5 * w.e ^ 2) end
      from w join res r on r.wk = w.wk order by w.wk;
end $$;
revoke execute on function public.analysis_weeks(text) from public, anon, authenticated;

-- Dönemi etkileyebilecek olaylar: okul ve bayram takvimi, ekip notları, yeni sürümler (en az 10 kişide görülen)
create or replace function public.analysis_context(p_from date, p_to date, p_who text)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('kind', q.kind, 'label', q.label, 'from', q.a, 'to', q.b) order by q.a), '[]'::jsonb) from (
    select c.kind, c.label, c.day_from as a, c.day_to as b from public.analysis_calendar c where c.day_from <= p_to and c.day_to >= p_from
    union all
    select 'release', public.insight_name(v.app) || ' ' || v.app_version || ' sürümü (' || case v.platform when 'ios' then 'iPhone' when 'android' then 'Android' else v.platform end || ')', v.first, v.first
      from (select e.app, e.platform, e.app_version, min((e.occurred_at at time zone 'Europe/Istanbul')::date) as first, count(distinct e.user_id) as n from public.app_events e
             where e.app_version is not null and e.platform in ('ios', 'android') and e.app = any (case p_who when 'family' then array['parent', 'child'] else array['clinic'] end)
               and e.occurred_at > p_from - interval '60 days' group by 1, 2, 3) v
     where v.first between p_from and p_to and v.n >= public.analysis_min_cell()) q
$$;
revoke execute on function public.analysis_context(date, date, text) from public, anon, authenticated;

-- ---------------------------------------------------------------- 3. Okuma: bir göstergenin son 4 tam haftası, önceki 4 haftayla
create or replace function public.analysis_fmt(p_unit text, p_v numeric)
returns text language sql stable security definer set search_path = '' as $$
  select case when p_unit = 'people' and coalesce(p_v, 0) < public.analysis_min_cell() then public.analysis_min_cell() || '''dan az'
              when p_v is null then 'bilinmiyor' when p_unit = 'pct' then '%' || round(p_v) else (floor(p_v / 5) * 5)::integer::text end
$$;
revoke execute on function public.analysis_fmt(text, numeric) from public, anon, authenticated;

create or replace function public.analysis_read(p_metric text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  k integer := public.analysis_min_cell();
  today date := (now() at time zone 'Europe/Istanbul')::date;
  m record; g record; c record; x record; w record; drv record; mx record;
  e date; cut date; rel numeric; size text; tone text; res jsonb; dims jsonb; weeks jsonb; ctx jsonb; s text[] := array[]::text[]; word text; pv numeric;
begin
  select * into m from public.analysis_metrics() q where q.metric = p_metric;
  select * into g from public.analysis_goals() q where q.metric = p_metric;
  if m.metric is null or g.metric is null then return null; end if;
  e := today - g.lag; e := e - extract(isodow from e)::integer;   -- son biten pazar
  cut := e - 27;
  perform public.analysis_load(p_metric, e - 62, e, cut - 28, cut);
  select * into c from public.analysis_change(m.agg);
  ctx := public.analysis_context(cut, e, m.who);
  res := jsonb_build_object('metric', p_metric, 'name', g.name, 'unit', m.unit, 'who', m.who, 'better', g.better, 'from', cut, 'to', e, 'before_from', cut - 28, 'min_cell', k, 'context', ctx);
  if coalesce(c.people0, 0) < k or (coalesce(c.people1, 0) < k and m.agg <> 'people') then
    return res || jsonb_build_object('state', 'few', 'text', format('Karşılaştırma için iki dönemde de en az %s %s gerekir.', k, case m.who when 'family' then 'aile' else 'uzman' end));
  end if;

  rel := case when m.agg = 'ratio' then c.diff else 100 * c.diff / nullif(c.v0, 0) end;   -- oranda puan, sayıda yüzde
  pv := public.stat_p(c.z);
  size := case when pv < 0.01 and abs(rel) >= g.change then 'clear' when pv < 0.05 and abs(rel) >= g.change / 2 then 'small' else 'flat' end;
  tone := case when size = 'flat' or g.better = 'none' then 'neutral' when (c.diff > 0) = (g.better = 'up') then 'good' else 'bad' end;
  word := case when c.diff > 0 then 'Artışın' else 'Düşüşün' end;

  drop table if exists pg_temp.dx;
  create temp table dx on commit drop as
    select d.*, (d.people0 < k or d.people1 < k) as hidden, d.rate / nullif(c.diff, 0) as share from public.analysis_drivers(m.agg, g.dims) d;
  -- tek gizli satır toplamdan bulunmasın
  update pg_temp.dx t set hidden = true from (
    select distinct on (q.dim) q.dim, q.val from pg_temp.dx q where not q.hidden and (select count(*) from pg_temp.dx h where h.dim = q.dim and h.hidden) = 1
     order by q.dim, q.people1, q.val) y where t.dim = y.dim and t.val = y.val;
  select null::text as dim, null::text as val, null::boolean as up into mx;
  select * into drv from pg_temp.dx where false;
  if size <> 'flat' then
    select * into drv from pg_temp.dx d where not d.hidden and d.val <> '-' and abs(d.zd) >= 2.5 and d.share >= 0.4 and (d.share >= 1.5 * d.weight or d.share >= 0.9)
     order by abs(d.zd) desc limit 1;
    if drv.dim is null and m.agg = 'ratio' then
      select q.dim, l.val, l.up into mx
        from (select d.dim, sum(d.mix) as total from pg_temp.dx d group by d.dim) q
        left join lateral (select d.val, coalesce(d.weight, 0) > coalesce(d.weight0, 0) as up from pg_temp.dx d where d.dim = q.dim and greatest(d.people0, d.people1) >= k and d.val <> '-' and d.mix * c.diff > 0
                            order by abs(d.mix) desc limit 1) l on true
       where q.total / nullif(c.diff, 0) >= 0.6 order by q.total / nullif(c.diff, 0) desc limit 1;
    end if;
  end if;

  select jsonb_agg(jsonb_build_object('dim', q.dim, 'rows', q.rows) order by q.top desc) into dims from (
    select d.dim, max(abs(coalesce(d.zd, 0))) filter (where not d.hidden) as top, jsonb_agg(jsonb_build_object('val', d.val, 'hidden', d.hidden,
             'before', case when not d.hidden then case when m.unit = 'pct' then round(d.v0) else floor(d.v0 / 5) * 5 end end,
             'now', case when not d.hidden then case when m.unit = 'pct' then round(d.v1) else floor(d.v1 / 5) * 5 end end,
             'effect', case when not d.hidden then case when m.unit = 'pct' then round(d.rate, 1) else round(d.rate / 5) * 5 end end,
             'mix', case when not d.hidden and m.unit = 'pct' then round(d.mix, 1) end,
             'people', case when not d.hidden then d.people1 / 5 * 5 end) order by d.hidden, abs(coalesce(d.rate, 0)) desc, d.val) as rows
      from pg_temp.dx d group by d.dim having count(*) filter (where not d.hidden) > 1) q;

  select * into w from (select z.*, (z.expected is not null and (z.value < z.low or z.value > z.high)
                                      and abs(z.value - z.expected) >= case when m.agg = 'ratio' then greatest(g.change, 8) else 0.2 * z.expected end) as out
                          from public.analysis_weeks(m.agg) z where z.people >= k) q order by q.wk desc limit 1;
  select jsonb_agg(jsonb_build_object('week', z.wk, 'value', case when z.people >= k then case when m.unit = 'pct' then round(z.value) else floor(z.value / 5) * 5 end end) order by z.wk)
    into weeks from public.analysis_weeks(m.agg) z;

  s := s || format(case when g.lag = 0 then 'Son 4 tam haftada %s, önceki 4 haftada %s.' else 'Süresi dolan son 4 haftalık kayıt grubunda %s, önceki 4 haftalık grupta %s.' end, public.analysis_fmt(m.unit, c.v1), public.analysis_fmt(m.unit, c.v0));
  s := s || case size when 'clear' then 'Bu fark rastlantıyla açıklanamayacak kadar büyük.' when 'small' then 'Fark küçük ama tutarlı; bir dönem daha izle.' else 'Fark olağan oynama sınırında; değişti denemez.' end;
  if drv.dim is not null then
    s := s || format('%s tek gruptan geliyor: %s (önce %s, şimdi %s).', word || case when drv.share >= 0.95 then ' tamamına yakını' else format(' yaklaşık %%%s kadarı', round(100 * drv.share)) end, case when p_metric = 'behavior_count' then replace(public.insight_group(drv.dim, drv.val), ' rutinleri', ' kayıtları') else public.insight_group(drv.dim, drv.val) end,
                     public.analysis_fmt(m.unit, drv.v0), public.analysis_fmt(m.unit, drv.v1));
  elsif mx.dim is not null then
    s := s || format('Grupların kendi oranı pek değişmedi; dağılım değişti%s.', case when mx.val is not null then format(', şu grubun payı %s: %s', case when mx.up then 'arttı' else 'azaldı' end, case when p_metric = 'behavior_count' then replace(public.insight_group(mx.dim, mx.val), ' rutinleri', ' kayıtları') else public.insight_group(mx.dim, mx.val) end) else '' end);
  elsif size = 'clear' and dims is not null then
    s := s || 'Değişim gruplarda benzer; tek bir gruba bağlanmıyor.'::text;
  end if;
  if coalesce(w.out, false) and w.wk = e - 6 then
    s := s || format('Son hafta beklenen aralığın dışında: %s (beklenen %s ile %s arası).', public.analysis_fmt(m.unit, w.value), public.analysis_fmt(m.unit, w.low), public.analysis_fmt(m.unit, case when m.unit = 'pct' then least(100, w.high) else w.high end));
  end if;
  if jsonb_array_length(ctx) > 0 then
    s := s || format('Aynı dönemde: %s.', (select string_agg(q ->> 'label', ', ') from (select q from jsonb_array_elements(ctx) q limit 4) z));
  end if;

  return res || jsonb_build_object('state', 'ok', 'size', size, 'tone', tone, 'p', round(pv, 6), 'diff', case when m.agg <> 'people' or c.people1 >= k then round(rel, 1) else -90 end,
    'now', case when m.unit = 'pct' then round(c.v1) when c.people1 >= k then floor(c.v1 / 5) * 5 end, 'before', case when m.unit = 'pct' then round(c.v0) else floor(c.v0 / 5) * 5 end,
    'people', case when c.people1 >= k then c.people1 / 5 * 5 else 0 end, 'reach', greatest(c.people0, c.people1) / 5 * 5, 'text', array_to_string(s, ' '),
    'driver', case when drv.dim is not null then jsonb_build_object('dim', drv.dim, 'val', drv.val, 'share', least(100, round(100 * drv.share))) end,
    'mix', case when mx.dim is not null then jsonb_build_object('dim', mx.dim, 'val', mx.val) end,
    'week', case when w.wk = e - 6 and w.expected is not null then jsonb_build_object('week', w.wk, 'value', round(w.value), 'low', round(w.low), 'high', round(w.high), 'out', w.out) end,
    'weeks', coalesce(weeks, '[]'::jsonb), 'dims', coalesce(dims, '[]'::jsonb));
end $$;
revoke execute on function public.analysis_read(text) from public, anon, authenticated;

-- Panel: okuma + geride kalan gruplar
create or replace function public.admin_analysis_read(p_metric text)
returns jsonb language plpgsql security definer set search_path = '' set statement_timeout = '50s' as $$
declare r jsonb; g record;
begin
  perform public.admin_require(array['owner']);
  perform public.analysis_gate();
  if p_metric = 'behavior_count' and not public.analysis_behavior_on() then
    raise exception 'Bu gösterge yeni yasal metin yayımlanınca açılır' using errcode = 'P0001', hint = 'legal_pending';
  end if;
  r := public.analysis_read(p_metric);
  if r is null then raise exception 'Bu gösterge için okuma yok'; end if;
  select * into g from public.analysis_goals() q where q.metric = p_metric;
  return (r - 'p') || jsonb_build_object('gaps', case when g.scan and r ->> 'state' = 'ok' then coalesce((
    select jsonb_agg(jsonb_build_object('dim', x.dim, 'val', x.val, 'dim2', x.dim2, 'val2', x.val2, 'rate', round(x.rate), 'rest', round(x.rest), 'people', x.people / 5 * 5))
      from public.analysis_gaps(p_metric, 20) x), '[]'::jsonb) end);
end $$;
revoke execute on function public.admin_analysis_read(text) from public, anon;
grant execute on function public.admin_analysis_read(text) to authenticated;

-- ---------------------------------------------------------------- 4. Uygulanan iş ve ölçülen sonucu
create table if not exists public.insight_actions (
  id uuid primary key default gen_random_uuid(),
  insight_id uuid references public.insights (id) on delete set null,
  rule_key text not null,
  title text not null check (char_length(title) <= 200),
  measure jsonb not null,                       -- {metric, dim, val, dim2, val2}: neyle ölçülecek
  done_on date not null,
  check_days integer not null default 28 check (check_days between 14 and 84),
  verdict text not null default 'waiting' check (verdict in ('waiting', 'better', 'same', 'worse', 'no_data')),
  result jsonb,
  verdict_at timestamptz,
  created_by uuid,
  created_at timestamptz not null default now()
);
create index if not exists insight_actions_waiting on public.insight_actions (done_on) where verdict = 'waiting';
alter table public.insight_actions enable row level security;
revoke all on public.insight_actions from anon, authenticated;

create or replace function public.admin_insight_action(p_insight uuid, p_done_on date, p_reason text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); i public.insights%rowtype; r uuid; today date := (now() at time zone 'Europe/Istanbul')::date;
begin
  perform public.analysis_gate();
  select * into i from public.insights where id = p_insight for update;
  if not found then raise exception 'Öneri bulunamadı'; end if;
  if i.measure is null then raise exception 'Bu önerinin ölçülecek bir göstergesi yok; "Bitti" de'; end if;
  if p_done_on is null or p_done_on > today or p_done_on < today - 60 then raise exception 'Uygulama günü son 60 gün içinde olmalı'; end if;
  if exists (select 1 from public.insight_actions a where a.insight_id = p_insight and a.verdict = 'waiting') then raise exception 'Bu işin sonucu zaten ölçülüyor'; end if;
  insert into public.insight_actions (insight_id, rule_key, title, measure, done_on, created_by) values (i.id, i.rule_key, i.title, i.measure, p_done_on, me) returning id into r;
  update public.insights set status = 'done', note = left(trim(p_reason), 500), status_at = now(), status_by = me, snooze_until = null where id = p_insight;
  perform public.admin_log(me, 'insight.action', 'system', 'insight_action:' || r, p_reason, null, jsonb_build_object('rule', i.rule_key, 'done_on', p_done_on, 'measure', i.measure));
  return r;
end $$;
revoke execute on function public.admin_insight_action(uuid, date, text) from public, anon;
grant execute on function public.admin_insight_action(uuid, date, text) to authenticated;

create or replace function public.admin_insight_actions()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  return coalesce((select jsonb_agg(jsonb_build_object('id', q.id, 'title', q.title, 'measure', q.measure, 'done_on', q.done_on, 'verdict', q.verdict, 'result', q.result,
             'due', q.done_on + q.check_days + 1 + coalesce(g.lag, 0), 'verdict_at', q.verdict_at) order by (q.verdict = 'waiting') desc, q.done_on desc)
           from (select * from public.insight_actions a order by a.created_at desc limit 60) q left join public.analysis_goals() g on g.metric = q.measure ->> 'metric'), '[]'::jsonb);
end $$;
revoke execute on function public.admin_insight_actions() from public, anon;
grant execute on function public.admin_insight_actions() to authenticated;

create or replace function public.admin_insight_action_cancel(p_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); a public.insight_actions%rowtype;
begin
  delete from public.insight_actions where id = p_id returning * into a;
  if a.id is null then raise exception 'Kayıt bulunamadı'; end if;
  update public.insights set status = 'new' where id = a.insight_id and status = 'done' and a.verdict = 'waiting';
  perform public.admin_log(me, 'insight.action_cancel', 'system', 'insight_action:' || p_id, p_reason, jsonb_build_object('title', a.title, 'done_on', a.done_on, 'verdict', a.verdict), null);
end $$;
revoke execute on function public.admin_insight_action_cancel(uuid, text) from public, anon;
grant execute on function public.admin_insight_action_cancel(uuid, text) to authenticated;

-- Süresi dolan işleri ölç: uygulamadan önceki ve sonraki 28 gün. Grup belliyse grubun değişimi ötekilerin değişiminden çıkarılır
-- (herkesi etkileyen tatil, sürüm gibi nedenler elensin diye). Bu bir karşılaştırmadır, kontrollü deney değildir.
create or replace function public.insight_actions_check()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  a record; g record; m record; c record; t record; k integer := public.analysis_min_cell(); n integer := 0; today date := (now() at time zone 'Europe/Istanbul')::date;
  eff numeric; own numeric; z numeric; v text; r jsonb;
begin
  for a in select * from public.insight_actions q where q.verdict = 'waiting' order by q.done_on loop
    select * into g from public.analysis_goals() q where q.metric = a.measure ->> 'metric';
    select * into m from public.analysis_metrics() q where q.metric = a.measure ->> 'metric';
    continue when g.metric is null or a.done_on + a.check_days + 1 + g.lag > today;
    perform public.analysis_load(g.metric, a.done_on - a.check_days, a.done_on + a.check_days, a.done_on - a.check_days, a.done_on + 1);
    delete from pg_temp.ax x where x.wk + x.weekday::integer - 1 = a.done_on;   -- uygulama günü iki döneme de girmez
    t := null;
    if a.measure ->> 'dim' is not null and m.agg = 'ratio' then
      -- tek ya da ikili grubu tek sütuna indir, geri kalan "öteki"
      execute format('update pg_temp.ax set kind = case when %I = %L %s then ''grup'' else ''öteki'' end', a.measure ->> 'dim', a.measure ->> 'val',
        case when a.measure ->> 'dim2' is null then '' else format('and %I = %L', a.measure ->> 'dim2', a.measure ->> 'val2') end);
      select * into t from public.analysis_drivers('ratio', array['kind']) q where q.val = 'grup';
      if t.dim is null or t.people0 < k or t.people1 < k or t.zd is null then
        v := 'no_data'; r := jsonb_build_object('people', case when coalesce(t.people1, 0) >= k then t.people1 / 5 * 5 end);
      else
        select q.v0, q.v1 into c from public.analysis_drivers('ratio', array['kind']) q where q.val = 'öteki';
        own := t.v1 - t.v0; eff := own - (c.v1 - c.v0); z := t.zd;
        r := jsonb_build_object('before', round(t.v0), 'after', round(t.v1), 'rest_before', round(c.v0), 'rest_after', round(c.v1), 'effect', round(eff, 1), 'people', t.people1 / 5 * 5);
      end if;
    else
      select * into c from public.analysis_change(m.agg);
      if coalesce(c.people0, 0) < k or coalesce(c.people1, 0) < k then v := 'no_data'; r := '{}'::jsonb;
      else
        eff := case when m.agg = 'ratio' then c.diff else 100 * c.diff / nullif(c.v0, 0) end; own := eff; z := c.z;
        r := jsonb_build_object('before', case when m.unit = 'pct' then round(c.v0) else floor(c.v0 / 5) * 5 end, 'after', case when m.unit = 'pct' then round(c.v1) else floor(c.v1 / 5) * 5 end,
                                'effect', round(eff, 1), 'people', c.people1 / 5 * 5);
      end if;
    end if;
    if r ? 'effect' then
      -- yalnız ötekiler değişti diye "işe yaradı" denmez: grubun kendisi de aynı yönde değişmiş olmalı
      v := case when abs(coalesce(z, 0)) < 1.96 or abs(eff) < 2 or own * eff <= 0 or abs(own) < 2 then 'same' when (eff > 0) = (g.better = 'up') then 'better' else 'worse' end;
    end if;
    update public.insight_actions set verdict = v, result = r || jsonb_build_object('context', public.analysis_context(a.done_on, a.done_on + a.check_days, m.who)), verdict_at = now() where id = a.id;
    n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function public.insight_actions_check() from public, anon, authenticated;

-- ---------------------------------------------------------------- 5. Öneri kuralları (gece motoru; insight_rule_run bilmediği kuralı buraya verir)
delete from public.insight_rules where key in ('skill_gap', 'part_gap');   -- yerini group_gap aldı
insert into public.insight_rules (key, label, category, min_n, note, sort) values
  ('group_gap', 'Geride kalan grup', 'product', 20, 'Bir grup ötekilerden belirgin düşük; aynı sorunun yan görünümleri tek öneri olur (grupta en az {n} aile)', 220),
  ('trend_down', 'Kötüye giden gösterge', 'risk', 20, 'Son 4 tam hafta, önceki 4 haftaya göre; kaynağıyla (en az {n} aile)', 100),
  ('week_break', 'Beklenmedik hafta', 'risk', 20, 'Son hafta, önceki 8 haftadan beklenen aralığın dışında ve kötü yönde (en az {n} aile)', 105),
  ('segment_risk', 'Uzaklaşan aileler', 'risk', 10, 'Aile grupları açıksa: 15-42 gündür girmeyen aile sayısı (en az {n} aile)', 130),
  ('nudge_weak', 'Etkisi görünmeyen hatırlatma', 'product', 100, 'Hatırlatma alanlar, almayan karşılaştırma grubundan daha çok adım atmıyor (en az {n} gönderim)', 280),
  ('coin_balance', 'Harcanmayan İnci', 'product', 20, 'Son 4 haftada harcanan, kazanılanın üçte birinden az (en az {n} aile)', 285),
  ('expert_lift', 'Uzmanı olan ailelerin farkı', 'revenue', 20, 'Uzmanı olan ailelerde kalıcılık ya da tamamlama belirgin yüksek (iki grupta da en az {n} aile)', 320),
  ('membership_gap', 'Üyelik ekranından dönen uzman', 'revenue', 20, 'Moyo Mercek üyelik ekranını açanların onda birinden azı satın aldı (en az {n} uzman)', 330),
  ('trend_good', 'İyiye giden gösterge', 'good', 20, 'Son 4 tam hafta, önceki 4 haftaya göre; kaynağıyla (en az {n} aile)', 410),
  ('rule_noise', 'Çok yararsız öneri üreten kural', 'fault', 4, 'Kararların yarısından çoğu "yararsız" (en az {n} karar)', 90)
on conflict (key) do update set label = excluded.label, category = excluded.category, note = excluded.note, sort = excluded.sort;

-- Grup ve göstergeye göre ne yapılacağı: kısa öneri, adımlar, hangi pencerenin işi
create or replace function public.insight_advice(p_metric text, p_dim text, p_val text)
returns jsonb language sql immutable set search_path = '' as $$
  select jsonb_build_object('action', q.a, 'steps', to_jsonb(q.s), 'team', q.t) from (select x.* from (values
    (1, p_metric = 'nudge_open', 'Bu hatırlatmanın metnini ve saatini değiştir.',
       array['Hatırlatma metnini tek cümleye indir, tek bir iş iste', 'Gönderim saatini ailelerin en çok girdiği saate al'], 'Moyo'),
    (2, p_metric = 'approval_late', 'Onayları akşam tek bildirimde topla.',
       array['Akşam "bugünün onayları" özet bildirimini dene', 'Güvenilen rutinlerde onaysız tamamlamayı öner'], 'Moyo'),
    (3, p_metric = 'suggestion_accept', 'Uzmana öneri gönderirken daha kolay bir başlangıç göster.',
       array['Öneri ekranına "kolay başla" ipucu ekle', 'Ailenin reddettiği önerilerde nedeni sor ve uzmana göster'], 'Moyo Mercek'),
    (4, p_metric = 'activation', 'İlk hafta kurulumunu kısalt.',
       array['Yeni aileyi ilk gün tek işe yönlendir', 'Yarım kalan adımı ana ekranda tek kartla göster'], 'Moyo'),
    (5, p_metric in ('retention', 'active_families', 'new_families', 'premium_rate') and p_dim in ('version', 'platform'), 'Bu sürümü gerçek cihazda baştan sona dene.',
       array['Kayıt, giriş ve ana ekranı bu cihazda dene', 'Hata varsa önceki sürüme dönmeyi değerlendir'], 'Moyo'),
    (6, p_metric = 'clinic_active', 'Moyo Mercek''i açmayan uzmanın nerede kaldığına bak.',
       array['Huni ekranında uzmanların durduğu adımı bul', 'Bu adımı kısaltan tek bir değişiklik seç'], 'Moyo Mercek'),
    (7, p_dim = 'part', 'Bu gün bölümü için daha kısa bir hazır rutin ve daha erken bir hatırlatma dene.',
       array['2 ya da 3 adımlık kısa bir hazır rutin ekle', 'Varsayılan hatırlatmayı 30 dakika öne al'], 'Moyo'),
    (8, p_dim = 'weekday', 'Bu gün için ayrı ve daha hafif bir rutin öner.',
       array['Güne özel hafif bir hazır rutin ekle', 'Rutin kurarken "bu gün farklı olsun mu" diye sor'], 'Moyo'),
    (8, p_dim = 'topic', 'Bu konuda daha kısa ve kolay bir hazır rutin dene.',
       array['Aşağıdaki seçeneklerden iş yükü en küçük olanı seç', 'Dört hafta sonra aynı grupta tamamlamaya bak'], 'Moyo'),
    (9, p_dim = 'skill', 'Bu alana daha kısa ve kolay hazır adımlar ekle.',
       array['Alanın en az tamamlanan hazır adımlarını ikiye böl', 'Yaşa göre en az üç kolay adım ekle'], 'Moyo'),
    (10, p_dim = 'difficulty', 'Zorlanılan adımı küçültmeyi öner.',
       array['Üst üste yapılmayan adım için "ikiye böl" ipucu göster', 'Zorluğu bir derece düşürmeyi tek dokunuşla sun'], 'Moyo'),
    (11, p_dim = 'age_band', 'Bu yaş grubuna göre yazılmış adımlar ve ödüller ekle.',
       array['Bu yaşın hazır rutinlerini gözden geçir, uzun olanları kısalt', 'Moyo Oyun''da bu yaşın ilgisini çeken yeni bir ödül dene'], 'Moyo ve Moyo Oyun'),
    (12, p_dim = 'kids', 'Kardeşleri olan ailede kurulumu kolaylaştır.',
       array['Bir rutini kardeşe tek dokunuşla kopyalat', 'Kardeşlerin rutinlerini tek ekranda onaylat'], 'Moyo'),
    (13, p_dim = 'tenure' and p_val in ('1', '2'), 'Yeni aileyi tek kısa rutinle başlat.',
       array['İlk haftada en çok bir rutin öner', 'Üç gün üst üste yapılınca ikinci rutini öner'], 'Moyo'),
    (14, p_dim = 'tenure', 'Uzun süredir kullanan aileye rutinini yenilemeyi öner.',
       array['60 günden eski rutin için "yenileyelim mi" kartı göster', 'Artık kolay gelen adımı yenisiyle değiştirmeyi öner'], 'Moyo'),
    (99, true, 'Analiz ekranında kaynağına bak, tek bir değişiklik seç ve sonucunu ölç.',
       array['Analiz ekranında göstergeyi aç, en çok değişen gruba in', 'Tek bir değişiklik seç, uygula'], 'Koordinatör')) x(o, ok, a, s, t) where x.ok order by x.o limit 1) q
$$;
revoke execute on function public.insight_advice(text, text, text) from public, anon, authenticated;

-- Gece taraması: her göstergenin okuması ve geride kalan grupları bir kez hesaplanır, kurallar buradan okur
create or replace function public.analysis_scan()
returns void language plpgsql security definer set search_path = '' as $$
declare g record; r jsonb; mn integer := coalesce((select min_n from public.insight_rules where key = 'group_gap'), 20);
begin
  if to_regclass('pg_temp.scan_read') is not null then return; end if;
  create temp table scan_read (metric text primary key, j jsonb) on commit drop;
  create temp table scan_gap (metric text, dim text, val text, dim2 text, val2 text, people integer, others integer, rate numeric, rest numeric, obs numeric, p numeric, tested integer, prev numeric) on commit drop;
  for g in select * from public.analysis_goals() q where q.trend loop
    r := public.analysis_read(g.metric);
    insert into pg_temp.scan_read values (g.metric, r);
    if g.scan and r ->> 'state' = 'ok' then
      insert into pg_temp.scan_gap select g.metric, x.* from public.analysis_gaps(g.metric, mn, case when g.metric = 'routine_rate' then 5 else 3 end) x;
    end if;
  end loop;
end $$;
revoke execute on function public.analysis_scan() from public, anon, authenticated;

create or replace function public.insight_engine_run(p_rule text, p_min integer)
returns void language plpgsql security definer set search_path = '' as $$
declare
  tz constant text := 'Europe/Istanbul';
  d date := (now() at time zone tz)::date; k integer := public.analysis_min_cell(); mn integer := greatest(p_min, k);
  r record; g record; adv jsonb; n bigint; m bigint; a numeric; b numeric; name text; holiday boolean; wide boolean; gain numeric;
begin
  if p_rule in ('group_gap', 'trend_down', 'trend_good', 'week_break') then perform public.analysis_scan(); end if;

  if p_rule = 'group_gap' then
    for r in select s.*, q.name as metric_name, q.better, q.gap from pg_temp.scan_gap s join public.analysis_goals() q on q.metric = s.metric
              where s.people >= mn and not (s.metric = 'declined_rate' and exists (select 1 from pg_temp.scan_gap o where o.metric = 'routine_rate' and o.dim = s.dim and o.val = s.val)) loop
      name := public.insight_group(r.dim, r.val) || case when r.dim2 is not null then ', ' || public.insight_group(r.dim2, r.val2) else '' end;
      adv := public.insight_advice(r.metric, r.dim, r.val);
      if to_regprocedure('public.platform_advice(text,text,text,text,text,integer,numeric,boolean)') is not null then
        adv := adv || coalesce(public.platform_advice(r.metric, r.dim, r.val, r.dim2, r.val2, r.people, abs(r.rest - r.rate), r.p < 0.001), '{}'::jsonb);
      end if;
      gain := abs(r.rest - r.rate) / 100 * r.obs;
      perform public.insight_put(p_rule, r.metric || ':' || r.dim || '=' || r.val || case when r.dim2 is not null then ';' || r.dim2 || '=' || r.val2 else '' end,
        case when abs(r.rest - r.rate) >= 2.5 * r.gap then 'high' else 'medium' end,
        format(case r.better when 'up' then '%s en çok burada geride: %s' else '%s en çok burada yüksek: %s' end, r.metric_name, name),
        format('Son 4 tam haftada bu grupta %%%s, ötekilerde %%%s. ', round(r.rate), round(r.rest))
          || case when r.prev is null then '' when abs(r.rate - r.prev) >= r.gap / 2 and (r.rate < r.prev) = (r.better = 'up') then format('Sorun yeni: önceki 4 haftada %%%s idi. ', round(r.prev))
                  when abs(r.rate - r.prev) >= r.gap / 2 then format('Toparlanıyor: önceki 4 haftada %%%s idi. ', round(r.prev)) else format('Yeni değil: önceki 4 haftada da %%%s idi. ', round(r.prev)) end
          || coalesce((adv ->> 'why') || ' ', '') || format('%s grup karşılaştırıldı; farkı en iyi bu açıklıyor.', r.tested),
        adv ->> 'action', jsonb_build_object('Aile', r.people / 5 * 5 || '+'),
        r.people, least(40, abs(r.rest - r.rate)), 'analiz/' || r.metric || '/' || r.dim || '/' || coalesce(r.dim2, '-') || '/-/4',
        jsonb_strip_nulls(jsonb_build_object('measure', jsonb_strip_nulls(jsonb_build_object('metric', r.metric, 'dim', r.dim, 'val', r.val, 'dim2', r.dim2, 'val2', r.val2)),
          'steps', adv -> 'steps', 'team', adv ->> 'team', 'options', adv -> 'options', 'rice', adv -> 'rice', 'strength', case when r.p < 0.001 then 'strong' else 'medium' end,
          'gain', case when r.metric = 'routine_rate' and gain >= 10 then format('Bu grup ötekilerin düzeyine gelirse 4 haftada yaklaşık %s adım daha tamamlanır.', floor(gain / 10) * 10) end)));
    end loop;

  elsif p_rule in ('trend_down', 'trend_good') then
    for r in
      with t as (select s.metric, s.j, (s.j ->> 'p')::numeric as p from pg_temp.scan_read s where s.j ->> 'state' = 'ok'),
      o as (select t.*, row_number() over (order by t.p) as rn, count(*) over () as c from t),
      bh as (select o.*, max(o.p) filter (where o.p <= 0.05 * o.rn / o.c) over () as crit from o)
      select bh.* from bh where bh.p <= bh.crit and bh.j ->> 'size' = 'clear' and bh.j ->> 'tone' = case p_rule when 'trend_down' then 'bad' else 'good' end and (bh.j ->> 'reach')::integer >= mn / 5 * 5
         -- tek haftalık bozulma week_break'te; "Yapamam" artışı tamamlama düşüşünün öteki yüzü
         and not (coalesce((bh.j -> 'week' ->> 'out')::boolean, false) and p_rule = 'trend_down')
         and not (bh.metric = 'declined_rate' and exists (select 1 from bh o where o.metric = 'routine_rate' and o.j ->> 'size' = 'clear' and o.j ->> 'tone' = bh.j ->> 'tone'))
    loop
      holiday := exists (select 1 from jsonb_array_elements(r.j -> 'context') q where q ->> 'kind' in ('school', 'holiday'));
      adv := public.insight_advice(r.metric, r.j -> 'driver' ->> 'dim', r.j -> 'driver' ->> 'val');
      perform public.insight_put(p_rule, r.metric, case when p_rule = 'trend_good' or holiday then 'low' when abs((r.j ->> 'diff')::numeric) >= 20 then 'high' else 'medium' end,
        format('%s %s: %s, önce %s', r.j ->> 'name', case when (r.j ->> 'diff')::numeric > 0 then 'yükseldi' else 'düştü' end,
               public.analysis_fmt(r.j ->> 'unit', (r.j ->> 'now')::numeric), public.analysis_fmt(r.j ->> 'unit', (r.j ->> 'before')::numeric)),
        r.j ->> 'text',
        case when p_rule = 'trend_good' then 'Neyin işe yaradığını not al ve öteki gruplarda da dene.'
             when holiday then 'Dönemde tatil var. İki hafta bekle, sürerse şunu yap: ' || (adv ->> 'action') else adv ->> 'action' end,
        jsonb_build_object(case r.j ->> 'who' when 'family' then 'Aile' else 'Uzman' end, (r.j ->> 'reach') || '+'),
        (r.j ->> 'people')::integer, least(40, abs((r.j ->> 'diff')::numeric)), 'analiz/' || r.metric || '/week/-/-/12',
        jsonb_strip_nulls(jsonb_build_object('measure', jsonb_strip_nulls(jsonb_build_object('metric', r.metric, 'dim', case when r.j ->> 'unit' = 'pct' then r.j -> 'driver' ->> 'dim' end, 'val', case when r.j ->> 'unit' = 'pct' then r.j -> 'driver' ->> 'val' end)),
          'steps', case when p_rule = 'trend_down' then adv -> 'steps' end, 'team', case when p_rule = 'trend_down' then adv ->> 'team' end,
          'strength', case when r.p < 0.001 then 'strong' else 'medium' end)));
    end loop;

  elsif p_rule = 'week_break' then
    for r in select s.metric, s.j from pg_temp.scan_read s join public.analysis_goals() q on q.metric = s.metric
              where s.j ->> 'state' = 'ok' and (s.j -> 'week' ->> 'out')::boolean and (s.j ->> 'people')::integer >= mn / 5 * 5
                and ((s.j -> 'week' ->> 'value')::numeric < (s.j -> 'week' ->> 'low')::numeric) = (q.better = 'up')
                and not (s.metric = 'declined_rate' and exists (select 1 from pg_temp.scan_read o where o.metric = 'routine_rate' and (o.j -> 'week' ->> 'out')::boolean)) loop
      -- az kayıtta beklenen aralık çok genişler: 40 puanı aşınca "Yüksek" yazmaz
      wide := r.j ->> 'unit' = 'pct' and least(100, (r.j -> 'week' ->> 'high')::numeric) - greatest(0, (r.j -> 'week' ->> 'low')::numeric) > 40;
      name := format('%s ile %s arası', public.analysis_fmt(r.j ->> 'unit', (r.j -> 'week' ->> 'low')::numeric),
                     public.analysis_fmt(r.j ->> 'unit', case when r.j ->> 'unit' = 'pct' then least(100, (r.j -> 'week' ->> 'high')::numeric) else (r.j -> 'week' ->> 'high')::numeric end));
      holiday := exists (select 1 from jsonb_array_elements(r.j -> 'context') q where q ->> 'kind' in ('school', 'holiday') and (q ->> 'to')::date >= (r.j -> 'week' ->> 'week')::date);
      perform public.insight_put(p_rule, r.metric, case when holiday then 'low' when wide then 'medium' else 'high' end, format('%s geçen hafta beklenmedik biçimde bozuldu', r.j ->> 'name'),
        format('Geçen hafta %s; önceki 8 haftadan beklenen %s.%s', public.analysis_fmt(r.j ->> 'unit', (r.j -> 'week' ->> 'value')::numeric), name,
               case when holiday then ' O hafta okul tatili ya da bayram vardı.' when wide then ' Önceki haftalar da çok oynaktı; tek haftaya göre karar verme.' else '' end),
        case when holiday then 'Tatil bitince kendiliğinden düzelmesi beklenir; gelecek hafta yeniden bak.' else 'Önce uygulamayı kendin dene, sonra Sistem sağlığı ekranına ve o hafta çıkan sürüme bak.' end,
        jsonb_build_object(case r.j ->> 'who' when 'family' then 'Aile' else 'Uzman' end, (r.j ->> 'people') || '+'),
        (r.j ->> 'people')::integer, 30, 'analiz/' || r.metric || '/week/-/-/12',
        jsonb_build_object('team', 'Koordinatör', 'steps', jsonb_build_array('Uygulamayı gerçek cihazda baştan sona dene', 'Sistem sağlığında o haftanın uyarılarına bak', 'O hafta çıkan sürümle önceki sürümü Analiz ekranında karşılaştır')));
    end loop;

  elsif p_rule = 'segment_risk' then
    if to_regprocedure('public.panel_gate_open(text)') is null or not public.panel_gate_open('segments') then return; end if;
    select count(*) filter (where s.segment = 'at_risk'), count(*) filter (where s.segment not in ('new', 'lost')) into n, m from public.family_segments() s;
    if n >= mn and m > 0 and n >= 0.15 * m then
      a := round(100.0 * n / m);
      perform public.insight_put(p_rule, '', case when a >= 30 then 'high' else 'medium' end, format('%s aile uzaklaşıyor', n),
        format('15 ile 42 gün arasında girmeyen %s aile var; yeni ve ayrılanlar dışındaki ailelerin %%%s kadarı.', n, a),
        'Aile grupları ekranında "Uzaklaşan" listesini aç; açık destek talebi ya da yarım kurulumu olanlardan başla.',
        jsonb_build_object('Uzaklaşan', n, 'Pay', '%' || a), n::integer, a / 2, 'gruplar',
        jsonb_build_object('measure', jsonb_build_object('metric', 'active_families'), 'team', 'Koordinatör',
          'steps', jsonb_build_array('Listede açık destek talebi olanı öne al', 'Oyunu bağlamamış olana kurulumda yardım et', 'En sık görülen bırakma nedenini not al')));
    end if;

  elsif p_rule = 'nudge_weak' then
    for r in
      select l.rule_key, u.label, count(*) filter (where l.result = 'sent') as s, count(*) filter (where l.result = 'sent' and l.converted_at is not null) as sc,
             count(*) filter (where l.result = 'holdout') as h, count(*) filter (where l.result = 'holdout' and l.converted_at is not null) as hc
        from public.nudge_log l join public.nudge_rules u on u.key = l.rule_key
       where l.result in ('sent', 'holdout') and l.day between d - 90 and d - 7 group by 1, 2
    loop
      if r.s >= p_min and r.h >= 30 then
        a := 100.0 * r.sc / r.s; b := 100.0 * r.hc / r.h;
        -- yeterli örnekte üst sınır bile 5 puanlık katkıya ulaşmıyorsa "etkisi görünmüyor"
        if a - b + 1.96 * 100 * sqrt((r.sc::numeric / r.s) * (1 - r.sc::numeric / r.s) / r.s + greatest((r.hc::numeric / r.h) * (1 - r.hc::numeric / r.h), 0.01) / r.h) < 5 then
          perform public.insight_put(p_rule, r.rule_key, 'low', format('"%s" hatırlatmasının etkisi görünmüyor', r.label),
            format('Son 3 ayda hatırlatma alanların %%%s kadarı adımı attı; hiç almayan karşılaştırma grubunda %%%s.', round(a), round(b)),
            'Hatırlatmanın metnini ya da zamanını değiştir; değişmezse kapat, gereksiz bildirim azalsın.',
            jsonb_build_object('Alan', '%' || round(a), 'Almayan', '%' || round(b), 'Gönderim', r.s / 5 * 5 || '+'), r.s::integer, 10, 'huni',
            jsonb_build_object('team', 'Moyo', 'steps', jsonb_build_array('Metni tek işe indir ve saatini değiştir', 'Dört hafta sonra karşılaştırma grubuyla yeniden bak', 'Fark yoksa hatırlatmayı kapat')));
        end if;
      end if;
    end loop;

  elsif p_rule = 'coin_balance' then
    select count(distinct x.who), coalesce(sum(x.num) filter (where x.kind = 'task'), 0), coalesce(sum(x.num) filter (where x.kind = 'spend'), 0) into n, a, b
      from public.analysis_wide('coin_flow', d - 28, d - 1) x;
    if n >= mn and a >= 1000 and b < a / 3 then
      perform public.insight_put(p_rule, '', 'medium', 'Çocuklar kazandığı İnciyi harcamıyor',
        format('Son 4 haftada kazanılan her 100 İnciden %s kadarı harcandı. Harcanmayan İnci zamanla ödül olma gücünü yitirir.', round(100 * b / a)),
        'Mağazaya orta fiyatlı yeni eşyalar ekle ve ebeveyne küçük ödüller önermeyi dene.',
        jsonb_build_object('Harcanan pay', '%' || round(100 * b / a), 'Aile', n / 5 * 5 || '+'), n::integer, 20, 'analiz/coin_flow/kind/week/-/12',
        jsonb_build_object('team', 'Moyo Oyun', 'steps', jsonb_build_array('Üç günlük kazançla alınabilen yeni eşyalar ekle', 'Ebeveyne hazır küçük ödül listesi sun', 'Dört hafta sonra harcanan paya yeniden bak')));
    end if;

  elsif p_rule = 'expert_lift' then
    for r in select * from (values ('retention', '4. hafta kalıcılığı', 180), ('routine_rate', 'rutin tamamlama', 28)) v(metric, label, days) loop
      with f as (select x.who, x.linked, sum(x.num) as n, sum(x.den) as d from public.analysis_wide(r.metric, d - r.days, d - 1) x
                  where r.metric <> 'retention' or x.kind = 'w04' group by 1, 2),
      t as (select f.linked, sum(f.n) / nullif(sum(f.d), 0) as rate, sum(f.d) as d, count(*) as c from f group by 1),
      e as (select f.linked, sqrt(sum(((f.n - t.rate * f.d) / t.d) ^ 2)) as se from f join t on t.linked = f.linked group by 1)
      select y.c as c1, o.c as c0, 100 * y.rate as r1, 100 * o.rate as r0, 100 * sqrt(ey.se ^ 2 + eo.se ^ 2) as se into g
        from t y join t o on o.linked = 'no' join e ey on ey.linked = 'yes' join e eo on eo.linked = 'no' where y.linked = 'yes';
      if coalesce(g.c1, 0) >= mn and g.c0 >= mn and g.r1 - g.r0 >= 10 and (g.r1 - g.r0) / nullif(g.se, 0) >= 3 then
        perform public.insight_put(p_rule, r.metric, 'medium', format('Uzmanı olan ailelerde %s daha yüksek', r.label),
          format('Uzmanı olanlarda %%%s, olmayanlarda %%%s. Bu bir ilişki; uzmana giden aile zaten daha istekli olabilir.', round(g.r1), round(g.r0)),
          'Moyo Mercek''e yeni uzman kazandırmayı büyüme önceliği yap; uzmanın ilk aile davetini kolaylaştır.',
          jsonb_build_object('Uzmanı var', '%' || round(g.r1), 'Uzmanı yok', '%' || round(g.r0), 'Aile (var)', g.c1 / 5 * 5 || '+'), (g.c1 + g.c0)::integer, g.r1 - g.r0,
          'analiz/' || r.metric || '/linked/-/-/' || case r.metric when 'retention' then '26' else '4' end,
          jsonb_build_object('measure', jsonb_build_object('metric', r.metric), 'team', 'Marketing', 'steps', jsonb_build_array('Uzmanlara yönelik tanıtımda bu farkı ilişki olarak anlat, sonuç vaadi verme', 'Moyo Mercek''te ilk aile davetini tek adıma indir', 'Yeni uzman sayısını ve davet edilen aileyi haftalık izle')));
      end if;
    end loop;

  elsif p_rule = 'membership_gap' then
    select count(distinct e.user_id) filter (where e.event = 'screen.membership'), count(distinct e.user_id) filter (where e.event = 'membership.purchased') into n, m
      from public.app_events e join public.clinicians c on c.id = e.user_id
     where e.app = 'clinic' and e.event in ('screen.membership', 'membership.purchased') and e.occurred_at >= now() - interval '56 days' and not public.is_internal('clinic', c.clinic_id);
    if n >= mn and m < 0.1 * n then
      perform public.insight_put(p_rule, '', 'medium', case when m = 0 then 'Üyelik ekranını açan uzmanlardan hiçbiri satın almadı' else format('Üyelik ekranını açan uzmanların çoğu satın almadan dönüyor (%%%s aldı)', round(100.0 * m / n)) end,
        format('Son 8 haftada %s uzman üyelik ekranını açtı.', n / 5 * 5 || '+'), 'Üyelik ekranında tek bir şeyi değiştirip dene: ya ilk cümle ya da öne çıkan paket.',
        jsonb_build_object('Uzman', n / 5 * 5 || '+'), n::integer, 25, 'huni',
        jsonb_build_object('measure', jsonb_build_object('metric', 'clinic_active'), 'team', 'Moyo Mercek', 'steps', jsonb_build_array('Ekranın ilk cümlesini uzmanın kazanacağı süre üzerine yaz', 'Yıllık ve aylık paketi yan yana, tek düğmeyle göster', 'Dört hafta sonra alan payı karşılaştır')));
    end if;

  elsif p_rule = 'rule_noise' then
    for r in select u.key, u.label, count(*) as c, count(*) filter (where i.status = 'dismissed') as x from public.insight_rules u join public.insights i on i.rule_key = u.key
              where i.status in ('planned', 'done', 'dismissed') and u.enabled and u.key <> 'rule_noise' group by 1, 2 loop
      if r.c >= p_min and 2 * r.x > r.c then
        perform public.insight_put(p_rule, r.key, 'low', format('"%s" kuralı çoğunlukla işine yaramıyor', r.label), format('Karar verdiğin %s öneriden %s tanesini yararsız buldun.', r.c, r.x),
          'Kurallar bölümünde bu kuralın en az örnek sayısını yükselt ya da kuralı kapat.', jsonb_build_object('Karar', r.c, 'Yararsız', r.x), r.c::integer, 0, null);
      end if;
    end loop;
  end if;
end $$;
revoke execute on function public.insight_engine_run(text, integer) from public, anon, authenticated;

-- Haftanın özeti: gece taramasından, yalnız gösterilebilir toplamlar
create or replace function public.analysis_brief()
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform public.analysis_scan();
  return (select jsonb_agg((s.j - 'dims' - 'p' - 'min_cell') order by g.ord) from pg_temp.scan_read s
            join (select q.metric, row_number() over () as ord from public.analysis_goals() q) x on x.metric = s.metric
            cross join lateral (select case s.metric when 'active_families' then 1 when 'new_families' then 2 when 'routine_rate' then 3 when 'retention' then 4 when 'activation' then 5 when 'clinic_active' then 6 else 6 + x.ord end as ord) g);
end $$;
revoke execute on function public.analysis_brief() from public, anon, authenticated;

-- ---------------------------------------------------------------- 6. Veri haritası: ne var, ne kadar, okunuyor mu, kapasite
create or replace function public.admin_analysis_sources()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  k integer := public.analysis_min_cell(); today date := (now() at time zone 'Europe/Istanbul')::date;
  r record; res jsonb := '[]'::jsonb; q jsonb := '[]'::jsonb; n bigint; n30 bigint; a date; b date; w bigint; fam bigint; cli bigint; h integer;
begin
  perform public.admin_require(array['owner']);
  perform public.analysis_gate();
  for r in select * from (values
    ('families', 'Aileler', 'created_at', 'id', 'family', 'Kayıt günü, çocuk sayısı, üyelik durumu'),
    ('children', 'Çocuklar', 'created_at', 'family_id', 'family', 'Yalnız yaş grubu; ad okunmaz'),
    ('tasks', 'Rutinler ve adımlar', 'created_at', 'family_id', 'family', 'Beceri, gün bölümü, tekrar; başlık ve açıklama okunmaz'),
    ('completions', '"Yaptım" ve "Yapamam" kayıtları', 'created_at', 'family_id', 'family', 'Durum, saat, neden, onay zamanı; ebeveyn notu okunmaz'),
    ('reward_requests', 'Ödül istekleri', 'created_at', 'family_id', 'family', 'Durum ve adet; ödülün adı okunmaz'),
    ('coin_ledger', 'İnci hareketleri', 'created_at', 'family_id', 'family', 'Miktar ve neden'),
    ('activity_days', 'Uygulamaya girilen günler', 'day', 'user_id', 'user', 'Gün ve uygulama'),
    ('app_events', 'Kullanılan ekran ve özellikler', 'occurred_at', 'user_id', 'user', 'İşlemin adı, cihaz türü, sürüm; içerik yok'),
    ('nudge_log', 'Hatırlatmalar', 'at', 'user_id', 'user', 'Gönderildi mi, dokunuldu mu, adım atıldı mı'),
    ('family_subscriptions', 'Aile üyelikleri', 'updated_at', 'family_id', 'family', 'Var ya da yok; ödeme bilgisi okunmaz'),
    ('clinic_task_suggestions', 'Uzman önerileri', 'created_at', 'family_id', 'family', 'Kabul durumu, beceri, zorluk; yazısı okunmaz'),
    ('abc_events', 'Ebeveynin davranış kayıtları', 'occurred_at', 'family_id', 'family', 'Yalnız sayı, zaman ve şiddet; yazı ve ses okunmaz')) v(t, label, col, who, kind, reads) loop
    execute format('select count(*), count(*) filter (where %2$I >= now() - interval ''30 days''), min((%2$I)::date), max((%2$I)::date), count(distinct %3$I) from public.%1$I',
                   r.t, r.col, r.who) into n, n30, a, b, w;
    res := res || jsonb_build_array(jsonb_build_object('key', r.t, 'label', r.label, 'reads', r.reads, 'rows', n, 'rows30', n30, 'first', a, 'last', b,
      'who', case when w >= k then w / 5 * 5 end, 'who_kind', r.kind, 'state', case when r.t = 'abc_events' and not public.analysis_behavior_on() then 'locked' when n = 0 then 'empty' else 'used' end));
  end loop;

  -- kalite: kırılımın çalışması için dolu olması gereken alanlar
  for r in select * from (values
    ('Yaş grubu bilinmeyen çocuk', $s$select count(*) filter (where c.age_band is null and c.birthday is null), count(*) from public.children c$s$, 'Yaş grubu kırılımında "Bilinmiyor" satırına düşer'),
    ('Gün bölümü olmayan rutin', $s$select count(*) filter (where t.day_part is null), count(*) from public.tasks t$s$, 'Gün bölümü kırılımında "Bilinmiyor" satırına düşer'),
    ('Becerisi seçilmemiş rutin', $s$select count(*) filter (where coalesce(t.skill, '') = ''), count(*) from public.tasks t$s$, 'Beceri kırılımında "Bilinmiyor" satırına düşer'),
    ('Sürümü yazılmamış kullanım kaydı', $s$select count(*) filter (where e.app_version is null), count(*) from public.app_events e where e.occurred_at > now() - interval '30 days'$s$, 'Sürüm karşılaştırması eksik kalır'),
    ('Onay zamanı eksik onaylı adım', $s$select count(*) filter (where c.reviewed_at is null or c.child_done_at is null), count(*) from public.completions c where c.status = 'approved'$s$, 'Onay süresi eksik hesaplanır')) v(label, sql, effect) loop
    execute r.sql into n, w;
    q := q || jsonb_build_array(jsonb_build_object('label', r.label, 'effect', r.effect, 'share', case when w > 0 then round(100.0 * n / w) end, 'total', w));
  end loop;

  select count(*) into fam from public.families f where not public.is_internal('family', f.id);
  select count(*) into cli from public.clinicians c where not public.is_internal('clinic', c.clinic_id);
  select floor((today - min(d.day)) / 7.0)::integer into h from public.activity_days d;
  return jsonb_build_object('sources', res, 'quality', q, 'min_cell', k, 'families', fam, 'clinicians', cli, 'weeks', coalesce(h, 0),
    -- bilerek okunmayanlar: ne analizde ne öneride
    'never', jsonb_build_array('Mesajlar, ses kayıtları ve fotoğraflar', 'Uzman notları, seans kayıtları ve raporlar', 'Uzmana bildirilen davranış olayları', 'Tanışma yanıtları', 'Ad, takma ad ve e-posta', 'Destek yazışmaları'),
    'ready', jsonb_build_array(
      jsonb_build_object('label', 'Hata ve arıza uyarıları', 'need', 'Hemen çalışır', 'ok', true),
      jsonb_build_object('label', 'Analiz tabloları', 'need', format('En az %s aile', k), 'ok', fam >= k),
      jsonb_build_object('label', 'Geride kalan grup ve değişim önerileri', 'need', 'En az 40 aile ve 8 tam hafta', 'ok', fam >= 40 and coalesce(h, 0) >= 9),
      jsonb_build_object('label', 'Beklenmedik hafta uyarısı', 'need', 'En az 20 aile ve 7 tam hafta', 'ok', fam >= 20 and coalesce(h, 0) >= 8),
      jsonb_build_object('label', 'Moyo Mercek ölçümleri', 'need', format('En az %s uzman', k), 'ok', cli >= k)),
    'capacity', jsonb_build_object('db_mb', round(pg_database_size(current_database()) / 1048576.0),
      'analysis_mb', (select round(sum(pg_total_relation_size(c.oid)) / 1048576.0) from pg_class c join pg_namespace s on s.oid = c.relnamespace
                       where s.nspname = 'public' and c.relname in ('tasks', 'task_assignments', 'completions', 'coin_ledger', 'activity_days', 'app_events', 'nudge_log', 'abc_events')),
      'run_ms', (select v.ms from public.insight_runs v where v.ms is not null order by v.id desc limit 1),
      -- gece çalışması için rahat sınır; yaklaşınca günlük özet tablosuna geçilir
      'run_limit_ms', 120000, 'families_ok', 3000));
end $$;
revoke execute on function public.admin_analysis_sources() from public, anon;
grant execute on function public.admin_analysis_sources() to authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 4/9 20261225110000_support_access.sql ====
-- =====================================================================
-- Panel: aile grupları ve destek erişimi (KAPALI gelir)
-- Kullanıcı isteği 24 Aralık 2026; plan https://claude.ai/artifact/1yL5g3P6Pey14H4gvat1g4
-- Kural (sozlesme/admin.md "Aile grupları ve destek erişimi"):
--   * Hiçbiri, yeni yasal metinler yayımlanmadan açılamaz: app_config.panel_access.legal_ready yalnız metin yayın SQL'inde true olur.
--   * Destek: yalnız owner, talep numarası + gerekçe, 60 dakika, talebi yazan kişi o ailenin ebeveyni olmalı.
--   * Düzeltme: kayıtlı adresten doğrulanmış e-posta + "bu talebi siz mi gönderdiniz" sorusuna aynı adresten yanıt.
--   * Mesaj, ses, fotoğraf, tanışma yanıtları ve uzman kaydı burada hiç dönmez.
-- Önce 20261225090000_analysis.sql. Tekrar çalıştırılabilir. Test: supabase/test/test_support_access.sql
-- =====================================================================

-- ---------------------------------------------------------------- 1. anahtar
insert into public.app_config (key, value)
values ('panel_access', '{"legal_ready": false, "segments": false, "support": false, "clinician": false}'::jsonb) on conflict (key) do nothing;

create or replace function public.panel_gate_open(p_key text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select (c.value -> 'legal_ready') = 'true'::jsonb and (c.value -> p_key) = 'true'::jsonb
                     from public.app_config c where c.key = 'panel_access'), false)
$$;
revoke execute on function public.panel_gate_open(text) from public, anon, authenticated;

create or replace function public.panel_gate(p_key text)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.panel_gate_open(p_key) then
    raise exception 'Bu bölüm kapalı: yeni yasal metinler yayımlanınca açılır' using errcode = 'P0001', hint = 'legal_pending';
  end if;
end $$;
revoke execute on function public.panel_gate(text) from public, anon, authenticated;

create or replace function public.admin_panel_access()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  return (select jsonb_build_object('legal_ready', (c.value -> 'legal_ready') = 'true'::jsonb, 'segments', public.panel_gate_open('segments'),
                                    'support', public.panel_gate_open('support'), 'clinician', public.panel_gate_open('clinician'))
            from public.app_config c where c.key = 'panel_access');
end $$;
revoke execute on function public.admin_panel_access() from public, anon;
grant execute on function public.admin_panel_access() to authenticated;

create or replace function public.admin_panel_access_set(p_key text, p_on boolean, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); v jsonb;
begin
  if p_key is null or p_key not in ('segments', 'support', 'clinician') or p_on is null then raise exception 'Geçersiz istek'; end if;
  select value into v from public.app_config where key = 'panel_access' for update;
  if p_on and (v -> 'legal_ready') is distinct from 'true'::jsonb then
    raise exception 'Yeni yasal metinler yayımlanmadan açılamaz' using errcode = 'P0001', hint = 'legal_pending';
  end if;
  update public.app_config set value = jsonb_set(v, array[p_key], to_jsonb(p_on)), updated_at = now() where key = 'panel_access';
  perform public.admin_log(me, 'panel_access.set', 'config', 'panel_access.' || p_key, p_reason, jsonb_build_object('on', v -> p_key), jsonb_build_object('on', p_on));
end $$;
revoke execute on function public.admin_panel_access_set(text, boolean, text) from public, anon;
grant execute on function public.admin_panel_access_set(text, boolean, text) to authenticated;

-- ---------------------------------------------------------------- 2. aile grupları
-- Yalnız aile düzeyi: kayıt tarihi, ebeveynin girdiği günler, çocuk eklendi mi, oyun bağlandı mı.
-- Uzman bağlantısı, davranış, tanışma yanıtı, çocuğun yaşı ve rutin içeriği bilerek YOK.
create or replace function public.family_segments()
returns table (family_id uuid, segment text, since date, last_day date, days28 integer)
language sql stable security definer set search_path = '' as $$
  with t as (select (now() at time zone 'Europe/Istanbul')::date as d),
  f as (
    select x.id, (x.created_at at time zone 'Europe/Istanbul')::date as since, a.last_day, coalesce(a.days28, 0)::integer as days28,
           exists (select 1 from public.children c where c.family_id = x.id and c.user_id is not null) as linked, t.d
      from public.families x cross join t
      left join lateral (select max(y.day) as last_day, count(distinct y.day) filter (where y.day > t.d - 28) as days28
                           from public.activity_days y join public.profiles p on p.id = y.user_id
                          where p.family_id = x.id and y.app = 'parent') a on true
     where not public.is_internal('family', x.id))
  select f.id, case when f.since > f.d - 14 then 'new'
                    when f.last_day is null or f.last_day < f.d - 42 then 'lost'
                    when f.last_day < f.d - 14 then 'at_risk'
                    when not f.linked then 'setup'
                    when f.days28 >= 16 then 'loyal'
                    when f.days28 >= 4 then 'steady'
                    else 'light' end, f.since, f.last_day, f.days28 from f
$$;
revoke execute on function public.family_segments() from public, anon, authenticated;

create or replace function public.admin_segments()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  perform public.panel_gate('segments');
  return (
    with s as (select segment, count(*) as n from public.family_segments() group by 1)
    select jsonb_agg(jsonb_build_object('key', k.key, 'label', k.label, 'meaning', k.meaning, 'action', k.action, 'families', coalesce(s.n, 0)) order by k.ord)
      from (values
        (1, 'new', 'Yeni', 'Son 14 günde kayıt oldu', 'İlk adımları tamamlamasına yardım et: çocuk ekleme, oyunu bağlama, ilk rutin.'),
        (2, 'setup', 'Kurulumu yarım', '14 günden eski, giriyor ama oyun bağlı değil', 'Bağlama adımını kolaylaştır; destek talebi varsa öne al.'),
        (3, 'loyal', 'Düzenli kullanan', 'Son 28 günün en az 16''sında girdi', 'Görüşünü sor: yeni işlevleri önce bu grupla dene.'),
        (4, 'steady', 'Ara ara kullanan', 'Son 28 günde 4–15 gün girdi', 'Hazır rutin ve ödül önerisi göster; alışkanlık haftada üç günle başlar.'),
        (5, 'light', 'Seyrek kullanan', 'Son 14 günde girdi, 28 günde 4 günden az', 'Tek bir kısa rutinle başlamayı öner.'),
        (6, 'at_risk', 'Uzaklaşan', '15–42 gündür girmiyor', 'Neden bıraktığını öğren: açık talebi ya da yarım kalan kurulumu var mı?'),
        (7, 'lost', 'Ayrılan', '42 günden uzun süredir girmiyor', 'Geri çağırma iletisi yalnız tanıtım izni verenlere gider.')
      ) k(ord, key, label, meaning, action) left join s on s.segment = k.key);
end $$;
revoke execute on function public.admin_segments() from public, anon;
grant execute on function public.admin_segments() to authenticated;

create or replace function public.admin_segment_families(p_segment text, p_limit integer default 50, p_offset integer default 0)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); lim integer := least(greatest(coalesce(p_limit, 50), 1), 200); off integer := greatest(coalesce(p_offset, 0), 0);
begin
  perform public.panel_gate('segments');
  if p_segment is null or p_segment not in ('new', 'setup', 'loyal', 'steady', 'light', 'at_risk', 'lost') then raise exception 'Grup bulunamadı'; end if;
  if off = 0 then perform public.admin_log(me, 'segment.view', 'system', 'segment:' || p_segment, 'Grup listesi açıldı'); end if;
  return jsonb_build_object('total', (select count(*) from public.family_segments() where segment = p_segment),
    'rows', coalesce((select jsonb_agg(to_jsonb(q)) from (
      select g.family_id, f.name, g.since, g.last_day, g.days28 from public.family_segments() g join public.families f on f.id = g.family_id
       where g.segment = p_segment order by g.last_day desc nulls last, g.family_id limit lim offset off) q), '[]'::jsonb));
end $$;
revoke execute on function public.admin_segment_families(text, integer, integer) from public, anon;
grant execute on function public.admin_segment_families(text, integer, integer) to authenticated;

-- ---------------------------------------------------------------- 3. destek erişimi
create table if not exists public.support_access (
  id         uuid primary key default gen_random_uuid(),
  family_id  uuid not null references public.families (id) on delete cascade,
  request_id uuid references public.support_requests (id) on delete set null,
  request_ref text not null,
  parent_id  uuid not null,                      -- talebi yazan ebeveyn
  behavior   boolean not null default false,     -- talep davranış kaydıyla ilgili: metinler görünür
  admin_id   uuid not null,
  reason     text not null check (char_length(reason) between 3 and 500),
  opened_at  timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '60 minutes',
  closed_at  timestamptz
);
create index if not exists support_access_family_idx on public.support_access (family_id, opened_at desc);
alter table public.support_access enable row level security;
revoke all on public.support_access from anon, authenticated;

-- Düzeltme defteri: yalnız eklenir, 3 yıl. Hesap silinince değerler ve kimlikler boşalır, "ne zaman, hangi alan" kalır.
create table if not exists public.support_edits (
  id          bigint generated always as identity primary key,
  access_id   uuid,
  family_id   uuid,
  parent_id   uuid,
  request_id  uuid,
  request_ref text not null,
  entity      text not null,
  record_id   uuid,
  field       text not null,
  old_value   text,
  new_value   text,
  reason      text not null check (char_length(reason) between 3 and 500),
  confirm_message uuid,                          -- "evet, ben gönderdim" yanıtı (support_messages.id)
  admin_id    uuid not null,
  edited_at   timestamptz not null default now()
);
create index if not exists support_edits_family_idx on public.support_edits (family_id, edited_at desc);
alter table public.support_edits enable row level security;
revoke all on public.support_edits from anon, authenticated;

create or replace function public.support_edits_locked()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  -- yalnız hesap silinince boşaltma ve süre dolunca silme (ikisi de bu dosyadaki işlevlerden)
  if coalesce(current_setting('moyo.support_edits_maintenance', true), '') = 'on' then return coalesce(new, old); end if;
  raise exception 'Düzeltme defteri değiştirilemez';
end $$;
revoke execute on function public.support_edits_locked() from public, anon, authenticated;
drop trigger if exists support_edits_append_only on public.support_edits;
create trigger support_edits_append_only before update or delete on public.support_edits for each row execute function public.support_edits_locked();

create or replace function public.support_edits_wipe()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform set_config('moyo.support_edits_maintenance', 'on', true);
  update public.support_edits set old_value = null, new_value = null, record_id = null, family_id = null, parent_id = null, access_id = null,
         reason = 'Hesap silindi', confirm_message = null where family_id = old.id;
  perform set_config('moyo.support_edits_maintenance', '', true);
  return null;
end $$;
revoke execute on function public.support_edits_wipe() from public, anon, authenticated;
drop trigger if exists families_support_edits_wipe on public.families;
create trigger families_support_edits_wipe after delete on public.families for each row execute function public.support_edits_wipe();

create or replace function public.support_access_prune()
returns integer language plpgsql security definer set search_path = '' as $$
declare n integer; k integer;
begin
  perform set_config('moyo.support_edits_maintenance', 'on', true);
  delete from public.support_edits where edited_at < now() - interval '3 years';
  get diagnostics n = row_count;
  perform set_config('moyo.support_edits_maintenance', '', true);
  delete from public.support_access where opened_at < now() - interval '3 years';
  get diagnostics k = row_count;
  return n + k;
end $$;
revoke execute on function public.support_access_prune() from public, anon, authenticated;
grant execute on function public.support_access_prune() to service_role;

-- Destek düzeltti işareti: Moyo ve Moyo Mercek "Destek tarafından düzeltildi (tarih)" yazar
alter table public.abc_events add column if not exists support_edited_at timestamptz;
alter table public.behavior_incidents add column if not exists support_edited_at timestamptz;

-- Yazışmanın durumu (saklanmaz, iletilerden okunur): kayıtlı adresten doğrulanmış yazı → "siz mi gönderdiniz" sorusu → aynı adresten yanıt
create or replace function public.support_edit_state(p_request uuid, p_email text)
returns jsonb language sql stable security definer set search_path = '' as $$
  with m as (select x.id, x.created_at, coalesce(x.sent_at, x.created_at) as at, x.direction, x.body,
                    x.direction = 'in' and x.auth = 'pass' and lower(btrim(x.from_email)) = lower(btrim(p_email)) as own,
                    x.direction = 'out' and not x.auto and x.send_status = 'sent' and x.body ilike '%bu talebi siz mi gönderdiniz%' as ask
               from public.support_messages x where x.request_id = p_request),
  w as (select min(created_at) as at from m where own),
  a as (select max(m.at) as at from m, w where m.ask and m.at > w.at),          -- son sorulan soru geçerlidir
  c as (select m.id, m.created_at as at from m, a where m.own and m.created_at > a.at order by m.created_at limit 1)
  select jsonb_build_object('written_at', (select at from w), 'asked_at', (select at from a), 'answered_at', (select at from c), 'answer_id', (select id from c))
$$;
revoke execute on function public.support_edit_state(uuid, text) from public, anon, authenticated;

create or replace function public.admin_support_access_open(p_family uuid, p_ref text, p_behavior boolean, p_reason text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); r public.support_requests%rowtype; who uuid; aid uuid;
begin
  perform public.panel_gate('support');
  if not exists (select 1 from public.families where id = p_family) then raise exception 'Aile bulunamadı'; end if;
  select * into r from public.support_requests where ref = upper(btrim(coalesce(p_ref, '')));
  if not found then raise exception 'Talep bulunamadı: numarayı "D-" ile yaz'; end if;
  if r.status = 'spam' then raise exception 'İstenmeyen talep ile açılamaz'; end if;
  if r.last_message_at < now() - interval '90 days' then raise exception 'Talep 90 günden eski'; end if;
  select p.id into who from public.profiles p join auth.users u on u.id = p.id
   where p.family_id = p_family and lower(u.email::text) = lower(btrim(r.email)) limit 1;
  if who is null then raise exception 'Bu talep bu ailenin kayıtlı bir ebeveyn adresinden gelmemiş' using errcode = 'P0001', hint = 'not_parent'; end if;
  update public.support_access set closed_at = now() where family_id = p_family and admin_id = me and closed_at is null and expires_at > now();
  insert into public.support_access (family_id, request_id, request_ref, parent_id, behavior, admin_id, reason)
  values (p_family, r.id, r.ref, who, coalesce(p_behavior, false), me, left(btrim(coalesce(p_reason, '')), 500)) returning id into aid;
  perform public.admin_log(me, 'support.access_open', 'family', p_family::text, p_reason, null,
                           jsonb_build_object('ref', r.ref, 'behavior', coalesce(p_behavior, false), 'access', aid));
  -- ailedeki her ebeveyne haber (aydınlatma 5.9: "her açılış size bildirilir"); gerekçe yazılmaz
  insert into public.notifications (user_id, app, kind, title, body, data, family_id)
  select p.id, 'parent', 'admin_message', 'Destek ekibi kayıtlarını açtı',
         'Bir destek talebi için ailenin kayıtlarına 60 dakikalığına bakılıyor. Talep no: ' || r.ref || '. Sorun varsa destek@moyoapp.com.tr adresine yaz.',
         '{"from": "admin"}'::jsonb, p_family from public.profiles p where p.family_id = p_family;
  return aid;
end $$;
revoke execute on function public.admin_support_access_open(uuid, text, boolean, text) from public, anon;
grant execute on function public.admin_support_access_open(uuid, text, boolean, text) to authenticated;

-- Geçerli erişim: açan kişi, süresi dolmamış, kapatılmamış, bölüm hâlâ açık, talebi yazan hâlâ o ailede
create or replace function public.support_access_of(p_access uuid)
returns public.support_access language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); a public.support_access%rowtype;
begin
  perform public.panel_gate('support');
  select * into a from public.support_access where id = p_access and admin_id = me;
  if not found or a.closed_at is not null or a.expires_at <= now()
     or not exists (select 1 from public.profiles p where p.id = a.parent_id and p.family_id = a.family_id) then
    raise exception 'Destek erişiminin süresi doldu; yeniden aç' using errcode = 'P0001', hint = 'access_expired';
  end if;
  return a;
end $$;
revoke execute on function public.support_access_of(uuid) from public, anon, authenticated;

create or replace function public.admin_support_access_close(p_access uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']);
begin
  update public.support_access set closed_at = now() where id = p_access and admin_id = me and closed_at is null;
end $$;
revoke execute on function public.admin_support_access_close(uuid) from public, anon;
grant execute on function public.admin_support_access_close(uuid) to authenticated;

-- ---------------------------------------------------------------- 4. destek görünümü (son 90 gün)
create or replace function public.admin_support_data(p_access uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare a public.support_access%rowtype; since date := (now() at time zone 'Europe/Istanbul')::date - 89; mail text;
begin
  a := public.support_access_of(p_access);
  select u.email::text into mail from auth.users u where u.id = a.parent_id;
  return jsonb_build_object(
    'access', jsonb_build_object('id', a.id, 'family_id', a.family_id, 'ref', a.request_ref, 'request_id', a.request_id, 'behavior', a.behavior, 'expires_at', a.expires_at),
    'edit', public.support_edit_state(a.request_id, mail),
    'parent', (select jsonb_build_object('id', p.id, 'name', p.name, 'nickname', p.nickname, 'email', mail) from public.profiles p where p.id = a.parent_id),
    'from', since,
    'children', coalesce((select jsonb_agg(jsonb_build_object(
        'id', c.id, 'name', c.name, 'birthday', c.birthday, 'linked', c.user_id is not null,
        'balance', (select coalesce(sum(l.amount), 0) from public.coin_ledger l where l.child_id = c.id),
        'coins', coalesce((select jsonb_agg(to_jsonb(q)) from (select l.created_at, l.amount, l.reason from public.coin_ledger l
                             where l.child_id = c.id and l.created_at >= since order by l.id desc limit 60) q), '[]'::jsonb),
        'routines', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'title', t.title, 'description', t.description, 'start_date', t.start_date,
                                 'end_date', t.end_date, 'reminder', t.reminder, 'day_part', t.day_part, 'repeat', t.repeat_kind, 'coins', s.coins,
                                 'days', coalesce((select jsonb_agg(jsonb_build_object('date', m.date, 'status', m.status, 'reason', m.decline_reason,
                                                                                      'done_at', m.child_done_at, 'reviewed_at', m.reviewed_at) order by m.date desc)
                                                     from public.completions m where m.task_id = t.id and m.child_id = c.id and m.date >= since), '[]'::jsonb))
                               order by t.start_date desc, t.id)
                        from public.task_assignments s join public.tasks t on t.id = s.task_id
                       where s.child_id = c.id and (t.end_date is null or t.end_date >= since)), '[]'::jsonb),
        'requests', coalesce((select jsonb_agg(to_jsonb(q)) from (select r.created_at, r.title, r.quantity, r.cost, r.status, r.decided_at from public.reward_requests r
                                where r.child_id = c.id and r.created_at >= since order by r.created_at desc limit 60) q), '[]'::jsonb),
        -- metin yalnız talep davranış kaydıyla ilgiliyse; ses dosyası hiç
        'behaviors', coalesce((select jsonb_agg(to_jsonb(q)) from (
              select e.id, e.occurred_at, e.intensity, e.support_edited_at, case when a.behavior then e.antecedent end as antecedent,
                     case when a.behavior then e.behavior end as behavior, case when a.behavior then e.consequence end as consequence
                from public.abc_events e where e.child_id = c.id and e.family_id = a.family_id and e.occurred_at >= since order by e.occurred_at desc limit 200) q), '[]'::jsonb),
        'incidents', coalesce((select jsonb_agg(to_jsonb(q)) from (
              select i.id, i.occurred_at, i.count, i.duration_min, i.support_edited_at, case when a.behavior then i.other_behavior end as other_behavior,
                     case when a.behavior then i.behavior_title end as behavior_title, case when a.behavior then i.antecedent_choice end as antecedent_choice,
                     case when a.behavior then i.consequence_choice end as consequence_choice,
                     case when a.behavior then i.antecedent end as antecedent, case when a.behavior then i.consequence end as consequence
                from public.behavior_incidents i where i.child_id = c.id and i.family_id = a.family_id and i.occurred_at >= since order by i.occurred_at desc limit 200) q), '[]'::jsonb)
      ) order by c.created_at) from public.children c where c.family_id = a.family_id), '[]'::jsonb),
    'rewards', coalesce((select jsonb_agg(to_jsonb(q)) from (select w.title, w.kind, w.cost, w.active from public.rewards w
                           where w.family_id = a.family_id order by w.active desc, w.created_at desc limit 100) q), '[]'::jsonb),
    'edits', coalesce((select jsonb_agg(to_jsonb(q)) from (select d.id, d.entity, d.record_id, d.field, d.old_value, d.new_value, d.reason, d.request_ref, d.edited_at
                         from public.support_edits d where d.family_id = a.family_id order by d.id desc limit 100) q), '[]'::jsonb));
end $$;
revoke execute on function public.admin_support_data(uuid) from public, anon;
grant execute on function public.admin_support_data(uuid) to authenticated;

-- ---------------------------------------------------------------- 5. düzeltme
-- Düzeltilebilen alanlar (başka hiçbir alan yok): tablo, sütun, tür, boş bırakılabilir mi
create or replace function public.support_edit_fields()
returns table (entity text, field text, tbl text, typ text, nullable boolean)
language sql immutable set search_path = '' as $$
  values ('child', 'name', 'children', 'text', false), ('child', 'birthday', 'children', 'date', true),
         ('parent', 'name', 'profiles', 'text', false), ('parent', 'nickname', 'profiles', 'text', false),
         ('routine', 'title', 'tasks', 'text', false), ('routine', 'description', 'tasks', 'text', false),
         ('routine', 'start_date', 'tasks', 'date', false), ('routine', 'end_date', 'tasks', 'date', true), ('routine', 'reminder', 'tasks', 'text', true),
         ('behavior', 'occurred_at', 'abc_events', 'timestamptz', false), ('behavior', 'antecedent', 'abc_events', 'text', false),
         ('behavior', 'behavior', 'abc_events', 'text', false), ('behavior', 'consequence', 'abc_events', 'text', false), ('behavior', 'intensity', 'abc_events', 'smallint', false),
         ('incident', 'occurred_at', 'behavior_incidents', 'timestamptz', false), ('incident', 'other_behavior', 'behavior_incidents', 'text', false),
         ('incident', 'antecedent', 'behavior_incidents', 'text', false), ('incident', 'consequence', 'behavior_incidents', 'text', false),
         ('incident', 'count', 'behavior_incidents', 'integer', true), ('incident', 'duration_min', 'behavior_incidents', 'integer', true)
$$;
revoke execute on function public.support_edit_fields() from public, anon, authenticated;

-- p_old: ekranda görülen eski değer; arada değiştiyse yazılmaz. p_read: "yanıtı okudum, talebi doğruluyor".
create or replace function public.admin_support_edit(p_access uuid, p_entity text, p_id uuid, p_field text, p_old text, p_new text, p_read boolean, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare a public.support_access%rowtype; f record; st jsonb; cur text; val text := nullif(btrim(coalesce(p_new, '')), ''); own boolean; mail text; first boolean;
begin
  a := public.support_access_of(p_access);
  select * into f from public.support_edit_fields() x where x.entity = p_entity and x.field = p_field;
  if not found then raise exception 'Bu alan destekten düzeltilemez'; end if;
  if p_entity in ('behavior', 'incident') and not a.behavior then raise exception 'Talep davranış kaydıyla ilgili değil; erişimi o seçenekle yeniden aç'; end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Gerekçe yaz (en az 3 harf)'; end if;

  select u.email::text into mail from auth.users u where u.id = a.parent_id;
  st := public.support_edit_state(a.request_id, mail);
  if st ->> 'written_at' is null then
    raise exception 'Düzeltme için talep, kayıtlı adresten doğrulanmış e-posta olarak gelmeli' using errcode = 'P0001', hint = 'needs_email';
  elsif st ->> 'answered_at' is null then
    raise exception 'Önce "Bu talebi siz mi gönderdiniz?" sorusuna aynı adresten yanıt gelmeli' using errcode = 'P0001', hint = 'needs_confirm';
  elsif p_read is not true then
    raise exception 'Yanıtı okuduğunu ve talebi doğruladığını işaretle';
  end if;

  own := case p_entity
    when 'child' then exists (select 1 from public.children x where x.id = p_id and x.family_id = a.family_id)
    when 'parent' then p_id = a.parent_id
    when 'routine' then exists (select 1 from public.tasks x where x.id = p_id and x.family_id = a.family_id)
    when 'behavior' then exists (select 1 from public.abc_events x where x.id = p_id and x.family_id = a.family_id)
    when 'incident' then exists (select 1 from public.behavior_incidents x where x.id = p_id and x.family_id = a.family_id) end;
  if own is not true then raise exception 'Kayıt bu ailede bulunamadı'; end if;

  if val is null and not f.nullable and f.typ <> 'text' then raise exception 'Bu alan boş bırakılamaz'; end if;
  if val is null and p_entity || '.' || p_field in ('child.name', 'routine.title', 'behavior.behavior', 'parent.name') then raise exception 'Bu alan boş bırakılamaz'; end if;
  if val is null and f.typ = 'text' and not f.nullable then val := ''; end if;
  if p_entity = 'child' and p_field = 'birthday' and val is not null and (val::date > current_date or val::date < current_date - 20 * 366) then raise exception 'Doğum tarihi geçersiz'; end if;
  if p_field = 'occurred_at' and val::timestamptz > now() then raise exception 'Kayıt zamanı ileri tarihte olamaz'; end if;

  execute format('select x.%I::text from public.%I x where x.id = $1 for update', f.field, f.tbl) into cur using p_id;
  if f.typ in ('timestamptz') then
    if cur::timestamptz is distinct from nullif(p_old, '')::timestamptz then raise exception 'Kayıt arada değişti; sayfayı yenile' using errcode = 'P0001', hint = 'edit_conflict'; end if;
  elsif coalesce(cur, '') is distinct from coalesce(p_old, '') then
    raise exception 'Kayıt arada değişti; sayfayı yenile' using errcode = 'P0001', hint = 'edit_conflict';
  end if;
  if coalesce(cur, '') = coalesce(val, '') then raise exception 'Değer aynı; değişiklik yok'; end if;

  execute format('update public.%I set %I = $1::%s where id = $2', f.tbl, f.field, f.typ) using val, p_id;
  if p_entity = 'behavior' then update public.abc_events set support_edited_at = now() where id = p_id; end if;
  if p_entity = 'incident' then update public.behavior_incidents set support_edited_at = now() where id = p_id; end if;

  first := not exists (select 1 from public.support_edits d where d.access_id = a.id);
  insert into public.support_edits (access_id, family_id, parent_id, request_id, request_ref, entity, record_id, field, old_value, new_value, reason, confirm_message, admin_id)
  values (a.id, a.family_id, a.parent_id, a.request_id, a.request_ref, p_entity, p_id, p_field, cur, val, left(btrim(p_reason), 500), (st ->> 'answer_id')::uuid, a.admin_id);
  -- denetim kaydına değer yazılmaz (değerler yalnız düzeltme defterinde; hesap silinince oradan silinir)
  perform public.admin_log(a.admin_id, 'support.edit', 'family', a.family_id::text, p_reason, null,
                           jsonb_build_object('ref', a.request_ref, 'entity', p_entity, 'field', p_field, 'record', p_id));
  if first then
    insert into public.notifications (user_id, app, kind, title, body, data, family_id)
    values (a.parent_id, 'parent', 'admin_message', 'Kaydın düzeltildi', 'Destek ekibi, yazılı isteğin üzerine kaydını düzeltti. Talep no: ' || a.request_ref || '. Ayrıntı e-postanda.',
            '{"from": "admin"}'::jsonb, a.family_id);
  end if;
end $$;
revoke execute on function public.admin_support_edit(uuid, text, uuid, text, text, text, boolean, text) from public, anon;
grant execute on function public.admin_support_edit(uuid, text, uuid, text, text, text, boolean, text) to authenticated;

-- Panel düğmeleri bununla çizer: hangi alan düzeltilebilir
create or replace function public.admin_support_fields()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  return (select jsonb_agg(jsonb_build_object('entity', x.entity, 'field', x.field, 'type', x.typ, 'nullable', x.nullable)) from public.support_edit_fields() x);
end $$;
revoke execute on function public.admin_support_fields() from public, anon;
grant execute on function public.admin_support_fields() to authenticated;

-- 3 yılı dolan erişim ve düzeltme kayıtları (her gece 04.23, Türkiye)
do $$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('support-access-prune', '23 1 * * *', $c$select public.support_access_prune()$c$);
  end if;
end $$;

-- KVKK veri dökümü (data_export_of): destek ekibinin görüntülemeleri ve yazılı istekle yaptığı düzeltmeler (bir kez eklenir)
do $$
declare
  d text := pg_get_functiondef('public.data_export_of(uuid)'::regprocedure);
  anchor text := E'\n  return out;\nend';
  addition text := $a$
  -- destek ekibinin görüntülemeleri ve yazılı istekle yaptığı düzeltmeler
  out := out || jsonb_build_object('destek_duzeltmeleri', jsonb_build_object(
    'goruntulemeler', coalesce((select jsonb_agg(jsonb_build_object('talep', s.request_ref, 'zaman', s.opened_at) order by s.opened_at)
                                  from public.support_access s where s.family_id = fam), '[]'),
    'duzeltmeler', coalesce((select jsonb_agg(jsonb_build_object('talep', e.request_ref, 'kayit', e.entity, 'alan', e.field, 'eski', e.old_value, 'yeni', e.new_value,
                                                                'zaman', e.edited_at) order by e.id) from public.support_edits e where e.parent_id = p_user), '[]'),
    'diger_ebeveynin_istegiyle', (select count(*) from public.support_edits e where e.family_id = fam and e.parent_id <> p_user)));$a$;
begin
  if position('destek_duzeltmeleri' in d) > 0 then return; end if;
  if (length(d) - length(replace(d, anchor, ''))) <> length(anchor) then
    raise exception 'data_export_of beklenen biçimde değil; elle güncellenmeli';
  end if;
  execute replace(d, anchor, addition || anchor);
end $$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 5/9 20261225120000_clinician_grants.sql ====
-- =====================================================================
-- Panel: uzmanın süreli izniyle uzman kaydı (KAPALI gelir)
-- Kullanıcı isteği 24 Aralık 2026 (plan: https://claude.ai/artifact/1yL5g3P6Pey14H4gvat1g4, karar 2, önerilen seçenek A).
-- Kural (sozlesme/admin.md "Uzman kaydına süreli izin"):
--   * İzni kaydı YAZAN uzman verir (klinik sahibi değil), Moyo Mercek'teki düğmeyle, tek kayıt için, 72 saat; istediği an geri alır.
--   * Düzeltme ayrıca seçilir ve içeriği uzmanın kayıtlı adresinden doğrulanmış e-postayla yazılı gelir. Aileye gönderilmiş rapor yalnız okunur.
--   * Her açılış ve düzeltme denetim kaydında (içerik yazılmaz) ve uzmanın kendi listesinde görünür.
-- Bölüm app_config.panel_access.clinician ve legal_ready ikisi de true olmadan çalışmaz.
-- Önce 20261225110000_support_access.sql. Tekrar çalıştırılabilir. Test: supabase/test/test_clinician_grants.sql
-- =====================================================================

create table if not exists public.clinic_support_grants (
  id           uuid primary key default gen_random_uuid(),
  clinic_id    uuid not null references public.clinics (id) on delete cascade,
  clinician_id uuid not null references auth.users (id) on delete cascade,
  kind         text not null check (kind in ('note', 'session', 'report')),
  record_id    uuid not null,
  can_edit     boolean not null default false,
  request_id   uuid references public.support_requests (id) on delete set null,
  request_ref  text not null,
  granted_at   timestamptz not null default now(),
  expires_at   timestamptz not null default now() + interval '72 hours',
  revoked_at   timestamptz,
  viewed_at    timestamptz,
  constraint clinic_support_grants_report_view check (kind <> 'report' or not can_edit)
);
create index if not exists clinic_support_grants_mine_idx on public.clinic_support_grants (clinician_id, granted_at desc);
alter table public.clinic_support_grants enable row level security;
revoke all on public.clinic_support_grants from anon, authenticated;

-- Düzeltme defteri: yalnız eklenir, 3 yıl; kayıt ya da klinik silinince değerler boşalır
create table if not exists public.clinic_support_edits (
  id           bigint generated always as identity primary key,
  grant_id     uuid,
  clinic_id    uuid,
  clinician_id uuid,
  kind         text not null,
  record_id    uuid,
  field        text not null,
  old_value    text,
  new_value    text,
  request_ref  text not null,
  reason       text not null check (char_length(reason) between 3 and 500),
  admin_id     uuid not null,
  edited_at    timestamptz not null default now()
);
create index if not exists clinic_support_edits_record_idx on public.clinic_support_edits (record_id);
alter table public.clinic_support_edits enable row level security;
revoke all on public.clinic_support_edits from anon, authenticated;
drop trigger if exists clinic_support_edits_append_only on public.clinic_support_edits;
create trigger clinic_support_edits_append_only before update or delete on public.clinic_support_edits for each row execute function public.support_edits_locked();

create or replace function public.clinic_support_edits_wipe()
returns trigger language plpgsql security definer set search_path = '' as $$
declare rid uuid := case tg_table_name when 'clinic_session_records' then (to_jsonb(old) ->> 'session_id')::uuid else (to_jsonb(old) ->> 'id')::uuid end;
begin
  perform set_config('moyo.support_edits_maintenance', 'on', true);
  update public.clinic_support_edits set old_value = null, new_value = null, record_id = null, grant_id = null, clinic_id = null, clinician_id = null, reason = 'Kayıt silindi'
   where case when tg_table_name = 'clinics' then clinic_id = rid else record_id = rid end;
  perform set_config('moyo.support_edits_maintenance', '', true);
  return null;
end $$;
revoke execute on function public.clinic_support_edits_wipe() from public, anon, authenticated;
drop trigger if exists clinic_notes_support_wipe on public.clinic_notes;
create trigger clinic_notes_support_wipe after delete on public.clinic_notes for each row execute function public.clinic_support_edits_wipe();
drop trigger if exists clinic_session_records_support_wipe on public.clinic_session_records;
create trigger clinic_session_records_support_wipe after delete on public.clinic_session_records for each row execute function public.clinic_support_edits_wipe();
drop trigger if exists clinics_support_wipe on public.clinics;
create trigger clinics_support_wipe after delete on public.clinics for each row execute function public.clinic_support_edits_wipe();

-- "Destek tarafından düzeltildi" işareti (Moyo Mercek yazar)
alter table public.clinic_notes add column if not exists support_edited_at timestamptz;
alter table public.clinic_session_records add column if not exists support_edited_at timestamptz;

-- Kaydı yazan uzman ve kliniği (kayıt yoksa ya da yazanı boşsa satır yok)
create or replace function public.clinic_record_author(p_kind text, p_record uuid)
returns table (author uuid, clinic uuid) language sql stable security definer set search_path = '' as $$
  select x.author, x.clinic from (
    select n.author_id as author, n.clinic_id as clinic from public.clinic_notes n where p_kind = 'note' and n.id = p_record
    union all select s.author_id, s.clinic_id from public.clinic_session_records s where p_kind = 'session' and s.session_id = p_record
    union all select r.sent_by, r.clinic_id from public.clinic_shared_reports r where p_kind = 'report' and r.id = p_record) x
   where x.author is not null and exists (select 1 from public.clinicians c where c.id = x.author and c.clinic_id = x.clinic)
$$;
revoke execute on function public.clinic_record_author(text, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------- Moyo Mercek (uzman)
create or replace function public.support_grant_create(p_ref text, p_kind text, p_record uuid, p_edit boolean default false)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); r public.support_requests%rowtype; w record; gid uuid;
begin
  if me is null then raise exception 'Giriş yapman gerekiyor' using errcode = '42501'; end if;
  perform public.panel_gate('clinician');
  if p_kind is null or p_kind not in ('note', 'session', 'report') then raise exception 'Geçersiz kayıt türü'; end if;
  select * into w from public.clinic_record_author(p_kind, p_record);
  if not found or w.author <> me then raise exception 'İzni yalnız kaydı yazan uzman verebilir' using errcode = '42501', hint = 'not_author'; end if;
  if p_kind = 'report' and coalesce(p_edit, false) then raise exception 'Aileye gönderilmiş rapor düzeltilemez; yalnız görüntüleme izni verilebilir'; end if;
  select * into r from public.support_requests where ref = upper(btrim(coalesce(p_ref, '')));
  if not found or r.status = 'spam' or lower(btrim(r.email)) is distinct from (select lower(u.email::text) from auth.users u where u.id = me) then
    raise exception 'Bu numarada, hesabının e-posta adresinden açılmış bir destek talebi yok' using errcode = 'P0001', hint = 'request_not_found';
  end if;
  update public.clinic_support_grants set revoked_at = now()
   where clinician_id = me and kind = p_kind and record_id = p_record and revoked_at is null and expires_at > now();
  insert into public.clinic_support_grants (clinic_id, clinician_id, kind, record_id, can_edit, request_id, request_ref)
  values (w.clinic, me, p_kind, p_record, coalesce(p_edit, false), r.id, r.ref) returning id into gid;
  return gid;
end $$;
revoke execute on function public.support_grant_create(text, text, uuid, boolean) from public, anon;
grant execute on function public.support_grant_create(text, text, uuid, boolean) to authenticated;

-- Geri alma ve liste bölüm kapansa da çalışır: uzman iznini her zaman görür ve geri alabilir
create or replace function public.support_grant_revoke(p_grant uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.clinic_support_grants set revoked_at = now() where id = p_grant and clinician_id = auth.uid() and revoked_at is null;
  if not found then raise exception 'İzin bulunamadı'; end if;
end $$;
revoke execute on function public.support_grant_revoke(uuid) from public, anon;
grant execute on function public.support_grant_revoke(uuid) to authenticated;

create or replace function public.support_grants_mine()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'kind', g.kind, 'record_id', g.record_id, 'can_edit', g.can_edit, 'ref', g.request_ref,
           'granted_at', g.granted_at, 'expires_at', g.expires_at, 'revoked_at', g.revoked_at, 'viewed_at', g.viewed_at,
           'active', g.revoked_at is null and g.expires_at > now(),
           'edits', coalesce((select jsonb_agg(jsonb_build_object('field', e.field, 'old', e.old_value, 'new', e.new_value, 'at', e.edited_at) order by e.id)
                                from public.clinic_support_edits e where e.grant_id = g.id), '[]'::jsonb)) order by g.granted_at desc, g.revoked_at desc nulls first), '[]'::jsonb)
    from public.clinic_support_grants g where g.clinician_id = auth.uid()
$$;
revoke execute on function public.support_grants_mine() from public, anon;
grant execute on function public.support_grants_mine() to authenticated;

-- ---------------------------------------------------------------- panel (yalnız owner)
create or replace function public.clinic_grant_of(p_grant uuid)
returns public.clinic_support_grants language plpgsql stable security definer set search_path = '' as $$
declare g public.clinic_support_grants%rowtype;
begin
  perform public.admin_require(array['owner']);
  perform public.panel_gate('clinician');
  select * into g from public.clinic_support_grants where id = p_grant;
  if not found or g.revoked_at is not null or g.expires_at <= now()
     or not exists (select 1 from public.clinic_record_author(g.kind, g.record_id) w where w.author = g.clinician_id and w.clinic = g.clinic_id) then
    raise exception 'Uzmanın izni yok ya da süresi doldu' using errcode = 'P0001', hint = 'grant_expired';
  end if;
  return g;
end $$;
revoke execute on function public.clinic_grant_of(uuid) from public, anon, authenticated;

create or replace function public.admin_clinic_grants(p_ref text default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  perform public.panel_gate('clinician');
  return coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'kind', g.kind, 'can_edit', g.can_edit, 'ref', g.request_ref, 'clinic_id', g.clinic_id,
           'clinic', k.name, 'clinician', c.name, 'granted_at', g.granted_at, 'expires_at', g.expires_at, 'viewed_at', g.viewed_at) order by g.granted_at desc)
    from public.clinic_support_grants g join public.clinics k on k.id = g.clinic_id join public.clinicians c on c.id = g.clinician_id
   where g.revoked_at is null and g.expires_at > now() and (p_ref is null or g.request_ref = upper(btrim(p_ref)))), '[]'::jsonb);
end $$;
revoke execute on function public.admin_clinic_grants(text) from public, anon;
grant execute on function public.admin_clinic_grants(text) to authenticated;

create or replace function public.admin_clinic_record(p_grant uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare g public.clinic_support_grants%rowtype; res jsonb; mail text;
begin
  g := public.clinic_grant_of(p_grant);
  res := case g.kind
    when 'note' then (select jsonb_build_object('body', n.body, 'at', n.created_at) from public.clinic_notes n where n.id = g.record_id)
    when 'session' then (select jsonb_build_object('observation', s.observation, 'worked', s.worked, 'next_step', s.next_step, 'at', s.updated_at)
                           from public.clinic_session_records s where s.session_id = g.record_id)
    else (select jsonb_build_object('title', r.title, 'period_start', r.period_start, 'period_end', r.period_end, 'content', r.content, 'at', r.created_at)
            from public.clinic_shared_reports r where r.id = g.record_id) end;
  update public.clinic_support_grants set viewed_at = coalesce(viewed_at, now()) where id = g.id;
  perform public.admin_log(auth.uid(), 'clinician_record.view', 'clinic', g.clinic_id::text, p_reason, null,
                           jsonb_build_object('ref', g.request_ref, 'kind', g.kind, 'record', g.record_id, 'grant', g.id));
  select u.email::text into mail from auth.users u where u.id = g.clinician_id;
  return jsonb_build_object('id', g.id, 'kind', g.kind, 'can_edit', g.can_edit, 'ref', g.request_ref, 'expires_at', g.expires_at,
                            'written_at', public.support_edit_state(g.request_id, mail) -> 'written_at', 'record', res);
end $$;
revoke execute on function public.admin_clinic_record(uuid, text) from public, anon;
grant execute on function public.admin_clinic_record(uuid, text) to authenticated;

create or replace function public.admin_clinic_record_edit(p_grant uuid, p_field text, p_old text, p_new text, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare g public.clinic_support_grants%rowtype; tbl text; pk text; cur text; val text := nullif(btrim(coalesce(p_new, '')), ''); mail text;
begin
  g := public.clinic_grant_of(p_grant);
  if not g.can_edit then raise exception 'Uzman yalnız görüntüleme izni verdi'; end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Gerekçe yaz (en az 3 harf)'; end if;
  if g.kind = 'note' and p_field = 'body' then tbl := 'clinic_notes'; pk := 'id';
  elsif g.kind = 'session' and p_field in ('observation', 'worked', 'next_step') then tbl := 'clinic_session_records'; pk := 'session_id';
  else raise exception 'Bu alan destekten düzeltilemez'; end if;
  if val is null and g.kind = 'note' then raise exception 'Bu alan boş bırakılamaz'; end if;
  select u.email::text into mail from auth.users u where u.id = g.clinician_id;
  if public.support_edit_state(g.request_id, mail) ->> 'written_at' is null then
    raise exception 'Düzeltmenin içeriği, uzmanın kayıtlı adresinden doğrulanmış e-posta olarak gelmeli' using errcode = 'P0001', hint = 'needs_email';
  end if;
  execute format('select x.%I from public.%I x where x.%I = $1 for update', p_field, tbl, pk) into cur using g.record_id;
  if coalesce(cur, '') is distinct from coalesce(p_old, '') then raise exception 'Kayıt arada değişti; sayfayı yenile' using errcode = 'P0001', hint = 'edit_conflict'; end if;
  if coalesce(cur, '') = coalesce(val, '') then raise exception 'Değer aynı; değişiklik yok'; end if;
  execute format('update public.%I set %I = $1, support_edited_at = now() where %I = $2', tbl, p_field, pk) using val, g.record_id;
  insert into public.clinic_support_edits (grant_id, clinic_id, clinician_id, kind, record_id, field, old_value, new_value, request_ref, reason, admin_id)
  values (g.id, g.clinic_id, g.clinician_id, g.kind, g.record_id, p_field, cur, val, g.request_ref, left(btrim(p_reason), 500), auth.uid());
  perform public.admin_log(auth.uid(), 'clinician_record.edit', 'clinic', g.clinic_id::text, p_reason, null,
                           jsonb_build_object('ref', g.request_ref, 'kind', g.kind, 'field', p_field, 'record', g.record_id, 'grant', g.id));
  insert into public.notifications (user_id, app, kind, title, body, data)
  values (g.clinician_id, 'clinic', 'admin_message', 'Kaydın düzeltildi', 'Destek ekibi, iznin ve yazılı isteğin üzerine bir kaydını düzeltti. Talep no: ' || g.request_ref || '.', '{"from": "admin"}'::jsonb);
end $$;
revoke execute on function public.admin_clinic_record_edit(uuid, text, text, text, text) from public, anon;
grant execute on function public.admin_clinic_record_edit(uuid, text, text, text, text) to authenticated;

-- 3 yıl kuralı bu tabloları da kapsar
create or replace function public.support_access_prune()
returns integer language plpgsql security definer set search_path = '' as $$
declare n integer := 0; k integer; q text;
begin
  perform set_config('moyo.support_edits_maintenance', 'on', true);
  foreach q in array array['support_edits', 'clinic_support_edits'] loop
    execute format('delete from public.%I where edited_at < now() - interval ''3 years''', q);
    get diagnostics k = row_count; n := n + k;
  end loop;
  perform set_config('moyo.support_edits_maintenance', '', true);
  delete from public.support_access where opened_at < now() - interval '3 years';
  get diagnostics k = row_count; n := n + k;
  delete from public.clinic_support_grants where granted_at < now() - interval '3 years';
  get diagnostics k = row_count; n := n + k;
  return n;
end $$;
revoke execute on function public.support_access_prune() from public, anon, authenticated;
grant execute on function public.support_access_prune() to service_role;

-- KVKK veri dökümü (data_export_of): uzmanın desteğe verdiği süreli izinler (bir kez eklenir)
do $$
declare
  d text := pg_get_functiondef('public.data_export_of(uuid)'::regprocedure);
  anchor text := E'\n  return out;\nend';
  addition text := $a$
  -- uzmanın desteğe verdiği süreli izinler
  out := out || jsonb_build_object('destek_izinleri', coalesce((select jsonb_agg(jsonb_build_object('talep', g.request_ref, 'tur', g.kind, 'duzeltme', g.can_edit,
      'verildi', g.granted_at, 'bitis', g.expires_at, 'geri_alindi', g.revoked_at, 'acildi', g.viewed_at,
      'duzeltmeler', (select count(*) from public.clinic_support_edits e where e.grant_id = g.id)) order by g.granted_at)
    from public.clinic_support_grants g where g.clinician_id = p_user), '[]'));$a$;
begin
  if position('destek_izinleri' in d) > 0 then return; end if;
  if (length(d) - length(replace(d, anchor, ''))) <> length(anchor) then
    raise exception 'data_export_of beklenen biçimde değil; elle güncellenmeli';
  end if;
  execute replace(d, anchor, addition || anchor);
end $$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 6/9 20261225130000_panel_options.sql ====
-- =====================================================================
-- Panel: karar bekleyen seçenekler (KAPALI gelir)
-- Oguz, 25 Aralık 2026: iki kararın A ve B hâli de geliştirilsin, seçimi sonra yapacak.
-- A hâlleri panel_access bölümleridir (110000, 120000). B hâlleri burada ayrı ayrı durur:
--   children          1B çocuk bazında kimlikli liste      (20261225140000_option_children.sql)
--   clinician_direct  2B uzman kaydını uzman izni olmadan  (20261225150000_option_clinician_direct.sql)
-- Her seçeneğin KENDİ yasal metni vardır: panel_access.legal_ready tek başına B'yi açmaz; seçeneğin "legal" işareti de gerekir.
-- "legal" yalnız o seçeneğin metnini yayımlayan SQL'de true olur; panelden konamaz.
-- Seçilmeyen seçeneğin dosyası uygulanmaz, dalı kapatılır. Tekrar çalıştırılabilir.
-- =====================================================================
insert into public.app_config (key, value) values ('panel_options', '{}'::jsonb) on conflict (key) do nothing;

create or replace function public.panel_option_legal(p_key text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select (a.value -> 'legal_ready') = 'true'::jsonb and (o.value -> p_key -> 'legal') = 'true'::jsonb
                     from public.app_config a, public.app_config o where a.key = 'panel_access' and o.key = 'panel_options'), false)
$$;
revoke execute on function public.panel_option_legal(text) from public, anon, authenticated;

create or replace function public.panel_option_open(p_key text)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.panel_option_legal(p_key) and coalesce((select (o.value -> p_key -> 'on') = 'true'::jsonb from public.app_config o where o.key = 'panel_options'), false)
$$;
revoke execute on function public.panel_option_open(text) from public, anon, authenticated;

create or replace function public.panel_option_gate(p_key text)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.panel_option_open(p_key) then
    raise exception 'Bu seçenek kapalı: kendi yasal metni yayımlanınca açılır' using errcode = 'P0001', hint = 'legal_pending';
  end if;
end $$;
revoke execute on function public.panel_option_gate(text) from public, anon, authenticated;

create or replace function public.admin_panel_options()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  return coalesce((select jsonb_object_agg(k, jsonb_build_object('legal', public.panel_option_legal(k), 'on', public.panel_option_open(k)))
                     from public.app_config c cross join lateral jsonb_object_keys(c.value) k where c.key = 'panel_options'), '{}'::jsonb);
end $$;
revoke execute on function public.admin_panel_options() from public, anon;
grant execute on function public.admin_panel_options() to authenticated;

create or replace function public.admin_panel_option_set(p_key text, p_on boolean, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); v jsonb;
begin
  select value into v from public.app_config where key = 'panel_options' for update;
  if p_key is null or p_on is null or not coalesce(v ? p_key, false) then raise exception 'Geçersiz istek'; end if;
  if p_on and not public.panel_option_legal(p_key) then
    raise exception 'Bu seçeneğin yasal metni yayımlanmadan açılamaz' using errcode = 'P0001', hint = 'legal_pending';
  end if;
  update public.app_config set value = jsonb_set(v, array[p_key, 'on'], to_jsonb(p_on)), updated_at = now() where key = 'panel_options';
  perform public.admin_log(me, 'panel_option.set', 'config', 'panel_options.' || p_key, p_reason, jsonb_build_object('on', v -> p_key -> 'on'), jsonb_build_object('on', p_on));
end $$;
revoke execute on function public.admin_panel_option_set(text, boolean, text) from public, anon;
grant execute on function public.admin_panel_option_set(text, boolean, text) to authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 7/9 20261225140000_option_children.sql ====
-- =====================================================================
-- Seçenek 1B: çocuk bazında kimlikli analiz (KAPALI gelir; karar Oguz'da)
-- Kurallar (sozlesme/admin.md "Karar bekleyen seçenekler"):
--   * Yalnız ebeveynin o çocuk için verdiği AYRI açık rıza geçerliyken; metin sürümü güncel olmalı. Rızasız çocuk hiç okunmaz, sayısı bile yalnız toplamda görünür.
--   * Ailedeki her ebeveyn ayrı ayrı izin verir; biri vermezse ya da geri alırsa çocuk listede yoktur. Geri alma her zaman çalışır ve anında geçerlidir: sonuç saklanmaz.
--   * Okunan: rutin tamamlama, "Yapamam", bekleyen onay, ebeveynin davranış günlüğünün SAYISI. Okunmayan: her türlü yazı, ses, fotoğraf, mesaj,
--     tanışma yanıtları, davranış takibi (uzmanla ilgili), uzman kaydı ve uzman bağlantısı.
--   * Puan, tanı, risk derecesi yok. Tanıtım, fiyat ya da erişim farkı için kullanılmaz; dışa aktarma yok.
-- Önce 20261225130000_panel_options.sql. Tekrar çalıştırılabilir. Test: supabase/test/test_option_children.sql
-- =====================================================================
-- version: yayımlanan rıza metninin sürümü; yayın SQL'i "legal" ile birlikte yazar
update public.app_config set value = '{"children": {"legal": false, "on": false, "version": null}}'::jsonb || value where key = 'panel_options';

create table if not exists public.child_analysis_consents (
  id            bigint generated always as identity primary key,
  user_id       uuid not null references auth.users (id) on delete cascade,
  child_id      uuid not null references public.children (id) on delete cascade,
  granted       boolean not null,
  text_version  text not null check (text_version ~ '^cocuk-analiz-v[0-9]{1,3}$'),
  platform      text check (platform in ('ios', 'android', 'web')),
  created_at    timestamptz not null default now()
);
create index if not exists child_analysis_consents_last on public.child_analysis_consents (child_id, user_id, id desc);
alter table public.child_analysis_consents enable row level security;
revoke all on public.child_analysis_consents from anon, authenticated;

create or replace function public.child_analysis_consents_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' and (not exists (select 1 from auth.users where id = old.user_id)
                           or not exists (select 1 from public.children where id = old.child_id)) then return old; end if;
  raise exception 'İzin kaydı değiştirilemez';
end $$;
revoke execute on function public.child_analysis_consents_guard() from public, anon, authenticated;
drop trigger if exists child_analysis_consents_guard on public.child_analysis_consents;
create trigger child_analysis_consents_guard before update or delete on public.child_analysis_consents for each row execute function public.child_analysis_consents_guard();
drop trigger if exists child_analysis_consents_no_truncate on public.child_analysis_consents;
create trigger child_analysis_consents_no_truncate before truncate on public.child_analysis_consents for each statement execute function public.child_analysis_consents_guard();

create or replace function public.child_analysis_version()
returns text language sql stable security definer set search_path = '' as $$
  select case when public.panel_option_legal('children') then (select value -> 'children' ->> 'version' from public.app_config where key = 'panel_options') end
$$;
revoke execute on function public.child_analysis_version() from public, anon, authenticated;

-- Rızası geçerli çocuklar: ailedeki HER ebeveynin son kaydı güncel metne onay (Açık Rıza Metinleri 4.1). Biri vermediyse ya da geri aldıysa çocuk yok.
create or replace function public.child_analysis_children()
returns table (child_id uuid, family_id uuid) language sql stable security definer set search_path = '' as $$
  select c.id, c.family_id from public.children c
   where public.child_analysis_version() is not null and not public.is_internal('family', c.family_id)
     and exists (select 1 from public.profiles p where p.family_id = c.family_id)
     and not exists (select 1 from public.profiles p where p.family_id = c.family_id
           and not coalesce((select x.granted and x.text_version = public.child_analysis_version() from public.child_analysis_consents x
                              where x.user_id = p.id and x.child_id = c.id order by x.id desc limit 1), false))
$$;
revoke execute on function public.child_analysis_children() from public, anon, authenticated;

-- ---------------------------------------------------------------- Moyo (ebeveyn)
create or replace function public.child_analysis_consent()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := auth.uid(); fam uuid := public.my_family_id();
begin
  if uid is null or fam is null then raise exception 'Yalnız ebeveyn' using errcode = '42501'; end if;
  return jsonb_build_object('available', public.child_analysis_version() is not null, 'version', public.child_analysis_version(),
    'children', coalesce((select jsonb_agg(jsonb_build_object('child_id', l.child_id, 'version', l.text_version, 'at', l.created_at,
        'active', exists (select 1 from public.child_analysis_children() k where k.child_id = l.child_id)) order by l.id)
      from (select distinct on (c.child_id) c.* from public.child_analysis_consents c join public.children k on k.id = c.child_id and k.family_id = fam
             where c.user_id = uid order by c.child_id, c.id desc) l where l.granted), '[]'::jsonb));
end $$;
revoke execute on function public.child_analysis_consent() from public, anon;
grant execute on function public.child_analysis_consent() to authenticated;

create or replace function public.child_analysis_consent_set(p_child uuid, p_on boolean, p_version text default null, p_platform text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); fam uuid := public.my_family_id(); cur record;
begin
  if uid is null or fam is null then raise exception 'Yalnız ebeveyn' using errcode = '42501'; end if;
  if p_on is null then raise exception 'Geçersiz seçim'; end if;
  if not exists (select 1 from public.children c where c.id = p_child and c.family_id = fam) then raise exception 'Çocuk bulunamadı' using errcode = '42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended('child_analysis:' || uid::text || ':' || p_child::text, 0));
  select x.granted, x.text_version into cur from public.child_analysis_consents x where x.user_id = uid and x.child_id = p_child order by x.id desc limit 1;
  if p_on then
    if public.child_analysis_version() is null then raise exception 'Bu ayar şu an kullanılamıyor'; end if;
    if p_version is distinct from public.child_analysis_version() then raise exception 'İzin metni değişti; sayfayı yenile' using errcode = 'P0001', hint = 'version_changed'; end if;
    if cur.granted is not true or cur.text_version <> p_version then
      insert into public.child_analysis_consents (user_id, child_id, granted, text_version, platform) values (uid, p_child, true, p_version, p_platform);
    end if;
  elsif cur.granted is not false then   -- hiç vermemiş ebeveynin "hayır"ı da yazılır
    if cur.text_version is not null or public.child_analysis_version() is not null then
      insert into public.child_analysis_consents (user_id, child_id, granted, text_version, platform)
      values (uid, p_child, false, coalesce(cur.text_version, public.child_analysis_version()), p_platform);
    end if;
  end if;
  return public.child_analysis_consent();
end $$;
revoke execute on function public.child_analysis_consent_set(uuid, boolean, text, text) from public, anon;
grant execute on function public.child_analysis_consent_set(uuid, boolean, text, text) to authenticated;

-- ---------------------------------------------------------------- hesap (yalnız rızalı çocuklar; hiçbir yerde saklanmaz)
create or replace function public.child_analysis_facts()
returns table (child_id uuid, family_id uuid, planned integer, done integer, planned_prev integer, done_prev integer, declined integer, answered integer,
               waiting integer, behaviors integer, behaviors_prev integer, last_done date)
language sql stable security definer set search_path = '' as $$
  with t as (select (now() at time zone 'Europe/Istanbul')::date as d), k as materialized (select * from public.child_analysis_children()),
  occ as (
    select k.child_id, g.d::date > t.d - 29 as cur, count(*)::integer as planned, count(*) filter (where c.status in ('pending', 'approved'))::integer as done
      from k cross join t join public.task_assignments a on a.child_id = k.child_id join public.tasks s on s.id = a.task_id
      cross join lateral generate_series(greatest(t.d - 56, s.start_date, (s.created_at at time zone 'Europe/Istanbul')::date)::timestamp,
                                         least(t.d - 1, coalesce(s.end_date, t.d - 1))::timestamp, interval '1 day') g(d)
      left join public.completions c on c.task_id = s.id and c.child_id = k.child_id and c.date = g.d::date
     where public.task_occurs_on(s, g.d::date) group by 1, 2),
  cmp as (
    select k.child_id, count(*) filter (where c.status = 'declined' and c.date > t.d - 29)::integer as declined, count(*) filter (where c.date > t.d - 29)::integer as answered,
           count(*) filter (where c.status = 'pending' and c.child_done_at < now() - interval '48 hours')::integer as waiting,
           max(c.date) filter (where c.status in ('pending', 'approved')) as last_done
      from k cross join t join public.completions c on c.child_id = k.child_id and c.date > t.d - 84 group by 1),   -- metin: yalnız son 12 hafta
  beh as (
    select k.child_id, count(*) filter (where e.occurred_at >= now() - interval '28 days')::integer as n,
           count(*) filter (where e.occurred_at < now() - interval '28 days' and e.occurred_at >= now() - interval '56 days')::integer as prev
      from k join public.abc_events e on e.child_id = k.child_id and e.family_id = k.family_id group by 1)
  select k.child_id, k.family_id, coalesce(o.planned, 0), coalesce(o.done, 0), coalesce(p.planned, 0), coalesce(p.done, 0), coalesce(cmp.declined, 0), coalesce(cmp.answered, 0),
         coalesce(cmp.waiting, 0), coalesce(beh.n, 0), coalesce(beh.prev, 0), cmp.last_done
    from k left join occ o on o.child_id = k.child_id and o.cur left join occ p on p.child_id = k.child_id and not p.cur
           left join cmp on cmp.child_id = k.child_id left join beh on beh.child_id = k.child_id
$$;
revoke execute on function public.child_analysis_facts() from public, anon, authenticated;

-- Listeler: bir çocuk birden çok listede olabilir. Eşikler ekranda yazar; derece ya da puan üretilmez.
create or replace function public.child_analysis_lists()
returns table (ord integer, key text, label text, meaning text, action text) language sql immutable set search_path = '' as $$
  values (1, 'rate_drop', 'Tamamlaması düşen', 'Son 28 günde oran, önceki 28 güne göre en az 20 puan düştü (iki dönemde de en az 10 planlı rutin)', 'Rutin sayısını ve saatini gözden geçirmeyi öner; açık destek talebi varsa öne al.'),
         (2, 'low_rate', 'Az tamamlanan', 'Son 28 günde planlı rutinlerin yarısından azı yapıldı (en az 14 planlı rutin)', 'Daha az ve daha kısa rutinle başlamayı öner.'),
         (3, 'declined', '"Yapamam" çok olan', 'Yanıtların en az dörtte biri "Yapamam" (en az 8 yanıt)', 'Rutinin zorluğunu düşürmeyi ya da adımlara bölmeyi öner.'),
         (4, 'waiting', 'Onay bekleyen', 'En az 5 "Yaptım" 48 saatten uzun süredir onay bekliyor', 'Ebeveyne onay hatırlatmasının ulaşıp ulaşmadığına bak.'),
         (5, 'behavior_up', 'Davranış kaydı artan', 'Ebeveynin günlüğünde son 28 günde önceki döneme göre en az 3 kayıt ve %50 artış', 'Kayıt sayısı artmış olabilir, davranış artmamış olabilir. Yalnız destek isterse yardım et.'),
         (6, 'quiet', 'Rutini duran', 'Planlı rutini var, 14 gündür hiçbiri yapılmadı', 'Cihaz bağlantısını ve bildirimleri kontrol et.'),
         (7, 'steady', 'Düzenli giden', 'Son 28 günde planlı rutinlerin en az %80''i yapıldı (en az 14 planlı rutin)', 'Neyin işe yaradığını öğrenmek için görüş iste.')
$$;
revoke execute on function public.child_analysis_lists() from public, anon, authenticated;

create or replace function public.child_analysis_members(p_key text)
returns setof uuid language sql stable security definer set search_path = '' as $$
  select f.child_id from public.child_analysis_facts() f
   where case p_key
     when 'rate_drop' then f.planned >= 10 and f.planned_prev >= 10 and f.done::numeric / f.planned <= f.done_prev::numeric / f.planned_prev - 0.20
     when 'low_rate' then f.planned >= 14 and f.done::numeric / f.planned < 0.5
     when 'declined' then f.answered >= 8 and f.declined::numeric / f.answered >= 0.25
     when 'waiting' then f.waiting >= 5
     when 'behavior_up' then f.behaviors >= f.behaviors_prev + 3 and f.behaviors >= f.behaviors_prev * 1.5
     when 'quiet' then f.planned >= 14 and coalesce(f.last_done < (now() at time zone 'Europe/Istanbul')::date - 14, true)
     when 'steady' then f.planned >= 14 and f.done::numeric / f.planned >= 0.8
     else false end
$$;
revoke execute on function public.child_analysis_members(text) from public, anon, authenticated;

-- ---------------------------------------------------------------- panel (yalnız owner)
create or replace function public.admin_children_lists()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  perform public.panel_option_gate('children');
  return jsonb_build_object('consented', (select count(*) from public.child_analysis_children()),
    'children', (select count(*) from public.children c where not public.is_internal('family', c.family_id)),
    'lists', (select jsonb_agg(jsonb_build_object('key', l.key, 'label', l.label, 'meaning', l.meaning, 'action', l.action,
                                                  'n', (select count(*) from public.child_analysis_members(l.key))) order by l.ord) from public.child_analysis_lists() l));
end $$;
revoke execute on function public.admin_children_lists() from public, anon;
grant execute on function public.admin_children_lists() to authenticated;

create or replace function public.admin_children_list(p_key text, p_reason text, p_limit integer default 50, p_offset integer default 0)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); lim integer := least(greatest(coalesce(p_limit, 50), 1), 100); off integer := greatest(coalesce(p_offset, 0), 0); res jsonb;
begin
  perform public.panel_option_gate('children');
  if not exists (select 1 from public.child_analysis_lists() l where l.key = p_key) then raise exception 'Liste bulunamadı'; end if;
  select jsonb_build_object('total', (select count(*) from public.child_analysis_members(p_key)), 'rows', coalesce((select jsonb_agg(to_jsonb(q)) from (
      select f.child_id, f.family_id, c.name, m.name as family, f.planned, f.done, f.planned_prev, f.done_prev, f.declined, f.answered, f.waiting, f.behaviors, f.behaviors_prev, f.last_done
        from public.child_analysis_facts() f join public.children c on c.id = f.child_id join public.families m on m.id = f.family_id
       where f.child_id in (select public.child_analysis_members(p_key)) order by c.created_at, c.id limit lim offset off) q), '[]'::jsonb)) into res;
  perform public.admin_log(me, 'children.list_view', 'system', 'children:' || p_key, p_reason, null, jsonb_build_object('n', jsonb_array_length(res -> 'rows'), 'offset', off));
  return res;
end $$;
revoke execute on function public.admin_children_list(text, text, integer, integer) from public, anon;
grant execute on function public.admin_children_list(text, text, integer, integer) to authenticated;

-- Tek çocuğun 12 haftalık gidişi
create or replace function public.admin_child_trend(p_child uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); k record; today date := (now() at time zone 'Europe/Istanbul')::date; res jsonb;
begin
  perform public.panel_option_gate('children');
  select * into k from public.child_analysis_children() x where x.child_id = p_child;
  if not found then raise exception 'Bu çocuk için geçerli izin yok' using errcode = 'P0001', hint = 'no_consent'; end if;
  with w as (select g.d::date as wk from generate_series(date_trunc('week', today::timestamp) - interval '11 weeks', date_trunc('week', today::timestamp), interval '1 week') g(d)),
  o as (select date_trunc('week', g.d)::date as wk, count(*) as planned, count(*) filter (where c.status in ('pending', 'approved')) as done, count(*) filter (where c.status = 'declined') as declined
          from public.task_assignments a join public.tasks s on s.id = a.task_id
          cross join lateral generate_series(greatest((select min(wk) from w), s.start_date, (s.created_at at time zone 'Europe/Istanbul')::date)::timestamp,
                                             least(today - 1, coalesce(s.end_date, today - 1))::timestamp, interval '1 day') g(d)
          left join public.completions c on c.task_id = s.id and c.child_id = p_child and c.date = g.d::date
         where a.child_id = p_child and public.task_occurs_on(s, g.d::date) group by 1),
  b as (select date_trunc('week', e.occurred_at at time zone 'Europe/Istanbul')::date as wk, count(*) as n from public.abc_events e where e.child_id = p_child and e.family_id = k.family_id group by 1)
  select jsonb_build_object('child_id', p_child, 'family_id', k.family_id, 'name', (select c.name from public.children c where c.id = p_child),
           'weeks', jsonb_agg(jsonb_build_object('week', w.wk, 'planned', coalesce(o.planned, 0), 'done', coalesce(o.done, 0), 'declined', coalesce(o.declined, 0), 'behaviors', coalesce(b.n, 0)) order by w.wk))
    into res from w left join o on o.wk = w.wk left join b on b.wk = w.wk;
  perform public.admin_log(me, 'children.trend_view', 'family', k.family_id::text, p_reason, null, jsonb_build_object('child', p_child));
  return res;
end $$;
revoke execute on function public.admin_child_trend(uuid, text) from public, anon;
grant execute on function public.admin_child_trend(uuid, text) to authenticated;

-- KVKK veri dökümü (data_export_of): çocuk bazında analiz izinleri (bir kez eklenir)
do $$
declare
  d text := pg_get_functiondef('public.data_export_of(uuid)'::regprocedure);
  anchor text := E'\n  return out;\nend';
  addition text := $a$
  -- çocuk bazında analiz izinleri
  out := out || jsonb_build_object('cocuk_analiz_izinleri', coalesce((select jsonb_agg(jsonb_build_object('child_id', x.child_id, 'verildi', x.granted, 'metin', x.text_version, 'zaman', x.created_at) order by x.id)
    from public.child_analysis_consents x where x.user_id = p_user), '[]'));$a$;
begin
  if position('cocuk_analiz_izinleri' in d) > 0 then return; end if;
  if (length(d) - length(replace(d, anchor, ''))) <> length(anchor) then raise exception 'data_export_of beklenen biçimde değil; elle güncellenmeli'; end if;
  execute replace(d, anchor, addition || anchor);
end $$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 8/9 20261225150000_option_clinician_direct.sql ====
-- =====================================================================
-- Seçenek 2B: uzman kaydını uzmanın izni olmadan, yalnız gerekçeyle açma (KAPALI gelir; karar Oguz'da)
-- Kurallar (sozlesme/admin.md "Karar bekleyen seçenekler"):
--   * Yalnız yayındaki uzman sözleşmesini ve veri işleme ekini onaylamış uzmanın kaydı (önceden verilmiş genel talimat); açma nedeni dört seçenekten biri.
--   * Yalnız owner; en az 15 karakterlik gerekçe; tek kayıt, 30 dakika; günde en çok 20 kayıt. Toplu okuma ve arama yok: liste içeriksizdir.
--   * Kaydı yazan uzmana anında bildirim gider ve açılış kendi listesinde görünür (içerik ve gerekçe yazılmaz).
--   * Düzeltme yalnız kaydı YAZAN uzmanın yazılı isteğiyle: kayıtlı adresinden doğrulanmış e-posta + "bu talebi siz mi gönderdiniz" sorusuna yanıt.
--     Ailenin isteğiyle uzman kaydı değişmez. Aileye gönderilmiş rapor yalnız okunur.
-- Kayıt okuma ve düzeltme 2A'nın denenmiş işlevlerinden geçer (admin_clinic_record, admin_clinic_record_edit); burada yalnız erişimin nasıl açıldığı değişir.
-- Önce 20261225120000_clinician_grants.sql ve 20261225130000_panel_options.sql. Tekrar çalıştırılabilir. Test: supabase/test/test_option_clinician_direct.sql
-- =====================================================================
update public.app_config set value = '{"clinician_direct": {"legal": false, "on": false}}'::jsonb || value where key = 'panel_options';

-- clinician: izni uzman verdi (2A); direct: owner gerekçeyle açtı (2B)
alter table public.clinic_support_grants add column if not exists basis text not null default 'clinician' check (basis in ('clinician', 'direct'));
alter table public.clinic_support_grants add column if not exists admin_id uuid;
-- açma nedeni: sözleşmenin saydığı dört neden (Veri İşleme Eki 6.1-f)
alter table public.clinic_support_grants add column if not exists purpose text check (purpose in ('clinician_request', 'family_request', 'security', 'legal'));
create index if not exists clinic_support_grants_direct_idx on public.clinic_support_grants (granted_at desc) where basis = 'direct';

create or replace function public.clinic_grant_of(p_grant uuid)
returns public.clinic_support_grants language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); g public.clinic_support_grants%rowtype;
begin
  select * into g from public.clinic_support_grants where id = p_grant;
  if g.basis = 'direct' then perform public.panel_option_gate('clinician_direct'); else perform public.panel_gate('clinician'); end if;
  if g.id is null or g.revoked_at is not null or g.expires_at <= now() or (g.basis = 'direct' and g.admin_id is distinct from me)
     or not exists (select 1 from public.clinic_record_author(g.kind, g.record_id) w where w.author = g.clinician_id and w.clinic = g.clinic_id) then
    raise exception '%', case when g.basis = 'direct' then 'Erişimin süresi doldu; yeniden aç' else 'Uzmanın izni yok ya da süresi doldu' end using errcode = 'P0001', hint = 'grant_expired';
  end if;
  return g;
end $$;
revoke execute on function public.clinic_grant_of(uuid) from public, anon, authenticated;

-- Uzman yalnız kendi verdiği izni geri alır; doğrudan açılışı listesinde görür
create or replace function public.support_grant_revoke(p_grant uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.clinic_support_grants set revoked_at = now() where id = p_grant and clinician_id = auth.uid() and basis = 'clinician' and revoked_at is null;
  if not found then raise exception 'İzin bulunamadı'; end if;
end $$;
revoke execute on function public.support_grant_revoke(uuid) from public, anon;
grant execute on function public.support_grant_revoke(uuid) to authenticated;

create or replace function public.support_grants_mine()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'basis', g.basis, 'kind', g.kind, 'record_id', g.record_id, 'can_edit', g.can_edit, 'ref', g.request_ref,
           'granted_at', g.granted_at, 'expires_at', g.expires_at, 'revoked_at', g.revoked_at, 'viewed_at', g.viewed_at,
           'active', g.revoked_at is null and g.expires_at > now(),
           'edits', coalesce((select jsonb_agg(jsonb_build_object('field', e.field, 'old', e.old_value, 'new', e.new_value, 'at', e.edited_at) order by e.id)
                                from public.clinic_support_edits e where e.grant_id = g.id), '[]'::jsonb)) order by g.granted_at desc, g.revoked_at desc nulls first), '[]'::jsonb)
    from public.clinic_support_grants g where g.clinician_id = auth.uid()
$$;
revoke execute on function public.support_grants_mine() from public, anon;
grant execute on function public.support_grants_mine() to authenticated;

-- Doğrudan açılan kayıtta düzeltme, uzmanın onay yanıtı gelmeden yazılamaz (2A'da izin düğmesinin yerine geçer)
create or replace function public.clinic_support_edits_confirmed()
returns trigger language plpgsql security definer set search_path = '' as $$
declare g public.clinic_support_grants%rowtype; mail text;
begin
  select * into g from public.clinic_support_grants where id = new.grant_id;
  if g.basis = 'direct' then
    select u.email::text into mail from auth.users u where u.id = g.clinician_id;
    if public.support_edit_state(g.request_id, mail) ->> 'answered_at' is null then
      raise exception 'Önce "Bu talebi siz mi gönderdiniz?" sorusuna uzmanın kayıtlı adresinden yanıt gelmeli' using errcode = 'P0001', hint = 'needs_confirm';
    end if;
  end if;
  return new;
end $$;
revoke execute on function public.clinic_support_edits_confirmed() from public, anon, authenticated;
drop trigger if exists clinic_support_edits_confirmed on public.clinic_support_edits;
create trigger clinic_support_edits_confirmed before insert on public.clinic_support_edits for each row execute function public.clinic_support_edits_confirmed();

-- Genel talimatı veren uzman: yayındaki sözleşmeyi VE veri işleme ekini onaylamış olmalı. Yeni sürüm yayımlanınca yeniden onay gerekir.
create or replace function public.clinician_direct_allowed(p_clinician uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select count(*) = 2 from public.legal_documents d
   where d.key in ('sozlesme-uzman', 'veri-isleme-eki') and d.status = 'published' and d.version = public.legal_current_version(d.key)
     and exists (select 1 from public.legal_acceptances a where a.user_id = p_clinician and a.doc_key = d.key and a.version = d.version)
$$;
revoke execute on function public.clinician_direct_allowed(uuid) from public, anon, authenticated;

create or replace function public.clinic_record_family(p_kind text, p_record uuid)
returns uuid language sql stable security definer set search_path = '' as $$
  select case p_kind
    when 'note' then (select l.family_id from public.clinic_notes n join public.clinic_links l on l.id = n.link_id where n.id = p_record)
    when 'session' then (select l.family_id from public.clinic_sessions z join public.clinic_links l on l.id = z.link_id where z.id = p_record)
    when 'report' then (select r.family_id from public.clinic_shared_reports r where r.id = p_record) end
$$;
revoke execute on function public.clinic_record_family(text, uuid) from public, anon, authenticated;

-- İçeriksiz liste: tür, tarih, yazan uzman, çocuk
create or replace function public.admin_clinic_record_index(p_family uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); res jsonb;
begin
  perform public.panel_option_gate('clinician_direct');
  select coalesce(jsonb_agg(to_jsonb(q) order by q.at desc), '[]'::jsonb) into res from (
    select x.kind, x.id, x.at, x.child_id, ch.name as child, c.name as clinician, k.name as clinic, public.clinician_direct_allowed(c.id) as accepted from (
      select 'note' as kind, n.id, n.created_at as at, l.child_id, n.author_id as author, n.clinic_id from public.clinic_notes n join public.clinic_links l on l.id = n.link_id where l.family_id = p_family
      union all select 'session', s.session_id, s.updated_at, l.child_id, s.author_id, s.clinic_id
        from public.clinic_session_records s join public.clinic_sessions z on z.id = s.session_id join public.clinic_links l on l.id = z.link_id where l.family_id = p_family
      union all select 'report', r.id, r.created_at, r.child_id, r.sent_by, r.clinic_id from public.clinic_shared_reports r where r.family_id = p_family) x
      join public.clinicians c on c.id = x.author and c.clinic_id = x.clinic_id join public.clinics k on k.id = x.clinic_id left join public.children ch on ch.id = x.child_id
     order by x.at desc limit 200) q;
  perform public.admin_log(me, 'clinician_record.index', 'family', p_family::text, 'Uzman kayıtlarının listesi açıldı', null, jsonb_build_object('n', jsonb_array_length(res)));
  return res;
end $$;
revoke execute on function public.admin_clinic_record_index(uuid) from public, anon;
grant execute on function public.admin_clinic_record_index(uuid) to authenticated;

create or replace function public.admin_clinic_direct_open(p_kind text, p_record uuid, p_purpose text, p_ref text, p_reason text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); w record; r public.support_requests%rowtype; gid uuid; own boolean := false;
begin
  perform public.panel_option_gate('clinician_direct');
  if p_purpose is null or p_purpose not in ('clinician_request', 'family_request', 'security', 'legal') then raise exception 'Açma nedenini seç'; end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 15 then raise exception 'Gerekçeyi açık yaz (en az 15 karakter)'; end if;
  select * into w from public.clinic_record_author(p_kind, p_record);
  if not found then raise exception 'Kayıt bulunamadı'; end if;
  if not public.clinician_direct_allowed(w.author) then
    raise exception 'Bu uzman yeni sözleşmeyi henüz onaylamadı; kaydı açılamaz' using errcode = 'P0001', hint = 'not_accepted';
  end if;
  if nullif(btrim(coalesce(p_ref, '')), '') is not null then
    select * into r from public.support_requests where ref = upper(btrim(p_ref));
    if not found or r.status = 'spam' then raise exception 'Talep bulunamadı: numarayı "D-" ile yaz'; end if;
    own := coalesce(lower(btrim(r.email)) = (select lower(u.email::text) from auth.users u where u.id = w.author), false);
  end if;
  if p_purpose = 'clinician_request' and not own then
    raise exception 'Kaydı yazan uzmanın kendi destek talebinin numarasını yaz' using errcode = 'P0001', hint = 'needs_ref';
  elsif p_purpose = 'family_request' and not exists (select 1 from public.profiles p join auth.users u on u.id = p.id
          where p.family_id = public.clinic_record_family(p_kind, p_record) and lower(u.email::text) = lower(btrim(r.email))) then
    raise exception 'Bu ailenin destek talebinin numarasını yaz' using errcode = 'P0001', hint = 'needs_ref';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('clinic_direct:' || me::text, 0));
  if (select count(*) from public.clinic_support_grants g where g.basis = 'direct' and g.admin_id = me and g.granted_at > now() - interval '24 hours') >= 20 then
    raise exception 'Bir günde en çok 20 uzman kaydı açılabilir' using errcode = 'P0001', hint = 'daily_limit';
  end if;
  -- düzeltme yalnız uzmanın kendi talebinde; gönderilmiş rapor hiç
  insert into public.clinic_support_grants (clinic_id, clinician_id, kind, record_id, can_edit, request_id, request_ref, expires_at, basis, admin_id, purpose)
  values (w.clinic, w.author, p_kind, p_record, p_purpose = 'clinician_request' and p_kind <> 'report', r.id, coalesce(r.ref, ''), now() + interval '30 minutes', 'direct', me, p_purpose)
  returning id into gid;
  perform public.admin_log(me, 'clinician_record.direct_open', 'clinic', w.clinic::text, p_reason, null,
                           jsonb_build_object('ref', r.ref, 'kind', p_kind, 'record', p_record, 'grant', gid, 'purpose', p_purpose));
  insert into public.notifications (user_id, app, kind, title, body, data)
  values (w.author, 'clinic', 'admin_message', 'Destek ekibi bir kaydını açtı',
          case p_kind when 'note' then 'Bir notun ' when 'session' then 'Bir seans kaydın ' else 'Bir raporun ' end
          || case p_purpose when 'clinician_request' then 'destek talebin için' when 'family_request' then 'ailenin destek talebi için'
                            when 'security' then 'güvenlik incelemesi için' else 'kanuni yükümlülük için' end
          || ' 30 dakikalığına görüntülendi' || case when own then '. Talep no: ' || r.ref else '' end || '. Sorun varsa destek@moyoapp.com.tr adresine yaz.',
          '{"from": "admin"}'::jsonb);
  return gid;
end $$;
revoke execute on function public.admin_clinic_direct_open(text, uuid, text, text, text) from public, anon;
grant execute on function public.admin_clinic_direct_open(text, uuid, text, text, text) to authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';

-- ==== 9/9 20261225170000_platform_analysis.sql ====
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

commit;
select 'Tamam: 9 dosyanın hepsi uygulandı' as sonuc;
