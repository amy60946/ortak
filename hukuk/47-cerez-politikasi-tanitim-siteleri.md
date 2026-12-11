# Tanıtım Siteleri Çerez Politikası
| Anahtar | cerez-tanitim | Sürüm | v1 | Durum | TASLAK — avukat onayı bekler |
| Nerede | moyoapp.com.tr (Moyo Ekosistemi, Moyo Ebeveyn, Hakkımızda, Güvenlik ve gizlilik, Blog) ve mercek.moyoapp.com.tr: herkese açık sayfa `https://moyoapp.com.tr/cerez-politikasi/`; iki sitede alt bilgide "Çerez Politikası" ve "Çerez ayarları"; çerez bandında bağlantı | Dayanak | KVKK md. 4, 5, 9, 10, 11; KVKK Kurumu "Çerez Uygulamaları Hakkında Rehber" (2022); Aydınlatma Tebliği; 5809 s. Elektronik Haberleşme Kanunu md. 51 |

> Taslak, 11 Aralık 2026 (kullanıcı isteği: "hizalanmış çerez politikası oluştur ve sitelere koy, optimal veri toplamayı imkân sağlayacak çerez konumlanmalarını yap"). Olgular: `hukuk/00-olgular.md`, uygulama clinic-app `site/assets/cerez.js` ve `olcum.js`. Hukuki görüş değildir.
> Kapsam ayrımı: uygulamaların web sürümleri (uzman.moyoapp.com.tr, ebeveyn.moyoapp.com.tr) `hukuk/40` ile anlatılır ve analiz ya da reklam çerezi kullanmaz. Bu metin yalnız tanıtım sitelerini anlatır. Siteler yetişkinlere (ebeveynler, ebeveyn adayları, uzmanlar) yöneliktir; çocuklara yönelik değildir.
> Yayın metni "---" çizgisinin altıdır. clinic-app `tools/cati-sayfa/cerez-metin.md` bu bölümün kopyasıdır, eşit tutulur (sayfa oradan üretilir).

## Avukata sorular (hukuk_notlari.md X)

1. **Yurt dışı aktarım (md. 9, 2024 değişikliği):** Google Analytics (Google, ABD/İrlanda) ve Meta pikseli (Meta Platforms Ireland, ABD) için dayanak: Kurul'un standart sözleşmesi imzalanıp 5 iş günü içinde bildirilmesi mi, yoksa çerez onayının "arızi aktarım" kapsamında açık rıza sayılması mı? Pratikte Google ve Meta Türkçe standart sözleşmeyi imzalamıyor (`hukuk/41` Sorular 1).
2. **Meta pikseli ve özel nitelikli veri çıkarımı:** piksel yalnız genel sayfalarda (iki ana sayfa, Moyo Ebeveyn, Mercek fiyat) çalışır; blog, Hakkımızda ve Güvenlik sayfalarında çalışmaz (çocuğun davranışı ve sağlığı hakkında ilgi çıkarılmasın). Yeterli mi?
3. **Bant:** "Kabul et" ve "Reddet" aynı boyut ve renkte, kategoriler kapalı başlar, tercih 12 ay saklanır, sürüm değişince yeniden sorulur, çerez duvarı yok. Rehberle uyumlu mu? Aydınlatma bu politikanın içinde; ayrı aydınlatma metni gerekir mi?
4. **Çerezsiz toplu sayım** (onaysız, cihaza bir şey yazmaz, kişiyi tanımaz; `hukuk_notlari.md` W): onay ve aydınlatma gerekmediği görüşü doğru mu?
5. **Erişim kilidi çerezi** (Cloudflare Access, yalnız siteler herkese açılana dek ekip için): zorunlu sayılır mı?

## Başka metinlere eklenecekler (hukuk görevine; v2 dosyaları bu görevde değiştirilmedi)

- `01-gizlilik-politikasi`: "Tanıtım siteleri" bölümü: toplu ziyaret sayımı (onaysız, kişisiz) ve onayla çalışan Google Analytics / Meta pikseli; bu politikaya bağlantı.
- `40-cerez-politikasi` (web uygulamaları): "tanıtım sayfası çerez kullanmaz" ifadeleri → "tanıtım sitelerinin çerezleri Tanıtım Siteleri Çerez Politikası'nda (`cerez-tanitim`) anlatılır". Uygulamalar için "analiz çerezi yok" doğru kalır.
- `41-alt-isleyenler`: yeni satırlar: Google (Google Analytics; yalnız tanıtım siteleri, yalnız onayla; çevrim içi tanımlayıcı, sayfa ve cihaz bilgisi; ABD/İrlanda) ve Meta Platforms (Meta pikseli; aynı koşullarla). Cloudflare satırına erişim kilidi çerezi.
- `00-olgular`: tanıtım sitelerinde onaylı analiz ve pazarlama çerezleri, çerezsiz sayım.
- `46-veri-envanteri`: "Tanıtım siteleri ziyaretçisi" veri kategorisi (çevrim içi tanımlayıcı: `_ga`, `_fbp`; yalnız onayla; Google ve Meta'da).
- `45-pazarlama-kurallari`: değişiklik gerekmez (izleme yalnız onayla kuralı karşılanır); reklam kampanyası bağlantılarında utm etiketi kullanılır.
- İsterseniz bu metin `legal` işlevine de yüklenir (`/yasal/cerez-tanitim`): yeni tohum SQL'i ister (Koordinatör).

---

## Kısaca

- Bu sitelerde üç tür ölçüm vardır: **zorunlu** çerez (yalnız çerez tercihinizi hatırlar), **çerezsiz toplu sayım** (kim olduğunuzu bilmeden sayfa ziyaretlerini sayar) ve **yalnız onayınızla** çalışan analiz ve pazarlama çerezleri (Google Analytics, Meta pikseli).
- Siteye ilk girişinizde **Kabul et**, **Reddet** ya da **Ayarlar** seçebilirsiniz. Reddetmek de kabul etmek kadar kolaydır; reddederseniz sitenin bütün içeriği yine açıktır.
- Seçiminizi her sayfanın altındaki **Çerez ayarları** bağlantısından istediğiniz an değiştirebilirsiniz.
- Moyo uygulamalarında (Moyo Ebeveyn, Moyo Oyun, Moyo Mercek) analiz ya da reklam çerezi yoktur; bu politika yalnız tanıtım sitelerini anlatır.
- Siteler yetişkinler (ebeveynler ve uzmanlar) içindir. Çocuğunuzun verisi bu sitelerde toplanmaz.

## 1. Kapsam ve veri sorumlusu

1.1. Bu politika, Moyo'yu işleten `[AD SOYAD]` ("biz"; `[ADRES]`) tarafından yayımlanan tanıtım sitelerinde (**moyoapp.com.tr** ve alt sayfaları: Moyo Ebeveyn, Hakkımızda, Güvenlik ve gizlilik, Blog; ve **mercek.moyoapp.com.tr**) kullanılan çerezleri ve benzeri teknolojileri anlatır.

1.2. Moyo Ebeveyn ve Moyo Mercek'in web sürümleri (ebeveyn.moyoapp.com.tr, uzman.moyoapp.com.tr) ve uygulamalar bu politikanın kapsamında değildir; onlar için Moyo Mercek Web Çerez Politikası ve aydınlatma metinleri geçerlidir. Uzmanın gönderdiği aile davet sayfası çerez ve ölçüm kullanmaz.

## 2. Çerez nedir

2.1. **Çerez**, ziyaret ettiğiniz sitenin tarayıcınıza yerleştirdiği küçük bir metin dosyasıdır. Bir site çerezi kendisi yerleştirirse **birinci taraf**, başka bir şirket yerleştirirse **üçüncü taraf** çerezdir.

2.2. Çerezleri amaçlarına göre **zorunlu**, **analiz** ve **pazarlama** olarak ayırıyoruz. Zorunlu çerezler için onay istenmez; analiz ve pazarlama çerezleri yalnız açık onayınızla çalışır.

## 3. Kullandığımız çerezler ve ölçümler

| Ad | Kategori | Kim yerleştirir | Amaç | Süre |
|---|---|---|---|---|
| `moyo_cerez` | Zorunlu | Biz (birinci taraf; moyoapp.com.tr ve alt alan adları) | Çerez seçiminizi hatırlamak, bandı tekrar göstermemek | 12 ay |
| `CF_Authorization` | Zorunlu | Cloudflare (erişim kilidi) | Siteler herkese açılana kadar yalnız ekibimizin girişini doğrulamak | Oturum süresince |
| `__cf_bm` | Zorunlu | Cloudflare | Kötü amaçlı otomatik trafiği ayırt etmek (güvenlik; yalnız Cloudflare bot koruması açıksa) | 30 dakika |
| Çerezsiz sayım | Çerez yok | Biz | Hangi sayfanın kaç kez açıldığını, ziyaretin hangi siteden ya da kampanyadan geldiğini ve cihaz türünü günlük toplam olarak saymak | Toplam sayılar tutulur; kişi, IP ve çerez tutulmaz |
| `_ga`, `_ga_<kimlik>` | Analiz (onayla) | Google (Google Analytics) | Ziyaretlerin ve site içi gezinmenin istatistiği; hangi içeriğin işe yaradığını anlamak | 13 ay |
| `_fbp`, `_fbc` | Pazarlama (onayla) | Meta (Meta pikseli) | Instagram ve Facebook reklamlarımızın kaç kişiyi siteye getirdiğini ölçmek ve reklamlarımızı ilgilenebilecek kişilere göstermek | 90 gün |

3.1. **Çerezsiz sayım** kişisel veri içermez: sayfa adresinden yalnız yol (ör. `/ebeveyn/`), geldiğiniz sitenin adı (ör. instagram.com), bağlantıdaki kampanya etiketi ve cihaz türü (telefon, tablet, bilgisayar) günlük toplama eklenir. IP adresiniz, tarayıcı bilginiz ya da bir kimlik saklanmaz. Tarayıcınızda "izlenmek istemiyorum" (Do Not Track, Global Privacy Control) ayarı açıksa sayılmazsınız.

3.2. **Google Analytics** yalnız "Analiz" iznini verdiğinizde yüklenir. Google sinyalleri ve reklam kişiselleştirmesi kapalıdır; Google Analytics IP adresinizi saklamaz.

3.3. **Meta pikseli** yalnız "Pazarlama" iznini verdiğinizde ve yalnız genel tanıtım sayfalarında (ana sayfalar, Moyo Ebeveyn sayfası, fiyat sayfası) yüklenir. Blog yazıları ve kurumsal sayfalarda çalışmaz.

3.4. Formlara yazdığınız bilgiler, e-posta adresiniz ya da çocuğunuza ait herhangi bir bilgi bu araçlara gönderilmez.

## 4. Hukuki sebep ve yurt dışına aktarım

4.1. Zorunlu çerezler, istediğiniz sayfayı güvenli biçimde göstermek için gereklidir (KVKK md. 5/2-c ve 5/2-f). Çerezsiz sayım kişisel veri işlemez.

4.2. Analiz ve pazarlama çerezleri yalnız **açık rızanıza** dayanır (KVKK md. 5/1). Rıza vermemeniz siteyi kullanmanızı etkilemez.

4.3. Google ve Meta verileri Türkiye dışında (Avrupa Birliği ve ABD) işler. Bu aktarım `[DAYANAK: avukat görüşüyle tamamlanacak]` ile yapılır (KVKK md. 9).

## 5. Seçiminizi nasıl yönetirsiniz

5.1. İlk girişinizde ekranın altında bir bant görürsünüz: **Kabul et** bütün kategorilere, **Reddet** yalnız zorunlu çerezlere izin verir; **Ayarlar** ile analiz ve pazarlamayı ayrı ayrı seçebilirsiniz. Kategoriler kapalı başlar.

5.2. Seçiminizi her sayfanın altındaki **Çerez ayarları** bağlantısından değiştirebilirsiniz. İzninizi geri aldığınızda bu sitedeki analiz ve pazarlama çerezlerini sileriz ve araçlar bir daha yüklenmez; daha önce Google ya da Meta'ya gitmiş veriler için o şirketlerin kendi ayarları da geçerlidir.

5.3. Tercihiniz 12 ay saklanır. Bu politika önemli biçimde değişirse size yeniden sorarız.

5.4. Tarayıcınızın ayarlarından çerezleri silebilir ya da engelleyebilirsiniz; zorunlu çerezleri engellerseniz bant her ziyarette yeniden görünür.

## 6. Haklarınız ve iletişim

6.1. KVKK md. 11'deki haklarınızı (bilgi isteme, düzeltme, silme, itiraz ve diğerleri) `https://moyoapp.com.tr/yasal/kvkk-basvuru` adresinden kullanabilirsiniz. Sorularınız için: `destek@moyoapp.com.tr`.

6.2. Bu politikayı değiştirdiğimizde güncel hâlini bu sayfada yayımlarız; sürüm ve tarih başlıkta yazar.
