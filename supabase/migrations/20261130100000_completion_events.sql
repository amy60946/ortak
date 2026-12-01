-- =====================================================================
-- Tamamlama iz kaydı (ÖNERİ, 30 Kasım 2026; uygulanmadı). Tekrar çalıştırılabilir.
-- Neden: uzman raporu çocuğun "Yaptım"ı geri çekmesini, "Yapamam" deyişini ve "Tekrar dene" sayısını gösterecek. Bugün
--   `completions` satırı durum değiştikçe eziliyor; çocuğun "Geri al"ı satırı siliyor (child_set_status(…, 'assigned'),
--   migrations/20261105210000_macera_server_texts.sql). Geriye iz kalmıyor.
-- Ne: `completion_events`: tamamlamanın her DURUM DEĞİŞİMİ için bir satır. Yalnız `completions` üzerindeki tetikleyici yazar;
--   uygulamalar yalnız okur. Satırda yalnız durum, olay adı, kimin yaptığı (çocuk / ebeveyn / sistem), "Yapamam" nedeni ve zaman
--   var; serbest metin (ebeveyn notu, adım başlığı) ve kişi kimliği (hangi ebeveyn) KOPYALANMAZ.
--   Olay adları (durumlar.md 1.2):
--     done    çocuk "Yaptım" dedi (kayıt yok / declined → pending; incelemesiz adımda çocuk → approved)
--     redo    "Tekrar dene"den sonra yeniden "Yaptım" (retry → pending; incelemesiz adımda çocuk → approved)
--     undo    kayıt silindi: "Geri al" (pending / declined / retry → kayıt yok); old_status neyin geri alındığını söyler
--     decline çocuk "Yapamam" dedi (→ declined); nedeni oyun ikinci çağrıyla yazar, aynı satıra işlenir (aşağıda)
--     approve ebeveyn onayladı (→ approved; çocuğun incelemesiz "Yaptım"ı done / redo sayılır)
--     reject  ebeveyn reddetti (→ rejected)
--     retry   ebeveyn "Tekrar dene" dedi (→ retry)
--     reopen  ebeveyn kararını geri aldı (approved / rejected → pending)
--     other   bugün üretilmez: ileride eklenecek bir durum bu dosya güncellenmeden gelirse tamamlama yazımı bozulmasın diye
--   Kim (actor) oturumdan çıkarılır, sütunlardan değil: çocuğun cihazı (my_child_id() = satırın çocuğu) → child; ailenin ebeveyni
--   (my_family_id() = satırın ailesi) → parent; ötekiler (oturumsuz sunucu işi, yönetim) → system. Gerekçe: silmede karşılaştıracak
--   sütun yok; ebeveynin doğrudan yazımı reviewed_by doldurmaz; completions_child_done_at de çocuğu my_child_id() ile tanır.
--   Durumu değiştirmeyen güncelleme (not, motivasyon, taş, reviewed_by boşalması) satır yazmaz.
--   Zincirleme silme (adım, çocuk ya da aile silinince completions da silinir) olay yazmaz ve hata vermez: adım, çocuk ya da aile
--   satırı artık yoksa atlanır. Adım silinince olaylar kalır (task_id boşalır); çocuk ya da aile silinince olaylar da silinir.
--   Geçmiş doldurulmaz: iz, bu dosyanın uygulandığı andan başlar (öncesi için kaynak yok).
-- Erişim: RLS açık. Aile (ebeveyn) kendi ailesininkini okur; bağlı uzman `completions` ile aynı koşulla okur (clinic_sees_child:
--   etkin paylaşım, kendi çalışma alanı, üyelik açık, ekip içi görünürlük). Yazma politikası ve yetkisi yok; anon hiçbir şey yapamaz.
-- KVKK: hesap / çocuk silme zincirleme siler (families, children). Döküm (data_export_of) bu dosyada DEĞİŞMEDİ (ayrı öneri gerekir).
-- Sözleşme: sozlesme/veritabani.md 43, durumlar.md 1.2; envanter hukuk/46 Ek A. Test: supabase/test/test_completion_events.sql.
-- =====================================================================

-- ---------------------------------------------------------------- 1. tablo
create table if not exists public.completion_events (
  id              bigint generated always as identity primary key,
  family_id       uuid not null references public.families (id) on delete cascade,
  child_id        uuid not null references public.children (id) on delete cascade,
  task_id         uuid references public.tasks (id) on delete set null,   -- adım silinince olay kalır, bağ boşalır
  day             date not null,                                          -- tamamlamanın günü (completions.date)
  event           text not null check (event in ('done', 'redo', 'undo', 'decline', 'approve', 'reject', 'retry', 'reopen', 'other')),
  actor           text not null check (actor in ('child', 'parent', 'system')),
  old_status      text,                                                   -- completions.status; boş = kayıt yoktu (atanmış)
  new_status      text,                                                   -- boş = kayıt silindi (atanmışa döndü)
  decline_reason  text,                                                   -- yalnız decline olayında (completions.decline_reason)
  at              timestamptz not null default now(),
  check (old_status is distinct from new_status)
);
create index if not exists completion_events_child_day_idx on public.completion_events (child_id, day, id);
create index if not exists completion_events_family_idx on public.completion_events (family_id);
create index if not exists completion_events_task_idx on public.completion_events (task_id) where task_id is not null;

alter table public.completion_events enable row level security;
revoke all on public.completion_events from public, anon, authenticated;
grant select on public.completion_events to authenticated;
revoke all on sequence public.completion_events_id_seq from public, anon, authenticated;

-- ---------------------------------------------------------------- 2. RLS: yalnız okuma
drop policy if exists "tamamlama olayı: aile okur" on public.completion_events;
create policy "tamamlama olayı: aile okur" on public.completion_events for select to authenticated
  using (family_id = public.my_family_id());
-- completions'taki "tamamlama: bağlı klinik okur" ile aynı koşul (migrations/20261019000000_clinic.sql; clinic_sees_child'ın
-- son tanımı 20261022100000_clinic_assignments.sql, çalışma alanı 20261105090000_workspaces.sql)
drop policy if exists "tamamlama olayı: bağlı klinik okur" on public.completion_events;
create policy "tamamlama olayı: bağlı klinik okur" on public.completion_events for select to authenticated
  using (public.clinic_sees_child(child_id));

-- ---------------------------------------------------------------- 3. tetikleyici
create or replace function public.completions_events_trigger()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  row_ public.completions%rowtype;
  v_old text;
  v_new text;
  v_actor text;
  v_event text;
begin
  if tg_op = 'INSERT' then
    row_ := new; v_new := new.status;
  elsif tg_op = 'DELETE' then
    row_ := old; v_old := old.status;
    -- Silme zinciri (adım, çocuk ya da aile silindi): "Geri al" değildir; olay yazılmaz (yazılsa silinmiş satıra bağlanırdı).
    if not exists (select 1 from public.tasks t where t.id = row_.task_id)
       or not exists (select 1 from public.children c where c.id = row_.child_id)
       or not exists (select 1 from public.families f where f.id = row_.family_id) then
      return null;
    end if;
  else
    row_ := new; v_old := old.status; v_new := new.status;
    if v_old is not distinct from v_new then
      -- Durum aynı: olay yok. Tek istisna "Yapamam" nedeni: oyun önce child_set_status(…, 'declined'), sonra
      -- child_set_decline_reason çağırır; neden, o "Yapamam"ın olay satırına işlenir (yeni satır yazılmaz).
      if new.status = 'declined' and new.decline_reason is distinct from old.decline_reason then
        update public.completion_events e set decline_reason = new.decline_reason
         where e.id = (select x.id from public.completion_events x
                        where x.child_id = new.child_id and x.task_id = new.task_id and x.day = new.date
                        order by x.id desc limit 1)
           and e.event = 'decline';
      end if;
      return null;
    end if;
  end if;

  v_actor := case
    when auth.uid() is null then 'system'
    when public.my_child_id() = row_.child_id then 'child'
    when public.my_family_id() = row_.family_id then 'parent'
    else 'system' end;

  v_event := case
    when v_new is null then 'undo'
    when v_new = 'declined' then 'decline'
    when v_new = 'rejected' then 'reject'
    when v_new = 'retry' then 'retry'
    when v_new = 'approved' and v_actor <> 'child' then 'approve'
    when v_new in ('pending', 'approved') then
      case when v_old = 'retry' then 'redo'
           when v_new = 'pending' and v_old in ('approved', 'rejected') then 'reopen'
           else 'done' end
    else 'other' end;

  insert into public.completion_events (family_id, child_id, task_id, day, event, actor, old_status, new_status, decline_reason)
  values (row_.family_id, row_.child_id, row_.task_id, row_.date, v_event, v_actor, v_old, v_new,
          case when v_new = 'declined' then row_.decline_reason end);
  return null;
end $$;
revoke execute on function public.completions_events_trigger() from public, anon, authenticated;

drop trigger if exists completions_events on public.completions;
create trigger completions_events after insert or update of status, decline_reason or delete on public.completions
  for each row execute function public.completions_events_trigger();

select public.finite_time_guard_attach();
