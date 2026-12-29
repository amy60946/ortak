-- Hediye: gösterilen fiyatla onay ve tek gönderim (Moyo kapsamlı kontrolü, 28 Aralık 2026).
-- Sorun: yanıt yolda kaybolunca ebeveyn yeniden dokunuyor, ikinci hediye gidip Güneş Taşı ikinci kez düşebiliyordu;
-- fiyat ekran açıkken değişirse gösterilenden farklı fiyat düşüyordu.
-- send_gift iki isteğe bağlı alan alır:
--   p_expected_stones: ekranda gösterilen fiyat. Farklıysa hediye gitmez: error 'price_changed', price = güncel fiyat.
--   p_gift_id: uygulamanın ürettiği kimlik. Aynı kimlikle yinelenen istek ilk hediyenin sonucunu döndürür, taş düşmez.
-- Eski uygulama sürümleri üç alanla çağırmayı sürdürür (yeni alanlar varsayılan null). Tablo değişmez.
-- Tekrar çalıştırılabilir.

drop function if exists public.send_gift(uuid, text, text);

create or replace function public.send_gift(p_child_id uuid, p_item_id text, p_note text default null,
  p_expected_stones integer default null, p_gift_id uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  fam uuid := public.my_family_id();
  price integer;
  bal integer;
  nm text;
  gid uuid;
  old public.child_gifts;
  note_ text := nullif(left(trim(coalesce(p_note, '')), 140), '');
begin
  if uid is null or fam is null then
    raise exception 'Önce ebeveyn olarak giriş yapmalısın' using errcode = '42501';
  end if;
  if public.child_family(p_child_id) is distinct from fam then
    raise exception 'Yetki yok' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtext('parent_stones:' || uid::text));
  bal := public.parent_stone_balance(uid);
  -- Yinelenen istek: fiyat ve bakiye denetiminden önce, çünkü ilk hediye gitmiş ve taşı düşmüştür
  if p_gift_id is not null then
    select * into old from public.child_gifts where id = p_gift_id;
    if found then
      if old.from_user is distinct from uid or old.child_id <> p_child_id or old.item_id <> p_item_id then
        raise exception 'Yetki yok' using errcode = '42501';
      end if;
      return jsonb_build_object('ok', true, 'balance', bal, 'gift_id', old.id, 'error', null);
    end if;
  end if;
  select stones into price from public.gift_items where item_id = p_item_id;
  if not found then
    return jsonb_build_object('ok', false, 'balance', bal, 'gift_id', null, 'error', 'unknown_item');
  end if;
  if p_expected_stones is not null and p_expected_stones <> price then
    return jsonb_build_object('ok', false, 'balance', bal, 'gift_id', null, 'error', 'price_changed', 'price', price);
  end if;
  if bal < price then
    return jsonb_build_object('ok', false, 'balance', bal, 'gift_id', null, 'error', 'not_enough_stones');
  end if;
  select coalesce(nullif(trim(nickname), ''), nullif(trim(name), ''), 'Ailen') into nm from public.profiles where id = uid;
  insert into public.child_gifts (id, family_id, child_id, item_id, from_user, from_name, note, stones)
  values (coalesce(p_gift_id, gen_random_uuid()), fam, p_child_id, p_item_id, uid, nm, note_, price) returning id into gid;
  insert into public.parent_stone_ledger (family_id, user_id, amount, reason, ref, item_id, child_id)
  values (fam, uid, -price, 'gift', gid::text, p_item_id, p_child_id);
  perform public.notify_child(p_child_id, 'gift', nm || ' sana bir hediye gönderdi!', coalesce(note_, 'Posta kutuna bak.'),
    jsonb_build_object('gift_id', gid, 'item_id', p_item_id));
  return jsonb_build_object('ok', true, 'balance', bal - price, 'gift_id', gid, 'error', null);
end $$;

revoke execute on function public.send_gift(uuid, text, text, integer, uuid) from public, anon;
grant execute on function public.send_gift(uuid, text, text, integer, uuid) to authenticated;
