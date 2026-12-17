# Pencere: Koordinatör (yerel)

Bu klasör Moyo'nun **Koordinatör** penceresidir. Depolar bu klasörde yan yana durur.

- **Yazar:** `ortak`, `admin-panel`
- **Yalnız okur:** `parent-app`, `clinic-app`, `game-app` (uygulama kodu yazılmaz; okur, doğrular, koordine eder)
- İlk iş: `ortak/CLAUDE.md`, `ortak/DURUM.md` son kayıtları, işle ilgili `ortak/sozlesme/` dosyası ve takip sayfası (ortak `CLAUDE.md` kural 9).
- App Store Connect işleri `admin-panel/tools/asc` (istek.json → itme → GitHub Actions); Cloudflare gerekiyorsa `npx wrangler login`.

@ortak/CLAUDE.md
@ortak/yerel/yerel-kurallar.md
@admin-panel/CLAUDE.md
