# Leikki Mercek: uzman hesabının güvenliği

> 28 Aralık 2026, kullanıcı kararı ("Basla", paket 2): Mercek girişine ikinci adım, otomatik kilit ve uzman erişim kaydı. Sunucu tarafı öneri olarak hazır, **uygulanmadı**; iki bayrak da kapalı gelir. Yayın ve SQL ayrıca kullanıcı onayı ister.
> SQL: `supabase/proposed/20261228150000_clinician_mfa.sql`, `supabase/proposed/20261228160000_clinic_access_log.sql`. Testler: `test_clinician_mfa.sql`, `test_clinic_access_log.sql`.

Kapsam yalnız Leikki Mercek (iPhone, iPad, Android, web). Leikki ve Leikki Oyun girişleri değişmez.

## 1. İkinci adım

Uzman her zamanki gibi girer (şifre, Google ya da Apple), sonra telefonundaki doğrulama uygulamasının 6 haneli kodunu yazar (Supabase TOTP). Kod yalnız **yeni girişte** sorulur; uygulama açık kaldıkça ya da yeniden açılınca sorulmaz. "Bu cihazda 30 gün sorma" seçeneği yoktur.

**Kural sunucudadır.** Bayrak `clinician_mfa` açıkken ikinci adımı geçmemiş oturumda `my_clinic_id()` boş döner ve `clinic_link_visible()` kapalıdır: danışan, not, davet, takvim, mesaj, ses dosyası ve Mercek bildirimleri okunamaz, yazılamaz. Uygulamadaki ekran yalnız yol gösterir.

| İşlev | Kim | Ne |
|---|---|---|
| `clinician_mfa_state()` | giriş yapmış uzman | `{required, ok, aal2, recovery_left}` |
| `clinician_mfa_recovery_create()` | ikinci adımı geçmiş uzman | 8 tek kullanımlık kurtarma kodu; yalnız bu yanıtta görünür, eskileri geçersiz olur |
| `clinician_mfa_recover(p_code)` | yalnız birinci adımı geçmiş uzman | Kod doğruysa `{ok:true}`: eski doğrulama ve **bütün oturumlar** silinir. Yanlışsa HTTP 400, çok denemede 429 (15 dakika) |
| `admin_clinician_mfa_reset(p_user, p_reason)` | panel: owner, support | Madde 4; denetim kaydı `clinician.mfa_reset` |
| `clinician_mfa_review_set` / `_off` | yalnız SQL Editor | Madde 5 |

### Uygulamadaki sıra

1. Oturum açılınca, `ConfigGate`'ten sonra ve `NotificationsProvider` / `WorkspaceProvider`'dan **önce** `clinician_mfa_state()` sorulur. `ok:false` iken başka klinik çağrısı yapılmaz: boş dönen alan "kliniğin yok" sanılıp yeni klinik açtırılmamalıdır.
2. İşlev bulunamazsa (SQL henüz yok) bugünkü akış sürer. Ağ hatasında "Tekrar dene" gösterilir; hata durumunda panel açılmaz.
3. `ok:false` ise `mfa.listFactors()`:
   - Doğrulanmış kayıt **var** → kod ekranı: `mfa.challengeAndVerify({factorId, code})`.
   - Kayıt **yok** → kurulum ekranı. Önce yarım kalmış (doğrulanmamış) TOTP kayıtları `mfa.unenroll` ile silinir, sonra `mfa.enroll({factorType:'totp', issuer:'Leikki Mercek'})`. Aynı telefonda kurulum yapan uzman için `totp.uri` "Doğrulama uygulamasında aç" düğmesiyle açılır; kare kod ikinci cihaz içindir; `totp.secret` kopyalanabilir.
   - Kurulum bitince `clinician_mfa_recovery_create()`; kodlar "Kaydettim" denmeden kapanmaz. Kodlar kayda, hata bildirimine ya da ölçüme yazılmaz.
4. Doğrulama başarılıysa oturum yenilenir ve panel açılır. Supabase o hesabın ikinci adımı geçmemiş öteki oturumlarını kapatır.
5. **Şifre ve e-posta değişikliği:** doğrulaması olan hesapta Supabase ikinci adımsız değişikliği `insufficient_aal` ile reddeder. "Şifremi unuttum" bağlantısıyla gelen uzman **önce kodu**, sonra yeni şifreyi girer (`recovery`, `passwordChange` ekranlarından önce kod ekranı).
6. **Şifre yeniden sorulan yerler:**
   - **Hesap › Şifre değiştir:** mevcut şifre ayrı, saklanmayan bir oturumla denetlenir; ana oturum birinci adıma düşmez. Sunucu `insufficient_aal` dönerse kod aynı formda istenir. Koşul: Supabase'de "Secure password change" kapalı kalır (`akislar.md` 31); açılırsa 24 saatten eski oturumda şifre değişmez.
   - **Hesap silme:** silme yakın tarihli giriş aradığı için oturum yenilenir ve birinci adıma düşer. Doğrulaması olan uzmandan kod **aynı pencerede, silmeden önce** istenir (`verifyCode`, sonra `delete_account`). Sunucu ikinci adımsız silmeyi reddeder (42501, ipucu `mfa_required`): silme geri alınamaz, yalnız şifreyi ele geçiren biri yapamamalı. Vazgeçilirse kapı, pencere kapanınca kodu ister.
7. Hesap › Güvenlik: durum, ikinci bir doğrulama uygulaması ekleme (telefon değişimine en kolay hazırlık), kurtarma kodlarını yenileme. Son doğrulama kaldırılamaz (bayrak açıkken).

### Ekran metni (taslak)

| Yer | Metin |
|---|---|
| Kurulum başlığı | Çocuk kayıtlarını koruyalım |
| Kurulum açıklaması | Girişte şifrenden sonra telefonundaki doğrulama uygulamasından 6 haneli bir kod isteyeceğiz. Şifren başkasının eline geçse bile danışanlarının kayıtları kapalı kalır. |
| Uygulaması yoksa | Telefonunda doğrulama uygulaması yoksa: iPhone'da Parolalar uygulaması bu işi yapar. Android'de Google Authenticator yükleyebilirsin. |
| Kod ekranı | Doğrulama uygulamandaki 6 haneli kodu yaz |
| Yanlış kod | Kod doğru değil. Uygulamadaki en yeni kodu yaz. Olmuyorsa telefonunun saatinin otomatik ayarlı olduğunu kontrol et. |
| Kurtarma bağlantısı | Doğrulama uygulamama erişemiyorum |
| Kurtarma ekranı | Kurtarma kodlarından birini yaz. Eski doğrulaman kaldırılır, bütün cihazlardan çıkış yapılır ve yeniden kurarsın. |
| Kodu da yoksa | Kurtarma kodun yoksa destek@leikki.com.tr adresine kayıtlı e-postandan yaz. Kimliğini doğruladıktan sonra yardımcı oluruz. |

## 2. Otomatik kilit (yalnız uygulama)

| Durum | Kilit süresi | Nasıl açılır |
|---|---|---|
| Kişisel telefon, iPad, Android | arka planda ya da dokunmadan 5 dakika | yüz, parmak izi ya da cihaz şifresi; olmazsa 6 haneli kod |
| "Bu cihazı başkaları da kullanıyor" seçili cihaz | 2 dakika | **yalnız 6 haneli kod** (cihazda başkasının parmak izi kayıtlı olabilir) |
| Web | 5 dakika hareketsizlik (seçiliyse 2) | 6 haneli kod |

- Kilit, `mfa.challengeAndVerify` ile açılır; şifre istenmez, böylece oturum birinci adıma düşmez ve Google / Apple ile girenler de açabilir.
- Doğrulaması henüz olmayan uzman (bayrak kapalıyken): telefonda cihaz kilidi; web'de, paylaşılan cihazda ve cihaz kilidi olmayan telefonda şifresi (ayrı oturumla denetlenir, yazılmakta olan not kaybolmaz). Şifresi de yoksa (yalnız Google / Apple) çıkış yapıp yeniden girer.
- **Ne zaman başlar:** kilit bayrağa bağlı değildir. Yeni sürüm yüklüyse, `clinician_mfa_state()` sunucuda bulunduğu anda (yani SQL uygulanınca) herkeste çalışır; SQL'den önce uygulama bugünkü gibidir.
- Süre, uygulamaya dönüldüğünde saatten hesaplanır; arka planda sayaca güvenilmez. Uygulama yeniden açılınca kilit sürer.
- Kilitliyken alttaki ekran **görünmez, dokunulmaz ve ekran okuyucuya kapalıdır**, ama kapatılmaz: yazılmakta olan not kaybolmaz.
- Uygulama arka plana geçerken (`inactive`) sade bir kapak gösterilir; uygulama geçiş ekranında çocuk adı görünmez. Android'de aynı koruma.
- Seans sırasında: video ya da ses oynarken ve kayıt alınırken hareketsizlik sayılmaz.
- İnternet yokken cihaz kilidiyle açılır; kod gerekiyorsa "İnternet bağlantısı gerekli" yazılır.
- Kilitliyken 12 saat geçerse bu cihazda oturum kapanır.
- Yeni yerel paketler: `expo-local-authentication` (cihaz kilidi), `react-native-screens` (iPhone'da kilit açık pencerelerin üstünde dursun). Yeni TestFlight ve Android derlemesi gerekir.

## 3. Uzman erişim kaydı

Hangi uzman, hangi çocuğun kaydını, ne zaman açtı, değiştirdi ya da dışa aktardı. Kayıtta ad, not ya da davranış metni **yoktur**. Aileye ve uzmana gösterilmez.

| Yol | Nasıl yazılır |
|---|---|
| Ekleme, değiştirme, silme (not, hedef, olay, seans, rapor, öneri, modül, eğitim …) | Sunucu tetikleyicisi; uygulama bir şey yapmaz |
| Dosya açma | Uygulama danışan ekranı açılırken, veri yüklenmeden **önce** `clinic_child_open(link_id, platform)` çağırır. Dönen saat geçince ya da seans hazırlığı gibi başka bir yerden ayrıntı okunacaksa yeniden çağırır |
| PDF, CSV, yazdırma, paylaşma | Uygulama işlem başlarken `clinic_access_export(link_id, 'pdf' / 'csv' / 'print' / 'share', platform)` çağırır. Bugün uygulamada PDF ve CSV düğmesi yoktur; bildirilenler yazdırma (`print`) ve ilerleme notunu kopyalamadır (`share`; tarayıcı kopyalamaya yalnız dokunma anında izin verdiği için yanıtı beklenmez) |

- `platform`: `iphone`, `ipad`, `android`, `web`.
- Bayrak `clinic_access_required` açılınca `clinic_notes`, `abc_events`, `behavior_incidents`, `behavior_none_days`, `completions`, `completion_events` ve önceki uzman kayıtları, dosya açma çağrısı olmadan **boş döner**. İzin 12 saat geçerlidir. İşlev yoksa (SQL henüz uygulanmadı) uygulama bugünkü gibi okur.
- **Sınırlar:** danışan listesi, özet kartları ve takvim "açma" sayılmaz; seans kayıtları (`clinic_session_records`) takvimde toplu okunduğu için bu kuralın dışındadır (değişiklikleri yazılır). Dışa aktarma cihazda olur, kaydı uygulamanın bildirimine dayanır. Örnek aile kayda girmez.
- **Panel:** `admin_clinic_access(p_reason, p_child, p_clinician, p_days)`; yalnız owner, gerekçeyle. Bakmanın kendisi de denetim kaydına yazılır (`clinic_access.view`).
- **Süre:** 5 yıl (`hukuk/42` satır 22'deki denetim kaydıyla aynı; `app_config` `retention.clinic_access_days`). Her gece 03.53'te temizlenir. Çocuk ya da uzman silinince satır kimlik numarasıyla kalır.

## 4. Kurtarma: ekip ne yapar?

Sıra: (1) ikinci doğrulama uygulaması, (2) kurtarma kodu, (3) destek. Destek yalnız ilk ikisi yoksa.

1. İstek, hesabın **kayıtlı e-postasından** gelmiş olmalı. Başka adresten gelen istek işleme alınmaz.
2. Ekip o e-postaya kendisi yeni bir ileti yazar ve yanıt bekler (gelen iletinin "yanıtla"sı kullanılmaz).
3. Ek kanıt: hesabın mesleki belge başvurusundaki ad ve kurum bilgisi sorulur ya da kayıtlı kurum telefonundan aranır. Kimlik belgesi fotoğrafı istenmez.
4. İki kanıt da tamamsa panelden sıfırlanır; gerekçeye hangi iki kanıtın alındığı yazılır (belge içeriği değil).
5. Uzmana kayıtlı e-postasından haber verilir: "Doğrulaman sıfırlandı. Sen istemediysen hemen yaz."

E-postayı bilmek ya da yalnız destek ekibine yazmak sıfırlama için yetmez. Yönetici hesapları bu yoldan sıfırlanamaz. Sıfırlamadan önce açılmış bir oturum anahtarı en çok kendi süresi kadar (Supabase varsayılanı 1 saat) çalışabilir; çalınan telefon bildiriminde bu süre uzmana söylenir.

## 5. Mağaza inceleme hesabı

İnceleyicinin doğrulama uygulaması kurması beklenemez. Genel bir istisna yoktur; yalnız SQL Editor'den, **süreli** (en çok 60 gün) ve **tek deneme ailesine** bağlı izin verilir:

```sql
select public.clinician_mfa_review_set('<uzman deneme hesabı>', '<ebeveyn deneme hesabı>', 30, 'App Review');
select public.clinician_mfa_review_off('<uzman deneme hesabı>');   -- inceleme bitince
```

Bu hesap ikinci adımsız girer ama yalnız o ailenin uydurma kayıtlarını görür; sonradan gerçek bir aile bağlansa bile onun verisi açılmaz. E-posta adresleri bu depoya yazılmaz. Bayrak kapalıyken hiçbir şey yapmak gerekmez.

## 6. Açma sırası

1. İki SQL uygulanır (davranış değişmez; yalnız değişiklik kaydı çalışmaya başlar).
2. Mercek'in yeni sürümü dört platformda çıkar (bayraklar kapalıyken eskisi gibi çalışır).
3. `clinician_mfa` yalnız ekibin deneme uzmanına açılır (`admin_set_user_flag`), dört platformda denenir. Sonra `clinic_access_required` aynı hesapta.
4. Uzmanlara tarih önceden e-postayla bildirilir.
5. Panelden `app.clinic` `min_version` yeni sürüme çekilir. **Bu adım atlanmaz:** eski sürüm kod ekranını bilmez ve boş dönen alanı "klinik yok" sanabilir.
6. Mağaza incelemesi sürüyorsa madde 5'teki izin verilir.
7. `clinician_mfa` herkese açılır, sorun yoksa birkaç gün sonra `clinic_access_required`.

**Geri alma:** bayrak kapatılır; SQL geri alınmaz. Bayrak herkese açıkken kişiye özel "kapalı" kaydı kapıyı açmaz.

## 7. Bilerek dışarıda bırakılanlar

- **Takvim aboneliği** (`calendar-feed`): Google / Apple Takvim ikinci adımı geçemez; gizli adresle çalışır, çocuk adı taşımaz (isteğe bağlı baş harf). Adresin okunması ikinci adım ister.
- **Üyelik ödemesi ve mesleki belge** Edge Function'ları: çocuk verisi vermez.
- **Kendi verisini indirme ve yasal onay:** ikinci adımdan önce de çalışır; indirilen dosyada çocuk kaydı yoktur.
- **Doğrulaması olmayan uzmanın hesap silmesi:** ikinci adım kurdurulmaz, yalnız yeni giriş istenir.
