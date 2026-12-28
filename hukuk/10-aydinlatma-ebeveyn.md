# Moyo Ebeveyn Aydınlatma Metni
| Anahtar | aydinlatma-ebeveyn | Sürüm | v7 | Durum | Taslak (25 Aralık 2026; panelde analiz ve destek, hukuk_notlari AD; yayımlanmadı; v6 taslağı önce yayımlanır |
| Nerede | ParentApp › kayıt ekranı (kayıttan önce bağlantı; onay kutusu yoktur, yalnız "gösterildi" kaydı tutulur, bu kayıt rıza değildir), Aile › Hesap › Yasal ve gizlilik (uzmanla paylaşımın tek aydınlatma yeri 5.3; rıza ekranında ayrı bağlantı yok, açık rıza metinleri ortak kural 1); herkese açık adres (`legal` işlevi, alan adı: `moyoapp.com.tr`) | Dayanak | KVKK md. 4, 5, 6, 8, 9, 10, 11, 13, 14; Aydınlatma Yükümlülüğü Tebliği; Veri Sorumlusuna Başvuru Usul ve Esasları Tebliği |

> Taslak, 27 Ekim 2026. Olgular: `hukuk/00-olgular.md`. Uyarlama ilkeleri: `hukuk/02-ornekler-ve-turk-hukuku.md`. Taslak maddeler: `sozlesme/hukuk_notlari.md` (C, I, M). Hukuki görüş değildir.
> 24 Aralık 2026 (v6 paketi, `hukuk_notlari` AB): uzmanla paylaşım rıza ekranı `uzman-paylasim-v2` oldu ("Yapamam" yanıtları ve nedeni, davranış kaydındaki ses kaydı listede; Moyo davet ekranı). Yasal metinlerde anahtar artık sürümsüz yazılır (`uzman-paylasim`): ekran değişince bu metin değişmesin. Yayımlanmadı; Oguz onayı bekler.
>
> 20 Kasım 2026: 14 Kasım kararları, çekirdek maddeler, Moyo adları, deneme 14 gün (sürüm v1 kaldı). Tanı/ilaç soruları ve `saglik-yanit-v1` metinden çıktı (14 Kasım 2026'da kaldırıldı); davranış kaydına tek dayanak (md. 5/2-c, avukat dosyası soru 11); uzmanın gördükleri listesine davranış olayları, ebeveyn eğitimi yanıtları, ders uygulama günleri ve randevu yanıtları eklendi; 4. tablonun 8. satırı (eski: tanı ve ilaç yanıtları) ebeveyn eğitimi ve davranış olaylarına verildi, satır numaraları değişmedi; açık rıza atfı 7499 sayılı Kanun sonrası numarayla md. 6/3-a.
> 20 Kasım 2026 (ikinci tur, kullanıcının avukat sorularına yanıtları): Moyo/Platform tanımı (2), genel ilke (1.4), konum cümlesi (Kısaca, 3), bildirim ayarları (4 satır 14), uzmanın gördükleri listesi `uzman-paylasim-v1` ile eşitlendi (5.3), belge rozeti çıktı (5.3), aktarım amacı (5.6), saklama süreleri dolduruldu ve ailenin kendi kayıtları (3A) yazıldı (7).
> 23 Kasım 2026: ebeveyn eğitimi ve kısa ebeveyn dersleri lansmanda kapalı (kullanıcı kararı; bayrak `parent_training`); 3 (Ebeveyn eğitimi satırı), 4. tablonun 3. ve 8. satırı (satır numaraları değişmedi), 5.1, 5.3, 5.6 ve 7'den çıkarıldı, özgün metin `hukuk/ek-ebeveyn-egitimi.md` (sürüm v1 kaldı).
> 7 Aralık 2026: ücretsiz planlar (`migrations/20261201120000_free_plans.sql`, uygulandı 7 Aralık 2026; `hukuk_notlari.md` U): Moyo Ebeveyn ücretsiz, deneme ve davet ödülü kalktı. 2. bölüm (hesap güvenliği, abonelik satırı), 4. bölüm amaç 12–13, 5. bölüm Apple paragrafı, 7. bölüm e-posta özeti satırı. Sürüm v1 kaldı.
> 8 Aralık 2026: deneme geçmişi (e-posta özeti, `trial_history`) kaydı kalktı (kullanıcı kararı, Koordinatör 3: "Durdur ve sil"; `supabase/migrations/20261208100000_trial_history_stop.sql`, uygulandı 8 Aralık 2026: sunucu özeti yazmaz, eski satırlar silindi). Bu metinden e-posta özeti satırları çıkarıldı; yasal tohum `migrations/20261208110000_legal_seed.sql` aynı gün, ondan sonra uygulandı.
> 10 Aralık 2026: v2 taslağı (KVKK İlke Kararı 2026/347, Apple 5.1.1, olgu denetimi; değişiklik listesi hukuk/surumler/degisiklikler-2026-12-10/). Yayımlanmadı.
> 12 Aralık 2026: v2 son taslak (araştırma hukuk/surumler/arastirma-2026-12-12.md; 4. tablonun çok sebepli satırları ayrıştırıldı, açmadan silme, Android, RevenueCat olgusu; değişiklik listesi hukuk/surumler/degisiklikler-2026-12-12/). Sürüm v2 kaldı. Yayımlanmadı.
> 14 Aralık 2026: Expo yolu kaldırıldı (5.5), 5.3'e paylaşımın dayanağı ve uzmanın rolü (değişiklik listesi hukuk/surumler/degisiklikler-2026-12-14/). Sürüm v2 kaldı. Yayımlanmadı.
> 22 Aralık 2026: v4 toplu güncelleme taslağı (hukuk_notlari 32 Ek; araştırma hukuk/surumler/arastirma-2026-12-22.md 2–3, 4c): amaç 14 çocuğa hatırlatma ve "hatırlatma etkisiz" notu, 3. bölüm hatırlatma kaydı ve trafik kaydı, amaç 19c ve 7. bölüm trafik kaydı (5651), 11. bölüm yürürlük tarihi. Koordinatör kararı, Oguz'un 21 Aralık yetkisiyle.
> 23 Aralık 2026: v5 toplu güncelleme taslağı (hukuk_notlari Y; akislar 33): Google ve Apple ile giriş: 3. bölüm kimlik satırı, 5. bölüm sağlayıcı satırı, 6. bölüm toplama yolu. Yayımlanmadı; Oguz onayı bekler.
> 28 Aralık 2026: son hizalama (rapor 2026-12-28): Kısaca'da yurt dışı aktarım cümlesi (T9); 5.3 Takip Bilgileri listesi Açık Rıza Metinleri 1.1 ile yeniden eşitlendi (takip planı ve dersler çıktı, `uzman-paylasim-v4`/`v5`), önceki uzmanın kayıtları `uzman-gecis-v2` kapsamına daraldı; 5.9'da "Uzmanınızın yorumu" çıktı; 9. bölüme giriş cümlesi (T37); 4. tabloda rıza anahtarı `uzman-gecis` sürümsüz; avukata not 16 ve 19 güncellendi.
> 28 Aralık 2026 (ikinci tur): uzman kayıtları aile ya da çocuk silinince 30 gün salt okunur kalır, uzmana bildirim, notların dökümü (Oguz, son rapor Karar 5); ürün değişikliği tamamlanmadan bu metin yayımlanmaz.
> 28 Aralık 2026 (üçüncü tur): 5.1 sonuna aileden ayrılma (Oguz, son rapor Karar 6: ebeveyn yalnız kendini ayırır; `sozlesme/aileden-ayrilma.md`); isteğe bağlı iki adımlı doğrulama ve uzman erişim kaydı (Karar 4): 3. bölüm hesap güvenliği, 4. tablo 16d, 7. tablo, 8. bölüm; 4. tablo satır 6 ayracı öneri verisine göre (Karar 2'nin bir parçası). Sunucu ve ekranlar yayımlanmadan bu metin yayımlanmaz. 7. bölümde imha süresi `42` ile eşitlendi (en geç 3 ay; T40); 3. bölüm "Uzmanla ilgili kayıtlar"dan takip planı kalıntısı çıktı.

## Kısaca

- Veri sorumlusu İşleten'dir (2. bölüm). Sorularınız için: `destek@moyoapp.com.tr`.
- Hesabınızı, ailenizi, çocuklarınızın profilini, rutinleri, ödülleri ve mesajları yalnız uygulamayı çalıştırmak için işleriz.
- **Reklam yok. Verinizi satmayız. Sizi izlemeyiz:** uygulamada reklam ağı, üçüncü taraf analiz ya da izleme aracı kullanmayız.
- Tanı ya da ilaç sormayız. Moyo'daki kayıtlar, kullanıcıların uygulamayı kullanma alışkanlığına ilişkin kendi girdiği takip kayıtlarıdır; Moyo sağlık verisi ya da başka özel nitelikli veri istemez ve bu amaçla işlemez. Not alanlarına tanı, ilaç ya da sağlık bilgisi yazmamanızı isteriz; bütün kayıtlarınızı ek önlemlerle koruruz.
- Çocuğunuzun kayıtları bir uzmanla yalnız siz seçerseniz ve ayrıca onay verirseniz paylaşılır. Paylaşılanlar uygulamada bıraktığınız kayıtlardır. Paylaşımı istediğiniz an durdurursunuz.
- Verilerinizi hizmeti çalıştırmak, güvenliği sağlamak, bildirim ve e-posta göndermek için yurt dışındaki hizmet sağlayıcılarımıza aktarırız. Hangi sağlayıcıya, hangi ülkeye, hangi veriyi ve neden aktardığımız 5.5 ve 5.6'dadır.
- Bu metin sizi bilgilendirmek içindir. Sizden onay ya da kabul istemez. Açık rızanız gereken işlemler için ayrı bir ekranda ayrı onay isteriz (Açık Rıza Metinleri).
- Hesabınızı uygulamanın içinden silebilirsiniz. Ailede başka ebeveyn yoksa ailenin bütün verisi de silinir. Uygulamayı telefonunuzdan kaldırmak hesabınızı ve kayıtlarınızı silmez.
- Haklarınız için uygulama içinden ya da `destek@moyoapp.com.tr` adresine (konu: "KVKK başvurusu") yazın. 30 gün içinde ücretsiz yanıt veririz.

## Tam metin

### 1. Bu metin ne anlatır

1.1. Bu metin, Moyo Ebeveyn'i (telefonda görünen adı "Moyo") kullanan ebeveynlere kişisel verilerinin nasıl işlendiğini anlatır. 6698 sayılı Kişisel Verilerin Korunması Kanunu (KVKK) md. 10 gereği hazırlanmıştır.

1.2. Moyo Ebeveyn'e eklediğiniz çocukların verisini veli ya da yasal temsilci olarak siz yönetirsiniz. Bu nedenle çocuklarınızın Moyo Ebeveyn'deki verisi de bu metindedir. Çocuğunuzun Moyo Oyun'da oluşan verisi ayrıca **Moyo Oyun Aydınlatma Metni**'nde (`aydinlatma-cocuk`) anlatılır.

1.3. Bu metni okumanız bir onay ya da açık rıza değildir. Açık rıza gereken işlemler (uzmanla paylaşım, önceki uzman kayıtlarının aktarımı) ayrı ekranlarda, ayrı metinlerle sorulur. Onay vermemeniz Moyo Ebeveyn'i kullanmanızı engellemez.

1.4. **Genel ilke.** Moyo, kullanıcıların kendi kayıtlarını tutması ve isterse paylaşması için bir araç sunar. Moyo; ebeveyn, çocuk ve uzman arasındaki ilişkinin, kullanıcıların girdiği kayıtların ve bu kayıtlara dayanarak verilen kararların tarafı değildir ve bunlar için bir sorumluluk ya da yükümlülük üstlenmez. Bu ilke yasanın izin verdiği en geniş ölçüde geçerlidir; kast, ağır kusur, tüketicinin vazgeçilemez hakları ve kişisel verilerin korunmasına ilişkin kanuni yükümlülükler saklıdır. Her kullanıcı kendi girdiği kayıttan sorumludur.

### 2. Veri sorumlusu

| | |
|---|---|
| İşleten (ad soyad) | `[AD SOYAD]` (Moyo'yu işleten gerçek kişi; Gizlilik Politikası 1. bölüm) |
| Adres | `[ADRES]` |
| MERSİS / VKN | `[MERSİS/VKN]` |
| İletişim (KVKK başvuruları dahil) | `destek@moyoapp.com.tr` (KVKK başvurusunda konu: "KVKK başvurusu") |

"Moyo" ya da "Platform": İşleten tarafından işletilen uygulamaların (Moyo Ebeveyn, Moyo Oyun, Moyo Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer. Moyo Ebeveyn, Moyo Oyun ve uzmanların kullandığı Moyo Uzman aynı veri sorumlusunun ürünleridir ve aynı sunucuları kullanır.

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
| **Abonelik** | Moyo Ebeveyn ücretsizdir; yalnız daha önce App Store'dan satın alınmış bir abonelik varsa: plan, dönem sonu, abonelik durumu, mağaza işlem kimliği. **Kart bilgileriniz bize gelmez; Apple'da kalır.** iPhone ve iPad'de oturum açtığınızda hesabınızın rastgele kimliği abonelik hizmetine (RevenueCat) iletilir (bkz. 5.5). |
| **Cihaz ve kullanım** | Bildirim jetonu; size giden bildirimler ve okunup okunmadığı; uygulamayı açtığınız günler, oturum sayısı, uygulama sürümü, platform, kullandığınız ekran ve özelliklerin adları; çocuğunuza giden hatırlatmaların gönderilip gönderilmediği ya da neden atlandığı. Kullanım kayıtlarında serbest metin ya da kayıt içeriği yoktur. Uygulamada bir ekran hata verirse hatanın türü, ekran adı, uygulama sürümü, platform ve işletim sisteminin ana sürümü, sizinle ilişkilendirilmeden kendi sunucumuzda tutulur. Hata kayıtlarında hesap, çocuk ya da cihaz kimliği, IP adresi ve hatanın yazılı mesajı yoktur; bağlantı yoksa kayıt gönderilene kadar cihazınızda kısa bir süre bekleyebilir; gönderilince ya da süresi dolunca cihazdan silinir. Bildirimlerde çocuğun adı, adımın ya da ödülün adı, uzman önerisinin başlığı ve çocuğun mesajının başı (en çok 120 karakter) bulunabilir; bildirimler 12 ay saklanır. |
| **Trafik kaydı** | Uygulamayı açtığınız ve aile mesajı gönderdiğiniz zaman ile o andaki IP adresi. Mesajın içeriği yazılmaz. |
| **Destek ve denetim** | Bize yazdığınız destek e-postaları; yetkili ekip üyelerinin hesabınızda yaptığı işlemlerin gerekçeli kaydı |
| **Onay kayıtları** | Kullanım Koşulları'nı ve açık rızaları hangi sürümle ve ne zaman onayladığınız; bu aydınlatma metninin hangi sürümünün size ne zaman gösterildiği (aydınlatma için onay istenmez, yalnız gösterildiği kaydedilir) |

Kart bilgisi, T.C. kimlik numarası, konum, tanı ya da ilaç bilgisi istemeyiz. Moyo'daki kayıtlar, kullanıcıların uygulamayı kullanma alışkanlığına ilişkin kendi girdiği takip kayıtlarıdır; Moyo sağlık verisi ya da başka özel nitelikli veri istemez ve bu amaçla işlemez. Not ve açıklama alanlarına tanı, ilaç ya da başkasına ait sağlık bilgisi yazmamanızı rica ederiz. Bu alanlara yine de böyle bir bilgi yazılırsa kayıt aynı güvenlik önlemleriyle korunur ve bir uzmana yalnız açık rızanızla açılır.

### 4. Amaçlar ve hukuki sebepler

Her amacın hukuki sebebi aşağıdaki tabloda, kendi satırında yazılıdır. Tablodaki kısaltmalar: **md. 5/2-c** sözleşmenin kurulması ve ifası · **md. 5/2-ç** hukuki yükümlülüğümüz · **md. 5/2-e** bir hakkın kurulması, kullanılması ya da korunması · **md. 5/2-f** temel hak ve özgürlüklerinize zarar vermeyen meşru menfaatimiz · **md. 5/1 ve md. 6/3-a** açık rıza.

| # | Ne için | Hangi veri | Hukuki sebep |
|---|---|---|---|
| 1 | Hesap açmak, giriş, e-posta doğrulama, şifre sıfırlama | Kimlik ve iletişim, hesap güvenliği | md. 5/2-c |
| 2 | Aileyi ve çocuk profillerini kurmak; çocuğu 15 dakikalık tek kullanımlık kod ya da QR ile Moyo Oyun'a bağlamak | Aile ve çocuk profili | md. 5/2-c (veli olarak sizinle kurulan sözleşme) |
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
| 14 | Bildirim göndermek (cihazınızda izin verdiyseniz; hangi bildirimlerin geleceğini, ör. çocuğun oyunda işaretlediği adım bildirimlerini, Moyo Ebeveyn'in ayarlarından siz açıp kapatırsınız. Şu an tanıtım iletisi göndermiyoruz; başlarsak önce ayrıca izninizi isteriz). Çocuğa bildirim açıkken (açık başlar; Moyo Ebeveyn'den kapatabilirsiniz) seçtiğiniz saatte çocuğunuza adım hatırlatması göndermek; bir adımda hatırlatmalar üst üste sonuç vermiyorsa hatırlatmayı seyreltmek ve bunu size uygulama içinde not olarak göstermek (bu not yalnız size gösterilir; tanı ya da değerlendirme değildir) | Bildirim jetonu, rutin kayıtları, hatırlatma kayıtları | md. 5/2-c |
| 15 | Hizmetin işleyişini ölçmek, hataları bulmak, ürünü geliştirmek | Kullanım kayıtları; sizinle ilişkilendirilmeyen hata kayıtları | md. 5/2-f |
| 15-a | Aile grupları: aileleri Moyo Ebeveyn'i kullanma biçimine göre gruplamak ve buna göre destek önceliği belirlemek, sorun yaşayan hesapları bulmak, ürünün odağını seçmek. Gruplar fiyat, erişim ya da tanıtım farkı için kullanılmaz; çocuğun verisi, uzman bağlantısı ve tanışma yanıtları girmez. Bu işlemeye itiraz edebilirsiniz (6. bölüm) | Kullanım kayıtları (kayıt tarihi, uygulamaya girilen günler, oyunun bağlı olup olmaması), aile adı | md. 5/2-f |
| 15-b | Destek önerileri: çocuğunuzun Moyo'daki rutin gidişine bakarak rutini zorlaşan ailelere uygulama içinde rutin önerisi ve destek sunmak. Bu incelemede çocuğun adı gösterilmez, yalnız yaş grubu görünür; yalnız yetkili tek kişi, gerekçe yazarak bakar ve her bakış kayda geçer. Puan, tanı ya da risk derecesi üretilmez; sonuç saklanmaz; reklam, fiyat ya da erişim farkı için kullanılmaz. Davranış kayıtları, mesajlar, tanışma yanıtları ve uzman kayıtları girmez. **Aile › Hesap**'tan istediğiniz an kapatırsınız; ailede bir ebeveyn kapatırsa ailedeki hiçbir çocuğun gidişine bakılmaz. Bu işlemeye ayrıca itiraz da edebilirsiniz (6. bölüm) | Rutin tamamlama oranı, "Yapamam" yanıtları, onay bekleyen adımlar, son tamamlama tarihi (son 12 hafta); size ulaşmak için aile adı | md. 5/2-f |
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

**5.2. Çocuğunuzun Moyo Oyun cihazı.** Bağlı cihaz yalnız o çocuğun profilini, maceralarını (sizin verdiğiniz adımlar oyunda macera olarak görünür), ona yazdığınız mesajları, ona açık ödülleri ve kendi İnci ve Güneş Taşı hareketlerini görür. Kardeşler birbirinin mesajlarını görmez.

**5.3. Uzman — yalnız açık rızanızla.** Bir uzmanın davetini onaylar ve çocuğunuzu seçerseniz:
- **Kim görür:** davet eden uzman; o kliniğin sahibi; klinik sahibinin bu paylaşımı atadığı ekip üyeleri.
- **Ne görür: Takip Bilgileri.** Onay ekranındaki rıza cümlesinde geçen "Takip Bilgileri", uygulamada sizin ve çocuğunuzun bıraktığı şu kayıtlardır ve yalnız bunlardır: çocuğun profil bilgileri ve ailedeki ebeveynlerin adı; rutinleri, adımları ve atamaları, adımların durumu ve değişiklik geçmişi; çocuğun "Yaptım" ve "Yapamam" işaretleri ("Yapamam" nedeni, çocuk seçtiyse); onay ve ret kararlarınız (verdiğiniz Güneş Taşı sayısı dahil), adıma eklediğiniz not ve motivasyon yanıtınız; davranış kayıtları ve davranış kaydına sizin eklediğiniz sesli notlar (uygulama kendiliğinden ses kaydetmez; mikrofon yalnız siz kayda bastığınızda açılır); uzmanın tanımladığı hedef davranışlar için bildirdiğiniz **davranış olayları** ve "Bugün olmadı" işaretleriniz; randevulara verdiğiniz yanıt ve notunuz; rutin ve adım önerilerine kararlarınız. Paylaşımdan önceki rutin ve davranış kayıtlarının geçmişi de görünür. Bu liste kapalıdır; uzmana yeni bir kayıt türü açılacaksa önce bu liste değişir ve rızanız yeniden istenir.
- **Ne görmez:** mesajlarınız (içindeki fotoğraf ve sesler dahil), çocuğunuzun profil fotoğrafı, İnci hareketleri, Güneş Taşı bakiyesi ve harcamaları, ödüller, oyun kaydı, tanışma yanıtlarınız.
- **Dayanak ve rol:** Bu paylaşımın dayanağı, çocuğunuzun velisi olarak verdiğiniz açık rızadır (KVKK md. 6/3-a); uzmanın kendi tuttuğu notlar ve hedefler bakımından ise veri sorumlusu uzman ya da kliniğidir, biz bu kayıtları onun adına ve talimatıyla saklarız.
- Uzman bu kayıtları **yalnız okur**, değiştiremez. Size rutin ve adım önerebilir, hedef davranış tanımlayabilir, randevu açabilir (girdiyse seans ücretiyle) ve rapor gönderebilir (raporda uzmanın kısa notu olabilir; gönderilen rapor uygulamanızda kalır, uzman sonradan düzeltemez ya da geri çekemez); kabul edip etmemek, uygulayıp uygulamamak size kalmıştır.
- **Durdurma:** Uzmanım bölümünden (uzmanın sayfasında Uzmanı yönet › çocuğu ayır ya da uzmanı kaldır) paylaşımı durdurduğunuz an uzmanın erişimi biter ve uzman sizin ve çocuğunuzun kayıtlarını artık göremez (önceki kayıtlar dahil); uzmanın kendi aldığı notlar ve hedefler onda kalır; o uzmanla yürüttüğünüz olay bildirimi ve randevular da size ve uzmana kapanır. Uzmanın o güne kadar Moyo Uzman'a yazdığı kendi notları ve hedefleri kliniğin kayıtlarında kalır; bu kayıtları siz görmezsiniz.
- **Önceki uzmanın kayıtları:** Takibi başka bir uzmana taşırsanız ve ayrıca izin verirseniz, önceki uzmanın Moyo Uzman'a girdiği notları, hedefleri, haftalık değerlendirmeleri ve rutin ve adım önerileri yeni uzmana **yalnız okunur** olarak açılır. Amaç takibin kesintisiz sürmesidir. Önceki uzmanın adı ve bilgileri yeni uzmana gösterilmez. Bu izni Uzmanım bölümünden istediğiniz an geri alırsınız; erişim hemen biter.
- **Uzmanlar doğrulanmaz.** Platform uzmanın kimliğini, unvanını ve meslek yetkisini doğrulamaz; uzman hakkında bir doğrulama, yetki beyanı ya da hizmet kalitesi taahhüdü vermez. Uzmanın adı ve unvanı kendi beyanıdır. Paylaşmadan önce uzmanı gerçek hayatta tanıdığınızdan emin olun.
- **Uzman ile aile arasındaki ilişki.** Uzman ile aile arasındaki mesleki ilişki (hizmet, ücret, randevu, iletişim ve öneriler) yalnız onların arasındadır; Moyo bu ilişkinin tarafı, aracısı ya da güvencesi değildir. Her kullanıcı kendi girdiği kayıttan sorumludur.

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

Moyo Ebeveyn'de bugün satın alma yoktur. Daha önce bir abonelik satın alındıysa satışı **Apple** yapmıştır. Satın alma sırasında Apple'a verdiğiniz bilgiler (ödeme bilgisi dahil) Apple'ın kendi gizlilik koşullarına tabidir; bunlar bize gelmez. Apple bize yalnız abonelik durumunu ve işlem kimliğini iletir.

**Google ya da Apple ile giriş (siz seçerseniz).** Düğmeye dokununca o şirketin kendi giriş ekranı açılır. Girişte Google ve Apple, sizin onlardaki hesabınız bakımından bağımsız veri sorumlusudur; orada verdiğiniz bilgiler ve hangi uygulamaya girdiğiniz bilgisi onların gizlilik koşullarına tabidir. Bize ad, e-posta ve hesap kimliği gelir; Google profil fotoğrafınızın adresini de gönderir, onu kullanmayız. Giriş sırasında onlara çocuğunuza ya da ailenize ait bilgi göndermeyiz.

**5.6. Yurt dışına aktarım.** Yukarıdaki sağlayıcıların sunucuları Türkiye dışında olabilir. Aktarımın amacı yalnız hizmeti çalıştırmaktır (veritabanı, depolama, e-posta, ödeme, bildirim). Aktarımda her sağlayıcının veri işleme sözleşmesindeki güvencelere dayanırız; sözleşmelerin bağlantıları Hizmet Sağlayıcılar listesindedir. Aktarılan ülke için Kurul'un yeterlilik kararı ya da sağlayıcıyla imzalanmış Kurul standart sözleşmesi bulunduğunda ona dayanır, standart sözleşmeyi imzadan sonra 5 iş günü içinde Kurul'a bildiririz. Davranış kayıtları ve olaylar, not alanları ve uzmanla paylaşılan kayıtlar da bu sunucularda saklanır. Google ya da Apple ile girmeyi seçtiğinizde giriş, sizin o şirketteki hesabınızla ve o şirketin koşullarıyla yapılır; bu adımda verinizi biz aktarmayız, o şirket bize yalnız giriş bilgilerini (ad, e-posta, hesap kimliği; Google ayrıca profil fotoğrafı adresini, onu kullanmayız) iletir.

**5.7. Yetkili kurumlar.** Mahkeme, savcılık ya da yetkili bir kamu kurumunun usulüne uygun talebi olursa veriler, talebin kapsamıyla sınırlı olarak aktarılabilir. Kanun yasaklamıyorsa sizi bilgilendiririz.

**5.8. İşletme devri.** Birleşme, devir ya da varlık satışı olursa veriler aynı amaçlarla ve aynı koruma düzeyiyle devralan tarafa geçebilir. Sizi önceden bilgilendiririz; hesabınızı silme hakkınız saklıdır.

**5.9. Yetkili ekibimizin erişimi.** Ekibimizin yetkili üyeleri yalnız destek talebinizi yanıtlamak, güvenlik ve kötüye kullanım incelemesi, abonelik sorunları ve kanuni yükümlülükler için hesap bilgilerinize ve kullanım kayıtlarınıza erişebilir. Erişim iki adımlı girişle ve gerekçe yazılarak yapılır; her erişim değiştirilemez bir denetim kaydına geçer. Destek talebinizde en yetkili rol (sahip), talep numarasını ve gerekçesini yazarak, yalnız ailenizin son 90 günlük rutinlerine, ödül ve İnci hareketlerine, davranış kayıtlarınıza ve uzmanınıza bildirdiğiniz davranış olaylarına bakabilir; davranış kaydının yazılı kısmı yalnız talebiniz onunla ilgiliyse açılır. Kayıtlarınız yalnız ailenize kayıtlı bir ebeveynin, kayıtlı e-posta adresinden yazdığı talep üzerine açılır; istediğinizde açılışların listesini (tarih ve talep numarası) veririz. Kaydınızı yalnız hesabınıza kayıtlı e-posta adresinden yazdığınız ve "Bu talebi siz mi gönderdiniz?" sorumuza aynı adresten onay verdiğiniz istek üzerine, belirli alanlarda düzeltiriz (Gizlilik Politikası 9. bölüm); silme, onay, İnci ya da Güneş Taşı değişikliği bu yolla yapılmaz. Düzeltilen kayıtta "destek tarafından düzeltildi" işareti görünür, kayıt uzmanınızla paylaşılıyorsa uzmanınız da görür. **Mesaj içerikleri, fotoğraflar ve ses kayıtları ekip ekranlarında gösterilmez.** Uzmanınızın notları, seans kayıtları ve rapora kendi yazdığı not ("Uzmanınızın notu") ekip ekranlarında gösterilmez; ekibimiz bunları açmaz. Uzmanınızın size gönderdiği raporun sizin kayıtlarınızdan üretilen kısmına (sayılar, tablolar ve grafikler) ise ekibimizin en yetkili rolü, uzmanın ya da sizin destek talebinizi çözmek, hizmetin düzgün çalışması için bildirilen ya da sistemin bulduğu bir hatayı gidermek, güvenlik ya da kötüye kullanım incelemesi ve kanuni yükümlülük için, uzmanın sözleşmedeki talimatıyla ve gerekçe yazarak bakabilir; her açılış silinemez bir kayda geçer. Raporun dayandığı kendi kayıtlarınıza destek talebinizle yukarıdaki yolla bakılır. Sizin isteğinizle uzman kaydı değiştirilmez, isteğinizi uzmanınıza iletiriz. Tanışma yanıtlarınızı kişi bazında yalnız en yetkili rol (sahip) gerekçe yazarak açabilir (rızaya bağlı dokuz yanıtı yalnız öneri sistemini hazırlamak için); destek ekranlarında tanışma yanıtları görünmez; öteki ekip üyeleri yalnız kimliksiz toplamları görür.

### 6. Verileri nasıl topluyoruz

Verileri elektronik ortamda, otomatik ya da kısmen otomatik yollarla toplarız:
- Moyo Ebeveyn'e sizin girdiğiniz bilgilerden;
- çocuğunuzun Moyo Oyun'da yaptığı işlemlerden ("Yaptım", "Yapamam", mesaj, ödül isteği);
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

**Uygulamayı açmadan silme:** Uygulamayı açamıyorsanız hesabınıza kayıtlı e-posta adresinizden `destek@moyoapp.com.tr` adresine yazın (konu: "KVKK başvurusu: hesap silme") ya da `https://moyoapp.com.tr/destek` sayfasındaki destek formunda "Kişisel veriler (KVKK)" konusunu seçin. Talebinizi, hesabınıza kayıtlı adrese gönderdiğimiz doğrulama iletisini onayladığınızda işleme alırız; en geç 30 gün içinde sonuçlandırır ve aynı adrese bildiririz. Saklamak zorunda olduğumuz kayıtları ve sürelerini yukarıdaki tabloda yazdık. Bir çocuğunuzun profilini ya da yalnız oyun yedeğini silmek isterseniz aynı yoldan başvurabilirsiniz; en geç 30 gün içinde sileriz.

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
- Moyo Ebeveyn içinden: Aile › Hesap › Yasal ve gizlilik › KVKK başvurusu (hesabınıza bağlıdır, kimliğinizi ayrıca kanıtlamanız gerekmez);
- Moyo Ebeveyn'e kayıtlı e-posta adresinizden `destek@moyoapp.com.tr` adresine (konu: "KVKK başvurusu");
- yazılı ve imzalı olarak yukarıdaki kimlik tablosunda yazan adrese;
- kayıtlı elektronik posta (KEP) ya da güvenli elektronik imzayla `[KEP ADRESİ]` adresine.

10.2. Başvurunuzda adınızı, hesabınızdaki e-posta adresini ve ne istediğinizi yazın. Başvurunun size ait olduğunu doğrulamak için ek bilgi isteyebiliriz.

10.3. Başvurunuzu en geç **30 gün** içinde sonuçlandırırız. Yanıt ücretsizdir; işlem ayrıca bir maliyet gerektirirse Kurul'un belirlediği tarifeye göre ücret istenebilir.

10.4. Başvurunuz reddedilirse, yanıtı yetersiz bulursanız ya da süresinde yanıt alamazsanız, yanıtı öğrendiğiniz tarihten başlayarak 30 gün ve her hâlde başvuru tarihinden başlayarak 60 gün içinde Kişisel Verileri Koruma Kurulu'na şikâyette bulunabilirsiniz (KVKK md. 14).

### 11. Bu metin değişirse

Her metnin bir yürürlük tarihi vardır. Esaslı bir değişiklikte sizi uygulamada bilgilendiririz; açık rızaya dayanan bir işlemin kapsamı değişirse yeniden onayınızı isteriz. Önceki metinler `moyoapp.com.tr` adresinde arşivlenir.

Yürürlük tarihi: `[TARİH]`

## Avukata notlar

1. **Davranış kaydının tek dayanağı (avukat dosyası soru 11):** önceki taslakta iki dayanak vardı ("md. 5/2-c; sağlık verisi sayılırsa md. 6/2 açık rıza"). 14 Kasım kararına göre metin kayıtlara "sağlık verisidir" demiyor; 4. tablonun 5. satırına tek dayanak olarak md. 5/2-c yazıldı (uzmanla paylaşım 9. satırdaki açık rızayla). Kayıt (öncesi–davranış–sonucu, şiddet 1–5, ses) özel nitelikli veri içerirse md. 6/3 düzeninde 5/2-c yeterli olmayabilir; o durumda tek dayanak md. 6/3-a açık rıza olur ve ilk davranış kaydından önce ayrı rıza ekranı gerekir (yazılım işi). Ses kaydında başka kişilerin (öğretmen, kardeş) sesi de olabilir.
2. **Tanışma yanıtlarında özel nitelikli veri sınırı:** tanı ve ilaç soruları ile `saglik-yanit-v1` rızası 14 Kasım 2026'da kalktı (eski yanıtlar silindi). Kalan "Çocuk şu uzmanlardan biriyle çalışıyor mu? (davranış terapisti, dil-konuşma terapisti/ergoterapist, psikolog ya da psikiyatrist)" sorusu ve geçen hafta davranış sıklığı soruları (öfke nöbeti, endişe, dikkat isteyen işlerden kaçınma; 14 Kasım'da eklenen "yerinde durmakta ya da sırasını beklemekte zorlandı", "plan değişince ya da bir işten ötekine geçerken zorlandı") açık rızasız, md. 5/2-c ile alınıyor (kaynak: `admin-panel/src/data/tanisma_sorulari.json`). Bunlar özel nitelikli veri sayılırsa ayrı açık rıza gerekir mi? **Çözüldü 24 Aralık 2026:** dokuz soru artık açık rızaya bağlı (`tanisma-yanitlari-v1`, Açık Rıza Metinleri 3. bölüm). İzinden önce deneme hesaplarında verilmiş yanıtlar silinmedi (Oguz kararı 25 Aralık 2026, 00.04: gerçek müşteri yok); izin ekranı açılınca bunlar çocuk profiline ve önerilere girmez. Yanıtlar uzmana gitmez; kişi bazında yalnız panelin sahip rolü görür.
3. **Çocuk verisinin dayanağı:** çocuk ilgili kişidir; dayanak veliyle kurulan sözleşme (md. 5/2-c) olarak yazıldı. Yeterli mi, yoksa veliden çocuk adına açık rıza mı gerekir? 13 yaş ve üstü (yaş grubu C) için çocuğun kendi görüşü?
4. **Uzman notlarında veri sorumlusu:** kullanıcı kararı (20 Kasım 2026, A.4): uzmanın girdiği kayıtlarda uzman (klinik) veri sorumlusu, Moyo veri işleyen (Gizlilik Politikası 4. bölüm, Veri İşleme Eki); avukat teyidi. Paylaşım durdurulunca uzmanın kendi notlarının klinikte kalması (`akislar.md` 5.3) ve aile hesabı silindiğinde bu notların akıbeti teyit edilmeli; uzmanın ayrıca kendi aydınlatma yükümlülüğü olur mu?
5. **Yurt dışı aktarım:** Supabase bölgesi (Frankfurt, Almanya; AB bölgesi); 2024 sonrası md. 9'da standart sözleşme + 5 iş günü bildirim özel nitelikli veri içerebilecek kayıtlar için de yeterli mi; Apple (bildirim) ve RevenueCat'in rolü (veri işleyen mi, bağımsız veri sorumlusu mu). `hukuk_notlari.md` I2'deki "sağlık verisi için ayrıca açık rıza" cümlesi yeni md. 9 düzeninde gerekli mi? (14 Aralık 2026: md. 6 dayanağı çözüldü (asıl kaynak): uzmanla paylaşımda velinin açık rızası md. 6/3-a (TMK md. 342), uzmanın kendi kayıtlarında md. 6/3-e, yeterli önlemler md. 6/4 ve Kurul'un 2018/10 sayılı kararı; 5.3'e dayanak ve rol cümlesi eklendi. md. 9 kısmı avukata kalan tek soruda: `surumler/avukata-sorular-2026-12-14.md`; takip `48-yurt-disi-aktarim-takibi.md`.)
6. **(Kapandı, v2.) Uygulama içi KVKK başvurusu:** 27 Ekim 2026'dan beri var (`migrations/20261027200000_legal.sql`, `akislar.md` 17); 10.1'deki ekran yolu Gizlilik Politikası v2 ile aynı yazıldı. KEP adresi gerekli mi sorusu açık.
7. **Üçüncü taraf analiz çelişkisi:** `CANLIYA_ALMA.md` 4. bölümde ParentApp için Sentry + PostHog planı var; olgular "üçüncü taraf analiz yok" diyor. Eklenirse "Kısaca"daki "izlemeyiz" cümlesi, 5.5 tablosu ve yurt dışı aktarım değişir; yeni sürüm gerekir.
8. **Saklama süreleri:** 20 Kasım 2026'da `42` §4 önerileriyle dolduruldu (kullanıcı: "uygun"; sistemin `retention_run` ayarlarıyla aynı: bildirim 365, kullanım 760, denetim 1825, KVKK 1095, destek 730). Ödeme olaylarının 10 yılı ve yedeklerin en çok 30 günü sistemde zamanlanmış iş değildir; yedek süresi Supabase planıyla teyit edilmeli. Bildirim, KVKK ve destek satırları tabloya eklendi. Periyodik imha işi kuru çalıştırmayla çalışıyor (`CANLIYA_ALMA.md` 1.6). Deneme geçmişi (e-posta özeti) kaydı 8 Aralık 2026 kararıyla tutulmuyor; bu soru kapandı.
9. **Uzman daveti** (`hukuk_notlari.md` A13): ebeveynin e-posta adresi uzmandan geliyor; aydınlatmanın ilk e-postada yapılması yeterli mi, dayanak (md. 5/2-f) uygun mu?
10. **VERBİS** gerekliliği ve veri ihlali prosedürü (72 saat). Kullanıcı görüşü (20 Kasım 2026, A.5): VERBİS gerekmez (veri sorumlusu gerçek kişi; ana faaliyet özel nitelikli veri işleme değil); avukat teyidi. Metinde VERBİS kaydı anlatımı yok.
11. Canlıdan önce test e-posta yolu (Google Gmail SMTP) kaldırılmazsa 5.5 tablosuna eklenmeli. Expo yedek bildirim yolu canlıda kapatılırsa 5.5'ten çıkar (`41-alt-isleyenler.md` not 3). (14 Aralık 2026: Expo yolu kaldırıldı, proposed/20261214120000_push_without_expo.sql; 5.5'ten çıkarıldı.)
12. **Ebeveyn eğitimi ve davranış olaylarının dayanağı (4. tablo 8. satır):** bu kayıtlar yalnız uzmanla paylaşım içinde oluşur ve uzman içindir; dayanak paylaşım rızası (`uzman-paylasim-v1`) olarak yazıldı. Rıza metninin bu kalemleri (ve randevu yanıtlarını, ders uygulama günlerini) kapsadığı yeterince açık mı, yoksa rıza metninde açık satır ve yeni sürüm mü gerekir (`hukuk_notlari.md` 26a)?
13. **Madde numarası:** 7499 sayılı Kanun (1 Haziran 2024) sonrası özel nitelikli veride açık rıza md. 6/3-a'dır; önceki taslaktaki "md. 6/2" atıfları buna çevrildi. Avukat teyidi. (14 Aralık 2026: çözüldü (asıl kaynak, KVKK md. 6/3-a).)
14. **Konum cümlesi (Kısaca, 3; kullanıcı 20 Kasım 2026, A.2):** "Moyo'daki kayıtlar, kullanıcıların uygulamayı kullanma alışkanlığına ilişkin kendi girdiği takip kayıtlarıdır; Moyo sağlık verisi ya da başka özel nitelikli veri istemez ve bu amaçla işlemez." Kayıtları niteleyen "özel nitelikli veri içerebilir" cümleleri bu cümleye çevrildi; koruma ağı (serbest metne tanı/ilaç yazılmaması, güvenlik önlemleri, uzmanla paylaşımda açık rıza) kaldı. Konumumuz bu; md. 6 kapsamının teyidi avukatta (not 1 ve 2 bu konuma göre okunmalı). Davranış kaydının tek dayanağı md. 5/2-c kaldı.
15. **Genel ilke (1.4):** sorumluluğun Moyo'da olmadığı ana fikri (kullanıcı isteği 20 Kasım 2026) bütün metinlerde aynı sözlerle; "yasanın izin verdiği en geniş ölçüde" ve "kast, ağır kusur ve tüketicinin vazgeçilemez hakları saklıdır" sınırı TBK md. 115 ve TKHK md. 5 karşısında maddeyi ayakta tutmak için korundu; KVKK yükümlülükleri saklı tutuldu.
16. **Uzmanın gördükleri (5.3) ve `uzman-paylasim-v1`:** kullanıcı kararı (C.12): v1 ile devam. 5.3'teki "ne görür / ne görmez" listesi Açık Rıza Metinleri 1.1 ve rıza cümlesiyle aynı tutuldu (20 Kasım 2026'da karşılaştırıldı ve eşitlendi). 28 Aralık 2026: yeniden eşitlendi; takip planı ve dersler koddan çıktığı için (Moyo Ebeveyn'de parent-app PR 164) iki listeden de çıktı (`uzman-paylasim-v4`, Moyo ekibi maddesiyle `-v5`).
17. **Ailenin kendi kayıtları (7. tablo; kullanıcı kararı 3A, 20 Kasım 2026):** uzmanın hesabı ya da kliniği silinince ailenin girdiği eğitim yanıtları ve davranış olayları ailede salt okunur kalır. Sunucu kuralı `supabase/migrations/20261120200000_family_keeps_records.sql` uygulandı (22 Kasım 2026); metin bugünkü sistemle uyumlu. Paylaşım geri alınınca (satır silinmez) aile bu kayıtları bugün görmüyor (`50` not 9b).
18. **Bildirim ayarları (4 satır 14; kullanıcı kararı 5a):** adım bildirimlerinin ebeveyn ayarlarından açılıp kapanması ve kampanya izninin ayrı anahtar olması bildirim tercihleri işine bağlı (`akislar.md`, başka pencere); ekranlar yapılmadan yayımlanırsa satır sadeleşmeli. 12 Aralık 2026: bildirim ayarları ekranı Moyo Ebeveyn'de var; tanıtım iletisi anahtarı yok, satır "Şu an tanıtım iletisi göndermiyoruz; başlarsak önce ayrıca izninizi isteriz." diye yazıldı (öneri uygulandı, Oguz onayına bağlı). Hukuki sebep sorusu Gizlilik Politikası not 19'da (A6).
19. 23 Kasım 2026: ebeveyn eğitimi ve kısa ebeveyn dersleri lansmanda kapalı; metinden çıkarıldı, açılırken `hukuk/ek-ebeveyn-egitimi.md`'den geri eklenir (yeni sürüm). (28 Aralık 2026: kapandı; özellik koddan çıkıyor (parent-app PR 164), 5.3 ve Açık Rıza Metinleri 1.1 yeniden eşit, not 16.) Not 12 ve 17'deki eğitim soruları o zaman yeniden geçerli olur.
20. **Aydınlatmada onay istenmemesi (v2; KVKK İlke Kararı 2026/347):** metnin hiçbir yerinde onay ya da kabul istenmiyor; uygulama aydınlatmayı kutusuz gösterip yalnız "gösterildi" kaydı tutuyor (`50` §2, §6). Ancak `tools/legal_seed.py` aydınlatmaları "onay ister (okundu)" diye yüklüyor (`50` not 1). Kayıt adının ve uygulamadaki yeniden gösterim ekranının "onay" izlenimi vermediği teyit edilmeli; gerekirse tohum aracı ayrı iş olarak düzeltilir. (12 Aralık 2026: çözüldü; aydınlatmada onay ya da kabul istenmez, metin bunu söylüyor; `legal_seed.py`'nin aydınlatmaları "gösterilir" diye yüklemesi bu metnin dışında ayrı iş; kaynak hukuk/surumler/arastirma-2026-12-12.md)
21. **Hukuki sebebin her amaca ayrı yazılması (v2; Tebliğ md. 5, İlke Kararı 2026/347):** 4. bölümdeki genel liste "tablodaki kısaltmalar" diye yeniden adlandırıldı; her amacın sebebi tablonun kendi satırında. Birden çok sebep yazılan satırlarda (12, 16, 17, 18, 19) hangi işlemin hangi sebebe dayandığının ayrıştırılması gerekir mi? (12 Aralık 2026: çözüldü, koruyucu seçenek; 12, 16, 17, 18 ve 19. satırlar "işlem, tek sebep" alt satırlarına bölündü, yeni sebep eklenmedi; 16c ve 17b'nin md. 5/2-f'ye, 18a'nın md. 5/2-ç'ye, 19a'nın md. 5/2-a'ya bağlanması avukatın gözünden geçmeli; kaynak hukuk/surumler/arastirma-2026-12-12.md)
22. **Uygulamayı açmadan silme ve tek çocuk profili (v2; 7. bölüm; Google Play web silme yolu):** e-posta ve destek formu yolu Gizlilik Politikası v2 13. bölümle aynı yazıldı. Destek formunun Başvuru Usul Tebliği kanalı sayılıp sayılmadığı ve kayıtlı e-postayla kimlik doğrulamanın yeterliliği Gizlilik Politikası not 18'deki soruyla birlikte cevaplanmalı. Tek çocuk profilini silme ekranı uygulamada yok; başvuruyla yapılıyor. (12 Aralık 2026: çözüldü, koruyucu seçenek; form başvurusu hesaba kayıtlı adrese gönderilen doğrulama iletisiyle onaylanır, tek profil ya da yalnız oyun yedeği aynı yoldan 30 günde silinir. Doğrulama iletisinin bugün ekipçe elle mi gönderildiği, otomatik bağlantı mı olduğu olgu olarak teyit edilmeli; kaynak hukuk/surumler/arastirma-2026-12-12.md)
23. **Tanışma yanıtları (v2; 9. bölüm):** v1 "tanışma yanıtlarını uygulamada değiştirmek ya da silmek" diyordu; Moyo Ebeveyn'de tanışma soruları yalnız eksikse açılıyor, yanıtları sonradan değiştiren ya da silen ekran yok (`parent-app` `MeScreen`). Cümle başvuru yoluna çevrildi; ekran eklenirse geri yazılır. 12 Aralık 2026: ürün kararı 8 bekliyor (öneri b: Ayarlar'a "Tanışma yanıtlarım: düzenle / sil"); metin bugünkü ürünü, başvuru yolunu anlatır.
24. **Android sürümü ve RevenueCat (12 Aralık 2026):** 5.5'e Android sürümü için Google'ın bildirim hizmeti (Firebase Cloud Messaging) eklendi; Android sürümü henüz yayında değil. RevenueCat satırına bugünkü olgu yazıldı: Moyo Ebeveyn ücretsizken de iPhone ve iPad'de hesabın rastgele kimliği gidiyor. Araştırmanın önerisi bu çağrının Moyo Ebeveyn'de kapatılması (ürün kararı 38, b; Moyo penceresi); kapatılınca satır ve 3. tablodaki cümle yeni sürümle çıkar.
