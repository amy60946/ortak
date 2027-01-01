# Gizlilik Politikası
| Anahtar | gizlilik | Sürüm | v7 | Durum | Taslak (25 Aralık 2026; panelde analiz ve destek, hukuk_notlari AD; yayımlanmadı; v6 taslağı önce yayımlanır |
| Nerede | Herkese açık adres (alan adı: `https://moyoapp.com.tr/yasal/gizlilik`); Moyo Oyun, Moyo Ebeveyn ve Moyo Mercek'in App Store sayfaları (Android sürümünde Google Play sayfaları); üç uygulamada Yasal ve gizlilik (Pofi Adası'nda ebeveyn kapısının arkasında); ClinicApp web sayfasının alt bilgisi; e-postaların altı | Dayanak | KVKK md. 4, 5, 6, 9, 10, 11, 12, 13; Aydınlatma Yükümlülüğünün Yerine Getirilmesinde Uyulacak Usul ve Esaslar Hakkında Tebliğ; Apple App Review 5.1.1–5.1.2 |

> Taslak (iç not, yayımlanmaz). 20 Kasım 2026: 14 Kasım kararları, çekirdek maddeler, Moyo adları, deneme 14 gün (sürüm v1 kaldı).
> 20 Kasım 2026 (ikinci tur, kullanıcının avukat sorularına yanıtları): Moyo/Platform tanımı, tıbbi cihaz cümlesi, genel ilke (1. bölüm), konum cümlesi (3. bölüm), uzman kayıtlarında veri işleyen rolü (4. bölüm; A/B kapandı), belge yükleme çıktı, uzman–aile ilişkisi (8. bölüm), aktarım amacı (10. bölüm), saklama süreleri dolduruldu (12. bölüm), kampanya izni (15. bölüm).
> 23 Kasım 2026: ebeveyn eğitimi ve kısa ebeveyn dersleri lansmanda kapalı (kullanıcı kararı; bayrak `parent_training`); 3, 4 ve 8. bölümden çıkarıldı, özgün metin `hukuk/ek-ebeveyn-egitimi.md` (sürüm v1 kaldı).
> 7 Aralık 2026: ücretsiz planlar (`migrations/20261201120000_free_plans.sql`, uygulandı 7 Aralık 2026; `hukuk_notlari.md` U): Moyo Ebeveyn ücretsiz (satış yok), deneme kalktı; Moyo Mercek ücretsiz plan (3 aile) + Pro / Klinik. 3. bölüm (Moyo Ebeveyn ücret, Moyo Mercek üyelik), 5 (amaç tablosu), 10 (saklama: e-posta özeti). Sürüm v1 kaldı.
> 8 Aralık 2026: deneme geçmişi (e-posta özeti, `trial_history`) kaydı kalktı (kullanıcı kararı, Koordinatör 3: "Durdur ve sil"; `supabase/migrations/20261208100000_trial_history_stop.sql`, uygulandı 8 Aralık 2026: sunucu özeti yazmaz, eski satırlar silindi). Bu metinden e-posta özeti satırları çıkarıldı; yasal tohum `migrations/20261208110000_legal_seed.sql` aynı gün, ondan sonra uygulandı.
> 10 Aralık 2026: v2 taslağı (KVKK İlke Kararı 2026/347, Apple 5.1.1, olgu denetimi; değişiklik listesi hukuk/surumler/degisiklikler-2026-12-10/). Yayımlanmadı.
> 12 Aralık 2026: v2 son taslak (araştırma hukuk/surumler/arastirma-2026-12-12.md; tanıtım siteleri (5A), Android, RevenueCat olgusu, açmadan silme, tanıtım iletisi; değişiklik listesi hukuk/surumler/degisiklikler-2026-12-12/). Sürüm v2 kaldı. Yayımlanmadı.
> 14 Aralık 2026: Expo yolu kaldırıldı (5. ve 10. bölüm), sağlık verisi dayanağı notlarda çözüldü (değişiklik listesi hukuk/surumler/degisiklikler-2026-12-14/). Sürüm v2 kaldı. Yayımlanmadı.
> 22 Aralık 2026: v4 toplu güncelleme taslağı (hukuk_notlari 32 Ek; araştırma hukuk/surumler/arastirma-2026-12-22.md): 7. bölüm çocuğa hatırlatma (sayısız), 5. bölüm hatırlatma kaydı ve 5651 trafik kaydı, 6. ve 12. bölüm, 2. bölüm kamera (okuma cihaz içinde), 16. bölüm sürüm yerine yürürlük tarihi. Koordinatör kararı, Oguz'un 21 Aralık yetkisiyle.
> 23 Aralık 2026: v5 toplu güncelleme taslağı (hukuk_notlari Y; akislar 33): Google ve Apple ile giriş: 3. ve 4. bölüm alınan veri, 10. bölüm sağlayıcı satırları ve bağımsız sorumluluk cümlesi, 13. bölüm Apple izni. Yayımlanmadı; Oguz onayı bekler.
> 26 Aralık 2026 (Oguz kararı 25 Aralık 22.07): 3. bölüm ve 12. bölüm saklama tablosunda e-postası onaylanmamış, hiç girilmemiş şifreli kayıt: onay isteyen en çok iki tanıtımsız hatırlatma (tarih ve silinme yazmaz; Oguz 26 Aralık, ortak PR 511), sonra kalıcı silme; Google / Apple doğrulamasında boş kaydın kalkması (ortak PR 509). Süreler `hukuk/42` 1b.
> 24 Aralık 2026: v6 taslağı (yalnız bilgi, yeniden onay yok): 3. bölümde ve 12. bölüm saklama tablosunda tamamlanmamış Google / Apple kaydının kendiliğinden silinmesi (`migrations/20261223210000_social_signup_cleanup.sql`; süre `hukuk/42`'de, metinde "kısa süre": değişebilecek sayı yazılmaz). Aynı taslağa 24 Aralık öğleden sonra eklendi: çocuğun "Yapamam" işaretleri ve nedeni (2., 3. ve 8. bölüm; uzman bunu görür: Moyo'daki rıza ekranının "Paylaşılır" listesi `clinicTexts.ts`, Uzman Hizmet Sözleşmesi 7.5, clinic-app `src/lib/clinic.ts` `decline_reason`) ve uzmanın gördüğü davranış kaydında ses kaydı (clinic-app `AbcVoice`); 8. bölümdeki uzman listesi, uzmanın koddaki erişimiyle bire bir yazıldı (ebeveyn adları, adım notu ve motivasyon, "Bugün olmadı", takip planı zorluk/engel/not, adım durum geçmişi `completion_events`, onayda verilen Güneş Taşı sayısı `completions.stones`). Yayımlanmadı; Oguz onayı bekler.
> 28 Aralık 2026: son hizalama (rapor 2026-12-28): 4. bölüm ve uzmanın rolünde takip planı çıktı (Moyo Mercek'ten koddan çıktı); 8. bölüm "Uzman ne görür?" Açık Rıza Metinleri 1.1 ile yeniden eşitlendi (takip planı ve dersler çıktı), "Siz ne görürsünüz?" takip planı çıktı; 9. bölümde "Uzmanınızın yorumu" çıktı.
> 28 Aralık 2026 (ikinci tur): uzman kayıtları aile ya da çocuk silinince 30 gün salt okunur kalır, uzmana bildirim, notların dökümü (Oguz, son rapor Karar 5); ürün değişikliği tamamlanmadan bu metin yayımlanmaz.
> 28 Aralık 2026 (üçüncü tur): isteğe bağlı iki adımlı doğrulama, Moyo Mercek otomatik kilidi ve uzman erişim kaydı (Oguz, son rapor Karar 4; `sozlesme/uzman-guvenligi.md`): 4. bölüme erişim kaydı, 11. bölüm, 12. tablo. Sunucu ve ekranlar yayımlanmadan bu metin yayımlanmaz. 12. bölümde imha süresi `42` ile eşitlendi (en geç 3 ay; T40); 3. bölümde takip planı kalıntısı çıktı (Moyo'dan da çıkıyor). Tanışmadaki rızaya bağlı sorular ilk mağaza sürümünde yok (Oguz, 28 Aralık 2026: mağaza etiketine Sağlık eklenmez; sıklık soruları sonraki sürümde `tanisma-yanitlari-v2` ile gelir, taslak `hukuk/taslak-tanisma-yanitlari-v2.md`; "hangi uzmanla çalışıyor" sorusu kalıcı olarak kalktı). 3. bölüm tanışma paragrafı ve 9. bölüm ekip erişimi.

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
> **Haklarınız:** Verinizi görebilir, düzeltebilir, silebilir, hesabınızı uygulamanın içinden kapatabilirsiniz. Uygulamayı telefonunuzdan kaldırmak hesabınızı ve kayıtlarınızı silmez. Uygulamayı açamıyorsanız hesabınızın silinmesini e-postayla ya da destek formumuzla da isteyebilirsiniz (13. bölüm). Uzmanla paylaşım için verdiğiniz açık rızayı istediğiniz an geri alırsınız. Başvuru: uygulamada Yasal ve gizlilik › KVKK başvurusu ya da `destek@moyoapp.com.tr` (konu: "KVKK başvurusu"). 30 gün içinde ücretsiz yanıt veririz.

## 1. Biz kimiz, bu metin neyi kapsar?

"İşleten": Moyo'yu işleten gerçek kişi **[AD SOYAD]** (adres ve iletişim aşağıda); bütün yasal metinlerimizde bu kişi "İşleten" diye anılır. "Moyo" ya da "Platform": İşleten tarafından işletilen uygulamaların (Moyo Ebeveyn, Moyo Oyun, Moyo Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer. Bu politika Moyo'nun üç uygulamasını, bu uygulamaların internet sayfalarını ve gönderdiği e-postaları kapsar:

- **Moyo Ebeveyn**: ebeveyn uygulaması (iPhone ve iPad; telefonda "Moyo" adıyla görünür),
- **Moyo Oyun**: çocuğun oyunu (iPhone, iPad ve Android),
- **Moyo Mercek (ailelere dönük ekranlarda Moyo Uzman)**: uzman uygulaması (iPhone, iPad ve web).

Uygulamaların Android sürümleri yayımlandığında bu politika onları da kapsar; Android'e özgü farklar ilgili bölümlerde "Android sürümünde" diye yazılıdır. Moyo'yu tanıtan internet sitelerimiz 5A. bölümdedir.

Kişisel verilerinizin veri sorumlusu İşleten'dir:
**[AD SOYAD]**, [ADRES], MERSİS/VKN: [MERSİS/VKN]
E-posta: `destek@moyoapp.com.tr` (bütün konular; kişisel veri başvurularında konu satırına "KVKK başvurusu" yazmanızı rica ederiz).

Bu metinde "biz", Moyo'yu işleten bu kişiyi (veri sorumlusunu) anlatır.

Bu politika genel çerçevedir. Hangi verinin hangi hukuki sebeple işlendiğini kişiye göre ayrı ayrı anlatan metinlerimiz şunlardır:

| Kim için | Metin |
|---|---|
| Ebeveynler | Ebeveyn Aydınlatma Metni (`aydinlatma-ebeveyn`) |
| Uzmanlar | Uzman Aydınlatma Metni (`aydinlatma-uzman`) |
| Moyo Oyun'u oynayan çocuk ve velisi | Çocuk ve Veli Aydınlatma Metni (`aydinlatma-cocuk`) |

Bu politika ile aydınlatma metinleri birlikte okunur.

**Hizmetimizin sınırı:** Moyo sağlık hizmeti sunmaz, tanı koymaz, tedavi önermez; hiçbir gösterge tanı ya da puan değildir. Acil durum ve kriz hizmeti değildir; acil durumda **112** aranır. Moyo sağlık hizmeti, uzaktan sağlık hizmeti ya da tıbbi cihaz değildir; tıbbi bir amaçla tasarlanmamıştır. Uzman istihdam etmeyiz; uzman ile aile arasında aracılık ya da yönlendirme yapmayız. Moyo Mercek, uzmanın kendi tanıdığı aileyle çalışması için bir araçtır.

**Kayıtların niteliği:** Uygulamadaki kayıtlar, kullanıcıların kendi girdiği takip kayıtlarıdır. Moyo bu kayıtları saklar ve gösterir; bir sağlık kaydı, hasta dosyası ya da arşiv sistemi tutmaz.

**Genel ilke:** Moyo, kullanıcıların kendi kayıtlarını tutması ve isterse paylaşması için bir araç sunar. Moyo; ebeveyn, çocuk ve uzman arasındaki ilişkinin, kullanıcıların girdiği kayıtların ve bu kayıtlara dayanarak verilen kararların tarafı değildir ve bunlar için bir sorumluluk ya da yükümlülük üstlenmez. Bu ilke yasanın izin verdiği en geniş ölçüde geçerlidir; kast, ağır kusur, tüketicinin vazgeçilemez hakları ve kişisel verilerin korunmasına ilişkin kanuni yükümlülükler saklıdır. Her kullanıcı kendi girdiği kayıttan sorumludur.

## 2. Moyo Oyun

**Nasıl bağlanır?** Çocuğun e-postası ya da şifresi yoktur. Ebeveyn, Moyo Ebeveyn'de çocuğu için bir profil oluşturur. Sonra Moyo Ebeveyn'in gösterdiği 15 dakika geçerli, tek kullanımlık kodu ya da QR kodu çocuğun cihazına girer. Cihaz bu profile bağlanır ve cihazda kimliği belirsiz bir oturum açılır.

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

**Satın alma ve reklam:** Moyo Oyun'da uygulama içi satın alma ve reklam yoktur. Dış bağlantılar ve ayarlar ebeveyn kapısının arkasındadır.

**İnci:** Oyundaki İnci yalnız ebeveynin onayladığı maceralarla kazanılır ve yalnız oyun içi eşyalara harcanır. Para değildir, satın alınamaz, paraya çevrilemez.

**Kim görür?** Ailedeki ebeveynler. Ebeveyn çocuğu bir uzmanla paylaşırsa uzman çocuğun rutinlerini, adımlarını, "Yaptım" ve "Yapamam" kayıtlarını ("Yapamam" nedeni dahil) görür; oyun kaydını, İnci'yi, Güneş Taşı bakiyesini ve aile içi mesajları görmez.

## 3. Moyo Ebeveyn

**Hesap:** Ad, takma ad, simge, e-posta. Şifreniz bizde açık hâlde durmaz; yalnız kimlik doğrulama sağlayıcımızda geri çevrilemez biçimde (özetlenmiş) saklanır. Google ya da Apple ile girerseniz (isteğe bağlı; Apple yalnız iPhone ve iPad'de): o hesaptaki adınız, e-posta adresiniz (Apple'da isterseniz Apple'ın verdiği gizli iletme adresi) ve sağlayıcının o hesap için verdiği kimlik. Google profil fotoğrafının adresini de gönderir; onu kullanmayız ve göstermeyiz. Şifreniz bize gelmez; rehber, takvim ya da dosyalarınıza erişim istemeyiz. Kullanım Koşullarını kabul edip kaydı tamamlamadan hesap açılmaz; vazgeçerseniz bu bilgiler silinir, kaydı yarıda bırakırsanız da kısa süre içinde kendiliğinden silinir. E-posta ve şifreyle açılan bir kayıtta e-posta adresiniz onaylanmaz ve hesaba hiç girilmezse, adresinizi onaylamanızı hatırlatan kısa bir e-posta göndeririz; onay gelmezse aynı e-postayı bir kez daha göndeririz. Bu e-postalar yalnız onay içindir, tanıtım içermez. Adres kayıttan sonra kısa bir süre içinde onaylanmazsa kayıt kendiliğinden ve kalıcı olarak silinir (ilk hatırlatma geç gittiyse bu süre hatırlatmadan sonra yeniden tanınır); geride yalnız kimseye bağlı olmayan günlük sayı kalır. Hiç hatırlatma gönderilemediyse kayıt silinmez. Davetle açılan hesaplara ve kullanım koşullarını kabul ettiğiniz ya da içinde çocuk profili, danışan veya başka bir üye bulunan hesaplara dokunulmaz. Aynı adresi daha sonra Google ya da Apple ile doğrularsanız, o adresle başlanıp boş kalmış şifreli kayıt kaldırılır.

**Aile ve çocuklar:** Aile adı; çocuk profilleri (ad ya da takma ad, simge ya da isteğe bağlı profil fotoğrafı, yaş grubu; isteğe bağlı cinsiyet ve doğum günü). Çocuğun fotoğrafını profil resmi olarak eklerseniz fotoğraf yalnız ailenize ve çocuğunuzun cihazına açık, özel bir depolama alanında durur; uzman görmez (ona hazır simge gösterilir). Ailenize ikinci bir ebeveyn davet edebilirsiniz; o da aile verisini görür.

**Günlük kullanım:** Rutinler ve adımlar, tekrarlar, hatırlatmalar; çocuğun "Yaptım" ve "Yapamam" işaretleri ("Yapamam" nedeni dahil) ve sizin onayınız ya da reddiniz (isteğe bağlı not ve neden); ödüller; Güneş Taşı ve İnci hareketleri (taş düşürdüğünüzde yazdığınız neden dahil).

**Mesajlar:** Çocuğunuzla aranızdaki yazılar, fotoğraflar, sesli mesajlar, çıkartmalar ve okundu bilgisi. Mesajlardaki fotoğraf ve sesler yalnız ailenize açık, özel bir depolama alanında tutulur.

**Davranış kayıtları:** Yaşanan zor bir anın öncesi, davranış ve sonucu; şiddet derecesi; isteğe bağlı ses kaydı.

**Davranış olayları:** Uzmanınız bir hedef davranış için kayıt istediyse bildirdiğiniz olaylar: tarih ve saat; kayıt türüne göre kaç kez olduğu, öncesi ve sonrası ya da süresi; denediğiniz strateji ve çocuğun buna tepkisi (sizin gözleminizdir, puan değildir).

Moyo'daki kayıtlar, kullanıcıların uygulamayı kullanma alışkanlığına ilişkin kendi girdiği takip kayıtlarıdır; Moyo sağlık verisi ya da başka özel nitelikli veri istemez ve bu amaçla işlemez. Serbest metin alanlarına tanı, ilaç ya da sağlık bilgisi yazmamanızı isteriz. Yine de bu alanlara yazılanlar dahil bütün kayıtlarınız korunur: başka aileler göremez, bir uzmana yalnız açık rızanızla açılır.

**Tanışma yanıtları:** İlk kurulumda verdiğiniz yanıtlar (hedefler, bizi nereden duyduğunuz, çocuğun düzeni, ilgi alanları, motive edenler gibi). Bunları uygulamayı size göre ayarlamak, size destek vermek ve **kimliksiz toplamlar** hâlinde ürünü geliştirmek için kullanırız. Tanı, ilaç, çocuğun bir uzmanla çalışıp çalışmadığı ya da davranışlarının sıklığı sorulmaz.

**Uzman paylaşımı:** Uzmanla paylaşım onaylarınız (hangi metnin hangi sürümünü, ne zaman onayladığınız). Ayrıntı 8. bölümde.

**Ücret:** Moyo Ebeveyn ücretsizdir; uygulamada satın alma ya da abonelik yoktur. Daha önce App Store'dan bir abonelik satın alındıysa satıcı Apple'dır; kart bilgileriniz bize gelmez, biz yalnız aboneliğin durumunu (ürün, dönem sonu, işlem kimliği) görürüz.

**İzinler:** Mikrofon (sesli mesaj ve davranış kaydındaki ses kaydı için, yalnız siz kayda bastığınızda), fotoğraflar (mesaja fotoğraf eklemek ve isterseniz çocuğun profil fotoğrafını seçmek için), bildirimler. İzinleri telefonunuzun ayarlarından istediğiniz an kapatabilirsiniz.

**Kim görür?** Ailenizdeki diğer ebeveyn(ler). Çocuğunuz oyunda kendi maceralarını, sizinle yazışmalarını ve ödüllerini görür. Uzman yalnız sizin izninizle (8. bölüm).

## 4. Moyo Mercek

**Hesap:** Ad, unvan, e-posta, klinik adı, ekipteki rol. Google ya da Apple ile girişte Moyo Ebeveyn için 3. bölümde yazılanlar aynen geçerlidir.

**Karşılama anketi:** Meslek, karşılaşılan zorluklar, yararlı bulunan özellikler, gelme nedeni. Kimliksiz toplamlar hâlinde ürünü geliştirmek için kullanılır.

**Aileyle ilgili kayıtlar:** Uzmanın birlikte çalıştığı aile için girdiği notlar (aile görmez), hedefler ve değerlendirmeler, rutin ve adım önerileri, kayıt istediği hedef davranışlar ve stratejileri, etiketler. Uzman bu alanlara tanı, ilaç ya da sağlık bilgisi yazmamaya özen gösterir.

**Davet bilgileri:** Uzman bir aileyi davet ederken ebeveynin adını ve e-postasını, çocuğun adını ya da takma adını ve yaş grubunu girer. Bu bilgi yalnız daveti iletmek ve ebeveynin onayına sunmak için tutulur. Kullanılmayan davet 3 günde, bağlanmış ama onaylanmamış davet en geç 30 günde silinir. Davet 3 gün geçerlidir; davet başına ebeveyne en çok 3 e-posta (ilk gönderim ve yeniden gönderimler) gider. Bu e-postalar reklam içermez; çocuğun adı ve sağlık bilgisi e-postaya yazılmaz.

**Üyelik:** Moyo Mercek 3 aileye kadar ücretsizdir; daha fazla aile için ücretli paket (Pro ya da Klinik) App Store (Android sürümünde Google Play) üzerinden satılır; kart bilgisi bize gelmez. Paket bitince klinik ücretsiz plana döner; ilk bağlanan 3 aile dışındaki ailelerin verisi silinmez ama uzman o aileleri ücretli paket alınana kadar göremez.

**Web:** Moyo Mercek'in web sürümü yalnız oturumu açık tutmak ve seçimlerinizi hatırlamak için zorunlu tarayıcı depolaması kullanır; analiz ya da reklam çerezi yoktur. Ayrıntı: Web Çerez Politikası (`cerez-clinicapp-web`).

**Erişim kaydı:** Uzmanın bir çocuğun dosyasını açması, rapor ya da ilerleme notunu yazdırması veya kopyalaması ve kayıtlarda yaptığı ekleme, değiştirme ve silme; hangi uzman, hangi çocuk, hangi işlem ve ne zaman bilgisiyle silinemez bir kayda yazılır. Kayda ad, not ya da davranış metni yazılmaz. Bu kayıt uygulamada aileye ve uzmana gösterilmez; ekibimizin en yetkili rolü yalnız güvenlik ve kötüye kullanım incelemesi, veri ihlali, başvurular ve kanuni yükümlülük için gerekçe yazarak bakar (11. bölüm).

**Uzmanın aile kayıtlarında rolümüz:** Uzmanın birlikte çalıştığı aile hakkında girdiği notlar, hedefler, değerlendirmeler ve öteki kayıtlar bakımından veri sorumlusu uzman ya da kliniğidir; biz bu kayıtları onun adına ve talimatıyla saklayan **veri işleyeniz**. Uzman girdiği her kaydı kendi beyanıyla ve kendi sorumluluğunda girer; Moyo bu içeriği denetlemez, doğrulamaz, bunun için sorumluluk ya da yükümlülük üstlenmez. Bu kayıtlarla ilgili başvurular öncelikle uzmana ya da kliniğe yapılır; biz uzmana teknik olarak yardım ederiz.

## 5. Üç uygulamada ortak kayıtlar

- **Kullanım kayıtları:** Uygulamayı açtığınız günler, oturum sayısı, uygulama sürümü, platform ve hangi ekranın ya da özelliğin kullanıldığını gösteren olay adları. Bu kayıtlarda serbest metin, mesaj içeriği ya da sağlık bilgisi yoktur. Kendi sunucumuzda tutulur; üçüncü taraf analiz aracına gitmez. Amaç: hizmetin çalıştığını ölçmek, hataları bulmak, ürünü geliştirmek.
- **Hata kayıtları (Moyo ve Moyo Mercek):** Uygulamada bir ekran hata verirse hatanın türü, ekran adı, uygulama sürümü, platform ve işletim sisteminin ana sürümü, sizinle ilişkilendirilmeden kendi sunucumuzda tutulur. Bu kayıtlarda hesap, çocuk, oturum ya da cihaz kimliği, IP adresi ve hatanın yazılı mesajı yoktur; üçüncü taraf hata izleme aracına gitmez. Bağlantı yoksa kayıt gönderilene kadar cihazınızda kısa bir süre bekleyebilir; gönderilince ya da süresi dolunca cihazdan silinir. Amaç: hataları bulup düzeltmek.
- **Bildirim kayıtları:** Size giden uygulama içi bildirimler ve okunup okunmadığı. Anlık bildirimin başlığında ya da metninde çocuğunuzun adı, adımın ya da ödülün adı, uzman önerisinin başlığı ve çocuğunuzun yazdığı mesajın başı (en çok 120 karakter) görünebilir (ör. "Efe adımı tamamladı: Diş fırçala"); bu metin Apple'ın bildirim hizmetiyle, Android sürümünde Google'ın bildirim hizmetiyle (Firebase Cloud Messaging) telefona iletilir. Bildirim metnine sağlık bilgisi konmaz. Çocuğa giden hatırlatmaların kaydı da tutulur (hangi adım, hangi gün, gönderildi mi ya da neden atlandı).
- **Trafik kaydı:** Moyo Ebeveyn ve Moyo Oyun'un açıldığı ve aile mesajı gönderildiği zaman ile o andaki IP adresi. Mesajın içeriği bu kayda yazılmaz. Aile içi mesajları barındırdığımız için 5651 sayılı Kanun'un istediği kayıttır; yalnız yetkili makamın usulüne uygun talebinde kullanılır.
- **Giriş kodu deneme kayıtları:** Kod tahminiyle kötüye kullanımı önlemek için hatalı denemeler IP adresiyle birlikte kısa süre (15 dakika ile 1 gün arası) tutulur.
- **Onay kayıtları:** Hangi metni (Kullanım Koşulları, aydınlatma metni, açık rızalar) hangi sürümüyle ve ne zaman onayladığınız.
- **Ekip işlemleri kaydı:** Ekibimizin hesabınızda yaptığı her işlem gerekçesiyle, değiştirilemez bir kayda yazılır.
- **Destek ve başvurular:** Destek formundan ya da e-postayla yazdığınızda e-posta adresiniz, (yazdıysanız) adınız, seçtiğiniz uygulama ve konu, mesajınız ve yazışmamız; KVKK başvurularınızın kaydı. Destek formu yetişkinler içindir.
- **Cihazda kalanlar:** Görünüm tercihleriniz (ör. renk, takvim görünümü, menü düzeni) yalnız kullandığınız cihazda ya da tarayıcıda tutulur, bize gönderilmez.

## 5A. Tanıtım sitelerimiz

Moyo'yu tanıtan internet sitelerimiz (`moyoapp.com.tr` ve `moyoapp.com.tr/uzman`) yetişkinlere yöneliktir. Ayrıntı: **Tanıtım Siteleri Çerez Politikası** (`cerez-tanitim`).

- **Çerezsiz sayım:** Kaç kişinin hangi sayfayı açtığını, çerez kullanmadan ve IP adresinizi kaydetmeden toplu olarak sayarız: açılan sayfa, sizi gönderen sitenin adı, kampanya etiketi, dokunulan düğmenin türü ve cihaz türü (telefon, tablet, bilgisayar). Tarayıcınız izlenmek istemediğinizi bildiriyorsa (Do Not Track ya da Global Privacy Control) sayım yapılmaz. Sayım kişiyi tanıtmaz, kendi sunucumuzda tutulur.
- **Ölçüm aracı:** Google Analytics yalnız tanıtım sitelerinde ve yalnız çerez bandında onay verirseniz yüklenir; onay vermezseniz hiç yüklenmez. Hangi verinin kime ve hangi ülkeye gittiği ve dayanağı Tanıtım Siteleri Çerez Politikası'ndadır. Reklam çerezi ya da pikseli kullanılmaz. Bu araç Moyo uygulamalarında ve çocuğa ait verilerde kullanılmaz.
- **Önizleme kilidi:** Yayına hazırlanan sayfalar ekibimize kilitlidir. Kilit, giriş yapanı tanımak için zorunlu bir güvenlik çerezi kullanır.

## 6. Hangi amaçla ve hangi hukuki sebeple?

| Amaç | Hukuki sebep (KVKK) |
|---|---|
| Hesap açmak ve girişinizi sağlamak (isterseniz Google ya da Apple ile), aileyi ve çocuk profilini kurmak, çocuğun cihazını bağlamak, adım, onay ve ödül akışını, mesajlaşmayı ve oyunu çalıştırmak | Sözleşmenin kurulması ve ifası (md. 5/2-c) |
| Üyeliği ve ücretsiz plan sınırını yönetmek | Sözleşmenin ifası (md. 5/2-c) |
| Kod denemelerini sınırlamak, güvenlik ve ekip işlemlerini kayda almak | Meşru menfaat (md. 5/2-f) |
| İçeriksiz kullanım ölçümü; kimliksiz toplamlarla ürünü geliştirmek, hatalı çalışan işlevleri bulmak ve yapılan değişikliklerin işe yarayıp yaramadığını ölçmek (tek bir aile ya da çocuğun tanınamayacağı büyüklükte gruplar; rutin, onay, ödül, İnci, hatırlatma, üyelik ve davranış kayıtlarının yazıları değil, yalnız sayıları; davranış kayıtlarına yazılanlar okunmaz; tek istisna: rutin adı yalnız kendi veritabanımızda otomatik olarak bir konu adına (ör. ödev, uyku) çevrilir; ad kimseye gösterilmez, kopyalanmaz ve yapay zekâ servisine gönderilmez) | Meşru menfaat (md. 5/2-f) |
| Aileleri Moyo Ebeveyn'i kullanma biçimine göre gruplamak (aile grupları: kayıt tarihi, uygulamaya girilen günler, oyunun bağlı olup olmaması) ve buna göre destek önceliği belirlemek, sorun yaşayan hesapları bulmak, ürünün odağını seçmek. Gruplar fiyat, erişim ya da tanıtım farkı için kullanılmaz; çocuğun verisi, uzman bağlantısı ve tanışma yanıtları gruplara girmez | Meşru menfaat (md. 5/2-f); itiraz hakkınız 14. bölümde |
| Rutini zorlaşan ailelere uygulama içinde rutin önerisi ve destek sunmak için çocuğun Moyo'daki rutin gidişine bakmak (rutin tamamlama oranı, "Yapamam" yanıtları, onay bekleyen adımlar, son 12 hafta). Bu incelemede çocuğun adı gösterilmez, yalnız yaş grubu görünür; puan, tanı ya da risk derecesi üretilmez; davranış kayıtları, mesajlar ve uzman kayıtları girmez | **Meşru menfaat** (md. 5/2-f). Moyo Ebeveyn'de **Aile › Hesap**'tan istediğiniz an kapatırsınız; ailede bir ebeveyn kapatınca ailedeki hiçbir çocuğun gidişine bakılmaz |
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
- Moyo Oyun'da ve çocuğa ait verilerde üçüncü taraf analiz, reklam ya da izleme aracı kullanılmaz. Oyun verisi reklam ya da analiz için kimseye verilmez; bildirim göndermek için yalnız Apple'ın bildirim hizmeti kullanılır (Android sürümünde çocuğa anlık bildirim gönderilmez). Kullanım kayıtları yalnız kendi sunucumuzda tutulur (5. bölüm).
- Çocuğun telefonunda izin verildiyse çocuğun cihazına anlık bildirim gider: ara sıra genel bir haber ya da ebeveynin seçtiği saatte adım hatırlatması. Bu ayar açık başlar; ebeveyn Moyo Ebeveyn'den istediği an kapatabilir. Sıklığı sınırlıdır; ebeveyn ayarlar ve duraklatabilir. Metin geneldir; rutin ya da macera adı, not ya da kişi adı taşımaz.
- Çocuğa oyunun içinde, yaşına uygun dille kısa bir bilgi gösterilir (`aydinlatma-cocuk`).
- Veli, çocuğun verisini Moyo Ebeveyn'den görür ve düzeltir; cihaz bağlantısını kapatabilir; hesabını silerek (ailede başka ebeveyn yoksa) aileyi ve çocuk profillerini silebilir; tek bir çocuk profilinin ya da yalnız oyun yedeğinin silinmesini başvuruyla isteyebilir (13. bölüm); çocuk adına KVKK başvurusu yapabilir.
- Çocuğun verisi bir uzmanla yalnız velinin açık rızasıyla paylaşılır.

## 8. Uzmanla paylaşım

- **Uzmanları doğrulamıyoruz.** Uzmanın kimliğini, unvanını ve meslek yetkisini kontrol etmeyiz; uzman hakkında bir doğrulama ya da yetki beyanı göstermeyiz. Uzmanın adı ve unvanı kendi beyanıdır. Paylaşmadan önce uzmanı gerçek hayatta tanıdığınızdan emin olun.
- **Paylaşımı siz başlatırsınız.** Uzmanın davetini açarsınız, çocuğun bilgisini kontrol edersiniz, "Bu uzmanı tanıyorum ve çocuğun velisiyim" kutusunu işaretler ve açık rıza verirsiniz.
- **Uzman ne görür?** Paylaştığınız çocuğun profil bilgilerini (ad ya da takma ad, simge, yaş grubu; girdiyseniz doğum günü ve cinsiyet) ve ailedeki ebeveynlerin adını; çocuğa verilen rutin ve adımları, adımların durumunu ve değişiklik geçmişini; çocuğun "Yaptım" ve "Yapamam" işaretlerini ("Yapamam" nedeni, çocuk seçtiyse); onay ve ret kararlarınızı (verdiğiniz Güneş Taşı sayısı dahil), adıma eklediğiniz notu ve motivasyon yanıtınızı; davranış kayıtlarını (eklediyseniz ses kaydı dahil), bildirdiğiniz davranış olaylarını ve "Bugün olmadı" işaretlerini; randevulara verdiğiniz yanıt ve notu; uzmanın önerilerine verdiğiniz kararları. Paylaşımdan önceki rutin ve davranış geçmişi de görünür. Bunlar uygulamada sizin ve çocuğunuzun bıraktığı kayıtlardır. Bu kayıtları davet eden uzman, kliniğin sahibi ve sahibin bu paylaşımı atadığı ekip üyeleri yalnız sizin açık rızanızla görür; paylaşımı durdurduğunuz an erişimleri biter. Uzman bunları yalnız okur, değiştiremez. Aile içi mesajları (fotoğraf ve sesler dahil), İnci hareketlerini, Güneş Taşı bakiyesini ve harcamalarını, ödülleri, oyun kaydını ve tanışma yanıtlarınızı görmez.
- **Siz ne görürsünüz?** Uzmanın gönderdiği rutin ve adım önerilerini ve kaydetmenizi istediği hedef davranışları. Uzmanın kendi notlarını görmezsiniz.
- **Uzman değişirse:** İsterseniz, ayrı bir açık rızayla, önceki uzman(lar)ın kayıtları yeni uzmanınıza yalnız okunur olarak açılır. Önceki uzmanın adı ve iletişim bilgileri gösterilmez.
- **Geri alma:** Paylaşımı ve önceki kayıtların aktarımını Uzmanım bölümünden istediğiniz an durdurursunuz. Uzmanın erişimi hemen sona erer.
- **Davetten önce:** Uzmanınız sizi davet ederken çocuğunuzun adını ve yaş grubunu girmiş olabilir. Bu bilgi siz onaylayana kadar yalnız davet kaydında durur; onaylamazsanız ya da süre dolarsa silinir.
- **Uzman ile aile arasındaki ilişki:** Uzman ile aile arasındaki mesleki ilişki (hizmet, ücret, randevu, iletişim ve öneriler) yalnız onların arasındadır; Moyo bu ilişkinin tarafı, aracısı ya da güvencesi değildir. Her kullanıcı kendi girdiği kayıttan sorumludur.

## 9. Ekibimizin erişimi

Ekibimiz hesap bilgilerinize ve kullanım kayıtlarınıza yalnız şu amaçlarla bakar: destek talebinizi yanıtlamak, güvenlik ve kötüye kullanım incelemesi, abonelik sorunları ve kanuni yükümlülükler.

- Giriş iki adımlı doğrulamayla yapılır; her ekip üyesinin yalnız işine yeten bir rolü vardır.
- Bir şeyi değiştiren her işlem için gerekçe yazılır ve işlem değiştirilemez, silinemez bir kayda geçer.
- **Destek için kayıtlarınıza bakmak:** destek talebinizde ekibimizin en yetkili rolü (sahip), talep numarasını ve gerekçesini yazarak, yalnız o aile için son 90 günün rutinlerini, ödül ve İnci hareketlerini ve davranış kayıtlarınızı görebilir. Davranış kaydının yazılı kısmı yalnız talebiniz bir davranış kaydıyla ilgiliyse açılır. Kayıtlarınız yalnız ailenize kayıtlı bir ebeveynin, kayıtlı e-posta adresinden yazdığı talep üzerine açılır. Her açılış gerekçesiyle silinemez bir kayda geçer; istediğinizde açılışların listesini veririz.
- **Yazılı isteğinizle düzeltme:** ekibimiz bir kaydı yalnız hesabınıza kayıtlı e-posta adresinden yazdığınız ve "Bu talebi siz mi gönderdiniz?" sorumuza aynı adresten onay verdiğiniz istek üzerine düzeltir. Düzeltilebilenler: çocuğun adı ve doğum günü; ebeveynin adı ve takma adı; rutinin başlığı, açıklaması, başlangıç ve bitiş günü, hatırlatması; davranış kayıtlarının ve uzmanınıza bildirdiğiniz davranış olaylarının zamanı, yazıları, şiddeti, sayısı ve süresi. Silme, onay, İnci ya da Güneş Taşı değişikliği bu yolla yapılmaz. Eski ve yeni değer, isteğiniz ve gerekçe 3 yıl saklanır; hesabınızı silerseniz değerler silinir. Düzeltilen kayıtta "destek tarafından düzeltildi" işareti görünür; kayıt uzmanınızla paylaşılıyorsa uzmanınız da görür.
- Mesaj içerikleri, fotoğraflar ve ses kayıtları ekip ekranlarında **gösterilmez**.
- **Uzman kayıtları:** uzmanın notları, seans kayıtları ve aileye gönderdiği raporlar için veri sorumlusu uzmandır; biz onun adına ve talimatıyla işleriz. Uzmanın notları, seans kayıtları ve rapora kendi yazdığı not ("Uzmanınızın notu") destek ve yönetim ekranlarında gösterilmez; ekibimiz bunları açmaz ve düzeltmez. Ekibimizin en yetkili rolü, uzmanın ya da ailenin destek talebini çözmek, hizmetin düzgün çalışması için bildirilen ya da sistemin bulduğu bir hatayı gidermek, güvenlik ya da kötüye kullanım incelemesi ve kanuni yükümlülük için, uzmanın sözleşmedeki talimatıyla ve gerekçe yazarak, aileye gönderilmiş bir raporun ailenin kayıtlarından üretilen kısmına (sayılar, tablolar ve grafikler) bakabilir. Her açılış silinemez bir kayda geçer; uzman istediğinde açılışların listesini veririz. Aileye gönderilmiş rapor değiştirilmez. Ebeveynin isteğiyle uzman kaydı değiştirilmez; bu tür istekleri uzmana iletiriz.
- Tanışma yanıtlarını kişi bazında yalnız yönetim panelinde sahip yetkisi olan kişi, gerekçe yazarak ve yalnız destek için görür; her açılış kayda geçer. Destek ekranlarında tanışma yanıtları görünmez. Öteki ekip üyeleri yalnız kimliksiz toplamları görür.

## 10. Hizmet sağlayıcılarımız ve yurt dışına aktarım

Hizmeti sunmak için bizim adımıza ve talimatımızla çalışan hizmet sağlayıcılar kullanırız. Bunlar veriyi yalnız bu iş için işler, kendi amaçları için kullanamaz. Verinizi paylaştığımız bu sağlayıcılar, verinizi bu politikada anlattığımız korumayla aynı ya da ona eşdeğer bir düzeyde korumakla yükümlüdür; bunu her biriyle yaptığımız sözleşme (veri işleme ve gizlilik şartları) güvence altına alır. Verinin bu sağlayıcılara ve yurt dışına aktarılmasının amacı yalnız hizmeti çalıştırmaktır (veritabanı, depolama, e-posta, ödeme, bildirim).

| Sağlayıcı | Ne için | Konum |
|---|---|---|
| Supabase | Veritabanı, kimlik doğrulama, dosya depolama, sunucu işlevleri | Frankfurt, Almanya; AB bölgesi |
| Apple | App Store satışı ve aboneliği (satıcı Apple'dır), anlık bildirim (APNs) | ABD / AB |
| Google | Android sürümünde: anlık bildirim (Firebase Cloud Messaging; Google Analytics kapalı) ve Moyo Mercek üyeliğinin Google Play'de satışı (satıcı Google'dır) | Küresel |
| RevenueCat | Moyo Mercek üyelik durumunun doğrulanması. Moyo Ebeveyn'de bugün satış olmasa da uygulama iPhone ve iPad'de oturum açtığınızda hesabınızın rastgele kimliğini RevenueCat'e iletir | ABD |
| Resend | İşlem e-postaları (hesap doğrulama, şifre sıfırlama ve e-posta değişikliği, uzman daveti, açıksa Moyo Mercek üyelik bildirimleri) ve destek yazışmalarına giden yanıtlar | ABD / AB |
| Cloudflare | Alan adı; ekip yönetim panelinin, Moyo Mercek ve Moyo Ebeveyn web sürümlerinin ve tanıtım sitelerinin barındırılması; destek@ adresine gelen e-postaların alınıp destek kaydına iletilmesi (e-posta orada saklanmaz) | Küresel ağ |

Güncel ve ayrıntılı liste: **Hizmet Sağlayıcılar (Alt İşleyenler) Listesi** (`alt-isleyenler`). Yeni bir sağlayıcı eklemeden önce listeyi güncelleriz. Tanıtım sitelerindeki ölçüm ve reklam araçları 5A. bölümdedir.

**Yurt dışı:** Bu sağlayıcıların bazı sunucuları Türkiye dışındadır. Yurt dışında yerleşik hizmet sağlayıcılara yapılan aktarımlarda, uygun olduğu ölçüde, KVKK'nın 9. maddesinin 4. fıkrasının (c) bendi uyarınca standart sözleşme gibi uygun güvence mekanizmalarına dayanılır. Hizmet sağlayıcılarımız, bulundukları ülkeler ve veri işleme sözleşmelerinin bağlantıları Hizmet Sağlayıcılar listesindedir.

**Apple ve Google:** App Store'dan ya da (Android sürümünde) Google Play'den satın aldığınızda satıcı Apple ya da Google'dır; ödeme bilgileriniz onların kendi gizlilik politikasına tabidir. **Google ya da Apple ile giriş (isteğe bağlı):** düğmeye dokununca o şirketin kendi giriş ekranı açılır. Girişte Google ve Apple, sizin onlardaki hesabınız bakımından bağımsız veri sorumlusudur; bu yüzden yukarıdaki tabloda değil burada yazılıdır. Orada verdiğiniz bilgiler ve hangi uygulamaya girdiğiniz bilgisi o şirketin gizlilik politikasına tabidir. Giriş sırasında onlara çocuğunuza, ailenize ya da danışanlara ait bilgi göndermeyiz. Google ya da Apple ile girmeyi seçtiğinizde giriş, sizin o şirketteki hesabınızla ve o şirketin koşullarıyla yapılır; bu adımda verinizi biz aktarmayız, o şirket bize yalnız giriş bilgilerini (ad, e-posta, hesap kimliği; Google ayrıca profil fotoğrafı adresini, onu kullanmayız) iletir.

**Kanuni zorunluluk:** Mahkeme, savcılık ya da yetkili bir kamu kurumunun usulüne uygun talebi olursa veriyi yalnız talep kapsamında paylaşırız. Kanun yasaklamıyorsa sizi bilgilendiririz.

**İşletme devri:** Moyo'nun işletmesi başka bir kişiye ya da şirkete devredilirse veriler aynı amaçlarla ve aynı koruma düzeyiyle devralan tarafa geçebilir. Bunu önceden bildiririz; hesabınızı silme hakkınız saklıdır.

## 11. Güvenlik

- Bütün bağlantılar şifrelidir (TLS).
- Veritabanında her kullanıcı yalnız kendi ailesini ya da kliniğini görebilir (satır düzeyi güvenlik). Çocuğun cihazı yalnız kendi profilini görür.
- Mesaj fotoğrafları, çocuk profil fotoğrafları ve ses kayıtları özel depolama alanlarında durur; yalnız kısa süreli, imzalı bağlantıyla açılır.
- Ekip paneli iki adımlı doğrulama, rol, gerekçe ve silinemez kayıtla korunur.
- İki adımlı doğrulama isteğe bağlıdır. Moyo Ebeveyn'de **Aile › Hesap › İki adımlı doğrulama** yolunu izleyerek açabilirsiniz. Moyo Mercek'te **Hesap › Güvenlik** bölümünden açabilirsiniz. Açarsanız yeni girişte şifrenizden sonra telefonunuzdaki doğrulama uygulamasının kodu istenir. Kurtarma kodu yoktur; doğrulama uygulamanıza erişemezseniz destek@moyoapp.com.tr adresine yazın.
- Moyo Mercek'te ekran kilidi telefonda ve tablette açık, web'de kapalı gelir; Hesap › Güvenlik'ten açıp kapatabilirsiniz. Kilit, uygulama bir süre kullanılmadığında devreye girer ve kilitliyken ekran görünmez. Telefonda ve tablette cihazın kendi kilidiyle (yüz, parmak izi ya da cihaz şifresi), web'de doğrulama kodu ya da şifreyle açılır. Yüz ve parmak izi bilgisi cihazda kalır, bize gelmez.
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
| İki adımlı doğrulama kaydı | Doğrulama kapatılana ya da hesap silinene kadar |
| Abonelik ve ödeme kayıtları | 10 yıl (vergi ve ticaret mevzuatının istediği süre) |
| Bildirim kayıtları | 12 ay; isterseniz daha önce silersiniz |
| Çocuğa hatırlatma kayıtları | Kısa süre; kendiliğinden silinir |
| Trafik kaydı (IP ve zaman) | 1 yıl (5651 sayılı Kanun); hesap silinse de bu süre dolunca silinir |
| Kullanım kayıtları | 25 ay; sonra yalnız kimliksiz toplamlar kalır |
| Hata kayıtları (kimliksiz; Moyo ve Moyo Mercek) | En çok 90 gün |
| KVKK başvuru kayıtları | Başvuru kapandıktan sonra 3 yıl |
| Destek talepleri | Talep kapandıktan sonra 2 yıl; istenmeyen (spam) iletiler 30 gün |
| Destek için kayıtlara bakma ve düzeltme kayıtları (uzman kayıtları için verilen izinler dahil) | 3 yıl; hesap ya da aile silinince bakma kaydı silinir, düzeltmenin eski ve yeni değeri boşaltılır, yalnız hangi alanın ne zaman düzeltildiği kalır |
| Destek önerilerinin kapatıldığını gösteren kayıt | Yeniden açana ya da hesabınız silinene kadar; gidiş sonuçları saklanmaz |

Silinen veriler yedeklerden de en geç 30 gün içinde kendiliğinden çıkar. Süresi dolan veriyi en geç 3 ay içinde siler, yok eder ya da kimliksiz hâle getiririz; bunun çoğunu her gece çalışan otomatik silme yapar, üç ayda bir de elle gözden geçiririz.

## 13. Hesabınızı silmek

- **Moyo Ebeveyn ve Moyo Mercek:** Moyo Ebeveyn'de Aile › Hesap › Hesabımı sil, Moyo Mercek'te Hesap › Hesabı sil. Ailede başka ebeveyn yoksa aile, çocuk profilleri ve onlara bağlı her şey (rutinler ve adımlar, mesajlar, fotoğraflar, ses kayıtları, İnci ve taş hareketleri, oyun yedekleri, uzman paylaşımları) silinir; uzmanın aile verisine erişimi hemen biter. Uzmanın bu çocuklar için tuttuğu kendi notları ve hedefleri, uzmanın kendi kaydına alabilmesi için 30 gün daha yalnız uzmana açık kalır, bu sürede yeni bilgi eklenemez ve sonra silinir. Başka ebeveyn varsa aile onda kalır, yalnız sizin hesabınız silinir. Tek kişilik klinikte klinik ve kayıtları silinir; ekipte başka uzman varsa klinik kalır.
- **Moyo Oyun:** Çocuğun ayrı hesabı yoktur. Ebeveyn, Moyo Ebeveyn'den çocuğun cihaz bağlantısını kaldırabilir ya da hesabını silerek (ailede başka ebeveyn yoksa) aileyi silebilir; oyunun bağlantısı kapanır ve oyun bu cihazdaki kaydı siler (sunucudaki yedek, aile silinmedikçe kalır ve yeni kodla geri gelir). Bir çocuğun profilini ya da yalnız oyun yedeğini silmek isterseniz aşağıdaki yoldan başvurabilirsiniz; en geç 30 gün içinde sileriz.
- **Google ya da Apple ile girdiyseniz:** şifreniz yoksa silmeden önce kimliğinizi doğrulamak için aynı yolla yeniden giriş istenir. Apple ile girdiyseniz silerken uygulamamızın Apple'daki giriş iznini de kaldırmaya çalışırız; kaldırılamazsa hesabınız yine silinir, izni Apple Kimliği ayarlarınızdan da kaldırabilirsiniz.
- **Uygulamayı kaldırmak silmez:** Uygulamayı telefonunuzdan kaldırmak hesabınızı ve kayıtlarınızı silmez. Silmek için yukarıdaki hesap silme yolunu kullanın.
- **Uygulamayı açmadan:** Uygulamayı açamıyorsanız hesabınıza kayıtlı e-posta adresinizden `destek@moyoapp.com.tr` adresine yazın (konu: "KVKK başvurusu: hesap silme") ya da `https://moyoapp.com.tr/destek` sayfasındaki destek formunda "Kişisel veriler (KVKK)" konusunu seçin. Talebinizi, hesabınıza kayıtlı adrese gönderdiğimiz doğrulama iletisini onayladığınızda işleme alırız; en geç 30 gün içinde sonuçlandırır ve aynı adrese bildiririz. Saklamak zorunda olduğumuz kayıtları ve sürelerini 12. bölümde yazdık.
- **Abonelik:** Moyo Mercek'te ücretli paketiniz varsa hesabı silmek aboneliği durdurmaz. Aboneliği iPhone ya da iPad'de Ayarlar › adınız › Abonelikler'den, Android sürümünde Google Play › Ödemeler ve abonelikler'den ayrıca iptal edin.
- Kanunen saklamak zorunda olduğumuz kayıtlar (ör. ödeme kayıtları) ve ekip işlemleri kaydı, sizi doğrudan tanıtan bilgi (e-posta) çıkarılarak süresi dolana kadar saklanır.

## 14. Haklarınız ve başvuru

KVKK md. 11 uyarınca şunları isteyebilirsiniz: verinizin işlenip işlenmediğini öğrenmek; işlenmişse bilgi istemek; işleme amacını ve amacına uygun kullanılıp kullanılmadığını öğrenmek; yurt içinde ya da yurt dışında kimlere aktarıldığını bilmek; eksik ya da yanlışsa düzeltilmesini, şartları oluşmuşsa silinmesini ya da yok edilmesini ve bunların aktarılan kişilere bildirilmesini istemek; yalnız otomatik sistemlerle yapılan bir analizin aleyhinize sonucuna itiraz etmek; kanuna aykırı işleme yüzünden zarara uğradıysanız zararın giderilmesini istemek.

**Aile gruplarına ve destek önerilerine itiraz:** Destek önerilerini Moyo Ebeveyn'de **Aile › Hesap**'tan kendiniz hemen kapatabilirsiniz. Aile gruplarına ve destek önerilerine (6. bölüm) md. 11/1-g ve meşru menfaate dayalı işlemeye itiraz yoluyla itiraz edebilirsiniz; itirazınızı 30 gün içinde yanıtlarız. Gruplar hakkınızda hukuki ya da benzeri önemli bir sonuç doğuran otomatik karar vermez.

**Kendiniz hemen yapabilecekleriniz:** profil ve çocuk bilgilerini düzeltmek, uzman paylaşımını geri almak, cihaz bağlantısını kapatmak, hesabınızı silmek.

**Uzmanın kayıtları:** Uzmanın yazdığı notlar ve öteki aile kayıtları için veri sorumlusu uzmandır (4. bölüm). Bu kayıtlarla ilgili başvurunuzu uzmana yapın. Başvuru bize gelirse en kısa sürede uzmana iletir, size haber veririz.

**Açık rızanızı geri almak:** Uzmanla paylaşım ve önceki uzman kayıtlarının yeni uzmana açılması için verdiğiniz açık rızayı Moyo Ebeveyn'de Uzmanım bölümünden istediğiniz an geri alırsınız (paylaşım için uzmanın sayfasında "Uzmanı kaldır"); uzmanın erişimi hemen biter. Tanıtım iletisi göndermeye başlarsak bunun iznini 15. bölümde anlatıldığı gibi kapatırsınız. Mikrofon, fotoğraf ve bildirim izinlerini telefonunuzun ayarlarından kapatırsınız. Rızayı geri almanız, o ana kadar yapılmış işlemeyi geçersiz kılmaz.

**Başvuru yolları:** uygulamada Yasal ve gizlilik › KVKK başvurusu (Moyo Ebeveyn'de Aile › Hesap altında, Moyo Mercek'te Hesap altında; hesabınıza bağlıdır, kimliğinizi ayrıca kanıtlamanız gerekmez); `destek@moyoapp.com.tr` (kayıtlı e-posta adresinizden; konu satırına "KVKK başvurusu" yazın); 1. bölümdeki adrese yazılı ve imzalı; KEP: [KEP ADRESİ].

Başvurunuzu en geç **30 gün** içinde **ücretsiz** yanıtlarız. Çocuğunuz adına veli olarak başvurabilirsiniz. Yanıttan memnun kalmazsanız Kişisel Verileri Koruma Kurulu'na şikâyette bulunabilirsiniz. Ayrıntı: **KVKK Başvuru Usulü** (`kvkk-basvuru`).

## 15. E-postalar ve bildirimler

Size yalnız hizmetle ilgili e-postalar göndeririz: e-posta doğrulama, şifre sıfırlama, uzman daveti, abonelik ve hesap bilgileri. Bunlar reklam içermez. Şu an tanıtım iletisi göndermiyoruz; başlarsak önce ayrıca izninizi isteriz. Hesap, güvenlik ve yasal metin değişikliği iletileri tanıtım değildir; bunları kapatamazsınız. Hangi bildirimleri alacağınızı uygulamanın bildirim ayarlarından seçersiniz; anlık bildirimleri telefonunuzun ayarlarından da kapatabilirsiniz. Telefonla (SMS) doğrulama bugün yoktur; açılırsa telefon numarasının nasıl işleneceği önceden ayrıca bildirilir.

## 16. Değişiklikler

Her metnin bir yürürlük tarihi vardır. Yayımlanan metin değiştirilmez; değişiklik yeni yürürlük tarihiyle yayımlanır ve önceki metinler saklanır.

- **Önemli değişiklikte** (ör. yeni bir veri türü, yeni bir amaç, yeni bir yurt dışı sağlayıcı) uygulamayı açtığınızda neyin değiştiğini kısa bir özetle gösteririz. Onay gerektiren metinlerde yeniden onayınızı isteriz.
- **Küçük değişiklikte** (yazım, açıklama) bu sayfayı güncelleriz ve yürürlük tarihini değiştiririz.

Yürürlük tarihi: [TARİH]

## 17. İletişim

İşleten (kimlik ve adres: 1. bölüm)
E-posta: `destek@moyoapp.com.tr` (kişisel veri başvurularında konu: "KVKK başvurusu")

## Avukata notlar

1. **Uzman notlarında veri sorumlusu (4. bölüm):** kullanıcı kararı (20 Kasım 2026, avukat dosyası A.4): eski seçenek A seçildi, B silindi: uzmanın girdiği kayıtlarda uzman (klinik) veri sorumlusu, Moyo veri işleyen; uzman kaydı kendi beyanıyla ve sorumluluğunda girer, Moyo içeriği denetlemez ve doğrulamaz. Uzman Hizmet Sözleşmesi, Veri İşleme Eki, KVKK başvuru usulü (klinik yönlendirmesi) ve ihlal prosedürü buna göre eşitlendi (`hukuk_notlari.md` 5/1). Avukat teyidi.
2. **Davranış kayıtları, davranış olayları, serbest metin:** kullanıcının konumu (20 Kasım 2026, A.2): kayıtlar ebeveynin uygulamayı kullanma alışkanlığına ilişkin kendi girdiği takip kayıtlarıdır, özel nitelikli veri toplanmaz; 3. bölümde bu konum cümlesi yazıldı. Koruma ağı kaldı: serbest metne tanı, ilaç ya da sağlık bilgisi yazılmaması istenir, yazılırsa güvenlik önlemleri ve uzmanla paylaşımda açık rıza (`uzman-paylasim-v1`) yerinde. Konumumuz bu; md. 6 kapsamının teyidi avukatta. Ailenin kendi kullanımı için (paylaşım olmadan) ayrı açık rıza akışı yok (`00-olgular` §3); bu kayıtların aile içinde tutulmasının md. 6 karşısındaki dayanağı ve ayrı onay gerekip gerekmediği karara bağlanmalı. `02-ornekler` "davranış kayıtları: açık rıza" diyor; bu metin onları açık rıza tablosuna yalnız uzmanla paylaşım üzerinden koydu. 14 Aralık 2026: uzmanla paylaşım bakımından çözüldü (asıl kaynak): KVKK md. 6/3-a açık rıza (veli, TMK md. 342 yasal temsilci), uzmanın kendi kayıtları için md. 6/3-e (sır saklama yükümlülüğü altındaki kişilerce tıbbi teşhis, tedavi ve bakım) ve md. 6/4 ile Kurul'un 31.01.2018 tarihli 2018/10 sayılı kararındaki yeterli önlemler; metindeki dayanak (6. bölüm) değişmedi. Aile içi kullanımda konumumuz aynı (özel nitelikli veri toplanmaz).
3. **Özel nitelikli veri içerebilecek kayıtların yurt dışına aktarımı (10. bölüm; 12 Aralık 2026'da metindeki köşeli parantez çıkarıldı, soru burada açık, A1):** 2024 sonrası md. 9 + md. 6 birlikte; standart sözleşme yeterli mi, ayrıca açık rıza gerekir mi. Supabase bölgesi: Frankfurt, Almanya; AB bölgesi (10 Kasım 2026'da dolduruldu). 10. bölümün başına aktarımın amacı (hizmeti çalıştırmak: veritabanı, depolama, e-posta, ödeme, bildirim) yazıldı (20 Kasım 2026, C.13). Kullanıcı görüşü: Kurul bildirimi gerekmez; KVKK md. 9 standart sözleşme bildirimi yasal yükümlülük olabilir, teyit avukatta (metindeki bildirim cümlesi olduğu gibi bırakıldı). 14 Aralık 2026: md. 6 dayanağı çözüldü (asıl kaynak; not 2). md. 9 kısmı açık: standart sözleşmeyi imzalamayan sağlayıcılar için yol avukata tek soru olarak kaldı (`surumler/avukata-sorular-2026-12-14.md`); takip `48-yurt-disi-aktarim-takibi.md`.
4. **(Kapandı, 8 Aralık 2026.) Deneme hakkı e-posta özeti:** deneme düzeni kalktığı için kayıt tutulmuyor; sunucu özeti yazmaz, eski satırlar silinir (`migrations/20261208100000_trial_history_stop.sql`). Metinden çıkarıldı.
4a. **Saklama süreleri (12. bölüm, 20 Kasım 2026):** `[SÜRE]`'ler `42` §4 önerileriyle dolduruldu (kullanıcı: "uygun"); sistemdeki `retention_run` ayarlarıyla aynı (bildirim 365 gün, kullanım 760 gün ≈ 25 ay, denetim 1825 gün, KVKK 1095 gün, destek 730 gün). Ödeme olaylarının 10 yılı ve yedeklerin en çok 30 günü sistemde zamanlanmış iş değildir (ödeme olaylarında takma adlaştırma ve silme işi yok; yedek süresi Supabase planına bağlı). Bildirim kayıtları ve destek talepleri satırları tabloya eklendi. Üyeliği biten kliniğin kayıtları süresiz kalır (kullanıcı kararı; `42` satır 9a). Paylaşım bittikten sonra uzman kayıtları için `42` satır 9'daki "12 ay" önerisi sistemde yok; metne sistemin davranışı yazıldı (klinik silinene kadar).
5. **Bildirim yolu ve planlanan araçlar:** (a) Expo yedek bildirim yolu (`00-olgular.md` §5) bildirim başlığını ve metnini (çocuk adı geçebilir) ABD'ye taşıyor; canlıda kapatılması ya da alt işleyen olarak kalması kararı; bildirim metnini en aza indirmek (ör. "Yeni bir bildirimin var") tercih edilebilir (14 Aralık 2026: Expo yolu kaldırıldı, proposed/20261214120000_push_without_expo.sql; 10. bölüm tablosundan ve 5. bölümdeki bildirim cümlesinden çıkarıldı). (b) `CANLIYA_ALMA.md` 4. bölümde ParentApp ve ClinicApp için **Sentry + PostHog** planlanmış; eklenirse "üçüncü taraf analiz/izleme yok" cümlesi ve "Bir bakışta" kutusu değişmeli, ClinicApp web'de çerez onayı gerekir.
6. **Aile ya da çocuk silinince uzman kayıtlarının silinmesi (12–13. bölüm):** Bugünkü sistemde uzmanın o çocuk için tuttuğu notlar, hedefler ve takip planı da siliniyor; metin bunu açıkça yazıyor. Kullanıcı kararı (20 Kasım 2026, B.8): sorun değil; uzmana kayıtta en baştan söylenir, uzmanın yasal kayıt ve saklama yükümlülüğü uzmandadır (Uzman Hizmet Sözleşmesi 6.4–6.4-a).
6a. **Genel ilke (1. bölüm; kullanıcı isteği 20 Kasım 2026):** sorumluluğun Moyo'da olmadığı ana fikri bütün sözleşme ve aydınlatma metinlerinde aynı sözlerle yazıldı. Her sorumsuzluk cümlesinde "yasanın izin verdiği en geniş ölçüde" ve "kast, ağır kusur ve tüketicinin vazgeçilemez hakları saklıdır" sınırı bilerek korundu: TBK md. 115 ve TKHK md. 5 (haksız şart) karşısında sınırsız bir sorumsuzluk kaydı bütünüyle geçersiz sayılabilir; sınır maddeyi ayakta tutar. Aydınlatma ve gizlilik metninde ayrıca "kişisel verilerin korunmasına ilişkin kanuni yükümlülükler saklıdır" eklendi (KVKK yükümlülükleri sözleşmeyle kaldırılamaz).
6b. **Uzman belge yükleme (eski 4. bölüm):** kullanıcı kararı (20 Kasım 2026, B.7): özellik sistemden kaldırıldı; belge, rozet, e-Devlet belgesi ve BACB anlatımı bu metinden çıktı. `clinician_verifications` tablosu durur; yeniden açılırsa önce metinler.
7. **Tek çocuk profilini silme:** Veritabanı ebeveynin çocuk satırını silmesine izin veriyor, ama ParentApp'te bunun ekranı yok (`README.md` sorun 5). 13. bölüm ve hak listesi "çocuğun profilini silebilir" diyor; canlıdan önce ekran yapılmalı ya da cümle çıkarılmalı. v2 (10 Aralık 2026): "siler" ifadeleri 7 ve 13. bölümden çıkarıldı; tek profilin silinmesi başvuruyla istenir. Ekran gelirse cümle geri alınır. 12 Aralık 2026: metin bugünkü ürünü anlatır (profil ya da yalnız oyun yedeği başvuruyla, 30 gün). Araştırmanın önerisi uygulamada "Profili ve oyun kayıtlarını sil" düğmesi (ürün kararı 12, öneri b); düğme gelirse 7 ve 13. bölüm yeni sürümle güncellenir.
8. **Onay kayıtlarının ispatı:** çözüldü (27 Ekim): `legal_acceptances` artık hesap silinince silinmiyor; rastgele hesap kimliğiyle (e-posta/ad olmadan) saklama süresince kalır. Süre ve dayanak (md. 5/2-e) avukata.
9. **Çocuğun kendi görüşü:** Yaş grubu C (13+) var. Ayırt etme gücü olan küçük için (ör. 15+) ayrıca bilgilendirme ya da görüş alınması gerekir mi (`hukuk_notlari.md` 5/6).
10. **İşletme devri maddesi (10. bölüm):** İşletmeci gerçek kişiyken (kullanıcı kararı 10 Kasım 2026) geçerliliği ve bildirim süresi.
11. **Açık konu:** `CANLIYA_ALMA.md` 2.2'de GameApp için "avatar fotoğrafı" işi var. Olgulara göre çocuktan fotoğraf alınmıyor; bu özellik yapılırsa (kimin çektiği, nerede saklandığı) metin güncellenmeli.
12. **Yasal metin dili:** Herkese açık metinlerde "siz", uygulama içi kısa metinlerde uygulamanın dili ("sen") kullanıldı; tutarlılık tercihi sizde.
13. **20 Kasım 2026 güncellemesi:** Çekirdek madde 2 (kayıtların niteliği) ve 10 (hizmet sağlayıcı) 1. bölümde; "Hizmetimizin sınırı" çekirdek madde 3'ün sözlerine çekildi, "Bir bakışta"daki gösterge cümlesi de. 4. bölümdeki A/B seçeneğinde yalnız terim değişti ("danışanı" → "birlikte çalıştığı aile"); içerik avukat kararını bekliyor. Tanışmadaki tanı/ilaç soruları ve `saglik-yanit-v1` metinden çıktı (14 Kasım). 3. bölümdeki iki "7. bölüm" atfı uzman paylaşımı bölümüne (8) düzeltildi.
14. **Olgularda henüz olmayanlar:** Davranış olayları ve ebeveyn eğitimi (`sozlesme/akislar.md` 23–24, uygulandı 9 Kasım 2026) bu metne 3, 4 ve 8. bölümde eklendi ama `00-olgular` §2'de yok. Seans ve randevu özelliği (`akislar.md` 20, uygulandı 5 Kasım 2026: randevular, ailenin yanıtı ve kısa notu, uzmanın seans notları, bekleme listesi, uzmanın dış takvim aboneliği ve içe aktarması) ne olgularda ne bu metinde var; 8. bölümdeki "randevu uygulamanın dışındadır" ifadesi bu yüzden çıkarıldı. Olgular güncellenince bu metin, aydınlatma metinleri ve `41` (dış takvim akışı) tamamlanmalı. Moyo Ebeveyn'in planlanan web sürümü de olgularda yok.
15. **Veri sorumlusunun adı:** `[AD SOYAD]` gerçek kişi için (kullanıcı kararı 10 Kasım 2026); MERSİS/VKN satırı gerçek kişide uygulanmayabilir (`00-olgular` §1). Yayımlanacak ad ve adres avukatın yanıtıyla (`hukuk_notlari.md` M 8–9).
16. 23 Kasım 2026: ebeveyn eğitimi ve kısa ebeveyn dersleri lansmanda kapalı; metinden çıkarıldı, açılırken `hukuk/ek-ebeveyn-egitimi.md`'den geri eklenir (yeni sürüm). Not 14'teki eğitim cümlesi tarihçedir.
17. **Hizmet sağlayıcıların eşdeğer koruması (10. bölüm, v2; Apple 5.1.1(i)):** "aynı ya da eşdeğer koruma" cümlesi her sağlayıcının veri işleme şartlarının (DPA) kabul edilmiş olmasına dayanıyor. Canlıdan önce Supabase, RevenueCat, Resend ve Cloudflare için DPA'nın ve gerekiyorsa Kurul standart sözleşmesinin gerçekten imzalandığı teyit edilmeli (`41` §5); imzalanmamışsa cümle yumuşatılmalı. 12 Aralık 2026: açık (A1). Önce olgu: her sağlayıcı için hangi belgenin kabul edildiği (Oguz); cümle Apple 5.1.1(i) gereği yerinde bırakıldı. Android sürümüyle eklenen Google (Firebase Cloud Messaging, Google Play) da bu listeye girer. (14 Aralık 2026: Expo yolu kaldırıldı, proposed/20261214120000_push_without_expo.sql; Expo bu listeden çıktı. Sağlayıcı sağlayıcı durum ve yapılacaklar iç belge `48-yurt-disi-aktarim-takibi.md`'de.)
18. **Uygulamayı açmadan hesap silme (13. bölüm, v2; Google Play web silme yolu):** e-posta ve destek formu yolu metne yazıldı; kimlik, kayıtlı e-posta adresinden yazışmayla doğrulanıyor, ekip silmeyi yönetim panelindeki hesap silme işlemiyle yapıyor. Destek formu kendi başına Başvuru Usul Tebliği md. 5 kanalı sayılır mı, form yazışmasında kimlik doğrulama yeterli mi; 30 günlük sürenin form ve e-postada da işlediği teyit edilmeli. Google Play'e çıkılırsa mağaza kaydına bu sayfanın adresi yazılır. (12 Aralık 2026: çözüldü; Apple silmenin uygulama içinden başlamasını ister (var), Google form ve e-posta yolunu kabul eder, Başvuru Usul Tebliği md. 5 kayıtlı e-postayı sayar; metne kayıtlı adrese gönderilen doğrulama iletisi ve 30 gün yazıldı; kaynak hukuk/surumler/arastirma-2026-12-12.md)
19. **Tanıtım iletileri hukuki sebebi (6. bölüm):** 15. bölümdeki ayrı izinli tanıtım iletileri amaç tablosuna eklenmedi; KVKK açık rızası mı, 6563 sayılı Kanun ticari ileti onayı mı (ya da ikisi) yazılacağı ve özelliğin canlıda olup olmadığı karara bağlanmalı. 12 Aralık 2026: iki uygulamada da tanıtım iletisi anahtarı yok (Moyo Ebeveyn bildirim ayarlarında yalnız not); 15. bölüm "Şu an tanıtım iletisi göndermiyoruz; başlarsak önce ayrıca izninizi isteriz." diye yazıldı (öneri uygulandı, Oguz onayına bağlı). Hukuki sebep sorusu özellik açılmadan önce avukatta kalır (A6, düşük öncelik).
20. **Oyun parası adı (v2):** kullanıcıya görünen ad "İnci" (`hukuk_notlari.md` 33); teknik ad metinde kullanılmadı. Para değildir, satın alınamaz cümlesi aynı kaldı. (12 Aralık 2026: çözüldü, soru değil kayıt notu; kaynak hukuk/surumler/arastirma-2026-12-12.md)
21. **Android sürümleri (12 Aralık 2026; `sozlesme/akislar.md` 29):** metin platformdan bağımsız yazıldı; Android'e özgü olanlar (Firebase Cloud Messaging ile bildirim, Moyo Mercek üyeliğinin Google Play'de satışı) "Android sürümünde" diye işaretli. Android sürümleri henüz yayında değil; yayına girmeden önce Google Play veri güvenliği formu, Aileler programı koşulları ve bu satırlar birlikte denetlenmeli. Çocuk uygulaması Android'de bildirim jetonu kaydetmiyor (ayrı karar).
22. **Tanıtım siteleri (5A. bölüm, 12 Aralık 2026):** çerezsiz sayım bugün çalışıyor; Google Analytics ve Meta pikseli kodda hazır ama kimlikleri girilmediği için yüklenmiyor. Yüklenmeye başlamadan önce yurt dışına aktarımın KVKK md. 9 dayanağı (A2) avukattan alınmalı ve `cerez-tanitim` ile `alt-isleyenler` yeni sürümle güncellenmeli.
23. **RevenueCat ve Moyo Ebeveyn (10. bölüm, 12 Aralık 2026):** Moyo Ebeveyn ücretsiz olduğu hâlde iPhone ve iPad'de oturum açılınca hesabın rastgele kimliği RevenueCat'e gidiyor (`parent-app/src/billing.tsx`, `src/lib/purchases.ts`). Metin bugünkü ürünü anlatır. Araştırmanın önerisi (ürün kararı 38, b): Moyo Ebeveyn'de bu çağrı kapatılsın, satır yalnız Moyo Mercek'e daralsın (Moyo penceresi); kapatılınca tablo satırı yeni sürümle daraltılır.
24. **Çocuğa anlık bildirim (7. bölüm, 12 Aralık 2026):** sunucu tarafı uygulandı (K7 B, 22 Kasım 2026); varsayılan kapalı, yalnız ebeveyn açar, günde en çok bir, metin genel. Moyo Oyun'un bu özelliği içeren sürümü TestFlight'ta, App Store'da değil. Mağaza sürümü çıkınca 11 numaralı metinle birlikte denetlenmeli. **22 Aralık 2026:** "günde en çok bir" kalktı; haber + hatırlatma, sayısız yazım (hukuk_notlari 32 Ek). Yeniden açık rıza gerekmez (Aydınlatma Tebliği m. 5/1-b; arastirma-2026-12-22.md 2). **26 Aralık 2026:** varsayılan açık oldu, ebeveyn kapatır (Oguz kararı; `hukuk_notlari` 32 Ek).
