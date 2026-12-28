# App Review notları (Moyo, Moyo Mercek, Moyo Oyun · 1.0.0)

Taslak: Koordinatör, 14 Aralık 2026. App Store Connect › uygulama › 1.0.0 › **App Review Information › Notes** kutusuna gider (en çok 4000 karakter). İnceleyici İngilizce okur; Türkçe arayüz adları tırnak içinde verilir.

- **Bu dosyaya yazılmaz:** iletişim adı, telefon, e-posta, deneme hesabı e-postası ve şifresi. Bunlar aynı bölümdeki **Contact Information** ve **Sign-In Information** alanlarına kullanıcı tarafından girilir.
- **Köşeli parantezler** `[...]` gönderimden önce doldurulur.
- **Kaynak:** etiketler iki uygulamanın ana dalından okundu (parent-app 7200f5b = derleme 210, clinic-app 570d299). Moyo Oyun bölümü ortak sözleşmeden yazıldı ve Oyun penceresinin oyun kodundan bildirdikleriyle düzeltildi (15 Aralık 2026, game-app c0bf85e = derleme 46).
- **24 Aralık 2026:** iki uygulamanın notuna Google ve Apple ile giriş satırı eklendi; App Store Connect'e henüz girilmedi (oradaki notlar 15 Aralık hâli). Etiketler gönderilecek derlemeyle yeniden karşılaştırılır.
- **Gönderim:** notlar kullanıcı onayından sonra API ile girilir (`admin-panel/tools/asc`). "Submit for Review" yalnız kullanıcı onayıyla basılır.

## Gönderimden önce (sıra önemli)

1. **Deneme hesapları** (kullanıcı):
   - Moyo ebeveyn hesabı ve Moyo Mercek uzman hesabı, ikisi de e-postası onaylı.
   - Moyo hesabı kullanıcının kendi hesabı (15 Aralık): bir aile, en az bir çocuk (Oyun inceleme koduna bağlı olan) ve birkaç rutin.
   - Mercek hesabı **bireysel uzman hesabı** (kullanıcı kararı 15 Aralık 2026). Bireysel uzman kendi alanının sahibidir (`role = 'owner'`), üyelik paketlerinin hepsini (Pro ve Klinik) görür. İnceleyici klinik özelliklerini denemek isterse "Hesap" › "Kendi kliniğini kur" ile klinik açar.
   - Mercek hesabında gerçek danışan ya da aile olmamalı (inceleyici kayıtları görür). Önerilen: Moyo deneme ailesi bu hesaba bağlı olsun (Mercek'te davet, Moyo'da kabul ve rıza); bağlı değilse uygulamadaki örnek aile ("Deniz · Örnek") yeter.
2. **Oyun inceleme kodu** (kullanıcı, SQL Editor): `select public.review_code_set('<Moyo deneme hesabının e-postası>', '<çocuğun adı>');`. Dönen kod `[OYUN KODU]`, çocuğun adı `[ÇOCUK ADI]` yerine yazılır. Kullanıcı 15 Aralık'ta çalıştırdı; kod ve hesap bilgisi bu dosyaya yazılmaz, App Store Connect'e girilir.
3. **Supabase Edge Function `billing-webhook`:** `BILLING_ALLOW_SANDBOX=1` kalır. Apple inceleyicisi satın almayı sandbox ortamında yapar; değişken silinirse inceleyicinin aldığı Pro açılmaz (2.1 reddi). Ayrıntı `CANLIYA_ALMA.md` 1.
4. **Erişim kilidi:** e-posta bağlantıları (`/auth`) deneme hesapları onaylı olduğu için incelemeyi engellemez. Kilit yayın günü kalkar.

## Moyo (com.parentapp.ios)

```text
Moyo is the parent app of a family routine system. Parents add their children, plan daily routine steps, approve the steps the child completed and send rewards. The child uses a separate game app, Moyo Oyun. A parent may optionally link the specialist who already works with their child (the specialist uses our separate app Moyo Mercek, shown inside Moyo as "Moyo Uzman"); records are shared only after the parent's explicit consent, which can be withdrawn at any time. Moyo is not a medical service and does not diagnose. The interface is Turkish and the app is offered in Turkey only.

Moyo is free: no in-app purchases, no subscriptions, no ads, no tracking.

Sign-in: e-mail and password, Google, or Sign in with Apple. Please use the e-mail demo account below; a new Google or Apple account starts empty.

Demo account: see Sign-In Information. It is a confirmed e-mail account with a family, a child and routines. The same child is connected to Moyo Oyun through the review code in Moyo Oyun's notes, so a step the child marks done in the game appears in "Bugün" for approval. No SMS or two-factor step is required.

Where to find things (Turkish labels in quotes):
1. Bottom tabs: "Bugün" (today's steps and approvals), "Uzmanım" (specialist), "Rutinler" (routines), "Gelişim" (progress), "Aile" (family and account).
2. Linking the child's game: "Aile" > a child > "Moyo Oyun" card > "Giriş kodu üret" shows a one-time code and QR for Moyo Oyun. To review Moyo Oyun on its own, use the permanent review code in Moyo Oyun's review notes.
3. Specialist (optional): "Uzmanım" > "Uzman bağla" needs an invite code that a specialist sends from Moyo Mercek.
4. Support: "Aile" > "Hesap" > "Geri bildirim gönder" opens https://moyoapp.com.tr/destek.
5. Account deletion: "Aile" > "Hesap" > "Hesabımı sil", type "SİL", confirm, then enter the password. The family's data is deleted when no other parent is in the family.
6. Legal texts: "Aile" > "Hesap" > "Yasal ve gizlilik".
7. Permissions: notifications are requested after the first-use guide, not at launch. The microphone is used only when the parent taps record. Photos come only from the system picker. The camera is not used.

Messages: there is no public chat, no user search and no public content. A parent exchanges messages only with their own child, whose game the parent linked with a one-time code; the parent can disconnect the child's game at any time. A linked specialist can send notes and reports to the parent; there is no open chat with specialists.

E-mail links (sign-up confirmation, password reset) open https://ebeveyn.moyoapp.com.tr/auth, which hands over to the app through Universal Links.
```

## Moyo Mercek (com.clinicapp.uzman)

```text
Moyo Mercek is for child-development professionals (psychologists, special-education teachers, therapists) who work with families that use our parent app Moyo. A specialist invites a family; the parent accepts the invite in Moyo and explicitly consents to share their child's routine and behaviour records. The specialist then sees those records as charts and session-preparation summaries. The parent can withdraw consent at any time. Moyo Mercek is a record-keeping and reporting tool for professionals; it is not a medical device and does not diagnose. The interface is Turkish and the app is offered in Turkey only. It runs on iPhone and iPad.

Sign-in: e-mail and password, Google, or Sign in with Apple. Please use the e-mail demo account below; a new Google or Apple account starts empty.

Demo account: see Sign-In Information. It is a confirmed individual specialist account on the free plan, with one linked demo family (the parent demo account from Moyo's review notes) and the built-in sample family. All plans (Pro and Klinik) are visible on the paywall. To try the clinic (team) features, open "Hesap" > "Kendi kliniğini kur" and create a clinic; you become its owner. The sample family "Deniz · Örnek" is generated on the device and drives the guided tour.

Navigation: the menu button opens "Danışanlar" (clients), "Takvim" (calendar), "Aileyi davet et" (invite a family), "Davetlerim" (my invites), "Nasıl kullanılır?" (how to use) and the account row ("Hesap"). Inside a client: "Rutin", "Davranış", "Gelişim", "Notlar".

Subscriptions (auto-renewable, group "Moyo Mercek Üyelik"):
- Moyo Mercek Pro, monthly or yearly: one specialist.
- Moyo Mercek Klinik, monthly or yearly: up to 10 specialists.
The free plan covers 3 families with all features; there is no free trial. The paywall is at "Hesap" > "Üyelik" and also opens when a 4th family is invited. Prices are loaded from the App Store. "Satın alımları geri yükle" = Restore Purchases, "Aboneliği yönet" = Manage Subscription. The Terms of Use (Apple standard EULA), the Specialist Service Agreement and the Privacy Policy are linked on the paywall.

Account deletion: "Hesap" > "Hesabı sil" > "Devam et", then enter the password and tap "Hesabı sil".

Permissions: notifications only. No camera, microphone, photos or tracking.

E-mail links (sign-up confirmation, password reset) open https://uzman.moyoapp.com.tr/auth, which hands over to the app through Universal Links.
```

## Moyo Oyun (com.gameapp.ios) · Oyun penceresi doğruladı (15 Aralık 2026, derleme 46)

```text
Moyo Oyun is the child's game in the Moyo family system. The child has no account and enters no personal data. The game opens with a code that a parent creates in the Moyo parent app (one-time, 15 minutes) or by scanning its QR code ("QR okut").

Review code: [OYUN KODU]. This permanent code is for App Review: type it on the first screen and tap "Adaya gir". It connects to the child "[ÇOCUK ADI]" of the Moyo demo account, so routines and rewards are already there.

Game loop: the child sees today's routine steps from the parent, marks them done in the game, and the parent approves them in Moyo. Approved steps earn in-game rewards: "İnci" (pearls; the parent sets the amount) and "Güneş Taşı" (sun stones; they open new parts of the island and are used when the child asks the parent for a real-life reward). These rewards cannot be bought.

No in-app purchases, no ads, no third-party analytics, no tracking, no chat with strangers. Messages exist only within the child's own family: the child sends ready-made stickers (and short text from age 9); the child receives text, photos, voice messages and stickers from the family.

Parental gate: settings (legal pages, external links, notification setting), the first use of the camera on the device (used only to scan the parent's QR code; the camera reads QR codes only) and the notification explanation are behind a parental gate (a question for an adult).

Notifications are never requested at launch. They are requested only if the parent enabled them for the child in Moyo, after the first approved step, behind the parental gate.
```
