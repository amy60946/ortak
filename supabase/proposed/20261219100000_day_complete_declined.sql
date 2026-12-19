-- "Gün tamamlandı" bildirimi "Yapamam" denen adımda takılmasın (19 Aralık 2026, Koordinatör; kullanıcı kararı:
-- adım adım bildirim yerine gün bitince TEK bildirim).
-- Sorun: completions_notify_day yalnız 'pending' / 'approved' adımları bitmiş sayıyordu. Çocuk bir adıma "Yapamam"
-- deyince (status 'declined') gün hiç tamamlanmıyor, ebeveyne tek bildirim de hiç gitmiyordu (18 Aralık canlı deneme:
-- 13 adımdan 1'i "Yapamam", gün bildirimi yok).
-- Yeni kural: çocuk günün her adımına yanıt verdiyse (Yaptım ya da Yapamam) gün biter ve TEK bildirim gider
-- (adım başı "yapamadı" bildirimleri varsayılanda yalnız uygulama içinde; telefona giden bu özet).
-- Yapamam olan gün başlığı "bitirdi", hepsi Yapamam ise "bugün adımlarını yapamadı"; gövdede yapılamayan sayısı.
-- Önceki tanım: migrations/20261201110000_grouped_notifications.sql
create or replace function public.completions_notify_day() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  marked date;
  planned integer;
  done integer;
  waiting integer;
  declined integer;
  body text;
begin
  if new.status not in ('pending', 'approved', 'declined') then return null; end if;
  if tg_op = 'UPDATE' and old.status in ('pending', 'approved', 'declined') then return null; end if;   -- zaten yanıtlıydı
  if new.date is distinct from public.tr_today() then return null; end if;                                -- yalnız bugünün adımı
  -- yalnız çocuğun kendi işareti (oyun); ebeveynin onayı ya da kaydı değil
  if not exists (select 1 from public.children where id = new.child_id and user_id = auth.uid()) then return null; end if;
  -- çocuk satırını kilitle: aynı çocuğun eşzamanlı son işaretleri sırayla sayılır, gün bir kez işaretlenir
  select day_complete_on into marked from public.children where id = new.child_id for no key update;
  if marked is not distinct from new.date then return null; end if;
  select count(*)::integer,
         count(*) filter (where c.status in ('pending', 'approved'))::integer,
         count(*) filter (where c.status = 'pending')::integer,
         count(*) filter (where c.status = 'declined')::integer
    into planned, done, waiting, declined
    from public.task_assignments a
    join public.tasks t on t.id = a.task_id
    left join public.completions c on c.task_id = a.task_id and c.child_id = a.child_id and c.date = new.date
   where a.child_id = new.child_id and public.task_occurs_on(t, new.date);
  if planned = 0 or done + declined < planned then return null; end if;
  update public.children set day_complete_on = new.date where id = new.child_id;
  if tg_op = 'UPDATE' and old.status = 'retry' then return null; end if;   -- "bir daha denedi" bildirimi yeter
  body := concat_ws(' ',
    case when waiting > 0 then 'Onayını bekleyen ' || waiting || ' adım var.' end,
    case when declined > 0 then declined || ' adımı yapamadı.' end);
  perform public.notify_parents(new.family_id, 'day_complete',
    public.child_name(new.child_id) || case when done = 0 then ' bugün adımlarını yapamadı'
                                            when declined > 0 then ' bugünün adımlarını bitirdi'
                                            else ' bugünün adımlarını tamamladı' end,
    coalesce(body, ''),
    jsonb_build_object('child_id', new.child_id, 'date', new.date, 'steps', planned, 'pending', waiting)
      || case when declined > 0 then jsonb_build_object('declined', declined) else '{}'::jsonb end,   -- eski biçim aynı kalır
    new.child_id);
  return null;
end $$;
revoke execute on function public.completions_notify_day() from public, anon, authenticated;

drop trigger if exists completions_notify_day on public.completions;
create trigger completions_notify_day after insert or update of status on public.completions
  for each row execute function public.completions_notify_day();
