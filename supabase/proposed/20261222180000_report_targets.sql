-- Sayısal hedefler (rapor.md §15; Oguz'un onayı 22 Aralık 2026): uzman, Davranış trendi raporundaki bir konu için
-- hedef değer, ölçüt (art arda kaç hafta) ve hedefe bakılacak günü yazar.
--   * Yalnız klinik okur ve yazar. Aile göremez: bu yüzden ailenin doğrudan okuduğu clinic_target_behaviors'a sütun değil, ayrı tablo.
--   * Konu: bir hedef davranış, çocuğa atanmış bir rutin ya da çocuğa atanmış tek bir adım. Konu başına tek hedef.
--   * Başlangıç ve son dönem değerleri burada tutulmaz; rapor kayıtlardan hesaplar.
-- Tekrar çalıştırılabilir. Var olan hiçbir satırı değiştirmez.

create table if not exists public.clinic_report_targets (
  id           uuid primary key default gen_random_uuid(),
  clinic_id    uuid not null references public.clinics (id) on delete cascade,             -- hedef davranışta sunucu doldurur
  link_id      uuid not null references public.clinic_links (id) on delete cascade,        -- hedef davranışta sunucu doldurur
  behavior_id  uuid references public.clinic_target_behaviors (id) on delete cascade,
  routine_id   uuid,                                                                       -- tasks.routine_id (paket kimliği; ayrı tablosu yok)
  task_id      uuid references public.tasks (id) on delete cascade,                        -- tek adım
  measure      text not null check (measure in ('frequency', 'abc', 'duration', 'rate')),  -- hedefin yazıldığı ölçüm; davranışın türü sonra değişirse rapor hedefi kullanmaz
  bound        text not null check (bound in ('max', 'min')),                              -- en çok / en az
  value        numeric(5, 1) not null check (value >= 0 and value <= 999),                 -- haftalık olay, dakika ya da yüzde
  streak_weeks smallint not null check (streak_weeks between 1 and 12),                    -- art arda kaç hafta
  review_on    date not null,                                                              -- hedefe bakılacak gün
  created_by   uuid references auth.users (id) on delete set null,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  constraint clinic_report_targets_topic check (num_nonnulls(behavior_id, routine_id, task_id) = 1),
  constraint clinic_report_targets_rate check ((measure = 'rate') = (behavior_id is null) and (measure <> 'rate' or (bound = 'min' and value <= 100))),
  constraint clinic_report_targets_behavior_key unique (behavior_id),
  constraint clinic_report_targets_routine_key unique (link_id, routine_id),
  constraint clinic_report_targets_task_key unique (link_id, task_id)
);
-- Dosyanın adımsız ilk hâli çalıştırıldıysa tabloyu bu hâle getirir
alter table public.clinic_report_targets add column if not exists task_id uuid references public.tasks (id) on delete cascade;
alter table public.clinic_report_targets
  drop constraint if exists clinic_report_targets_topic, drop constraint if exists clinic_report_targets_rate,
  drop constraint if exists clinic_report_targets_task_key;
alter table public.clinic_report_targets
  add constraint clinic_report_targets_topic check (num_nonnulls(behavior_id, routine_id, task_id) = 1),
  add constraint clinic_report_targets_rate check ((measure = 'rate') = (behavior_id is null) and (measure <> 'rate' or (bound = 'min' and value <= 100))),
  add constraint clinic_report_targets_task_key unique (link_id, task_id);
create index if not exists clinic_report_targets_link_idx on public.clinic_report_targets (link_id);
create index if not exists clinic_report_targets_clinic_idx on public.clinic_report_targets (clinic_id);
create index if not exists clinic_report_targets_task_idx on public.clinic_report_targets (task_id);
create index if not exists clinic_report_targets_created_by_idx on public.clinic_report_targets (created_by);
alter table public.clinic_report_targets enable row level security;
revoke all on public.clinic_report_targets from public, anon, authenticated;
grant select, insert, update, delete on public.clinic_report_targets to authenticated;

create or replace function public.clinic_report_targets_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  b record;
  -- Bu işlev tabloları sahibi olarak okur: yetkisi olmayan kullanıcı, kaydın var olup olmadığını hatadan öğrenmesin
  allowed boolean;
begin
  if tg_op = 'UPDATE' and (new.behavior_id is distinct from old.behavior_id or new.routine_id is distinct from old.routine_id
                           or new.task_id is distinct from old.task_id
                           or new.link_id is distinct from old.link_id) then
    raise exception 'Sayısal hedef başka bir konuya taşınamaz' using errcode = 'check_violation', hint = 'target_topic_fixed';
  end if;
  if new.behavior_id is not null then
    select t.link_id, t.clinic_id into b from public.clinic_target_behaviors t where t.id = new.behavior_id;
    allowed := auth.uid() is null or (public.clinician_access() and public.clinic_link_mine(b.link_id) and public.clinic_link_visible(b.link_id));
    if b.link_id is null or allowed is not true then
      raise exception 'Hedef davranış bulunamadı' using errcode = 'check_violation', hint = 'behavior_not_found';
    end if;
    new.link_id := b.link_id;
    new.clinic_id := b.clinic_id;
  elsif new.routine_id is not null or new.task_id is not null then
    select l.id as link_id, l.clinic_id, l.child_id into b from public.clinic_links l where l.id = new.link_id;
    allowed := auth.uid() is null or (public.clinician_access() and public.clinic_link_mine(b.link_id) and public.clinic_link_visible(b.link_id));
    if b.link_id is null or allowed is not true then
      raise exception 'Paylaşım bulunamadı' using errcode = 'check_violation', hint = 'link_not_found';
    end if;
    new.clinic_id := b.clinic_id;
    if tg_op = 'INSERT' and new.routine_id is not null and not exists (
      select 1 from public.task_assignments a join public.tasks t on t.id = a.task_id
       where a.child_id = b.child_id and t.routine_id = new.routine_id) then
      raise exception 'Bu rutin bu çocuğa atanmamış' using errcode = 'check_violation', hint = 'routine_not_found';
    end if;
    if tg_op = 'INSERT' and new.task_id is not null and not exists (
      select 1 from public.task_assignments a where a.child_id = b.child_id and a.task_id = new.task_id) then
      raise exception 'Bu adım bu çocuğa atanmamış' using errcode = 'check_violation', hint = 'task_not_found';
    end if;
  end if;
  -- Gün yalnız yazılırken denetlenir: günü geçmiş hedefin öteki alanları düzeltilebilir
  if (tg_op = 'INSERT' or new.review_on is distinct from old.review_on)
     and (new.review_on is null or new.review_on < public.tr_today() or new.review_on > public.tr_today() + 730) then
    raise exception 'Bakılacak gün bugün ya da sonrası olmalı (en çok 2 yıl)' using errcode = 'check_violation', hint = 'target_date_invalid';
  end if;
  if tg_op = 'INSERT' then
    new.created_by := auth.uid();
    new.created_at := now();
  else
    new.created_by := old.created_by;
    new.created_at := old.created_at;
  end if;
  new.updated_at := now();
  return new;
end $$;
revoke execute on function public.clinic_report_targets_guard() from public, anon, authenticated;
drop trigger if exists clinic_report_targets_guard on public.clinic_report_targets;
create trigger clinic_report_targets_guard before insert or update on public.clinic_report_targets
  for each row execute function public.clinic_report_targets_guard();

-- Klinik: hedef davranışla aynı kural (seçili alanın uzmanı, paylaşım ona görünür). Aile okumaz.
drop policy if exists "sayısal hedef: klinik" on public.clinic_report_targets;
create policy "sayısal hedef: klinik" on public.clinic_report_targets for all to authenticated
  using (clinic_id = public.my_clinic_id() and public.clinician_access() and public.clinic_link_mine(link_id) and public.clinic_link_visible(link_id))
  with check (clinic_id = public.my_clinic_id() and public.clinician_access() and public.clinic_link_mine(link_id) and public.clinic_link_visible(link_id));

select public.finite_time_guard_attach();

-- Beklenen sonuç: tek satır, "Sayısal hedefler hazır"
select case when to_regclass('public.clinic_report_targets') is not null
             and (select relrowsecurity from pg_class where oid = 'public.clinic_report_targets'::regclass)
            then 'Sayısal hedefler hazır' else 'EKSİK' end as sonuc;
