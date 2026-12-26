# Moyo Ebeveyn Açık Rıza Metinleri
| Anahtar | — (her rıza kendi anahtarıyla: `uzman-paylasim-v3`, `uzman-gecis-v1`, `tanisma-yanitlari-v1`, `davranis-konu-v1`) | Sürüm | v5 | Durum | Taslak (25 Aralık 2026: 4. bölüm kaldırıldı, 5. bölüm eklendi; 26 Aralık 2026: 5. bölüm tanışma ekranına taşındı, 1. bölüme Moyo ekibi bilgi satırı; v4 yayımlanmadı, v3 yayında) |
| Nerede | Moyo Ebeveyn (ParentApp): uzman davet ekranı, çocuk seçme ekranı ve Uzmanım bölümü | Dayanak | KVKK md. 3/1-a (açık rıza tanımı), md. 4, 5/1, 6/3-a, 10, 11; Aydınlatma Yükümlülüğü Tebliği (aydınlatma ile rıza ayrı yapılır); Kurul'un açık rıza rehberi |

> Taslak, 27 Ekim 2026. Olgular: `hukuk/00-olgular.md` §3. Kaynak maddeler: `sozlesme/hukuk_notlari.md` B (ürün adı ve iş nesnesi adı dışında aynen korundu), E, F, I4–I5; akışlar `sozlesme/akislar.md` 5.3, 10, 11. Ekran metinleri uygulamanın diliyle ("sen"), rıza cümleleri birinci tekil şahısla (B'deki gibi) yazıldı. Hukuki görüş değildir.
> 24 Aralık 2026 (v4 taslağı, `hukuk_notlari` AB): 1. bölüm `uzman-paylasim-v2`: "Yapamam" yanıtları ve nedeni, davranış kaydındaki ses kaydı, mesajlardaki fotoğraf ve sesler açıkça yazıldı; başka çocuk ekleme aynı ekranla. Yayımlanmadı; Oguz onayı bekler.
>
> 20 Kasım 2026: 14 Kasım kararları, çekirdek maddeler, Moyo adları, deneme 14 gün (sürüm v1 kaldı). Eski 1. bölüm "Sağlık yanıtları" (`saglik-yanit-v1`, tanı ve ilaç soruları) 14 Kasım 2026'da kaldırıldı (`migrations/20261114200000_intake_observation_owner.sql`; eski yanıtlar silindi, `intake_answers.consent_version` doldurulmuyor); bölümler yeniden numaralandı (2 → 1, 3 → 2). Ekibin tanışma yanıtlarını görmesi bu metinden çıktı (o anlatım yalnız eski 1. bölümdeydi; kişi bazında yalnız panel sahibi görür, `hukuk_notlari.md` M4). Paylaşım kapsamı "uygulamada bıraktığın kayıtlar" diye yazıldı ve davranış olayları, ebeveyn eğitimi yanıtları, ders uygulama günleri, randevu yanıtları eklendi (`akislar.md` 20, 22–24). Rıza metinlerinde (E uyarısı, B metni) yalnız ürün adı ve iş nesnesi adı güncellendi; sürüm adları değişmedi (`hukuk_notlari.md` 27a).
> 20 Kasım 2026 (ikinci tur, kullanıcının avukat sorularına yanıtları): `uzman-paylasim-v1` ile devam (C.12); 1.1 "ne paylaşılır / paylaşılmaz" listesi ve rıza cümlesi Ebeveyn Aydınlatma Metni 5.3 ile aynı kapsama getirildi; 1.2'deki belge rozeti çıktı (belge yükleme kaldırıldı); "Haklar" adresi `destek@` (tek iletişim adresi).
> 10 Aralık 2026: v2 taslağı (KVKK İlke Kararı 2026/347, Apple 5.1.1, olgu denetimi; değişiklik listesi hukuk/surumler/degisiklikler-2026-12-10/). Yayımlanmadı.
> 12 Aralık 2026: v2 son taslak (araştırma hukuk/surumler/arastirma-2026-12-12.md; değişiklik listesi hukuk/surumler/degisiklikler-2026-12-12/). Sürüm v2 kaldı. Yayımlanmadı.

## Kısaca

- Bu metin **açık rıza metnidir.** Aydınlatma Metni ayrı bir metindir ve senden onay istemez. Rızanı ayrı bir ekranda, ayrı bir beyanla verirsin.
- Bu onaylar **isteğe bağlıdır.** Vermezsen Moyo Ebeveyn'i kullanmaya devam edersin.
- Onay kutuları **hiçbir zaman önceden işaretli gelmez.** Her onay kendi ekranında, kendi metniyle sorulur.
- **Uzmanla paylaşım:** yalnız seçtiğin uzman ve seçtiğin çocuk. Paylaşılanlar uygulamada bıraktığın ve "Takip Bilgileri" diye tek tek sayılan kayıtlardır. Uzman kayıtları yalnız okur.
- **Önceki uzman kayıtları:** yeni uzmana yalnız okunur açılır; önceki uzmanın adı gizlenir.
- **Davranışlarla ilgili yazılardan istatistik:** davranış kaydına ve uzmanının istediği olay bildirimine yazdıkların, yalnız sen ve ailedeki öteki ebeveyn izin verirseniz, Moyo'nun kendi veritabanında otomatik olarak bir konuya (ör. uyku, ödev) çevrilip kimliksiz sayılır; yazıyı hiçbir kişi görmez.
- **Tanışmadaki dokuz soru:** çocuğun bir uzmanla çalışıp çalışmadığı ve geçen haftaki bazı davranışların sıklığı yalnız onay verirsen sorulur ve saklanır; vermezsen atlanır.
- Her onayı **istediğin an geri alırsın;** erişim hemen biter.
- Hangi rızayı ne zaman verdiğin, metnin sürümüyle birlikte kaydedilir.

"İşleten": Moyo'yu işleten gerçek kişi; kimlik ve iletişim bilgileri Gizlilik Politikası'nın 1. bölümünde yazılıdır. "Moyo" ya da "Platform": İşleten tarafından işletilen uygulamaların (Moyo Ebeveyn, Moyo Oyun, Moyo Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer.

## Bütün rıza ekranları için ortak kurallar

1. Aydınlatma ile açık rıza **ayrı** düzenlenir. Bu rızaların konusu olan işleme Ebeveyn Aydınlatma Metni'nde (`aydinlatma-ebeveyn`, 5.3) anlatılır; metin kayıt sırasında gösterilir ve Aile › Hesap › Yasal ve gizlilik'te her zaman açıktır. Rıza ekranı ayrıca bir aydınlatma kutusu ya da bağlantı göstermek zorunda değildir; rıza cümlesi neyin, kimle ve ne için paylaşıldığını kendi içinde söyler; tanımlı bir terim kullanıyorsa tanımı ve geri alma yolu onay kutusundan önce bir dokunuşla açılır. Aydınlatmayı okumak rıza sayılmaz.
2. Onay kutusu **önceden işaretli gelmez.** Onay düğmesi kutu işaretlenmeden açılmaz.
3. Ret ya da vazgeç seçeneği onay düğmesi kadar görünür olur. Her ekranda şu cümle bulunur: **"Reddetmen uygulamayı kullanmanı engellemez."**
4. Rıza, Kullanım Koşulları onayının içine gömülmez; hizmet koşulu yapılmaz.
5. Onayın sürümü, onaylayan ebeveyn ve zaman kaydedilir. **Ekrandaki metin değişirse sürüm adı da değişir** (`…-v2`); sistem hangi sürümün onaylandığını tutar.
6. Geri alma yolu her zaman uygulamanın içindedir ve onay vermek kadar kolaydır. Geri alma, o ana kadar yapılan işlemleri geçersiz kılmaz.
7. Her rıza **tek ve belirli bir konuya** ilişkindir (1. ve 2. bölüm ayrı sorulur), **bilgilendirmeye dayanır** (daha önce verilen Aydınlatma Metni ve konusunu, alıcısını ve amacını kendi içinde söyleyen rıza cümlesi) ve **özgür iradeyle** verilir (isteğe bağlıdır, hizmet koşulu yapılmaz, vermemenin bir sonucu yoktur).

---

## 1. Uzmanla paylaşım
| Anahtar | uzman-paylasim-v2 | Sürüm | v2 | Durum | Yürürlükte (önceki onaylar `uzman-paylasim-v1` adıyla kayıtlı kalır) |
| Nerede | Moyo Ebeveyn › bekleyen davet ekranı ("[Uzman], [çocuk] ([yaş grubu]) için seni davet etti. Bilgiler doğru mu?") Uzmanım › kod gir › çocuk seçme ekranı ve Uzmanım › [uzman] › başka çocuk ekleme (aynı ekran, o çocuk seçili açılır) | Dayanak | KVKK md. 5/1, md. 6/3-a, md. 3/1-a, md. 10 |

### 1.1 Bu paylaşımın aydınlatması (özet) ve "Takip Bilgileri" tanımı

Paylaşımın aydınlatması Ebeveyn Aydınlatma Metni 5.3'tedir ve kayıt sırasında gösterilir; rıza ekranında ayrıca gösterilmez. Rıza cümlesindeki **"Takip Bilgileri"** terimi 5.3'teki "Ne görür" listesidir. Liste **kapalıdır**: "bunlarla sınırlı olmamak üzere" gibi açık uçlu bir ifade kullanılmaz (Kişisel Verileri Koruma Kurulu, 20.05.2020, 2020/404: sayılan veriler "dahil olmak üzere ancak bunlarla sınırlı olmaksızın" denen metinde kapsam muğlak kaldığı için açık rıza geçerli sayılmadı). Uzmanın okuduğu her yeni kayıt türü önce 5.3'e, bu tanıma ve Uzman Hizmet Sözleşmesi 7.5'e yazılır, rıza sürümü değişir ve onay yeniden alınır; ancak ondan sonra uygulamada uzmana açılır.

Rıza cümlesindeki "açık rıza" sözcükleri altı çizili bir bağlantıdır; dokununca, onay kutusundan önce, aşağıdaki ayrıntı açılır:

> **Takip Bilgileri:** Çocuğunun takibi için uzmanla paylaşılan bilgilerdir. Yalnız aşağıda "Uzman görür" altında yazanları kapsar.
> - **Kim görür:** [Uzman adı] ve kliniğindeki yetkili kişiler (klinik sahibi ve görevlendirdiği ekip).
> - **Uzman görür:** çocuğun profil bilgileri (ad ya da takma ad, simge, yaş grubu; girdiysen doğum günü ve cinsiyet) ve ailedeki ebeveynlerin adı; rutinler, adımlar ve atamalar, adımların durumu ve saati, değişiklik geçmişiyle (geri alma ve "Tekrar dene" dahil); "Yaptım" ve "Yapamam" yanıtları, "Yapamam" nedeni (çocuk seçtiyse); onay ve ret kararların (verdiğin Güneş Taşı sayısı dahil), adıma eklediğin not ve "Motive etmek ne kadar zordu?" yanıtın; davranış kayıtları, uzmanının istediği hedef davranışlar için bildirdiğin olaylar ve "Bugün olmadı" işaretlerin; davranış kaydına senin eklediğin sesli notlar (Moyo kendiliğinden ses kaydetmez; mikrofon yalnız sen kayda bastığında açılır); randevulara verdiğin yanıt ve notun; takip planında uyguladığın günler, zorluk, engel ve notların, uzmanının önerdiği derslerde uyguladığın günler; uzmanının rutin ve adım önerilerine verdiğin kararlar; paylaşımdan önceki rutin ve davranış geçmişi.
> - **Uzman görmez:** mesajlar (içindeki fotoğraf ve sesler dahil), çocuğunun profil fotoğrafı, İnci hareketleri, Güneş Taşı bakiyesi ve harcamaları, ödüller, oyun kaydı, tanışma yanıtların, kendi seçtiğin dersler.
> - **Uzman ne yapabilir:** bu kayıtları değiştiremez; sana öneri, takip planı, randevu ve rapor gönderebilir. Önerileri eklemek senin kararın.
> - **Paylaşımı durdurma:** istediğin an Uzmanım bölümünden durdurabilirsin; erişim hemen biter, uzmanın kendi notları onda kalır.
> - **Uzmanın kimliği:** Moyo uzmanın kimliğini ve mesleki yetkisini doğrulamaz; davet edenin uzmanın olduğundan emin ol. (Davetsiz eklemede son cümle çıkar.)
> - **Moyo ekibi:** uzmanının sana gönderdiği raporların senin kayıtlarından üretilen kısmını (sayılar, tablolar ve grafikler) en yetkili ekip üyemiz; senin ya da uzmanının destek talebini çözmek, hizmetin düzgün çalışması için bildirilen ya da sistemin bulduğu bir hatayı gidermek, güvenlik ya da kötüye kullanım incelemesi ve kanuni yükümlülük için, uzmanının talimatıyla ve gerekçe yazarak açabilir; her açılış silinemez bir kayda geçer. Uzmanının notları, seans kayıtları ve rapora yazdığı not ve yorum ekibimize gösterilmez. Bu bilgi rızanın parçası değildir; ayrıntısı Ebeveyn Aydınlatma Metni 5.9'dadır.

### 1.2 Ekranda gösterilecek metin

Üst bölüm: uzman kartı (unvan, uzman adı, klinik adı) ve çocuk seçimi. Ad ve yaş grubu düzenlenebilir; ailede başka çocuk varsa onlar da işaretlenebilir. Uzman hakkında doğrulama ya da rozet bilgisi gösterilmez.

Açık rıza cümlesi (ekranda açık duran tek rıza metni):

> *[Çocuğun adı, tamlayan ekiyle] takibi için Takip Bilgileri'ni [uzman adı] ve kliniğiyle paylaşmaya **açık rıza** veriyorum.*

Örnek: "Nazlı'nın takibi için Takip Bilgileri'ni Uzm. Psk. Ayşe Yılmaz ve kliniğiyle paylaşmaya açık rıza veriyorum." Birden çok çocukta "Nazlı ve Efe'nin takibi için…"; uzman adı yoksa "[klinik adı] ile". "Takip Bilgileri" ve "açık rıza" sözcüklerinin ikisi de 1.1'deki ayrıntıyı açar.

Bu cümle konuyu (çocuğun takibi için paylaşım), kapsamı (tanımlı ve kapalı Takip Bilgileri) ve alıcıyı (adı yazılı uzman ve kliniği) kendi içinde söyler (KVKK md. 3/1-a); kapsamın tamamı onaydan önce bir dokunuşta açıktır.

Bilgi satırı (rıza cümlesinden ayrı, daha küçük yazıyla; onay kutusuna ve düğmeye bağlı değildir; Oguz isteği 26 Aralık 2026):

> Moyo ekibi destek, hata giderme, güvenlik ve kanuni yükümlülük için uzmanının sana gönderdiği raporları açabilir; her açılış kayda geçer.

Satırdaki amaçlar tam listedir; "gibi", "vb." ya da "gerekli durumlarda" yazılmaz (Aydınlatma Yükümlülüğü Tebliği md. 5/1-g: amaç belirli olmalı, başka amaçlar için de işlenebileceği kanaatini uyandıran ifade kullanılmaz). Bu erişim ailenin rızasına değil uzmanın talimatına dayanır (Uzman Hizmet Sözleşmesi 13.4-ç, Veri İşleme Eki 6.1-f); bu yüzden satır rıza cümlesine katılmaz, bilgi olarak durur (Tebliğ md. 5/1-f; Kurul 2026/347). Ayrıntısı 1.1'deki "Moyo ekibi" maddesidir.

### 1.3 Onay kutusu ve düğmeler

- ☐ **Bu uzmanı tanıyorum ve çocuğun velisiyim (yasal temsilcisiyim).** (`hukuk_notlari.md` E, aynen)
- Düğme: **"Onayla ve paylaş"** — kutu işaretlenmeden açılmaz. Düğmeye basmak, üstteki rıza cümlesinin onayıdır.
- Alt bağlantı: **"Bu davet bana ait değil"**.
- Aynı uzmana sonradan başka bir çocuk eklenirken de bu ekran, o çocuk seçili olarak açılır (rıza cümlesi, ayrıntı, onay kutusu ve düğme aynen); ayrı bir kısa soru kullanılmaz. Bu durumda alt bağlantı **"Vazgeç"**tir; ret cümlesi aynen durur.
- Çocuk daha önce başka bir uzmanla paylaşıldıysa aynı ekranda, **ayrı ve işaretsiz** olarak 2. bölümdeki seçenek çıkar.

### 1.4 Ret ya da vazgeç sonucu

> **Reddetmen uygulamayı kullanmanı engellemez.**

- **"Bu davet bana ait değil":** davet kapanır; uzmana "Aile davetini kabul etmedi" bildirimi gider; uzmanın girdiği çocuk bilgisi ve taslak plan silinir. Hiçbir kayıt paylaşılmaz.
- **Ekrandan çıkmak:** paylaşım olmaz. Davet, ailene bağlıysa 30 gün içinde yeniden açılabilir; süre dolunca uzmanın girdiği bilgiler silinir.
- **"Vazgeç" (başka çocuk eklerken):** o çocuk paylaşılmaz; daha önce paylaştığın çocuklar etkilenmez.

### 1.5 Geri alma

**Uzmanım › [uzman] › ayar › Uzmanı yönet › çocuğu ayır (yalnız o çocuk) ya da uzmanı kaldır (bütün çocuklar).** Uzmanın erişimi hemen biter; o uzmandan bekleyen rutin ve adım önerileri artık gösterilmez, o uzmanla yürüttüğün olay bildirimi ve randevular kapanır. Uzmanın o güne kadar yazdığı kendi notları ve hedefleri kliniğin kayıtlarında kalır. Aynı uzmanla yeniden paylaşmak yeni bir onay ister.

<!-- iç -->
### 1.6 Kayıt ve sürüm

`clinic_links.consent_version`, `consent_by`, `consent_at`. 24 Aralık 2026'dan sonra verilen onaylar `uzman-paylasim-v2` adıyla kaydedilir (Moyo davet ekranı; önceki onaylar v1 adıyla kalır). v2'de ekranda yalnız 1.2'deki tek cümle, veli onay kutusu, "Onayla ve paylaş" düğmesi, ret cümlesi ve "Bu davet bana ait değil" bağlantısı açık durur; "Takip Bilgileri" ve "açık rıza" sözcükleri 1.1'deki ayrıntıyı açar (Oguz kararı 24 Aralık 2026: ayrı "Ayrıntılı liste" satırı yok, kısa bilgi kutusu ve uyarı ayrıntıya taşındı). v2 henüz canlıda olmadığı için bu son biçim de v2 adıyla kaydedilir. 26 Aralık 2026: 1.2'ye Moyo ekibi bilgi satırı ve 1.1'e "Moyo ekibi" maddesi eklendi; ekrandaki metin değiştiği için bundan sonraki onaylar `uzman-paylasim-v3` adıyla kaydedilir. v1 ve v2 onayları geçerli kalır, yeniden onay istenmez: rızanın konusu, kapsamı (Takip Bilgileri) ve alıcısı değişmedi, eklenen satır bilgidir. Uygulamadaki karşılığı parent-app `src/data/clinicTexts.ts` (`shareConsent`, `shareDetails`); 1.1, Ebeveyn Aydınlatma Metni 5.3 ve Uzman Hizmet Sözleşmesi 7.5 aynı listeyi söyler.

<!-- /iç -->
---

## 2. Önceki uzman kayıtlarının yeni uzmana açılması
| Anahtar | uzman-gecis-v1 | Sürüm | v1 | Durum | Yürürlükte |
| Nerede | Moyo Ebeveyn › davet onayı / çocuk seçme ekranı (ailede var olan bir çocuk seçildiğinde; çocuk daha önce bir uzmanla paylaşılmadıysa açılacak kayıt yoktur ve bilgi düğmesinde bu yazar) ve Uzmanım › [yeni uzman] › "Önceki uzmanın kayıtları" anahtarı | Dayanak | KVKK md. 6/3-a, md. 3/1-a, md. 4, md. 10; uzmanın sözleşmeyle önceden verdiği izin (`hukuk_notlari.md` A2–A3) |

### 2.1 Bu iznin aydınlatması (özet)

Aşağıdaki özet Ebeveyn Aydınlatma Metni 5.3'tedir; uygulamada kutunun bilgi düğmesinde de görünebilir.

> **Önceki uzmanın kayıtları hakkında kısa bilgi**
> - **Neden:** takibin yeni uzmanla kesintisiz sürmesi.
> - **Kime:** seçtiğin yeni uzmana ve onun kliniğinde bu paylaşımı görmeye yetkili kişilere.
> - **Ne açılır:** önceki uzman(lar)ın notları, hedefleri, haftalık değerlendirmeleri, rutin ve adım önerileri ve senin kararların, aile programı ve senin uygulama kayıtların; her biri tarihiyle. Önceki uzmanın notlarını sen görmezsin; bunlar onun o tarihteki mesleki gözlemleridir ve tanı değildir.
> - **Nasıl:** yalnız okunur, uygulamanın içinden. Yeni uzman bu kayıtları değiştiremez ve silemez.
> - **Ne gizlenir:** önceki uzmanın adı, unvanı, kliniği ve iletişim bilgileri. Yeni uzman yalnız "Önceki uzman 1" ve dönemi (ay) görür. Metinlerde geçen uzman ve klinik adları otomatik gizlenir.
> - **Ne kadar:** sen izni geri alana kadar.
> - **Haklar:** `destek@moyoapp.com.tr`. [Aydınlatma Metni'nin tamamı]

### 2.2 Ekranda gösterilecek tam metin (`hukuk_notlari.md` B; yalnız ürün adı ve iş nesnesi adı güncellendi)

> Çocuğum **[çocuğun adı]** için daha önce çalıştığım uzman(lar)ın Moyo Uzman'a girdiği notların, hedeflerin, haftalık değerlendirmelerin, rutin ve adım önerilerinin, aile programının ve benim uygulama kayıtlarımın, takibin kesintisiz sürmesi amacıyla yeni uzmanım **[yeni uzmanın adı]** ile yalnız okunur olarak paylaşılmasına açık rıza veriyorum. Önceki uzmanın adı ve bilgileri yeni uzmana gösterilmez. Bu izni Uzmanım bölümünden istediğim an geri alabilirim; geri aldığımda erişim hemen sona erer.

### 2.3 Onay kutusu

- ☐ **Önceki uzmanın kayıtlarını da paylaş (adı gizlenir)** — **işaretsiz gelir.** Ayrı bir seçimdir; 1. bölümdeki paylaşım onayından bağımsızdır.

### 2.4 Ret ya da vazgeç sonucu

> **Reddetmen uygulamayı kullanmanı engellemez.**

Kutu boş bırakılırsa yeni uzmanla paylaşım yine olur (1. bölüm), ama önceki uzmanın notları, hedefleri, değerlendirmeleri, önerileri ve aile programı yeni uzmana açılmaz. Rutinler, adımlar, "Yaptım" kayıtları ve davranış kayıtları 1. bölümdeki paylaşımla zaten görünür.

### 2.5 Geri alma

**Uzmanım › [yeni uzman] › "Önceki uzmanın kayıtları"** anahtarını kapat. İzin kaydı silinir, yeni uzmanın bu kayıtlara erişimi hemen biter. Anahtarı yeniden açmak yeni bir onaydır ve sürümüyle kaydedilir.

<!-- iç -->
### 2.6 Kayıt

`clinic_link_history.consent_version = 'uzman-gecis-v1'`, `granted_by`, `granted_at`. B metninde yalnız ürün adı ve iş nesnesi adı değiştiği için sürüm değişmez; 2.1'deki kısa aydınlatma rıza metninin parçası değildir.

<!-- /iç -->
---

## 3. Tanışmadaki sorular
| Anahtar | tanisma-yanitlari-v1 | Sürüm | v1 | Durum | Yürürlükte |
| Nerede | Moyo Ebeveyn › ilk kurulum › tanışma, bu dokuz sorudan hemen önce (bir kez) | Dayanak | KVKK md. 3/1-a, md. 5/1, md. 6/3-a, md. 10 |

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
> - **Kim görür:** Moyo ekibinde yalnız yetkili tek kişi, gerekçe yazarak ve yalnız öneri sistemini hazırlamak için; her erişim kayda geçer. Bu yanıtlar başka bir amaçla (ör. genel istatistik ya da pazarlama) kullanılmaz. Uzmanın görmesi için ayrıca onayın istenir.
> - **Ne kadar:** onayını geri alana ya da hesabını silene kadar. **Aile › Hesap**'tan istediğin an geri alırsın; geri alınca bu yanıtlar silinir.

### 3.3 Ret, geri alma ve kayıt

- **"Atla":** dokuz soru sorulmaz, yanıt saklanmaz; kurulum öteki sorularla sürer.
- **Geri alma:** Aile › Hesap. Rızaya bağlı yanıtlar silinir; daha sonra yeniden onay verilirse sorular yeniden sorulabilir.
- **Kayıt:** onaylayan ebeveyn, çocuk, zaman ve sürüm (`tanisma-yanitlari-v1`) saklanır; geri alma zamanı da yazılır. <!-- iç -->(`intake_consents`, ortak PR 473)<!-- /iç --> Geri almada o ebeveynin o çocuk için verdiği dokuz yanıt silinir.

---


## 4. Bu bölüm kaldırıldı

Çocuğun rutin gidişine destek önerileri için bakılması açık rızaya dayanmaz; meşru menfaate dayanır ve Moyo Ebeveyn'de **Aile › Hesap**'tan kapatılabilir (Ebeveyn Aydınlatma Metni 15-b). Başka bir dayanağı olan işleme için açık rıza istenmez.

---

## 5. Davranışlarla ilgili yazılardan istatistik
| Anahtar | davranis-konu-v1 | Sürüm | v1 | Durum | Yürürlükte |
| Nerede | Moyo Ebeveyn › ilk kurulum › tanışma izin ekranı (3. bölüm), ayrı ve işaretsiz kutu: her ebeveyne bir kez, yalnız ilk çocuğun ekranında. Tanışmayı daha önce geçmiş ebeveyn ve aileye sonradan katılan ebeveyn için **Aile › Hesap › İstatistik izni**; geri alma da orada | Dayanak | KVKK md. 3/1-a, md. 5/1, md. 6/3-a, md. 10 |

### 5.1 Kapsam

Ebeveynin davranışlarla ilgili iki yere yazdıkları: davranış kaydında **"Öncesinde ne oldu?"** ve **"Ne yaşandı?"** alanları ile uzmanın istediği olay bildiriminde "Diğer olay" seçilince doldurulan **"Ne oldu?"** alanı. "Sonrasında ne oldu?", olay bildirimindeki "Bu olaydan sonra ne oldu?" ve "Ne denedin?", sesli notlar ve uzmanın tanımladığı hedef davranış adları okunmaz. Bu yazılar Moyo'nun kendi veritabanında otomatik olarak sabit bir konu listesindeki bir konuya (ör. uyku, ödev, ekran, yemek) çevrilir ve yalnız kimliksiz toplamlarda sayılır. Yazı hiçbir kişiye gösterilmez, kopyalanmaz, kimliksiz kopyası da tutulmaz; yapay zekâ servisine ya da başka bir şirkete gönderilmez. Konular yalnız tek bir aile ya da çocuğun tanınamayacağı büyüklükte gruplar hâlinde sayılır; kişiye bağlı konu sonucu saklanmaz. Yazılar çocuğun sağlığıyla ilgili bilgi içerebileceği için bu işlem yalnız açık rızayla yapılır. Kaydı hangi ebeveynin yazdığı tutulmadığı için bir çocuğun kayıtları yalnız ailedeki her ebeveyn izin verdiyse okunur; biri izin vermezse ya da geri alırsa o çocuğun yazıları okunmaz. Davranış kayıtlarının sayısı, saati ve şiddeti bu izinden bağımsız olarak kimliksiz toplamlara girer (Ebeveyn Aydınlatma Metni 7-b); yazılar girmez. Olay bildirimi yalnız uzmana bağlı ailelerde vardır; bu izin, olayların uzmanla paylaşılmasını değiştirmez. Uzmanın Moyo Mercek'te yazdığı notlar, seans kayıtları ve rapora yazdığı not ve yorum bu istatistiğe hiç girmez (Oguz kararı 26 Aralık 2026).

### 5.2 Ekranda gösterilecek metin

Tanışma izin ekranında (3.2), dokuz soru için rıza cümlesinin altında ve düğmelerin üstünde, ayrı ve **işaretsiz** bir kutu; başlık yok:

> ☐ *Davranışlarla ilgili yazdıklarımın istatistik için kimliksiz sayılmasına **açık rıza** veriyorum.*

Kutu iki düğmeden bağımsızdır: "Atla" ya da "Onayla"ya basılınca kutunun durumu ayrıca kaydedilir; işaretlenmediyse bu izin verilmemiş sayılır. Kutu düğmelerin şartı değildir (ortak kural 2'deki "düğme kutu işaretlenmeden açılmaz" kuralı bu kutuya uygulanmaz; kutu kendi başına bir rıza beyanıdır). Ekrandaki "Reddetmen uygulamayı kullanmanı engellemez." satırı bu kutu için de geçerlidir.

Cümle "davranış kayıtlarım" değil "davranışlarla ilgili yazdıklarım" der: kayıtların sayısı, saati ve şiddeti izinden bağımsız olarak kimliksiz toplamlara girdiği için (7-b) rızanın konusu yalnız yazılardır; hangi alanların okunduğu bağlantıdaki kapalı listededir (KVKK md. 3/1-a: belirli konuya ilişkin; Kurul 2020/404: açık uçlu liste kullanılmaz). Kullanıcıya görünen metinlerde "günlük" sözcüğü kullanılmaz (Oguz, 26 Aralık 2026); uygulamadaki adlar kullanılır.

**Aile › Hesap** satırı: başlık **"İstatistik izni"**, altında aynı cümle (kutu yerine aç/kapa düğmesi, varsayılan kapalı) ve aynı bağlantı.

"açık rıza" bağlantısı dokununca şunu açar:

> - **Neye bakılır:** davranış kaydında "Öncesinde ne oldu?" ve "Ne yaşandı?" altına, uzmanının istediği olay bildiriminde "Diğer olay" seçince "Ne oldu?" altına yazdıkların; yalnız konusunu bulmak için, otomatik olarak. "Sonrasında ne oldu?", olaydan sonrası, denediğin yöntem ve sesli notlar okunmaz. Tanışma yanıtların, mesajlar, adım notların ve uzmanının yazdıkları girmez. Ailede iki ebeveyn varsa ikinizin de izni gerekir.
> - **Ne yapılmaz:** yazılar hiçbir kişiye gösterilmez, kopyalanmaz, kimliksiz kopyası da tutulmaz; yapay zekâ servisine ya da başka bir şirkete gönderilmez, yapay zekâ eğitiminde kullanılmaz; puan, tanı ya da reklam için kullanılmaz; kişiye bağlı sonuç saklanmaz.
> - **Kim görür, ne için:** ekibimiz yalnız konuların sayısını, tek bir aileyi belli etmeyen gruplar hâlinde görür. Bu sayılarla hangi konuların sık yaşandığını görüp Moyo'nun içerik ve önerilerini geliştiririz.
> - **Ne kadar:** sen geri alana ya da hesabını silene kadar. İşaretlemesen de uygulama aynı çalışır. **Aile › Hesap › İstatistik izni**'nden istediğin an verir ya da geri alırsın; geri alınca okunma durur ve kayıtların son 12 haftanın toplamlarından çıkarılır. Daha eski toplamlar kimseye bağlı olmadığı için değişmez.

### 5.3 Kayıt

`davranis-konu-v1`: onaylayan ebeveyn, onay ya da geri alma, zaman, metin sürümü ve platform saklanır; hesap silinince silinir. Panel yalnız ailedeki bütün ebeveynlerin onayı yürürlükte olan çocukların kayıtlarını konuya çevirir; bu izin, destek önerilerinden (15-b), tanışma yanıtlarından (3. bölüm) ve öteki izinlerden ayrı tutulur. Metin değişirse sürüm artar ve onay yeniden istenir. Bu metinle henüz kimse onay vermediği için (izin defteri ve ekran yok) 26 Aralık 2026 değişikliği v1 adıyla kalır.
<!-- iç -->Okuma SQL'i bugün yalnız "Ne yaşandı?" alanını okuyor (`migrations/20261225180000_topic_versions.sql`, `abc_events.behavior`); izin defteri SQL'i yazılırken "Öncesinde ne oldu?" (`abc_events.antecedent`) ve "Diğer olay"ın "Ne oldu?" alanı (`behavior_incidents`, parent-app `IncidentScreen` `name`) eklenir. O SQL kurulana kadar bölüm kapalıdır (`topics_behavior_legal`), kimse okunmaz.<!-- /iç -->

## Avukata notlar

1. **`uzman-paylasim-v1` sürümü (kullanıcı kararı 20 Kasım 2026, C.12: v1 ile devam; metin bu kapsamı karşılayacak biçimde yazıldı, 1.6):** bugün bu adla alınan onaylar yalnız uyarı (E) + "Bu uzmanı tanıyorum ve çocuğun velisiyim" beyanını içeriyor; neyin, kimle paylaşıldığını söyleyen bir rıza cümlesi ve kısa aydınlatma ekranda yok. Bu onaylar açık rıza için yeterli mi, yoksa canlıdan önce `uzman-paylasim-v2` ile **yeniden onay** mı alınmalı? Ayrıca veli beyanı ile rızanın tek kutu + tek düğmede birleşmesi uygun mu, yoksa ayrı bir "açık rıza veriyorum" kutusu mu gerekir?
2. **(Kapandı, v2.) Önceden işaretli seçenek:** "Önceki uzmanın kayıtlarını da paylaş" seçeneği 27 Ekim 2026'dan beri varsayılan kapalı (parent-app c33ebad; `README.md` sorun 1). Eski not: `akislar.md` 11 #2'ye göre seçenek varsayılan açıktı; açık rızanın "özgür irade ve açık beyan" şartıyla çelişiyordu.
3. **Klinik premium teşviki (v2 notu):** v1'de çocuğu ücretli bir klinikle paylaşan aile tam özellikleri ücretsiz alıyordu (`family_premium`). Moyo Ebeveyn 7 Aralık 2026'dan beri herkes için ücretsiz (`hukuk_notlari.md` U); paylaşıma bağlı bir avantaj kalmadıysa soru kapanır. Sunucuda `family_premium` kuralının hâlâ bir ayrıcalık verip vermediği teyit edilmeli; veriyorsa eski soru geçerli: rızanın özgürlüğünü zedeler mi?
4. **Paylaşım kapsamındaki yeni kalemler:** davranış olayları, ebeveyn eğitimi yanıtları (modül tamamlama, test ve açık uçlu yanıtlar, uygulama kayıtları, yapılacaklar), uzmanın önerdiği derslerdeki uygulama günleri ve randevu yanıtları uzmanla paylaşım içinde oluşur ve uzmana görünür (`akislar.md` 20, 22–24). Bu taslakta 1.1'deki listeye yazıldı. Bunlar `uzman-paylasim-v1` ile verilmiş onayların kapsamında mı, yoksa ekrandaki metinle birlikte yeni sürüm ve yeniden onay mı gerekir (`hukuk_notlari.md` 26a)? ParentApp'teki "Paylaşılır" listesi (ⓘ) bu listeyle eşitlenmeli. 20 Kasım 2026: 1.1 listesi ve rıza cümlesi Ebeveyn Aydınlatma Metni 5.3 ile madde madde karşılaştırıldı ve eşitlendi (eklenenler: atamalar, eğitim yanıtlarının ayrıntısı, randevu notu, önceki kayıt geçmişi; rıza cümlesindeki "paylaşılmaz" listesine "kendi seçtiğim dersler").
5. **Tanışma sorularının sınırı:** tanı ve ilaç soruları 14 Kasım 2026'da kalktı. Kalan "Çocuk bir psikolog, psikiyatrist ya da terapistle çalışıyor mu?" ve davranış sıklığı soruları (öfke nöbeti, endişe, dikkat isteyen işlerden kaçınma; 14 Kasım'da eklenen iki günlük davranış maddesi) rızasız alınıyor ve uzmana gitmiyor. Özel nitelikli veri sayılırlarsa ayrı açık rıza gerekir mi? **Çözüldü 24 Aralık 2026:** dokuz soru artık açık rızaya bağlı (`tanisma-yanitlari-v1`, Açık Rıza Metinleri 3. bölüm). İzinden önce deneme hesaplarında verilmiş yanıtlar silinmedi (Oguz kararı 25 Aralık 2026, 00.04: gerçek müşteri yok); izin ekranı açılınca bunlar çocuk profiline ve önerilere girmez. Davranış kayıtları için de ayrı rıza gerekip gerekmediği (`10-aydinlatma-ebeveyn.md` not 1).
6. **Yurt dışında saklama:** özel nitelikli veri içerebilecek kayıtlar yurt dışındaki sunucuda tutulacak; bu taslakta yurt dışı aktarım rızası işleme rızasıyla birleştirilmedi, yalnız bilgi olarak yazıldı. 2024 sonrası md. 9'da standart sözleşme yeterli mi, yoksa özel nitelikli veri için ayrı açık rıza mı gerekir (`hukuk_notlari.md` I2)?
7. **`uzman-gecis-v1` (B) metni:** (a) "Önceki uzmanın adı ve bilgileri yeni uzmana gösterilmez" kesin bir ifade; metindeki adların gizlenmesi "en iyi çaba" (yazım hatalı ya da kısaltılmış ad yakalanmayabilir) — ifade yumuşatılmalı mı (sürüm v2 olur)? (b) Ebeveyn, hiç görmediği notların aktarımına rıza veriyor; rıza "bilgilendirmeye dayalı" sayılır mı? (c) Önceki uzmana aktarım anında bildirim gerekir mi (`hukuk_notlari.md` 5. bölüm soru 2)?
8. **Geri almanın sonucu:** paylaşım durdurulunca uzmanın kendi notları klinikte kalıyor. Rıza geri alınınca bu notların silinmesi ya da anonimleştirilmesi gerekir mi (KVKK md. 7), yoksa uzmanın mesleki kayıt saklama yükümlülüğü mü önce gelir? Veri sorumlusunun kim olduğuna bağlı (kullanıcı kararı 20 Kasım 2026: uzman kayıtlarında uzman veri sorumlusu, Moyo veri işleyen; silme talebi bu kayıtlar için uzmana yönelir).
9. **Kimin rızası:** rızalar onaylayan tek ebeveynle kaydediliyor; diğer velinin bilgisi F5 beyanına dayanıyor. Ayrıca 13 yaş ve üstü çocuğun (yaş grubu C) kendi görüşü alınmalı mı?
10. **Madde numarası:** 7499 sayılı Kanun (1 Haziran 2024) sonrası özel nitelikli veride açık rıza md. 6/3-a; önceki taslaktaki "md. 6/2" atıfları buna çevrildi. Avukat teyidi.
11. **Açık rıza sözleşmeye gömülmez (kullanıcı, C.11):** Moyo Ebeveyn Kullanım Koşulları 6.3 bu ekranın varlığını ve kapsamını bildirir, rızanın kendisi bağlanma anında bu ekranda ayrıca alınır (ortak kural 4). Uzman Hizmet Sözleşmesi 7.4: uzman ailenin açık rızası olmadan hiçbir kaydı göremez.
12. **Terim değişikliği ve rıza sürümü (v2):** 1.1'de ve 1.2'deki rıza cümlesinde "coin" yerine "İnci" yazıldı (`hukuk_notlari.md` 33). Ortak kural 5'e göre ekrandaki metin değişirse sürüm adı değişir; 27a'daki emsalle (yalnız ürün ve iş nesnesi adı) sürüm `uzman-paylasim-v1` kaldı. Rıza cümlesi henüz ekranda olmadığı için (1.6) yeniden onay gerekmediği düşünüldü; avukat teyidi. (12 Aralık 2026: sürüm aynı kalır, değişiklik yalnız ad düzeltmesi, rızanın konusu aynı; bu karar değişiklik günlüğünde (hukuk/surumler/degisiklikler-2026-12-12/30-acik-riza-metinleri.md) kayıtlı (karar 32, öneri uygulandı, Oguz onayına bağlı); kaynak hukuk/surumler/arastirma-2026-12-12.md.)
13. **Aydınlatma ile rızanın aynı ekranda olması (v2; KVKK İlke Kararı 2026/347):** kısa bilgi kutusu ve rıza beyanı aynı ekranda, ayrı başlıkla duruyor; aydınlatma için onay istenmiyor, onay yalnız rıza beyanına veriliyor (ortak kural 1 ve 7). İlke kararının "ayrı metin, ayrı beyan" şartı için aynı ekranda ayrı başlık yeterli mi, yoksa kısa bilgi ayrı bir adımda mı gösterilmeli? Ekrandaki başlıkların ParentApp'te gerçekten ayrı olduğu teyit edilmeli. (12 Aralık 2026: çözüldü; aynı ekranda ayrı başlıklı bilgilendirme ve ayrı rıza beyanı yeterli, ortak kural 1 bunu zaten söylüyor; ParentApp ekranındaki başlıkların gerçekten ayrı olduğu teyidi Moyo penceresinde kalır; kaynak hukuk/surumler/arastirma-2026-12-12.md.)
14. **Kapalı özelliğe rıza (v2):** ebeveyn eğitimi ve kısa ebeveyn dersleri lansmanda kapalı (bayrak `parent_training`), ama 1.1'deki liste ve 1.5 bunları sayıyor (`hukuk_notlari.md` S.7: rıza v1 değişmeden kaldı). Bugün olmayan bir işlemi de kapsayan rıza "belirli konu" şartına uyar mı, yoksa liste daraltılıp özellik açılırken yeni sürümle mi sorulmalı? Moyo Ebeveyn Aydınlatma Metni 5.3'teki liste şimdilik bundan dar (o metnin not 19). (12 Aralık 2026: çözüldü, koruyucu seçenek; ebeveyn eğitimi ve uzmanın önerdiği dersler 1.1'deki listeden ve 1.1 ile 1.5'teki "kapanır" cümlelerinden çıkarıldı; rıza cümlesi "yukarıda yazan kayıtlar"a atıf yaptığı için değişmedi. Özellik açılırken yeni sürüm ve yeni rıza istenir. Takip planı da bayrakla kapalı (`care_plan`); bayrağın canlıdaki durumu teyit edilince aynı kural ona da uygulanmalı; kaynak hukuk/surumler/arastirma-2026-12-12.md.)
