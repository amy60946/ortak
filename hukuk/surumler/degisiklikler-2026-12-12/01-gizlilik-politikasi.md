# 01-gizlilik-politikasi.md: v2 taslağı (2fd68f2) → v2 son taslak (12 Aralık 2026)

Sürüm v2 kaldı. Notlarda "(12 Aralık 2026: …)" ekleri ayrıca sayılmadı; hepsi bir satırda.

| No | Bölüm | Önce | Sonra | Neden | Tür |
|---|---|---|---|---|---|
| 1 | Künye › Nerede | "Pofi Adası, ParentApp ve ClinicApp'in App Store sayfaları; … Ayarlar › Yasal metinler" | "Moyo Oyun, Moyo Ebeveyn ve Moyo Mercek'in App Store sayfaları (Android sürümünde Google Play sayfaları); … Yasal ve gizlilik" | olgu (ad ve menü yolu), akislar 29 | tutarlılık |
| 2 | İç not | (yok) | "12 Aralık 2026: v2 son taslak … Sürüm v2 kaldı. Yayımlanmadı." | brif | tutarlılık |
| 3 | Kısaca | "Sizi ya da çocuğunuzu izlemiyoruz" | "Uygulamalarda sizi …" + "Tanıtım sitelerimizde bu tür araçlar şu an yüklenmez; ileride yalnız çerez onayınızla çalışır (5A)" | ek-tanıtım tablosu, olgu (cerez.js kimliksiz) | zorunlu |
| 4 | Kısaca › Haklarınız | (yok) | "Uygulamayı telefonunuzdan kaldırmak hesabınızı ve kayıtlarınızı silmez." | benchmark §3.2-3, Q2 | öneri |
| 5 | 1. bölüm | "(iOS; …)", "(iOS)" | "(iPhone ve iPad; …)" + Android sürümleri ve 5A atıf paragrafı | akislar 29 | zorunlu |
| 6 | 1. bölüm › Üyelik | "App Store üzerinden satılır" | "App Store (Android sürümünde Google Play) üzerinden" | akislar 29 | zorunlu |
| 7 | 5. bölüm › Bildirim kayıtları | Apple ve Expo | + "Android sürümünde Google'ın bildirim hizmetiyle (Firebase Cloud Messaging)" | akislar 29 | zorunlu |
| 8 | 5. bölüm | (yok) | "Cihazda kalanlar: görünüm tercihleri yalnız cihazda" | benchmark §3.2-7, 40 olgusu | öneri |
| 9 | Yeni 5A. bölüm | (yok) | "Tanıtım sitelerimiz": çerezsiz sayım, GA ve Meta şu an yüklenmez, önizleme kilidi çerezi | ek-tanıtım, olgu (cerez.js, site-beacon) | zorunlu |
| 10 | 6. bölüm tablo | "adım–onay–ödül akışını" | "adım, onay ve ödül akışını" | yazım kuralı (tire) | dil |
| 11 | 7. bölüm | "Çocuğun verisi … hiçbir üçüncü tarafa verilmez." | "Oyun verisi reklam ya da analiz için kimseye verilmez; bildirim için yalnız Apple'ın ve (Android sürümünde) Google'ın bildirim hizmetleri" | akislar 29, Q10 (K: Apple 1.3) | zorunlu |
| 12 | 7. bölüm | (yok) | Çocuğa anlık bildirim yalnız ebeveyn açarsa, genel metin, günde en çok bir | olgu (K7 B) | zorunlu |
| 13 | 7. bölüm | tek profil silme başvurusu | "ya da yalnız oyun yedeğinin" | Q10, olgu | tutarlılık |
| 14 | 10. bölüm tablo | (Google yok) | Google satırı: Android bildirimi (Firebase Analytics kapalı), Google Play satışı | akislar 29 | zorunlu |
| 15 | 10. bölüm › RevenueCat | "Abonelik durumunun doğrulanması" | "Moyo Mercek üyelik … Moyo Ebeveyn'de satış olmasa da iPhone ve iPad'de rastgele kimlik iletilir" | olgu (parent-app billing.tsx, purchases.ts), karar 38 | zorunlu |
| 16 | 10. bölüm › Cloudflare | "Ekip yönetim panelinin barındırılması" | "Alan adı; ekip paneli, web sürümleri ve tanıtım siteleri" | olgu (41 satır 6) | tutarlılık |
| 17 | 10. bölüm | (yok) | "Tanıtım sitelerindeki ölçüm ve reklam araçları 5A. bölümdedir." | ek-tanıtım | tutarlılık |
| 18 | 10. bölüm › Yurt dışı | "[Özel nitelikli … avukat belirleyecek.]" | kaldırıldı; soru not 3'te | yer tutucu kuralı, A1 | tutarlılık |
| 19 | 10. bölüm › Apple | "Apple:" | "Apple ve Google:" + Google Play satıcısı Google | akislar 29 | zorunlu |
| 20 | 13. bölüm | "(eski sürümlerde Ayarlar)" | kaldırıldı, yalnız "Hesap" | karar 41 | öneri |
| 21 | 13. bölüm › Moyo Oyun | "Tek bir çocuk profilinin silinmesini … isteyebilir" | "profilini ya da yalnız oyun yedeğini silmek isterseniz … başvurabilirsiniz" | Q12 (metin bugünkü ürünü anlatır) | tutarlılık |
| 22 | 13. bölüm | (yok) | "Uygulamayı kaldırmak silmez" maddesi | benchmark §3.2-3, Q2 | öneri |
| 23 | 13. bölüm › Uygulamayı açmadan | "Kimliğinizi kayıtlı e-posta adresiniz üzerinden doğrularız" | "Talebinizi, hesabınıza kayıtlı adrese gönderdiğimiz doğrulama iletisini onayladığınızda işleme alırız" | Q2 (Apple 5.1.1(v), Google Play web silme) | zorunlu |
| 24 | 13. bölüm › Abonelik | "iPhone/iPad Ayarlar › [adınız] › Abonelikler" | "iPhone ya da iPad'de … adınız …, Android sürümünde Google Play › Ödemeler ve abonelikler" | akislar 29, yer tutucu kuralı | zorunlu |
| 25 | 13. bölüm | (yok) | "Uzmanın kayıtları: veri sorumlusu uzman, başvuru uzmana; bize gelirse iletiriz" | benchmark §3.2-5 | öneri |
| 26 | 14. bölüm › Başvuru yolları | "(eski sürümlerde Ayarlar)" | kaldırıldı | karar 41 | öneri |
| 27 | 15. bölüm | "Tanıtım … yalnız ayrı izninizle; Ayarlar'da ayrı anahtar, kapalı başlar" | "Şu an tanıtım iletisi göndermiyoruz; başlarsak ayrıca izin isteriz." | Q3 (karar 3), olgu (iki uygulamada anahtar yok); hukuki sebep A6 | öneri |
| 28 | Avukata notlar 3, 7, 17, 18, 19, 20 | açık | "(12 Aralık 2026: çözüldü / açık, A1, A6 …)" ekleri | araştırma §4 | tutarlılık |
| 29 | Avukata notlar | (yok) | Yeni 21 (Android), 22 (tanıtım siteleri, A2), 23 (RevenueCat, karar 38), 24 (çocuğa bildirim) | akislar 29, ek-tanıtım, karar 38, olgu | tutarlılık |
