-- Eski ekranın yeni kaydı ezmesini önleme (denetim, 22 Aralık 2026). İki cihazdan ya da iki kişiden aynı anda yapılan işlemde
-- sonuncusu öncekini sessizce siliyordu. Yeni alanlar İSTEĞE BAĞLIDIR: göndermeyen eski uygulama bugünkü gibi çalışır.
--   review_completion(… p_expected)     ekranda görülen durum; değiştiyse hint 'review_conflict'
--   give_reward(… p_expected_cost)      onaylanan toplam taş; fiyat değiştiyse hint 'price_changed', detail güncel toplam
--   game_save_read / game_save_sync     oyun yedeği: hangi kaydın yeni olduğuna cihaz saati değil sunucu karar verir
--   mark_messages_read(… p_until)       yalnız ekranda gösterilen en yeni iletiye kadar okundu
--   clinic_session_record_patch         yalnız gönderilen alanları yazar, göndermediğini korur
--   family_tasks_save                   görev + çocuk + ebeveyn atamaları tek işlemde (RLS çağıranın yetkisiyle)
--   parent_stone_balance()              oturumdaki ebeveynin taş bakiyesi (bütün defter)
--   yönetim: son sahibin korunması, kod silmede ürün ayrımı, uzmanın başvuruları, destek ve KVKK notları
-- Sözleşme: sozlesme/veritabani.md "Eşzamanlı değişiklik". Tekrar çalıştırılabilir.

-- ---------------------------------------------------------------- 1. inceleme kararı
drop function if exists public.review_completion(uuid, uuid, date, text, text, integer, integer);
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
  if p_status = 'retry' and (p_date < current_date - 1 or p_date > current_date + 1) then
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
  insert into public.completions (family_id, task_id, child_id, date, status, parent_note, reviewed_at, reviewed_by, motivation, stones)
  values (fam, p_task_id, p_child_id, p_date, p_status, nullif(trim(p_note), ''), now(), auth.uid(), p_motivation,
          case when p_status = 'approved' then p_stones end)
  on conflict (task_id, child_id, date) do update
    set status = excluded.status, parent_note = excluded.parent_note, reviewed_at = now(), reviewed_by = auth.uid(),
        motivation = excluded.motivation, stones = excluded.stones;
end $$;
revoke execute on function public.review_completion(uuid, uuid, date, text, text, integer, integer, text) from public, anon;
grant execute on function public.review_completion(uuid, uuid, date, text, text, integer, integer, text) to authenticated;

-- Çocuğun işaretlemesi: yalnız kilit eklendi, kurallar aynı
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
  if p_date > current_date + 1 then
    raise exception 'Gelecek günün macerası işaretlenemez';
  end if;
  if p_date < current_date - 1 then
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
revoke execute on function public.child_set_status(uuid, date, text) from public, anon;
grant execute on function public.child_set_status(uuid, date, text) to authenticated;

-- ---------------------------------------------------------------- 2. ödül verme
drop function if exists public.give_reward(uuid, uuid, integer);
create or replace function public.give_reward(p_child_id uuid, p_reward_id uuid, p_quantity integer DEFAULT 1, p_expected_cost integer DEFAULT NULL::integer)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  fid uuid := public.my_family_id();
  rw public.rewards%rowtype;
  rid uuid := gen_random_uuid();
  q integer := coalesce(p_quantity, 1);
  label text;
  bal integer;
begin
  if fid is null or public.child_family(p_child_id) is distinct from fid then
    raise exception 'Çocuk bulunamadı' using errcode = '42501';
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
revoke execute on function public.give_reward(uuid, uuid, integer, integer) from public, anon;
grant execute on function public.give_reward(uuid, uuid, integer, integer) to authenticated;

-- ---------------------------------------------------------------- 3. iletiler: yalnız gösterilenler okundu
drop function if exists public.mark_messages_read(uuid);
create or replace function public.mark_messages_read(p_child_id uuid DEFAULT NULL::uuid, p_until timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  me uuid := public.my_child_id();
  fid uuid := public.my_family_id();
  n integer;
begin
  if fid is not null then
    if p_child_id is null or public.child_family(p_child_id) is distinct from fid then
      raise exception 'Çocuk bulunamadı' using errcode = '42501';
    end if;
    update public.messages set read_at = now()
     where child_id = p_child_id and sender = 'child' and read_at is null
       and (p_until is null or created_at <= p_until);
  elsif me is not null then
    update public.messages set read_at = now()
     where child_id = me and sender = 'parent' and read_at is null
       and (p_until is null or created_at <= p_until);
  else
    raise exception 'Giriş gerekli' using errcode = '42501';
  end if;
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.mark_messages_read(uuid, timestamptz) from public, anon;
grant execute on function public.mark_messages_read(uuid, timestamptz) to authenticated;

-- ---------------------------------------------------------------- 4. seans kaydı: gönderilmeyen alan korunur
-- Yeni ad bilerek: clinic_session_record_save gönderilmeyen alanı boşaltır; uygulama iki davranışı adından ayırır.
create or replace function public.clinic_session_record_patch(p_session uuid, p jsonb) returns timestamptz
language plpgsql security definer set search_path = '' as $$
declare
  s public.clinic_sessions;
  at timestamptz;
begin
  if p is null or jsonb_typeof(p) <> 'object' or p = '{}'::jsonb
     or exists (select 1 from jsonb_object_keys(p) k where k not in ('attendees', 'observation', 'worked', 'next_step', 'agenda', 'homework')) then
    raise exception 'record_fields' using errcode = '22023';
  end if;
  if (p ? 'attendees' and jsonb_typeof(p -> 'attendees') <> 'array') or (p ? 'agenda' and jsonb_typeof(p -> 'agenda') <> 'array')
     or (p ? 'homework' and jsonb_typeof(p -> 'homework') <> 'array') then
    raise exception 'record_fields' using errcode = '22023';
  end if;
  select * into s from public.clinic_sessions where id = p_session;
  if s.id is null or not public.clinic_session_visible(p_session) or (s.link_id is not null and not public.clinic_link_mine(s.link_id)) then
    raise exception 'session_not_found' using errcode = 'P0002';
  end if;
  insert into public.clinic_session_records as t (session_id, clinic_id, attendees, observation, worked, next_step, agenda, homework, author_id, updated_at)
  values (p_session, s.clinic_id,
          coalesce((select array_agg(left(x, 40)) from jsonb_array_elements_text(p -> 'attendees') x), '{}'),
          nullif(btrim(p ->> 'observation'), ''), nullif(btrim(p ->> 'worked'), ''), nullif(btrim(p ->> 'next_step'), ''),
          coalesce(p -> 'agenda', '[]'), coalesce(p -> 'homework', '[]'), auth.uid(), now())
  on conflict (session_id) do update set
          attendees = case when p ? 'attendees' then excluded.attendees else t.attendees end,
          observation = case when p ? 'observation' then excluded.observation else t.observation end,
          worked = case when p ? 'worked' then excluded.worked else t.worked end,
          next_step = case when p ? 'next_step' then excluded.next_step else t.next_step end,
          agenda = case when p ? 'agenda' then excluded.agenda else t.agenda end,
          homework = case when p ? 'homework' then excluded.homework else t.homework end,
          author_id = excluded.author_id, updated_at = now()
  returning t.updated_at into at;
  return at;
end $$;
revoke execute on function public.clinic_session_record_patch(uuid, jsonb) from public, anon;
grant execute on function public.clinic_session_record_patch(uuid, jsonb) to authenticated;

-- ---------------------------------------------------------------- 5. görev + atamalar tek işlemde
-- p_items: [{ id, task: {title, start_date, …}, children: [{child_id, difficulty, coins}] | yok, parents: [{user_id, difficulty}] | yok }]
-- Görev yoksa oluşur, varsa yalnız gönderilen alanları değişir. children / parents gönderilirse liste o olur (listede olmayan atama
-- kalkar), gönderilmezse atamalara dokunulmaz. Herhangi bir hata hepsini geri alır. SECURITY INVOKER: satır düzeyi güvenlik,
-- tetikleyiciler ve ücretsiz plan sınırları doğrudan yazımdaki gibi çalışır.
create or replace function public.family_tasks_save(p_items jsonb) returns integer
language plpgsql security invoker set search_path = '' as $$
declare
  fam uuid := public.my_family_id();
  keys constant text[] := array['title', 'emoji', 'skill', 'description', 'start_date', 'end_date', 'recurring', 'repeat_kind', 'repeat_days',
                                'sort_order', 'reminder', 'day_part', 'requires_review', 'routine_id', 'routine_title', 'routine_icon', 'routine_position'];
  it jsonb;
  patch jsonb;
  t public.tasks%rowtype;
  tid uuid;
  n integer := 0;
begin
  if fam is null then raise exception 'Önce giriş yapmalısın' using errcode = '42501'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) not between 1 and 50 then
    raise exception 'Görev listesi geçersiz' using errcode = '22023';
  end if;
  -- var olan görevler baştan ve hep aynı sırada kilitlenir: iki toplu kayıt ya da tek görev düzenlemesi birbirini kilitlemez
  perform 1 from public.tasks where family_id = fam and id in (select (x ->> 'id')::uuid from jsonb_array_elements(p_items) x)
    order by id for update;
  for it in select * from jsonb_array_elements(p_items) loop
    tid := (it ->> 'id')::uuid;
    if tid is null then raise exception 'Görev kimliği yok' using errcode = '22023'; end if;
    select coalesce(jsonb_object_agg(e.key, e.value), '{}') into patch
      from jsonb_each(coalesce(it -> 'task', '{}')) e where e.key = any (keys);

    select * into t from public.tasks where id = tid and family_id = fam for update;
    if found then
      if patch <> '{}' then
        t := jsonb_populate_record(t, patch);
        update public.tasks set title = t.title, emoji = t.emoji, skill = t.skill, description = t.description, start_date = t.start_date,
               end_date = t.end_date, recurring = t.recurring, repeat_kind = t.repeat_kind, repeat_days = t.repeat_days,
               sort_order = t.sort_order, reminder = t.reminder, day_part = t.day_part, requires_review = t.requires_review,
               routine_id = t.routine_id, routine_title = t.routine_title, routine_icon = t.routine_icon, routine_position = t.routine_position
         where id = tid;
      end if;
    else
      t := jsonb_populate_record(null::public.tasks, jsonb_build_object('emoji', '⭐', 'skill', '', 'description', '', 'recurring', false,
             'repeat_kind', 'daily', 'repeat_days', '[]'::jsonb, 'requires_review', true,
             'sort_order', extract(epoch from clock_timestamp())) || patch);
      insert into public.tasks (id, family_id, created_by, title, emoji, skill, description, start_date, end_date, recurring, repeat_kind, repeat_days,
                                sort_order, reminder, day_part, requires_review, routine_id, routine_title, routine_icon, routine_position)
      values (tid, fam, auth.uid(), t.title, t.emoji, t.skill, t.description, t.start_date, t.end_date, t.recurring, t.repeat_kind, t.repeat_days,
              t.sort_order, t.reminder, t.day_part, t.requires_review, t.routine_id, t.routine_title, t.routine_icon, t.routine_position);
    end if;

    if jsonb_typeof(it -> 'children') = 'array' then
      delete from public.task_assignments a where a.task_id = tid and not exists (
        select 1 from jsonb_array_elements(it -> 'children') x where (x ->> 'child_id')::uuid = a.child_id);
      insert into public.task_assignments as a (task_id, child_id, family_id, difficulty, coins)
      select tid, (x ->> 'child_id')::uuid, fam, x ->> 'difficulty', coalesce((x ->> 'coins')::int, 0) from jsonb_array_elements(it -> 'children') x
      on conflict (task_id, child_id) do update set difficulty = excluded.difficulty, coins = excluded.coins
        where a.difficulty is distinct from excluded.difficulty or a.coins is distinct from excluded.coins;
    end if;
    if jsonb_typeof(it -> 'parents') = 'array' then
      delete from public.parent_assignments a where a.task_id = tid and not exists (
        select 1 from jsonb_array_elements(it -> 'parents') x where (x ->> 'user_id')::uuid = a.user_id);
      insert into public.parent_assignments as a (task_id, user_id, family_id, difficulty)
      select tid, (x ->> 'user_id')::uuid, fam, coalesce(x ->> 'difficulty', 'easy') from jsonb_array_elements(it -> 'parents') x
      on conflict (task_id, user_id) do update set difficulty = excluded.difficulty where a.difficulty is distinct from excluded.difficulty;
    end if;
    n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function public.family_tasks_save(jsonb) from public, anon;
grant execute on function public.family_tasks_save(jsonb) to authenticated;

create or replace function public.parent_stone_balance() returns integer
language sql stable security definer set search_path = '' as $$
  select case when auth.uid() is not null and public.my_family_id() is not null then public.parent_stone_balance(auth.uid()) end
$$;
revoke execute on function public.parent_stone_balance() from public, anon;
grant execute on function public.parent_stone_balance() to authenticated;

-- ---------------------------------------------------------------- 6. yönetim paneli
-- Son sahip: iki sahip birbirini aynı anda kaldırabiliyordu. Tablo kilitlenir, yetki kilitten sonra yeniden denetlenir.
create or replace function public.admin_set_admin(p_email text, p_role text, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  me uuid := public.admin_require(array['owner']);
  target uuid;
  old text;
begin
  lock table public.admin_users in share row exclusive mode;
  perform public.admin_require(array['owner']);
  select id into target from auth.users where lower(email) = lower(trim(p_email)) and not is_anonymous;
  if target is null then raise exception 'Bu e-postayla hesap yok'; end if;
  old := public.admin_role_of(target);
  if old = 'owner' and coalesce(p_role, '') <> 'owner'
     and (select count(*) from public.admin_users where role = 'owner') <= 1 then
    raise exception 'Son owner kaldırılamaz';
  end if;
  if p_role is null then
    delete from public.admin_users where user_id = target;
  else
    if p_role not in ('owner', 'finance', 'support', 'viewer') then raise exception 'Geçersiz rol'; end if;
    insert into public.admin_users (user_id, role, created_by) values (target, p_role, me)
    on conflict (user_id) do update set role = excluded.role;
  end if;
  perform public.admin_log(me, 'admin.set', 'admin', target::text, p_reason,
                           jsonb_build_object('role', old), jsonb_build_object('role', p_role));
end $$;
revoke execute on function public.admin_set_admin(text, text, text) from public, anon;
grant execute on function public.admin_set_admin(text, text, text) to authenticated;

-- Kod partisi silme: aynı adlı aylık ve yıllık partiler ayrı satırdır; p_billing verilirse yalnız o ürün
drop function if exists public.admin_offer_codes_remove(text, text);
create or replace function public.admin_offer_codes_remove(p_batch text, p_reason text, p_billing text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare me uuid := public.admin_require(array['finance']); n int; b text := nullif(trim(coalesce(p_batch, '')), '');
begin
  if p_billing is not null and p_billing not in ('monthly', 'yearly') then raise exception 'Geçersiz ürün'; end if;
  delete from public.offer_code_pool where assigned_at is null and (case when b is null then expires_at <= now() else batch = b end)
     and (p_billing is null or billing = p_billing);
  get diagnostics n = row_count;
  perform public.admin_log(me, 'referral.codes_remove', 'system', 'offer_codes:' || coalesce(b, 'expired'), p_reason, null,
                           jsonb_strip_nulls(jsonb_build_object('removed', n, 'billing', p_billing)));
  return n;
end $$;
revoke execute on function public.admin_offer_codes_remove(text, text, text) from public, anon;
grant execute on function public.admin_offer_codes_remove(text, text, text) to authenticated;

-- Tek uzmanın başvuruları (kullanıcı kartı): ilk 200 başvurunun dışında kalan eski onay da bulunur
drop function if exists public.admin_verifications(text, integer);
create or replace function public.admin_verifications(p_status text DEFAULT 'pending'::text, p_limit integer DEFAULT 50, p_clinician uuid DEFAULT NULL::uuid)
 RETURNS TABLE(id uuid, clinician_id uuid, clinician text, title text, email text, clinic text, profession text, profession_label text, bacb_number text, status text, reason text, note text, auto jsonb, barcode text, has_file boolean, submitted_at timestamp with time zone, checked_at timestamp with time zone, decided_at timestamp with time zone, created_at timestamp with time zone, previous integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $$
begin
  perform public.admin_require(array['support']);
  return query
  select v.id, m.id, m.name, m.title, u.email::text, c.name, v.profession, public.clinician_profession_label(v.profession),
         v.bacb_number, v.status, v.reason, v.note, v.auto, v.barcode, v.file_path is not null,
         v.submitted_at, v.checked_at, v.decided_at, v.created_at,
         (select count(*)::int from public.clinician_verifications o where o.clinician_id = v.clinician_id and o.id <> v.id
           and o.status in ('rejected', 'auto_rejected'))
    from public.clinician_verifications v
    join public.clinicians m on m.id = v.clinician_id
    join public.clinics c on c.id = m.clinic_id
    left join auth.users u on u.id = m.id
   where (p_clinician is null or v.clinician_id = p_clinician) and (p_status is null or v.status = p_status) and (v.status <> 'pending' or v.submitted_at is not null)
   order by case when v.status = 'pending' then v.submitted_at end asc nulls last, v.created_at desc
   limit greatest(1, least(coalesce(p_limit, 50), 200));
end $$;
revoke execute on function public.admin_verifications(text, integer, uuid) from public, anon;
grant execute on function public.admin_verifications(text, integer, uuid) to authenticated;

-- Destek talebi: pencere açıkken yeni ileti geldiyse (updated_at değişir) eski durum üzerine yazılmaz
drop function if exists public.admin_support_update(uuid, text, text, text, text);
create or replace function public.admin_support_update(p_id uuid, p_status text, p_note text, p_reason text, p_topic text DEFAULT NULL::text, p_expected_updated_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  me uuid := public.admin_require(array['support']);
  old record;
  st text;
  tp text;
begin
  if p_status is not null and p_status not in ('new', 'in_progress', 'answered', 'closed', 'spam') then raise exception 'Geçersiz durum'; end if;
  if p_topic is not null and p_topic not in ('account', 'subscription', 'bug', 'privacy', 'clinic', 'other') then
    raise exception 'Geçersiz konu';
  end if;
  if char_length(coalesce(p_note, '')) > 2000 then raise exception 'Not en çok 2000 karakter'; end if;
  select * into old from public.support_requests where id = p_id for update;
  if not found then raise exception 'Talep bulunamadı'; end if;
  if p_expected_updated_at is not null and old.updated_at is distinct from p_expected_updated_at then
    raise exception 'Talep bu arada değişti (yeni ileti ya da başka bir ekip üyesi). Sayfayı yenileyip yeniden dene.' using hint = 'support_conflict';
  end if;
  st := coalesce(p_status, old.status);
  tp := coalesce(p_topic, old.topic);
  update public.support_requests
     set status = st, topic = tp, note = nullif(trim(coalesce(p_note, '')), ''), handled_by = me, updated_at = now(),
         answered_at = case when st = 'answered' then coalesce(answered_at, now()) else answered_at end
   where id = p_id;
  perform public.admin_log(me, 'support.update', 'system', 'support:' || old.ref, p_reason,
                           jsonb_build_object('status', old.status, 'topic', old.topic), jsonb_build_object('status', st, 'topic', tp));
end $$;
revoke execute on function public.admin_support_update(uuid, text, text, text, text, timestamptz) from public, anon;
grant execute on function public.admin_support_update(uuid, text, text, text, text, timestamptz) to authenticated;

-- KVKK başvurusu: not gönderilmezse (null) önceki iç not korunur; boş metin göndermek notu bilerek siler
create or replace function public.admin_kvkk_request_update(p_id uuid, p_status text, p_note text, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  me uuid := public.admin_require(array['support']);
  r public.kvkk_requests%rowtype;
begin
  if p_status not in ('received', 'in_progress', 'answered', 'rejected') then raise exception 'Geçersiz durum'; end if;
  select * into r from public.kvkk_requests where id = p_id for update;
  if not found then raise exception 'Başvuru bulunamadı'; end if;
  if r.status in ('answered', 'rejected') and p_status in ('received', 'in_progress') then raise exception 'Kapanmış başvuru yeniden açılamaz'; end if;
  if p_status = 'rejected' and char_length(btrim(coalesce(p_note, r.answer_note, ''))) < 5 then raise exception 'Ret gerekçesini nota yaz'; end if;
  update public.kvkk_requests
     set status = p_status, answer_note = case when p_note is null then r.answer_note else left(nullif(btrim(p_note), ''), 2000) end, handled_by = me, updated_at = now(),
         answered_at = case when p_status in ('answered', 'rejected') then coalesce(answered_at, now()) end
   where id = p_id;
  if p_status in ('answered', 'rejected') and r.status not in ('answered', 'rejected') and r.user_id is not null and r.app in ('parent', 'clinic') then
    perform public.notify(r.user_id, r.app, 'kvkk_answered', 'KVKK başvurun yanıtlandı', 'Yanıtı e-posta adresine gönderdik.',
                          jsonb_build_object('request_id', r.id));
  end if;
  perform public.admin_log(me, 'kvkk.update', case when r.user_id is null then 'system' else 'user' end,
                           coalesce(r.user_id::text, r.id::text), p_reason, jsonb_build_object('status', r.status),
                           jsonb_build_object('status', p_status, 'request_id', r.id));
end $$;
revoke execute on function public.admin_kvkk_request_update(uuid, text, text, text) from public, anon;
grant execute on function public.admin_kvkk_request_update(uuid, text, text, text) to authenticated;

-- ---------------------------------------------------------------- oyun yedeği: sunucu saatiyle
-- game_save_put / game_save_get aynen kalır (eski sürümler). Yenisi, uygulamanın en son gördüğü kaydın zamanını ister:
-- başka cihaz arada yazdıysa üzerine yazmaz, güncel kaydı geri verir.
create or replace function public.game_save_read() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('data', g.data, 'updated_at', g.updated_at) from public.game_saves g where g.child_id = public.my_child_id()
$$;
revoke execute on function public.game_save_read() from public, anon;
grant execute on function public.game_save_read() to authenticated;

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
  insert into public.game_saves (child_id, family_id, data, updated_at) values (me.id, me.family_id, p_data, clock_timestamp())
  on conflict (child_id) do nothing returning updated_at into at;
  if at is null then
    select * into g from public.game_saves where child_id = me.id for update;
    if g.updated_at is distinct from p_seen then
      return jsonb_build_object('ok', false, 'updated_at', g.updated_at, 'data', g.data);
    end if;
    update public.game_saves set data = p_data, updated_at = greatest(clock_timestamp(), g.updated_at + interval '1 microsecond')
     where child_id = me.id returning updated_at into at;
  end if;
  return jsonb_build_object('ok', true, 'updated_at', at);
end $$;
revoke execute on function public.game_save_sync(jsonb, timestamptz) from public, anon;
grant execute on function public.game_save_sync(jsonb, timestamptz) to authenticated;
