-- Kod denemesi, mağaza harcaması, taş düşme ve silme kuyruğu: Astra 6.3 incelemesi (28 Aralık 2026) bulguları. Tekrar çalıştırılabilir.
-- Edge Function `verify-doc` ve `clinician-verify`'dan önce çalıştırılır (eski işlevler bu dosyadan sonra da çalışır).
-- 1. Kod deneme sınırı aynı anda gelen isteklerle aşılamaz: denetim ile hatalı denemenin kaydı hesap ve ağ adresi başına sıraya girer.
-- 2. Aynı harcama kimliği başka bir ürün ya da adetle gelirse "alındı" denmez (hata `tx_mismatch`; oyunda genel red).
-- 3. Taş düşme isteğe bağlı işlem kimliği alır: yanıtı kaybolan istek yinelenince ikinci kez düşmez.
-- 4. Belge silme kuyruğu: alınan satır 15 dakika sahiplenilir, silinemeyen belge sonrakileri bekletmez; kalan sayısı ayrı sorulur.

create or replace function public.code_throttled()
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  v_ip text := public.request_ip();
begin
  -- Sıra hep aynı: önce hesap, sonra ağ adresi (kilit işlem bitince kalkar)
  perform pg_advisory_xact_lock(hashtextextended('code:user:' || coalesce(auth.uid()::text, ''), 0));
  if v_ip is not null then perform pg_advisory_xact_lock(hashtextextended('code:ip:' || v_ip, 0)); end if;
  delete from public.code_attempts where at < now() - interval '1 day';
  if (select count(*) from public.code_attempts where user_id = auth.uid() and at > now() - interval '15 minutes') >= 10
     or (v_ip is not null and (select count(*) from public.code_attempts where ip = v_ip and at > now() - interval '15 minutes') >= 30) then
    perform set_config('response.status', '429', true);
    return json_build_object('error', 'too_many_attempts', 'hint', 'too_many_attempts',
                             'message', 'Çok fazla hatalı deneme. 15 dakika sonra tekrar dene.');
  end if;
  return null;
end $function$;

create or replace function public.spend_coins(p_tx text, p_item_id text, p_quantity integer)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  me public.children%rowtype;
  it public.game_items%rowtype;
  total integer;
  bal integer;
  old public.coin_ledger%rowtype;
begin
  select * into me from public.children where user_id = auth.uid() for update;   -- aynı çocuğun eşzamanlı harcamaları sıraya girer
  if not found then
    raise exception 'Bağlantı yok' using errcode = '42501';
  end if;
  if p_tx is null or char_length(p_tx) not between 8 and 64 then
    raise exception 'Geçersiz işlem kimliği';
  end if;
  select * into old from public.coin_ledger where child_id = me.id and reason = 'spend' and ref = p_tx;
  if found then
    if old.item_id is not null and (old.item_id is distinct from p_item_id or old.quantity is distinct from p_quantity) then
      return json_build_object('ok', false, 'error', 'tx_mismatch', 'balance', public.coin_balance(me.id));
    end if;
    return json_build_object('ok', true, 'error', null, 'balance', public.coin_balance(me.id));
  end if;
  select * into it from public.game_items where item_id = p_item_id;
  if not found or p_quantity is null or p_quantity not between 1 and 20 then
    return json_build_object('ok', false, 'error', 'unknown_item', 'balance', public.coin_balance(me.id));
  end if;
  if it.min_level > public.child_level(me.id) then
    return json_build_object('ok', false, 'error', 'level_locked', 'balance', public.coin_balance(me.id));
  end if;
  total := it.price * p_quantity;
  bal := public.coin_balance(me.id);
  if total > bal then
    return json_build_object('ok', false, 'error', 'not_enough_coins', 'balance', bal);
  end if;
  if total > 0 then
    insert into public.coin_ledger (family_id, child_id, amount, reason, ref, item_id, quantity)
    values (me.family_id, me.id, -total, 'spend', p_tx, p_item_id, p_quantity);
  end if;
  return json_build_object('ok', true, 'error', null, 'balance', bal - total);
end $function$;

drop function if exists public.deduct_sun_stones(uuid, integer, text);
create or replace function public.deduct_sun_stones(p_child_id uuid, p_amount integer, p_note text DEFAULT NULL::text, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 set search_path = ''
AS $function$
declare
  fid uuid := public.my_family_id();
  bal integer;
  n text := nullif(left(trim(coalesce(p_note, '')), 200), '');
begin
  if fid is null or public.child_family(p_child_id) is distinct from fid then
    raise exception 'Çocuk bulunamadı' using errcode = '42501';
  end if;
  if p_amount is null or p_amount not between 1 and 100 then raise exception 'Düşülecek taş 1–100 arası olmalı'; end if;
  perform public.require_full_access(fid, 'Güneş Taşı düşme');
  if p_request_id is not null then
    perform 1 from public.children where id = p_child_id for update;
    if exists (select 1 from public.sun_stone_ledger where child_id = p_child_id and reason = 'penalty' and ref = p_request_id::text) then
      return json_build_object('balance', public.stone_balance(p_child_id));   -- yinelenen istek
    end if;
  end if;
  bal := public.stone_spend(p_child_id, fid, p_amount, 'penalty', coalesce(p_request_id, gen_random_uuid())::text, n);
  perform public.notify_child(p_child_id, 'stones_deducted', p_amount || ' Güneş Taşı düşüldü',
                              coalesce(n, ''), jsonb_build_object('amount', p_amount));
  perform public.notify_parents(fid, 'stones_deducted', public.child_name(p_child_id) || ': ' || p_amount || ' Güneş Taşı düşüldü',
                                coalesce(n, ''), jsonb_build_object('child_id', p_child_id, 'amount', p_amount), p_child_id);
  return json_build_object('balance', bal);
end $function$;
revoke execute on function public.deduct_sun_stones(uuid, integer, text, uuid) from public, anon;
grant execute on function public.deduct_sun_stones(uuid, integer, text, uuid) to authenticated;

create or replace function public.storage_trash_take(p_bucket text, p_limit integer default 50) returns table (id bigint, path text)
language sql volatile security definer set search_path = '' as $function$
  update public.storage_trash t set claimed_at = now()
    from (select s.id from public.storage_trash s
           where s.bucket = p_bucket and (s.claimed_at is null or s.claimed_at < now() - interval '15 minutes')
           order by s.claimed_at nulls first, s.id limit greatest(1, least(coalesce(p_limit, 50), 200)) for update skip locked) x
   where t.id = x.id
  returning t.id, t.path
$function$;
revoke execute on function public.storage_trash_take(text, integer) from public, anon, authenticated;
grant execute on function public.storage_trash_take(text, integer) to service_role;

create or replace function public.storage_trash_left(p_bucket text) returns bigint
language sql stable security definer set search_path = '' as $function$
  select count(*) from public.storage_trash where bucket = p_bucket
$function$;
revoke execute on function public.storage_trash_left(text) from public, anon, authenticated;
grant execute on function public.storage_trash_left(text) to service_role;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
