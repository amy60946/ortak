# Moyo Mercek ve Moyo Ebeveyn Web Çerez Politikası
| Anahtar | cerez-clinicapp-web | Sürüm | v5 | Durum | Taslak (25 Aralık 2026; hata kaydının tarayıcıdaki bekleme alanı, hukuk_notlari AD; yayımlanmadı; v4 taslağı önce yayımlanır) |
| Nerede | Moyo Mercek web sürümü (`uzman.moyoapp.com.tr`) ve Moyo Ebeveyn web sürümü (`ebeveyn.moyoapp.com.tr`); tanıtım siteleri ayrı politikadadır (`cerez-tanitim`): giriş, kayıt ve Hesap sayfalarının alt bilgisinde "Çerez Politikası" bağlantısı (bilgilendirme bandı yok); giriş yapıldıktan sonra Ayarlar › Yasal ve gizlilik; herkese açık adres (`legal` sunucu işlevi, alan adı: `moyoapp.com.tr`) | Dayanak | KVKK md. 4, 5/2-c, 5/2-f, 10, 12; KVKK Kurumu "Çerez Uygulamaları Hakkında Rehber" (2022); Aydınlatma Yükümlülüğünün Yerine Getirilmesinde Uyulacak Usul ve Esaslar Hakkında Tebliğ |

> Taslak, 27 Ekim 2026. Olgular: `hukuk/00-olgular.md`. Hukuki görüş değildir.
> 24 Aralık 2026 (v6 paketi, `hukuk_notlari` AC, kod karşılaştırması): 3.1 tablosuna dört yerel depolama anahtarı (clinic-app `countMode.ts`, `recHidden.ts`, `socialVerify.ts`; doğrulama süresi `accountKind.ts` VERIFY_MS 5 dakika).
> 20 Kasım 2026: 14 Kasım kararları, çekirdek maddeler, Moyo adları, deneme 14 gün (sürüm v1 kaldı).
> 20 Kasım 2026 (ikinci tur): Moyo/Platform tanımı (1.1); iletişim adresi `destek@` (tek adres).
> 10 Aralık 2026: v2 taslağı (KVKK İlke Kararı 2026/347, Apple 5.1.1, olgu denetimi; değişiklik listesi hukuk/surumler/degisiklikler-2026-12-10/). Yayımlanmadı.
> 12 Aralık 2026: v2 son taslak (araştırma hukuk/surumler/arastirma-2026-12-12.md; Moyo Ebeveyn web için ayrı tablo (3.2), görünüm tercihleri satırı, tanıtım siteleri `cerez-tanitim`'e bağlandı; değişiklik listesi hukuk/surumler/degisiklikler-2026-12-12/). Sürüm v2 kaldı. Yayımlanmadı.
> 28 Aralık 2026: son hizalama (rapor 2026-12-28): 3.1 Moyo Mercek web yerel depolama listesinden kaynak kütüphanesi favorileri (`clinic.library.fav.v1`), eğitim ipucu (`clinic.explain.v1`) ve cihazdaki hatırlatma anahtarları (`clinic.nudge…`) çıktı; özellikler koddan çıktı, anahtarlar ana dalda yok.

## Kısaca

- Moyo Mercek web ve Moyo Ebeveyn web yalnız **zorunlu** tarayıcı depolaması kullanır: oturumunuzu açık tutmak ve ekranda yaptığınız seçimleri hatırlamak için.
- **Analiz, reklam, sosyal medya ya da üçüncü taraf izleme çerezi kullanmayız**; tarayıcı parmak izi gibi başka izleme yöntemleri de kullanmayız. Tanıtım sitelerinde analize izin verdiyseniz, o sitelerin çerezleri aynı ana alan adı altında olduğu için tarayıcınız onları web sürümlerine giden isteklere de ekleyebilir; web sürümleri bu çerezleri okumaz, kullanmaz ve kaydetmez.
- Kullanımı ölçmek için tuttuğumuz kayıtlar sunucumuzda, içerik barındırmadan tutulur; bunun için tarayıcınıza izleme çerezi yerleştirilmez.
- Zorunlu depolama için onayınız istenmez (Kurul'un çerez rehberi); bu metin bilgilendirme amaçlıdır.
- Tarayıcı ayarlarından bu depolamayı silebilir ya da engelleyebilirsiniz; engellerseniz web sürümüne giriş yapamazsınız.
- Ortak bir bilgisayarda işiniz bitince **Çıkış yap**ın; oturum bilgisi silinir.
- Zorunlu olmayan bir çerez eklersek önce bu metni güncelleriz ve onayınızı almadan kullanmayız.

---

## 1. Kapsam ve veri sorumlusu

1.1. Bu politika, İşleten ("biz"; Moyo'yu işleten gerçek kişi; kimlik ve adres bilgileri Gizlilik Politikası 1. bölümde) tarafından sunulan **Moyo Mercek'in ve Moyo Ebeveyn'in web sürümlerinde** kullanılan çerezleri ve benzeri tarayıcı depolama teknolojilerini anlatır. "Moyo" ya da "Platform": İşleten tarafından işletilen uygulamaların (Moyo Ebeveyn, Moyo Oyun, Moyo Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer.

1.2. Moyo Mercek'in ve Moyo Ebeveyn'in telefon ve tablet uygulamaları tarayıcı çerezi kullanmaz; uygulama içindeki veri saklama Uzman Aydınlatma Metni'nde (`aydinlatma-uzman`) ve Moyo Ebeveyn Aydınlatma Metni'nde (`aydinlatma-ebeveyn`) anlatılmıştır. Aile davet bağlantısının açılış sayfası (ebeveynlere yönelik) bu politikanın kapsamında değildir; bugünkü hâliyle çerez ya da tarayıcı depolaması kullanmaz. Moyo'yu tanıtan internet sitelerimiz (`moyoapp.com.tr`, `mercek.moyoapp.com.tr`) **Tanıtım Siteleri Çerez Politikası**'ndadır (`cerez-tanitim`).

## 2. Çerez ve yerel depolama nedir

2.1. **Çerez**, ziyaret ettiğiniz web sitesinin tarayıcınıza yerleştirdiği küçük bir metin dosyasıdır. **Yerel depolama** (localStorage) ve **oturum depolaması** (sessionStorage), sitenin tarayıcınızda bilgi saklamasını sağlayan benzer teknolojilerdir. Bu politikada hepsine kısaca "depolama" denir.

2.2. Depolama; amacına göre **zorunlu** (istediğiniz hizmetin çalışması için şart olan), **işlevsel**, **analiz** ve **reklam/hedefleme** olarak; kimin yerleştirdiğine göre **birinci taraf** (bizim) ve **üçüncü taraf** olarak ayrılır.

## 3. Kullandığımız depolama

### 3.1. Moyo Mercek web (`uzman.moyoapp.com.tr`)

| Ne | Tür | Amaç | Ne kadar kalır | Taraf | Kategori |
|---|---|---|---|---|---|
| Oturum bilgisi (`sb-<proje>-auth-token`): kimlik doğrulama sağlayıcısının erişim ve yenileme anahtarı ile hesabınızın e-posta adresi ve kayıtta yazdığınız bilgiler (ad, unvan) | Yerel depolama | Giriş yaptığınızı hatırlamak, isteklerinizin size ait olduğunu sunucuda doğrulamak | Oturumunuz açık kaldığı sürece; **Çıkış yap** ile silinir; anahtar kısa sürelidir ve oturum sürdükçe yenilenir | Birinci taraf (anahtar Supabase kimlik doğrulama hizmetiyle doğrulanır) | Zorunlu |
| E-posta bağlantısı doğrulama kodu (`sb-<proje>-auth-token-code-verifier`) | Yerel depolama | Şifre yenileme ya da e-posta doğrulama bağlantısının yalnız onu isteyen tarayıcıda açılabilmesi (güvenlik) | Bağlantı kullanılınca silinir | Birinci taraf | Zorunlu |
| İlk kullanım rehberinin gösterildiği (`clinic.onboarding.v1.<hesap kimliği>`) | Yerel depolama | Rehberi her açılışta yeniden göstermemek | Siz silene kadar | Birinci taraf | Zorunlu (sizin kapattığınız rehberin hatırlanması) |
| Eski sürümdeki bilgilendirme bandının kapatıldığı (`clinicapp.cookie-notice.v1`) | Yerel depolama | Bandı bir daha göstermemek; bant kalktığı için yeni sürümde kullanılmaz ve tarayıcınızdan silinir | Yeni sürüm açılana kadar | Birinci taraf | Zorunlu |
| Arayüz seçimleri ve tek seferlik işaretler: seçili hesap (`clinic.workspace.v1.<hesap kimliği>`), görünüm ve menü (`clinic.layout.v2`, `clinic.menu.v1`), web takvim görünümü (`clinic.calendar.view.web.v1`), menüdeki Hızlı erişim (`clinic.drawer.quick.v1`), son açılan ve Hızlı erişimdeki danışanlar (`clinic.last.v1…`, `clinic.recent.v1…` + hesap ve klinik kimliği: yalnız paylaşım kimlikleri, ad yok), iğnelenen konular (`clinic.pin.v1.<paylaşım kimliği>`), gösterilen ipuçları, örnek aile ve başlangıç adımları (`clinic.hint.v1…`, `clinic.sample…`, `clinic.start…`), "Gördüm" işaretleri (`clinic.attention.seen.v1.<hesap kimliği>`: paylaşım kimliği ve zaman) | Yerel depolama | Ekranı sizin bıraktığınız gibi açmak; kapattığınız ipucunu ya da gördüğünüz bildirimi yeniden göstermemek | Siz silene kadar | Birinci taraf | Zorunlu (sizin yaptığınız seçimin hatırlanması) |
| Görünüm tercihleri (renk görünümü, takvim görünümü, yan panelin açık ya da kapalı olması: `clinic.appearance.v1`, `clinic.calendar.view.v1`, `clinic.sidepanel.v1`) | Yerel depolama | Ekranı seçtiğiniz görünümde açmak. Bu kayıtlar kişiyi tanıtmaz ve sunucuya gitmez | Siz silene kadar | Birinci taraf | Zorunlu; onay gerekmez |
| Sayıların gösterim biçimi (`clinic.count.v1`): yüzde ya da kesir | Yerel depolama | Sayıları seçtiğiniz biçimde göstermek; kişiyi tanıtmaz | Siz silene kadar | Birinci taraf | Zorunlu (sizin seçiminiz) |
| Gizlenen öneriler (`clinic.rec.hidden.v1.<paylaşım kimliği>`): "Gösterme" dediğiniz önerilerin anahtarları ve tarihleri | Yerel depolama | Gizlediğiniz öneriyi yeniden göstermemek | 90 gün sonra dikkate alınmaz; siz silene kadar cihazda kalır | Birinci taraf | Zorunlu (sizin seçiminiz) |
| Google ya da Apple ile yeniden doğrulama (`clinic.google.delete.v1`, `clinic.google.done.v1`): hesap kimliği ve zaman | Yerel depolama | Şifresiz hesapta hesabı silerken sağlayıcıya gidip dönen doğrulamayı tamamlamak (güvenlik) | 5 dakika sonra geçersiz; doğrulama penceresi kapanınca ya da hesap silinince temizlenir | Birinci taraf | Zorunlu |
| Gönderilmeyi bekleyen hata kayıtları (`clinic.errors.v1`): hatanın türü, ekran adı, uygulama sürümü ve platform; hesap ya da cihaz kimliği, IP adresi ve hatanın yazılı mesajı yok | Yerel depolama | Bağlantı yokken oluşan hata kaydını sonra kendi sunucumuza göndermek; kişiyi tanıtmaz | Gönderilince silinir; gönderilemezse kısa süre sonra kendiliğinden silinir; hata kaydı kapatılınca silinir | Birinci taraf | Kişisel veri içermez (hata düzeltme) |

Bu depolamada aile adı, not, mesaj ya da başka kişisel içerik tutulmaz; işaretler yalnız rastgele kimlikler ve zaman bilgisi içerir. Uzman kayıtları ve aile verisi tarayıcınızda kalıcı olarak saklanmaz; ekranda görüntülenmek üzere sunucudan alınır. Kullanım ölçümünün oturum kimliği yalnız sayfa açıkken bellekte tutulur, tarayıcıya yazılmaz.

### 3.2. Moyo Ebeveyn web (`ebeveyn.moyoapp.com.tr`)

| Ne | Tür | Amaç | Ne kadar kalır | Taraf | Kategori |
|---|---|---|---|---|---|
| Oturum bilgisi (`sb-<proje>-auth-token`) ve e-posta bağlantısı doğrulama kodu (`sb-<proje>-auth-token-code-verifier`) | Yerel depolama | 3.1'deki ilk iki satırla aynı | 3.1'deki ilk iki satırla aynı | Birinci taraf | Zorunlu |
| Kayıt sırasında bekleyen bilgiler: girdiğiniz davet ya da misafir kodu (`pending-invite`, `pending-clinic-invite`, `pending-guest-code`), kayıtta onayladığınız metin sürümleri (`legal-signup`), kayıttan sonraki ilk açılış işareti (`after-signup`) | Yerel depolama | Kaydınızı ve daveti e-posta doğrulamasından sonra tamamlamak | İş bitince ya da çıkış yapınca silinir | Birinci taraf | Zorunlu |
| Görünüm tercihi (`moyo.appearance.v1`) ve ekran işaretleri: gösterilen tanıtım ve ipuçları, kapattığınız duyuru, açık bıraktığınız bölüm (`onboarding-v1`, `intro-rewards-v2`, `hint-plus-longpress-v2`, `hint-reward-new`, `tip-review-detail`, `first-approval-seen`, `banner-dismissed`, `sessions-open` ve hesap kimliğiyle tutulan benzer işaretler) | Yerel depolama | Ekranı sizin bıraktığınız gibi açmak; kapattığınız ipucunu yeniden göstermemek. Bu kayıtlar kişisel içerik taşımaz ve sunucuya gitmez | Siz silene kadar | Birinci taraf | Zorunlu (sizin yaptığınız seçimin hatırlanması) |
| Gönderilmeyi bekleyen hata kayıtları (`app-errors`): hatanın türü, ekran adı, uygulama sürümü ve platform; hesap ya da cihaz kimliği, IP adresi ve hatanın yazılı mesajı yok | Yerel depolama | Bağlantı yokken oluşan hata kaydını sonra kendi sunucumuza göndermek; kişiyi tanıtmaz | Gönderilince silinir; gönderilemezse kısa süre sonra kendiliğinden silinir; hata kaydı kapatılınca silinir | Birinci taraf | Kişisel veri içermez (hata düzeltme) |

Moyo Ebeveyn web'de de aile verisi, mesaj ya da not tarayıcıda kalıcı olarak saklanmaz; ekranda görüntülenmek üzere sunucudan alınır.

**Yazı tipleri ve betikler:** Moyo Mercek web ve Moyo Ebeveyn web yazı tiplerini ve simgelerini kendi sunucumuzdan yükler (Google Fonts gibi dış hizmetlere istek gitmez); üçüncü taraf betik yüklenmez. Web sürümlerinde satın alma yoktur; Moyo Mercek üyeliği iPhone ya da iPad'deki Moyo Mercek'ten App Store ile alınır.

## 4. Kullanmadıklarımız

4.1. Moyo Mercek web'de ve Moyo Ebeveyn web'de şunlar **yoktur**:
- analiz ya da istatistik çerezleri (ör. üçüncü taraf ziyaretçi analiz araçları),
- reklam, yeniden hedefleme ya da sosyal medya çerezleri ve pikselleri,
- tarayıcı parmak izi ya da cihazınızı çerezsiz tanımaya yönelik başka yöntemler,
- kişisel verinizi satmak ya da reklam ağlarıyla paylaşmak.

4.2. **Kullanım ölçümü:** Hangi ekranın ve özelliğin kullanıldığını, sürüm ve platform bilgisini, içerik ve serbest metin yazmadan, **kendi sunucumuzda** ve hesabınıza bağlı olarak kaydederiz (Uzman Aydınlatma Metni, kullanım kayıtları). Bu ölçüm için tarayıcınıza izleme çerezi yerleştirilmez ve üçüncü taraf bir araç kullanılmaz.

4.3. **Hata kaydı:** Bir ekran hata verirse hatanın türü, ekran adı, uygulama sürümü ve platform, sizinle ilişkilendirilmeden kendi sunucumuza gönderilir; bağlantı yoksa gönderilene kadar tarayıcınızın yerel deposunda kısa süre bekler (3.1 ve 3.2). Hesap ya da cihaz kimliği, IP adresi ve hatanın yazılı mesajı yazılmaz; üçüncü taraf hata izleme aracı kullanılmaz.

## 5. Hukuki sebep ve onay

5.1. Kullandığımız depolamanın tamamı, açıkça talep ettiğiniz hizmetin (web sürümüne giriş yapıp çalışmanın) sunulması için zorunludur. Hata kaydının bekleme alanı (4.3) ise kişisel veri içermez; kimseyle ilişkilendirilmediği için onay gerektirmez. Bu depolama yoluyla yapılan işleme KVKK md. 5/2-c (sözleşmenin ifası) ve md. 5/2-f (meşru menfaat: hesabın ve verinin güvenliği) hukuki sebeplerine dayanır.

5.2. KVKK Kurumu'nun çerez rehberine göre zorunlu çerezler için açık rıza aranmaz; ancak aydınlatma yapılır. Bu politika bu amaçla sunulur; bağlantısı giriş, kayıt ve Hesap sayfalarının alt bilgisinde her zaman görünür.

## 6. Depolamayı nasıl yönetirsiniz

6.1. **Çıkış yap:** Web sürümünde çıkış yaptığınızda oturum bilgisi tarayıcınızdan silinir. Ortak kullanılan bir bilgisayarda işiniz bitince her zaman çıkış yapın.

6.2. **Tarayıcı ayarları:** Tarayıcınızın gizlilik ya da site verileri ayarlarından web sürümlerinin depoladığı verileri görebilir, silebilir ya da engelleyebilirsiniz. Zorunlu depolamayı engellerseniz web sürümüne giriş yapamazsınız ya da her açılışta yeniden giriş yapmanız gerekir.

6.3. **Gizli pencere:** Tarayıcınızın gizli (özel) penceresinde depolanan veriler pencere kapanınca silinir.

## 7. Üçüncü taraflar ve yurt dışı

7.1. Oturum bilgisi, kimlik doğrulama hizmet sağlayıcımız Supabase'in (Frankfurt, Almanya; AB bölgesi) sunucularında doğrulanır. Web sürümlerinin barındırıldığı hizmet sağlayıcısı (Cloudflare), sayfaları size iletirken IP adresi ve tarayıcı bilgisi gibi teknik bağlantı kayıtlarını işleyebilir. Hizmet sağlayıcılarımızın listesi ve yurt dışı aktarım bilgisi Uzman Aydınlatma Metni'nde, Moyo Ebeveyn Aydınlatma Metni'nde ve Hizmet Sağlayıcılar Listesi'nde (`alt-isleyenler`) yer alır.

7.2. Web sürümleri, bu politikada sayılanlar dışında üçüncü taraf bir hizmetin tarayıcınıza çerez yerleştirmesine izin vermez.

## 8. Haklarınız ve başvuru

KVKK md. 11'deki haklarınızı ve başvuru yollarını Uzman Aydınlatma Metni'nde ve Moyo Ebeveyn Aydınlatma Metni'nde bulabilirsiniz. Sorularınız için: `destek@moyoapp.com.tr`.

## 9. Değişiklikler

9.1. Kullandığımız depolama değişirse bu politikayı güncelleriz; tablo her zaman güncel listeyi gösterir.

9.2. İleride zorunlu olmayan bir çerez ya da depolama (ör. analiz) eklemeye karar verirsek: önce bu politikayı güncelleriz, web sürümüne kabul ve reddin eşit kolaylıkta sunulduğu bir onay ekranı ekleriz ve **açık rızanızı almadan** o depolamayı kullanmayız. Onayınızı istediğiniz an geri alabilirsiniz.

9.3. **Tanıtım siteleri.** Moyo'yu tanıttığımız internet sitelerinde (`moyoapp.com.tr`, `mercek.moyoapp.com.tr`) kullanılan çerezler, çerezsiz sayım ve ileride yalnız onayınızla yüklenebilecek ölçüm ve reklam araçları **Tanıtım Siteleri Çerez Politikası**'nda (`cerez-tanitim`) anlatılır. Uygulamaların içinde ve web sürümlerinde (Moyo Oyun, Moyo Ebeveyn, Moyo Mercek) reklam ya da izleme aracı kullanılmaz.

---

## Politikaya nereden ulaşılır

Yalnız zorunlu depolama kullanıldığı için web sürümlerinde onay ya da bilgilendirme bandı gösterilmez. Bu politikaya giriş, kayıt ve Hesap sayfalarının alt bilgisindeki "Çerez Politikası" bağlantısından, Moyo Mercek'te giriş yaptıktan sonra Hesap › Yasal ve gizlilik altından her zaman ulaşılır. Analiz ya da reklam amaçlı bir çerez eklenirse önce bu politika güncellenir ve onayınız istenir.

---

## Avukata notlar

1. **Depolama listesinin teyidi (Klinik penceresi, 27 Ekim 2026: yapıldı; 20 Kasım 2026: yeniden tarandı):** Moyo Mercek (ClinicApp) web kodu tarandı; 3. bölümdeki tablo gerçek listedir (oturum anahtarı — kayıttaki e-posta, ad ve unvan dahil —, e-posta bağlantısı doğrulama kodu, rehber işareti, bant işareti). `sessionStorage`, çerez ve IndexedDB kullanılmıyor; kullanım ölçümünün oturum kimliği yalnız bellekte. Tanıtım sayfası Google Fonts'u dışarıdan yüklüyordu; yazı tipi sitenin kendi dosyasına alındı (dış istek yok). Web'de satın alma yok (kullanıcı kararı 22 Ekim 2026); koddaki eski iyzico ödeme formu web'de gösterilmez. 20 Kasım 2026 taramasında 27 Ekim'den sonra eklenen anahtarlar bulundu (hesap seçimi, görünüm, menü, kütüphane favorileri, hatırlatma ayarı, ipucu ve "Gördüm" işaretleri; `src/` içinde AsyncStorage anahtarları) ve tablonun son satırına toplandı; çerez ve `sessionStorage` yine yok. Kod değiştikçe yeniden taranmalı. Önizlemeye özgü `demo.*` anahtarları canlı derlemede kullanılmaz.
2. **Barındırma sağlayıcısı (7.1):** 6 Kasım 2026'dan beri Moyo Mercek web `uzman.moyoapp.com.tr` adresinde Cloudflare'da (Worker `moyo-uzman`); tanıtım sayfası `mercek.moyoapp.com.tr` (Worker `moyo-mercek`). Lansmana kadar sayfalar Cloudflare Access kilidinin arkasında; kilit, girişe izin verilen kişiler için Cloudflare'ın kendi oturum çerezini yerleştirir (kilit kalkınca kalkar). Bot koruması gibi özellikler açılırsa Cloudflare kendi zorunlu çerezlerini ekleyebilir; canlıdan önce tarayıcıda bakılıp tabloya ve alt işleyen listesine (`41`) eklenmeli.
3. **Arayüz tercihlerinin "zorunlu" sayılması (3; son satır 20 Kasım 2026'da genişledi):** Kurul rehberi, kullanıcının açıkça yaptığı seçimi hatırlayan depolamayı hangi koşulda zorunlu kabul ediyor? İşlevsel sayılırsa bu satır için onay gerekir ya da tercihler sunucuda (hesaba bağlı) tutulmalı. (12 Aralık 2026: çözüldü, koruyucu seçenek; kalıcı tanımlayıcıya bağlı olmayan tercih kayıtları rızasız, hesap kimliği taşıyan işaretler oturum açmış kullanıcının kendi hizmeti için; görünüm tercihleri ayrı satıra alındı; kaynak hukuk/surumler/arastirma-2026-12-12.md)
4. **Rehberin güncel sürümü:** Dayanak satırında KVKK Kurumu'nun 2022 tarihli çerez rehberi anıldı; güncel sürüm ve varsa yeni Kurul kararları kontrol edilmeli.
5. **Bant gerekliliği:** Yalnız zorunlu depolama varken bant gösterilmesi zorunlu mu, yoksa alt bilgideki bağlantı yeterli mi? Öneri, şeffaflık için tek düğmeli bant.
6. **10 Aralık 2026 taraması (v2):** `clinic-app/src` yeniden tarandı; 20 Kasım'dan sonra eklenen anahtarlar (renk görünümü, takvim görünümü, yan panel, Hızlı erişim, son açılan ve Hızlı erişimdeki danışanların paylaşım kimlikleri, iğnelenen konular, hatırlatma eşitleme işareti) 3. bölümün son satırına eklendi. Bunların bir kısmı çalışma dallarında, ana dala alınınca canlıya girer. Son açılan danışan listesi ad değil, rastgele paylaşım kimliği tutar. Renk görünümü ve takvim görünümü gibi tercihlerin "zorunlu" sayılması not 3'teki soruya bağlıdır. (12 Aralık 2026: çözüldü, not 3 ile birlikte; görünüm tercihleri 3.1'de ayrı satır; kaynak hukuk/surumler/arastirma-2026-12-12.md)
7. **Moyo Ebeveyn web (künye):** künye bu politikayı Moyo Ebeveyn'in web sürümüne de bağlıyor, ama 3. bölüm yalnız Moyo Mercek web'in depolamasını sayıyor. Moyo Ebeveyn web yayında olacaksa onun anahtarları taranıp ayrı satır ya da ayrı politika olarak eklenmeli; olmayacaksa künyeden çıkarılmalı. v2'de değiştirilmedi. 12 Aralık 2026: Moyo Ebeveyn web (`ebeveyn.moyoapp.com.tr`, Cloudflare Access kilidi arkasında) `parent-app` ana dalından tarandı; anahtarlar 3.2'de ayrı tabloda (öneri uygulandı, Oguz onayına bağlı; ürün kararı 36, a). Bellekteki önbellek anahtarları (ör. `incidents:behaviors`, `family-sessions`) tarayıcıya yazılmadığı için tabloda yok. Bilgilendirme bandının ve giriş sayfasındaki bağlantının Moyo Ebeveyn web'de olup olmadığı canlıdan önce tarayıcıda bakılmalı. `tools/legal_seed.py` bu metni yalnız `clinic` ve `web` uygulamalarına yüklüyor; Moyo Ebeveyn'in yasal metin listesinde de görünmesi için tohum aracına `parent` eklenmesi ayrı iş (bu metnin dışında).
