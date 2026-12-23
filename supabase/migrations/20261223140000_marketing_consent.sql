-- Tanıtım e-postası izni (Oguz, 23 Aralık 2026: "2 önerini uygula"; ilk karar 20 Kasım 2026, hukuk_notlari D.16: ayrı anahtar,
-- kapalı başlar, her an kapatılır; metin hukuk/50 §14.1, kural hukuk/45 §4).
-- UYGULANDI 23 Aralık 2026; tekrar çalıştırılabilir. Önkoşul: 20261023000000_admin.sql (flag_on, feature_flags), 20261222220000_audit_small_fixes.sql
-- (data_export_of) — canlıda.
--
-- Kural:
--   * İzin kullanıcı × uygulama (parent / clinic) × kanal (yalnız 'email') başınadır. Kayıt yoksa KAPALI.
--   * marketing_consents yalnız eklenen bir defterdir: her açma ve kapatma ayrı satır (zaman, o anki e-posta adresi, gösterilen
--     metnin sürümü, yer, platform). Satır değiştirilmez; bugünkü durum son satırdır. Hesap silinince satırlar da silinir.
--   * Gösterilen metin sunucudan gelir (marketing_consent_texts) ve değiştirilemez; yeni metin = yeni sürüm. Uygulama açarken
--     gösterdiği sürümü gönderir, güncel sürüm değilse reddedilir: kullanıcının görmediği metne izin yazılmaz.
--   * İzin adrese bağlıdır: hesabın e-postası değişince kapatma satırı yazılır (source 'email_change'); eski adrese dönülse de izin
--     kendiliğinden açılmaz.
--   * Açmak için bayrak 'marketing_consent' açık olmalı (varsayılan KAPALI). Kapatmak bayraktan bağımsız her zaman mümkündür.
--     Bayrak neden kapalı: Ticari İletişim ve Ticari Elektronik İletiler Hk. Yönetmelik m. 7/11–12, İYS dışında alınan onayın 3 iş
--     günü içinde İYS'ye kaydedilmesini ister, kaydedilmeyen onay geçersiz sayılır; m. 7/3 onay bilgisinin 24 saat içinde alıcıya
--     iletilmesini ister. İYS kaydı ve bu bilgi e-postası hazır olmadan açılan izin kullanılamaz.
--   * Bu dosya hiçbir e-posta göndermez, İYS'ye bir şey yazmaz.
-- RPC (authenticated): marketing_consent(p_app), marketing_consent_set(p_app, p_on, p_version, p_platform).
-- Yalnız sunucu (service_role): marketing_consent_state(user, app) gönderimden önce sorulacak tek yer;
--   marketing_unsubscribe(token) ileride e-postadaki "listeden çık" bağlantısının çağıracağı işlev.
-- Sözleşme: veritabani.md 55, akislar.md 34. Test: test_marketing_consent.sql.

-- ---------------------------------------------------------------- 1. bayrak
insert into public.feature_flags (key, enabled, rollout_pct, description)
values ('marketing_consent', false, 100, 'Tanıtım e-postası izin anahtarı (Moyo, Moyo Mercek). İYS kaydı hazır olmadan açma.')
on conflict (key) do nothing;

-- ---------------------------------------------------------------- 2. metinler
create table if not exists public.marketing_consent_texts (
  app         text not null check (app in ('parent', 'clinic')),
  version     text not null check (version ~ '^[a-z0-9-]{3,40}$'),
  title       text not null check (char_length(title) between 3 and 80),
  body        text not null check (char_length(body) between 10 and 500),
  is_current  boolean not null default false,
  created_at  timestamptz not null default now(),
  primary key (app, version)
);
create unique index if not exists marketing_consent_texts_current on public.marketing_consent_texts (app) where is_current;
alter table public.marketing_consent_texts enable row level security;
revoke all on public.marketing_consent_texts from anon, authenticated;

create or replace function public.marketing_consent_texts_guard() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'DELETE' or (new.app, new.version, new.title, new.body, new.created_at)
                         is distinct from (old.app, old.version, old.title, old.body, old.created_at) then
    raise exception 'İzin metni değiştirilemez; yeni sürüm ekle';
  end if;
  return new;
end $$;
revoke execute on function public.marketing_consent_texts_guard() from public, anon, authenticated;
drop trigger if exists marketing_consent_texts_guard on public.marketing_consent_texts;
create trigger marketing_consent_texts_guard before update or delete on public.marketing_consent_texts
  for each row execute function public.marketing_consent_texts_guard();

insert into public.marketing_consent_texts (app, version, title, body, is_current) values
  ('parent', 'tanitim-eposta-v1', 'Kampanya ve yenilikler', 'Tanıtım ve kampanya e-postaları. İstediğin an kapatabilirsin.', true),
  ('clinic', 'tanitim-eposta-v1', 'Kampanya ve yenilikler', 'Tanıtım ve kampanya e-postaları. İstediğin an kapatabilirsin.', true)
on conflict do nothing;

-- ---------------------------------------------------------------- 3. izin defteri
create table if not exists public.marketing_consents (
  id            bigint generated always as identity primary key,
  user_id       uuid not null references auth.users (id) on delete cascade,
  app           text not null,
  channel       text not null default 'email' check (channel = 'email'),
  granted       boolean not null,
  email         text not null check (char_length(email) between 3 and 320),
  text_version  text not null,
  source        text not null check (source in ('settings', 'unsubscribe_link', 'email_change')),
  platform      text check (platform in ('ios', 'android', 'web')),
  token         uuid not null default gen_random_uuid() unique,   -- e-postadaki "listeden çık" bağlantısı; kullanıcıya dönmez
  created_at    timestamptz not null default now(),
  foreign key (app, text_version) references public.marketing_consent_texts (app, version)
);
create index if not exists marketing_consents_user on public.marketing_consents (user_id, app, id desc);
alter table public.marketing_consents enable row level security;
revoke all on public.marketing_consents from anon, authenticated;

create or replace function public.marketing_consents_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  -- Hesap silinirken (auth.users cascade) kullanıcı satırı artık yoktur; yalnız o zaman silinebilir
  if tg_op = 'DELETE' and not exists (select 1 from auth.users where id = old.user_id) then return old; end if;
  raise exception 'İzin kaydı değiştirilemez';
end $$;
revoke execute on function public.marketing_consents_guard() from public, anon, authenticated;
drop trigger if exists marketing_consents_guard on public.marketing_consents;
create trigger marketing_consents_guard before update or delete on public.marketing_consents
  for each row execute function public.marketing_consents_guard();
drop trigger if exists marketing_consents_no_truncate on public.marketing_consents;
create trigger marketing_consents_no_truncate before truncate on public.marketing_consents
  for each statement execute function public.marketing_consents_guard();

-- ---------------------------------------------------------------- 4. durum (tek doğruluk yeri)
create or replace function public.marketing_consent_state(p_user uuid, p_app text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select c.granted and lower(c.email) = lower(u.email)
                     from public.marketing_consents c join auth.users u on u.id = c.user_id
                    where c.user_id = p_user and c.app = p_app
                    order by c.id desc limit 1), false)
$$;
revoke execute on function public.marketing_consent_state(uuid, text) from public, anon, authenticated;
grant execute on function public.marketing_consent_state(uuid, text) to service_role;

create or replace function public.marketing_consent_require(p_app text)
returns uuid language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Giriş gerekli' using errcode = '42501'; end if;
  if p_app is null or p_app not in ('parent', 'clinic') then raise exception 'Geçersiz uygulama'; end if;
  if not ((p_app = 'parent' and exists (select 1 from public.profiles where id = uid))
          or (p_app = 'clinic' and exists (select 1 from public.clinicians where id = uid))) then
    raise exception 'Bu ayar bu hesapta kullanılamıyor' using errcode = '42501';
  end if;
  return uid;
end $$;
revoke execute on function public.marketing_consent_require(text) from public, anon, authenticated;

-- Adres değişince açık izinler kapanır (yalnız e-posta gerçekten değiştiğinde çalışır)
create or replace function public.marketing_consent_email_changed() returns trigger
language plpgsql security definer set search_path = '' as $$
declare a text;
begin
  foreach a in array array['parent', 'clinic'] loop
    perform pg_advisory_xact_lock(hashtextextended('marketing_consent:' || new.id::text || ':' || a, 0));
    insert into public.marketing_consents (user_id, app, granted, email, text_version, source)
    select l.user_id, l.app, false, l.email, l.text_version, 'email_change'
      from (select * from public.marketing_consents where user_id = new.id and app = a order by id desc limit 1) l
     where l.granted;
  end loop;
  return null;
end $$;
revoke execute on function public.marketing_consent_email_changed() from public, anon, authenticated;
drop trigger if exists marketing_consent_email_changed on auth.users;
create trigger marketing_consent_email_changed after update of email on auth.users
  for each row when (lower(old.email) is distinct from lower(new.email)) execute function public.marketing_consent_email_changed();

-- ---------------------------------------------------------------- 5. uygulamaların çağırdığı işlevler
-- available: anahtar gösterilsin mi (bayrak açık ya da izin zaten açık: bayrak kapansa da kapatma yolu kaybolmaz)
create or replace function public.marketing_consent(p_app text)
returns json language plpgsql stable security definer set search_path = '' as $$
declare
  uid uuid := public.marketing_consent_require(p_app);
  is_on boolean := public.marketing_consent_state(uid, p_app);
begin
  return (select json_build_object('on', is_on, 'available', is_on or public.flag_on(uid, 'marketing_consent'),
                                   'version', t.version, 'title', t.title, 'body', t.body,
                                   'changed_at', (select max(c.created_at) from public.marketing_consents c
                                                   where c.user_id = uid and c.app = p_app))
            from public.marketing_consent_texts t where t.app = p_app and t.is_current);
end $$;
revoke execute on function public.marketing_consent(text) from public, anon;
grant execute on function public.marketing_consent(text) to authenticated;

create or replace function public.marketing_consent_set(p_app text, p_on boolean, p_version text default null, p_platform text default null)
returns json language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := public.marketing_consent_require(p_app);
  usr record;
  last public.marketing_consents%rowtype;
begin
  if p_on is null then raise exception 'Geçersiz seçim'; end if;
  perform pg_advisory_xact_lock(hashtextextended('marketing_consent:' || uid::text || ':' || p_app, 0));
  select email, email_confirmed_at into usr from auth.users where id = uid;
  select * into last from public.marketing_consents where user_id = uid and app = p_app order by id desc limit 1;

  if p_on then
    if not public.marketing_consent_state(uid, p_app) then
      if not public.flag_on(uid, 'marketing_consent') then raise exception 'Bu ayar şu an kullanılamıyor'; end if;
      if coalesce(usr.email, '') = '' or usr.email_confirmed_at is null then raise exception 'Önce e-posta adresini doğrula'; end if;
      if not exists (select 1 from public.marketing_consent_texts where app = p_app and is_current and version = p_version) then
        raise exception 'İzin metni güncellendi. Ekranı yeniden açıp tekrar dene';
      end if;
      insert into public.marketing_consents (user_id, app, granted, email, text_version, source, platform)
      values (uid, p_app, true, usr.email, p_version, 'settings', p_platform);
    end if;
  elsif last.granted then
    insert into public.marketing_consents (user_id, app, granted, email, text_version, source, platform)
    values (uid, p_app, false, last.email, last.text_version, 'settings', p_platform);
  end if;
  return public.marketing_consent(p_app);
end $$;
revoke execute on function public.marketing_consent_set(text, boolean, text, text) from public, anon;
grant execute on function public.marketing_consent_set(text, boolean, text, text) to authenticated;

-- ---------------------------------------------------------------- 6. e-postadaki "listeden çık" (giriş gerekmez; yalnız sunucu çağırır)
-- true: belirteç tanındı ve o adrese izin kapalı (zaten kapalıysa da true). Aynı adrese giden eski e-postalardaki belirteç de çalışır;
-- eski bir adrese gitmiş bağlantı yeni adresin iznini kapatmaz.
create or replace function public.marketing_unsubscribe(p_token uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  ref public.marketing_consents%rowtype;
  last public.marketing_consents%rowtype;
begin
  select * into ref from public.marketing_consents where token = p_token;
  if not found then return false; end if;
  perform pg_advisory_xact_lock(hashtextextended('marketing_consent:' || ref.user_id::text || ':' || ref.app, 0));
  select * into last from public.marketing_consents where user_id = ref.user_id and app = ref.app order by id desc limit 1;
  if last.granted and lower(last.email) = lower(ref.email) then
    insert into public.marketing_consents (user_id, app, granted, email, text_version, source)
    values (ref.user_id, ref.app, false, last.email, last.text_version, 'unsubscribe_link');
  end if;
  return true;
end $$;
revoke execute on function public.marketing_unsubscribe(uuid) from public, anon, authenticated;
grant execute on function public.marketing_unsubscribe(uuid) to service_role;

-- ---------------------------------------------------------------- 7. veri dökümü (hukuk/42): tanıtım izni kayıtları eklendi
-- Önceki tanım 20261222220000_audit_small_fixes.sql; tek fark 'tanitim_izinleri' bölümü.
create or replace function public.data_export_of(p_user uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  u record;
  fam uuid;
  kids uuid[];
  cl record;
  out jsonb;
  v_sec jsonb;
  v_n bigint;
begin
  select id, email, created_at, last_sign_in_at, email_confirmed_at, is_anonymous into u from auth.users where id = p_user;
  if not found or u.is_anonymous then raise exception 'Hesap bulunamadı'; end if;

  out := jsonb_build_object(
    'bicim', 'veri-disa-aktarma-v1',
    'olusturulma', now(),
    'aciklama', 'Hesabına ve velisi olduğun çocuklara ait kayıtların dökümüdür. Diğer ebeveynin yazdıkları ayıklanmış, '
             || 'yalnız sayıları yazılmıştır. Fotoğraf ve ses dosyaları "dosyalar" listesindedir. Sorular için KVKK başvuru '
             || 'yolunu kullanabilirsin.',
    'hesap', jsonb_build_object('id', u.id, 'eposta', u.email, 'kayit', u.created_at,
                                'eposta_dogrulama', u.email_confirmed_at, 'son_giris', u.last_sign_in_at));

  -- Ebeveyn: profil, aile, çocuklar ve aile kayıtları
  select family_id into fam from public.profiles where id = p_user;
  if fam is not null then
    select coalesce(array_agg(id), '{}') into kids from public.children where family_id = fam;
    out := out || jsonb_build_object(
      'profil', (select to_jsonb(p) - 'family_id' from public.profiles p where p.id = p_user),
      'aile', (select jsonb_build_object('id', f.id, 'ad', f.name, 'olusturulma', f.created_at, 'deneme_baslangici', f.trial_started_at,
                                         'diger_ebeveyn_sayisi', (select count(*) from public.profiles x where x.family_id = fam and x.id <> p_user))
                 from public.families f where f.id = fam),
      'abonelik', (select to_jsonb(s) - 'family_id' - 'store_transaction_id' from public.family_subscriptions s where s.family_id = fam),
      'cocuklar', coalesce((select jsonb_agg(to_jsonb(c) - 'family_id' - 'user_id' || jsonb_build_object('oyun_cihazi_bagli', c.user_id is not null)
                                             order by c.created_at) from public.children c where c.family_id = fam), '[]'),
      'gorevler', coalesce((select jsonb_agg(to_jsonb(t) - 'family_id'
                                             || jsonb_build_object('atamalar', coalesce((select jsonb_agg(to_jsonb(a) - 'family_id' - 'task_id')
                                                                                          from public.task_assignments a where a.task_id = t.id), '[]'))
                                             order by t.created_at) from public.tasks t where t.family_id = fam), '[]'),
      'tamamlamalar', coalesce((select jsonb_agg(case when c.reviewed_by is not null and c.reviewed_by <> p_user
                                                      then to_jsonb(c) - 'family_id' - 'parent_note' - 'decline_reason'
                                                      else to_jsonb(c) - 'family_id' end order by c.date, c.created_at)
                                  from public.completions c where c.family_id = fam), '[]'),
      'oduller', coalesce((select jsonb_agg(to_jsonb(r) - 'family_id' order by r.created_at) from public.rewards r where r.family_id = fam), '[]'),
      'odul_istekleri', coalesce((select jsonb_agg(to_jsonb(r) - 'family_id' order by r.created_at) from public.reward_requests r where r.family_id = fam), '[]'),
      'coin_defteri', coalesce((select jsonb_agg(to_jsonb(l) - 'family_id' order by l.created_at) from public.coin_ledger l where l.family_id = fam), '[]'),
      'gunes_tasi_defteri', coalesce((select jsonb_agg(case when l.created_by is not null and l.created_by <> p_user
                                                            then to_jsonb(l) - 'family_id' - 'note' else to_jsonb(l) - 'family_id' end
                                                       order by l.created_at) from public.sun_stone_ledger l where l.family_id = fam), '[]'),
      'haftalik_hedefler', coalesce((select jsonb_agg(to_jsonb(w) - 'family_id' order by w.week_start) from public.weekly_goal_claims w where w.family_id = fam), '[]'),
      'oyun_kayitlari', coalesce((select jsonb_agg(jsonb_build_object('child_id', g.child_id, 'guncelleme', g.updated_at, 'veri', g.data))
                                    from public.game_saves g where g.family_id = fam), '[]'),
      'mesajlar', coalesce((select jsonb_agg(to_jsonb(m) - 'family_id' order by m.created_at) from public.messages m
                             where m.family_id = fam and (m.sender = 'child' or m.sender_id = p_user)), '[]'),
      'davranis_kayitlari', coalesce((select jsonb_agg(to_jsonb(e) - 'family_id' order by e.occurred_at) from public.abc_events e
                                       where e.family_id = fam and (e.created_by is null or e.created_by = p_user)), '[]'),
      'ev_programi_kayitlari', coalesce((select jsonb_agg(to_jsonb(l) - 'family_id' order by l.day) from public.care_module_logs l
                                          where l.family_id = fam and (l.created_by is null or l.created_by = p_user)), '[]'),
      'uzman_paylasimlari', coalesce((select jsonb_agg(jsonb_build_object('child_id', k.child_id, 'klinik', cl2.name, 'durum', k.status,
                                                                         'riza_surumu', k.consent_version, 'riza_zamani', k.consent_at,
                                                                         'geri_alinma', k.revoked_at, 'olusturulma', k.created_at) order by k.created_at)
                                         from public.clinic_links k left join public.clinics cl2 on cl2.id = k.clinic_id
                                        where k.family_id = fam), '[]'),
      'ayiklanan', jsonb_build_object(
        'diger_ebeveynin_mesajlari', (select count(*) from public.messages m where m.family_id = fam and m.sender <> 'child' and m.sender_id is distinct from p_user),
        'diger_ebeveynin_davranis_kayitlari', (select count(*) from public.abc_events e where e.family_id = fam and e.created_by is not null and e.created_by <> p_user),
        'diger_ebeveynin_ev_programi_kayitlari', (select count(*) from public.care_module_logs l where l.family_id = fam and l.created_by is not null and l.created_by <> p_user),
        'diger_ebeveynin_tanisma_yanitlari', (select count(*) from public.intake_answers a where a.family_id = fam and a.user_id <> p_user),
        'diger_ebeveynin_hediye_notlari', (select count(*) from public.child_gifts g where g.family_id = fam and g.from_user is distinct from p_user
                                                                                    and (g.note <> '' or g.from_name <> ''))),
      'dosyalar', coalesce((select jsonb_agg(x order by x ->> 'yol') from (
          select jsonb_build_object('kova', 'mail', 'yol', m.media_path, 'tur', m.kind, 'kaynak', 'mesaj') x
            from public.messages m where m.family_id = fam and m.media_path is not null and (m.sender = 'child' or m.sender_id = p_user)
          union all
          select jsonb_build_object('kova', 'abc', 'yol', e.audio_path, 'tur', 'audio', 'kaynak', 'davranis_kaydi')
            from public.abc_events e where e.family_id = fam and e.audio_path is not null and (e.created_by is null or e.created_by = p_user)) s), '[]'));

    -- Ebeveynin kendi kayıtları ve ailenin öteki tabloları (9 Kasım 2026)
    out := out || jsonb_build_object(
      'tanisma_yanitlari', coalesce((select jsonb_agg(to_jsonb(a) - 'family_id' - 'user_id' order by a.created_at, a.question_key)
                                       from public.intake_answers a where a.family_id = fam and a.user_id = p_user), '[]'),
      'ebeveyn_gorevleri', coalesce((select jsonb_agg(to_jsonb(a) - 'family_id' - 'user_id' order by a.created_at)
                                       from public.parent_assignments a where a.user_id = p_user), '[]'),
      'ebeveyn_tamamlamalari', coalesce((select jsonb_agg(to_jsonb(c) - 'family_id' - 'user_id' order by c.date, c.done_at)
                                           from public.parent_completions c where c.user_id = p_user), '[]'),
      'ebeveyn_tasi_defteri', coalesce((select jsonb_agg(to_jsonb(l) - 'family_id' - 'user_id' order by l.created_at, l.id)
                                          from public.parent_stone_ledger l where l.user_id = p_user), '[]'),
      'ebeveyn_dersleri', jsonb_build_object(
        'dersler', coalesce((select jsonb_agg(to_jsonb(p) - 'family_id' - 'user_id' || jsonb_build_object('baslik', l.title) order by p.started_at)
                               from public.parent_lesson_progress p left join public.parent_lessons l on l.key = p.lesson_key
                              where p.user_id = p_user), '[]'),
        'uygulama_gunleri', coalesce((select jsonb_agg(to_jsonb(p) - 'family_id' - 'user_id' order by p.day, p.lesson_key)
                                        from public.parent_lesson_practice p where p.user_id = p_user), '[]')),
      'hediyeler', coalesce((select jsonb_agg(case when g.from_user is distinct from p_user
                                                   then to_jsonb(g) - 'family_id' - 'note' - 'from_name' || jsonb_build_object('gonderen', 'diğer ebeveyn')
                                                   else to_jsonb(g) - 'family_id' end order by g.created_at)
                               from public.child_gifts g where g.family_id = fam), '[]'),
      'haftalik_hedef_ayarlari', coalesce((select jsonb_agg(to_jsonb(s) - 'family_id' order by s.child_id)
                                             from public.child_goal_settings s where s.family_id = fam), '[]'),
      'gorev_hatirlatmalari', coalesce((select jsonb_agg(to_jsonb(b) - 'family_id' order by b.date, b.offered_at)
                                          from public.task_boosts b where b.family_id = fam), '[]'),
      'kayitli_sablonlar', coalesce((select jsonb_agg(to_jsonb(t) - 'family_id' order by t.created_at)
                                       from public.saved_templates t where t.family_id = fam), '[]'),
      'misafir_gecisleri', coalesce((select jsonb_agg(to_jsonb(g) - 'family_id' - 'redeemed_family'
                                                      || jsonb_build_object('kullanildi', g.redeemed_at is not null) order by g.created_at)
                                       from public.guest_passes g where g.family_id = fam), '[]'),
      'kullanilan_misafir_gecisi', coalesce((select jsonb_agg(jsonb_build_object('kod', g.code, 'kullanilma', g.redeemed_at) order by g.redeemed_at)
                                               from public.guest_passes g where g.redeemed_family = fam), '[]'),
      'davet_odulleri', coalesce((select jsonb_agg(to_jsonb(r) - 'family_id' order by r.created_at)
                                    from public.referral_rewards r where r.family_id = fam), '[]'));

    -- Ebeveyn eğitimi (20261110100000_parent_trainings.sql uygulanınca): yalnız kendi tamamladığı modüller, uygulama
    -- kayıtları ve yapılacaklar; her birinde eğitimin adı (egitim), uygulama kaydında görevin adı (uygulama), paylaşım kaydı
    -- silinip eğitim ailede kaldıysa ailede_kalan = true (20261120200000_family_keeps_records.sql). Eğitimin öteki alanları,
    -- uygulama görevlerinin tanımı ve uzmanın gözlem verisi kliniğin kaydıdır.
    if to_regclass('public.parent_training_modules') is not null and to_regclass('public.parent_training_logs') is not null
       and to_regclass('public.parent_training_todos') is not null and to_regclass('public.parent_trainings') is not null
       and to_regclass('public.parent_training_tasks') is not null then
      execute $q$select jsonb_build_object(
          'moduller', coalesce((select jsonb_agg(to_jsonb(m) - 'completed_by'
                                                 || jsonb_build_object('egitim', t.title, 'ailede_kalan', t.link_id is null)
                                                 order by m.completed_at, m.id)
                                  from public.parent_training_modules m join public.parent_trainings t on t.id = m.training_id
                                 where m.completed_by = $1), '[]'),
          'uygulama_kayitlari', coalesce((select jsonb_agg(to_jsonb(l) - 'family_id' - 'created_by'
                                                           || jsonb_build_object('egitim', t.title, 'uygulama', k.title, 'ailede_kalan', t.link_id is null)
                                                           order by l.day, l.created_at)
                                            from public.parent_training_logs l join public.parent_trainings t on t.id = l.training_id
                                            join public.parent_training_tasks k on k.id = l.task_id
                                           where l.created_by = $1), '[]'),
          'yapilacaklar', coalesce((select jsonb_agg(to_jsonb(d) - 'done_by'
                                                     || jsonb_build_object('egitim', t.title, 'ailede_kalan', t.link_id is null)
                                                     order by d.done_at, d.id)
                                      from public.parent_training_todos d join public.parent_trainings t on t.id = d.training_id
                                     where d.done_by = $1), '[]'))$q$
        into v_sec using p_user;
      out := out || jsonb_build_object('ebeveyn_egitimi', v_sec);
    end if;

    -- Davranış olayları (20261110110000_target_behaviors.sql uygulanınca): yalnız kendi bildirdikleri; öteki ebeveyninkiler
    -- sayı. Hedef davranışın tanımı kliniğin kaydıdır; adı olayda behavior_title, paylaşım kaydı silindiyse link_id boş.
    if to_regclass('public.behavior_incidents') is not null then
      execute $q$select coalesce((select jsonb_agg(to_jsonb(i) - 'family_id' - 'reporter_id' order by i.occurred_at, i.created_at)
                                    from public.behavior_incidents i where i.reporter_id = $1), '[]'),
                        (select count(*) from public.behavior_incidents i where i.family_id = $2 and i.reporter_id <> $1)$q$
        into v_sec, v_n using p_user, fam;
      out := out || jsonb_build_object('davranis_olaylari', v_sec)
                 || jsonb_build_object('ayiklanan', (out -> 'ayiklanan') || jsonb_build_object('diger_ebeveynin_davranis_olaylari', v_n));
    end if;
    -- Tamamlama iz kaydı (20261130100000_completion_events.sql uygulanınca): ailenin çocuklarının adım durum değişimleri
    if to_regclass('public.completion_events') is not null then
      execute $q$select coalesce((select jsonb_agg(to_jsonb(e) - 'family_id' order by e.id)
                                    from public.completion_events e where e.family_id = $1), '[]')$q$
        into v_sec using fam;
      out := out || jsonb_build_object('adim_gecmisi', v_sec);
    end if;
    -- "Bugün olmadı" günleri (20261202110000_report_phase2.sql): ailenin işaretlediği, hedef davranışın olmadığı günler
    if to_regclass('public.behavior_none_days') is not null then
      execute $q$select coalesce((select jsonb_agg(jsonb_build_object('child_id', n.child_id, 'behavior_id', n.behavior_id,
                                    'behavior_title', n.behavior_title, 'day', n.day, 'created_at', n.created_at) order by n.day, n.id)
                                    from public.behavior_none_days n where n.family_id = $1), '[]')$q$
        into v_sec using fam;
      out := out || jsonb_build_object('davranis_olmayan_gunler', v_sec);
    end if;
  end if;

  -- Uzmanın aileye gönderdikleri ve ailenin ayarları (22 Aralık 2026). Uzmanın taslağı ('draft') aileye gönderilmemiştir, girmez.
  if fam is not null then
    out := out || jsonb_build_object(
      'uzman_onerileri', coalesce((select jsonb_agg(to_jsonb(s) - 'clinic_id' - 'created_by' - 'decided_by' order by s.created_at)
                                     from public.clinic_task_suggestions s join public.clinic_links k on k.id = s.link_id
                                    where k.family_id = fam and s.status <> 'draft'), '[]'),
      'uzman_raporlari', coalesce((select jsonb_agg(to_jsonb(r) - 'family_id' - 'clinic_id' - 'sent_by' order by r.created_at)
                                     from public.clinic_shared_reports r where r.family_id = fam), '[]'),
      'seans_saat_onerileri', coalesce((select jsonb_agg(to_jsonb(q) - 'family_id' - 'clinic_id' - 'created_by' - 'answered_by'
                                                         || jsonb_build_object('ben_yanitladim', q.answered_by is not distinct from p_user) order by q.created_at)
                                          from public.clinic_session_requests q where q.family_id = fam), '[]'),
      'cocuk_bildirim_ayarlari', coalesce((select jsonb_agg(to_jsonb(s) - 'family_id' - 'updated_by' order by s.child_id)
                                             from public.child_push_settings s where s.family_id = fam), '[]'),
      'bildirim_tercihleri', coalesce((select jsonb_agg(to_jsonb(s) - 'user_id') from public.parent_notification_prefs s where s.user_id = p_user), '[]'),
      'uzmanin_verdigi_dersler', coalesce((select jsonb_agg(to_jsonb(a) - 'family_id' - 'clinic_id' - 'assigned_by')
                                             from public.parent_lesson_assignments a where a.link_id in (select id from public.clinic_links where family_id = fam)), '[]'));
  end if;

  -- Uzman: kendi hesabı, kliniği, belge incelemesi, anket (danışan kayıtları kliniğin kaydıdır, ayrı dışa aktarılır)
  select c.*, k.name as clinic_name, k.plan as clinic_plan, k.created_by as clinic_owner into cl
    from public.clinicians c left join public.clinics k on k.id = c.clinic_id where c.id = p_user;
  if found then
    out := out || jsonb_build_object(
      'uzman', jsonb_build_object('ad', cl.name, 'unvan', cl.title, 'rol', cl.role, 'kayit', cl.created_at,
                                  'dogrulanan_meslek', cl.verified_profession, 'dogrulama', cl.verified_at,
                                  'klinik', jsonb_build_object('id', cl.clinic_id, 'ad', cl.clinic_name, 'plan', cl.clinic_plan,
                                                               'sahibi_benim', cl.clinic_owner = p_user)),
      'klinik_uyeligi', case when cl.clinic_owner = p_user then
                          coalesce((select jsonb_agg(jsonb_build_object('plan', b.plan_id, 'durum', b.status, 'bitis', b.period_end,
                                                                        'kaynak', b.source, 'olusturulma', b.created_at) order by b.created_at)
                                      from public.billing_subscriptions b where b.clinic_id = cl.clinic_id), '[]') end,
      'belge_incelemeleri', coalesce((select jsonb_agg(to_jsonb(v) - 'clinician_id' - 'file_path' - 'decided_by' order by v.created_at)
                                        from public.clinician_verifications v where v.clinician_id = p_user), '[]'),
      'karsilama_anketi', (select to_jsonb(s) - 'clinician_id' from public.clinician_surveys s where s.clinician_id = p_user),
      'danisan_kayitlari_notu', 'Ailelerle ilgili notlar, hedefler ve takip planı uzmanın kendi mesleki kaydıdır ve bu dosyaya girmez; rapor ve CSV Moyo Mercek''ten indirilir.');
  end if;

  -- Herkes: bildirimler, otomatik hatırlatma kaydı, yasal onaylar, KVKK başvuruları, kullanım özeti, cihazlar, ekip işlemleri
  out := out || jsonb_build_object(
    'bildirimler', coalesce((select jsonb_agg(jsonb_build_object('uygulama', n.app, 'tur', n.kind, 'baslik', n.title, 'metin', n.body,
                                                                 'zaman', n.created_at, 'okunma', n.read_at) order by n.created_at)
                               from public.notifications n where n.user_id = p_user), '[]'),
    'hatirlatmalar', coalesce((select jsonb_agg(jsonb_build_object('uygulama', l.product, 'kural', l.rule_key, 'sonuc', l.result,
                                                                  'zaman', l.at, 'acilma', l.opened_at, 'hedefe_gecis', l.converted_at) order by l.at)
                                 from public.nudge_log l where l.user_id = p_user), '[]'),
    'yasal_onaylar', coalesce((select jsonb_agg(jsonb_build_object('metin', a.doc_key, 'surum', a.version, 'uygulama', a.app, 'zaman', a.accepted_at)
                                                order by a.accepted_at) from public.legal_acceptances a where a.user_id = p_user), '[]'),
    'tanitim_izinleri', coalesce((select jsonb_agg(jsonb_build_object('uygulama', m.app, 'kanal', m.channel, 'izin', m.granted, 'eposta', m.email,
                                                                      'metin_surumu', m.text_version, 'metin', t.title || ': ' || t.body,
                                                                      'yer', m.source, 'platform', m.platform, 'zaman', m.created_at) order by m.id)
                                    from public.marketing_consents m
                                    join public.marketing_consent_texts t on t.app = m.app and t.version = m.text_version
                                   where m.user_id = p_user), '[]'),
    'kvkk_basvurulari', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'tur', r.kind, 'kanal', r.channel, 'ayrinti', r.detail,
                                                                      'durum', r.status, 'alinis', r.received_at, 'son_gun', r.due_at,
                                                                      'yanit', r.answered_at) order by r.received_at)
                                    from public.kvkk_requests r where r.user_id = p_user), '[]'),
    'kullanim', jsonb_build_object(
      'uygulamalar', coalesce((select jsonb_agg(to_jsonb(a) - 'user_id') from public.user_activity a where a.user_id = p_user), '[]'),
      'olaylar', coalesce((select jsonb_agg(jsonb_build_object('uygulama', e.app, 'olay', e.event, 'sayi', e.n, 'ilk', e.first_at, 'son', e.last_at)
                                            order by e.app, e.event)
                             from (select app, event, count(*) n, min(occurred_at) first_at, max(occurred_at) last_at
                                     from public.app_events where user_id = p_user group by app, event) e), '[]'),
      'acilis_gunleri', coalesce((select jsonb_agg(jsonb_build_object('uygulama', d.app, 'gun', d.day) order by d.day, d.app)
                                    from public.activity_days d where d.user_id = p_user), '[]'),
      'aciklama', 'Uygulama açma günleri ve ekran/özellik olay adları; içerik yok. Satır satır döküm KVKK başvurusuyla istenebilir.'),
    'cihazlar', coalesce((select jsonb_agg(jsonb_build_object('uygulama', t.app, 'platform', t.platform, 'guncelleme', t.updated_at))
                            from public.push_tokens t where t.user_id = p_user), '[]'),
    'ozel_ayarlar', coalesce((select jsonb_agg(jsonb_build_object('anahtar', f.key, 'acik', f.enabled, 'bitis', f.expires_at))
                                from public.user_flags f where f.user_id = p_user), '[]'),
    'ekip_islemleri', coalesce((select jsonb_agg(jsonb_build_object('islem', a.action, 'zaman', a.at) order by a.at)
                                  from public.admin_audit a where a.target_type = 'user' and a.target_id = p_user::text), '[]'));
  return out;
end $$;
revoke execute on function public.data_export_of(uuid) from public, anon, authenticated;
grant execute on function public.data_export_of(uuid) to service_role;

select public.finite_time_guard_attach();
