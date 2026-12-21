# Hukuk arşivi (Moyo: Moyo Ebeveyn · Moyo Oyun · Moyo Mercek)

> **Canlıya almadan önce kullanıcıya hatırlat** (kullanıcı isteği 27 Ekim 2026; `CLAUDE.md`, `CANLIYA_ALMA.md` 1.5). Bu klasördeki bütün metinler **TASLAK**tır: hukuki görüş değildir, avukat onayından geçmeden yayımlanmaz. Karar notları ve avukata sorular: `sozlesme/hukuk_notlari.md`.

> **Adlar (20 Kasım 2026):** hizmetin adı **Moyo**; ürünler **Moyo Ebeveyn** (eski ParentApp), **Moyo Oyun** (eski Pofi Adası / GameApp), **Moyo Mercek** (eski ClinicApp; aileye dönük metinlerde **Moyo Uzman**). İşletmeci gerçek kişidir (`[AD SOYAD]`). Dosya adları, belge anahtarları (`kosullar-parentapp`, `cerez-clinicapp-web` …), rıza sürüm adları ve uygulama kodları (`parent`, `clinic`, `child`) değişmedi. 20 Kasım 2026 güncellemesi (14 Kasım kararları, avukat dosyasındaki çekirdek maddeler, Moyo adları, deneme 14 gün) metinlerin içeriğini değiştirdi; sürümler **v1 kaldı** (metinler yayımlanmadı, yeniden onay ekranı çıkmaz).

> **20 Kasım 2026 ikinci tur (kullanıcının avukat sorularına yanıtları):** tanım '"Moyo" ya da "Platform": [AD SOYAD] tarafından işletilen uygulamaların (Moyo Ebeveyn, Moyo Oyun, Moyo Mercek) tümü; tekil ve çoğul kullanım birbirinin yerine geçer' bütün metinlerde; "sağlık hizmeti, uzaktan sağlık hizmeti ya da tıbbi cihaz değildir"; **genel ilke** (Moyo kullanıcılar arasındaki ilişkinin ve kayıtların tarafı değildir, sorumluluk üstlenmez; "yasanın izin verdiği en geniş ölçüde" ve "kast, ağır kusur ve tüketicinin vazgeçilemez hakları saklıdır" sınırıyla); **konum cümlesi** (Moyo özel nitelikli veri toplamaz; koruma ağı kalır; md. 6 teyidi avukatta); uzman kayıtlarında uzman veri sorumlusu, Moyo veri işleyen (A/B kapandı); **VERBİS: kullanıcı görüşü gerekmez** (gerçek kişi, ana faaliyet özel nitelikli veri işleme değil; avukat teyidi); belge yükleme kaldırıldı (`clinician_verifications` durur); saklama süreleri dolduruldu (üyeliği biten klinik süresiz); kampanya izni ayrı anahtar; tek iletişim adresi `destek@moyoapp.com.tr` (KVKK başvurusunda konu "KVKK başvurusu"; `kvkk@` ve öteki adresler kullanılmaz, Cloudflare Email Routing yalnız `destek@`'i yönlendirir). Sürüm yine v1.

## Nasıl çalışır

1. Metinler bu klasörde Markdown; başlıktaki künyede **anahtar** ve **sürüm** yazar.
2. `python3 tools/legal_seed.py` → `supabase/proposed/<zaman>_legal_seed.sql` (ilk seed `migrations/20261027210000_legal_seed.sql`, uygulandı 27 Ekim 2026; metin değişince yeni seed üretilip kullanıcıya verilir): taslaklar veritabanına (`legal_documents`) yüklenir. İç notlar ("Avukata notlar") ve künye herkese açık metne girmez.
3. Uygulamalar metni herkese açık adresten gösterir: Edge Function `legal` (`…/functions/v1/legal?doc=<anahtar>`). Supabase kendi alan adında HTML'i düz metin gönderdiği için tarayıcı isteği, secret `LEGAL_PUBLIC_URL` tanımlıysa yönetim panelinin Cloudflare Worker'ındaki **`/yasal/<anahtar>`** sayfasına yönlendirilir (sayfa metni `legal?format=json`'dan okur; admin-panel `worker/`). Mağaza "Gizlilik Politikası" adresi: `<panel adresi>/yasal/gizlilik`. Alan adı alınınca kendi adresimize taşınır. Taslakların üstünde "TASLAK" bandı çıkar.
4. Onay isteyen metinler (koşullar, sözleşme, aydınlatma okundu) kayıtta ve sürüm değişince uygulama açılışında onaylatılır: `legal_pending(app)` → `legal_accept(app, [{key, version}])`; kayıt `legal_acceptances`.
5. Avukat onayı gelince yönetim paneli › Hukuk › Yayımla (yalnız sahip). Yayındaki metin değişmez; düzeltme = yeni sürüm (dosyada `Sürüm` artırılır, seed yeniden üretilir).
6. KVKK başvuruları: uygulama içi `kvkk_request_create` ya da `destek@` e-postası (tek iletişim adresi, kullanıcı kararı 20 Kasım 2026; konu "KVKK başvurusu") → panel › Hukuk › KVKK başvuruları (30 gün sayacı).

## Dizin

| Dosya | Anahtar | Kim görür | Onay | Durum |
|---|---|---|---|---|
| `00-olgular.md` | — | metin yazarları (tek kaynak) | — | iç |
| `02-ornekler-ve-turk-hukuku.md` | — | örnek alınan ilkeler + Türk hukuku eşlemesi | — | iç |
| `03-joon-karsilastirma.md` | — | Joon'un gizlilik ve kullanım koşullarıyla madde madde karşılaştırma; alınan/alınmayan ilkeler, gelecek özellik kuralları (K1–K5) | — | iç |
| `01-gizlilik-politikasi.md` | `gizlilik` | herkes; mağaza bağlantısı | — | taslak |
| `10-aydinlatma-ebeveyn.md` | `aydinlatma-ebeveyn` | Moyo Ebeveyn | okundu | taslak |
| `11-aydinlatma-cocuk-ve-veli.md` | `aydinlatma-cocuk` | veli (Moyo Ebeveyn, çocuk bağlarken) + Moyo Oyun içi kısa not | okundu (veli) | taslak |
| `12-aydinlatma-uzman.md` | `aydinlatma-uzman` | Moyo Mercek | okundu | taslak |
| `20-kullanim-kosullari-parentapp.md` | `kosullar-parentapp` | Moyo Ebeveyn | kabul | taslak |
| `21-kullanim-kosullari-gameapp.md` | `kosullar-gameapp` | Moyo Oyun; veli onaylar (Moyo Ebeveyn'de, çocuk bağlarken) | kabul (veli) | taslak |
| `22-uzman-hizmet-sozlesmesi.md` | `sozlesme-uzman` | Moyo Mercek | kabul | taslak |
| `23-veri-isleme-eki.md` | `veri-isleme-eki` | Moyo Mercek | kabul | taslak |
| `24-kurumsal-hizmet-sozlesmesi.md` | — | kurumla imzalanır; uygulamada yayımlanmaz | imza | taslak |
| `25-kurumsal-veri-eki.md` | — | 24'ün eki | imza | taslak |
| `26-kurum-programi-metinleri.md` | — | Moyo Ebeveyn ekranı, işveren duyurusu, veli metni, güvenlik özeti | — | taslak |
| `30-acik-riza-metinleri.md` | `acik-riza-metinleri` (+ her rızanın sürümü: `uzman-paylasim-v1`, `uzman-gecis-v1`; `saglik-yanit-v1` 14 Kasım 2026'da kalktı) | Moyo Ebeveyn ilgili ekranlar | ayrı rıza kutuları | taslak |
| `40-cerez-politikasi.md` | `cerez-clinicapp-web` | Moyo Mercek web (+ Moyo Ebeveyn web `/app/`) | — | taslak |
| `41-alt-isleyenler.md` | `alt-isleyenler` | herkes | — | taslak |
| `42-saklama-imha-politikasi.md` | — | iç politika | — | taslak |
| `43-veri-ihlali-proseduru.md` | — | iç prosedür | — | taslak |
| `47-cerez-politikasi-tanitim-siteleri.md` | `cerez-tanitim` | Tanıtım siteleri (moyoapp.com.tr, mercek.moyoapp.com.tr) çerez politikası: zorunlu çerez, çerezsiz sayım, onayla Google Analytics ve Meta pikseli (11 Aralık 2026, taslak) | v1 | sitede `/cerez-politikasi/` |
| `46-veri-envanteri.md` | — | Kişisel veri envanteri (VERBİS biçimi: kategori, kişi, amaç, hukuki sebep, alıcı, yurt dışı, süre) + tablo → kategori eki; `tools/veri_envanteri_kontrol.py` her yeni tabloyu denetler | — | iç |
| `48-yurt-disi-aktarim-takibi.md` | (iç belge) | Yurt dışına aktarım takibi (KVKK md. 9): sağlayıcı başına standart sözleşme, Kurul'a bildirim, yazılı ret ve yedek plan; Supabase adımları, talep metni, APNs ve FCM, 2018/10 iş kalemleri. İç belge, yayımlanmaz |
| `45-pazarlama-kurallari.md` | — | Marketing penceresi: sağlık iddiası, fiyat ve ücretsiz kullanım, ürün adları, çocuklar, izleme, İYS, etkileyici, uzman tanıklığı kuralları | — | iç |
| `44-kvkk-basvuru-usulu.md` | `kvkk-basvuru` | herkes | — | taslak |
| `50-uygulama-ici-metinler.md` | — | yazılımcılar: ekran ekran kısa metinler (§15: avukat dosyasının kısa metin önerileri, kullanıcı kararı bekler) | — | taslak |
| `ek-ebeveyn-egitimi.md` | — | ebeveyn eğitimi ve kısa ebeveyn dersleri lansmanda kapalıyken metinlerden çıkarılan parçaların özgün hâli (dosya, bölüm, metin); özellik açılırken geri eklenir | — | iç |

## Fonksiyon → hukuki dokunuş haritası

| Fonksiyon (uygulama) | Hukuki konu | Metin | Sistem |
|---|---|---|---|
| Ebeveyn kaydı (Moyo Ebeveyn) | Aydınlatma, koşulların kabulü, veli beyanı; "takip aracı" konumu (öneri: `50` §15) | aydinlatma-ebeveyn, kosullar-parentapp | `legal_accept('parent', …)` |
| Çocuk profili, oyunu bağlama (Moyo Ebeveyn → Moyo Oyun) | Çocuk verisi veli adına; Moyo Oyun koşulları veli kabulü | aydinlatma-cocuk, kosullar-gameapp | `legal_accept('child', …)` QR/kod göstermeden önce |
| Rutin ve adım (oyunda macera), onay, coin, Güneş Taşı, ödüller | Sanal değer para değildir; ödül ebeveyn–çocuk arasında | kosullar-parentapp, kosullar-gameapp | — |
| Ebeveyn ↔ çocuk mesajları (foto, ses) | Aile içi içerik; saklama; mikrofon/foto izin metni | aydinlatma-ebeveyn, uygulama içi metinler | `mail` kovası |
| Davranış kaydı (ABC), ses; davranış olayı (uzmanın hedef davranışına) | Konum (kullanıcı 20 Kasım 2026): ebeveynin kendi girdiği takip kaydı, özel nitelikli veri toplanmaz (md. 6 teyidi avukatta); koruma ağı: uzmanla paylaşım açık rızayla, serbest metne tanı/ilaç yazılmaması istenir | aydinlatma-ebeveyn, kosullar-parentapp, acik-riza (paylaşım) | `abc_events`, `abc` kovası, `behavior_incidents` |
| Tanışma soruları | Tanı ve ilaç soruları ile sağlık yanıtı rızası `saglik-yanit-v1` **14 Kasım 2026'da kalktı** (eski yanıtlar silindi; yerine iki günlük davranış maddesi); kişi bazlı yanıtları panelde **yalnız sahip (owner)** gerekçeyle görür, toplamlar kimliksiz | aydinlatma-ebeveyn | `intake_answers`, `admin_intake` (owner), `admin_intake_summary` |
| Uzman daveti (e-posta, çocuk adı önerisi) | Uzmanın beyanı, ilk iletişimde aydınlatma, ticari ileti değil | sozlesme-uzman, aydinlatma-ebeveyn | `invite-email` |
| Uzmanla paylaşım | Açık rıza `uzman-paylasim-v1`, "uzmanı tanıyorum, veliyim" | acik-riza (paylaşım), kosullar-parentapp | `clinic_links.consent_version` |
| Uzman değişiminde kayıt aktarımı | Açık rıza `uzman-gecis-v1` + uzmanın önceden izni; kimlik gizleme | acik-riza (geçiş), sozlesme-uzman | `clinic_link_history` |
| Uzman notları, hedefler, takip planı (lansmanda bayrakla kapalı), seans kayıtları | Veri sorumlusu/işleyen rolleri, gizlilik, sona ermede silme; uzmanın kayıt tutma ve saklama yükümlülüğü uzmanda (çekirdek madde 7) | sozlesme-uzman, veri-isleme-eki | — |
| Ebeveyn eğitimi (uzman atar, ebeveyn yanıtlar; kaynak kütüphanesi) ve kısa ebeveyn dersleri (**lansmanda kapalı**, bayrak `parent_training`, kullanıcı kararı 23 Kasım 2026; yayımlanacak metinlerden çıkarıldı, açılırken `ek-ebeveyn-egitimi.md`'den yeni sürümle geri eklenir) | Moyo'nun içeriği genel bilgilendirmedir, mesleki değerlendirmenin yerini tutmaz; ebeveynin yanıtları uzmanla paylaşımın parçası (koruma ağı: açık rıza); içeriğe dayanan kararlardan Moyo sorumlu değildir | kosullar-parentapp, sozlesme-uzman, aydinlatma-ebeveyn | `parent_training_*` |
| Dışa aktarılan belgeler (rapor, ilerleme notu, CSV) | Alt satır: "Ailenin uygulamada bıraktığı kayıtların özetidir; tanı ya da değerlendirme değildir." (uygulandı 14 Kasım 2026) | sozlesme-uzman, uygulama içi metinler | `EXPORT_FOOTER` (Moyo Mercek) |
| Uzman belge incelemesi (**kullanılmıyor**, kullanıcı kararı 20 Kasım 2026: sistemden kaldırıldı, `clinician_verifications` durur, yeniden açılırsa önce metinler; herkese açık metinlerden çıktı) | Kimlik no içeren belge; yalnız inceleme; karar sonrası silme. Rozet 14 Kasım 2026'dan beri "Belge yükledi" (aileye "Uzman diploma belgesini yükledi", uzmana "Belge yüklendi: <meslek>"); Moyo doğrulama ya da yetki beyanı vermez; özellik lansmanda kapalı (bayrak `clinician_verification`) | aydinlatma-uzman, sozlesme-uzman, 45 §6.3 | `verify-doc` |
| Uzman karşılama anketi | Ürün geliştirme, kimliksiz toplam | aydinlatma-uzman | `admin_kpi_clinician_survey` |
| Ücret ve üyelik (7 Aralık 2026: Moyo Ebeveyn ücretsiz, deneme ve davet ödülü yok; Moyo Mercek ücretsiz plan 3 aile + Pro / Klinik, kilitli aile) | Ücretsiz plan sınırı, ücretli pakette otomatik yenileme, iptal, cayma istisnası, Apple satıcı; ileride Moyo Ebeveyn'de ücretli özellik gelirse önceden bildirim ve ayrı onay | kosullar-parentapp, sozlesme-uzman, uygulama içi metinler | RevenueCat |
| Bildirimler | İzin, içerikte hassas veri yok | uygulama içi metinler | `push-apns` |
| Kullanım ölçümü | Meşru menfaat; içerik yok; üçüncü taraf yok | gizlilik, aydinlatmalar | `track_session`, `track_events` |
| Yönetim paneli erişimi | Yetkili ekip erişimi, gerekçe, kayıt | gizlilik, hukuk_notlari 3I3 | `admin_audit` |
| Hesap silme | Silme hakkı, abonelik iptali uyarısı | gizlilik, uygulama içi metinler | `delete_account()` |
| KVKK başvurusu | md. 11, 13, 30 gün | kvkk-basvuru | `kvkk_requests` |
| Veri ihlali | md. 12/5, 72 saat | ihlal prosedürü (iç) | panel acil işlemleri |
| Saklama ve imha | Yönetmelik, periyodik imha | saklama-imha (iç), veri envanteri (46) | `retention_run` (gece, kuru başlar) + `retention_runs`; panel Hukuk › Saklama ve imha (öneri `kvkk_ops`, 2 Kasım 2026) |
| Moyo Mercek web, Moyo Ebeveyn web | Çerez/yerel depolama | cerez-clinicapp-web | — |
| Sosyal medya paylaşımı (Marketing → panel onayı → Zernio) | Reklam/sağlık iddiası, YZ etiketi, telif, hesap güvenliği, insan onayı | 45-pazarlama-kurallari §8 | `social`, `admin_social_check` |

## Yazım sırasında bulunan sorunlar (27 Ekim 2026; ürün ya da avukat kararı bekler)

| # | Sorun | Kimin işi |
|---|---|---|
| 1 | ~~ParentApp'te "Önceki uzmanın kayıtlarını da paylaş" seçeneği varsayılan açık~~ **Düzeltildi 27 Ekim 2026** (parent-app c33ebad): varsayılan kapalı. | ParentApp penceresi |
| 2 | Tanışma sorularında "çocuk bir uzmanla (psikolog vb.) çalışıyor mu" ve davranış sıklığı soruları (öfke nöbeti, endişe…) sağlık sorusu olarak işaretli değil; rızasız alınıyor. **Durum (14 Kasım 2026):** tanı ve ilaç soruları ile `saglik-yanit` rızası kalktı; kalan sorular (ve yeni iki günlük davranış maddesi) metinlerde "özel nitelikli veri içerebilecek kayıt" olarak korunuyor, ayrı rıza yok. Bu soruların md. 6 kapsamına girip girmediği avukata açık. **Kullanıcının konumu (20 Kasım 2026, A.2):** özel nitelik barındırmazlar, ebeveynin uygulamayı kullanma alışkanlığıdır; metinlerde konum cümlesi yazıldı, koruma ağı kaldı. md. 6 teyidi avukatta. | Avukat → Moyo Ebeveyn |
| 3 | `uzman-paylasim-v1` bugün yalnız uyarı + veli beyanını kayıt ediyor; taslak rıza cümlesi ve kısa aydınlatma eklendi. **Karar (kullanıcı, 20 Kasım 2026, C.12): v1 ile devam**; rıza metni (30 §1.1) ve Ebeveyn Aydınlatma Metni 5.3 aynı kapsama getirildi. v1 onaylarının yeterliliği avukata. | Avukat → Moyo Ebeveyn |
| 4 | Aile ya da çocuk silinince uzmanın o danışana ait notları ve hedefleri de siliniyor; uzmanın kayıt saklama yükümlülüğüyle çatışabilir. **Karar (kullanıcı, 20 Kasım 2026, B.8): sorun değil**; uzmana kayıtta en baştan söylenir (`50` §1.2, `22` 6.4-a, Ek-3), yükümlülük uzmanda, rapor ve CSV'yi uzman indirir. Moyo Mercek kayıt ekranındaki satır Moyo Mercek penceresinde yapılır. | Moyo Mercek (ekran) |
| 5 | Tek bir çocuk profilini ya da yalnız oyun kaydını silmenin yolu yok (KVKK md. 7, Apple 5.1.1(v)). | Avukat → ParentApp/GameApp |
| 6 | `CANLIYA_ALMA.md` 4'te ParentApp için Sentry/PostHog planı var; eklenirse "üçüncü taraf analiz yok" cümleleri, aydınlatmalar ve alt işleyenler değişir. **Karar (kullanıcı, 20 Kasım 2026): lansmanda üçüncü taraf hata/analiz aracı yok;** "üçüncü taraf analiz yok" cümleleri kalır. İleride eklenirse önce metinler. | Kullanıcı kararı |
| 7 | ~~Tanı/ilaç yanıtlarının uygulamada somut amacı yazılı değil (KVKK md. 4 amaçla sınırlılık); kullanılmıyorsa soru kaldırılmalı.~~ **Çözüldü 14 Kasım 2026** (kullanıcı kararı, `hukuk_notlari.md` M.1): sorular kaldırıldı, eski yanıtlar silindi (`migrations/20261114200000_intake_observation_owner.sql`). | — |
| 8 | ~~Ön kontrolün kendiliğinden reddettiği belge başvurularına itiraz yolu yok (md. 11/1-g).~~ **Kapandı (kullanıcı, 20 Kasım 2026):** belge yükleme sistemden kaldırıldı. | — |
| 9 | ClinicApp üyeliği bitince erişim tümüyle kapanıyor ve veri süresiz kalıyor. **Karar (kullanıcı, 20 Kasım 2026, 5l): süresiz tutulur** (erişim kapanır, üyelik yenilenince açılır); `22` 10.7 ve 14.4, `23` 13.2, `42` satır 9a buna göre. | Avukat teyidi |
| 10 | Uzmanlar için toplu dışa aktarma ve KVKK "kopya" talebi için veri dışa aktarma yok (bugün yalnız yazdırılabilir rapor). | ortak + uygulamalar |
| 11 | `akislar.md` 1.1 ve 2'de kod süresi "24 saat" yazıyor; sistem 15 dakika. | ortak (belge düzeltmesi) |
| 12 | ~~ClinicApp ödeme yolları (iyzico)~~ **Geri alındı (27 Ekim 2026, kullanıcı):** Klinik penceresinin "web'de iyzico metinlerde yok" bulgusu hatalıydı. Karar (22 Ekim 2026, `DURUM.md`): ClinicApp üyeliği yalnız iPhone/iPad'den App Store ile, RevenueCat üzerinden alınır; web'de satış yok, iyzico kullanılmaz (`clinic-billing`'deki iyzico kodu ileride kendi sisteme geçiş için durur, yayınlanmaz). Metinler o karara döndürüldü (ortak#78'deki iyzico eklemeleri geri alındı; deneme süresi 7 gün düzeltmesi korundu). | — |
| 13 | Tanışma sorularında yalnız sağlık sorularında "söylemek istemiyorum" var; Joon'da olduğu gibi **bütün** sorular atlanabilir olmalı (KVKK md. 4 ölçülülük; `03-joon-karsilastirma.md` J2). Yanıtların neyi değiştirdiği aydınlatmada somut yazılmalı (J3). **Durum (14 Kasım 2026):** sağlık soruları kalktı, "söylemek istemiyorum" seçeneği olan soru kalmadı; kalan soruların atlanabilir olması ve J3 açık. **Karar (kullanıcı, 20 Kasım 2026): Moyo Ebeveyn tanışma sorularının hepsi "Geç" ile atlanabilir** (Moyo penceresi uygular). Kalan: yanıtların neyi değiştirdiği aydınlatmada somut (J3). | Moyo Ebeveyn (ürün) |
| 14 | **SMS doğrulama** (bayrak `parent_sms_verify`, ParentApp, varsayılan kapalı; 28 Ekim 2026): açılırsa ebeveynin **telefon numarası** işlenir ve SMS, Supabase Auth'un SMS sağlayıcısı üzerinden gider. Açmadan önce: aydınlatma (ebeveyn) ve gizlilik politikasına telefon numarası + amaç (hesap güvenliği), alt işleyen listesine SMS sağlayıcısı (ad, konum, yurt dışı aktarım), saklama süresi. SMS ticari ileti değildir (hizmet/doğrulama). **20 Kasım 2026 (kullanıcı, D.16):** sözleşmelerde (20 16.10, 22 17) "SMS doğrulaması bugün yok; açılırsa ayrıca bilgilendirilir" ve tanıtım iletisi izninin ayrı anahtar olduğu yazıldı. | Kullanıcı kararı + hukuk metni güncellemesi |
| 15 | **(Kapandı, 7 Aralık 2026: aile davet ödülü programı kapandı, `billing.referral = false`; `kosullar-parentapp` 8.10 kaldırıldı.) Hediye kartı / misafir geçişi → Aile davet et** (öneri `guest_pass`, ParentApp, 28 Ekim 2026; 3 Kasım 2026: davet edilen 14 gün, davet eden ödeme olunca 1 ay, yılda en çok 12; `hukuk_notlari` J3): bir ailenin oluşturduğu kodla başka bir aile uzatılmış deneme alır. Kullanım koşullarına kısa madde: kart paraya çevrilemez, satılamaz, son kullanma tarihi, kötüye kullanımda iptal; kartı kullanan ailenin kimliği oluşturan aileye gösterilmiyor (bildirimde yalnız "bir aile kullandı"; ParentApp, 28 Ekim) — bu yüzden ek aydınlatma gerekmiyor; gösterilmeye başlanırsa eklenmeli. Deneme süresi ailenin `trial_days`'iyle değişebilir: ~~koşullardaki "7 gün deneme" cümlesi "en az 7 gün" olarak düzeltilmeli.~~ **Durum (20 Kasım 2026):** deneme 14 gün, davet koduyla katılan aile 21 gün (kullanıcı kararı 18 Kasım 2026, `migrations/20261118200000_parent_trial_14.sql` uygulandı 19 Kasım 2026; `hukuk_notlari.md` O); metinler bu güncellemede 14 / 21 güne çekildi (`00` §1, `45` 1.5, `50` §7; koşullar `20` madde 8.2). Koşullardaki kısa kart maddesi (yukarıda) yerinde kalır. | Hukuk metni |
| 16 | **ClinicApp karşılama anketi zorunlu oldu** (28 Ekim 2026, kullanıcı kararı): uzman aydınlatma metni anketi "isteğe bağlı" ve meşru menfaate dayalı yazıyor. Ya her soruya "söylemek istemiyorum / diğer" seçeneği eklenmeli (öneri), ya da aydınlatma "zorunlu" olarak düzeltilip her sorunun amacı somut yazılmalı (KVKK md. 4 ölçülülük). **Karar (kullanıcı, 20 Kasım 2026): anket sayfalarının köşesinde küçük bir "Geç" düğmesi** (Moyo Mercek penceresi uygular); aydınlatmadaki "isteğe bağlı" böylece doğru olur, metin değişmez. | Kullanıcı kararı → ClinicApp + hukuk |

## Canlıdan önce yapılacaklar (hukuk)

1. Avukatla bu klasör + `sozlesme/hukuk_notlari.md` 5. bölüm (sorular) gözden geçirilir; yer tutucular doldurulur: `[ALAN ADI]` = `moyoapp.com.tr` ve `[SUPABASE BÖLGESİ]` = Frankfurt 10 Kasım 2026'da dolduruldu; kalan `[AD SOYAD]` (eski `[ŞİRKET UNVANI]`; işletmeci gerçek kişi: kullanıcı kararı 10 Kasım 2026, şirket kurulmayacak; yayımlanacak ad ve adres lansmandan önceki son iş, `hukuk_notlari.md` soru 28 ve M 8–9), `[ADRES]`, `[MERSİS/VKN]`, `[KEP ADRESİ]`, `[SÜRE]`, `[TARİH]`.
2. VERBİS (kullanıcı görüşü: gerekmez; gerçek kişi, ana faaliyet özel nitelikli veri işleme değil; avukat teyidi), yurt dışı aktarım (kullanıcı görüşü: Kurul bildirimi gerekmez; md. 9 standart sözleşme bildirimi avukatta), saklama süreleri (kullanıcı 20 Kasım 2026'da önerileri onayladı; `[SÜRE]` kalanlar `42` avukata not 1'de).
3. Onaylanan metinler panelden yayımlanır; mağaza sayfalarına `gizlilik` adresi girilir.
4. Uygulamalarda: kayıt/yeniden onay ekranı, Ayarlar › Yasal metinler, KVKK başvurusu, hesap silme uyarıları (`50-uygulama-ici-metinler.md`).
