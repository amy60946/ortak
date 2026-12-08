-- Hedef davranış eklenince aileye bildirim (kullanıcının 7 Aralık 2026 TestFlight geri bildirimi, "Moyo Mercek: G1":
-- uzman hedef davranış ekledi, Moyo Ebeveyn'e bildirim düşmedi; sunucuda böyle bir bildirim hiç tanımlı değildi).
-- Akış akislar.md 24 adım 1a, tür durumlar.md 8 ve P22, şema veritabani.md 33.
--
-- Kural: hedef davranış aileye İLK KEZ görünür olduğunda (ebeveyn kaydı açık, arşivli değil, paylaşım açık) ailenin bütün
-- ebeveynlerine tek bildirim: tür target_behavior_added (app parent). Metinde davranışın adı YOK (kilit ekranında görünür):
--   "Uzmanın <çocuk> için bir hedef davranış ekledi" · "Olay olduğunda Moyo'dan bildirebilirsin."
-- Uzman art arda birkaç hedef eklerse (10 dakika içinde, öncekini ebeveyn henüz okumadıysa) yeni satır ve yeni push yok:
-- okunmamış bildirim güncellenir ("… için n hedef davranış ekledi"; data.behavior_ids hepsini taşır).
-- Bir hedef için en çok bir kez (family_notified_at): ebeveyn kaydını kapatıp açmak, arşivden geri almak, adı ya da
-- stratejiyi düzeltmek yeniden bildirmez. Ebeveyn kaydı kapalı eklenen hedef, kayıt açıldığı an bildirilir.
-- Moyo: bildirime dokununca olay bildirme ekranı (tek hedefte o davranış seçili; birden çoksa o çocuğun listesi).
-- Tekrar çalıştırılabilir.

-- ---------------------------------------------------------------- 1. sütun
-- Var olan hedefler "bildirildi" sayılır (aile zaten görüyor; düzeltme yapılınca eski hedef için bildirim gitmesin).
-- Geri doldurma yalnız sütun ilk eklendiğinde; tetikleyiciler bu adımda kapalı (updated_at değişmesin).
do $$ begin
  if not exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'clinic_target_behaviors' and column_name = 'family_notified_at') then
    alter table public.clinic_target_behaviors add column family_notified_at timestamptz;
    alter table public.clinic_target_behaviors disable trigger user;
    update public.clinic_target_behaviors set family_notified_at = created_at;
    alter table public.clinic_target_behaviors enable trigger user;
  end if;
end $$;
comment on column public.clinic_target_behaviors.family_notified_at is
  'Aileye "hedef davranış eklendi" bildirimi gittiği an (yalnız sunucu yazar; boş = henüz aileye görünmedi)';

-- ---------------------------------------------------------------- 2. tetikleyici
-- BEFORE: işareti aynı satıra yazar. Ad sırası gereği koruma tetikleyicisinden (…_guard: klinik / paylaşım denetimi) sonra çalışır;
-- sonraki bir denetim ya da RLS satırı reddederse işlem bütünüyle geri alınır, bildirim de gitmez.
create or replace function public.clinic_target_behaviors_notify_family() returns trigger
language plpgsql security definer set search_path = '' as $$
declare l record; p record; n record; v_child text; v_ids jsonb; v_count integer;
begin
  -- işareti yalnız sunucu yazar: uzman sıfırlayıp aileye yeniden bildirim gönderemez, doldurup bildirimi bastıramaz
  if tg_op = 'INSERT' then new.family_notified_at := null; else new.family_notified_at := old.family_notified_at; end if;
  if new.family_notified_at is not null or new.archived or not new.parent_logging then return new; end if;
  select k.id, k.status, k.family_id, k.child_id into l from public.clinic_links k where k.id = new.link_id;
  if l.id is null or l.status <> 'active' then return new; end if;
  v_child := public.child_name(l.child_id);
  for p in select id from public.profiles where family_id = l.family_id loop
    select x.id, x.data into n from public.notifications x
     where x.user_id = p.id and x.app = 'parent' and x.kind = 'target_behavior_added' and x.read_at is null
       and x.created_at > now() - interval '10 minutes' and x.data ->> 'link_id' = new.link_id::text
     order by x.id desc limit 1;
    if n.id is not null then
      v_ids := coalesce(n.data -> 'behavior_ids', '[]'::jsonb) || to_jsonb(new.id);
      v_count := jsonb_array_length(v_ids);
      update public.notifications
         set title = left(format('Uzmanın %s için %s hedef davranış ekledi', v_child, v_count), 120),
             data = n.data || jsonb_build_object('behavior_ids', v_ids, 'count', v_count)
       where id = n.id;
    else
      perform public.notify(p.id, 'parent', 'target_behavior_added',
        format('Uzmanın %s için bir hedef davranış ekledi', v_child), 'Olay olduğunda Moyo''dan bildirebilirsin.',
        jsonb_build_object('behavior_id', new.id, 'behavior_ids', jsonb_build_array(new.id), 'link_id', new.link_id, 'count', 1),
        l.family_id, l.child_id);
    end if;
  end loop;
  new.family_notified_at := now();
  return new;
end $$;
revoke execute on function public.clinic_target_behaviors_notify_family() from public, anon, authenticated;
drop trigger if exists clinic_target_behaviors_notify_family on public.clinic_target_behaviors;
create trigger clinic_target_behaviors_notify_family before insert or update on public.clinic_target_behaviors
  for each row execute function public.clinic_target_behaviors_notify_family();

select public.finite_time_guard_attach();
