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
