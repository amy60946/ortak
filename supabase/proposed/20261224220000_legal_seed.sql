-- Yasal metin taslakları (üretildi: python3 tools/legal_seed.py; kaynak ortak/hukuk/*.md). Elle düzenleme.
-- Önkoşul: migrations/20261027200000_legal.sql. Yalnız taslak satırlar güncellenir; yayımlanmış sürüm değişmez. Tekrar çalıştırılabilir.

insert into public.legal_documents (key, version, title, apps, requires_acceptance, body_md)
values ('gizlilik', 'v7', 'Gizlilik Politikası', '{parent,child,clinic,web}', false, $md$# Gizlilik Politikası

## Kısaca

> **Bir bakışta**
>
> **Ne topluyoruz?** Ebeveynin hesabı (ad, e-posta), ebeveynin eklediği çocuk profili (ad ya da takma ad, simge ya da ebeveynin seçtiği fotoğraf, yaş grubu), rutinler, adımlar ve onaylar, aile içi mesajlar, oyun kaydı, uzmanın ve ebeveynin girdiği takip kayıtları, abonelik durumu ve içeriği olmayan kullanım kayıtları.
>
> **Neden?** Uygulamaları çalıştırmak: çocuğun rutinlerini ve oyununu ebeveyne bağlamak, ebeveynin isterse uzmanıyla paylaşmasını sağlamak, aboneliği yönetmek, hizmeti güvenli tutmak ve iyileştirmek.
>
> **Kim görür?** Yalnız kendi aileniz. Uzman yalnız siz izin verdiğinizde ve yalnız izin verdiğiniz çocuğu görür; izni istediğiniz an geri alırsınız. Ekibimiz yalnız gerektiğinde, iki adımlı girişle, gerekçe yazarak ve kayıt altında bakar; mesajlarınızı, fotoğraflarınızı ve ses kayıtlarınızı göremez; uzman notlarının metnini yalnız uzmanın izniyle ya da sözleşmedeki talimatıyla, sınırlı süre ve kayıt altında açar.
>
> **Ne yapmıyoruz?**
> - Reklam göstermiyoruz.
> - Verinizi satmıyor, kiralamıyor, pazarlama için kimseyle paylaşmıyoruz.
> - Uygulamalarda sizi ya da çocuğunuzu izlemiyoruz: üçüncü taraf reklam, analiz ya da izleme aracı kullanmıyoruz. Tanıtım sitelerimizde ölçüm aracı (Google Analytics) yalnız çerez bandında onay verirseniz yüklenir (5A. bölüm).
> - Verinizi yapay zekâ hizmetlerine göndermiyoruz.
> - Çocuktan e-posta, telefon, konum, fotoğraf ya da ses almıyoruz. Çocuk yalnız kendi ailesiyle yazışır.
> - Hiçbir gösterge tanı ya da puan değildir.
>
> **Haklarınız:** Verinizi görebilir, düzeltebilir, silebilir, hesabınızı uygulamanın içinden kapatabilirsiniz. Uygulamayı telefonunuzdan kaldırmak hesabınızı ve kayıtlarınızı silmez. Uygulamayı açamıyorsanız hesabınızın silinmesini e-postayla ya da destek formumuzla da isteyebilirsiniz (13. bölüm). Uzmanla paylaşım için verdiğiniz açık rızayı istediğiniz an geri alırsınız. Başvuru: uygulamada Yasal ve gizlilik › KVKK başvurusu ya da `destek@leikki.com.tr` (konu: "KVKK başvurusu"). 30 gün içinde ücretsiz yanıt veririz.

## 1. Biz kimiz, bu metin neyi kapsar?

"İşleten": Leikki'yi işleten gerçek kişi **[AD SOYAD]** (adres ve iletişim aşağıda); bütün yasal metinlerimizde bu kişi "İşleten" diye anılır. "Leikki" ya da "Platform": İşleten tarafından işletilen uygulamaların (Leikki Ebeveyn, Leikki Oyun, Leikki Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer. Bu politika Leikki'nin üç uygulamasını, bu uygulamaların internet sayfalarını ve gönderdiği e-postaları kapsar:

- **Leikki Ebeveyn**: ebeveyn uygulaması (iPhone ve iPad; telefonda "Leikki" adıyla görünür),
- **Leikki Oyun**: çocuğun oyunu (iPhone, iPad ve Android),
- **Leikki Mercek (ailelere dönük ekranlarda Leikki Uzman)**: uzman uygulaması (iPhone, iPad ve web).

Uygulamaların Android sürümleri yayımlandığında bu politika onları da kapsar; Android'e özgü farklar ilgili bölümlerde "Android sürümünde" diye yazılıdır. Leikki'yi tanıtan internet sitelerimiz 5A. bölümdedir.

Kişisel verilerinizin veri sorumlusu İşleten'dir:
**[AD SOYAD]**, [ADRES], MERSİS/VKN: [MERSİS/VKN]
E-posta: `destek@leikki.com.tr` (bütün konular; kişisel veri başvurularında konu satırına "KVKK başvurusu" yazmanızı rica ederiz).

Bu metinde "biz", Leikki'yi işleten bu kişiyi (veri sorumlusunu) anlatır.

Bu politika genel çerçevedir. Hangi verinin hangi hukuki sebeple işlendiğini kişiye göre ayrı ayrı anlatan metinlerimiz şunlardır:

| Kim için | Metin |
|---|---|
| Ebeveynler | Ebeveyn Aydınlatma Metni ([Leikki Ebeveyn Aydınlatma Metni](/yasal/aydinlatma-ebeveyn)) |
| Uzmanlar | Uzman Aydınlatma Metni ([Leikki Mercek Uzman Aydınlatma Metni](/yasal/aydinlatma-uzman)) |
| Leikki Oyun'u oynayan çocuk ve velisi | Çocuk ve Veli Aydınlatma Metni ([Leikki Oyun Aydınlatma Metni (Veli ve Çocuk)](/yasal/aydinlatma-cocuk)) |

Bu politika ile aydınlatma metinleri birlikte okunur.

**Hizmetimizin sınırı:** Leikki sağlık hizmeti sunmaz, tanı koymaz, tedavi önermez; hiçbir gösterge tanı ya da puan değildir. Acil durum ve kriz hizmeti değildir; acil durumda **112** aranır. Leikki sağlık hizmeti, uzaktan sağlık hizmeti ya da tıbbi cihaz değildir; tıbbi bir amaçla tasarlanmamıştır. Uzman istihdam etmeyiz; uzman ile aile arasında aracılık ya da yönlendirme yapmayız. Leikki Mercek, uzmanın kendi tanıdığı aileyle çalışması için bir araçtır.

**Kayıtların niteliği:** Uygulamadaki kayıtlar, kullanıcıların kendi girdiği takip kayıtlarıdır. Leikki bu kayıtları saklar ve gösterir; bir sağlık kaydı, hasta dosyası ya da arşiv sistemi tutmaz.

**Genel ilke:** Leikki, kullanıcıların kendi kayıtlarını tutması ve isterse paylaşması için bir araç sunar. Leikki; ebeveyn, çocuk ve uzman arasındaki ilişkinin, kullanıcıların girdiği kayıtların ve bu kayıtlara dayanarak verilen kararların tarafı değildir ve bunlar için bir sorumluluk ya da yükümlülük üstlenmez. Bu ilke yasanın izin verdiği en geniş ölçüde geçerlidir; kast, ağır kusur, tüketicinin vazgeçilemez hakları ve kişisel verilerin korunmasına ilişkin kanuni yükümlülükler saklıdır. Her kullanıcı kendi girdiği kayıttan sorumludur.

## 2. Leikki Oyun

**Nasıl bağlanır?** Çocuğun e-postası ya da şifresi yoktur. Ebeveyn, Leikki Ebeveyn'de çocuğu için bir profil oluşturur. Sonra Leikki Ebeveyn'in gösterdiği 15 dakika geçerli, tek kullanımlık kodu ya da QR kodu çocuğun cihazına girer. Cihaz bu profile bağlanır ve cihazda kimliği belirsiz bir oturum açılır.

**İşlediğimiz veriler:**
- Ebeveynin girdiği bilgiler: çocuğun adı ya da takma adı, simgesi ya da ebeveynin profil resmi olarak seçtiği fotoğrafı, yaş grubu.
- Cihazın oturum kimliği (rastgele bir kimlik).
- Oyun kaydı: seviye, deneyim puanı, evcil hayvanın durumu, eşyalar, ada düzeni, İnci (oyun içi puan) harcamaları.
- Ebeveynin eklediği rutin ve adımlar (oyunda "macera" olarak görünür) ve çocuğun "Yaptım" ve "Yapamam" işaretleri ("Yapamam" dediğinde seçtiği neden dahil).
- Çocuğun ebeveynine gönderdiği mesajlar (yazı ve hazır çıkartma) ve ödül istekleri.
- Bildirim gönderebilmek için cihazın bildirim anahtarı.
- Kullanım kayıtları (bkz. 5. bölüm).

**İşlemediğimiz veriler:** Çocuktan e-posta, telefon, şifre, konum, fotoğraf, ses, rehber bilgisi almayız. Reklam kimliği kullanmayız.

**Kamera:** Yalnız ebeveynin gösterdiği QR kodu okumak için ve yalnız o ekranda açılır. Okuma cihazın içinde yapılır; görüntü kaydedilmez, hiçbir yere gönderilmez.

**Satın alma ve reklam:** Leikki Oyun'da uygulama içi satın alma ve reklam yoktur. Dış bağlantılar ve ayarlar ebeveyn kapısının arkasındadır.

**İnci:** Oyundaki İnci yalnız ebeveynin onayladığı maceralarla kazanılır ve yalnız oyun içi eşyalara harcanır. Para değildir, satın alınamaz, paraya çevrilemez.

**Kim görür?** Ailedeki ebeveynler. Ebeveyn çocuğu bir uzmanla paylaşırsa uzman çocuğun rutinlerini, adımlarını, "Yaptım" ve "Yapamam" kayıtlarını ("Yapamam" nedeni dahil) görür; oyun kaydını, İnci'yi, Güneş Taşı bakiyesini ve aile içi mesajları görmez.

## 3. Leikki Ebeveyn

**Hesap:** Ad, takma ad, simge, e-posta. Şifreniz bizde açık hâlde durmaz; yalnız kimlik doğrulama sağlayıcımızda geri çevrilemez biçimde (özetlenmiş) saklanır. Google ya da Apple ile girerseniz (isteğe bağlı; Apple yalnız iPhone ve iPad'de): o hesaptaki adınız, e-posta adresiniz (Apple'da isterseniz Apple'ın verdiği gizli iletme adresi) ve sağlayıcının o hesap için verdiği kimlik. Google profil fotoğrafının adresini de gönderir; onu kullanmayız ve göstermeyiz. Şifreniz bize gelmez; rehber, takvim ya da dosyalarınıza erişim istemeyiz. Kullanım Koşullarını kabul edip kaydı tamamlamadan hesap açılmaz; vazgeçerseniz bu bilgiler silinir, kaydı yarıda bırakırsanız da kısa süre içinde kendiliğinden silinir. E-posta ve şifreyle açılan bir kayıtta e-posta adresiniz onaylanmaz ve hesaba hiç girilmezse, adresinizi onaylamanızı hatırlatan kısa bir e-posta göndeririz; onay gelmezse aynı e-postayı bir kez daha göndeririz. Bu e-postalar yalnız onay içindir, tanıtım içermez. Adres kayıttan sonra kısa bir süre içinde onaylanmazsa kayıt kendiliğinden ve kalıcı olarak silinir (ilk hatırlatma geç gittiyse bu süre hatırlatmadan sonra yeniden tanınır); geride yalnız kimseye bağlı olmayan günlük sayı kalır. Hiç hatırlatma gönderilemediyse kayıt silinmez. Davetle açılan hesaplara ve kullanım koşullarını kabul ettiğiniz ya da içinde çocuk profili, danışan veya başka bir üye bulunan hesaplara dokunulmaz. Aynı adresi daha sonra Google ya da Apple ile doğrularsanız, o adresle başlanıp boş kalmış şifreli kayıt kaldırılır.

**Aile ve çocuklar:** Aile adı; çocuk profilleri (ad ya da takma ad, simge ya da isteğe bağlı profil fotoğrafı, yaş grubu; isteğe bağlı cinsiyet ve doğum günü). Çocuğun fotoğrafını profil resmi olarak eklerseniz fotoğraf yalnız ailenize ve çocuğunuzun cihazına açık, özel bir depolama alanında durur; uzman görmez (ona hazır simge gösterilir). Ailenize ikinci bir ebeveyn davet edebilirsiniz; o da aile verisini görür.

**Günlük kullanım:** Rutinler ve adımlar, tekrarlar, hatırlatmalar; çocuğun "Yaptım" ve "Yapamam" işaretleri ("Yapamam" nedeni dahil) ve sizin onayınız ya da reddiniz (isteğe bağlı not ve neden); ödüller; Güneş Taşı ve İnci hareketleri (taş düşürdüğünüzde yazdığınız neden dahil).

**Mesajlar:** Çocuğunuzla aranızdaki yazılar, fotoğraflar, sesli mesajlar, çıkartmalar ve okundu bilgisi. Mesajlardaki fotoğraf ve sesler yalnız ailenize açık, özel bir depolama alanında tutulur.

**Davranış kayıtları:** Yaşanan zor bir anın öncesi, davranış ve sonucu; şiddet derecesi; isteğe bağlı ses kaydı.

**Davranış olayları:** Uzmanınız bir hedef davranış için kayıt istediyse bildirdiğiniz olaylar: tarih ve saat; kayıt türüne göre kaç kez olduğu, öncesi ve sonrası ya da süresi; denediğiniz strateji ve çocuğun buna tepkisi (sizin gözleminizdir, puan değildir).

Leikki'deki kayıtlar, kullanıcıların uygulamayı kullanma alışkanlığına ilişkin kendi girdiği takip kayıtlarıdır; Leikki sağlık verisi ya da başka özel nitelikli veri istemez ve bu amaçla işlemez. Serbest metin alanlarına tanı, ilaç ya da sağlık bilgisi yazmamanızı isteriz. Yine de bu alanlara yazılanlar dahil bütün kayıtlarınız korunur: başka aileler göremez, bir uzmana yalnız açık rızanızla açılır.

**Tanışma yanıtları:** İlk kurulumda verdiğiniz yanıtlar (hedefler, bizi nereden duyduğunuz, çocuğun düzeni, ilgi alanları, motive edenler gibi). Bunları uygulamayı size göre ayarlamak, size destek vermek ve **kimliksiz toplamlar** hâlinde ürünü geliştirmek için kullanırız. Çocuğun bir uzmanla çalışıp çalışmadığı ve geçen hafta bazı davranışların sıklığı (dokuz soru) yalnız açık rızanızla sorulur ve saklanır; rıza vermezseniz atlanır, Aile › Hesap'tan geri alınca silinir. Bu yanıtlar yalnız ileride kişisel öneriler içindir ve başka amaçla kullanılmaz; bugün öneriler bunları kullanmaz.

**Uzman paylaşımı:** Uzmanla paylaşım onaylarınız (hangi metnin hangi sürümünü, ne zaman onayladığınız). Ayrıntı 8. bölümde.

**Ücret:** Leikki Ebeveyn ücretsizdir; uygulamada satın alma ya da abonelik yoktur. Daha önce App Store'dan bir abonelik satın alındıysa satıcı Apple'dır; kart bilgileriniz bize gelmez, biz yalnız aboneliğin durumunu (ürün, dönem sonu, işlem kimliği) görürüz.

**İzinler:** Mikrofon (sesli mesaj ve davranış kaydındaki ses kaydı için, yalnız siz kayda bastığınızda), fotoğraflar (mesaja fotoğraf eklemek ve isterseniz çocuğun profil fotoğrafını seçmek için), bildirimler. İzinleri telefonunuzun ayarlarından istediğiniz an kapatabilirsiniz.

**Kim görür?** Ailenizdeki diğer ebeveyn(ler). Çocuğunuz oyunda kendi maceralarını, sizinle yazışmalarını ve ödüllerini görür. Uzman yalnız sizin izninizle (8. bölüm).

## 4. Leikki Mercek

**Hesap:** Ad, unvan, e-posta, klinik adı, ekipteki rol. Google ya da Apple ile girişte Leikki Ebeveyn için 3. bölümde yazılanlar aynen geçerlidir.

**Karşılama anketi:** Meslek, karşılaşılan zorluklar, yararlı bulunan özellikler, gelme nedeni. Kimliksiz toplamlar hâlinde ürünü geliştirmek için kullanılır.

**Aileyle ilgili kayıtlar:** Uzmanın birlikte çalıştığı aile için girdiği notlar (aile görmez), hedefler ve değerlendirmeler, rutin ve adım önerileri, kayıt istediği hedef davranışlar ve stratejileri, etiketler. Uzman bu alanlara tanı, ilaç ya da sağlık bilgisi yazmamaya özen gösterir.

**Davet bilgileri:** Uzman bir aileyi davet ederken ebeveynin adını ve e-postasını, çocuğun adını ya da takma adını ve yaş grubunu girer. Bu bilgi yalnız daveti iletmek ve ebeveynin onayına sunmak için tutulur. Kullanılmayan davet 3 günde, bağlanmış ama onaylanmamış davet en geç 30 günde silinir. Davet 3 gün geçerlidir; davet başına ebeveyne en çok 3 e-posta (ilk gönderim ve yeniden gönderimler) gider. Bu e-postalar reklam içermez; çocuğun adı ve sağlık bilgisi e-postaya yazılmaz.

**Üyelik:** Leikki Mercek 3 aileye kadar ücretsizdir; daha fazla aile için ücretli paket (Pro ya da Klinik) App Store (Android sürümünde Google Play) üzerinden satılır; kart bilgisi bize gelmez. Paket bitince klinik ücretsiz plana döner; ilk bağlanan 3 aile dışındaki ailelerin verisi silinmez ama uzman o aileleri ücretli paket alınana kadar göremez.

**Web:** Leikki Mercek'in web sürümü yalnız oturumu açık tutmak ve seçimlerinizi hatırlamak için zorunlu tarayıcı depolaması kullanır; analiz ya da reklam çerezi yoktur. Ayrıntı: Web Çerez Politikası ([Leikki Mercek ve Leikki Ebeveyn Web Çerez Politikası](/yasal/cerez-clinicapp-web)).

**Erişim kaydı:** Uzmanın bir çocuğun dosyasını açması, rapor ya da ilerleme notunu yazdırması veya kopyalaması ve kayıtlarda yaptığı ekleme, değiştirme ve silme; hangi uzman, hangi çocuk, hangi işlem ve ne zaman bilgisiyle silinemez bir kayda yazılır. Kayda ad, not ya da davranış metni yazılmaz. Bu kayıt uygulamada aileye ve uzmana gösterilmez; ekibimizin en yetkili rolü yalnız güvenlik ve kötüye kullanım incelemesi, veri ihlali, başvurular ve kanuni yükümlülük için gerekçe yazarak bakar (11. bölüm).

**Uzmanın aile kayıtlarında rolümüz:** Uzmanın birlikte çalıştığı aile hakkında girdiği notlar, hedefler, değerlendirmeler ve öteki kayıtlar bakımından veri sorumlusu uzman ya da kliniğidir; biz bu kayıtları onun adına ve talimatıyla saklayan **veri işleyeniz**. Uzman girdiği her kaydı kendi beyanıyla ve kendi sorumluluğunda girer; Leikki bu içeriği denetlemez, doğrulamaz, bunun için sorumluluk ya da yükümlülük üstlenmez. Bu kayıtlarla ilgili başvurular öncelikle uzmana ya da kliniğe yapılır; biz uzmana teknik olarak yardım ederiz.

## 5. Üç uygulamada ortak kayıtlar

- **Kullanım kayıtları:** Uygulamayı açtığınız günler, oturum sayısı, uygulama sürümü, platform ve hangi ekranın ya da özelliğin kullanıldığını gösteren olay adları. Bu kayıtlarda serbest metin, mesaj içeriği ya da sağlık bilgisi yoktur. Kendi sunucumuzda tutulur; üçüncü taraf analiz aracına gitmez. Amaç: hizmetin çalıştığını ölçmek, hataları bulmak, ürünü geliştirmek.
- **Hata kayıtları (Leikki ve Leikki Mercek):** Uygulamada bir ekran hata verirse hatanın türü, ekran adı, uygulama sürümü, platform ve işletim sisteminin ana sürümü, sizinle ilişkilendirilmeden kendi sunucumuzda tutulur. Bu kayıtlarda hesap, çocuk, oturum ya da cihaz kimliği, IP adresi ve hatanın yazılı mesajı yoktur; üçüncü taraf hata izleme aracına gitmez. Bağlantı yoksa kayıt gönderilene kadar cihazınızda kısa bir süre bekleyebilir; gönderilince ya da süresi dolunca cihazdan silinir. Amaç: hataları bulup düzeltmek.
- **Bildirim kayıtları:** Size giden uygulama içi bildirimler ve okunup okunmadığı. Anlık bildirimin başlığında ya da metninde çocuğunuzun adı, adımın ya da ödülün adı, uzman önerisinin başlığı ve çocuğunuzun yazdığı mesajın başı (en çok 120 karakter) görünebilir (ör. "Efe adımı tamamladı: Diş fırçala"); bu metin Apple'ın bildirim hizmetiyle, Android sürümünde Google'ın bildirim hizmetiyle (Firebase Cloud Messaging) telefona iletilir. Bildirim metnine sağlık bilgisi konmaz. Çocuğa giden hatırlatmaların kaydı da tutulur (hangi adım, hangi gün, gönderildi mi ya da neden atlandı).
- **Trafik kaydı:** Leikki Ebeveyn ve Leikki Oyun'un açıldığı ve aile mesajı gönderildiği zaman ile o andaki IP adresi. Mesajın içeriği bu kayda yazılmaz. Aile içi mesajları barındırdığımız için 5651 sayılı Kanun'un istediği kayıttır; yalnız yetkili makamın usulüne uygun talebinde kullanılır.
- **Giriş kodu deneme kayıtları:** Kod tahminiyle kötüye kullanımı önlemek için hatalı denemeler IP adresiyle birlikte kısa süre (15 dakika ile 1 gün arası) tutulur.
- **Onay kayıtları:** Hangi metni (Kullanım Koşulları, aydınlatma metni, açık rızalar) hangi sürümüyle ve ne zaman onayladığınız.
- **Ekip işlemleri kaydı:** Ekibimizin hesabınızda yaptığı her işlem gerekçesiyle, değiştirilemez bir kayda yazılır.
- **Destek ve başvurular:** Destek formundan ya da e-postayla yazdığınızda e-posta adresiniz, (yazdıysanız) adınız, seçtiğiniz uygulama ve konu, mesajınız ve yazışmamız; KVKK başvurularınızın kaydı. Destek formu yetişkinler içindir.
- **Cihazda kalanlar:** Görünüm tercihleriniz (ör. renk, takvim görünümü, menü düzeni) yalnız kullandığınız cihazda ya da tarayıcıda tutulur, bize gönderilmez.

## 5A. Tanıtım sitelerimiz

Leikki'yi tanıtan internet sitelerimiz (`leikki.com.tr` ve `mercek.leikki.com.tr`) yetişkinlere yöneliktir. Ayrıntı: **Tanıtım Siteleri Çerez Politikası** (`cerez-tanitim`).

- **Çerezsiz sayım:** Kaç kişinin hangi sayfayı açtığını, çerez kullanmadan ve IP adresinizi kaydetmeden toplu olarak sayarız: açılan sayfa, sizi gönderen sitenin adı, kampanya etiketi, dokunulan düğmenin türü ve cihaz türü (telefon, tablet, bilgisayar). Tarayıcınız izlenmek istemediğinizi bildiriyorsa (Do Not Track ya da Global Privacy Control) sayım yapılmaz. Sayım kişiyi tanıtmaz, kendi sunucumuzda tutulur.
- **Ölçüm aracı:** Google Analytics yalnız tanıtım sitelerinde ve yalnız çerez bandında onay verirseniz yüklenir; onay vermezseniz hiç yüklenmez. Hangi verinin kime ve hangi ülkeye gittiği ve dayanağı Tanıtım Siteleri Çerez Politikası'ndadır. Meta pikseli yüklenmez. Bu araçlar Leikki uygulamalarında ve çocuğa ait verilerde kullanılmaz.
- **Önizleme kilidi:** Yayına hazırlanan sayfalar ekibimize kilitlidir. Kilit, giriş yapanı tanımak için zorunlu bir güvenlik çerezi kullanır.

## 6. Hangi amaçla ve hangi hukuki sebeple?

| Amaç | Hukuki sebep (KVKK) |
|---|---|
| Hesap açmak ve girişinizi sağlamak (isterseniz Google ya da Apple ile), aileyi ve çocuk profilini kurmak, çocuğun cihazını bağlamak, adım, onay ve ödül akışını, mesajlaşmayı ve oyunu çalıştırmak | Sözleşmenin kurulması ve ifası (md. 5/2-c) |
| Üyeliği ve ücretsiz plan sınırını yönetmek | Sözleşmenin ifası (md. 5/2-c) |
| Kod denemelerini sınırlamak, güvenlik ve ekip işlemlerini kayda almak | Meşru menfaat (md. 5/2-f) |
| İçeriksiz kullanım ölçümü; kimliksiz toplamlarla ürünü geliştirmek, hatalı çalışan işlevleri bulmak ve yapılan değişikliklerin işe yarayıp yaramadığını ölçmek (tek bir aile ya da çocuğun tanınamayacağı büyüklükte gruplar; rutin, onay, ödül, İnci, hatırlatma, üyelik ve davranış kayıtlarının yazıları değil, yalnız sayıları; davranış kayıtlarına yazılanlar okunmaz; tek istisna: rutin adı yalnız kendi veritabanımızda otomatik olarak bir konu adına (ör. ödev, uyku) çevrilir; ad kimseye gösterilmez, kopyalanmaz ve yapay zekâ servisine gönderilmez) | Meşru menfaat (md. 5/2-f) |
| Aileleri Leikki Ebeveyn'i kullanma biçimine göre gruplamak (aile grupları: kayıt tarihi, uygulamaya girilen günler, oyunun bağlı olup olmaması) ve buna göre destek önceliği belirlemek, sorun yaşayan hesapları bulmak, ürünün odağını seçmek. Gruplar fiyat, erişim ya da tanıtım farkı için kullanılmaz; çocuğun verisi, uzman bağlantısı ve tanışma yanıtları gruplara girmez | Meşru menfaat (md. 5/2-f); itiraz hakkınız 14. bölümde |
| Rutini zorlaşan ailelere uygulama içinde rutin önerisi ve destek sunmak için çocuğun Leikki'deki rutin gidişine bakmak (rutin tamamlama oranı, "Yapamam" yanıtları, onay bekleyen adımlar, son 12 hafta). Bu incelemede çocuğun adı gösterilmez, yalnız yaş grubu görünür; puan, tanı ya da risk derecesi üretilmez; davranış kayıtları, mesajlar ve uzman kayıtları girmez | **Meşru menfaat** (md. 5/2-f). Leikki Ebeveyn'de **Aile › Hesap**'tan istediğiniz an kapatırsınız; ailede bir ebeveyn kapatınca ailedeki hiçbir çocuğun gidişine bakılmaz |
| Ödeme kayıtlarını saklamak, resmî makamların usulüne uygun taleplerini yanıtlamak, KVKK başvurularını yanıtlamak, 5651 sayılı Kanun'un istediği trafik kaydını tutmak | Hukuki yükümlülük (md. 5/2-ç) |
| Onay kayıtlarını ve ekip işlemleri kaydını hak ve savunmalarımız için saklamak | Bir hakkın tesisi, kullanılması veya korunması (md. 5/2-e) |
| Uzmanın davetini ebeveyne iletmek (davet e-postası ve davet kaydı) | Meşru menfaat (md. 5/2-f) |
| Hizmetle ilgili bildirimleri ve e-postaları göndermek (doğrulama, şifre sıfırlama, hatırlatma, hesap bilgisi) | Sözleşmenin ifası (md. 5/2-c) |
| Destek taleplerini yanıtlamak; talebiniz üzerine ilgili kayıtlara gerekçeyle bakmak ve yazılı isteğinizle düzeltmek (9. bölüm) | Sözleşmenin ifası (md. 5/2-c) ve meşru menfaat (md. 5/2-f); düzeltmede düzeltme hakkınız (md. 11/1-d) ve hukuki yükümlülük (md. 5/2-ç) |
| Çocuğun ve uygulamada bıraktığınız kayıtların uzmanla paylaşılması; önceki uzman kayıtlarının yeni uzmana açılması | **Açık rıza** (md. 5/1 ve md. 6/3-a; serbest metne yazılmış olabilecek bilgiler için de koruma sağlar). Her biri ayrı ekranda, isteğe bağlı, istediğiniz an geri alınabilir |

Her işlemin ayrıntılı dayanağı ilgili aydınlatma metnindedir. Açık rıza vermemeniz uygulamanın temel kullanımını engellemez.

## 7. Çocukların gizliliği

- Çocuğun profilini ebeveyn (veli ya da yasal temsilci) oluşturur ve yönetir. Çocuğun verisi velinin bilgisi ve kararıyla işlenir.
- Yaş çocuğa sorulmaz; doğum gününü ya da yaş grubunu ebeveyn girer.
- Çocuktan doğrudan iletişim bilgisi, konum, fotoğraf ya da ses alınmaz.
- Çocuk yalnız kendi ailesiyle yazışır; yabancıyla iletişim kurabileceği bir alan yoktur.
- Oyunda reklam ve satın alma yoktur. Dış bağlantılar ebeveyn kapısının arkasındadır.
- Leikki Oyun'da ve çocuğa ait verilerde üçüncü taraf analiz, reklam ya da izleme aracı kullanılmaz. Oyun verisi reklam ya da analiz için kimseye verilmez; bildirim göndermek için yalnız Apple'ın bildirim hizmeti kullanılır (Android sürümünde çocuğa anlık bildirim gönderilmez). Kullanım kayıtları yalnız kendi sunucumuzda tutulur (5. bölüm).
- Çocuğun telefonunda izin verildiyse çocuğun cihazına anlık bildirim gider: ara sıra genel bir haber ya da ebeveynin seçtiği saatte adım hatırlatması. Bu ayar açık başlar; ebeveyn Leikki Ebeveyn'den istediği an kapatabilir. Sıklığı sınırlıdır; ebeveyn ayarlar ve duraklatabilir. Metin geneldir; rutin ya da macera adı, not ya da kişi adı taşımaz.
- Çocuğa oyunun içinde, yaşına uygun dille kısa bir bilgi gösterilir ([Leikki Oyun Aydınlatma Metni (Veli ve Çocuk)](/yasal/aydinlatma-cocuk)).
- Veli, çocuğun verisini Leikki Ebeveyn'den görür ve düzeltir; cihaz bağlantısını kapatabilir; hesabını silerek (ailede başka ebeveyn yoksa) aileyi ve çocuk profillerini silebilir; tek bir çocuk profilinin ya da yalnız oyun yedeğinin silinmesini başvuruyla isteyebilir (13. bölüm); çocuk adına KVKK başvurusu yapabilir.
- Çocuğun verisi bir uzmanla yalnız velinin açık rızasıyla paylaşılır.

## 8. Uzmanla paylaşım

- **Uzmanları doğrulamıyoruz.** Uzmanın kimliğini, unvanını ve meslek yetkisini kontrol etmeyiz; uzman hakkında bir doğrulama ya da yetki beyanı göstermeyiz. Uzmanın adı ve unvanı kendi beyanıdır. Paylaşmadan önce uzmanı gerçek hayatta tanıdığınızdan emin olun.
- **Paylaşımı siz başlatırsınız.** Uzmanın davetini açarsınız, çocuğun bilgisini kontrol edersiniz, "Bu uzmanı tanıyorum ve çocuğun velisiyim" kutusunu işaretler ve açık rıza verirsiniz.
- **Uzman ne görür?** Paylaştığınız çocuğun profil bilgilerini (ad ya da takma ad, simge, yaş grubu; girdiyseniz doğum günü ve cinsiyet) ve ailedeki ebeveynlerin adını; çocuğa verilen rutin ve adımları, adımların durumunu ve değişiklik geçmişini; çocuğun "Yaptım" ve "Yapamam" işaretlerini ("Yapamam" nedeni, çocuk seçtiyse); onay ve ret kararlarınızı (verdiğiniz Güneş Taşı sayısı dahil), adıma eklediğiniz notu ve motivasyon yanıtınızı; davranış kayıtlarını (eklediyseniz ses kaydı dahil), bildirdiğiniz davranış olaylarını ve "Bugün olmadı" işaretlerini; randevulara verdiğiniz yanıt ve notu; uzmanın önerilerine verdiğiniz kararları. Paylaşımdan önceki rutin ve davranış geçmişi de görünür. Bunlar uygulamada sizin ve çocuğunuzun bıraktığı kayıtlardır. Bu kayıtları davet eden uzman, kliniğin sahibi ve sahibin bu paylaşımı atadığı ekip üyeleri yalnız sizin açık rızanızla görür; paylaşımı durdurduğunuz an erişimleri biter. Uzman bunları yalnız okur, değiştiremez. Aile içi mesajları (fotoğraf ve sesler dahil), İnci hareketlerini, Güneş Taşı bakiyesini ve harcamalarını, ödülleri, oyun kaydını ve tanışma yanıtlarınızı görmez.
- **Siz ne görürsünüz?** Uzmanın gönderdiği rutin ve adım önerilerini ve kaydetmenizi istediği hedef davranışları. Uzmanın kendi notlarını görmezsiniz.
- **Uzman değişirse:** İsterseniz, ayrı bir açık rızayla, önceki uzman(lar)ın kayıtları yeni uzmanınıza yalnız okunur olarak açılır. Önceki uzmanın adı ve iletişim bilgileri gösterilmez.
- **Geri alma:** Paylaşımı ve önceki kayıtların aktarımını Uzmanım bölümünden istediğiniz an durdurursunuz. Uzmanın erişimi hemen sona erer.
- **Davetten önce:** Uzmanınız sizi davet ederken çocuğunuzun adını ve yaş grubunu girmiş olabilir. Bu bilgi siz onaylayana kadar yalnız davet kaydında durur; onaylamazsanız ya da süre dolarsa silinir.
- **Uzman ile aile arasındaki ilişki:** Uzman ile aile arasındaki mesleki ilişki (hizmet, ücret, randevu, iletişim ve öneriler) yalnız onların arasındadır; Leikki bu ilişkinin tarafı, aracısı ya da güvencesi değildir. Her kullanıcı kendi girdiği kayıttan sorumludur.

## 9. Ekibimizin erişimi

Ekibimiz hesap bilgilerinize ve kullanım kayıtlarınıza yalnız şu amaçlarla bakar: destek talebinizi yanıtlamak, güvenlik ve kötüye kullanım incelemesi, abonelik sorunları ve kanuni yükümlülükler.

- Giriş iki adımlı doğrulamayla yapılır; her ekip üyesinin yalnız işine yeten bir rolü vardır.
- Bir şeyi değiştiren her işlem için gerekçe yazılır ve işlem değiştirilemez, silinemez bir kayda geçer.
- **Destek için kayıtlarınıza bakmak:** destek talebinizde ekibimizin en yetkili rolü (sahip), talep numarasını ve gerekçesini yazarak, yalnız o aile için son 90 günün rutinlerini, ödül ve İnci hareketlerini ve davranış kayıtlarınızı görebilir. Davranış kaydının yazılı kısmı yalnız talebiniz bir davranış kaydıyla ilgiliyse açılır. Kayıtlarınız yalnız ailenize kayıtlı bir ebeveynin, kayıtlı e-posta adresinden yazdığı talep üzerine açılır. Her açılış gerekçesiyle silinemez bir kayda geçer; istediğinizde açılışların listesini veririz.
- **Yazılı isteğinizle düzeltme:** ekibimiz bir kaydı yalnız hesabınıza kayıtlı e-posta adresinden yazdığınız ve "Bu talebi siz mi gönderdiniz?" sorumuza aynı adresten onay verdiğiniz istek üzerine düzeltir. Düzeltilebilenler: çocuğun adı ve doğum günü; ebeveynin adı ve takma adı; rutinin başlığı, açıklaması, başlangıç ve bitiş günü, hatırlatması; davranış kayıtlarının ve uzmanınıza bildirdiğiniz davranış olaylarının zamanı, yazıları, şiddeti, sayısı ve süresi. Silme, onay, İnci ya da Güneş Taşı değişikliği bu yolla yapılmaz. Eski ve yeni değer, isteğiniz ve gerekçe 3 yıl saklanır; hesabınızı silerseniz değerler silinir. Düzeltilen kayıtta "destek tarafından düzeltildi" işareti görünür; kayıt uzmanınızla paylaşılıyorsa uzmanınız da görür.
- Mesaj içerikleri, fotoğraflar ve ses kayıtları ekip ekranlarında **gösterilmez**.
- **Uzman kayıtları:** uzmanın notları, seans kayıtları ve aileye gönderdiği raporlar için veri sorumlusu uzmandır; biz onun adına ve talimatıyla işleriz. Uzmanın notları, seans kayıtları ve rapora kendi yazdığı not ("Uzmanınızın notu") destek ve yönetim ekranlarında gösterilmez; ekibimiz bunları açmaz ve düzeltmez. Ekibimizin en yetkili rolü, uzmanın ya da ailenin destek talebini çözmek, hizmetin düzgün çalışması için bildirilen ya da sistemin bulduğu bir hatayı gidermek, güvenlik ya da kötüye kullanım incelemesi ve kanuni yükümlülük için, uzmanın sözleşmedeki talimatıyla ve gerekçe yazarak, aileye gönderilmiş bir raporun ailenin kayıtlarından üretilen kısmına (sayılar, tablolar ve grafikler) bakabilir. Her açılış silinemez bir kayda geçer; uzman istediğinde açılışların listesini veririz. Aileye gönderilmiş rapor değiştirilmez. Ebeveynin isteğiyle uzman kaydı değiştirilmez; bu tür istekleri uzmana iletiriz.
- Tanışma yanıtlarını kişi bazında yalnız yönetim panelinde sahip yetkisi olan kişi, gerekçe yazarak görür ve her açılış kayda geçer: rızaya bağlı dokuz yanıtı yalnız öneri sistemini hazırlamak için, öteki yanıtları yalnız destek için. Destek ekranlarında tanışma yanıtları görünmez. Öteki ekip üyeleri yalnız kimliksiz toplamları görür.

## 10. Hizmet sağlayıcılarımız ve yurt dışına aktarım

Hizmeti sunmak için bizim adımıza ve talimatımızla çalışan hizmet sağlayıcılar kullanırız. Bunlar veriyi yalnız bu iş için işler, kendi amaçları için kullanamaz. Verinizi paylaştığımız bu sağlayıcılar, verinizi bu politikada anlattığımız korumayla aynı ya da ona eşdeğer bir düzeyde korumakla yükümlüdür; bunu her biriyle yaptığımız sözleşme (veri işleme ve gizlilik şartları) güvence altına alır. Verinin bu sağlayıcılara ve yurt dışına aktarılmasının amacı yalnız hizmeti çalıştırmaktır (veritabanı, depolama, e-posta, ödeme, bildirim).

| Sağlayıcı | Ne için | Konum |
|---|---|---|
| Supabase | Veritabanı, kimlik doğrulama, dosya depolama, sunucu işlevleri | Frankfurt, Almanya; AB bölgesi |
| Apple | App Store satışı ve aboneliği (satıcı Apple'dır), anlık bildirim (APNs) | ABD / AB |
| Google | Android sürümünde: anlık bildirim (Firebase Cloud Messaging; Google Analytics kapalı) ve Leikki Mercek üyeliğinin Google Play'de satışı (satıcı Google'dır) | Küresel |
| RevenueCat | Leikki Mercek üyelik durumunun doğrulanması. Leikki Ebeveyn'de bugün satış olmasa da uygulama iPhone ve iPad'de oturum açtığınızda hesabınızın rastgele kimliğini RevenueCat'e iletir | ABD |
| Resend | İşlem e-postaları (hesap doğrulama, şifre sıfırlama ve e-posta değişikliği, uzman daveti, açıksa Leikki Mercek üyelik bildirimleri) ve destek yazışmalarına giden yanıtlar | ABD / AB |
| Cloudflare | Alan adı; ekip yönetim panelinin, Leikki Mercek ve Leikki Ebeveyn web sürümlerinin ve tanıtım sitelerinin barındırılması; destek@ adresine gelen e-postaların alınıp destek kaydına iletilmesi (e-posta orada saklanmaz) | Küresel ağ |

Güncel ve ayrıntılı liste: **Hizmet Sağlayıcılar (Alt İşleyenler) Listesi** ([Hizmet Sağlayıcılar (Alt İşleyenler) Listesi](/yasal/alt-isleyenler)). Yeni bir sağlayıcı eklemeden önce listeyi güncelleriz. Tanıtım sitelerindeki ölçüm ve reklam araçları 5A. bölümdedir.

**Yurt dışı:** Bu sağlayıcıların bazı sunucuları Türkiye dışındadır. Aktarımda her sağlayıcının veri işleme sözleşmesindeki güvencelere dayanırız; sözleşmelerin bağlantıları Hizmet Sağlayıcılar listesindedir. Aktarılan ülke için Kurul'un yeterlilik kararı ya da sağlayıcıyla imzalanmış Kurul standart sözleşmesi bulunduğunda ona dayanır, standart sözleşmeyi imzadan sonra 5 iş günü içinde Kurul'a bildiririz.

**Apple ve Google:** App Store'dan ya da (Android sürümünde) Google Play'den satın aldığınızda satıcı Apple ya da Google'dır; ödeme bilgileriniz onların kendi gizlilik politikasına tabidir. **Google ya da Apple ile giriş (isteğe bağlı):** düğmeye dokununca o şirketin kendi giriş ekranı açılır. Girişte Google ve Apple, sizin onlardaki hesabınız bakımından bağımsız veri sorumlusudur; bu yüzden yukarıdaki tabloda değil burada yazılıdır. Orada verdiğiniz bilgiler ve hangi uygulamaya girdiğiniz bilgisi o şirketin gizlilik politikasına tabidir. Giriş sırasında onlara çocuğunuza, ailenize ya da danışanlara ait bilgi göndermeyiz. Google ya da Apple ile girmeyi seçtiğinizde giriş, sizin o şirketteki hesabınızla ve o şirketin koşullarıyla yapılır; bu adımda verinizi biz aktarmayız, o şirket bize yalnız giriş bilgilerini (ad, e-posta, hesap kimliği; Google ayrıca profil fotoğrafı adresini, onu kullanmayız) iletir.

**Kanuni zorunluluk:** Mahkeme, savcılık ya da yetkili bir kamu kurumunun usulüne uygun talebi olursa veriyi yalnız talep kapsamında paylaşırız. Kanun yasaklamıyorsa sizi bilgilendiririz.

**İşletme devri:** Leikki'nin işletmesi başka bir kişiye ya da şirkete devredilirse veriler aynı amaçlarla ve aynı koruma düzeyiyle devralan tarafa geçebilir. Bunu önceden bildiririz; hesabınızı silme hakkınız saklıdır.

## 11. Güvenlik

- Bütün bağlantılar şifrelidir (TLS).
- Veritabanında her kullanıcı yalnız kendi ailesini ya da kliniğini görebilir (satır düzeyi güvenlik). Çocuğun cihazı yalnız kendi profilini görür.
- Mesaj fotoğrafları, çocuk profil fotoğrafları ve ses kayıtları özel depolama alanlarında durur; yalnız kısa süreli, imzalı bağlantıyla açılır.
- Ekip paneli iki adımlı doğrulama, rol, gerekçe ve silinemez kayıtla korunur.
- Leikki Ebeveyn ve Leikki Mercek'te iki adımlı doğrulamayı hesap ayarlarındaki Güvenlik bölümünden kendiniz açabilirsiniz; isteğe bağlıdır. Açarsanız yeni girişte şifrenizden sonra telefonunuzdaki doğrulama uygulamasının kodu istenir. Kurtarma kodlarınızın yalnız geri çevrilemez özetini tutarız.
- Leikki Mercek kullanılmadığında birkaç dakika sonra kilitlenir ve kilitliyken ekranı görünmez; cihaz kilidi, doğrulama kodu ya da şifreyle açılır. Yüz ve parmak izi bilgisi cihazda kalır, bize gelmez.
- Uzmanın çocuk kayıtlarını açması, dışa aktarması ve değiştirmesi silinemez bir erişim kaydına yazılır (4. bölüm).
- Bir veri ihlali olursa yasal süreler içinde Kişisel Verileri Koruma Kurulu'na ve etkilenen kişilere bildiririz.

Hiçbir sistem kusursuz değildir. Şifrenizi kimseyle paylaşmayın; çocuğunuzun cihazına bağlantı kodunu yalnız siz girin.

## 12. Ne kadar saklıyoruz?

| Veri | Süre |
|---|---|
| Hesap, aile ve klinik verisi | Hesap silinene kadar; silince gecikmeden silinir |
| Uzmanın aile kayıtları | Klinik ya da (tek kişilik klinikte) uzman hesabı silinene kadar. Ebeveyn paylaşımı geri alınca uzmanın aile kayıtlarına erişimi biter (önceki kayıtlar dahil); uzmanın kendi notları onda kalır. Aile ya da çocuk profili silinince uzmanın aile verisine erişimi hemen biter; o çocuğa ait uzman kayıtları 30 gün yalnız uzmana salt okunur açık kalır, sonra silinir. Kliniğin ücretli paketi bitince kayıtlar silinmez; ilk bağlanan 3 aile dışındaki ailelerin kayıtlarına uzmanın erişimi kapanır, ücretli paket alınınca açılır |
| Kullanılmayan davet bilgisi | 3 gün; bağlanmış ama onaylanmamış davet en geç 30 gün |
| Tamamlanmamış kayıt (Google ya da Apple ile başlayıp Kullanım Koşullarını kabul etmeden bırakılan) | Kısa süre; kendiliğinden silinir |
| E-postası onaylanmamış ve hiç girilmemiş şifreli kayıt (içinde çocuk profili, danışan ya da başka üye yoksa) | Kayıttan sonra kısa bir süre; onaylanmazsa kendiliğinden ve kalıcı olarak silinir (hiç hatırlatma gönderilemediyse silinmez) |
| Onay hatırlatmalarının kaydı (kime, kaçıncı hatırlatma, ne zaman gönderildiği ve son gün) | Hesap onaylanınca ya da silinince silinir |
| Giriş kodu deneme kayıtları | 15 dakika ile 1 gün arası |
| Ekip işlemleri kaydı | 5 yıl; silinen kullanıcının e-postası bu kayda yazılmaz |
| Uzman erişim kaydı (içerik yok) | 5 yıl; uzman ya da çocuk silinse de süre dolana kadar kimlik numarasıyla kalır |
| İki adımlı doğrulama kaydı ve kurtarma kodlarının özeti | Doğrulama kapatılana ya da hesap silinene kadar |
| Abonelik ve ödeme kayıtları | 10 yıl (vergi ve ticaret mevzuatının istediği süre) |
| Bildirim kayıtları | 12 ay; isterseniz daha önce silersiniz |
| Çocuğa hatırlatma kayıtları | Kısa süre; kendiliğinden silinir |
| Trafik kaydı (IP ve zaman) | 1 yıl (5651 sayılı Kanun); hesap silinse de bu süre dolunca silinir |
| Kullanım kayıtları | 25 ay; sonra yalnız kimliksiz toplamlar kalır |
| Hata kayıtları (kimliksiz; Leikki ve Leikki Mercek) | En çok 90 gün |
| KVKK başvuru kayıtları | Başvuru kapandıktan sonra 3 yıl |
| Destek talepleri | Talep kapandıktan sonra 2 yıl; istenmeyen (spam) iletiler 30 gün |
| Destek için kayıtlara bakma ve düzeltme kayıtları (uzman kayıtları için verilen izinler dahil) | 3 yıl; hesap ya da aile silinince bakma kaydı silinir, düzeltmenin eski ve yeni değeri boşaltılır, yalnız hangi alanın ne zaman düzeltildiği kalır |
| Destek önerilerinin kapatıldığını gösteren kayıt | Yeniden açana ya da hesabınız silinene kadar; gidiş sonuçları saklanmaz |

Silinen veriler yedeklerden de en geç 30 gün içinde kendiliğinden çıkar. Süresi dolan veriyi en geç 3 ay içinde siler, yok eder ya da kimliksiz hâle getiririz; bunun çoğunu her gece çalışan otomatik silme yapar, üç ayda bir de elle gözden geçiririz.

## 13. Hesabınızı silmek

- **Leikki Ebeveyn ve Leikki Mercek:** Leikki Ebeveyn'de Aile › Hesap › Hesabımı sil, Leikki Mercek'te Hesap › Hesabı sil. Ailede başka ebeveyn yoksa aile, çocuk profilleri ve onlara bağlı her şey (rutinler ve adımlar, mesajlar, fotoğraflar, ses kayıtları, İnci ve taş hareketleri, oyun yedekleri, uzman paylaşımları) silinir; uzmanın aile verisine erişimi hemen biter. Uzmanın bu çocuklar için tuttuğu kendi notları ve hedefleri, uzmanın kendi kaydına alabilmesi için 30 gün daha yalnız uzmana açık kalır, bu sürede yeni bilgi eklenemez ve sonra silinir. Başka ebeveyn varsa aile onda kalır, yalnız sizin hesabınız silinir. Tek kişilik klinikte klinik ve kayıtları silinir; ekipte başka uzman varsa klinik kalır.
- **Leikki Oyun:** Çocuğun ayrı hesabı yoktur. Ebeveyn, Leikki Ebeveyn'den çocuğun cihaz bağlantısını kaldırabilir ya da hesabını silerek (ailede başka ebeveyn yoksa) aileyi silebilir; oyunun bağlantısı kapanır ve oyun bu cihazdaki kaydı siler (sunucudaki yedek, aile silinmedikçe kalır ve yeni kodla geri gelir). Bir çocuğun profilini ya da yalnız oyun yedeğini silmek isterseniz aşağıdaki yoldan başvurabilirsiniz; en geç 30 gün içinde sileriz.
- **Google ya da Apple ile girdiyseniz:** şifreniz yoksa silmeden önce kimliğinizi doğrulamak için aynı yolla yeniden giriş istenir. Apple ile girdiyseniz silerken uygulamamızın Apple'daki giriş iznini de kaldırmaya çalışırız; kaldırılamazsa hesabınız yine silinir, izni Apple Kimliği ayarlarınızdan da kaldırabilirsiniz.
- **Uygulamayı kaldırmak silmez:** Uygulamayı telefonunuzdan kaldırmak hesabınızı ve kayıtlarınızı silmez. Silmek için yukarıdaki hesap silme yolunu kullanın.
- **Uygulamayı açmadan:** Uygulamayı açamıyorsanız hesabınıza kayıtlı e-posta adresinizden `destek@leikki.com.tr` adresine yazın (konu: "KVKK başvurusu: hesap silme") ya da `https://leikki.com.tr/destek` sayfasındaki destek formunda "Kişisel veriler (KVKK)" konusunu seçin. Talebinizi, hesabınıza kayıtlı adrese gönderdiğimiz doğrulama iletisini onayladığınızda işleme alırız; en geç 30 gün içinde sonuçlandırır ve aynı adrese bildiririz. Saklamak zorunda olduğumuz kayıtları ve sürelerini 12. bölümde yazdık.
- **Abonelik:** Leikki Mercek'te ücretli paketiniz varsa hesabı silmek aboneliği durdurmaz. Aboneliği iPhone ya da iPad'de Ayarlar › adınız › Abonelikler'den, Android sürümünde Google Play › Ödemeler ve abonelikler'den ayrıca iptal edin.
- Kanunen saklamak zorunda olduğumuz kayıtlar (ör. ödeme kayıtları) ve ekip işlemleri kaydı, sizi doğrudan tanıtan bilgi (e-posta) çıkarılarak süresi dolana kadar saklanır.

## 14. Haklarınız ve başvuru

KVKK md. 11 uyarınca şunları isteyebilirsiniz: verinizin işlenip işlenmediğini öğrenmek; işlenmişse bilgi istemek; işleme amacını ve amacına uygun kullanılıp kullanılmadığını öğrenmek; yurt içinde ya da yurt dışında kimlere aktarıldığını bilmek; eksik ya da yanlışsa düzeltilmesini, şartları oluşmuşsa silinmesini ya da yok edilmesini ve bunların aktarılan kişilere bildirilmesini istemek; yalnız otomatik sistemlerle yapılan bir analizin aleyhinize sonucuna itiraz etmek; kanuna aykırı işleme yüzünden zarara uğradıysanız zararın giderilmesini istemek.

**Aile gruplarına ve destek önerilerine itiraz:** Destek önerilerini Leikki Ebeveyn'de **Aile › Hesap**'tan kendiniz hemen kapatabilirsiniz. Aile gruplarına ve destek önerilerine (6. bölüm) md. 11/1-g ve meşru menfaate dayalı işlemeye itiraz yoluyla itiraz edebilirsiniz; itirazınızı 30 gün içinde yanıtlarız. Gruplar hakkınızda hukuki ya da benzeri önemli bir sonuç doğuran otomatik karar vermez.

**Kendiniz hemen yapabilecekleriniz:** profil ve çocuk bilgilerini düzeltmek, uzman paylaşımını geri almak, cihaz bağlantısını kapatmak, hesabınızı silmek.

**Uzmanın kayıtları:** Uzmanın yazdığı notlar ve öteki aile kayıtları için veri sorumlusu uzmandır (4. bölüm). Bu kayıtlarla ilgili başvurunuzu uzmana yapın. Başvuru bize gelirse en kısa sürede uzmana iletir, size haber veririz.

**Açık rızanızı geri almak:** Uzmanla paylaşım ve önceki uzman kayıtlarının yeni uzmana açılması için verdiğiniz açık rızayı Leikki Ebeveyn'de Uzmanım bölümünden istediğiniz an geri alırsınız (paylaşım için uzmanın sayfasında "Uzmanı kaldır"); uzmanın erişimi hemen biter. Tanıtım iletisi göndermeye başlarsak bunun iznini 15. bölümde anlatıldığı gibi kapatırsınız. Mikrofon, fotoğraf ve bildirim izinlerini telefonunuzun ayarlarından kapatırsınız. Rızayı geri almanız, o ana kadar yapılmış işlemeyi geçersiz kılmaz.

**Başvuru yolları:** uygulamada Yasal ve gizlilik › KVKK başvurusu (Leikki Ebeveyn'de Aile › Hesap altında, Leikki Mercek'te Hesap altında; hesabınıza bağlıdır, kimliğinizi ayrıca kanıtlamanız gerekmez); `destek@leikki.com.tr` (kayıtlı e-posta adresinizden; konu satırına "KVKK başvurusu" yazın); 1. bölümdeki adrese yazılı ve imzalı; KEP: [KEP ADRESİ].

Başvurunuzu en geç **30 gün** içinde **ücretsiz** yanıtlarız. Çocuğunuz adına veli olarak başvurabilirsiniz. Yanıttan memnun kalmazsanız Kişisel Verileri Koruma Kurulu'na şikâyette bulunabilirsiniz. Ayrıntı: **KVKK Başvuru Usulü** ([KVKK Başvuru Usulü](/yasal/kvkk-basvuru)).

## 15. E-postalar ve bildirimler

Size yalnız hizmetle ilgili e-postalar göndeririz: e-posta doğrulama, şifre sıfırlama, uzman daveti, abonelik ve hesap bilgileri. Bunlar reklam içermez. Şu an tanıtım iletisi göndermiyoruz; başlarsak önce ayrıca izninizi isteriz. Hesap, güvenlik ve yasal metin değişikliği iletileri tanıtım değildir; bunları kapatamazsınız. Hangi bildirimleri alacağınızı uygulamanın bildirim ayarlarından seçersiniz; anlık bildirimleri telefonunuzun ayarlarından da kapatabilirsiniz. Telefonla (SMS) doğrulama bugün yoktur; açılırsa telefon numarasının nasıl işleneceği önceden ayrıca bildirilir.

## 16. Değişiklikler

Her metnin bir yürürlük tarihi vardır. Yayımlanan metin değiştirilmez; değişiklik yeni yürürlük tarihiyle yayımlanır ve önceki metinler saklanır.

- **Önemli değişiklikte** (ör. yeni bir veri türü, yeni bir amaç, yeni bir yurt dışı sağlayıcı) uygulamayı açtığınızda neyin değiştiğini kısa bir özetle gösteririz. Onay gerektiren metinlerde yeniden onayınızı isteriz.
- **Küçük değişiklikte** (yazım, açıklama) bu sayfayı güncelleriz ve yürürlük tarihini değiştiririz.

Yürürlük tarihi: [TARİH]

## 17. İletişim

İşleten (kimlik ve adres: 1. bölüm)
E-posta: `destek@leikki.com.tr` (kişisel veri başvurularında konu: "KVKK başvurusu")
$md$)
on conflict (key, version) do update set title = excluded.title, apps = excluded.apps,
  requires_acceptance = excluded.requires_acceptance, body_md = excluded.body_md, body_tpl = null
where public.legal_documents.status = 'draft';

insert into public.legal_documents (key, version, title, apps, requires_acceptance, body_md)
values ('aydinlatma-ebeveyn', 'v7', 'Leikki Ebeveyn Aydınlatma Metni', '{parent}', true, $md$# Leikki Ebeveyn Aydınlatma Metni

## Kısaca

- Veri sorumlusu İşleten'dir (2. bölüm). Sorularınız için: `destek@leikki.com.tr`.
- Hesabınızı, ailenizi, çocuklarınızın profilini, rutinleri, ödülleri ve mesajları yalnız uygulamayı çalıştırmak için işleriz.
- **Reklam yok. Verinizi satmayız. Sizi izlemeyiz:** uygulamada reklam ağı, üçüncü taraf analiz ya da izleme aracı kullanmayız.
- Tanı ya da ilaç sormayız. Leikki'deki kayıtlar, kullanıcıların uygulamayı kullanma alışkanlığına ilişkin kendi girdiği takip kayıtlarıdır; Leikki sağlık verisi ya da başka özel nitelikli veri istemez ve bu amaçla işlemez. Not alanlarına tanı, ilaç ya da sağlık bilgisi yazmamanızı isteriz; bütün kayıtlarınızı ek önlemlerle koruruz.
- Çocuğunuzun kayıtları bir uzmanla yalnız siz seçerseniz ve ayrıca onay verirseniz paylaşılır. Paylaşılanlar uygulamada bıraktığınız kayıtlardır. Paylaşımı istediğiniz an durdurursunuz.
- Verilerinizi hizmeti çalıştırmak, güvenliği sağlamak, bildirim ve e-posta göndermek için yurt dışındaki hizmet sağlayıcılarımıza aktarırız. Hangi sağlayıcıya, hangi ülkeye, hangi veriyi ve neden aktardığımız 5.5 ve 5.6'dadır.
- Bu metin sizi bilgilendirmek içindir. Sizden onay ya da kabul istemez. Açık rızanız gereken işlemler için ayrı bir ekranda ayrı onay isteriz (Açık Rıza Metinleri).
- Hesabınızı uygulamanın içinden silebilirsiniz. Ailede başka ebeveyn yoksa ailenin bütün verisi de silinir. Uygulamayı telefonunuzdan kaldırmak hesabınızı ve kayıtlarınızı silmez.
- Haklarınız için uygulama içinden ya da `destek@leikki.com.tr` adresine (konu: "KVKK başvurusu") yazın. 30 gün içinde ücretsiz yanıt veririz.

## Tam metin

### 1. Bu metin ne anlatır

1.1. Bu metin, Leikki Ebeveyn'i (telefonda görünen adı "Leikki") kullanan ebeveynlere kişisel verilerinin nasıl işlendiğini anlatır. 6698 sayılı Kişisel Verilerin Korunması Kanunu (KVKK) md. 10 gereği hazırlanmıştır.

1.2. Leikki Ebeveyn'e eklediğiniz çocukların verisini veli ya da yasal temsilci olarak siz yönetirsiniz. Bu nedenle çocuklarınızın Leikki Ebeveyn'deki verisi de bu metindedir. Çocuğunuzun Leikki Oyun'da oluşan verisi ayrıca **Leikki Oyun Aydınlatma Metni**'nde ([Leikki Oyun Aydınlatma Metni (Veli ve Çocuk)](/yasal/aydinlatma-cocuk)) anlatılır.

1.3. Bu metni okumanız bir onay ya da açık rıza değildir. Açık rıza gereken işlemler (uzmanla paylaşım, önceki uzman kayıtlarının aktarımı) ayrı ekranlarda, ayrı metinlerle sorulur. Onay vermemeniz Leikki Ebeveyn'i kullanmanızı engellemez.

1.4. **Genel ilke.** Leikki, kullanıcıların kendi kayıtlarını tutması ve isterse paylaşması için bir araç sunar. Leikki; ebeveyn, çocuk ve uzman arasındaki ilişkinin, kullanıcıların girdiği kayıtların ve bu kayıtlara dayanarak verilen kararların tarafı değildir ve bunlar için bir sorumluluk ya da yükümlülük üstlenmez. Bu ilke yasanın izin verdiği en geniş ölçüde geçerlidir; kast, ağır kusur, tüketicinin vazgeçilemez hakları ve kişisel verilerin korunmasına ilişkin kanuni yükümlülükler saklıdır. Her kullanıcı kendi girdiği kayıttan sorumludur.

### 2. Veri sorumlusu

| | |
|---|---|
| İşleten (ad soyad) | `[AD SOYAD]` (Leikki'yi işleten gerçek kişi; Gizlilik Politikası 1. bölüm) |
| Adres | `[ADRES]` |
| MERSİS / VKN | `[MERSİS/VKN]` |
| İletişim (KVKK başvuruları dahil) | `destek@leikki.com.tr` (KVKK başvurusunda konu: "KVKK başvurusu") |

"Leikki" ya da "Platform": İşleten tarafından işletilen uygulamaların (Leikki Ebeveyn, Leikki Oyun, Leikki Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer. Leikki Ebeveyn, Leikki Oyun ve uzmanların kullandığı Leikki Uzman aynı veri sorumlusunun ürünleridir ve aynı sunucuları kullanır.

### 3. Hangi verileri işliyoruz

| Kategori | Veriler |
|---|---|
| **Kimlik ve iletişim** | Adınız, takma adınız, seçtiğiniz simge, e-posta adresiniz. Google ya da Apple ile girerseniz (isteğe bağlı; Apple yalnız iPhone ve iPad'de): o hesaptaki adınız, e-posta adresiniz (Apple'da isterseniz Apple'ın verdiği gizli iletme adresi) ve sağlayıcının o hesap için verdiği kimlik. Google profil fotoğrafının adresini de gönderir; kullanmayız. Şifreniz bize gelmez. |
| **Hesap güvenliği** | Şifreniz (yalnız kimlik doğrulama hizmetinde, geri çevrilemez biçimde özetlenmiş olarak; biz göremeyiz), oturum bilgisi, kod giriş denemeleri (IP adresi dahil). İki adımlı doğrulamayı açarsanız doğrulama uygulamanızın kaydı (kimlik doğrulama hizmetinde) ve kurtarma kodlarınızın yalnız geri çevrilemez özeti |
| **Aile ve çocuk profili** | Aile adı; çocuğun adı ya da takma adı, simgesi ya da isteğe bağlı profil fotoğrafı (yalnız aile ve çocuğun cihazı görür), yaş grubu; isteğe bağlı cinsiyet ve doğum günü |
| **Rutin ve ödül kayıtları** | Rutinler ve adımlar, tekrarlar, hatırlatmalar; çocuğun "Yaptım" ve "Yapamam" işaretleri; onay ya da ret kararınız ve isteğe bağlı notunuz; İnci (oyun içi puan) hareketleri; Güneş Taşı hareketleri (taş düşürürken yazdığınız neden dahil); ödülleriniz ve çocuğun ödül istekleri; kendi adımlarınız, Güneş Taşlarınız ve çocuğunuza oyunda gönderdiğiniz hediyeler |
| **Mesajlar** | Siz ve çocuğunuz arasındaki yazılar, fotoğraflar, sesli mesajlar, çıkartmalar; okundu bilgisi |
| **Davranış kayıtları ve olaylar** | Davranış kaydı: öncesi, davranış, sonucu, sizin verdiğiniz şiddet derecesi (1–5) ve isteğe bağlı ses kaydı. Davranış olayı (uzmanınızın tanımladığı hedef davranış için bildirdiğiniz): zaman, sayı ya da süre, öncesi ve sonrası, denediğiniz strateji, çocuğun tepkisi (1–5) ve yazdığınız açıklama. Derece ve tepki sizin gözleminizdir; puan ya da tanı değildir. |
| **Tanışma yanıtları** | İlk kurulumdaki sorular: hedefleriniz, bizi nereden duyduğunuz, rutin ve hatırlatma yüzünden tartışma sıklığı, çocuğun günlük düzeni, çocuk için hedefleriniz, ilgi alanları, onu motive eden şeyler. Yanıtlar hazır seçeneklerdir; tanı ya da ilaç sorulmaz. **Yalnız açık rızanızla (Açık Rıza Metinleri 3. bölüm):** çocuğun bir uzmanla (davranış terapisti, dil-konuşma terapisti ya da ergoterapist, psikolog ya da psikiyatrist) çalışıp çalışmadığı ve geçen hafta bazı günlük davranışların sıklığı (dokuz soru). Rıza vermezseniz bu sorular atlanır. |
| **Uzmanla ilgili kayıtlar** | Hangi çocuğu hangi uzmanla paylaştığınız; onaylarınızın metin sürümü ve zamanı; önceki uzman kayıtlarının aktarım izni; uzmanın rutin ve adım önerilerine verdiğiniz kararlar; uzmanın açtığı randevulara verdiğiniz yanıt ("Geleceğiz" / "Uygun değil") ve notunuz. |
| **Uzmanın davetle getirdiği bilgiler** | Uzman sizi davet ederken adınızı, e-posta adresinizi ve çocuğunuzun adını ve yaş grubunu girmiş olabilir (bkz. 5.4) |
| **Abonelik** | Leikki Ebeveyn ücretsizdir; yalnız daha önce App Store'dan satın alınmış bir abonelik varsa: plan, dönem sonu, abonelik durumu, mağaza işlem kimliği. **Kart bilgileriniz bize gelmez; Apple'da kalır.** iPhone ve iPad'de oturum açtığınızda hesabınızın rastgele kimliği abonelik hizmetine (RevenueCat) iletilir (bkz. 5.5). |
| **Cihaz ve kullanım** | Bildirim jetonu; size giden bildirimler ve okunup okunmadığı; uygulamayı açtığınız günler, oturum sayısı, uygulama sürümü, platform, kullandığınız ekran ve özelliklerin adları; çocuğunuza giden hatırlatmaların gönderilip gönderilmediği ya da neden atlandığı. Kullanım kayıtlarında serbest metin ya da kayıt içeriği yoktur. Uygulamada bir ekran hata verirse hatanın türü, ekran adı, uygulama sürümü, platform ve işletim sisteminin ana sürümü, sizinle ilişkilendirilmeden kendi sunucumuzda tutulur. Hata kayıtlarında hesap, çocuk ya da cihaz kimliği, IP adresi ve hatanın yazılı mesajı yoktur; bağlantı yoksa kayıt gönderilene kadar cihazınızda kısa bir süre bekleyebilir; gönderilince ya da süresi dolunca cihazdan silinir. Bildirimlerde çocuğun adı, adımın ya da ödülün adı, uzman önerisinin başlığı ve çocuğun mesajının başı (en çok 120 karakter) bulunabilir; bildirimler 12 ay saklanır. |
| **Trafik kaydı** | Uygulamayı açtığınız ve aile mesajı gönderdiğiniz zaman ile o andaki IP adresi. Mesajın içeriği yazılmaz. |
| **Destek ve denetim** | Bize yazdığınız destek e-postaları; yetkili ekip üyelerinin hesabınızda yaptığı işlemlerin gerekçeli kaydı |
| **Onay kayıtları** | Kullanım Koşulları'nı ve açık rızaları hangi sürümle ve ne zaman onayladığınız; bu aydınlatma metninin hangi sürümünün size ne zaman gösterildiği (aydınlatma için onay istenmez, yalnız gösterildiği kaydedilir) |

Kart bilgisi, T.C. kimlik numarası, konum, tanı ya da ilaç bilgisi istemeyiz. Leikki'deki kayıtlar, kullanıcıların uygulamayı kullanma alışkanlığına ilişkin kendi girdiği takip kayıtlarıdır; Leikki sağlık verisi ya da başka özel nitelikli veri istemez ve bu amaçla işlemez. Not ve açıklama alanlarına tanı, ilaç ya da başkasına ait sağlık bilgisi yazmamanızı rica ederiz. Bu alanlara yine de böyle bir bilgi yazılırsa kayıt aynı güvenlik önlemleriyle korunur ve bir uzmana yalnız açık rızanızla açılır.

### 4. Amaçlar ve hukuki sebepler

Her amacın hukuki sebebi aşağıdaki tabloda, kendi satırında yazılıdır. Tablodaki kısaltmalar: **md. 5/2-c** sözleşmenin kurulması ve ifası · **md. 5/2-ç** hukuki yükümlülüğümüz · **md. 5/2-e** bir hakkın kurulması, kullanılması ya da korunması · **md. 5/2-f** temel hak ve özgürlüklerinize zarar vermeyen meşru menfaatimiz · **md. 5/1 ve md. 6/3-a** açık rıza.

| # | Ne için | Hangi veri | Hukuki sebep |
|---|---|---|---|
| 1 | Hesap açmak, giriş, e-posta doğrulama, şifre sıfırlama | Kimlik ve iletişim, hesap güvenliği | md. 5/2-c |
| 2 | Aileyi ve çocuk profillerini kurmak; çocuğu 15 dakikalık tek kullanımlık kod ya da QR ile Leikki Oyun'a bağlamak | Aile ve çocuk profili | md. 5/2-c (veli olarak sizinle kurulan sözleşme) |
| 3 | Rutin, adım onayı, İnci, Güneş Taşı, ödül ve hediyeleri çalıştırmak | Rutin ve ödül kayıtları | md. 5/2-c |
| 4 | Siz ve çocuğunuz arasında mesajlaşma | Mesajlar | md. 5/2-c |
| 5 | Davranış kaydı tutmanız | Davranış kayıtları (davranış kaydı) | md. 5/2-c |
| 6 | Uygulamayı ailenize göre düzenlemek (öneriler hedeflerinizi, çocuğun günlük düzenini ve hatırlatma ile tartışma sıklığına verdiğiniz yanıtları kullanır), destek vermek | Tanışma yanıtları (rızaya bağlı dokuz soru hariç) | md. 5/2-c; destek için md. 5/2-f |
| 7 | Ürünü geliştirmek: yanıtların **kimliksiz toplamları**, "bizi nereden duydunuz" | Tanışma yanıtları (rızaya bağlı dokuz soru hariç) | md. 5/2-f |
| 7-b | Ürünü geliştirmek, hatalı çalışan işlevleri bulmak ve yapılan değişikliklerin işe yarayıp yaramadığını ölçmek: rutin, onay, ödül, İnci, hatırlatma, üyelik ve davranış kayıtlarının yalnız sayılarından kimliksiz toplamlar (tek bir aile ya da çocuğun tanınamayacağı büyüklükte gruplar; rutin adı yalnız kendi veritabanımızda otomatik olarak bir konu adına (ör. ödev, uyku) çevrilir; ad kimseye gösterilmez, kopyalanmaz ve yapay zekâ servisine gönderilmez; davranış kayıtlarına yazdıklarınız okunmaz; rızaya bağlı dokuz yanıt ve uzmana bildirilen davranış olayları girmez) | Kullanım kayıtları; rutin adları (yalnız konuya çevrilir); rutin, ödül ve İnci kayıtları, davranış kayıtları, abonelik (yalnız sayılar) | md. 5/2-f |
| 7-a | Rızaya bağlı dokuz yanıtı saklamak ve ileride kişisel öneriler için kullanmak; öneri sistemini hazırlamak için yetkili tek kişinin gerekçeyle incelemesi (bugün öneriler bu yanıtları kullanmaz; kullanmaya başlamadan önce size haber verilir). Başka amaçla kullanılmaz | Rızaya bağlı tanışma yanıtları | md. 6/3-a ve md. 5/1 — açık rıza (Açık Rıza Metinleri 3. bölüm) |
| 8 | Uzmanınızın tanımladığı hedef davranışlar için olay bildirmenizi çalıştırmak; bunları uzmanınıza göstermek | Davranış olayları | md. 5/1 ve md. 6/3-a açık rıza (`uzman-paylasim`) |
| 9 | Çocuğunuzun kayıtlarını seçtiğiniz uzmanla paylaşmak | Uzmanla ilgili kayıtlar + paylaşılan kayıtlar (5.3) | md. 5/1 ve md. 6/3-a açık rıza (`uzman-paylasim`) |
| 10 | Önceki uzmanın kayıtlarını yeni uzmana açmak | Önceki uzman kayıtları | md. 6/3-a açık rıza (`uzman-gecis`) |
| 11 | Uzman davetini size iletmek ve hesabınızla eşleştirmek | Uzmanın davetle getirdiği bilgiler | md. 5/2-f |
| 12a | Önceden satın alınmış aboneliğin durumunu yönetmek | Abonelik | md. 5/2-c |
| 12b | Satın alma kayıtlarını kanunda yazan süre boyunca saklamak | Abonelik | md. 5/2-ç |
| 13 | Bu satır kaldırılmıştır (deneme hakkı kaydı artık tutulmuyor) | Yok | Yok |
| 14 | Bildirim göndermek (cihazınızda izin verdiyseniz; hangi bildirimlerin geleceğini, ör. çocuğun oyunda işaretlediği adım bildirimlerini, Leikki Ebeveyn'in ayarlarından siz açıp kapatırsınız. Şu an tanıtım iletisi göndermiyoruz; başlarsak önce ayrıca izninizi isteriz). Çocuğa bildirim açıkken (açık başlar; Leikki Ebeveyn'den kapatabilirsiniz) seçtiğiniz saatte çocuğunuza adım hatırlatması göndermek; bir adımda hatırlatmalar üst üste sonuç vermiyorsa hatırlatmayı seyreltmek ve bunu size uygulama içinde not olarak göstermek (bu not yalnız size gösterilir; tanı ya da değerlendirme değildir) | Bildirim jetonu, rutin kayıtları, hatırlatma kayıtları | md. 5/2-c |
| 15 | Hizmetin işleyişini ölçmek, hataları bulmak, ürünü geliştirmek | Kullanım kayıtları; sizinle ilişkilendirilmeyen hata kayıtları | md. 5/2-f |
| 15-a | Aile grupları: aileleri Leikki Ebeveyn'i kullanma biçimine göre gruplamak ve buna göre destek önceliği belirlemek, sorun yaşayan hesapları bulmak, ürünün odağını seçmek. Gruplar fiyat, erişim ya da tanıtım farkı için kullanılmaz; çocuğun verisi, uzman bağlantısı ve tanışma yanıtları girmez. Bu işlemeye itiraz edebilirsiniz (6. bölüm) | Kullanım kayıtları (kayıt tarihi, uygulamaya girilen günler, oyunun bağlı olup olmaması), aile adı | md. 5/2-f |
| 15-b | Destek önerileri: çocuğunuzun Leikki'deki rutin gidişine bakarak rutini zorlaşan ailelere uygulama içinde rutin önerisi ve destek sunmak. Bu incelemede çocuğun adı gösterilmez, yalnız yaş grubu görünür; yalnız yetkili tek kişi, gerekçe yazarak bakar ve her bakış kayda geçer. Puan, tanı ya da risk derecesi üretilmez; sonuç saklanmaz; reklam, fiyat ya da erişim farkı için kullanılmaz. Davranış kayıtları, mesajlar, tanışma yanıtları ve uzman kayıtları girmez. **Aile › Hesap**'tan istediğiniz an kapatırsınız; ailede bir ebeveyn kapatırsa ailedeki hiçbir çocuğun gidişine bakılmaz. Bu işlemeye ayrıca itiraz da edebilirsiniz (6. bölüm) | Rutin tamamlama oranı, "Yapamam" yanıtları, onay bekleyen adımlar, son tamamlama tarihi (son 12 hafta); size ulaşmak için aile adı | md. 5/2-f |
| 16a | Güvenlik: kod deneme sınırı ve hesap güvenliği önlemleri | Hesap güvenliği | md. 5/2-ç (KVKK md. 12 güvenlik yükümlülüğü) |
| 16b | Güvenlik: ekibimizin hesaplarda yaptığı işlemlerin denetim kaydı | Destek ve denetim | md. 5/2-ç (KVKK md. 12 güvenlik yükümlülüğü) |
| 16d | Güvenlik: paylaştığınız uzmanın çocuğunuzun dosyasını açmasını, kayıtları dışa aktarmasını ve değiştirmesini kaydetmek (uzman erişim kaydı: hangi uzman, hangi çocuk, hangi işlem, ne zaman; içerik yazılmaz) | Uzmanla ilgili kayıtlar | md. 5/2-ç (KVKK md. 12 güvenlik yükümlülüğü) |
| 16c | Güvenlik: kötüye kullanım incelemesi | Hesap güvenliği, destek ve denetim | md. 5/2-f |
| 17a | Hesabınızın kullanımıyla ilgili destek taleplerinizi yanıtlamak; talebiniz üzerine ilgili kayıtlara bakmak (5.9) | Talebe göre gereken veriler | md. 5/2-c |
| 17b | Hesabınızın kullanımı dışındaki talepleri yanıtlamak (ör. hesabı olmayan birinin sorusu, genel geri bildirim) | Talebe göre gereken veriler | md. 5/2-f |
| 17c | Yazılı isteğinizle kayıtlarınızı düzeltmek (5.9) ve düzeltmenin eski ve yeni değerini, isteğinizi ve gerekçeyi kaydetmek | Düzeltilen alan, isteğiniz | md. 5/2-ç (md. 11/1-d düzeltme hakkı ve md. 13) ve md. 5/2-e |
| 18a | Onay kayıtlarını ve aydınlatmanın size gösterildiğini kaydetmek | Onay kayıtları | md. 5/2-ç |
| 18b | Bir uyuşmazlıkta hangi metni onayladığınızı ispat etmek | Onay kayıtları | md. 5/2-e |
| 19a | Kanunda açıkça öngörülen talepleri karşılamak | Talep kapsamındaki veriler | md. 5/2-a |
| 19b | Mahkeme ya da yetkili kurumların usulüne uygun taleplerine uymak | Talep kapsamındaki veriler | md. 5/2-ç |
| 19c | Aile içi mesajları barındırdığımız için 5651 sayılı Kanun'un istediği trafik kaydını tutmak | Trafik kaydı | md. 5/2-ç |
| 20 | Hukuki uyuşmazlıklarda hakkımızı korumak | Uyuşmazlıkla ilgili veriler | md. 5/2-e |


Verilerinizi reklam için kullanmayız, satmayız. Kullanım biçiminize göre yalnız 15-a satırındaki aile gruplarını oluştururuz; bu gruplar size fiyat, erişim ya da tanıtım farkı olarak yansımaz ve hakkınızda otomatik bir karar doğurmaz. Yapay zekâ hizmetlerine göndermeyiz. Çocuğunuzun rutin gidişine yalnız 15-b satırındaki destek önerileri için, adı gösterilmeden (yalnız yaş grubuyla) bakılır; **Aile › Hesap**'tan kapatabilirsiniz.

### 5. Verileriniz kimlerle paylaşılır

**5.1. Ailenizdeki diğer ebeveyn.** Aileye ikinci bir ebeveyn katılırsa aile verisini (çocuk profilleri, rutinler, ödüller, mesajlar, davranış kayıtları ve olaylar, uzman paylaşımları) o da görür ve yönetir. Ailede başka bir ebeveyn varsa her ebeveyn yalnız kendini aileden ayırabilir: **Aile › Hesap › Hesabı yönet › Aileden ayrıl**. Ayrılan ebeveynin aile verisine ve bildirimlerine erişimi o an biter; kayıtlar silinmez, ailede kalan ebeveynde sürer. Ayrılanın hesabı açık kalır. Uzman paylaşımı kalan ebeveynde sürer ve onun yönetimindedir. Ailedeki tek ebeveyn aileden ayrılamaz; isterse hesabını silebilir (7. bölüm). Ayrıntı Kullanım Koşulları 7. maddede.

**5.2. Çocuğunuzun Leikki Oyun cihazı.** Bağlı cihaz yalnız o çocuğun profilini, maceralarını (sizin verdiğiniz adımlar oyunda macera olarak görünür), ona yazdığınız mesajları, ona açık ödülleri ve kendi İnci ve Güneş Taşı hareketlerini görür. Kardeşler birbirinin mesajlarını görmez.

**5.3. Uzman — yalnız açık rızanızla.** Bir uzmanın davetini onaylar ve çocuğunuzu seçerseniz:
- **Kim görür:** davet eden uzman; o kliniğin sahibi; klinik sahibinin bu paylaşımı atadığı ekip üyeleri.
- **Ne görür: Takip Bilgileri.** Onay ekranındaki rıza cümlesinde geçen "Takip Bilgileri", uygulamada sizin ve çocuğunuzun bıraktığı şu kayıtlardır ve yalnız bunlardır: çocuğun profil bilgileri ve ailedeki ebeveynlerin adı; rutinleri, adımları ve atamaları, adımların durumu ve değişiklik geçmişi; çocuğun "Yaptım" ve "Yapamam" işaretleri ("Yapamam" nedeni, çocuk seçtiyse); onay ve ret kararlarınız (verdiğiniz Güneş Taşı sayısı dahil), adıma eklediğiniz not ve motivasyon yanıtınız; davranış kayıtları ve davranış kaydına sizin eklediğiniz sesli notlar (uygulama kendiliğinden ses kaydetmez; mikrofon yalnız siz kayda bastığınızda açılır); uzmanın tanımladığı hedef davranışlar için bildirdiğiniz **davranış olayları** ve "Bugün olmadı" işaretleriniz; randevulara verdiğiniz yanıt ve notunuz; rutin ve adım önerilerine kararlarınız. Paylaşımdan önceki rutin ve davranış kayıtlarının geçmişi de görünür. Bu liste kapalıdır; uzmana yeni bir kayıt türü açılacaksa önce bu liste değişir ve rızanız yeniden istenir.
- **Ne görmez:** mesajlarınız (içindeki fotoğraf ve sesler dahil), çocuğunuzun profil fotoğrafı, İnci hareketleri, Güneş Taşı bakiyesi ve harcamaları, ödüller, oyun kaydı, tanışma yanıtlarınız.
- **Dayanak ve rol:** Bu paylaşımın dayanağı, çocuğunuzun velisi olarak verdiğiniz açık rızadır (KVKK md. 6/3-a); uzmanın kendi tuttuğu notlar ve hedefler bakımından ise veri sorumlusu uzman ya da kliniğidir, biz bu kayıtları onun adına ve talimatıyla saklarız.
- Uzman bu kayıtları **yalnız okur**, değiştiremez. Size rutin ve adım önerebilir, hedef davranış tanımlayabilir, randevu açabilir (girdiyse seans ücretiyle) ve rapor gönderebilir (raporda uzmanın kısa notu olabilir; gönderilen rapor uygulamanızda kalır, uzman sonradan düzeltemez ya da geri çekemez); kabul edip etmemek, uygulayıp uygulamamak size kalmıştır.
- **Durdurma:** Uzmanım bölümünden (uzmanın sayfasında Uzmanı yönet › çocuğu ayır ya da uzmanı kaldır) paylaşımı durdurduğunuz an uzmanın erişimi biter ve uzman sizin ve çocuğunuzun kayıtlarını artık göremez (önceki kayıtlar dahil); uzmanın kendi aldığı notlar ve hedefler onda kalır; o uzmanla yürüttüğünüz olay bildirimi ve randevular da size ve uzmana kapanır. Uzmanın o güne kadar Leikki Uzman'a yazdığı kendi notları ve hedefleri kliniğin kayıtlarında kalır; bu kayıtları siz görmezsiniz.
- **Önceki uzmanın kayıtları:** Takibi başka bir uzmana taşırsanız ve ayrıca izin verirseniz, önceki uzmanın Leikki Uzman'a girdiği notları, hedefleri, haftalık değerlendirmeleri ve rutin ve adım önerileri yeni uzmana **yalnız okunur** olarak açılır. Amaç takibin kesintisiz sürmesidir. Önceki uzmanın adı ve bilgileri yeni uzmana gösterilmez. Bu izni Uzmanım bölümünden istediğiniz an geri alırsınız; erişim hemen biter.
- **Uzmanlar doğrulanmaz.** Platform uzmanın kimliğini, unvanını ve meslek yetkisini doğrulamaz; uzman hakkında bir doğrulama, yetki beyanı ya da hizmet kalitesi taahhüdü vermez. Uzmanın adı ve unvanı kendi beyanıdır. Paylaşmadan önce uzmanı gerçek hayatta tanıdığınızdan emin olun.
- **Uzman ile aile arasındaki ilişki.** Uzman ile aile arasındaki mesleki ilişki (hizmet, ücret, randevu, iletişim ve öneriler) yalnız onların arasındadır; Leikki bu ilişkinin tarafı, aracısı ya da güvencesi değildir. Her kullanıcı kendi girdiği kayıttan sorumludur.

**5.4. Uzmanın davetinde gelen bilgiler.** Uzmanınız sizi davet ederken adınızı (yalnız uzmanın davet listesinde görünür), çocuğunuzun adını ve yaş grubunu girmiş olabilir. Bu bilgi siz kontrol edip onaylayana kadar yalnız davet kaydında tutulur ve size gösterilir; onaylamazsanız ya da davet süresi dolarsa silinir. Onayladığınızda çocuğunuzun kaydı sizin düzelttiğiniz bilgiyle oluşur ve seçtiğiniz uzmanla paylaşılır.
Uzman e-posta adresinizi de girmiş olabilir. Bu adresi yalnız tek bir davet e-postası (en çok 3 kez yeniden gönderim) iletmek ve kayıt olduğunuzda daveti eşleştirmek için kullanırız; pazarlama için kullanmayız. Davet sizin ailenize bağlanmazsa 3 günde, bağlanıp onaylanmazsa en geç 30 günde silinir. "Bu davet bana ait değil" derseniz davet kapanır ve uzmanın girdiği çocuk bilgisi silinir.

**5.5. Hizmet sağlayıcılar (veri işleyenler).** Hizmeti sunmak için aşağıdaki sağlayıcılarla çalışırız. Bu sağlayıcılar verinizi yalnız bizim adımıza ve talimatımızla işler; kendi amaçları için kullanmaz. Verinizi paylaştığımız bu sağlayıcılar, verinizi bu metinde anlattığımız korumayla aynı ya da ona eşdeğer bir düzeyde korumakla yükümlüdür; bunu her biriyle yaptığımız sözleşme (veri işleme ve gizlilik şartları) güvence altına alır. Alıcı grupları: barındırma ve veritabanı hizmeti, bildirim hizmeti, abonelik doğrulama hizmeti, e-posta hizmeti, barındırma ve e-posta yönlendirme hizmeti.

| Sağlayıcı | Ne için | Hangi veri | Konum |
|---|---|---|---|
| Supabase | Veritabanı, kimlik doğrulama, dosya depolama, sunucu işlevleri | Bu metindeki bütün veriler | Frankfurt, Almanya; AB bölgesi |
| Apple | Bildirim gönderimi (APNs) | Bildirim jetonu, bildirim içeriği | ABD / AB |
| Google (Firebase Cloud Messaging) | Android sürümünde bildirim gönderimi | Bildirim jetonu, bildirim içeriği | Küresel |
| RevenueCat | Abonelik durumunu doğrulama. Bugün satış olmasa da iPhone ve iPad'de oturum açtığınızda hesabınızın rastgele kimliği iletilir | Rastgele uygulama kullanıcı kimliği, satın alma kayıtları | ABD |
| Resend | İşlem e-postaları (doğrulama, şifre sıfırlama, uzman daveti) ve destek yazışmalarına giden yanıtlar | E-posta adresi, e-postanın içeriği | ABD / AB |
| Cloudflare | Yönetim panelinin barındırılması; destek@ adresine gelen e-postaların alınıp destek kaydına iletilmesi (e-posta orada saklanmaz) | Yetkili ekip üyesinin ekranında açılan veriler; destek e-postasının gönderen adresi, konusu ve içeriği | Küresel |

Leikki Ebeveyn'de bugün satın alma yoktur. Daha önce bir abonelik satın alındıysa satışı **Apple** yapmıştır. Satın alma sırasında Apple'a verdiğiniz bilgiler (ödeme bilgisi dahil) Apple'ın kendi gizlilik koşullarına tabidir; bunlar bize gelmez. Apple bize yalnız abonelik durumunu ve işlem kimliğini iletir.

**Google ya da Apple ile giriş (siz seçerseniz).** Düğmeye dokununca o şirketin kendi giriş ekranı açılır. Girişte Google ve Apple, sizin onlardaki hesabınız bakımından bağımsız veri sorumlusudur; orada verdiğiniz bilgiler ve hangi uygulamaya girdiğiniz bilgisi onların gizlilik koşullarına tabidir. Bize ad, e-posta ve hesap kimliği gelir; Google profil fotoğrafınızın adresini de gönderir, onu kullanmayız. Giriş sırasında onlara çocuğunuza ya da ailenize ait bilgi göndermeyiz.

**5.6. Yurt dışına aktarım.** Yukarıdaki sağlayıcıların sunucuları Türkiye dışında olabilir. Aktarımın amacı yalnız hizmeti çalıştırmaktır (veritabanı, depolama, e-posta, ödeme, bildirim). Aktarımda her sağlayıcının veri işleme sözleşmesindeki güvencelere dayanırız; sözleşmelerin bağlantıları Hizmet Sağlayıcılar listesindedir. Aktarılan ülke için Kurul'un yeterlilik kararı ya da sağlayıcıyla imzalanmış Kurul standart sözleşmesi bulunduğunda ona dayanır, standart sözleşmeyi imzadan sonra 5 iş günü içinde Kurul'a bildiririz. Davranış kayıtları ve olaylar, not alanları ve uzmanla paylaşılan kayıtlar da bu sunucularda saklanır. Google ya da Apple ile girmeyi seçtiğinizde giriş, sizin o şirketteki hesabınızla ve o şirketin koşullarıyla yapılır; bu adımda verinizi biz aktarmayız, o şirket bize yalnız giriş bilgilerini (ad, e-posta, hesap kimliği; Google ayrıca profil fotoğrafı adresini, onu kullanmayız) iletir.

**5.7. Yetkili kurumlar.** Mahkeme, savcılık ya da yetkili bir kamu kurumunun usulüne uygun talebi olursa veriler, talebin kapsamıyla sınırlı olarak aktarılabilir. Kanun yasaklamıyorsa sizi bilgilendiririz.

**5.8. İşletme devri.** Birleşme, devir ya da varlık satışı olursa veriler aynı amaçlarla ve aynı koruma düzeyiyle devralan tarafa geçebilir. Sizi önceden bilgilendiririz; hesabınızı silme hakkınız saklıdır.

**5.9. Yetkili ekibimizin erişimi.** Ekibimizin yetkili üyeleri yalnız destek talebinizi yanıtlamak, güvenlik ve kötüye kullanım incelemesi, abonelik sorunları ve kanuni yükümlülükler için hesap bilgilerinize ve kullanım kayıtlarınıza erişebilir. Erişim iki adımlı girişle ve gerekçe yazılarak yapılır; her erişim değiştirilemez bir denetim kaydına geçer. Destek talebinizde en yetkili rol (sahip), talep numarasını ve gerekçesini yazarak, yalnız ailenizin son 90 günlük rutinlerine, ödül ve İnci hareketlerine, davranış kayıtlarınıza ve uzmanınıza bildirdiğiniz davranış olaylarına bakabilir; davranış kaydının yazılı kısmı yalnız talebiniz onunla ilgiliyse açılır. Kayıtlarınız yalnız ailenize kayıtlı bir ebeveynin, kayıtlı e-posta adresinden yazdığı talep üzerine açılır; istediğinizde açılışların listesini (tarih ve talep numarası) veririz. Kaydınızı yalnız hesabınıza kayıtlı e-posta adresinden yazdığınız ve "Bu talebi siz mi gönderdiniz?" sorumuza aynı adresten onay verdiğiniz istek üzerine, belirli alanlarda düzeltiriz (Gizlilik Politikası 9. bölüm); silme, onay, İnci ya da Güneş Taşı değişikliği bu yolla yapılmaz. Düzeltilen kayıtta "destek tarafından düzeltildi" işareti görünür, kayıt uzmanınızla paylaşılıyorsa uzmanınız da görür. **Mesaj içerikleri, fotoğraflar ve ses kayıtları ekip ekranlarında gösterilmez.** Uzmanınızın notları, seans kayıtları ve rapora kendi yazdığı not ("Uzmanınızın notu") ekip ekranlarında gösterilmez; ekibimiz bunları açmaz. Uzmanınızın size gönderdiği raporun sizin kayıtlarınızdan üretilen kısmına (sayılar, tablolar ve grafikler) ise ekibimizin en yetkili rolü, uzmanın ya da sizin destek talebinizi çözmek, hizmetin düzgün çalışması için bildirilen ya da sistemin bulduğu bir hatayı gidermek, güvenlik ya da kötüye kullanım incelemesi ve kanuni yükümlülük için, uzmanın sözleşmedeki talimatıyla ve gerekçe yazarak bakabilir; her açılış silinemez bir kayda geçer. Raporun dayandığı kendi kayıtlarınıza destek talebinizle yukarıdaki yolla bakılır. Sizin isteğinizle uzman kaydı değiştirilmez, isteğinizi uzmanınıza iletiriz. Tanışma yanıtlarınızı kişi bazında yalnız en yetkili rol (sahip) gerekçe yazarak açabilir (rızaya bağlı dokuz yanıtı yalnız öneri sistemini hazırlamak için); destek ekranlarında tanışma yanıtları görünmez; öteki ekip üyeleri yalnız kimliksiz toplamları görür.

### 6. Verileri nasıl topluyoruz

Verileri elektronik ortamda, otomatik ya da kısmen otomatik yollarla toplarız:
- Leikki Ebeveyn'e sizin girdiğiniz bilgilerden;
- çocuğunuzun Leikki Oyun'da yaptığı işlemlerden ("Yaptım", "Yapamam", mesaj, ödül isteği);
- uzmanın sizi davet ederken girdiği bilgilerden (e-posta adresiniz, çocuğun adı ve yaş grubu);
- Google ya da Apple ile girmeyi seçerseniz o sağlayıcının bize ilettiği ad, e-posta, hesap kimliği (ve Google'da profil fotoğrafı adresi; kullanmayız) bilgisinden;
- Apple'ın ve RevenueCat'in bize ilettiği abonelik durumundan;
- uygulamayı kullanırken cihazınızdan kendiliğinden gelen bilgilerden (sürüm, platform, bildirim jetonu, kod denemelerinde IP adresi).

Hukuki sebepler 4. maddededir.

### 7. Ne kadar süre saklıyoruz

| Veri | Süre |
|---|---|
| Hesap, aile ve çocuk verisi (rutinler, mesajlar, ödüller, davranış kayıtları, tanışma yanıtları) | Hesap silinene kadar; silmede derhal. Rızaya bağlı dokuz tanışma yanıtı ayrıca rızanızı Aile › Hesap'tan geri aldığınızda silinir |
| Davranış olayları, randevular | Uzmanla paylaşıma bağlıdır: paylaşım durunca size ve uzmana kapanır. Uzmanın hesabı ya da kliniği silinirse sizin bildirdiğiniz davranış olayları sizde salt okunur kalır; uzmanın bunlara erişimi kapanır. Aile ya da çocuk silinince hepsi silinir |
| Uzmanla paylaşım | Paylaşımı durdurana kadar. Uzmanın kendi notları: klinik ya da tek kişilik klinikte uzman hesabı silinene kadar |
| Uzman davetindeki bilgiler (e-posta, çocuk adı) | 3 gün (ailenize bağlanmamış davet) / en geç 30 gün (bağlanmış ama onaylanmamış davet) |
| Kod deneme kayıtları (IP dahil) | 15 dakika ile 1 gün arası |
| Denetim kaydı | 5 yıl; silinen kullanıcının e-postası yazılmaz |
| Uzman erişim kaydı (uzmanın çocuğunuzun dosyasını açması, dışa aktarması, değiştirmesi; içerik yok) | 5 yıl; çocuk ya da hesap silinse de süre dolana kadar kimlik numarasıyla kalır |
| İki adımlı doğrulama kaydı ve kurtarma kodlarının özeti | Doğrulamayı kapatana ya da hesabınızı silene kadar |
| Abonelik ve ödeme olayları | 10 yıl (vergi ve ticaret mevzuatı) |
| Bildirimler | 12 ay; isterseniz daha önce silersiniz |
| Çocuğa hatırlatma kayıtları | Kısa süre; kendiliğinden silinir |
| Trafik kaydı (IP ve zaman) | 1 yıl (5651 sayılı Kanun); hesap silinse de bu süre dolunca silinir |
| Kullanım kayıtları | 25 ay, sonra yalnız kimliksiz toplamlar |
| Hata kayıtları (kimliksiz) | En çok 90 gün |
| KVKK başvuruları | Başvuru kapandıktan sonra 3 yıl |
| Destek talepleri | Talep kapandıktan sonra 2 yıl |
| Destek için kayıtlarınıza bakma kayıtları | 3 yıl; aileniz silinince silinir |
| Destek düzeltme kayıtları (eski ve yeni değer, isteğiniz, gerekçe) | 3 yıl; hesabınız silinince değerler silinir, yalnız hangi alanın ne zaman düzeltildiği kalır |
| Destek önerilerini kapattığınızı gösteren kayıt | Yeniden açana ya da hesabınız silinene kadar; gidiş sonuçları saklanmaz |

Silinen veriler yedeklerden de en geç 30 gün içinde kendiliğinden çıkar. Süresi dolan veriyi en geç 3 ay içinde siler, yok eder ya da anonim hâle getiririz; bunun çoğunu her gece çalışan otomatik silme yapar, üç ayda bir de elle gözden geçiririz.

**Hesabınızı sildiğinizde:** kişisel verileriniz silinir. Ailede başka ebeveyn yoksa aile ve ona bağlı her şey (çocuk profilleri, rutinler, mesajlar, İnci ve Güneş Taşı hareketleri, oyun yedekleri) de silinir. Ailede başka ebeveyn varsa aile verisi onun hesabında kalır. Uzmanınızın bu çocuk için tuttuğu kendi notları ve hedefleri 30 gün daha yalnız uzmana açık kalır, sonra silinir; bu kayıtlarla ilgili haklarınızı uzmana karşı da kullanabilirsiniz. Kanunen saklamamız gereken kayıtlar (ör. ödeme kayıtları) ve denetim kaydı, sizi doğrudan tanıtan bilgi (e-posta) çıkarılarak yukarıdaki süreler boyunca tutulur. Daha önce satın alınmış bir aboneliğiniz varsa hesabınızı silmek App Store aboneliğinizi iptal etmez; aboneliği Apple'dan ayrıca kapatmanız gerekir.

**Uygulamayı kaldırmak silmez:** Uygulamayı telefonunuzdan kaldırmak hesabınızı ve kayıtlarınızı silmez. Silmek için Aile › Hesap › Hesabımı sil yolunu ya da aşağıdaki yolu kullanın.

**Uygulamayı açmadan silme:** Uygulamayı açamıyorsanız hesabınıza kayıtlı e-posta adresinizden `destek@leikki.com.tr` adresine yazın (konu: "KVKK başvurusu: hesap silme") ya da `https://leikki.com.tr/destek` sayfasındaki destek formunda "Kişisel veriler (KVKK)" konusunu seçin. Talebinizi, hesabınıza kayıtlı adrese gönderdiğimiz doğrulama iletisini onayladığınızda işleme alırız; en geç 30 gün içinde sonuçlandırır ve aynı adrese bildiririz. Saklamak zorunda olduğumuz kayıtları ve sürelerini yukarıdaki tabloda yazdık. Bir çocuğunuzun profilini ya da yalnız oyun yedeğini silmek isterseniz aynı yoldan başvurabilirsiniz; en geç 30 gün içinde sileriz.

**Cihazınızda kalanlar:** Görünüm tercihleriniz ve bazı ekran ipuçlarının gösterilip gösterilmediği yalnız cihazınızda tutulur. Uygulamayı kaldırınca bunlar da silinir.

### 8. Verilerinizi nasıl koruyoruz

Bütün bağlantılar şifrelidir. Veritabanında herkes yalnız kendi ailesini görür; çocuğun cihazı yalnız kendi profilini görür. Mesaj fotoğrafları, ses kayıtları ve davranış kaydı sesleri özel alanlarda tutulur ve yalnız kısa süreli, imzalı bağlantıyla açılır. Yönetim paneline iki adımlı doğrulamayla girilir; her işlem gerekçeli ve silinemez biçimde kaydedilir. Hesabınız için iki adımlı doğrulamayı **Aile › Hesap › İki adımlı doğrulama**'dan açabilirsiniz; isteğe bağlıdır. Açarsanız yeni girişte şifrenizden sonra telefonunuzdaki doğrulama uygulamasının kodu istenir ve şifreniz başkasının eline geçse bile kayıtlar kapalı kalır. Çocuğunuzu bir uzmanla paylaştıysanız, uzmanın çocuğunuzun dosyasını açması, kayıtları dışa aktarması ve değiştirmesi silinemez bir erişim kaydına yazılır. Bu kayıt uygulamada gösterilmez; ekibimizin en yetkili rolü yalnız güvenlik incelemesi, veri ihlali, başvurunuz ve kanuni yükümlülük için gerekçe yazarak bakar. Bir veri ihlali olursa Kurul'a ve size kanunda öngörülen sürelerde bildiririz.

### 9. Haklarınız (KVKK md. 11)

Aşağıdaki haklarınızı KVKK Başvuru Usulü sayfasında yazan yollarla kullanabilirsiniz. Kendiniz ve veli olarak çocuğunuz için şu haklara sahipsiniz:
- a) Kişisel verinizin işlenip işlenmediğini öğrenmek,
- b) İşlenmişse buna ilişkin bilgi istemek,
- c) İşlenme amacını ve amacına uygun kullanılıp kullanılmadığını öğrenmek,
- ç) Yurt içinde ya da yurt dışında aktarıldığı üçüncü kişileri bilmek,
- d) Eksik ya da yanlış işlenmişse düzeltilmesini istemek,
- e) KVKK md. 7'deki şartlarla silinmesini ya da yok edilmesini istemek,
- f) (d) ve (e) bentlerindeki işlemlerin, verinin aktarıldığı üçüncü kişilere bildirilmesini istemek,
- g) Yalnız otomatik sistemlerle analiz edilmesi sonucu aleyhinize bir sonuç çıkmasına itiraz etmek,
- ğ) Kanuna aykırı işleme yüzünden zarara uğrarsanız zararın giderilmesini istemek.

Açık rızaya dayanan işlemlerde rızanızı istediğiniz an geri alabilirsiniz. Geri alma, o ana kadar yapılan işlemleri geçersiz kılmaz.

Birçok işlemi başvuru yapmadan da uygulamada kendiniz yapabilirsiniz: bilgilerinizi düzeltmek, uzman paylaşımını durdurmak, hesabınızı silmek. Tanışma yanıtlarınızın düzeltilmesini ya da silinmesini 10. maddedeki yollarla başvurarak isteyebilirsiniz.

### 10. Nasıl başvurursunuz

10.1. Başvuru yolları:
- Leikki Ebeveyn içinden: Aile › Hesap › Yasal ve gizlilik › KVKK başvurusu (hesabınıza bağlıdır, kimliğinizi ayrıca kanıtlamanız gerekmez);
- Leikki Ebeveyn'e kayıtlı e-posta adresinizden `destek@leikki.com.tr` adresine (konu: "KVKK başvurusu");
- yazılı ve imzalı olarak yukarıdaki kimlik tablosunda yazan adrese;
- kayıtlı elektronik posta (KEP) ya da güvenli elektronik imzayla `[KEP ADRESİ]` adresine.

10.2. Başvurunuzda adınızı, hesabınızdaki e-posta adresini ve ne istediğinizi yazın. Başvurunun size ait olduğunu doğrulamak için ek bilgi isteyebiliriz.

10.3. Başvurunuzu en geç **30 gün** içinde sonuçlandırırız. Yanıt ücretsizdir; işlem ayrıca bir maliyet gerektirirse Kurul'un belirlediği tarifeye göre ücret istenebilir.

10.4. Başvurunuz reddedilirse, yanıtı yetersiz bulursanız ya da süresinde yanıt alamazsanız, yanıtı öğrendiğiniz tarihten başlayarak 30 gün ve her hâlde başvuru tarihinden başlayarak 60 gün içinde Kişisel Verileri Koruma Kurulu'na şikâyette bulunabilirsiniz (KVKK md. 14).

### 11. Bu metin değişirse

Her metnin bir yürürlük tarihi vardır. Esaslı bir değişiklikte sizi uygulamada bilgilendiririz; açık rızaya dayanan bir işlemin kapsamı değişirse yeniden onayınızı isteriz. Önceki metinler `leikki.com.tr` adresinde arşivlenir.

Yürürlük tarihi: `[TARİH]`
$md$)
on conflict (key, version) do update set title = excluded.title, apps = excluded.apps,
  requires_acceptance = excluded.requires_acceptance, body_md = excluded.body_md, body_tpl = null
where public.legal_documents.status = 'draft';

insert into public.legal_documents (key, version, title, apps, requires_acceptance, body_md)
values ('aydinlatma-cocuk', 'v6', 'Leikki Oyun Aydınlatma Metni (Veli ve Çocuk)', '{child}', true, $md$# Leikki Oyun Aydınlatma Metni (Veli ve Çocuk)

## Kısaca

- Leikki Oyun ücretsizdir. **Reklam yok, uygulama içi satın alma yok, veri satışı yok, üçüncü taraf analiz ya da izleme aracı yok.**
- Çocuğunuzun e-postası ve şifresi yoktur. Profili siz Leikki Ebeveyn'de açarsınız; oyun, sizin gösterdiğiniz 15 dakikalık tek kullanımlık kod ya da QR ile bağlanır.
- Oyun yalnız çalışması için gerekenleri tutar: oyun kaydı, maceralar, İnci (oyun içi puan), aile içi mesajlar.
- Çocuğunuz yalnız kendi ailesiyle mesajlaşır. Yabancılarla iletişim yoktur.
- Kamera yalnız QR okumak için açılır. Görüntü kaydedilmez, gönderilmez.
- Çocuğunuzdan konum, fotoğraf, ses ya da iletişim bilgisi almayız.
- Çocuğunuzun verisi reklam, analiz ya da pazarlama için hiçbir üçüncü tarafa verilmez. Bildirim göndermek için yalnız Apple'ın bildirim hizmeti kullanılır (Android sürümünde çocuğa anlık bildirim gönderilmez).
- Oyunda satın alma ekranı yoktur. Ayarlar, kamera izni ve oyundan dışarıya giden bağlantılar ebeveyn kapısının arkasındadır.
- Çocuğunuzun haklarını veli olarak siz kullanırsınız: `destek@leikki.com.tr`.
- Bu metin bilgilendirmek içindir. Sizden ya da çocuğunuzdan onay veya kabul istemez.

## Kısım A — Velilere tam metin

### 1. Bu metin kimin için

1.1. Bu metin, çocuğunu Leikki Oyun'a bağlayan veliler içindir. Çocuğunuzun oyunda oluşan verisinin nasıl işlendiğini anlatır. KVKK md. 10 gereği hazırlanmıştır.

1.2. Çocuğunuzun verisi sizin adınıza ve sizin yönetiminizde işlenir. Leikki Ebeveyn'deki veriler için **Leikki Ebeveyn Aydınlatma Metni** ([Leikki Ebeveyn Aydınlatma Metni](/yasal/aydinlatma-ebeveyn)) geçerlidir; bu iki metin birlikte okunur.

1.3. Kısım B'deki kısa notu çocuğunuzla birlikte okumanızı öneririz.

1.4. **Çocuk.** 18 yaşından küçük çocuğun bu hizmetle ilgili hak ve yükümlülüklerini velisi ya da yasal temsilcisi olan ebeveyn kullanır ve üstlenir. Çocuğun hesabını veli açar ve yönetir; çocuğun kullanımından, çocuk adına verilen onaylardan ve girilen kayıtlardan ebeveyn sorumludur.

1.5. **Genel ilke.** Leikki, kullanıcıların kendi kayıtlarını tutması ve isterse paylaşması için bir araç sunar. Leikki; ebeveyn, çocuk ve uzman arasındaki ilişkinin, kullanıcıların girdiği kayıtların ve bu kayıtlara dayanarak verilen kararların tarafı değildir ve bunlar için bir sorumluluk ya da yükümlülük üstlenmez. Bu ilke yasanın izin verdiği en geniş ölçüde geçerlidir; kast, ağır kusur, tüketicinin vazgeçilemez hakları ve kişisel verilerin korunmasına ilişkin kanuni yükümlülükler saklıdır. Her kullanıcı kendi girdiği kayıttan sorumludur.

### 2. Veri sorumlusu

İşleten (Leikki'yi işleten gerçek kişi; Gizlilik Politikası 1. bölüm): `[AD SOYAD]`, `[ADRES]`, `[MERSİS/VKN]`. İletişim (KVKK başvuruları dahil): `destek@leikki.com.tr`.

"Leikki" ya da "Platform": İşleten tarafından işletilen uygulamaların (Leikki Ebeveyn, Leikki Oyun, Leikki Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer.

### 3. Oyun çocuğunuzu nasıl tanır

3.1. Çocuğunuz oyuna e-posta ya da şifreyle girmez. Oyun cihazda, ad ya da e-posta istemeyen bir oturum açar. Bu oturuma rastgele bir kimlik verilir; bu kimlik çocuğunuzla ilişkilendirildiği için kişisel veri sayılır.

3.2. Siz Leikki Ebeveyn'de bir giriş kodu ürettiğinizde (yazı ya da QR olarak), kod 15 dakika geçerlidir ve bir kez kullanılır. Çocuğunuz kodu yazınca ya da QR'ı okutunca bu oturum, sizin açtığınız çocuk profiline bağlanır.

3.3. Oturum anahtarı cihazın güvenli alanında (iOS anahtar zinciri, Android güvenli depolama) tutulur. Oyun sonraki açılışlarda sessizce devam eder.

3.4. Giriş kodunu yalnız çocuğunuzun cihazında kullanın. Kodu ya da QR'ı başkasıyla paylaşmayın: kodu kullanan cihaz, çocuğunuzun maceralarını ve sizinle mesajlarını görebilir.

### 4. Hangi verileri işliyoruz

| Kategori | Veriler |
|---|---|
| Sizin Leikki Ebeveyn'de girdiğiniz | Çocuğun adı ya da takma adı, simgesi, yaş grubu (oyun bunları gösterir ve yaşa uygun ayarları seçer) |
| Oturum | Cihazın oturum kimliği |
| Oyun kaydı | Seviye, deneyim puanı (XP), evcil hayvanın durumu, eşyalar, adanın düzeni. Cihazda tutulur; sunucuda yedeği vardır. |
| İnci | İnci bakiyesi ve oyun içi harcamalar |
| Maceralar | Sizin Leikki Ebeveyn'de verdiğiniz rutin ve adımlar (oyunda her adım bir macera olarak görünür); çocuğun "Yaptım" ve "Yapamam" işaretleri; sizin onayınız, retiniz ve notunuz; zor bir macerada çift yıldız teklifine verdiği yanıt ve haftalık hedefte aldığı taş |
| Mesajlar | Çocuğun size yazdığı yazılar ve seçtiği hazır çıkartmalar; sizin ona gönderdiğiniz yazı, fotoğraf ve sesli mesajlar; okundu bilgisi |
| Ödüller | Çocuğun Güneş Taşı bakiyesi ve sizden istediği ödüller; sizin oyunda gönderdiğiniz hediyeler |
| Cihaz ve kullanım | Bildirim jetonu; oyunu açtığı günler, sürüm, platform, kullanılan ekran ve özelliklerin adları, açılış süresi gibi performans ölçümleri (serbest metin ve içerik yok); hatırlatmaların gönderilip gönderilmediği ya da neden atlandığı |
| Trafik kaydı | Oyunun açıldığı ve mesaj gönderildiği zaman ile o andaki IP adresi (mesajın içeriği yazılmaz) |
| Güvenlik | Kod giriş denemeleri (IP adresi dahil, kötüye kullanımı önlemek için kısa süre) |

**Almadıklarımız:** Çocuğunuzdan e-posta, telefon, şifre, adres, konum, fotoğraf, ses kaydı ya da kişi listesi almayız. Kamera görüntüsü kaydedilmez. Çocuğunuz oyundan dosya, fotoğraf ya da ses gönderemez.

### 5. Amaçlar ve hukuki sebepler

| Ne için | Hukuki sebep (KVKK) |
|---|---|
| Oyunu çocuğunuzun profiline bağlamak ve oturumu sürdürmek | md. 5/2-c — çocuğunuz adına yasal temsilcisi olarak kabul ettiğiniz Leikki Oyun hizmetinin ifası (yalnız oyunun sunulması için doğrudan gereken veriler) |
| Maceraları göstermek, "Yaptım"ı size iletmek, onaylanan macera için İnci ve Güneş Taşı yazmak | md. 5/2-c |
| Oyun kaydını yedeklemek (cihaz değişince kaldığı yerden devam) | md. 5/2-c |
| Aile içi mesajlaşma, ödül istekleri ve hediyeler | md. 5/2-c |
| Bildirim göndermek (cihazda izin verilmişse ve siz Leikki Ebeveyn'den kapatmadıysanız; açık başlar): genel haber ve seçtiğiniz saatte adım hatırlatması | md. 5/2-c |
| İnternette içerik barındıran hizmetler için kanunun istediği trafik kaydını tutmak (5651 sayılı Kanun md. 5) | md. 5/2-ç — kanuni yükümlülük |
| Oyunun işleyişini ölçmek, hataları bulmak ve oyunu geliştirmek (kullanım ve açılış süresi kayıtları; kendi sunucumuzda, üçüncü tarafa gitmez) | md. 5/2-f — meşru menfaat |
| Kod deneme sınırı ve kötüye kullanımı önleme | md. 5/2-ç (KVKK md. 12 güvenlik yükümlülüğü) ve md. 5/2-f |
| Yetkili kurumların usulüne uygun talepleri | md. 5/2-a ve md. 5/2-ç |


Çocuğunuzun verisini reklam ya da pazarlama için kullanmayız, satmayız; çocuk hakkında profil çıkarmayız. Ekibimiz yalnız size destek önerisi sunmak için çocuğun rutin gidişine bakar (6. bölüm, "Destek önerileri"); bu bakış puan, tanı ya da hakkınızda bir karar üretmez. Tek otomatik ayar şudur: oyun, bir maceranın son 4 haftada yarıdan az yapıldığını cihazın içinde sayar ve o macerada haftada en çok bir kez "çift yıldızla bir daha dene" teklifi gösterir. Bu sayı sunucuya gönderilmez, kimseye gösterilmez, çocuk hakkında bir değerlendirme ya da karar sayılmaz; sunucuya yalnız teklife verilen yanıt gider (4. bölüm).

### 6. Verileri kim görür

- **Siz ve ailenizdeki diğer ebeveyn:** maceraları, "Yaptım" ve "Yapamam"ları, İnci ve Güneş Taşı bakiyesini, mesajları, ödül isteklerini görürsünüz.
- **Kardeşler:** birbirinin mesajlarını ve hesabını görmez. Her cihaz yalnız kendi çocuğunun profilini görür.
- **Uzman — yalnız sizin açık rızanızla:** Çocuğunuzu Leikki Ebeveyn'de bir uzmanla paylaşırsanız uzman, Leikki Uzman'da profil bilgilerini, maceraları (sizin verdiğiniz adımları), "Yaptım" ve "Yapamam" işaretlerini ("Yapamam" nedeni dahil) **yalnız okur**. Oyun kaydını, mesajları, İnci hareketlerini, Güneş Taşı bakiyesini ve harcamalarını göremez. Paylaşımı istediğiniz an durdurursunuz.
- **Hizmet sağlayıcılar:** veriler Supabase sunucularında (Frankfurt, Almanya; AB bölgesi) tutulur; bildirimler Apple'ın bildirim hizmetiyle (APNs) gönderilir; Android sürümünde çocuğa anlık bildirim gönderilmez. Bu alıcılar barındırma ve veritabanı hizmeti ile bildirim hizmetidir. Sağlayıcılar veriyi yalnız bizim adımıza işler; veriyi bu metinde anlattığımız korumayla aynı ya da ona eşdeğer bir düzeyde korumakla yükümlüdür, bunu her biriyle yaptığımız sözleşme güvence altına alır. Kayıtların saklanması ve bildirimlerin iletilmesi için bazı bilgiler yurt dışındaki hizmet sağlayıcılarına gider; hangi bilginin kime, hangi ülkeye ve neden gittiği Leikki Ebeveyn Aydınlatma Metni 5.5 ve 5.6'dadır.
- **Yetkili ekibimiz:** yalnız destek, güvenlik ve kanuni yükümlülük için, iki adımlı girişle, gerekçe yazarak ve kayıt altında erişir. Sizin destek talebinizde çocuğun son 90 günlük rutinlerine ve ödüllerine bakabilir; çocuğun adını ve doğum gününü yalnız hesabınıza kayıtlı e-posta adresinden yazılı isteğinizle düzeltir. Mesaj içerikleri ekip ekranlarında gösterilmez.
- **Destek önerileri:** ekibimiz, rutin zorlaştığında size uygulama içinde öneri sunabilmek için çocuğun rutin gidişine (tamamlama oranı, "Yapamam" yanıtları, onay bekleyen adımlar, son 12 hafta) bakar; bu incelemede çocuğun adı gösterilmez, yalnız yaş grubu görünür. Davranış kayıtları, mesajlar ve uzman kayıtları girmez. Puan, tanı ya da reklam için değildir. Dayanak meşru menfaattir (md. 5/2-f); Leikki Ebeveyn'de **Aile › Hesap**'tan istediğiniz an kapatırsınız.
- **Yetkili kurumlar:** yalnız usulüne uygun talep olursa ve talep kapsamıyla sınırlı olarak.
- **Aileden ayrılan ebeveyn:** ailede iki ebeveyn varsa her biri Leikki Ebeveyn'de yalnız kendini aileden ayırabilir (Aile › Hesap › Hesabı yönet › Aileden ayrıl). Ayrılan ebeveyn o andan sonra çocuğunuzun maceralarını, işaretlerini ve mesajlarını göremez. Kayıtlar silinmez, ailede kalan ebeveynde sürer. Çocuğunuzun cihazı aileye bağlı kalır; oyun ve ilerleme değişmez. Ayrılan ebeveynin telefonunda çocuğun girişi varsa kalan ebeveyn o cihazın bağlantısını kaldırabilir. Ayrıntı Leikki Ebeveyn Kullanım Koşulları 7. maddede.

Çocuğunuz oyunda yabancılarla konuşamaz, başka oyuncuları göremez, kimseyle eşleşmez.

### 7. Kamera, izinler ve ebeveyn kapısı

7.1. **Kamera** yalnız giriş ekranında, yalnız QR kodu okumak için açılır. Okuma cihazın içinde yapılır (iPhone ve iPad'de iOS'un kendi araçlarıyla, Android'de cihaz içinde çalışan bir kitaplıkla); görüntü ya da okuma bilgisi üçüncü taraf bir hizmete gönderilmez. Görüntü kaydedilmez, hiçbir yere gönderilmez. QR yalnız giriş kodunu taşır; çocuğun adı ya da kimliği QR'da yoktur.

7.2. Kamera bir cihazda ilk kez istenmeden önce **ebeveyn kapısı** çıkar. Ebeveyn kapısı, bir yetişkinin çözeceği bir sorudur. Ayarlar, kamera izni, dış bağlantılar ve yasal bilgiler bu kapının arkasındadır. Lütfen soruyu çocuğunuza çözdürmeyin.

7.3. **Bildirim.** Leikki Oyun ilk açılışta kısa bir açıklamayla telefonun bildirim iznini sorar; bu izni çocuğunuz da verebilir. İzin verilmese de oyun çalışır. Çocuğa anlık bildirim açık başlar; Leikki Ebeveyn'den istediğiniz an kapatabilirsiniz. Çocuğunuz telefonda izin verirse cihazın bildirim anahtarı kaydedilir; bildirimi kapattığınızda silinir. Bildirim açıkken iki tür bildirim gidebilir: ara sıra genel bir haber ve bir adım için saat seçtiyseniz o saatte kısa bir hatırlatma. Sıklık sınırlıdır; sınırı ve duraklatmayı Leikki Ebeveyn'den siz ayarlarsınız. Çocuk o adımı zaten yaptıysa hatırlatma gitmez. Çocuk bir adımı üst üste üç hatırlatmada yapmadıysa o adımın hatırlatması kendiliğinden gün aşırıya iner ve size haber verilir. Bildirim metni geneldir ("Adada yeni bir haber var!"); rutin ya da macera adı, mesaj, not ya da kişi adı yazmaz. Mesajın kendisi ve başı (en çok 120 karakter) yalnız oyunun içindeki haber ve posta kutusunda görünür. Android sürümünde çocuğa anlık bildirim gönderilmez.

### 8. Reklam, satın alma ve izleme yok

- Oyunda reklam gösterilmez.
- Uygulama içi satın alma yoktur. Oyunda ödeme ekranı ya da satın alma bağlantısı da yoktur. İnci parayla alınamaz; yalnız sizin onayladığınız maceralarla (ve bir kez hoş geldin hediyesi olarak) kazanılır.
- Üçüncü taraf analiz, reklam ya da izleme aracı yoktur. Çocuğunuzun verisi reklam, analiz ya da pazarlama için hiçbir üçüncü tarafa verilmez; bildirim göndermek için yalnız Apple'ın bildirim hizmeti kullanılır (Android sürümünde çocuğa anlık bildirim gönderilmez). Kullanım kayıtları yalnız kendi sunucumuzda tutulur.
- Oyundan dışarıya giden her bağlantı ebeveyn kapısının arkasındadır (7.2).
- Destek önerileri için rutin gidişe bakılması (puan ya da tanı üretmez, kapatılabilir) dışında çocuğunuzun verisiyle profil çıkarmayız (oyundaki tek otomatik ayar, cihazda kalan "bir daha dene" teklifidir; 5. bölüm), veriyi kimseye satmayız.

### 9. Ne kadar süre saklıyoruz

| Veri | Süre |
|---|---|
| Çocuk profili, maceralar, mesajlar, İnci ve Güneş Taşı hareketleri, sunucudaki oyun yedeği | Ailenin hesabı silinene kadar |
| Cihazdaki oyun kaydı | Bağlantı kaldırılana ya da oyun cihazdan silinene kadar (bağlantı kapanınca oyun bu cihazdaki kaydı siler; oyundaki "Çıkış" silmez) |
| Kod deneme kayıtları (IP dahil) | 15 dakika – 1 gün |
| Hatırlatma kayıtları | Kısa süre; sonra kendiliğinden silinir |
| Trafik kaydı (IP ve zaman) | 1 yıl (kanuni süre); hesap silinse de bu süre dolunca silinir |
| Kullanım kayıtları | 25 ay, sonra yalnız kimliksiz toplamlar |

**Bağlantıyı kaldırmak:** Leikki Ebeveyn'de çocuğun "Cihaz bağlantısını kaldır" seçeneğiyle oyunun hesaba erişimi biter. Oyun "Bağlantın kapatıldı" der. Oyun bu cihazdaki kaydı ve oturumu siler; sunucudaki yedek, aile silinmedikçe kalır ve yeni kodla bağlanınca geri gelir.

**Silmek:** Leikki Ebeveyn'de hesabınızı sildiğinizde, ailede başka ebeveyn yoksa çocuğun sunucudaki bütün verisi (profil, maceralar, mesajlar, İnci, oyun yedeği) de silinir. Tek bir çocuk profilinin ya da yalnız oyun yedeğinin silinmesini 10. maddedeki yollarla başvurarak isteyebilirsiniz; en geç 30 gün içinde sileriz. Uygulamayı açamıyorsanız silmeyi uygulamayı açmadan da isteyebilirsiniz: kayıtlı e-posta adresinizden `destek@leikki.com.tr` adresine yazın (konu: "KVKK başvurusu: hesap silme") ya da `https://leikki.com.tr/destek` sayfasındaki destek formunda "Kişisel veriler (KVKK)" konusunu seçin. Talebinizi, hesabınıza kayıtlı adrese gönderdiğimiz doğrulama iletisini onayladığınızda işleme alırız; en geç 30 gün içinde sonuçlandırır ve aynı adrese bildiririz.

### 10. Haklarınız ve başvuru

Çocuğunuz adına KVKK md. 11'deki hakları veli olarak siz kullanırsınız: verinin işlenip işlenmediğini öğrenmek, bilgi istemek, düzeltme, silme, aktarılan kişileri öğrenmek, itiraz ve zararın giderilmesini istemek. Başvuru yolları ve süreler Leikki Ebeveyn Aydınlatma Metni'nin 9. ve 10. maddelerindedir: Leikki Ebeveyn içinden (Aile › Hesap › Yasal ve gizlilik › KVKK başvurusu), kayıtlı e-postanızdan `destek@leikki.com.tr` adresine (konu: "KVKK başvurusu") ya da yazılı olarak yukarıda yazan adrese. En geç 30 gün içinde ücretsiz yanıt veririz.

Yürürlük tarihi: [TARİH]

## Kısım B — Çocuğa kısa not (6–12 yaş)

> **Merhaba!**
>
> Bu oyunda oynarken oyun bazı şeyleri hatırlar: seviyeni, eşyalarını ve ailenin verdiği maceraları.
> Bunları oyun çalışsın ve daha iyi olsun diye saklarız; kimseye satmayız.
> Maceralarını ailen görür; ailen izin verirse bir uzman da görebilir.
> Bu oyunda sadece ailen seninle konuşabilir; başka kimse sana yazamaz.
> Oyunda reklam yok ve oyun senden hiç para istemez.
> Kamerayı sadece ailenin gösterdiği kodu okutmak için açarız; fotoğrafını çekmeyiz.
> Ayarlar sayfası ve dışarıya açılan her bağlantı, büyüğünün çözebileceği bir soruyla korunur.
> Merak ettiğin ya da canını sıkan bir şey olursa ailene söyle.

$md$)
on conflict (key, version) do update set title = excluded.title, apps = excluded.apps,
  requires_acceptance = excluded.requires_acceptance, body_md = excluded.body_md, body_tpl = null
where public.legal_documents.status = 'draft';

insert into public.legal_documents (key, version, title, apps, requires_acceptance, body_md)
values ('aydinlatma-uzman', 'v6', 'Leikki Mercek Uzman Aydınlatma Metni', '{clinic}', true, $md$# Leikki Mercek Uzman Aydınlatma Metni

## Kısaca

- **Kim:** Leikki Mercek'i İşleten işletir (1.1). Sizin (uzmanın) hesap verileriniz için veri sorumlusu biziz. Ailelerle çalışırken girdiğiniz kayıtlarda veri sorumlusu sizsiniz (ya da kliniğiniz), biz veri işleyeniz; ayrıntı **Veri İşleme Eki**'nde.
- **Ne topluyoruz:** adınız, unvanınız, e-postanız, klinik adınız, çalıştığınız klinikler ve ekip rolünüz; üyelik bilgisi; karşılama anketi yanıtlarınız; içerik barındırmayan kullanım kayıtları; bir çocuğun kaydını açtığınızı, dışa aktardığınızı ya da değiştirdiğinizi gösteren erişim kaydı.
- **Neden:** hesabınızı açmak ve hizmeti sunmak, ailelere ve ekibinize kim olduğunuzu göstermek, üyeliğinizi yürütmek, güvenliği sağlamak ve ürünü kimliksiz toplamlarla geliştirmek.
- **Aileler ne görür:** adınız, unvanınız, klinik adınız; aileye gösterilmesini seçtiğiniz randevular. Davet e-postasında gönderen adınız görünür; aile yanıtlarsa yanıt e-posta adresinize gelir.
- **Yapmadıklarımız:** verinizi satmayız; reklam göstermeyiz; üçüncü taraf analiz ya da izleme aracı kullanmayız; verinizi yapay zekâ hizmetine göndermeyiz. Raporlardaki otomatik açıklamalar önceden belirlenmiş kurallarla üretilir; kişisel verilerinizi bir üretken yapay zekâ hizmetine göndermeyiz.
- **Sunucular:** verileriniz yurt dışındaki sunucularda tutulabilir; aktarım KVKK md. 9'daki usulle yapılır.
- **Haklarınız:** KVKK md. 11'deki haklarınızı uygulama içinden ya da `destek@leikki.com.tr` adresinden (konu: "KVKK başvurusu") kullanabilirsiniz; en geç 30 gün içinde ücretsiz yanıt veririz. Hesabınızı uygulama içinden silebilirsiniz; uygulamayı açamıyorsanız silmeyi e-postayla da isteyebilirsiniz (9.5).
- **Bu metin bilgilendirme içindir:** sizden onay ya da kabul istemez. Kullanım şartları Uzman Hizmet Sözleşmesi'ndedir ve orada ayrıca kabul edilir.

---

## 1. Veri sorumlusu ve bu metnin kapsamı

1.1. Kişisel verileriniz, veri sorumlusu sıfatıyla Leikki'yi işleten gerçek kişi `[AD SOYAD]` ("İşleten", "Platform", "biz"; Gizlilik Politikası 1. bölüm) tarafından işlenir. Adres: `[ADRES]`. MERSİS/VKN: `[MERSİS/VKN]`. İletişim: `destek@leikki.com.tr` (bütün konular; kişisel veri başvurularında konu: "KVKK başvurusu").

1.2. Platform; çocuklar için Leikki Oyun, ebeveynler için Leikki Ebeveyn ve uzmanlar için Leikki Mercek uygulamalarını işletir. "Leikki" ya da "Platform": İşleten tarafından işletilen uygulamaların (Leikki Ebeveyn, Leikki Oyun, Leikki Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer. Bu metinde Platforma yüklenen hak ve yükümlülükler, veri sorumlusu olarak onu işleten kişiye aittir. Bu metin, **Leikki Mercek hesabı açan uzmanların ve klinik ekip üyelerinin kendi kişisel verilerini** kapsar.

1.3. Bu metnin kapsamı dışında kalanlar:
   - a) **Uzman kayıtları** (ailelerle çalışırken yazdığınız notlar, hedefler, değerlendirmeler, rutin ve adım önerileri, hedef davranışlar, seans kayıtları, etiketler ve davet formuna girdiğiniz ebeveyn ve çocuk bilgileri): Bu kayıtlarda veri sorumlusu siz (ya da kliniğiniz), Platform veri işleyendir; rollerimiz ve yükümlülüklerimiz **Veri İşleme Eki**'nde ([Veri İşleme Eki (Leikki Mercek Uzman Hizmet Sözleşmesi, Ek-1)](/yasal/veri-isleme-eki)) düzenlenir. Bu kayıtları kendi beyanınızla ve kendi sorumluluğunuzda girersiniz; Leikki içeriği denetlemez, doğrulamaz, bunun için sorumluluk ya da yükümlülük üstlenmez.
   - b) **Aile verisi** (ebeveynin Leikki Ebeveyn'de oluşturduğu rutinler ve adımlar, tamamlamalar, davranış kayıtları ve olayları gibi veriler): Bunlar ebeveyn aydınlatma metnine tabidir; siz bu verileri yalnız ebeveynin açık rızasıyla ve paylaşım sürdükçe görürsünüz.

1.4. Bu metinde "Uzman" Leikki Mercek hesabı açan gerçek kişiyi, "Klinik" uzmanın Leikki Mercek'te çalıştığı alanı (kendi bireysel hesabı ya da bir kliniğin ekip hesabı; bir uzman birden çok klinikte çalışabilir), "Klinik sahibi" kliniği kuran ya da sahipliği devralan uzmanı, "Ekip üyesi" klinik sahibinin ekibe katılma isteğini kabul ederek kliniğe katılan uzmanı anlatır. Aile: uzmanın Leikki Mercek'te birlikte çalıştığı ebeveyn ve çocuk.

1.5. **Genel ilke.** Leikki, kullanıcıların kendi kayıtlarını tutması ve isterse paylaşması için bir araç sunar. Leikki; ebeveyn, çocuk ve uzman arasındaki ilişkinin, kullanıcıların girdiği kayıtların ve bu kayıtlara dayanarak verilen kararların tarafı değildir ve bunlar için bir sorumluluk ya da yükümlülük üstlenmez. Bu ilke yasanın izin verdiği en geniş ölçüde geçerlidir; kast, ağır kusur, tüketicinin vazgeçilemez hakları ve kişisel verilerin korunmasına ilişkin kanuni yükümlülükler saklıdır. Her kullanıcı kendi girdiği kayıttan sorumludur.

## 2. İşlediğimiz kişisel veriler ve toplama yöntemi

2.1. Aşağıdaki verileri, siz Leikki Mercek'e (iPhone, iPad ya da web) girdiğinizde ve uygulamayı kullandıkça otomatik yollarla; üyelik bilgisini ayrıca Apple'dan (Android sürümünde Google Play'den) ve RevenueCat'ten gelen bildirimlerle topluyoruz. Google ya da Apple ile girmeyi seçerseniz ad, e-posta ve hesap kimliğinizi o sağlayıcıdan alırız.

| Kategori | Veriler | Nereden |
|---|---|---|
| Kimlik | Ad soyad, unvan; Google ya da Apple ile girerseniz sağlayıcının verdiği hesap kimliği (Google profil fotoğrafının adresini de gönderir, kullanmayız) | Kayıt ve profil ekranı; siz seçerseniz Google ya da Apple (Apple yalnız iPhone ve iPad'de) |
| İletişim | E-posta adresi (Apple ile girişte isterseniz Apple'ın verdiği gizli iletme adresi) | Kayıt ekranı; siz seçerseniz Google ya da Apple |
| Mesleki bilgi | Klinik adı, çalışma biçimi (bireysel / klinik), çalıştığınız klinikler ve her birindeki rolünüz (sahip / üye), kliniğe katılma tarihi, sizi ekibe ekleyen uzmanın adı, kişisel kodunuz ve ekibe katılma istekleri, size atanan ya da sorumlusu olduğunuz aileler | Kayıt, ekip istekleri, klinik sahibinin atamaları |
| Hesap güvenliği | Şifre (yalnız kimlik doğrulama sağlayıcısında, geri çevrilemez biçimde özetlenmiş; biz göremeyiz), oturum bilgileri, kod deneme kayıtları (IP adresi dahil). İki adımlı doğrulamayı açarsanız doğrulama uygulamanızın kaydı (kimlik doğrulama sağlayıcısında) ve kurtarma kodlarınızın yalnız geri çevrilemez özeti. Otomatik kilidi yüz ya da parmak iziyle açarsanız bu bilgi cihazınızda kalır, bize gelmez | Giriş, kod ve Hesap › Güvenlik ekranları |
| Erişim kaydı | Bir çocuğun dosyasını açtığınız, rapor ya da ilerleme notunu yazdırdığınız, PDF olarak kaydettiğiniz ya da kopyaladığınız ve uzman kayıtlarında ekleme, değiştirme ya da silme yaptığınız an; hangi çocuk ve klinik, hangi işlem, cihaz türü. Ad, not ya da davranış metni yazılmaz | Leikki Mercek, otomatik |
| Karşılama anketi | Mesleğiniz, ailelerle çalışırken zorlandığınız alanlar, işinize yarayacak özellikler, Leikki Mercek'e geliş nedeniniz (yalnız klinik sahibine sorulur); anketi ya da bir adımını geçtiyseniz bu bilgi | İlk girişte bir kez gösterilen anket ekranı; her adım "Geç" ile atlanabilir |
| Üyelik | Plan (ücretsiz plan, Pro ya da Klinik), klinikteki aile sayısı ve kilitli aileler, dönem (aylık / yıllık), dönem sonu, otomatik yenileme durumu, mağaza işlem kimliği, ödeme olayları; RevenueCat'te hesabınıza bağlı rastgele kullanıcı kimliği. **Kart bilginiz bizde değil, Apple'dadır.** | Leikki Mercek üyelik ekranı, Apple, RevenueCat |
| Bildirim | Cihazınızın bildirim jetonu, size gönderilen bildirimler ve okunma bilgisi | Leikki Mercek (iPhone, iPad) |
| Kullanım kayıtları | Uygulamayı açtığınız günler, oturum sayısı, uygulama sürümü, platform, kullandığınız ekran ve özelliklerin olay adları (serbest metin ve içerik yazılmaz) | Leikki Mercek, otomatik |
| Hata kayıtları | Bir ekran hata verirse hatanın türü, ekran adı, uygulama sürümü, platform ve işletim sisteminin ana sürümü; sizinle ilişkilendirilmez, hesap ya da cihaz kimliği, IP adresi ve hatanın yazılı mesajı yazılmaz; bağlantı yoksa gönderilene kadar cihazda kısa süre bekleyebilir | Leikki Mercek, otomatik |
| Destek ve denetim | Destek yazışmalarınız; yetkili ekibimizin hesabınızda yaptığı işlemlerin denetim kaydı (kim, ne, ne zaman, hangi gerekçeyle) | Destek kanalları, yönetim paneli |
| Yazar bilgisi | Uzman kayıtlarından hangisini sizin yazdığınız | Leikki Mercek, otomatik |

2.2. Sizden **özel nitelikli kişisel veri** (ör. kendi sağlık veriniz) ya da T.C. kimlik numaranızı istemeyiz.

## 3. Amaçlar ve hukuki sebepler (KVKK md. 5)

| Amaç | İşlenen veriler | Hukuki sebep (öneri) |
|---|---|---|
| Hesabınızı açmak, giriş yapmanızı sağlamak, kliniğinizi ve ekibinizi yönetmek | Kimlik, iletişim, mesleki bilgi, hesap güvenliği | Sözleşmenin kurulması ve ifası (md. 5/2-c) |
| Ailelere ve ekip arkadaşlarınıza kim olduğunuzu göstermek (davet önizlemesi, Leikki Ebeveyn'de "Uzmanım", davet açılış sayfası, ekip ekranı, ekibe katılma isteği) | Ad, unvan, klinik adı, ekip rolü | Sözleşmenin ifası (md. 5/2-c) |
| Aile davetini sizin adınıza e-postayla iletmek | Ad, unvan, klinik adı, e-posta adresiniz (yanıt adresi olarak) | Sözleşmenin ifası (md. 5/2-c) |
| Üyeliği yürütmek, ödemeyi doğrulamak, ödeme kayıtlarını tutmak | Üyelik verileri | Sözleşmenin ifası (md. 5/2-c); kanuni yükümlülük (md. 5/2-ç; vergi ve ticaret mevzuatı) |
| Hizmet bildirimleri göndermek (ör. davetin açılması ya da kabulü, ekibe katılma isteği, size aile atanması) | Kimlik, bildirim | Sözleşmenin ifası (md. 5/2-c) |
| Takviminizi ve seanslarınızı göstermek, çakışmaları denetlemek | Mesleki bilgi | Sözleşmenin ifası (md. 5/2-c) |
| Güvenlik ve kötüye kullanımın önlenmesi (kod deneme sınırı, e-posta gönderim sınırı, hesabın askıya alınması, denetim kaydı, isteğe bağlı iki adımlı doğrulama, otomatik kilit, çocuk kayıtlarına erişimin kaydı) | Hesap güvenliği, kullanım, denetim ve erişim kayıtları | Meşru menfaat (md. 5/2-f); veri güvenliği yükümlülüğü (md. 5/2-ç, md. 12) |
| Destek taleplerinizi yanıtlamak | Kimlik, iletişim, destek yazışmaları, ilgili hesap bilgileri | Sözleşmenin ifası (md. 5/2-c); meşru menfaat (md. 5/2-f) |
| Size uygun ilk adımı önermek; hizmetin işleyişini ölçmek, hataları bulmak, ürünü geliştirmek (kimliksiz toplamlarla) | Kullanım kayıtları, sizinle ilişkilendirilmeyen hata kayıtları, üyelik kayıtları (yalnız sayı), karşılama anketi yanıtları | Meşru menfaat (md. 5/2-f). Anket ilk girişte bir kez sorulur ve her adımı atlanabilir; yanıtlar yönetim ekranında yalnız toplam sayı olarak görünür |
| Hukuki uyuşmazlıklarda hakların korunması; yetkili mercilerin usulüne uygun taleplerinin karşılanması | İlgili veriler, taleple sınırlı | Bir hakkın tesisi, kullanılması veya korunması (md. 5/2-e); kanuni yükümlülük (md. 5/2-ç) |

## 4. Verileriniz kimlere, hangi amaçla aktarılır

4.1. **Ailelere görünen bilgiler.** Sizin davet ettiğiniz ya da sizinle paylaşım yapan ebeveynler Leikki Ebeveyn'de (orada uzman ürününün adı Leikki Uzman'dır) şunları görür: adınız, unvanınız, klinik adınız (bireysel hesapta yalnız unvanınız ve adınız). Leikki uzman hakkında bir doğrulama ya da yetki beyanı göstermez. Aileye gösterilmesini seçtiğiniz randevularda gün, saat, süre, tür, yer, girdiyseniz seans ücreti ve adınız görünür. Aileye gönderdiğiniz raporlar, notunuz ve gönderim anındaki adınız ve unvanınızla birlikte ailenin uygulamasında durur. Davet e-postasında gönderen adı olarak adınız ve Leikki adı, metinde unvanınız ve klinik adınız yer alır; aile bu e-postayı yanıtlarsa yanıt sizin e-posta adresinize gider ve aile adresinizi görür. Ebeveyn, kendi Leikki Ebeveyn ekranında daha önce çalıştığı uzmanların adlarını görmeye devam edebilir. Bu aktarımın amacı, ebeveynin çocuğunun verisini kiminle paylaştığını bilerek karar vermesidir (md. 5/2-c, md. 8).

4.2. **Ekibinize görünen bilgiler.** Aynı klinikteki uzmanlar adınızı, unvanınızı ve ekip rolünüzü görür. Klinik sahibi; ekip üyelerinin katılma tarihini, kimin eklediğini, ekip üyelerinin gönderdiği aile davetlerini ve bunların durumunu görür. Sizi ekibine eklemek isteyen klinik sahibi, kişisel kodunuzu yazınca adınızı ve unvanınızı görür. Birden çok klinikte çalışıyorsanız, bir kliniğin sahibi başka yerlerdeki seans saatlerinizi o kliniğin takviminde yalnız "dolu" olarak görür (öteki klinik ve aile bilgisi olmadan). Karşılama anketi yanıtlarınız ekibinize ve ailelere **görünmez**.

4.3. **Sonraki uzmana aktarılmayan bilgiler.** Bir ebeveyn çocuğunun takibini başka bir uzmana taşıdığında ve açıkça izin verdiğinde, sizin yazdığınız uzman kayıtları sonraki uzmana salt okunur olarak açılabilir (Uzman Hizmet Sözleşmesi ve Veri İşleme Eki). Bu durumda **adınız, unvanınız, klinik adınız, iletişim ve kimlik bilgileriniz sonraki uzmana aktarılmaz**; sonraki uzman yalnız "Önceki uzman 1" gibi bir sıra adı ve dönemi (ay olarak) görür. Kayıt metinlerinde geçen klinik ve uzman adları ile e-posta ve telefon bilgileri otomatik olarak gizlenir. Bu gizleme en iyi çabayla yapılır; yazım hatalı ya da kısaltılmış adlar yakalanamayabilir. Bu nedenle serbest metin alanlarına kendinizin ya da başkalarının kimlik bilgisini yazmamanızı rica ederiz.

4.4. **Platformun yetkili ekibi.** Yetkili ekip üyelerimiz; yalnız destek talebinizi yanıtlamak, güvenlik ve kötüye kullanım incelemesi, üyelik ve ödeme sorunları ve kanuni yükümlülükler için hesap bilgilerinize, üyelik durumunuza ve kullanım sayılarınıza erişebilir. Erişim iki adımlı doğrulamayla ve rolle sınırlıdır, her değişiklik gerekçe yazılarak yapılır ve silinemez bir denetim kaydına geçer. Notlarınız, seans kayıtlarınız ve aileye gönderdiğiniz rapora kendi yazdığınız not ("Uzmanınızın notu") yönetim ve destek ekranlarında **gösterilmez**; ekibimiz bunları açmaz ve düzeltmez. Ekibimizin en yetkili rolü, sizin ya da ailenin destek talebini çözmek, hizmetin düzgün çalışması için bildirilen ya da sistemin bulduğu bir hatayı gidermek, güvenlik ya da kötüye kullanım incelemesi ve kanuni yükümlülük için, Uzman Hizmet Sözleşmesi 13.4-ç ve Veri İşleme Eki 6.1-f'deki talimatınızla ve gerekçe yazarak, aileye gönderdiğiniz bir raporun ailenin kayıtlarından üretilen kısmına (sayılar, tablolar ve grafikler) bakabilir; rapor değiştirilmez. Her açılış silinemez bir kayda geçer ve 3 yıl saklanır; istediğinizde açılışların listesini size veririz. Ebeveynin isteğiyle kayıtlarınız değiştirilmez, bu tür istekleri size iletiriz. Erişim kaydı (2.1) size ve ailelere uygulamada gösterilmez; ekibimizin en yetkili rolü bu kayda yalnız güvenlik ve kötüye kullanım incelemesi, veri ihlali, ilgili kişi başvurusu ve kanuni yükümlülük için, gerekçe yazarak bakar ve bu bakış da denetim kaydına geçer.
4.5. **Hizmet sağlayıcılar (alt işleyenler).** Hizmeti sunmak için, bizim adımıza ve talimatımızla çalışan aşağıdaki sağlayıcılara gereken ölçüde veri aktarırız. Güncel liste ayrıca yayımlanır.

| Sağlayıcı | Ne için | Hangi verileriniz | Konum |
|---|---|---|---|
| Supabase | Veritabanı, kimlik doğrulama, dosya depolama, sunucu işlevleri | Bu metindeki bütün veriler | Frankfurt, Almanya; AB bölgesi |
| Apple | App Store (üyelik satışı; satıcı Apple'dır), bildirim gönderimi (APNs) | Üyelik işlemleri, bildirim jetonu ve bildirim metni | ABD / AB |
| Google | Android sürümünde: bildirim gönderimi (Firebase Cloud Messaging; Firebase Analytics kullanılmaz) ve Google Play'de üyelik satışı (Google Play Faturalandırma; satıcı Google'dır) | Bildirim jetonu ve bildirim metni; üyelik işlemleri | Küresel |
| RevenueCat | Üyelik durumunun doğrulanması (App Store ve, Android sürümünde, Google Play) | Rastgele kullanıcı kimliği, klinik kimliği, satın alma kayıtları, cihaz ve işletim sistemi bilgisi | ABD |
| Resend | İşlem e-postaları (hesap e-postaları: doğrulama, şifre sıfırlama, e-posta değişikliği; sizin adınıza aile daveti; bu e-postalar açıksa üyelik bildirimleri: başlama, plan değişikliği, yıllık üyelikte yenileme öncesi hatırlatma, yenileme, ödeme sorunu, sona erme, iade) ve destek yazışmalarına giden yanıtlar | E-posta adresiniz, adınız, unvanınız, klinik adınız, üyelik bildirimlerinde üyelik bilgileri (paket, tutar, tarihler), e-posta içeriği | ABD / AB |
| Cloudflare | Yönetim panelinin ve Leikki Mercek web sürümünün sayfalarının barındırılması; destek@ adresine gelen e-postaların alınıp destek kaydına iletilmesi (e-posta orada saklanmaz) | Yetkili ekibin ekranına gelen hesap ve üyelik bilgileri; web sürümünü açtığınızda bağlantı kayıtları (IP adresi, tarayıcı bilgisi); destek e-postasının gönderen adresi, konusu ve içeriği | Küresel |
| Google (Gmail SMTP) — yalnız test dönemi | Test e-postaları | E-posta adresi, e-posta içeriği | ABD |

Bu sağlayıcılar verilerinizi yalnız bu hizmetler için işler, kendi amaçlarıyla kullanmaz. Verinizi paylaştığımız bu sağlayıcılar, verinizi bu metinde anlattığımız korumayla aynı ya da ona eşdeğer bir düzeyde korumakla yükümlüdür; bunu her biriyle yaptığımız sözleşme (veri işleme ve gizlilik şartları) güvence altına alır. Alıcı grupları: barındırma ve veritabanı hizmeti, uygulama mağazası ve bildirim hizmeti, üyelik doğrulama hizmeti, e-posta hizmeti, barındırma ve e-posta yönlendirme hizmeti.

**Google ya da Apple ile giriş (siz seçerseniz).** Düğmeye dokununca o şirketin kendi giriş ekranı açılır. Girişte Google ve Apple, sizin onlardaki hesabınız bakımından bağımsız veri sorumlusudur (yukarıdaki tabloda değildir); orada verdiğiniz bilgiler ve hangi uygulamaya girdiğiniz bilgisi onların gizlilik koşullarına tabidir. Bize ad, e-posta ve hesap kimliği gelir; Google profil fotoğrafınızın adresini de gönderir, onu kullanmayız. Giriş sırasında onlara danışanlarınıza, ailelere ya da notlarınıza ait bilgi göndermeyiz.

4.6. **Yetkili merciler.** Mahkeme, savcılık ya da yetkili kamu kurumunun usulüne uygun talebi hâlinde verileriniz, talep kapsamıyla sınırlı olarak bu mercilere aktarılabilir; kanunen yasak değilse sizi bilgilendiririz (md. 5/2-ç, md. 8). Gerçeğe aykırı beyan ya da kötüye kullanım hâlinde ilgili kayıtlar yetkili mercilerle paylaşılabilir (Uzman Hizmet Sözleşmesi).

4.7. **İşletme devri.** Platformun birleşmesi, devri ya da varlık satışı hâlinde verileriniz, aynı amaçlarla ve aynı koruma düzeyiyle devralan tarafa aktarılabilir; sizi önceden bilgilendiririz ve hesabınızı silme hakkınız saklıdır.

4.8. **Yapmadıklarımız.** Verilerinizi satmayız, kiralamayız; reklam ağlarıyla paylaşmayız; profil çıkarıp pazarlama yapmayız; Leikki Mercek'te üçüncü taraf analiz ya da izleme aracı kullanmayız (tanıtım sitelerimizde ölçüm aracı yalnız çerez bandında onay verirseniz yüklenir; Tanıtım Siteleri Çerez Politikası); verilerinizi yapay zekâ hizmetine göndermeyiz. Raporlardaki otomatik açıklamalar önceden belirlenmiş kurallarla üretilir; kişisel verilerinizi bir üretken yapay zekâ hizmetine göndermeyiz.

## 5. Yurt dışına aktarım

5.1. Hizmet sağlayıcılarımızın sunucuları yurt dışında bulunabilir (madde 4.5'teki "Konum" sütunu). Aktarımın amacı yalnız hizmeti çalıştırmaktır (veritabanı, depolama, e-posta, ödeme, bildirim). Veritabanımızın bulunduğu bölge: Frankfurt, Almanya; AB bölgesi.

5.2. Aktarımda her sağlayıcının veri işleme sözleşmesindeki güvencelere dayanırız; sözleşmelerin bağlantıları Hizmet Sağlayıcılar listesindedir. Aktarılan ülke için Kurul'un yeterlilik kararı ya da sağlayıcıyla imzalanmış Kurul standart sözleşmesi bulunduğunda ona dayanır, standart sözleşmeyi imzadan sonra 5 iş günü içinde Kurul'a bildiririz. Google ya da Apple ile girmeyi seçtiğinizde giriş, sizin o şirketteki hesabınızla ve o şirketin koşullarıyla yapılır; bu adımda verinizi biz aktarmayız, o şirket bize yalnız giriş bilgilerini (ad, e-posta, hesap kimliği; Google ayrıca profil fotoğrafı adresini, onu kullanmayız) iletir.

## 6. Kimliğiniz ve unvanınız

6.1. Leikki uzmanın kimliğini, mesleki unvanını ya da meslek icra yetkisini doğrulamaz ve bunun için belge istemez. Ailelere yalnız sizin beyan ettiğiniz ad, unvan ve klinik adı gösterilir; Leikki bunlar hakkında bir doğrulama ya da yetki beyanı vermez. Bilgilerin doğruluğu sizin beyanınızdır ve sorumluluğunuzdadır (Uzman Hizmet Sözleşmesi).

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
- Aile hesabını ya da çocuğun profilini silerse aile verisine erişiminiz hemen biter; o aileye ait notlarınız ve kayıtlarınız 30 gün yalnız size salt okunur açık kalır, size uygulamada ve e-postayla haber verilir, sonra silinir. Bu kural ailenin kendi verisi üzerindeki kontrolünü ve silme hakkını korur; kayıtlar aileye bağlı takip kayıtlarıdır ve Leikki bir arşiv sistemi değildir.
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
- Leikki Mercek içinden: Hesap › Yasal ve gizlilik › KVKK başvurusu (hesabınıza bağlıdır, kimliğinizi ayrıca kanıtlamanız gerekmez);
- Leikki Mercek'te kayıtlı e-posta adresinizden `destek@leikki.com.tr` adresine (konu: "KVKK başvurusu");
- kayıtlı elektronik posta (KEP), güvenli elektronik imza ya da mobil imzayla;
- yazılı olarak 1.1'de yazan adrese.

9.2. Başvurunuzda adınız soyadınız, (yazılı başvuruda) imzanız, tebligata esas adresiniz ya da e-posta adresiniz ve talep konunuz bulunmalıdır. Kimliğinizi doğrulamak için ek bilgi isteyebiliriz.

9.3. Başvurunuzu niteliğine göre en kısa sürede ve **en geç 30 gün** içinde ücretsiz sonuçlandırırız. İşlem ayrıca bir maliyet gerektirirse Kurul'un belirlediği tarifeye göre ücret alınabilir. Başvurunuz reddedilir, yanıtı yetersiz bulursanız ya da süresinde yanıt verilmezse Kişisel Verileri Koruma Kurulu'na şikâyette bulunabilirsiniz (md. 14).

9.4. **Uzman kayıtlarına ilişkin başvurular:** Bir ebeveyn ya da başka bir kişi, sizin girdiğiniz uzman kayıtlarıyla ilgili olarak bize başvurursa başvuruyu Veri İşleme Eki'ndeki usulle size iletiriz.

9.5. **Hesap silme:** Hesabınızı Leikki Mercek içinden (Hesap › Hesabı sil) silebilirsiniz. Uygulamaya giremiyorsanız silmeyi uygulamayı açmadan da isteyebilirsiniz: kayıtlı e-posta adresinizden `destek@leikki.com.tr` adresine yazın (konu: "KVKK başvurusu: hesap silme") ya da `https://leikki.com.tr/destek` sayfasındaki destek formunda "Kişisel veriler (KVKK)" konusunu seçin. Talebinizi, hesabınıza kayıtlı adrese gönderdiğimiz doğrulama iletisini onayladığınızda işleme alırız; en geç 30 gün içinde sonuçlandırır ve aynı adrese bildiririz. Ücretli paketiniz varsa App Store üyeliğiniz Apple hesabınızdan (Android sürümünde Google Play üyeliğiniz Google hesabınızdan) ayrıca iptal edilmelidir; hesap silmek üyeliği kendiliğinden iptal etmez.

## 10. Değişiklikler

Bu metin değişirse yeni sürümü Leikki Mercek'te ve herkese açık adreste yayımlarız; esaslı değişiklikleri uygulama içinde ve e-postayla bildiririz. Her sürüm, anahtarı ve sürüm numarasıyla kayıt altındadır.

---
$md$)
on conflict (key, version) do update set title = excluded.title, apps = excluded.apps,
  requires_acceptance = excluded.requires_acceptance, body_md = excluded.body_md, body_tpl = null
where public.legal_documents.status = 'draft';

insert into public.legal_documents (key, version, title, apps, requires_acceptance, body_md)
values ('kosullar-parentapp', 'v6', 'Leikki Ebeveyn Kullanım Koşulları', '{parent}', true, $md$# Leikki Ebeveyn Kullanım Koşulları

## Kısaca

- Leikki Ebeveyn (telefonda "Leikki"), ailelerin rutinleri, ödülleri ve aile içi iletişimi düzenlemesine yardım eden bir takip aracıdır. **Sağlık hizmeti değildir, tanı koymaz, belirli bir sonuç taahhüt etmez. Acil durumlarda 112'yi arayın; uygulama acil durum hizmeti değildir.**
- Eklediğiniz ve paylaştığınız çocukların velisi ya da yasal temsilcisi olduğunuzu beyan edersiniz. Çocuğunuzun hesabından, girdiğiniz kayıtlardan ve onlara dayanarak verdiğiniz kararlardan siz sorumlusunuz.
- **Uzmanlar doğrulanmaz.** Çocuğunuzu yalnız gerçek hayatta tanıdığınız bir uzmanla paylaşın. Paylaşımı istediğiniz an durdurursunuz.
- **Leikki Ebeveyn ücretsizdir.** Satın alma ya da abonelik yoktur. İleride ücretli bir özellik gelirse bunu önceden bildiririz ve ayrıca onayınızı isteriz.
- **İnci (oyun içi puan) ve Güneş Taşı para değildir.** Ödülleri siz belirler ve siz verirsiniz; biz bu ödüllerin tarafı değiliz.
- Hesabınızı istediğiniz an uygulamanın içinden silebilirsiniz. Uygulamayı açamıyorsanız silmeyi e-postayla ya da destek formuyla da isteyebilirsiniz (14.1).
- **Leikki ilişkilerinizin tarafı değildir:** uzmanla aranızdaki ilişki ve girdiğiniz kayıtlar size aittir; Leikki bunlar için sorumluluk üstlenmez (kanunun saklı tuttuğu haklarınız dışında).
- Şu an tanıtım ve kampanya iletisi göndermiyoruz; başlarsak ayrıca izninizi isteriz.
- Koşullar değişirse en az 30 gün önce size bildiririz; esaslı değişiklikte yeniden onayınızı isteriz.

## Tam metin

### 1. Taraflar ve kapsam

1.1. Bu koşullar, Leikki'yi işleten gerçek kişi `[AD SOYAD]` ("İşleten", "biz"; Gizlilik Politikası 1. bölüm) ile Leikki Ebeveyn'i kullanan ebeveyn ("siz") arasındaki sözleşmedir. **Hizmet sağlayıcı.** "Leikki" ya da "Platform": İşleten tarafından işletilen uygulamaların (Leikki Ebeveyn, Leikki Oyun, Leikki Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer. Adresimiz `[ADRES]`, MERSİS/VKN `[MERSİS/VKN]`.

1.2. Kişisel verilerinizin nasıl işlendiği **Leikki Ebeveyn Aydınlatma Metni**'nde ([Leikki Ebeveyn Aydınlatma Metni](/yasal/aydinlatma-ebeveyn)) anlatılır. Aydınlatma metni bu sözleşmenin parçası değildir; bilgi verir.

1.3. Açık rıza gerektiren işlemler (uzmanla paylaşım `uzman-paylasim`, önceki uzman kayıtlarının aktarımı `uzman-gecis`) bu koşulların içinde değildir. Ayrı ekranlarda, ayrı metinlerle sorulur. Reddetmeniz Leikki Ebeveyn'i kullanmanızı engellemez.

1.4. Çocuğunuzun kullandığı Leikki Oyun için ayrıca **Leikki Oyun Kullanım Koşulları** ([Leikki Oyun Kullanım Koşulları](/yasal/kosullar-gameapp)) geçerlidir. Onları da veli olarak siz kabul edersiniz. Leikki Oyun'u çocuğunuz adına, yasal temsilcisi olarak kabul edersiniz; öteki işlemlerin hukuki sebebi Aydınlatma Metni'nde ayrıca yazılıdır.

### 2. Tanımlar

- **Leikki Ebeveyn:** ebeveynler için iPhone, iPad, Android ve web uygulaması (telefonda görünen adı "Leikki").
- **Leikki Oyun:** çocuklar için iPhone, iPad ve Android oyunu.
- **Leikki Uzman:** uzmanların kullandığı uygulama (iPhone, iPad ve web).
- **Uzman:** Leikki Uzman'ı kullanan psikolog, terapist, özel eğitim uzmanı gibi meslek mensubu. Uzman bizim çalışanımız değildir.
- **Aile:** Leikki Ebeveyn'de sizin, varsa diğer ebeveynin ve çocuk profillerinin bulunduğu ortak alan.
- **Rutin ve adım:** çocuğunuza verdiğiniz sorumluluklar. Adım tek bir iştir; rutin birkaç adımdan oluşur. Verdiğiniz her adım, Leikki Oyun'da çocuğunuz için bir macera olur.
- **İnci:** Leikki Oyun'da oyun içi eşyalar için kullanılan oyun içi puan.
- **Güneş Taşı:** çocuğunuza vereceğiniz gerçek hayat ödüllerinin sayacı.

### 3. Hizmetin ne olduğu, ne olmadığı

3.1. Leikki Ebeveyn ile rutin ve adım oluşturur, çocuğunuzun "Yaptım"larını onaylar, ödülleri yönetir, çocuğunuzla mesajlaşır, davranış kaydı tutarsınız. İsterseniz kayıtlarınızı bir uzmanla paylaşır ve uzmanınızın tanımladığı davranışlar için olay bildirirsiniz.

3.2. **Tanı, tedavi ve acil durum.** Leikki sağlık hizmeti sunmaz, tanı koymaz, tedavi önermez; hiçbir gösterge tanı ya da puan değildir. Acil durum ve kriz hizmeti değildir; acil durumda 112 aranır. Leikki sağlık hizmeti, uzaktan sağlık hizmeti ya da tıbbi cihaz değildir; tıbbi bir amaçla tasarlanmamıştır. Kayıtlar ve olay bildirimleri bir uzmana anında ulaşmaz. Leikki uzman istihdam etmez; uzman ile aile arasında aracılık ya da yönlendirme yapmaz. Uzmanların kendi programlarını kurması için şablon sunar. Leikki, ailenin günlük rutin ve davranış kayıtlarını tutması ve görmesi için bir kayıt aracıdır; bir hastalığın, gelişimsel bir bozukluğun ya da engelin tanısı, tahmini, izlenmesi ya da tedavisi için tasarlanmamıştır. Uygulamadaki özetler ve uzmanınızın gönderdiği raporların kayıtlardan üretilen kısmı yalnız kayıtları betimler (ör. kayıt sayısı, önceki döneme göre değişim); tanı koymaz, müdahale ya da tedavi önermez.

3.3. **Kayıtların niteliği.** Uygulamadaki kayıtlar, kullanıcıların kendi girdiği takip kayıtlarıdır. Leikki bu kayıtları saklar ve gösterir; bir sağlık kaydı, hasta dosyası ya da arşiv sistemi tutmaz. Leikki'deki kayıtlar, kullanıcıların uygulamayı kullanma alışkanlığına ilişkin kendi girdiği takip kayıtlarıdır; Leikki sağlık verisi ya da başka özel nitelikli veri istemez ve bu amaçla işlemez. Davranış kaydındaki şiddet derecesi, olay bildirimindeki çocuğun tepkisi ve takip planındaki zorluk bildirimi sizin gözleminizdir.

3.4. **Leikki'nin içeriği.** Hazır rutinler, öneriler ve ipuçları Leikki'nin hazırladığı içeriktir. Genel bilgilendirmedir, mesleki değerlendirmenin yerini tutmaz. Bu içeriğe dayanılarak verilen kararlardan ve bunların sonuçlarından, yasanın izin verdiği en geniş ölçüde, Leikki sorumlu değildir; kast, ağır kusur ve tüketicinin vazgeçilemez hakları saklıdır. Uzmanınızın kendi yazdığı önerilerin içeriği uzmana aittir.

3.5. **Sonuç taahhüdü.** Leikki belirli bir sonuç, gelişme ya da davranış değişikliği taahhüt etmez.

3.6. **Genel ilke.** Leikki, kullanıcıların kendi kayıtlarını tutması ve isterse paylaşması için bir araç sunar. Leikki; ebeveyn, çocuk ve uzman arasındaki ilişkinin, kullanıcıların girdiği kayıtların ve bu kayıtlara dayanarak verilen kararların tarafı değildir ve bunlar için bir sorumluluk ya da yükümlülük üstlenmez. Bu ilke yasanın izin verdiği en geniş ölçüde geçerlidir; kast, ağır kusur, tüketicinin vazgeçilemez hakları ve kişisel verilerin korunmasına ilişkin kanuni yükümlülükler saklıdır. Her kullanıcı kendi girdiği kayıttan sorumludur.

### 4. Hesap ve güvenlik

4.1. Leikki Ebeveyn'i kullanmak için 18 yaşını doldurmuş olmalısınız.

4.2. E-posta adresi ve şifreyle ya da isterseniz Google hesabınızla, iPhone ve iPad'de Apple hesabınızla kayıt olup girebilirsiniz. Hangi yolla girerseniz girin, bu Koşulları kabul edip kaydı tamamlamadan hesap açılmaz. Bilgilerinizin doğru ve güncel olması sizin sorumluluğunuzdadır.

4.3. Hesabınız kişiseldir. Şifrenizi ve girişte kullandığınız Google ya da Apple hesabınızı kimseyle paylaşmayın. Diğer ebeveyn kendi hesabıyla aileye katılır (7. madde).

4.4. Hesabınızın izinsiz kullanıldığını düşünürseniz şifrenizi değiştirin ve `destek@leikki.com.tr` adresine yazın.

4.5. Çocuğun giriş kodu ve ikinci ebeveyn davet kodu 15 dakika geçerlidir ve bir kez kullanılır. Uzmanın aile daveti 3 gün geçerlidir. Kötüye kullanımı önlemek için hatalı kod denemeleri sınırlanır.

4.6. İki adımlı doğrulamayı **Aile › Hesap › İki adımlı doğrulama**'dan açabilirsiniz; isteğe bağlıdır. Açarsanız yeni girişte şifrenizden (ya da Google veya Apple girişinden) sonra telefonunuzdaki doğrulama uygulamasının 6 haneli kodu istenir. Size verilen kurtarma kodlarını telefonunuzdan ayrı, güvenli bir yerde saklayın. Doğrulama uygulamanıza ve kurtarma kodlarınıza erişemezseniz doğrulamayı ancak hesabınıza kayıtlı e-posta adresinden yazdığınızda ve ek kimlik doğrulamasından sonra kapatırız; bu birkaç gün sürebilir.

### 5. Veli beyanı ve çocuk hesabından sorumluluk

5.1. **Veli beyanı.** Leikki Ebeveyn'e eklediğiniz ve paylaştığınız çocukların velisi ya da yasal temsilcisi olduğunuzu, paylaşım kararını verme yetkisine sahip olduğunuzu beyan edersiniz.

5.2. **Çocuğun hesabı.** 18 yaşından küçük çocuğun bu hizmetle ilgili hak ve yükümlülüklerini velisi ya da yasal temsilcisi olan ebeveyn kullanır ve üstlenir. Çocuğun hesabını veli açar ve yönetir; çocuğun kullanımından, çocuk adına verilen onaylardan ve girilen kayıtlardan ebeveyn sorumludur. Çocuğunuzun Leikki Oyun profilini siz açar, siz yönetirsiniz. Çocuğun e-postası ya da şifresi yoktur; oyun sizin ürettiğiniz kod ya da QR ile bağlanır. Kodu yalnız çocuğunuzun cihazında kullanın. Çocuğunuzun oyunu ve Leikki Ebeveyn'deki kayıtları nasıl kullandığını gözetmek size aittir.

5.3. **Bağlantıyı kaldırma.** Bir cihazın çocuğunuzun hesabına erişimini Leikki Ebeveyn'den "Cihaz bağlantısını kaldır" ile istediğiniz an kapatırsınız.

5.4. **Bilgilerin doğruluğu.** Bir uzmanın önerdiği çocuk bilgisini (ad, yaş grubu) kontrol etmek, gerekirse düzeltmek ve onaylamak sizin sorumluluğunuzdadır. Onayladığınız bilgi sizin beyanınız sayılır.

5.5. **Diğer veli.** Ailede birden fazla ebeveyn varsa, paylaşımı yapan ebeveyn diğer velinin bilgisi dahilinde hareket ettiğini kabul eder.

5.6. **Başkalarının verisi.** Adım açıklamalarına, notlara, mesajlara, davranış kayıtlarına ve olay bildirimlerine çocuğunuz dışındaki kişilerin (öğretmen, akraba, başka çocuk) kişisel bilgilerini gereğinden fazla yazmayın. Ses kaydı alırken başkalarının sesini onların bilgisi olmadan kaydetmeyin.

### 6. Uzmanla paylaşım

6.1. **Paylaşım sizin kararınızdır.** Çocuğunuzun kayıtları bir uzmanla yalnız siz davet kodunu ya da bağlantısını onaylayıp çocuğu seçtiğinizde ve açık rıza verdiğinizde (`uzman-paylasim`) paylaşılır. Paylaşılanlar, uygulamada sizin bıraktığınız kayıtlardır; neyin paylaşıldığı ve kimin gördüğü Aydınlatma Metni 5.3'te yazılıdır.

6.2. **Uzmanı tanıma yükümlülüğü.** Platform uzmanların kimliğini ve mesleki belgelerini doğrulamaz. Çocuğunuzun verisini paylaşmadan önce uzmanı gerçek hayatta tanıdığınızı ve davetin ondan geldiğini kendiniz teyit edersiniz. Paylaşım kararı ve uzman seçimi tamamen sizindir. Emin değilseniz paylaşmayın; uzmanınızı bildiğiniz bir yoldan arayıp sorun.

6.3. **Açık rıza ekranı.** Bir uzmana bağlanırken uygulama ayrı bir açık rıza ekranı gösterir (`uzman-paylasim`); ekranda neyin, kiminle paylaşılacağı yazar. Bu koşulları kabul ederek bu ekranın varlığını ve kapsamını bildiğinizi kabul edersiniz. Açık rıza bu koşulların parçası değildir ve hizmetin şartı yapılmaz: uzmana bağlandığınız anda ayrıca alınır ve istediğiniz an geri alınır (6.5). Rıza vermezseniz uzman çocuğunuzun hiçbir kaydını göremez.

6.4. **Uzmanın davetindeki çocuk bilgisi.** Uzman sizi davet ederken çocuğunuzun adını ve yaş grubunu girmiş olabilir. Bu bilgi siz kontrol edip onaylayana kadar yalnız davet kaydında tutulur; onaylamazsanız ya da davet süresi dolarsa silinir. Davet size ait değilse "Bu davet bana ait değil" deyin.

6.5. **Kapsam ve geri alma.** Hangi çocuğu hangi uzmanla paylaştığınızı, önceki uzman kayıtlarının aktarımını (`uzman-gecis`) ve bunların ne zaman biteceğini siz yönetirsiniz. Uzmanım bölümünden istediğiniz an durdurursunuz; uzmanın erişimi hemen biter.

6.6. **Uzmanın önerileri.** Uzman size rutin ve adım önerebilir, hedef davranış tanımlayabilir, randevu açabilir ve takip planı gönderebilir. Bunları kabul etmek, değiştirmek, uygulamak ya da reddetmek size kalmıştır.

6.7. **Uzman ile aile arasındaki ilişki.** Uzman ile aile arasındaki mesleki ilişki (hizmet, ücret, randevu, iletişim ve öneriler) yalnız onların arasındadır; Leikki bu ilişkinin tarafı, aracısı ya da güvencesi değildir. Her kullanıcı kendi girdiği kayıttan sorumludur. Uzmanın açtığı randevular uygulamada görünebilir; randevunun yapılması, ücreti ve içeriği sizinle uzman arasındadır. Uzmanın mesleki tutum ve kararlarından, yasanın izin verdiği en geniş ölçüde, sorumlu değiliz; kast, ağır kusur ve tüketicinin vazgeçilemez hakları saklıdır.

6.8. **Kötüye kullanım bildirimi.** Tanımadığınız birinden davet alırsanız ya da bir uzmandan şüphelenirseniz paylaşmayın ve `destek@leikki.com.tr` adresine bildirin. Hesabı inceler, gerekirse kapatırız.

6.9. **Onay kaydı.** Onayınız, onayladığınız metnin sürümü ve zamanıyla kaydedilir.

### 7. İkinci ebeveyn

7.1. Aileye ikinci bir ebeveyni, Leikki Ebeveyn'de ürettiğiniz 15 dakikalık tek kullanımlık davet koduyla davet edebilirsiniz. Davet ettiğiniz kişi kendi hesabını kullanır.

7.2. Aileye katılan ebeveyn aile verisini (çocuk profilleri, rutinler, ödüller, mesajlar, davranış kayıtları ve olaylar, uzman paylaşımları) sizinle birlikte görür ve yönetir. Yalnız güvendiğiniz ve çocuğunuz üzerinde velayet ya da bakım sorumluluğu olan kişiyi davet edin.

7.3. Katılan ebeveynin önceki ailesinde başka ebeveyn yoksa, o eski aile **ve bütün verisi silinir.** Uygulama bunu katılmadan önce uyarır.

7.4. Ebeveynlerden biri hesabını silerse aile ve veriler diğer ebeveynin hesabında kalır.

7.5. **Aileden ayrılma.** Ailede başka bir ebeveyn varsa aileden yalnız kendinizi ayırabilirsiniz: **Aile › Hesap › Hesabı yönet › Aileden ayrıl**. Ayrıldığınız anda çocukların profillerine, rutinlere, kayıtlara, mesajlara, bildirimlere ve uzman paylaşımına erişiminiz biter. Kayıtlar silinmez, ailede kalan ebeveynde sürer; aile içinde yazdıklarınız da ailenin kaydı olarak ailede kalır. Hesabınız, e-postanız ve şifreniz açık kalır; yeni bir aile kurabilir ya da davet koduyla bir aileye katılabilirsiniz. Kalan ebeveynin göndereceği yeni davet koduyla aileye geri katılabilirsiniz. Aileden ayrılmak, kişisel verilerinize ilişkin KVKK başvuru haklarınızı ortadan kaldırmaz (Aydınlatma Metni 9 ve 10. bölüm).

7.6. **Uzman paylaşımı ve çocuğun cihazı.** Ayrıldıktan sonra uzman paylaşımı sürer ve kalan ebeveynin yönetimindedir; paylaşımı durdurmak istiyorsanız bunu ayrılmadan önce yapın. Çocuğun Leikki Oyun cihazı aileye bağlı kalır. Kendi telefonunuzda çocuğun girişi varsa kalan ebeveyn o cihazın bağlantısını kaldırabilir (5.3).

7.7. **Tek ebeveyn.** Ailedeki tek ebeveyn sizseniz aileden ayrılamazsınız; çocukların kayıtları ebeveynsiz kalmaz. Leikki Ebeveyn'i bırakmak isterseniz hesabınızı silebilirsiniz (14.1).

### 8. Ücret

8.1. **Leikki Ebeveyn ücretsizdir.** Leikki Ebeveyn'in bütün özellikleri ücretsizdir; uygulamada satın alma ya da abonelik yoktur. İleride ücretli bir özellik ya da abonelik sunarsak bunu önceden bildiririz ve o özellik için ayrıca onayınızı isteriz; onayınız olmadan sizden ücret alınmaz.

8.2–8.6. Bu maddeler 7 Aralık 2026'da kaldırılmıştır (deneme, ücretsiz plan sınırları, klinik üzerinden tam özellik, satın alma ve otomatik yenileme).

8.7. **Önceden satın alınmış abonelik.** Daha önce App Store'dan bir Leikki aboneliği satın aldıysanız satıcı Apple'dır ve abonelik siz kapatana kadar Apple'ın kurallarına göre kendiliğinden yenilenebilir. Yenilemeyi iPhone'da **Ayarlar › [adınız] › Abonelikler › Leikki › Aboneliği İptal Et** yoluyla kapatabilirsiniz. **Uygulamayı ya da hesabınızı silmek aboneliği iptal etmez.** İade talepleri Apple'ın iade politikasına göre Apple'a yapılır (reportaproblem.apple.com); başvurunuzda `destek@leikki.com.tr` üzerinden yardımcı oluruz. Kanundan doğan haklarınız saklıdır.

8.8–8.11. Bu maddeler 7 Aralık 2026'da kaldırılmıştır (cayma ve iade, satın alımları geri yükleme, aile davet et, indirim teklifleri). Aile davet et programı kapanmıştır; yeni aile davet kodu üretilemez ve kullanılamaz.

### 9. İnci, Güneş Taşı ve ödüller

9.1. **İnci para değildir.** İnci yalnız sizin onayladığınız adımlarla (ve çocuk başına bir kez verilen hoş geldin hediyesiyle) kazanılır ve yalnız Leikki Oyun'daki oyun içi eşyalara harcanır. Satın alınamaz, paraya çevrilemez, başkasına devredilemez. Bir onayı geri alırsanız o adımın İnci'si düşer. Hesap silinince İnci'ler kaybolur.

9.2. **Güneş Taşı para değildir.** Güneş Taşı, onayladığınız adımlarla kazanılır ve çocuğunuza vereceğiniz ödüllerin sayacıdır. Para ya da ödeme aracı değildir; satın alınamaz, paraya çevrilemez. Kendi adımlarınızla kazandığınız Güneş Taşlarını yalnız çocuğunuza oyunda hediye göndermek için kullanırsınız.

9.3. **Ödüller sizinle çocuğunuz arasındadır.** Ödülleri, taş karşılıklarını ve değiş tokuş oranlarını (ör. "1 taş = 10 dakika ekran süresi" ya da harçlık) siz belirler ve siz verirsiniz. Platform bu ödüllerin tarafı değildir: para tutmaz, ödeme almaz ya da yapmaz, ödülü sağlamaz ve ödülün verilip verilmemesinden sorumlu değildir.

9.4. **Taş düşürme** sizin kararınızdır; çocuğunuza bildirim gider. Önceden birlikte konuştuğunuz kurallar için ve seyrek kullanmanızı öneririz.

9.5. Teknik bir hata yüzünden yanlış yazılan İnci'yi ya da taşı düzeltebiliriz; düzeltmeyi size bildiririz.

### 10. Kabul edilemez kullanım

Leikki Ebeveyn'i şu amaçlarla kullanamazsınız:
- velisi ya da yasal temsilcisi olmadığınız bir çocuğu eklemek ya da paylaşmak;
- başkasının hesabına, ailesine ya da çocuk profiline erişmeye çalışmak; giriş ya da davet kodlarını yabancılarla paylaşmak;
- çocuğa zarar verebilecek, şiddet, taciz, nefret ya da cinsellik içeren, hukuka aykırı içerik göndermek;
- İnci ya da Güneş Taşı kurallarını aşmaya çalışmak (ör. İnci ya da taş kazanmak için sahte hesap ya da çocuk profili açmak);
- uygulamayı tersine mühendislikle çözmek, güvenliğini sınamak ya da otomatik araçlarla erişmek (izinli güvenlik bildirimleri için bize yazın);
- Leikki Ebeveyn'i ticari bir hizmet sunmak için kullanmak (uzmanlar Leikki Uzman'ı kullanır).

Bu kurallara aykırılıkta 14.2. madde uygulanır.

### 11. İçerik ve mesajlar

11.1. **Mesajlaşma aile içidir.** Mesajları yalnız siz, ailedeki diğer ebeveyn ve mesajın gittiği çocuk görür. Uzmanlar ve yabancılar göremez; kardeşler birbirinin sohbetini görmez.

11.2. **İçerik sorumluluğu.** Girilen kaydın doğruluğu ve içeriği girene aittir. Serbest metin alanlarına tanı, ilaç ya da başkasına ait sağlık bilgisi yazılmaması istenir; yazılan bilginin sorumluluğu yazandadır. Gönderdiğiniz yazı, fotoğraf, ses kaydı, adım açıklaması, not, davranış kaydı ve olay bildirimi çocuğunuza uygun olmalı ve başkalarının haklarını ihlal etmemelidir.

11.3. **İçeriğin sahibi sizsiniz.** İçeriğiniz üzerindeki haklarınız sizde kalır. Hizmeti sunmak için gereken ölçüde içeriğinizi saklamamıza, yedeklememize, uygulamada göstermek için küçük önizleme ve sıkıştırılmış kopya oluşturmamıza ve ailenize ve izin verdiğiniz uzmana göstermemize izin verirsiniz. Bu izin hesabınız silinince biter.

11.4. Mesaj içerikleri, fotoğraflar ve ses kayıtları ekip ekranlarımızda gösterilmez. Hukuka aykırı bir içerik bize bildirilirse ya da usulüne uygun kanuni bir talep olursa, yalnız o içerikle sınırlı inceleme yapabilir, içeriği kaldırabilir ya da hesabı askıya alabiliriz. Hukuka aykırı olduğunu düşündüğünüz bir içeriği, bulunduğu yeri ve gerekçenizi yazarak `destek@leikki.com.tr` adresine bildirebilirsiniz; bildirimi inceler, gerekirse içeriği kaldırır ya da hesabı askıya alırız.

11.5. Kötüye kullanımı önlemek için mesaj sayısına ve uzunluğuna sınır uygulanır.

### 12. Fikri mülkiyet

Leikki Ebeveyn, Leikki Oyun ve Leikki Uzman'ın yazılımı, tasarımı, karakterleri, görselleri, sesleri, metinleri ve içerik kütüphanesi bize (İşleten'e) ya da lisans verenlerimize aittir. Size, bu koşullar süresince, uygulamayı kişisel ve ailevi amaçla kullanmanız için kişisel, devredilemez, münhasır olmayan bir kullanım hakkı veririz. Uygulamayı kopyalayamaz, değiştiremez, satamaz ya da kiralayamazsınız. Sizin içeriğiniz size aittir (11.3).

### 13. Hizmet değişikliği ve kesinti

13.1. Leikki Ebeveyn'i geliştirmeye devam ederiz; özellikler eklenebilir, değişebilir ya da kaldırılabilir. Bir özelliği yalnız şu haklı sebeplerle değiştirir ya da kaldırırız: mevzuat ya da yetkili makam kararı, güvenlik ve veri koruma gereği, uygulama mağazası ya da hizmet sağlayıcı kuralının değişmesi, teknik zorunluluk ya da hizmetin iyileştirilmesi. Esaslı bir özelliği kaldırırsak bunu en az 30 gün önce bildiririz; değişikliği kabul etmezseniz hesabınızı dilediğiniz an silebilirsiniz.

13.2. **Hizmetin sunumu.** Hizmet olduğu gibi sunulur; kesintisiz ya da hatasız olacağı taahhüt edilmez. Bakım çalışmalarını mümkün olduğunca önceden duyururuz. İnternet, cihaz, Apple ya da hizmet sağlayıcı kaynaklı kesintiler olabilir.

13.3. Hatırlatmalar ve bildirimler gecikebilir ya da ulaşmayabilir. Önemli işleri yalnız uygulamanın hatırlatmasına bağlamayın.

13.4. Hizmeti tamamen sonlandırırsak bunu en az 30 gün önce bildiririz. Bu sürede verilerinizle ilgili taleplerinizi karşılarız.

### 14. Hesabın kapatılması ve silinmesi

14.1. **Sizin silmeniz.** Hesabınızı istediğiniz an Leikki Ebeveyn içinden (Aile › Hesap › Hesabımı sil) silebilirsiniz. Silme geri alınamaz:
- Ailede başka ebeveyn yoksa aile ve ona bağlı her şey (çocuk profilleri, rutinler, mesajlar, İnci ve Güneş Taşı hareketleri, oyun yedekleri, uzman paylaşımları ve uzmanın bu çocuklar için tuttuğu kayıtlar) silinir. Çocuğunuzun oyunu bağlantının kapandığını görür.
- Ailede başka ebeveyn varsa aile ve veriler onun hesabında kalır; yalnız sizin hesabınız silinir.
- Önceden satın alınmış bir App Store aboneliğiniz varsa kendiliğinden iptal olmaz; Apple'dan ayrıca kapatın (8.7).
- Kanunen saklamamız gereken kayıtlar Aydınlatma Metni 7. maddedeki sürelerle tutulur.
- **Uygulamayı açmadan:** Uygulamaya giremiyorsanız ya da uygulamayı sildiyseniz hesabınızın ve verinizin silinmesini uygulamayı açmadan da isteyebilirsiniz: kayıtlı e-posta adresinizden `destek@leikki.com.tr` adresine yazın (konu: "KVKK başvurusu: hesap silme") ya da `https://leikki.com.tr/destek` sayfasındaki destek formunda "Kişisel veriler (KVKK)" konusunu seçin. Talebinizi, hesabınıza kayıtlı adrese gönderdiğimiz doğrulama iletisini onayladığınızda işleme alırız; hesabınızı ve verinizi en geç 30 gün içinde siler, sonucu aynı adrese bildiririz. Uygulamayı cihazdan kaldırmak hesabınızı silmez.
- Tek bir çocuk profilinin ya da oyun yedeğinin silinmesi için uygulamada ayrı bir ekran yoktur; bunu KVKK başvurusuyla (Aile › Hesap › Yasal ve gizlilik › KVKK başvurusu) ya da aynı e-posta ve form yoluyla isteyebilirsiniz.

14.2. **Bizim kapatmamız.** Bu koşulları ağır biçimde ihlal ederseniz (ör. veli olmadığınız bir çocuğu eklemek, çocuğa zarar verecek içerik göndermek, sistemi kötüye kullanmak) önce uyarır ya da hesabı geçici olarak askıya alırız; çocuk güvenliğini tehlikeye atan durumlarda hesabı derhal kapatabiliriz. Nedenini size bildiririz. İtiraz için `destek@leikki.com.tr` adresine yazabilirsiniz. Haksız bir kapatmaya karşı kanuni haklarınız saklıdır.

### 15. Sorumluluk

15.1. **Platformun rolü.** Leikki Ebeveyn, ailenin kendi kayıtlarını tutmasını ve isterse bunları uzmanıyla paylaşmasını sağlayan bir teknoloji hizmetidir; uzmanları istihdam etmez, aracılık ya da yönlendirme yapmaz (3.2). Genel ilke 3.6'dadır.

15.2. **Uzman ve paylaşım kararı.** Uzmanın kimliği, yeterliliği ve davranışından, sizin paylaşım kararınızdan doğan sonuçlardan, kanunun izin verdiği ölçüde sorumlu değiliz.

15.3. **Kararlar.** Kayıtlara dayanarak verilen her karar kullanıcının kendi kararıdır. Leikki kayıtları değerlendirmez, yorumlamaz, kimseyi yönlendirmez. Rutinler, ödüller, taş düşürme, mesajlar ve çocuğunuzun cihaz kullanımıyla ilgili kararlar da sizindir.

15.4. **Bizim sorumluluğumuz.** Hizmeti makul özenle sunarız. Kontrolümüz dışındaki olaylardan (Apple'ın hizmetleri, internet ve cihaz arızaları, doğal afet gibi mücbir sebepler) doğan zararlardan, kanunun izin verdiği ölçüde sorumlu değiliz. **Sorumluluğun sınırı.** Sorumluluğumuz kanuna göre belirlenir. Bu Koşullar, kanunun tüketici olarak size tanıdığı hakları sınırlamaz; kast ve ağır kusurdan doğan sorumluluğumuz hiçbir durumda sınırlanmaz.

15.5. **Saklı kalan hükümler.** Bu maddedeki hiçbir hüküm, 15.4 dahil:
- kast ya da ağır kusurumuzdan doğan sorumluluğumuzu kaldırmaz (TBK md. 115);
- tüketici olarak kanundan doğan haklarınızı sınırlamaz (6502 sayılı Kanun);
- kişisel verilerin güvenliğini sağlama yükümlülüğümüzü size ya da uzmana devretmez (KVKK md. 12).

15.6. **Sizin sorumluluğunuz.** Gerçeğe aykırı beyanınızdan (ör. veli olmadığınız hâlde çocuk eklemek) ya da başkalarının verisini hukuka aykırı girmenizden doğan, kusurunuza dayanan zararlardan siz sorumlusunuz.

### 16. Verilerin işlenmesi ve aktarımı

Hizmeti sunmak için aşağıdaki işlemleri yaparız. Bunlar bu sözleşmenin uygulanmasının parçasıdır; ayrıntıları ve her birinin hukuki sebebi Aydınlatma Metni'ndedir. **Bu madde açık rıza değildir.** Açık rıza gereken işlemler ayrı ekranlarda sorulur ve reddetmeniz hizmeti engellemez.

16.1. **Hizmet sağlayıcılar.** Verileriniz, hizmet için gereken ölçüde, bizim adımıza ve talimatımızla çalışan sağlayıcılarda işlenir: veritabanı ve barındırma (Supabase), e-posta gönderimi (Resend), bildirim (Apple; Android sürümünde Google), abonelik doğrulama (Apple, RevenueCat), web sürümü ve yönetim paneli barındırma (Cloudflare). Sağlayıcılar veriyi kendi amaçlarıyla kullanmaz. Bu sağlayıcılar verinizi bu koşullarda ve Gizlilik Politikası'nda anlattığımız korumayla aynı ya da ona eşdeğer bir düzeyde korumakla yükümlüdür; bunu her biriyle yaptığımız sözleşme (veri işleme ve gizlilik şartları) güvence altına alır.

16.2. **Yurt dışı.** Bu sağlayıcıların sunucuları yurt dışında olabilir. Aktarımda her sağlayıcının veri işleme sözleşmesindeki güvencelere dayanırız; sözleşmelerin bağlantıları Hizmet Sağlayıcılar listesindedir. Aktarılan ülke için Kurul'un yeterlilik kararı ya da sağlayıcıyla imzalanmış Kurul standart sözleşmesi bulunduğunda ona dayanır, standart sözleşmeyi imzadan sonra 5 iş günü içinde Kurul'a bildiririz.

16.3. **Yetkili ekip erişimi.** Ekibimizin yetkili üyeleri yalnız destek, destek önerileri, güvenlik ve kötüye kullanım incelemesi, abonelik sorunları ve kanuni yükümlülükler için; iki adımlı girişle, gerekçe yazarak ve her erişim değiştirilemez kayda geçerek hesap bilgilerinize ve kullanım kayıtlarınıza erişebilir. Destek talebinizde ailenizin son 90 günlük rutin, ödül ve davranış kayıtlarına talep numarası ve gerekçeyle, yalnız ailenize kayıtlı bir ebeveynin kayıtlı e-posta adresinden yazdığı talep üzerine bakılabilir; her açılış silinemez kayda geçer. Rutin zorlaştığında size uygulama içinde öneri sunabilmek için ekibimiz çocuğun rutin gidişine (tamamlama oranı, "Yapamam" yanıtları, onay bekleyen adımlar; son 12 hafta) adı gösterilmeden, yalnız yaş grubuyla bakabilir; bunu **Aile › Hesap**'tan kapatabilirsiniz (Ebeveyn Aydınlatma Metni 15-b). Mesaj içerikleri, fotoğraflar ve ses kayıtları ekip ekranlarında gösterilmez; uzman kayıtları yalnız uzmanın izniyle açılır ve sizin isteğinizle değiştirilmez.

16.3-a. **Destek yoluyla düzeltme.** Bir kaydınızın düzeltilmesini destek ekibinden isteyebilirsiniz. İstek yazılı olmalı ve hesabınıza kayıtlı e-posta adresinden gelmelidir; kimliğinizi doğrulamak için aynı adrese "Bu talebi siz mi gönderdiniz?" diye sorarız ve onay yanıtınızı bekleriz. Yalnız Gizlilik Politikası 9. bölümde sayılan alanlar düzeltilir; silme, onay, İnci ya da Güneş Taşı değişikliği bu yolla yapılmaz. Düzeltme kayda geçer ve "destek tarafından düzeltildi" diye işaretlenir. Kendiniz uygulamada düzeltebildiğiniz bilgileri önce oradan düzeltmenizi öneririz.

16.4. **Tanışma yanıtları.** İlk kurulumda verdiğiniz yanıtlar uygulamayı ailenize göre düzenlemek, destek vermek ve **kimliksiz toplamlar** hâlinde ürünü geliştirmek için kullanılır. Tanı ya da ilaç sorulmaz. Yanıtlarınızı kişi bazında ekip ekranında yalnız en yetkili rol (sahip) gerekçe yazarak açabilir; öteki ekip üyeleri yalnız kimliksiz toplamları görür. Yanıtlar uzmanla paylaşılmaz. Yanıtlarınızı değiştirmek ya da silmek için uygulamada ayrı bir ekran yoktur; düzeltilmesini ya da silinmesini KVKK başvurusuyla isteyebilirsiniz (14.1).

16.5. **Uzmanla paylaşım ve önceki uzman kayıtları.** Bunlar ayrı onay ekranlarıyla (`uzman-paylasim`, `uzman-gecis`) verilir; bu madde onların yerine geçmez.

16.6. **Kullanım verisi.** Uygulamayı açtığınız günler, sürüm, platform ve kullandığınız ekran ve özelliklerin adları; hizmetin işleyişini ölçmek, hataları bulmak, ürünü geliştirmek ve aileleri kullanım biçimine göre gruplayıp destek önceliği belirlemek için işlenir (aile grupları; fiyat, erişim ya da tanıtım farkı için kullanılmaz). Bir ekran hata verirse hatanın türü, ekran adı, uygulama sürümü ve platform, sizinle ilişkilendirilmeden kaydedilir. Bu kayıtlarda serbest metin, mesaj ya da kayıt içeriği yoktur; üçüncü taraf reklam, izleme ya da hata izleme aracı kullanılmaz.

16.7. **Kanuni zorunluluk.** Mahkeme, savcılık ya da yetkili kamu kurumunun usulüne uygun talebi olursa veriler, talep kapsamıyla sınırlı olarak aktarılabilir. Kanun yasaklamıyorsa sizi bilgilendiririz.

16.8. **İşletme devri.** Birleşme, devir ya da varlık satışı olursa veriler aynı amaçlarla ve aynı koruma düzeyiyle devralan tarafa aktarılabilir. Sizi önceden bilgilendiririz; hesabınızı silme hakkınız saklıdır.

16.9. **Hesap silindikten sonra.** Kişisel verileriniz silinir. Yalnız kanunen saklanması gereken kayıtlar (ör. ödeme kayıtları) ve değiştirilemez denetim kaydı, sizi doğrudan tanıtan bilgi (e-posta) çıkarılarak saklama süresince tutulur.

16.10. **Bildirimler ve tanıtım iletileri.** Şu an tanıtım ve kampanya iletisi göndermiyoruz; başlarsak bunu yalnız ayrı izninizle yaparız, izin kapalı başlar ve istediğiniz an kapatılır. İzin verirseniz iletiler kanunun öngördüğü kayıt sistemi (İYS) üzerinden ve her birinde ücretsiz ret yoluyla gönderilir. Hizmetle ilgili bildirimler ve e-postalar (hesap, abonelik, güvenlik, uzman paylaşımı) bu izne bağlı değildir; hangi bildirimlerin geleceğini Aile › Hesap › Bildirim ayarları'ndan seçersiniz. Telefonla (SMS) doğrulama bugün yoktur; açılırsa telefon numaranızın nasıl işleneceği önceden ayrıca bildirilir.

### 17. Onay kaydı, koşulların değişmesi ve yeniden onay

17.1. Bu koşulları kayıt ekranında, önceden işaretlenmemiş kutuyu işaretleyerek kabul edersiniz. Hangi metni (Kullanım Koşulları, açık rızalar) hangi sürümle ve ne zaman onayladığınız kaydedilir. Aydınlatma Metni için onay istenmez; yalnız hangi sürümün size ne zaman gösterildiği kaydedilir.

17.2. Koşulları değiştirmemiz gerekirse:
- **Esaslı değişiklikleri** (haklarınızı, ücretleri ya da verilerinizin kullanımını etkileyenler) yürürlüğe girmeden en az 30 gün önce uygulamada ve e-postayla bildiririz; haklarınızı ya da yükümlülüklerinizi değiştiren değişikliklerde uygulamayı kullanmaya devam etmeden önce yeni metni onaylamanız istenir. Onaylamazsanız hesabınızı silebilirsiniz.
- **Küçük değişiklikleri** (yazım düzeltmesi, iletişim bilgisi, lehinize değişiklik) bildirimle yaparız.
- Aleyhinize bir değişikliği onayınız olmadan uygulamayız.

17.3. Her metnin sürüm adı vardır ([Leikki Ebeveyn Kullanım Koşulları](/yasal/kosullar-parentapp) v1, v2 …). Önceki sürümler `leikki.com.tr` adresinde arşivlenir.

### 18. Uyuşmazlık

18.1. Bu sözleşmeye Türk hukuku uygulanır. Bir sorununuz olursa önce `destek@leikki.com.tr` adresine yazmanızı rica ederiz; bu zorunlu değildir.

18.2. Ticaret Bakanlığının her yıl ilan ettiği parasal sınırın altında kalan uyuşmazlıklarda **Tüketici Hakem Heyetine** başvurmanız zorunludur. Sınırı aşan uyuşmazlıklarda dava açmadan önce arabulucuya başvurmanız kanunen gerekir; anlaşma olmazsa **Tüketici Mahkemesinde** dava açabilirsiniz.

18.3. Başvuruyu kendi yerleşim yerinizdeki ya da işlemin yapıldığı yerdeki Tüketici Hakem Heyetine ya da Tüketici Mahkemesine yapabilirsiniz.

18.4. App Store üzerinden yapılan ödeme ve iade konularında Apple'ın kendi koşulları ve başvuru yolları da geçerlidir.

### 19. İletişim

İşleten (kimlik ve adres: 1.1). İletişim (kişisel veri başvuruları dahil): `destek@leikki.com.tr`; KVKK başvurusunda konu satırına "KVKK başvurusu" yazmanızı rica ederiz.

### 20. Son hükümler

20.1. Bu koşulların dili Türkçedir.

20.2. Bir hüküm geçersiz sayılırsa diğer hükümler geçerliliğini korur.

20.3. Yürürlük tarihi: `[TARİH]`.
$md$)
on conflict (key, version) do update set title = excluded.title, apps = excluded.apps,
  requires_acceptance = excluded.requires_acceptance, body_md = excluded.body_md, body_tpl = null
where public.legal_documents.status = 'draft';

insert into public.legal_documents (key, version, title, apps, requires_acceptance, body_md)
values ('kosullar-gameapp', 'v4', 'Leikki Oyun Kullanım Koşulları', '{child}', true, $md$# Leikki Oyun Kullanım Koşulları

## Kısaca

- Bu koşulları **çocuğunuz değil, veli olarak siz** kabul edersiniz.
- Leikki Oyun ücretsizdir. **Reklam yok, uygulama içi satın alma yok, üçüncü taraf izleme yok.** Çocuğunuzun verisi reklam, analiz ya da pazarlama için hiçbir üçüncü tarafa verilmez; bildirim göndermek için yalnız Apple'ın bildirim hizmeti kullanılır (Android sürümünde çocuğa anlık bildirim gönderilmez).
- Leikki sağlık hizmeti sunmaz, tanı koymaz; oyundaki göstergeler çocuğunuz hakkında bir değerlendirme değildir. Acil durumda 112'yi arayın.
- Çocuğunuz oyuna sizin Leikki Ebeveyn'de gösterdiğiniz 15 dakikalık tek kullanımlık kod ya da QR ile bağlanır.
- **İnci (oyun içi puan) para değildir:** yalnız sizin onayladığınız maceralarla kazanılır, yalnız oyun içi eşyalara harcanır.
- Ayarlar, kamera izni ve dış bağlantılar **ebeveyn kapısının** arkasındadır. Soruyu çocuğunuza çözdürmeyin.
- Çocuğunuz **yalnız kendi ailesiyle** mesajlaşır.
- Bağlantıyı Leikki Ebeveyn'den istediğiniz an kaldırabilir, hesabınızı silerek çocuğun verisini de silebilirsiniz. Yalnız çocuğunuzun verisinin silinmesini ya da uygulamayı açmadan silmeyi e-postayla veya destek formuyla isteyebilirsiniz (8.4).

## Tam metin

### 1. Kapsam ve kabul

1.1. Bu koşullar, Leikki'yi işleten gerçek kişi `[AD SOYAD]` ("İşleten", "biz"; Gizlilik Politikası 1. bölüm) ile çocuğunu Leikki Oyun'a bağlayan veli ("siz") arasındadır. "Leikki" ya da "Platform": İşleten tarafından işletilen uygulamaların (Leikki Ebeveyn, Leikki Oyun, Leikki Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer.

1.2. Bu koşulları **çocuğunuz kabul etmez.** Çocuğunuzu oyuna ilk kez bağlamadan önce Leikki Ebeveyn'de siz, veli ya da yasal temsilci olarak kabul edersiniz. Onayınız metnin sürümü ve zamanıyla kaydedilir.

1.3. Burada yazmayan her konuda **Leikki Ebeveyn Kullanım Koşulları** ([Leikki Ebeveyn Kullanım Koşulları](/yasal/kosullar-parentapp)) geçerlidir: sorumluluk, hizmet değişikliği, koşulların değişmesi ve yeniden onay, uyuşmazlık ve iletişim maddeleri dahil. Çocuğunuzun verisinin nasıl işlendiği **Leikki Oyun Aydınlatma Metni**'ndedir ([Leikki Oyun Aydınlatma Metni (Veli ve Çocuk)](/yasal/aydinlatma-cocuk)).

### 2. Oyun

2.1. Leikki Oyun, çocuğunuzun bir evcil hayvana baktığı, adayı geliştirdiği ve ailesinin verdiği maceraları takip ettiği bir oyundur. Leikki Ebeveyn'de verdiğiniz her adım, oyunda çocuğunuz için bir macera olur. Ücretsizdir.

2.2. Oyunda **reklam yoktur, uygulama içi satın alma yoktur,** üçüncü taraf analiz ya da izleme aracı yoktur. Çocuğunuzun verisi reklam, analiz ya da pazarlama için hiçbir üçüncü tarafa verilmez. Bildirim göndermek için yalnız Apple'ın bildirim hizmeti kullanılır (Android sürümünde çocuğa anlık bildirim gönderilmez); bildirimde çocuğun adı ya da notu yazmaz. Oyunda ödeme ekranı ya da satın alma bağlantısı yoktur.

2.3. Oyundaki seviye, deneyim puanı (XP), yıldızlar ve evcil hayvanın göstergeleri **yalnız oyun içindir;** çocuğunuz hakkında bir değerlendirme değildir. Evcil hayvan hastalanmaz ve ölmez.

2.4. **Tanı, tedavi ve acil durum.** Leikki sağlık hizmeti sunmaz, tanı koymaz, tedavi önermez; hiçbir gösterge tanı ya da puan değildir. Acil durum ve kriz hizmeti değildir; acil durumda 112 aranır. Leikki sağlık hizmeti, uzaktan sağlık hizmeti ya da tıbbi cihaz değildir; tıbbi bir amaçla tasarlanmamıştır.

### 3. Oyuna bağlanma ve kullanım

3.1. Çocuğunuzun e-postası ya da şifresi yoktur. Oyun, Leikki Ebeveyn'de ürettiğiniz 15 dakikalık tek kullanımlık kod ya da QR ile çocuğunuzun profiline bağlanır.

3.2. Kodu yalnız çocuğunuzun cihazında kullanın; başkasıyla paylaşmayın. Kodu kullanan cihaz çocuğunuzun maceralarını ve sizinle mesajlarını görebilir.

3.3. Cihaz değişirse yeni bir kodla bağlanırsınız; oyun sunucudaki yedekten kaldığı yerden devam eder.

3.4. **Çocuk.** 18 yaşından küçük çocuğun bu hizmetle ilgili hak ve yükümlülüklerini velisi ya da yasal temsilcisi olan ebeveyn kullanır ve üstlenir. Çocuğun hesabını veli açar ve yönetir; çocuğun kullanımından, çocuk adına verilen onaylardan ve girilen kayıtlardan ebeveyn sorumludur. Çocuğunuzun oyunu ne zaman ve ne kadar oynadığını gözetmek size aittir.

### 4. İnci ve Güneş Taşı

4.1. **İnci para değildir.** İnci yalnız sizin Leikki Ebeveyn'de onayladığınız maceralarla (ve çocuk başına bir kez verilen hoş geldin hediyesiyle) kazanılır. Yalnız oyun içi eşyalara harcanır. Oyunun içindeki hiçbir etkinlik İnci vermez.

4.2. İnci satın alınamaz, paraya çevrilemez, başka bir çocuğa ya da hesaba devredilemez. Bir onayı geri alırsanız o maceranın İnci'si düşer. Hesap silinince İnci'ler ve oyun içi eşyalar kaybolur.

4.3. Bakiye her zaman sunucudaki bakiyedir. Bağlantı yokken yapılan bir harcama sunucuda kabul edilmezse eşya geri alınır.

4.4. **Güneş Taşı** da para değildir. Onayladığınız maceralarla kazanılır; çocuğunuz taşları adaya yerleştirebilir ve sizden ödül isteyebilir. Ödülleri ve karşılıklarını siz belirler, isteği siz onaylar ya da reddedersiniz. Ödüller sizinle çocuğunuz arasındadır; biz tarafı değiliz (Leikki Ebeveyn Kullanım Koşulları 9. madde).

### 5. Ebeveyn kapısı

5.1. Ayarlar, kamera izni, dış bağlantılar ve yasal bilgiler **ebeveyn kapısının** arkasındadır. Ebeveyn kapısı, bir yetişkinin çözeceği bir sorudur.

5.2. Lütfen soruyu çocuğunuza çözdürmeyin ve cevabını söylemeyin. Kapının arkasında yaptığınız ayarlardan siz sorumlusunuz.

5.3. Kamera yalnız giriş ekranında, yalnız QR okumak için açılır. Görüntü kaydedilmez ve gönderilmez.

### 6. Mesajlaşma yalnız ailedir

6.1. Çocuğunuz oyunda **yalnız kendi ailesindeki ebeveynlerle** mesajlaşır. Yabancılar, başka oyuncular ve uzmanlar çocuğunuza yazamaz, mesajları göremez. Kardeşler birbirinin sohbetini görmez.

6.2. Çocuğunuz yazı ve hazır çıkartma gönderebilir; dosya, fotoğraf ya da ses gönderemez. Kötüye kullanımı önlemek için mesaj sayısına sınır vardır.

6.3. Çocuğunuza gönderdiğiniz içerikten siz sorumlusunuz (Leikki Ebeveyn Kullanım Koşulları 11. madde).

### 7. Bağlantıyı kaldırma

7.1. Leikki Ebeveyn'de çocuğun "Cihaz bağlantısını kaldır" seçeneğiyle bir cihazın erişimini istediğiniz an kapatırsınız. Oyun "Bağlantın kapatıldı" der ve hesaba erişemez.

7.2. Bağlantı kapanınca oyun bu cihazdaki kaydı ve oturumu siler; sunucudaki yedek kalır. Yeniden bağlanmak için yeni bir kod üretirsiniz; yedek varsa oyun kaldığı yerden sürer.

### 8. Hesabın ve oyun kaydının silinmesi

8.1. Leikki Ebeveyn'de hesabınızı sildiğinizde, ailede başka ebeveyn yoksa çocuğunuzun sunucudaki bütün verisi (profil, maceralar, mesajlar, İnci ve Güneş Taşı hareketleri, oyun yedeği) silinir. Ailede başka ebeveyn varsa veriler onun hesabında kalır.

8.2. Bağlantı kapanınca cihazdaki oyun kaydı silinir; oyunu cihazdan kaldırmak da kaydı siler.

8.3. Silme geri alınamaz.

8.4. Hesabınızı silmeden yalnız bir çocuğunuzun profilinin ya da oyun yedeğinin silinmesini istiyorsanız, ya da uygulamaya giremiyorsanız, silmeyi uygulamayı açmadan da isteyebilirsiniz: kayıtlı e-posta adresinizden `destek@leikki.com.tr` adresine yazın (konu: "KVKK başvurusu: hesap silme") ya da `https://leikki.com.tr/destek` sayfasındaki destek formunda "Kişisel veriler (KVKK)" konusunu seçin. Talebinizi, hesabınıza kayıtlı adrese gönderdiğimiz doğrulama iletisini onayladığınızda işleme alırız; isteğinizi en geç 30 gün içinde yerine getirir, sonucu aynı adrese bildiririz. Oyunu cihazdan kaldırmak çocuğunuzun verisini silmez.

### 9. Kabul edilemez kullanım

Oyunu ya da çocuğunuzun hesabını şu amaçlarla kullanamazsınız ve kullandıramazsınız: başka bir çocuğun koduyla bağlanmak; İnci, taş ya da macera kurallarını aşmaya çalışmak; oyunu tersine mühendislikle çözmek, değiştirmek ya da otomatik araçlarla kullanmak. Bu durumda Leikki Ebeveyn Kullanım Koşulları 14.2. madde uygulanır.

### 10. Fikri mülkiyet

Leikki Oyun'un yazılımı, karakterleri, görselleri, müziği, sesleri ve metinleri bize (İşleten'e) ya da lisans verenlerimize aittir. Size, bu koşullar süresince, oyunu çocuğunuzla kişisel ve ailevi amaçla kullanmanız için kişisel, devredilemez, münhasır olmayan bir kullanım hakkı veririz.

### 11. Sorumluluk

**Genel ilke.** Leikki, kullanıcıların kendi kayıtlarını tutması ve isterse paylaşması için bir araç sunar. Leikki; ebeveyn, çocuk ve uzman arasındaki ilişkinin, kullanıcıların girdiği kayıtların ve bu kayıtlara dayanarak verilen kararların tarafı değildir ve bunlar için bir sorumluluk ya da yükümlülük üstlenmez. Bu ilke yasanın izin verdiği en geniş ölçüde geçerlidir; kast, ağır kusur, tüketicinin vazgeçilemez hakları ve kişisel verilerin korunmasına ilişkin kanuni yükümlülükler saklıdır. Her kullanıcı kendi girdiği kayıttan sorumludur.

**Uzman ile aile arasındaki ilişki.** Uzman ile aile arasındaki mesleki ilişki (hizmet, ücret, randevu, iletişim ve öneriler) yalnız onların arasındadır; Leikki bu ilişkinin tarafı, aracısı ya da güvencesi değildir. Her kullanıcı kendi girdiği kayıttan sorumludur.

**Sorumluluğun sınırı.** Sorumluluğumuz kanuna göre belirlenir. Bu Koşullar, kanunun tüketici olarak size tanıdığı hakları sınırlamaz; kast ve ağır kusurdan doğan sorumluluğumuz hiçbir durumda sınırlanmaz. Sorumlulukla ilgili öteki konularda Leikki Ebeveyn Kullanım Koşulları 15. madde geçerlidir.

### 12. İletişim

İşleten, `[ADRES]`. İletişim (kişisel veri başvuruları dahil): `destek@leikki.com.tr`; KVKK başvurusunda konu satırına "KVKK başvurusu" yazmanızı rica ederiz.

Yürürlük tarihi: `[TARİH]`.
$md$)
on conflict (key, version) do update set title = excluded.title, apps = excluded.apps,
  requires_acceptance = excluded.requires_acceptance, body_md = excluded.body_md, body_tpl = null
where public.legal_documents.status = 'draft';

insert into public.legal_documents (key, version, title, apps, requires_acceptance, body_md)
values ('sozlesme-uzman', 'v6', 'Leikki Mercek Uzman Hizmet Sözleşmesi', '{clinic}', true, $md$# Leikki Mercek Uzman Hizmet Sözleşmesi

## Kısaca

- **Leikki bir takip aracıdır:** Leikki, aile üyelerinin günlük rutin ve sorumlulukları kendi tercihleriyle kaydetmesini ve bu kayıtları görmesini sağlayan dijital bir takip aracıdır. Leikki Mercek, ebeveynin izniyle paylaştığı çocuğun ev rutinini takip etmenize; not, hedef ve rutin ve adım önerisi hazırlamanıza yarar.
- **Sağlık hizmeti değildir:** Leikki sağlık hizmeti sunmaz, tanı koymaz, tedavi önermez; hiçbir gösterge tanı ya da puan değildir. Leikki sağlık hizmeti, uzaktan sağlık hizmeti ya da tıbbi cihaz değildir; tıbbi bir amaçla tasarlanmamıştır. Uzman istihdam etmez; aile ile uzman arasında aracılık ya da yönlendirme yapmaz; belirli bir sonuç taahhüt etmez.
- **Acil durum ve kriz izleme hizmeti değildir:** Ailenin kayıtları size gecikmeyle ulaşabilir. Risk gördüğünüzde 112'yi aramak ve aileyi uygun yere yönlendirmek sizin mesleki sorumluluğunuzdadır. Bu sınırlar uygulama ekranlarında ayrıca uyarı olarak tekrarlanmaz.
- **Mesleki sorumluluk sizdedir:** unvanınızın ve yetkinizin doğruluğu, mesleki değerlendirmeniz, meslek etiği, ebeveynin bilgilendirilmesi ve onayı, meslek sırrı, kayıt tutma ve saklama yükümlülüğü. Leikki kayıtları saklar ve gösterir; arşiv ya da dışa aktarma hizmeti taahhüt etmez. Kayıtlarınızı kendi beyanınızla ve sorumluluğunuzda girersiniz; bu kayıtlarda veri sorumlusu sizsiniz, Leikki veri işleyendir.
- **Aile bağı:** aile paylaşımı sonlandırınca ailenin kayıtlarını artık göremezsiniz (önceki kayıtlar dahil; kendi notlarınız sizde kalır); aile hesabını ya da çocuğu silerse aile verisine erişiminiz hemen biter; o aileye ait kendi notlarınız ve kayıtlarınız 30 gün yalnız sizin görebileceğiniz biçimde salt okunur kalır, size uygulamada ve e-postayla haber verilir ve sürenin sonunda silinir. Saklamanız gereken kayıtları bu sürede raporla, ilerleme notuyla ya da notlarınızın dökümüyle (yazdırarak ya da PDF olarak) kendiniz alırsınız.
- **Leikki ilişkinin tarafı değildir:** aileyle aranızdaki mesleki ilişki (hizmet, ücret, randevu, iletişim, öneriler) yalnız sizin aranızdadır.
- **Hesap güvenliği:** hesabınızı ve cihazlarınızı korumak sizdedir. İki adımlı doğrulama isteğe bağlıdır; çocukların kayıtlarına eriştiğiniz için Hesap › Güvenlik'ten açmanızı öneririz. Leikki Mercek kullanılmadığında birkaç dakika sonra kilitlenir. Bir çocuğun dosyasını açmanız, kayıtları dışa aktarmanız ve kayıtlarda yaptığınız değişiklikler silinemez bir erişim kaydına yazılır (4.6).
- **Davet:** yalnız tanıdığınız ve hizmet verdiğiniz ailelere; çocuk için yalnız ad ya da takma ad ve yaş grubu; sağlık bilgisi yazılmaz. Paylaşım yalnız ebeveynin onayıyla açılır, ebeveyn istediği an durdurur.
- **Kayıtlarınız:** Ebeveyn izin verirse sonraki uzmana adınız gizlenerek salt okunur açılabilir; buna şimdiden izin veriyorsunuz.
- **Ücretsiz plan ve üyelik:** Leikki Mercek 3 aileye kadar ücretsizdir (ekip hesabında kliniğin toplamı); daha fazla aile için ücretli Pro ya da Klinik paketi gerekir. Paketi App Store üzerinden (satıcı Apple; Android sürümünde Google Play üzerinden) klinik sahibi birey olarak öder; iptal Apple ya da Google Play hesap ayarlarından. Paket bitince klinik ücretsiz plana döner: ilk bağlanan 3 aile açık kalır, ötekiler kilitlenir; veriler silinmez, paket yenilenince bütün aileler yeniden açılır.
- **Sorumluluk:** Leikki'nin sorumluluğu, yasanın izin verdiği en geniş ölçüde, doğrudan zararlarla ve son 12 ayda ödenen ücretle sınırlıdır; kast, ağır kusur, veri güvenliği yükümlülüğü ve kanunen sınırlanamayan hâller hariç.
- **Ekler:** Veri İşleme Eki bu sözleşmenin parçasıdır; kişisel verileriniz için Uzman Aydınlatma Metni'ni okuyun.

---

## 1. Taraflar, kabul ve sözleşmenin parçaları

1.1. Bu sözleşme, Leikki'yi işleten ve `[ADRES]` adresinde bulunan gerçek kişi `[AD SOYAD]` ("İşleten"; Gizlilik Politikası 1. bölüm) ile Leikki Mercek'te hesap açan ya da bir kliniğin ekibine katılan uzman ("Uzman") arasında kurulur. "Leikki" ya da "Platform": İşleten tarafından işletilen uygulamaların (Leikki Ebeveyn, Leikki Oyun, Leikki Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer. Bu sözleşmede Leikki'ye ya da Platforma yüklenen hak, yükümlülük ve sorumluluklar, onu işleten kişiye (`[AD SOYAD]`) aittir.

1.2. Uzman, hesap açarken kayıt ekranındaki onay kutusunu işaretleyerek bu sözleşmeyi okuduğunu ve kabul ettiğini beyan eder. Bir kliniğin ekibine sonradan katılan uzmandan ayrıca onay alınmaz; kendi hesabını açarken verdiği onay geçerlidir. Platform, onaylanan metnin anahtarını, sürümünü ve onay zamanını kaydeder. Sözleşme metni onaydan önce ve her zaman Leikki Mercek'te (Ayarlar › Yasal ve gizlilik) ve herkese açık adreste okunabilir.

1.3. Aşağıdakiler bu sözleşmenin ayrılmaz parçasıdır: **Ek-1 Veri İşleme Eki** ([Veri İşleme Eki (Leikki Mercek Uzman Hizmet Sözleşmesi, Ek-1)](/yasal/veri-isleme-eki)), **Ek-2 Alt işleyenler listesi**, **Ek-3 Leikki Mercek'teki kısa bilgilendirme metinleri** (bu belgenin sonunda). **Uzman Aydınlatma Metni** ([Leikki Mercek Uzman Aydınlatma Metni](/yasal/aydinlatma-uzman)) sözleşme değil, KVKK md. 10 uyarınca yapılan bilgilendirmedir.

1.4. Uzman, Leikki Mercek'i mesleki faaliyeti kapsamında kullandığını kabul eder.

## 2. Tanımlar

| Terim | Anlamı |
|---|---|
| Leikki ya da Platform | İşleten tarafından işletilen uygulamaların (Leikki Ebeveyn, Leikki Oyun, Leikki Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer (madde 1.1). Bu sözleşmede Leikki'ye ya da Platforma ilişkin hak, yükümlülük ve sorumluluklar onu işleten kişiye (`[AD SOYAD]`) aittir |
| Leikki Mercek | Platformun uzmanlar için sunduğu iPhone ve iPad uygulaması ve web sürümü (ailelere dönük ekranlarda adı Leikki Uzman) |
| Leikki Ebeveyn | Platformun ebeveynler için sunduğu uygulama |
| Leikki Oyun | Platformun çocuklar için sunduğu oyun |
| Klinik | Uzmanın Leikki Mercek'te çalıştığı alan: uzmanın kendi bireysel hesabı ya da bir kliniğin ekip hesabı. Bir uzman birden çok klinikte çalışabilir |
| Klinik sahibi | Kliniği kuran ya da sahipliği devralan uzman |
| Ekip üyesi | Klinik sahibinin ekibe katılma isteğini kabul ederek kliniğe katılan uzman |
| Koltuk | Bir klinikte aynı anda çalışabilecek uzman sayısı |
| Ebeveyn | Çocuğun velisi ya da yasal temsilcisi olduğunu beyan eden Leikki Ebeveyn kullanıcısı |
| Aile | Uzmanın Leikki Mercek'te birlikte çalıştığı ebeveyn ve çocuk |
| Paylaşım | Ebeveynin bir çocuğu açık rızasıyla bir klinikle paylaşması; etkin olduğu sürece uzman o çocuğun aile verisini salt okur |
| Aile verisi | Ebeveynin ve çocuğun Leikki Ebeveyn ve Leikki Oyun'da oluşturduğu veriler (rutinler ve adımlar, atamalar, tamamlamalar, "Yapamam" nedenleri, ebeveyn notları, davranış kayıtları ve ses kayıtları, davranış olayları gibi) |
| Uzman kayıtları | Uzmanın Leikki Mercek'e bir aile için girdiği notlar, hedefler ve değerlendirmeler, rutin ve adım önerileri, hedef davranışlar, seans randevuları ve seans kayıtları, etiketler ve davet bilgileri |
| Şablonlar | Platformun sunduğu adım şablonları, hazır rutinler ve rapor biçimleri |

## 3. Hizmetin tanımı ve niteliği

3.1. **Ne sunuyoruz.** Leikki, aile üyelerinin günlük rutin ve sorumlulukları kendi tercihleriyle kaydetmesini ve bu kayıtları görmesini sağlayan dijital bir takip aracıdır. Leikki Mercek, bu aracın uzmanlara yönelik bölümüdür ve uzmanın:
   - a) aileyi davet etmesine ve ebeveynin onayıyla paylaşılan çocuğun aile verisini salt okumasına,
   - b) aile için not tutmasına, hedef tanımlamasına ve değerlendirme yapmasına,
   - c) aileye rutin ve adım önerisi ve hedef davranış göndermesine,
   - ç) seanslarını planlamasına ve seans kaydı tutmasına,
   - d) yazdırılabilir ya da PDF olarak kaydedilebilir rapor ve ilerleme notu almasına,
   - e) klinik ekibini ve aile atamalarını yönetmesine
   yarayan bir yazılım aracıdır.

3.2. **Sağlık hizmeti değildir.** Leikki sağlık hizmeti sunmaz, tanı koymaz, tedavi önermez; hiçbir gösterge tanı ya da puan değildir. Acil durum ve kriz hizmeti değildir; acil durumda 112 aranır. Leikki sağlık hizmeti, uzaktan sağlık hizmeti ya da tıbbi cihaz değildir; tıbbi bir amaçla tasarlanmamıştır. Platform uzman istihdam etmez; uzman ile aile arasında aracılık, eşleştirme ya da yönlendirme yapmaz; uzman rehberi ya da listesi yayımlamaz. Leikki Mercek, ailenin kaydettiği rutin ve davranış bilgilerini betimleyici tablo ve grafiklerle özetleyen bir kayıt aracıdır; bir hastalığın, gelişimsel bir bozukluğun ya da engelin tanısı, tahmini, izlenmesi ya da tedavisinin belirlenmesi için tasarlanmamıştır. Raporlar yalnız ölçüleni (kayıt sayısı, kapsanan günler, önceki döneme göre değişim) ve seansta aileyle konuşulabilecek konuları yazar; az sayıda haftaya dayanan özeti "İlk kayıtlar" diye ayırır ve bir müdahale önermez. Müdahaleye ve tedaviye ilişkin karar Uzmana aittir.

3.2-a. **Uzman ile aile arasındaki ilişki.** Uzman ile aile arasındaki mesleki ilişki (hizmet, ücret, randevu, iletişim ve öneriler) yalnız onların arasındadır; Leikki bu ilişkinin tarafı, aracısı ya da güvencesi değildir. Her kullanıcı kendi girdiği kayıttan sorumludur. Mesleki kararlar Uzmanındır (madde 6.1).

3.3. **Göstergeler, içerik ve sonuç.** Leikki Mercek'teki oranlar, grafikler, hedef değerlendirmeleri ve raporlar, ailenin uygulamada bıraktığı kayıtların özetidir; zekâ ya da dikkat puanı da değildir ve mesleki değerlendirmenin yerini tutmaz. Leikki'nin içeriği (hazır rutinler) genel bilgilendirmedir, mesleki değerlendirmenin yerini tutmaz. Şablonlar ve içerikler uzmanın önerilerini hızlı hazırlaması için sunulur; bir şablonun ya da içeriğin aileye uygun olup olmadığına uzman karar verir. Bu içeriğe dayanılarak verilen kararlardan ve bunların sonuçlarından, yasanın izin verdiği en geniş ölçüde, Leikki sorumlu değildir; kast, ağır kusur ve tüketicinin vazgeçilemez hakları saklıdır. Leikki belirli bir sonuç, gelişme ya da davranış değişikliği taahhüt etmez.

3.4. **Acil durum ve kriz izleme hizmeti değildir.** Leikki Mercek kriz izleme ya da acil uyarı aracı değildir. Ailenin kayıtları Uzmana gecikmeyle ulaşabilir; Platform bu kayıtları değerlendirmez ve anlık olarak gözden geçirmez. Uzman; çocuğun ya da başkasının hayatı, sağlığı veya güvenliği için risk gördüğünde 112'yi aramaktan, aileyi uygun sağlık kuruluşuna yönlendirmekten kendisi sorumludur. Uzman, mesleki statüsüne ve somut olaya göre doğan acil yardım ve bildirim yükümlülüklerini (ör. Türk Ceza Kanunu md. 278; sağlık mesleği mensuplarında md. 280) kendisi yerine getirir. Leikki Mercek kayıtları sürekli izlemez, risk tespiti yapmaz ve acil yardım hizmeti sunmaz; Platformun kanundan doğan bildirim yükümlülükleri saklıdır (Gizlilik Politikası, "Kanuni zorunluluk").

3.4-a. **Sınırların bildirimi.** 3.2–3.4'teki sınırlar Leikki Mercek ekranlarında ayrıca uyarı olarak tekrarlanmaz; Uzman bu sözleşmeyi kabul ederek bunları bildiğini kabul eder. Uzmanın dışa aktardığı belgelerin (rapor, ilerleme notu) altında tek satır yer alır: "Ailenin uygulamada bıraktığı kayıtların özetidir; tanı ya da değerlendirme değildir." (Ek-3). Uzmanın yazdırırken rapora eklediği yorum yalnız o belgede yer alır; kaydedilmez ve aileye gitmez.

3.5. **Uzaktan sağlık hizmeti aracı değildir.** Leikki Mercek'te uzman ile aile arasında görüntülü ya da sesli görüşme ve serbest mesajlaşma özelliği yoktur. Uzman aileye yalnız rutin ve adım önerisi (kısa not dahil), hedef davranış, randevu bilgisi (girdiyse seans ücreti dahil), hatırlatma ve rapor (en çok 2000 karakterlik "Uzmanınızın notu" dahil; gönderilen rapor düzeltilemez ve geri çekilemez) gönderebilir; ebeveyn yalnız bunlara bağlı kısa yanıt ve not bırakabilir. Ebeveyn önerileri Leikki'de görür; bir öneriyi ekleyip eklememek ve ayarlarını değiştirmek ebeveynin kararıdır. Uzman, Leikki Mercek'i uzaktan muayene, tanı, tedavi ya da psikoterapi hizmeti sunmak için kullanmaz; bu hizmetleri mevzuata uygun kendi kanallarından verir. Uzmanın notu tek yönlü bir bilgilendirmedir ve bu hizmetlerin yerine geçmez.

3.6. **Hizmetin sunumu.** Hizmet olduğu gibi sunulur; kesintisiz ya da hatasız olacağı taahhüt edilmez. Bakım, güncelleme, hizmet sağlayıcı kesintisi ya da mücbir sebep nedeniyle hizmet geçici olarak durabilir. Platform özellik ekleyebilir; bir özelliği yalnız haklı bir sebeple (mevzuat ya da yetkili makam kararı, güvenlik ve veri koruma gereği, uygulama mağazası ya da hizmet sağlayıcı kuralının değişmesi, teknik zorunluluk ya da hizmetin iyileştirilmesi) değiştirebilir ya da kaldırabilir; uzmanın ödediği hizmetin esaslı bir bölümünü kaldıracaksa bunu en az 30 gün önce bildirir ve uzman o dönemin sonunda üyeliğini yenilememe hakkına sahiptir.

3.7. **Genel ilke.** Leikki, kullanıcıların kendi kayıtlarını tutması ve isterse paylaşması için bir araç sunar. Leikki; ebeveyn, çocuk ve uzman arasındaki ilişkinin, kullanıcıların girdiği kayıtların ve bu kayıtlara dayanarak verilen kararların tarafı değildir ve bunlar için bir sorumluluk ya da yükümlülük üstlenmez. Bu ilke yasanın izin verdiği en geniş ölçüde geçerlidir; kast, ağır kusur, tüketicinin vazgeçilemez hakları ve kişisel verilerin korunmasına ilişkin kanuni yükümlülükler saklıdır. Her kullanıcı kendi girdiği kayıttan sorumludur.

## 4. Hesap, klinik ve ekip

4.1. **Hesap.** Uzman kayıtta doğru ad, unvan ve e-posta bilgisi verir ve bunları güncel tutar. Uzman e-posta ve şifreyle ya da isterse kendi Google hesabıyla (iPhone ve iPad'de Apple hesabıyla) kayıt olup girebilir; bu Sözleşme kabul edilmeden hesap açılmaz. Her uzman kendi hesabını kullanır; hesap paylaşılamaz. Şifrenin, girişte kullanılan Google ya da Apple hesabının ve hesaba erişilen cihazların güvenliği uzmandadır; uzman, hesabının yetkisiz kullanıldığını fark ederse derhal `destek@leikki.com.tr` adresine bildirir.

4.2. **Klinik.** Kayıtla birlikte uzman adına bir klinik oluşur ve uzman o kliniğin sahibi olur. Bireysel çalışan uzmanda klinik adı uzmanın adıdır (bireysel hesap). Uzman ayrıca kendi kliniğini kurabilir ve başka kliniklerin ekibine katılabilir. Her klinik ayrı bir çalışma alanıdır: aile, davetin gönderildiği kliniğe aittir; klinikler birbirinin ailelerini ve kayıtlarını görmez.

4.3. **Ekip.** Klinik sahibi, paketinin izin verdiği koltuk sayısı kadar uzmanı ekibine ekleyebilir: uzmanın kişisel koduyla ekibe katılma isteği gönderir, uzman isteği kabul edince kliniğe katılır (bugün Pro pakette 1, Klinik paketinde ekip dahil en çok 10 uzman; ücretsiz planda da ekip kurulabilir, aile sınırı bütün kliniğin toplamıdır; güncel sayılar Üyelik ekranında). Klinik sahibi kliniğin bütün paylaşımlarını görür; ekip üyesi yalnız sorumlusu olduğu ya da klinik sahibinin kendisine atadığı aileleri görür. Ailenin sorumlu uzmanını ve ekip erişimini yalnız klinik sahibi değiştirir; ekip üyesi yalnız kendi sorumluluğunu bırakabilir. Ekip üyelerinin aile davet edip edemeyeceğini klinik sahibi belirler. Ekip üyesi klinikten ayrılabilir, klinik sahibi ekip üyesini ekipten çıkarabilir; ayrılan ya da çıkarılan uzmanın o klinikteki ailelere erişimi hemen biter, kliniğin kayıtları klinikte kalır.

4.4. **Klinik sahibinin sorumluluğu.** Klinik sahibi;
   - a) ekibe yalnız kliniğinde mesleki hizmet veren ve meslek icra yetkisi bulunan kişileri almayı,
   - b) ailelere erişimi yalnız o aileyle çalışması gereken ekip üyelerine açmayı,
   - c) ekip üyelerinin meslek sırrına ve bu sözleşmeye uymasını sağlamayı,
   - ç) kliniğinden ayrılan bir ekip üyesini derhal ekipten çıkarmayı ya da çıkarılması için Platforma başvurmayı
   üstlenir. Klinik sahibi, ekip üyelerinin bu sözleşmeye aykırı davranışlarından doğan zararlardan, borcun ifasında yardımcı kişi kullananın sorumluluğuna ilişkin genel hükümler (TBK md. 116) çerçevesinde Platforma karşı sorumludur. Her ekip üyesi ayrıca kendi eylemlerinden bizzat sorumludur.

4.5. **Hesabın silinmesi ve ekip.** Uzman hesabını sildiğinde: tek kişilik klinik bütün uzman kayıtları, paylaşımları, davetleri ve üyelik kayıtlarıyla birlikte silinir (aileye daha önce gönderilmiş raporlar, gönderim anındaki ad ve unvanla birlikte ailenin uygulamasında kalır); ekipte başka uzman varsa klinik ve kayıtları kalır, hesabını silen klinik sahibiyse sahiplik kliniğin en eski üyesine geçer, ekip üyesiyse sorumlusu olduğu aileler klinik sahibine kalır. Klinik silindiğinde ailelerin Leikki Ebeveyn'deki kendi kayıtları silinmez: ailenin bildirdiği davranış olayları ailede salt okunur kalır; Uzmanın ve kliniğin bunlara erişimi kapanır. App Store üyeliği Apple hesabından ayrıca iptal edilir.

4.6. **Hesap güvenliği ve erişim kaydı.**
   - a) **İki adımlı doğrulama.** Uzman, Leikki Mercek'te Hesap › Güvenlik'ten iki adımlı doğrulamayı açabilir. Açınca yeni girişte şifreden (ya da Google veya Apple girişinden) sonra telefonundaki doğrulama uygulamasının ürettiği 6 haneli kod istenir; kod girilmeden danışan kayıtları açılmaz. İki adımlı doğrulama isteğe bağlıdır. Leikki Mercek çocukların kayıtlarına erişim sağladığı için Platform, Uzmana iki adımlı doğrulamayı açmasını ve kurtarma kodlarını telefonundan ayrı, güvenli bir yerde saklamasını önerir. Doğrulama uygulamasına ve kurtarma kodlarına erişimini kaybeden Uzmanın doğrulaması, yalnız hesabın kayıtlı e-postasından gelen istekle ve ek kimlik doğrulamasından sonra kapatılır.
   - b) **Otomatik kilit.** Leikki Mercek arka planda ya da dokunulmadan 5 dakika kalınca kilitlenir; Uzman cihazı "Bu cihazı başkaları da kullanıyor" diye işaretlediyse süre 2 dakikadır. Kilitliyken ekran görünmez. Kilit cihaz kilidiyle (yüz, parmak izi ya da cihaz şifresi), doğrulama koduyla ya da şifreyle açılır; yüz ve parmak izi bilgisi cihazda kalır, Platforma gelmez. Uzman, hesabı açık bir cihazı başkasının kullanımına bırakmaz.
   - c) **Erişim kaydı.** Uzmanın bir çocuğun dosyasını açması, rapor ya da ilerleme notunu yazdırması, PDF olarak kaydetmesi veya kopyalaması ve uzman kayıtlarında yaptığı ekleme, değiştirme ve silme; uzman, klinik, çocuk, işlem, cihaz türü ve zaman bilgisiyle silinemez bir erişim kaydına yazılır. Kayda ad, not ya da davranış metni yazılmaz. Erişim kaydı Uzmana ve aileye uygulamada gösterilmez; Platformun en yetkili rolü bu kayda yalnız güvenlik ve kötüye kullanım incelemesi, veri ihlali, ilgili kişi başvurusu ve kanuni yükümlülük için, gerekçe yazarak bakar ve bu bakış da denetim kaydına geçer. Kayıt 5 yıl saklanır, sonra otomatik silinir; Uzman ya da çocuk silinse de süre dolana kadar kimlik numarasıyla kalır (Veri İşleme Eki, Ek-A).

## 5. Uzmanın beyan ve taahhütleri

5.1. Uzman;
   - a) kimliğinin, mesleki unvanının ve meslek icra yetkisinin doğru olduğunu; yalnız hukuken sahip olduğu unvanları kullanacağını (klinik psikolog, dil ve konuşma terapisti, ergoterapist gibi sağlık meslek unvanlarını diploma ya da meslek belgesi olmadan kullanmayacağını, 1219 sayılı Kanun ek md. 13) ve faaliyetini mesleki yetki sınırları içinde yürüteceğini,
   - b) mesleğini yürürlükteki mevzuata ve bağlı olduğu meslek kuruluşunun kurallarına uygun icra ettiğini,
   - c) Leikki Mercek'te yalnız tanıdığı ve hizmet verdiği ailelere davet gönderdiğini, davet bağlantısını ya da kodunu yalnız ilgili ebeveyne ilettiğini,
   - ç) Leikki Mercek'i yalnız aileye verdiği mesleki hizmet kapsamında ve çocuğun yararına kullanacağını
   beyan ve taahhüt eder.

5.2. Gerçeğe aykırı beyan ya da kötüye kullanım hâlinde Platform hesabı derhal askıya alabilir ya da kapatabilir, ilgili kayıtları yetkili mercilerle paylaşabilir; Uzman bundan doğan zararı tazmin eder (madde 15.5).

## 6. Mesleki sorumluluk ve etik

6.1. **Mesleki kararlar uzmanındır.** Kayıtlara dayanarak verilen her karar kullanıcının kendi kararıdır. Leikki kayıtları mesleki olarak değerlendirmez ve kimseyi yönlendirmez; Leikki Mercek'in kayıtlardan kurallara göre otomatik ürettiği özet, "Bulgu" ve "İlk kayıtlar" cümleleri ve seansta aileyle konuşulabilecek konuları anlatan cümleler yalnız yardımcıdır; ölçüleni betimler, bir müdahale önermez, bağlayıcı değildir, kararı uzman verir. Uzman kayıtlarının, rutin ve adım önerilerinin ve hedef davranışların içeriği uzmanın mesleki kararıdır. Uzman girdiği her kaydı kendi beyanıyla ve kendi sorumluluğunda girer; Leikki bu içeriği denetlemez, doğrulamaz, onaylamaz ve bunun için bir sorumluluk ya da yükümlülük üstlenmez.

6.2. **Meslek etiği ve onam.** Uzman, bağlı olduğu meslek kuruluşunun etik kurallarına (ör. Türk Psikologlar Derneği Etik Yönetmeliği) uyar. Ebeveyni Leikki Mercek'i kullanacağı konusunda bilgilendirmek ve meslek kurallarının gerektirdiği onamı almak uzmanın yükümlülüğüdür. Ebeveynin Leikki Ebeveyn'de verdiği paylaşım onayı (`uzman-paylasim`) ve önceki uzman kayıtlarına ilişkin açık rızası (`uzman-gecis`), Platformun sistemindeki paylaşımın dayanağıdır; uzmanın meslek kurallarından doğan bilgilendirme ve onam yükümlülüğünün yerine geçmez. Leikki Mercek'teki aile onayı bir veri paylaşım iznidir; uzmanın sunduğu hizmet için mevzuat gereğince alınması gereken bilgilendirilmiş rıza ya da onamın yerine geçmez.

6.3. **Meslek sırrı ve gizlilik.** Uzman, Leikki Mercek'te öğrendiği bilgiler bakımından meslek sırrı yükümlülüğü altındadır. Yazdırdığı ya da indirdiği belgeleri (rapor, ilerleme notu), ekran görüntülerini ve Leikki Mercek'e eriştiği cihazları korur; ortak kullanılan bilgisayarda oturumunu kapatır; aileye ilişkin bilgiyi yalnız mesleki gereklilik ölçüsünde paylaşır. Raporu ya da ilerleme notunu e-postayla gönderecekse şifreli bir dosya olarak ya da kayıtlı elektronik posta (KEP) ile gönderir; taşınabilir bir ortama (USB bellek gibi) aktarıyorsa dosyayı şifreler.

6.4. **Kayıt tutma ve saklama yükümlülüğü uzmanındır.** Uzman, mesleki değerlendirmesinden, birlikte çalıştığı aileyle ilişkisinden ve mevzuatın kendisine yüklediği kayıt tutma ve saklama yükümlülüklerinden kendisi sorumludur; bu yükümlülükler Leikki'ye geçmez. Leikki kayıtları saklar ve gösterir (madde 9.1); Platform bir arşiv ya da dışa aktarma hizmeti taahhüt etmez (madde 14.5). Ebeveyn paylaşımı durdurduğunda uzmanın o çocuğun aile verisine erişimi hemen biter; ebeveyn hesabını ya da çocuğun profilini sildiğinde o çocuğa bağlı paylaşım hemen, uzman kayıtları 30 gün salt okunur kaldıktan sonra silinir (madde 6.4-b); üyelik bittiğinde erişim kapanır (madde 10.7). Uzman, mevzuat ya da meslek kuralları gereği saklaması gereken kayıtları Leikki Mercek'ten bağımsız olarak kendi sisteminde saklar.

6.4-a. **Aile bağı koparsa.** Uzman, hesap açarken aşağıdakileri bildiğini kabul eder:
   - a) Aile paylaşımı sonlandırınca Uzman ailenin kayıtlarını, önceki kayıtlar dahil, artık göremez; kendi notları ve hedefleri Uzmanda kalır (madde 7.6).
   - b) Aile hesabını ya da çocuğun profilini silerse aile verisine erişim hemen sona erer. Uzmanın o aileye ait notları ve kayıtları 30 gün salt okunur kalır, bu kayıtlara yeni bilgi eklenmez; Platform bunu Uzmana uygulama içinde ve e-postayla bildirir. Sürenin sonunda kayıtlar silinir.
   - c) Uzman hesabını silerse ailenin kendi girdiği kayıtlar ailede kalır (madde 4.5).
   Bu kurallar ailenin kendi verisi üzerindeki kontrolünü ve KVKK'dan doğan silme hakkını korur; kayıtlar aileye bağlı takip kayıtlarıdır ve Leikki bir arşiv sistemi değildir (madde 9.1). Uzmanın yasal kayıt ve saklama yükümlülüğü Uzmandadır (madde 6.4); Uzman gerektiğinde raporu, ilerleme notunu ve notlarının dökümünü kendisi alır (madde 14.5). Ailenin bu kararlarından doğan erişim kaybından Platform sorumlu değildir (madde 15.2-c).

6.5. **İçerik sorumluluğu ve en az veri.** Girilen kaydın doğruluğu ve içeriği girene aittir. Serbest metin alanlarına tanı, ilaç ya da başkasına ait sağlık bilgisi yazılmaması istenir; yazılan bilginin sorumluluğu yazandadır. Uzman, serbest metin alanlarına (not, etiket, hedef açıklaması, seans kaydı, ebeveyne not) yalnız mesleki olarak gerekli bilgiyi yazar; kendisinin, ailenin ya da üçüncü kişilerin kimlik ve iletişim bilgilerini yazmaz.

6.6. **Uzmanın kendi işlemesi.** Uzman, Leikki Mercek dışında kendi mesleki işi için yaptığı işlemelerde aileye kendi aydınlatmasını yapar ve kendi hukuki sebebine dayanır. KVKK md. 6/3-e'deki istisna yalnız sır saklama yükümlülüğü altındaki kişilerin ya da yetkili kurumların tıbbi teşhis, tedavi ve bakım amacıyla işlemesine uygulanır; her meslek için kendiliğinden geçerli değildir.

## 7. Aile daveti, çocuk bilgisi ve paylaşım

7.1. **Davet.** Uzman, "Aileyi davet et" ekranında ebeveynin adını (yalnız uzmanın davet listesinde görünür) ve e-posta adresini, isterse çocuğun adını ya da takma adını ve yaş grubunu ve yalnız kendisinin göreceği bir not girer. Ebeveynin adı aileye ve e-postaya gitmez. Çocuğun adını ve yaş grubunu yalnız daveti kabul eden ebeveyn görür; ebeveyn bunları kontrol edip onaylar, düzeltirse Uzmana bildirim gider; bu bilgiler davet bitince silinir. Davet 3 gün geçerlidir; ebeveyn daveti bu sürede hesabına bağlarsa çocuk paylaşımı için 30 gün içinde kullanılabilir.

7.2. **Davette çocuk bilgisi (aile onayından önce).** Uzman, aileyi davet ederken çocuğun yalnız adını ya da takma adını ve yaş grubunu girebilir; doğum tarihi, tanı, sağlık bilgisi ya da fotoğraf girmez. Uzman, bu bilgiyi girmeden önce ebeveynle görüştüğünü ve daveti onun bilgisiyle gönderdiğini beyan eder. Platform bu bilgiyi uzman adına ve yalnız daveti iletmek ve ebeveynin onayına sunmak amacıyla tutar; ebeveyn onaylayana kadar başka hiçbir amaçla işlemez ve yalnız daveti kendi ailesine bağlamış ebeveyne gösterir. Ebeveyn bilgiyi düzeltebilir; düzeltme uzmana bildirilir ve aile listesine yansır. Ebeveyn onaylamaz, reddeder ya da davet süresi dolarsa bilgi silinir (bağlanmamış davette 3 gün, bağlanmış ama onaylanmamış davette en geç 30 gün). Bilginin yanlış ya da hukuka aykırı girilmesinden uzman sorumludur.

7.3. **Davet e-postası.** Uzman, ebeveynin e-posta adresini ebeveynin bilgisi dahilinde ve yalnız o aileyi davet etmek için girer. Platform bu adresi uzman adına yalnız davet e-postasını (sınırlı sayıda yeniden gönderimle) iletmek ve ebeveyn kayıt olup e-postasını doğruladığında daveti eşleştirmek için kullanır; pazarlama ya da başka bir amaçla kullanmaz. E-posta yalnız hizmet bilgisi içerir (reklam, fiyat, kampanya içermez); konu satırında unvan, metinde çocuğun adı, uzmanın notu ve sağlık bilgisi yer almaz. E-postada gönderen adı olarak uzmanın adı görünür, yanıtlar uzmanın e-posta adresine gider; altta kimin adına gönderildiği ve aydınlatma metni bağlantısı bulunur. Uzman, daveti kodu kopyalayarak kendisi iletirse doğru kişiye ve güvenli bir yoldan iletilmesinden kendisi sorumludur.

7.4. **Paylaşım yalnız ebeveynin onayıyla.** Çocuğun aile verisi uzmana, ancak ebeveyn uzmanın kim olduğunu görüp çocuğu seçerek açık rızasını verdiğinde açılır. Uzman, ailenin açık rızası olmadan ailenin hiçbir kaydını göremez. Bu rıza ebeveynden Leikki Ebeveyn'de ayrı bir ekranda alınır (`uzman-paylasim`) ve ebeveyn tarafından her an geri alınabilir. Platform uzmanların kimliğini ve mesleki belgelerini doğrulamadığını ebeveyne açıkça bildirir ve ondan uzmanı tanıdığını ve çocuğun velisi olduğunu beyan etmesini ister.

7.5. **Uzmanın gördüğü aile verisi (Takip Bilgileri).** Paylaşım etkin olduğu sürece uzman çocuğun profil bilgilerini ve ailedeki ebeveynlerin adını, rutin ve adımlarını, atamalarını, tamamlamalarını ve bunların durum geçmişini, "Yaptım" ve "Yapamam" işaretlerini ve "Yapamam" nedenlerini, ebeveynin onay ve ret kararlarını, notlarını ve motivasyon yanıtlarını, davranış kayıtlarını (ebeveynin davranış kaydına eklediği sesli notlar dahil), ebeveynin bildirdiği davranış olaylarını ve "Bugün olmadı" işaretlerini, randevulara verilen yanıtları, rutin ve adım önerilerine verdiği kararları ve paylaşımdan önceki rutin ve davranış geçmişini **salt okur**; bu liste ebeveynin Leikki'de onayladığı rızadaki "Takip Bilgileri" tanımıyla aynıdır ve kapalıdır. Aile içi mesajlar, çocuğun profil fotoğrafı, tanışma yanıtları, İnci (oyun içi puan) defteri, Güneş Taşı bakiyesi ve oyun kaydı uzmana gösterilmez. Uzman bu verileri yalnız aileye verdiği mesleki hizmet için kullanır; başka amaçla kopyalamaz, üçüncü kişilere vermez.

7.6. **Paylaşımın sona ermesi.** Ebeveyn paylaşımı istediği an durdurabilir; uzman da görebildiği aile için paylaşımı sonlandırabilir. Paylaşım sona erince uzmanın o çocuğun aile verisine erişimi hemen biter; uzman ailenin kayıtlarını, önceki kayıtlar dahil, artık göremez; kendi notları ve hedefleri uzmanda kalır. Bugünkü sistemde uzman, üyeliği etkin olduğu sürece sona ermiş paylaşıma ait kendi uzman kayıtlarını okuyabilir ve silebilir; ancak yeni kayıt ekleyemez ve mevcut kayıtları değiştiremez.

## 8. Uzmanın kimliği ve unvanı

8.1. Platform uzmanın kimliğini, mesleki unvanını ve meslek icra yetkisini doğrulamaz; belge incelemesi yapmaz ve ailelere uzman hakkında bir doğrulama, rozet ya da yetki beyanı göstermez. Ailelere yalnız Uzmanın beyan ettiği ad, unvan ve klinik adı gösterilir. Bu bilgilerin doğruluğu Uzmanın beyanıdır ve sorumluluğundadır (madde 5).

## 9. Uzman kayıtlarının niteliği ve uzman değişiminde aktarım

9.1. **Kayıtların niteliği.** Uygulamadaki kayıtlar, kullanıcıların kendi girdiği takip kayıtlarıdır. Leikki bu kayıtları saklar ve gösterir; bir sağlık kaydı, hasta dosyası ya da arşiv sistemi tutmaz. Leikki'deki kayıtlar, kullanıcıların uygulamayı kullanma alışkanlığına ilişkin kendi girdiği takip kayıtlarıdır; Leikki sağlık verisi ya da başka özel nitelikli veri istemez ve bu amaçla işlemez. Uzmanın Leikki Mercek'e girdiği notlar, hedefler, değerlendirmeler, rutin ve adım önerileri, hedef davranışlar ve seans kayıtları, ebeveynin rızasıyla paylaşılan çocuğa ilişkin kayıtlardır. Notlar, hedef değerlendirmeleri ve seans kayıtları aileye gösterilmez; uzmanın aileye açık bıraktığı hedefler, gönderdiği rutin ve adım önerileri, ebeveyn kaydına açtığı hedef davranışlar ve aileye gösterilmesini seçtiği randevular ilgili ebeveynlere gösterilir.

9.2. **Süreklilik için aktarım.** Ebeveyn çocuğun takibini başka bir uzmana taşıdığında ve açıkça izin verdiğinde, bu kayıtlar sonraki uzmana salt okunur olarak açılabilir. **Uzman bu aktarıma şimdiden izin verir** ve bu izin Veri İşleme Eki'nde Platforma verilmiş bir talimattır.

9.3. **Kimliğin gizlenmesi.** Aktarımda uzmanın adı, unvanı, kliniği, iletişim ve kimlik bilgisi gösterilmez; sonraki uzman yalnız "Önceki uzman 1" gibi bir sıra adı ve dönemi (ay olarak) görür. Kayıtlarda geçen uzman ve klinik adları ile e-posta ve telefon bilgileri otomatik gizlenir. Bu gizleme en iyi çabayla yapılır; yazım hatalı ya da kısaltılmış adlar yakalanamayabilir. Uzman, serbest metin alanlarına kendisinin ya da başka kişilerin kimlik bilgisini yazmamayı kabul eder.

9.4. **Değiştirilmezlik.** Sonraki uzman aktarılan kayıtları değiştiremez ve silemez; kayıtlar tarihleriyle, aktaran uzmanın o tarihteki gözlemi olarak gösterilir.

9.5. **Rızanın geri alınması.** Ebeveyn izni geri alınca sonraki uzmanın aktarılan kayıtlara erişimi derhal sona erer.

9.6. **Hesabın kapanması.** Bugünkü sistemde tek kişilik klinik silinince kayıtları da silinir ve aktarım biter; ekipte başka uzman varsa kayıtlar klinikte kalır ve aktarım sürebilir.

9.7. **Sorumluluk.** Aktarılan kayıtlar tanı değildir. Sonraki uzman kendi mesleki değerlendirmesinden sorumludur; önceki uzman, kaydı yazdığı tarihteki gözleminin sonradan nasıl kullanıldığından sorumlu tutulamaz.

9.8. **Devralan uzmanın yükümlülüğü.** Uzman, kendisine aktarılan kayıtları yalnız çocuğun takibinin sürekliliği için okur; kayıtlardan önceki uzmanın kimliğini çıkarmaya çalışmaz. Gizlemenin yakalayamadığı bir kimlik bilgisi görürse bunu kullanmaz ve Platforma bildirir.

9.9. **Saklama.** Paylaşım bittikten sonra kayıtların saklanması ve imhası Veri İşleme Eki'ne ve madde 14'e tabidir.

## 10. Ücretsiz plan, üyelik ve ödeme

10.1. **Paketler.** Leikki Mercek, ücretsiz plan (madde 10.4) ve ücretli Pro ve Klinik paketleriyle sunulur; ücretli paketler aylık ya da yıllık dönemlidir. Paketlerin içeriği, koltuk sayısı ve KDV dahil fiyatı Leikki Mercek'in Üyelik ekranında ve App Store'da satın almadan önce gösterilir.

10.2. **Satıcı Apple'dır.** Üyelik App Store üzerinden, uygulama içi satın alma olarak satılır. Ödeme, faturalama, iade ve otomatik yenileme Apple'ın kurallarına ve Apple Medya Hizmetleri Hüküm ve Koşulları'na tabidir. Platform kart bilgisini görmez; üyelik durumunu Apple ve RevenueCat'ten gelen bildirimlerle doğrular. Satın almaya ilişkin belge ve makbuzlar Apple tarafından sağlanır. Android sürümünde üyelik Google Play Faturalandırma ile satılır; ödeme, iade ve otomatik yenileme Google Play'in kurallarına tabidir ve Platform üyelik durumunu Google ve RevenueCat'ten gelen bildirimlerle doğrular.

10.3. **Ödeyen klinik sahibidir.** Üyeliği yalnız klinik sahibi, kendi Apple hesabıyla ve birey olarak satın alır. Üyelik kliniğe aittir ve paketin izin verdiği ölçüde kliniğin bütün ekibine erişim sağlar; ekip üyeleri o klinik için ayrıca ödeme yapmaz. Pro pakette yalnız klinik sahibi erişir. Birden çok klinikte çalışan uzman için üyelik ve ücretsiz plan sınırı her klinikte ayrıdır: kendi bireysel hesabında 3'ten fazla ailesi olan uzman bunun için ayrıca üyelik alır. Leikki Mercek web sürümünde satın alma yapılmaz; iPhone ya da iPad'deki Leikki Mercek'te alınan üyelik, uzman hesabına bağlı olduğu için web sürümünde de geçerlidir.

10.4. **Ücretsiz plan.** Her klinik ücretsiz planla açılır; ödeme bilgisi istenmez. Ücretsiz planda Leikki Mercek'in bütün özellikleri açıktır; sınır, klinikte paylaşımı süren **3 (üç) aile**dir. Aynı ailenin birden çok çocuğu tek aile sayılır; ekip hesabında sınır uzman başına değil, bütün kliniğin toplamıdır. Klinikte 3 aile varken yeni aile daveti gönderilemez; 4. aile için ücretli pakete (Pro ya da Klinik) geçilir. Ücretsiz planda hiçbir ücret alınmaz.

10.5. **Otomatik yenileme ve iptal.** App Store üyelikleri, iptal edilmedikçe her dönem sonunda aynı süre için otomatik yenilenir ve ücret Apple hesabına yansıtılır. Klinik sahibi üyeliğini her zaman Apple hesabının abonelik ayarlarından (iPhone/iPad: Ayarlar › Apple hesabı › Abonelikler) iptal edebilir; yenilemenin durması için iptalin Apple'ın belirlediği süre içinde (bugün dönem bitiminden en az 24 saat önce) yapılması gerekir. İptal, ödenmiş dönemin sonunda geçerli olur. Android sürümünde iptal Google Play'deki abonelik ayarlarından yapılır. Leikki Mercek hesabını silmek üyeliği kendiliğinden iptal etmez. Kendiliğinden yenilenecek yıllık üyeliklerde Platform, yenilemeden önce klinik sahibinin Leikki Mercek'e kayıtlı e-posta adresine planı, yenileme tarihini, biliniyorsa son olağan dönemde ödenen tutarı (bilinmiyorsa mağazadaki abonelik sayfasının yolunu) ve iptal ile plan değiştirme yolunu bildiren bir bilgi e-postası gönderir. Bu e-posta bilgi içindir: yenileme için ayrıca onay istenmez, e-postada tanıtım ya da teklif yer almaz. Yenilemede alınacak tutarı mağaza belirler.

10.6. **Elle tanımlanan üyelik ve ek erişim.** Platform; pilot çalışma, kurumsal anlaşma ya da benzeri durumlarda kliniğe yönetim paneli üzerinden süreli üyelik tanımlayabilir. Bu üyeliğin koşulları ve süresi uzmana ayrıca yazılı olarak bildirilir. Platform, kendi takdiriyle bir kliniğe süreli ek erişim de tanıyabilir; bu sürede kliniğin bütün aileleri açıktır. Süre sonunda ücretli pakete geçilmezse klinik madde 10.7'ye göre ücretsiz plana döner.

10.7. **Üyelik bitince.** Bir klinikte ücretli paketin ya da elle tanımlanan üyeliğin süresi biterse klinik ücretsiz plana döner. Paylaşımı süren aileler arasından klinikle ilk bağlanan 3 aile açık kalır; öteki aileler kilitlenir (madde 10.12). Veriler silinmez; madde 14.4'e göre saklanır ve ücretli paket alınınca bütün aileler kaldığı yerden yeniden açılır. Pro paketi biten klinikte ekip üyelerinin erişimi kapalıdır.

10.8. **Fiyat değişikliği.** Platform paket fiyatlarını değiştirebilir. Değişiklik mevcut üyelere Apple'ın kurallarına uygun olarak önceden bildirilir ve bir sonraki yenileme döneminden itibaren uygulanır; kabul etmeyen klinik sahibi üyeliğini iptal edebilir.

10.9. **İade.** İade talepleri Apple'ın iade süreci üzerinden yapılır ve Apple'ın kararına tabidir. Mevzuatın tanıdığı haklar saklıdır.

10.10. **Ailelere tanınan avantajlar.** Platform, etkin üyeliği olan kliniklere bağlı ailelere Leikki Ebeveyn'de ek özellikler sunabilir. Bu avantajlar Platformun takdirindedir, değiştirilebilir ve uzman bakımından bu sözleşmeden doğan bir hak oluşturmaz.

10.11. **İndirim teklifleri.** Platform zaman zaman indirim teklif edebilir. Teklifi kabul etmek zorunlu değildir; teklifi reddetme seçeneği teklif kadar görünür olur, hiçbir seçenek önceden seçili gelmez ve iptal yolu her zaman açıktır (madde 10.5).

10.12. **Kilitli aile.** Ücretsiz planda 3'ten fazla aile klinikle bağlı olabilir (ör. önceden gönderilmiş bir davetle, ailenin kendi bağlantı koduyla ya da ücretli paket bitince). Bu durumda klinikle ilk bağlanan 3 aile açıktır; ötekiler kilitlidir. Kilitli ailenin verisi silinmez ve paylaşım sürer, ancak klinikteki uzmanlar o ailenin aile verisini ve o aile için tutulan uzman kayıtlarını göremez ve o aileden gelen olaylar uzmana bildirim olarak gitmez; Leikki Mercek kilitli aileyi yalnız çocuğun adı ve bağlanma tarihiyle gösterir. Açık ailelerden biri paylaşımı sonlandırırsa sıradaki kilitli aile kendiliğinden açılır. Ücretli paket alınınca bütün aileler hemen açılır.

## 11. Kabul edilemez kullanım

11.1. Uzman Leikki Mercek'i şu amaçlarla kullanamaz:
   - a) tanımadığı ya da hizmet vermediği kişilere davet göndermek; davet özelliğini toplu, istenmeyen ya da reklam ve pazarlama amaçlı ileti için kullanmak;
   - b) başkası adına hesap açmak; sahip olmadığı bir unvanı, belgeyi ya da yetkiyi beyan etmek; hesabını ya da koltuğunu başkasıyla paylaşmak;
   - c) çocukla Leikki üzerinden doğrudan iletişim kurmaya çalışmak; ebeveynden çocuğun oyun giriş kodunu ya da QR'ını istemek; çocuğun cihazına bağlanmaya çalışmak;
   - ç) davet formuna, notlara ya da diğer serbest metin alanlarına gereksiz kimlik bilgisi, üçüncü kişilere ait bilgi ya da davette sağlık bilgisi yazmak;
   - d) yetkisi olmayan verilere erişmeye çalışmak; güvenlik önlemlerini aşmaya çalışmak; izinsiz güvenlik testi yapmak; yazılımı tersine mühendislikle çözmek; otomatik araçlarla veri çekmek ya da sisteme olağan dışı yük bindirmek;
   - e) şablonları ya da yazılımı toplu kopyalayarak başka bir ürün veya ticari amaç için kullanmak;
   - f) hukuka, kişilik haklarına ya da çocuğun üstün yararına aykırı içerik girmek;
   - g) Leikki'yi tanı veya tedavi hizmeti olarak tanıtmak; Leikki adını ve markalarını izinsiz kullanmak; Leikki tarafından doğrulanmış ya da onaylanmış uzman olduğunu ileri sürmek.

11.2. Aykırılık hâlinde Platform, aykırılığın ağırlığına göre uyarabilir, ilgili özelliği kısıtlayabilir, hesabı askıya alabilir ya da sözleşmeyi madde 14.3 uyarınca feshedebilir. Aileleri, çocukları ya da sistemi korumak için gerekiyorsa bu önlemler önceden bildirim yapılmadan alınabilir; bu durumda uzmana gerekçe en kısa sürede bildirilir. Uzman `destek@leikki.com.tr` adresinden itiraz edebilir.

## 12. Fikri mülkiyet

12.1. **Platformun hakları.** Leikki Mercek, Leikki Ebeveyn ve Leikki Oyun yazılımları, arayüzleri, markaları, şablonları (adım şablonları, hazır rutinler, rapor biçimleri) ve Platformun hazırladığı metinler Platforma ya da lisans verenlerine aittir. Platform, uzmana sözleşme süresince Leikki Mercek'i mesleki hizmeti için kullanma hakkını münhasır olmayan, devredilemeyen ve alt lisans verilemeyen biçimde tanır. Şablonların ve içeriklerin dayandığı kaynaklardaki üçüncü kişi hakları saklıdır. Uzman, Leikki Mercek'ten hukuka uygun olarak aldığı rapor ve ilerleme notu çıktılarını, geçerli bir işleme sebebi ve mesleki saklama yükümlülüğü sürdüğü ölçüde sözleşme sona erdikten sonra da kendi mesleki kayıtlarında kullanabilir. Bu izin Leikki'ye ait şablonların ayrıca çoğaltılmasını, dağıtılmasını ya da satılmasını kapsamaz.

12.2. **Uzmanın hakları.** Uzmanın uzman kayıtlarına yazdığı özgün içerik (notlar, hedef tanımları, değerlendirmeler, önerilerdeki özgün metinler) uzmana ya da aralarındaki ilişkiye göre kliniğe aittir. Uzman bir şablonu ya da içeriği uyarladığında şablonun ya da içeriğin kendisi Platformun kalır; uzmanın eklediği özgün kısım uzmanın olur.

12.3. **Platforma verilen sınırlı izin.** Uzman, kendi içeriğini yalnız hizmetin sunulması için (saklama, yedekleme, uzmana ve yetkili ekibine gösterme, aileye gönderilen kısmı aileye gösterme, madde 9 uyarınca sonraki uzmana açma) sözleşme ve saklama süresiyle sınırlı, ücretsiz kullanma izni verir. Platform bu içeriği pazarlamada, reklamda ya da yapay zekâ modeli eğitiminde kullanmaz.

12.4. **Aile verisi** aileye aittir; uzmanın bu veriyi yalnız paylaşım sürdükçe okuma yetkisi vardır.

12.5. **Geri bildirim.** Uzmanın ürüne ilişkin önerileri Platform tarafından ayrıca bir bedel ödenmeden kullanılabilir; bu, uzmanın uzman kayıtlarını kapsamaz.

## 13. Kişisel veriler ve Platforma verilen yetkiler

13.1. **Uzmanın kendi verileri** Uzman Aydınlatma Metni'nde ([Leikki Mercek Uzman Aydınlatma Metni](/yasal/aydinlatma-uzman)) anlatıldığı şekilde işlenir.

13.2. **Uzman kayıtları** bakımından Uzman (klinik) veri sorumlusu, Platform veri işleyendir; tarafların rolleri ve yükümlülükleri **Veri İşleme Eki**'nde düzenlenir.

13.3. **Aile verisi** uzmana ebeveynin açık rızasıyla gösterilir. Uzman, bu verileri görmeye başladığı andan itibaren kendi kullanımı (ör. kendi mesleki kaydına geçirmesi, rapor yazdırması ya da ilerleme notu alması) bakımından KVKK'dan doğan yükümlülüklerine, özellikle veri güvenliği yükümlülüğüne (md. 12) uyar.

13.4. **Uzmanın Platforma verdiği yetkiler.** Uzman, sözleşmenin ifası kapsamında Platforma şu yetkileri verir:
   - a) girdiği kayıtların ebeveynin izniyle Leikki Ebeveyn'de gösterilmesi; ebeveyn izin verirse adı gizlenerek sonraki uzmana salt okunur açılması (madde 9);
   - b) karşılama anketindeki yanıtlarının kimliksiz toplamlar hâlinde ürün geliştirmede kullanılması;
   - c) verilerinin, hizmetin sunulması için gereken ölçüde, Platformun adına ve talimatıyla çalışan hizmet sağlayıcılara (Ek-2) aktarılması ve bu sağlayıcıların sunucuları yurt dışındaysa sağlayıcıların veri işleme sözleşmelerindeki güvencelere dayanılarak aktarılması (Kurul'un yeterlilik kararı ya da imzalanmış standart sözleşme bulunduğunda ona dayanılır ve standart sözleşme 5 iş günü içinde Kurul'a bildirilir);
   - ç) Platformun yetkili ekip üyelerinin yalnız destek, güvenlik ve kötüye kullanım incelemesi, üyelik ve ödeme sorunları ile kanuni yükümlülükler için, iki adımlı girişle, gerekçe yazarak ve her erişimi değiştirilemez denetim kaydına geçirerek hesap bilgilerine ve kullanım kayıtlarına erişmesi; ayrıca Uzmanın bu sözleşmeyle verdiği talimatla, Uzmanın ya da ailenin destek talebini çözmek, hizmetin düzgün çalışması için bildirilen ya da sistemin bulduğu bir hatayı gidermek, güvenlik ya da kötüye kullanım incelemesi ve kanuni yükümlülük için, en yetkili rolün gerekçe yazarak aileye gönderilmiş raporların ailenin kayıtlarından üretilen kısmına bakması ve her açılışın silinemez kayda geçmesi (Veri İşleme Eki 6.1-f; rapor değiştirilmez; Uzmanın notları, seans kayıtları ve rapora yazdığı not ekip ekranlarında gösterilmez, Platform bunları açmaz ve düzeltmez);
   - d) kişisel içerik barındırmayan kullanım kayıtlarının hizmetin işleyişini ölçmek, hataları bulmak ve ürünü geliştirmek için işlenmesi;
   - e) yetkili mercilerin usulüne uygun talebi hâlinde verilerin talep kapsamıyla sınırlı olarak aktarılması (kanunen yasak değilse uzman bilgilendirilir);
   - f) Platformun işini devretmesi ya da Leikki'yi bir başkasına devretmesi hâlinde verilerin aynı amaçlarla ve aynı koruma düzeyiyle devralana aktarılması (uzman önceden bilgilendirilir, hesabını silme hakkı saklıdır).
   Bu yetkiler açık rıza değildir; hangi işlemenin hangi hukuki sebebe dayandığı Uzman Aydınlatma Metni'nde yazılıdır.

13.5. **Ticari bilgilerin gizliliği.** Platform, uzmanın kliniğine ilişkin bilgileri (ör. aile sayısı, davet ve kullanım istatistikleri) gizli tutar; yalnız kimliksiz toplamlar hâlinde ve hizmetin işleyişini ölçmek için kullanır.

## 14. Süre, sona erme, kayıtların çıktısı ve silinmesi

14.1. **Süre.** Sözleşme belirsiz sürelidir; uzman hesabını silene ya da sözleşme feshedilene kadar sürer. Ücretli üyelik dönemleri madde 10'a tabidir.

14.2. **Uzmanın feshi.** Uzman sözleşmeyi her zaman Leikki Mercek'teki "Hesabı sil" (Hesap › Hesabı sil) ile sona erdirebilir. Hesap silindiğinde bu sözleşme sona erer. Tek kişilik klinikte klinik de silinir; ekipte klinik sahibiyse sahiplik ekipteki en eski üyeye geçer, ekip üyesiyse yalnız kendi hesabı silinir. Uygulamaya giremiyorsa hesabının silinmesini uygulamayı açmadan da isteyebilir: kayıtlı e-posta adresinden `destek@leikki.com.tr` adresine yazar (konu: "KVKK başvurusu: hesap silme") ya da `https://leikki.com.tr/destek` sayfasındaki destek formunda "Kişisel veriler (KVKK)" konusunu seçer; Platform talebi, kayıtlı adrese gönderdiği doğrulama iletisi onaylandığında işleme alır, hesabı en geç 30 gün içinde siler ve sonucu aynı adrese bildirir. Uygulamayı cihazdan kaldırmak hesabı silmez. Üyeliğin iptali madde 10.5'e göre Apple (Android sürümünde Google Play) hesabından ayrıca yapılır.

14.3. **Platformun feshi.** Platform;
   - a) madde 5 ya da 11'e ağır ya da tekrarlanan aykırılık, kanuni zorunluluk veya ailelerin ya da çocukların korunması gibi haklı bir sebeple derhal,
   - b) haklı sebep olmaksızın en az 30 gün önceden bildirimle
   sözleşmeyi feshedebilir. (b) hâlinde ve Platformun Leikki Mercek hizmetini tümüyle sona erdirmesi hâlinde bildirim süresi en az 90 gün olur; Uzman bu süre içinde madde 14.5'teki araçlarla kayıtlarının çıktısını alabilir.

14.4. **Üyeliği sona eren klinikte saklama.** Üyelik bittikten sonra uzman kayıtları silinmez; klinik ya da Uzmanın hesabı silinene kadar saklanır. Bu sürede kilitli ailelere ait kayıtlara erişim kapalıdır (madde 10.7, 10.12); üyelik yenilenince erişim kaldığı yerden açılır. Uzmanın hesap bilgileri hesap silinene kadar kalır.

14.5. **Kayıtların çıktısı.** Uzman, sözleşme sona ermeden ya da hesabını silmeden önce Leikki Mercek'in sunduğu araçlarla (yazdırılabilir ya da PDF olarak kaydedilebilir rapor, ilerleme notu ve notların dökümü) kayıtlarının çıktısını alabilir. Bu araçlar bir kolaylıktır; Platform ayrıca bir arşiv ya da dışa aktarma hizmeti taahhüt etmez. Saklaması gereken kayıtları kendi sisteminde saklamak Uzmanın yükümlülüğüdür (madde 6.4). Bu çıktılar aile verisinden özet içerebilir; bunlar bakımından madde 6.3 ve 13.3 uygulanır. Uzmanın kendi kişisel verilerine ilişkin kanuni hakları (Uzman Aydınlatma Metni) saklıdır.

14.6. **Silme.** Hesap silindiğinde veriler madde 4.5'e göre derhal silinir; yedeklerden silinme Veri İşleme Eki'ndeki süre içinde tamamlanır. Kanunen saklanması gereken kayıtlar (ör. ödeme kayıtları) ve değiştirilemez denetim kaydı, kişiyi doğrudan tanımlayan bilgi (e-posta) çıkarılarak saklama süresince tutulur.

14.7. **Sona ermeden sonra devam eden hükümler.** Madde 6.3, 9.7, 12, 14.5–14.6, 15, 19 ve 20 sözleşme sona erdikten sonra da uygulanır.

## 15. Sorumluluk ve sınırları

15.1. **Platformun yükümlülükleri.** Platform hizmeti makul özenle sunar ve kişisel verilerin güvenliği için KVKK md. 12'deki teknik ve idari tedbirleri alır (Veri İşleme Eki, Ek-A). Veri güvenliği yükümlülüğü sözleşmeyle uzmana devredilmez.

15.2. **Platformun sorumlu olmadığı hâller.** Kanunun izin verdiği ölçüde Platform;
   - a) uzmanın mesleki kararlarından, uzman kayıtlarının içeriğinden ve bunların sonuçlarından,
   - b) ebeveynin ya da çocuğun girdiği bilgilerin doğruluğundan,
   - c) ebeveynin paylaşımı durdurması, rızasını geri alması ya da hesabını silmesi sonucu uzmanın erişimini kaybetmesinden,
   - ç) uzmanın şifresinin, cihazının ya da yazdırdığı ve indirdiği belgelerin güvenliğinin sağlanmamasından,
   - d) Apple, App Store ya da ödeme süreçlerinden kaynaklanan sorunlardan,
   - e) uzmanın serbest metne yazdığı ve otomatik gizlemenin yakalayamadığı kimlik bilgilerinden,
   - f) mücbir sebeplerden (doğal afet, salgın, savaş, genel internet ya da enerji kesintisi, hizmet sağlayıcının elinde olmayan kesintisi, resmî makam kararı gibi)
   doğan zararlardan sorumlu değildir.

15.3. **Sorumluluğun sınırı.** Leikki'nin sorumluluğu, yasanın izin verdiği en geniş ölçüde, doğrudan zararlarla ve son 12 ayda ödenen ücretle sınırlıdır. Kast, ağır kusur ve tüketicinin vazgeçilemez hakları saklıdır. "Son 12 ayda ödenen ücret", zarara yol açan olaydan önceki 12 ay içinde klinik sahibinin o klinik için ödediği üyelik bedelidir. Platform, hafif kusuruyla sebep olduğu dolaylı zararlardan (kâr kaybı, itibar kaybı, iş kaybı gibi) sorumlu değildir.

15.4. **Sınırın uygulanmadığı hâller.** Madde 15.2 ve 15.3'teki sınırlar; Platformun kastı ya da ağır kusuru (TBK md. 115), kişilerin hayatına ve vücut bütünlüğüne gelen zararlar, kişisel verilerin korunmasına ilişkin kanunen sınırlanamayan sorumluluklar ve kanunen sınırlanamayan diğer hâller bakımından uygulanmaz.

15.5. **Uzmanın tazmin yükümlülüğü.** Uzman; gerçeğe aykırı beyanı (madde 5), hukuka aykırı davet ya da veri girişi (madde 7), mesleki kusuru (madde 6) ya da kabul edilemez kullanımı (madde 11) nedeniyle ailelerin, çocukların, yetkili makamların ya da diğer üçüncü kişilerin Platforma yönelttiği talepler sonucu Platformun uğradığı zararı, kusuru oranında tazmin eder. Platform böyle bir talebi uzmana gecikmeksizin bildirir ve savunmaya katılmasına imkân tanır.

## 16. Sözleşmenin değişmesi ve yeniden onay

16.1. **Esaslı değişiklik.** Uzmanın hak ve yükümlülüklerini, kişisel verilerin işlenmesini ya da ücreti etkileyen değişiklikler, yürürlüğe girmeden en az 30 gün önce uygulama içinde ve kayıtlı e-postaya bildirilir. Yeni sürüm, uzmanın Leikki Mercek açılışında **yeniden onayıyla** yürürlüğe girer. Uzman yeni sürümü onaylamazsa Leikki Mercek'i kullanamaz ancak kayıtlarının çıktısını alma (madde 14.5) ve hesabını silme hakkı saklıdır; bu süre içinde veriler silinmez.

16.2. **Esaslı olmayan değişiklik.** Yalnız uzmanın lehine olan, maddi hataları düzelten ya da uzmana yeni bir yükümlülük, ücret ya da hak kaybı getirmeyen isteğe bağlı bir özelliği tanıtan değişiklikler uygulama içi bildirimle yürürlüğe girer. Kanunen kabul gerektiren değişikliklerde ayrıca onay alınır.

16.3. **Kanuni zorunluluk.** Mevzuat değişikliği ya da yetkili makam kararı gerektiriyorsa daha kısa bir süre uygulanabilir; gerekçe bildirimde yazılır.

16.4. **Sürüm kaydı.** Her sürüm anahtarı ve sürüm numarasıyla yayımlanır; uzmanın hangi sürümü ne zaman onayladığı kaydedilir. Alt işleyen değişiklikleri Veri İşleme Eki'ndeki usule tabidir.

## 17. Bildirimler ve iletişim

Platform uzmana uygulama içi bildirimle ve kayıtlı e-posta adresine yazar. Platform şu an tanıtım ve kampanya iletisi göndermez; başlarsa bunu yalnız Uzmanın ayrı izniyle yapar, izin kapalı başlar ve Uzman istediği an kapatır. İzin verilirse iletiler kanunun öngördüğü kayıt sistemi (İYS) üzerinden ve her birinde ücretsiz ret yoluyla gönderilir. Hizmetle ilgili bildirimler ve e-postalar (hesap, üyelik, güvenlik, aile paylaşımı) bu izne bağlı değildir. Telefonla (SMS) doğrulama bugün yoktur; açılırsa telefon numarasının nasıl işleneceği önceden ayrıca bildirilir. Uzman Platforma bütün konularda (kişisel veri başvuruları, itirazlar ve ödeme soruları dahil) `destek@leikki.com.tr` ve 1.1'deki adres (yazılı bildirim) üzerinden ulaşır; KVKK başvurusunda konu satırına "KVKK başvurusu" yazılması istenebilir. Uzman, e-posta adresini güncel tutmakla yükümlüdür.

## 18. Devir

Uzman bu sözleşmeden doğan hak ve yükümlülüklerini Platformun yazılı onayı olmadan devredemez. Platform, işini ya da Leikki'yi bir başkasına devretmesi hâlinde sözleşmeyi devralan tarafa devredebilir; uzmanı önceden bilgilendirir ve uzmanın hesabını silme hakkı saklıdır.

## 19. Uygulanacak hukuk, uyuşmazlıklar ve delil

19.1. Bu sözleşmeye Türkiye Cumhuriyeti hukuku uygulanır.

19.2. Uyuşmazlıklarda yetkili mahkeme ve icra daireleri, Hukuk Muhakemeleri Kanunu'nun genel hükümlerine göre belirlenir. Taraflar tacir ya da kamu tüzel kişisi ise İşleten'in 1.1'deki adresinin bulunduğu yer mahkemeleri ve icra daireleri yetkilidir (HMK md. 17). Kanunen zorunlu arabuluculuk hükümleri saklıdır.

19.3. Platformun elektronik kayıtları (onay kayıtları, denetim kaydı, sistem kayıtları) uyuşmazlıklarda delil olarak kullanılabilir (HMK md. 193); karşı ispat hakkı saklıdır.

## 20. Çeşitli

20.1. **Bölünebilirlik.** Bu sözleşmenin bir hükmü geçersiz sayılırsa diğer hükümler geçerliliğini korur; geçersiz hüküm, amacına en yakın geçerli hükümle yorumlanır.

20.2. **Bütünlük.** Bu sözleşme ve ekleri, Leikki Mercek kullanımına ilişkin taraflar arasındaki anlaşmanın tamamıdır. Elle tanımlanan üyelik (madde 10.6) için yapılan yazılı anlaşma, o üyeliğe özgü konularda bu sözleşmeden önce gelir.

20.3. **Haktan feragat sayılmama.** Platformun bir hakkını kullanmaması ya da geç kullanması, o haktan feragat ettiği anlamına gelmez.

20.4. **Dil.** Sözleşmenin Türkçe metni esastır.

---

## Ek-1 ve Ek-2

- **Ek-1:** Veri İşleme Eki — [Veri İşleme Eki (Leikki Mercek Uzman Hizmet Sözleşmesi, Ek-1)](/yasal/veri-isleme-eki) (anahtar [Veri İşleme Eki (Leikki Mercek Uzman Hizmet Sözleşmesi, Ek-1)](/yasal/veri-isleme-eki)).
- **Ek-2:** Alt işleyenler listesi — [Hizmet Sağlayıcılar (Alt İşleyenler) Listesi](/yasal/alt-isleyenler).

## Ek-3: Leikki Mercek'teki kısa bilgilendirme metinleri

Leikki Mercek ekranlarında yalnız aşağıdaki kısa metinler ve geri alınamaz işlemlerden önceki uyarılar (paylaşımı sonlandırma, rapor gönderme, ekipten çıkarma ya da ayrılma) bulunur; paylaşım, davet, öneri, rapor, hesap türleri ve KVKK başvurusuyla ilgili öteki bilgiler ekranda tekrarlanmaz, bu sözleşmede (3.4-a, 3.5, 4.2, 7.1, 7.3, 7.6) ve Uzman Aydınlatma Metni'ndedir (Oguz kararı 24 Aralık 2026). Bu metinler sözleşmenin yorumunda dikkate alınır. Uygulama dili "sen" hitabıdır.

| Yer | Metin |
|---|---|
| Kayıt ekranı (onay kutusu; işaretlenmeden "Kayıt ol" açılmaz) | ☐ "Hizmet Sözleşmesi ve Veri İşleme Eki'ni kabul ediyorum. Aydınlatma · Gizlilik" — tek satır; "Aydınlatma" (Uzman Aydınlatma Metni) ve "Gizlilik" bağlantıdır, kutuya bağlı değildir. Kutunun üstünde kısa bilgi (madde 6.4-a): "Aile paylaşımı bitirirse yeni kayıt göremezsin; aile hesabını ya da çocuğu silerse o aileye ait notların ve kayıtların 30 gün salt okunur kalır, sonra silinir. Saklaman gereken kayıtları raporla, ilerleme notuyla ya da notlarının dökümüyle kendin al." |
| Dışa aktarılan belgeler: rapor, ilerleme notu (alt satır) | "Ailenin uygulamada bıraktığı kayıtların özetidir; tanı ya da değerlendirme değildir." (Ekranlarda sınır uyarısı gösterilmez; 3.4-a.) |
| Devralınan kayıtlar | "Önceki uzman 1 · Mart 2026 – Ekim 2026 · ebeveynin izniyle, yalnız okuma" |
| Üyelik ekranı (satın alma düğmesinin yakınında) | Paket adı, dönem, KDV dahil fiyat; "Kendiliğinden yenilenir; Apple hesabından istediğin zaman iptal edebilirsin." + Kullanım Koşulları (Apple EULA), Uzman Hizmet Sözleşmesi ve Gizlilik Politikası bağlantıları. Yenileme ve iptalin ayrıntısı 10.5'te ve Apple'ın satın alma ekranındadır. |
| Hesabı sil (onaydan önce) | Tek kişilik klinikte: kliniğin ve içindeki her şeyin (paylaşımlar, notlar, davranış hedefleri, değerlendirmeler, rutin ve adım önerileri, hedef davranışlar, davetler, üyelik kaydı) silineceği; ailelerin Leikki'deki kendi verilerinin silinmeyeceği, yalnız uzmanla paylaşımlarının biteceği; "Saklaman gereken kayıtları önce yazdır."; App Store üyeliğinin Apple Ayarlar'dan ayrıca kapatılacağı. Ekipte sahip ya da üye için: klinik ve kayıtları klinikte kalır, yalnız kendi hesabı silinir. |

---
$md$)
on conflict (key, version) do update set title = excluded.title, apps = excluded.apps,
  requires_acceptance = excluded.requires_acceptance, body_md = excluded.body_md, body_tpl = null
where public.legal_documents.status = 'draft';

insert into public.legal_documents (key, version, title, apps, requires_acceptance, body_md)
values ('veri-isleme-eki', 'v5', 'Veri İşleme Eki (Leikki Mercek Uzman Hizmet Sözleşmesi, Ek-1)', '{clinic}', true, $md$# Veri İşleme Eki (Leikki Mercek Uzman Hizmet Sözleşmesi, Ek-1)

## Kısaca

- **Roller:** Ailelerle çalışırken Leikki Mercek'e girdiğiniz kayıtlarda (notlar, hedefler, değerlendirmeler, rutin ve adım önerileri, hedef davranışlar, seans kayıtları, davet bilgileri) **kliniğiniz veri sorumlusu**, **Platform veri işleyen**dir. Bu kayıtları kendi beyanınızla ve kendi sorumluluğunuzda girersiniz; Leikki içeriği denetlemez, doğrulamaz, sorumluluk ve yükümlülük üstlenmez.
- **Yalnız talimatla:** Platform bu kayıtları yalnız sizin talimatınızla ve hizmeti sunmak için işler; satmaz, reklamda ya da yapay zekâ eğitiminde kullanmaz.
- **Önceden verdiğiniz talimatlar:** aileye gönderdiğiniz kısmı aileye göstermek, sizin adınıza davet e-postası göndermek, ebeveyn açıkça izin verirse kayıtlarınızı adınız gizlenerek sonraki uzmana salt okunur açmak, ebeveyn hesabını silince ilgili kayıtları silmek.
- **Özel nitelikli veri içerebilecek alanlar korunur:** serbest metin alanlarına tanı, ilaç ya da başkasına ait sağlık bilgisi yazılmaması istenir.
- **Güvenlik:** gizlilik taahhüdü vermiş, rolle sınırlı, iki adımlı girişli ekip; satır düzeyi güvenlik, şifreli bağlantı, silinemez denetim kaydı; uzmanların çocuk kayıtlarını açması, dışa aktarması ve değiştirmesi silinemez erişim kaydına yazılır; Leikki Mercek kullanılmadığında kilitlenir. Leikki Mercek'te iki adımlı doğrulama isteğe bağlıdır; Hesap › Güvenlik'ten açmanızı öneririz (Ek-A).
- **Alt işleyenler:** güncel liste yayımlanır; değişiklikten önce bildirilir, itiraz edebilirsiniz.
- **Yurt dışı:** alt işleyenlerin veri işleme sözleşmelerindeki güvenceler; yeterlilik kararı ya da imzalanmış Kurul standart sözleşmesi bulunduğunda ona dayanılır ve standart sözleşme 5 iş günü içinde Kurul'a bildirilir (9.2).
- **İhlal:** öğrendiğimizde gecikmeksizin ve her durumda en geç 24 saat içinde size bildiririz; Kurul'a 72 saat içindeki bildiriminizde size yardım ederiz.
- **Sona erince:** kayıtlarınızın çıktısını Leikki Mercek'in araçlarıyla alabilirsiniz; hesabınız ya da sözleşme sona erince kayıtlar silinir. Ücretli paket bitince kayıtlar silinmez; klinik ücretsiz plana döner, ilk bağlanan 3 aile dışındaki ailelerin kayıtlarına erişim kapanır. Leikki arşiv ya da dışa aktarma hizmeti taahhüt etmez.

---

## 1. Taraflar, konu ve öncelik

1.1. Bu Ek, Leikki Mercek Uzman Hizmet Sözleşmesi'nin ("Sözleşme") ayrılmaz parçasıdır ve Sözleşme'nin onaylanmasıyla birlikte kabul edilir. Sözleşme'de tanımlanan terimler (ör. Aile, Aile verisi, Uzman kayıtları) bu Ek'te aynı anlamda kullanılır.

1.2. Taraflar:
   - a) **Veri sorumlusu:** Uzmanın çalıştığı klinik. Kliniğin tüzel kişiliği ya da ayrı bir işletmesi varsa o; yoksa klinik sahibi uzman. Tek kişilik klinikte ve uzmanın bireysel hesabında uzmanın kendisi. Ekip üyeleri, veri sorumlusunun yetkisiyle ve onun adına hareket eden kişilerdir. Bu Ek'te kısaca "**Uzman**" denir.
   - b) **Veri işleyen:** İşleten (kimlik ve adres: Uzman Hizmet Sözleşmesi 1.1 ve Gizlilik Politikası 1. bölüm). "Leikki" ya da "Platform": İşleten tarafından işletilen uygulamaların (Leikki Ebeveyn, Leikki Oyun, Leikki Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer. Bu Ek'te Platforma yüklenen hak ve yükümlülükler, veri işleyen olarak onu işleten kişiye aittir.

1.3. Kişisel verilere ilişkin konularda bu Ek ile Sözleşme arasında çelişki olursa bu Ek uygulanır.

## 2. Roller ve kapsam

2.1. **Uzman kayıtları.** Uzmanın Leikki Mercek'e girdiği uzman kayıtları (madde 4.2) bakımından Uzman veri sorumlusu, Platform veri işleyendir. Platform bu kayıtları Uzman adına, bu Ek'teki talimatlar çerçevesinde işler. Uzman girdiği her kaydı kendi beyanıyla ve kendi sorumluluğunda girer; Leikki bu içeriği denetlemez, doğrulamaz ve bunun için bir sorumluluk ya da yükümlülük üstlenmez (Sözleşme md. 6.1).

2.2. **Kapsam dışında kalanlar.** Bu Ek aşağıdakileri kapsamaz:
   - a) **Uzmanın kendi hesap verisi** (ad, unvan, e-posta, çalıştığı klinikler, üyelik, anket, kullanım kayıtları): Platform veri sorumlusudur; Uzman Aydınlatma Metni'ne tabidir.
   - b) **Aile verisi** (ebeveynin ve çocuğun Leikki Ebeveyn ve Leikki Oyun'da oluşturduğu rutinler ve adımlar, atamalar, tamamlamalar, "Yapamam" nedenleri, ebeveyn notları, davranış kayıtları ve ses kayıtları, bildirilen davranış olayları, randevulara verilen yanıtlar, çocuğun profil bilgileri, ebeveyn adları): Platform Leikki Ebeveyn ve Leikki Oyun için veri sorumlusudur. Uzman bu verileri ebeveynin açık rızasıyla ve paylaşım sürdükçe görür; gördüğü veriyi kendi mesleki kaydına geçirmesi ya da rapor ya da ilerleme notu olarak alması bakımından kendisi ayrı veri sorumlusudur.

2.3. **Platformun kendi amaçlarıyla sınırlı işleme.** Platform, uzman kayıtlarının içeriğine bakmadan yalnız sayısal bilgileri (ör. bir klinikte son 30 günde yazılan not, gönderilen öneri sayısı) hizmetin işleyişini ölçmek, destek vermek ve kötüye kullanımı önlemek için kendi meşru menfaatine dayanarak işler; güvenlik ve denetim kayıtlarını ve kanunen tutması gereken kayıtları kendi veri sorumluluğu altında tutar. Bu işleme kimliksizdir ya da uzman kayıtlarının içeriğini kapsamaz. Uzman kayıtlarının içeriğine destek için erişim bu madde kapsamında değildir; yalnız Uzmanın talimatıyla, 6.1-f'ye göre yapılır.

## 3. İşlemenin konusu, niteliği, amacı ve süresi

| | |
|---|---|
| Konu | Leikki Mercek hizmetinin Sözleşme'ye göre sunulması |
| Niteliği | Kaydetme, saklama, yedekleme, düzenleme; Uzmana ve klinik sahibinin yetkilendirdiği ekip üyelerine gösterme; Uzmanın gönderdiği kısmı ilgili ebeveynlere gösterme ve bildirim gönderme; Uzman adına davet e-postası gönderme ve daveti eşleştirme; ebeveynin açık rızasıyla sonraki uzmana salt okunur açma; silme ve imha |
| Amaç | Uzmanın aileyle yürüttüğü mesleki çalışmanın Leikki Mercek üzerinden desteklenmesi |
| Süre | Sözleşme süresince ve madde 13'teki sona erme süreçleri tamamlanana kadar |

## 4. İlgili kişi grupları ve veri kategorileri

4.1. **İlgili kişi grupları:**
   - a) Çocuklar;
   - b) Ebeveynler (veliler ve yasal temsilciler) ve aynı ailedeki diğer ebeveyn;
   - c) Uzman ve klinik ekip üyeleri (kayıtların yazarı ve sorumlusu olarak);
   - ç) Uzmanın serbest metne yazması hâlinde üçüncü kişiler (önerilmez; Sözleşme md. 6.5).

4.2. **Uzman kayıtları (bu Ek'in kapsamı):**

| Kategori | İçerik | Kimin hakkında |
|---|---|---|
| Davet bilgileri | Ebeveynin e-posta adresi; çocuğun adı ya da takma adı ve yaş grubu (yalnız aile onayına kadar); Uzmanın davet notu; davetin ve e-postanın durumu (gönderildi, açıldı, bağlandı, paylaşıldı, süresi doldu, iptal, reddedildi) | Ebeveyn, çocuk |
| Etiket | Uzmanın çocuk için yalnız kliniğin gördüğü kısa adı ya da notu | Çocuk |
| Notlar | Serbest metin (genel ya da bir hedefe bağlı); aile görmez | Çocuk, ebeveyn |
| Hedefler ve değerlendirmeler | Alan, gözlenebilir davranış, ölçüm biçimi, başlangıç ve hedef düzey, süre, evde destek, aileye not, aileye görünürlük; değerlendirme (−2 … +2) ve kısa not (değerlendirmeler aileye görünmez) | Çocuk |
| Rutin ve adım önerileri | Başlık, açıklama, tekrar, hatırlatma saati, ödül, inceleme gerekliliği, ebeveyne not, rutin paketi, bağlı hedef; ailenin kararı ve oluşan rutin ya da adımla bağı | Çocuk, ebeveyn |
| Hedef davranışlar | Hedef davranış, açıklama, stratejiler, durum, kayıt türü, ebeveyn kaydının açık olup olmadığı | Çocuk |
| Seanslar | Randevu (zaman, süre, tür, yer, durum, aileye görünürlük, paket); seans kaydı (katılanlar, gözlem, çalışılan, sonraki adım, gündem; aile görmez); bekleme listesi notu | Çocuk, ebeveyn |
| Klinik içi atamalar | Ailenin sorumlu uzmanı ve erişim açılan ekip üyeleri | Uzman, çocuk |
| Yazar ve zaman bilgisi | Kaydı hangi uzmanın, ne zaman yazdığı | Uzman |

4.3. **Özel nitelikli veri içerebilecek alanlar korunur.** Uzmanın notları, hedefler, değerlendirmeler ve seans kayıtları ile ailenin uzmana açtığı kayıtlar sağlık verisi içerir ya da içerebilir. Platform bunları yalnız veri sorumlusunun belgelenmiş talimatlarıyla, KVKK md. 6/4 ve Kurul'un 31.01.2018 tarihli, 2018/10 sayılı kararındaki önlemlerle işler. Girilen kaydın doğruluğu ve içeriği girene aittir. Serbest metin alanlarına tanı, ilaç ya da başkasına ait sağlık bilgisi yazılmaması istenir; yazılan bilginin sorumluluğu yazandadır. Uzman davet bilgilerine hiçbir sağlık bilgisi yazmaz.

## 5. Uzmanın (veri sorumlusunun) yükümlülükleri

5.1. **Hukuki sebep ve aydınlatma.** Uzman kayıtlarının işlenmesi için gerekli hukuki sebebin bulunması, gerektiğinde açık rızanın alınması ve ilgili kişilerin aydınlatılması Uzmanın yükümlülüğüdür (KVKK md. 5, 6, 10). Ebeveynin Leikki Ebeveyn'de verdiği paylaşım onayı (`uzman-paylasim`) ve önceki uzman kayıtlarına ilişkin açık rızası (`uzman-gecis-v1`) Platformun sistemindeki paylaşımın ve aktarımın dayanağıdır; Uzmanın kendi mesleki kayıtları için aydınlatma ve onam yükümlülüğünü kaldırmaz.

5.2. **Talimatların hukuka uygunluğu.** Uzman, Platforma verdiği talimatların mevzuata ve meslek kurallarına uygun olmasını sağlar.

5.3. **En az veri.** Uzman yalnız mesleki olarak gerekli veriyi girer (Sözleşme md. 6.5 ve 7.2).

5.4. **Ekip ve erişim.** Uzman (klinik sahibi), uzman kayıtlarına yalnız o aileyle çalışması gereken ekip üyelerinin erişmesini sağlar, ekip üyelerine gizlilik yükümlülüğünü bildirir ve ayrılan ekip üyesini derhal ekipten çıkarır.

5.5. **Hesap ve cihaz güvenliği.** Uzman şifresini, Leikki Mercek'e eriştiği cihazları ve yazdırdığı ya da indirdiği belgeleri (rapor, ilerleme notu) korur. Leikki Mercek'te iki adımlı doğrulama isteğe bağlıdır ve Uzman tarafından Hesap › Güvenlik'ten açılır. Kurul'un 2018/10 sayılı kararı özel nitelikli verilere uzaktan erişimde en az iki kademeli kimlik doğrulama istediği için Platform, veri sorumlusu olan Uzmana iki adımlı doğrulamayı açmasını ve kurtarma kodlarını telefonundan ayrı, güvenli bir yerde saklamasını önerir.

5.6. **Başvurular ve bildirimler.** Uzman kayıtlarıyla ilgili ilgili kişi başvurularını yanıtlamak (md. 11, 13), uzman kayıtlarını etkileyen bir veri ihlalini Kurul'a ve ilgililere bildirmek (md. 12/5) ve varsa VERBİS kaydı yükümlülüğü Uzmandadır. Platform bunlarda madde 10 ve 11'deki gibi yardım eder.

## 6. Uzmanın önceden verdiği talimatlar

6.1. Uzman, Sözleşme'yi onaylayarak Platforma aşağıdaki işlemler için yazılı talimat verir:
   - a) **Temel hizmet:** uzman kayıtlarını kaydetmek, saklamak, yedeklemek; Uzmana ve klinik sahibinin yetkilendirdiği ekip üyelerine göstermek.
   - b) **Aileye gösterme:** Uzmanın aileye açık bıraktığı hedefleri, gönderdiği rutin ve adım önerilerini, ebeveyn kaydına açtığı hedef davranışları ve aileye gösterilmesini seçtiği randevuları, paylaşım etkin olduğu sürece ilgili ebeveynlere göstermek ve bunlar için bildirim göndermek. Notlar, hedef değerlendirmeleri ve seans kayıtları aileye gösterilmez.
   - c) **Davet:** Uzmanın girdiği ebeveyn e-posta adresine Uzman adına davet e-postası göndermek (sınırlı sayıda yeniden gönderimle); ebeveyn aynı adresle kayıt olup adresini doğruladığında daveti eşleştirmek; çocuk bilgisini yalnız daveti kendi ailesine bağlamış ebeveyne göstermek; ebeveynin düzelttiği bilgiyi Uzmana bildirmek; davet kullanıldığında, iptal edildiğinde, reddedildiğinde ya da süresi dolduğunda çocuk bilgisini silmek (bağlanmamış davette 3 gün, bağlanmış ama onaylanmamış davette en geç 30 gün).
   - ç) **Sonraki uzmana aktarım:** Ebeveyn çocuğun takibini başka bir uzmana taşıdığında ve açık rıza verdiğinde (`uzman-gecis-v2`; önceki onaylar `uzman-gecis-v1` adıyla geçerli kalır), sona ermiş paylaşımlara ait ve paylaşımın bittiği tarihe kadarki uzman kayıtlarını (notlar, hedefler, haftalık değerlendirmeler, rutin ve adım önerileri ve ailenin kararı) sonraki uzmana **salt okunur** açmak. Bu aktarımda Uzmanın adı, unvanı, kliniği, iletişim ve kimlik bilgileri aktarılmaz; sonraki uzmana yalnız "Önceki uzman n" sıra adı ve dönem (ay) gösterilir; kayıt metinlerinde geçen klinik ve uzman adları ile e-posta ve telefon bilgileri en iyi çabayla gizlenir. Sonraki uzman tablolara doğrudan erişemez, kayıtları değiştiremez ve silemez. Ebeveyn rızasını geri aldığında erişim derhal kapatılır.
   - d) **Ebeveynin kararlarına uyum:** Ebeveyn paylaşımı durdurduğunda Uzmanın o çocuğun aile verisine erişimini derhal kapatmak; ebeveyn hesabını ya da çocuğun profilini sildiğinde o çocuğa bağlı paylaşımı ve uzman kayıtlarını silmek.
   - e) **Hesap silme ve ekipten ayrılma:** Uzman hesabını sildiğinde tek kişilik klinikte bütün uzman kayıtlarını silmek; ekipte başka uzman varsa kayıtları klinikte bırakmak, klinik sahibi hesabını siliyorsa sahipliği en eski üyeye devretmek, ekip üyesi hesabını siliyorsa onun sorumlu olduğu aileleri klinik sahibine bırakmak. Klinik silindiğinde ailenin bildirdiği davranış olaylarını ailede salt okunur bırakmak; hedef davranış tanımını silmek (olayda yalnız davranışın adı kalır). Bir ekip üyesi klinikten ayrıldığında ya da çıkarıldığında kayıtları klinikte bırakmak ve onun o klinikteki erişimini derhal kapatmak.
   - f) **Destek:** Uzmanın talebi üzerine, yalnız o talebi çözmek için ve kayıt altında hesap ve klinik bilgilerine bakmak. Ayrıca Uzman, Platformun en yetkili rolünün; Uzmanın ya da ailenin destek talebini çözmek, hizmetin düzgün çalışması için bildirilen ya da sistemin bulduğu bir hatayı gidermek, güvenlik ya da kötüye kullanım incelemesi ve kanuni yükümlülük için, gerekçe yazarak aileye gönderilmiş raporların ailenin kayıtlarından üretilen kısmını (sayılar, tablolar ve grafikler) görmesine bu Ekle talimat verir. Rapor değiştirilmez. Her açılış silinemez bir kayda geçer ve 3 yıl saklanır; Platform, Uzman istediğinde açılışların listesini (tarih ve neden) verir. Uzmanın notları, seans kayıtları ve rapora yazdığı not ("Uzmanınızın notu") yönetim ekranlarında gösterilmez; Platform bunları açmaz ve düzeltmez. Ailenin isteğiyle uzman kaydı değiştirilmez; böyle bir istek Uzmana iletilir (madde 5.6 ve 11).
   - g) **Üyelik bitince:** Sözleşme md. 10.7, 10.12 ve 14.4'e göre kliniği ücretsiz plana döndürmek ve kilitli ailelerin kayıtlarına erişimi kapatmak; kayıtları silmeden, klinik ya da Uzmanın hesabı silinene kadar tutmak; ücretli paket alınınca erişimi yeniden açmak.
   - ğ) Bu bent kaldırılmıştır (takvim aboneliği Leikki Mercek'ten çıktı).
   - h) **Hizmetin izlenmesi:** hizmetin çalıştığını, hızını ve hatalarını izlemek için uzman kayıtları üzerinde otomatik teknik işlemler yapmak (ör. kaydın yazılıp yazılmadığı, boyutu, işlem süresi, hata kodu). Bu işlemlerde kayıt içeriği hiçbir kişiye gösterilmez, içerikten kişiye bağlı bir sonuç saklanmaz; içerik ürün geliştirme, istatistik ya da yapay zekâ eğitimi için kullanılmaz.

6.2. **Ek talimatlar.** Uzman ek talimatlarını Leikki Mercek'teki ayarlar ve araçlarla ya da yazılı olarak (`destek@leikki.com.tr`) verir. Platform, bir talimatın mevzuata aykırı olduğunu düşünürse bunu Uzmana derhal bildirir ve aykırılık giderilene kadar o talimatı uygulamayabilir.

## 7. Platformun (veri işleyenin) yükümlülükleri

7.1. **Yalnız talimatla işleme.** Platform uzman kayıtlarını yalnız bu Ek'teki ve Uzmanın verdiği talimatlarla işler. Kanun gereği başka bir işleme zorunluysa (ör. yetkili merci talebi), kanunen yasak değilse bunu işlemeden önce Uzmana bildirir.

7.2. **Kendi amaçları için kullanmama.** Platform uzman kayıtlarını satmaz, kiralamaz; reklam, pazarlama, profil çıkarma ya da yapay zekâ modeli eğitimi için kullanmaz; madde 2.3 dışında kendi amaçları için işlemez.

7.3. **Gizlilik taahhüdü olan personel.** Platform uzman kayıtlarına ya da bunları barındıran sistemlere erişebilecek çalışanlarını ve yetkili ekip üyelerini yazılı gizlilik taahhüdüyle bağlar; erişimi rolle (sahip, finans, destek, izleyici) ve işin gerektirdiği ölçüyle sınırlar. Yönetim panelinde iki adımlı doğrulama zorunludur, her değişiklik gerekçe yazılarak yapılır ve silinemez denetim kaydına geçer; not metinleri (6.1-f'deki izin dışında), mesaj içerikleri, fotoğraflar ve ses kayıtları yönetim ekranlarında gösterilmez.

7.4. **Güvenlik tedbirleri.** Platform, KVKK md. 12 ve Kurul'un rehberine uygun olarak Ek-A'daki teknik ve idari tedbirleri alır ve teknolojinin gelişimine göre günceller. Taraflar, KVKK md. 12/2 uyarınca veri işleyenin işlediği veriler bakımından güvenlik tedbirlerinin alınmasından birlikte sorumludur; bu sorumluluk sözleşmeyle kaldırılamaz.

7.5. **Yardım.** Platform; ilgili kişi başvurularının yanıtlanmasında (madde 11), veri ihlali bildiriminde (madde 10) ve Kurul'un sorularının yanıtlanmasında, işlemenin niteliğini ve elindeki bilgileri göz önünde tutarak makul ölçüde yardım eder.

7.6. **Kayıt.** Platform yaptığı işlemlerin ve yetkili ekip erişimlerinin kaydını tutar. Uzmanın ve ekip üyelerinin çocuk kayıtlarını açmasını, dışa aktarmasını ve uzman kayıtlarında yaptığı ekleme, değiştirme ve silmeyi Ek-A'daki uzman erişim kaydına yazar.

## 8. Alt işleyenler

8.1. **Genel yetki.** Uzman, Platformun [Hizmet Sağlayıcılar (Alt İşleyenler) Listesi](/yasal/alt-isleyenler)'de (herkese açık "Alt İşleyenler" sayfası) listelenen alt işleyenleri kullanmasına genel yetki verir. Bugünkü liste özetle:

| Alt işleyen | Uzman kayıtlarıyla ilişkisi | Konum |
|---|---|---|
| Supabase | Veritabanı, kimlik doğrulama, dosya depolama ve sunucu işlevleri; bütün uzman kayıtları burada barındırılır | Frankfurt, Almanya; AB bölgesi |
| Resend | Uzman adına davet e-postası: ebeveynin e-posta adresi ve e-posta içeriği (içerikte çocuğun adı ve Uzmanın notu yoktur) | ABD / AB |
| Apple (APNs) | Uzmana ve ebeveyne gönderilen bildirimlerin iletilmesi; bildirim metni | ABD / AB |
| Google (Firebase Cloud Messaging), yalnız Android sürümünde | Uzmana ve ebeveyne Android cihazda gönderilen bildirimlerin iletilmesi; bildirim jetonu ve bildirim metni (çocuğun adı, öneri başlığı gibi kısa bilgiler; uzman notlarının metni gönderilmez; Firebase Analytics kapalı) | ABD |
| Cloudflare | Yönetim panelinin ve Leikki Mercek web sürümünün sayfalarının barındırılması; uzman kayıtlarının içeriği yönetim panelinde gösterilmez, yalnız sayılar | Küresel |
| Google (Gmail SMTP) — yalnız test dönemi | Test davet e-postaları; canlı kullanımda kullanılmaz | ABD |

Apple (App Store), Android sürümünde Google (Google Play Faturalandırma) ve RevenueCat yalnız üyelik bilgisini işler; uzman kayıtlarına erişmez.

8.2. **Alt işleyen sözleşmeleri.** Platform her alt işleyenle, bu Ek'tekinden daha az koruyucu olmayan veri koruma yükümlülüklerini içeren yazılı bir sözleşme yapar; alt işleyen uzman kayıtlarını bu Ek'te anlatılan korumayla aynı ya da ona eşdeğer bir korumayla işler. Platform, alt işleyenin bu yükümlülüklere aykırılığından Uzmana karşı, yardımcı kişinin fiilinden sorumluluk kuralları (TBK md. 116) çerçevesinde sorumludur.

8.3. **Değişiklik ve itiraz.** Platform yeni bir alt işleyen eklemeden ya da birini değiştirmeden en az 30 gün önce Uzmanı uygulama içinde ve e-postayla bilgilendirir ve listeyi günceller. Uzman bu süre içinde, veri korumaya ilişkin makul bir gerekçeyle yazılı olarak itiraz edebilir. Taraflar iyi niyetle çözüm arar; çözüm bulunamazsa Uzman Sözleşme'yi değişiklik yürürlüğe girmeden önce feshedebilir. Güvenlik gereği ya da bir alt işleyenin hizmetini aniden durdurması gibi acil hâllerde daha kısa süre uygulanabilir; gerekçe bildirimde yazılır.

## 9. Yurt dışına aktarım

9.1. Alt işleyenlerin sunucuları yurt dışında bulunabilir (madde 8.1). Uzman, uzman kayıtlarının bu sunuculara aşağıdaki güvencelerle aktarılması için Platforma talimat ve yetki verir.

9.2. Platform aktarımda her alt işleyenin veri işleme sözleşmesindeki güvencelere dayanır; sözleşmelerin bağlantıları Hizmet Sağlayıcılar listesindedir. Aktarılan ülke için Kurul'un yeterlilik kararı ya da alt işleyenle imzalanmış Kurul standart sözleşmesi (veri işleyenden veri işleyene aktarım için olanı) bulunduğunda ona dayanır ve standart sözleşmeyi imzadan itibaren **5 iş günü** içinde Kurul'a bildirir.

9.3. Özel nitelikli veri içerebilecek uzman kayıtları için aktarımda şifreli bağlantı ve alt işleyenin durağan veri şifrelemesi gibi ek güvenceler uygulanır.

9.4. Platform veritabanının bulunduğu bölgeyi değiştirirse madde 8.3'teki usulü uygular.

## 10. Kişisel veri ihlali

10.1. **Uzmana bildirim.** Platform, uzman kayıtlarını etkileyen bir veri ihlalini öğrendiğinde Uzmana gecikmeksizin ve her durumda **en geç 24 saat** içinde, uygulama içi bildirim ve kayıtlı e-posta yoluyla bildirir.

10.2. **Bildirimin içeriği.** Bildirimde, o an bilinebildiği ölçüde: ihlalin niteliği ve zamanı; etkilenen ilgili kişi grupları ve tahmini kayıt sayısı; olası sonuçları; Platformun aldığı ve önerdiği tedbirler; Platformdaki irtibat kişisi yer alır. Henüz bilinmeyen bilgiler öğrenildikçe gecikmeksizin iletilir.

10.3. **Kurul'a ve ilgililere bildirim.** Uzman kayıtlarına ilişkin ihlali Kurul'a 72 saat içinde ve ilgili kişilere makul en kısa sürede bildirmek veri sorumlusu olarak Uzmanın yükümlülüğüdür; Platform bildirimin hazırlanması için gereken bilgi ve belgeleri sağlar. İhlal Platformun veri sorumlusu olduğu verileri de (aile verisi, uzman hesap verisi) etkiliyorsa Platform bu veriler için kendi bildirimini yapar; taraflar ilgili kişilere yapılacak bildirimleri birbiriyle uyumlu yürütür. Uzmanın talimatıyla Platform, ebeveynlere Leikki Ebeveyn üzerinden bildirim iletebilir.

10.4. **Önlem ve kayıt.** Platform ihlalin etkisini azaltmak için gecikmeksizin gerekli önlemleri alır; ihlali, etkilerini ve alınan önlemleri kayıt altına alır.

## 11. İlgili kişi başvuruları

11.1. Platforma uzman kayıtlarıyla ilgili bir başvuru gelirse Platform başvuruyu 5 iş günü içinde Uzmana iletir ve Uzmanın talimatı olmadan bu kayıtlar hakkında esasa ilişkin yanıt vermez. Başvuru Platformun veri sorumlusu olduğu verileri de kapsıyorsa o kısmı Platform kendisi yanıtlar. KVKK md. 13'teki 30 günlük süre her iki taraf için de gözetilir.

11.2. Platform, Uzmanın başvuruyu yanıtlayabilmesi için uzman kayıtlarını bulma, düzeltme, silme ve ilgili kişiye verilecek bilgiyi hazırlama işlemlerinde Leikki Mercek araçlarıyla ya da destek talebiyle yardım eder.

11.3. Ebeveynin Leikki Ebeveyn'de kullandığı paylaşımı durdurma ve önceki uzman kayıtlarının aktarımını geri alma hakları, Uzmanın ayrıca talimatına gerek olmadan Platform tarafından derhal uygulanır (madde 6.1-ç ve 6.1-d).

## 12. Denetim

12.1. Platform, bu Ek'e uyduğunu göstermek için gereken bilgileri (güncel tedbirler özeti, alt işleyen listesi, varsa bağımsız denetim raporları ve alt işleyenlerin güvenlik sertifikaları ya da raporları) Uzmanın makul talebi üzerine yazılı olarak sağlar.

12.2. Bu bilgiler yeterli değilse Uzman, yılda en çok bir kez, en az 30 gün önceden yazılı bildirimle, çalışma saatleri içinde ve gizlilik taahhüdü vermiş bağımsız bir denetçi aracılığıyla, Platformun ilgili süreçlerini makul ölçüde denetleyebilir. Denetim diğer müşterilerin verilerine ve Platformun ticari sırlarına erişimi kapsamaz; masrafı Uzmana aittir. Bir veri ihlalinden sonra ya da Kurul'un talebi üzerine ek denetim yapılabilir.

12.3. Alt işleyenler bakımından Platform, onların yayımladığı denetim raporlarını ve sertifikalarını iletmekle yükümlüdür; alt işleyenlerin tesislerinde yerinde denetim bu Ek'in kapsamında değildir.

12.4. Platform, Kurul'un denetimlerinde ve bilgi taleplerinde işbirliği yapar.

## 13. Sona erme: kayıtların çıktısı ve silme

13.1. Sözleşme sona ermeden ya da Uzman hesabını silmeden önce Uzman, uzman kayıtlarının çıktısını Leikki Mercek'in araçlarıyla (yazdırılabilir ya da PDF olarak kaydedilebilir rapor, ilerleme notu ve notların dökümü) alabilir (Sözleşme md. 14.5). Platform ayrıca bir arşiv ya da dışa aktarma hizmeti taahhüt etmez; saklanması gereken kayıtları kendi sisteminde saklamak Uzmanın yükümlülüğüdür (Sözleşme md. 6.4).

13.2. Platform uzman kayıtlarını:
   - a) Uzman hesabını sildiğinde Sözleşme md. 4.5'e ve madde 6.1-e'ye göre derhal;
   - b) Sözleşme feshedildiğinde, fesih bildirim süresinin sonunda (derhal fesihte fesihten sonra 30 gün içinde);
   - c) Ailenin hesabı ya da çocuğun profili silindiğinde, o aileye ait uzman kayıtlarını, Veri Sorumlusunun bu Ek'le verdiği talimat gereği 30 gün salt okunur sakladıktan sonra; bu sürede silme tarihi Veri Sorumlusuna uygulama içinde ve e-postayla bildirilir
   siler. Üyelik sona erdiğinde kayıtlar silinmez; klinik ya da Uzmanın hesabı silinene kadar saklanır (Sözleşme md. 14.4). Yedeklerdeki kopyalar en geç 30 gün içinde, yedekleme döngüsüyle silinir; bu sürede yedekler yalnız felaket kurtarma için kullanılır.

13.3. Silme, yok etme ya da anonim hâle getirme, Kişisel Verilerin Silinmesi, Yok Edilmesi veya Anonim Hale Getirilmesi Hakkında Yönetmelik'e uygun yapılır. Uzmanın yazılı talebi üzerine Platform silmenin yapıldığını yazılı olarak teyit eder. Kanunen saklanması gerekenler dışında Platform uzman kayıtlarının kopyasını tutmaz.

13.4. Sonraki uzmana salt okunur açılmış kayıtlar, önceki kliniğin kayıtlarının bir görünümüdür; önceki klinik silindiğinde bu kayıtlar da silinir ve sonraki uzmanın erişimi sona erer.

## 14. Sorumluluk

**Genel ilke.** Leikki, kullanıcıların kendi kayıtlarını tutması ve isterse paylaşması için bir araç sunar. Leikki; ebeveyn, çocuk ve uzman arasındaki ilişkinin, kullanıcıların girdiği kayıtların ve bu kayıtlara dayanarak verilen kararların tarafı değildir ve bunlar için bir sorumluluk ya da yükümlülük üstlenmez. Bu ilke yasanın izin verdiği en geniş ölçüde geçerlidir; kast, ağır kusur, tüketicinin vazgeçilemez hakları ve kişisel verilerin korunmasına ilişkin kanuni yükümlülükler saklıdır. Her kullanıcı kendi girdiği kayıttan sorumludur.

Bu Ek'ten doğan sorumluluk Sözleşme md. 15'e tabidir. KVKK md. 12/2'deki birlikte sorumluluk ve kanunen sınırlanamayan sorumluluklar saklıdır. Her taraf kendi yükümlülüklerine aykırılıktan doğan zarardan sorumludur.

## 15. Süre ve değişiklik

Bu Ek, Sözleşme ile birlikte yürürlüğe girer ve madde 13'teki süreçler tamamlanana kadar yürürlükte kalır. Değişiklikler Sözleşme md. 16'daki usule (esaslı değişiklikte önceden bildirim ve yeniden onay), alt işleyen değişiklikleri madde 8.3'e tabidir.

---

## Ek-A: Teknik ve idari tedbirler


### Teknik tedbirler

| Tedbir | Nasıl | Durum |
|---|---|---|
| İletim güvenliği | Bütün bağlantılar TLS ile şifreli | var |
| Satır düzeyi erişim kontrolü | Veritabanında satır düzeyi güvenlik: herkes yalnız kendi ailesini ya da kliniğini görür; klinikler birbirinin ailelerini görmez; uzman çocuğun aile verisini yalnız etkin paylaşım varken salt okur; ekip üyesi yalnız sorumlusu olduğu ve kendisine atanan aileleri görür; mesajlar, İnci (oyun içi puan) defteri ve oyun kaydı uzmana kapalıdır | var |
| Girişsiz erişimin engellenmesi | Giriş yapmamış rol hiçbir veritabanı işlevini çağıramaz | var |
| Çocuk cihazının sınırlanması | Çocuk cihazı yalnız kendi profilini görür; klinik tablolarına erişimi yoktur | var |
| Devralınan kayıtların korunması | Sonraki uzman tablolara doğrudan erişemez; yalnız kimlik gizleyen ve salt okuyan bir sunucu işlevi kullanılır | var |
| Özel dosyalar | Mesaj medyası ve davranış kayıtlarındaki ses kayıtları özel kovalarda; yalnız imzalı, kısa süreli bağlantıyla açılır | var |
| Kimlik doğrulama | Şifreler kimlik doğrulama sağlayıcısında geri çevrilemez biçimde özetlenmiş; yönetim panelinde iki adımlı doğrulama zorunlu | var |
| İki adımlı doğrulama (Leikki Mercek ve Leikki Ebeveyn) | İsteğe bağlı; kullanıcı kendisi açar (Leikki Mercek'te Hesap › Güvenlik, Leikki Ebeveyn'de Aile › Hesap › İki adımlı doğrulama). Açan kullanıcıdan yeni girişte şifreden (ya da Google veya Apple girişinden) sonra doğrulama uygulamasının 6 haneli kodu istenir; kodu girilmemiş oturum kayıtları okuyamaz ve değiştiremez (kural sunucuda). Kurtarma kodları yalnız geri çevrilemez özetiyle tutulur. Kodu ve kurtarma kodu olmayan kişide doğrulama yalnız hesabın kayıtlı e-postasından gelen istek ve ek kanıtla kapatılır | yapılacak (mağaza incelemesinden önce) |
| Otomatik kilit (yalnız Leikki Mercek) | Uygulama arka planda ya da dokunulmadan 5 dakika kalınca (paylaşılan cihaz işaretliyse 2 dakika) kilitlenir; kilitliyken ekran görünmez. Cihaz kilidiyle (yüz, parmak izi ya da cihaz şifresi; biyometrik bilgi cihazda kalır, Platforma gelmez), doğrulama koduyla ya da şifreyle açılır; kilitli 12 saat geçerse oturum kapanır | yapılacak (mağaza incelemesinden önce) |
| Uzman erişim kaydı | Uzmanın bir çocuğun dosyasını açması, rapor ya da ilerleme notunu yazdırması veya kopyalaması ve uzman kayıtlarında yaptığı ekleme, değiştirme ve silme; uzman, klinik, çocuk, işlem, cihaz türü ve zamanla değiştirilemez ve silinemez bir kayda yazılır. Kayda ad, not ya da davranış metni yazılmaz. Dosya açma kaydı yazılmadan çocuğun ayrıntılı kayıtları uzmana açılmaz. Kayıt Uzmana ve aileye uygulamada gösterilmez; yönetim panelinde yalnız sahip rolü gerekçe yazarak görür ve bu bakış da denetim kaydına geçer. 5 yıl saklanır, sonra otomatik silinir; uzman ya da çocuk silinse de süre dolana kadar kimlik numarasıyla kalır | yapılacak (mağaza incelemesinden önce) |
| Kötüye kullanım sınırları | Kod deneme sınırı (IP dahil), davet e-postası gönderim sınırları, olay kaydı sınırları | var |
| Gizli anahtar yönetimi | Gizli anahtarlar yalnız sunucu sırlarında; uygulamalara yalnız herkese açık (publishable) anahtar girer | var |
| Güvenlik testleri | Rol bazlı güvenlik matrisi testleri; sızma denemesi ve güvenlik taramalarının bulgularının düzeltilmesi | var; canlıdan önce ve önemli değişikliklerde tekrarlanır |
| Durağan veri şifrelemesi ve yedekleme | Barındırma sağlayıcısının (Supabase) altyapısında | sağlayıcı beyanıyla teyit edilecek |
| Değiştirilemez denetim kaydı | Yönetim işlemleri yalnız eklenen, kimsenin değiştiremediği ve silemediği kayda yazılır | var |
| Üçüncü taraf izleme yokluğu | Reklam ağı, üçüncü taraf analiz SDK'sı yok; yapay zekâ hizmetine veri gönderilmez | var |
| Asgari veri | Davette çocuk için yalnız ad ve yaş grubu; davet e-postasında çocuğun adı ve sağlık bilgisi yok; kullanım olaylarında serbest metin yok | var |

### İdari tedbirler

| Tedbir | Nasıl | Durum |
|---|---|---|
| Rol ve yetki | Yönetim panelinde roller (sahip, finans, destek, izleyici); her değişiklik gerekçeli | var |
| İçerik gizliliği | Not metni (Uzmanın 6.1-f'deki süreli izni dışında), mesaj içeriği, fotoğraf ve ses kaydı yönetim ekranlarında yok; ebeveynin tanışma yanıtlarını kişi bazında yalnız sahip rolü gerekçe yazarak görür, öteki roller yalnız kimliksiz toplamları | var |
| Gizlilik taahhütnamesi | Yetkili ekip üyeleri ve çalışanlardan yazılı taahhüt | yapılacak |
| Farkındalık eğitimi | Yetkili ekip için KVKK ve güvenlik eğitimi | yapılacak |
| Veri ihlali prosedürü | Tespit, değerlendirme, uzmana bildirim (en geç 24 saat), Kurul'a 72 saat, kayıt | yapılacak |
| Saklama ve imha politikası | Süreler, imha yükümlülüğü doğan veride en geç 3 ay, üç ayda bir elle gözden geçirme, zamanlanmış silme işi | yapılacak |
| Kişisel veri envanteri | Veri kategorileri, amaçlar, alıcılar, süreler | yapılacak |
| Alt işleyen sözleşmeleri | Her alt işleyenle veri işleme sözleşmesi ve gerekiyorsa md. 9 standart sözleşmesi + Kurul'a bildirim | yapılacak |
| Erişimlerin gözden geçirilmesi | Yönetim paneli yetkililerinin düzenli kontrolü; ayrılanın yetkisinin derhal kaldırılması | yapılacak (dönemi belirlenecek) |

### Özel nitelikli veri içerebilecek kayıtlar (Kurul'un 2018/10 sayılı kararı)

Kurul'un 31.01.2018 tarihli ve 2018/10 sayılı "Özel Nitelikli Kişisel Verilerin İşlenmesinde Veri Sorumlularınca Alınması Gereken Yeterli Önlemler" kararındaki başlıkların yukarıdaki tedbirlerdeki karşılığı:

| Kararın başlığı | Bu Ek'teki karşılığı | Durum |
|---|---|---|
| Çalışanların eğitimi ve gizlilik taahhüdü | İdari tedbirler: gizlilik taahhütnamesi, farkındalık eğitimi | yukarıdaki satırlardaki durum |
| Yetkilerin sınırlanması ve düzenli kontrolü | Teknik tedbirler: satır düzeyi erişim kontrolü, girişsiz erişimin engellenmesi. İdari tedbirler: rol ve yetki, erişimlerin gözden geçirilmesi | erişim sınırı var; gözden geçirme yukarıdaki satırdaki durum |
| İşlemlerin kaydı | Teknik tedbirler: değiştirilemez denetim kaydı, uzman erişim kaydı | yönetim işlemleri için var; uzmanın çocuk kayıtlarını açması, dışa aktarması ve değiştirmesi için yapılacak (mağaza incelemesinden önce). Ailenin kendi uygulamasındaki işlemler bu kayda girmez |
| Şifreleme ve anahtarların ayrı tutulması | Teknik tedbirler: iletim güvenliği, gizli anahtar yönetimi, durağan veri şifrelemesi | iletim ve anahtar: var; durağan: sağlayıcı beyanıyla teyit edilecek |
| Uzaktan erişimde iki adımlı doğrulama | Teknik tedbirler: kimlik doğrulama, iki adımlı doğrulama, otomatik kilit | Yönetim panelinde zorunlu: var. Leikki Mercek ve Leikki Ebeveyn'de isteğe bağlı; kullanıcı açar: yapılacak (mağaza incelemesinden önce). Kararın 3/e bendi uzaktan erişimde en az iki kademeli doğrulama ister; uygulamalarda bu adım kullanıcının seçimine bırakıldığı için iki adımlı doğrulamayı açmamış hesapta bu bent karşılanmış olmaz. Otomatik kilit, uzman erişim kaydı ve satır düzeyi erişim kontrolü bu açığı azaltır, kapatmaz |
| Aktarımda şifreli kanal | Bütün bağlantılar TLS ile; özel dosyalar imzalı, kısa süreli bağlantıyla açılır | var |

---
$md$)
on conflict (key, version) do update set title = excluded.title, apps = excluded.apps,
  requires_acceptance = excluded.requires_acceptance, body_md = excluded.body_md, body_tpl = null
where public.legal_documents.status = 'draft';

insert into public.legal_documents (key, version, title, apps, requires_acceptance, body_md)
values ('acik-riza-metinleri', 'v5', 'Leikki Ebeveyn Açık Rıza Metinleri', '{parent,web}', false, $md$# Leikki Ebeveyn Açık Rıza Metinleri

## Kısaca

- Bu metin **açık rıza metnidir.** Aydınlatma Metni ayrı bir metindir ve senden onay istemez. Rızanı ayrı bir ekranda, ayrı bir beyanla verirsin.
- Bu onaylar **isteğe bağlıdır.** Vermezsen Leikki Ebeveyn'i kullanmaya devam edersin.
- Onay kutuları **hiçbir zaman önceden işaretli gelmez.** Her onay kendi ekranında, kendi metniyle sorulur.
- **Uzmanla paylaşım:** yalnız seçtiğin uzman ve seçtiğin çocuk. Paylaşılanlar uygulamada bıraktığın ve "Takip Bilgileri" diye tek tek sayılan kayıtlardır. Uzman kayıtları yalnız okur.
- **Önceki uzman kayıtları:** yeni uzmana yalnız okunur açılır; önceki uzmanın adı gizlenir.
- **Tanışmadaki dokuz soru:** çocuğun bir uzmanla çalışıp çalışmadığı ve geçen haftaki bazı davranışların sıklığı yalnız onay verirsen sorulur ve saklanır; vermezsen atlanır.
- Her onayı **istediğin an geri alırsın;** erişim hemen biter.
- Hangi rızayı ne zaman verdiğin, metnin sürümüyle birlikte kaydedilir.

"İşleten": Leikki'yi işleten gerçek kişi; kimlik ve iletişim bilgileri Gizlilik Politikası'nın 1. bölümünde yazılıdır. "Leikki" ya da "Platform": İşleten tarafından işletilen uygulamaların (Leikki Ebeveyn, Leikki Oyun, Leikki Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer.

## Bütün rıza ekranları için ortak kurallar

1. Aydınlatma ile açık rıza **ayrı** düzenlenir. Bu rızaların konusu olan işleme Ebeveyn Aydınlatma Metni'nde ([Leikki Ebeveyn Aydınlatma Metni](/yasal/aydinlatma-ebeveyn), 5.3) anlatılır; metin kayıt sırasında gösterilir ve Aile › Hesap › Yasal ve gizlilik'te her zaman açıktır. Rıza ekranı ayrıca bir aydınlatma kutusu ya da bağlantı göstermek zorunda değildir; rıza cümlesi neyin, kimle ve ne için paylaşıldığını kendi içinde söyler; tanımlı bir terim kullanıyorsa tanımı ve geri alma yolu onay kutusundan önce bir dokunuşla açılır. Aydınlatmayı okumak rıza sayılmaz.
2. Onay kutusu **önceden işaretli gelmez.** Onay düğmesi kutu işaretlenmeden açılmaz.
3. Ret ya da vazgeç seçeneği onay düğmesi kadar görünür olur. Her ekranda şu cümle bulunur: **"Reddetmen uygulamayı kullanmanı engellemez."**
4. Rıza, Kullanım Koşulları onayının içine gömülmez; hizmet koşulu yapılmaz.
5. Onayın sürümü, onaylayan ebeveyn ve zaman kaydedilir. **Ekrandaki metin değişirse sürüm adı da değişir** (`…-v2`); sistem hangi sürümün onaylandığını tutar.
6. Geri alma yolu her zaman uygulamanın içindedir ve onay vermek kadar kolaydır. Geri alma, o ana kadar yapılan işlemleri geçersiz kılmaz.
7. Her rıza **tek ve belirli bir konuya** ilişkindir (1. ve 2. bölüm ayrı sorulur), **bilgilendirmeye dayanır** (daha önce verilen Aydınlatma Metni ve konusunu, alıcısını ve amacını kendi içinde söyleyen rıza cümlesi) ve **özgür iradeyle** verilir (isteğe bağlıdır, hizmet koşulu yapılmaz, vermemenin bir sonucu yoktur).

---

## 1. Uzmanla paylaşım
| Anahtar | uzman-paylasim-v5 | Sürüm | v5 | Durum | Yürürlükte (önceki onaylar `uzman-paylasim-v1`, `uzman-paylasim-v2` ve `uzman-paylasim-v4` adıyla kayıtlı kalır) |
| Nerede | Leikki Ebeveyn › bekleyen davet ekranı ("[Uzman], [çocuk] ([yaş grubu]) için seni davet etti. Bilgiler doğru mu?") Uzmanım › kod gir › çocuk seçme ekranı ve Uzmanım › [uzman] › başka çocuk ekleme (aynı ekran, o çocuk seçili açılır) | Dayanak | KVKK md. 5/1, md. 6/3-a, md. 3/1-a, md. 10 |

### 1.1 Bu paylaşımın aydınlatması (özet) ve "Takip Bilgileri" tanımı

Paylaşımın aydınlatması Ebeveyn Aydınlatma Metni 5.3'tedir ve kayıt sırasında gösterilir; rıza ekranında ayrıca gösterilmez. Rıza cümlesindeki **"Takip Bilgileri"** terimi 5.3'teki "Ne görür" listesidir. Liste **kapalıdır**: "bunlarla sınırlı olmamak üzere" gibi açık uçlu bir ifade kullanılmaz (Kişisel Verileri Koruma Kurulu, 20.05.2020, 2020/404: sayılan veriler "dahil olmak üzere ancak bunlarla sınırlı olmaksızın" denen metinde kapsam muğlak kaldığı için açık rıza geçerli sayılmadı). Uzmanın okuduğu her yeni kayıt türü önce 5.3'e, bu tanıma ve Uzman Hizmet Sözleşmesi 7.5'e yazılır, rıza sürümü değişir ve onay yeniden alınır; ancak ondan sonra uygulamada uzmana açılır.

Rıza cümlesindeki "açık rıza" sözcükleri altı çizili bir bağlantıdır; dokununca, onay kutusundan önce, aşağıdaki ayrıntı açılır:

> **Takip Bilgileri:** Çocuğunun takibi için uzmanla paylaşılan bilgilerdir. Yalnız aşağıda "Uzman görür" altında yazanları kapsar.
> - **Kim görür:** [Uzman adı] ve kliniğindeki yetkili kişiler (klinik sahibi ve görevlendirdiği ekip).
> - **Uzman görür:** çocuğun profil bilgileri (ad ya da takma ad, simge, yaş grubu; girdiysen doğum günü ve cinsiyet) ve ailedeki ebeveynlerin adı; rutinler, adımlar ve atamalar, adımların durumu ve saati, değişiklik geçmişiyle (geri alma ve "Tekrar dene" dahil); "Yaptım" ve "Yapamam" yanıtları, "Yapamam" nedeni (çocuk seçtiyse); onay ve ret kararların (verdiğin Güneş Taşı sayısı dahil), adıma eklediğin not ve "Motive etmek ne kadar zordu?" yanıtın; davranış kayıtları, uzmanının istediği hedef davranışlar için bildirdiğin olaylar ve "Bugün olmadı" işaretlerin; davranış kaydına senin eklediğin sesli notlar (Leikki kendiliğinden ses kaydetmez; mikrofon yalnız sen kayda bastığında açılır); randevulara verdiğin yanıt ve notun; uzmanının rutin ve adım önerilerine verdiğin kararlar; paylaşımdan önceki rutin ve davranış geçmişi.
> - **Uzman görmez:** mesajlar (içindeki fotoğraf ve sesler dahil), çocuğunun profil fotoğrafı, İnci hareketleri, Güneş Taşı bakiyesi ve harcamaları, ödüller, oyun kaydı, tanışma yanıtların.
> - **Uzman ne yapabilir:** bu kayıtları değiştiremez; sana öneri, randevu ve rapor gönderebilir. Önerileri eklemek senin kararın.
> - **Paylaşımı durdurma:** istediğin an Uzmanım bölümünden durdurabilirsin; erişim hemen biter, uzmanın kendi notları onda kalır.
> - **Uzmanın kimliği:** Leikki uzmanın kimliğini ve mesleki yetkisini doğrulamaz; davet edenin uzmanın olduğundan emin ol. (Davetsiz eklemede son cümle çıkar.)
> - **Leikki ekibi:** uzmanının sana gönderdiği raporların senin kayıtlarından üretilen kısmını (sayılar, tablolar ve grafikler) en yetkili ekip üyemiz; senin ya da uzmanının destek talebini çözmek, hizmetin düzgün çalışması için bildirilen ya da sistemin bulduğu bir hatayı gidermek, güvenlik ya da kötüye kullanım incelemesi ve kanuni yükümlülük için, uzmanının talimatıyla ve gerekçe yazarak açabilir; her açılış silinemez bir kayda geçer. Uzmanının notları, seans kayıtları ve rapora yazdığı not ekibimize gösterilmez. Bu bilgi rızanın parçası değildir; ayrıntısı Ebeveyn Aydınlatma Metni 5.9'dadır.

### 1.2 Ekranda gösterilecek metin

Üst bölüm: uzman kartı (unvan, uzman adı, klinik adı) ve çocuk seçimi. Ad ve yaş grubu düzenlenebilir; ailede başka çocuk varsa onlar da işaretlenebilir. Uzman hakkında doğrulama ya da rozet bilgisi gösterilmez.

Açık rıza cümlesi (ekranda açık duran tek rıza metni):

> *[Çocuğun adı, tamlayan ekiyle] takibi için Takip Bilgileri'ni [uzman adı] ve kliniğiyle paylaşmaya **açık rıza** veriyorum.*

Örnek: "Nazlı'nın takibi için Takip Bilgileri'ni Uzm. Psk. Ayşe Yılmaz ve kliniğiyle paylaşmaya açık rıza veriyorum." Birden çok çocukta "Nazlı ve Efe'nin takibi için…"; uzman adı yoksa "[klinik adı] ile". Cümledeki altı çizili "açık rıza" sözcüğü 1.1'deki ayrıntıyı açar; "Takip Bilgileri" düz yazıdır, tanımı aynı ayrıntıdadır (Oguz kararı 24 Aralık 2026).

Bu cümle konuyu (çocuğun takibi için paylaşım), kapsamı (tanımlı ve kapalı Takip Bilgileri) ve alıcıyı (adı yazılı uzman ve kliniği) kendi içinde söyler (KVKK md. 3/1-a); kapsamın tamamı onaydan önce bir dokunuşta açıktır.

Bilgi satırı (rıza cümlesinden ayrı, daha küçük yazıyla; onay kutusuna ve düğmeye bağlı değildir; Oguz isteği 26 Aralık 2026):

> Leikki ekibi destek, hata giderme, güvenlik ve kanuni yükümlülük için uzmanının sana gönderdiği raporları açabilir; her açılış kayda geçer.

Satırdaki amaçlar tam listedir; "gibi", "vb." ya da "gerekli durumlarda" yazılmaz (Aydınlatma Yükümlülüğü Tebliği md. 5/1-g: amaç belirli olmalı, başka amaçlar için de işlenebileceği kanaatini uyandıran ifade kullanılmaz). Bu erişim ailenin rızasına değil uzmanın talimatına dayanır (Uzman Hizmet Sözleşmesi 13.4-ç, Veri İşleme Eki 6.1-f); bu yüzden satır rıza cümlesine katılmaz, bilgi olarak durur (Tebliğ md. 5/1-f; Kurul 2026/347). Ayrıntısı 1.1'deki "Leikki ekibi" maddesidir.

### 1.3 Onay kutusu ve düğmeler

- ☐ **Bu uzmanı tanıyorum ve çocuğun velisiyim (yasal temsilcisiyim).**
- Düğme: **"Onayla ve paylaş"** — kutu işaretlenmeden açılmaz. Düğmeye basmak, üstteki rıza cümlesinin onayıdır.
- Alt bağlantı: **"Bu davet bana ait değil"**.
- Aynı uzmana sonradan başka bir çocuk eklenirken de bu ekran, o çocuk seçili olarak açılır (rıza cümlesi, ayrıntı, onay kutusu ve düğme aynen); ayrı bir kısa soru kullanılmaz. Bu durumda alt bağlantı **"Vazgeç"**tir; ret cümlesi aynen durur.
- Çocuk daha önce başka bir uzmanla paylaşıldıysa aynı ekranda, **ayrı ve işaretsiz** olarak 2. bölümdeki seçenek çıkar.

### 1.4 Ret ya da vazgeç sonucu

> **Reddetmen uygulamayı kullanmanı engellemez.**

- **"Bu davet bana ait değil":** davet kapanır; uzmana "Aile davetini kabul etmedi" bildirimi gider; uzmanın girdiği çocuk bilgisi silinir. Hiçbir kayıt paylaşılmaz.
- **Ekrandan çıkmak:** paylaşım olmaz. Davet, ailene bağlıysa 30 gün içinde yeniden açılabilir; süre dolunca uzmanın girdiği bilgiler silinir.
- **"Vazgeç" (başka çocuk eklerken):** o çocuk paylaşılmaz; daha önce paylaştığın çocuklar etkilenmez.

### 1.5 Geri alma

**Uzmanım › [uzman] › ayar › Uzmanı yönet › çocuğu ayır (yalnız o çocuk) ya da uzmanı kaldır (bütün çocuklar).** Uzmanın erişimi hemen biter; o uzmandan bekleyen rutin ve adım önerileri artık gösterilmez, o uzmanla yürüttüğün olay bildirimi ve randevular kapanır. Uzmanın o güne kadar yazdığı kendi notları ve hedefleri kliniğin kayıtlarında kalır. Aynı uzmanla yeniden paylaşmak yeni bir onay ister.

---

## 2. Önceki uzman kayıtlarının yeni uzmana açılması
| Anahtar | uzman-gecis-v2 | Sürüm | v2 | Durum | Yürürlükte (önceki onaylar `uzman-gecis-v1` adıyla kayıtlı kalır) |
| Nerede | Leikki Ebeveyn › davet onayı / çocuk seçme ekranı (ailede var olan bir çocuk seçildiğinde; çocuk daha önce bir uzmanla paylaşılmadıysa açılacak kayıt yoktur ve bilgi düğmesinde bu yazar) ve Uzmanım › [yeni uzman] › "Önceki uzmanın kayıtları" anahtarı | Dayanak | KVKK md. 6/3-a, md. 3/1-a, md. 4, md. 10; uzmanın sözleşmeyle önceden verdiği izin |

### 2.1 Bu iznin aydınlatması (özet)

Aşağıdaki özet Ebeveyn Aydınlatma Metni 5.3'tedir; uygulamada kutunun bilgi düğmesinde de görünebilir.

> **Önceki uzmanın kayıtları hakkında kısa bilgi**
> - **Neden:** takibin yeni uzmanla kesintisiz sürmesi.
> - **Kime:** seçtiğin yeni uzmana ve onun kliniğinde bu paylaşımı görmeye yetkili kişilere.
> - **Ne açılır:** önceki uzman(lar)ın notları, hedefleri, haftalık değerlendirmeleri, rutin ve adım önerileri ve senin kararların; her biri tarihiyle. Önceki uzmanın notlarını sen görmezsin; bunlar onun o tarihteki mesleki gözlemleridir ve tanı değildir.
> - **Nasıl:** yalnız okunur, uygulamanın içinden. Yeni uzman bu kayıtları değiştiremez ve silemez.
> - **Ne gizlenir:** önceki uzmanın adı, unvanı, kliniği ve iletişim bilgileri. Yeni uzman yalnız "Önceki uzman 1" ve dönemi (ay) görür. Metinlerde geçen uzman ve klinik adları otomatik gizlenir.
> - **Ne kadar:** sen izni geri alana kadar.
> - **Haklar:** `destek@leikki.com.tr`. [Aydınlatma Metni'nin tamamı]

### 2.2 Ekranda gösterilecek tam metin

> Çocuğum **[çocuğun adı]** için daha önce çalıştığım uzman(lar)ın Leikki Uzman'a girdiği notların, hedeflerin, haftalık değerlendirmelerin ve rutin ve adım önerilerinin, takibin kesintisiz sürmesi amacıyla yeni uzmanım **[yeni uzmanın adı]** ile yalnız okunur olarak paylaşılmasına açık rıza veriyorum. Önceki uzmanın adı ve bilgileri yeni uzmana gösterilmez. Bu izni Uzmanım bölümünden istediğim an geri alabilirim; geri aldığımda erişim hemen sona erer.

### 2.3 Onay kutusu

- ☐ **Önceki uzmanın kayıtlarını da paylaş (adı gizlenir)** — **işaretsiz gelir.** Ayrı bir seçimdir; 1. bölümdeki paylaşım onayından bağımsızdır.

### 2.4 Ret ya da vazgeç sonucu

> **Reddetmen uygulamayı kullanmanı engellemez.**

Kutu boş bırakılırsa yeni uzmanla paylaşım yine olur (1. bölüm), ama önceki uzmanın notları, hedefleri, değerlendirmeleri ve önerileri yeni uzmana açılmaz. Rutinler, adımlar, "Yaptım" kayıtları ve davranış kayıtları 1. bölümdeki paylaşımla zaten görünür.

### 2.5 Geri alma

**Uzmanım › [yeni uzman] › "Önceki uzmanın kayıtları"** anahtarını kapat. İzin kaydı silinir, yeni uzmanın bu kayıtlara erişimi hemen biter. Anahtarı yeniden açmak yeni bir onaydır ve sürümüyle kaydedilir.

---

## 3. Tanışmadaki sorular
| Anahtar | tanisma-yanitlari-v1 | Sürüm | v1 | Durum | Yürürlükte |
| Nerede | Leikki Ebeveyn › ilk kurulum › tanışma, bu dokuz sorudan hemen önce (bir kez) | Dayanak | KVKK md. 3/1-a, md. 5/1, md. 6/3-a, md. 10 |

### 3.1 Kapsam

Yalnız şu dokuz soru: çocuğun bir uzmanla (davranış terapisti, dil-konuşma terapisti ya da ergoterapist, psikolog ya da psikiyatrist) çalışıp çalışmadığı ve "Geçen hafta ne sıklıkla…" diye başlayan sekiz davranış sıklığı sorusu. Liste kapalıdır; yeni bir soru eklenirse sürüm değişir ve rıza yeniden istenir. Tanışmanın öteki soruları (hedefler, çocuğun günlük düzeni, ilgi alanları, motive edenler) bu rızaya bağlı değildir.

### 3.2 Ekranda gösterilecek metin

Başlık: **"[Çocuğun adı] için kişisel öneriler"**

Açıklama: "İleride kişisel öneriler için çocuğunla ilgili dokuz soru soracağız."

Rıza cümlesi (düğmelerin hemen üstünde):

> *Yanıtlarımın, kişisel öneriler için saklanıp kullanılmasına **açık rıza** veriyorum.*

Düğmeler (aynı büyüklükte, yan yana): **"Atla"** · **"Onayla"**. Altında: "Reddetmen uygulamayı kullanmanı engellemez."

Öneriler bu yanıtları kullanmaya başladığında amaç değişmediği için yeni rıza gerekmez; ebeveyne haber verilir. Ekrandaki metin değişirse (ör. "İleride" sözcüğü kalkarsa) sürüm adı değişir; önceki onaylar geçerli kalır.

"açık rıza" bağlantısı dokununca şunu açar:

> - **Hangi yanıtlar:** çocuğunun bir uzmanla çalışıp çalışmadığı ve geçen hafta bazı davranışların ne sıklıkta olduğu (dokuz soru).
> - **Bugün:** bu yanıtlar yalnız saklanır; öneriler bunları henüz kullanmaz. Kullanmaya başlamadan önce sana haber veririz.
> - **Kim görür:** Leikki ekibinde yalnız yetkili tek kişi, gerekçe yazarak ve yalnız öneri sistemini hazırlamak için; her erişim kayda geçer. Bu yanıtlar başka bir amaçla (ör. genel istatistik ya da pazarlama) kullanılmaz. Uzmanın görmesi için ayrıca onayın istenir.
> - **Ne kadar:** onayını geri alana ya da hesabını silene kadar. **Aile › Hesap**'tan istediğin an geri alırsın; geri alınca bu yanıtlar silinir.

### 3.3 Ret, geri alma ve kayıt

- **"Atla":** dokuz soru sorulmaz, yanıt saklanmaz; kurulum öteki sorularla sürer.
- **Geri alma:** Aile › Hesap. Rızaya bağlı yanıtlar silinir; daha sonra yeniden onay verilirse sorular yeniden sorulabilir.
- **Kayıt:** onaylayan ebeveyn, çocuk, zaman ve sürüm (`tanisma-yanitlari-v1`) saklanır; geri alma zamanı da yazılır.  Geri almada o ebeveynin o çocuk için verdiği dokuz yanıt silinir.

---


## 4. Bu bölüm kaldırıldı

Çocuğun rutin gidişine destek önerileri için bakılması açık rızaya dayanmaz; meşru menfaate dayanır ve Leikki Ebeveyn'de **Aile › Hesap**'tan kapatılabilir (Ebeveyn Aydınlatma Metni 15-b). Başka bir dayanağı olan işleme için açık rıza istenmez.

---

## 5. Bu bölüm kaldırıldı

Davranış kayıtlarına ve olay bildirimlerine yazılanlar istatistik için okunmaz; bu yüzden ayrı bir izin de istenmez (Oguz kararı 26 Aralık 2026, şimdilik). Davranış kayıtlarının yalnız sayısı, saati ve şiddeti kimliksiz toplamlara girer (Ebeveyn Aydınlatma Metni 7-b). Yazılar ileride okunmak istenirse önce bu bölüm yeni bir anahtarla yazılır ve izin ayrıca istenir.

---
$md$)
on conflict (key, version) do update set title = excluded.title, apps = excluded.apps,
  requires_acceptance = excluded.requires_acceptance, body_md = excluded.body_md, body_tpl = null
where public.legal_documents.status = 'draft';

insert into public.legal_documents (key, version, title, apps, requires_acceptance, body_md)
values ('cerez-clinicapp-web', 'v5', 'Leikki Mercek ve Leikki Ebeveyn Web Çerez Politikası', '{clinic,web}', false, $md$# Leikki Mercek ve Leikki Ebeveyn Web Çerez Politikası

## Kısaca

- Leikki Mercek web ve Leikki Ebeveyn web yalnız **zorunlu** tarayıcı depolaması kullanır: oturumunuzu açık tutmak ve ekranda yaptığınız seçimleri hatırlamak için.
- **Analiz, reklam, sosyal medya ya da üçüncü taraf izleme çerezi kullanmayız**; tarayıcı parmak izi gibi başka izleme yöntemleri de kullanmayız.
- Kullanımı ölçmek için tuttuğumuz kayıtlar sunucumuzda, içerik barındırmadan tutulur; bunun için tarayıcınıza izleme çerezi yerleştirilmez.
- Zorunlu depolama için onayınız istenmez (Kurul'un çerez rehberi); bu metin bilgilendirme amaçlıdır.
- Tarayıcı ayarlarından bu depolamayı silebilir ya da engelleyebilirsiniz; engellerseniz web sürümüne giriş yapamazsınız.
- Ortak bir bilgisayarda işiniz bitince **Çıkış yap**ın; oturum bilgisi silinir.
- Zorunlu olmayan bir çerez eklersek önce bu metni güncelleriz ve onayınızı almadan kullanmayız.

---

## 1. Kapsam ve veri sorumlusu

1.1. Bu politika, İşleten ("biz"; Leikki'yi işleten gerçek kişi; kimlik ve adres bilgileri Gizlilik Politikası 1. bölümde) tarafından sunulan **Leikki Mercek'in ve Leikki Ebeveyn'in web sürümlerinde** kullanılan çerezleri ve benzeri tarayıcı depolama teknolojilerini anlatır. "Leikki" ya da "Platform": İşleten tarafından işletilen uygulamaların (Leikki Ebeveyn, Leikki Oyun, Leikki Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer.

1.2. Leikki Mercek'in ve Leikki Ebeveyn'in telefon ve tablet uygulamaları tarayıcı çerezi kullanmaz; uygulama içindeki veri saklama Uzman Aydınlatma Metni'nde ([Leikki Mercek Uzman Aydınlatma Metni](/yasal/aydinlatma-uzman)) ve Leikki Ebeveyn Aydınlatma Metni'nde ([Leikki Ebeveyn Aydınlatma Metni](/yasal/aydinlatma-ebeveyn)) anlatılmıştır. Aile davet bağlantısının açılış sayfası (ebeveynlere yönelik) bu politikanın kapsamında değildir; bugünkü hâliyle çerez ya da tarayıcı depolaması kullanmaz. Leikki'yi tanıtan internet sitelerimiz (`leikki.com.tr`, `mercek.leikki.com.tr`) **Tanıtım Siteleri Çerez Politikası**'ndadır (`cerez-tanitim`).

## 2. Çerez ve yerel depolama nedir

2.1. **Çerez**, ziyaret ettiğiniz web sitesinin tarayıcınıza yerleştirdiği küçük bir metin dosyasıdır. **Yerel depolama** (localStorage) ve **oturum depolaması** (sessionStorage), sitenin tarayıcınızda bilgi saklamasını sağlayan benzer teknolojilerdir. Bu politikada hepsine kısaca "depolama" denir.

2.2. Depolama; amacına göre **zorunlu** (istediğiniz hizmetin çalışması için şart olan), **işlevsel**, **analiz** ve **reklam/hedefleme** olarak; kimin yerleştirdiğine göre **birinci taraf** (bizim) ve **üçüncü taraf** olarak ayrılır.

## 3. Kullandığımız depolama

### 3.1. Leikki Mercek web (`uzman.leikki.com.tr`)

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

### 3.2. Leikki Ebeveyn web (`ebeveyn.leikki.com.tr`)

| Ne | Tür | Amaç | Ne kadar kalır | Taraf | Kategori |
|---|---|---|---|---|---|
| Oturum bilgisi (`sb-<proje>-auth-token`) ve e-posta bağlantısı doğrulama kodu (`sb-<proje>-auth-token-code-verifier`) | Yerel depolama | 3.1'deki ilk iki satırla aynı | 3.1'deki ilk iki satırla aynı | Birinci taraf | Zorunlu |
| Kayıt sırasında bekleyen bilgiler: girdiğiniz davet ya da misafir kodu (`pending-invite`, `pending-clinic-invite`, `pending-guest-code`), kayıtta onayladığınız metin sürümleri (`legal-signup`), kayıttan sonraki ilk açılış işareti (`after-signup`) | Yerel depolama | Kaydınızı ve daveti e-posta doğrulamasından sonra tamamlamak | İş bitince ya da çıkış yapınca silinir | Birinci taraf | Zorunlu |
| Görünüm tercihi (`moyo.appearance.v1`) ve ekran işaretleri: gösterilen tanıtım ve ipuçları, kapattığınız duyuru, açık bıraktığınız bölüm (`onboarding-v1`, `intro-rewards-v2`, `hint-plus-longpress-v2`, `hint-reward-new`, `tip-review-detail`, `first-approval-seen`, `banner-dismissed`, `sessions-open` ve hesap kimliğiyle tutulan benzer işaretler) | Yerel depolama | Ekranı sizin bıraktığınız gibi açmak; kapattığınız ipucunu yeniden göstermemek. Bu kayıtlar kişisel içerik taşımaz ve sunucuya gitmez | Siz silene kadar | Birinci taraf | Zorunlu (sizin yaptığınız seçimin hatırlanması) |
| Gönderilmeyi bekleyen hata kayıtları (`app-errors`): hatanın türü, ekran adı, uygulama sürümü ve platform; hesap ya da cihaz kimliği, IP adresi ve hatanın yazılı mesajı yok | Yerel depolama | Bağlantı yokken oluşan hata kaydını sonra kendi sunucumuza göndermek; kişiyi tanıtmaz | Gönderilince silinir; gönderilemezse kısa süre sonra kendiliğinden silinir; hata kaydı kapatılınca silinir | Birinci taraf | Kişisel veri içermez (hata düzeltme) |

Leikki Ebeveyn web'de de aile verisi, mesaj ya da not tarayıcıda kalıcı olarak saklanmaz; ekranda görüntülenmek üzere sunucudan alınır.

**Yazı tipleri ve betikler:** Leikki Mercek web ve Leikki Ebeveyn web yazı tiplerini ve simgelerini kendi sunucumuzdan yükler (Google Fonts gibi dış hizmetlere istek gitmez); üçüncü taraf betik yüklenmez. Web sürümlerinde satın alma yoktur; Leikki Mercek üyeliği iPhone ya da iPad'deki Leikki Mercek'ten App Store ile alınır.

## 4. Kullanmadıklarımız

4.1. Leikki Mercek web'de ve Leikki Ebeveyn web'de şunlar **yoktur**:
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

7.1. Oturum bilgisi, kimlik doğrulama hizmet sağlayıcımız Supabase'in (Frankfurt, Almanya; AB bölgesi) sunucularında doğrulanır. Web sürümlerinin barındırıldığı hizmet sağlayıcısı (Cloudflare), sayfaları size iletirken IP adresi ve tarayıcı bilgisi gibi teknik bağlantı kayıtlarını işleyebilir. Hizmet sağlayıcılarımızın listesi ve yurt dışı aktarım bilgisi Uzman Aydınlatma Metni'nde, Leikki Ebeveyn Aydınlatma Metni'nde ve Hizmet Sağlayıcılar Listesi'nde ([Hizmet Sağlayıcılar (Alt İşleyenler) Listesi](/yasal/alt-isleyenler)) yer alır.

7.2. Web sürümleri, bu politikada sayılanlar dışında üçüncü taraf bir hizmetin tarayıcınıza çerez yerleştirmesine izin vermez.

## 8. Haklarınız ve başvuru

KVKK md. 11'deki haklarınızı ve başvuru yollarını Uzman Aydınlatma Metni'nde ve Leikki Ebeveyn Aydınlatma Metni'nde bulabilirsiniz. Sorularınız için: `destek@leikki.com.tr`.

## 9. Değişiklikler

9.1. Kullandığımız depolama değişirse bu politikayı güncelleriz; tablo her zaman güncel listeyi gösterir.

9.2. İleride zorunlu olmayan bir çerez ya da depolama (ör. analiz) eklemeye karar verirsek: önce bu politikayı güncelleriz, web sürümüne kabul ve reddin eşit kolaylıkta sunulduğu bir onay ekranı ekleriz ve **açık rızanızı almadan** o depolamayı kullanmayız. Onayınızı istediğiniz an geri alabilirsiniz.

9.3. **Tanıtım siteleri.** Leikki'yi tanıttığımız internet sitelerinde (`leikki.com.tr`, `mercek.leikki.com.tr`) kullanılan çerezler, çerezsiz sayım ve ileride yalnız onayınızla yüklenebilecek ölçüm ve reklam araçları **Tanıtım Siteleri Çerez Politikası**'nda (`cerez-tanitim`) anlatılır. Uygulamaların içinde ve web sürümlerinde (Leikki Oyun, Leikki Ebeveyn, Leikki Mercek) reklam ya da izleme aracı kullanılmaz.

---

## Politikaya nereden ulaşılır

Yalnız zorunlu depolama kullanıldığı için web sürümlerinde onay ya da bilgilendirme bandı gösterilmez. Bu politikaya giriş, kayıt ve Hesap sayfalarının alt bilgisindeki "Çerez Politikası" bağlantısından, Leikki Mercek'te giriş yaptıktan sonra Hesap › Yasal ve gizlilik altından her zaman ulaşılır. Analiz ya da reklam amaçlı bir çerez eklenirse önce bu politika güncellenir ve onayınız istenir.

---
$md$)
on conflict (key, version) do update set title = excluded.title, apps = excluded.apps,
  requires_acceptance = excluded.requires_acceptance, body_md = excluded.body_md, body_tpl = null
where public.legal_documents.status = 'draft';

insert into public.legal_documents (key, version, title, apps, requires_acceptance, body_md)
values ('alt-isleyenler', 'v6', 'Hizmet Sağlayıcılar (Alt İşleyenler) Listesi', '{parent,child,clinic,web}', false, $md$# Hizmet Sağlayıcılar (Alt İşleyenler) Listesi

## Kısaca

Leikki Ebeveyn, Leikki Oyun ve Leikki Mercek'i (ailelere dönük ekranlarda Leikki Uzman) çalıştırmak için bizim adımıza ve talimatımızla çalışan birkaç hizmet sağlayıcı kullanırız. Bu sayfa hepsini, ne için kullandığımızı, hangi veriye eriştiklerini, nerede olduklarını ve yurt dışı aktarımı hangi güvenceyle yaptığımızı gösterir. Uygulamalarda reklam ağı, veri satın alan ya da analiz/izleme yapan bir sağlayıcı **yoktur**. Tanıtım sitelerimizde Google Analytics yalnız çerez onayıyla çalışır (9. satır); Meta pikseli yüklenmez (10. satır). Yapay zekâ hizmetine veri gönderilmez. Yeni bir sağlayıcı eklemeden önce bu listeyi güncelleriz.

**Aktarımın amacı:** Verinin bu sağlayıcılara ve yurt dışına aktarılmasının amacı yalnız hizmeti çalıştırmaktır (veritabanı, depolama, e-posta, ödeme, bildirim). Sağlayıcılar veriyi kendi amaçları için kullanamaz. Her sağlayıcı verinizi Gizlilik Politikası'nda anlattığımız korumayla aynı ya da ona eşdeğer bir düzeyde korumakla yükümlüdür (5. bölüm).

## 1. Tanımlar

- **Veri sorumlusu:** İşleten ("biz"). "İşleten": Leikki'yi işleten gerçek kişi; kimlik ve iletişim bilgileri Gizlilik Politikası'nın 1. bölümünde yazılıdır.
- **Leikki ya da Platform:** "Leikki" ya da "Platform": İşleten tarafından işletilen uygulamaların (Leikki Ebeveyn, Leikki Oyun, Leikki Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer.
- **Alt işleyen (hizmet sağlayıcı):** Kişisel veriyi yalnız bizim adımıza ve talimatımızla işleyen şirket. Veriyi kendi amaçları için kullanamaz.
- **Bağımsız veri sorumlusu:** Veriyi kendi amaçları için de işleyen ve kendi gizlilik politikasına tabi olan şirket (ör. App Store satışında Apple).

## 2. Özet liste

| # | Sağlayıcı | Rol | Ne için | Hangi uygulama | Konum | Durum |
|---|---|---|---|---|---|---|
| 1 | Supabase | Alt işleyen | Veritabanı, kimlik doğrulama, dosya depolama, sunucu işlevleri | Üçü + ekip paneli | Frankfurt, Almanya; AB bölgesi | Kullanımda |
| 2 | Apple | Satışta ve Apple ile girişte bağımsız veri sorumlusu; bildirimde alt işleyen | App Store satışı ve aboneliği; anlık bildirim (APNs); Apple ile giriş (iPhone ve iPad, isteğe bağlı) | Üçü (giriş: Leikki Ebeveyn, Leikki Mercek) | ABD / AB | Kullanımda (giriş: açılınca) |
| 3 | Expo | Artık alt işleyen değil | Önceki yedek bildirim yolu | Yok | Yok | Kaldırıldı (14 Aralık 2026), bkz. 3.3 |
| 4 | RevenueCat | Alt işleyen | Abonelik durumunun doğrulanması | Leikki Mercek; Leikki Ebeveyn'in iPhone ve iPad sürümü (satış yok, bkz. 3.4) | ABD | Kullanımda |
| 5 | Resend | Alt işleyen | İşlem e-postaları ve destek yazışmalarına giden yanıtlar (otomatik "alındı" yanıtı dahil) | Leikki Ebeveyn, Leikki Mercek | ABD / AB | Kullanımda |
| 6 | Cloudflare | Alt işleyen | Alan adı ve DNS; ekip yönetim panelinin, Leikki Mercek web uygulamasının, tanıtım ve davet sayfalarının ve herkese açık yasal metin / destek sayfalarının barındırılması (destek formunun içeriği Cloudflare üzerinden geçer, orada saklanmaz); destek@ adresine gelen e-postaların Email Routing ile alınıp destek kaydına iletilmesi (e-posta Cloudflare'da saklanmaz) | Ekip paneli, Leikki Mercek ve Leikki Ebeveyn web sürümleri, leikki.com.tr ve mercek.leikki.com.tr sayfaları (/yasal, /destek dahil) | Küresel ağ | Kullanımda |
| 7 | Google (Gmail SMTP) | Alt işleyen | Yalnız test dönemi e-postaları | Leikki Mercek (davet) | ABD | **Yalnız test; canlıdan önce kaldırılır** |
| 8 | Google (Firebase Cloud Messaging, Google Play, Google ile giriş) | Bildirimde alt işleyen; Google Play satışında ve Google ile girişte bağımsız veri sorumlusu | Google ile giriş (isteğe bağlı; Leikki Ebeveyn ve Leikki Mercek, bütün sürümler); Android sürümünde anlık bildirim; Leikki Mercek üyeliğinin Google Play'de satışı (Google Play Faturalandırma) | Leikki Ebeveyn, Leikki Mercek, Leikki Oyun (Android sürümü) | Küresel | Bildirim ve satış: Android sürümü yayına girince; Google ile giriş: açılınca |
| 9 | Google (Google Analytics) | Alt işleyen | Tanıtım sitelerinde ziyaret ölçümü; yalnız çerez onayıyla | leikki.com.tr, mercek.leikki.com.tr | ABD / İrlanda | Kullanımda (yalnız onayla) |
| 10 | Meta Platforms (Meta pikseli) | Alt işleyen | Tanıtım sitelerinde reklam ölçümü; yalnız çerez onayıyla | leikki.com.tr, mercek.leikki.com.tr (ana sayfalar) | ABD / İrlanda | **Şu an yüklenmez** |

## 3. Ayrıntılar

### 3.1 Supabase

| | |
|---|---|
| Rol | Alt işleyen |
| Amaç | Bütün uygulama verisinin tutulduğu veritabanı; e-posta + şifre ile giriş ve çocuk cihazının kimliği belirsiz oturumu; mesaj fotoğrafları, sesli mesajlar ve davranış kayıtlarındaki ses kayıtları için özel dosya depolama; bildirim ve e-posta gibi sunucu işlevleri; zamanlanmış işler; tanıtım sitelerinin çerezsiz ve kişisiz toplu ziyaret sayımı (IP adresi okunmaz, yazılmaz) |
| Veri | Bu uygulamalarda işlenen verilerin tamamı: ebeveyn, çocuk ve uzman hesap ve profil verisi; rutinler ve adımlar, mesajlar, oyun kaydı; davranış kayıtları ve davranış olayları, tanışma yanıtları ve uzman notları gibi kullanıcıların kendi girdiği takip kayıtları; kullanım ve güvenlik kayıtları |
| İlgili kişiler | Ebeveynler, çocuklar, uzmanlar, ekip üyeleri |
| Konum | Frankfurt, Almanya; AB bölgesi |
| Aktarım güvencesi | Supabase veri işleme sözleşmesi (DPA): https://supabase.com/legal/dpa |
| Sağlayıcının alt işleyenleri | Bulut altyapısı ve destek hizmetleri; güncel liste Supabase'in kendi sitesinde yayımlanır |

### 3.2 Apple

| | |
|---|---|
| Rol | **App Store satışı ve aboneliği:** satıcı Apple'dır, ödeme ve Apple Kimliği bilgileri bakımından bağımsız veri sorumlusudur (Apple'ın gizlilik politikası geçerlidir). **Apple ile giriş:** giriş ekranı Apple'ındır; Apple Kimliği bakımından bağımsız veri sorumlusudur. **Anlık bildirim (APNs):** bizim talimatımızla bildirimi cihaza iletir |
| Amaç | Abonelik satışı, yenileme, iade; Leikki Ebeveyn, Leikki Oyun ve Leikki Mercek'e anlık bildirim iletmek; kişi seçerse Leikki Ebeveyn ve Leikki Mercek'e Apple ile giriş (iPhone ve iPad) |
| Veri | Bize gelen: işlem kimliği, ürün, dönem sonu, yenileme durumu (kart bilgisi bize gelmez). Apple'a giden: cihazın bildirim anahtarı ve bildirim başlığı ile metni (ör. "Elif adımı tamamladı" — çocuğun adı geçebilir). Apple ile girişte bize gelen: ad, e-posta (kişi isterse Apple'ın gizli iletme adresi), Apple'ın verdiği hesap kimliği; hesap silinirken giriş izni Apple'da kaldırılmaya çalışılır, kaldırılamazsa silme yine yapılır |
| İlgili kişiler | Ebeveynler, uzmanlar (satış); ebeveynler, çocuklar, uzmanlar (bildirim) |
| Konum | ABD / AB |
| Aktarım güvencesi | Bildirim için Apple Developer Program Lisans Sözleşmesi: https://developer.apple.com/support/terms/apple-developer-program-license-agreement/ . Satış ve Apple ile giriş için: Apple'ın kendi koşulları (bağımsız veri sorumlusu) |

### 3.3 Expo (kaldırıldı)

Yedek bildirim yolu 14 Aralık 2026'da kaldırıldı. Anlık bildirimler yalnız Apple (3.2) ve Android sürümünde Google (3.8) üzerinden gider; Expo'ya kişisel veri gönderilmez.

### 3.4 RevenueCat

| | |
|---|---|
| Rol | Alt işleyen |
| Amaç | Leikki Mercek üyeliğinin (App Store ve, Android sürümünde, Google Play) geçerli olup olmadığını doğrulamak ve durum değişikliğini (yenileme, iptal, iade) sunucumuza bildirmek. Leikki Ebeveyn'de bugün satış yoktur; ama iPhone ve iPad sürümü, derlemesinde RevenueCat anahtarı bulunduğunda, oturum açılınca hesabın rastgele kimliğini RevenueCat'e iletir |
| Veri | Uygulama kullanıcı kimliği (Supabase'in verdiği rastgele kimlik; ad ve e-posta gönderilmez), satın alma kayıtları (ürün, işlem kimliği, tarih, durum, mağaza ülkesi) ve kütüphanenin doğrulama için gönderdiği teknik bilgiler (uygulama sürümü, işletim sistemi gibi) |
| İlgili kişiler | Klinik sahibi uzmanlar; Leikki Ebeveyn'i iPhone ya da iPad'de kullanan ebeveynler |
| Konum | ABD |
| Aktarım güvencesi | RevenueCat veri işleme sözleşmesi (DPA): https://www.revenuecat.com/dpa |

### 3.5 Resend

| | |
|---|---|
| Rol | Alt işleyen |
| Amaç | İşlem e-postaları: e-posta doğrulama, şifre sıfırlama, e-posta değişikliği, uzmanın aile daveti, abonelik ve hesap bilgilendirmeleri; destek@ adresinden giden destek yanıtları ve otomatik "alındı" yanıtı |
| Veri | Alıcının e-posta adresi ve e-posta içeriği. Davet e-postasında uzmanın adı, unvanı, klinik adı ve davet kodu bulunur; çocuğun adı ve sağlık bilgisi yazılmaz, konu satırında unvan yer almaz |
| İlgili kişiler | Ebeveynler, uzmanlar |
| Konum | ABD / AB |
| Aktarım güvencesi | Resend veri işleme sözleşmesi (DPA): https://resend.com/legal/dpa |
| Durum | Kullanımda; reklam ya da kampanya e-postası için kullanılmaz |

### 3.6 Cloudflare

| | |
|---|---|
| Rol | Alt işleyen |
| Amaç | Alan adının (leikki.com.tr) DNS hizmeti; ekibimizin kullandığı yönetim panelinin, Leikki Mercek'in web uygulamasının, tanıtım ve davet sayfalarının ve herkese açık yasal metin ve destek sayfalarının barındırılması; destek@ adresine gelen e-postaların alınıp destek kaydına iletilmesi (e-posta Cloudflare'da saklanmaz); yayına hazırlanan sayfaların erişim kilidi (Cloudflare Access; giriş yapanı tanıyan zorunlu güvenlik çerezi) |
| Veri | Ekip üyesinin oturum bilgisi; panelde görüntülenen kullanıcı verisi Cloudflare ağından şifreli bağlantıyla geçer; ağ düzeyinde ziyaretçi IP adresleri; destek@ adresine yazanların e-posta adresi, adı, e-postanın konusu ve içeriği (yalnız iletim sırasında). Sitelere erişimde Cloudflare güvenlik ve trafik amacıyla IP adresi ve tarayıcı bilgisini işler; bu bilgi kişisel veri sayılır ve [SÜRE] saklanır. Ziyaret sayımı tek tek kişiyi tanımaz. |
| İlgili kişiler | Ekip üyeleri; panelde kaydı görüntülenen ebeveyn, çocuk ve uzmanlar; sayfaları ve Leikki Mercek web uygulamasını açan ziyaretçiler |
| Konum | Küresel ağ |
| Aktarım güvencesi | Cloudflare müşteri veri işleme sözleşmesi (DPA): https://www.cloudflare.com/cloudflare-customer-dpa/ |

### 3.7 Google (Gmail SMTP) — yalnız test dönemi

| | |
|---|---|
| Rol | Alt işleyen |
| Amaç | Test döneminde uzman davet e-postalarının gönderilmesi |
| Veri | Alıcının e-posta adresi ve davet e-postasının içeriği |
| Konum | ABD |
| Durum | Canlıya almadan önce kaldırılır; yerini Resend alır. Bu satır o zaman listeden çıkar |

### 3.8 Google (Firebase Cloud Messaging ve Google Play Android sürümünde; Google ile giriş bütün sürümlerde)

| | |
|---|---|
| Rol | **Anlık bildirim (Firebase Cloud Messaging):** bizim talimatımızla bildirimi Android cihaza iletir. **Google Play satışı:** satıcı Google'dır, ödeme ve Google hesabı bilgileri bakımından bağımsız veri sorumlusudur (Google'ın gizlilik politikası geçerlidir). **Google ile giriş:** giriş ekranı Google'ındır; Google hesabı bakımından bağımsız veri sorumlusudur |
| Amaç | Leikki Ebeveyn, Leikki Mercek ve Leikki Oyun'un Android sürümüne anlık bildirim iletmek (Leikki Oyun'da yalnız veli açarsa; Firebase ölçümü kapalı); Leikki Mercek üyeliğinin Google Play'de satışı (Google Play Faturalandırma); kişi seçerse Leikki Ebeveyn ve Leikki Mercek'e Google ile giriş |
| Veri | Google ile girişte bize gelen: ad, e-posta, Google'ın verdiği hesap kimliği ve profil fotoğrafı adresi (kullanılmaz); rehber, takvim ya da Drive izni istenmez; girişte çocuk, aile ya da danışan bilgisi Google'a gitmez. Google'a giden (bildirim): cihazın bildirim anahtarı, bildirim başlığı ve metni (sağlık bilgisi ve davranış ayrıntısı konmaz). Bize gelen (satış): ürün, dönem, yenileme durumu (kart bilgisi bize gelmez). Firebase Analytics kullanılmaz. Leikki Oyun'da veli bildirimi açmadıkça çocuğa bildirim gitmez; çocuğa giden bildirim metni geneldir, ad taşımaz |
| İlgili kişiler | Ebeveynler, uzmanlar; Leikki Oyun'u kullanan çocuklar (cihazın bildirim anahtarı); bildirim metninde adı geçen çocuklar (bildirim); klinik sahibi uzmanlar (satış) |
| Konum | Küresel |
| Aktarım güvencesi | Bildirim için Firebase veri işleme ve güvenlik şartları: https://firebase.google.com/terms/data-processing-terms . Satış ve Google ile giriş için: Google'ın kendi koşulları (bağımsız veri sorumlusu) |
| Durum | Android sürümleri henüz yayında değil; yayına girince kullanılır. Google ile giriş açılınca bütün sürümlerde kullanılır |

### 3.9 Google (Google Analytics), yalnız tanıtım siteleri

| | |
|---|---|
| Rol | Alt işleyen |
| Amaç | Tanıtım sitelerinde (leikki.com.tr, mercek.leikki.com.tr) hangi sayfaların ve kampanyaların ilgi gördüğünü ölçmek |
| Veri | Çevrim içi tanımlayıcı (`_ga` çerezi), açılan sayfa, kaynak site, cihaz ve tarayıcı bilgisi; yalnız ziyaretçi çerez bandında onay verirse. Leikki uygulamalarının verisi ve çocuğa ait veri gönderilmez |
| İlgili kişiler | Tanıtım sitelerini ziyaret eden ve onay veren yetişkinler |
| Konum | ABD / İrlanda |
| Aktarım güvencesi | Kurul'un yeterlilik kararı yok; Google, Kurul'un standart sözleşmesini Analytics için şu an sunmuyor. Aktarım, ziyaretçinin çerez bandında risklerden haberdar olarak verdiği açık rızaya dayanır (KVKK md. 9/6-a); onay yoksa Google Analytics yüklenmez. Google sözleşmeyi sunarsa imzalanıp Kurul'a bildirilir ve bu satır güncellenir |
| Durum | Kullanımda, yalnız çerez onayıyla; reklam kişiselleştirmesi ve Google sinyalleri kapalı; ayrıntı Tanıtım Siteleri Çerez Politikası (`cerez-tanitim`) |

### 3.10 Meta Platforms (Meta pikseli), yalnız tanıtım siteleri

| | |
|---|---|
| Rol | Alt işleyen |
| Amaç | Tanıtım sitelerinde reklam kampanyalarının sonucunu ölçmek |
| Veri | Çevrim içi tanımlayıcı (`_fbp` çerezi), açılan sayfa, cihaz ve tarayıcı bilgisi; yalnız ziyaretçi çerez bandında onay verirse ve yalnız ana sayfalarda (yazılar, Hakkımızda ve Güvenlik sayfalarında çalışmaz). Leikki uygulamalarının verisi ve çocuğa ait veri gönderilmez |
| İlgili kişiler | Tanıtım sitelerini ziyaret eden ve onay veren yetişkinler |
| Konum | ABD / İrlanda |
| Aktarım güvencesi | Yüklenmeye başlamadan önce bu satıra yazılır |
| Durum | **Şu an yüklenmez.** Kullanılmaya başlanırsa yalnız çerez onayıyla çalışır; ayrıntı Tanıtım Siteleri Çerez Politikası (`cerez-tanitim`) |

## 4. Alt işleyen olmayan alıcılar

Aşağıdakiler bizim adımıza çalışan hizmet sağlayıcı değildir; ama veriniz onlara aktarılabilir:

| Alıcı | Ne zaman | Hangi veri |
|---|---|---|
| Ailenizdeki diğer ebeveyn | Ailenize katıldığında | Aile ve çocuk verisi |
| Ebeveynin seçtiği uzman | Yalnız ebeveynin açık rızasıyla, geri alınana kadar | Gizlilik Politikası 8. bölümde sayılan kayıtlar (uygulamada bırakılan kayıtlar) |
| Yeni uzman (önceki uzman kayıtları) | Yalnız ebeveynin ayrı açık rızasıyla | Önceki uzmanın kayıtları, uzmanın adı gizlenerek, salt okunur |
| Yetkili kamu kurumları ve yargı mercileri | Usulüne uygun talep olduğunda | Talep kapsamıyla sınırlı |
| Hukuk ve mali danışmanlarımız | Bir hakkın korunması ya da kanuni yükümlülük gerektiğinde | Gerekli olanla sınırlı |

## 5. Her alt işleyenle yaptığımız sözleşme

Her alt işleyenle yazılı bir veri işleme sözleşmesi yapar ya da sağlayıcının sözleşmesini kabul ederiz. Sözleşmede en az şunlar bulunur:

1. Veri yalnız bizim talimatımızla ve bu sayfada yazan amaçla işlenir.
2. Sağlayıcı uygun teknik ve idari güvenlik tedbirlerini alır (KVKK md. 12/2: güvenlikten birlikte sorumluyuz).
3. Sağlayıcı bir veri ihlalini fark edince bize gecikmeden bildirir.
4. Sağlayıcı kendi alt işleyenlerini bize bildirir.
5. Sözleşme bitince veri silinir ya da bize iade edilir.
6. Yurt dışı aktarımda KVKK md. 9'daki şartlar aranır. Standart sözleşmeye dayanıldığında Kurul'un ilan ettiği metin, izin verilen seçimler ve ekler dışında değiştirilmeden imzalanır ve imzaların tamamlanmasından itibaren 5 iş günü içinde Kişisel Verileri Koruma Kurumuna bildirilir. Sağlayıcının olağan veri işleme sözleşmesi tek başına bu güvenceyi sağlamaz.
7. Sağlayıcı veriyi, Gizlilik Politikası'nda anlattığımız korumayla aynı ya da ona eşdeğer bir düzeyde korur.

## 6. Değişiklik bildirimi kuralı

| Değişiklik | Ne yaparız | Ne zaman |
|---|---|---|
| Yeni alt işleyen ya da mevcut bir alt işleyene yeni veri türü veya yeni ülke | (1) Sağlayıcının veri işleme sözleşmesini kabul eder, bağlantısını bu listeye ekleriz; (2) bu listenin yeni sürümünü ve Gizlilik Politikası 10. bölümünü yayımlarız; (3) uygulama içinde "Hizmet sağlayıcı listemiz güncellendi" bildirimi gösteririz; değişiklik özel nitelikli veri içerebilecek kayıtları ya da yeni bir amacı kapsıyorsa onay gerektiren metinlerde yeniden onay isteriz; (4) standart sözleşme imzalandıysa Kurul'a bildirim yaparız | Kullanmaya başlamadan **önce**; Kurul bildirimi imzadan sonra 5 iş günü içinde |
| Uzmanlar için (Veri İşleme Eki) | Yeni alt işleyen uzmanlara e-postayla ve Leikki Mercek'te duyurulur. Uzman makul gerekçeyle itiraz edebilir; çözüm bulunamazsa sözleşmeyi cezasız sona erdirebilir ve kayıtlarının silinmesini isteyebilir | Kullanmaya başlamadan en az 30 gün önce |
| Acil değişiklik (güvenlik açığı, sağlayıcının hizmeti aniden kesmesi) | Değişikliği yaparız, sonra yukarıdaki adımları tamamlarız | En geç 7 gün içinde |
| Alt işleyenin çıkarılması | Listeyi güncelleriz; sağlayıcıdan verinin silindiğini teyit ederiz | Çıkarıldığında |

Her güncellemede bu sayfanın yürürlük tarihi değişir; önceki metinler saklanır. Liste yılda en az bir kez gözden geçirilir.

Yürürlük tarihi: [TARİH] · İletişim: `destek@leikki.com.tr`
$md$)
on conflict (key, version) do update set title = excluded.title, apps = excluded.apps,
  requires_acceptance = excluded.requires_acceptance, body_md = excluded.body_md, body_tpl = null
where public.legal_documents.status = 'draft';

insert into public.legal_documents (key, version, title, apps, requires_acceptance, body_md)
values ('kvkk-basvuru', 'v4', 'KVKK Başvuru Usulü', '{parent,child,clinic,web}', false, $md$# KVKK Başvuru Usulü

## Kısaca

- Kişisel verilerinizle ilgili her talebi bize iletebilirsiniz: bilgi almak, kopyasını istemek, düzeltmek, silmek, itiraz etmek, kimlere aktarıldığını öğrenmek, zararın giderilmesini istemek.
- **En kolay yol:** uygulamanın içinden **KVKK başvurusu**: Leikki Ebeveyn'de Aile › Hesap › Yasal ve gizlilik, Leikki Mercek (ailelere dönük ekranlarda Leikki Uzman) uygulamasında Hesap › Yasal ve gizlilik. Hesabınıza bağlıdır; kimliğinizi ayrıca kanıtlamanız gerekmez.
- Diğer yollar: `destek@leikki.com.tr` (kayıtlı e-posta adresinizden; konu satırına "KVKK başvurusu" yazın), `https://leikki.com.tr/destek` sayfasındaki destek formu (konu: "Kişisel veriler (KVKK)"), [ADRES] adresine imzalı dilekçe, KEP. Bu yollar uygulamayı açmadan da çalışır; hesabınızın silinmesini de bu yollarla isteyebilirsiniz.
- En geç **30 gün** içinde, **ücretsiz** yanıt veririz.
- Çocuğunuz adına veli olarak başvurabilirsiniz.
- Uzmanın aileyle ilgili notları gibi kayıtlarda başvurunuzu uzmanın kliniğine yönlendirebiliriz (8. bölüm).

"İşleten": Leikki'yi işleten gerçek kişi; kimlik ve iletişim bilgileri Gizlilik Politikası'nın 1. bölümünde yazılıdır. "Leikki" ya da "Platform": İşleten tarafından işletilen uygulamaların (Leikki Ebeveyn, Leikki Oyun, Leikki Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer. Bu metinde "biz", Leikki'yi işleten veri sorumlusunu ([AD SOYAD]) anlatır.

## 1. Kimler başvurabilir?

- Leikki Ebeveyn kullanan ebeveynler.
- Leikki Mercek kullanan uzmanlar.
- Leikki Oyun'u oynayan çocuklar adına velileri ya da yasal temsilcileri.
- Bir uzmanın davet ettiği ama henüz kayıt olmamış ebeveynler.
- Hesabını silmiş eski kullanıcılar ve bize yazışma yoluyla verisini iletmiş herkes.

Başkası adına başvuru için noter onaylı vekâletname gerekir (velinin çocuk adına başvurusu 7. bölümde).

## 2. Başvuru yolları

| Yol | Nasıl | Kimlik |
|---|---|---|
| **Uygulama içi** (önerilen) | Leikki Ebeveyn'de Aile › Hesap › Yasal ve gizlilik › KVKK başvurusu; Leikki Mercek'te Hesap › Yasal ve gizlilik › KVKK başvurusu. Başvurunuzun durumunu aynı ekranda "Başvurularım" altında görürsünüz | Hesabınızla giriş yapmış olmanız yeterlidir |
| **E-posta** | `destek@leikki.com.tr` (bütün konular için tek adresimiz; konu satırına "KVKK başvurusu" yazmanızı rica ederiz) | Sistemimizde kayıtlı e-posta adresinizden göndermeniz ya da güvenli elektronik imza veya mobil imza kullanmanız gerekir |
| **Destek formu** | `https://leikki.com.tr/destek` sayfasında konu olarak "Kişisel veriler (KVKK)" seçin; formda sistemimizde kayıtlı e-posta adresinizi yazın | Kayıtlı e-posta adresinize bir doğrulama bağlantısı göndeririz; onayladığınızda başvuruyu almış sayarız (4. bölüm) |
| **Yazılı** | [ADRES] adresine ıslak imzalı dilekçe; elden, posta ya da noter aracılığıyla | İmza ve 3. bölümdeki bilgiler |
| **KEP** | [KEP ADRESİ] adresine kendi KEP adresinizden | KEP |

Leikki Oyun'da başvuru formu yoktur; çocuk adına başvuruyu veli Leikki Ebeveyn'den ya da bu tablodaki öteki yollarla yapar.

Uygulamaya giremiyorsanız ya da uygulamayı sildiyseniz e-posta, destek formu, yazılı başvuru ya da KEP yolunu kullanın. Hesabınızın ve verinizin silinmesini de bu yollarla isteyebilirsiniz; kimliğinizi doğruladıktan sonra en geç 30 gün içinde siler ve sonucu bildiririz. Uygulamayı cihazdan kaldırmak hesabınızı silmez.

## 3. Başvuruda bulunması gerekenler

- Adınız ve soyadınız; yazılı başvuruda imzanız.
- Türk vatandaşıysanız T.C. kimlik numaranız; değilseniz uyruğunuz ve pasaport ya da kimlik numaranız.
- Tebligata esas yerleşim yeri ya da iş yeri adresiniz.
- Varsa bildirime esas e-posta adresiniz ve telefonunuz.
- Talebinizin konusu ve varsa belgeleriniz.
- Hangi uygulamayla ilgili olduğu (Leikki Ebeveyn, Leikki Oyun, Leikki Mercek) ve çocuk adına başvuruyorsanız hangi çocuk.

Uygulama içi başvuruda adınız ve e-posta adresiniz hesabınızdan gelir.

## 4. Kimliğinizi nasıl doğrularız?

Amacımız verinizi başkasına vermemektir.

- **Uygulama içi:** Hesabınızla giriş yapmış olmanız yeterlidir. Verilerinizin kopyası ya da silinmesi gibi taleplerde ayrıca kayıtlı e-posta adresinize bir doğrulama bağlantısı gönderebiliriz.
- **E-posta:** Kayıtlı adresinizden geldiyse yanıtı da o adrese göndeririz. Başka bir adresten geldiyse uygulamaya giriş yapıp başvurunuzu oradan yinelemenizi ya da kayıtlı adresinize gönderdiğimiz kodu bize iletmenizi isteriz.
- **Destek formu:** Formdan gelen başvuruyu, hesabınıza kayıtlı e-posta adresine gönderdiğimiz bağlantıyı onayladığınızda almış sayarız; yanıtı da o adrese göndeririz. Formda yazdığınız adres sistemimizde kayıtlı değilse e-postadaki gibi doğrularız.
- **Yazılı ve KEP:** İmzanız ve verdiğiniz bilgiler; gerekirse kayıtlı e-posta adresinizden teyit.
- Kimlik belgesi fotokopisini yalnız başka yolla doğrulayamazsak isteriz; doğrulamadan sonra imha ederiz.
- Kimliğinizi doğrulayamazsak veri vermeyiz ve bunu gerekçesiyle size bildiririz.

## 5. Neler isteyebilirsiniz?

| Talep (KVKK md. 11) | Ne yaparız | Uygulamada kendiniz hemen yapabilecekleriniz |
|---|---|---|
| Verinizin işlenip işlenmediğini öğrenmek; işlenmişse bilgi istemek; amacını ve amaca uygun kullanılıp kullanılmadığını öğrenmek | Hangi verinizi, hangi amaçla, hangi hukuki sebeple işlediğimizi ve ne kadar sakladığımızı yazarız | Gizlilik Politikası ve aydınlatma metinleri |
| Verinizin bir kopyasını almak | Hesabınıza ait verilerin okunabilir bir dökümünü güvenli bir bağlantıyla göndeririz. Başka kişilere ait veriler (ör. diğer ebeveynin yazdıkları) ayıklanabilir | Bugün uygulamada indirme ekranı yoktur; kopyayı bu sayfadaki yollarla başvurarak istersiniz |
| Eksik ya da yanlış verinin düzeltilmesi | Düzeltir, sonucunu bildiririz | Profil ve çocuk bilgilerini düzenlemek |
| Verinin silinmesi ya da yok edilmesi | Şartlar oluşmuşsa siler, sonucunu bildiririz. Kanunen saklamak zorunda olduğumuz kayıtları (ör. ödeme kayıtları) yalnız o amaçla ve süresi kadar tutarız | Hesabımı sil (Leikki Ebeveyn'de Aile › Hesap, Leikki Mercek'te Hesap); mesaj ve kayıtları silmek. Tek bir çocuk profilinin silinmesini ve uygulamayı açamadığınızda hesabınızın silinmesini başvuruyla istersiniz |
| Verinin yurt içinde ya da yurt dışında aktarıldığı kişileri öğrenmek | Alıcıları ve ülkelerini yazarız | Hizmet Sağlayıcılar Listesi ([Hizmet Sağlayıcılar (Alt İşleyenler) Listesi](/yasal/alt-isleyenler)) |
| Düzeltme ve silmenin, verinin aktarıldığı kişilere bildirilmesi | Verinin aktarıldığı hizmet sağlayıcılara ve gerekiyorsa uzmana bildiririz | — |
| Yalnız otomatik sistemlerle yapılan bir analizin aleyhinize sonucuna itiraz | İtirazınızı inceleriz. Bugün sizin hakkınızda yalnız otomatik sistemlerle sonuç doğuran bir karar vermiyoruz | — |
| Kanuna aykırı işleme yüzünden uğradığınız zararın giderilmesi | Talebinizi inceler, gerekçeli yanıt veririz | — |
| Uzmanla paylaşımı durdurmak | Başvuru gerekmez | Leikki Ebeveyn › Uzmanım › uzmanınız › Uzmanı kaldır; erişim hemen biter |

## 6. Süre ve ücret

- Başvurunuzu, bize ulaştığı tarihten itibaren talebin niteliğine göre en kısa sürede ve **en geç 30 gün** içinde sonuçlandırırız.
- Yanıt **ücretsizdir**. Mevzuatın izin verdiği hâllerde bile ücret almıyoruz.
- Yanıtı yazılı ya da elektronik olarak, başvurduğunuz yolla veririz. Uygulama içi başvurunun yanıtı kayıtlı e-posta adresinize gider; uygulamada başvurunuzun durumu "Yanıtlandı" olur.
- Talebinizi reddedersek gerekçesini yazarız.

## 7. Çocuğunuz adına başvuru

- Leikki Oyun'da çocuğun ayrı bir hesabı yoktur; profilini veli Leikki Ebeveyn'de oluşturur. Çocuğun verisiyle ilgili talepleri veli yapar.
- **Ailede kayıtlı ebeveynseniz:** Leikki Ebeveyn › Aile › Hesap › Yasal ve gizlilik › KVKK başvurusu › "Kimin için?" › çocuğunuzu seçin. Ebeveyn hesabınız ve çocuğu eklerken verdiğiniz veli beyanı yeterlidir.
- **Ailede kayıtlı olmayan veli ya da vasi iseniz:** `destek@leikki.com.tr` (konu: "KVKK başvurusu"), yazılı ya da KEP yoluyla başvurun ve velayet ya da vesayetinizi gösteren belgeyi ekleyin.
- Çocuğun cihazının oyunla bağlantısını başvuru gerekmeden hemen kapatabilirsiniz: Leikki Ebeveyn › Aile › çocuk › Cihaz bağlantısını kaldır. Çocuğun profilinin ve ona bağlı verilerin (rutinler ve adımlar, mesajlar, oyun kaydı) silinmesini bu sayfadaki yollarla isteyebilirsiniz (tek çocuk profilinin silinmesi başvuruyla istenir; 30 gün içinde sonuçlandırılır); ailenin tamamı için hesabınızı silmeniz yeterlidir.

## 8. Uzmanla ilgili kayıtlar: kime başvurursunuz?

| Kayıt | Kime |
|---|---|
| Uzmanın birlikte çalıştığı aile hakkında girdiği kayıtlar (notlar, hedefler, değerlendirmeler, hedef davranışlar, seans kayıtları) | Bu kayıtların veri sorumlusu uzman ya da kliniğidir; biz onun adına saklayan veri işleyeniz. Başvurunuzu uzmanınıza ya da kliniğine yapın. Bize gelirse kliniğe iletir ve size bildiririz; kliniğe teknik olarak yardım ederiz. |
| Uzmanla paylaşımı durdurmak | Başvuru gerekmez: Leikki Ebeveyn › Uzmanım |
| Uzmanın sizi davet ederken girdiği bilgiler (adınız, e-postanız, çocuğun adı ve yaş grubu) | Davet kaydı kullanılmazsa en geç 3 gün, bağlanıp onaylanmazsa en geç 30 gün içinde kendiliğinden silinir. Daha önce silinmesini isterseniz bize yazın |
| Uzmanın kendi hesabı (uzmanlar için) | Bize |
| Ebeveynin girdiği kayıtlar (rutinler ve adımlar, davranış kayıtları ve davranış olayları, takip planı uygulama kayıtları) | Bize |

## 9. Hangi durumlarda talebi yerine getiremeyiz?

- Kimliğinizi doğrulayamazsak.
- Talep başka bir kişinin verisini kapsıyorsa (o kısmı ayıklarız).
- Veriyi kanunen saklamak zorundaysak (silme talebinde; yalnız o amaçla tutarız).
- KVKK md. 28/2'de sayılan hâllerde.
- Talep açıkça dayanaksızsa ya da kötüye kullanılıyorsa.

Her ret gerekçelidir.

## 10. Kurul'a şikâyet

Yanıtımızı eksik bulursanız aynı yoldan yeniden incelenmesini isteyebilirsiniz; Kurul'a şikâyet süreniz bu sırada işlemeye devam eder. Başvurunuz reddedilirse, yanıtımızı yetersiz bulursanız ya da 30 gün içinde yanıt vermezsek, yanıtımızı öğrendiğiniz tarihten itibaren 30 gün içinde ve her hâlde başvuru tarihinizden itibaren 60 gün içinde Kişisel Verileri Koruma Kurulu'na şikâyette bulunabilirsiniz (KVKK md. 14). Kurul'a şikâyetten önce bize başvurmanız gerekir.

## 11. Başvuru kayıtları

Başvurunuzu, kanalını, türünü, açıklamanızı, durumunu, tarihlerini ve yanıt özetini kayıt altına alırız. Bu kaydı yalnız yetkili ekip üyeleri görür; her işlem denetim kaydına geçer. Başvuru kapandıktan sonra 3 yıl saklanır.

Yürürlük tarihi: [TARİH] · İşleten, [ADRES] · `destek@leikki.com.tr`
$md$)
on conflict (key, version) do update set title = excluded.title, apps = excluded.apps,
  requires_acceptance = excluded.requires_acceptance, body_md = excluded.body_md, body_tpl = null
where public.legal_documents.status = 'draft';
