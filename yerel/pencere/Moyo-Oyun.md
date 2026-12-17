# Pencere: Moyo Oyun (yerel)

Bu klasör Moyo'nun **Moyo Oyun (GameApp)** penceresidir. Depolar bu klasörde yan yana durur.

- **Yazar:** `game-app`; `ortak`'a yalnız kendi DURUM satırı, öneri SQL'i ve sözleşme değişikliği (kural 2 ve 5)
- **Yalnız okur:** öteki ürün depoları (gerekirse ayrıca indirilir, yazılmaz; kural 6)
- İlk iş: `ortak/CLAUDE.md`, `ortak/DURUM.md` son kayıtları, işle ilgili `ortak/sozlesme/` dosyası ve takip sayfası (ortak `CLAUDE.md` kural 9).
- game-app'te `main` dalı olmayabilir: varsayılan dal ve son çalışma dalı `DURUM.md`'den bulunur.

@ortak/CLAUDE.md
@ortak/yerel/yerel-kurallar.md
@game-app/CLAUDE.md
