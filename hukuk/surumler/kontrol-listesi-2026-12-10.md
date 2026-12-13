# İnceleme ölçütü — 10 Aralık 2026

Bu liste avukat görüşü değildir. Seçilen üç ücretsiz, herkese açık kaynağın maddeleri ve kendi olgu dosyamız (`hukuk/00-olgular.md`) üzerinden metinleri denetlemek içindir.

## Kaynak A — KVKK Kurumu (mevzuat, rehber, ilke kararı)
1. **6698 md. 10 (aydınlatma):** veri sorumlusunun kimliği; işleme amacı; kimlere ve hangi amaçla aktarılabileceği; toplama yöntemi ve hukuki sebebi; md. 11'deki haklar.
2. **Aydınlatma Tebliği md. 5:** her amaç için ayrı hukuki sebep; eksik, yanıltıcı ya da gerçeğe aykırı bilgi yok; açık, sade, anlaşılır dil; "gibi", "vb." ile genel geçen ifade yok; aktarım alıcıları grup/kategori olarak; açık rıza ile aydınlatma aynı anda alınacaksa ayrı yapılır.
3. **İlke Kararı 2026/347 (Resmî Gazete 24 Mart 2026):** aydınlatma ve açık rıza ayrı metin, ayrı başlık, ayrı beyan; aydınlatma "okudum, kabul ediyorum" ile bitmez ("okudum ve anladım" önerilir), aydınlatmaya onay istenmez; aydınlatma sözleşme değildir; "Kanun'un 5 ve 6. maddeleri kapsamında" gibi genel atıf yok; aşırı uzun ve karmaşık metin yok; başka şirketin metnini aynen kopyalama yok; aydınlatma, işleme başlamadan ve hukuki sebepten bağımsız yapılır; açık rıza yalnız rızaya dayanan işlemede istenir.
4. **6698 2024 değişikliği:** md. 6 (özel nitelikli veride yeni işleme şartları), md. 9 (yurt dışı aktarım: yeterlilik kararı yoksa uygun güvence, ör. standart sözleşme; standart sözleşme imzalandıktan sonra 5 iş günü içinde Kurul'a bildirim; arızi aktarım).
5. **Başvuru Usul Tebliği:** başvuru yazılı, KEP, güvenli elektronik/mobil imza, veri sorumlusuna önceden bildirilen ve sisteminde kayıtlı e-posta ya da başvuru için geliştirilmiş uygulama ile; en geç 30 gün, kural olarak ücretsiz.

## Kaynak B — Mağaza kuralları (Apple App Review Guidelines; Android hazırlığı için Google Play)
1. **Apple 5.1.1(i):** gizlilik politikası hangi veriyi, nasıl topladığını ve bütün kullanımlarını; veriyi paylaştığı üçüncü tarafların aynı ya da eşdeğer korumayı sağladığını; saklama/silme politikasını, rızanın nasıl geri alınacağını ve silme isteğinin nasıl yapılacağını açıkça yazar. Bağlantı mağaza bilgisinde ve uygulama içinde kolay erişilir.
2. **Apple 5.1.1(v):** hesap açılıyorsa uygulama içinden hesap silme.
3. **Apple 1.3 ve 5.1.4 (çocuk):** çocuk uygulamasında üçüncü taraf analiz ve reklam yok, kişisel ya da cihaz bilgisi üçüncü tarafa gitmez; dış bağlantı ve satın alma ebeveyn kapısının arkasında; çocuk verisinde COPPA/GDPR gibi yasalara uyum.
4. **Google Play hesap silme:** uygulama içi yol + uygulamayı açmadan çalışan web bağlantısı (mağazadaki uygulama/geliştirici adıyla); hesapla birlikte silinen ve güvenlik/yasal nedenle saklanan veriler ve süreleri açıkça yazılır. (Android henüz yok; metinler "iOS" dediği yerde Android gelince güncellenir.)

## Kaynak C — Açık kaynak sürüm takibi (Open Terms Archive) ve okunabilirlik
1. Her yayımlanan metnin tarihli, değişmeyen bir kopyası tutulur; değişiklik satır satır farkla gösterilir (bu klasör + git farkı).
2. Kullanıcıya dönük her metnin başında kısa özet; özet tam metinle çelişmez.
3. Tarih, sürüm ve "neler değişti" notu görünür.

## Kendi ölçütümüz (olgulara uygunluk)
- Metin yalnız `hukuk/00-olgular.md`, `sozlesme/*` ve `sozlesme/hukuk_notlari.md`'deki kullanıcı kararlarıyla doğrulanan şeyi söyler; ürün yapmadığı bir şeyi vaat etmez.
- Bekleyen kararlar: "coin" → "İnci (oyun içi puan)" (`hukuk_notlari` 33); deneme yok, ücretsiz planlar (`hukuk_notlari` U); ebeveyn eğitimi kapalı (`ek-ebeveyn-egitimi.md`).
- Yer tutucular (`[AD SOYAD]`, `[ADRES]`, `[MERSİS/VKN]`, `[KEP ADRESİ]`, `[SÜRE]`, `[TARİH]`) kullanıcının lansmandan önceki son işinde dolar; uydurulmaz.
