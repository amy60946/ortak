# Yurt Dışına Aktarım Takibi (KVKK md. 9)
| Anahtar | iç belge | Sürüm | v1 | Durum | TASLAK, avukat onayı bekler |
| Nerede | İşletme içi. Sağlayıcı başına standart sözleşme, Kurul'a bildirim, yazılı ret ve yedek plan bu tablodan izlenir; imza ve bildirim tarihleri işlendikçe `41-alt-isleyenler.md` ile aynı anda güncellenir | Dayanak | KVKK md. 9 (2024 değişikliği), Kurul'un standart sözleşmeleri (Modül 2), Kurul kararı 17.10.2024 ve 2024/1793 (Bildirim Modülü), Kurul'un 2018/10 sayılı kararı |

> İç not: 14 Aralık 2026. Kaynaklar: `surumler/saglayici-sozlesme-2026-12-14.md` (sağlayıcıların DPA metinleri, Türkiye pratiği, ikincil kaynaklı ceza tutarları), `surumler/dogrulama-2026-12-14.md` §3, `00-olgular.md` §5, `41-alt-isleyenler.md`, `46-veri-envanteri.md`, `23-veri-isleme-eki.md` Ek-A. Avukat görüşü değildir. Herkese açık metinlerdeki "Kurul'un standart sözleşmesi; imzadan sonra 5 iş günü içinde bildirim" ifadesi bu takip tamamlanana kadar hedefi anlatır; imzalanmayan sağlayıcı için yayından önce metin ya da sağlayıcı değişir.

## Kısaca

- Türkiye standart sözleşmesini (Modül 2) kendi sözleşmesinde açıkça sunan tek sağlayıcımız **Supabase**. İlk iş onunla imza ve 5 iş günü içinde Kurul'a bildirim.
- **RevenueCat, Resend, Cloudflare** için yazılı talep gönderilir. İmzalamazlarsa yazılı ret dosyalanır ve yedek plana geçilir.
- **Apple APNs ve Google FCM** imzalatılamıyor gibi. Bildirim metni en aza indirilir (ad yok, sağlık bilgisi yok); kalan risk tek avukat sorusudur (`surumler/avukata-sorular-2026-12-14.md`).
- **Expo** yedek bildirim yolu kaldırıldı (`supabase/proposed/20261214120000_push_without_expo.sql`; yayından önce uygulanır).
- Satışta Apple ve Google bağımsız veri sorumlusu sayılıyor; bu yorum sözleşme metninden teyit edilmedi.

## 0. Karar (14 Aralık 2026, Oguz: seçenek 3, "yalnız bağlantı")

**22 Aralık 2026 kararı (Koordinatör, Oguz'un 21 Aralık yetkisiyle; `surumler/arastirma-2026-12-22.md` 1):** DPA tek başına md. 9'u karşılamaz; Supabase ile Türkiye standart sözleşmesi imzalanır ve 5 iş günü içinde bildirilir (aşağıdaki adımlar, Oguz). APNs ve FCM için yol yok, kabul edilen kalan risk; RevenueCat, Resend ve Cloudflare'e talep gönderilir. *(14 Aralık metni, tarihçe için:)* Şimdilik hiçbir sağlayıcıya standart sözleşme talebi gönderilmez. Yasal metinler aktarımı sağlayıcıların veri işleme sözleşmelerine (DPA) dayandırır ve bağlantılarını `41`'de verir (Türk benzerlerinin uygulaması: Hiwell "uygun güvence", Evital "md. 8 ve/veya 9"). Kanunun lafzına göre DPA, md. 9/4-c'deki Kurul standart sözleşmesinin yerine geçmez; risk avukata tek soruda sorulur (`surumler/avukata-sorular-2026-12-14.md`). Avukat yetersiz bulursa 2. ve 3. bölümdeki adımlar uygulanır (önce Supabase). Tanıtım sitelerinde Google Analytics ve Meta pikseli yine standart sözleşme olmadan yüklenmez (`47` 4.3).

## 1. Sağlayıcı durumu

Sorumlular: **Oguz** (imza, talep, Kurul'a bildirim), **Koordinatör** (ekler, takip, `41` ve metin güncellemesi), **ürün penceresi** (kod değişikliği; Moyo, Moyo Mercek, Moyo Oyun).

| Sağlayıcı | Ne geçiyor | Türkiye standart sözleşmesi (14 Aralık 2026) | Yapılacak | Sorumlu | Talep | İmza | Kurul'a bildirim | Yazılı ret |
|---|---|---|---|---|---|---|---|---|
| Supabase (Frankfurt, AB) | Bütün veri (veritabanı, kimlik, dosya, sunucu işlevleri) | Var: DPA §12.3 ve Ek 2 para. 5, yalnız veri sorumlusundan veri işleyene (Modül 2), destekten istenir; hangi planlara açık olduğu yazmıyor | 2. bölümdeki adımlar | Oguz; ekler Koordinatör | [TARİH] | [TARİH] | [TARİH] | |
| Apple APNs (iOS bildirim) | Bildirim jetonu, bildirim başlığı ve metni | Bulunamadı; APNs için yayımlanmış DPA yok | 4. bölüm: metni en aza indir; avukat sorusu | Ürün pencereleri; Oguz (avukat) | | | | |
| Google FCM (Android bildirim: Moyo, Mercek ve 20 Aralık 2026'dan beri Moyo Oyun; yayında değil) | Bildirim jetonu, bildirim başlığı ve metni | Bulunamadı; Firebase veri işleme şartlarında Türkiye yok, Google Cloud'un Türkiye bölümü FCM'yi kapsamıyor | Apple ile aynı; Android yayına girmeden karar | Ürün pencereleri; Oguz (avukat) | | | | |
| Apple App Store ve Google Play (satış) | Satın alma ve abonelik işlemleri | Satışta bağımsız veri sorumlusu olarak görülüyor; bizim aktarımımız sayılmıyor. Yorum sözleşme metninden teyit edilmedi | Teyit (avukat sorusu değil; mağaza sözleşmesinin ilgili maddesi okunur) | Koordinatör | | | | |
| Google ve Apple ile giriş (Moyo Ebeveyn, Moyo Mercek; isteğe bağlı, 23 Aralık 2026) | Bize gelen ad, e-posta, hesap kimliği (Google'da profil fotoğrafı adresi, kullanılmaz); sağlayıcıya giden yalnız girişin hangi uygulamaya olduğu | Girişte bağımsız veri sorumlusu (kişinin kendi hesabı ve kendi seçimi); aktarımı biz yapmıyoruz, kişi kendi hesabıyla sağlayıcıya gidiyor | Kalan risk düşük; avukata isteğe bağlı soru (`hukuk_notlari` Y.5-a, c) | Koordinatör | | | | |
| RevenueCat | Rastgele kullanıcı kimliği, satın alma kaydı, abonelik durumu | Bulunamadı (DPA'da UK ve İsviçre var, Türkiye yok) | 3. bölümdeki talep; olmazsa yedek plan | Oguz (talep); Moyo Mercek penceresi (yedek plan maliyeti) | [TARİH] | [TARİH] | [TARİH] | [TARİH] |
| Resend | E-posta adresi, e-posta içeriği (doğrulama, şifre sıfırlama, davet, destek yanıtı) | Bulunamadı (DPA 31 Aralık 2025: UK, İsviçre, DPF; ana işleme ABD) | 3. bölümdeki talep; olmazsa yedek plan | Oguz (talep); Koordinatör (alternatif araştırması) | [TARİH] | [TARİH] | [TARİH] | [TARİH] |
| Cloudflare | Ziyaretçi IP adresi, yönetim paneli trafiği, web sürümleri, `destek@` e-posta yönlendirmesi | Bulunamadı (müşteri DPA'sı v6.4: UK, İsviçre, DPF, CBPR; Türkiye yok) | 3. bölümdeki talep; olmazsa yedek plan | Oguz (talep); Koordinatör (kapsam notu, alternatif) | [TARİH] | [TARİH] | [TARİH] | [TARİH] |
| Expo | Yok (yol kaldırıldı) | Bulunamadı | SQL'in Supabase'e uygulanması; uygulamada Expo anahtarı kaydı kalmadığının teyidi | Oguz (SQL); ürün pencereleri (teyit) | | | | |
| Google Gmail SMTP | Yalnız test e-postaları | Gerekmiyor; canlıdan önce kaldırılır (`41` satır 7) | Kaldırıldığının teyidi | Moyo Mercek penceresi | | | | |
| Google Analytics, Meta pikseli | Yüklenmiyor | Standart sözleşme olmadan yüklenmez. 25 Aralık 2026: Oguz GA istiyor; Google, Analytics için Türkiye standart sözleşmesi sunmuyor (Ads şartları v8.0, işleyen şartları v10, çerçeveler sayfası; yalnız Google Cloud DPA'sında var) | Google'a Modül 2 talebi (Supabase adımlarıyla aynı); imza ve bildirimden sonra kimlik ve metinler (hukuk_notlari AE); ret ya da yanıtsızlıkta seçenekler AE'de. 25 Aralık 14.52: Oguz sözleşmesiz, onayla açmaya karar verdi; dayanak md. 9/6-a açık rıza, kalan risk AE'de | Oguz (talep, imza, bildirim); Koordinatör (metin) | | | | |

## 2. Supabase: adım adım

1. **Talep (Oguz):** Supabase destek panelinden kayıt açılır: "Türkiye KVKK Standard Contract, Module 2 (controller to processor), for our project and plan". Planımızın bu seçeneği kapsayıp kapsamadığı, imzanın nasıl yapılacağı (ıslak ya da elektronik) ve Supabase tarafında imzacının kim olacağı sorulur. Yanıt dosyalanır.
2. **Metin (Oguz):** Kurul'un Türkçe Modül 2 metni kvkk.gov.tr › Standart Sözleşmeler sayfasından indirilir. Ana metin değiştirilmez; yalnız seçimlik maddeler ve ekler doldurulur. Değiştirilirse standart sözleşme sayılmaz.
3. **Ekler (Koordinatör taslağı, Oguz onayı):**
   - **Veri kategorileri:** `46-veri-envanteri.md` K1 ile K16 (K9 kullanılmıyor, K16 yüklenmiyor). Özel nitelikli veri içerebilecek kayıtlar K6 ve K7 olarak ayrıca işaretlenir.
   - **Amaçlar:** `46` 1. bölümün "Amaç" sütunu (hesap, aile ve çocuğun kullanımı, rutin ve onay, mesajlaşma, uzmanla paylaşım, klinik ve davet, abonelik, bildirim, güvenlik, hukuki işlemler, destek).
   - **İlgili kişi grupları:** ebeveyn, çocuk (veli eliyle), uzman, davet edilen ebeveyn, ekip.
   - **Alıcılar ve alt işleyenler:** `41` 2. bölüm (Expo hariç).
   - **Saklama:** `42` §4.
   - **Teknik ve idari tedbirler:** `23-veri-isleme-eki.md` Ek-A, 2018/10 eşlemesi dahil. "Yapılacak" yazılı olanlar ekte de öyle yazılır, var gibi gösterilmez.
4. **Yetki belgeleri:** Supabase imzacısının yetkisini gösteren belge istenir; yabancı resmî belgede apostil ve noter onaylı Türkçe çeviri gerekir. Bizim tarafta gerçek kişi veri sorumlusu olarak kimlik ve imza. Kurum'un gerçek kişiden hangi belgeyi istediği ve basit elektronik imzanın kabul edilip edilmediği belirsiz (araştırma §5 madde 2); bildirimden önce Kurum'a ya da avukata sorulur.
5. **İmza:** Türkçe metin iki tarafça imzalanır, iki imza tarihi metinde yazılı olur, geriye dönük yürürlük yazılmaz.
6. **Kurul'a bildirim (Oguz):** son imzadan itibaren **5 iş günü** içinde (hafta sonu ve resmî tatil sayılmaz). Yollar: posta, KEP ya da Standart Sözleşme Bildirim Modülü (standartsozlesme.kvkk.gov.tr). Son gün takvime yazılır; alındı belgesi sözleşmeyle birlikte saklanır.
7. **Kayıt (Koordinatör):** 1. bölümdeki tarihler ve `41` 3.1 işlenir.

**Bilinen konu:** Supabase yalnız veri sorumlusundan veri işleyene formunu imzalıyor. Uzman kayıtlarında veri sorumlusu uzman ya da klinik, Platform veri işleyen (`23` 2. bölüm); bu kayıtlar için aktarım veri işleyenden veri işleyene olur. Bunun Supabase'le imzalanacak tek sözleşmeyle nasıl karşılanacağı `23` Avukata notlar 7'de açık; avukat görüşmesinde ana soruyla birlikte konuşulur.

## 3. RevenueCat, Resend, Cloudflare

### Talep metni (İngilizce, Oguz gönderir)

> Subject: Request to sign the Türkiye KVKK Standard Contract (Module 2)
>
> Hello,
>
> We are a data controller established in Türkiye and use [SERVICE] as a processor. Under Article 9 of the Turkish Personal Data Protection Law No. 6698 (as amended in 2024), transfers of personal data outside Türkiye require the standard contract published by the Turkish Personal Data Protection Authority. We would like to sign Module 2 (controller to processor) without any change to its text; only the annexes are completed. The Turkish text must be signed by both parties, and we must notify the Authority within five business days of signature.
>
> Could you please confirm whether you can sign this contract, and if so, who your authorised signatory is? If you cannot sign it, we would be grateful for a short written reply saying so, which we will keep on file.
>
> Kind regards,
> [AD SOYAD]

**Türkçe açıklama:** e-posta, Türkiye'deki veri sorumlusu olarak Kurul'un Modül 2 standart sözleşmesini metnine dokunmadan imzalamak istediğimizi, Türkçe metni iki tarafın imzalaması ve 5 iş günü içinde bildirim gerektiğini söyler; imzalayabiliyorlarsa imzacıyı, imzalayamıyorlarsa yazılı ret ister. Ret yanıtı tarihiyle dosyalanır (1. bölüm "Yazılı ret").

### Yedek planlar

| Sağlayıcı | İmzalamazsa | İlk iş |
|---|---|---|
| Resend | Türkiye sözleşmesini imzalayan ya da Türkiye'de yerleşik bir e-posta gönderim hizmetine geçilir. Aday: Microsoft Azure Communication Services Email (Microsoft sözleşmeyi kurumsal pakete eklediğini duyurdu; kullandıkça öde müşterisini kapsayıp kapsamadığı teyit edilmeli). AWS SES'te Türkiye eki bulunamadı | Koordinatör adayları karşılaştırır; geçiş Moyo Mercek ve sunucu işlevleri işi |
| RevenueCat | Akış daraltılır ya da kaldırılır: abonelik doğrulaması App Store Server API ile kendi sunucumuzda (proje daha önce `apple-verify` kullanıyordu), Android'de Google Play Developer API ile | Moyo Mercek penceresi kaldırma maliyetini çıkarır |
| Cloudflare | Kapsam notu: yalnız durağan tanıtım sayfaları kişisel veri işlemiyorsa (ölçüm yüklenmiyor) bu kısım ayrı değerlendirilir; ziyaretçi IP adresi yine geçer. Yönetim paneli, web sürümleri (Workers) ve `destek@` e-posta yönlendirmesi kişisel veri taşıdığı için bunlar için alternatif aranır | Koordinatör hangi hizmette hangi verinin geçtiğini `41` 3.6 ile eşler, alternatifleri listeler |

## 4. Apple APNs ve Google FCM

- **Durum:** iki sağlayıcı da Türkiye standart sözleşmesi sunmuyor; anlık bildirimin bunlardan başka yolu yok.
- **En aza indirme:** bildirim başlığı ve metninde çocuk ya da ebeveyn adı, sağlık bilgisi ve davranış ayrıntısı olmaz.
- **Çelişki:** `00-olgular.md` "Bildirim metinleri" satırı bazı bildirimlerde çocuğun adının geçebildiğini söylüyor; `sozlesme/akislar.md` 29 Android için "metin kuralları iOS ile aynı (bildirimde çocuk / ebeveyn adı ve davranış ayrıntısı yok)" diyor. Olgu dosyasına göre bugünkü iOS bildirimlerinin bir kısmı adı içeriyor.
- **Öneri (ürün pencereleri):** iOS bildirim metinlerinden de ad çıkarılır (ör. "Bir adım onayını bekliyor", "Bir davette çocuk bilgisi düzeltildi"); ad, uygulama açıldığında uygulama içi bildirim listesinde görünür. Sunucudaki bildirim tetikleyicileri ve `push-apns` metinleri taranır. Yapılınca `00-olgular.md` satırı ve `23` Avukata notlar 8 güncellenir.
- **Kalan risk:** ad çıksa da bildirim jetonu ve adsız metin ABD'deki sunuculardan geçer; bu, standart sözleşme olmadan süren bir aktarımdır.
- **Avukat sorusu:** `surumler/avukata-sorular-2026-12-14.md` (tek soru).

## 5. Kurul'un 2018/10 sayılı kararı: iş kalemleri

Kararın başlıklarının bugünkü karşılığı `23-veri-isleme-eki.md` Ek-A'daki eşleme tablosunda. Orada var gibi yazılmayan işler:

| İş | Neden | Sorumlu | Tarih |
|---|---|---|---|
| Özel nitelikli veri güvenliği için ayrı politika ve prosedür belgesi yazılması | Kararın 1. maddesi; bugün böyle bir belge yok | Koordinatör taslak, Oguz onay | [TARİH] |
| Gizlilik taahhütnamesi | Ek-A İdari tedbirler, "yapılacak" | Oguz | [TARİH] |
| KVKK ve güvenlik farkındalık eğitimi | Ek-A İdari tedbirler, "yapılacak" | Oguz | [TARİH] |
| Erişim gözden geçirme dönemi | Ek-A İdari tedbirler, "yapılacak (dönemi belirlenecek)" | Oguz | [TARİH] |
| Durağan veri şifrelemesi ve fiziksel güvenliğin Supabase beyanıyla teyidi | Ek-A Teknik tedbirler, "sağlayıcı beyanıyla teyit edilecek" | Koordinatör | [TARİH] |
| Uzmanların kayıt görüntülemesinin ayrıca kaydedilmesi gerekip gerekmediği | İşlem kaydı bugün yalnız yönetim işlemlerini kapsıyor (`23` Avukata notlar 25) | Oguz karar; ürün penceresi | [TARİH] |

## Avukata notlar

1. **Tek açık soru:** APNs ve FCM ile imzalamayan sağlayıcılar için md. 9'da kalan yol (`surumler/avukata-sorular-2026-12-14.md`).
2. **Veri işleyenden veri işleyene:** 2. bölümdeki "Bilinen konu" (`23` not 7). Supabase'in yalnız Modül 2'yi imzalaması uzman kayıtları için yeterli mi?
3. **Ceza tutarları ikincil kaynaktan:** bildirimsizlik için yaklaşık 90.308 ile 1.806.177 TL, güvencesiz aktarım için 256.357 ile 17.092.242 TL (2026). Kaynaklar arasında küçük fark var; resmî tutar teyit edilmeli.
