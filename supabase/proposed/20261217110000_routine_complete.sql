-- =====================================================================
-- Rutin bitince ebeveyne bildirim (ÖNERİ, 17 Aralık 2026; uygulanmadı). Tekrar çalıştırılabilir.
-- Kullanıcı görevi: "Moyo oyunda rutinlerin notif gitmeme sebebini araştır ve düzelt" ("Rutinlerin hepsini yaptım"a basmama rağmen
--   Moyo'ya bildirim gitmiyor). Sebep: oyun bir rutinin son adımı işaretlenince "Rutin tamam!" der, ama sunucu yalnız çocuğun o günkü
--   BÜTÜN adımları işaretlenince day_complete gönderiyor (20 Kasım kararı, günde en çok bir bildirim); tek adım bildirimi (task_done)
--   varsayılanda telefona gitmiyor (step_done kapalı). Kullanıcı kararı 17 Aralık 2026 (seçenek "Rutin bitince gitsin").
-- Kural (routine_complete, app 'parent'):
--   * Çocuğun kendi cihazı (oyun) bugünün (Türkiye günü) bir adımını pending ya da approved yapınca, adım bir rutine aitse
--     (tasks.routine_id) ve o rutinin bugün planlı adımları en az 2 ise (oyun da 2+ adımlı rutini rutin kartı olarak gösterir) ve
--     hepsi pending ya da approved ise ebeveynlere tek bildirim.
--   * Çocuk, rutin ve gün başına en çok bir: aynı rutin için bugün routine_complete satırı varsa yenisi yok (geri al + yeniden yap,
--     sonradan eklenen adım ikinci bildirim üretmez). Çocuk satırı kilitlenir (day_complete ile aynı sıra).
--   * O işaret çocuğun bütün gününü de tamamlıyorsa yalnız day_complete gider (bu bildirim çıkmaz). "Tekrar dene"den sonraki
--     işaret (retry → pending) retry_done ile haber verdiği için bu bildirim çıkmaz.
--   * Metinde çocuğun adı yok (hukuk/48 §4: bildirim metninde ad olmaz; ad uygulama içinde data.child_id'den):
--     başlık "<rutin adı> tamamlandı" (ad boşsa "Bir rutin tamamlandı"), metin "Bütün adımlar işaretlendi." + onay bekleyen sayısı.
--     data = {child_id, routine_id, date, steps, pending}.
--   * Telefona push ebeveynin "Günün özeti" anahtarına (parent_notification_prefs.day_complete, varsayılan AÇIK) uyar.
-- Ayrı tetikleyiciler: completions_notify, completions_notify_day ve notifications_push_pref DEĞİŞMEDİ. proposed/20261217100000
--   (oyunun iletileri) ile aynı tabloya dokunur ama aynı işlevlere dokunmaz; iki dosya herhangi bir sırayla çalıştırılabilir.
-- Sözleşme: sozlesme/akislar.md 25 "5a", veritabani.md 34, durumlar.md (bildirim türleri). Test: supabase/test/test_routine_complete.sql.
-- Uygulama: Moyo (parent-app) yeni türü simgeyle gösterir, dokununca onay ekranı; eski Moyo sürümü genel simgeyle gösterir (bozulmaz).
-- =====================================================================

create or replace function public.completions_notify_routine() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  rid uuid;
  rtitle text;
  planned integer;
  done integer;
  waiting integer;
  day_planned integer;
  day_done integer;
begin
  if new.status not in ('pending', 'approved') then return null; end if;
  if tg_op = 'UPDATE' and old.status in ('pending', 'approved', 'retry') then return null; end if;   -- zaten işaretliydi / bir daha denedi
  if new.date is distinct from public.tr_today() then return null; end if;                           -- yalnız bugünün adımı
  -- yalnız çocuğun kendi işareti (oyun); ebeveynin onayı ya da kaydı değil
  if not exists (select 1 from public.children where id = new.child_id and user_id = auth.uid()) then return null; end if;
  select routine_id into rid from public.tasks where id = new.task_id;
  if rid is null then return null; end if;
  -- çocuk satırını kilitle: aynı rutinin eşzamanlı son işaretleri sırayla sayılır
  perform 1 from public.children where id = new.child_id for no key update;
  if exists (select 1 from public.notifications
              where child_id = new.child_id and kind = 'routine_complete'
                and data ->> 'routine_id' = rid::text and data ->> 'date' = new.date::text) then
    return null;
  end if;
  select count(*)::integer,
         count(*) filter (where c.status in ('pending', 'approved'))::integer,
         count(*) filter (where c.status = 'pending')::integer,
         (array_agg(nullif(btrim(t.routine_title), '') order by t.routine_position nulls last, t.sort_order)
            filter (where nullif(btrim(t.routine_title), '') is not null))[1]
    into planned, done, waiting, rtitle
    from public.task_assignments a
    join public.tasks t on t.id = a.task_id
    left join public.completions c on c.task_id = a.task_id and c.child_id = a.child_id and c.date = new.date
   where a.child_id = new.child_id and t.routine_id = rid and public.task_occurs_on(t, new.date);
  if planned < 2 or done < planned then return null; end if;
  -- günün bütün adımları da bittiyse day_complete yeter
  select count(*)::integer, count(*) filter (where c.status in ('pending', 'approved'))::integer
    into day_planned, day_done
    from public.task_assignments a
    join public.tasks t on t.id = a.task_id
    left join public.completions c on c.task_id = a.task_id and c.child_id = a.child_id and c.date = new.date
   where a.child_id = new.child_id and public.task_occurs_on(t, new.date);
  if day_done >= day_planned then return null; end if;
  perform public.notify_parents(new.family_id, 'routine_complete',
    coalesce(left(rtitle, 60) || ' tamamlandı', 'Bir rutin tamamlandı'),
    'Bütün adımlar işaretlendi.' || case when waiting > 0 then ' Onayını bekleyen ' || waiting || ' adım var.' else '' end,
    jsonb_build_object('child_id', new.child_id, 'routine_id', rid, 'date', new.date, 'steps', planned, 'pending', waiting),
    new.child_id);
  return null;
end $$;
revoke execute on function public.completions_notify_routine() from public, anon, authenticated;
drop trigger if exists completions_notify_routine on public.completions;
create trigger completions_notify_routine after insert or update of status on public.completions
  for each row execute function public.completions_notify_routine();

-- Anlık bildirim kararı: notifications_push_pref'ten sonra koşar (tetikleyiciler ada göre sıralanır); yalnız bu türe dokunur.
create or replace function public.notifications_push_pref_routine() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.push and new.app = 'parent' and new.kind = 'routine_complete' then
    new.push := (public.parent_notification_prefs_of(new.user_id) ->> 'day_complete')::boolean;
  end if;
  return new;
end $$;
revoke execute on function public.notifications_push_pref_routine() from public, anon, authenticated;
drop trigger if exists notifications_push_pref_routine on public.notifications;
create trigger notifications_push_pref_routine before insert on public.notifications
  for each row execute function public.notifications_push_pref_routine();

select public.finite_time_guard_attach();
