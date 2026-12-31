-- Ailenin iki işlemi tek adımda biter: ya hepsi olur ya hiçbiri (27 Aralık 2026; Moyo penceresinin bulgusu). Tekrar çalıştırılabilir.
-- 1. Öneriyi kabul: bugün önce "kabul edildi" yazılıyor, rutin ayrı istekle ekleniyor. İkinci istek düşerse uzman "kabul etti" görür,
--    ailenin listesinde rutin yoktur. Artık rutin, çocuk ataması ve karar aynı işlemde yazılır; iki ebeveyn aynı anda kabul ederse rutin bir kez eklenir.
-- 2. Uzmandan ayrılma: birden çok çocuk tek tek ayrılıyor. Yarıda kalırsa bir çocuğun verisi paylaşılmaya devam eder. Artık hepsi birlikte ayrılır.
-- Eski uygulama sürümleri etkilenmez: bugünkü yollar aynen çalışır.

-- Karar verilmiş değişiklik önerisi, hedef rutin silinince kaybolmaz: uzman kararı görmeye devam eder. Bekleyen öneri eskisi gibi rutinle birlikte gider.
alter table public.clinic_task_suggestions drop constraint if exists cts_kind_check;
alter table public.clinic_task_suggestions add constraint cts_kind_check check (
  (kind = 'new' and target_task_id is null and not change_remove)
  or (kind = 'change' and (target_task_id is not null or status in ('accepted', 'declined'))));
create or replace function public.cts_change_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.kind = 'change' and not (tg_op = 'UPDATE' and new.target_task_id is null) and not exists (
       select 1 from public.tasks t join public.task_assignments a on a.task_id = t.id
        where t.id = new.target_task_id and t.family_id = new.family_id and a.child_id = new.child_id) then
    raise exception 'Değişiklik önerisi yalnız bu çocuğun adımına yapılır';
  end if;
  return new;
end $$;
revoke execute on function public.cts_change_guard() from public, anon, authenticated;
create or replace function public.tasks_keep_decided_suggestions() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.clinic_task_suggestions set target_task_id = null where target_task_id = old.id and status in ('accepted', 'declined');
  return old;
end $$;
revoke execute on function public.tasks_keep_decided_suggestions() from public, anon, authenticated;
drop trigger if exists tasks_keep_decided_suggestions on public.tasks;
create trigger tasks_keep_decided_suggestions before delete on public.tasks for each row execute function public.tasks_keep_decided_suggestions();

-- p_accept: [{ "suggestion_id": …, "id": rutin kimliği, "task": {…}, "children": […], "parents": […] }]; suggestion_id dışındaki alanlar family_tasks_save ile aynı.
--   Yeni rutin önerisinde id uygulamanın ürettiği kimliktir; değişiklik önerisinde önerinin hedef rutinidir. "Artık yapılmasın" önerisinde yalnız suggestion_id yeter.
-- p_decline: "şimdilik değil" denen önerilerin kimlikleri. Dönen: bu çağrıda karar verilen öneri sayısı (aynı istek yeniden gelirse 0).
create or replace function public.family_suggestions_accept(p_accept jsonb default '[]', p_decline uuid[] default '{}') returns integer
language plpgsql security invoker set search_path = '' as $$
declare
  fam uuid := public.my_family_id();
  yes uuid[]; no uuid[] := coalesce(p_decline, '{}');
  s public.clinic_task_suggestions%rowtype;
  it jsonb; save jsonb := '[]'; tid uuid; fresh uuid[] := '{}'; n integer := 0; today date := public.tr_today();
begin
  if fam is null then raise exception 'Önce giriş yapmalısın' using errcode = '42501'; end if;
  if p_accept is null or jsonb_typeof(p_accept) <> 'array' then raise exception 'Öneri listesi geçersiz' using errcode = '22023'; end if;
  select coalesce(array_agg((x ->> 'suggestion_id')::uuid), '{}') into yes from jsonb_array_elements(p_accept) x;
  if cardinality(yes) + cardinality(no) not between 1 and 50 or array_position(yes || no, null) is not null
     or (select count(distinct u) from unnest(yes || no) u) <> cardinality(yes || no) then
    raise exception 'Öneri listesi geçersiz' using errcode = '22023';
  end if;
  -- önce rutinler, sonra öneriler: rutin silme ve düzenleme de bu sırayla kilitler, karşılıklı bekleme olmaz
  perform 1 from public.tasks t where t.family_id = fam
     and (t.id in (select c.target_task_id from public.clinic_task_suggestions c where c.id = any (yes || no) and c.family_id = fam)
          or t.id in (select (x ->> 'id')::uuid from jsonb_array_elements(p_accept) x))
   order by t.id for update;
  -- hep aynı sırada kilitlenir: iki ebeveyn aynı anda karar verirse ikincisi ilkinin sonucunu görür
  for s in select * from public.clinic_task_suggestions c where c.id = any (yes || no) and c.family_id = fam and c.status <> 'draft' order by c.id for update loop
    n := n + 1;
    it := (select x from jsonb_array_elements(p_accept) x where (x ->> 'suggestion_id')::uuid = s.id);
    tid := case when s.kind = 'change' then s.target_task_id else (it ->> 'id')::uuid end;
    if s.status <> 'pending' then
      -- yanıtı kaybolan isteğin tekrarı: aynı karar, aynı rutin → sorun yok
      if (s.id = any (yes) and s.status = 'accepted' and (s.kind = 'change' or s.task_id = tid)) or (s.id = any (no) and s.status = 'declined') then continue; end if;
      raise exception 'Bu öneriye daha önce karar verilmiş' using errcode = '55000', hint = 'already_decided';
    end if;
    fresh := fresh || s.id;
    if s.id = any (yes) and not s.change_remove then
      if tid is null or (it ->> 'id') is not null and (it ->> 'id')::uuid <> tid then raise exception 'Görev kimliği geçersiz' using errcode = '22023'; end if;
      save := save || jsonb_build_array((it - 'suggestion_id') || jsonb_build_object('id', tid));
    end if;
  end loop;
  if n <> cardinality(yes || no) then raise exception 'Öneri bulunamadı' using errcode = '42501'; end if;

  if jsonb_array_length(save) > 0 then
    perform public.family_tasks_save(save);
    -- kabul edilen rutin önerinin çocuğuna atanmış olmalı; yoksa uzman "kabul etti" görür, çocuk rutini görmez
    if exists (select 1 from public.clinic_task_suggestions c join jsonb_array_elements(p_accept) x on (x ->> 'suggestion_id')::uuid = c.id
                where c.id = any (fresh) and not c.change_remove
                  and not exists (select 1 from public.task_assignments a where a.task_id = coalesce(c.target_task_id, (x ->> 'id')::uuid) and a.child_id = c.child_id)) then
      raise exception 'Rutin, önerinin yapıldığı çocuğa atanmalı' using errcode = '22023';
    end if;
  end if;
  update public.clinic_task_suggestions c
     set status = case when c.id = any (yes) then 'accepted' else 'declined' end, decided_at = now(),
         task_id = case when c.id = any (yes) and c.kind = 'new' then (select (x ->> 'id')::uuid from jsonb_array_elements(p_accept) x where (x ->> 'suggestion_id')::uuid = c.id) else c.task_id end
   where c.id = any (fresh);
  -- "artık yapılmasın": başlamamış rutin silinir, başlamış olan bugün biter (uygulamadaki kural)
  update public.tasks t set end_date = least(coalesce(t.end_date, today), today)
   where t.family_id = fam and t.start_date <= today and t.id in (select c.target_task_id from public.clinic_task_suggestions c where c.id = any (fresh) and c.change_remove and c.status = 'accepted');
  delete from public.tasks t
   where t.family_id = fam and t.start_date > today and t.id in (select c.target_task_id from public.clinic_task_suggestions c where c.id = any (fresh) and c.change_remove and c.status = 'accepted');
  return cardinality(fresh);
end $$;
revoke execute on function public.family_suggestions_accept(jsonb, uuid[]) from public, anon;
grant execute on function public.family_suggestions_accept(jsonb, uuid[]) to authenticated;

-- Ailenin seçtiği paylaşımlar birlikte biter. Zaten bitmiş olan sayılmaz; listede ailenin olmayan bir paylaşım varsa hiçbiri değişmez.
create or replace function public.family_links_revoke(p_link_ids uuid[]) returns integer
language plpgsql security definer set search_path = '' as $$
declare fam uuid := public.my_family_id(); ids uuid[]; n integer;
begin
  if fam is null then raise exception 'Önce giriş yapmalısın' using errcode = '42501'; end if;
  select array_agg(distinct u) into ids from unnest(p_link_ids) u;
  if coalesce(cardinality(ids), 0) not between 1 and 50 or array_position(ids, null) is not null then raise exception 'Paylaşım listesi geçersiz' using errcode = '22023'; end if;
  perform 1 from public.clinic_links l where l.id = any (ids) and l.family_id = fam order by l.id for update;
  get diagnostics n = row_count;
  if n <> cardinality(ids) then raise exception 'Paylaşım bulunamadı' using errcode = '42501'; end if;
  update public.clinic_links l set status = 'revoked', revoked_at = now(), revoked_by = auth.uid() where l.id = any (ids) and l.family_id = fam and l.status = 'active';
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.family_links_revoke(uuid[]) from public, anon;
grant execute on function public.family_links_revoke(uuid[]) to authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
