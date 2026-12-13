# 40-cerez-politikasi.md — v1 → v2

| No | Bölüm | Önce (kısa alıntı) | Sonra (kısa alıntı) | Neden (kaynak: A1…C3 ya da olgu) | Tür (zorunlu / öneri / tutarlılık / dil) |
|---|---|---|---|---|---|
| 1 | Künye | "Sürüm \| v1" | "Sürüm \| v2" | C1, C3 | tutarlılık |
| 2 | Künye iç notu | (yok) | "10 Aralık 2026: v2 taslağı (…). Yayımlanmadı." | C1, brif | tutarlılık |
| 3 | 3. bölüm, tablonun son satırı | "görünüm ve menü (`clinic.layout.v2`, `clinic.menu.v1`)," | "+ renk görünümü (`clinic.appearance.v1`), takvim görünümü (`clinic.calendar.view.v1`, `clinic.calendar.view.web.v1`), yan panel ve Hızlı erişim (`clinic.sidepanel.v1`, `clinic.drawer.quick.v1`), son açılan ve Hızlı erişimdeki danışanlar (`clinic.last.v1…`, `clinic.recent.v1…`: yalnız paylaşım kimlikleri, ad yok), iğnelenen konular (`clinic.pin.v1.<paylaşım kimliği>`)" | A1, A2 (eksik bilgi olmasın), olgu (`clinic-app/src` taraması 10 Aralık 2026) | zorunlu |
| 4 | 3. bölüm, aynı satır | "hatırlatma ayarı ve sayaçları (… `clinic.nudge.primer.v1` …)" | "hatırlatma ayarı, eşitleme işareti ve sayaçları (… `clinic.nudge.sync.v1` …)" | A2, olgu | zorunlu |
| 5 | Bilgilendirme bandı (öneri) | "Giriş yaptıktan sonra Ayarlar › Yasal ve gizlilik" | "Giriş yaptıktan sonra Hesap (eski sürümlerde Ayarlar) › Yasal ve gizlilik" | olgu (Mercek menüsü 7 Aralık 2026'da "Hesap") | tutarlılık |
| 6 | Avukata notlar | (yok) | yeni not 6 (10 Aralık taraması) ve not 7 (Moyo Ebeveyn web kapsamı) | brif madde 3 | öneri |

## Avukata sorulacaklar (yeni)

- (Not 6) Renk görünümü, takvim görünümü, yan panel gibi yeni tercih anahtarları da "zorunlu" sayılabilir mi (not 3'teki sorunun genişlemesi)?
- (Not 7) Künye bu politikayı Moyo Ebeveyn web'e de bağlıyor, ama tablo yalnız Moyo Mercek web'i sayıyor: Moyo Ebeveyn web yayında olacaksa ayrı satır mı, ayrı politika mı?

## Bakıp değiştirmediklerim

- 3. bölümün altındaki "aile adı, not, mesaj ya da başka kişisel içerik tutulmaz; işaretler yalnız rastgele kimlikler ve zaman bilgisi içerir" cümlesi: yeni anahtarlar da yalnız kimlik ve seçim tutuyor (son açılan danışan listesi paylaşım kimliği, ad değil), cümle doğru kaldı.
- 5. bölüm hukuki sebep: md. 5/2-c ve 5/2-f somut; genel atıf yok (A3).
- Bu metin onay istemiyor, bant tek düğmeli bilgilendirme (A3: aydınlatmaya onay istenmez).
- Cloudflare Access kilidinin çerezi: Avukata not 2'de zaten var; kilit lansmanda kalkacağı için tabloya eklenmedi.
- Künyedeki "Dayanak" satırındaki 2022 çerez rehberi: güncel sürüm kontrolü Avukata not 4'te.
