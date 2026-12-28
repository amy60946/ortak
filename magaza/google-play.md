# Google Play mağaza kaydı ve form yanıtları (Moyo, Moyo Mercek, Moyo Oyun)

Taslak: Koordinatör, 24 Aralık 2026. Play Console'a **henüz girilmedi**; formları Oguz onaylar ve gönderir. Kaynak: App Store metinleri (24 Aralık'ta App Store Connect'ten okundu), `hukuk/00-olgular.md`, `magaza/app-privacy.md`.
Bu dosyaya deneme hesabı, şifre ve inceleme kodu yazılmaz.

## 0. Üretime çıkmadan önceki şartlar

| Şart | Durum |
|---|---|
| Kapalı test: 13 Kasım 2023'ten sonra açılan kişisel hesapta en az 12 testçi, kesintisiz 14 gün; sonra "üretim erişimi" başvurusu (Google yanıtı çoğunlukla 7 gün içinde). Kaynak: https://support.google.com/googleplay/android-developer/answer/14151465 | **Yapılmadı.** Üç uygulama yalnız dahili testte; dahili test bu şarta sayılmaz. Şart her uygulama için ayrı. |
| Hedef API 36 (31 Ağustos 2026'dan beri): https://support.google.com/googleplay/android-developer/answer/11926878 | **Tamam** (27 Aralık 2026, derlenmiş dosyalardan okundu): üçü de 36, 64 bit ve 16 KB sayfa uyumlu; reklam kimliği izni yok. |
| Kod küçültme (R8), 15 Şubat 2027'den itibaren: 10 MB'tan fazla DEX kodu olan uygulamada küçültme, kısaltma ve gizleme ölçülerinin her biri en az %25. Kaynak: https://developer.android.com/distribute/play-policies | **Yapılacak.** Moyo ve Mercek'te yaklaşık 37 MB DEX var, R8 kapalı. Oyun 8 MB, sınırın altında (oyunlarda 50 MB). |
| Yeni telefonda kendiliğinden giriş (Restore Credentials), Nisan 2027'den itibaren; oyunlar kapsam dışı. Kaynak: https://support.google.com/googleplay/android-developer/answer/17492799 | **Yapılacak.** Moyo ve Mercek. |
| Katlanır telefon uyumu ve 3 katlanır ekran görüntüsü, Nisan 2027'den itibaren. Kaynak: https://developer.android.com/blog/posts/google-play-adaptive-quality-standards | **Yapılacak.** Üç uygulamada denenecek; görseller yeni adla birlikte hazırlanır. |
| Paket adı kaydı (30 Eylül 2026'dan beri). Kaynak: https://support.google.com/googleplay/android-developer/answer/16984799 | Google çoğunu kendiliğinden kaydediyor. Play Console ana sayfasında uyarı olup olmadığına bakılacak. |
| Hesap silme web adresi: https://support.google.com/googleplay/android-developer/answer/13327111 | **Hazır** (24 Aralık 2026, parent-app PR 116): https://moyoapp.com.tr/hesap-silme/ açılıyor. Forma girilecek yanıtlar 5. bölümde. |
| Mercek'te satış | Android'de satış yok, düğmeler "Yakında". Metinde ücretli paket anılmaz, başka ödeme yoluna yönlendirilmez. |
| Moyo Oyun mağaza derlemesi (deneme kodları kapalı, yedek kapalı) | Seçenek ana dalda (game-app PR 37, cdff9c31). Kertenkeleli son sürümden "Mağaza sürümü" işaretli derleme yapılacak. |

## 1. Mağaza kaydı

| | Moyo | Moyo Mercek | Moyo Oyun |
|---|---|---|---|
| Paket | `com.parentapp.ebeveyn` | `com.clinicapp.uzman` | `com.gameapp.oyun` |
| Uygulama adı (en çok 30) | Moyo | Moyo Mercek | Moyo Oyun |
| Tür ve kategori (öneri) | Uygulama › Ebeveynlik | Uygulama › İş | Oyun › Macera |
| Ücret, ülke | Ücretsiz, Türkiye | Ücretsiz, Türkiye | Ücretsiz, Türkiye |
| Destek e-postası | destek@moyoapp.com.tr | aynı | aynı |
| Web sitesi | https://moyoapp.com.tr | https://mercek.moyoapp.com.tr | https://moyoapp.com.tr/oyun/ |
| Gizlilik politikası | https://moyoapp.com.tr/yasal/gizlilik | aynı | aynı |
| Görseller | telefon 7, tablet 7, üst görsel | telefon 7, tablet 7, üst görsel (25 Aralık: yeni 6. kare "Raporda değişimi hafta hafta görün") | 24 Aralık seti hazır (telefon 8, tablet 8, üst görsel; ilk karakter kertenkele Seki). Üst görsel: Oguz'un seçtiği 5 numara, 25 Aralık |
| Simge 512 × 512 | `play-ikon-moyo-512.png` | `play-ikon-mercek-512.png` | `play-ikon-oyun-512.png` (Seki, game-app PR 51) |

### Kısa açıklama (en çok 80)

- **Moyo:** Ev rutinlerini siz kurun, Moyo Oyun'da maceraya dönüşsün, onayı siz verin.
- **Moyo Mercek:** Aileyle çalışan uzmanlar için ev programı, davranış takibi ve raporlar.
- **Moyo Oyun:** Ev rutinleri adada maceraya dönüşür; ada, onaylanan her adımla büyür.

### Tam açıklama · Moyo (2619 karakter; App Store ile aynı)

```text
Ev rutinlerini oyunlaştırın: rutinleri ve adımları siz ekleyin, her biri Moyo Oyun'da bir maceraya dönüşsün. Adım yapılınca oyunda "Yaptım" işaretlenir, siz tek dokunuşla onaylarsınız.

Moyo, aile düzenini birlikte kurmanız için bir ebeveyn uygulamasıdır. Ödülleri ve kuralları siz belirlersiniz. Reklam yok, veri satışı yok.

NASIL ÇALIŞIR
1. Çocuğunuzun profilini açın; Moyo Oyun'u onun cihazına kurun ve ekrandaki QR ya da kodla bağlayın.
2. Hazır bir rutin seçin ya da kendi rutininizi yazın; tekrarını, hatırlatma saatini ve İnci karşılığını belirleyin.
3. Adım yapılınca bildirim gelir; onaylayın ya da kısa bir notla yeniden denenmesini isteyin.
4. Onaylanan her adım oyundaki adaya İnci ve Güneş Taşı olarak gider.

NELER YAPABİLİRSİNİZ
• Rutinler ve adımlar: sabah, okul dönüşü, akşam, ev işleri ve hafta sonu için hazır rutinler ya da kendi yazdıklarınız. Her gün, haftanın ya da ayın belirli günlerinde tekrar; hatırlatma saati; onay gereksin mi, siz seçin.
• İnceleme: onaylarken Güneş Taşı sayısını ayarlayabilir, kısa bir not bırakabilirsiniz.
• Ödüller: Güneş Taşı karşılığında verilecek ödülleri siz tanımlarsınız; birlikte bir etkinlik ya da küçük bir ayrıcalık gibi. İstek oyundan gelir, kararı siz verirsiniz; bekleyen istekler Ödül düğmesinde görünür.
• Mesajlar: oyundaki posta kutusuna yazı, fotoğraf, sesli mesaj ve çıkartma gönderin.
• Aile: ikinci ebeveyni davet edin; birden çok çocuğu ayrı ayrı takip edin.

UZMANINIZLA PAYLAŞIM (İSTERSENİZ)
Bir uzmanla çalışıyorsanız, uzmanınızın davetiyle bağlanabilirsiniz. Paylaşmadan önce uzmanın yazdığı adı ve unvanı görürsünüz; Moyo uzmanları doğrulamaz, tanıdığınız uzmanla paylaşın. Hangi çocuğun paylaşılacağını siz seçer, açık rızanızı verirsiniz. İzninizi istediğiniz an geri alabilirsiniz; geri alınınca uzmanın erişimi hemen biter.
Paylaşım sürerken:
• Uzmanınızın önerdiği rutin ve adımlar, ancak siz eklerseniz oyuna gider.
• Uzmanınızın tanımladığı davranışlar için evden olay bildirebilirsiniz.
• Randevularınızı görür, katılım yanıtınızı verir, hatırlatma alırsınız.
• Uzmanınızın gönderdiği raporlar uygulamada saklanır.
Mesajlarınız, İnci hareketleri ve oyun kaydı uzmanla paylaşılmaz. Moyo size uzman önermez, yönlendirme yapmaz.

GÜVEN VE SINIRLAR
• Reklam yok, veri satışı yok; uygulamada üçüncü taraf analiz ya da izleme aracı yok.
• Abonelik ya da uygulama içi satın alma yoktur; bütün özellikler açıktır.
• Hesabınızı ve aile verilerinizi uygulamanın içinden silebilirsiniz.
• Kayıtlar ve göstergeler tanı, zekâ ya da dikkat puanı değildir. Acil durumda 112'yi arayın.

Moyo bir takip aracıdır; sağlık hizmeti sunmaz, tanı koymaz.
```

### Tam açıklama · Moyo Mercek (2459 karakter; App Store metninden ücretli paketler ve cihaz adları çıktı)

Mercek'in ücretli paketi Google Play'de açılırsa buraya abonelik ve yenileme cümlesi eklenir ve Google Play'e göre yazılır (Apple'ın yenileme cümlesi kullanılmaz).

```text
Aileyle çalışan uzmanlar için ev programı aracı: ailenin izinle paylaştığı ev rutinlerini ve evden bildirdiği davranış olaylarını tek yerde görün, aileye rutin önerin, seanslarınızı ve raporlarınızı buradan yönetin.

Psikolog, PDR uzmanı, ergoterapist, dil ve konuşma terapisti, özel eğitim uzmanı, çocuk gelişimci ve BCBA gibi aileyle çalışan uzmanlar için. Aile tarafında Moyo ve Moyo Oyun kullanılır.

NELER YAPABİLİRSİNİZ
• Aile daveti: e-posta, bağlantı ya da kodla. Paylaşım, ebeveyn çocuğunu seçip açık rızasını verince başlar.
• Rutin ve adım önerisi: yaş grubuna uygun hazır rutinler, kendi rutinleriniz ya da tek adım; saat ve günleri siz ayarlarsınız. Ekleme kararı ebeveynindir.
• Ev rutinleri: hangi adımın ne sıklıkla yapıldığını ve zaman içindeki değişimi görün.
• Hedef davranışlar: ad, yön (azaltılacak ya da artırılacak), stratejiler ve kayıt türü (sıklık, ABC ya da süre). Yazarken öneriler çıkar; hiçbiri kendiliğinden uygulanmaz.
• Bildirilen olaylar: aile bu davranışlar için evden olay bildirir; olaylar tabloda ve grafikte görünür.
• Dönemler: yeni bir stratejiye başladığınız günü işaretleyin, öncesini ve sonrasını karşılaştırın.
• Seanslar: takvim, tekrarlayan seans, isteğe bağlı seans ücreti (ödeme uygulama üzerinden alınmaz), kendiliğinden kaydedilen seans notları; aile katılım yanıtını uygulamadan verir.
• Raporlar: Davranış trendi ve Seans öncesi hazırlık; PDF. Raporu uygulamanın içinden aileye gönderin.
• Notlar: aileye görünmeyen, size ve ekibinize ait notlar.
• Örnek aile: gerçek bir aileyi bağlamadan önce bütün ekranları örnek verilerle inceleyin.

RIZA VE GİZLİLİK
Çocuğun verisini yalnız ebeveyn paylaşır ve iznini istediği an geri alır; geri alınınca erişiminiz hemen biter. Aile içi mesajlar, İnci hareketleri ve oyun kaydı sizinle paylaşılmaz. Ailenin ekranlarında bu uygulama Moyo Uzman adıyla görünür. Reklam yok, veri satışı yok, üçüncü taraf izleme yok.

SINIRLAR
Moyo Mercek tanı koymaz, tedavi yerine geçmez; sağlık hizmeti ya da acil durum hizmeti değildir. Grafikler ve raporlar ailenin uygulamada bıraktığı kayıtların özetidir; tanı, zekâ ya da dikkat puanı değildir. Mesleki değerlendirme size aittir. Moyo size aile yönlendirmez.

PLAN
• Ücretsiz plan: 3 aileye kadar, bütün özellikler açık (ekip hesabında kliniğin toplamı).

Moyo bir takip aracıdır; sağlık hizmeti sunmaz, tanı koymaz.

Kullanım Koşulları: https://moyoapp.com.tr/yasal/sozlesme-uzman
Gizlilik: https://moyoapp.com.tr/yasal/gizlilik
```

### Tam açıklama · Moyo Oyun (2200 karakter; App Store ile aynı)

Oyunun son koduyla karşılaştırıldı (game-app ce18b5d4, 24 Aralık): ekranda önce güneş gekosu Seki görünür, çocuk beş arkadaştan birini seçer, ötekiler 3, 10, 20 ve 35 onaylı macerada gelir. App Store açıklaması da aynı metindir. App Store anahtar kelimesindeki "ahtapot" kalabilir, çünkü Okti oyunda duruyor.

```text
Moyo Oyun'da ev rutinleri bir ada macerasına dönüşür. Ebeveynin Moyo'da eklediği her rutin adada bir macera olarak görünür; "Yaptım" işaretlenen adım ebeveyn onaylayınca adaya İnci ve Güneş Taşı olarak döner. Ada büyür, sisli yerler açılır.

Moyo Oyun, ebeveyn uygulaması Moyo ile birlikte çalışır. Reklam ve uygulama içi satın alma yoktur.

ADADA NELER VAR
• Ada arkadaşları: güneş gekosu Seki, ahtapot Okti, orman faresi Çıt, yankı dostu Tını ve tünel kazıcısı Kömür. İlk arkadaş seçilir, ötekiler ebeveynin onayladığı maceralarla adaya gelir. Beslenir, yıkanır, giydirilir, birlikte oyun oynanır.
• Ada: dokunarak gezilen geniş bir ada. Seviyelerle bahçe gibi yeni yerler açılır; yolculuğun sonunda deniz feneri bekler.
• Güneş Taşları: adadaki sisli yerlere ve onarım noktalarına yerleştirilir; adanın kapalı yerleri yeniden açılır.
• Dükkân: yiyecek, kıyafet, şapka, ev eşyası ve süsler. İnci yalnız oyun içinde kullanılır.
• Ev: arkadaşının evi eşyalarla süslenir.
• Mini oyunlar: Ceviz Yakala, Gezegen Koşusu ve Festival Alanı.
• Rutin kartı: sabah ya da akşam rutini adım adım görünür, sıradaki adım öne çıkar. Kırmızı çarpı, geri sayım ya da "kaçırdın" yoktur.
• Posta kutusu: ebeveynden yazı, fotoğraf ve sesli mesaj gelir; yanıt yazıyla ya da çıkartmayla verilir.
• Ödül isteği: ilerleyen seviyelerde, ebeveynin tanımladığı ödüller için oyundan istek gönderilir; kararı ebeveyn verir.
• Sesli okuma: konuşmalar ve ipuçları sesli okunur. Mevsimler gerçek takvimle değişir.

GÜVEN VE GİZLİLİK
• Reklam yok, uygulama içi satın alma yok, üçüncü taraf analiz ya da izleme aracı yok.
• Oyunda e-posta, şifre, konum, fotoğraf ya da ses istenmez. Mesajlaşma yalnız aile içindedir, yabancılarla iletişim yoktur.
• Kamera yalnız Moyo'daki QR kodu okumak için açılır; görüntü saklanmaz.
• Oyun kaydı yedeklenir; cihaz değişince kaldığı yerden sürer.

BİLMENİZ GEREKENLER
• Moyo Oyun için ebeveynin Moyo hesabı gerekir. Bağlantı kodu 15 dakika geçerlidir ve bir kez kullanılır.
• İnci ve Güneş Taşı oyun içi değerlerdir; gerçek para değildir, satın alınamaz, paraya çevrilemez.
• Oyunun temposu, ebeveynin seçtiği yaş grubuna göre ayarlanır.

Moyo Oyun bir oyundur; sağlık hizmeti sunmaz, tanı koymaz.
```

## 2. Uygulama içeriği formları (yanıt taslağı)

| Form | Moyo | Moyo Mercek | Moyo Oyun |
|---|---|---|---|
| Reklam | Yok | Yok | Yok |
| Uygulama erişimi | Kısıtlı: deneme hesabı (Oguz girer) | Kısıtlı: deneme hesabı (Oguz girer) | Kısıtlı: kalıcı inceleme kodu (Oguz girer) |
| Hedef kitle | 18 ve üstü | 18 ve üstü | 6–8 ve 9–12; Aileler politikası geçerli |
| İçerik derecelendirme | Kullanıcılar arası mesaj var (yalnız aile içi) | Kullanıcılar arası mesaj var (uzmandan aileye) | Mesaj var (yalnız kendi ebeveyniyle); şiddet, korku, kumar, satın alma yok. Rastgele öğe sorusu: günlük sandık yalnız görev bitirince açılır, parayla ya da satın alınan bir birimle alınmaz, bu yüzden "satın alınabilen rastgele öğe" yok |
| Reklam kimliği | Kullanılmıyor | Kullanılmıyor | Kullanılmıyor |
| Finansal özellikler | Yok | Yok | Yok |
| Haber, devlet uygulaması | Hayır | Hayır | Hayır |
| Sağlık uygulamaları beyanı | Öneri: sağlık özelliği yok | Öneri: sağlık özelliği yok; App Store'daki "Medical None" ile aynı. **Karar Oguz'da**, avukata sorulabilir | Sağlık özelliği yok |

## 3. Veri güvenliği formu

Üçünde de: aktarımda şifreli **evet**; silme isteği **evet**; veri **paylaşılmıyor** (hizmet sağlayıcıya aktarım ve kullanıcının açık rızayla uzmana gönderdiği kayıtlar Google'ın tanımında "paylaşım" sayılmaz). Amaç: uygulama işlevi; kullanım olaylarında ayrıca analiz.

| Google veri türü | Moyo | Moyo Mercek | Moyo Oyun |
|---|---|---|---|
| Ad | evet | evet (uzmanın adı, davetteki ebeveynin adı) | hayır (adı ebeveyn girer) |
| E-posta | evet | evet | hayır |
| Kullanıcı kimliği | evet | evet | evet (anonim) |
| Telefon numarası | hayır (SMS bayrağı kapalı; açılırsa evet) | hayır | hayır |
| Diğer kişisel bilgi | evet (çocuğun doğum günü ve cinsiyeti, isteğe bağlı) | evet (unvan, klinik) | hayır |
| Uygulama içi mesajlar | evet | evet | evet |
| Fotoğraflar | evet (isteğe bağlı: mesaja eklenen fotoğraf, çocuğun profil fotoğrafı) | hayır | hayır |
| Ses kaydı | evet (isteğe bağlı: sesli mesaj, davranış kaydındaki ses) | hayır | hayır |
| Diğer kullanıcı içeriği | evet | evet (notlar, aileye gönderilen rapor) | evet (oyun kaydı, zor macera yanıtı, haftalık hedef) |
| Uygulama etkileşimleri | evet | evet | evet |
| Tanılama (uygulama bilgileri ve performansı) | hayır (`app_errors` bayrağı açılırsa evet: çökme günlükleri ve tanılama) | hayır (aynı koşul) | evet (açılıştan ilk dokunuşa kadar geçen süre; amaç analiz) |
| Cihaz ya da diğer kimlikler | evet (bildirim anahtarı) | evet (bildirim anahtarı) | evet (bildirim anahtarı) |
| Satın alma geçmişi | hayır | hayır (Android'de satış açılınca evet) | hayır |
| Konum, rehber, sağlık, finans | hayır | hayır | hayır |

## 4. Aileler politikası (Moyo Oyun)

- Reklam ve üçüncü taraf analiz paketi yok, reklam kimliği okunmaz.
- Dış bağlantılar ebeveyn kapısının arkasında; mesajlaşma yalnız çocuğun kendi ebeveyniyle, hesabı ebeveyn açar.
- Bildirim anahtarı yalnız ebeveyn izniyle alınır.
- **Bildirim paketi (27 Aralık 2026):** oyunda yalnız `firebase-messaging` var; Firebase ölçüm paketleri derlemeden dışlanmış, mağaza ayarlı pakette `AD_ID` izni yok (Oyun penceresi). Kural, çocuklara yönelik uygulamada yalnız bu tür uygulamalar için onaylı paketleri kabul ediyor ve kullanım şartı bunu yasaklayanları örnek veriyor (https://support.google.com/googleplay/android-developer/answer/9893335). Firebase ve Google API şartlarında böyle bir yasak bulunmadı; açık bir onay cümlesi de bulunmadı. Paket Firebase kurulum kimliği üretir, bu yüzden 3. bölümde "Cihaz ya da diğer kimlikler" **evet** kalır (https://support.google.com/googleplay/android-developer/answer/10787469).

## 5. Hesap silme (canlı: https://moyoapp.com.tr/hesap-silme/)

Sayfanın metni parent-app deposundadır, burada kopyası tutulmaz. Aşağısı Play Console › Veri güvenliği formundaki hesap ve silme sorularının yanıtıdır; 24 Aralık 2026'da canlı sayfadan okundu.

| Soru | Moyo | Moyo Mercek | Moyo Oyun |
|---|---|---|---|
| Hesap oluşturma yolu | E-posta ve şifre; Google ya da Apple ile giriş | E-posta ve şifre; Google ya da Apple ile giriş | Uygulamada hesap açılmaz; Moyo'dan alınan kodla girilir |
| Hesap silme adresi | https://moyoapp.com.tr/hesap-silme/ | https://moyoapp.com.tr/hesap-silme/ | Hesap yok; istenirse aynı adres |
| Uygulama içi yol | Aile › Hesap › Hesabımı sil (SİL yazılır, yeniden giriş istenir) | Hesap sayfasının en altı › Hesabı sil (yeniden giriş istenir) | Yok; aile silinince oyun kaydı da silinir |
| Hesabı silmeden bazı verileri silme isteği | Evet: bir çocuğun profili ya da oyun kaydı için aynı sayfadaki yoldan yazılır | Sayfada ayrı bir yol yazmıyor; formu doldurmadan önce karar verilir | Evet: aynı sayfadaki yoldan |

**Uygulamaya giremeyen kullanıcı:** kayıtlı adresinden destek@moyoapp.com.tr'ye "KVKK başvurusu: hesap silme" konusuyla yazar ya da destek formunda "Kişisel verilerim (KVKK)" konusunu seçer; en geç 30 gün içinde sonuçlanır.

**Silinenler:** ailede başka ebeveyn yoksa hesap, aile, çocuk profilleri ve bütün kayıtları; varsa yalnız kişinin hesabı. Mercek'te tek başına çalışan uzmanın hesabı ve kliniği; ekipte başka uzman varsa yalnız kişinin hesabı.

**Saklananlar:** yedekler en geç 30 gün; trafik kaydı 1 yıl; abonelik ve ödeme kayıtları (varsa) 10 yıl; ekip işlemleri kaydı 5 yıl; KVKK başvuruları kapandıktan sonra 3 yıl; destek talepleri 2 yıl.
