# Pazarlama ve reklam kuralları (Moyo: Moyo Ebeveyn · Moyo Oyun · Moyo Mercek)

| Anahtar | iç belge | Sürüm | v1 | Durum | TASLAK — avukat onayı bekler |
|---|---|---|---|---|---|
| Kim kullanır | "Marketing" penceresi ve pazarlama işi yapan herkes | Dayanak | 6502 s. TKHK, Ticari Reklam ve Haksız Ticari Uygulamalar Yönetmeliği, Reklam Kurulu kılavuzları, 6563 s. Kanun + İYS, KVKK, Apple App Store kuralları |

> 28 Ekim 2026, kullanıcı isteği (Marketing penceresi açılırken). Pazarlama metni, reklam, sosyal medya içeriği, mağaza sayfası ve kampanya hazırlanırken bu liste uygulanır. Ürünle ilgili her iddia `hukuk/00-olgular.md` ve `sozlesme/`'deki gerçeğe dayanır; olmayan özellik vaat edilmez. Madde numaraları avukat tarafından doğrulanacak.
>
> İç not — 20 Kasım 2026: 14 Kasım kararları, çekirdek maddeler, Moyo adları, deneme 14 gün (sürüm v1 kaldı).
> 20 Kasım 2026 (ikinci tur): tanıtım dili riski kapandı (1.10), tanıtım izni (4.3), belge yükleme kullanılmıyor (6.3). Ürün adları: Moyo Ebeveyn (eski ParentApp), Moyo Oyun (eski Pofi Adası / GameApp), Moyo Mercek (eski ClinicApp; yeni adı her yerde Leikki Uzman, 28 Aralık 2026).
> 7 Aralık 2026: 1.5 ücretsiz planlara göre yeniden yazıldı (deneme yok; Moyo Ebeveyn ücretsiz; Moyo Mercek 3 aile + Pro / Klinik).
> 28 Aralık 2026: son hizalama (rapor 2026-12-28): 1.3 "Kullanılamaz" listesine tıbbi cihaz çağrıştıran ifadeler (T29); yeni 2.5 ebeveyn duygularının istismarı yasağı (T30); 4.1a gönderen kimliği hukuki statüye göre (T21; "Onay … tamamlanmadan gönderim yapılmaz" cümlesi tacir istisnasıyla çeliştiği için alınmadı, İYS şartı (3)'te).

## Kısaca

- **Konum:** Moyo bir takip aracıdır; sağlık hizmeti sunmaz, tanı koymaz (1.7).
- **Sağlık iddiası yok:** ürünlerimiz tanı koymaz, tedavi etmez, DEHB'yi ya da herhangi bir durumu "iyileştirmez". "Klinik olarak kanıtlanmış", "terapi yerine geçer" gibi ifadeler kullanılmaz.
- **Çocuğa doğrudan satış yok:** reklam ebeveyne ve uzmana yönelir; çocuğu satın almaya ya da ebeveynini ikna etmeye çağıran dil kullanılmaz.
- **Gerçek ve doğrulanabilir:** sayı, oran, "en iyi", "ilk" gibi iddialar belgelenmeden kullanılmaz; kullanıcı yorumları gerçek ve izinli olur.
- **İzleme yalnız onayla:** web sitesinde reklam pikseli ya da analiz aracı yalnız çerez onayından sonra çalışır; uygulamalara reklam/izleme aracı konmaz.
- **Kullanıcı verisiyle hedefleme yok** (e-posta listesini reklam platformuna yüklemek gibi) — açık rıza ve yurt dışı aktarım kuralları olmadan.
- **E-posta/SMS ile tanıtım** yalnız ayrı onay + İYS kaydı ile; her iletide ret bağlantısı.
- **Sosyal medya etkileyicileri** reklam olduğunu açıkça belirtir (#reklam / #işbirliği).
- **Uzmanlar** tanıtımda kendi meslek etiğine uyar; "uzmanlar öneriyor" iddiası belgelenmeden kullanılmaz.

## 1. Ürün iddiaları

1.1. Yalnız var olan özellik anlatılır (kaynak: `hukuk/00-olgular.md`, `sozlesme/akislar.md`). Yakında gelecek bir özellik "yakında" diye açıkça işaretlenir.
1.2. **Kullanılabilir:** "ev rutinlerini oyunlaştırır", "ebeveyn ve çocuk arasında rutin ve ödül düzeni kurar", "uzmanınızla ilerlemeyi paylaşmanızı sağlar (izninizle)", "reklam yok, veri satışı yok".
1.3. **Kullanılamaz:** "DEHB tedavisi", "dikkat eksikliğini giderir", "klinik olarak kanıtlanmış", "terapi yerine geçer", "çocuğunuzun zekâsını ölçer", "tanı koyar", "garantili sonuç", "erken uyarı", "erken tespit", "risk tahmini", "semptom takibi", "otizm/DEHB izlemi", "klinik karar desteği", "müdahale etkinliğini kanıtlar", "bozukluk belirtilerini belirler". Göstergeler tanı, zekâ ya da dikkat puanı değildir (ortak kuralı).
1.4. Araştırmaya dayanan bir ifade (ör. "rutinler çocukların öz düzenlemesine yardımcı olabilir") kullanılacaksa kaynak gösterilir, ifade genel bilgi olarak kurulur, ürünün etkisi gibi sunulmaz.
1.5. Fiyat ve ücretsiz kullanım (7 Aralık 2026; `migrations/20261201120000_free_plans.sql`, `sozlesme/ekonomi.md` 9): "ücretsiz" ifadesi yalnız gerçekten ücretsiz olan için. Moyo Oyun ücretsiz. **Moyo Ebeveyn ücretsiz** (satın alma ve abonelik yok; aile davet ödülü programı kapalı, tanıtımda anılmaz). **Moyo Mercek:** ücretsiz plan **3 aileye kadar** (bütün özellikler açık; ekip hesabında kliniğin toplamı), daha fazla aile için ücretli **Pro** (1 uzman) ya da **Klinik** (10 uzmana kadar); "ücretsiz" yazılan yerde "3 aileye kadar" koşulu birlikte yazılır. Deneme süresi yoktur; "ücretsiz deneme", "14 gün" gibi ifadeler kullanılmaz. Ücretli paketi anlatan yerde fiyat, dönem ve otomatik yenileme açıkça yazılır. Paket adı "Bireysel" kullanılmaz (Pro). İndirim varsa önceki fiyat ve süre gerçek olur. **Ödeme gerektiren hiçbir şey için "ücretsiz", "bedava" ya da "X ay ücretsiz" denmez; yıllık paket "12 ay, 10 ay fiyatına" diye anlatılır, yanında yıllık toplam fiyat ve aylık karşılığı yazılır ("₺X/yıl · ayda ₺Y'ye gelir"). "İndirim" ve yüzde de kullanılmaz (indirim reklamı önceki fiyatı ve başlangıç ile bitiş tarihini ister: Ticari Reklam ve Haksız Ticari Uygulamalar Yönetmeliği md. 14). Gerçekten ödemesiz bir deneme "ücretsiz deneme" diye anlatılabilir; kart gerekip gerekmediği, bitince ücretli pakete geçildiği, fiyat ve tarih ana mesajda yazılır** (Oguz, 28 Aralık 2026; aynı Yönetmelik Ek A, 16. bent).
1.6. Karşılaştırmalı reklam: rakip (ör. Joon) adı ancak doğru, karşılaştırılabilir ve kötüleyici olmayan bir karşılaştırmada kullanılır; avukata danışılır.
1.7. **Konum ve son satır (öneri, kullanıcı kararı bekler; `50-uygulama-ici-metinler.md` §15):** Moyo bir takip aracıdır. Mağaza açıklamasının ve tanıtım sayfasının son satırı: "Moyo bir takip aracıdır; sağlık hizmeti sunmaz, tanı koymaz." (avukat dosyası önerisi; dış dilin konumla aynı olması için).
1.8. **Ürün adları ve terimler (kullanıcı kararları 9–17 Kasım 2026; `sozlesme/durumlar.md` 5B):** hizmetin adı Moyo; ürünler Moyo Ebeveyn, Moyo Oyun, Moyo Mercek. Uzman ürününün adı aileye ve uzmana dönük her yerde **Leikki Uzman** (28 Aralık 2026; önceki "aileye Moyo Uzman, uzmana Moyo Mercek" ayrımı kalktı). Aile ve uzman metinlerinde iş nesnesi **rutin** (paket) ve **adım** (tek iş), oyunu anlatan yerde **macera** ("Eklediğiniz her rutin oyunda çocuğunuz için bir macera olur."). Tanıtım metninde "danışan" yerine "aile", gözlem anlamında "izlemek" yerine "takip"; "klinik karar" kullanılmaz. Eski adlar (ParentApp, ClinicApp, GameApp, Pofi Adası) dış metinde kullanılmaz.
1.9. **14 Kasım 2026 tanıtım kararları** (açılışta tanı adı yok, tanı adları yalnız SSS'de; "müdahale" sözcüğü yok; "Takip süreci"; "Tanı koymaz, tedavi yerine geçmez" koruyucu cümlesi kalır; kullanıcının bilerek kabul ettiği iki risk: "4–6 saatlik faturalandırılamayan iş yükü" ve "Ev programlarına uyumu artıran"): `sozlesme/hukuk_notlari.md` M.2. §7.1 kontrolünde bu iki ifade işaretlenir (1.3 ve ortak kural 7 ile çelişir).
1.10. **Tanıtım dili (kullanıcı, 20 Kasım 2026; avukat dosyası D.14):** "Risk yok; DEHB, otizm vb. son sürümde tanıtımdan kaldırıldı." Tanı adları tanıtım sayfalarında artık kullanılmıyor; `hukuk_notlari.md` M.2'deki tanı adı riski kullanıcıca kapatıldı. Yeni tanıtım metninde de tanı adı kullanılmaz; kullanılması gerekirse önce kullanıcıya ve avukata sorulur. Konum cümlesi: Moyo sağlık hizmeti, uzaktan sağlık hizmeti ya da tıbbi cihaz değildir; tıbbi bir amaçla tasarlanmamıştır; Moyo'daki kayıtlar kullanıcıların uygulamayı kullanma alışkanlığına ilişkin kendi girdiği takip kayıtlarıdır.

## 2. Çocuklar

2.1. Reklam ve içerik **ebeveyne ve uzmana** yönelir. Çocuğa "hemen indir", "annene/babana aldır" gibi doğrudan çağrı yapılmaz; çocuğun saflığı ya da güveni istismar edilmez.
2.2. Görselde çocuk kullanılacaksa: veli yazılı izni, yüzün gösterilmesi için ayrıca izin; gerçek kullanıcı çocuğun verisi (ad, ekran görüntüsündeki rutin ve adımlar) reklamda kullanılmaz — örnek veriler uydurma adlarla hazırlanır.
2.3. Moyo Oyun tanıtımında oyun içi coin ve ödüllerin para değeri olmadığı yanıltılmaz; "kazan", "para" gibi ifadelerden kaçınılır.
2.4. App Store: Moyo Oyun "Kids" kategorisinde değil; mağaza metni ve ekran görüntüleri yaş grubuna uygun, doğru ve uygulamanın gerçek görüntüsü olur (Apple 2.3).
2.5. Ebeveynin çocuğuna duyduğu sevgi, şefkat ya da bağlılık istismar edilmez; korku, suçluluk ya da "geç kalma" kaygısı yaratılarak satın alma teşvik edilmez (Ticari Reklam Yön. m. 24/1-h). Tüketiciye yönelik her reklamda zorunludur.

## 3. Kişisel veri ve izleme

3.1. Web sitesinde zorunlu olmayan çerez/piksel yalnız onay bandında "Kabul et"ten sonra yüklenir; "Reddet" aynı kolaylıkta; ziyaret onay sayılmaz (`03-joon-karsilastirma.md` K4, `40-cerez-politikasi.md` 9.3). Önce gizlilik ve çerez politikası ile alt işleyen listesi güncellenir.
3.2. Uygulamalara reklam, izleme ya da üçüncü taraf analiz SDK'sı konmaz. Kampanya ölçümü gerekiyorsa mağazanın kendi araçları (App Store Connect, kampanya bağlantıları) kullanılır.
3.3. Kullanıcı listesi (e-posta, telefon) reklam platformuna (Meta, Google) "özel hedef kitle" olarak yüklenmez; gerekirse önce açık rıza, yurt dışı aktarım ve aydınlatma (avukat).
3.4. Panel verisi (Müşteriler ekranı, KPI'lar) pazarlamada yalnız kimliksiz toplamlarla kullanılır; kişi listesi dışarı çıkarılmaz.

## 4. Ticari ileti

4.1. Tanıtım e-postası/SMS/bildirim yalnız ayrı onay alınmış kişiye; onay İYS'ye kaydedilir; her iletide ücretsiz ret yolu (6563 s. Kanun).
4.1a. **Tacir ve esnaf istisnası (doğrulandı 22 Aralık 2026, Ticari İletişim ve Ticari Elektronik İletiler Hakkında Yönetmelik m. 6/3; Yargı PRO / mevzuat.gov.tr):** alıcı tacir (ör. limited ya da anonim şirket olarak kurulmuş klinik, kurum) ya da esnafsa ticari elektronik ileti için önceden onay gerekmez; alıcı reddederse (m. 9) bir daha gönderilmez. Sınırlar: (1) psikolog, doktor, terapist gibi **serbest meslek erbabı tacir ya da esnaf değildir**; kişisel adresine gönderim için 4.1 aynen geçerli (bireysel uzmana soğuk ileti yok); (2) her iletide gönderenin kimliği, hukuki statüsüne göre (m. 8/2): tacirde ticaret unvanı ve MERSİS numarası; tacir olmayan gerçek kişide ad soyad ile T.C. kimlik ya da vergi kimlik numarası; en az bir iletişim bilgisi (m. 8/5); içerikten anlaşılmıyorsa e-postada konu satırında "Tanıtım" ibaresi (m. 8/6) ve ücretsiz ret yolu bulunur; (3) göndermeden önce alıcının adresi İYS'ye kaydedilir ve İYS'de ve kendi kayıtlarımızda ret kaydı olup olmadığına bakılır (m. 6/6); (4) iletide kişinin adı geçiyorsa KVKK aydınlatması (ilk iletide kısa bağlantı) gerekir; (5) yalnız kurumsal adresler (kurumun genel ya da görev adresi) kullanılır, satın alınmış liste kullanılmaz. Ayrıntı ve hangi kurumların hedeflenebileceği Marketing ve kurumsal satış işinde.
4.2. Hizmet iletileri (doğrulama, davet, şifre, abonelik bilgisi) tanıtım içermez; içine kampanya eklenirse ticari ileti olur.
4.3. Uygulama içi bildirimle tanıtım yapılacaksa ayrı açma/kapama ayarı olur. **Kullanıcı kararı (20 Kasım 2026, D.16):** tanıtım ve kampanya bildirimi ya da e-postası yalnız ayrı izinle; izin Ayarlar'da ayrı anahtardır, kapalı başlar, her an kapatılır; sözleşmelerde yazılı (Moyo Ebeveyn Kullanım Koşulları 16.10, Uzman Hizmet Sözleşmesi 17; ekran `50-uygulama-ici-metinler.md` §14.1). Tek iletişim adresi `destek@moyoapp.com.tr`.

## 5. Sosyal medya, etkileyici ve yorumlar

5.1. Etkileyici iş birliklerinde paylaşımın reklam olduğu en başta ve açıkça belirtilir (Reklam Kurulu sosyal medya etkileyicileri kılavuzu).
5.2. Kullanıcı yorumu ve "başarı hikâyesi" gerçek olur, yazılı izinle kullanılır, ürünün tipik sonucu gibi sunulmaz; çocuk ya da sağlık bilgisi içermez.
5.3. Sahte hesap, satın alınmış yorum, uydurma kullanıcı sayısı kullanılmaz.

## 6. Uzmanlar (Moyo Mercek tanıtımı)

6.1. Uzmanlara yönelik tanıtımda uzmanın meslek etiğine uygun dil kullanılır; platform hasta yönlendirmez, uzmana danışan vaat etmez.
6.2. "Psikologlar öneriyor", "uzman onaylı" gibi ifadeler yalnız belgelenmiş ve izinli bir dayanakla; bir uzmanın adı/görüntüsü ancak yazılı izinle ve kendi meslek kurallarına uygunsa kullanılır.
6.3. **Belge yükleme özelliği kullanılmıyor** (kullanıcı kararı 20 Kasım 2026); tanıtımda uzman rozeti, belge ya da doğrulama anlatımı yer almaz. Önceki kural: uzman rozeti "Belge yükledi" (aileye "Uzman diploma belgesini yükledi"; 14 Kasım 2026'ya kadar "Belgesi incelendi") yalnız belgenin yüklendiğini söyler; Moyo bir doğrulama ya da yetki beyanı vermez. Tanıtımda "doğrulanmış uzman", "onaylı terapist", "belgesi incelenmiş uzman" gibi ifadeler kullanılmaz (`22-uzman-hizmet-sozlesmesi.md` A11; özellik lansmanda kapalı).

## 7. Süreç

7.1. Yeni kampanya, açılış sayfası ya da mağaza metni yayımlanmadan önce bu listeye göre kontrol edilir; şüphede `hukuk/README.md` sorun listesine yazılır ve kullanıcıya sorulur.
7.2. Ürün hakkında bilgi ortak depodan okunur; ürün kodu, SQL ya da yasal metin pazarlama penceresinden değiştirilmez — gereken değişiklik ilgili pencereye iletilir.

## 8. Otomatik paylaşım (28 Ekim 2026)

Akış ve teknik ayrıntı: `sozlesme/paylasim.md`.

8.1. **İnsan onayı:** her gönderi yayından önce yönetim panelinde owner tarafından izlenir ve onaylanır. Marketing penceresi ve otomasyon yalnız taslak açar; doğrudan yayın yolu yoktur. Onay, düzeltme isteği ve silme gerekçeli olarak denetim kaydına yazılır. **Onay düğmesi** ("Onayla ve planla") videonun izlendiği, metinlerin kontrol edildiği ve yayına açık rıza verildiği beyanıdır (TikTok doğrudan paylaşım kuralı: önizleme + açık rıza); panelde ayrıca işaret kutusu yok (kullanıcı kararı 29 Ekim 2026).
8.2. **Hesap güvenliği:** sosyal medya hesap şifreleri hiçbir araca, pencereye ya da kişiye verilmez. Hesaplar paylaşım servisine (Zernio) platformun kendi izin ekranıyla bağlanır; izin her an platformdan ya da servisten geri alınabilir. Hesaplarda iki adımlı doğrulama açık olur; hesaplar kişisel değil, pazarlama için açılmış e-postaya bağlanır. Servis anahtarı yalnız sunucu sırrındadır.
8.3. **Platform kuralları:** yalnız platformların resmî arayüzü (servis üzerinden) kullanılır. Şifreyle giriş yapan bot, sahte etkileşim, toplu takip/beğeni otomasyonu kullanılmaz.
8.4. **Yapay zekâ etiketi — KULLANICI KARARI (29 Ekim 2026): etiket açılmaz.** Paketlerde `yapay_zeka: false` gönderilir; Instagram, TikTok ve YouTube'un "yapay zekâ ile oluşturuldu" etiketi açılmaz. Kullanıcı riski bilerek seçti: platformlar gerçekçi yapay zekâ ses/görüntüsünde etiket istiyor; etiketsiz içerik kaldırılabilir, erişimi düşürülebilir ya da hesap uyarı alabilir (seçenekler: etiket kalsın / gerçek insan sesi / etiketi kaldır). Değişmeyen kural: gerçek bir kişinin (uzman, ebeveyn, ünlü) yapay zekâ ile taklidi kullanılmaz; yapay zekâ sesi gerçek bir kişi gibi tanıtılmaz. Platform uyarısı gelirse ya da Türkiye'de etiket zorunluluğu çıkarsa karar yeniden açılır. Hukuk arşivi: `sozlesme/hukuk_notlari.md` soru 14.
8.5. **Ticari beyan:** ürün ya da marka tanıtımı içeren gönderide `ticari: true` (TikTok "Your brand"); ücretli iş birliği varsa ayrıca platformun "ücretli ortaklık" etiketi ve §5.1.
8.6. **Müzik ve görsel:** yalnız telifsiz, lisanslı ya da kendimizin ürettiği müzik ve görsel. Platform kütüphanesindeki ticari müzik işletme hesabında kullanılmaz (lisansı yok).
8.7. **Kontrol listesi:** paket, sağlık iddiası, çocuğa çağrı, gerçek kullanıcı/çocuk verisi ve telif kontrolleri Marketing tarafından işaretlenmeden kabul edilmez (panelde tekrar sorulmaz); sunucu ayrıca riskli ifadeleri (tedavi, garanti, tanı, çocuğa çağrı, belgesiz uzman önerisi, kaynaksız araştırma) onaylayanın önüne uyarı olarak koyar. Uyarı yasak değildir; karar insanındır.
8.8. **Kitle:** YouTube'da içerik "çocuklara yönelik değil" işaretlenir (izleyici ebeveyn); çocuğa yönelik içerik üretilirse önce bu kural ve COPPA/YouTube kuralları yeniden değerlendirilir.
8.9. **Yorum ve mesajlar:** paylaşımlara gelen yorum ve doğrudan mesajlara verilen yanıtlarda da bu belgenin kuralları geçerlidir; sağlık sorusuna bireysel öneri verilmez, uzmana yönlendirilir. Yorum/mesaj otomasyonu ayrı karar ister.

## Avukata notlar

1. Çocuklara yönelik reklam, sağlık beyanı ve karşılaştırmalı reklam için güncel yönetmelik maddeleri ve Reklam Kurulu ilke kararları.
2. Uzman tanıklığı (testimonial) ve meslek örgütlerinin reklam yasakları.
3. Kampanya ölçümü için mağaza dışı araç kullanılacaksa (ör. reklam pikseli) gereken onay ve aydınlatma metni.
4. Ürünü anmayan bilgi içeriği (ör. ebeveynlere yönelik rutin, uyku, davranış konuları) Moyo hesabından (işletmeci gerçek kişi) yayımlanınca ticari reklam sayılır mı; "Your brand" / reklam etiketi gerekir mi.
5. Yapay zekâ ile üretilmiş görsel/ses için Türkiye'de platform etiketine ek bir yükümlülük var mı; yapay zekâ seslendirmede ses sahibinin izni. (Etiketsiz yayın kararı ve riski: `sozlesme/hukuk_notlari.md` soru 14.)
