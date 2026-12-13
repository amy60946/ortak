# 00-olgular.md: olgu dosyası (2fd68f2) → 12 Aralık 2026

Olgu dosyası; sürümü yok. Notlara eklenen "(12 Aralık 2026: …)" kayıtları tek satırda toplandı.

| No | Bölüm | Önce | Sonra | Neden | Tür |
|---|---|---|---|---|---|
| 1 | Başlık altı not | (yok) | "12 Aralık 2026: Android, tanıtım siteleri ölçümü, Moyo Ebeveyn web, Cloudflare ve RevenueCat satırları işlendi" | brif | tutarlılık |
| 2 | §1 › Moyo Ebeveyn | "Ebeveyn uygulaması, iOS." | "iOS (ayrıca web sürümü `ebeveyn.moyoapp.com.tr`, çerezleri `40` 3.2)" | olgu (Q36 doğrulaması) | tutarlılık |
| 3 | §5 › RevenueCat | "Abonelik durum doğrulaması" | "(Moyo Mercek). Moyo Ebeveyn'de satış yok ama iOS derlemesinde anahtar varsa girişte kimlik iletilir (parent-app billing.tsx, purchases.ts)" | Q38 | zorunlu |
| 4 | §5 › Cloudflare | "Yönetim paneli barındırma" | panel, iki web sürümü, tanıtım siteleri, Access kilidi | olgu | tutarlılık |
| 5 | §5 | (yok) | Google (FCM, Google Play Faturalandırma), yalnız Android sürümünde; oyun Android jetonu kaydetmez | akislar 29 | zorunlu |
| 6 | §5 | (yok) | Google Analytics ve Meta pikseli, yalnız tanıtım siteleri, onayla, şu an yüklenmez | ek-tanıtım, olgu (cerez.js, build.sh) | zorunlu |
| 7 | §5 sonu | "Reklam ağı … yok." | "Uygulamalarda reklam ağı … yok." + çerezsiz sayım (`site-beacon`, `public.site_track`, tablo `public.site_daily`; IP ve parmak izi yok) | olgu (20261211100000_site_analytics.sql) | tutarlılık |
