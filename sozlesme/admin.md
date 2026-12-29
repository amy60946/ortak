# Admin paneli ve KPI (`supabase/migrations/20261023000000_admin.sql`, uygulandı 23 Ekim 2026)

Panel: ayrı depo **`amy60946/admin-panel`** (web). Üç uygulamanın kullanıcıları tek panelden yönetilir. Panel yalnız aşağıdaki `admin_*` fonksiyonlarını çağırır; tablolara doğrudan erişemez.

## Güvenlik kuralları

| Kural | Nasıl |
|---|---|
| Yalnız admin | `admin_users` tablosunda rolü olan hesap. İlk owner SQL Editor'den eklenir (e-posta depoya yazılmaz). |
| İki adımlı doğrulama zorunlu | Her `admin_*` (yalnız `admin_me` hariç) JWT'de `aal = aal2` ister (Supabase MFA, TOTP). |
| Gerekçe zorunlu | Değiştiren her işlem 3–500 karakter gerekçe ister. |
| Denetim kaydı | `admin_audit`: kim, ne, kime, önce/sonra, gerekçe. Yalnız eklenir; owner ve sunucu dahil kimse değiştiremez/silemez. Silinen kullanıcının e-postası kayda yazılmaz. |
| Gizlilik | Mesaj içeriği, fotoğraf, ses, uzman notunun metni panelde **yok**; yalnız sayılar. |
| Kendine/adminlere | Admin kendini askıya alamaz/silemez; admin hesabı önce yetkisi kaldırılmadan askıya alınamaz/silinemez; son owner düşürülemez. |

## Roller

| Rol | Okur | Yapabilir |
|---|---|---|
| `viewer` | her şey (KPI, kartlar, denetim kaydı) | — |
| `support` | her şey | kişiye bildirim, aile/klinik denemesini uzatma, kişiye bayrak, oturumları kapatma, şifre sıfırlama e-postası (kayıt) |
| `finance` | her şey | aileye elle premium ver/kaldır, kliniğe elle üyelik ver/kaldır, deneme uzatma, KPI fiyatları |
| `owner` | her şey | hepsi + askıya alma, hesap silme, genel bayraklar, uygulama ayarı, admin yönetimi |

## Fonksiyonlar

| Fonksiyon | Rol | Ne yapar |
|---|---|---|
| `admin_me()` | herkes | `{role, mfa}` ya da null (panel giriş akışı) |
| `admin_search(q, limit)` | okur | E-posta, ad, çocuk adı, klinik adı ya da kimlik (kullanıcı/aile/klinik/çocuk) ile arar; `%` ve `_` kaçırılır |
| `admin_user(user)` | okur | Hesap (e-posta, kayıt, son giriş, doğrulama, askı), tür, profil/uzman/çocuk, uygulama etkinliği, son 50 olay, son 20 bildirim, cihaz sayısı, bayraklar, denetim kaydı |
| `admin_family(family)` | okur | Aile, erişim durumu (`family_access_of`), abonelik, ebeveynler, çocuklar (bağlı mı, son görülme, oyun kaydı), görev sayıları, klinik paylaşımları, denetim |
| `admin_clinic(clinic)` | okur | Klinik, etkin mi, üyeler, danışan sayıları, abonelikler, ödeme olayları, denetim. `migrations/20261202120000` (uygulandı 2 Aralık 2026): `state` (`admin_customers` ile aynı), `families`, `family_limit`, `locked`; üyeler `clinic_members`'tan (rol üyelikten, `joined_at`; sahip önce) |
| `admin_audit_list(type, target, limit)` | okur | Denetim kaydı |
| `admin_extend_trial(family, gün, gerekçe)` | support, finance | 1–90 gün; bitmişse bugünden açılır |
| `admin_clinic_extend_trial(clinic, gün, gerekçe)` | support, finance | **Süreli sınırsız erişim** (7 Aralık 2026'dan beri; adı tarihsel): 1–90 gün; ücretsiz plandaki kliniğe bugünden açar, süreli erişimi sürene ekler; kilitli aileler açılır, süre bitince klinik yine ücretsiz plana döner. Mağaza aboneliği ya da elle üyeliği olan kliniğe uygulanmaz |
| `admin_notify(user, başlık, metin, gerekçe, app?)` | support | `notifications` (kind `admin_message`) → push. Uygulama hesap türünden seçilir |
| `admin_set_user_flag(user, key, açık/kapalı/null, bitiş, gerekçe)` | support | Kişiye bayrak istisnası (null = sil) |
| `admin_signout(user, gerekçe)` | support | Tüm oturumlar kapanır |
| `admin_log_client('user.password_reset_email', user, gerekçe)` | support | Panelin istemciden gönderdiği şifre sıfırlama e-postasının kaydı |
| `admin_social_check(action, ref, gerekçe, after, dry)` | `view` okur; `approve` / `request_changes` / `delete` owner | Paylaşım ekranı (`social` işlevi üzerinden; `sozlesme/paylasim.md`, `migrations/20261028300000_admin_social.sql`, uygulandı 28 Ekim 2026). İçerik veritabanında tutulmaz; değişiklik servis işlemi başarılı olunca `system` / `social:<id>` olarak denetim kaydına yazılır |
| `admin_grant_premium(family, bitiş, gerekçe)` / `admin_revoke_premium` | finance | Elle premium (`source=manual`, en çok 2 yıl). Etkin mağaza aboneliği varsa reddedilir |
| `admin_clinic_grant(clinic, plan_id, bitiş, gerekçe)` / `admin_clinic_revoke` | finance | `billing_apply('manual', …)` |
| `admin_suspend(user, bitiş?, gerekçe)` / `admin_unsuspend` | owner | `auth.users.banned_until` + oturumlar kapanır |
| `admin_delete_user(user, gerekçe)` | owner | `delete_account` ile aynı gövde (`account_delete_of`); geri alınamaz |
| `admin_set_flag(key, açık, yüzde, açıklama, gerekçe)` / `admin_flags()` | owner / okur | Genel bayrak; yüzde ile kademeli açılış (kullanıcıya sabit) |
| `admin_set_app_config(app, min_version, maintenance, banner, gerekçe)` / `admin_app_config()` | owner / okur | `app_config` anahtarı `app.parent` / `app.child` / `app.clinic` |
| `admin_set_kpi_config(jsonb, gerekçe)` | owner, finance | `app_config.kpi`: `parent_monthly_try`, `parent_yearly_try`, `store_fee_pct` (15), `revenuecat_pct` (1) |
| `admin_list_admins()` / `admin_set_admin(email, rol|null, gerekçe)` | owner | Admin yönetimi |
| `admin_customers(app, kesim, arama, sıralama, azalan, limit, offset)` | okur | Müşteri listeleri (`migrations/20261026600000_admin_customers.sql`, uygulandı 26 Ekim): `{total, segments, rows}`. **parent** (aile): ebeveynler + e-posta, durum (`family_access_of`), bitiş, çocuk/cihaz, görev/onay/aktif gün (30 gün), bekleyen onay; kesimler new, trial, trial_ending (≤3 gün), premium, clinic, expired, pending, at_risk (deneme/premium + 7 gün yok), inactive (14 gün), no_child, no_device. **child** (çocuk): aile, yaş grubu, oyun bağlı mı, seviye, coin, "Yaptım"/onay/aktif gün (30 gün); kesimler new, linked, unlinked, active_7, inactive. Uzman bağlantısı listelerde yoktur, yalnız tek ailenin ekranında görünür (`proposed/20261225160000_admin_customers_links.sql`, öneri; `hukuk_notlari` AD). **clinic**: sahip + e-posta, durum (paid/manual/trial/expired), bitiş, uzman/koltuk, belgeli uzman, danışan, davet/paylaşım/öneri/not (30 gün), aktif gün; kesimler new, trial, trial_ending, paid, manual, expired, no_clients, inactive, at_risk. **Ücretsiz plan ve ekip üyeliği (`migrations/20261202120000_admin_customers_free.sql`, uygulandı 2 Aralık 2026; ücretsiz plan SQL'inden bağımsız, önce ya da sonra):** klinik durumu `clinic_billing_state()`'ten (paid / manual / trial / free / expired; ücretsiz plan SQL'i uygulanınca kapatılmamış ve ücretsiz plandaki klinik `free`, `expired` yalnız elle kapatılan); yeni alanlar `families` (paylaşımı süren aile), `locked` (ücretsiz planda sınırı aşan kilitli aile), `family_limit` (yalnız `free`); yeni kesimler `free` (Ücretsiz), `over_limit` (sınırı aşan; Premium adayı); yeni sıralamalar `families`, `locked`; uzman sayısı, sahip, son görülme, aktif gün ve arama `clinic_members`'tan (etkin üyelik; kodla katılan uzman da sayılır). Arama ad/e-posta/kimlik (`%`/`_` kaçırılır); sıralama yalnız izinli alanlarla; limit en çok 500 (CSV). Mesaj/not içeriği yok |
| `admin_legal_documents()` / `admin_legal_publish(anahtar, sürüm, gerekçe)` | okur / owner | Yasal metin sürümleri, durum (taslak/yayında/eski), onaylayan sayısı (`migrations/20261027200000_legal.sql`, uygulandı 27 Ekim 2026). Yayımlayınca aynı anahtarın önceki yayını eskiye çekilir; onay isteyen metinde kullanıcılar yeniden onaylar. Yayındaki metin değiştirilemez |
| `admin_user_legal(kullanıcı)` | okur | Kullanıcının yasal onayları (anahtar, sürüm, uygulama, zaman, güncel mi) ve KVKK başvuruları |
| `admin_kvkk_requests(durum='open', limit)` / `admin_kvkk_request_log(e-posta, app, kanal, tür, özet, alınış, gerekçe)` / `admin_kvkk_request_update(id, durum, not, gerekçe)` | support | KVKK başvuru kuyruğu (md. 13: 30 gün; açıklar en yakın süreden). E-posta/yazılı/KEP başvurusu kayda alınır (alınıştan 30 gün). Yanıtlanınca/reddedilince kapanır, hesabı varsa `kvkk_answered` bildirimi; ret iç not ister. Yanıt metni e-postayla gider |
| `admin_verifications(durum='pending', limit)` | support | Uzman belge başvuruları (`20261026050000`, uygulandı): uzman, e-posta, klinik, meslek, BACB no, ön kontrol (`auto`), barkod, dosya var mı, önceki ret sayısı; bekleyenler en eskiden (barkod, BACB no ve e-posta içerdiği için yalnız support/owner, 26 Ekim denetimi) |
| `admin_verification_open(id)` | support | Belge yolunu döner ve görüntülemeyi denetim kaydına yazar. Panel bunu doğrudan değil, Edge Function **`verify-doc`** (`{action:'open', id}`) üzerinden çağırır; işlev 2 dk imzalı bağlantı döner. `20261026400000` (uygulandı 26 Ekim) ile `verify` kovası yöneticiye doğrudan kapalı (panel dışından açılıp kayıtsız kalamaz). Karar sonrası dosyaları `verify-doc` `{action:'purge'}` siler (`storage_trash`, `admin_can_review`) |
| `admin_verification_decide(id, onay, ret_nedeni, açıklama, barkod, özet, gerekçe)` | support | Onay → rozet (`clinicians.verified_profession/verified_at`) + bildirim; ret → neden kodu + uzmana açıklama. Özet yalnız `{university, program, degree, graduation_year}`. Dönen belge yolunu panel kovadan **siler** |
| `admin_verification_suspend(uzman, açıklama, gerekçe)` | support | Rozeti askıya alır (şikâyet, BCBA süresi) |
| `admin_intake(aile, gerekçe)` | owner (14 Kasım 2026'dan beri; önce support) | ParentApp tanışma soruları (`20261027120000`, uygulandı 27 Ekim 2026): kişi bazlı yanıtlar (kullanıcı kararı 27 Ekim 2026; 14 Kasım 2026: yalnız owner, `migrations/20261114200000_intake_observation_owner.sql`, uygulandı 14 Kasım 2026); her açılış denetim kaydında (`intake.view`). Sağlık yanıtları (tanı, ilaç) dahil |
| `admin_intake_summary(gün)` | okur | Soru × seçenek dağılımı, yalnız sayılar; sağlık soruları ve rızaya bağlı sekiz haftalık sıklık sorusu (uzman sorusu `child_therapists` 28 Aralık 2026'da kalktı) hariç: yalnız öneri sistemini hazırlamak için kullanılır, istatistik, KPI ya da raporda kullanılmaz (`migrations/20261224230000_intake_summary_scope.sql`, uygulandı 25 Aralık 2026) |
| `admin_child_profile(çocuk, gerekçe)` | owner | Çocuk kaydının içinde "Tanışma yanıtları": çocuk profili (`durumlar.md` P16.1), Türkçe adlar `veri/tanisma_sorulari.json`. Gerekçe zorunlu, her açılış denetim kaydında (`intake.child_view`). Puan ya da tanı gibi gösterilmez; yanıtlanmayan soru "Yanıtlanmadı" (`migrations/20261224190000_child_intake_profile.sql`, uygulandı 25 Aralık 2026) |

Bayrak `parent_sms_verify` (28 Ekim 2026; tanım gerekmez, yoksa kapalı): ParentApp'te uzman bağlandıktan sonra telefon numarası + SMS kodu adımı. Açmadan önce Supabase'de SMS sağlayıcısı (ücretli) ve aydınlatma metni (`hukuk_notlari.md` J). `admin_set_flag('parent_sms_verify', true, 100, …)`.

**Moyo Mercek'te kodu çıktı (27 Aralık 2026, clinic-app etiket `arsiv/kapali-ozellikler-2026-12`): bayrağı açmak yeni Mercek sürümlerinde bir şey göstermez; geri istenirse önce kod etiketten alınır.** Bayrak `clinician_verification` (`20261026050000`, uygulandı; varsayılan **kapalı**): belge incelemesini uygulamalarda görünür yapar. `admin_set_flag('clinician_verification', true, 100, …)` ile herkese, `admin_set_user_flag(uzman, 'clinician_verification', true, …)` ile önce tek uzmana açılır.

**Moyo Mercek'te kodu çıktı (27 Aralık 2026, clinic-app etiket `arsiv/kapali-ozellikler-2026-12`): bayrağı açmak yeni Mercek sürümlerinde bir şey göstermez; geri istenirse önce kod etiketten alınır.** Bayrak `plan_change_suggestions` (ClinicApp, 2 Kasım 2026; varsayılan **kapalı**): Takip planında ailede ekli rutin/göreve "Değişiklik öner" düğmesini gösterir (`akislar.md` 12.1 adım 6–7). ParentApp "Uzmanın değişiklik önerisi" kartını yayınlamadan açılmaz: eski ParentApp değişiklik önerisini yeni görev gibi ekler (çift görev). Açmak: `admin_set_flag('plan_change_suggestions', true, 100, …)`.

**Moyo Mercek'te kodu çıktı (27 Aralık 2026, clinic-app etiket `arsiv/kapali-ozellikler-2026-12`): bayrağı açmak yeni Mercek sürümlerinde bir şey göstermez; geri istenirse önce kod etiketten alınır.** Bayrak `care_plan` (ClinicApp + ParentApp, kullanıcı kararı 11 Kasım 2026 "lansman odağı: ebeveyn eğitimi"; tanım gerekmez, yoksa **kapalı**): Takip Planı'nı (davranış hedefleri, GAS, aile programı, tek gönderim) iki uygulamada **görünür** yapar. Kapalıyken ClinicApp'te Takip Planı bölümü, ona giden yollar ve ana ekrandaki plan nedenleri yok; danışan Ebeveyn Eğitimi'yle açılır (`akislar.md` 12.2). ParentApp aynı bayrağı `client_config('parent')` ile okur (aile tarafı gizlenir; ParentApp penceresi). Veri ve işlevler durur, yalnız arayüz gizlenir. Yeniden açmak: `admin_set_flag('care_plan', true, 100, …)`; önce tek uzmana: `admin_set_user_flag(uzman, 'care_plan', true, …)`. `plan_change_suggestions` yalnız bu bayrak açıkken anlam taşır.

Bayrak `delete_recent_login` (sunucu; kullanıcı isteği 24 Kasım 2026 "hesap silerken şifre yeniden sorulsun"; tanım gerekmez, yoksa **kapalı**; ÖNERİ `proposed/20261124100000_delete_recent_login.sql`, `akislar.md` 28): açıkken `delete_account()` yalnız son 10 dakikada şifreyle giriş yapılmış oturumdan çalışır. Moyo ve Moyo Mercek'in şifre soran sürümleri yayınlanmadan açılmaz (eski sürümde hesap silme "şifreni yeniden gir" hatası verir). Önce tek hesapta `admin_set_user_flag(kullanıcı, 'delete_recent_login', true, …)` ile gerçek cihazda denenir, sonra `admin_set_flag`.

**Moyo Mercek'te kodu çıktı (27 Aralık 2026, clinic-app etiket `arsiv/kapali-ozellikler-2026-12`): bayrağı açmak yeni Mercek sürümlerinde bir şey göstermez; geri istenirse önce kod etiketten alınır.** Bayrak `parent_training` (ClinicApp + ParentApp, kullanıcı kararı 23 Kasım 2026 "ebeveyn eğitimi şimdilik iki uygulamada gizli, kademeli açılabilir"; tanım gerekmez, yoksa **kapalı**; `migrations/20261123100000_mercek_updates.sql`, uygulandı 23 Kasım 2026, `akislar.md` 27.4): ebeveyn eğitimini (`akislar.md` 23) ve Moyo'nun kısa ebeveyn derslerini (22) iki uygulamada **görünür ve çalışır** yapar (kapsam kararı 23 Kasım 2026: lansmanda her yerde kapalı, `akislar.md` 27.4). Kapalıyken Moyo Mercek'te danışan › Ebeveyn Eğitimi, kütüphane ve eğitime giden yollar, Moyo'da eğitim ve ders bölümleri gizli; **sunucu da kapalı** (`migrations/20261123210000_parent_training_off.sql`, uygulandı 24 Kasım 2026, `veritabani.md` 41): eğitim / ders bildirimi yazılmaz, eskileri görünmez, tablolar istemciye kapalı, işlevler boş döner ya da `feature_off` ile reddeder. Veri silinmez. Uygulamalar `client_config('clinic' | 'parent')` ile okur (her pencere kendi arayüzünü bağlar). Sunucu: bildirim motorunun eğitim kuralları (`clinic_training_none`, `clinic_training_draft`; `nudge_rules.feature_flag = 'parent_training'`) bayrağı kapalı kişiye hiçbir şey göndermez (kişi başına `flag_on`). `care_plan` kapalıyken Moyo Mercek danışanı Ebeveyn Eğitimi'yle açıyordu (12.2); iki bayrak da kapalıyken açılış bölümünü Moyo Mercek penceresi seçer. Moyo Mercek hunisinin `first_training` adımı bayrak genelde açık değilken listede yok (`20261123210000`, uygulandı 24 Kasım 2026; kümülatif zincir kırılmasın diye); kişiye özel açılış adımı geri getirmez. Huni › Bildirimler'de bayrağa bağlı kural bayrak kapalıyken "gönderilmez" notuyla görünür (`admin_nudge_stats` `feature_flag`, `flag_on`). Açmak: önce tek kişiye `admin_set_user_flag(kullanıcı, 'parent_training', true, …)`, sonra `admin_set_flag('parent_training', true, yüzde, …)`.

Bayrak `behavior_log_types` (yalnız ClinicApp, 23 Kasım 2026; tanım gerekmez, yoksa **kapalı**; `akislar.md` 27.3): Moyo Mercek'te hedef davranış formunda "Kayıt türü" **çoklu seçim** (Sıklık sayısı · ABC · Süre) açılır. Kapalıyken form tek seçim gösterir ama `log_types: [tür]` yazar; zaten çok türlü bir davranış düzenlenirse çoklu seçim yine görünür (türler sessizce düşmesin). Eski Moyo çok türlü davranışa olay gönderemediği için (akislar 27.3 uyumluluk) **Moyo'nun çoklu tür sürümü (parent-app#42) mağazada yayına girmeden açılmaz**. Açmak: `admin_set_flag('behavior_log_types', true, 100, …)`; önce tek uzmana `admin_set_user_flag(uzman, 'behavior_log_types', true, …)`.

Bayrak `parent_paywall` (yalnız ParentApp, kullanıcı kararı 30 Kasım 2026 "Moyo Ebeveyn ücretsiz, satın alma kodu dursun"; tanım gerekmez, yoksa **kapalı**; `migrations/20261201120000_free_plans.sql`, uygulandı 7 Aralık 2026; `ekonomi.md` 9): kapalıyken Moyo Üyelik ekranını, deneme bandını, "Premium'a geç" çağrılarını, ücretsiz plan kilitlerini (adım, çocuk, ödül, Güneş Taşı, mesaj, davranış kaydı), Aile › Hesap › Üyelik satırını, "Aile davet et"i ve davet kodu girişindeki "deneme 7 gün uzar" metnini gizler; günde bir kendiliğinden açılan üyelik ekranı çıkmaz; `trial_ending` bildirimi açılmaz. RevenueCat kodu durur (geri yükleme / abonelik yönetimi önceki aboneler için Ayarlar'da kalabilir; Moyo penceresinin kararı). Açıldığında eski düzen aynen döner. Sunucu kısıtı ayrıca `app_config.billing.enforce` ile (kapalı kalır).

**Moyo Mercek'te kodu çıktı (27 Aralık 2026, clinic-app etiket `arsiv/kapali-ozellikler-2026-12`): bayrağı açmak yeni Mercek sürümlerinde bir şey göstermez; geri istenirse önce kod etiketten alınır.** Bayrak `report_ai_family_note` (yalnız ClinicApp, kullanıcı kararı 1 Aralık 2026; tanım gerekmez, yoksa **kapalı**; `rapor.md` §3.7, §6.4, `hukuk_notlari.md` V): Rapor 1 "Davranış trendi"nin aile sürümünde "Aile için yorum · yapay zekâ taslağı" kutusu. Kapalıyken kutu hiç görünmez. Aşama 1'de yalnız arayüz ve sayı denetimi, sağlayıcı bağlantısı yok; hukuk ön koşulları kapanmadan açılmaz. Bayrak `report_content_v2` (ClinicApp + ParentApp; yoksa kapalı; `rapor.md` §6.3, Aşama 1b): aileye giden raporda grafik verisi (içerik biçimi v2); açma sırası: (1) sunucu `migrations/20261202100000_report_content_v2.sql` (uygulandı 2 Aralık 2026), (2) v2'yi çizen Moyo sürümü mağazada yayına girer, (3) bayrak açılır. Sunucu v2'yi kabul etmezken Mercek v2 gönderirse `content_invalid` alır; bayrak bunu önler.

Ayar `app_config.clinic_free` (`migrations/20261201120000_free_plans.sql`, uygulandı 7 Aralık 2026; `{"max_families": 3}`, kullanıcı kararı 7 Aralık 2026, önceki 5; `trials_converted` göçün denemeleri ücretsiz plana bir kez çevirdiğini işaretler, elle değiştirilmez): Moyo Mercek ücretsiz planının aile sınırı (klinik toplamı). "Deneme uzat" (`admin_clinic_extend_trial`) artık **süreli sınırsız erişim** verir (destek aracı; ücretsiz plandaki kliniğe de; uygulamada sayaç gösterilmez). Ayar `app_config.billing.referral` (aynı öneri; `false`): Moyo aile davet ödülü kapalı (yeni davet kartı ve kod kullanımı `referral_off`). Aynı öneriyle `nudge_rules` `parent_trial_ending` ve `clinic_trial_ending` kapatıldı (deneme yok; panelden açılabilir). `clinic_billing_state` ücretsiz plandaki kliniği `free` döndürür (önce `expired`); Müşteriler ekranı da aynı durumu gösterir (`migrations/20261202120000_admin_customers_free.sql`). **Panelde adlar (8 Aralık 2026):** klinik planı `trial` = "Süreli erişim" (deneme değil; destek aracı), `solo` = "Pro"; aile tarafında `trial` ve `expired` durumlarının ikisi de "Ücretsiz" görünür (Moyo Ebeveyn ücretsiz; sunucu durum adları değişmedi).

**Moyo Mercek'te kodu çıktı (27 Aralık 2026, clinic-app etiket `arsiv/kapali-ozellikler-2026-12`): bayrağı açmak yeni Mercek sürümlerinde bir şey göstermez; "Aboneliği yönet" doğrudan mağazanın abonelik sayfasını açar; geri istenirse önce kod etiketten alınır.** Bayrak `cancel_flow` (ClinicApp, 18 Kasım 2026; tanım gerekmez, yoksa **kapalı**): Üyelik ekranında "Aboneliği yönet"i doğrudan Apple'ın abonelik sayfası yerine iptal öncesi pencereyle açar; iptal edilmiş üyelik kartını ve ödeme sorunu bandını gösterir (`akislar.md` 26 aşama 1). Teklif (indirim, ücretsiz ay) içermez. Açmak: `admin_set_flag('cancel_flow', true, 100, …)`; önce tek uzmana: `admin_set_user_flag(uzman, 'cancel_flow', true, …)`. TestFlight'ta gerçek cihazda denenmeden herkese açılmaz.

**Moyo Mercek bu bayrağı artık okumaz (27 Aralık 2026):** cihazda planlama kalktı, hatırlatmaları yalnız sunucu gönderir; açılacak bayrak **`nudges_server_clinic`** (aşağıda). Mercek'te yalnız iki kural kullanılır: `invite_none` ve `invite_expiring`; eğitim kuralları `parent_training` kapalı olduğu için çalışmaz. Bayrak `lifecycle_nudges` (ClinicApp, 18 Kasım 2026; tanım gerekmez, yoksa **kapalı**): cihazda planlanan hatırlatmaları (ilk davet, süresi dolan davet, ilk eğitim, taslak eğitim, deneme bitişinden 3 gün önce), davet sonrası izin açıklamasını ve Ayarlar › Bildirimler anahtarını açar (`akislar.md` 25 aşama 1). Açıkken iOS bildirim izni girişte değil, ilk davetten sonra sorulur. Kapatılınca cihazdaki planlı hatırlatmalar bir sonraki açılışta silinir. Sınırlar (hafta içi 08:30–19:00, günde 1, 7 günde 2, üç yanıtsız hatırlatmadan sonra 14 gün ara, %10 karşılaştırma grubu) şimdilik uygulamada sabit; kullanıcı kararı bekliyor.

Bayrak `nudges_server` (sunucu bildirim motoru, uygulandı 22 Kasım 2026, `migrations/20261120230000_nudge_engine.sql`, 20 Kasım 2026; tanım gerekmez, yoksa **kapalı**): otomatik, kişiye göre seçilen hatırlatmaları (`nudge_run`, aşağıda "Otomatik bildirim motoru"; kurallar `akislar.md` 25 "Sunucu motoru") açar. Kişi başına değerlendirilir (`flag_on`: kişiye istisna → genel bayrak + yüzde). Ürüne özel anahtar `nudges_server_parent` / `nudges_server_clinic` genel bayrak ya da kişiye istisna olarak **tanımlıysa** o ürün için `nudges_server`'ın yerine geçer (ör. yalnız Moyo Mercek: `admin_set_flag('nudges_server_clinic', true, 100, …)`; yalnız Moyo: `nudges_server_parent`). Kapalıyken motor hiçbir şey yazmaz. Önce tek kişiye: `admin_set_user_flag(kullanıcı, 'nudges_server', true, …)`. Moyo Mercek bu bayrağı `client_config('clinic')` ile okur: `flags.nudges_server_clinic ?? flags.nudges_server` açıksa cihaz içi planlamayı (`lifecycle_nudges`) kapatır (Mercek penceresinin işi). Açmadan önce: kural metinleri Marketing §7.1 / hukuk_notlari N gözden geçirmesi, ParentApp'in `nudge` bildirimini açması (`data.nudge`).

## KVKK işletme ve izleme (`migrations/20261102200000_kvkk_ops.sql`, 2 Kasım 2026, **uygulandı**: canlıda doğrulandı 10 Kasım 2026)

| Fonksiyon | Rol | Ne yapar |
|---|---|---|
| `admin_retention_status(limit)` | okur | İmha ayarı (`app_config.retention`), pg_cron var mı, son çalışmalar (`retention_runs`). Panel: Hukuk › Saklama ve imha |
| `admin_retention_dry_run(gerekçe)` | owner | Şimdi kuru çalıştır: yalnız sayar, imha kaydına ve denetim kaydına (`retention.dry_run`) yazar. Gerçek silme yalnız gece işinde ve `live` açıkken |
| `admin_set_retention_config(jsonb, gerekçe)` | owner | Süreler ve `live`. Bilinmeyen anahtar, tam sayı olmayan ve alt sınırın altı reddedilir (imha kaydı ≥ 1095 gün, denetim kaydı ≥ 365, kullanım ≥ 400 …). `live` yalnız avukat süreleri onaylayınca açılır (`hukuk/42`) |
| `admin_user_export(kullanıcı, gerekçe)` | support | KVKK erişim başvurusu için "Verimi indir" ile aynı JSON; denetim kaydına `user.data_export`. Panel: kullanıcı kartı › Verilerini indir (KVKK). Dosya başvurana güvenli yoldan iletilir, sonra silinir |
| `admin_log_export(ne, satır, gerekçe)` | okur | Panelden toplu indirmenin kaydı (`export.csv`, hedef `system`/`customers.<app>`, satır sayısı). Müşteriler › CSV indir gerekçe ister ve "işin bitince dosyayı sil (en geç 30 gün)" uyarısı gösterir |
| `admin_health()` | okur | Sistem sağlığı (`ops_health`, `veritabani.md` 23). Panel: Sistem sağlığı ekranı + Özet'te uyarı bandı |

### Destek (`migrations/20261102210000_support.sql`, 2 Kasım 2026, **uygulandı**: canlıda doğrulandı 10 Kasım 2026; kullanıcı kararı: sayfada form)

| Fonksiyon | Rol | Ne yapar |
|---|---|---|
| `admin_support_requests(durum='open', limit)` | support | Destek kuyruğu: `open` (yeni + işlemde), `answered`, `closed`, `spam`, `all`, `kvkk` (konu "Kişisel veriler (KVKK)", kapanmamış ve istenmeyen olmayan; 30 günlük süresi en yakın önce). Öteki sekmeler son iletiye göre en yeni önce (destek kutusu önerisinden önce `open` en eski önceydi). Kanal (`form` / `email`), konu satırı, son ileti, KVKK süresi, mesaj sayısı. E-posta ve mesaj içerir (kişinin ekibe yazdığı metin; aile mesajı değildir) → yalnız destek rolü ve sahip |
| `admin_support_update(id, durum, iç not, gerekçe, konu=null)` | support | Durum (new/in_progress/answered/closed/spam), iç not ve konu (konu `privacy` olunca KVKK sayacı açılıştan 30 gün); denetim kaydına `support.update` (durum ve konu), hedef `system`/`support:<D-no>` (e-posta ve mesaj yazılmaz) |
| `admin_support_thread(id)` | support | Konuşma: talep, iletiler (gelen / giden / iç not; otomatik yanıt; gönderen doğrulaması; ekler yalnız ad ve boyut; gönderim durumu), aynı adresten önceki talepler (en çok 10), aynı e-postayla kayıtlı hesap (ebeveyn / uzman / ikisi) |
| `admin_support_reply(id, gövde, kapat)` | support | Yanıt (Edge Function `support` `/support/reply` çağırır; panel doğrudan çağırmaz): giden ileti, durum Yanıtlandı ya da Kapandı, denetim `support.reply` (gövde ve e-posta yok); gönderilemezse talep İşlemde'ye döner |
| `admin_support_note(id, metin)` | support | İç not (kişiye gitmez); denetim `support.note` (metin yok) |
| `admin_support_canned()` · `admin_support_canned_save(id, başlık, metin, sıra, gerekçe)` · `admin_support_canned_delete(id, gerekçe)` | support | Hazır yanıtlar (beş tohum; panelden ekle / düzenle / sil, gerekçeli; denetimde başlık ve sıra) |

Akış: herkese açık **`https://moyoapp.com.tr/destek`** (panelin Worker'ı, Cloudflare route'u; panel adresindeki eski `/destek` buraya 301; JavaScript'siz form: uygulama, konu, e-posta, isteğe bağlı ad, mesaj, "18 yaşından büyüğüm", gizli tuzak alanı, doldurma süresi) → Edge Function **`support`** (POST; gövde en çok 20 000 karakter) → `support_requests` → **ekibe uyarı** (yeni talepte `SUPPORT_NOTIFY_TO` adresine tek satır: talep no `D-…`, uygulama, konu, "Panelde aç"; kişinin e-postası, adı ve mesajı uyarıya girmez; Resend ya da test SMTP'si; başarısız uyarı talebi düşürmez; adres tanımlı değilse ya da `@moyoapp.com.tr` ise gitmez, eski `destek@` varsayılanı kalktı) → panel **Destek** ekranı. Sabit adres `…/functions/v1/support` (GET) `LEGAL_PUBLIC_URL` köküne `/destek` olarak yönlenir: App Store **Support URL** ve uygulamalardaki "Yardım ve iletişim" bunu kullanır (alan adı gelince uygulama sürümü gerekmez). **Sınırlar** (`migrations/20261121110000_support_invite_limits.sql`, 21 Kasım 2026, güvenlik denetimi; önce saatte toplam 60 tek sayaçtı, tek kişi formu herkese kapatabiliyordu): kaynak başına saatte 5 ve 24 saatte 15 (`too_many_source`); e-posta başına 24 saatte 3 (`too_many`; kaynak biliniyorsa yalnız aynı kaynaktan açılanlar sayılır, kaynak yoksa yalnız kaynaksız açılanlar: başkası bir kişinin adresini yazarak onun formunu kapatamaz; KVKK konusu muaf); kaynaksız talepler (eski işlev, secret ya da adres yok) paylara ek olarak kendi ortak kovasında saatte 30, KVKK 10 (`busy`); genel saatte 300 yalnız son çare ("istenmeyen" işaretlenenler ve KVKK sayılmaz, `busy`; doluyken son bir saatte yazmamış ve geniş ağından (IPv4 /24, IPv6 /48) da yazılmamış bilinen kaynak yine bir talep açar, sert tavan saatte 600); sınır iletileri destek@moyoapp.com.tr adresini önerir; sayaçlar danışma kilidiyle sıraya alınır (paralel istek aşamaz); "Kişisel verilerim (KVKK)" ayrı paydan saatte 100 (genel sınır dolsa da kabul, kaynak sınırına tabi; doluyken aynı ilk kez yazan kuralıyla bir KVKK talebi, sert tavan saatte 200). Kaynak: Worker gönderenin adresini (`CF-Connecting-IP`) `x-moyo-client-ip` ile ve paylaşılan secret `SUPPORT_FORWARD_KEY`'i `x-moyo-forward-key` ile iletir; işlev adrese yalnız anahtar sabit sürede eşleşirse güvenir, yoksa (her doğrudan çağıran gibi, `cf-worker` başlığına bakılmaz) kendi gördüğü adresi kullanır; secret tanımlı değilse kaynak yok (kaynaksız kova; `CANLIYA_ALMA` 1.4). Adres ayrıştırılır (IPv4'e eşlenmiş IPv6 → IPv4) ve düz saklanmaz: günlük rastgele tuzla SHA-256 (`support_requests.source_hash`, IPv6 /64; geniş ağ için ikinci özet `source_wide_hash`, yalnız ilk kez yazan istisnasında bakılır), sayımda bugünün ve dünün tuzu (gün dönümünde sayaç sıfırlanmaz), tuz ve özetler 2 gün sonra silinir, panel kuyruğu özetleri göstermez. **Davet e-postası sınırları** (aynı öneri; `invite-email`): alıcı başına 24 saatte 3, 7 günde 6 (`rate_recipient`; bir davetin 3 gönderimi sığar; Gmail, Proton, Yandex (alan adları ve `.` = `-`), Apple (me.com / mac.com = icloud.com), Türkçe karakterli alan adının Unicode / Punycode yazımları, `+etiket`, tırnak, sondaki nokta ve görünmez karakter takma adları tek alıcı; Fastmail alt alan adı adreslemesi birleşmez), uzman başına 24 saatte 20 ve ilk 24 saatte 5 (`rate_clinician`), sistem payı yerleşik hesaplara saatte 200, yeni hesaplara ayrı 60 (`rate_global`; yerleşik olmayan hesabın, deneme süresindeki uzman dahil, kayan 24 saatteki ilk 2 gönderimi bu pay dolu diye reddedilmez, sert tavan 150); davet adresi oluşturulurken biçim denetlenir ("E-posta adresi geçersiz"; yerel kısım ASCII ve RFC atext işaretleri, `&` `=` dahil; Türkçe karakterli alan adı kabul; görünmez karakter, bölünmez boşluk, tırnak, ayraç, çift ya da sondaki nokta reddedilir). Uzman adı, unvanı ve klinik adı e-postada temizlenir (bağlantı, adres, başka alfabelerin noktaya benzeyen karakterleri ve 5+ haneli telefon numarası çıkar; geriye ad kalmazsa "Uzmanınız", klinik adı yazılmaz). Worker'ın 404/502 sayfaları `no-store`. Sistem sağlığı: 2 günden uzun yanıtsız talep sarı; son 24 saatte kaynaksız talep geldiyse "Destek formu kaynak sınırı" sarı (`SUPPORT_FORWARD_KEY` eksik ya da eski `support` işlevi yayında; `CANLIYA_ALMA` 1.4). Saklama: kapanan 2 yıl, istenmeyen 30 gün (gece imha işi, `support_days`). Spam artarsa: Cloudflare Turnstile (ücretsiz; secret Supabase'e). Benchmark: Zammad web formu ve tuzak alanı, osTicket konu seçimi, Chatwoot yanıt süresi notu, laravel-honeypot doldurma süresi, Apple 1.3/1.5 ve App Store Connect Support URL açıklaması.

**Destek kutusu** (`migrations/20261122100000_support_inbox.sql`, uygulandı 22 Kasım 2026, canlıda denendi; kullanıcı kararları 1A–5A; `veritabani.md` §39): `destek@moyoapp.com.tr`'ye gelen e-posta da kutuya düşer (Cloudflare Email Routing → Worker `admin-panel` → `support` `/support/inbound`). Panel: iki bölmeli kutu, sekmeler Açık · Yanıtlandı · Kapanan · İstenmeyen · KVKK · Tümü; konuşmada gelen / giden / iç not, otomatik yanıt etiketi, "Gönderen doğrulanamadı" (`auth = fail`), ekler yalnız ad ve boyut (içerik saklanmaz), gönderilemeyen yanıtta "Yeniden gönder"; yazma alanı Yanıt / İç not, hazır yanıt seçici, Gönder · Gönder ve kapat (Kimden `Moyo Destek <destek@>`, konu `Re: … [D-XXXXXX]`). Yanıt panelden gider (`/support/reply` → Resend); kişi yanıt verince aynı konuşmaya eklenir, Yanıtlandı / Kapandı talep yeniden açılır (Yeni). **Durumlar:** Yeni → İşlemde → Yanıtlandı (kişiden yanıt bekleniyor) → Kapandı; İstenmeyen (aynı adresten 24 saatte 20'den fazlası kendiliğinden; istenmeyene yanıt gönderilmez). **Otomatik "alındı" yanıtı** yalnız yeni konuşmanın ilk e-postasına (otomatik iletilere, alan adımıza, doğrulaması başarısız gönderene ve aynı adrese 24 saatte 3'ten fazla gitmez). **Ekip uyarısı** yeni e-posta talebinde ve yeniden açılmada, içeriksiz ("Yeni destek talebi D-XXXXXX" / "Destek talebine yeni ileti D-XXXXXX" + panel bağlantısı). **KVKK:** konu "Kişisel veriler (KVKK)" olunca (formda seçilince ya da panelde konu değişince) 30 günlük süre talebin ulaştığı günden işler; KVKK sekmesi ve Hukuk › KVKK başvuruları'ndaki "Destek kutusundan gelen KVKK talepleri" kartı `admin_support_requests('kvkk')` okur. **Hazır yanıtlar:** beş tohum (Şifre sıfırlama, Aboneliği iptal etme, Uygulama hatası, Uzman hesabı, KVKK başvurusu alındı), panelden düzenlenir. Sistem sağlığı `support_mail` ("Destek e-postası"): son 24 saatte gönderilemeyen ya da 15 dakikadır bekleyen giden ileti veya sınır nedeniyle alınmayan gelen e-posta sarı. Destek kutusu canlıya alınana kadar ekip yanıtı eski yolla verir (e-posta uygulamasında taslak; `CANLIYA_ALMA` 1.4).

### Davet ödülleri (`migrations/20261103200000_referral_codes.sql`, uygulandı 3 Kasım 2026; kullanıcı kararı: kod havuzu, elle giriş yedek)

| Fonksiyon | Rol | Ne yapar |
|---|---|---|
| `admin_referral_overview()` | herkes | Davet KPI'ları (kod oluşturulan / kullanılan / abone olan, verilen ödül ayı), kod bekleyen ödüller (aile, tarih, aylık/yıllık), son gönderilenler (kodun son 4 karakteri), havuz ve partiler |
| `admin_offer_codes_add(kodlar, ürün, son tarih, parti, gerekçe)` | finance | App Store Connect'ten indirilen tek kullanımlık kod dosyası; bekleyenlere hemen atanır |
| `admin_offer_codes_remove(parti, gerekçe)` | finance | Yanlış yüklenen partinin atanmamış kodlarını ya da süresi geçmiş kodları siler |
| `admin_referral_send_code(ödül, kod?, gerekçe)` | finance, support | Tek ödüle havuzdan ya da elle kod (yedek) |

Panel ekranı **Davetler** (`#/davet`). Kodun tamamı panelde ve denetim kaydında görünmez (kodu yalnız aile ParentApp davet sayfasında görür). Sistem sağlığı "Davet ödülü kodları" satırı havuz azalınca uyarır. Ekip işi: App Store Connect › ParentApp › aylık ve yıllık ürün › Offer Codes › "1 ay ücretsiz" (mevcut aboneler) › tek kullanımlık kodlar → dosyayı indir → panelde Davetler › "Kod dosyası yükle" (ürün ve son tarih seçilir). Kodlar en çok 6 ay geçerli; havuz 14 günden az kalan kodu atamaz.

### İzleme ve alarm

Benchmark (2 Kasım 2026; kaynaklar DURUM satırında): Supabase Free'de log 1 gün ve uyarı kuralı yok, Log Drains yalnız Pro+ ve ücretli → **dışarıdan yoklama** + **içeride denetim işlevi** seçildi (Sentry/Healthchecks deseni).

1. `ops_health()` her denetimi ok / info / warn / fail olarak döner (kişisel veri yok).
2. Edge Function **`health`** (Verify JWT kapalı): 200 ya da 503 + yalnız genel durum.
3. **GitHub Actions** `ortak/.github/workflows/saglik.yml`: her saat :41'de yoklar; 503 ya da yanıt yoksa iş kırmızı biter, GitHub e-posta gönderir (bildirim, dosyadaki zamanlamayı en son değiştiren hesaba gider; e-posta gelmiyorsa kullanıcı dosyadaki dakikayı GitHub'da bir kez değiştirsin). İşlev yayında değilse (404) yeşil biter.
4. İsteğe bağlı ikinci kanal (telefona anlık): **Sentry Uptime** (ücretsiz planda 1 izleyici, 1–60 dk aralık) → adres `…/functions/v1/health`, anahtar konmaz. Kurulursa `hukuk/41-alt-isleyenler.md`'ye eklenir (kişisel veri gitmez).
5. Gece imha işi kendi sonucunu `retention_runs`'a yazar; `ops_health` son 26 saatte çalışmadıysa sarı, hata verdiyse kırmızı. Ayrı çalışan günlük silme işleri (yarım Google / Apple kaydı, trafik kaydı, hatırlatma kaydı) sildikleri sayıyı aynı tabloya `job` tetiğiyle yazar (`migrations/20261224100000_retention_job_log.sql`); sağlık denetimi bu satırlara bakmaz.
6. Destek formu kaynağı (`support_source`, "Destek formu kaynak sınırı"): son 24 saatte "istenmeyen" olmayan kaynaksız destek talebi varsa sarı. Anlamı: `SUPPORT_FORWARD_KEY` Worker'da ve Supabase'de yok ya da eski `support` işlevi yayında; o arada bütün form saatte 30 talep (KVKK 10) kaynaksız kovayı paylaşır. Yapılacak: anahtarı iki yere ekle, `support`'u yeniden yayınla (`CANLIYA_ALMA` 1.4); son kaynaksız talep 24 saati geçince yeşile döner.
7. Destek e-postası (`support_mail`, "Destek e-postası"; destek kutusu, `migrations/20261122100000_support_inbox.sql`, uygulandı 22 Kasım 2026): son 24 saatte gönderilemeyen ya da 15 dakikadır bekleyen giden ileti (otomatik yanıt ya da panelden yanıt) veya sınır nedeniyle alınmayan gelen e-posta varsa sarı; ayrıntıda yalnız sayılar. Yapılacak: gönderilemeyen yanıtı panelde "Yeniden gönder"; sürerse Supabase › Edge Functions › `support` günlüğündeki kısa koda bak (`not_configured` = `RESEND_API_KEY` yok, `resend_403` / `resend_422` = gönderen adres Resend'de doğrulanmamış, `SUPPORT_FROM`). "Destek talepleri" satırı (2 günden uzun yanıtsız) artık son iletiye göre sayılır: yeniden açılan eski talep hemen sarı olmaz.

### Uygulama hata kaydı (`migrations/20261225160000_app_errors.sql`, uygulandı 25 Aralık 2026; **kapalı gelir**; test `test_app_errors.sql`)

Moyo ve Moyo Mercek'te bozulan ekran Sistem sağlığı → "Uygulama hataları"nda görünür. Uygulamanın ne gönderdiği `akislar.md` 9.1. Kayıt gün + sürüm + hata satırı ve sayaçtır; kişi, cihaz, IP, saat ve hata iletisi yoktur.

| Fonksiyon | Rol | Ne yapar |
|---|---|---|
| `track_app_errors(app, platform, errors)` | giriş yapmış ebeveyn / uzman | Sayaç yazar; kapalıyken 0 döner. Günde uygulama başına en çok 300 farklı satır |
| `admin_app_errors(days 7/30/90)` | bütün roller | `{on, legal_ready, days, capped, errors:[{fp, state, app, kind, cls, place, n, before, first_day, last_day, screens, releases, os}], releases:[{app, platform, version, build, n, kinds}]}` |
| `admin_app_error_mark(fp, on, reason)` | owner | "Bakıldı" / geri al; denetim kaydına geçer |
| `admin_health()` | bütün roller | Açıkken `app_errors` satırı en üste eklenir (en çok sarı) ve Özet uyarı bandına düşer. `ops_health()` ve saatlik dış alarm değişmez |

**Uyarı:** son 7 günde ilk kez görülen hata (`new`); "Bakıldı" denen hatanın daha yeni sürümde ya da işaretlenmemiş platformda yine görülmesi (`back`); dün ve bugün en az 10 kez ve önceki 7 günün ortalamasının 3 katı görülmesi (`spike`). Sunucu çağrısı hatası 5 kez görülmeden `new` ya da `back` olmaz. Aynı hata, sürüm ve satır numarasından bağımsız tek satırda toplanır (uygulama + tür + sınıf + konum).
Benchmark: gruplama [Sentry](https://docs.sentry.io/concepts/data-management/event-grouping/) (kendi kodundaki işlevler), uyarı türleri [Crashlytics](https://firebase.google.com/docs/crashlytics/alerts-default) (yeni, geri gelen, hızla artan); oradaki "oturumların %1'i ve 25 kullanıcı" eşiği bizim ölçeğimiz için küçültüldü.

**Açma sırası:** (1) SQL çalışır. (2) Moyo ve Moyo Mercek'in gönderen sürümü yayımlanır. (3) Gizlilik metninin hata kaydı maddesi yayımlanır; yayın SQL'i `app_config.app_errors.legal_ready` = true yazar. (4) Panel → Ayarlar → Bayraklar → `app_errors` açılır. (3) olmadan sunucu bayrağı reddeder (hint `legal_pending`), kişiye özel istisna da açılamaz.
**Saklama:** en çok 90 gün (`app_errors_prune()`, her gece; 89 günü dolan silinir). Uzatmak metin değişikliği ister.

### Hesap güvenliği (`migrations/20261228150000_account_mfa.sql`, `migrations/20261228160000_clinic_access_log.sql`, 28 Aralık 2026; uygulandı 29 Aralık 2026; ayrıntı `uzman-guvenligi.md`)

| RPC | Rol | Ne |
|---|---|---|
| `admin_account_mfa_reset(user, reason)` | owner, support | Telefonunu ve kurtarma kodlarını kaybeden uzmanın ya da ebeveynin iki adımlı doğrulamasını ve oturumlarını siler. Panel, kimlik denetiminin iki kanıtı (`uzman-guvenligi.md` 4) işaretlenmeden uygulamaz ve hangi kanıtın alındığını gerekçeye ekler. Doğrulaması olmayan hesapta ve yöneticide reddeder. Denetim: `account.mfa_reset` |
| `admin_clinic_access(reason, child, clinician, days 1..1830)` | owner | Uzman erişim kaydı: `at, clinician_id, clinician, clinic, child_id, action, area, n, platform`; en çok 1000 satır, en yeni üstte. Çocuk ya da uzman zorunlu. Bakış da denetim kaydına yazılır: `clinic_access.view` |

Bayraklar (Panel › Özellikler): `account_mfa` (iki uygulamada isteğe bağlı ayarı gösterir), `clinic_access_required`. İkisi de kapalı gelir; açma sırası `uzman-guvenligi.md` 6 (önce `app.parent` ve `app.clinic` `min_version`).

## Uygulamaların okuması: `client_config(app)`

Her uygulama açılışta (ve ön plana gelince) çağırır: `{"app": {"min_version", "maintenance", "banner"}, "flags": {"<key>": true|false}}`.

- `min_version` uygulama sürümünden büyükse: "Güncelleme gerekli" ekranı (App Store'a gider).
- `maintenance = true`: "Kısa bir bakım yapıyoruz" ekranı.
- `banner`: üstte kapatılabilir duyuru.
- Bayrak sırası: kişiye istisna (süresi dolmamış) → genel bayrak (açık + yüzde) → kapalı.

## KPI tanımları

Kaynak: `activity_days` (her gün `track_session` bir satır yazar; geçmiş seri bu göçten sonra birikir), `user_activity`, `families`, `children`, `tasks`, `completions`, `family_subscriptions`, `billing_subscriptions`, `clinic_*`, `app_events`, `notifications`, `push_tokens`.

| KPI | Tanım | Fonksiyon |
|---|---|---|
| DAU / WAU / MAU | Uygulama başına bugün / son 7 / son 30 günde en az bir oturumu olan kişi | `admin_kpi_summary` → `active` |
| Yapışkanlık | DAU / MAU | aynı |
| Yeni | Son N günde açılan aile, ilk kez oyunu açan çocuk, klinik, uzman | `new` |
| Aktif abonelik | Mağaza premium aileler (aylık / yıllık), elle premium, ücretli klinik, elle klinik, denemedeki klinik | `revenue` |
| MRR (aylık tekrarlayan gelir) | Brüt: aylık × fiyat + yıllık × fiyat / 12 (aile fiyatları `app_config.kpi`, klinik `billing_plans.price_try`). Net: brüt × (1 − mağaza %15) × (1 − RevenueCat %1). Tahmindir; gerçek tahsilat App Store Connect raporlarındadır | `revenue.mrr_*` |
| Deneme → ücretli | Denemesi son N günde biten ailelerden bugün mağaza premium olanların oranı. Moyo Ebeveyn 7 Aralık 2026'dan beri ücretsiz (deneme yok): yalnız eski kayıtları sayar. Huni ve kıyas ekranında yerine Moyo Mercek için "Kayıt → ücretli" (`signup_to_paid`, aşağıda; 8 Aralık 2026) | `trial` |
| Kayıp (churn) | Son N günde süresi biten/iade edilen aile abonelikleri; üyeliği biten klinikler | `churn` |
| Etkileşim | Oluşturulan görev, tamamlanan, onaylanan, onay oranı, onay süresi ortancası (dk), aktif çocuk, bildirim okunma oranı, bildirim açık kullanıcı | `engagement` |
| Klinik | Etkin paylaşım, danışanı olan klinik, öneri, not, rızası geri alınan | `clinic` |
| Uygulama bazında | ParentApp (aile, abone, deneme, gelir, görev/onay, ödül, bildirim), GameApp (çocuk, bağlı cihaz, aktif çocuk, "Yaptım", ödül isteği, bildirim), ClinicApp (klinik, uzman, ücretli/deneme/elle, gelir, paylaşım, öneri, not, bildirim) + toplam gelir | `admin_kpi_apps(gün)` (`migrations/20261024000000_admin_fixes.sql`, uygulandı 24 Ekim) |
| Aile davet hunisi | Son N günde oluşturulan aile davetleri: gönderildi → açıldı → kayıt/kod → çocuk paylaşıldı; süresi dolan, uzmanın iptal ettiği, ailenin reddettiği. Toplam, paylaşım yoluna ve uzmana göre (durumlar P15) | `admin_kpi_invites(gün)` (`migrations/20261026200000_admin_invite_funnel.sql`, uygulandı 26 Ekim) |
| Günlük seri | Gün × uygulama: aktif ve yeni kullanıcı (en çok 1 yıl) | `admin_kpi_daily(from, to)` |
| Elde tutma | İlk görülme haftası kohortu; G1/G7/G30 = ilk günden 1/7/30 gün sonra yeniden aktif olanların oranı (henüz dolmamışsa boş) | `admin_kpi_retention(hafta)` |
| Huniler | **parent:** kayıt → e-posta onayı → çocuk eklendi → cihaz bağlandı → ilk görev → ilk onay → ücretli. **child:** eklendi → bağlandı → oyunu açtı → ilk "Yaptım" → ilk onay → 7. gün aktif. **clinic:** açıldı → ilk aile → ilk öneri → ilk not → ücretli | `admin_kpi_funnel(app, from, to)` |
| Huni (App Store → yenileme; uygulandı 22 Kasım 2026, `20261120220000`) | Kümülatif adımlar, ilk adıma ve öncekine göre %, önceki adımdan medyan saat, adımda kalanların son ekranı, iptal nedeni, kpis `{value, n}`; adım tanımları aşağıda "Huni, abonelik sağlığı ve kıyas" | `admin_funnel(ürün, from, to)`, `admin_funnel_people` |
| Abonelik sağlığı (uygulandı 22 Kasım 2026, `20261120220000`) | Aktif ücretli, denemede, deneme → ücretli, yeni, kayıp, 30 günlük kayıp, yenileme, iade, ödeme sorunu, MRR (aylık eşdeğer), ARPU, plan ve hafta kırılımı | `admin_subscription_health(ürün, from, to)` |
| Kıyas (uygulandı 22 Kasım 2026, `20261120220000`) | Anahtar başına dış kaynaklı değer ve aralık (`low`–`high`), iyi yönü (`better`); yalnız iç karşılaştırma | `admin_benchmarks()` |
| Otomatik bildirim (uygulandı 22 Kasım 2026, `20261120230000`) | Kural başına gönderilen, açılan, 72 saatte hedefe geçen; karşılaştırma grubu ve fark (yüzde puanı) | `admin_nudge_stats(ürün, from, to)` |
| Tanıtım siteleri (öneri 11 Aralık 2026, `20261211100000`) | Gün başına sayfa görüntüleme, giriş (ziyaret yaklaşığı), düğme tıklaması; en çok görülen sayfalar, kaynak siteler, kampanyalar (utm), cihaz türü; önceki eşit dönemle fark. Çerezsiz, kişi sayılmaz | `admin_site_stats(gün, site)` |
| Özellik kullanımı | En sık olaylar ve kullanıcı sayısı (`track_events`) | `admin_kpi_events(app, gün, limit)` |

Klinik sınırı: KPI'lar ürün kullanımını ölçer; hiçbir gösterge çocuk için tanı, zekâ ya da dikkat puanı değildir ve panelde çocuk bazında puan gösterilmez.

## Tanıtım siteleri: çerezsiz ziyaret sayımı (öneri `migrations/20261211100000_site_analytics.sql`, 11 Aralık 2026, **uygulandı 11 Aralık 2026** (kullanıcı); test `test_site_analytics.sql`; Edge Function `site-beacon`, Verify JWT kapalı)

Kullanıcı isteği 11 Aralık 2026: moyoapp.com.tr (Moyo Ekosistemi, Moyo Ebeveyn, blog) ve mercek.moyoapp.com.tr ziyaretleri panelde ölçülsün. Seçim: **kendi sunucumuzda, çerezsiz, toplu günlük sayım** (Plausible / Cloudflare Web Analytics yaklaşımı). Google Analytics ve reklam pikselleri yok: `hukuk/45` izlemeyi çerez onayına bağlar, `hukuk/40` "analiz çerezi kullanmayız" der, ürün çocuk ve aile odaklı. GA4 ya da piksel gerekirse önce onay bandı + politika güncellemesi + avukat (`hukuk_notlari.md` W).

- **Ne sayılır:** sayfa görüntüleme (`view`: yol, cihaz türü), siteye giriş (`entry`: dışarıdan ya da kaynaksız gelen ilk sayfa; yönlendiren alan adı, `utm_source` / `utm_medium` / `utm_campaign`), düğme tıklaması (`cta`: `appstore`, `googleplay`, `mercek-kayit`, `mercek-kod`, `mercek-giris`, `mercek`, `ebeveyn`, `moyo`, `eposta`). Her biri gün × site × yol × tür × … satırında `n` sayacını artırır (`site_daily`).
- **Ne sayılmaz / tutulmaz:** ziyaretçi kimliği, çerez, yerel depolama, IP, tarayıcı bilgisi, tam adres (yalnız yol; sorgu ve # atılır), davet sayfası (`/davet/`, `/d/`; içinde davet anahtarı var), "Do Not Track" ya da "Global Privacy Control" açık tarayıcı, otomatik tarayıcı (`navigator.webdriver`) ve bilinen botlar. Tekil ziyaretçi sayılamaz; "giriş" ziyaret sayısının yaklaşığıdır.
- **Yazma:** yalnız `site-beacon` (service role) → `site_track(...)`; site istemcinin yazdığından değil isteğin `Origin` başlığından. Gün başına en çok 20 000 farklı satır (dolunca yalnız var olan satırlar artar). Yol 80 karakter, `^/[a-z0-9/_.-]*$` dışı `/(diğer)`.
- **Okuma:** `admin_site_stats(gün = 30, site = null | 'moyo' | 'mercek')` → `{from, to, days_count, site, totals {views, entries, cta}, prev {…önceki eşit dönem}, days [{day, views, entries, cta}] (boşluksuz), pages (ilk 15), referrers (ilk 10), campaigns (ilk 10), cta (ilk 15), devices}`; `admin_require()` (her rol, aal2). Panel: "Siteler" sayfası.
- **Siteler:** `olcum.js` (clinic-app `site/assets/olcum.js`; parent-app `site/moyo` için aynı dosya), `navigator.sendBeacon` ile `…/functions/v1/site-beacon`. Mercek CSP `connect-src`'ye Supabase adresi eklenir.
- **Çerezli ölçüm (11 Aralık 2026, kullanıcı kararı; `hukuk/47`, `hukuk_notlari.md` X):** iki sitede çerez bandı (`cerez.js`; Kabul / Reddet / Ayarlar eşit, kategoriler kapalı başlar, tercih `moyo_cerez` 12 ay). Onayla Google Analytics 4 (sinyaller ve reklam kişiselleştirmesi kapalı; olay `cta_click`) ve Meta pikseli (yalnız ana sayfalar, `/ebeveyn/`, Mercek `/fiyat`; `PageView`, kayıt / mağaza tıklamasında `Lead`). Kimlikler Cloudflare derleme değişkenlerinde: `MOYO_GA_ID`, `MOYO_META_PIXEL_ID` (iki Worker'da; boşsa bant çıkmaz). Bu verinin raporu Google Analytics ve Meta Events Manager'da; panelin "Siteler" sayfası onaysız toplu sayımı gösterir (onay vermeyenler dahil herkes).
- **Sınır:** Cloudflare Access kilidi açıkken yalnız kilidi geçenler (ekip) sayılır; gerçek veri kilit kalkınca başlar.

## Huni, abonelik sağlığı ve kıyas (uygulandı 22 Kasım 2026, `migrations/20261120220000_funnel_analytics.sql`, 20 Kasım 2026; test `test_funnel_analytics.sql`)

**Ücretsiz planlara göre (`migrations/20261208120000_funnel_free_plans.sql`, uygulandı 8 Aralık 2026; kullanıcı kararı 8 Aralık 2026, Koordinatör 4):** deneme adımı (`trial_end`) iki üründe de kalkar; Moyo Mercek'te `first_training` yerine `first_suggestion` ("İlk rutin önerisi gönderildi"); Moyo'da `paid` ve `renewed` adımları yalnız ödeme kısıtı açıkken (`app_config.billing.enforce`; bugün kapalı, Moyo Ebeveyn ücretsiz); kıyas göstergesi `trial_to_paid` kalkar, Mercek'te yerine `signup_to_paid`. Aşağıdaki tablolar bu düzeni yazar.

Kullanıcı isteği (20 Kasım 2026): App Store'u görmekten ödemeye kadar nerede düşüldüğü, kim hangi ekranda kaldı, abonelik sağlığı, global kıyaslar. Bütün yüzdeler **0–100**. Her `kpis` alanı `{"value", "n"}` (`n` payda; `n` = 0 ise `value` null; panel küçük örneği `n`'den anlar). Eski `admin_kpi_funnel` kalır.

| Fonksiyon | Rol | Ne yapar |
|---|---|---|
| `admin_funnel(ürün, başlangıç, bitiş)` | okur | `{product, from, to, cohort_size, store {impressions, page_views, downloads} \| null, steps [{key, label, count, pct_of_first, pct_of_prev, median_hours_from_prev, note?}], drops [{after, lost, top_exits [{screen, count}]}], cancel_reasons [{reason, count}], kpis {store_tap_through, store_page_conversion, download_to_signup, signup_to_activation}}`. Ürün `parent` / `clinic`, aralık en çok 1 yıl |
| `admin_funnel_people(ürün, adım, başlangıç, bitiş, limit=50)` | support (owner) | O adımda kalanlar (art arda ulaştığı son adım = `adım`; `drops[].after` ile aynı anahtar): `[{id, id_short, kind, joined_at, reached, last_event, last_screen, last_seen, state}]`. `kind` `family` (id = aile kimliği → `admin_family`) / `user` (id = uzmanın kimliği → `admin_user`). `state` müşteri ekranının adları: aile `trial` / `premium` / `clinic` / `pending` / `expired`, uzman (varsayılan kliniği) `paid` / `manual` / `trial` / `expired`. E-posta, ad, çocuk adı **yok**. App Store adımları kişi bazında değildir (`[]`). En çok 500 |
| `admin_subscription_health(ürün, başlangıç, bitiş)` | okur | `{active_paid, in_trial, trials_started, trials_ended, trial_to_paid_pct, new_paid, churned, churn_pct_30d, renewals, refunds, billing_issues, mrr_try, arpu_try, prices_set, by_plan [{plan, active, mrr_try}], weekly [{week, trials, paid, churned}], kpis {signup_to_paid (yalnız clinic), monthly_churn, monthly_renewal_m1, annual_renewal, annual_share, refund_rate, billing_issue_rate}, notes}`. `active_paid`, `in_trial`, `mrr_try` bugüne göre; ötekiler aralığa göre. `week` = haftanın pazartesisi (`YYYY-MM-DD`, Türkiye saati). Deneme alanları (`in_trial`, `trials_*`, `trial_to_paid_pct`, `weekly[].trials`) eski panel kırılmasın diye durur, panel göstermez; Mercek'te `in_trial` = panelden verilen süreli erişim |
| `admin_benchmarks()` | okur | `[{key, product, label, value, unit, better, low, high, source, source_url, as_of, note, updated_at}]` (tablo `kpi_benchmarks`). `low` / `high` sayısal alt / üst sınır (iyi / kötü değil); `better` `high` (büyük iyi) / `low` (küçük iyi: kayıp, iade, ödeme sorunu). Yalnız iç karşılaştırma; pazarlamada kullanılmaz (`hukuk/45`) |
| `admin_benchmark_set(anahtar, ürün, değer, alt, üst, kaynak, kaynak_url, tarih, gerekçe, not=null)` | owner | Aynı anahtar + ürün üzerine yazar; değer, alt, üst üçü de boşsa siler. Ad, birim, yön anahtarın sabit eşlemesinden (`kpi_benchmark_meta`; seed'de verilmezse tetikleyici doldurur). Yüzde 0–100, alt ≤ üst, bağlantı `https://`. Denetim `benchmark.set` / `benchmark.delete`, hedef `config` / `benchmark:<ürün>:<anahtar>` |
| `admin_store_funnel_set(ürün, gün, gösterim, ürün_sayfası, indirme, gerekçe)` | owner | App Store Connect › Analytics günlük değerleri (elle; ileride içe aktarma `source = 'import'`). Aynı gün üzerine yazar; üçü de boşsa siler. Gün bugünden ileri ya da 2 yıldan eski olamaz. Denetim `store_funnel.set` |

**Adımlar (anahtarlar sabit; sözleşme koordinatör 20 Kasım 2026, ücretsiz planlara göre 8 Aralık 2026).** Kümülatif: bir adım ancak öncekilerin hepsine ulaşanlar içinden sayılır (sayı hiç artmaz). Kohort: Moyo = aralıkta açılan **aile** (`families.created_at`), Moyo Mercek = aralıkta kayıt olan **uzman** (`clinicians.created_at`). `median_hours_from_prev` = önceki adımdan bu adıma geçen saatlerin ortancası (iki adıma da ulaşanlar). Tahmin olan zamanlar işaretli.

| Ürün | Adım | Kaynak |
|---|---|---|
| ikisi | `store_impression`, `store_page_view`, `store_download` | `store_funnel_daily` (aralıktaki günlerin toplamı; veri yoksa `count` null + `note`) |
| parent | `signup` | `families.created_at` |
| parent | `email_verified` | aileyi açanın `auth.users.email_confirmed_at` (yoksa ailedeki ilk onay, yoksa `trial_started_at`) |
| parent | `child_added` | ilk `children.created_at` |
| parent | `game_linked` | `children.user_id` dolu; zaman **tahmin**: çocuk satırı ile oyunun anonim hesabından geç olanı (bağlanma anı tutulmuyor) |
| parent | `first_routine` | ilk `tasks.created_at` |
| parent | `first_done` | ilk `completions.child_done_at` ("Yapamam" sayılmaz) |
| parent | `first_approved` | ilk ebeveyn onayı (`status = approved`, `reviewed_by` dolu; `reviewed_at`) |
| parent | `active_d7` | ebeveynlerden birinin kayıttan 7–13 gün sonra etkin günü (`activity_days`) |
| parent | `paid` | `family_subscriptions.started_at` (kaynak `store` / `web`; elle verilen sayılmaz). Yalnız ödeme kısıtı açıkken adım olarak görünür |
| parent | `renewed` | yalnız ödeme kısıtı açıkken; **tahmin**: aile aboneliğinin geçmişi tutulmuyor; dönem sonu başlangıç + 2 dönem − 3 günü aştıysa yenilenmiş (zaman = başlangıç + 1 dönem) |
| clinic | `signup` | `clinicians.created_at` |
| clinic | `survey_done` | atlanmamış `clinician_surveys` satırı. **`migrations/20261208130000_funnel_survey_seen.sql` (kullanıcı kararı 8 Aralık 2026, Koordinatör 5 A; uygulandı 8 Aralık 2026):** anketi atlayanın satırı da sayılır (adım = anket ekranı geçildi), adı "Karşılama anketi geçildi"; 20 Kasım'dan beri anket atlanabildiği için atlayan uzman kayıttan sonra huniden düşüyordu |
| clinic | `first_invite` | ilk aile daveti (`clinic_invites`, `kind = family`, `clinician_id`) |
| clinic | `family_linked` | sorumlusu olduğu ya da kendi açtığı klinikteki ilk paylaşım (`clinic_links.created_at`) |
| clinic | `first_suggestion` | kendisinin ya da kendi açtığı kliniğin aileye giden ilk önerisi (`clinic_task_suggestions`, taslak sayılmaz; zaman = satırın yazıldığı an, taslaktan gönderilende taslağın yazıldığı an; geri çekilip silinen sayılmaz) |
| clinic | `active_w2` | kayıttan 7–13 gün sonra etkin gün |
| clinic | `paid` | kendi kliniğinde ilk mağaza üyeliği (`billing_subscriptions`, `source <> manual`) |
| clinic | `renewed` | RevenueCat `RENEWAL` olayı (`billing_events.payload.type`) ya da dönem sonu ilk dönemi aştı |

Çıkış noktası (`top_exits`): o adımda kalanların ParentApp / ClinicApp'teki son `screen.*` olayı (yoksa `app.open` dışındaki son olay, o da yoksa `(olay yok)`), en sık 5. İptal nedeni: `membership.cancel_reason` olayının `reason`'ı, aralıkta kişi başına (`akislar.md` 9).

**Kıyas anahtarları (kpis ve `kpi_benchmarks.key`):** `store_tap_through` (pv / gösterim), `store_page_conversion` (indirme / pv), `download_to_signup` (kohort / indirme; Mercek web kaydı indirmesiz olabildiği için %100'ü aşabilir), `signup_to_activation` (parent: kayıttan 7 gün içinde ilk ebeveyn onayı, payda kaydının üzerinden 7 gün geçenler; clinic: 14 gün içinde ilk aile bağlandı), `signup_to_paid` (yalnız clinic: aralıkta kayıt olan uzmanlardan bugüne dek kendi açtığı klinikte mağaza üyeliği alan; yeni kayıt olanlar henüz ödememiş olabilir; doğrulanmış kıyas yok, `trial_to_paid` satırları silindi), `monthly_churn` (aralığın sonundaki 30 günde: pencere başında ücretli olanlardan biten), `monthly_renewal_m1` / `annual_renewal` (ilk dönemi aralıkta biten aylık / yıllık aboneliklerden yenilenen; sonuç 3 gün sonra kesinleşir), `annual_share` (aktif ücretlilerde yıllık payı), `refund_rate` (iade / (yeni + yenileme)), `billing_issue_rate` (ödeme sorunu / aktif ücretli), `d1_retention`, `d7_retention`, `d30_retention` (`admin_kpi_retention`).

**Abonelik verisi notları:** Moyo'da `family_subscriptions` aile başına tek satırdır (geçmiş yok): kayıp ve iade son güncellemeden (`status` expired / refunded, `updated_at`), ödeme sorunu `status = grace`, yenileme dönem sonundan tahmin. Moyo Mercek'te `billing_events` (her webhook'ta `apply:<durum>`, `payload.type` RevenueCat olay türü): bitiş = son etkin olaydan sonraki ilk `apply:expired|refunded`, yenileme `RENEWAL`, ödeme sorunu `BILLING_ISSUE`. MRR KDV dahil brüt, aylık eşdeğer (yıllık / 12); fiyatlar Moyo `app_config.kpi` (`parent_monthly_try` 349,99, `parent_yearly_try` 3.499,99; öneri bu değerleri 0 ise yazar, `admin_set_kpi_config` ile değişir), Moyo Mercek `billing_plans.price_try` (`ekonomi.md` 9). Elle verilen premium / üyelik ücretli sayılmaz.

## Otomatik bildirim motoru (uygulandı 22 Kasım 2026, `migrations/20261120230000_nudge_engine.sql`, 20 Kasım 2026; test `test_nudge_engine.sql`; akış `akislar.md` 25 "Sunucu motoru")

| Fonksiyon | Rol | Ne yapar |
|---|---|---|
| `admin_nudge_stats(ürün, başlangıç, bitiş)` | okur | Kural başına `[{rule, label, enabled, category, sent, opened, converted, holdout, holdout_converted, lift_pct, skipped {limit, quiet, pref}}]`. `converted` = 72 saatte kuralın hedef adımına geçen; `lift_pct` = gönderilenlerin dönüşüm yüzdesi − karşılaştırma grubunun dönüşüm yüzdesi (**yüzde puanı**; ikisinden birinde kayıt yoksa null). `skipped` atlanan kişi + ref sayısı (aynı gün tekrarları sayılmaz). Hesap bilgisi kuralları (deneme bitişi) karşılaştırma grubuna girmez: `holdout` 0, `lift_pct` null |
| `admin_nudge_rules()` | okur | Kurallar: anahtar, ürün, ad, tetik, adımlar, bekleme, tür, başlık, metin, `route`, sıra, açık mı; `20261123100000` (uygulandı): `feature_flag` (kural yalnız bu bayrağı açık kişiye gider; eğitim kuralları `parent_training`) |
| `admin_nudge_rule_set(anahtar, açık, gerekçe)` | owner | Kuralı aç / kapat (metin değişmez; metin yalnız SQL ile). Denetim `nudge.rule`, hedef `config` / `nudge:<anahtar>`. Öneri yeniden çalıştırılınca owner'ın seçimi korunur |
| Bayrak `nudges_server` | owner | Yukarıda "Bayrak `nudges_server`" |

Zamanlama: `nudge_run()` (istemciye kapalı; `service_role` ve zamanlayıcı). pg_cron açıksa iş `nudge-run` her 15 dakikada (`7,22,37,52 * * * *`); `ops_health` "Zamanlayıcı" satırı bu işi de denetler.

## Analiz ve öneriler (öneri `migrations/20261225090000_analysis.sql`, `migrations/20261225100000_insights.sql` ve `migrations/20261225105000_analysis_engine.sql`, 25 Aralık 2026; testler `test_analysis.sql`, `test_insights.sql`, `test_analysis_engine.sql`)

Kullanıcı isteği (24 Aralık 2026): panelden en alt kırılıma kadar elle analiz, arkada veriyi okuyup iş önerisi ve hata bildirimi üreten bir sistem. Plan: https://claude.ai/artifact/1yL5g3P6Pey14H4gvat1g4. Bu iki dosya **yalnız kimliksiz toplam** üretir ve bugünkü yasal metinlere uyar; aile grupları ve destek erişimi ayrı dosyada, yasal metin yayımlanana kadar kapalıdır.

**Kapalı gelir (kullanıcı kararı 25 Aralık 2026: "hepsi şu anlık canlıda olmayacak, ancak ertesi gün açabilir gibi").** Ana anahtar `app_config.analysis.on` = false: bütün uçlar `analysis_off` ipucuyla durur, gece motoru hiçbir şey okumaz. Açma adımları bölümün sonunda.

**Gizlilik kuralları (sunucuda; panel değiştiremez)**
- Dönen her hücre en az 10 ayrı aileye (Moyo Mercek ölçümlerinde uzmana) dayanır; altı `hidden = true`, değeri boş. Eşik `app_config.analysis.min_cell` ile yükseltilir, 10'un altına inmez.
- Tek hücre gizliyse toplamdan çıkarılarak bulunamasın diye en küçük ikinci hücre de gizlenir. Kişi sayısı 5'in katına aşağı yuvarlanır.
- En çok 3 süzgeç. Süzgecin dışında 1–9 aile kalıyorsa sonuç hiç verilmez (`blocked`); hafta seçimi pazartesiye yaslanır (iki sorgunun farkından kişi bulunamaz).
- Açıklama, not, ileti, ad ve e-posta okunmaz. Ebeveynin davranış yazısı ve rutin başlığı da okunmaz; her biri yalnız kendi yasal kilidi açılırsa konu adına çevrilir (bkz. "Konu sınıflaması"). Tanışmadaki dokuz hassas yanıt ve uzmanın davranış ölçümleri (`behavior_incidents`) hiçbir ölçümde yoktur.
- Ebeveynin davranış kaydı ölçümü (`behavior_count`) `app_config.analysis.behavior = true` olana kadar kilitlidir (hint `legal_pending`); yeni aydınlatma metni yayımlanınca açılır.
- Ekip ve deneme hesapları sayılmaz: panel yöneticisinin üyesi olduğu ya da elle işaretlenen (`internal_accounts`) aile ve klinik.

| Fonksiyon | Rol | Ne yapar |
|---|---|---|
| `admin_analysis_catalog()` | owner | `{on, min_cell, nudges:{anahtar: ad}, metrics:[{metric, label, unit (pct / count / hours / people), who (family / clinician), dims, locked}]}` |
| `admin_analysis(metric, by, split, filters, from, to)` | owner | `{metric, label, unit, who, by, split, from, to, min_cell, blocked, total:{value, people, hidden}, rows:[{b, s, value, people, hidden}]}`; `filters` `{"boyut": "değer"}` |
| `admin_set_internal(kind, id, on, reason)` / `admin_is_internal(kind, id)` | owner / okur | "Test hesabı" işareti (`family` / `clinic`); `{marked, internal}` |
| `admin_insights(view)` | owner | `open` / `closed`: `{items:[{id, rule_key, rule, category, level, title, body, action, evidence, n, link, status, note, first_seen, last_seen, seen_count, resolved_at, reopened_at, snooze_until, rank, measure, steps, team, gain, strength, measuring, options, rice}], last_run (+ `ms`, `brief`), data:{families, clinicians, days}}` |
| `admin_insight_set(id, status, reason, days)` | owner | `new` / `planned` / `done` / `snoozed` (gün) / `dismissed` (yararsız; bir daha çıkmaz) |
| `admin_insight_run(reason)` | owner | Şimdi çalıştır (dakikada en çok bir) |
| `admin_insight_rules()` / `admin_insight_rule_set(key, enabled, min, reason)` | owner | Kural listesi (`useful`, `dismissed` sayılarıyla); aç/kapat, en az örnek |
| `admin_analysis_switch(key, on, reason)` | owner | `on` ana anahtar; `behavior` davranış sayıları (yalnız `panel_access.legal_ready` iken); `topics` konu sınıflamasında rutin adının okunması (yalnız `analysis.topics_routine_legal` iken) |
| `admin_analysis_read(metric)` | owner | Okuma: `{state ok/few, size flat/small/clear, tone, now, before, diff, text, driver, mix, week, weeks, dims:[{dim, rows:[{val, before, now, effect, mix, people, hidden}]}], gaps, context}` |
| `admin_analysis_sources()` | owner | Veri haritası: okunan tablolar ve satır sayıları, eksik alan oranları, hiç okunmayanlar, neyin hazır olduğu, kapasite |
| `admin_insight_action(insight, done_on, reason)` / `admin_insight_actions()` / `admin_insight_action_cancel(id, reason)` | owner | Uygulanan iş ve dört hafta sonraki sonucu: `waiting` / `better` / `same` / `worse` / `no_data` |
| `admin_calendar()` / `admin_calendar_add(label, from, to, reason)` / `admin_calendar_remove(id, reason)` | owner | Okul tatili, bayram ve elle eklenen günler; okumada bağlam olarak yazar |

**Ölçümler:** rutin tamamlama (bugün hariç, biten günler), tamamlanan adım, "Yapamam" payı ve nedenleri, onay süresi (ortanca saat), bir günden geç onay payı, ödül isteği, İnci hareketi, yeni aile, ilk 7 günde kurulum (beş adım), kalıcılık (2., 4., 8., 12. hafta), satın alan aile oranı, hatırlatmaya dokunma, etkin aile, özellik kullanımı, uzman önerisi kabulü, etkin uzman, Moyo Mercek özellik kullanımı. **Kırılımlar:** hafta, ay, haftanın günü, saat dilimi, gün bölümü, yaş grubu, beceri, zorluk, çocuk sayısı, ailenin yaşı (`tenure`), uzman bağlı mı, tür, uygulama, platform, sürüm. Uygun kırılımlar ölçüme göre katalogdan gelir.

**Öneri motoru:** `insight_run()` her gece 04.13'te (pg_cron `insight-nightly`, `13 1 * * *` UTC) açık kuralları tek tek çalıştırır; bir kuralın hatası ötekileri durdurmaz ve `last_run.errors` içinde görünür. Aynı bulgu ikinci satır açmaz, sayacı artar; sorun düzelince kendiliğinden kapanır, geri gelirse yeniden açılır. Türler: `fault` (sağlık uyarısı, kayıt kesilmesi, sürümde düşüş, yazılmayan İnci, eksi bakiye, uyuşmayan paylaşım, destek artışı), `risk` (giren aile ve klinik kaybı), `product` (kurulumda kayıp, geride kalan beceri ve gün bölümü, geç onay, "Yapamam" nedeni, kalıcılıkla ilişkili özellik, düşük öneri kabulü), `revenue` (ücretsiz sınıra gelen klinik). Metin ve kanıt yalnız sayı taşır. Eşik altında öneri çıkmaz; "ilişki, neden değil" ayrımı metinde yazılır. Dış yapay zekâ servisi kullanılmaz, veri Supabase'den çıkmaz.

**Okuma motoru (`analysis_read`, yalnız biten haftalar):**
1. *Değişim gerçek mi?* Son 4 tam hafta, önceki 4 haftayla karşılaştırılır; belirsizlik aile düzeyinde hesaplanır (aynı ailenin kayıtları bağımsız sayılmaz). p < 0,01 ve göstergenin en küçük anlamlı değişimi aşılırsa "belirgin", p < 0,05 ise "küçük", yoksa "değişti denemez".
2. *Nereden geliyor?* Oranlarda her kırılım "grubun kendi değişimi" ve "dağılım" diye ikiye ayrılır; ikisinin toplamı genel değişimi verir. Bir grup payından belirgin fazlasını taşıyorsa adı yazılır, yoksa "tek gruba bağlanmıyor" ya da "dağılım değişti" denir.
3. *Hangi grup geride?* Tekli ve seçilmiş ikili bütün kırılımlar birlikte denenir (Benjamini-Hochberg, 0,02). En iyi açıklayan grup seçilir, çıkarılır, kalan yeniden denenir: aynı sorunun görünümleri tek satır olur.
4. *Beklenmedik hafta:* önceki 8 haftanın eğilimi ve oynaması dışında kalan son hafta.
5. *Bağlam:* takvim ve en az 10 ailede görülen yeni sürüm. Tatile denk gelen düşüşün önceliği düşer.
Kayıt haftasına bağlı göstergelerde (kurulum, kalıcılık, satın alma) süresi dolmayan aileler beklenir. Kişi sayılı göstergelerde kullanım süresi kaynak sayılmaz.

**Uygulanan işin sonucu:** uygulamadan önceki ve sonraki 28 gün; grup belliyse grubun değişiminden ötekilerin değişimi düşülür. Bu karşılaştırmadır, kontrollü deney değildir. "Özellik kullanan daha çok kalıyor" kuralı aileleri ilk haftada girilen gün sayısına göre eşleyerek ölçer (Mantel-Haenszel) ve öteki özelliklerin olağan farkını da aşmasını ister.

**Doğruluk denetimi (25 Aralık 2026, uydurma veri):** panelin gösterdiği 4.815 değer ayrı yazılmış bir hesapla karşılaştırıldı, fark yok. Okuma kartının "şimdi" ve "önce" değerleri de ham kayıtla karşılaştırıldı (4 veri kümesi, 6 gösterge): hepsi aynı. Hiçbir sorun yerleştirilmemiş 64 veri kümesinin 2'sinde yanlış grup önerisi çıktı. Yerleştirilen 11 sorun (tek grup, ikili grup, karışan iki kırılım, iki ayrı sorun, genel düşüş, tek hafta, dağılım kayması, geç onay, bırakma, kayıt çöküşü, yeni sorun) doğru adla bulundu. Yalnız istekli ailelerin kullandığı özellik 72 denemenin hiçbirinde "tutuyor" diye yazılmadı; gerçek etkisi olan 72'de 61 kez bulundu. Sonuç ölçümü: hiçbir şey değişmemişken 360 ölçümün 17'si yanlışlıkla "değişti" dedi (beklenen yirmide bir), gerçekten işe yarayan 30 işin 30'u bulundu. "İşe yaradı" için grubun kendisi de iyileşmiş olmalı; yalnız ötekilerin düşmesi yetmez. Gerçek veriyle ilk hafta sonuçları elle bir kez daha okunmalı.

**Kapasite:** 3.000 aile ve 84 günlük kayıtla denendi (tarayıcıda çalışan deneme veritabanı): tablo 10 sn, okuma 15 sn, gece motoru 39 sn. Panel uçlarının süre sınırı 50 sn, gece işinin 120 sn. Veri haritası %70'te uyarır; o noktada günlük özet tablosuna geçilir.

**Açma adımları (ertesi gün):** (1) PR ana dala alınır, panel kendiliğinden yayına çıkar. (2) SQL Editor'de adındaki sırayla dokuz dosya: `20261225090000_analysis`, `…100000_insights`, `…105000_analysis_engine`, `…110000_support_access`, `…120000_clinician_grants`, `…130000_panel_options`, `…140000_option_children`, `…150000_option_clinician_direct`, `…170000_platform_analysis`. Hepsi kapalı gelir. (3) Panel → Ayarlar → "Analiz ve öneriler" → Aç. (4) Öneriler → "Şimdi çalıştır". (5) Panel → Analiz → Veri haritası: okunan kayıtlar ve hazır olanlar. Davranış sayıları v7 metinleri yayımlanana kadar açılamaz. Kapatmak aynı düğmeyle; öneriler silinmez.

### Platform analizi (öneri `migrations/20261225170000_platform_analysis.sql`, 25 Aralık 2026; test `test_platform_analysis.sql`; **kapalı gelir**, ana anahtar `analysis.on`)

Kullanıcı isteği (25 Aralık 2026): kullanıcı analizine ek olarak işlevlerin (rutin, hedef davranış ve ötekiler) ayrıntılı analizi, girdilerin kümelenmesi, toplu görünüm ve yorumdan öncelikli eylem planı. İleride öneri sisteminin kaynağı olacak; **şimdi değil**, hiçbir uygulama bu veriyi okumaz.

**Panel:** Analiz → İşlevler (`analiz/islev/parent|clinic`), Konular (`analiz/konu/<konu>`), Eylem planı (`analiz/plan`).

| Fonksiyon (owner) | Ne verir |
|---|---|
| `admin_platform(app)` | `{app, from, to, min_cell, enough, people, functions:[{key, label, kind habit/setup, needs, place, people, reach, prev, moved, again, days, stay, buy}], breadth:[{n, people, stay}]}`; app `parent` / `clinic` |
| `admin_platform_groups(app, by)` | `{app, by, cells:[{fn, g, reach}]}`; `by` Moyo'da tenure / kids / linked, Moyo Mercek'te tenure |
| `admin_platform_topics()` | `{from, to, min_cell, names, legal, labels, routines:[{topic, people, reach, rate, rest, state, prev, cells:[{age_band, part, rate, people, state}], why:{main, mix}, options}], behaviors:{people, records, prev, strong, cells:[{dim, val, people, records, strong}]}}` (`behaviors` davranış anahtarı kapalıyken null; `legal` = rutin adı kilidi) |

**İşlev haritası (dün biten 28 gün ve önceki 28 gün; konular Sayılar ve Öneriler ile aynı dönemi, son 4 tam haftayı okur):** *kullanan* = giren her 100 aile ya da uzmandan işlevi en az bir kez kullanan; *geri dönen* = ilk iki haftada kullananlardan sonraki iki haftada yine kullanan. Sınırlar %40 ve %50:

| Kutu (`place`) | Kullanan | Geri dönen | Ne demek |
|---|---|---|---|
| `core` | yüksek | yüksek | koru |
| `gem` | düşük | yüksek | görünür yap |
| `drop` | yüksek | düşük | ikinci kullanım için neden koy ya da sadeleştir |
| `weak` | düşük | düşük | gerekli mi diye bak, birleştir ya da kaldır |
| `setup` / `few` / `none` / `off` | | | ara sıra gereken işlev / 10'dan az kullanan (sayı gizli) / tabanı yetersiz / özellik kapalı |

Uzman gerektiren işlevlerde (mesajlaşma, takip planı, eğitim, seans) taban yalnız uzmanı olan ailelerdir; grup tablosu da aynı tabanı kullanır. Eğitim özelliği (`parent_training` bayrağı, 23 Kasım 2026'da kapatıldı) kapalıyken kısa dersler ve uzmanın verdiği eğitim `off` olur ve öneri üretmez; eğitim türündeki seçenekler "önce açılması gerekir" notuyla ve büyük iş olarak yazılır.

`stay` ve `buy`: aynı sıklıkta giren hesaplar içinde, işlevi kullananla kullanmayan arasındaki kalma ve satın alma farkı. Birlikteliktir, neden sayılmaz; panel de öyle yazar.

**Konu kümeleri:** `analysis_topics()` sabit sözlüğü rutinleri 16 konuya ayırır; bulunamayan "Konusu bulunamayan" olur ve öneri üretmez. Dışarıya veri gitmez, yapay zekâ servisi kullanılmaz.
- Kilit kapalıyken (`analysis.topics` = false) yalnız ailenin seçtiği **simge** kullanılır; rutin adı okunmaz.
- Kilit açılınca **yalnız rutin adı** veritabanında konu adına çevrilir. Ad saklanmaz, kopyalanmaz, hiçbir ekranda görünmez. Kilit, bunu anlatan yasal metin yayımlanmadan açılamaz (`analysis.topics_routine_legal`; hint `legal_pending`; v7 yayın SQL'i yazar). Eski tek `topics_legal` kullanılmaz.
- **Davranış yazısı bugün okunmaz** (`hukuk_notlari.md` AD: sağlık bilgisi içerebilir, KVKK md. 6). Panel davranışı yalnız sayıyla gösterir: yaş, gün bölümü, şiddet (`analysis.behavior` açıkken). Davranışın konusu ayrı kilidin arkasında hazır durur (aşağıda "Konu sınıflaması").
- **Küçük kutu gizleme** (`platform_hide`): her konu × yaş ve konu × gün bölümü kutusu ayrı ayrı en az 10 aile ister. Satırda ya da sütunda tek gizli kutu kalırsa ya da gizli kutularda toplam 10'dan az ayrı aile varsa en küçük görünen kutu da gizlenir; toplamdan çıkarılarak bulunamaz. 10 aileden az konu "Konusu bulunamayan"a, 10 aileden az neden "Başka"ya katılır. Sayılar ekranındaki kırılımlar da aynı kuralla gizlenir.
- Uzmanın yazdığı hedef davranışların **adı okunmaz**, yalnız kullanım sayısı vardır (`hukuk/23` 2.3). Konu düzeyi istenirse uzman eki değişmelidir.
- Moyo Oyun'da oyun içi kullanım kaydı yoktur; ölçülen yalnız oyunun açılması, "Yaptım" ve çocuğun ödül isteğidir.

**Sorun ve neden:** konu × yaş ve konu × gün bölümü öteki kırılımlarla birlikte denenir (aynı çoklu karşılaştırma düzeltmesi). Neden, yapılmayan adımların cevabından gelir: `hard`, `no_time`, `did_not_want`, `silent`. Bulgu `options` ile çıkar: yeni işlev, içerik, ebeveyn eğitimi, uzman tarafı, gelir fikri; her biri iş yükü ve ilgili pencereyle.

**Öncelik (`rice`):** etkilenen hesap yüzdesi × etki (0,5–3) × güven (0,5 / 0,8 / 1) ÷ iş yükü (1 / 2 / 4). Kaynak: Intercom RICE. İş yükü tahmindir; karar kullanıcınındır. Panelde "Şimdi": iş yükü 1 ve puan ≥ 20; "Sırada": puan ≥ 10; gerisi "Sonra".

**Kurallar:** `platform_gem`, `platform_drop`, `platform_fade`, `platform_unused`, `platform_value`, `platform_demand`, `platform_behavior`.

**Sınırlar**
- Hiçbir çıktı çocuğu değerlendirmez; tanı, puan ya da sıralama yoktur. Çıktı içeriğin ve ekranın nerede iyileşeceğini söyler.
- Gelir fikirleri bütün ailelere aynı biçimde sunulacak paketlerdir. Zorlanan çocuğa ya da aileye göre satış, fiyat ya da reklam yapılmaz.
- En az 10 aile kuralı, 5'in katına yuvarlama ve ekip hesaplarının çıkarılması yukarıdakiyle aynıdır.

**Öneri sistemi için kayıt:** `platform_signals` her hafta konu × yaş için yalnız toplamı tutar (aile sayısı ≥ 10, oran, ötekilerin oranı, durum, neden). Kişi bilgisi yoktur, istemciye kapalıdır.

**Doğruluk denemesi (25 Aralık 2026, uydurma veri, 400 aile):** yerleştirilen "ödev, 6–8 yaş" sorunu, az bulunan ama bırakılmayan işlev, denenip bırakılan işlev, satın almayla birlikte görülen işlev ve artan davranış konusu 14 denemenin 14'ünde bulundu; zayıf yerleştirilen azalma 14'te yaklaşık 8. Eşikler sıkılaştırıldıktan sonra sorunsuz 8 veri kümesinin hiçbirinde yanlış öneri çıkmadı. 3.000 ailede işlev haritası 0,6 sn, konular 21 sn, bütün gece motoru 78 sn (tarayıcıda çalışan deneme veritabanı).

**Örnek alınan yöntemler:** Pendo (işlev benimseme genişliği ve derinliği) https://www.pendo.io/glossary/feature-adoption/ · Productboard ("gizli değer": az benimsenen, çok tutulan işlev) https://www.productboard.com/skills/feature-usage-deep-dive · Contentsquare (bulma ile değer ayrımı) https://contentsquare.com/guides/product-adoption/feature/ · Intercom RICE https://intercom.com/blog/rice-simple-prioritization-for-product-managers/ · Amplitude Personas (kümeleme) https://amplitude.com/docs/analytics/charts/personas/personas-clustering. Kendiliğinden kümeleme yerine sabit sözlük seçildi: aynı girdi hep aynı konuya düşer, adı okunur ve metin dışarı çıkmaz.

### Konu sınıflaması: sürümlü ve ölçülen (öneri `migrations/20261225180000_topic_versions.sql`, `migrations/20261225181000_topic_data.sql`, 25 Aralık 2026; test `test_topic_versions.sql`)

- Kurallar sürüm sürüm `topic_versions` tablosunda durur; yazılmış sürüm değişmez (tetikleyici engeller), düzeltme yeni sürümdür. Aynı anda tür başına (rutin, davranış) tek sürüm yayındadır.
- Kaynak dosyalar `veri/konu_kurallari.json` ve `veri/konu_deneme_seti.json`; SQL'i `python3 tools/konu_sql.py` üretir. Deneme setindeki 806 metnin hepsini biz yazdık, hiçbir ailenin yazısı yoktur. Setin `check` yarısı kural yazılırken okunmaz; panelde görünen doğruluk odur.
- Sınıflama: ad sadeleştirilir, her konu puan toplar (uyan kalıpların en yükseği, yanıltan sözde eksi puan). Fark yeterliyse "emin" ya da "orta"; iki konu yakınsa, iz zayıfsa ya da hiç yoksa **Bilinmiyor**. Kendi hazır rutinlerimiz elle etiketlidir. Simge tek başına konu vermez; yalnız eşitliği bozar. Ad okuma kapalıyken tersine yalnız simge okunur.
- Yayına alma koşulu (sunucuda): verdiği konuların en az yüzde 90'ı doğru, konusu belli olanların en az yüzde 60'ını buluyor, bugünkü sürümden kötü değil. Önce yayında olmuş sürüme dönüş her zaman serbesttir. Her değişiklik gerekçeyle günlüğe düşer.
- 25 Aralık 2026 ölçüsü (`check` yarısı, kural başına yazım sonrası): rutin 1. sürüm 100 konudan 78'i doğru; 2. sürüm 86'da 86, konusu belli olanların yüzde 73,5'i; davranış 1. sürüm 69'da 65, yüzde 72,2. Set küçüktür ve metinleri biz yazdık: gerçek ailelerde oran farklı çıkabilir, bu yüzden panelde "Bilinmiyor" payı da izlenir.
- **Davranış konusu: arka planda, yalnız toplu veri için (Oguz, 25 Aralık 2026: "Konuyu ebeveyne gösterme, arkada sistemlerimizde biz tanımlayıp assign edelim mass datamıza ... kullanıcıya gösterilecek bir durum yok").** Ebeveyne konu sorulmaz, konu ebeveyne, uzmana ve çocuğa hiçbir yerde gösterilmez; konuyu veren işlevler uygulamalardan çağrılamaz (testli).
  - Yazı tek yerde okunur (`topic_behavior_rows`) ve oradan yalnız konu adı çıkar. Konu kayda, çocuğa ya da aileye yazılmaz. Saklanan tek şey `behavior_topic_weeks`: hafta × konu toplamı (en az 10 aile, 5'in katına yuvarlı). Son 12 hafta her çalışmada bugünkü kuralla yeniden yazılır; izin geri alınınca o kayıtlar toplamdan da çıkar.
  - **Kilit kapalı.** Üç şey birlikte gerekir: davranış sayıları açık, `analysis.topics_behavior` anahtarı açık ve `analysis.topics_behavior_legal`. Sonuncuyu panel açamaz; tek geçerli değeri `"consent"`tir ve yasal metnin yayın SQL'i yazar. Başka her değer kapalı sayılır.
  - **Ayrı açık rıza gerekir** (yazıyı okumak, sonuç yalnız toplam olsa da KVKK md. 6 işlemesidir; `hukuk_notlari` AD). Yalnız `topic_behavior_children()` çocuklarının kayıtları okunur; genel analiz izni (1B) bunu açmaz. Rıza defteri (`davranis-konu-v1`) ve Moyo'daki ekranı henüz yok, bu yüzden işlev boş döner. Defter kurulunca yalnız bu işlev değişir.

| Fonksiyon | Rol | Ne |
|---|---|---|
| `admin_topic_quality(p_kind)` | owner | sürümler, ölçü, yanlış örnekler (kendi metinlerimiz), canlı rutinlerde konusu bulunan pay |
| `admin_topic_activate(p_kind, p_no, p_reason)` | owner | yayına alma ya da geri dönüş |
| `admin_topic_try(p_kind, p_text, p_icon)` | owner | deneme kutusu; yazılan saklanmaz |
| `admin_topic_behaviors()` | owner | davranış konuları (kilit açıkken; yalnız sayı) |

### Kullanım alışkanlıkları (öneri `migrations/20261225190000_usage_habits.sql`, 25 Aralık 2026; test `test_usage_habits.sql`; Analiz ana anahtarıyla açılır)

- `admin_usage(p_app, p_weeks, p_fresh)` (owner; `parent` / `child` / `clinic`; 4 ya da 12 tam hafta). Hesap: Moyo'da aile, Oyun'da çocuk, Mercek'te uzman. Deneme hesapları sayılmaz.
- Her satır (`usage_items()`): kullanan hesapların payı, önceki döneme göre değişim ve rastlantı olasılığı, kullanan hesap başına haftada kaç kez ve kaç gün, ikinci bir hafta daha kullananlar, kayıttan ilk kullanıma gün, ekran için "oturum burada bitti" payı, 12 haftalık gidiş.
- `state`: `ok` · `few` (10 hesaba ulaşınca görünür) · `none` (henüz kayıt yok) · `update` (uygulamanın yeni sayımı gerekiyor, `akislar.md` §9.2). Yani veriler kullanım arttıkça kendiliğinden görünür; `update` satırları ayrıca uygulama güncellemesi ister.
- Ziyaret üç uygulamada aynı kuralla sunucuda bulunur: aynı hesabın iki kaydı arasında 30 dakikadan uzun ara varsa yeni ziyaret. Uygulamaların oturum kimliği kullanılmaz.
- Giriş düzeni: haftalık etkin hesap, giriş ve süre, haftada kaç gün, gün × saat dilimi, ekrandan ekrana yol. Moyo'da ayrıca rutin gidişi ve öne çıkan konu, hazır paket ve (ad okuma açıksa) bizim hazır rutinlerimiz. Moyo Oyun'da ayrıca hangi küçük oyunun kaç çocuk tarafından oynandığı (`game.play`). Ailenin yazdığı rutin adı hiçbir zaman dönmez.
- Sonuç `usage_cache`'te gün boyu durur (yalnız toplamlar). Yük: 3 bin etkin aile ve 926 bin olayla yerel denemede 23 saniye, ikinci açılış anında.

### Aşamalı huni (öneri `migrations/20261225200000_funnel_stages.sql`, 25 Aralık 2026; test `test_funnel_stages.sql`)

- `admin_funnel_stages(p_product, p_from, p_to)` (bütün roller; `parent` / `clinic` / `child`). Aşamalar: Kazanım, Kayıt, Kurulum, İlk değer, Alışkanlık, Ödeme, Kalıcı. Mercek ödemeden 90 gün sonrasına, Moyo ve Oyun 8. haftada hâlâ rutin yapılmasına kadar iner. Moyo'nun ödeme adımları `billing.enforce` açılınca görünür.
- `n` = bu adıma ya da sonrasına ulaşan, `did` = adımı kendisi yapan. `pass` = önceki adıma ulaşanlardan geçenler; "2. hafta" gibi süreli adımda yalnız süresi dolanlar sayılır (`can`). Önceki dönem, kendisi aynı yaştayken ölçülür; böylece yeni dönem haksız yere kötü görünmez.
- Yan adımların yanında (`lift`) o işi ilk 14 günde yapanlarla yapmayanların alışkanlığa (Mercek'te ödemeye) ulaşma oranı durur. Bu birlikteliktir, neden olduğunu göstermez.
- Mercek hunisine yalnız kendi alanı olan uzman girer; başkasının ekibine katılan ödeyemez, sayısı `left_out`'ta yazılır.
- Çocuk: yalnız toplam, 5'in katına yuvarlı, 10'dan küçük sayı ve fark yok, kişi listesi yok. `admin_funnel_stage_people` yalnız Moyo ve Mercek içindir, ad göstermez.
- Eski `admin_funnel` ve `admin_kpi_funnel` durur; panel yeni işlev kurulana kadar onları gösterir.

## Derin inceleme düzeltmeleri (27 Aralık 2026; uygulandı 29 Aralık 2026)
| Dosya | Ne değişir | Test |
|---|---|---|
| `migrations/20261227210000_panel_analysis_fixes.sql` | Analiz ve müşteri listesi düzeltmeleri; "aktif çocuk" son N günü tam sayar (bir gün fazla değil); Müşteriler listesi büyük tabloda yaklaşık 4 kat hızlı, sonuç aynı | `test_kpi_crosscheck.sql` (sayılar kaynak kayıttan bağımsız yoldan yeniden hesaplanır) |
| `migrations/20261227220000_session_races.sql` | Aynı randevu saatini iki aile alamaz; seans yanıtı, iptali ve istek yanıtı seansın son hâli kilitlenerek işlenir | `test_session_races.sql`, `es_zamanli.sh` (iki gerçek bağlantı, yalnız GitHub'da) |
| `migrations/20261227230000_rls_speed.sql` | Erişim kuralları (RLS) büyük tablolarda satır satır değil, sorgu başında bir kez hesaplanan listeyle çalışır; kim neyi görür değişmez | `after_each_isolation.sql` her testten sonra eski ve yeni yolu bütün uzman ve çocuk cihazları için karşılaştırır |
| `migrations/20261227240000_analysis_speed.sql` | Analiz satırlarında hafta, ay ve haftanın günü gün başına bir kez hesaplanır; rutin oranında yapılan günler rutin başına bir kez toplanır (eskiden her gün için bütün geçmiş taranıyordu, geçmiş uzadıkça yavaşlardı) | `test_kpi_crosscheck.sql` |

**Yeni tablo ya da kural yazarken:** RLS ifadesinde satırın sütunu alan bir işlev (`clinic_sees_child(child_id)`) kullanma; `child_id = any ((select public.clinic_child_ids())::uuid[])`, `family_id = (select public.my_family_id())`, `child_id = (select public.my_child_id())` biçimini kullan. Yoksa her satır için işlev çalışır ve tablo büyüdükçe okuma saniyelere çıkar.

**Ölçek notu (27 Aralık denemesi: 6 bin aile, 8 bin çocuk, 325 bin tamamlama, yerelde):** panel sorguları ve 19 zamanlanmış iş süre sınırlarının içinde. En ağır iki iş konu analizi ve gece öneri turu; maliyetleri çocuk × rutin × gün satırıyla büyür. Aile sayısı on bini geçerken günlük özet tablosuna geçmek yeniden değerlendirilir.

## Onay kuyruğu (uygulandı: `migrations/20261226210000_approval_queue.sql`, 26 Aralık 2026; test `test_approval_queue.sql`)

> **Uygulandı (29 Aralık 2026):** `migrations/20261227200000_approval_queue_fixes.sql` (27 Aralık 2026 hata turu; işlev imzaları ve panel aynı kalır). (1) Girişle doğrulanmış sayılan yalnız uygulama içi (`channel = 'app'`) başvurudur; elle kaydedilen e-posta, yazılı ve KEP başvurularında kimlik sorulur. (2) Reddedilen, yanıtsız kimlik sorusu listeye geri gelmez. (3) İhlalde 72 saat, olay kaydında da ilk iletiden işler. (4) Yanıtlanmış ama kimlik sorusu bekleyen talebin türü değişince talep yeniden işlemde olur.

> **Uygulandı (29 Aralık 2026):** `migrations/20261227210000_panel_analysis_fixes.sql` (27 Aralık 2026 hata turu; imzalar aynı kalır, panel ile birbirini beklemez).
> - **Müşteriler:** boş değer her sıralamada sonda; "Aktif gün 30g" en çok 30; ebeveyn, takma adı varken gerçek adıyla da bulunur; klinik satırında `ends_at` (süreli erişimde `trial_ends_at`, yoksa `period_end`) döner ve sıralanır.
> - **Huni:** `admin_funnel_stage_people` yalnız Destek ve Sahip'e açık (`admin_funnel_people` ile aynı); mağaza sayısı girerken "bugün" Türkiye günü.
> - **Öneriler:** kapananlar kapanış sırasıyla; `trend_down` yalnız `week_break` aynı bozulmayı gerçekten yazacaksa susar; `trend_good` ölçüm istemez, "Bitti" ile kapanır; `nudge_weak` kapalı hatırlatmaya bakmaz; `version_drop`'ta yeni sürüm, sürüm numarasına göre.
> - **Alışkanlıklar:** paket payı yalnız seçilen dönem; `approving` haftada giren ailelerin payı (grafikteki öteki çizgilerle aynı taban); `per_week` ve `days_week` öğenin kullanıldığı haftalara bölünür.

Oguz'un kararı (26 Aralık 2026): yazılı bir talep gelince panel uyarır, talebi gösterir, yapılacak işi ve e-postayı hazırlar; **owner onaylamadan hiçbir kayıt değişmez, hiçbir şey gitmez.** Kendiliğinden giden tek şey "İletinizi aldık" e-postasıdır.

- **İkinci liste yok:** kuyruk her okumada açık destek taleplerinden (`support_requests`) ve uygulama içi KVKK başvurularından (`kvkk_requests`) hesaplanır. Yazılan: kararlar (`approval_decisions`) ve ihlal envanteri (`breach_log`). Panelde Öneriler › "Onay bekleyen", Destek'te konuşmanın üstünde aynı kart, Özet'te en yakın son gün.
- **Türler:** `correct` düzeltme · `delete` silme · `access` veri kopyası · `info` bilgi · `object` itiraz ya da izni geri alma · `clinic` uzmanın kaydı (Ş7 yönlendirme) · `breach` ihlal şüphesi · `reply` sıradan destek yanıtı. Tahmin (`approval_guess`) talebin konusundan ve sözcüklerden yapılır, dış yapay zekâ yok. Emin değilse `unknown`: owner seçer (`admin_approval_kind_set`).
- **Talep:** son karardan (onay ya da ret) sonra gelen iletilerdir; ara yanıt süreyi yeniden başlatmaz, karardan sonraki istek yeni taleptir ve tür seçimi ona taşınmaz.
- **Süre:** yasal türlerde talebin ulaştığı andan 30 gün, ihlal şüphesinde 72 saat (hukuk/43), `reply` için yasal süre yok (panel 2 günde uyarır).
- **Kimlik:** `correct`, `delete` ve e-postayla gelen `access` için "Bu talebi siz mi gönderdiniz?" sorusuna kayıtlı adresten doğrulanmış (`auth = 'pass'`) yanıt gerekir; `object` için doğrulanmış e-posta yeter. Uygulama içi başvuruda kopya ve itiraz için giriş yeterlidir, düzeltme ve silmede soru sorulur. Kişi "ben göndermedim" yazarsa iş yapılamaz, yalnız ret gider; yanıt açık bir "evet" değilse kart uyarır (`unclear`), kararı owner verir. Yanıttaki alıntı satırları okunmaz; teyitten sonra yazılanlar ayrı gösterilir (`later`) ve türü değiştirmez. Kapanmış konuşmaya yeni istek gelirse kimlik yeniden sorulur. Formdan gelen talepte tek soru yeter (`support_edit_state` buna göre değişti; destek kaydındaki düzeltme de aynı kuralı kullanır).
- **Durumlar:** `ask` soru gitmeli · `asked` yanıt bekleniyor (listeden çıkar, son 7 günde geri gelir) · `ready` onaya hazır · `choose` tür seçilmeli · `mail` iş yapıldı, e-postası gitmedi · `open` açık ihlal kaydı.
- **Karar:** `admin_approval_apply(source, id, kind, decision approve|reject|ask, work, mail, seen)` işi yapar ve kararı yazar; panel ardından `POST /support/reply` (kopyada `/support/export`) ile e-postayı gönderir. E-posta gitmezse kart `mail` durumunda kalır. Eski ekranla karar verilemez (`edit_conflict`), `[…]` yer tutucusu kalan e-posta kabul edilmez (`placeholder`), aynı iş iki kez yapılmaz (`already_done`).
- **Yapılan iş:** düzeltme var olan destek erişimiyle (`admin_support_access_open` → `admin_support_edit` → kapanır) yalnız çocuğun adı ve doğum tarihi, ebeveynin adı, rutinin adında; ötekiler destek kaydı sayfasından. "Kaydın düzeltildi" bildirimi yalnız kutu işaretlenirse gider (eskiden ilk düzeltmede kendiliğinden giderdi). Silme `admin_delete_user` ile, `SİL` yazılarak, yalnız ebeveyn hesabında. Kopya `admin_user_export` ile, e-postaya HTML ve JSON olarak eklenir. İtirazda destek önerileri ya da tanıtım izni kapatılır. Uygulama içi başvuru yanıtlanınca "KVKK başvurun yanıtlandı" bildirimi (var olan işlev) de gider.
- **İhlal:** onaylanınca `breach_log` kaydı (İ-YIL-NO) açılır, 72 saat işler; `admin_breach_save` ayrıntıyı yazar ve kapatır (`reported` ya da gerekçeli `not_needed`). Kurul bildirimi taslağını panel üretir, gönderimi owner Kurul'un sitesinden yapar. Kapanan kayıt 5 yıl saklanır.
- **Gerekçe:** panelin "her işlem gerekçe ister" kuralı burada talep numarasıyla kendiliğinden karşılanır ("Yazılı talep D-… (onay kuyruğu)"). Denetim kaydı: `approval.kind`, `approval.targets` (hangi alan okundu), `approval.approve|reject|ask`, `breach.save|close`; değer ve ad yazılmaz.

| İşlev | Rol | Ne yapar |
|---|---|---|
| `admin_approvals()` | owner | `{items, waiting, done, support_open}`; listede ad, adres ve metin yok |
| `admin_approval_detail(source, id)` | owner | Talebin metni, kimlik durumu, hesap bilgisi, gitmemiş kararın e-postası; `breach` için olay kaydı |
| `admin_approval_targets(id, field)` | owner | Yalnız doğrulanmış düzeltme talebinde, yalnız seçilen alanın kayıtları; denetime yazılır |
| `admin_approval_kind_set(source, id, kind)` | owner | Türü değiştirir |
| `admin_approval_apply(…)` | owner | Kararı uygular |
| `admin_approval_export(request)` | owner | Onaylanmış, henüz gönderilmemiş kopya; `/support/export` çağırır |
| `admin_breach_save(id, fields, outcome, note, seen)` | owner | İhlal kaydı |

## Aile grupları ve destek erişimi (öneri `migrations/20261225110000_support_access.sql` ve `migrations/20261225120000_clinician_grants.sql`, 25 Aralık 2026; testler `test_support_access.sql`, `test_clinician_grants.sql`)

Kullanıcı isteği (24 Aralık 2026): destek talebine tam yanıt verebilmek için admin gerekçeyle kaydı görsün ve düzeltsin; düzeltmeyi müşteri e-postayla yazılı istesin, yazı kayıtta kalsın; kimlikli gruplama. **Üç bölüm de kapalı gelir.** `app_config.panel_access.legal_ready` yalnız yeni yasal metinlerin yayın SQL'inde `true` olur; panelden konamaz. O olmadan hiçbir bölüm açılamaz (hint `legal_pending`).

**Aile grupları (`segments`):** her aile tek grupta: `new` (≤ 14 gün), `lost` (> 42 gündür girmiyor), `at_risk` (> 14 gün), `setup` (oyun bağlı değil), `loyal` (28 günde ≥ 16 gün), `steady` (≥ 4), `light`. Yalnız kayıt tarihi, girilen günler ve oyunun bağlı olması. Uzman bağlantısı, davranış, tanışma yanıtı ve çocuğun yaşı girmez. Gruba göre fiyat ya da erişim farkı uygulanmaz; tanıtım iletisi yalnız izin verenlere.

**Destek erişimi (`support`)**
- Yalnız owner + iki adımlı giriş. Talep numarası ve gerekçe şart; talebi yazan adres o ailenin kayıtlı bir ebeveynine ait olmalı ve talepte o adresten kimliği doğrulanmış (`auth = 'pass'`) en az bir e-posta bulunmalı (formdan gelen talepte ebeveyn yanıtımıza kayıtlı adresinden bir kez yanıt verir); talep en çok 90 günlük. **Aileye bildirim ve süre sınırı yok** (Oguz kararı 26 Aralık 2026, `migrations/20261226190000_support_access_no_notice.sql`, ortak 521): açılış teknik olarak 24 saat geçerli, yeniden açmak serbest; her açılış gerekçesiyle denetim kaydına geçer, ebeveyn isterse açılışların listesi (tarih, talep numarası) verilir. Bölüm kapanınca açık erişim de kapanır.
- Görünen: son 90 günün rutinleri ve günleri, ödül, coin, davranış kayıtları. Davranış metni yalnız erişim "talep davranış kaydıyla ilgili" seçilerek açıldıysa. **Hiç görünmeyen:** mesaj, ses, fotoğraf, tanışma yanıtları, uzman kaydı.
- Düzeltme şartları (saklanmaz, `support_messages`'tan okunur: `support_edit_state`): (1) kayıtlı adresten kimliği doğrulanmış (`auth = 'pass'`) e-posta, (2) ekipten "Bu talebi siz mi gönderdiniz?" sorusu, (3) aynı adresten sonraki doğrulanmış yanıt, (4) yanıtın okunduğu işareti. Yeni soru sorulursa yeni yanıt gerekir. Panel bu cümleyi taslağa koyar; cümle değişirse onay tanınmaz.
- Düzeltilebilen alanlar `support_edit_fields()` listesidir; başka alan yok. Eski ve yeni değer `support_edits`'e (yalnız eklenir, 3 yıl; hesap silinince değer ve kimlikler boşalır), denetim kaydına yalnız alan adı yazılır. Bildirim kendiliğinden gitmez (`20261226210000`); düzeltilen davranış kaydında `support_edited_at`.

**Daraltma (Oguz 26 Aralık 2026; uygulandı: `migrations/20261226180000_support_report_only.sql`, test `test_clinician_grants.sql`, `test_option_clinician_direct.sql`):** uzmanın notları, seans kayıtları ve rapora yazdığı not ve yorum ("Uzmanınızın …" başlıklı bölümler) destek ekibine **hiç** açılmaz. 2A (uzmanın 72 saatlik izni) ve destekten düzeltme kalkar: `support_grant_create` ve `admin_clinic_record_edit` hata verir (hint `removed`, `no_edit`); Moyo Mercek'te izin düğmesi yapılmaz. Eski izinler yalnız raporu ve raporun ailenin kayıtlarından üretilen kısmını gösterir. 2B yalnız aileye gönderilmiş rapor içindir (aşağıda). Bu satırın altındaki 2A anlatımı tarihçedir.

**Uzman kaydına süreli izin (`clinician`):** izni kaydı **yazan uzman** verir (klinik sahibi değil), Moyo Mercek'ten, kendi destek talebinin numarasıyla, tek kayıt için, 72 saat; istediği an geri alır (bölüm kapansa da). Düzeltme ayrıca seçilir ve içeriği uzmanın kayıtlı adresinden doğrulanmış e-postayla gelir. Aileye gönderilmiş rapor yalnız okunur.

| Fonksiyon | Rol | Ne yapar |
|---|---|---|
| `admin_panel_access()` / `admin_panel_access_set(key, on, reason)` | owner | Bölümlerin durumu; aç/kapat (`segments`, `support`, `clinician`) |
| `admin_segments()` / `admin_segment_families(segment, limit, offset)` | owner | Gruplar ve sayıları; grubun aileleri (kayda yazılır) |
| `admin_support_access_open(family, ref, behavior, reason)` / `admin_support_access_close(access)` | owner | Erişim (24 saat geçerli, yeniden açılabilir). Talepte ebeveynin kayıtlı adresinden doğrulanmış e-posta şart (`needs_email`). Aileye bildirim yok (26 Aralık 2026) |
| `admin_support_data(access)` | owner | Destek görünümü, düzeltme şartlarının durumu ve geçmiş düzeltmeler |
| `admin_support_fields()` | owner | Düzeltilebilen alanlar |
| `admin_support_edit(access, entity, id, field, old, new, read, reason)` | owner | Tek alan düzeltir; ekrandaki eski değer değişmişse yazmaz (hint `edit_conflict`) |
| `admin_clinic_grants(ref)` / `admin_clinic_record(grant, reason)` / `admin_clinic_record_edit(grant, field, old, new, reason)` | owner | Geçerli izinler; izinli kaydı oku; düzelt (not metni; seans gözlemi, çalışılanlar, sonraki adım) |

**Açmadan önce:** yeni yasal metinler yayında (`legal_ready`), Moyo Mercek'te izin düğmesi (Klinik penceresi: `support_grant_create`, `support_grant_revoke`, `support_grants_mine`), Moyo ve Moyo Mercek'te "Destek tarafından düzeltildi (tarih)" satırı (`support_edited_at`).

## İki kararın A ve B hâlleri (karar 25 Aralık 2026: ikisi de; öneri `migrations/20261225130000_panel_options.sql`, `…140000_option_children.sql`, `…150000_option_clinician_direct.sql`, 25 Aralık 2026; testler `test_option_children.sql`, `test_option_clinician_direct.sql`)

Oguz, 25 Aralık 2026: önce iki kararın A ve B hâli de geliştirildi, aynı gün **ikisinin de canlıya alınmasına** karar verildi ("1-2 a-b ve varsa dahası"). A hâlleri yukarıdaki bölümdür. B hâlleri `app_config.panel_options` altında ayrı ayrı durur; her biri **kendi** yasal metnini ister (`legal`, yalnız o metnin yayın SQL'i yazar) ve ayrıca açılır (`on`). Metni yayımlanana kadar panelden açılamaz.

| | A (önerilen) | B |
|---|---|---|
| **1. Kimlikli analiz** | Aile grupları: kullanım günlerine göre, ad ile. Çocuk verisi yalnız kimliksiz toplam | Destek önerileri: rutini zorlaşan çocuklar; **ad yok, yaş grubu var**; tamamlama oranı, "Yapamam", bekleyen onay, son tamamlama ve 12 haftalık gidiş. Davranış günlüğü (sayısı dahil) okunmaz |
| Şart | v7 metinleri | Ebeveyn Aydınlatma 15-b (md. 5/2-f, meşru menfaat) + Moyo › Aile › Hesap'ta kapatma ayarı; ayrı izin ekranı yok (Oguz, 26 Aralık 2026) |
| **2. Uzman kaydı** | Kaydı yazan uzman 72 saatlik izin verir (26 Aralık 2026'da kalktı) | Owner, nedeni seçip en az 15 harflik gerekçeyle yalnız **aileye gönderilmiş raporu** açar; uzmanın notu ve yorumu, notlar ve seans kayıtları hiç dönmez. Günlük sınır ve uzmana bildirim yok (Oguz, 26 Aralık 2026); açılış teknik olarak 24 saat geçerli, silinemez kayıtta ve uzmanın listesinde |
| Şart | v7 + Moyo Mercek'te izin düğmesi | v7 + uzman sözleşmesi 2.3 ve 13.4-ç ile veri işleme eki değişikliği + uzmanlara önceden duyuru + avukat onayı |
| Düzeltme | Uzmanın düzeltme izni + yazılı isteği | Uzmanın yazılı isteği + "siz mi gönderdiniz" yanıtı |

**İkisinde de değişmeyenler:** aileye gönderilmiş rapor yalnız okunur; ailenin isteğiyle uzman kaydı değişmez; mesaj, ses, fotoğraf ve tanışma yanıtları okunmaz; çocuk için puan, tanı ya da risk derecesi üretilmez; listeler tanıtım, fiyat ya da erişim farkı için kullanılmaz.

**1B kapatma (uygulandı: `20261226160000_support_suggestions_optout.sql`, 26 Aralık 2026):** Moyo › Aile › Hesap › "Destek önerileri". `support_suggestions()` → `{available, on, other_off}`, `support_suggestions_set(on, platform)`; kayıt `support_suggestion_optouts` (ebeveyn başına, istemciye kapalı, KVKK dökümünde `destek_onerileri_kapali`). Ebeveynlerden biri kapatınca ailenin hiçbir çocuğu okunmaz; ötekisi onun yerine açamaz. Açık rıza koşulunu bu dosya kaldırmaz; `20261226170000_support_suggestions_basis.sql` kaldırır. Moyo'da ayrı izin ekranı yok (Oguz, 26 Aralık 2026).

**1B kuralları (uygulandı: `20261226170000_support_suggestions_basis.sql`, 26 Aralık 2026; canlıda bölüm kapalı):** onay aranmaz; ailede bir ebeveyn kapattıysa o ailenin hiçbir çocuğu okunmaz, kapatma anında geçerlidir (sonuç saklanmaz). Çocuğun adı dönmez, yaş grubu döner (`age_band`: K, A, B, C ya da boş). Beş liste: `rate_drop`, `low_rate`, `declined`, `waiting`, `quiet`; davranış (`behavior_up`) ve düzenli giden (`steady`) listeleri yok, çünkü amaç yalnız rutini zorlaşan aileye öneri. Yalnız son 12 hafta okunur. `panel_options.children.model = 'optout'` bu modelin kurulu olduğunu gösterir; yayın SQL'i `legal` işaretini yalnız bu varsa yazar. Panel ekranı çocuk adı gösteren aile sayfasına bağlantı vermez. Uzmanla ilgili davranış takibi (`behavior_incidents`) ve uzman bağlantısı hiç okunmaz. Dışa aktarma yok.

| Fonksiyon | Rol | Ne yapar |
|---|---|---|
| `admin_panel_options()` / `admin_panel_option_set(key, on, reason)` | owner | `children`, `clinician_direct`: metin yayında mı, açık mı |
| `admin_children_lists()` / `admin_children_list(key, reason, limit, offset)` / `admin_child_trend(child, reason)` | owner | Beş liste ve sayıları (`open`: okunabilen çocuk, `children`: bütün çocuklar); listenin çocukları; bir çocuğun 12 haftası (ikisi de gerekçeyle, kayda yazılır; kapatılmışsa hint `opted_out`) |
| `admin_clinic_record_index(family)` | owner | Ailenin uzman raporlarının içeriksiz listesi (yalnız aileye gönderilenler) |
| `admin_clinic_direct_open(kind, record, purpose, ref, reason)` | owner | Yalnız `kind = 'report'` (değilse hint `not_report`); `purpose`: `clinician_request`, `family_request` (ikisinde talep numarası şart), `service` (hata giderme), `security`, `legal`. Uzman yayındaki `sozlesme-uzman` ve `veri-isleme-eki` sürümlerini onaylamamışsa açılmaz (hint `not_accepted`). Sınır ve bildirim yok; 24 saat sonra yeniden açılır. Okuma `admin_clinic_record` ile: "Uzmanınızın " ile başlayan metin bölümleri çıkarılmış rapor; düzeltme yok |

## Eşzamanlı işlem (uygulandı 22 Aralık 2026; `migrations/20261222210000_conflict_guards.sql`)
- `admin_support_update(…, p_expected_updated_at)`: talep panelde açıldıktan sonra değiştiyse yazmaz, hint `support_conflict`; panel konuşmayı yeniler. Göndermeyen eski panel aynen çalışır.
- `admin_offer_codes_remove(p_batch, p_reason, p_billing)`: aylık ve yıllık kodlar aynı parti adını taşıyorsa yalnız seçilen tür silinir.
- `admin_verifications(p_status, p_limit, p_clinician)`: tek uzmanın başvuruları (kullanıcı sayfası; listenin ilk 200 satırına bağlı kalmaz).
- `admin_set_admin`: sahiplik değişiklikleri sırayla işlenir; en az bir sahip hep kalır.
- `admin_kvkk_request_update`: not gönderilmezse (null) eski iç not korunur.
- `admin_extend_trial`: ailenin kendi deneme süresine ve varsa ödül süresine ekler.
- Edge Function `support` `/reply`: sonucu bilinmeyen hata `unknown` (503), kaydedilip e-postası gitmeyen `send_failed` (502). `verify-doc` `purge`: `{removed, remaining}`; `remaining` doğruysa belge henüz silinmemiştir.
