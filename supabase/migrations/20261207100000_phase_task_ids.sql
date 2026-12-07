-- Dönem ↔ birden çok rutin adımı (kullanıcı kararı 7 Aralık 2026, üçüncü tur: "Yeni dönem › ailede olan bir adımı bağla
-- seçeneklerinde çoklu seçim yapılabilsin"; rapor.md §3.3b, akislar.md 24.1, veritabani.md 44).
--
-- Bugün bir dönem (clinic_behavior_phases) tek adım tutar (task_id). Bu göç:
--   1. task_ids uuid[] ekler: döneme ailede ekli birden çok adım bağlanır (en çok 12 = en büyük rutin).
--   2. task_id (ilk adım) durur; eski uygulama sürümleri onu okur ve yazar. Sunucu ikisini eş tutar:
--        * task_ids dolu geldiyse task_id = ilk adım;
--        * yalnız task_id geldiyse (eski sürüm) task_ids = {task_id};
--        * düzeltmede yalnız task_id değiştiyse: yeni değer varsa task_ids = {task_id}, boşaltıldıysa o adım listeden düşer.
--   3. Tetikleyiciyi silmelere dayanıklı yapar. Bir adım silinince task_id "on delete set null" ile boşalır; bu bir
--      güncellemedir ve tetikleyici çalışır. Eski tetikleyici bu sırada günü ve paylaşımı yeniden denetliyordu (2 yıldan
--      eski dönemde ya da paylaşım aynı işlemde silinirken silme hata verebilirdi). Artık:
--        * paylaşım ve klinik yalnız eklemede hedef davranıştan okunur, düzeltmede eski değer korunur;
--        * gün yalnız eklemede ya da gün değişince denetlenir;
--        * adım ataması yalnız YENİ eklenen adımlar için denetlenir;
--        * silinmiş adımlar listeden kendiliğinden düşer.
-- Tekrar çalıştırılabilir. Yeni tablo ya da tarih sütunu yok.

alter table public.clinic_behavior_phases add column if not exists task_ids uuid[] not null default '{}';
comment on column public.clinic_behavior_phases.task_ids is
  'Döneme bağlı rutin adımları (çocuğa atanmış, en çok 12, sıra korunur). task_id = ilk adım (eski sürümler için eş tutulur).';

create or replace function public.clinic_behavior_phases_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  b record;
  child uuid;
  added uuid[];
begin
  if tg_op = 'UPDATE' and new.behavior_id is distinct from old.behavior_id then
    raise exception 'İşaret başka bir hedef davranışa taşınamaz' using errcode = 'check_violation', hint = 'phase_behavior_fixed';
  end if;

  -- Paylaşım ve klinik: eklemede hedef davranıştan; düzeltmede değişmez
  if tg_op = 'INSERT' then
    select t.link_id, t.clinic_id into b from public.clinic_target_behaviors t where t.id = new.behavior_id;
    if b.link_id is null then
      raise exception 'Hedef davranış bulunamadı' using errcode = 'check_violation', hint = 'behavior_not_found';
    end if;
    new.link_id := b.link_id;
    new.clinic_id := b.clinic_id;
  else
    new.link_id := old.link_id;
    new.clinic_id := old.clinic_id;
  end if;
  new.label := btrim(new.label);

  -- Gün: eklemede ya da değişince
  if (tg_op = 'INSERT' or new.starts_on is distinct from old.starts_on)
     and (new.starts_on is null or new.starts_on < public.tr_today() - 730 or new.starts_on > public.tr_today() + 30) then
    raise exception 'Başlangıç günü bugünden en çok 2 yıl önce ya da 30 gün sonra olabilir'
      using errcode = 'check_violation', hint = 'phase_date_invalid';
  end if;

  -- Bağlı adımlar: task_ids ile task_id eş tutulur
  new.task_ids := coalesce(new.task_ids, '{}');
  if tg_op = 'INSERT' then
    if cardinality(new.task_ids) = 0 and new.task_id is not null then
      new.task_ids := array[new.task_id];                                   -- eski sürüm yalnız task_id yazar
    end if;
  elsif new.task_ids is not distinct from old.task_ids and new.task_id is distinct from old.task_id then
    if new.task_id is null then
      new.task_ids := array_remove(old.task_ids, old.task_id);              -- adım silindi ya da eski sürüm bağı kaldırdı
    else
      new.task_ids := array[new.task_id];                                   -- eski sürüm başka adım seçti
    end if;
  end if;
  -- yinelenen ve boş düşer, sıra korunur
  select coalesce(array_agg(s.x order by s.o), '{}') into new.task_ids
    from (select u.x, min(u.o) as o from unnest(new.task_ids) with ordinality u(x, o) where u.x is not null group by u.x) s;
  if cardinality(new.task_ids) > 12 then
    raise exception 'Bir döneme en çok 12 adım bağlanabilir' using errcode = 'check_violation', hint = 'too_many_phase_tasks';
  end if;
  -- yeni eklenen adımlar bu çocuğa atanmış olmalı
  if tg_op = 'INSERT' then
    added := new.task_ids;
  else
    select coalesce(array_agg(x), '{}') into added from unnest(new.task_ids) x
     where x <> all (old.task_ids) and x is distinct from old.task_id;      -- zaten bağlı olan yeniden denetlenmez
  end if;
  if cardinality(added) > 0 then
    select l.child_id into child from public.clinic_links l where l.id = new.link_id;
    if exists (select 1 from unnest(added) x
                where not exists (select 1 from public.task_assignments a where a.task_id = x and a.child_id = child)) then
      raise exception 'Bu adım bu çocuğa atanmamış' using errcode = 'check_violation', hint = 'task_not_found';
    end if;
  end if;
  -- silinmiş adımlar listeden düşer (task_id yabancı anahtarı ilk adımı korur; ötekiler burada temizlenir)
  if cardinality(new.task_ids) > 0 then
    select coalesce(array_agg(u.x order by u.o), '{}') into new.task_ids
      from unnest(new.task_ids) with ordinality u(x, o) where exists (select 1 from public.tasks t where t.id = u.x);
  end if;
  new.task_id := new.task_ids[1];

  if tg_op = 'INSERT' then
    perform pg_advisory_xact_lock(hashtextextended('behavior_phases:' || new.behavior_id::text, 0));
    if (select count(*) from public.clinic_behavior_phases where behavior_id = new.behavior_id) >= 20 then
      raise exception 'Bir hedef davranışta en çok 20 işaret olabilir' using errcode = 'check_violation', hint = 'too_many_phases';
    end if;
    new.created_by := auth.uid();
    new.created_at := now();
  else
    new.created_by := old.created_by;
    new.created_at := old.created_at;
  end if;
  new.updated_at := now();
  return new;
end $$;
revoke execute on function public.clinic_behavior_phases_guard() from public, anon, authenticated;

-- Var olan dönemler: tek adımı listeye taşı (tetikleyici eş tutar; yalnız listesi boş olanlar)
update public.clinic_behavior_phases set task_ids = array[task_id] where task_id is not null and task_ids = '{}';
