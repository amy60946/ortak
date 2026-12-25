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

insert into public.app_config (key, value) values ('analysis', '{"on": false, "min_cell": 10, "behavior": false, "topics": false, "topics_legal": false}'::jsonb) on conflict (key) do nothing;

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
  if p_key = 'topics' and p_on and not coalesce((select (value -> 'topics_legal') = 'true'::jsonb from public.app_config where key = 'analysis'), false) then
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
-- * topics, bunu anlatan yasal metin yayımlanınca (topics_legal = true) açılabilir.
create or replace function public.analysis_topics_on()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select (value -> 'topics') = 'true'::jsonb and (value -> 'topics_legal') = 'true'::jsonb from public.app_config where key = 'analysis'), false)
$$;
revoke execute on function public.analysis_topics_on() from public, anon, authenticated;

-- words: sadeleştirilmiş (küçük harf, Türkçe harfsiz) ad üzerinde kalıp; ilk uyan konu alınır (sıra önemli)
create or replace function public.analysis_topics()
returns table (sort integer, kind text, key text, label text, words text, icons text)
language sql immutable set search_path = '' as $$
  values
    (10, 'routine', 'screen', 'Ekran süresi', '\m(ekran|tablet|televizyon|konsol)|telefonu (birak|kapat)|\moyun(u|dan)? (konsol|suresi)|sure bitince', '📵 📱 🎮 📺'),
    (20, 'routine', 'care', 'Öz bakım', '\mdis(ler|ini|i|lerini)?\M.*(fircala|ip)|\mdis fir|\meller(ini|i)? yika|\melini yika|yuzunu yika|\mdus\M|\mdus al|\mbanyo (yap|al)|\msac(ini|larini)|deodorant|\mtirnak|tuvalete|krem', '🪥 🦷 🧼 🫧 🧴 💇 🛁 🚿 🩹'),
    (30, 'routine', 'move', 'Hareket ve spor', 'sinav cek|mekik|\mspor|\mkos(u|uya|mak)?\M|yerinde kos|\mesne|burpee|ziplama|\mip atla|bisiklet|yuzme|havuz|yuruyus|yuruyuse|\mtop yakala|disarida oyna|acik hava|\mfutbol|basketbol|\mdans', '🏃 💪 🏊 🚲 🏋️ 🤸 🏅 🏀 ⚽ ⚾ 🥾 🚶 🙆 🕺 💃'),
    (40, 'routine', 'homework', 'Ders ve ödev', '\modev|\mders|\msinav|\myazili|carpim|matematik|alfabe|sayilari yaz|harf|calisma sayfa|yeni bir dil|ezberle', '✏️ ➗ ✖️ 🔢 🔤 🔠 ✍️ 📚 📋'),
    (50, 'routine', 'reading', 'Okuma', '\mkitap|\mkitab|\moku(ma|mak)?\M', '📖 📕'),
    (60, 'routine', 'school', 'Okul hazırlığı', '\mokul|\mcanta', '🎒 🏫 🍱'),
    (70, 'routine', 'pet', 'Hayvan ve bitki bakımı', '\mkopeg|\mkopek|\mkedi|evcil|\mmama|cicek|\mbitki', '🐕 🐾 🪴 🐈 🐟'),
    (80, 'routine', 'tidy', 'Oda ve eşya toplama', '\modan|oyuncak|yatag(ini|i)? (topla|duzelt|yap)|calisma masa|esyalarini|ortalig|dolabini|ayakkabilarini yerine|kiyafetlerini (sepet|yerine|topla)', '🧸 🗂️ 🛏️ 🧹'),
    (90, 'routine', 'chores', 'Ev işleri', 'bulasik|camasir|\mcop|supur|\msofra|masa(yi|sini)? (kur|sil|topla)|market|temizl|\mtoz|\mcam(lari|i)\M|araba|bahce|garaj|ev is|geri donusum|perde|havlu|posta kutu|tamir|carsaf|tuvalet kagid|mutfak|yemeg?i?n?i? (hazirla|yap)|yardim et', '🍽️ 🧽 🧺 🗑️ 🚗 🌳 🍂 🍁 🧻 🪟 ♻️ 🍴 🙌 🔨 🏠 🧰 🛍️ 🛒 🧃 🪶 📬 🌱 👕 🍲 🥘 🙋 🔧'),
    (100, 'routine', 'dressing', 'Sabah hazırlığı ve giyinme', 'giyin|ayakkabi|kiyafet|kravat|\malarm|\muyan|\msabah|hazir ol|pijama', '👟 ⏰ 👔 ☀️ ☑️ 👚 🌅 🚪 🩳'),
    (110, 'routine', 'food', 'Yemek ve su', 'yemeg|yemek|kahvalti|\msu ic|bardak su|sebze|meyve|atistir|vitamin|\milac|\mogun|sandvic|tabag', '🥪 🥣 🍎 💧 🥕 🥗 🥦 💊 😋 🍳 🥄 👩‍🍳'),
    (120, 'routine', 'sleep', 'Uyku ve yatma', '\myatma|\muyku|\muyu|yatag|\myat\M|butun gece', '🌙 🛌 😴 🦉'),
    (130, 'routine', 'calm', 'Duygular ve sakinleşme', 'nefes|meditasyon|sakin|duygu|\mhisse|minnet|gunluk|gunlug|endise|olumlu|uzul|kork|mutlu|guzel sey', '🌬️ 🧘 😊 🌈 📓 📔 ✨ ⏸️ 💭 🫂 🦁 🙏'),
    (140, 'routine', 'plan', 'Planlama ve para', '\mplan|\mhedef|\mliste|kumbara|harclig|biriktir|takvim', '🎯 📅 🗓️ 🐷 💰 💼 ✅ 📆'),
    (150, 'routine', 'social', 'Aile ve arkadaşlık', 'arkadas|kardes|\manne|\mbaba|\maile|tesekkur|\mlutfen|nazik|iltifat|selam|paylas|buyuk(ler|un)|\mozur|\miyilik|gulumse', '💌 🤗 🤝 👫 💬 🌼 👂 💖 📞 ✉️ 💐 💝 🌸 👋 😄 🤲 💛 🎈 🕊️ 👶 🎁 🧒 ✋ 🤫 ⏳ 🔉'),
    (160, 'routine', 'create', 'Yaratıcılık ve oyun', 'resim|resm|\mciz|\mboya|muzik|enstruman|piyano|gitar|yapboz|satranc|\moyun|\moyna|\mfilm|\mkart|\mhikaye|lego', '🎨 🖍️ 🧩 ♟️ 🎲 🎹 🎸 🎶 🖼️ 🃏 🍿 🎬 ✈️ 👾 📜 ✒️'),
    (510, 'behavior', 'b_habit', 'Tırnak yeme, parmak emme', 'tirnak|parmak|sac(ini)? yol', null),
    (520, 'behavior', 'b_harm', 'Vurma ve zarar verme', '\mvur|\misir|firlat|zarar|tekme|\mitti|\mitme|carp|tukur|\mkir(di|ma)\M', null),
    (530, 'behavior', 'b_screen', 'Ekran ve oyunu bırakma', '\mekran|tablet|telefon|televizyon|\moyunu (birak|kapat)', null),
    (540, 'behavior', 'b_sleep', 'Uyku ve yatma', '\myat(ma|ag|ak|ti)|\muyku|\muyu', null),
    (550, 'behavior', 'b_homework', 'Ders ve ödev', '\modev|\mders', null),
    (560, 'behavior', 'b_food', 'Yemek', '\myeme|\msofra|yiyece', null),
    (570, 'behavior', 'b_social', 'Paylaşma, sıra ve kardeş', 'paylas|\msira|kardes|arkadas|akran|kaybed|selam|izin al', null),
    (580, 'behavior', 'b_calm', 'Duygusunu anlatma ve yardım isteme', 'sakinles|duygu|yardim iste|istegini|tesekkur', null),
    (590, 'behavior', 'b_care', 'Öz bakım', '\mdis(ler|ini|i|lerini)?\M|tuvalet|banyo|\mel(ler)?ini', null),
    (600, 'behavior', 'b_talk', 'Bağırma ve kaba söz', 'bagir|\mkaba|kufur|ters cevap|\myalan|farkli anlat|soz(u|unu) kes', null),
    (610, 'behavior', 'b_upset', 'Öfke ve ağlama', '\mofke|nobet|\magla|\mkriz|tepin|sinir|\mkiz(di|gin|ma)|vedalas', null),
    (620, 'behavior', 'b_ready', 'Hazırlanma ve oyalanma', 'hazirlan|giyin|oyalan|\mcanta|\msabah|\mokul', null),
    (630, 'behavior', 'b_rule', 'Yönergeye uymama ve direnme', 'yonerge|dinleme|soz dinle|\minat|itiraz|diren|karsi gel|kacma|kalkma', null)
$$;
revoke execute on function public.analysis_topics() from public, anon, authenticated;

create or replace function public.analysis_plain(p_text text)
returns text language sql immutable set search_path = '' as $$
  select lower(translate(coalesce(p_text, ''), 'İIıŞşĞğÜüÖöÇçÂâÎîÛû', 'iiissgguuooccaaiiuu'))
$$;
revoke execute on function public.analysis_plain(text) from public, anon, authenticated;

create or replace function public.analysis_topic(p_kind text, p_text text, p_icon text)
returns text language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select t.key from public.analysis_topics() t, (select public.analysis_plain(p_text) as x) q where t.kind = p_kind and q.x <> '' and q.x ~ t.words order by t.sort limit 1),
    (select t.key from public.analysis_topics() t where t.kind = p_kind and replace(p_icon, U&'\FE0F', '') = any (string_to_array(replace(t.icons, U&'\FE0F', ''), ' ')) order by t.sort limit 1),
    case p_kind when 'behavior' then 'b_other' else 'other' end)
$$;
revoke execute on function public.analysis_topic(text, text, text) from public, anon, authenticated;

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
    'topics_legal', coalesce((select (c.value -> 'topics_legal') = 'true'::jsonb from public.app_config c where c.key = 'analysis'), false),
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
      with tk as materialized (select x.id, public.analysis_topic('routine', case when o.ok then x.title end, x.emoji) as topic from public.tasks x cross join (select public.analysis_topics_on() as ok) o)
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
      with tk as materialized (select x.id, public.analysis_topic('routine', case when o.ok then x.title end, x.emoji) as topic from public.tasks x cross join (select public.analysis_topics_on() as ok) o)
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
             1::numeric, 1::numeric, null::text, null::text, b.day_part, b.intensity::text, null::text, null::text, null::text, case when public.analysis_topics_on() then public.analysis_topic('behavior', b.behavior, null) end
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
      ), kid as materialized (select c.id, coalesce(c.age_band, public.suggest_age_band(c.birthday)) as band from public.children c)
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
  for i in 1..50 loop
    with g as (
      select 'b' as axis, c.b as v, count(*) filter (where c.hidden) as h, coalesce(sum(c.people) filter (where c.hidden), 0) as hp,
             count(*) filter (where not c.hidden) as vis from pg_temp.analysis_cells c where p_split is not null group by c.b
      union all
      select 's', c.s, count(*) filter (where c.hidden), coalesce(sum(c.people) filter (where c.hidden), 0),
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
