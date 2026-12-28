-- Ailenin işlemleri: aynı anda gelen, yarıda kalan ya da yeniden denenen istekler (28 Aralık 2026 derin inceleme). Tekrar çalıştırılabilir.
-- Var olan işlevlerin gövdesi değişir; give_reward isteğe bağlı bir alan, game_saves bir sütun kazanır. Test: test_family_actions_safe.sql, es_zamanli.sh.

-- 1. Aileden ayrılma: iki ebeveyn aynı anda başka ailelere geçerse ikisi de ötekini "hâlâ ailede" görüyor, aile çocuklarıyla birlikte siliniyordu.
CREATE OR REPLACE FUNCTION public.join_family(p_code text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  uid uuid := auth.uid();
  inv public.invite_codes%rowtype;
  old_fid uuid;
  t json;
begin
  if uid is null or not exists (select 1 from public.profiles where id = uid) then
    raise exception 'Önce giriş yapmalısın' using errcode = '42501';
  end if;
  t := public.code_throttled();
  if t is not null then return t; end if;

  select * into inv from public.invite_codes
    where code = upper(trim(p_code)) and kind = 'parent'
    for update;
  if not found then return public.code_rejected('not_found'); end if;
  if public.code_problem(inv.used_at, inv.expires_at) is not null then
    return public.code_rejected(public.code_problem(inv.used_at, inv.expires_at));
  end if;

  select family_id into old_fid from public.profiles where id = uid for update;
  perform 1 from public.families where id = old_fid for update;   -- son kalan ebeveyn denetimi sırayla yapılır
  if old_fid = inv.family_id then
    raise exception 'Zaten bu ailedesin';
  end if;
  if old_fid is not null
     and not exists (select 1 from public.profiles where family_id = old_fid and id <> uid)
     and (exists (select 1 from public.children where family_id = old_fid)
          or exists (select 1 from public.tasks where family_id = old_fid)) then
    raise exception 'Kendi hesabında kayıtlı çocuk ya da rutin var; katılırsan silinir. Önce onları sil ya da başka bir e-postayla katıl.';
  end if;

  update public.profiles set family_id = inv.family_id, invited_by = inv.created_by where id = uid;
  update public.invite_codes set used_at = now(), used_by = uid where code = inv.code;
  if old_fid is not null and not exists (select 1 from public.profiles where family_id = old_fid) then
    delete from public.families where id = old_fid;
  end if;
  return json_build_object('family_id', inv.family_id);
end $function$

;

-- parent_assignments_guard (önceki tanım: migrations/20261105210000_macera_server_texts.sql)
create or replace function public.parent_assignments_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and (new.task_id <> old.task_id or new.user_id <> old.user_id or new.family_id <> old.family_id) then
    raise exception 'Atama değiştirilemez; silip yeniden ekle';
  end if;
  if public.task_family(new.task_id) is distinct from new.family_id then
    raise exception 'Adım bu ailenin değil';
  end if;
  if not exists (select 1 from public.profiles p where p.id = new.user_id and p.family_id = new.family_id) then
    raise exception 'Yalnız ailedeki bir ebeveyne atanabilir' using hint = 'not_family_parent';
  end if;
  return new;
end $$;

-- 1b. Hesap silme: son iki ebeveyn aynı anda silerse çocukların kaydı sahipsiz kalıyordu; klinikte de sahip silerken yerine geçecek uzman aynı anda ayrılabiliyordu.
create or replace function public.account_delete_of(p_uid uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  fid uuid;
  r record;
  heir uuid;
  sole uuid[] := '{}';
begin
  select family_id into fid from public.profiles where id = p_uid;
  perform 1 from public.families where id = fid for update;   -- join_family ile aynı kilit
  perform 1 from public.clinics c where c.id in (select x.clinic_id from public.clinic_members x where x.clinician_id = p_uid and x.status = 'active') order by c.id for update;
  if fid is not null and not exists (select 1 from public.profiles where family_id = fid and id <> p_uid) then
    delete from public.families where id = fid;
  end if;
  if exists (select 1 from public.clinicians where id = p_uid) then
    for r in select x.clinic_id, x.role from public.clinic_members x where x.clinician_id = p_uid and x.status = 'active' loop
      select y.clinician_id into heir from public.clinic_members y
       where y.clinic_id = r.clinic_id and y.status = 'active' and y.clinician_id <> p_uid
       order by (y.role <> 'owner'), y.joined_at limit 1;
      if heir is null then
        sole := sole || r.clinic_id;
      elsif r.role = 'owner' then
        update public.clinic_members set role = 'owner' where clinic_id = r.clinic_id and clinician_id = heir;
        update public.clinicians set role = 'owner' where id = heir and clinic_id = r.clinic_id;
        update public.clinic_links set clinician_id = heir where clinic_id = r.clinic_id and clinician_id = p_uid;
      else
        update public.clinic_links set clinician_id = null where clinic_id = r.clinic_id and clinician_id = p_uid;
      end if;
    end loop;
    -- kimsenin varsayılan alanı silinecek alanda kalmasın (başka uzmanın satırı silinmesin)
    update public.clinicians m set clinic_id = public.clinician_personal_workspace_for(m.id), role = 'owner'
     where m.id <> p_uid and m.clinic_id = any (sole);
    delete from public.clinics where id = any (sole) or personal_of = p_uid;
  end if;
  delete from auth.users where id = p_uid;
end $$;
create or replace function public.clinic_leave()
returns void language plpgsql security definer set search_path = '' as $$
declare
  cid uuid := public.my_clinic_id();
  nm text := coalesce(nullif((select name from public.clinicians where id = auth.uid()), ''), 'Bir uzman');
  r record;
begin
  if cid is null then raise exception 'not_member'; end if;
  if (select personal_of from public.clinics where id = cid) is not null then raise exception 'personal_workspace'; end if;
  perform 1 from public.clinics where id = cid for update;   -- account_delete_of ile aynı kilit
  if public.my_clinic_role() = 'owner' then raise exception 'owner_cannot_leave'; end if;
  perform public.clinic_member_end(cid, auth.uid());
  for r in select clinician_id from public.clinic_members where clinic_id = cid and role = 'owner' and status = 'active' loop
    perform public.notify(r.clinician_id, 'clinic', 'team_left', nm || ' ekipten ayrıldı', '',
      jsonb_build_object('clinic_id', cid, 'clinician_id', auth.uid()));
  end loop;
end $$;

-- 2. Uzman daveti: planın hazırlandığı çocuk zaten paylaşılıyorsa plan kardeşine uygulanıyordu. Artık davet harcanmadan açık hata verilir.
create or replace function public.redeem_clinic_invite_children(p_code text, p_child_ids uuid[], p_share_history boolean default false,
                                                               p_consent_version text default null, p_plan_child uuid default null,
                                                               p_share_consent text default null)
returns json language plpgsql security definer set search_path = '' as $$
declare
  fid uuid := public.my_family_id();
  inv public.clinic_invites%rowtype;
  ids uuid[] := '{}';
  plan_links uuid[];
  lid uuid;
  t json;
  why text;
  visible integer := 0;
begin
  if fid is null then raise exception 'Önce ebeveyn olarak giriş yapmalısın'; end if;
  if coalesce(array_length(p_child_ids, 1), 0) = 0 then raise exception 'En az bir çocuk seç'; end if;
  if exists (select 1 from unnest(p_child_ids) x where not exists (
    select 1 from public.children c where c.id = x and c.family_id = fid)) then
    raise exception 'Çocuk bulunamadı';
  end if;
  t := public.code_throttled();
  if t is not null then return t; end if;
  inv := public.clinic_family_invite_find(p_code);
  if inv.code is null then return public.clinic_invite_rejected('not_found'); end if;
  select * into inv from public.clinic_invites where code = inv.code for update;
  why := public.clinic_invite_problem(inv, fid);
  if why is not null then return public.clinic_invite_rejected(why); end if;
  with ins as (
    insert into public.clinic_links (clinic_id, clinician_id, family_id, child_id, label, consent_by, consent_version)
    select inv.clinic_id, inv.clinician_id, fid, x, inv.label, auth.uid(), left(nullif(btrim(p_share_consent), ''), 40)
      from (select distinct unnest(p_child_ids) as x) u
     where not exists (select 1 from public.clinic_links l where l.clinic_id = inv.clinic_id and l.child_id = u.x and l.status = 'active')
    returning id, child_id)
  select coalesce(array_agg(id), '{}'), coalesce(array_agg(id) filter (where p_plan_child is null or child_id = p_plan_child), '{}')
    into ids, plan_links from ins;
  -- hepsi zaten bu uzmanla paylaşılıyorsa davet harcanmaz (taslak plan kaybolmasın)
  if coalesce(array_length(ids, 1), 0) = 0 then
    raise exception 'Seçtiğin çocuklar bu uzmanla zaten paylaşılıyor';
  end if;
  if p_plan_child is not null and cardinality(plan_links) = 0 then
    raise exception 'Planın hazırlandığı çocuk seçilmedi ya da bu uzmanla zaten paylaşılıyor; plan başka çocuğa uygulanmaz' using errcode = '22023', hint = 'plan_child';
  end if;
  foreach lid in array plan_links loop
    insert into public.clinic_goals (link_id, clinic_id, title, description, created_by, domain, measure, baseline, target, weeks,
                                     home_support, shared, status, position, template_key)
    select lid, clinic_id, title, description, created_by, domain, measure, baseline, target, weeks, home_support, shared, status, position, template_key
      from public.clinic_goals where invite_code = inv.code;
    insert into public.care_modules (link_id, clinic_id, title, aim, practice, checklist, position, status, template_key, created_by)
    select lid, clinic_id, title, aim, practice, checklist, position, status, template_key, created_by
      from public.care_modules where invite_code = inv.code;
    visible := visible + public.care_plan_snapshot(lid);   -- davet taslağı paylaşımla birlikte aileye gönderilir
  end loop;
  if p_share_history then
    foreach lid in array ids loop perform public.clinic_link_history_set(lid, true, p_consent_version); end loop;
  end if;
  delete from public.clinic_goals where invite_code = inv.code;
  delete from public.care_modules where invite_code = inv.code;
  update public.clinic_invites
     set used_at = now(), used_by = auth.uid(), claimed_at = coalesce(claimed_at, now()), claimed_family = coalesce(claimed_family, fid),
         child_name = null, child_age_group = null
   where code = inv.code;
  if visible > 0 then
    perform public.notify_parents(fid, 'care_plan_shared', 'Takip planın hazır',
      'Uzmanının hazırladığı hedefler ve aile programı Uzmanım bölümünde.', jsonb_build_object('link_ids', to_jsonb(plan_links)), null);
  end if;
  return json_build_object('link_ids', ids, 'clinic_id', inv.clinic_id);
end $$;

-- 3. Ödül verme: bağlantı koptuğu için yeniden denenen istek Güneş Taşı'nı iki kez düşürüyordu. p_request_id isteğe bağlıdır; bugünkü sürümler aynen çalışır.
drop function if exists public.give_reward(uuid, uuid, integer, integer);
create or replace function public.give_reward(p_child_id uuid, p_reward_id uuid, p_quantity integer DEFAULT 1, p_expected_cost integer DEFAULT NULL::integer, p_request_id uuid default null)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  fid uuid := public.my_family_id();
  rw public.rewards%rowtype;
  rid uuid := coalesce(p_request_id, gen_random_uuid());
  old public.reward_requests%rowtype;
  q integer := coalesce(p_quantity, 1);
  label text;
  bal integer;
begin
  if fid is null or public.child_family(p_child_id) is distinct from fid then
    raise exception 'Çocuk bulunamadı' using errcode = '42501';
  end if;
  perform 1 from public.children where id = p_child_id for update;
  if p_request_id is not null then   -- yanıtı kaybolan isteğin tekrarı: ikinci ödül yazılmaz, taş ikinci kez düşmez
    select * into old from public.reward_requests where id = p_request_id;
    if found then
      if old.family_id is distinct from fid or old.child_id is distinct from p_child_id or old.reward_id is distinct from p_reward_id
         or old.quantity is distinct from q or old.source is distinct from 'parent' then
        raise exception 'Ödül kimliği geçersiz' using errcode = '22023';
      end if;
      return json_build_object('request_id', old.id, 'balance', public.stone_balance(p_child_id));
    end if;
  end if;
  perform public.require_full_access(fid, 'ödül verme');
  select * into rw from public.rewards where id = p_reward_id and family_id = fid and active for share;
  if not found or (cardinality(rw.child_ids) > 0 and not p_child_id = any (rw.child_ids)) then raise exception 'Ödül bulunamadı'; end if;
  if q not between 1 and 20 or (rw.kind = 'item' and q <> 1) then raise exception 'Geçersiz adet'; end if;
  if p_expected_cost is not null and p_expected_cost <> rw.cost * q then
    raise exception 'Ödülün fiyatı değişti: % Güneş Taşı', rw.cost * q
      using hint = 'price_changed', detail = (rw.cost * q)::text;   -- detail: güncel toplam, yalnız sayı
  end if;
  label := public.reward_label(rw.title, rw.unit, rw.unit_amount * q);
  bal := public.stone_spend(p_child_id, fid, rw.cost * q, 'reward', rid::text, label);
  insert into public.reward_requests (id, family_id, child_id, reward_id, title, quantity, cost, unit, amount, source, status, decided_at, decided_by)
  values (rid, fid, p_child_id, rw.id, rw.title, q, rw.cost * q, rw.unit, rw.unit_amount * q, 'parent', 'approved', now(), auth.uid());
  perform public.notify_child(p_child_id, 'reward_given', 'Ödül kazandın: ' || label,
                              (rw.cost * q) || ' Güneş Taşı karşılığında', jsonb_build_object('request_id', rid));
  perform public.notify_parents(fid, 'reward_given', public.child_name(p_child_id) || ' ödül aldı', label,
                                jsonb_build_object('request_id', rid, 'child_id', p_child_id), p_child_id);
  return json_build_object('request_id', rid, 'balance', bal);
end $$;
revoke execute on function public.give_reward(uuid, uuid, integer, integer, uuid) from public, anon;
grant execute on function public.give_reward(uuid, uuid, integer, integer, uuid) to authenticated;

-- 4–5. Onay: onaylanmış adımın Güneş Taşı sonradan değişince fark deftere yazılır (eskiden ekranda 6 görünür, 2 verilmiş olurdu); o gün olmayan adım onaylanamaz.
create or replace function public.review_completion(p_task_id uuid, p_child_id uuid, p_date date, p_status text, p_note text DEFAULT NULL::text, p_motivation integer DEFAULT NULL::integer, p_stones integer DEFAULT NULL::integer, p_expected text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  fam uuid := public.my_family_id();
  cur text;
begin
  if fam is null or public.child_family(p_child_id) is distinct from fam or public.task_family(p_task_id) is distinct from fam then
    raise exception 'Yetki yok' using errcode = '42501';
  end if;
  if p_status not in ('approved', 'rejected', 'pending', 'retry') then
    raise exception 'Geçersiz durum';
  end if;
  if p_motivation is not null and p_motivation not between 1 and 5 then
    raise exception 'Zorluk 1 ile 5 arasında olmalı';
  end if;
  if p_stones is not null and p_stones not between 0 and 6 then
    raise exception 'Güneş Taşı 0 ile 6 arasında olmalı';
  end if;
  if p_status = 'retry' and (p_date < public.tr_today() - 1 or p_date > public.tr_today() + 1) then
    raise exception 'Yalnız bugünün adımı tekrar denenebilir' using hint = 'retry_past';
  end if;
  -- Ekranda görülen durum ('none': kayıt yok). Çocuk geri aldıysa ya da öteki ebeveyn karar verdiyse yazılmaz.
  -- Kilit: kayıt henüz yokken iki ebeveyn aynı anda karar verirse ikincisi birincinin sonucunu görür.
  perform pg_advisory_xact_lock(hashtext('completion:' || p_task_id || p_child_id || p_date));
  if p_expected is not null then
    select c.status into cur from public.completions c
     where c.task_id = p_task_id and c.child_id = p_child_id and c.date = p_date for update;
    if coalesce(cur, 'none') <> p_expected then
      raise exception 'Bu adım bu arada değişti' using hint = 'review_conflict';
    end if;
  end if;
  if not exists (select 1 from public.completions c where c.task_id = p_task_id and c.child_id = p_child_id and c.date = p_date)
     and not exists (select 1 from public.tasks t join public.task_assignments a on a.task_id = t.id and a.child_id = p_child_id
                      where t.id = p_task_id and public.task_occurs_on(t, p_date)) then
    raise exception 'Bu adım o gün yok' using hint = 'not_on_date';
  end if;
  insert into public.completions (family_id, task_id, child_id, date, status, parent_note, reviewed_at, reviewed_by, motivation, stones)
  values (fam, p_task_id, p_child_id, p_date, p_status, nullif(trim(p_note), ''), now(), auth.uid(), p_motivation,
          case when p_status = 'approved' then p_stones end)
  on conflict (task_id, child_id, date) do update
    set status = excluded.status, parent_note = excluded.parent_note, reviewed_at = now(), reviewed_by = auth.uid(),
        motivation = excluded.motivation, stones = case when excluded.status = 'approved' and completions.status = 'approved' then coalesce(excluded.stones, completions.stones) else excluded.stones end;
end $$;
create or replace function public.completions_sun_stone_trigger()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  n integer;
  diff text;
  amt integer;
  was_approved boolean := tg_op in ('UPDATE', 'DELETE') and old.status = 'approved';
  is_approved boolean := tg_op in ('INSERT', 'UPDATE') and new.status = 'approved';
  row_ public.completions%rowtype;
begin
  if tg_op = 'DELETE' then row_ := old; else row_ := new; end if;
  if is_approved and was_approved and new.stones is distinct from old.stones then   -- verilen taş düzeltildi: yalnız fark yazılır
    select a.difficulty into diff from public.task_assignments a where a.task_id = row_.task_id and a.child_id = row_.child_id;
    -- Ataması sonradan kaldırılmış adımda da ebeveynin yazdığı taş geçerli; zorluk yalnız taş yazılmamışsa gerekir
    if not found and new.stones is null then return null; end if;
    select coalesce(sum(l.amount), 0) into n from public.sun_stone_ledger l
      where l.child_id = row_.child_id and l.reason in ('task', 'task_undo') and split_part(l.ref, ':', 1) = row_.id::text;
    amt := coalesce(new.stones, public.stones_for_difficulty(diff)) - n;
    if amt <> 0 then
      insert into public.sun_stone_ledger (family_id, child_id, amount, reason, ref)
      values (row_.family_id, row_.child_id, amt, case when amt > 0 then 'task' else 'task_undo' end, row_.id::text || ':' || extract(epoch from clock_timestamp())::text)
      on conflict do nothing;
    end if;
    return null;
  end if;
  if is_approved = was_approved then
    return null;
  end if;
  if is_approved then
    select a.difficulty into diff from public.task_assignments a where a.task_id = row_.task_id and a.child_id = row_.child_id;
    if not found then
      return null;
    end if;
    amt := coalesce(row_.stones, public.stones_for_difficulty(diff));
    if amt <= 0 then
      return null;
    end if;
    insert into public.sun_stone_ledger (family_id, child_id, amount, reason, ref)
    values (row_.family_id, row_.child_id, amt, 'task',
            row_.id::text || ':' || extract(epoch from clock_timestamp())::text)
    on conflict do nothing;
  else
    select coalesce(sum(l.amount), 0) into n from public.sun_stone_ledger l
      where l.child_id = row_.child_id and l.reason in ('task', 'task_undo') and split_part(l.ref, ':', 1) = row_.id::text;
    if n <= 0 then
      return null;
    end if;
    insert into public.sun_stone_ledger (family_id, child_id, amount, reason, ref)
    values (row_.family_id, row_.child_id, -n, 'task_undo', row_.id::text || ':' || extract(epoch from clock_timestamp())::text)
    on conflict do nothing;
  end if;
  return null;
end $$;
drop trigger if exists completions_sun_stone on public.completions;
create trigger completions_sun_stone after insert or delete or update of status, stones on public.completions
  for each row execute function public.completions_sun_stone_trigger();

-- 6. Oyun kaydı: eski sürümün zamansız yazması, yeni sürümün eşitlediği daha ileri kaydı ezemez.
alter table public.game_saves add column if not exists synced boolean not null default false;
create or replace function public.game_save_put(p_data jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me public.children%rowtype;
begin
  select * into me from public.children where user_id = auth.uid();
  if not found then
    raise exception 'Bağlantı yok' using errcode = '42501';
  end if;
  if pg_column_size(p_data) > 262144 then
    raise exception 'Kayıt çok büyük';
  end if;
  insert into public.game_saves (child_id, family_id, data) values (me.id, me.family_id, p_data)
  on conflict (child_id) do update set data = excluded.data, updated_at = now() where not game_saves.synced;
end $$;
create or replace function public.game_save_sync(p_data jsonb, p_seen timestamptz default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me public.children%rowtype;
  g public.game_saves%rowtype;
  at timestamptz;
begin
  select * into me from public.children where user_id = auth.uid();
  if not found then raise exception 'Bağlantı yok' using errcode = '42501'; end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' then raise exception 'Kayıt geçersiz' using errcode = '22023'; end if;
  if pg_column_size(p_data) > 262144 then raise exception 'Kayıt çok büyük'; end if;
  insert into public.game_saves (child_id, family_id, data, updated_at, synced) values (me.id, me.family_id, p_data, clock_timestamp(), true)
  on conflict (child_id) do nothing returning updated_at into at;
  if at is null then
    select * into g from public.game_saves where child_id = me.id for update;
    if g.updated_at is distinct from p_seen then
      return jsonb_build_object('ok', false, 'updated_at', g.updated_at, 'data', g.data);
    end if;
    update public.game_saves set data = p_data, synced = true, updated_at = greatest(clock_timestamp(), g.updated_at + interval '1 microsecond')
     where child_id = me.id returning updated_at into at;
  end if;
  return jsonb_build_object('ok', true, 'updated_at', at);
end $$;

-- 7. Randevu değişikliği isteğini geri çekme: uzman o anda kabul ettiyse kabul ezilmez.
create or replace function public.family_session_change_withdraw(p_request uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare q public.clinic_session_requests;
begin
  select r.* into q from public.clinic_session_requests r
    join public.clinic_sessions x on x.id = r.session_id
    join public.clinic_links l on l.id = x.link_id and l.status = 'active' and l.family_id = public.my_family_id()
   where r.id = p_request for update of r;
  if q.id is null then raise exception 'request_not_found' using errcode = 'P0002'; end if;
  if q.status <> 'pending' or q.expires_at <= now() then raise exception 'request_not_pending' using errcode = '22023'; end if;
  update public.clinic_session_requests set status = 'withdrawn', closed_at = now() where id = p_request;
end $$;

-- 8. Ebeveyn adımında geri alma: rutinin günü sonradan değişse de verilen taş geri alınabilir.
create or replace function public.parent_task_done(p_task_id uuid, p_date date, p_done boolean default true)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  fam uuid := public.my_family_id();
  t public.tasks%rowtype;
  diff text;
  k text := p_task_id::text || '|' || p_date::text;
  n integer;
begin
  if uid is null or fam is null then
    raise exception 'Önce ebeveyn olarak giriş yapmalısın' using errcode = '42501';
  end if;
  select a.difficulty into diff from public.parent_assignments a where a.task_id = p_task_id and a.user_id = uid and a.family_id = fam;
  if not found and p_done then
    raise exception 'Bu adım sana atanmamış' using hint = 'not_assigned';
  end if;
  select * into t from public.tasks where id = p_task_id;
  if p_done and not public.task_occurs_on(t, p_date) then
    raise exception 'Adım o gün yok' using hint = 'not_on_date';
  end if;
  if p_date > public.tr_today() + 1 or p_date < public.tr_today() - 7 then
    raise exception 'Yalnız son bir haftanın adımı işaretlenebilir' using hint = 'date_range';
  end if;
  if p_done then
    insert into public.parent_completions (task_id, user_id, date, family_id) values (p_task_id, uid, p_date, fam)
    on conflict do nothing;
    if found then
      insert into public.parent_stone_ledger (family_id, user_id, amount, reason, ref)
      values (fam, uid, public.stones_for_difficulty(diff), 'task', k || ':' || extract(epoch from clock_timestamp())::text);
    end if;
  else
    delete from public.parent_completions where task_id = p_task_id and user_id = uid and date = p_date and family_id = fam;   -- önceki ailede yapılmış adım yeni ailenin taşından düşülmez
    if found then
      select coalesce(sum(amount), 0) into n from public.parent_stone_ledger
        where user_id = uid and family_id = fam and reason in ('task', 'task_undo') and split_part(ref, ':', 1) = k;
      if n > 0 then
        insert into public.parent_stone_ledger (family_id, user_id, amount, reason, ref)
        values (fam, uid, -n, 'task_undo', k || ':' || extract(epoch from clock_timestamp())::text);
      end if;
    end if;
  end if;
  return public.parent_stone_balance(uid);
end $$;

-- 9. "Bugün olmadı" ile aynı günün davranış kaydı birlikte duramaz: ikisi de aynı kilitle yazılır.
create or replace function public.family_behavior_none(p_link uuid, p_behavior uuid, p_day date default null, p_on boolean default true)
returns boolean language plpgsql security definer set search_path = '' as $$
declare l record; b record; v_day date := coalesce(p_day, public.tr_today());
begin
  select * into l from public.clinic_links where id = p_link and status = 'active' and family_id = public.my_family_id();
  if l.id is null then raise exception 'link_not_found'; end if;
  select t.id, t.title, t.started_at into b from public.clinic_target_behaviors t
   where t.id = p_behavior and t.link_id = l.id and not t.archived and t.parent_logging;
  if b.id is null then raise exception 'behavior_not_found'; end if;
  if v_day > public.tr_today() or v_day < public.tr_today() - 7 or v_day < (b.started_at at time zone 'Europe/Istanbul')::date then
    raise exception 'date_out_of_range';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('behavior_day:' || b.id::text || v_day::text, 0));
  if coalesce(p_on, true) then
    if exists (select 1 from public.behavior_incidents i
                where i.behavior_id = b.id and (i.occurred_at at time zone 'Europe/Istanbul')::date = v_day) then
      raise exception 'incident_exists';
    end if;
    insert into public.behavior_none_days (behavior_id, behavior_title, day, link_id, family_id, child_id, created_by)
    values (b.id, left(b.title, 80), v_day, l.id, l.family_id, l.child_id, auth.uid())
    on conflict (behavior_id, day) do nothing;
    return true;
  end if;
  delete from public.behavior_none_days where behavior_id = b.id and day = v_day;
  return false;
end $$;
create or replace function public.behavior_incidents_clear_none() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.behavior_id is not null then
    perform pg_advisory_xact_lock(hashtextextended('behavior_day:' || new.behavior_id::text || ((new.occurred_at at time zone 'Europe/Istanbul')::date)::text, 0));
    delete from public.behavior_none_days
     where behavior_id = new.behavior_id and day = (new.occurred_at at time zone 'Europe/Istanbul')::date;
  end if;
  return null;
end $$;

-- 10, 12. Gün sınırı İstanbul gününe göre; haftalık teklif sınırı aynı anda gelen iki istekte de tutar.
create or replace function public.child_record_boost(p_task_id uuid, p_date date, p_choice text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.my_child_id();
  fam uuid;
  t public.tasks%rowtype;
begin
  if me is null then
    raise exception 'Bağlantı yok' using errcode = '42501';
  end if;
  if p_choice not in ('accepted', 'skipped') then
    raise exception 'Geçersiz seçim';
  end if;
  select tk.* into t from public.tasks tk
    join public.task_assignments a on a.task_id = tk.id and a.child_id = me
    where tk.id = p_task_id;
  if not found or not public.task_occurs_on(t, p_date) then
    raise exception 'Macera bulunamadı';
  end if;
  if p_date > public.tr_today() + 1 or p_date < public.tr_today() - 1 then
    raise exception 'Bu günün macerası için teklif kaydedilemez';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('boost:' || me::text, 0));
  if (select count(*) from public.task_boosts b
       where b.child_id = me and b.offered_at > now() - interval '7 days'
         and not (b.task_id = p_task_id and b.date = p_date)) >= 3 then
    raise exception 'Çok fazla teklif' using errcode = 'P0001';
  end if;
  select family_id into fam from public.children where id = me;
  insert into public.task_boosts (child_id, task_id, date, family_id, choice)
  values (me, p_task_id, p_date, fam, p_choice)
  on conflict (child_id, task_id, date) do update set choice = excluded.choice;
end $$;
create or replace function public.child_set_status(p_task_id uuid, p_date date, p_status text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  me uuid := public.my_child_id();
  t public.tasks%rowtype;
  cur public.completions%rowtype;
  target text := p_status;
begin
  if me is null then
    raise exception 'Bağlantı yok' using errcode = '42501';
  end if;
  if p_status not in ('pending', 'declined', 'assigned') then
    raise exception 'Geçersiz durum';
  end if;
  -- for share: ebeveyn o anda "onay gereksin" ayarını değiştiriyorsa bitmesi beklenir, eski ayarla onaylanmaz
  select tk.* into t from public.tasks tk
    join public.task_assignments a on a.task_id = tk.id and a.child_id = me
    where tk.id = p_task_id for share of tk, a;
  if not found or not public.task_occurs_on(t, p_date) then
    raise exception 'Macera bulunamadı';
  end if;
  if p_date > public.tr_today() + 1 then
    raise exception 'Gelecek günün macerası işaretlenemez';
  end if;
  if p_date < public.tr_today() - 1 then
    raise exception 'Geçmiş günün macerası işaretlenemez';
  end if;

  -- review_completion ile aynı kilit: kayıt henüz yokken aynı anda gelen ebeveyn kararı ezilmez
  perform pg_advisory_xact_lock(hashtext('completion:' || p_task_id || me || p_date));
  select * into cur from public.completions where task_id = p_task_id and child_id = me and date = p_date for update;
  if found and cur.status in ('approved', 'rejected') then
    raise exception 'Ebeveyn karar verdi' using errcode = 'P0001';
  end if;

  if p_status = 'assigned' then
    delete from public.completions where task_id = p_task_id and child_id = me and date = p_date;
    return 'assigned';
  end if;
  if p_status = 'pending' and not t.requires_review then
    target := 'approved';
  end if;
  insert into public.completions (family_id, task_id, child_id, date, status)
  values (t.family_id, p_task_id, me, p_date, target)
  on conflict (task_id, child_id, date) do update set status = excluded.status, created_at = now();
  return target;
end $function$;;

-- 11. Eğitim bölümü: aynı bölümü iki ebeveyn aynı anda bitirirse ilk yanıt kalır.
create or replace function public.family_training_module_complete(p_module uuid, p_answers jsonb default null, p_correct int default null, p_total int default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare m record;
begin
  select * into m from public.parent_training_modules where id = p_module and not archived for update;
  if m.id is null or not public.training_family_actor(m.training_id) then raise exception 'training_not_found'; end if;
  if m.completed_at is not null then return m.id; end if;
  if p_answers is not null and (jsonb_typeof(p_answers) <> 'array' or exists (
       select 1 from jsonb_array_elements(p_answers) e where char_length(coalesce(e->>'text', '')) > 1000)) then
    raise exception 'answers_invalid';
  end if;
  if p_total is not null and (p_total < 0 or p_total > 50 or coalesce(p_correct, 0) < 0 or coalesce(p_correct, 0) > p_total) then
    raise exception 'score_invalid';
  end if;
  perform set_config('ortak.training_family_write', 'on', true);
  update public.parent_training_modules set completed_at = now(), completed_by = auth.uid(), answers = p_answers,
    correct = case when p_total is null then null else coalesce(p_correct, 0) end, total = p_total
  where id = m.id;
  perform set_config('ortak.training_family_write', 'off', true);
  return m.id;
end $$;

-- 13. Yeniden denenen kayıt: bağlantı koptuğunda aynı davranış kaydı ya da uygulama kaydı ikinci kez gelirse rapora iki kez girmez.
create or replace function public.family_incident_report(p_link uuid, p_behavior uuid default null, p_occurred_at timestamptz default null,
  p_count int default null, p_duration_min int default null, p_antecedent text default '', p_consequence text default '',
  p_strategy text default '', p_response int default null, p_other_behavior text default '',
  p_antecedent_choice text default null, p_consequence_choice text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  l record; v_bid uuid; v_types text[]; v_aopts jsonb; v_copts jsonb; v_at timestamptz := coalesce(p_occurred_at, now()); v_id uuid;
  v_name text; v_freq boolean; v_abc boolean; v_dur boolean; v_ach text; v_cch text;
  v_atext text := btrim(coalesce(p_antecedent, '')); v_ctext text := btrim(coalesce(p_consequence, ''));
begin
  select * into l from public.clinic_links where id = p_link and status = 'active' and family_id = public.my_family_id();
  if l.id is null then raise exception 'link_not_found'; end if;
  if v_at > now() + interval '5 minutes' or v_at < now() - interval '30 days' then raise exception 'date_out_of_range'; end if;
  if p_response is not null and (p_response < 1 or p_response > 5) then raise exception 'response_invalid'; end if;
  if p_behavior is not null then
    select b.id, b.log_types, b.antecedent_options, b.consequence_options into v_bid, v_types, v_aopts, v_copts
      from public.clinic_target_behaviors b
     where b.id = p_behavior and b.link_id = l.id and not b.archived and b.parent_logging;
    if v_bid is null then raise exception 'behavior_not_found'; end if;
    v_ach := public.behavior_choice_of(p_antecedent_choice, v_aopts, 'antecedent_choice_invalid');
    v_cch := public.behavior_choice_of(p_consequence_choice, v_copts, 'consequence_choice_invalid');
    v_freq := 'frequency' = any (v_types);
    v_abc := 'abc' = any (v_types);
    v_dur := 'duration' = any (v_types);
    if v_freq and (p_count is null or p_count < 1) then raise exception 'count_required'; end if;
    if v_abc and ((coalesce(v_ach, 'Diğer') = 'Diğer' and v_atext = '') or (coalesce(v_cch, 'Diğer') = 'Diğer' and v_ctext = '')) then
      raise exception 'abc_required';
    end if;
    if v_dur and p_duration_min is null then raise exception 'duration_required'; end if;
  else
    if nullif(btrim(coalesce(p_antecedent_choice, '')), '') is not null then raise exception 'antecedent_choice_invalid'; end if;
    if nullif(btrim(coalesce(p_consequence_choice, '')), '') is not null then raise exception 'consequence_choice_invalid'; end if;
    if char_length(btrim(coalesce(p_other_behavior, ''))) = 0 then raise exception 'behavior_required'; end if;
  end if;
  select coalesce(nullif(trim(p.name), ''), p.nickname) into v_name from public.profiles p where p.id = auth.uid();
  perform pg_advisory_xact_lock(hashtextextended('retry:' || auth.uid()::text, 0));   -- yanıtı kaybolan kayıt yeniden gönderilirse ikinci satır açılmaz
  select x.id into v_id from public.behavior_incidents x where x.created_at > now() - interval '10 minutes'
     and x.link_id is not distinct from l.id
     and x.behavior_id is not distinct from v_bid
     and x.other_behavior is not distinct from (case when v_bid is null then left(btrim(p_other_behavior), 120) else '' end)
     and x.occurred_at is not distinct from v_at
     and x.count is not distinct from (case when v_bid is null or v_freq then p_count end)
     and x.duration_min is not distinct from (case when v_bid is null or v_dur then p_duration_min end)
     and x.antecedent is not distinct from (case when v_bid is null or v_abc or v_ach is not null then left(v_atext, 500) else '' end)
     and x.consequence is not distinct from (case when v_bid is null or v_abc or v_cch is not null then left(v_ctext, 500) else '' end)
     and x.antecedent_choice is not distinct from v_ach
     and x.consequence_choice is not distinct from v_cch
     and x.strategy is not distinct from left(btrim(coalesce(p_strategy, '')), 200)
     and x.response is not distinct from p_response
     and x.reporter_id is not distinct from auth.uid()
   order by x.created_at limit 1;
  if v_id is not null then return v_id; end if;
  insert into public.behavior_incidents (link_id, family_id, child_id, behavior_id, log_type, log_types, other_behavior, occurred_at,
                                         count, duration_min, antecedent, consequence, antecedent_choice, consequence_choice,
                                         strategy, response, reporter_id, reporter_name)
  values (l.id, l.family_id, l.child_id, v_bid, v_types[1], v_types,
          case when v_bid is null then left(btrim(p_other_behavior), 120) else '' end, v_at,
          case when v_bid is null or v_freq then p_count end,
          case when v_bid is null or v_dur then p_duration_min end,
          case when v_bid is null or v_abc or v_ach is not null then left(v_atext, 500) else '' end,
          case when v_bid is null or v_abc or v_cch is not null then left(v_ctext, 500) else '' end,
          v_ach, v_cch,
          left(btrim(coalesce(p_strategy, '')), 200), p_response, auth.uid(), left(coalesce(v_name, ''), 80))
  returning id into v_id;
  return v_id;
end $$;
create or replace function public.family_training_log(p_task uuid, p_day date default null, p_count int default null,
  p_successes int default null, p_attempts int default null, p_minutes int default null, p_reflection text default '')
returns uuid language plpgsql security definer set search_path = '' as $$
declare k record; v_day date := coalesce(p_day, (now() at time zone 'Europe/Istanbul')::date); v_id uuid;
begin
  select * into k from public.parent_training_tasks where id = p_task and not archived;
  if k.id is null or not public.training_family_actor(k.training_id) then raise exception 'training_not_found'; end if;
  if v_day > (now() at time zone 'Europe/Istanbul')::date or v_day < (now() at time zone 'Europe/Istanbul')::date - 14 then
    raise exception 'day_out_of_range';
  end if;
  if k.measure = 'frequency' and p_count is null then raise exception 'count_required'; end if;
  if k.measure = 'accuracy' and (p_successes is null or p_attempts is null) then raise exception 'attempts_required'; end if;
  if k.measure = 'duration' and p_minutes is null then raise exception 'minutes_required'; end if;
  perform pg_advisory_xact_lock(hashtextextended('retry:' || auth.uid()::text, 0));   -- yanıtı kaybolan kayıt yeniden gönderilirse ikinci satır açılmaz
  select x.id into v_id from public.parent_training_logs x
   where x.task_id = k.id and x.created_by = auth.uid() and x.day = v_day and x.created_at > now() - interval '2 minutes'
     and x.count is not distinct from case when k.measure = 'frequency' then p_count end
     and x.successes is not distinct from case when k.measure = 'accuracy' then p_successes end
     and x.attempts is not distinct from case when k.measure = 'accuracy' then p_attempts end
     and x.minutes is not distinct from case when k.measure = 'duration' then p_minutes end
     and x.reflection = left(coalesce(p_reflection, ''), 255) limit 1;
  if v_id is not null then return v_id; end if;
  insert into public.parent_training_logs (task_id, training_id, family_id, day, count, successes, attempts, minutes, reflection, created_by)
  values (k.id, k.training_id, public.my_family_id(), v_day,
          case when k.measure = 'frequency' then p_count end,
          case when k.measure = 'accuracy' then p_successes end,
          case when k.measure = 'accuracy' then p_attempts end,
          case when k.measure = 'duration' then p_minutes end,
          left(coalesce(p_reflection, ''), 255), auth.uid())
  returning id into v_id;
  return v_id;
end $$;

-- 14. Ücretsiz plandaki etkin adım sınırı İstanbul gününe göre: gece 00.00 ile 03.00 arasında dünün tek günlük adımı sayılmaz.
create or replace function public.tasks_free_limit() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  cfg jsonb := public.billing_config();
begin
  if not ((new.end_date is null or new.end_date >= public.tr_today()) and (new.recurring or new.start_date >= public.tr_today())) then
    return new;
  end if;
  if tg_op = 'UPDATE' and new.family_id = old.family_id and (old.end_date is null or old.end_date >= public.tr_today())
     and (old.recurring or old.start_date >= public.tr_today()) then
    return new;
  end if;
  if public.family_full_access(new.family_id) then return new; end if;
  perform pg_advisory_xact_lock(hashtextextended('tasks_free:' || new.family_id::text, 0));
  if (select count(*) from public.tasks t where t.family_id = new.family_id and t.id <> new.id
        and (t.end_date is null or t.end_date >= public.tr_today())
        and (t.recurring or t.start_date >= public.tr_today())) >= (cfg ->> 'free_max_tasks')::int then
    raise exception 'Ücretsiz planda en çok % etkin adım olabilir', cfg ->> 'free_max_tasks'
      using errcode = 'P0001', hint = 'premium_required';
  end if;
  return new;
end $$;

-- 15. Uzmanın randevuyu değiştirmesi ya da silmesi: satır kilitli okunur; aynı anda gelen ikinci değişiklik eski bilgiyle yazmaz.
create or replace function public.clinic_session_update(p_id uuid, p jsonb, p_scope text default 'one')
returns json language plpgsql security definer set search_path = '' as $$
declare
  s public.clinic_sessions;
  v_delta interval := interval '0';
  v_room uuid; v_clin uuid; v_pkg uuid; v_vis boolean; v_min int;
  v_fee numeric := public.session_fee_of(p);
  v_n int := 0; v_conf jsonb := '[]'; r record;
begin
  select * into s from public.clinic_sessions where id = p_id for update;
  if s.id is null or not public.clinic_session_visible(p_id) then raise exception 'session_not_found' using errcode = 'P0002'; end if;
  v_room := case when p ? 'room_id' then nullif(p ->> 'room_id', '')::uuid else s.room_id end;
  v_clin := case when p ? 'clinician_id' then coalesce(nullif(p ->> 'clinician_id', '')::uuid, s.clinician_id) else s.clinician_id end;
  v_pkg := case when p ? 'package_id' then nullif(p ->> 'package_id', '')::uuid else s.package_id end;
  v_vis := case when p ? 'visible_to_family' then coalesce((p ->> 'visible_to_family')::boolean, false) and s.link_id is not null
                else s.visible_to_family end;
  v_min := coalesce((p ->> 'duration_min')::int, s.duration_min);
  perform public.session_check_refs(s.link_id, case when v_clin is distinct from s.clinician_id then v_clin end, v_room, v_pkg);
  if p ? 'starts_at' then v_delta := (p ->> 'starts_at')::timestamptz - s.starts_at; end if;
  if v_delta <> interval '0' and s.starts_at + v_delta < now() - interval '5 minutes' then
    raise exception 'session_in_past' using errcode = '22023';
  end if;
  for r in select x.* from public.clinic_sessions x
            where x.id = p_id or (p_scope = 'following' and s.series_id is not null and x.series_id = s.series_id
                                  and x.starts_at > s.starts_at and x.status = 'planned')
            order by x.starts_at for update loop
    update public.clinic_sessions set
      starts_at = r.starts_at + v_delta, duration_min = v_min,
      kind = coalesce(p ->> 'kind', r.kind), mode = coalesce(p ->> 'mode', r.mode), room_id = v_room, clinician_id = v_clin,
      title = case when p ? 'title' then nullif(btrim(p ->> 'title'), '') else r.title end,
      visible_to_family = v_vis, package_id = v_pkg,
      fee = case when p ? 'fee' then v_fee else r.fee end,
      family_response = case when v_delta <> interval '0' then null else r.family_response end,
      family_note = case when v_delta <> interval '0' then null else r.family_note end,
      updated_at = now()
    where id = r.id;
    v_conf := v_conf || public.session_conflicts(r.clinic_id, v_clin, v_room, r.starts_at + v_delta, v_min, r.id);
    v_n := v_n + 1;
  end loop;
  if v_vis and (v_delta <> interval '0' or (v_vis and not s.visible_to_family)) and s.status = 'planned' then
    perform public.session_notify_family(p_id, case when s.visible_to_family then 'session_changed' else 'session_scheduled' end,
      case when s.visible_to_family then 'Randevu değişti' else 'Yeni randevu' end,
      public.session_when(s.starts_at + v_delta) || case when v_n > 1 then ' (ve sonraki ' || (v_n - 1) || ' seans)' else '' end);
  end if;
  return json_build_object('updated', v_n, 'conflicts', v_conf);
end $$;
create or replace function public.clinic_session_delete(p_id uuid, p_scope text default 'one')
returns int language plpgsql security definer set search_path = '' as $$
declare s public.clinic_sessions; v_n int;
begin
  select * into s from public.clinic_sessions where id = p_id for update;
  if s.id is null or not public.clinic_session_visible(p_id) then raise exception 'session_not_found' using errcode = 'P0002'; end if;
  if s.status not in ('planned', 'offered') and exists (select 1 from public.clinic_session_records r where r.session_id = p_id) then
    raise exception 'session_has_record' using errcode = '23503';
  end if;
  if s.visible_to_family and s.status in ('planned', 'offered') and s.starts_at > now() then
    perform public.session_notify_family(p_id, 'session_cancelled', 'Randevu iptal edildi',
      public.session_when(s.starts_at) || case when p_scope = 'following' and s.series_id is not null then ' ve sonraki seanslar' else '' end);
  end if;
  delete from public.clinic_sessions x
   where (x.id = p_id or (p_scope = 'following' and s.series_id is not null and x.series_id = s.series_id
                          and x.starts_at > s.starts_at and x.status = 'planned'))
     and (x.status in ('planned', 'offered') or not exists (select 1 from public.clinic_session_records r where r.session_id = x.id));
  get diagnostics v_n = row_count;
  return v_n;
end $$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
