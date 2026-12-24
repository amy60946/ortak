-- ONAY BEKLİYOR (ürün kararı, var olan yanıtları kalıcı siler): Oguz onaylamadan çalıştırılmaz.
-- Tanışma soruları: çocuğun çalıştığı uzman ve haftalık davranış sıklığı soruları artık saklanmaz (veri en aza indirme).
-- Taslak 24 Aralık 2026 (Koordinatör; hukuk_notlari AC, koordinatör isteği aynı gün: "en temkinli uygulanabilir çözümü öner").
-- Neden: (a) "Psikolog ya da psikiyatrist", "davranış terapisti", "dil-konuşma terapisti ya da ergoterapist" ile çalışıp
--   çalışmadığı, çocuğun aldığı sağlık hizmetini gösterir; sağlık verisi özel nitelikli kişisel veridir (KVKK md. 6/1) ve
--   ancak md. 6/3'teki şartlarla işlenir. (b) Sekiz "Geçen hafta ne sıklıkla…" maddesi dikkat ve davranış tarama
--   ölçeklerinin maddelerine benzer; KVKK Kurulu 02.04.2020 tarih ve 2020/255 sayılı kararında reşit olmayanlara uygulanan
--   bir değerlendirme testinin verisini velinin açık rızası olmadan işlemeyi hukuka aykırı buldu. (c) Bu dokuz sorunun yanıtı
--   uygulamada hiçbir yerde kullanılmıyor (parent-app src/lib/plan.ts yalnız main_goal, other_goals, child_goals,
--   child_routine okur); amaçla sınırlı ve ölçülü işleme ilkesi (KVKK md. 4/2-ç) bunları toplamamayı gerektirir.
-- Ne yapar: bu anahtarlar için yeni yanıt yazılmaz (eski uygulama sürümü gönderirse satır sessizce atlanır, kurulum akışı hata
--   görmez); var olan yanıtlar silinir. Öteki sorular değişmez. Soruları uygulamadan kaldırmak Moyo penceresinin işi.
-- Önkoşul: 20261114200000_intake_observation_owner.sql (canlıda). Tablo ya da tarih sütunu eklemez. Tekrar çalıştırılabilir.

create or replace function public.intake_answers_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v jsonb;
begin
  -- Kaldırılan sorular (sağlık ve kullanılmayan gözlem soruları): satır yazılmaz, hata da verilmez
  if (tg_op = 'INSERT' and new.question_key in ('child_diagnosis', 'child_medication', 'child_therapists', 'child_organizing', 'child_effort_avoid', 'child_waiting',
                              'child_rules_argue', 'child_tantrums', 'child_feelings', 'child_worry', 'child_transitions'))
     or (tg_op = 'UPDATE' and old.question_key in ('child_diagnosis', 'child_medication', 'child_therapists', 'child_organizing', 'child_effort_avoid', 'child_waiting',
                              'child_rules_argue', 'child_tantrums', 'child_feelings', 'child_worry', 'child_transitions')) then
    return null;
  end if;
  if tg_op = 'INSERT' then
    new.user_id := auth.uid();
    new.family_id := public.my_family_id();
    new.created_at := now();
  else
    new.user_id := old.user_id;
    new.family_id := old.family_id;
    new.child_id := old.child_id;
    new.question_key := old.question_key;
    new.created_at := old.created_at;
  end if;
  if new.user_id is null or new.family_id is null then
    raise exception 'Önce ebeveyn olarak giriş yapmalısın' using errcode = '42501';
  end if;
  if new.child_id is not null and not exists (
    select 1 from public.children c where c.id = new.child_id and c.family_id = new.family_id) then
    raise exception 'Çocuk bulunamadı';
  end if;
  for v in select * from jsonb_array_elements(new.answer) loop
    if jsonb_typeof(v) <> 'string' or (v #>> '{}') !~ '^[a-z0-9_]{1,40}$' then
      raise exception 'Geçersiz yanıt';
    end if;
  end loop;
  new.updated_at := now();
  return new;
end $$;
revoke execute on function public.intake_answers_guard() from public, anon, authenticated;

delete from public.intake_answers where question_key in ('child_diagnosis', 'child_medication', 'child_therapists', 'child_organizing', 'child_effort_avoid', 'child_waiting',
                              'child_rules_argue', 'child_tantrums', 'child_feelings', 'child_worry', 'child_transitions');
