-- Oyunun yeni eşyaları sunucu kataloğuna (23 Aralık 2026, Moyo Oyun; kullanıcı isteği: "Yeni yiyecek, yıkama, kıyafet, aksesuar, tohum, ev eşyası").
-- 27 eşya; fiyat ve seviye oyunun Assets/_Pofi/Resources/Data/items.json dosyasındaki "fresh": true satırlarıyla aynı.
-- Uygulanana kadar oyun bu eşyaları rafa koymaz (Logic/Shop/Shelf), uygulanınca kendiliğinden görünür. Eski sürümler etkilenmez.
-- Tekrar çalıştırılabilir. Yeni tablo, işlev ya da yetki yok.

insert into public.game_items (item_id, price, min_level) values
  -- Yiyecek
  ('food_banana',         3,  1),
  ('food_simit',          4,  1),
  ('food_strawberry',     3,  3),
  ('food_honey',          6,  3),
  ('food_soup',           7,  5),
  ('food_pumpkin',        5,  8),
  -- Temizlik
  ('clean_sponge',        4,  2),
  ('clean_brush',         5,  3),
  ('clean_shampoo',       6,  5),
  -- Tohum
  ('seed_strawberry',     2,  6),
  ('seed_pumpkin',        3,  8),
  -- Kıyafet
  ('outfit_knit',        55,  4),
  ('outfit_kite',        65,  6),
  ('outfit_bee',         70,  7),
  ('outfit_maestro',     75,  8),
  -- Baş, göz, bilek, sırt
  ('bracelet_rope',      20,  2),
  ('hat_flowers',        30,  2),
  ('hat_leaf',           28,  3),
  ('glasses_swim',       28,  3),
  ('bag_shell',          35,  4),
  ('cape_leaf',          50,  5),
  -- Ev eşyası
  ('home_desk',          75,  5),
  ('home_tent',          90,  7),
  ('home_swing',         85,  8),
  ('home_telescope',     95,  9),
  ('decor_chime',        40,  4),
  ('decor_ship',         55,  6)
on conflict (item_id) do update set price = excluded.price, min_level = excluded.min_level;

select 'YENİ EŞYALAR KATALOGDA' as sonuc, count(*) as toplam_esya from public.game_items;
