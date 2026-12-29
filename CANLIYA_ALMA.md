# Canlıya alma: dizin ve "nasıl yapılır" (üç uygulama)

**Durum burada tutulmaz.** Tek takip sayfası (kullanıcı kararı 10 Kasım 2026, `CLAUDE.md` kural 9): **Canlıya Alma: Adım Adım ve Pencere İşleri** https://claude.ai/artifact/LdikjQHgM6Wgmv3QE7A8qd — kimde ne var, ne bitti, ne bekliyor yalnız orada; en üstte "Senin işlerin".

Bu dosya yalnız adımların anlatımıdır (hangi ekranda neye basılır, hangi sırayla). 10 Kasım 2026'da kutular kaldırıldı: "✓" o güne kadar bitmiş olanı gösterir ve artık güncellenmez; bir işin güncel durumu için takip sayfasına bakılır.

| Konu | Bölüm |
|---|---|
| Şirket, hesaplar, Paid Apps | 1.1, 1.8 A |
| Alan adı ve web | 1.2 |
| E-posta (Resend, SPF/DKIM/DMARC, Supabase SMTP) | 1.3 |
| Destek, hukuk metinleri, KVKK, hesap silme | 1.4–1.7 |
| Ödeme (RevenueCat, abonelik ürünleri, `billing-webhook`) | 1.8 |
| Fatura, güvenlik ve işletme | 1.9–1.10 |
| Uygulama başına mağaza işleri | 2.1–2.4 |
| Yönetim paneli, analitik | 3, 4 |

Ayrıntılı plan ve gerekçeler: **Canlıya Alma Planı** https://claude.ai/artifact/7DAFNbjtvLMLTwKiG7DRv7
Kim: **Siz** = kullanıcı (hesap, ödeme, imza, karar) · **Claude** = kod/SQL/metin · **Hukuk/MM** = avukat / mali müşavir.
Hukuk arşivi hatırlatması: herhangi bir ürün gönderilmeden önce `sozlesme/hukuk_notlari.md` avukatla bitirilir (1.5).

## 1. Ortak altyapı (bitmeden hiçbir uygulama mağazaya çıkmaz)

### 1.1 Şirket ve hesaplar
- (Siz) Şirket/vergi kaydı, faturayı kesecek tüzel kişi
- ✓ Apple Developer hesabı: **kişisel** (22 Ekim; ileride şirkete taşınabilir)
- (Siz) Mali müşavir + şahıs şirketi (vergi kaydı, e-Arşiv fatura için şart)
- (Siz) App Store Connect: Paid Apps sözleşmesi, banka, vergi
- ✓ Google Play: **iOS'tan sonra** ayrı aşama (22 Ekim)
- (Siz) Supabase Pro plan (yedek, duraklatma yok) — **28 Aralık 2026: ücretsiz planda, hiç yedek alınmıyor.** Database › Backups › Upgrade; ertesi gün aynı sayfada ilk yedek görünmeli (`yerel/yedekten-donme.md`)

### 1.2 Alan adı ve web
- ✓ (Siz) Alan adı — **alındı 6 Kasım 2026 (Natro):** asıl `moyoapp.com.tr`; yedek `moyomercek`, `moyoappmercek`, `moyoappklinik`, `moyooyun` (.com.tr). Yapı: `moyoapp.com.tr` ebeveyn tanıtım + `/destek` + `/yasal/*` + `/d/*` davet; `ebeveyn.` ebeveyn web giriş; `mercek.` Moyo Mercek (uzman ürünü) tanıtım; `uzman.` uzman girişi; panel ayrı adres. Önizleme dönemi: siteler gerçek adreste ama Cloudflare Access kilidi arkasında (yalnız kullanıcı), `/destek` ve `/yasal` açık.
- ✓ (Siz) Natro → Cloudflare ad sunucusu değişikliği (6 Kasım 2026, alan adı Cloudflare'de etkin)
- ✓ (Claude, yönetim paneli) **Cloudflare kurulumu (6 Kasım 2026):** Zero Trust (Free) + giriş yöntemi "E-posta kodu" (one-time PIN). Access uygulamaları: **"Moyo onizleme kilidi"** (`moyoapp.com.tr`, `ebeveyn.`, `mercek.`, `uzman.`; yalnız sahip, 7 gün oturum), **"Herkese acik: destek, yasal, AASA"** (`/destek`, `/yasal`, `/.well-known/apple-app-site-association`; bypass), **"Yonetim paneli (workers.dev)"** (`admin-panel.amy60946.workers.dev` + sürüm önizlemeleri; yalnız sahip, 24 saat) ve panel adresindeki `/destek` `/yasal` için bypass (yeni adrese 301). Kurallar Access'te tekrar kullanılabilir iki politika: "Yalniz sahip" (sahibin e-postası; depoya yazılmaz) ve "Herkese acik (bypass)". DNS: dört adres için kaynaksız `AAAA 100::` (proxied; Worker route'ları için, silinmez). Route'lar: `moyoapp.com.tr/destek`, `/destek/*`, `/yasal`, `/yasal/*` → Worker `admin-panel` (kökün geri kalanı ParentApp sitesinin). Denendi: kilitli adresler girişe, açık yollar sayfaya gidiyor.
- (Siz) Supabase → Edge Functions → Secrets → `LEGAL_PUBLIC_URL` = `https://moyoapp.com.tr` (yasal metin ve destek bağlantıları doğrudan yeni adrese gider; yapılmasa da eski adres yönlenir).
- (Siz) App Store Connect (üç uygulama) › App Information: **Privacy Policy URL** `https://moyoapp.com.tr/yasal/gizlilik`, sürüm sayfasında **Support URL** `https://moyoapp.com.tr/destek`. **Marketing URL** önizleme kilidi kalkana dek boş (kilitli sayfa inceleyiciye giriş ekranı gösterir).
- (ParentApp, ClinicApp pencereleri + Siz) Siteleri Cloudflare Worker olarak yayınla: `moyo-site` (kök), `moyo-ebeveyn`, `moyo-mercek`, `moyo-uzman`; `workers_dev` ve `preview_urls` **kapalı** (yoksa workers.dev adresi kilitsiz açık kalır), route/özel alan adı yapılandırmada yok; depoyu Cloudflare'e siz bağlarsınız (Workers & Pages › Create › Import a repository). İlk yayından sonra yönetim paneli penceresi route'ları bağlar.
- (Canlıya geçerken, yönetim paneli) Önizleme kilidini kaldır: Access › "Moyo onizleme kilidi" silinir (ya da yalnız `ebeveyn.`/`uzman.` gibi gerekirse daraltılır); panel kilidi kalır. Ardından Marketing URL'leri girilir.
- (Claude) Tanıtım + Gizlilik + Kullanım Koşulları + Destek sayfaları (3 ürün)
- (Claude) ClinicApp sitesi yayını, auth yönlendirmeleri, `APP_URL`
- (Claude) Universal Links (`apple-app-site-association`)

### 1.3 E-posta (Resend) — **iki uygulama için tek hesap, tek alan adı** (kullanıcı isteği 10 Kasım 2026: "hizalanarak, olabiliyorsa aynı hesaplardan"; ParentApp + Klinik pencereleri birlikte)
Karar: Resend ücretsiz (22 Ekim). Ücretsiz plan 1 alan adı verir; ikimize `moyoapp.com.tr` yeter. Supabase Auth SMTP proje başına tek: onay / şifre sıfırlama / e-posta değişikliği şablonları **iki uygulamada ortak**, tek gönderici adıyla gider. İş bölümü: ortak Auth şablonları ParentApp penceresi (uzman cümleleri Klinik'e gösterilir); `invite-email` ve ClinicApp'e özgü e-postalar Klinik penceresi; DNS yönetim paneli penceresi (Cloudflare anahtarı) ya da kullanıcı.
- (Siz) 1. resend.com'da hesap → Domains › Add domain › `moyoapp.com.tr` (bölge Avrupa)
- (Siz ya da yönetim paneli) 2. DNS: Resend'in gösterdiği SPF + MX (`send` alt alanında), DKIM (`resend._domainkey`), DMARC (`_dmarc`, başta `p=none`); Cloudflare'de "DNS only". Resend'in "Cloudflare'e otomatik kur" düğmesi de olur
- (Siz) 3. "Verified" olunca API Keys › yalnız gönderme yetkili **iki anahtar**: Supabase SMTP için, Edge Functions için (sohbete yapıştırılmaz)
- (Siz) 4. Supabase › Authentication › Emails › SMTP Settings: `smtp.resend.com`, port 465, kullanıcı `resend`, şifre = 1. anahtar, gönderen `noreply@moyoapp.com.tr`, ad **Moyo**; Rate Limits'te saatlik e-posta sınırını yükselt
- (ParentApp penceresi) 5. Türkçe Auth şablonları (onay, şifre sıfırlama, e-posta değişikliği, sihirli bağlantı, davet): nötr metin, uygulamaya göre fark dönüş adresinden (`parentapp://`, `ebeveyn.moyoapp.com.tr`, `clinicapp://`, `uzman.moyoapp.com.tr`) → (Siz) Authentication › Email Templates'e yapıştır
- (Siz) 6. Edge Functions › Secrets: `RESEND_API_KEY` = 2. anahtar, `MAIL_FROM` = `davet@moyoapp.com.tr`, `BRAND_NAME` = `Moyo`
- (Siz) 7. Gelen posta: **yalnız `destek@moyoapp.com.tr`** (kullanıcı kararı 20 Kasım 2026: her iletişim konusu için tek adres; eski liste `destek@`, `kvkk@`, `fatura@`): Cloudflare › Email › Email Routing (ücretsiz, kökte MX; Resend'in MX'i `send` alt alanında, çakışmaz) → **Send to a Worker: `admin-panel`** (destek kutusu, 1.4; kutu canlıya alınana kadar kendi posta kutunuza yönlendirme kalır)
- (Claude, iki pencere) 8. Gmail / Outlook / iCloud uçtan uca deneme (kayıt onayı, şifremi unuttum: ParentApp + ClinicApp; davet e-postası)
- ✓ (Siz, 24 Aralık 2026: açıldı, onay e-postası denendi) 9. Authentication › Providers › Email › **Confirm email açık** — iki uygulamayı birden etkiler; App Review deneme hesapları önceden onaylı olmalı
- (Claude) Şifremi unuttum akışı (ParentApp, ClinicApp; `parentapp://`, `clinicapp://`) — ekranlar var, 8. adımda denenir
- (Siz, `akislar.md` 35, öneri 24 Aralık 2026) Markalı e-postalar: 7 Auth şablonu yapıştırılır, `invite-email`, `support`, `billing-webhook` (tek dosya `_tek-dosya/billing-webhook.ts`) yeniden yayınlanır; üyelik e-postaları secret `MEMBERSHIP_EMAILS` ile açılır (önce `test`, denenince `1`)
- ✅ (Oguz yaptı, 26 Aralık 2026; `akislar.md` 35.6) Yıllık üyelik yenileme bilgisi, sırasıyla: 1) SQL `20261225180000_renewal_notice.sql`; 2) `billing-webhook` yeniden yayınlanır (tek dosya, Verify JWT kapalı; `MEMBERSHIP_EMAILS` eklenmez); 3) yeni Edge Function `renewal-notice` (`_tek-dosya/renewal-notice.ts`, **Verify JWT kapalı**); 4) secret `RENEWAL_EMAILS` = `1`
- (Siz, `akislar.md` 33 ve 35.7, öneri 26 Aralık 2026; **yeni gizlilik metni yayımlandıktan sonra**) Kayıt onayı hatırlatması, sırasıyla: 1) SQL `20261226120000_signup_reminder.sql`; 2) yeni Edge Function `signup-reminder` (`supabase/functions/signup-reminder/index.ts`, **Verify JWT kapalı**); 3) secret `SIGNUP_REMINDERS` = `1`. Secret eklenene kadar e-posta gitmez, kayıt silinmez
- (Siz) Apple Developer › Sign in with Apple for Email Communication: `moyoapp.com.tr` ve `noreply@moyoapp.com.tr` kayıtlı mı (e-postasını gizleyen kişiye ulaşması için; `akislar.md` 33)
- (Claude) Hesap silindi e-postası (sonra)

### 1.4 Destek
- ✓ (Siz, 22 Kasım 2026: SQL, `SUPPORT_NOTIFY_TO`, `support` işlevi, Email Routing kuralı yapıldı; deneme e-postası, otomatik yanıt, uyarı, panelden yanıt ve yeniden açılma çalıştı) **Destek kutusu** (22 Kasım 2026, kullanıcı kararları 1A–5A; `sozlesme/admin.md` Destek, `sozlesme/veritabani.md` §39): `destek@moyoapp.com.tr`'ye gelen e-posta panelin Destek ekranına düşer, yanıt panelden `destek@` adresinden gider, kişinin yanıtı aynı konuşmaya eklenir. Gmail'deki "Farklı bir adresten posta gönder" ayarı **gerekmez** (yapıldıysa kalabilir, kullanılmaz). Sıra:
  1. SQL: `supabase/migrations/20261122100000_support_inbox.sql` (SQL Editor → New query → tümünü yapıştır → Run).
  2. Supabase › Edge Functions › Secrets: **`SUPPORT_NOTIFY_TO`** = yeni talep uyarısının gideceği kendi adresiniz (ör. Gmail; `@moyoapp.com.tr` olamaz, olursa uyarı gitmez: destek@ artık panele düşüyor). İsteğe bağlı **`SUPPORT_FROM`** (varsayılan `Moyo Destek <destek@moyoapp.com.tr>`; alan adı Resend'de doğrulanmış olmalı, 1.3). `RESEND_API_KEY`, `SUPPORT_FORWARD_KEY` (aşağıda) ve `ADMIN_PANEL_URL` zaten var olmalı. Bu adımı 3'ten önce yapın: yeni kod `SUPPORT_NOTIFY_TO` olmadan form uyarısını da göndermez.
  3. Supabase › Edge Functions › `support` › yeni kodu yayınla (Verify JWT kapalı).
  4. (Yönetim paneli penceresi) Worker `admin-panel`'in e-posta işleyicili sürümü yayınlanır; isteğe bağlı Worker secret `SUPPORT_FALLBACK_TO` (Supabase'e ulaşılamazsa iletinin yönlendirileceği adres; yoksa gönderene "biraz sonra yeniden deneyin" denir).
  5. Cloudflare › moyoapp.com.tr › Email › Email Routing › Routing rules › Custom addresses: `destek` → Edit → Action **Send to a Worker** → Destination **admin-panel** → Save (eski "Send to an email" kuralının yerine).
  6. Deneme: başka bir adresten `destek@`'e yazın → "alındı" yanıtı gelir (konuda `[D-XXXXXX]`), `SUPPORT_NOTIFY_TO`'ya içeriksiz uyarı gelir, panel › Destek › Açık'ta görünür; panelden yanıtlayın, yanıta yanıt verin → aynı konuşmaya eklenir. Sistem sağlığında "Destek e-postası" yeşil.
- (Siz) Ekip uyarısı: yeni talepte (form ya da e-posta) ve e-postayla yeniden açılan talepte `SUPPORT_NOTIFY_TO` adresine tek satır (talep no, formda uygulama ve konu, "Panelde aç"; kişinin e-postası ve mesajı girmez). `SUPPORT_NOTIFY_TO` tanımlı değilse uyarı gitmez (eski `destek@` varsayılanı kalktı). Gönderim `RESEND_API_KEY` + `MAIL_FROM` ile (`noreply@moyoapp.com.tr`, ad "Moyo Destek"); `ADMIN_PANEL_URL` = panelin adresi ("Panelde aç" ve yanıt isteğinin CORS'u)
- (Siz) Destek formu kaynak sınırı (21 Kasım 2026, güvenlik denetimi; `supabase/migrations/20261121110000_support_invite_limits.sql`): önce SQL (SQL Editor), sonra `support` ve `invite-email` işlevlerinin yeni kodu (Verify JWT kapalı). **`SUPPORT_FORWARD_KEY`:** aynı rastgele değer (en az 32 karakter, ör. bir parola yöneticisinin ürettiği) iki yere, **önce** Cloudflare › Workers › admin-panel › Settings › Variables and Secrets (Secret), **sonra** Supabase › Edge Functions › Secrets (sohbete yazılmaz). **Sıra: önce Worker, sonra Supabase** (ikisi arka arkaya, birkaç dakika içinde). SQL uygulandıktan sonra Supabase'deki secret eklenene kadar (eski işlev yayındaysa da) bütün talepler "kaynaksız" sayılır ve kaynaksız ortak kovaya düşer (bütün form için saatte 30 talep + 10 KVKK talebi; form çalışır). Sıra ters olursa (Supabase'de var, Worker'da yok) Worker'dan gelen talepler anahtarsız gelir ve işlev onları gördüğü adresle, yani Worker'ın tek adresiyle sayar (o arada bütün form için saatte 5); ikisi de eklenince ikisi de kendiliğinden düzelir, geçici ve kabul edilebilir. Anahtarsız istek `cf-worker` başlığı taşısa da kaynaksız yola düşmez (her Cloudflare Worker bu başlıkla gelir). Kaynak bilinince e-posta sınırı aynı kaynaktan sayılır ve KVKK konusu bu sınırdan muaftır; genel pay (saatte 300) doluyken son bir saatte yazmamış, geniş ağından (IPv4 /24, IPv6 /48) da yazılmamış kaynak yine bir talep açar (saatte 600 tavan); KVKK payında da aynı kural (100, tavan 200). Sınır iletileri destek@moyoapp.com.tr adresini önerir. **Kurulum bitene kadar uyarı:** panelin **Sistem sağlığı** ekranında "Destek formu kaynak sınırı" satırı sarı görünür (son 24 saatte kaynaksız talep geldi: anahtar Worker'da ya da Supabase'de yok veya `support`'un eski kodu yayında); iki secret eklenip `support` yeniden yayınlanınca yeni talepler kaynaklı gelir, satır son kaynaksız talepten 24 saat sonra kendiliğinden yeşile döner. Davet e-postasında takma adlar (Gmail, Proton, Yandex, Apple me.com / mac.com, Türkçe karakterli alan adının iki yazımı, `+etiket`, tırnak, görünmez karakter) tek alıcı sayılır, alıcı başına günde 3 e-posta (bir davetin 3 gönderimi sığar); bozuk biçimli adresle davet oluşturulamaz ("E-posta adresi geçersiz"; Türkçe karakterli alan adı, `&` ve `=` içeren adres kabul; @ işaretinden önceki kısmı Türkçe harfli adres, ör. `ayşe@…`, reddedilir); yeni (7 günden genç, ücretli paketi olmayan) hesaplar saatte 60'lık ayrı paydan gönderir, her 24 saatte ilk 2 daveti bu pay dolu olsa da gider. Kalıcı koruma için Cloudflare Turnstile
- (Claude) Uygulama içi "Yardım ve iletişim" (oyunda ebeveyn kapısı arkasında) — **destek sayfası ve formu yazıldı** (2 Kasım: `/destek`, sabit adres `…/functions/v1/support`, panel Destek kuyruğu; `sozlesme/admin.md` "Destek"); kalan: (Siz) SQL + `support` işlevi, (uygulama pencereleri) bağlantıyı ekle
- (Claude) SSS
- (Siz) Yanıt süresi; KVKK başvurusu yasal süre 30 gün

### 1.5 Hukuk metinleri (taslak Claude, onay Hukuk)
> **HUKUK ARŞİVİ — canlıya almadan önce kullanıcıya hatırlat (kullanıcı isteği 27 Ekim 2026).** Bütün hukuki metinler tek yerde: **`hukuk/`** (dizin + fonksiyon→hukuk haritası + bulunan sorunlar: `hukuk/README.md`; 15 taslak metin ve iç belge) ve karar notları `sozlesme/hukuk_notlari.md` (avukata sorular 5. bölüm). Avukatla bu dosya üzerinden ilerlenir; onaylanan metinler bu listeye işaretlenir.
- Kullanıcının platforma verdiği aktarım/işleme yetkileri (hizmet sağlayıcılar, yurt dışı, yetkili ekip erişimi, tanışma yanıtları, ölçüm, kanuni zorunluluk, işletme devri, onay kaydı): `hukuk_notlari.md` 3I
- KVKK Aydınlatma Metni (ebeveyn / çocuk / uzman)
- Açık Rıza Metni (çocuk verisi, uzman paylaşımı, yurt dışı aktarım, pazarlama ayrı)
- Gizlilik Politikası (herkese açık URL)
- Kullanım Koşulları / EULA (abonelik bağlantısı uygulamada + mağazada)
- Mesafeli Satış Sözleşmesi + Ön Bilgilendirme Formu: web satışı olmadığı için şimdilik gerekmez (abonelik koşulları Kullanım Koşulları'nda)
- Uzman Hizmet Sözleşmesi + Veri İşleme Eki
- Ebeveyn kullanım koşulları — veli beyanı, uzmanı tanıma yükümlülüğü, platform sorumluluk sınırı (`sozlesme/hukuk_notlari.md` 3F–3G); uzman sözleşmesi — davette çocuk bilgisi ve uzman beyanları (A9–A11)
- Uzman değişiminde kayıt aktarımı: uzman sözleşmesi maddeleri + ebeveyn açık rıza metni (sürüm `uzman-gecis-v1`) + aydınlatma eklemeleri; taslak `sozlesme/hukuk_notlari.md`, avukata sorular 5. bölümde
- Çerez politikası + bant (ClinicApp web)
- "Tanı değildir" uyarı metni
- (Claude) Uygulamalara yerleştirme + sürümlü onay kaydı

### 1.6 KVKK işlemleri
- (Hukuk) VERBİS gerekliliği
- (Hukuk) Yurt dışı aktarım: standart sözleşme + Kurul'a bildirim
- ✓ (Claude) Kişisel veri envanteri: `hukuk/46-veri-envanteri.md` (VERBİS biçimi, 14 kategori; taslak, avukat onayı bekler) + her yeni tabloyu denetleyen `tools/veri_envanteri_kontrol.py` (2 Kasım 2026)
- (Claude) Saklama ve imha işi (zamanlanmış) — **yazıldı, testli, uygulandı** (`migrations/20261102200000_kvkk_ops.sql`, gece 03.17, kuru çalıştırmayla başlar); kalan: (Hukuk) süreler → panelden gerçek silme
- (Claude) Verimi indir (aile verisi dışa aktarma) — **sunucu yazıldı** (`my_data_export`, panelde `admin_user_export`); kalan: (Siz) SQL, (ParentApp/ClinicApp penceresi) Ayarlar › Gizlilik › Verimi indir
- (Claude) Ebeveyn onayının sürümlü kaydı (çocuk bağlanmadan önce)
- (Siz + Hukuk) Veri ihlali prosedürü (72 saat)

### 1.7 Hesap silme
- ✓ Sunucu: `delete_account()` (ebeveyn, uzman)
- (Claude) Üç uygulamada görünür "Hesabımı sil" + web talep sayfası · ParentApp yapıldı (2 Kasım: Aile › Hesap'ta Çıkış Yap'ın altında ayrı satır)
- (Claude) Oyun: bağlantı kopunca/aile silinince yerel kayıt temizliği
- (Claude) Aktif abonelikte "Apple'dan iptal edin" uyarısı · ParentApp yapıldı (2 Kasım: sunucu + RevenueCat durumu, uygulama içi abonelik yönetimi; silme serbest)
- (Claude) Silmeden önce şifre yeniden sorulur (kullanıcı isteği 24 Kasım 2026; `sozlesme/akislar.md` 28): Moyo ve Moyo Mercek son adımda şifreyi ister. Sunucu kuralı `proposed/20261124100000_delete_recent_login.sql`; bayrak `delete_recent_login` uygulamaların şifre soran sürümleri yayınlandıktan sonra açılır (önce tek hesapta denenir)

### 1.8 Ödeme (RevenueCat) — **iki uygulama için tek hesap, tek proje "Moyo"** (kullanıcı isteği 10 Kasım 2026; ParentApp + Klinik pencereleri birlikte)
Karar: ParentApp ve ClinicApp ödemesi RevenueCat (22 Ekim; klinik sahibi birey olarak öder; iyzico yok). Ortaktaki `supabase/functions/billing-webhook` ikisini tek uçtan işler (aile → `family_subscriptions`, klinik → `billing_apply`). Proje genelinde entitlement ve offering listesi ortaktır: **ParentApp** entitlement `premium` + offering `default`; **ClinicApp** entitlement `clinic` + offering `clinic` (`getOfferings().all['clinic']`, `current` değil). İki uygulamada `appUserID` = Supabase kullanıcı kimliği. **Mağaza ücretsiz denemesi (intro offer) iki uygulamada da eklenmez:** deneme sunucuda ve kartsız (ParentApp 7 gün, ClinicApp 14 gün; ortak#172).
A. App Store Connect
- (Siz) 1. Business › Agreements › **Paid Apps** sözleşmesi + banka + vergi (etkin olmadan abonelikler TestFlight'ta da yüklenmez; onayı günler sürebilir, ilk iş)
- (Siz) 2. Users and Access › Integrations › **In-App Purchase** anahtarı (.p8 + Key ID + Issuer ID; bir kez indirilir, sohbete değil RevenueCat paneline)
- (Siz) 3. ParentApp › Subscriptions: **7 Aralık 2026'dan beri Moyo Ebeveyn ücretsiz** (ücretsiz planlar canlıda, `sozlesme/ekonomi.md` 9): grup "Moyo Premium"daki iki ürün (`parentapp.premium.monthly`, `parentapp.premium.yearly`) **satışa sunulmaz**. Ürünün durumuna bakın: "Ready to Submit" ya da "Missing Metadata" ise yapılacak şey yok, sürüm incelemeye gönderilirken bu iki ürün **seçilmez**; "Approved" ise ürün sayfası › Availability › **Remove from Sale**. Ürünler silinmez (satın alma kodu uygulamada `parent_paywall` bayrağıyla gizli; ileride açılabilir). Önceki tarif (tarihçe): **349,99 TL** / ay, **3.499,99 TL** / yıl (kullanıcı kararı 20 Kasım 2026); TR fiyatı, Türkçe ad/açıklama, inceleme ekran görüntüsü
- (Siz) 4. ClinicApp › Subscriptions: `com.clinicapp.uzman.solo.{monthly,yearly}`, `com.clinicapp.uzman.clinic.{monthly,yearly}` (ayrıntı Klinik penceresi); `.solo.` ürünlerinin görünen adı **"Moyo Mercek Pro"** (kullanıcı kararı 1 Aralık 2026; ürün sayfası › App Store Localization › Turkish › Display Name; ürün kimliği değişmez), ücretsiz deneme (Introductory Offer) eklenmez, deneme yok (7 Aralık 2026)
B. RevenueCat
- (Siz) 5. Hesap + proje **"Moyo"**; iki App Store uygulaması (`com.parentapp.ios`, `com.clinicapp.uzman`), ikisine 2. adımdaki .p8 + Key ID + Issuer ID
- (Siz) 6. Her uygulamanın RevenueCat'teki "Apple Server Notification URL"si → App Store Connect › o uygulama › App Information › App Store Server Notifications (Production + Sandbox, Version 2)
- (Siz) 7. Product catalog: ürünleri içe aktar; ParentApp `premium` + `default` (aylık + yıllık paket); ClinicApp `clinic` + `clinic`
- (Siz) 8. API Keys: ParentApp genel anahtarı `appl_…` → parent-app GitHub Secrets `EXPO_PUBLIC_REVENUECAT_IOS_KEY`; ClinicApp genel anahtarı → clinic-app (Klinik penceresi söyler); **gizli anahtar** `sk_…` (API sürümü sorulursa v1; işlev REST v1 `/subscribers` okur)
- (Siz) 9. Integrations › Webhooks: `https://uhelhxqgpcjemadhsifx.supabase.co/functions/v1/billing-webhook`, Authorization = `Bearer <en az 24 karakterlik rastgele şifre>`
C. Supabase
- (Claude verir, Siz yayınlarsınız) 10. Edge Function `billing-webhook` (index.ts + state.ts), **Verify JWT kapalı**
- (Siz) 11. Edge Functions › Secrets: `BILLING_WEBHOOK_SECRET` (9. adımdaki şifre, "Bearer" olmadan), `REVENUECAT_API_KEY` (`sk_…`), denemede `BILLING_ALLOW_SANDBOX` = `1`
D. Uygulamalar ve deneme
- ✓ (ParentApp penceresi) `react-native-purchases` 10.16.x (`parent-app/src/lib/purchases.ts`): `configure(appUserID)`, `logIn` / `logOut`, üyelik ekranı, geri yükle, "Aboneliği yönet", fiyat mağazadan; anahtar yoksa ödeme "bağlı değil" (2 Kasım 2026)
- ✓ (ClinicApp penceresi, 11 Kasım 2026) `expo-iap` / `clinic-billing` yerine `react-native-purchases` 10.16.x (`clinic-app/src/lib/store.ios.ts`): yalnız klinik sahibine paketler + fiyat (mağazadan), geri yükle, "Aboneliği yönet"; web'de "iPhone/iPad'den alın"; CI anahtarı `.env`'e verir ve pakette denetler. Çalışma alanları: satın almadan önce RevenueCat abone niteliği `clinic_id`, `billing-webhook` onu okur — webhook'un yeni sürümü yayında (11 Kasım 2026; `supabase/functions/_tek-dosya/billing-webhook.ts`, Verify JWT kapalı). ClinicApp TestFlight 132
- (Claude, iki pencere) 12. TestFlight'ta satın al, geri yükle, iptal, iade, grace period (TestFlight alışverişi ücretsiz deneme ortamıdır)
- (Siz) Gerçek fiyatlar: **karar verildi 20 Kasım 2026** (`sozlesme/ekonomi.md` 9; altı ürün yukarıda 3. ve 4. adımda). `migrations/20261120130000_billing_prices.sql` uygulandı 20 Kasım 2026 (Moyo Mercek web panelindeki fiyat); App Store Connect'e girildi (kullanıcı, 20 Kasım 2026)
- En son (yayından önce), **düzeltildi 14 Aralık 2026 (Koordinatör; kullanıcı onayı 15 Aralık 2026: "öyle kalsın"):**
  - `BILLING_ALLOW_SANDBOX=1` **silinmez**. Apple inceleyicisi ilk sürümde ve her güncellemede sandbox ortamında satın alır. Değişken silinirse `billing-webhook` bu alımı atlar, inceleyicinin aldığı Pro açılmaz ve sürüm 2.1 ile reddedilir. Yan etkisi: TestFlight denemecilerinin ücretsiz sandbox alımı da üyelik açar; bu kabul edilir (sandbox aboneliği kısa sürede kendiliğinden biter).
  - `billing.enforce` **false kalır**. Moyo ücretsiz (`migrations/20261201120000_free_plans.sql`, kullanıcı kararı 30 Kasım 2026). Moyo Mercek ücretsiz plan sınırı ayrı anahtardadır: `clinic_free.max_families` = 3.
- ✓ (Claude) KVKK aydınlatma metnine RevenueCat (yurt dışı veri işleyen) (`hukuk/10-aydinlatma-ebeveyn.md`, `hukuk/41-alt-isleyenler.md` 3.4; Resend 3.5)
- ✓ iyzico: **gerekmiyor** (22 Ekim: klinik de birey olarak App Store'dan öder; web'de satış yok)
- ✓ `20261022200000_clinic_billing.sql` uygulandı (23 Ekim)
- (Siz) **Aile davet et ödülü için Apple teklif kodu** (3 Kasım 2026) · **Canlıya alırken hatırlat (kullanıcı, 3 Kasım 2026):** kod üretme + panele yükleme ParentApp yayından önce yapılır. App Store Connect › ParentApp › Abonelikler › **aylık ve yıllık ürün ayrı ayrı** › Offer Codes › "1 ay ücretsiz" (mevcut aboneler), tek kullanımlık kodlar (en çok 6 ay geçerli) → dosyayı indir → yönetim paneli › **Davetler** › "Kod dosyası yükle" (ürün + App Store Connect'teki son tarih). App Store'dan ödeyen davet edene uygun kod kendiliğinden gider (`referral_rewards` `code_pending` → `code_sent`; `sozlesme/admin.md` "Davet ödülleri"). SQL uygulandı (3 Kasım 2026). Kodlar test ortamında denenemez: ilk kodu kendi gerçek aboneliğinde dene. Süre dolmadan (Sistem sağlığı uyarır) yeni parti üret

### 1.9 Fatura
- (MM) App Store gelirinin faturalanması (Apple'a)
- (Siz) e-Arşiv/e-Fatura özel entegratörü: **şimdilik gerekmez** (tüm satış App Store'da, müşteriye faturayı Apple keser); web satışı başlarsa gerekir
- (Claude) Ödeme → fatura → PDF e-posta: şimdilik gerekmez (yukarıdaki ile aynı koşul)
- (Claude) Fatura bilgisi alanları: şimdilik gerekmez

### 1.10 Güvenlik ve işletme
- ✓ RLS + sızma testleri, anon kapalı, hız sınırları
- (Siz) **Sızdırılmış şifre koruması** (24 Kasım 2026; tarayıcının "bu şifre bir veri ihlalinde bulundu" uyarısı üzerine): Supabase › Authentication › Sign In / Providers › Email: **Prevent use of leaked passwords** açık (Pro plan ister), **Minimum password length** 8, **Password requirements** "Letters and digits". Üç uygulamayı ve yönetim panelini birden etkiler (tek proje). Var olan hesaplar etkilenmez; zayıf şifreli hesap girişte uygulamadan "şifreni yenile" önerisi alır (`akislar.md` 28)
- (Siz + Claude) Staging Supabase projesi
- (Siz) Günlük yedek (Pro planla gelir) + bir geri yükleme denemesi (uydurma veriyle prova 28 Aralık 2026'da geçti: `yerel/yedekten-donme.md`); PITR lansmandan sonra değerlendirilir
- (Claude) İzleme ve alarm (sunucu, Edge Function, webhook) — **yazıldı**: `ops_health` + Edge Function `health` + panel Sistem sağlığı + saatlik GitHub yoklaması (`.github/workflows/saglik.yml`); kalan: (Siz) SQL + `health` yayını, isteğe bağlı Sentry Uptime
- (Siz) `PUSH_SECRET`
- (Claude) Push anahtarı taşıma riski kapatılsın
- (Siz) Geliştirme anahtarlarının yenilenmesi

## 2. Uygulamalar

### 2.1 Hepsi
- ✓ Yayın biçimi: **elle** (kullanıcı, 2 Kasım 2026): App Store Connect → sürüm → "Manually release this version". Apple onaylar, kullanıcı onay verince yayına alınır (üç ürün)
- (Siz) iOS imza / sertifika sınırı (ParentApp + GameApp)
- (Claude) `PrivacyInfo.xcprivacy` · ParentApp yapıldı (2 Kasım: `app.json` → `ios.privacyManifests`; izleme yok, 14 veri türü, gerekçe kodları)
- (Siz + Claude) App Privacy etiketi · ParentApp taslağı: "ParentApp mağaza paketi" https://claude.ai/artifact/JNi1LAZC4A2cZFSm42Njym
- (Siz) Yaş derecelendirme anketi
- (Claude) Ekran görüntüleri, açıklama, anahtar kelimeler
- (Claude) App Review deneme hesabı + kalıcı inceleme çocuk kodu + not · üç uygulamanın notu ve gönderim öncesi sırası: `magaza/app-review-notlari.md` (14 Aralık 2026; eski ParentApp taslağı ücretli Moyo dönemindendi)
- (Claude) Bildirim izni ilk gereken anda
- (Claude) Yeni simge biçimi (Icon Composer)
- (Siz) TestFlight dış deneme (5–10 aile, en az 1 uzman)

### 2.2 GameApp
- ✓ Kids Kategorisi: **hayır, normal oyun** (22 Ekim). Yine de Apple 5.1.4: üçüncü taraf analitik yok, dış bağlantılar ebeveyn kapısı arkasında; mağaza metninde "çocuklar için" yok
- ✓ Kodsuz başlangıç: **hayır** (kullanıcı, 22 Ekim) — oyun bugünkü gibi kodla açılır; App Review için kalıcı deneme kodu (2.1)
- (Claude) İlk dokunuşa kadar süre ölçümü (hedef iPhone 11'de < 10 sn); pet adı ekranı atlanabilir
- (Claude) Çekirdek döngüler `docs/PLAN.md`'de iki cümle
- (ortak) Aile aboneliği bitince çocuk cezalandırılmaz kuralı (oyun ve birikimler kalır)
- (Claude) İlk 3 ay için 2–3 mevsimlik etkinlik planı (In-App Events)
- (Claude) App Preview oynanış videosu (≤ 30 sn, iPhone + iPad)
- (Karar) En düşük iOS 15.0 → 17 önerisi
- (Claude) Ebeveyn kapısı: ayarlar, dış bağlantı, destek, yasal, bağlama
- (Claude) Ödül dükkânı birleştirme, mesaj kutusu, bildirim + push anahtarı, yaş bandı C, avatar fotoğrafı
- (Claude) `track_events('child')` (üçüncü taraf yok)
- (Claude) Açılışta doğrudan oyun; ipuçları atlanabilir + "Nasıl oynanır"
- (Claude) Paket boyutu ve eski cihaz performansı ölçümü
- (Siz) "Quests", "Güneş Taşı" adları; yükleme ekranı görseli

### 2.3 ParentApp
- (Siz) **iPad ekran görüntüleri** (3 Kasım 2026: ParentApp artık iPad'i destekliyor, `supportsTablet: true`, iPad'de dikey + yatay): App Store Connect 13 inç iPad görüntüsü ister. Not: iPad desteği yayından sonra geri alınamaz
- ✓ (Claude) Kayıt onayı + şifremi unuttum ekranları (var: `AuthScreens.tsx`, bağlantılar `parentapp://auth`)
- ✓ (Claude) Abonelik ekranı 3.1.2 uyumu (fiyat, süre, yenileme, bağlantılar, geri yükle); ilk değerden sonra göster · 2 Kasım: fiyat mağazadan; deneme bitince açılır
- ✓ (Claude) "Aboneliği yönet" (2 Kasım: uygulama içi Apple sayfası `showManageSubscriptions`)
- (Claude) `track_session` / `track_events('parent')`
- (Claude) Mesajlar + Ödüller uçtan uca deneme
- (Claude) Uzman önerisi alanlarının göreve taşınması
- (Claude) Uzman paylaşımında açık rıza metni + geri al

### 2.4 ClinicApp
- (Siz) Alan adı + barındırma → site
- (Claude) Üyelik canlıya alma (DURUM hatırlatması, 8 adım)
- (Claude) Kod geri sayımı + "Yeni kod al"; deneme kliniği premium vermez
- (Claude) Ekip üyesine fiyat gösterilmez
- (Siz + Hukuk) Uzman sözleşmesi + veri işleme eki onay akışı
- (Claude) Çerez bandı, `EXPO_PUBLIC_PRIVACY_URL`
- (Claude) Web oturum zaman aşımı, çıktıda "tanı değildir"
- **Abonelikler nasıl kurulur (1.8 A 4. adımın ayrıntısı; kullanıcı kararları 10 Kasım 2026):** App Store Connect › ClinicApp › Subscriptions › tek grup **"Moyo Mercek Üyelik"**, dört ürün: `com.clinicapp.uzman.solo.monthly` (1 ay), `com.clinicapp.uzman.solo.yearly` (1 yıl), `com.clinicapp.uzman.clinic.monthly`, `com.clinicapp.uzman.clinic.yearly`. Grup içi sıra (yükseltme): Klinik üstte, Pro (1 Aralık 2026'ya kadar adı "Bireysel"; görünen ad "Moyo Mercek Pro") altta. Fiyat (kullanıcı kararı 20 Kasım 2026, `sozlesme/ekonomi.md` 9): Pro **1.199,99 TL / ay**, **11.999,99 TL / yıl**; Klinik **3.999,99 TL / ay**, **39.999,99 TL / yıl** (Subscription › Subscription Prices › Türkiye fiyatını seç; App Store öteki ülkeleri kendisi hesaplar). **Introductory Offer (ücretsiz deneme) eklenmez:** 7 Aralık 2026'dan beri deneme yok; ücretsiz plan (3 aile) sunucuda (`migrations/20261201120000_free_plans.sql`; önceki düzen: sunucuda kartsız 14 gün deneme). RevenueCat'te entitlement `clinic` (dört ürün bağlanır) ve offering `clinic` (dört paket); ClinicApp genel anahtarı (`appl_…`) → clinic-app GitHub Secrets `EXPO_PUBLIC_REVENUECAT_IOS_KEY`.

## 3. Admin paneli (Faz 1 canlıdan önce)
- ✓ (ortak) Sunucu tarafı yazıldı ve testli: `proposed/20261023000000_admin.sql`, `sozlesme/admin.md` (destek/KVKK talep tabloları Faz 2)
- ✓ Supabase'e uygulandı (23 Ekim)
- ✓ İlk owner + iki adımlı doğrulama (23 Ekim)
- ✓ Panel yayında: Cloudflare Workers (alan adı alınınca `admin.` alt alan adı bağlanır)
- ✓ (ortak) `admin_*` fonksiyonları (rol + iki adımlı doğrulama + gerekçe + denetim kaydı)
- (Uygulamalar) `app_config` + kişiye istisna okuma (zorunlu güncelleme, bakım, bayraklar)
- ✓ Panel yeri: **ayrı depo `amy60946/admin-panel`** (kullanıcı, 22 Ekim)
- (Karar) Panelin barındırılması (alan adı alınınca `admin.` alt alan adı)
- Faz 1 modülleri: arama, kullanıcı kartı, hesap işlemleri, istisnalar, kişiye bildirim, KVKK talepleri, uygulama ayarları
- (Siz) İlk süper admin + iki adımlı doğrulama

## 4. Analitik ve hata izleme
- ~~(Siz) Sentry + PostHog (AB) hesapları (oyun için hesap yok)~~ **Lansmanda yok (kullanıcı kararı 20 Kasım 2026; hukuk/README sorun 6).** Eklenirse önce aydınlatma, gizlilik ve alt işleyen metinleri.
- (ortak) ParentApp ve GameApp olay listeleri `sozlesme/akislar.md` §9
- (Claude) GameApp: Supabase'e olay servisi + Xcode Organizer/MetricKit
- ~~(Claude) ParentApp + ClinicApp: Sentry + PostHog; replay ParentApp maskeli, ClinicApp kapalı~~ (lansmanda yok, yukarıda)
- (Claude) Admin Raporlar: kayıt, günlük aktif, G1/G7/G30, üç huni
