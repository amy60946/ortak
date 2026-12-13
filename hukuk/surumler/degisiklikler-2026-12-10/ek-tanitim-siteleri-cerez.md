# Ek: tanıtım sitelerinde çerez bandı, Google Analytics ve Meta pikseli (11 Aralık 2026)

Kaynak: "Tanıtım siteleri için ziyaretçi ölçümü" görevi, ortak#329 (dal `claude/project-thread-3p8xbz`), `hukuk/47-cerez-politikasi-tanitim-siteleri.md` (`cerez-tanitim`, v1 taslak), `sozlesme/hukuk_notlari.md` W ve X. **Henüz birleştirilmedi, canlıda değil.**

v2 metinleri bu ölçüm için **şimdilik değiştirilmedi**: metin yalnız canlı sistemi anlatır. ortak#329 ve site PR'ları kullanıcı onayıyla birleşince aşağıdakiler v2'ye işlenir (aynı daldan, yeni değişiklik satırlarıyla).

## v2'ye eklenecekler (ortak#329 birleşince)

| Metin | Eklenecek | Neden |
|---|---|---|
| 01 Gizlilik Politikası | Yeni "Tanıtım siteleri" bölümü: onaysız, kişisiz toplu ziyaret sayımı (sayfa, kaynak site, kampanya etiketi, cihaz türü; IP, çerez, kimlik yok); yalnız onayla çalışan Google Analytics ve Meta pikseli; Tanıtım Siteleri Çerez Politikası'na bağlantı. "Üçüncü taraf analiz ya da izleme aracı kullanmıyoruz" cümleleri uygulamalar ve çocuk verisi için doğru kalır, siteler için ayrılır. | A1, A2, B1 (toplanan veri ve paylaşılan üçüncü taraflar eksiksiz) |
| 40 Çerez Politikası (web uygulamaları) | "Tanıtım sayfası çerez kullanmaz" ifadeleri → "Tanıtım sitelerinin çerezleri Tanıtım Siteleri Çerez Politikası'nda anlatılır." Uygulamalar için "analiz çerezi yok" kalır. | A2 (gerçeğe aykırı bilgi olmasın) |
| 41 Alt İşleyenler | Yeni satırlar: Google (Google Analytics; yalnız tanıtım siteleri, yalnız onayla; çevrim içi tanımlayıcı, sayfa ve cihaz bilgisi; ABD/İrlanda) ve Meta Platforms (Meta pikseli; aynı koşullar). Cloudflare satırına erişim kilidi çerezi. | B1, A4 |
| 00 Olgular, 46 Veri envanteri | Onaylı analiz ve pazarlama çerezleri (`_ga`, `_fbp`), çerezsiz sayım; "Tanıtım siteleri ziyaretçisi" kategorisi. | Olgu tutarlılığı |
| 45 Pazarlama kuralları | Değişiklik yok ("izleme yalnız onayla" karşılanır). | — |

## Avukata sorulacaklar (yeni, 5; `hukuk/47`)

1. Google Analytics ve Meta pikseli için yurt dışı aktarımın dayanağı (md. 9, 2024): standart sözleşme + 5 iş günü bildirim mi, çerez onayının arızi aktarımda açık rıza sayılması mı? Google ve Meta Türkçe standart sözleşmeyi pratikte imzalamıyor.
2. Meta pikselinin yalnız genel sayfalarda çalışıp blog, Hakkımızda ve Güvenlik sayfalarında kapalı olması, çocuğun davranışı ve sağlığı hakkında ilgi çıkarımını önlemek için yeterli mi?
3. Bant düzeni (eşit "Kabul et" / "Reddet", kategoriler kapalı başlar, 12 ay, sürüm değişince yeniden sorulur, çerez duvarı yok) KVKK Çerez Rehberi'ne uygun mu; aydınlatmanın politikanın içinde olması yeterli mi?
4. Çerezsiz toplu sayım için onay ve aydınlatma gerekmediği görüşü doğru mu?
5. Cloudflare Access erişim kilidi çerezi zorunlu çerez sayılır mı?
