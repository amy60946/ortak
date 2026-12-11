# 11-aydinlatma-cocuk-ve-veli.md — v1 → v2

| No | Bölüm | Önce (kısa alıntı) | Sonra (kısa alıntı) | Neden (kaynak: A1…C3 ya da olgu) | Tür (zorunlu / öneri / tutarlılık / dil) |
|---|---|---|---|---|---|
| 1 | Künye | "Sürüm \| v1" | "Sürüm \| v2" | C1, C3 | tutarlılık |
| 2 | Künye › Nerede | "ParentApp › Ayarlar › Yasal metinler" | "ParentApp › Aile › Hesap › Yasal ve gizlilik" | olgu (`akislar.md` 17; Gizlilik Politikası v2) | tutarlılık |
| 3 | Künye iç notu | (yok) | "10 Aralık 2026: v2 taslağı (…). Yayımlanmadı." | C1, brif | tutarlılık |
| 4 | Kısaca | "oyun kaydı, maceralar, coin, aile içi mesajlar" | "oyun kaydı, maceralar, İnci (oyun içi puan), aile içi mesajlar" | olgu (`hukuk_notlari.md` 33) | tutarlılık |
| 5 | Kısaca (yeni maddeler) | (yok) | "Çocuğunuzun verisi reklam, analiz ya da pazarlama için hiçbir üçüncü tarafa verilmez." / "Oyunda satın alma ekranı yoktur. Ayarlar, kamera izni ve oyundan dışarıya giden bağlantılar ebeveyn kapısının arkasındadır." | B3 (Apple 1.3, 5.1.4); olgu (§1 Moyo Oyun satırı, §5; v1 7.2) | zorunlu |
| 6 | Kısaca (yeni madde) | (yok) | "Bu metin bilgilendirmek içindir. Sizden ya da çocuğunuzdan onay veya kabul istemez." | A3 | zorunlu |
| 7 | 4. tablo | "Coin \| Coin bakiyesi ve oyun içi harcamalar" | "İnci \| İnci bakiyesi ve oyun içi harcamalar" | olgu (33) | tutarlılık |
| 8 | 5. tablo, 6. bölüm | "coin ve Güneş Taşı" (3 yer) | "İnci ve Güneş Taşı" | olgu (33) | tutarlılık |
| 9 | 6. Hizmet sağlayıcılar | "Sağlayıcılar veriyi yalnız bizim adımıza işler." | "Bu alıcılar barındırma ve veritabanı hizmeti ile bildirim hizmetidir. … aynı ya da ona eşdeğer bir düzeyde korumakla yükümlüdür …" | A2 (alıcı grupları); B1 (eşdeğer koruma) | zorunlu |
| 10 | 8. | "Uygulama içi satın alma yoktur. Coin parayla alınamaz" | "… Oyunda ödeme ekranı ya da satın alma bağlantısı da yoktur. İnci parayla alınamaz" | B3; olgu (33, §1) | zorunlu |
| 11 | 8. | "Üçüncü taraf analiz, reklam ya da izleme aracı yoktur." | "+ Çocuğunuzun verisi reklam, analiz ya da pazarlama için hiçbir üçüncü tarafa verilmez." ve yeni madde "Oyundan dışarıya giden her bağlantı ebeveyn kapısının arkasındadır (7.2)." | B3; Gizlilik Politikası v2 çocuk bölümü | zorunlu |
| 12 | 9. tablo ve "Silmek" | "coin ve Güneş Taşı hareketleri", "(profil, maceralar, mesajlar, coin, oyun yedeği)" | "İnci …" + "Tek bir çocuk profilinin ya da yalnız oyun yedeğinin silinmesini … başvurarak isteyebilirsiniz. Uygulamayı açamıyorsanız … `destek@moyoapp.com.tr` … ya da `https://moyoapp.com.tr/destek` … en geç 30 gün içinde siler" | olgu (33; tek profil silme ekranı yok, `README.md` sorun 5); B2, B4; Gizlilik Politikası v2 13. bölüm | zorunlu |
| 13 | 10. | "Başvuru yolları …: uygulama içinden," | "Moyo Ebeveyn içinden (Aile › Hesap › Yasal ve gizlilik › KVKK başvurusu)," | A5; olgu (`akislar.md` 17) | tutarlılık |
| 14 | Kısım B | "ailenin verdiği sorumlulukları" | "ailenin verdiği maceraları" | olgu (terim kuralı `00-olgular` §1a: oyun metninde "macera"; v1 iç notu Kısım B'nin "maceraları" dediğini yazıyordu) | tutarlılık |
| 15 | Avukata notlar 2 | "onay kaydı önerisi hazır (`legal_accept('child', …)` …; uygulanınca canlı)" | "gösterim kaydı (… uygulandı; v2 notu: bu kayıt onay değil \"gösterildi\" kaydıdır, ekranda kutu yoktur)" | A3; olgu (`00-olgular` §3) | tutarlılık |
| 16 | Avukata notlar 6 | "\"Aile aboneliği bitince çocuk cezalandırılmaz\" kuralı karar bekliyor" | "(Kapandı, v2.) … Moyo Ebeveyn 7 Aralık 2026'dan beri ücretsiz" | olgu (`hukuk_notlari.md` U) | tutarlılık |
| 17 | Avukata notlar 9–12 | (yok) | aydınlatmada onay; Apple 1.3 / 5.1.4; Kısım B "macera"; tek profil silme | brif 3 | öneri |

## Avukata sorulacaklar (yeni)

- (9) Aydınlatmanın kutusuz gösterilip "gösterildi" kaydı tutulması ile `legal_seed.py`'nin aydınlatmaları "onay ister" diye yüklemesi arasındaki fark.
- (10) "Dış bağlantılar ebeveyn kapısının arkasında" ve "üçüncü tarafa verilmez" cümleleri Kids kategorisinde olmayan bir oyun için Apple 5.1.4 bakımından yeterli mi? Oyundaki dış bağlantıların listesi Oyun penceresinde teyit edilmeli.
- (11) Kısım B'nin değişen metni için sesli okuma dosyası yeniden üretilmeli (ürün işi, soru değil; kayıt için not).
- (12) Tek çocuk profilinin ya da yalnız oyun yedeğinin başvuruyla silinmesi KVKK md. 7 ve Apple 5.1.1(v) için yeterli mi?

## Bakıp değiştirmediklerim

- Kısım B'nin geri kalanı: altı kısa cümle zaten çok sade (6–12 yaş, sesli okumalı); çocuğa yeni bilgi yüklemek okunurluğu düşürürdü. Yalnız terim düzeltildi.
- Künyedeki "Pofi Adası › ebeveyn kapısı › Bilgi" yer adları: iç gösterim yeri; olgu dosyasında oyunun eski adı olarak geçiyor, metnin gövdesi zaten "Moyo Oyun" diyor.
- 5. tablodaki "Avukatın teyit edeceği" yıldızlı dayanaklar (md. 5/2-c): her amaç için somut sebep zaten yazılı (A2); teyit sorusu not 1'de.
- 7.2 ebeveyn kapısı: ayarlar, kamera izni, dış bağlantılar ve yasal bilgiler zaten sayılıyor; yalnız Kısaca ve 8. bölümde görünür kılındı.
- 7.3 bildirim izni: canlıda oyun bildiriminin olup olmayacağı not 5'te açık; olgu teyidi gelmeden değişmedi.
- `[AD SOYAD]`, `[ADRES]`, `[MERSİS/VKN]`, `[YÜRÜRLÜK TARİHİ]`: brif 4 gereği doldurulmadı.
