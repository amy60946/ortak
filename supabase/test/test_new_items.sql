-- Oyunun 27 yeni eşyası sunucu kataloğunda (migrations/20261223150000_new_items_catalog.sql). Canlı karşılaştırma ayrıca test_items_catalog.sql'de.
\set ON_ERROR_STOP on
do $$
declare
  fark text;
  n integer;
begin
  select string_agg(b.item_id, ', ') into fark
    from (values
      ('food_banana', 3, 1),
      ('food_simit', 4, 1),
      ('food_strawberry', 3, 3),
      ('food_honey', 6, 3),
      ('food_soup', 7, 5),
      ('food_pumpkin', 5, 8),
      ('clean_sponge', 4, 2),
      ('clean_brush', 5, 3),
      ('clean_shampoo', 6, 5),
      ('home_desk', 75, 5),
      ('home_tent', 90, 7),
      ('home_swing', 85, 8),
      ('home_telescope', 95, 9),
      ('seed_strawberry', 2, 6),
      ('seed_pumpkin', 3, 8),
      ('decor_chime', 40, 4),
      ('decor_ship', 55, 6),
      ('outfit_knit', 55, 4),
      ('outfit_kite', 65, 6),
      ('outfit_bee', 70, 7),
      ('outfit_maestro', 75, 8),
      ('bracelet_rope', 20, 2),
      ('hat_flowers', 30, 2),
      ('hat_leaf', 28, 3),
      ('glasses_swim', 28, 3),
      ('bag_shell', 35, 4),
      ('cape_leaf', 50, 5)
    ) as b(item_id, price, min_level)
    left join public.game_items g using (item_id)
    where g.item_id is null or g.price <> b.price or g.min_level <> b.min_level;
  if fark is not null then raise exception 'TEST BAŞARISIZ: yeni eşya eksik ya da farklı → %', fark; end if;
  raise notice 'ok: 27 yeni eşyanın fiyatı ve seviyesi doğru';
  select count(*) into n from public.game_items where price <= 0 or min_level < 1;
  if n > 0 then raise exception 'TEST BAŞARISIZ: % eşyanın fiyatı ya da seviyesi geçersiz', n; end if;
  raise notice 'ok: bütün fiyatlar pozitif, seviyeler en az 1';
end $$;
select 'YENİ EŞYALAR TESTİ BİTTİ' as sonuc;
