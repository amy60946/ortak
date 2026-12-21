# Avukata kalan sorular: kanıtlı araştırma, 22 Aralık 2026

İç belge, yayımlanmaz. Avukat görüşü değildir. Oguz'un isteği (21 Aralık 2026): "hukukçuya sormaya gerek kalmayacak şekilde açık soruları araştırarak kanıtlı sonuçlara ulaş, benchmark yap, konuları kapat ya da en aza indir". Birincil kaynaklar Yargı PRO üzerinden mevzuat.gov.tr metinlerinden okundu; sağlayıcı koşulları sağlayıcıların kendi sayfalarından. Önceki tur: `arastirma-2026-12-12.md`, `dogrulama-2026-12-14.md`, `avukata-sorular-2026-12-14.md`.

## Sonuç tablosu

| # | Soru | Sonuç | Avukat gerekir mi |
|---|---|---|---|
| 1 | Standart sözleşme imzalanmayan sağlayıcılar (md. 9) | Hukuk net, soru kapandı. Sağlayıcının DPA'sı (AB SCC) md. 9'u karşılamaz. Supabase için Türkiye standart sözleşmesi yolu var. Apple (APNs) ve Google FCM için yol yok: belgelenmiş kalan risk | Hayır. Avukat Apple'ı imzaya zorlayamaz; karar ürün ve risk kararı |
| 2 | Hatırlatma sıklığı artışı yeniden onay ister mi (32 d) | Kapandı. Açık rıza gerekmez; amaç genişlediği için aydınlatma işlemeden önce yenilenir | Hayır |
| 3 | "Hatırlatma etkisiz" notu davranış çıkarımı mı (32 e) | Kapandı, koşullu. KVKK md. 11/1-g'nin "aleyhe sonuç" şartı oluşmuyor; aydınlatmaya yazılması yeterli | Hayır |
| 4a | 7578 s. Kanun: Moyo Oyun "oyun platformu" mu | Kapandı. Yükümlülükler mağazalara; biz oyun geliştiriciyiz | Hayır |
| 4b | Moyo "sosyal ağ sağlayıcı" mı (15 yaş kuralı) | En aza indirildi. Tanım geniş ama amaç ve tasarım dışarıda bırakıyor; korunacak ürün çizgisi yazıldı | İsteğe bağlı tek soru |
| 4c | Yer sağlayıcı trafik bilgisi (5651 md. 5/3) | **Yeni bulunan açık.** Aile mesajlarını barındırdığımız için yer sağlayıcı sayılma ihtimali yüksek; kanun 1–2 yıl trafik kaydı istiyor, bizde IP 1 gün | Hayır; ürün kararı (öneri: asgari kayıt 1 yıl) |
| 5 | Android QR okuyucusu (Google Play hizmetleri / ML Kit) | Kapandı, ürün kararıyla. Ağa çıkmayan okuyucuya geçilirse metindeki "üçüncü taraf yok" sözü korunur | Hayır |

## 1. Yurt dışına aktarım (md. 9)

**Kanıt (birincil):** Kişisel Verilerin Yurt Dışına Aktarılmasına İlişkin Usul ve Esaslar Hakkında Yönetmelik (RG 10.07.2024):
- m. 10: uygun güvenceler. Bunlar bağlayıcı şirket kuralları, Kurul'un ilan ettiği standart sözleşme ve Kurul izniyle yazılı taahhütname.
- m. 14: standart sözleşme metni "üzerinde herhangi bir değişiklik yapılmaksızın" kullanılır ve "aktarımın taraflarınca" imzalanır. İmzaların tamamlanmasından itibaren beş iş günü içinde Kurum'a bildirilir.
- m. 16/1: güvence sağlanamazsa yalnız "arızi" aktarım yapılabilir. Arızi aktarım, "süreklilik arz etmeyen ve olağan faaliyet akışı içinde bulunmayan" aktarımdır. Açık rıza da bu istisnalardan biridir. Sürekli bildirim gönderimi arızi değildir.

**Sonuç:** 14 Aralık kararıyla aktarımı yalnız sağlayıcıların DPA'larına dayandırmak md. 9'u karşılamaz. Bu bir yorum sorusu değil, metnin açık hükmüdür. Avukata sorulacak bir belirsizlik kalmadı; kalan iş sağlayıcı bazında uygulamadır.

| Sağlayıcı | Türkiye standart sözleşmesi | Kanıt | Yapılacak |
|---|---|---|---|
| Supabase | Sunuyor (veri sorumlusundan veri işleyene; `48`) | `48` 2. bölüm | İmzala, 5 iş günü içinde Kurum'a bildir (KEP ya da bildirim modülü). Uzman kayıtlarında rolümüz veri işleyen olduğundan bu kayıtlar için kalan küçük boşluk not edilir |
| Google (FCM) | Yok. Google Cloud Veri İşleme Eki'nin Ek 3 "Turkey" bölümü (fatura adresi Türkiye olana isteğe bağlı Türkiye standart sözleşmesi) Google Cloud hizmetleri içindir; FCM Firebase Veri İşleme Koşullarına bağlı ve bu koşullarda Türkiye yok (`saglayici-sozlesme-2026-12-14.md` 25) | https://firebase.google.com/terms/data-processing-terms | Apple ile aynı: kalan risk. Android yayına girmeden Google'a talep gönderilir; ret dosyalanır |
| Apple (APNs) | Yok. Geliştirici sözleşmesi Ek 1: bildirimleri Apple değil geliştirici gönderir; bildirim ve onay yükümlülükleri geliştiricidedir. Apple'ın Türkiye standart sözleşmesi bulunamadı | Apple Developer Program License Agreement, 3.3.7(C) ve Attachment 1 (5.3, 5.6, 4) | Yol yok. **Kabul edilen kalan risk** olarak kaydedilir. Azaltma: bildirimde sağlık ya da davranış bilgisi yok, çocuğa giden bildirimde ad yok (yapıldı); ebeveyne giden bildirimde çocuğun adı geçebilir (`01` 5. bölümde yazılı; `48` açık kalem, ad çıkarılırsa risk daha da düşer); aydınlatmada Apple açıkça yazılı (yapıldı) |
| RevenueCat, Resend, Cloudflare | Belirsiz | `48` | Talep et. İmzalamazlarsa `48` 3. bölümdeki yedek plan |

**Benchmark:** Türkiye'de iOS bildirimi gönderen her uygulama (bankalar, e-ticaret, kamu uygulamaları) APNs bakımından aynı durumda. Yargı PRO KVKK karar aramasında APNs ya da FCM nedeniyle verilmiş bir Kurul kararı bulunamadı. Hukuk firmalarının rehberleri de standart sözleşmenin AB SCC'nin yerine geçmediğini ve sağlayıcı imzalamazsa yalnız arızi istisnaların kaldığını yazıyor:
- https://virconlegal.com/founder-academy/kvkk-standard-contracts-eu-scc/
- https://istanbullawyerfirm.com/blog/kvkk-cross-border-data-transfers-standard-contracts-notification-guide-2025
- Kurul duyurusu: https://www.kvkk.gov.tr/Icerik/8170/Yurt-Disina-Kisisel-Veri-Aktariminda-Kullanilacak-Standart-Sozlesmelerde-Dikkat-Edilmesi-Gereken-Hususlara-Iliskin-Kamuoyu-Duyurusu

**Oguz kararı gerekir:** 14 Aralık'ta verilen "standart sözleşme talebi şimdilik gönderilmiyor" kararı yeniden değerlendirilmeli. **22 Aralık 2026 kararı (Koordinatör, Oguz'un 21 Aralık yetkisiyle):** Supabase için imza ve bildirim (Oguz imzalar), APNs ve FCM kalan risk olarak kaydedilir, RevenueCat / Resend / Cloudflare'e talep.

## 2. Hatırlatma sıklığı ve yeniden onay (32 d)

**Kanıt:** Aydınlatma Yükümlülüğü Tebliği (RG 10.03.2018):
- m. 5/1-b: işleme amacı değiştiğinde, işlemeden önce bu amaç için aydınlatma ayrıca yapılır.
- m. 5/1-f: aydınlatma ve açık rıza ayrı işlemlerdir; açık rıza yalnız işleme açık rızaya dayanıyorsa alınır.
- m. 5/1-j: eksik, yanıltıcı ya da yanlış bilgi verilemez.
- m. 5/1-e: aydınlatmanın ispatı veri sorumlusundadır.

**Sonuç:** Bildirimin hukuki sebebi md. 5/2-c (sözleşmenin ifası); açık rıza gerekmez. Yeni alt amaç (adım hatırlatması) için aydınlatma yenilenir. Bunu toplu güncelleme ve "yeniden onay" ekranı yapar; ekran aydınlatmanın ispatını da sağlar. **Dikkat:** özellik 19 Aralık'tan beri çalışıyor ve canlı metin "günde en çok bir" diyor. Bu m. 5/1-j bakımından yanlış bilgidir; toplu güncelleme ertelenmemeli.

## 3. "Hatırlatma etkisiz görünüyor" notu (32 e)

**Kanıt:** KVKK md. 11/1-g: ilgili kişi, verilerin "münhasıran otomatik sistemler vasıtasıyla analiz edilmesi suretiyle kişinin kendisi aleyhine bir sonucun ortaya çıkmasına" itiraz edebilir.

**Sonuç:** Seyreltme çocuğa daha az bildirim gönderir; aleyhe sonuç değildir. Not yalnız veliye gider, kararı veli verir; tanı ya da puan değildir. Benchmark AB GDPR md. 22'de de eşik "hukuki ya da benzer ölçüde önemli etki"dir; burada oluşmuyor. Bildirime tepki vermeyen kullanıcıya hatırlatmayı seyrelten ya da durduran ürünler yaygın (ör. Duolingo'nun uzun süre açılmayan hesaplara hatırlatmayı kesmesi). **Koşullar:** (a) ebeveyn aydınlatması amaç 14'e yazılır (toplu listede); (b) not yargı içermez ("çocuğunuz uymuyor" gibi değil); (c) not uzman raporuna ya da başka kişiye gitmez. Gidecekse yeniden değerlendirilir.

## 4. 5651 sayılı Kanun (7578 sayılı Kanunla değişik)

**4a. Oyun platformu.** md. 2'ye göre oyun platformu, dijital oyunların "sergilenmesi, satışı, dağıtımı, indirilmesi veya oynanmasına yönelik" altyapı sunandır. Ek md. 5'teki yükümlülükler (derecelendirilmemiş oyun sunmama, Türkiye temsilcisi, ebeveyn kontrol araçları, ceza) platforma yöneliktir. Moyo Oyun tek bir oyundur, biz "oyun geliştirici"yiz; ek md. 5'te geliştiriciye doğrudan yükümlülük yok. Yapılacak: mağaza yaş derecelendirmesinin doğru olması (mevcut). Derecelendirme yönetmeliği Resmî Gazete'de bulunamadı; çıkınca bakılır.

**4b. Sosyal ağ sağlayıcı ve 15 yaş.** Ek md. 4/7: "Sosyal ağ sağlayıcı, onbeş yaşını doldurmamış çocuklara hizmet sunamaz". Sosyal Ağ Sağlayıcı Tarafından Çocuklara Özgü Ayrıştırılmış Hizmet Sunulmasına ve Yaş Doğrulamaya İlişkin Yönetmelik (RG 10.10.2026) m. 2 eşik koymadan "Türkiye'den erişilebilen" bütün sosyal ağ sağlayıcıları kapsar. Tanım (Kanun md. 2/s, Yönetmelik m. 4/e): "**Sosyal etkileşim amacıyla** kullanıcıların internet ortamında metin, görüntü, ses, konum gibi içerikleri oluşturmalarına, görüntülemelerine veya paylaşmalarına imkân sağlayan" kişi. Tanım geniş olduğundan risk sıfır değildir. Bizi dışarıda bırakan olgular:
- Hizmetin amacı aile içi rutin ve ödül düzeni; mesaj yardımcı bir işlevdir.
- Çocuk profilini veli açar; çocuk kendi hesabını açmaz.
- İletişim yalnız velinin aileye eklediği kişilerle olur; yabancı, arkadaş bulma, profil keşfi, herkese açık içerik, takip ya da beğeni yoktur.
- Ebeveyn kontrolü zaten tasarımın merkezindedir.

**Korunacak ürün çizgisi (sözleşmeye yazılmalı):** Moyo Oyun'a aile dışı iletişim, herkese açık paylaşım, arkadaş ekleme ya da keşif eklenmez. Eklenirse bu değerlendirme baştan yapılır. Avukata isteğe bağlı tek soru: "bu tasarımda sosyal ağ sağlayıcı sayılır mıyız?"

**4c. Yer sağlayıcı trafik bilgisi (yeni bulunan açık).** Kanun md. 2/m: yer sağlayıcı "hizmet ve içerikleri barındıran sistemleri sağlayan veya işleten" kişidir. Aile mesajlarını ve ses kayıtlarını barındırdığımız için bu tanıma girme ihtimalimiz yüksektir. md. 5/3 (2014): yer sağlayıcı trafik bilgilerini "bir yıldan az ve iki yıldan fazla olmamak üzere" saklar. 2007 tarihli Usul ve Esaslar Yönetmeliği m. 7/1-c altı ay diyor ama kanundan eskidir; güvenli olan 1 yıldır. Trafik bilgisi (Yönetmelik m. 3/ş): kaynak IP, bağlantı tarihi ve saati, işlem ve sonuç bilgisi. Bugün IP yalnız kod deneme kayıtlarında ve en çok 1 gün tutuluyor (`42` 6. not bunu açık bırakmıştı). **Öneri:** oturum açma ile içerik oluşturma ve yükleme işlemleri (mesaj, ses, fotoğraf) için IP, zaman, işlem türü ve sonuç kaydı 1 yıl tutulsun. Kayıt içerik tutmaz, erişimi kısıtlı olur ve yalnız yetkili makam talebinde açılır. Hukuki sebep md. 5/2-ç (kanuni yükümlülük); gizlilik, aydınlatma ve saklama politikasına satır eklenir. Benchmark: Türk platformları 5651 trafik kaydını aydınlatmada md. 5/2-ç ile açıklıyor (ör. https://www.youthall.com/en/legal/privacy-notice/?lang=tr). Ortak SQL önerisi gerekir; bu toplu yasal güncellemeye eklenirse tek yeniden onayla biter.


**Codex denetimi sonrası ek (22 Aralık 2026):** md. 2/j trafik bilgisini IP, hizmetin başlangıç ve bitiş zamanı, hizmet türü, aktarılan veri miktarı ve varsa abone kimliği olarak tanımlar. `traffic_log` uygulama katmanında elde olanı tutar: kullanıcı kimliği, IP, zaman, işlem ve mesaj türü, metin mesajının boyutu. Kaynak port ve oturum bitişi Supabase ağ geçidinden gelmez; bu boşluk kapanmadı, en aza indirildi. Supabase / Cloudflare erişim günlüklerinin bu bilgiyi tutup tutmadığı ve ne kadar sakladığı sorulacak (Oguz, destek talebi). IP `request_ip()` ile önce `cf-connecting-ip` başlığından okunur; bu başlığı Cloudflare yeniden yazar, istemci değiştiremez. Bu varsayım Supabase'in güncel ağ yapısında doğrulanmalıdır.

## 5. Android QR okuyucusu

Google'ın kendi açıklaması: ML Kit (kod tarayıcı dahil) teşhis ve kullanım analizi için cihaz ve uygulama bilgisi ile performans ölçümleri toplar (https://developers.google.com/ml-kit/android-data-disclosure). Google Play Aileler politikası: yalnız çocuklara yönelik uygulamalar, çocuklara yönelik hizmetlerde kullanımı onaylanmamış API ya da SDK içeremez (https://support.google.com/googleplay/android-developer/answer/9893335). ML Kit'in bu onayı taşıdığına dair kaynak bulunamadı. **Sonuç:** ağa çıkmayan, uygulama içinde çalışan açık kaynak bir okuyucuya geçmek (ör. ZXing) hem metindeki "üçüncü taraf analiz yok" sözünü hem Play Aileler uyumunu korur. Bedeli Android'de kamera izninin ebeveyn kapısının arkasında istenmesidir (iOS ile aynı). FCM ve Firebase ölçümü kapalı ayarı Play Console SDK uyarılarında ayrıca kontrol edilir.

## Avukata kalan

Zorunlu soru kalmadı. İsteğe bağlı tek soru: 4b (sosyal ağ sağlayıcı sınıflandırması). Önceki turdan kalan tüketici hukuku soruları (A3 grubu) 14 Aralık'ta kapanmıştı.
