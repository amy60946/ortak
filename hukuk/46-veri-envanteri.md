# Kişisel Veri Envanteri
| Anahtar | iç belge | Sürüm | v1 | Durum | TASLAK — avukat onayı bekler |
| Nerede | İşletme içi. VERBİS kaydı gerekirse kayıt bu tablodan doldurulur (veri kategorisi, amaç, hukuki sebep, kişi grubu, alıcı grubu, yurt dışı aktarım, süre, tedbir) | Dayanak | KVKK md. 4, 5, 6, 8, 9, 10, 12, 16; Veri Sorumluları Sicili Hakkında Yönetmelik; benzeri GDPR md. 30 (işleme faaliyetleri kaydı) |

> İç not — 20 Kasım 2026: 14 Kasım kararları, çekirdek maddeler, Moyo adları, deneme 14 gün (sürüm v1 kaldı). Ürün adları: Moyo Ebeveyn (ParentApp), Moyo Oyun (GameApp / Pofi Adası), Moyo Mercek (ClinicApp). Veri sorumlusu gerçek kişi `[AD SOYAD]` (`00-olgular.md` §1). Terim: "özel nitelikli veri içerebilecek kayıtlar" (`hukuk_notlari.md` M.2); kesin "sağlık verisi" nitelendirmesi yapılmaz.
> 20 Kasım 2026 (ikinci tur): kullanıcının konumu (A.2): kayıtlar ebeveynin uygulamayı kullanma alışkanlığına ilişkin kendi girdiği takip kayıtlarıdır, Moyo özel nitelikli veri istemez; K6/K7 başlıklarındaki terim koruma ağını (ek koruma, uzmanla paylaşımda açık rıza) gösterdiği için kaldı. K7 veri sorumlusu kararı (A.4) ve K9 (belge yükleme kullanılmıyor, B.7) işlendi; saklama süreleri `42`'de dolduruldu. Tablo listesi değişmedi.
> 7 Aralık 2026: ücretsiz planlar (`migrations/20261201120000_free_plans.sql`): K11 ve `guest_passes`, `referral_rewards`, `trial_history` satırları. 8 Aralık 2026: K11'den e-posta özeti çıktı (kayıt tutulmuyor).
> 12 Aralık 2026: Android sürümü için Google (G) alıcısı, tanıtım sitesi ziyaretçisi (Z) ve K16 tanıtım sitesi ölçümü eklendi (değişiklik listesi hukuk/surumler/degisiklikler-2026-12-12/46-veri-envanteri.md). Sürüm v1 kaldı.
> 14 Aralık 2026: Expo yolu kaldırıldı (`supabase/proposed/20261214120000_push_without_expo.sql`); X alıcısı çıktı (değişiklik listesi hukuk/surumler/degisiklikler-2026-12-14/). Sürüm v1 kaldı.
> 28 Aralık 2026: son hizalama (rapor 2026-12-28): "Verimi indir" ekranı iki uygulamada da yok (T2); K7'den takip planı, ders ve ebeveyn eğitimi (Açık Rıza Metinleri 1.1 ile aynı kapsam); K9 ve `clinician_verifications`: belge yükleme Moyo Mercek'ten koddan çıktı; takvim ve oda tablolarına "kullanılmıyor" notu.
> 28 Aralık 2026 (üçüncü tur): K13'e iki adımlı doğrulama kayıtları ve uzman erişim kaydı; 2. bölüm tedbirleri; Ek A'ya `account_mfa_recovery`, `clinic_access_log`, `clinic_open_grants` (Oguz, son rapor Karar 4; `sozlesme/uzman-guvenligi.md`; öneri SQL'leri uygulanmadı). Tanışmadaki rızaya bağlı sorular ilk mağaza sürümünde yok (Oguz, 28 Aralık 2026: mağaza etiketine Sağlık eklenmez; sıklık soruları sonraki sürümde `tanisma-yanitlari-v2` ile gelir, taslak `hukuk/taslak-tanisma-yanitlari-v2.md`; "hangi uzmanla çalışıyor" sorusu kalıcı olarak kalktı).

## Kısaca

- Sistemde kişisel veri tutan **her tablo** aşağıdaki kategorilerden (K1–K15) birine bağlıdır (Ek A). Yeni tablo eklenince bu dosyaya satır eklenmezse `supabase/test/run.sh` hata verir (`tools/veri_envanteri_kontrol.py`).
- Saklama süreleri ve imha yöntemi ayrı belgede: `42-saklama-imha-politikasi.md` (§4 satır numaraları). Alıcıların ayrıntısı: `41-alt-isleyenler.md`. Olgular: `00-olgular.md`.
- Köşeli parantezli alanlar avukat ve kullanıcı kararıyla dolar (hukuki sebep "avukat" yazan satırlar). Supabase bölgesi 10 Kasım 2026'da dolduruldu: Frankfurt, Almanya (`hukuk_notlari.md` soru 29).
- Hazırlanış: 2 Kasım 2026, şemadan (göçler + öneriler) üretildi; olgu değişirse önce `00-olgular.md`, sonra burası.

## 1. Kategoriler

Kişi grupları: **E** ebeveyn · **Ç** çocuk · **U** uzman · **D** davet edilen ebeveyn (henüz hesabı yok) · **T** ekip (yönetim paneli) · **Z** tanıtım sitesi ziyaretçisi.
Alıcılar (hepsinde Supabase, `41` satır 1): **A** Apple (abonelik, anlık bildirim metni) · **R** RevenueCat · **M** Resend (e-posta) · **C** Cloudflare (panel, web sürümleri, tanıtım siteleri) · **G** Google (yalnız Android sürümünde: bildirim, Moyo Mercek için Google Play Faturalandırma) · **GA** Google Analytics ve **MP** Meta Platforms (yalnız tanıtım siteleri, yalnız çerez onayıyla; şu an yüklenmez) · **Uz** ebeveynin açık rızasıyla paylaştığı uzman.
Yurt dışı: Supabase Frankfurt, Almanya (AB; Türkiye dışı); A, R, M, G ABD (ve/veya AB); GA ABD; MP İrlanda / ABD; C küresel. KVKK md. 9 (standart sözleşme + Kurul'a bildirim): sağlayıcı sağlayıcı takip `48-yurt-disi-aktarim-takibi.md`.

| # | Kategori | Kişi | Veri | Amaç | Hukuki sebep (öneri) | Alıcı | Saklama (`42` §4) |
|---|---|---|---|---|---|---|---|
| K1 | Kimlik ve iletişim | E, U, T | ad, takma ad, simge, e-posta, şifre özeti (yalnız kimlik sağlayıcıda), unvan; Google ya da Apple ile girişte sağlayıcı hesap kimliği, Google profil fotoğrafı adresi (kullanılmaz), Apple gizli iletme adresi (auth.identities; 23 Aralık 2026, akislar 33) | Hesap açma, giriş, iletişim | md. 5/2-c sözleşmenin kurulması ve ifası | M, C | 1, 8 |
| K2 | Aile ve çocuk profili | E, Ç | aile adı, çocuğun adı/takma adı, simgesi, isteğe bağlı cinsiyet ve doğum günü, yaş grubu, aile/çocuk kodları, cihaz bağlantısı | Ailenin ve çocuğun uygulamayı kullanması | md. 5/2-c; veli beyanı (çocuk verisi veliden) | Uz (rızayla), C | 2 |
| K3 | Rutin ve adım, onay, ödül, sanal değer | E, Ç | rutinler ve adımlar (`tasks`; oyunda "macera"), tekrarlar, "Yaptım", onay/ret ve notu, ödüller, istekler, coin ve Güneş Taşı defterleri, haftalık hedef, ebeveynin ders kayıtları (başladığı/öğrendiği ders, uygulama günleri) | Ürünün temel işlevi | md. 5/2-c | Uz (rızayla), C | 2 |
| K4 | Oyun kaydı | Ç | seviye, XP, eşyalar, ada düzeni | Oyunun sürmesi, cihaz değişince geri yükleme | md. 5/2-c | — | 2, 30 |
| K5 | Aile içi iletişim içeriği | E, Ç | mesaj yazısı, fotoğraf, sesli mesaj, çıkartma, okundu | Ebeveyn ile çocuk arasında mesajlaşma | md. 5/2-c | — | 3 |
| K6 | Davranış kayıtları ve davranış olayları (özel nitelikli veri içerebilecek kayıtlar) | E, Ç | davranış kaydı: öncül–davranış–sonuç, şiddet, ses kaydı, zaman; davranış olayı (uzmanın hedef davranışına ebeveynin bildirimi): zaman, sayı/süre, öncesi–sonrası, denenen strateji, çocuğun tepkisi (1–5, ebeveyn gözlemi) | Ebeveynin gözlem günlüğü; rızayla uzmanla paylaşım | md. 5/2-c; uzmanla paylaşım **açık rıza** `uzman-paylasim-v1`; kayıt md. 6 kapsamına girerse ebeveynin kendi kaydının dayanağı avukatta (`hukuk_notlari.md`) | Uz (rızayla) | 4 (davranış kaydı), 9 (davranış olayı) |
| K7 | Uzmanla paylaşım ve uzmanın aile kayıtları (özel nitelikli veri içerebilecek kayıtlar) | Ç, E, U | paylaşım ve rıza sürümü, uzman notları (aile görmez), hedefler, değerlendirmeler, rutin ve adım önerileri, hedef davranışlar ve stratejiler, seans randevuları ve seans kayıtları (psikolog/terapistle randevunun varlığı özel nitelikli veri içerebilir, md. 6), uzmanın elle yazdığı seans ücreti (aileye gösterilen randevuda aile de görür; `20261123200000`, uygulandı 24 Kasım 2026), uzmanın sistem içinden aileye gönderdiği raporlar (ailenin arşivinde; `20261123100000`, uygulandı) | Uzmanın aileyle çalışması | Paylaşım: **açık rıza** `uzman-paylasim-v1`, geçiş `uzman-gecis-v1`; uzman kayıtlarında veri sorumlusu uzman (klinik), Moyo veri işleyen (kullanıcı kararı 20 Kasım 2026; avukat teyidi) | Uz, C | 7, 9, 9a |
| K8 | Klinik, ekip ve davet | U, D | klinik adı, ekip rolü, koltuk; davette ebeveyn adı/e-postası, çocuğun adı ve yaş grubu, davet kanalı; uzmanın rutin ve şablon kütüphanesi | Klinik hesabı ve aile daveti | md. 5/2-c (uzman); D için uzmanın beyanı + md. 5/2-f — avukat | M (davet e-postası) | 8, 10 |
| K9 | Mesleki belge incelemesi (**belge yükleme 27 Aralık 2026'da Moyo Mercek'ten koddan çıktı**; `clinician_verifications` tablosu durur, yeniden açılırsa önce metinler) | U | belge dosyası (karar anında silinir), özet (üniversite, bölüm, derece, yıl), barkod, BACB no, karar | Rozet: ailelere "Uzman diploma belgesini yükledi", uzmana "Belge yüklendi: <meslek>" (Moyo doğrulama ya da yetki beyanı vermez; özellik lansmanda kapalı, bayrak `clinician_verification`) | md. 5/2-c (uzmanın talebi); T.C. kimlik no saklanmaz | — | 11, 12 |
| K10 | Uzman karşılama anketi | U | meslek, zorluklar, yararlı özellikler, geliş nedeni | Ürün geliştirme | md. 5/2-f meşru menfaat (20 Kasım 2026'dan beri her adımda "Geç" var, `hukuk_notlari.md` P.6) | — | 13 |
| K11 | Abonelik ve ödeme | E, U | plan, durum, bitiş, mağaza işlem kimliği, ödeme olayları | Aboneliğin yürütülmesi | md. 5/2-c; vergi kaydı md. 5/2-ç | A, R, G (Android sürümünde) | 14, 15 |
| K12 | Kullanım, cihaz ve bildirim | E, Ç, U | uygulama açma günleri, oturum sayısı, sürüm, platform, ekran/olay adları (içerik yok), bildirim jetonu, uygulama içi bildirimler | Hizmetin işletilmesi, ürün ölçümü, bildirim gönderimi | md. 5/2-f meşru menfaat (üçüncü taraf analiz yok); bildirim md. 5/2-c | A, G (Android sürümünde; bildirim jetonu ve metni) | 18, 19, 20 |
| K13 | Güvenlik ve ekip işlemleri | E, Ç, U, T | kod denemeleri, ekip rolü, ekip işlemleri denetim kaydı (gerekçe, önce/sonra), kişiye özel ayar istisnaları; isteğe bağlı iki adımlı doğrulama (doğrulama uygulaması kaydı kimlik doğrulama hizmetinde; kurtarma kodu yok); uzman erişim kaydı (uzmanın çocuk dosyasını açması, dışa aktarması, değiştirmesi; içerik yok) | Kötüye kullanımı önleme, hesap verebilirlik; 5651 trafik kaydı (`traffic_log`) | md. 5/2-f; md. 12 (güvenlik); trafik kaydı md. 5/2-ç | C | 17, 17a, 22 |
| K14 | Hukuki işlemler | E, U, (Ç veli eliyle) | yasal metin onay kaydı (rastgele kimlikle), KVKK başvuruları (yanıt e-postası dahil) | İspat, başvuruların yanıtlanması | md. 5/2-ç hukuki yükümlülük; md. 5/2-e hakkın tesisi | C | 23, 24 |
| K15 | Destek talepleri | E, U (formda yetişkin beyanıyla), `destek@`'e yazan herkes | e-posta, isteğe bağlı ad, uygulama, konu, mesaj, ekibin iç notu; destek kutusu önerisiyle (`migrations/20261122100000_support_inbox.sql`, uygulanınca): `destek@`'e gelen e-postanın gönderen adı ve adresi, konu satırı, düz metni (en çok 20 000 karakter), Message-ID'si, gönderen doğrulama sonucu (SPF/DKIM/DMARC), eklerin yalnız adı, boyutu ve türü (ek içeriği saklanmaz), ekibin yanıtları ve otomatik "alındı" yanıtı | Talebin yanıtlanması | md. 5/2-c (kullanıcıysa) / md. 5/2-f; KVKK başvurusu niteliğindeyse md. 5/2-ç | C (form sayfası; gelen e-posta Email Routing ve panelin Worker'ından geçer), M (yanıtlar ve otomatik yanıt; ekibe giden uyarıda içerik yok) | 25 |
| K16 | Tanıtım sitesi ölçümü | Z | yalnız çerez onayı verilirse: `_ga` çerezi ve sayfa görüntüleme bilgisi (Google Analytics; reklam pikseli yok, 29 Aralık 2026). Onay seçimi ziyaretçinin tarayıcısında kalır, bize gelmez | Ziyaret ölçümü | md. 5/1 açık rıza (çerez onayı); yurt dışı aktarım dayanağı avukatta (A2) | GA | çerez süreleri `47` |
| — | Kişisel veri içermeyenler | — | katalog ve ayarlar, anonim günlük kullanım toplamları, imha kaydı (yalnız sayı), hata kaydı ve cihazdaki gönderim kuyruğu (Moyo: `app-errors`, en çok 20 satır ve 7 gün, bayrak kapanınca silinir, parent-app PR 138; Moyo Mercek: `clinic.errors.v1`, web'de tarayıcının yerel deposunda, clinic-app PR 184; ikisi de çerez politikası 3.1/3.2 ve 4.3; sunucuda `app_errors` 90 gün, ortak PR 492) | İşletme | — | — | 27 |

## 2. Teknik ve idari tedbirler (md. 12)

Satır düzeyi güvenlik (herkes yalnız kendi ailesini/kliniğini görür; her yeni tabloda zorunlu ve testli), girişsiz rolün hiçbir işleve erişememesi (`test_security.sql`), TLS, özel dosya kovaları ve kısa süreli imzalı bağlantı, ekip panelinde iki adımlı doğrulama + rol + gerekçe + silinemez denetim kaydı, Moyo Ebeveyn ve Moyo Mercek'te isteğe bağlı iki adımlı doğrulama (kural sunucuda), Moyo Mercek'te ekran kilidi, uzmanın çocuk kayıtlarına erişiminin silinemez kaydı (öneri SQL'leri uygulanmadı; `sozlesme/uzman-guvenligi.md`), panelden dışa aktarmanın gerekçeyle kayda geçmesi, zamanlanmış imha işi ve imha kaydı, sistem sağlığı izleme ve alarm (`sozlesme/admin.md`), veri ihlali prosedürü (`43`), şifre/anahtarın depo dışında tutulması.

## 3. İlgili kişinin hakları (md. 11)

"Verimi indir" (`my_data_export`) sunucuda hazır; ekranı bugün iki uygulamada da yok. Kopya, başvuru üzerine panelden destek rolüyle (`admin_user_export`) verilir: hesabın ve velisi olunan çocukların kayıtları; diğer ebeveynin yazdıkları ayıklanır. Silme: uygulama içi "Hesabımı sil". Başvuru: `44-kvkk-basvuru-usulu.md`.

## Ek A. Tablo → kategori

Denetim: `tools/veri_envanteri_kontrol.py` göçlerdeki ve önerilerdeki her `create table public.<ad>` için bu tabloda satır arar.

| Tablo | Kategori | Not |
|---|---|---|
| `profiles` | K1 | ebeveyn profili (auth.users: e-posta, şifre özeti, son giriş) |
| `clinicians` | K1 | uzman adı, unvanı, rolü |
| `admin_users` | K13 | ekip rolü |
| `families` | K2 | |
| `children` | K2 | `user_id`: çocuk cihazının anonim oturumu |
| `invite_codes` | K2 | 15 dakikalık aile/çocuk kodları |
| `review_child_codes` | K2 | App Review için kalıcı inceleme kodu (yalnız inceleme ailesinin çocuğu; kullanım sayısı + son kullanım; SQL Editor'den açılır/kapanır) |
| `child_goal_settings` | K3 | |
| `tasks` | K3 | rutin ve adımlar (aile ve uzman arayüzünde "rutin / adım", oyunda "macera"); panel analizi rutin adını veritabanında kalıp eşleşmesiyle konuya çevirir (`analysis_topic`), ad dışarı çıkmaz; davranış yazısı yalnız `davranis-konu-v1` açık rızası olan ebeveynin kayıtlarında çevrilir (Açık Rıza Metinleri 5; hukuk_notlari AD) |
| `task_assignments` | K3 | |
| `task_boosts` | K3 | |
| `completions` | K3 | ebeveyn notu ve ret nedeni |
| `completion_events` | K3 | tamamlama iz kaydı (`migrations/20261130100000_completion_events.sql`, uygulandı 1 Aralık 2026): durum değişimi (olay adı, eski / yeni durum), kimin yaptığı yalnız rol olarak (çocuk / ebeveyn / sistem; kişi kimliği yok), "Yapamam" nedeni (dört sabit seçenek), gün ve zaman; serbest metin yok. Rızayla bağlı uzman okur (`completions` ile aynı koşul). Saklama `42` satır 2 (aile ya da çocuk silinince zincirleme silinir); fark: adım silinince tamamlamalar silinir, olay izi adım bağı boşalarak kalır. KVKK dökümüne (`data_export_of`) eklenmedi: ayrı öneri gerekir; KVKK dökümünde `adim_gecmisi` (`20261201140000`) |
| `weekly_goal_claims` | K3 | |
| `rewards` | K3 | |
| `reward_requests` | K3 | |
| `coin_ledger` | K3 | |
| `sun_stone_ledger` | K3 | taş düşürme nedeni (`note`) |
| `saved_templates` | K3 | ailenin kaydettiği görev şablonları |
| `game_saves` | K4 | |
| `messages` | K5 | medya `mail` kovasında |
| `abc_events` | K6 | ses `abc` kovasında; isteğe bağlı uzman hedefi (`goal_id`, 3 Kasım 2026) |
| `intake_answers` | K2, K6 | tanışma yanıtları (aile ve çocuk; hazır seçenek anahtarları, serbest metin yok): hedefler, düzen, çalışılan uzmanlar, haftalık gözlem soruları (günlük davranış maddeleri dahil); özel nitelikli veri içerebilir. Tanı/ilaç soruları ve açık rıza `saglik-yanit-v1` 14 Kasım 2026'da kalktı, var olan yanıtlar silindi; `consent_version` sütunu doldurulmuyor. Kişi bazlı yanıtları panelde yalnız owner görür (`admin_intake`), toplamlar kimliksiz |
| `intake_consents` | K14 | tanışmadaki dokuz sorunun açık rıza defteri: ebeveyn, çocuk, onay / geri alma, zaman, gösterilen metnin sürümü, platform; hesapla ya da çocukla birlikte silinir; geri alınca dokuz yanıt (`intake_answers`) silinir; `20261224200000_intake_consent.sql`, uygulandı 25 Aralık 2026; **28 Aralık 2026: ilk sürümde kullanılmıyor** (sorular sorulmaz; sıklık soruları sonraki sürümde `tanisma-yanitlari-v2` ile, uzman sorusu kalıcı olarak kalktı) |
| `parent_assignments` | K3 | ebeveynin kendi görevleri (kime, zorluk) |
| `parent_completions` | K3 | ebeveynin "Yaptım" işaretleri |
| `parent_stone_ledger` | K3 | ebeveynin Güneş Taşı defteri (görev, hediye, ders uygulaması) |
| `parent_lessons` | — | ebeveyn eğitimi ders kataloğu (sistem içeriği) |
| `parent_lesson_progress` | K3 | ebeveynin başladığı / öğrendiği dersler, ilk açılış; uzmanın önerdiği derste K7 (öneriden sonrası, rızayla) |
| `parent_lesson_practice` | K3 | ebeveynin "Bugün uyguladım" günleri; uzmanın önerdiği derste öneriden sonraki günler K7 (rızayla) |
| `parent_lesson_assignments` | K7 | uzmanın aileye önerdiği ders ve kısa notu |
| `child_gifts` | K3 | ebeveynin çocuğa hediyesi (eşya, kısa not, gönderenin adı) |
| `gift_items` | — | hediye kataloğu (fiyat, sıra) |
| `guest_passes` | K11 | aile davet kodu (önce hediye kartı): kod, davet eden ve kullanan aile, tarihler, ödül işareti (program 7 Aralık 2026'da kapandı, `billing.referral = false`; yeni kayıt oluşmaz, var olanlar durur) |
| `referral_rewards` | K11 | davet ödülü: davet eden aile, kod, durum, ücretsiz süre sonu, Apple teklif kodu (davet edilenin kimliği yok; program 7 Aralık 2026'da kapandı) |
| `clinic_links` | K7 | rıza sürümü ve zamanı |
| `clinic_link_access` | K7 | |
| `clinic_link_history` | K7 | |
| `clinic_link_labels` | K7 | uzmanın etiketleri |
| `clinic_notes` | K7 | aile görmez |
| `clinic_goals` | K7 | |
| `goal_ratings` | K7 | |
| `clinic_task_suggestions` | K7 | |
| `care_modules` | K7 | takip planı modülleri |
| `care_module_goals` | K7 | |
| `care_module_logs` | K7 | ebeveynin ev programı kayıtları |
| `parent_trainings` | K7 | uzmanın ebeveyne verdiği eğitim (9 Kasım 2026 önerisi; ebeveyn adı, ustalık ölçütü); aile ve çocuk kimliği (`family_id`, `child_id`) ve `detached_at`: paylaşım ya da klinik silinince aileye açılmış eğitim ailenin salt okunur kopyası olur, ölçüt ve uzman alanları silinir (öneri `20261120200000`, karar 3A; saklama `42` satır 9) |
| `parent_training_modules` | K7 | ebeveynin modül tamamlaması, test yanıtları ve açık uçlu yanıtları (çocuğuna dair metin olabilir) |
| `parent_training_tasks` | K7 | uzmanın yazdığı uygulama görevi |
| `parent_training_logs` | K7 | ebeveynin uygulama kaydı ve düşüncesi |
| `parent_training_todos` | K7 | hızlı yapılacaklar, ebeveynin işareti |
| `parent_training_data` | K7 | uzmanın gözlem verisi (aile görmez; paylaşım ya da klinik silinince silinir) |
| `clinic_target_behaviors` | K7 | uzmanın tanımladığı hedef davranış ve stratejiler (9 Kasım 2026 önerisi); kayıt türleri `log_types` (sıklık / ABC / süre, çoklu seçim; `20261123100000`, uygulandı) |
| `behavior_incidents` | K6 | ebeveynin bildirdiği davranış olayı: zaman, süre/sayı, öncesi-sonrası, strateji, çocuğun tepkisi (özel nitelikli veri içerebilir; paylaşım kaydına bağlı, saklama `42` satır 9); `behavior_title` hedef davranışın adı; paylaşım ya da klinik silinince olay ailede kalır, `link_id` boşalır (öneri `20261120200000`, karar 3A); `log_types` bildirim anındaki kayıt türlerinin kopyası (`20261123100000`, uygulandı) |
| `behavior_none_days` | K6 | "bugün olmadı": ebeveynin bir hedef davranışın o gün hiç olmadığını işaretlediği gün (davranış, gün, işaretleyen; `migrations/20261202110000`, uygulandı 2 Aralık 2026); aynı gün olay bildirilince kalkar; ailenin kaydı: paylaşım, klinik ya da hedef davranış silinince bağ boşalır, satır davranışın adıyla (`behavior_title`) ailede kalır (karar 3A), aile ya da çocuk silinince silinir; KVKK dökümünde `davranis_olmayan_gunler` |
| `clinic_behavior_phases` | K7 | uzmanın hedef davranışta işaretlediği müdahale / değişiklik başlangıcı: gün, ad, isteğe bağlı rutin adımı (`migrations/20261202110000`, uygulandı 2 Aralık 2026); aile görmez; hedef davranış silinince silinir |
| `clinic_report_targets` | K7 | uzmanın rapordaki konu (hedef davranış, rutin ya da tek adım) için yazdığı sayısal hedef: değer, art arda hafta, bakılacak gün (`migrations/20261222180000`, uygulandı 23 Aralık 2026); aile görmez; hedef davranış ya da paylaşım silinince silinir |
| `clinic_sessions` | K7 | seans randevusu (tarih, saat, tür, yer, durum, ailenin yanıtı, iptal eden `cancelled_by` klinik / aile — `20261201100000`); aile yalnız "aileye göster" açıkken tarih/saat/yer görür; `fee` uzmanın elle yazdığı seans ücreti (TL; yalnız klinik, aileye hiçbir yoldan gitmez; ödeme / tahsilat yok; `20261123100000`, uygulandı) |
| `clinic_shared_reports` | K7 | uzmanın sistem içinden aileye gönderdiği rapor (`20261123100000`, uygulandı, kullanıcı kararı 23 Kasım 2026): başlık, dönem, gönderen uzmanın ad + unvan kopyası, içerik (raporun metni ve tabloları: ailenin kayıtlarından derlenen özet, çocuğun ebeveynin girdiği adı), ilk açılış zamanı. Aile, çocuk ve paylaşım kimliği. Ailenin arşivinde kalır: paylaşım bitse, paylaşım kaydı ya da klinik silinse de (`link_id`, `clinic_id` boşalır); aile ya da çocuk silinince silinir. Uzman paylaşım ona görünürken yalnız listeyi (başlık, dönem, açıldı mı) görür, içeriği okumaz. Saklama: `42`'de satır yok (öneri: satır 9'un aile kopyası gibi, aile / çocuk silinene kadar; avukat). KVKK dökümüne (`data_export_of`) henüz girmiyor (aile uygulamada okur; ekleme kararı avukatta, `hukuk_notlari.md` S) |
| `clinic_session_records` | K7 | seans kaydı: katılanlar, gözlem, çalışılan, sonraki adım, gündem; aile görmez; `note_to_family` (`migrations/20261201100000_session_changes.sql`, uygulandı 1 Aralık 2026): uzmanın aileye yazdığı ayrı seans notu, aile `family_sessions` ile okur |
| `suggestion_decision_queue` | K7 | ebeveynin öneri kararının uzmana toplu bildirim için kısa sırası (öneri kimliği, karar, adım adı, rutin adı); bildirim gidince (en geç ~2 dakika) silinir; kimse okuyamaz (`migrations/20261201110000_grouped_notifications.sql`, uygulandı 1 Aralık 2026) |
| `clinic_session_requests` | K7 | ebeveynin seans için yeni gün / saat önerisi (en çok 3 gün, günün bölümü ya da saat, ebeveynin notu ≤ 300), uzmanın yanıtı ve notu, durum; klinik tablodan, aile `family_sessions` ile son öneriyi okur; seans silinince silinir (`migrations/20261201100000_session_changes.sql`, uygulandı 1 Aralık 2026) |
| `clinic_session_packages` | K7 | seans paketi (seans sayısı; ödeme yok) |
| `clinic_waitlist` | K7 | bekleme listesi ve uygun gün notu |
| `clinic_external_events` | K7 | uzmanın dış takviminden okunan etkinlik (başlık, saat); yalnız uzmanın kendisi görür (27 Aralık 2026'dan beri uygulamalarda kullanılmıyor; tablo durur) |
| `clinics` | K8 | |
| `clinic_invites` | K8 | ebeveyn adı/e-postası 30 gün sonra boşaltılır (imha işi) |
| `clinic_routines` | K8 | uzmanın rutin kütüphanesi |
| `clinic_plan_templates` | K8 | uzmanın plan şablonları |
| `clinic_rooms` | K8 | oda ve şube adı (27 Aralık 2026'dan beri uygulamalarda kullanılmıyor; tablo durur) |
| `clinic_members` | K8 | uzmanın hangi klinik alanlarında ve hangi rolle çalıştığı, katılma/ayrılma tarihi, ekleyen |
| `clinic_member_requests` | K8 | kliniğin uzmanı ekibe ekleme isteği ve sonucu |
| `clinician_codes` | K1 | uzmanın kalıcı kişisel kodu (yalnız kendisi görür) |
| `clinic_session_settings` | K8 | geç iptal süresi, hatırlatma dakikaları, randevu alma ayarı |
| `clinic_availability` | K8 | uzmanın çalışma saatleri (27 Aralık 2026'dan beri uygulamalarda kullanılmıyor; tablo durur) |
| `clinic_calendar_feeds` | K8 | takvim aboneliği belirteci (uzmanın kendisi) (27 Aralık 2026'dan beri uygulamalarda kullanılmıyor; tablo durur) |
| `clinic_calendar_sources` | K8 | uzmanın dış takvim adresi (gizli iCal bağlantısı) (27 Aralık 2026'dan beri uygulamalarda kullanılmıyor; tablo durur) |
| `clinician_verifications` | K9 | dosya `verify` kovasında, karar anında silinir; belge yükleme 27 Aralık 2026'da Moyo Mercek'ten koddan çıktı, tablo durur |
| `clinician_surveys` | K10 | |
| `family_subscriptions` | K11 | |
| `family_entitlements` | K11 | aynı bilgi kaynağına göre ayrı (mağaza, web, elle); yalnız sunucu okur, aile silinince silinir |
| `billing_subscriptions` | K11 | |
| `billing_events` | K11 | |
| `renewal_notices` | K11 | yıllık üyelik yenileme bilgisinin gönderim kaydı: abonelik, dönem sonu, gönderim zamanı; adres ve içerik yok; abonelikle silinir (`migrations/20261225180000_renewal_notice.sql`) |
| `signup_reminders` | K1 | onaylanmamış kayıt hatırlatmasının gönderim kaydı: kişi kimliği, son gün, kaçıncı e-posta, gönderim zamanı; adres ve içerik yok; hesap onaylanınca ya da silinince silinir (öneri `20261226120000`) |
| `clinic_kept_records` | K7 | aile ya da çocuk silinince uzmanın kendi kayıtlarının (notlar, hedefler, değerlendirmeler, seans kayıtları) 30 günlük salt okunur kopyası; çocuğun uzmanın gördüğü adı ve uzmanın etiketi; aileye ait veri yok; 30 günde ya da klinik silinince silinir (öneri `20261228190000`) |
| `clinic_kept_notices` | K7 | yukarıdaki kopyanın uzmana e-posta kaydı: alıcı kimliği, aşama, gönderim zamanı; adres ve içerik yok; kopyayla silinir (öneri `20261228190000`) |
| `signup_cleanup_daily` | — | günlük sayı (uygulama, hatırlatılan, silinen kayıt); kişisel veri yok (öneri `20261226120000`) |
| `billing_checkouts` | K11 | |
| `trial_history` | K11 | boş tablo: deneme geçmişi (e-posta özeti) 8 Aralık 2026 kararıyla tutulmaz, eski satırlar silinir (`migrations/20261208100000_trial_history_stop.sql`) |
| `app_events` | K12 | |
| `app_errors` | K12 | uygulama hata sayacı: kişi, cihaz, IP, saat ve hata iletisi yok; en çok 90 gün (uygulandı 25 Aralık 2026, `20261225160000`; kapalı) |
| `app_error_marks` | — | hata satırının "Bakıldı" işareti (parmak izi, platform, sürüm); kişisel veri yok |
| `activity_days` | K12 | |
| `user_activity` | K12 | |
| `push_tokens` | K12 | |
| `child_push_settings` | K12 | çocuğa anlık bildirim ayarı (ebeveyn açar/kapatır, sessiz saatler; K7 B; 19 Aralık 2026 önerisi: günlük hatırlatma sınırı, duraklatma) |
| `child_reminder_log` | K12 | çocuğa hatırlatma kaydı: hangi adım hangi gün hatırlatıldı ya da neden atlandı (yapıldı, sessiz saat, sınır, seyrelme); günlük sınır ve seyrelme için; 30 gün (öneri `migrations/20261219130000_child_reminders.sql`) |
| `notifications` | K12 | |
| `parent_notification_prefs` | K12 | ebeveynin anlık bildirim tercihi (adım bildirimi, gün tamam); uygulandı 22 Kasım 2026, `migrations/20261120210000` |
| `clinician_notification_prefs` | K12 | uzmanın "Hatırlatmalar ve ipuçları" tercihi (`tips`); uygulandı 22 Kasım 2026, `migrations/20261120230000` |
| `nudge_log` | K12 | otomatik hatırlatma kararı: kime, hangi kural, ne zaman, sonuç (gönderildi / atlandı / karşılaştırma grubu), açıldı mı, 72 saatte hedef adıma geçti mi; metin ve içerik yok. Saklama kullanım kaydıyla aynı olmalı (`42` §4; imha işine eklenmedi). uygulandı 22 Kasım 2026, `migrations/20261120230000` |
| `nudge_pauses` | K12 | üç yanıtsız hatırlatmadan sonraki 14 günlük ara (kişi, bitiş); uygulandı 22 Kasım 2026, `migrations/20261120230000` |
| `notification_push_log` | K12 | anlık bildirim sınırı için gönderim kaydı: gönderen, alıcı, bildirim türü, zaman; içerik yok. Gönderen her yeni bildirimde 1 günden eski satırlarını siler; hesap silinince zincirleme silinir. uygulandı 22 Kasım 2026, `migrations/20261121100000` |
| `referral_paid_transactions` | K11 | davet ödülü üretmiş mağaza işlem kimliği (App Store original transaction id), aile, davet kodu, tarih; bir satın almanın ikinci kez ödül üretmemesi için. Aile silinince aile bağı boşalır, işlem kimliği kalır (yalnız kötüye kullanımı önlemek için; başka veriyle eşlenmez). Yalnız sunucu. uygulandı 22 Kasım 2026, `migrations/20261121100000` |
| `support_source_salts` | — | destek formu kaynak sınırı için günlük rastgele tuz; kişisel veri yok. 2 gün sonra silinir. uygulandı 22 Kasım 2026, `migrations/20261121110000_support_invite_limits.sql` |
| `invite_email_sends` | K12 | davet e-postası gönderim sınırı kaydı: gönderen uzman, davet kodu, alıcı adresin özeti (adresin kendisi yok; Gmail takma adları tek özet), pay (yerleşik / yeni hesap), zaman; içerik yok. Gönderilemeyen e-posta kayıttan düşer; 8 günden eski satırlar her gönderimde silinir. Uzman hesabı silinince satır 8 günlük saklama dolana kadar kalır, uzman bağı boşalır (geriye yalnız özet ve zaman; kişiye bağlanmaz), silip yeniden kaydolmak sınırı sıfırlamasın diye. uygulandı 22 Kasım 2026, `migrations/20261121110000_support_invite_limits.sql` |
| `code_attempts` | K13 | |
| `traffic_log` | K13 | yer sağlayıcı trafik kaydı (5651 md. 5/3): Moyo ve Moyo Oyun açılışı ile aile mesajı için IP, zaman, işlem türü; içerik yok; 1 yıl; hukuki sebep md. 5/2-ç (öneri `migrations/20261222110000_traffic_log.sql`) |
| `admin_audit` | K13 | |
| `clinic_access_log` | K13 | uzmanın çocuk kaydını açması, değiştirmesi, dışa aktarması: uzman, klinik, bağ ve çocuk kimlik numarası, saat, işlem, bölüm, cihaz türü; ad ve metin yok; 5 yıl (öneri 28 Aralık 2026, `20261228160000`, uygulanmadı) |
| `clinic_open_grants` | K13 | açılan danışan dosyasının 12 saatlik okuma izni; 7 gün sonra silinir (aynı öneri) |
| `account_mfa_recovery` | K13 | kullanılmıyor: kurtarma kodu 30 Aralık 2026'da kalktı (Oguz), uygulamalar bu tabloya yazmaz; tablo canlıda boş durur (`20261228150000`) |
| `deleted_ledger` | K13 | silinen hesabın, çocuğun, ailenin ve kliniğin rastgele kimlik numarası ve saati; yedekten dönülürse yeniden silmek için; 30 gün (öneri 28 Aralık 2026, `20261228170000`, uygulanmadı) |
| `user_flags` | K13 | |
| `legal_acceptances` | K14 | rastgele kimlik, e-posta/ad yok |
| `marketing_consents` | K14 | tanıtım e-postası izni defteri: açma / kapatma, zaman, o anki e-posta adresi, gösterilen metnin sürümü, yer, platform; hesapla birlikte silinir; uygulandı 23 Aralık 2026, `migrations/20261223140000`, bayrak `marketing_consent` kapalı |
| `marketing_consent_texts` | — | izin anahtarının sürümlü metni; kişisel veri yok (aynı göç) |
| `kvkk_requests` | K14 | |
| `support_requests` | K15 | /destek formu ve (destek kutusu önerisiyle) `destek@` e-postaları: kanal, konu satırı, son ileti zamanı, KVKK süresi; kapanan 2 yıl, istenmeyen 30 gün (imha işi, son iletiden). Kötüye kullanım sınırı için gönderen adresin (IPv6 /64) ve geniş ağının (IPv4 /24, IPv6 /48) günlük tuzlu özetleri (`source_hash`, `source_wide_hash`; adres ve ağ düz yazılmaz, panelde gösterilmez), 2 gün sonra boşaltılır, tuz da 2 gün sonra silinir. uygulandı 22 Kasım 2026, `migrations/20261121110000_support_invite_limits.sql` |
| `support_messages` | K15 | destek konuşması: gelen ileti (form mesajı ya da e-postanın düz metni, gönderen adresi, Message-ID, gönderen doğrulama sonucu, eklerin yalnız adı / boyutu / türü; ek içeriği yok), ekibin yanıtı ve iç notu (yazan ekip üyesi), otomatik "alındı" yanıtı, gönderim durumu ve kısa hata kodu. Taleple birlikte silinir (imha işi adım 25); istemciye kapalı, yalnız destek rolü ve sahip panelde okur. uygulandı 22 Kasım 2026, `migrations/20261122100000_support_inbox.sql` |
| `support_canned_replies` | — | ekibin hazır yanıt metinleri (başlık, metin, sıra); kişisel veri yok. uygulandı 22 Kasım 2026, `migrations/20261122100000_support_inbox.sql` |
| `support_inbound_drops` | — | sınır nedeniyle alınmayan gelen e-posta sayısı (saat, sayı); kişisel veri yok; 8 gün. uygulandı 22 Kasım 2026, `migrations/20261122100000_support_inbox.sql` |
| `usage_daily_totals` | — | anonim günlük toplamlar |
| `internal_accounts` | K13 | ekip ve deneme hesabı işareti (aile ya da klinik kimliği, kim işaretledi); toplamlardan çıkarılır, hesap silinince satır da silinir |
| `support_access` | K13 | destek için açılan aile kaydı erişimi: talep, gerekçe, kim, ne zaman (öneri, kapalı); aile silinince silinir; 3 yıl |
| `support_edits` | K13 | yazılı istekle yapılan destek düzeltmesi: alan, eski ve yeni değer (öneri, kapalı); aile silinince değer ve kimlikler boşalır; 3 yıl |
| `clinic_support_grants` | K13 | uzmanın kendi kaydı için desteğe verdiği 72 saatlik izin (öneri, kapalı); 3 yıl |
| `clinic_support_edits` | K13 | uzman kaydındaki destek düzeltmesi: alan, eski ve yeni değer (öneri, kapalı); kayıt silinince boşalır; 3 yıl |
| `approval_decisions` | K13 | yazılı talebe verilen karar: tür, yapılan iş, gönderilen e-postanın metni; talep silinince silinir |
| `breach_log` | K13 | veri ihlali envanteri: olay, veri türleri, kişi sayısı, önlem, sonuç; kişi adı ve adresi yazılmaz; kapanınca 5 yıl |
| `child_analysis_consents` | — | ebeveynin çocuk bazında analiz izni; hiç kullanılmadı, boştu. Tablo 26 Aralık 2026'da kalktı (`20261226170000`; dayanak meşru menfaat, kapatma kaydı bir alt satırda) |
| `support_suggestion_optouts` | K14 | ebeveynin destek önerilerini kapattığını gösteren kayıt (zaman, cihaz türü; öneri, 15-b); yeniden açınca ya da hesap silinince silinir |
| `insight_rules` | — | öneri motorunun kural ayarları |
| `insights` | — | öneri ve hata bulguları: yalnız toplam sayı, oran ve sistem adı; ad, başlık, ileti ve kişi kimliği yok |
| `insight_runs` | — | öneri motorunun çalışma kaydı ve haftanın özeti, yalnız sayı ve oran |
| `insight_actions` | — | uygulanan işler ve ölçülen sonucu: gösterge, tarih, iki dönemin toplam oranı; kişi kimliği yok |
| `analysis_calendar` | — | okul tatili ve bayram takvimi; kişi bilgisi yok |
| `platform_signals` | — | haftalık konu × yaş toplamı (en az 10 aile, 5'in katına yuvarlı); ad, başlık ve kişi kimliği yok (öneri `20261225170000`, kapalı) |
| `topic_versions` | — | konu sınıflamasının kural sürümleri; aile verisi yok, yalnız yayına alan yöneticinin kimliği (öneri `20261225180000`) |
| `topic_gold` | — | sınıflamanın deneme seti; bütün metinleri biz yazdık, aile yazısı yok (öneri `20261225181000`) |
| `behavior_topic_weeks` | — | hafta × davranış konusu toplamı (en az 10 aile, 5'in katına yuvarlı); kişi, çocuk ve yazı yok; kilit kapalıyken boş (öneri `20261225180000`) |
| `usage_cache` | — | kullanım toplamlarının gün içi kopyası (en az 10 hesap, 5'in katına yuvarlı); kişi kimliği yok (öneri `20261225190000`) |
| `retention_runs` | — | imha kaydı, yalnız sayı |
| `offer_code_pool` | — | davet ödülü Apple teklif kodu havuzu: kod, ürün, son tarih, atanma zamanı (aileye bağ yok; atanan kod `referral_rewards`te) |
| `storage_trash` | — | silinecek dosya yolları (geçici; yol aile kimliği içerir) |
| `app_config` | — | ayarlar |
| `feature_flags` | — | |
| `nudge_rules` | — | otomatik hatırlatma kuralları ve sabit metinleri (kişiye bağ yok); uygulandı 22 Kasım 2026, `migrations/20261120230000` |
| `store_funnel_daily` | — | App Store Connect günlük toplamları (gösterim, ürün sayfası, indirme; kişi yok); uygulandı 22 Kasım 2026, `migrations/20261120220000` |
| `kpi_benchmarks` | — | iç karşılaştırma için kıyas değerleri ve kaynakları; uygulandı 22 Kasım 2026, `migrations/20261120220000` |
| `legal_documents` | — | yasal metinler |
| `legal_identity` | — | işletenin (veri sorumlusu) adı ve tebligat adresi; kullanıcı verisi değil, yasal metinlerde herkese açık yayımlanır (9 Aralık 2026) |
| `billing_plans` | — | |
| `task_templates` | — | |
| `game_items` | — | |
| `game_levels` | — | |
| `game_level_bands` | — | |
| `one_time_jobs` | — | |
| `social_posts` | — | Yayımlanmak üzere hazırlanan pazarlama gönderilerinin taslak ve plan kaydı; aile, çocuk ya da uzman verisi yok. |
| `site_daily` | — | Tanıtım sitelerinin toplu günlük sayımı (sayfa, giriş kaynağı, kampanya, cihaz türü); ziyaretçi kimliği, IP ve çerez yok. |

## Avukata notlar

1. **K6 davranış kayıtları / olayları ve K7 uzman kayıtları** metinlerde "özel nitelikli veri içerebilecek kayıtlar" olarak anlatılıyor (14 Kasım 2026 kararı); md. 6 kapsamına girip girmedikleri, ebeveynin kendi kaydı için dayanak, açık rıza metni ve VERBİS beyanı avukatta. Kullanıcının konumu (20 Kasım 2026, A.2): özel nitelik barındırmazlar, ebeveynin uygulamayı kullanma alışkanlığına ilişkin kayıtlardır; public metinlerde bu konum cümlesi yazıldı. Konumumuz bu; md. 6 kapsamının teyidi avukatta. K2/K6 tanışma yanıtlarındaki "çocuk bir uzmanla çalışıyor mu" ve davranış sıklığı soruları için de aynı soru (`README.md` sorun 2).
2. **K8 davet edilen ebeveyn (D):** hesabı olmayan kişinin adı/e-postası uzmanın beyanıyla işleniyor; hukuki sebep ve aydınlatmanın davet e-postasında yapılması yeterli mi.
3. **Yurt dışı aktarım:** Supabase bölgesi Frankfurt (AB; Türkiye dışı); KVKK md. 9 (standart sözleşme + Kurul'a bildirim) avukatta; bölge değişirse bu tablo ve `41` güncellenir. (14 Aralık 2026: Expo yolu kaldırıldı, proposed/20261214120000_push_without_expo.sql; X alıcısı çıktı. Sağlayıcı başına standart sözleşme durumu `48-yurt-disi-aktarim-takibi.md`, kalan tek soru `surumler/avukata-sorular-2026-12-14.md`.)
4. **VERBİS:** kayıt gerekiyorsa bu tablo kayıt formunun kaynağıdır. Kullanıcı görüşü (20 Kasım 2026, A.5): gerekmez (veri sorumlusu gerçek kişi; ana faaliyet özel nitelikli veri işleme değil); avukat teyidi.
5. **12 Aralık 2026: Google, Google Analytics, Meta.** G yalnız Android sürümünde (yayında değil, `sozlesme/akislar.md` 29). K16 bugün işlenmiyor (kimlik verilmedikçe bant ve betik yüklenmez); yüklenmeye başlamadan önce yurt dışı aktarım dayanağı (araştırma A2, en yüksek öncelik) ve Meta pikselinin sayfalarından çıkarım riski (A5) çözülmeli. Tanıtım sitelerinin çerezsiz sayımı (`site_daily`) kişisel veri içermeyenler arasında kaldı (IP ve tarayıcı parmak izi tutulmaz).
