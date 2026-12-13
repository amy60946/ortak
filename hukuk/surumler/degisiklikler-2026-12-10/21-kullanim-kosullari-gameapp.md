# 21-kullanim-kosullari-gameapp.md — v1 → v2

| No | Bölüm | Önce (kısa alıntı) | Sonra (kısa alıntı) | Neden (kaynak: A1…C3 ya da olgu) | Tür (zorunlu / öneri / tutarlılık / dil) |
|---|---|---|---|---|---|
| 1 | Künye | "Sürüm \| v1" | "Sürüm \| v2" | C1, C3 | tutarlılık |
| 2 | Künye › Nerede | "ParentApp › Ayarlar › Yasal metinler" | "ParentApp › Aile › Hesap › Yasal ve gizlilik" | olgu (ekran yolu) | tutarlılık |
| 3 | Künye iç notu | (yok) | "10 Aralık 2026: v2 taslağı (…). Yayımlanmadı." | C1, brif | tutarlılık |
| 4 | Kısaca › reklam | "Reklam yok, … üçüncü taraf izleme yok." | "+ Çocuğunuzun verisi reklam, analiz ya da pazarlama için hiçbir üçüncü tarafa verilmez." | B3 (Apple 1.3, 5.1.4); Aydınlatma çocuk v2 | zorunlu |
| 5 | Kısaca › para | "Coin para değildir" | "İnci (oyun içi puan) para değildir" | olgu (İnci kararı) | tutarlılık |
| 6 | Kısaca › silme | "hesabınızı silerek çocuğun verisini de silebilirsiniz." | "+ Yalnız çocuğun verisinin silinmesini ya da uygulamayı açmadan silmeyi e-postayla veya formla isteyebilirsiniz (8.4)." | B1, B4 | zorunlu |
| 7 | 2.2 | "üçüncü taraf analiz ya da izleme aracı yoktur." | "+ verisi hiçbir üçüncü tarafa verilmez. Oyunda ödeme ekranı ya da satın alma bağlantısı yoktur." | B3; olgu (§1 Moyo Oyun) | zorunlu |
| 8 | 4. başlık | "Coin ve Güneş Taşı" | "İnci ve Güneş Taşı" | olgu | tutarlılık |
| 9 | 4.1 | "Coin para değildir. Coin yalnız … coin vermez." | "İnci para değildir. İnci yalnız … İnci vermez." | olgu | tutarlılık |
| 10 | 4.2 | "o maceranın coini düşer … coinler … kaybolur" | "o maceranın İnci'si düşer … İnci'ler … kaybolur" | olgu | tutarlılık |
| 11 | 8.1 | "coin ve Güneş Taşı hareketleri" | "İnci ve Güneş Taşı hareketleri" | olgu | tutarlılık |
| 12 | 8.4 (yeni) | (yok) | Tek çocuk profili / oyun yedeği ya da uygulamayı açmadan silme: destek@, /destek formu, kayıtlı e-postayla kimlik, 30 gün | B1, B4, A5; Moyo Ebeveyn Koşulları v2 14.1 | zorunlu |
| 13 | 9. | "coin, taş ya da macera kurallarını" | "İnci, taş ya da macera kurallarını" | olgu | tutarlılık |
| 14 | Avukata notlar 1 | "önerisi hazır (…)" | "+ göç 27 Ekim 2026'da uygulandı" | olgu (`migrations/`) | tutarlılık |
| 15 | Avukata notlar 2 | silme yolu sorusu | "+ v2'de 8.4 eklendi; tek profil yalnız başvuruyla" | olgu | tutarlılık |
| 16 | Avukata notlar 4 | abonelik bitince çocuk | "+ Moyo Ebeveyn ücretsiz; soru yalnız eski abonelikler için" | olgu (ücretsiz plan) | tutarlılık |
| 17 | Avukata notlar | 5 not | 6–9 eklendi | brif kural 3 | tutarlılık |

## Avukata sorulacaklar (yeni)

- (6) Veli adına kabul Moyo Ebeveyn'deki önceden işaretli olmayan kutuyla alınıyor; TMK md. 342 ve TBK md. 20–25 bakımından yeterli mi?
- (7) Değişiklik ve yeniden onay için Moyo Ebeveyn Koşulları 13 ve 17'ye atıf var; oradaki tek taraflı değişiklik ve "olduğu gibi" sunum oyun için de TKHK md. 5 riski taşır mı? Metin değiştirilmedi.
- (8) "Üçüncü tarafa verilmez" ve "ödeme ekranı ya da satın alma bağlantısı yoktur" cümleleri Apple 1.3 ve 5.1.4 için yeterli mi? Oyundaki dış bağlantı listesi Oyun penceresinde teyit edilmeli.
- (9) 8.4'teki uygulamayı açmadan silme yolu Apple 5.1.1(v) ve Google Play için yeterli mi?

## Bakıp değiştirmediklerim

- 1.3 ve 11 (sorumluluk ve uyuşmazlık atıfla): tüketiciye karşı yetkili yer Moyo Ebeveyn Koşulları 18'de doğru; atıf yeterli mi sorusu not 3'te zaten var.
- 11 "son 12 ayda ödenen ücret": oyun ücretsiz; hukuki nokta, not 3'te.
- 2.4 (112, tıbbi cihaz değildir) ve 3.4 (veli yükümlülüğü): kullanıcı kararlarıyla yazılmış; doğru.
- 4.1'deki "çocuk başına bir kez verilen hoş geldin hediyesi": olguda var (`ekonomi.md`); davet ödülü değil, kaldı.
- Kısaca 15 dakikalık kod ve QR, 5.3 kamera: olguyla uyumlu.
