-- =====================================================================
-- Oyunun iletileri Moyo'ya eksiksiz (17 Aralık 2026; uygulandı 17 Aralık 2026). Tekrar çalıştırılabilir.
-- Kullanıcı görevi: "Oyundaki iletilerin moyoya eksiksiz gelmesini sağla" (Yaptım / yapmadım, iptal vb. iletiler Moyo'ya eksiksiz
--   gelmeli, bildirimleri çalışmalı). Moyo Oyun'un sunucuya yazdığı her iletinin haritası: sozlesme/akislar.md 7
--   "Oyun → Moyo → uzman akış haritası". Üç ileti Moyo'ya hiç ulaşmıyordu:
--   1) Çocuğun "Geri al"ı (child_set_status(…, 'assigned') kaydı siler): ebeveyne hiçbir şey gitmiyordu; önceki "<ad> adımı
--      tamamladı · Onayını bekliyor." bildirimi okunmamış kalıyor, Moyo'da artık olmayan bir onay için duruyordu.
--      → ebeveynlere task_undone ("<ad> geri aldı: <adım>"); aynı adım ve günün okunmamış task_done / task_declined / retry_done
--        bildirimleri okundu sayılır. Aynı adım ve gün için okunmamış task_undone varsa yeni satır açılmaz, o satır güncellenir
--        (çocuk art arda işaretleyip geri alırsa liste dolmaz). Çocuk adımı yeniden işaretleyince okunmamış task_undone okundu sayılır.
--        Yalnız çocuğun kendi cihazının silmesi; adım, çocuk ya da aile silinince (zincirleme silme) bildirim yok.
--   2) Çocuğun ödül isteğini geri çekmesi (cancel_reward_request): ebeveyne gitmiyordu; "<ad> bir ödül istiyor" bildirimi okunmamış
--      kalıyordu. → ebeveynlere reward_canceled ("<ad> ödül isteğini geri çekti" · ödülün adı); o isteğin reward_request bildirimi okundu.
--   3) "Yapamam" nedeni (child_set_decline_reason, oyun 2 Aralık 2026'dan beri soruyor): uzman görüyordu, ebeveyn görmüyordu.
--      → ebeveynin task_declined bildiriminin metni nedeni söyler ("Nedeni: zor geldi. Konuşmak isteyebilirsin."), veride reason;
--        yeni satır ve yeni anlık bildirim yok (neden "Yapamam"dan birkaç saniye sonra gelir). Neden değişirse metin de değişir.
--   Anlık bildirim (push): task_undone ebeveynin "adım bildirimi" ayarına uyar (step_done, task_done / task_declined ile aynı;
--   varsayılan kapalı, yalnız uygulama içi liste). reward_canceled hep yalnız uygulama içi (günde bir bildirim ilkesi, hukuk_notlari 5a).
--   Ayrı tetikleyiciler: completions_notify, completions_notify_day ve notifications_push_pref DEĞİŞMEDİ (başka işler onlara dokunabilir).
-- Sözleşme: sozlesme/akislar.md 7, veritabani.md (bildirimler), durumlar.md (bildirim türleri). Test: test/test_akis_oyun_moyo_uzman.sql.
-- Uygulamalar: Moyo (parent-app) iki yeni türü listede gösterir ve "Yapamam" nedenini Maceralar'da yazar; eski Moyo sürümü yeni
--   türleri genel simgeyle gösterir, dokununca listede kalır (bozulmaz). Oyun ve Moyo Mercek değişmez.
-- =====================================================================

-- ---------------------------------------------------------------- 1. "Yapamam" nedeninin ebeveyne görünen adı
create or replace function public.decline_reason_text(p_reason text)
returns text language sql immutable set search_path = '' as $$
  select case p_reason when 'hard' then 'zor geldi' when 'no_time' then 'vakti yoktu'
                       when 'did_not_want' then 'istemedi' when 'other' then 'başka bir neden' end
$$;
revoke execute on function public.decline_reason_text(text) from public, anon;
grant execute on function public.decline_reason_text(text) to authenticated;

-- ---------------------------------------------------------------- 2. çocuğun "Geri al"ı
create or replace function public.completions_notify_undo() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  t record;
  nm text;
  d jsonb;
  ttl text;
  bdy text;
  n integer;
begin
  if old.status not in ('pending', 'declined', 'retry') then return null; end if;
  -- yalnız çocuğun kendi cihazı (oyun); zincirleme silmede çocuk satırı yoksa da çıkılır
  if not exists (select 1 from public.children where id = old.child_id and user_id = auth.uid()) then return null; end if;
  select title into t from public.tasks where id = old.task_id;
  if not found then return null; end if;
  nm := public.child_name(old.child_id);
  -- artık geçerli olmayan "onayını bekliyor" / "yapamadı" / "bir daha denedi" bildirimleri
  update public.notifications set read_at = now()
   where app = 'parent' and child_id = old.child_id and read_at is null
     and kind in ('task_done', 'task_declined', 'retry_done')
     and data ->> 'task_id' = old.task_id::text and data ->> 'date' = old.date::text;
  d := jsonb_build_object('task_id', old.task_id, 'child_id', old.child_id, 'date', old.date, 'undone', old.status);
  ttl := left(nm || ' geri aldı: ' || coalesce(t.title, ''), 120);
  bdy := case old.status when 'declined' then '"Yapamam" işaretini kaldırdı.' else 'Artık onayını beklemiyor.' end;
  update public.notifications set title = ttl, body = bdy, data = d, created_at = now()
   where app = 'parent' and kind = 'task_undone' and child_id = old.child_id and read_at is null
     and data ->> 'task_id' = old.task_id::text and data ->> 'date' = old.date::text;
  get diagnostics n = row_count;
  if n = 0 then
    perform public.notify_parents(old.family_id, 'task_undone', ttl, bdy, d, old.child_id);
  end if;
  return null;
end $$;
revoke execute on function public.completions_notify_undo() from public, anon, authenticated;
drop trigger if exists completions_notify_undo on public.completions;
create trigger completions_notify_undo after delete on public.completions
  for each row execute function public.completions_notify_undo();

-- Çocuk adımı yeniden işaretleyince "geri aldı" haberi eskir
create or replace function public.completions_undo_seen() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then return null; end if;
  update public.notifications set read_at = now()
   where app = 'parent' and kind = 'task_undone' and child_id = new.child_id and read_at is null
     and data ->> 'task_id' = new.task_id::text and data ->> 'date' = new.date::text;
  return null;
end $$;
revoke execute on function public.completions_undo_seen() from public, anon, authenticated;
drop trigger if exists completions_undo_seen on public.completions;
create trigger completions_undo_seen after insert or update of status on public.completions
  for each row execute function public.completions_undo_seen();

-- ---------------------------------------------------------------- 3. "Yapamam" nedeni ebeveynin bildiriminde
create or replace function public.completions_notify_reason() returns trigger
language plpgsql security definer set search_path = '' as $$
declare r text := public.decline_reason_text(new.decline_reason);
begin
  if new.status <> 'declined' or new.decline_reason is not distinct from old.decline_reason then return null; end if;
  update public.notifications
     set body = case when r is null then 'Konuşmak isteyebilirsin.' else 'Nedeni: ' || r || '. Konuşmak isteyebilirsin.' end,
         data = case when new.decline_reason is null then data - 'reason' else data || jsonb_build_object('reason', new.decline_reason) end
   where app = 'parent' and kind = 'task_declined' and child_id = new.child_id
     and data ->> 'task_id' = new.task_id::text and data ->> 'date' = new.date::text
     and created_at >= new.created_at;
  return null;
end $$;
revoke execute on function public.completions_notify_reason() from public, anon, authenticated;
drop trigger if exists completions_notify_reason on public.completions;
create trigger completions_notify_reason after update of decline_reason on public.completions
  for each row execute function public.completions_notify_reason();

-- ---------------------------------------------------------------- 4. ödül isteğini geri çekme
create or replace function public.reward_requests_notify_cancel() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status <> 'canceled' or old.status <> 'pending' then return null; end if;
  if not exists (select 1 from public.children where id = new.child_id and user_id = auth.uid()) then return null; end if;
  update public.notifications set read_at = now()
   where app = 'parent' and kind = 'reward_request' and read_at is null and data ->> 'request_id' = new.id::text;
  perform public.notify_parents(new.family_id, 'reward_canceled',
    left(public.child_name(new.child_id) || ' ödül isteğini geri çekti', 120),
    public.reward_label(new.title, new.unit, new.amount),
    jsonb_build_object('request_id', new.id, 'child_id', new.child_id), new.child_id);
  return null;
end $$;
revoke execute on function public.reward_requests_notify_cancel() from public, anon, authenticated;
drop trigger if exists reward_requests_notify_cancel on public.reward_requests;
create trigger reward_requests_notify_cancel after update of status on public.reward_requests
  for each row execute function public.reward_requests_notify_cancel();

-- ---------------------------------------------------------------- 5. anlık bildirim kararı (yeni türler)
-- notifications_push_pref'ten sonra koşar (tetikleyiciler ada göre sıralanır); yalnız bu dosyanın türlerine dokunur.
create or replace function public.notifications_push_pref_game() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.push and new.app = 'parent' then
    if new.kind = 'task_undone' then
      new.push := (public.parent_notification_prefs_of(new.user_id) ->> 'step_done')::boolean;
    elsif new.kind = 'reward_canceled' then
      new.push := false;
    end if;
  end if;
  return new;
end $$;
revoke execute on function public.notifications_push_pref_game() from public, anon, authenticated;
drop trigger if exists notifications_push_pref_game on public.notifications;
create trigger notifications_push_pref_game before insert on public.notifications
  for each row execute function public.notifications_push_pref_game();

select public.finite_time_guard_attach();
