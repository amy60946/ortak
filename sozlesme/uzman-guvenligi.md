# Hesap güvenliği: iki adımlı doğrulama, otomatik kilit, uzman erişim kaydı

> 28 Aralık 2026, kullanıcı kararları: "Basla" (paket 2); "İki adımlı doğrulama entegre edilebilir, leikki mercek ve leikki için ancak hesap ayarlarında aktif edilme süreci olsun"; erişim kaydı: "aç". Sunucu tarafı canlıda (**uygulandı 29 Aralık 2026**). İki bayrak da kapalı; açılması ayrıca kullanıcı onayı ister.
> SQL: `supabase/migrations/20261228150000_account_mfa.sql`, `supabase/migrations/20261228160000_clinic_access_log.sql`. Testler: `test_account_mfa.sql`, `test_clinic_access_log.sql`.

| Bölüm | Leikki (ebeveyn) | Leikki Uzman (uzman) | Leikki Oyun |
|---|---|---|---|
| 1. İki adımlı doğrulama (isteğe bağlı) | var | var | yok |
| 2. Otomatik kilit | yok | var | yok |
| 3. Erişim kaydı | yok | var | yok |

iPhone, iPad, Android ve web aynı kuralı izler.

## 1. İki adımlı doğrulama (isteğe bağlı)

Kullanıcı Hesap › Güvenlik'ten **kendisi açar**. Açan kişi yeni girişte şifresinden (ya da Google / Apple'dan) sonra telefonundaki doğrulama uygulamasının 6 haneli kodunu yazar (Supabase TOTP). Açmayan bugünkü gibi girer; girişte kurulum ekranı, hatırlatma ya da zorlama yoktur. Kod yalnız **yeni girişte** sorulur; uygulama açık kaldıkça ya da yeniden açılınca sorulmaz. "Bu cihazda 30 gün sorma" seçeneği yoktur.

**Kural sunucudadır** ve kişinin kendi doğrulamasına bağlıdır: doğrulanmış kaydı olan hesabın ikinci adımı geçmemiş oturumunda
- uzman için `my_clinic_id()` boş döner, `clinic_link_visible()` kapalıdır: danışan, not, davet, takvim, mesaj, ses dosyası okunamaz, yazılamaz; uzman bilgisi değişmez, başka kliniğin ekibine katılınamaz;
- ebeveyn için `my_family_id()` ve `my_any_family_id()` boş döner: çocuk, rutin, davranış kaydı, uzman paylaşımı, fotoğraf okunamaz, yazılamaz; başka aileye katılma, aileden ayrılma ve profil değişikliği de kapalıdır;
- ikisinde de bildirimler okunmaz, silinmez, okundu yapılmaz, ekip üyeliği ve uzman kodu değişmez, veri indirilemez, hesap silinemez.

Doğrulaması olmayan hesap, aynı ailedeki öteki ebeveyn ve çocuğun cihazı etkilenmez. Uygulamadaki ekran yalnız yol gösterir.

**Bayrak `account_mfa` (kapalı gelir)** özelliği iki uygulamada birden açar: kapalıyken ayar görünmez, kural çalışmaz. Kod soran sürümler yayınlanmadan açılmaz: aynı hesabı eski sürümde kullanan kişi boş ekran görür. Panel yöneticisinin panel doğrulaması aynı hesapta durduğundan yönetici, bayrak açılınca Leikki ve Leikki Uzman'da da kodla girer.

| İşlev | Kim | Ne |
|---|---|---|
| `account_mfa_state()` | giriş yapmış uzman ya da ebeveyn | `{available, enabled, ok, aal2, recovery_left}` |
| `account_mfa_recovery_create()` | doğrulaması açık, kodu girmiş kişi | 8 tek kullanımlık kurtarma kodu; yalnız bu yanıtta görünür, eskileri geçersiz olur |
| `account_mfa_recover(p_code)` | doğrulaması açık, yalnız birinci adımı geçmiş kişi | Kod doğruysa `{ok:true}`: doğrulama **kapanır**, kalan kodlar ve **bütün oturumlar** silinir. Yanlışsa HTTP 400, çok denemede 429 (15 dakika) |
| `admin_account_mfa_reset(p_user, p_reason)` | panel: owner, support | Madde 4; denetim kaydı `account.mfa_reset` |

`available`: ayar gösterilsin mi (bayrak). `enabled`: kişinin doğrulanmış kaydı var mı. `ok`: kayıtlara geçilebilir mi; doğrulaması olmayanda hep `true`. İkinci adım isteyen ret: HTTP 403, `42501`, ipucu `mfa_required`. Yönetici hesabında kurtarma kodu yoktur (ipucu `admin_account`).

**Kurtarma kodu kullanılmıyor (Oguz, 30 Aralık 2026):** uygulamalar `account_mfa_recovery_create` ve `account_mfa_recover` çağırmaz; kurulumda kod gösterilmez, girişte sorulmaz. Telefonunu kaybeden desteğe yazar (4. bölüm). İşlevler ve tablo sunucuda durur, boş kalır; ayrı bir SQL ile kaldırılabilir.

### Uygulamadaki sıra

1. Oturum açılınca, aile ya da klinik verisi okunmadan **önce** `account_mfa_state()` sorulur. `ok:false` iken başka çağrı yapılmaz: boş dönen aile ya da klinik "yok" sanılıp kurulum ekranı ya da yeni klinik açtırılmamalıdır.
2. İşlev bulunamazsa (SQL henüz yok) bugünkü akış sürer. Ağ hatasında "Tekrar dene" gösterilir; hata durumunda kayıtlar açılmaz.
3. `ok:false` ise `mfa.listFactors()` → doğrulanmış kayıtla kod ekranı: `mfa.challengeAndVerify({factorId, code})`. Ekranda "Doğrulama uygulamama erişemiyorum" ve "Çıkış yap" vardır.
4. Doğrulama başarılıysa oturum yenilenir ve uygulama açılır. Supabase o hesabın ikinci adımı geçmemiş öteki oturumlarını kapatır.
5. **Şifre ve e-posta değişikliği:** doğrulaması olan hesapta Supabase ikinci adımsız değişikliği `insufficient_aal` ile reddeder. "Şifremi unuttum" bağlantısıyla gelen kişi **önce kodu**, sonra yeni şifreyi girer.
6. **Şifre yeniden sorulan yerler:**
   - **Hesap › Şifre değiştir:** mevcut şifre ayrı, saklanmayan bir oturumla denetlenir; ana oturum birinci adıma düşmez. Sunucu `insufficient_aal` dönerse kod aynı formda istenir. Koşul: Supabase'de "Secure password change" kapalı kalır (`akislar.md` 31); açılırsa 24 saatten eski oturumda şifre değişmez.
   - **Hesap silme:** silme yakın tarihli giriş aradığı için oturum yenilenir ve birinci adıma düşer. Doğrulaması olan kişiden kod **aynı pencerede, silmeden önce** istenir. Sunucu ikinci adımsız silmeyi reddeder: silme geri alınamaz, yalnız şifreyi ele geçiren biri yapamamalı. Vazgeçilirse kapı, pencere kapanınca kodu ister.

### Hesap › Güvenlik ekranı (iki uygulama)

Satır yalnız `available` ya da `enabled` doğruysa görünür.

- **Kapalıyken:** kısa açıklama ve "Aç". Önce yarım kalmış (doğrulanmamış) TOTP kayıtları `mfa.unenroll` ile silinir, sonra `mfa.enroll({factorType:'totp', issuer:'Leikki'` ya da `'Leikki Uzman'})`. Aynı telefonda kuran için `totp.uri` "Doğrulama uygulamasında aç" düğmesiyle açılır; kare kod ikinci cihaz içindir; `totp.secret` kopyalanabilir. İlk kod doğrulanınca özellik açılmış olur.
- **Açıkken:** durum, ikinci bir doğrulama uygulaması ekleme (telefon değişimine en kolay hazırlık), telefonunu kaybederse yazacağı destek adresi, "Kapat". Kapatma onay ister ve `mfa.unenroll` ile yapılır (oturum ikinci adımı geçmiş olmalı); hemen ardından `account_mfa_state()` çağrılır, sunucu kalan kurtarma kodlarını siler.

### Ekran metni (taslak)

| Yer | Leikki | Leikki Uzman |
|---|---|---|
| Ayar satırı | İki adımlı doğrulama | aynı |
| Açıklama | Açarsan yeni bir cihazda girerken şifrenden sonra telefonundaki doğrulama uygulamasından 6 haneli bir kod isteriz. Şifren başkasının eline geçse bile çocuğunun kayıtları kapalı kalır. | … Şifren başkasının eline geçse bile danışanlarının kayıtları kapalı kalır. |
| Uygulaması yoksa | Telefonunda doğrulama uygulaması yoksa: iPhone'da Parolalar uygulaması bu işi yapar. Android'de Google Authenticator yükleyebilirsin. | aynı |
| Kod ekranı | Doğrulama uygulamandaki 6 haneli kodu yaz | aynı |
| Yanlış kod | Kod doğru değil. Uygulamadaki en yeni kodu yaz. Olmuyorsa telefonunun saatinin otomatik ayarlı olduğunu kontrol et. | aynı |
| Kod ekranındaki bağlantı | Doğrulama uygulamama erişemiyorum | aynı |
| Erişemiyorum ekranı | Uygulamana erişemiyor musun? destek@leikki.com.tr adresine kayıtlı e-postandan yaz. Kimliğini doğruladıktan sonra yardımcı oluruz. Başka bir cihazına da doğrulama uygulaması eklediysen oradaki kodla girebilirsin. (düğme: E-posta yaz) | aynı |
| Açıkken, "Telefonunu kaybedersen" | Başka bir cihazına da doğrulama uygulaması eklersen oradaki kodla girersin. Eklemediysen destek@leikki.com.tr adresine kayıtlı e-postandan yaz. | aynı |
| Kapatma onayı | İki adımlı doğrulama kapansın mı? Yeni girişlerde yalnız şifren sorulur. | aynı |

## 2. Otomatik kilit (yalnız Leikki Uzman, yalnız uygulama)

| Durum | Kilit süresi | Nasıl açılır |
|---|---|---|
| Telefon ve tablet (açık gelir) | arka planda ya da dokunmadan 5 dakika | yalnız cihazın kendi kilidi: Face ID, Touch ID, parmak izi, olmazsa cihazın şifresi |
| Web (kapalı gelir) | açılırsa 5 dakika hareketsizlik | doğrulama kodu; yoksa hesabın şifresi; o da yoksa (yalnız Google / Apple) yeniden giriş |

- **Karar (Oguz, 30 Aralık 2026):** kilidi açıp kapatmak kullanıcınındır (Hesap › Güvenlik › Otomatik kilit; seçim cihazda durur). Telefonda ve tablette hesabın şifresi ya da kod sorulmaz, ağ gerekmez. "Bu cihazı başkaları da kullanıyor" ayarı, 2 dakikalık süre ve 12 saat sonra oturumun kapanması kalktı.
- Telefonda ayarı açarken de kapatırken de cihazın kilidi sorulur: Face ID izni o anda istenir, açık telefonu eline alan başkası kilidi kapatamaz. Cihazda ekran kilidi kurulu değilse ayar açılmaz ve kilit devreye girmez.
- **Ne zaman başlar:** kilit bayrağa bağlı değildir. Yeni sürüm yüklüyse, `account_mfa_state()` sunucuda bulunduğu anda (yani SQL uygulanınca) herkeste çalışır; SQL'den önce uygulama bugünkü gibidir.
- Süre, uygulamaya dönüldüğünde saatten hesaplanır; arka planda sayaca güvenilmez. Uygulama yeniden açılınca kilit sürer.
- Kilitliyken alttaki ekran **görünmez, dokunulmaz ve ekran okuyucuya kapalıdır**, ama kapatılmaz: yazılmakta olan not kaybolmaz.
- Uygulama arka plana geçerken (`inactive`) sade bir kapak gösterilir; uygulama geçiş ekranında çocuk adı görünmez. Android'de aynı koruma.
- Seans sırasında: video ya da ses oynarken ve kayıt alınırken hareketsizlik sayılmaz.
- Web'de kilit doğrulama kodu ya da şifreyle açılırken internet gerekir; yoksa "İnternet bağlantısı gerekli" yazılır.
- Yeni yerel paketler: `expo-local-authentication` (cihaz kilidi), `react-native-screens` (iPhone'da kilit açık pencerelerin üstünde dursun). Yeni TestFlight ve Android derlemesi gerekir.

## 3. Uzman erişim kaydı

Kullanıcı kararı 28 Aralık 2026: **açılacak**. Hangi uzman, hangi çocuğun kaydını, ne zaman açtı, değiştirdi ya da dışa aktardı. "Çocuğumun kaydına kim baktı?" sorusunun ve çalınan hesabın yanıtı buradadır. Kayıtta ad, not ya da davranış metni **yoktur**. Aileye ve uzmana gösterilmez.

| Yol | Nasıl yazılır |
|---|---|
| Ekleme, değiştirme, silme (not, hedef, olay, seans, rapor, öneri, modül, eğitim …) | Sunucu tetikleyicisi; uygulama bir şey yapmaz |
| Dosya açma | Uygulama danışan ekranı açılırken, veri yüklenmeden **önce** `clinic_child_open(link_id, platform)` çağırır. Dönen saat geçince ya da seans hazırlığı gibi başka bir yerden ayrıntı okunacaksa yeniden çağırır |
| PDF, CSV, yazdırma, paylaşma | Uygulama işlem başlarken `clinic_access_export(link_id, 'pdf' / 'csv' / 'print' / 'share', platform)` çağırır. Bugün uygulamada PDF ve CSV düğmesi yoktur; bildirilenler yazdırma (`print`) ve ilerleme notunu kopyalamadır (`share`; tarayıcı kopyalamaya yalnız dokunma anında izin verdiği için yanıtı beklenmez) |

- `platform`: `iphone`, `ipad`, `android`, `web`.
- Bayrak `clinic_access_required` açılınca `clinic_notes`, `abc_events`, `behavior_incidents`, `behavior_none_days`, `completions`, `completion_events` ve önceki uzman kayıtları, dosya açma çağrısı olmadan **boş döner**. İzin 12 saat geçerlidir. İşlev yoksa (eski sunucu) uygulama bugünkü gibi okur.
- **Sınırlar:** danışan listesi, özet kartları ve takvim "açma" sayılmaz; seans kayıtları (`clinic_session_records`) takvimde toplu okunduğu için bu kuralın dışındadır (değişiklikleri yazılır). Dışa aktarma cihazda olur, kaydı uygulamanın bildirimine dayanır. Örnek aile kayda girmez.
- **Panel:** `admin_clinic_access(p_reason, p_child, p_clinician, p_days)`; yalnız owner, gerekçeyle. Bakmanın kendisi de denetim kaydına yazılır (`clinic_access.view`).
- **Süre:** 5 yıl (`hukuk/42` satır 22'deki denetim kaydıyla aynı; `app_config` `retention.clinic_access_days`). Her gece 03.53'te temizlenir. Çocuk ya da uzman silinince satır kimlik numarasıyla kalır.

## 4. Kurtarma: ekip ne yapar?

Sıra: (1) ikinci doğrulama uygulaması, (2) destek.

1. İstek, hesabın **kayıtlı e-postasından** gelmiş olmalı. Başka adresten gelen istek işleme alınmaz.
2. Ekip o e-postaya kendisi yeni bir ileti yazar ve yanıt bekler (gelen iletinin "yanıtla"sı kullanılmaz).
3. Ek kanıt. Kimlik belgesi fotoğrafı istenmez.
   - **Uzman:** mesleki belge başvurusundaki ad ve kurum bilgisi sorulur ya da kayıtlı kurum telefonundan aranır.
   - **Ebeveyn:** kayıtlı e-postaya "3 gün sonra iki adımlı doğrulamanı kapatacağız, sen istemediysen hemen yaz" iletisi gönderilir ve 3 gün beklenir; itiraz gelirse sıfırlanmaz. Çocuğun adı, yaşı ya da rutinleri kanıt sayılmaz: öteki ebeveyn de bilir.
4. İki kanıt da tamamsa panelden sıfırlanır; gerekçeye hangi iki kanıtın alındığı yazılır (belge içeriği değil).
5. Kişiye kayıtlı e-postasından haber verilir: "İki adımlı doğrulaman kapatıldı. Sen istemediysen hemen yaz."

E-postayı bilmek ya da yalnız destek ekibine yazmak sıfırlama için yetmez. Yönetici hesapları bu yoldan sıfırlanamaz: telefonunu kaybeden yöneticinin doğrulamasını, projenin Supabase hesabına girebilen Oguz SQL Editor'de kaldırır (`delete from auth.mfa_factors where user_id = (select id from auth.users where email = '<adres>');`), sonra panel yeni doğrulama kurdurur. Bunun için Supabase hesabının kendi girişi panelin doğrulamasından bağımsız kalmalıdır. Sıfırlamadan önce açılmış bir oturum anahtarı en çok kendi süresi kadar (Supabase varsayılanı 1 saat) çalışabilir; çalınan telefon bildiriminde bu süre kişiye söylenir.

## 5. Mağaza inceleme hesabı

Ek bir şey gerekmez: inceleme hesapları iki adımlı doğrulamayı açmaz, şifreyle girer. Özelliğin yeri inceleme notuna yazılır (Hesap › Güvenlik).

## 6. Açma sırası

`account_mfa` mağaza incelemesinden **önce** açılır: Apple ve Google'ın gördüğü sürümde ayar yerinde ve denenmiş olur.

1. İki SQL uygulanır ve gece temizliği kurulmuş mu bakılır (`select jobname from cron.job where jobname in ('clinic-access-prune', 'deleted-ledger-prune');` iki satır dönmeli; kurulamazsa SQL hata vermez, yalnız not düşer). Giriş davranışı değişmez; erişim kaydının değişiklik ve dosya açma satırları yazılmaya, Leikki Uzman'ın yeni sürümünde otomatik kilit çalışmaya başlar.
2. Leikki ve Leikki Uzman'ın kod ekranını taşıyan yeni sürümleri TestFlight'a, Play dahili testine ve web'e çıkar (bayrak kapalıyken ayar görünmez).
3. `account_mfa` yalnız ekibin deneme uzmanına ve deneme ebeveynine açılır (`admin_set_user_flag`); dört platformda açma, girişte kod, kurtarma, kapatma denenir. `clinic_access_required` aynı deneme uzmanında denenir.
4. Panelden `app.parent` ve `app.clinic` `min_version` bu yeni sürüme çekilir. **Bu adım atlanmaz:** eski sürüm kod ekranını bilmez; doğrulamayı açan kişi eski sürümlü öteki cihazında boş aile ya da klinik görür. Eski sürüm dosya açmayı da bildirmez. Uygulama mağazada **yayına alındıktan sonra** ise sıra tersidir: yeni sürüm mağazada herkesçe indirilebilir olmadan `min_version` yükseltilmez, yoksa kullanıcı indiremeyeceği bir güncelleme ekranında kalır.
5. `account_mfa` herkese açılır (ayar görünür olur, kimse zorlanmaz).
6. `clinic_access_required` herkese açılır: bundan sonra kayıtsız okuma kalmaz. **Önce kapsam genişletilir** (29 Aralık 2026, bağımsız okuma; bugünkü `leikki-1` paketinde yok, ayrı SQL önerisi olarak yazılır). Bugün bunlar dosya açılmadan da okunabiliyor:
   - tanışma yanıtları: `clinic_child_profile(p_child)` dosya açılmadıysa boş döner;
   - hedefler ve puanları: `clinic_goals`, `goal_ratings` (kliniğin danışana bağlı olmayan hedef şablonları dışarıda kalır).
   - Uygulama: clinic-app `claude/mercek-guvenlik` (ad31d0b) hedefleri yalnız danışan ekranındaki sekmelerde (Notlar, Rapor, Davranışlar) okur; dosya açma çağrısı bu ekranda önce yapılır; tanışma yanıtlarını bu dal okumuyor. SQL yazılırken yayındaki sürümde yeniden bakılır: danışan ekranı dışında okuyan yer varsa önce `openFile` eklenir, o sürüm yayılmadan bayrak açılmaz.
   - Test: bayrak açıkken dosya açılmadan ikisi de boş, açılınca eskisi gibi; bayrak kapalıyken değişen yok.
   - Uzmanın önerileri (`clinic_task_suggestions`) ve ailenin rutinleri (`tasks`) bu kararda yok; dosya açılmadan okunabilir kalır. Bayrak açılmadan önce ya kapsama alınır ya da 3. bölümün "Sınırlar" satırına istisna olarak yazılır.
7. İki uygulama mağaza incelemesine ancak bundan sonra ve Oguz'un açık onayıyla gider. Mağaza taslağına bağlı derleme 2. adımdaki ya da daha yeni bir sürümdür; eskisi `min_version` yüzünden "güncelle" ekranında kalır.

**Geri alma:** bayrak kapatılır; SQL geri alınmaz. `account_mfa` kapatılırsa doğrulaması olanlar da yalnız şifreyle girer; Güvenlik satırı onlarda görünmeye devam eder (kapatabilsinler diye), yeni kurulum yapılamaz. Şifre ya da e-posta değiştirirken Supabase onlardan yine kod ister. Bayrak herkese açıkken kişiye özel "kapalı" kaydı kapıyı açmaz.

## 7. Bilerek dışarıda bırakılanlar

- **Zorunlu kılmak:** kullanıcı kararı isteğe bağlı olması. Uzman sözleşmesinde ya da güvenlik metninde "uzman girişinde iki adımlı doğrulama zorunludur" denmez.
- **Takvim aboneliği** (`calendar-feed`): Google / Apple Takvim ikinci adımı geçemez; gizli adresle çalışır, çocuk adı taşımaz (isteğe bağlı baş harf). Adresin okunması ikinci adım ister.
- **Üyelik ödemesi ve mesleki belge** Edge Function'ları: çocuk verisi vermez.
- **Yasal onay, destek iletisi, bildirim ayarları ve cihazın bildirim adresi:** ikinci adımdan önce de çalışır; çocuk verisi vermez.
- **Leikki Oyun:** çocuğun cihazı ebeveynin doğrulamasından etkilenmez.
