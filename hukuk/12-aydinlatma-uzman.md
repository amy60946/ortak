# Moyo Mercek Uzman Aydınlatma Metni
| Anahtar | aydinlatma-uzman | Sürüm | v6 | Durum | Taslak (25 Aralık 2026; panelde analiz ve destek, hukuk_notlari AD; yayımlanmadı; v5 taslağı önce yayımlanır |
| Nerede | Moyo Mercek (eski ClinicApp; iPhone, iPad + web): kayıt ekranında onay düğmesinden önce bağlantı (aydınlatma için onay kutusu yoktur, yalnız gösterildiği kaydedilir); Hesap › Yasal ve gizlilik; herkese açık adres (`legal` sunucu işlevi, alan adı: `moyoapp.com.tr`) | Dayanak | KVKK md. 3, 4, 5, 8, 9, 10, 11, 12, 13, 14; Aydınlatma Yükümlülüğünün Yerine Getirilmesinde Uyulacak Usul ve Esaslar Hakkında Tebliğ; Veri Sorumlusuna Başvuru Usul ve Esasları Hakkında Tebliğ; Kişisel Verilerin Silinmesi, Yok Edilmesi veya Anonim Hale Getirilmesi Hakkında Yönetmelik |

> Taslak, 27 Ekim 2026. Olgular: `hukuk/00-olgular.md`. Sözleşme: `22-uzman-hizmet-sozlesmesi.md`. Hukuki görüş değildir.
> 24 Aralık 2026 (v6 paketi, `hukuk_notlari` AB, kod karşılaştırması): 4.1'e seans ücreti ve aileye gönderilen raporlar; saklama tablosunda raporların ailede kalması; 4.5 RevenueCat satırına klinik kimliği ve cihaz bilgisi.
> 20 Kasım 2026: 14 Kasım kararları, çekirdek maddeler, Moyo adları, deneme 14 gün (sürüm v1 kaldı).
> 20 Kasım 2026 (ikinci tur, kullanıcının avukat sorularına yanıtları): uzman kayıtlarında rol (Kısaca, 1.3-a), Moyo/Platform tanımı (1.2), genel ilke (1.5), belge incelemesi çıktı (Kısaca, 2, 3, 4; 6. bölüm "Kimliğiniz ve unvanınız" oldu), ailelerle ilgili kayıtlarınız (7), saklama süreleri dolduruldu (7).
> 23 Kasım 2026: ebeveyn eğitimi ve kısa ebeveyn dersleri lansmanda kapalı (kullanıcı kararı; bayrak `parent_training`); 1.3-a, 1.3-b ve 7'den çıkarıldı, özgün metin `hukuk/ek-ebeveyn-egitimi.md` (sürüm v1 kaldı).
> 7 Aralık 2026: ücretsiz planlar (`migrations/20261201120000_free_plans.sql`, uygulandı 7 Aralık 2026; `hukuk_notlari.md` U): deneme kalktı; ücretsiz plan 3 aile, Pro / Klinik, kilitli aile. 2.1 Üyelik satırı, 7. bölüm aile kayıtları maddesi. Sürüm v1 kaldı.
> 10 Aralık 2026: v2 taslağı (KVKK İlke Kararı 2026/347, Apple 5.1.1, olgu denetimi; değişiklik listesi hukuk/surumler/degisiklikler-2026-12-10/). Yayımlanmadı.
> 12 Aralık 2026: v2 son taslak (araştırma hukuk/surumler/arastirma-2026-12-12.md; Android sürümü için Google, açmadan silmede doğrulama iletisi, cihazda kalanlar, "Hesap" yolu; değişiklik listesi hukuk/surumler/degisiklikler-2026-12-12/). Sürüm v2 kaldı. Yayımlanmadı.
> 14 Aralık 2026: Expo yolu kaldırıldı (4.5) (değişiklik listesi hukuk/surumler/degisiklikler-2026-12-14/). Sürüm v2 kaldı. Yayımlanmadı.
> 23 Aralık 2026: v4 toplu güncelleme taslağı (hukuk_notlari Y; akislar 33): Google ve Apple ile giriş: 2.1, 2. bölüm tablosu, 4.5 sağlayıcı satırları. Danışana ait bilgi sağlayıcılara gitmez. Yayımlanmadı; Oguz onayı bekler.
> 28 Aralık 2026: son hizalama (rapor 2026-12-28): takvim ekleri (çalışma saatleri, odalar, takvim aktarımı, dış takvim) Moyo Mercek'ten koddan çıktığı için Kısaca, 2.1, 2.2, 3. tablo, 4.2 ve 7. tablodan çıktı; 1.3-a'dan takip planı; 4.4'te "Uzmanınızın yorumu" çıktı; Kısaca ve 4.8'e otomatik açıklamalar cümlesi (T28); avukata not 6 ve 13 kapandı.
> 28 Aralık 2026 (ikinci tur): uzman kayıtları aile ya da çocuk silinince 30 gün salt okunur kalır, uzmana bildirim, notların dökümü (Oguz, son rapor Karar 5); ürün değişikliği tamamlanmadan bu metin yayımlanmaz.
> 28 Aralık 2026 (üçüncü tur): isteğe bağlı iki adımlı doğrulama, otomatik kilit ve uzman erişim kaydı (Oguz, son rapor Karar 4; `sozlesme/uzman-guvenligi.md`): Kısaca, 2.1 hesap güvenliği ve yeni erişim kaydı satırı, 3. tablo güvenlik satırı, 4.4, 7. tablo. Sunucu ve ekranlar yayımlanmadan bu metin yayımlanmaz. 7. bölümde imha süresi `42` ile eşitlendi (en geç 3 ay; T40).

## Kısaca

- **Kim:** Moyo Mercek'i İşleten işletir (1.1). Sizin (uzmanın) hesap verileriniz için veri sorumlusu biziz. Ailelerle çalışırken girdiğiniz kayıtlarda veri sorumlusu sizsiniz (ya da kliniğiniz), biz veri işleyeniz; ayrıntı **Veri İşleme Eki**'nde.
- **Ne topluyoruz:** adınız, unvanınız, e-postanız, klinik adınız, çalıştığınız klinikler ve ekip rolünüz; üyelik bilgisi; karşılama anketi yanıtlarınız; içerik barındırmayan kullanım kayıtları; bir çocuğun kaydını açtığınızı, dışa aktardığınızı ya da değiştirdiğinizi gösteren erişim kaydı.
- **Neden:** hesabınızı açmak ve hizmeti sunmak, ailelere ve ekibinize kim olduğunuzu göstermek, üyeliğinizi yürütmek, güvenliği sağlamak ve ürünü kimliksiz toplamlarla geliştirmek.
- **Aileler ne görür:** adınız, unvanınız, klinik adınız; aileye gösterilmesini seçtiğiniz randevular. Davet e-postasında gönderen adınız görünür; aile yanıtlarsa yanıt e-posta adresinize gelir.
- **Yapmadıklarımız:** verinizi satmayız; reklam göstermeyiz; üçüncü taraf analiz ya da izleme aracı kullanmayız; verinizi yapay zekâ hizmetine göndermeyiz. Raporlardaki otomatik açıklamalar önceden belirlenmiş kurallarla üretilir; kişisel verilerinizi bir üretken yapay zekâ hizmetine göndermeyiz.
- **Sunucular:** verileriniz yurt dışındaki sunucularda tutulabilir; aktarım KVKK md. 9'daki usulle yapılır.
- **Haklarınız:** KVKK md. 11'deki haklarınızı uygulama içinden ya da `destek@moyoapp.com.tr` adresinden (konu: "KVKK başvurusu") kullanabilirsiniz; en geç 30 gün içinde ücretsiz yanıt veririz. Hesabınızı uygulama içinden silebilirsiniz; uygulamayı açamıyorsanız silmeyi e-postayla da isteyebilirsiniz (9.5).
- **Bu metin bilgilendirme içindir:** sizden onay ya da kabul istemez. Kullanım şartları Uzman Hizmet Sözleşmesi'ndedir ve orada ayrıca kabul edilir.

---

## 1. Veri sorumlusu ve bu metnin kapsamı

1.1. Kişisel verileriniz, veri sorumlusu sıfatıyla Moyo'yu işleten gerçek kişi `[AD SOYAD]` ("İşleten", "Platform", "biz"; Gizlilik Politikası 1. bölüm) tarafından işlenir. Adres: `[ADRES]`. MERSİS/VKN: `[MERSİS/VKN]`. İletişim: `destek@moyoapp.com.tr` (bütün konular; kişisel veri başvurularında konu: "KVKK başvurusu").

1.2. Platform; çocuklar için Moyo Oyun, ebeveynler için Moyo Ebeveyn ve uzmanlar için Moyo Mercek uygulamalarını işletir. "Moyo" ya da "Platform": İşleten tarafından işletilen uygulamaların (Moyo Ebeveyn, Moyo Oyun, Moyo Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer. Bu metinde Platforma yüklenen hak ve yükümlülükler, veri sorumlusu olarak onu işleten kişiye aittir. Bu metin, **Moyo Mercek hesabı açan uzmanların ve klinik ekip üyelerinin kendi kişisel verilerini** kapsar.

1.3. Bu metnin kapsamı dışında kalanlar:
   - a) **Uzman kayıtları** (ailelerle çalışırken yazdığınız notlar, hedefler, değerlendirmeler, rutin ve adım önerileri, hedef davranışlar, seans kayıtları, etiketler ve davet formuna girdiğiniz ebeveyn ve çocuk bilgileri): Bu kayıtlarda veri sorumlusu siz (ya da kliniğiniz), Platform veri işleyendir; rollerimiz ve yükümlülüklerimiz **Veri İşleme Eki**'nde (`veri-isleme-eki`) düzenlenir. Bu kayıtları kendi beyanınızla ve kendi sorumluluğunuzda girersiniz; Moyo içeriği denetlemez, doğrulamaz, bunun için sorumluluk ya da yükümlülük üstlenmez.
   - b) **Aile verisi** (ebeveynin Moyo Ebeveyn'de oluşturduğu rutinler ve adımlar, tamamlamalar, davranış kayıtları ve olayları gibi veriler): Bunlar ebeveyn aydınlatma metnine tabidir; siz bu verileri yalnız ebeveynin açık rızasıyla ve paylaşım sürdükçe görürsünüz.

1.4. Bu metinde "Uzman" Moyo Mercek hesabı açan gerçek kişiyi, "Klinik" uzmanın Moyo Mercek'te çalıştığı alanı (kendi bireysel hesabı ya da bir kliniğin ekip hesabı; bir uzman birden çok klinikte çalışabilir), "Klinik sahibi" kliniği kuran ya da sahipliği devralan uzmanı, "Ekip üyesi" klinik sahibinin ekibe katılma isteğini kabul ederek kliniğe katılan uzmanı anlatır. Aile: uzmanın Moyo Mercek'te birlikte çalıştığı ebeveyn ve çocuk.

1.5. **Genel ilke.** Moyo, kullanıcıların kendi kayıtlarını tutması ve isterse paylaşması için bir araç sunar. Moyo; ebeveyn, çocuk ve uzman arasındaki ilişkinin, kullanıcıların girdiği kayıtların ve bu kayıtlara dayanarak verilen kararların tarafı değildir ve bunlar için bir sorumluluk ya da yükümlülük üstlenmez. Bu ilke yasanın izin verdiği en geniş ölçüde geçerlidir; kast, ağır kusur, tüketicinin vazgeçilemez hakları ve kişisel verilerin korunmasına ilişkin kanuni yükümlülükler saklıdır. Her kullanıcı kendi girdiği kayıttan sorumludur.

## 2. İşlediğimiz kişisel veriler ve toplama yöntemi

2.1. Aşağıdaki verileri, siz Moyo Mercek'e (iPhone, iPad ya da web) girdiğinizde ve uygulamayı kullandıkça otomatik yollarla; üyelik bilgisini ayrıca Apple'dan (Android sürümünde Google Play'den) ve RevenueCat'ten gelen bildirimlerle topluyoruz. Google ya da Apple ile girmeyi seçerseniz ad, e-posta ve hesap kimliğinizi o sağlayıcıdan alırız.

| Kategori | Veriler | Nereden |
|---|---|---|
| Kimlik | Ad soyad, unvan; Google ya da Apple ile girerseniz sağlayıcının verdiği hesap kimliği (Google profil fotoğrafının adresini de gönderir, kullanmayız) | Kayıt ve profil ekranı; siz seçerseniz Google ya da Apple (Apple yalnız iPhone ve iPad'de) |
| İletişim | E-posta adresi (Apple ile girişte isterseniz Apple'ın verdiği gizli iletme adresi) | Kayıt ekranı; siz seçerseniz Google ya da Apple |
| Mesleki bilgi | Klinik adı, çalışma biçimi (bireysel / klinik), çalıştığınız klinikler ve her birindeki rolünüz (sahip / üye), kliniğe katılma tarihi, sizi ekibe ekleyen uzmanın adı, kişisel kodunuz ve ekibe katılma istekleri, size atanan ya da sorumlusu olduğunuz aileler | Kayıt, ekip istekleri, klinik sahibinin atamaları |
| Hesap güvenliği | Şifre (yalnız kimlik doğrulama sağlayıcısında, geri çevrilemez biçimde özetlenmiş; biz göremeyiz), oturum bilgileri, kod deneme kayıtları (IP adresi dahil). İki adımlı doğrulamayı açarsanız doğrulama uygulamanızın kaydı (kimlik doğrulama sağlayıcısında) ve kurtarma kodlarınızın yalnız geri çevrilemez özeti. Otomatik kilidi yüz ya da parmak iziyle açarsanız bu bilgi cihazınızda kalır, bize gelmez | Giriş, kod ve Hesap › Güvenlik ekranları |
| Erişim kaydı | Bir çocuğun dosyasını açtığınız, rapor ya da ilerleme notunu yazdırdığınız, PDF olarak kaydettiğiniz ya da kopyaladığınız ve uzman kayıtlarında ekleme, değiştirme ya da silme yaptığınız an; hangi çocuk ve klinik, hangi işlem, cihaz türü. Ad, not ya da davranış metni yazılmaz | Moyo Mercek, otomatik |
| Karşılama anketi | Mesleğiniz, ailelerle çalışırken zorlandığınız alanlar, işinize yarayacak özellikler, Moyo Mercek'e geliş nedeniniz (yalnız klinik sahibine sorulur); anketi ya da bir adımını geçtiyseniz bu bilgi | İlk girişte bir kez gösterilen anket ekranı; her adım "Geç" ile atlanabilir |
| Üyelik | Plan (ücretsiz plan, Pro ya da Klinik), klinikteki aile sayısı ve kilitli aileler, dönem (aylık / yıllık), dönem sonu, otomatik yenileme durumu, mağaza işlem kimliği, ödeme olayları; RevenueCat'te hesabınıza bağlı rastgele kullanıcı kimliği. **Kart bilginiz bizde değil, Apple'dadır.** | Moyo Mercek üyelik ekranı, Apple, RevenueCat |
| Bildirim | Cihazınızın bildirim jetonu, size gönderilen bildirimler ve okunma bilgisi | Moyo Mercek (iPhone, iPad) |
| Kullanım kayıtları | Uygulamayı açtığınız günler, oturum sayısı, uygulama sürümü, platform, kullandığınız ekran ve özelliklerin olay adları (serbest metin ve içerik yazılmaz) | Moyo Mercek, otomatik |
| Hata kayıtları | Bir ekran hata verirse hatanın türü, ekran adı, uygulama sürümü, platform ve işletim sisteminin ana sürümü; sizinle ilişkilendirilmez, hesap ya da cihaz kimliği, IP adresi ve hatanın yazılı mesajı yazılmaz; bağlantı yoksa gönderilene kadar cihazda kısa süre bekleyebilir | Moyo Mercek, otomatik |
| Destek ve denetim | Destek yazışmalarınız; yetkili ekibimizin hesabınızda yaptığı işlemlerin denetim kaydı (kim, ne, ne zaman, hangi gerekçeyle) | Destek kanalları, yönetim paneli |
| Yazar bilgisi | Uzman kayıtlarından hangisini sizin yazdığınız | Moyo Mercek, otomatik |

2.2. Sizden **özel nitelikli kişisel veri** (ör. kendi sağlık veriniz) ya da T.C. kimlik numaranızı istemeyiz.

## 3. Amaçlar ve hukuki sebepler (KVKK md. 5)

| Amaç | İşlenen veriler | Hukuki sebep (öneri) |
|---|---|---|
| Hesabınızı açmak, giriş yapmanızı sağlamak, kliniğinizi ve ekibinizi yönetmek | Kimlik, iletişim, mesleki bilgi, hesap güvenliği | Sözleşmenin kurulması ve ifası (md. 5/2-c) |
| Ailelere ve ekip arkadaşlarınıza kim olduğunuzu göstermek (davet önizlemesi, Moyo Ebeveyn'de "Uzmanım", davet açılış sayfası, ekip ekranı, ekibe katılma isteği) | Ad, unvan, klinik adı, ekip rolü | Sözleşmenin ifası (md. 5/2-c) |
| Aile davetini sizin adınıza e-postayla iletmek | Ad, unvan, klinik adı, e-posta adresiniz (yanıt adresi olarak) | Sözleşmenin ifası (md. 5/2-c) |
| Üyeliği yürütmek, ödemeyi doğrulamak, ödeme kayıtlarını tutmak | Üyelik verileri | Sözleşmenin ifası (md. 5/2-c); kanuni yükümlülük (md. 5/2-ç; vergi ve ticaret mevzuatı) |
| Hizmet bildirimleri göndermek (ör. davetin açılması ya da kabulü, ekibe katılma isteği, size aile atanması) | Kimlik, bildirim | Sözleşmenin ifası (md. 5/2-c) |
| Takviminizi ve seanslarınızı göstermek, çakışmaları denetlemek | Mesleki bilgi | Sözleşmenin ifası (md. 5/2-c) |
| Güvenlik ve kötüye kullanımın önlenmesi (kod deneme sınırı, e-posta gönderim sınırı, hesabın askıya alınması, denetim kaydı, isteğe bağlı iki adımlı doğrulama, otomatik kilit, çocuk kayıtlarına erişimin kaydı) | Hesap güvenliği, kullanım, denetim ve erişim kayıtları | Meşru menfaat (md. 5/2-f); veri güvenliği yükümlülüğü (md. 5/2-ç, md. 12) |
| Destek taleplerinizi yanıtlamak | Kimlik, iletişim, destek yazışmaları, ilgili hesap bilgileri | Sözleşmenin ifası (md. 5/2-c); meşru menfaat (md. 5/2-f) |
| Size uygun ilk adımı önermek; hizmetin işleyişini ölçmek, hataları bulmak, ürünü geliştirmek (kimliksiz toplamlarla) | Kullanım kayıtları, sizinle ilişkilendirilmeyen hata kayıtları, üyelik kayıtları (yalnız sayı), karşılama anketi yanıtları | Meşru menfaat (md. 5/2-f). Anket ilk girişte bir kez sorulur ve her adımı atlanabilir; yanıtlar yönetim ekranında yalnız toplam sayı olarak görünür |
| Hukuki uyuşmazlıklarda hakların korunması; yetkili mercilerin usulüne uygun taleplerinin karşılanması | İlgili veriler, taleple sınırlı | Bir hakkın tesisi, kullanılması veya korunması (md. 5/2-e); kanuni yükümlülük (md. 5/2-ç) |

## 4. Verileriniz kimlere, hangi amaçla aktarılır

4.1. **Ailelere görünen bilgiler.** Sizin davet ettiğiniz ya da sizinle paylaşım yapan ebeveynler Moyo Ebeveyn'de (orada uzman ürününün adı Moyo Uzman'dır) şunları görür: adınız, unvanınız, klinik adınız (bireysel hesapta yalnız unvanınız ve adınız). Moyo uzman hakkında bir doğrulama ya da yetki beyanı göstermez. Aileye gösterilmesini seçtiğiniz randevularda gün, saat, süre, tür, yer, girdiyseniz seans ücreti ve adınız görünür. Aileye gönderdiğiniz raporlar, notunuz ve gönderim anındaki adınız ve unvanınızla birlikte ailenin uygulamasında durur. Davet e-postasında gönderen adı olarak adınız ve Moyo adı, metinde unvanınız ve klinik adınız yer alır; aile bu e-postayı yanıtlarsa yanıt sizin e-posta adresinize gider ve aile adresinizi görür. Ebeveyn, kendi Moyo Ebeveyn ekranında daha önce çalıştığı uzmanların adlarını görmeye devam edebilir. Bu aktarımın amacı, ebeveynin çocuğunun verisini kiminle paylaştığını bilerek karar vermesidir (md. 5/2-c, md. 8).

4.2. **Ekibinize görünen bilgiler.** Aynı klinikteki uzmanlar adınızı, unvanınızı ve ekip rolünüzü görür. Klinik sahibi; ekip üyelerinin katılma tarihini, kimin eklediğini, ekip üyelerinin gönderdiği aile davetlerini ve bunların durumunu görür. Sizi ekibine eklemek isteyen klinik sahibi, kişisel kodunuzu yazınca adınızı ve unvanınızı görür. Birden çok klinikte çalışıyorsanız, bir kliniğin sahibi başka yerlerdeki seans saatlerinizi o kliniğin takviminde yalnız "dolu" olarak görür (öteki klinik ve aile bilgisi olmadan). Karşılama anketi yanıtlarınız ekibinize ve ailelere **görünmez**.

4.3. **Sonraki uzmana aktarılmayan bilgiler.** Bir ebeveyn çocuğunun takibini başka bir uzmana taşıdığında ve açıkça izin verdiğinde, sizin yazdığınız uzman kayıtları sonraki uzmana salt okunur olarak açılabilir (Uzman Hizmet Sözleşmesi ve Veri İşleme Eki). Bu durumda **adınız, unvanınız, klinik adınız, iletişim ve kimlik bilgileriniz sonraki uzmana aktarılmaz**; sonraki uzman yalnız "Önceki uzman 1" gibi bir sıra adı ve dönemi (ay olarak) görür. Kayıt metinlerinde geçen klinik ve uzman adları ile e-posta ve telefon bilgileri otomatik olarak gizlenir. Bu gizleme en iyi çabayla yapılır; yazım hatalı ya da kısaltılmış adlar yakalanamayabilir. Bu nedenle serbest metin alanlarına kendinizin ya da başkalarının kimlik bilgisini yazmamanızı rica ederiz.

4.4. **Platformun yetkili ekibi.** Yetkili ekip üyelerimiz; yalnız destek talebinizi yanıtlamak, güvenlik ve kötüye kullanım incelemesi, üyelik ve ödeme sorunları ve kanuni yükümlülükler için hesap bilgilerinize, üyelik durumunuza ve kullanım sayılarınıza erişebilir. Erişim iki adımlı doğrulamayla ve rolle sınırlıdır, her değişiklik gerekçe yazılarak yapılır ve silinemez bir denetim kaydına geçer. Notlarınız, seans kayıtlarınız ve aileye gönderdiğiniz rapora kendi yazdığınız not ("Uzmanınızın notu") yönetim ve destek ekranlarında **gösterilmez**; ekibimiz bunları açmaz ve düzeltmez. Ekibimizin en yetkili rolü, sizin ya da ailenin destek talebini çözmek, hizmetin düzgün çalışması için bildirilen ya da sistemin bulduğu bir hatayı gidermek, güvenlik ya da kötüye kullanım incelemesi ve kanuni yükümlülük için, Uzman Hizmet Sözleşmesi 13.4-ç ve Veri İşleme Eki 6.1-f'deki talimatınızla ve gerekçe yazarak, aileye gönderdiğiniz bir raporun ailenin kayıtlarından üretilen kısmına (sayılar, tablolar ve grafikler) bakabilir; rapor değiştirilmez. Her açılış silinemez bir kayda geçer ve 3 yıl saklanır; istediğinizde açılışların listesini size veririz. Ebeveynin isteğiyle kayıtlarınız değiştirilmez, bu tür istekleri size iletiriz. Erişim kaydı (2.1) size ve ailelere uygulamada gösterilmez; ekibimizin en yetkili rolü bu kayda yalnız güvenlik ve kötüye kullanım incelemesi, veri ihlali, ilgili kişi başvurusu ve kanuni yükümlülük için, gerekçe yazarak bakar ve bu bakış da denetim kaydına geçer.
4.5. **Hizmet sağlayıcılar (alt işleyenler).** Hizmeti sunmak için, bizim adımıza ve talimatımızla çalışan aşağıdaki sağlayıcılara gereken ölçüde veri aktarırız. Güncel liste ayrıca yayımlanır (`41-alt-isleyenler.md`, herkese açık "Alt İşleyenler" sayfası).

| Sağlayıcı | Ne için | Hangi verileriniz | Konum |
|---|---|---|---|
| Supabase | Veritabanı, kimlik doğrulama, dosya depolama, sunucu işlevleri | Bu metindeki bütün veriler | Frankfurt, Almanya; AB bölgesi |
| Apple | App Store (üyelik satışı; satıcı Apple'dır), bildirim gönderimi (APNs) | Üyelik işlemleri, bildirim jetonu ve bildirim metni | ABD / AB |
| Google | Android sürümünde: bildirim gönderimi (Firebase Cloud Messaging; Firebase Analytics kullanılmaz) ve Google Play'de üyelik satışı (Google Play Faturalandırma; satıcı Google'dır) | Bildirim jetonu ve bildirim metni; üyelik işlemleri | Küresel |
| RevenueCat | Üyelik durumunun doğrulanması (App Store ve, Android sürümünde, Google Play) | Rastgele kullanıcı kimliği, klinik kimliği, satın alma kayıtları, cihaz ve işletim sistemi bilgisi | ABD |
| Resend | İşlem e-postaları (hesap e-postaları: doğrulama, şifre sıfırlama, e-posta değişikliği; sizin adınıza aile daveti; bu e-postalar açıksa üyelik bildirimleri: başlama, plan değişikliği, yıllık üyelikte yenileme öncesi hatırlatma, yenileme, ödeme sorunu, sona erme, iade) ve destek yazışmalarına giden yanıtlar | E-posta adresiniz, adınız, unvanınız, klinik adınız, üyelik bildirimlerinde üyelik bilgileri (paket, tutar, tarihler), e-posta içeriği | ABD / AB |
| Cloudflare | Yönetim panelinin ve Moyo Mercek web sürümünün sayfalarının barındırılması; destek@ adresine gelen e-postaların alınıp destek kaydına iletilmesi (e-posta orada saklanmaz) | Yetkili ekibin ekranına gelen hesap ve üyelik bilgileri; web sürümünü açtığınızda bağlantı kayıtları (IP adresi, tarayıcı bilgisi); destek e-postasının gönderen adresi, konusu ve içeriği | Küresel |
| Google (Gmail SMTP) — yalnız test dönemi | Test e-postaları | E-posta adresi, e-posta içeriği | ABD |

Bu sağlayıcılar verilerinizi yalnız bu hizmetler için işler, kendi amaçlarıyla kullanmaz. Verinizi paylaştığımız bu sağlayıcılar, verinizi bu metinde anlattığımız korumayla aynı ya da ona eşdeğer bir düzeyde korumakla yükümlüdür; bunu her biriyle yaptığımız sözleşme (veri işleme ve gizlilik şartları) güvence altına alır. Alıcı grupları: barındırma ve veritabanı hizmeti, uygulama mağazası ve bildirim hizmeti, üyelik doğrulama hizmeti, e-posta hizmeti, barındırma ve e-posta yönlendirme hizmeti.

**Google ya da Apple ile giriş (siz seçerseniz).** Düğmeye dokununca o şirketin kendi giriş ekranı açılır. Girişte Google ve Apple, sizin onlardaki hesabınız bakımından bağımsız veri sorumlusudur (yukarıdaki tabloda değildir); orada verdiğiniz bilgiler ve hangi uygulamaya girdiğiniz bilgisi onların gizlilik koşullarına tabidir. Bize ad, e-posta ve hesap kimliği gelir; Google profil fotoğrafınızın adresini de gönderir, onu kullanmayız. Giriş sırasında onlara danışanlarınıza, ailelere ya da notlarınıza ait bilgi göndermeyiz.

4.6. **Yetkili merciler.** Mahkeme, savcılık ya da yetkili kamu kurumunun usulüne uygun talebi hâlinde verileriniz, talep kapsamıyla sınırlı olarak bu mercilere aktarılabilir; kanunen yasak değilse sizi bilgilendiririz (md. 5/2-ç, md. 8). Gerçeğe aykırı beyan ya da kötüye kullanım hâlinde ilgili kayıtlar yetkili mercilerle paylaşılabilir (Uzman Hizmet Sözleşmesi).

4.7. **İşletme devri.** Platformun birleşmesi, devri ya da varlık satışı hâlinde verileriniz, aynı amaçlarla ve aynı koruma düzeyiyle devralan tarafa aktarılabilir; sizi önceden bilgilendiririz ve hesabınızı silme hakkınız saklıdır.

4.8. **Yapmadıklarımız.** Verilerinizi satmayız, kiralamayız; reklam ağlarıyla paylaşmayız; profil çıkarıp pazarlama yapmayız; Moyo Mercek'te üçüncü taraf analiz ya da izleme aracı kullanmayız (tanıtım sitelerimizde ölçüm aracı yalnız çerez bandında onay verirseniz yüklenir; Tanıtım Siteleri Çerez Politikası); verilerinizi yapay zekâ hizmetine göndermeyiz. Raporlardaki otomatik açıklamalar önceden belirlenmiş kurallarla üretilir; kişisel verilerinizi bir üretken yapay zekâ hizmetine göndermeyiz.

## 5. Yurt dışına aktarım

5.1. Hizmet sağlayıcılarımızın sunucuları yurt dışında bulunabilir (madde 4.5'teki "Konum" sütunu). Aktarımın amacı yalnız hizmeti çalıştırmaktır (veritabanı, depolama, e-posta, ödeme, bildirim). Veritabanımızın bulunduğu bölge: Frankfurt, Almanya; AB bölgesi.

5.2. Aktarımda her sağlayıcının veri işleme sözleşmesindeki güvencelere dayanırız; sözleşmelerin bağlantıları Hizmet Sağlayıcılar listesindedir. Aktarılan ülke için Kurul'un yeterlilik kararı ya da sağlayıcıyla imzalanmış Kurul standart sözleşmesi bulunduğunda ona dayanır, standart sözleşmeyi imzadan sonra 5 iş günü içinde Kurul'a bildiririz. Google ya da Apple ile girmeyi seçtiğinizde giriş, sizin o şirketteki hesabınızla ve o şirketin koşullarıyla yapılır; bu adımda verinizi biz aktarmayız, o şirket bize yalnız giriş bilgilerini (ad, e-posta, hesap kimliği; Google ayrıca profil fotoğrafı adresini, onu kullanmayız) iletir.

## 6. Kimliğiniz ve unvanınız

6.1. Moyo uzmanın kimliğini, mesleki unvanını ya da meslek icra yetkisini doğrulamaz ve bunun için belge istemez. Ailelere yalnız sizin beyan ettiğiniz ad, unvan ve klinik adı gösterilir; Moyo bunlar hakkında bir doğrulama ya da yetki beyanı vermez. Bilgilerin doğruluğu sizin beyanınızdır ve sorumluluğunuzdadır (Uzman Hizmet Sözleşmesi).

## 7. Saklama süreleri

| Veri | Süre |
|---|---|
| Hesap, profil, klinik ve ekip bilgileri | Hesabınız silinene kadar; silmede derhal silinir. Ekipte başka uzman varsa klinik kalır, sahiplik en eski üyeye geçer. Aileye gönderdiğiniz raporlar (gönderim anındaki ad ve unvanla) aile silinene kadar ailede kalır. |
| Karşılama anketi yanıtları | Hesabınız silinene kadar |
| Kod deneme kayıtları (IP dahil) | 15 dakika – 1 gün |
| Kullanım kayıtları | 25 ay; sonra yalnız kimliksiz toplam |
| Hata kayıtları (kimliksiz) | En çok 90 gün |
| Bildirim kayıtları | 12 ay; isterseniz daha önce silersiniz |
| Denetim kaydı | 5 yıl; silinen kullanıcının e-postası kayda yazılmaz |
| Erişim kaydı | 5 yıl; hesabınız ya da çocuk silinse de süre dolana kadar kimlik numarasıyla kalır |
| İki adımlı doğrulama kaydı ve kurtarma kodlarının özeti | Doğrulamayı kapatana ya da hesabınızı silene kadar; kodları yenileyince eskileri silinir |
| Üyelik ve ödeme olayları | 10 yıl (vergi ve ticaret mevzuatındaki süre) |
| KVKK başvuruları | Başvuru kapandıktan sonra 3 yıl |
| Destek talepleri | Talep kapandıktan sonra 2 yıl |
| Raporlarınıza destek açılışlarının kaydı (önceden verdiğiniz izinler ve düzeltme kayıtları dahil) | 3 yıl; kayıt ya da klinik silinince düzeltmenin eski ve yeni değeri boşaltılır |

Süresi dolan veriler Kişisel Verilerin Silinmesi, Yok Edilmesi veya Anonim Hale Getirilmesi Hakkında Yönetmelik'e göre, silme yükümlülüğünün doğduğu tarihten itibaren en geç 3 ay içinde silinir, yok edilir ya da anonim hâle getirilir (çoğunu her gece çalışan otomatik silme yapar; üç ayda bir elle gözden geçirilir). Hesap silindikten sonra yalnız kanunen saklanması gereken kayıtlar ve değiştirilemez denetim kaydı, sizi doğrudan tanımlayan bilgi (e-posta) çıkarılarak saklama süresince tutulur. Silinen veriler yedeklerden de en geç 30 gün içinde kendiliğinden çıkar.

**Cihazınızda kalanlar.** Görünüm tercihleriniz (renk, takvim görünümü, menü düzeni) yalnız kullandığınız cihazda ya da tarayıcıda tutulur, bize gönderilmez. Uygulamayı cihazdan kaldırmak hesabınızı silmez; silmek için 9.5'teki yolu kullanın.

**Ailelerle ilgili kayıtlarınız (Veri İşleme Eki).** Bu kayıtlar ailenin paylaşımına bağlıdır ve bunu baştan bilmeniz gerekir:
- Aile paylaşımı sonlandırınca o andan sonra ailenin yeni kayıtlarını göremezsiniz.
- Aile hesabını ya da çocuğun profilini silerse aile verisine erişiminiz hemen biter; o aileye ait notlarınız ve kayıtlarınız 30 gün yalnız size salt okunur açık kalır, size uygulamada ve e-postayla haber verilir, sonra silinir. Bu kural ailenin kendi verisi üzerindeki kontrolünü ve silme hakkını korur; kayıtlar aileye bağlı takip kayıtlarıdır ve Moyo bir arşiv sistemi değildir.
- Kliniğinizin ücretli paketi bitince kayıtlar silinmez; klinik ücretsiz plana döner, ilk bağlanan 3 aile açık kalır, öteki ailelerin kayıtlarına erişiminiz ücretli paket alınana kadar kapanır. Kayıtlar klinik ya da hesabınız silinene kadar saklanır.
- Siz hesabınızı silerseniz ailenin kendi girdiği kayıtlar (davranış olayları dahil) ailede kalır; sizin ve kliniğinizin bunlara erişimi kapanır.
- Mevzuatın ve meslek kurallarının size yüklediği kayıt tutma ve saklama yükümlülüğü sizdedir. Saklamanız gereken kayıtları gerektiğinde raporla (yazdırarak ya da PDF olarak) ya da ilerleme notuyla kendiniz alır ve kendi sisteminizde saklarsınız.

## 8. Haklarınız (KVKK md. 11)

Bize başvurarak:
- a) kişisel verilerinizin işlenip işlenmediğini öğrenme,
- b) işlenmişse buna ilişkin bilgi talep etme,
- c) işlenme amacını ve amacına uygun kullanılıp kullanılmadığını öğrenme,
- ç) yurt içinde ya da yurt dışında aktarıldığı üçüncü kişileri bilme,
- d) eksik ya da yanlış işlenmişse düzeltilmesini isteme,
- e) KVKK md. 7'deki şartlar çerçevesinde silinmesini ya da yok edilmesini isteme,
- f) (d) ve (e) bentlerine göre yapılan işlemlerin, verilerin aktarıldığı üçüncü kişilere bildirilmesini isteme,
- g) münhasıran otomatik sistemlerle analiz edilmesi sonucu aleyhinize bir sonuç çıkmasına itiraz etme,
- ğ) kanuna aykırı işlenmesi sebebiyle zarara uğramanız hâlinde zararın giderilmesini talep etme

haklarına sahipsiniz.

## 9. Başvuru yolu

9.1. Başvurunuzu şu yollardan biriyle yapabilirsiniz:
- Moyo Mercek içinden: Hesap › Yasal ve gizlilik › KVKK başvurusu (hesabınıza bağlıdır, kimliğinizi ayrıca kanıtlamanız gerekmez);
- Moyo Mercek'te kayıtlı e-posta adresinizden `destek@moyoapp.com.tr` adresine (konu: "KVKK başvurusu");
- kayıtlı elektronik posta (KEP), güvenli elektronik imza ya da mobil imzayla;
- yazılı olarak 1.1'de yazan adrese.

9.2. Başvurunuzda adınız soyadınız, (yazılı başvuruda) imzanız, tebligata esas adresiniz ya da e-posta adresiniz ve talep konunuz bulunmalıdır. Kimliğinizi doğrulamak için ek bilgi isteyebiliriz.

9.3. Başvurunuzu niteliğine göre en kısa sürede ve **en geç 30 gün** içinde ücretsiz sonuçlandırırız. İşlem ayrıca bir maliyet gerektirirse Kurul'un belirlediği tarifeye göre ücret alınabilir. Başvurunuz reddedilir, yanıtı yetersiz bulursanız ya da süresinde yanıt verilmezse Kişisel Verileri Koruma Kurulu'na şikâyette bulunabilirsiniz (md. 14).

9.4. **Uzman kayıtlarına ilişkin başvurular:** Bir ebeveyn ya da başka bir kişi, sizin girdiğiniz uzman kayıtlarıyla ilgili olarak bize başvurursa başvuruyu Veri İşleme Eki'ndeki usulle size iletiriz.

9.5. **Hesap silme:** Hesabınızı Moyo Mercek içinden (Hesap › Hesabı sil) silebilirsiniz. Uygulamaya giremiyorsanız silmeyi uygulamayı açmadan da isteyebilirsiniz: kayıtlı e-posta adresinizden `destek@moyoapp.com.tr` adresine yazın (konu: "KVKK başvurusu: hesap silme") ya da `https://moyoapp.com.tr/destek` sayfasındaki destek formunda "Kişisel veriler (KVKK)" konusunu seçin. Talebinizi, hesabınıza kayıtlı adrese gönderdiğimiz doğrulama iletisini onayladığınızda işleme alırız; en geç 30 gün içinde sonuçlandırır ve aynı adrese bildiririz. Ücretli paketiniz varsa App Store üyeliğiniz Apple hesabınızdan (Android sürümünde Google Play üyeliğiniz Google hesabınızdan) ayrıca iptal edilmelidir; hesap silmek üyeliği kendiliğinden iptal etmez.

## 10. Değişiklikler

Bu metin değişirse yeni sürümü Moyo Mercek'te ve herkese açık adreste yayımlarız; esaslı değişiklikleri uygulama içinde ve e-postayla bildiririz. Her sürüm, anahtarı ve sürüm numarasıyla kayıt altındadır.

---

## Avukata notlar

1. **Belge incelemesinin hukuki sebebi (kapandı):** kullanıcı kararı (20 Kasım 2026, B.7): belge yükleme sistemden kaldırıldı; bu metinden belge, rozet, e-Devlet belgesi ve BACB anlatımı çıktı, 6. bölüm "Kimliğiniz ve unvanınız" oldu. `clinician_verifications` tablosu durur; özellik yeniden açılırsa önce metinler. Eski soru: Öneri md. 5/2-c (uzmanın isteğiyle sunulan ek hizmet) + md. 5/2-f. Belge isteğe bağlı olduğu için açık rıza da düşünülebilir; ancak açık rıza geri alınabilir olduğundan barkodun çakışma denetimi için saklanması zorlaşır. Hangisi? Belgedeki T.C. kimlik numarası okunuyor ama saklanmıyor: bu kısa süreli işleme için aydınlatma yeterli mi?
2. **Otomatik ret (md. 11/1-g; özellik kaldırıldığı için kapandı):** Ön kontrol bazı başvuruları insan bakmadan reddediyor (okunamayan belge, öğrenci belgesi, onaylı barkod çakışması). İtiraz yolu madde 6.3'te yazıldı; yazılımda ayrı bir "itiraz" düğmesi yok (yeniden başvuru ve destek e-postası var). Yeterli mi?
3. **Uzmanın e-postasının aileye görünmesi:** Davet e-postasında yanıt adresi uzmanın e-postası (`akislar.md` 10). Sözleşmenin ifası dayanağı yeterli mi, yoksa davet formunda ayrıca kısa bir uyarı ("Aile yanıtlarsa e-posta adresini görür") gerekir mi?
4. **Klinik sahibi ile ekip üyesi ilişkisi:** Sahip, üyelerin davetlerini ve istatistiklerini görüyor; 5 Kasım 2026'dan beri bir uzman birden çok klinikte ve kendi bireysel hesabında çalışabiliyor, klinik sahibi başka yerlerdeki seans saatlerini "dolu" olarak görüyor (`akislar.md` 21). Sahip ile üye arasında işveren–çalışan ilişkisi varsa, üyelerin bu verileri için klinik de ayrı bir veri sorumlusu sayılabilir mi; üyeye ayrıca bilgi verilmeli mi?
5. **Yurt dışı aktarım:** Supabase bölgesi (Frankfurt, Almanya; AB bölgesi; 10 Kasım 2026'da dolduruldu); her sağlayıcıyla md. 9 standart sözleşmesi + 5 iş günü içinde Kurul'a bildirim (`CANLIYA_ALMA.md` 1.6).
6. **Saklama süreleri:** 20 Kasım 2026'da `42` §4 önerileriyle dolduruldu (kullanıcı: "uygun"); sistemin `retention_run` ayarlarıyla aynı (kullanım 760 gün ≈ 25 ay, bildirim 365, denetim 1825, KVKK 1095, destek 730). Ödeme olaylarının 10 yılı ve yedeklerin 30 günü sistemde zamanlanmış iş değil. Dış takvimden okunan etkinliklerin süresi için `42`'de öneri yok: `[SÜRE]` kaldı (`clinic_external_events`; eşitlemede yenileniyor, yazılımda teyit edilmeli). Üyeliği biten kliniğin kayıtları süresiz kalır (kullanıcı kararı; `42` satır 9a). (28 Aralık 2026: kapandı; dış takvim Moyo Mercek'ten koddan çıktı, bu süre artık açık soru değil.)
7. **Uygulama içi başvuru:** KVKK başvurusu ekranı ve başvuru kaydı 27 Ekim 2026'da yapıldı (`migrations/20261027200000_legal.sql`; Moyo Mercek'te Ayarlar › Yasal ve gizlilik). Alan adı `moyoapp.com.tr` alındı; `destek@` posta kutusunun açık olduğu canlıdan önce teyit edilmeli (kullanıcı kararı 20 Kasım 2026: her konu için tek adres `destek@`; `kvkk@` kullanılmaz). v2: menünün adı 7 Aralık 2026'dan beri "Hesap" (eski sürümlerde "Ayarlar"); metindeki yollar buna göre yazıldı.
8. **(Kapandı, 8 Aralık 2026.) Deneme geçmişi:** e-posta özeti kaydı yalnız Moyo Ebeveyn aileleri için tutuluyordu; deneme düzeni 7 Aralık 2026'da kalktı, kayıt 8 Aralık 2026 kararıyla tutulmuyor (`migrations/20261208100000_trial_history_stop.sql`).
9. **Bildirim yolu:** Moyo Mercek (iPhone, iPad) bildirim anahtarını kaydediyor; bildirimler Apple (APNs) üzerinden gidiyor. `akislar.md` 7'ye göre Expo biçimli anahtar gelirse yedek yol **Expo Push API**. v2: olgu dosyasının alt işleyen listesine (§5) ve Moyo Ebeveyn metnine uyularak 4.5 tablosuna eklendi; canlıda kapatılırsa çıkar (`41-alt-isleyenler.md` not 3). Bildirim metinleri çocuğun adını içerebilir (Veri İşleme Eki notu 8). 12 Aralık 2026: Android sürümünde bildirim Google'ın hizmetiyle (Firebase Cloud Messaging) gider; 4.5'e Google satırı eklendi (`akislar.md` 29). Android sürümü henüz yayında değil. (14 Aralık 2026: Expo yolu kaldırıldı, proposed/20261214120000_push_without_expo.sql; Expo satırı 4.5'ten çıkarıldı.)
10. **VERBİS:** kullanıcı görüşü (20 Kasım 2026, A.5): gerekmez (veri sorumlusu gerçek kişi; ana faaliyet özel nitelikli veri işleme değil); avukat teyidi. Başvuru bölümüne VERBİS bilgisi eklenmedi.
11. **(Kapandı, v2.) Karşılama anketi:** 20 Kasım 2026 kullanıcı kararıyla her adımda "Geç" var (`hukuk_notlari.md` P.6); 2.1 ve 3. bölüm buna göre yazıldı. Eski not: **Karşılama anketi atlanamıyor (2.1, 3):** 28 Ekim 2026 kullanıcı kararıyla "Şimdilik geç" kalktı (`akislar.md` 15); metindeki "isteğe bağlı" sözü bu yüzden çıktı ve amaç satırına "size uygun ilk adımı önermek" eklendi. Panele girmeden önce yanıtlanması zorunlu bir anket meşru menfaat (md. 5/2-f) ve ölçülülük (md. 4) bakımından uygun mu; yoksa yeniden atlanabilir mi yapılmalı (`README.md` sorun 16)?
12. **Rozet metni (kapandı: özellik kaldırıldı, not 1):** 14 Kasım 2026 kararıyla "Belgesi incelendi" → aileye "Uzman diploma belgesini yükledi", uzmana "Belge yüklendi: <meslek>" (`hukuk_notlari.md` M3; özellik kapalı). Moyo Ebeveyn'de belgesi olmayan uzman için bugün "Belgesi incelenmedi" yazıyor; metinde "bunu belirten kısa bir not" denildi. Moyo Mercek'in belge sayfası ailelere meslek adının da görüneceğini söylüyor, Moyo Ebeveyn rozetinde meslek yok: uygulama metinleri birleştirilmeli.
13. **Takvim verileri (2.1, 3, 7; 20 Kasım 2026'da eklendi, olgu `akislar.md` 20, `veritabani.md` 29):** dış takvim adresi (Google, iCloud, Outlook gizli iCal adresi, en çok 3) ve okunan etkinlikler (zaman, başlık) uzmanın kendi verisi olarak yazıldı; etkinlik başlıkları üçüncü kişi bilgisi içerebilir. Okunan etkinliklerin saklama süresi yazılımda teyit edilmeli. Takvim aboneliği bağlantısı belirteçli bir adrestir; uzmanın seçtiği takvim hizmeti bu metinde alıcı olarak sayılmadı (Veri İşleme Eki 6.1-ğ ve notu 14). (28 Aralık 2026: kapandı; takvim ekleri ve dış takvim Moyo Mercek'ten koddan çıktı, metinden de çıkarıldı.)
14. **Cloudflare (4.5):** 6 Kasım 2026'dan beri Moyo Mercek web sürümü Cloudflare'da (Worker `moyo-uzman`); web'i açan uzmanın bağlantı kayıtları (IP, tarayıcı) Cloudflare'dan geçer. `41-alt-isleyenler.md` de güncellenmeli (başka pencere).
15. **Uzman kayıtlarında rol (Kısaca, 1.3-a; kullanıcı kararı 20 Kasım 2026, A.4):** uzman (klinik) veri sorumlusu, Platform veri işleyen; uzman kaydı kendi beyanıyla ve sorumluluğunda girer, Moyo içeriği denetlemez ve doğrulamaz. Avukat teyidi.
16. **Ailelerle ilgili kayıtlarınız (7; kullanıcı kararı B.8):** aile bağı koparınca uzmanın yeni veri görmemesi ve aile silinince uzman kayıtlarının da silinmesi "sorun değil" (kullanıcı); kural uzmana kayıtta en baştan söylenir (`50` §1.2, Uzman Hizmet Sözleşmesi Ek-3) ve bu metinde savunusuyla (ailenin silme hakkı, arşiv olmama) yazıldı. Uzman hesabını silince ailenin kendi kayıtlarının ailede kalması 3A kuralına bağlı (`supabase/migrations/20261120200000_family_keeps_records.sql`; v2 notu: göç `migrations/` altında, Moyo Ebeveyn metni not 17'ye göre 22 Kasım 2026'da uygulandı). Bu kayıtlar Veri İşleme Eki kapsamında olduğu için bu aydınlatmada yalnız bilgi olarak duruyor.
17. **Genel ilke (1.5):** kullanıcı isteğiyle (20 Kasım 2026) bütün metinlerde aynı sözlerle; sınır cümlesi TBK md. 115 ve TKHK md. 5 karşısında maddeyi ayakta tutmak için korundu.
18. 23 Kasım 2026: ebeveyn eğitimi ve kısa ebeveyn dersleri lansmanda kapalı; metinden çıkarıldı, açılırken `hukuk/ek-ebeveyn-egitimi.md`'den geri eklenir (yeni sürüm).
19. **Aydınlatmada onay istenmemesi (v2; KVKK İlke Kararı 2026/347):** Kısaca bölümüne "onay ya da kabul istemez" cümlesi eklendi; kayıt ekranında aydınlatma kutusuz gösteriliyor (`50` §1). `legal_seed.py` aydınlatmaları "onay ister" diye yüklüyor (`50` not 1); kaydın adının "gösterildi" olduğu teyit edilmeli. (12 Aralık 2026: çözüldü; aydınlatmada onay istenmez, `legal_seed.py` aydınlatmayı "gösterilir" türünde yükler, kayıt adı `shown`; kaynak hukuk/surumler/arastirma-2026-12-12.md, soru 13.)
20. **Uygulamayı açmadan hesap silme (v2; 9.5):** Gizlilik Politikası v2 13. bölümle aynı yol yazıldı. Destek formunun Başvuru Usul Tebliği kanalı sayılıp sayılmadığı ve kayıtlı e-postayla kimlik doğrulamanın yeterliliği Gizlilik Politikası not 18 ile birlikte cevaplanmalı. Hesap silinince uzmanın ailelerle ilgili kayıtlarının akıbeti 7. bölümde ve Veri İşleme Eki'nde; bu yol onları değiştirmez. (12 Aralık 2026: çözüldü, koruyucu seçenek; form ve e-postayla gelen silme talebi hesaba kayıtlı adrese gönderilen doğrulama iletisi onaylanınca işleme alınır, en geç 30 gün; 9.5 buna göre yazıldı; kaynak hukuk/surumler/arastirma-2026-12-12.md, soru 14.)
21. **CSV ile dışa aktarma (v2; 7. bölüm):** v1 kayıtların "CSV olarak" indirilebileceğini söylüyordu. Moyo Mercek'te CSV dışa aktarma 23 Kasım (Davranışlar) ve 7 Aralık 2026 (Ev Rutinleri) itibarıyla kalktı; bugün yalnız rapor (yazdır ya da PDF) ve ilerleme notu var (`clinic-app` CLAUDE.md). Metin buna göre daraltıldı. Uzman Hizmet Sözleşmesi Ek-3 ve Veri İşleme Eki'nde CSV geçiyorsa aynı düzeltme gerekir (başka grubun dosyaları). Meslek kurallarına göre kayıt saklama yükümlülüğü olan uzman için toplu dışa aktarma eksikliği sözleşme açısından sorun mu (`README.md` sorun 10)? 12 Aralık 2026: ürün kararı 15 (öneri b: talep üzerine destekten CSV, 30 gün; Oguz onayına bağlı). Metin bugünkü ürünü anlatır (rapor ve ilerleme notu); karar verilirse 7. bölüm ile Uzman Hizmet Sözleşmesi ve Veri İşleme Eki birlikte değişir (kaynak hukuk/surumler/arastirma-2026-12-12.md).
22. **Android ve "Hesap" yolu (12 Aralık 2026):** 2.1, 4.5 ve 9.5'e Android sürümü için Google (bildirim, Google Play'de üyelik satışı) eklendi; Android sürümü yayında değil (`akislar.md` 29). "Hesap (eski sürümlerde Ayarlar)" yerine yalnız "Hesap" yazıldı (ürün kararı 41, öneri a uygulandı, Oguz onayına bağlı; Moyo Mercek mağazada henüz yayında değil). 7. bölüme cihazda kalan görünüm tercihleri ve "uygulamayı kaldırmak silmez" eklendi (araştırma §3.2, 3 ve 7).
