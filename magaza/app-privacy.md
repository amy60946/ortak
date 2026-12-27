# App Store "App Privacy" etiketleri (Moyo, Moyo Mercek, Moyo Oyun)

Kaynak ve sıra: `hukuk/00-olgular.md` (ne toplanıyor), `sozlesme/hukuk_notlari.md` (122: Moyo beyanı; 31: oyunun gizlilik bildirimi), uygulamaların iOS gizlilik bildirimleri (parent-app `app.json`, game-app `PrivacyInfo.xcprivacy`). Etiket bu üçüyle tutarlı tutulur; yeni veri, yeni SDK ya da yeni özellik gelince üçü birlikte güncellenir. Etiketi kullanıcı App Store Connect'te girer (API'de yok).

Hepsinde: izleme (tracking) **yok**; her tür **kullanıcıya bağlı** (linked); reklam, üçüncü taraf analiz yok. **Health işaretlenmez** (tanı ve ilaç soruları 14 Kasım 2026'da kalktı; kayıtlar için kendi dilimiz "özel nitelikli veri içerebilecek kayıtlar", `hukuk/00` 45).

## Moyo (com.parentapp.ios) · yayımlandı 15 Aralık 2026 (kullanıcı)

| Kategori | Tür | Amaç |
|---|---|---|
| Contact Info | Name, Email Address, Phone Number | App Functionality |
| User Content | Emails or Text Messages, Photos or Videos, Audio Data, Customer Support, Other User Content | App Functionality |
| Identifiers | User ID, Device ID | App Functionality |
| Purchases | Purchase History | App Functionality |
| Usage Data | Product Interaction | App Functionality, Analytics |
| Other Data | Other Data Types | App Functionality |

24 Aralık 2026 karşılaştırması (`hukuk_notlari` AC): etiket değişmiyor. Çocuğun profil fotoğrafı "Photos or Videos", davranış kaydındaki ses "Audio Data", bildirimde görünen mesaj başlangıcı, adım ve ödül adı "Emails or Text Messages" ile "Other User Content" içinde zaten sayılıyor.

Phone Number: SMS doğrulama sunucu bayrağıyla (`parent_sms_verify`) açılabildiği için. Purchase History: satın alma altyapısı (RevenueCat) uygulamada çalıştığı için. İkisi de uygulamanın gizlilik bildiriminde var.

**27 Aralık 2026, sıradaki sürümle birlikte değişecek:** telefon doğrulama ve satın alma kodu uygulamadan çıkıyor (parent-app `claude/kapali-ozellikler`). O sürüm App Store'a bağlanınca **Phone Number** ve **Purchase History** etiketten kaldırılır; daha önce kaldırılmaz, çünkü etiket yüklü sürümle aynı olmalı.

## Moyo Mercek (com.clinicapp.uzman) · yayımlandı 15 Aralık 2026 (kullanıcı)

| Kategori | Tür | Amaç | Ne |
|---|---|---|---|
| Contact Info | Name, Email Address | App Functionality | uzmanın adı ve e-postası; davette ebeveynin adı ve e-postası |
| User Content | Emails or Text Messages | App Functionality | "Aileye not" ve aileye gönderilen raporun notu (uzmandan aileye) |
| User Content | Other User Content | App Functionality | notlar, hedefler, değerlendirmeler, rutin önerileri, seans kayıtları, etiketler |
| Identifiers | User ID, Device ID | App Functionality | hesap kimliği ve klinik kimliği (abonelik için RevenueCat'e de gider); bildirim jetonu |
| Purchases | Purchase History | App Functionality | abonelik (Apple, RevenueCat) |
| Usage Data | Product Interaction | App Functionality, Analytics | kullanım olayları (serbest metin yok) |
| Other Data | Other Data Types | App Functionality | unvan, klinik adı, karşılama anketi, davetteki çocuğun adı ve yaş grubu |

Mikrofon, kamera, fotoğraf, telefon numarası, konum yok. 24 Aralık 2026 karşılaştırması: etiket değişmiyor, yalnız açıklamalar tamamlandı.

27 Aralık 2026: uygulamanın içindeki gizlilik bildirimi (`PrivacyInfo.xcprivacy`) toplanan verileri saymıyor, yalnız sistem arayüzlerinin nedenlerini yazıyor. Yukarıdaki tablo `app.json` › `ios.privacyManifests` içine eklenecek (Klinik penceresi); etiket değişmez.

## Moyo Oyun (com.gameapp.ios) · yayımlandı 15 Aralık 2026 (kullanıcı)

| Kategori | Tür | Amaç | Ne |
|---|---|---|---|
| Identifiers | User ID | App Functionality | anonim çocuk oturum kimliği |
| Identifiers | Device ID | App Functionality | bildirim jetonu |
| User Content | Emails or Text Messages | App Functionality | ebeveyne mesaj (hazır çıkartma, 9 yaş üstü kısa yazı) |
| User Content | Gameplay Content | App Functionality | oyun kaydı (seviye, eşyalar, ada) |
| User Content | Other User Content | App Functionality | "Yaptım" ve "Yapamam" işaretleri ve nedeni, zor macera teklifine yanıt, haftalık hedef, ödül istekleri |
| Usage Data | Product Interaction | Analytics | kullanım olayları (serbest metin yok) |
| Diagnostics | Performance Data | Analytics | açılıştan ilk dokunuşa kadar geçen süre |

Çocuktan ad, e-posta, konum, fotoğraf, ses alınmaz; kamera yalnız QR okur, görüntü saklanmaz.

24 Aralık 2026 karşılaştırması: etiket değişmiyor. Oyunun içindeki gizlilik bildiriminde (`IosPostBuild.cs`, `PrivacyInfo.xcprivacy`) "Device ID" (bildirim jetonu) ve "Emails or Text Messages" (ebeveyne mesaj) eksikti; game-app PR 50 ile eklendi, 59 numaralı derlemede var.
