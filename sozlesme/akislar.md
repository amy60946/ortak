# Uygulamalar arası akışlar

Her adımda **hangi uygulamanın** ne yaptığı ve hangi tablo/fonksiyonun kullanıldığı yazılıdır.
Uygulamalar birbirleriyle doğrudan konuşmaz; her şey ortak Supabase veritabanı üzerinden olur.

Simgeler: **[P]** ParentApp (ebeveyn) · **[O]** Oyun (GameApp, çocuk) · **[K]** ClinicApp (uzman) · **[S]** Sunucu (Supabase fonksiyonu/tetikleyicisi)

Kaynak:
- `parent-app/supabase/migrations/20261013000000_init.sql`, `20261014000000_task_repeat_order.sql`
- `game-app/supabase/proposed/20261015000000_pofi_game.sql` (uygulandı)
- `ortak/supabase/migrations/20261019000000_clinic.sql` (uygulandı); `parent-app`, `src/lib/clinic.ts`, `src/components/ClinicShare.tsx`
- `parent-app/src/store.tsx`, `src/lib/auth.tsx`, `src/screens/ReviewScreen.tsx`, `src/screens/TasksScreen.tsx`, `src/screens/TaskDetailsScreen.tsx`
- `game-app/Assets/_Pofi/Scripts/Logic/Services/Supabase/SupabaseAuthService.cs`, `SupabaseGameService.cs`, `Services/RoutedAuthService.cs`, `Auth/LoginThrottle.cs`, `State/SyncCoordinator.cs`, `State/SaveRestore.cs`, `Tasks/ChildTask.cs`, `Tasks/TaskSync.cs`, `Economy/Wallet.cs`, `Economy/XpSystem.cs`
- `parent-app/docs/SUPABASE.md`, `parent-app/docs/DURUM.md`, `game-app/docs/M4_SUNUCU_ONERISI.md`, `M4_UYGULAMA.md`

Son güncelleme: 2026-10-24 (3.1a hoş geldin coini, P11 ilk ödül talebi)

---

## 1. Ebeveyn kaydı ve aile

| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [P] | Ebeveyn e-posta + şifreyle kayıt olur (meta: `nickname`, `name`, `avatar`). | `auth.users` |
| 2 | [S] | Anonim olmayan yeni kullanıcı için aile + profil oluşturulur. | tetikleyici `handle_new_user` → `families`, `profiles` |
| 3 | [P] | Ebeveyn çocuk ekler (ad, avatar, cinsiyet, doğum günü) ve isterse yaş bandını seçer. | `children` insert; ardından `set_child_age_band` |

### 1.1 İkinci ebeveyn daveti
| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [P] (ebeveyn 1) | Aile › + › Ebeveyn › "Davet kodu üret". | `create_invite_code('parent')` → 6 karakter, **24 saat** |
| 2 | [P] (ebeveyn 2) | Karşılama › Başla › "Davet kodun var mı?" › Evet bölümüne kodu yazar, sonra kayıt olur ya da girer (e-posta, Google, Apple); kod cihazda bekler, oturum açılınca kendiliğinden kullanılır (30 Aralık 2026). Kendiliğinden kullanma yalnız kodu yazan kişinin süren girişinde: giriş bırakıldıysa ya da kod bağlantıyla geldiyse sonraki girişte kod ve hesap gösterilip sorulur. Ya da Aile › Hesap › "Kod gir". Tek kural: önce uzman daveti `claim_clinic_invite`, değilse `join_family`. Katılan tanışma sorusu ve çocuk adımı görmez: yalnız "Seni nasıl görsün" (aile ve çocuklar aynı ekranda), sonra uygulama. Kod kullanılamazsa neden ve kod kutusu aynı ekranda; "Kodsuz devam et" kendi ailesini kurar. Ailesinde çocuk ve başka ebeveyn olan kişiye önce sorulur; çocuğu olan tek ebeveyni sunucu almaz. | `join_family(code)` |
| 3 | [S] | Profil yeni aileye taşınır, kod tüketilir. Ebeveyn 2'nin eski ailesinde başka ebeveyn yoksa eski aile **ve tüm verisi silinir** (uygulama önce uyarır). | `profiles.family_id`, `invite_codes.used_at` |

---

## 2. Çocuğu oyuna bağlama (giriş kodu)

| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [P] | Aile › çocuk › Genel › "Giriş kodu üret". Aynı çocuğun kullanılmamış eski kodu geçersiz olur. | `create_invite_code('child', child_id)` → **24 saat**, tek kullanım |
| 2 | [P → çocuk] | Ebeveyn kodu çocuğa söyler/gösterir (uygulama dışı). ParentApp kodu yazıyla **ve QR olarak** gösterir (§2.0). | — |
| 3 | [O] | Çocuk kodu yazar ya da QR okutur (§2.0). Oyun büyük harfe çevirir, harf/rakam dışını atar, 6 karakter değilse hata. Hatalı denemelerde istemci beklemesi: 3 serbest, sonra 15 sn → ikiye katlanarak en fazla 300 sn. | `ChildCode`, `LoginThrottle` |
| 4 | [O] | Oturum yoksa **anonim oturum** açar. | `POST /auth/v1/signup` (anonim). Supabase'de "Anonymous Sign-Ins" açık olmalı. |
| 5 | [O → S] | Kodu kullanır. | `redeem_child_code(code)` → `{child_id, family_id, name, avatar, age_band}` |
| 6 | [S] | `children.user_id = auth.uid()` yapılır, kod tüketilir. Ebeveyn hesabıyla çağrılırsa reddedilir. | `children`, `invite_codes` |
| 7 | [O] | Yenileme anahtarı ve çocuk bilgisi cihazda güvenli saklanır; sonraki açılışlarda sessizce yenilenir. | `pofi.refresh_token`, `pofi.child` |
| 8 | [O] | İlk senkrondan **önce** sunucudaki oyun yedeğine bakar: yereldeki kayıt boşsa ya da yedek daha yeniyse yedeği alır (telefon değişimi). | `game_save_get()`; `SaveRestore` |
| 9 | [P] | Realtime ile çocuğun "bağlı" olduğu görünür (`linked` = `user_id` dolu). | `children` (Realtime) |

Not: Oyunun deneme kodları (`A1A1A1`, `B2B2B2`, `C3C3C3`) sahte arka uca gider; bu akışı kullanmaz.

### 2.0 QR ile bağlama (karar 26 Ekim 2026, kullanıcı: "QR ile ilerleriz; kodla da giriş yapılabildiği için PC'de o kullanılır")

Yeni sunucu işi yok: QR yalnız 1. adımdaki **aynı** kodu taşır (aynı süre, tek kullanım, aynı `redeem_child_code`).

| Konu | Kural |
|---|---|
| QR içeriği | `pofiadasi://baglan?kod=<KOD>` (KOD = 6 harf/rakam, büyük harf). Başka alan, çocuk adı ya da kimlik **konmaz**. |
| ParentApp [P] | "Giriş kodu üret" ekranında kodun yanında QR (orta düzey hata düzeltme, en az 220 pt, beyaz kenar payı). Kod yazıyla da görünür kalır (bilgisayar/tarayıcıda oyun kodla açılır). Süre dolunca QR de söner. |
| Oyun [O] — uygulama içi | Giriş ekranında "QR okut" (yalnız iOS uygulamasında; tarayıcı/bilgisayar sürümünde düğme yok, kod yazılır). Kamera yalnız bu ekranda, yalnız okumak için açılır; görüntü kaydedilmez, gönderilmez; üçüncü taraf kütüphane yok (iOS'un kendi okuyucusu). Kamera bu cihazda **ilk kez** istenmeden önce oyunun ebeveyn kapısı sorusu çıkar (geçilince bir daha sorulmaz). Okunan kod kutuya yazılır ve giriş başlar. |
| Oyun [O] — telefonun kamerası | Oyun `pofiadasi://` şemasını tanır: sistem kamerasıyla okutulunca oyun açılır, kod kutuya **yazılır ama giriş kendiliğinden başlamaz** — çocuk "Adaya gir"e basar (başka bir sitenin bağlantısı cihazı habersizce başka hesaba bağlayamasın). Oturum açıksa bağlantı yok sayılır. |
| Geçersiz QR | Şema/biçim tutmazsa "Bu QR Pofi Adası'nın değil" uyarısı; kod denemesi sayılmaz (`LoginThrottle` yalnız sunucuya giden denemede artar). |
| Kurulum kartındaki iki kare (26 Aralık 2026) | Moyo'nun kartında oyunu **indirme** karesi (`https://leikki.com.tr/oyun/indir`; eski sürümde `https://moyoapp.com.tr/oyun/indir`; 1. adım) giriş kodu taşımaz. Oyun onu okuyunca bunu söyler; iPhone ve iPad'de okuyucu kapanmaz, giriş kodunun karesini bekler. |

**İlk görev önerisi (karar 26 Ekim 2026, kullanıcı; ParentApp'te yapılacak):** ebeveyn "Giriş kodu üret"e bastığında çocuğun hiç
görevi yoksa kod üretilmeden önce **yumuşak** bir adım çıkar: "Çocuğunuz adada ilk olarak panoya bakacak. Şimdi ilk görevi
ekleyelim mi?" + yaşına uygun 3 hazır görev (`veri/gorev_sablonlari.json`, tek dokunuşla ekle) + "Sonra ekleyeceğim" (kod yine
üretilir). Kesin engel konmaz (kayıtta vazgeçmeyi önlemek için). Oyunda pano hiçbir zaman boş başlamaz: rehberin hoş geldin görevi
(`ekonomi.md` §5A) ilk ziyarette panonun en üstündedir. Sunucu değişikliği yok (`create_invite_code` aynı).

### 2.0a App Review kalıcı kodu (`migrations/20261110200000_review_child_code.sql`, 10 Kasım 2026; uygulandı 22 Kasım 2026)

Apple inceleyicisinin oyuna girebilmesi için **inceleme ailesinin** tek bir çocuğuna süresiz, tekrar kullanılabilir kod.

| Adım | Kim | Ne |
|---|---|---|
| 1 | Kullanıcı | ParentApp'te (Moyo) yalnız inceleme için bir aile hesabı açar (gerçek aile değil; Apple'a verilecek deneme hesabı da bu olabilir) ve bir çocuk ekler (ör. "Deniz"). |
| 2 | Kullanıcı (SQL Editor) | `select public.review_code_set('<inceleme ebeveyninin e-postası>', 'Deniz');` → kod döner (ör. `O7KQ2M`). Yeni kod, o çocuğun eski inceleme kodunu kapatır. Kapatmak: `select public.review_code_off('O7KQ2M');` |
| 3 | Kullanıcı (App Store Connect) | Pofi Adası › App Review Information › Notes: kod + kısa yol tarifi. |
| 4 | [O] İnceleyici | Giriş ekranına kodu yazar; `redeem_child_code` aile kodu bulamazsa etkin inceleme koduna bakar, çocuğu bu cihaza bağlar (kod tükenmez; `use_count`, `last_used_at`). |

Kurallar: kod "O" + 5 karakter (aile kodlarının alfabesinde O, I, L, 0, 1 yok, çakışmaz; O yerine 0 da kabul). Ebeveynin yeni aile kodu üretmesi inceleme kodunu bozmaz. Deneme sınırları aynen geçerli. Tablo istemciye kapalı (RLS açık, politika yok); `review_code_set/off` yalnız sunucu yetkisiyle (SQL Editor). İnceleme çocuğu her girişte son giren cihaza geçer: kullanıcının kendi deneme cihazını bu çocuğa bağlamaması gerekir.

### 2.1 Bağlantıyı kaldırma
| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [P] | Aile › çocuk › "Cihaz bağlantısını kaldır". | `unlink_child_device(child_id)` → `children.user_id = null` |
| 2 | [O] | Sonraki denetimde kendi `children` satırını göremez → "Bağlantın kapatıldı, yeni kod iste". Bu cihazdaki oyun kaydı ve oturum **silinir** (2 Kasım 2026, `hukuk/42` satır 30); sunucudaki yedek kalır, yeni kodla bağlanınca geri gelir (`SaveRestore`). | `GET children?user_id=eq.<uid>` boş → `Revoked`; `child_me` → `42501` |
| 3 | [P] + [O] | Yeniden bağlanmak için 2. bölümdeki akış yeni kodla tekrarlanır. | |

---

## 3. Görev → çocuk tamamlar → ebeveyn inceler → coin

| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [P] | Ebeveyn görev oluşturur (hazır şablondan ya da özel): başlık, emoji, açıklama, başlangıç, tekrar (`daily`/`weekly`/`monthly` + günler), bitiş, hatırlatma, **inceleme gereksin mi** (varsayılan evet). | `tasks` insert |
| 1a | [P] | **Hazır rutin** (27 Ekim 2026, yalnız ParentApp; veritabanı değişmez): Görev Oluştur'un üstündeki "Hazır rutinler" kartları (Güne hazır sabah, Okul dönüşü, Sakin akşam, Haftalık ev işleri, Ailece bir hafta, Hafta sonu keyfi; Görevler boşken "Bir rutinle başla"). Katalogdaki 4–6 görev tek seferde, **her biri ayrı tekrarlayan görev** olarak eklenir: kimin için, hafta içi / hafta sonu / her gün (gün gün seçim yok, eklendikten sonra görev düzenlemesinden; haftalıklarda her görevin kendi günü), saat = `reminder` (isteğe bağlı) ve gün bölümü, zorluk/coin katalogdan, inceleme açık. Eklemeden önce görev çıkarılır, adı ya da saati değiştirilir. Olay `routine.add` (`id`, `n`, `kids`, `timed`). Liste: `veri/hazir_rutinler.json` (tek kaynak; ParentApp kopyası `src/data/routines.json`, `bash tools/sync_routines.sh <ortak>/veri/hazir_rutinler.json`). | `tasks` + `task_assignments` insert (adım 1–2 ile aynı) |
| 2 | [P] | Görevi bir ya da daha çok çocuğa atar; her atamada zorluk ve coin (varsayılan Kolay 5 / Orta 10 / Zor 20, elle değişir). | `task_assignments` insert |
| 3 | [O] | Senkronda (zamanlaması Unity katmanında; doğrulanmalı) dünden 7 gün sonrasına kadar görev örneklerini çeker. Tekrarlar sunucuda açılır. Kaydı olmayan örnek `assigned`. | `child_tasks(from, to)` |
| 4 | [O] | Yeni görev için oyunda rozet + pet'ten bildirim. | `TaskEvent.NewTask` |
| 5 | [O] | Çocuk "Yaptım" ya da "Yapamam" der. Ekranda hemen görünür; ağ yoksa kuyrukta bekler (aynı görev için yalnız son niyet gönderilir). Gün geçtiyse ("kaçırıldı") işaretlenemez. | yerel `TaskBoard.Outbox` |
| 6 | [O → S] | Kuyruk gönderilir. | `child_set_status(task_id, date, 'pending' \| 'declined' \| 'assigned')` |
| 7 | [S] | `requires_review = true` → `pending` yazılır. `requires_review = false` → doğrudan `approved` (**coin hemen**, adım 10'a atla). `declined` → yalnız kayıt. `assigned` → kayıt silinir (geri al). Ebeveyn karar verdiyse değişmez. | `completions` |
| 8 | [P] | Realtime ile değişiklik gelir; **İnceleme** ekranında `pending` olanlar listelenir; Görevler'de durum etiketi (Onay bekliyor / Tamamlandı / Yapamadı / Reddedildi). | `completions` (Realtime) |
| 9a | [P] | **Onay:** kayıt `approved` yapılır. | `review_completion(..., 'approved')` (19 Ekim kararı; önceden doğrudan `completions` update) |
| 9b | [P] | **Ret:** ebeveyn isterse not yazar ("Yatak dağınık kalmış"); kayıt silinmez. | `review_completion(task, child, date, 'rejected', note)` |
| 9c | [P] | **İnceleme ayrıntısı** (`20261027130000_review_detail`, uygulandı, 27 Ekim 2026): satıra dokununca alt sayfa — "Motive etmek ne kadar zordu?" (1–5, isteğe bağlı, uzmana akar), Güneş Taşı − / + (0–6, varsayılan zorluğa göre), not (≤ 140, oyunda görünür), **Reddet / Tekrar dene / Onayla**. Satırdaki ✓ hızlı onay olarak kalır. | `review_completion(task, child, date, status, note, motivation, stones)` |
| 9d | [P → O] | **Tekrar dene:** kayıt `retry` olur, çocuğa `task_retry` bildirimi (not gövdede). Oyunda Atandı + tekrar bayrağı: "Yaptım" yeniden açık, kartta "Bir daha dener misin? Ailenden not: …" (not yoksa "Ailen bir daha denemeni istiyor"), Mavi haber verir; onay notu da kutlamada ve onaylı kartta (game-app 2bd61af; eski sürüm: Atandı, not görünmez). Çocuk yeniden "Yaptım" der → adım 6. Yalnız bugünün görevi. | `review_completion(..., 'retry', note)` → `child_set_status` |
| 10 | [S] | `approved`'a geçişte coin deftere eklenir (atamadaki `coins`). Onay geri alınırsa (başka duruma geçiş ya da silme) verilen tutar düşülür; görev/atama silinirse kazanılan coin kalır. | tetikleyici `completions_coin` → `coin_ledger` (`task` / `task_undo`) |
| 10a | [S] | Aynı geçişte **Güneş Taşı** yazılır: kolay 1 / orta 2 / zor 3 (`20261019030000_sun_stones`, uygulandı 19 Ekim). Geri almada o tamamlamanın taşı düşer. | tetikleyici `completions_sun_stone` → `sun_stone_ledger` |
| 11 | [O] | Sonraki senkronda görev durumu `approved`/`rejected` gelir (nihai; kuyruktaki çocuk niyeti düşer). Onayda kutlama sahnesi; retde ebeveynin notu gösterilir. | `child_tasks` (`status`, `parent_note`); `TaskEvent.Approved/Rejected` |
| 12 | [O] | Bakiye sunucudan alınır, artış "kazanılan coin" olarak kutlanır. Aynı gün ilk onayda görev serisi bonusu XP'si verilir (coin değil). | `child_me().balance`; `TaskStreak` |
| 12a | [O] | Onaylı her görev örneği için bir kez: zorluğa göre XP (6/10/14, günlük sınıra sayılmaz; görünmez günlük payı var — `ekonomi.md` 5.2) ve becerisine 1 yıldız (`ekonomi.md` 5B). Taş toplamı `child_me().sun_stones`'tan alınır; çocuk taşları adadaki onarım noktalarına yerleştirir. | `child_tasks` (`skill`, `difficulty`); `child_me().sun_stones` |
| 13 | [P] | Ebeveyn çocuğun bakiyesini görür. | `child_balance(child_id)` |

### 3.1 Coin harcama (oyun içi, ebeveyn adımı yok)
| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [O] | Çocuk dükkânda eşya seçer; seviye kilidi, sahiplik, pete uyum ve bakiye oyunda denetlenir. Coin yerelde "bekleyen" olarak düşer, eşya hemen envantere girer. | `ShopRules.Buy`, `Wallet.TrySpend` |
| 2 | [O → S] | Harcama, istemcinin işlem kimliğiyle gönderilir (çevrimdışıysa kuyrukta kalır). | `spend_coins(tx, item_id, qty)` |
| 3 | [S] | Fiyat `game_items`'tan; aynı işlem iki kez düşülmez; bakiye yetmezse reddedilir. | `coin_ledger` (`spend`) |
| 4 | [O] | Kabul → kesinleşir. Ret (`not_enough_coins` / `unknown_item`) → eşya envanterden geri alınır, bakiye sunucudakine eşitlenir. | `Wallet.Acknowledge/Reject` |
| 5 | [P] | Ebeveynin gördüğü bakiye düşer (bir sonraki `child_balance` çağrısında). | |

### 3.1a Hoş geldin coini (coin kuralının tek istisnası; öneri `migrations/20261024100000_welcome_coins_first_reward.sql`, uygulandı 24 Ekim 2026)
| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [O] | Çocuk Okti'yi **ilk kez beslediğinde** oyun hoş geldin coinini ister (çevrimdışıysa kuyrukta bekler; tekrar göndermek zararsızdır). | `claim_welcome_coins()` |
| 2 | [S] | Bu çocuğa daha önce verilmediyse deftere **+20** (`reason='welcome'`) yazar → `{ok:true, coins:20, balance, error:null}`. Verildiyse yazmaz → `{ok:false, coins:0, balance, error:'already_claimed'}`. Ebeveyn hesabı ya da bağlı olmayan oturum: `42501`. | `coin_ledger` (`welcome`) |
| 3 | [O] | `balance`'ı sunucu bakiyesi olarak alır (`Wallet.ApplyServerSnapshot`); `ok:true` ise kutlar ve çocuğu dükkâna (ilk aksesuar, ör. `glasses_round` 15) yönlendirebilir. `already_claimed` sessizce geçilir. | — |
| 4 | [P] | Ebeveyn bakiyede 20 coini görür (bildirim yok). Coin geçmişi gösterilirse satır adı "Hoş geldin hediyesi". | `child_balance(child_id)`, `coin_ledger` |

### 3.2 Oyun kaydı yedeği
| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [O] | Her başarılı senkronun sonunda oyun durumu (pet, envanter, XP, seviye, ev …) sunucuya yazılır. | `game_save_put(data)` (≤ 262 144 bayt) |
| 2 | [P] | Okuma izni var; ParentApp bugün kullanmıyor. | `game_saves` |

---

**Oyunda görevi veren ebeveyn (`migrations/20261201130000_child_tasks_from.sql`, 1 Aralık 2026; Moyo Oyun 10):** macera kartında ve ayrıntısında adımı ekleyen ebeveynin adı ve Okti yüzü (`child_tasks` `from_name`, `from_avatar`; `veritabani.md` 47). Boşsa oyun ad ve yüz göstermez (varsayılan Okti yüzü ya da "Ailen": Oyun penceresinin kararı). Tanınmayan avatar değeri mesaj ve hediyedeki gibi varsayılan Okti yüzüne düşer.

## 4. Posta (mesajlar)

| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [P] | Ebeveyn çocuğa yazı, fotoğraf ya da sesli mesaj gönderir. Fotoğraf/ses önce Storage'a yüklenir, sonra mesaj kaydı eklenir (kayıt başarısızsa dosya silinir). | Storage `mail/<family_id>/<id>.<uzantı>`; `messages` insert (`sender='parent'`, `kind` `text`/`image`/`audio`) |
| 2 | [P] | Diğer ebeveyn Realtime ile anında görür. | `messages` (Realtime) |
| 3 | [O] | Posta kutusu (23 Ekim 2026'dan beri): `child_messages` okunur, açılınca `mark_messages_read()`, B/C grubu `child_send_message` (yazı/çıkartma) yazar; fotoğraf/ses `mail` kovasından imzalı bağlantıyla. Realtime yok: oyun her eşitlemede (20 sn, öne gelişte de) yeniler. | `child_messages`, `child_send_message` |
| 4 | [K] | Erişim **yok** (klinik önerisinde de Posta uzmanla paylaşılmaz). | — |

---

## 5. Uzman (klinik) paylaşımı — uygulandı

> **Uygulandı (19 Ekim 2026).** SQL: `supabase/migrations/20261019000000_clinic.sql`.
> ParentApp tarafı aynı dalda "Aile › Hesap › Uzmanım" (`ClinicShare.tsx`, `lib/clinic.ts`). ClinicApp henüz yazılmadı.

### 5.1 Uzman hesabı ve ekip
| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [K] | Uzman kayıt olur; meta `account='clinician'`, `name`, `title`, `clinic_name`, `practice` (`solo` / `clinic`; yalnız arayüz: bireyselde `clinic_name` = uzmanın adı, ana ekranda ekip bölümü yok; 26 Ekim 2026). | `auth.users` |
| 2 | [S] | Aile **oluşturulmaz**; yeni klinik (`plan='trial'`, 14 gün, 3 koltuk) + uzman (`role='owner'`). | `handle_new_user` → `clinics`, `clinicians` |
| 3 | [K] (sahip) | Ekip daveti üretir. | `clinic_create_invite('clinician')` → **7 gün** |
| 4 | [K] (yeni uzman) | Kayıtta `team_code` verir; koltuk doluysa reddedilir. | `handle_new_user` → `clinicians` (`member`) |
| 4a | [K] (giriş yapmış uzman) | Profil › "Ekip koduyla katıl": hesabı varsa kodla katılır. Eski kliniği **boşsa** (başka uzman, paylaşım, not, hedef yok) silinir; doluysa reddedilir. Sahibe `team_joined` bildirimi. | `clinic_join_team(kod)` (`20261021100000`, uygulandı) |
| 5 | [K] (üye) | Profilinde klinik adı, klinik sahibi ve davet edenin adı görünür; danışan listesi kliniğin bütün etkin paylaşımlarıdır (sahip ile aynı). | `clinician_me()` → `owner_name`, `invited_by_name`, `joined_at` (`20261021100000`, uygulandı) |

### 5.2 Aile paylaşımı (ebeveynin açık rızası)
| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [K] | Uzman aile davet kodu üretir (isteğe bağlı etiket, ör. danışanın takma adı). | `clinic_create_invite('family', label)` → 6 karakter; **48 saat + bağlantı (bölüm 10)** |
| 2 | [K → ebeveyn] | Kodu aileye verir (uygulama dışı). | — |
| 3 | [P] | Ebeveyn Uzmanım › kodu yazar; **rıza vermeden önce** klinik adı, uzman adı ve unvanını görür. | `clinic_invite_preview(code)` |
| 4 | [P] | Paylaşılacak çocuğu seçer, "Onaylıyorum, paylaş". | `redeem_clinic_invite(code, child_id)` |
| 5 | [S] | Rıza kaydı oluşur (`status='active'`, `consent_by`, `consent_at`), kod tüketilir. | `clinic_links` |
| 6 | [K] | Uzman o çocuğun görevlerini, atamalarını, tamamlamalarını ve ABC kayıtlarını **yalnız okur**. Posta, coin defteri, oyun kaydı görünmez. | RLS `clinic_sees_child` |
| 7 | [P] | Ebeveyn etkin paylaşımlarını görür. | `family_clinic_links()` |

### 5.3 Rızayı geri alma
| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [P] ya da [K] | "Paylaşımı durdur". | `revoke_clinic_link(link_id)` → `status='revoked'`, `revoked_at`, `revoked_by` |
| 2 | [S] | Uzmanın o çocuğa erişimi **hemen** biter (politikalar yalnız `active` bağlantıya bakar). Uzmanın kendi notları/hedefleri klinikte kalır. | — |
| 3 | [P] | Paylaşımı biten bağlantının bekleyen önerileri ParentApp'te gösterilmez. | `lib/clinic.ts` süzgeci |
| 4 | [S] | Klinikteki kişilere daha önce gitmiş, o çocuğu anlatan bildirimler silinir; "Paylaşım durduruldu" haberi kalır (öneri `20261228161000`). | `notifications` |

### 5.4 Uzmanın görev önerisi
| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [K] | Uzman rızalı bağlantı için görev önerir. Form ParentApp "Görev Oluştur" ile **birebir aynı**: şablon (kategori, ara) ya da özel görev; açıklama; zorluk + ödül (0–50); başlangıç; tek seferlik / tekrarlayan (her gün · haftalık günler · aylık günler) + son tarih; hatırlatma saati; inceleme gerekli; ebeveyne not. `pending` iken **günceller** (`clinic_update_suggestion`) ya da geri çeker. | `clinic_task_suggestions` insert (`status='pending'`) |
| 2 | [P] | Görevler ekranında bekleyen öneri bildirimi; Uzmanım'da kabul/ret. | `clinic_task_suggestions` select (`status='pending'`) |
| 3a | [P] | **Kabul:** öneri `accepted` yapılır, ardından ParentApp **kendisi** görev oluşturur. Öneri alanları göreve birebir taşınır: `title`, `emoji`, `skill`, `description`, `recurring`, `repeat_kind`, `repeat_days`, `end_date`, `reminder`, `requires_review`; atamada `difficulty` ve `coins` (null ise zorluğun varsayılanı 5/10/20); `start_date` null ya da geçmişse bugün. Ebeveyn kabul etmeden önce görev ekranında bunları değiştirebilir. (Eski öneriler — yeni sütunlar boş — için önceki varsayılanlar: bugün, `daily`, inceleme gerekli.) | update `status='accepted'`, `decided_at`; `tasks` + `task_assignments` insert; ardından öneriye `task_id` yazılır |
| 3b | [P] | **Ret:** `declined`. | update `status='declined'` |
| 4 | [O] | Kabul edilen görev oyuna sıradan bir görev olarak gelir (3. bölüm akışı). | `child_tasks` |

Not: Görev oluşunca ParentApp öneriye `task_id` yazar; uzman önerisinin hangi göreve dönüştüğünü buradan izler (ParentApp'te 22 Ekim 2026'dan beri).

**Günlük rutin v2 (kullanıcı kararı 28 Ekim 2026; `migrations/20261028200000_routines_v2.sql`, uygulandı 28 Ekim 2026; veritabani.md 21):** aşağıdaki ilk sürümün yerine geçer.

| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [K] | **Yaşa göre rutinler:** katalog her rutini bir yaş grubu aralığı için tutar (`veri/hazir_rutinler.json` sürüm 2, `ages` + `theme`; aynı konunun K / A–B / C sürümleri). Uzmana çocuğun yaş grubuna (`children.age_band`, yoksa doğum gününden; `durumlar.md` §4) uyan sürüm gösterilir; yaş bilinmiyorsa hepsi yaş etiketiyle. Rutindeki her görevin katalog yaşları rutinin bütün yaş gruplarını kapsar (`tools/check_routines.py`); bu yüzden "yaşa uymayan görevi ayıkla" (eski E seçeneği) gerekmez. | — |
| 2 | [K] | **Saat ve gün (F):** rutin penceresinde görev saatleri tek tek ya da hep birlikte (±15/30 dk) kaydırılır; tekrar: hafta içi · her gün · seçili günler. | öneri `reminder`, `repeat_kind`, `repeat_days` |
| 3 | [K] | **Hedefe bağlama (D):** isteğe bağlı "Hangi hedef için?" — yalnız bu paylaşımın takip planındaki hedef. Hedef kartında bağlı rutinin bu hafta tamamlanma oranı (ebeveyn kaydı; puan değil). | öneri `goal_id` (sunucu aynı paylaşımı denetler) |
| 4 | [K] | **Paket olarak gönder (B):** rutinin seçili görevleri aynı `routine_group` (yeni kimlik), `routine_title`, `routine_icon`, `routine_position` (sıra), `routine_key` (katalog kimliği ya da `own:<clinic_routines.id>`) ile **ayrı öneri satırları** olarak eklenir. Gönderilenlerde paket tek satır: "x / y eklendi". | `clinic_task_suggestions` insert × n |
| 5 | [P] | Uzmanım › <uzman> › Görev önerileri: aynı `routine_group` **tek kart** ("Güne hazır sabah · 5 görev · Hafta içi"): **Hepsini ekle** ya da düzenle (görev çıkar; isterse saat/gün değiştir) → ekle. Çıkarılanlar `declined`. Tek tek kabul de mümkün (bugünkü akış). | her öneri için 3a/3b (aşağıda) |
| 6 | [P] | Kabul edilen her görev **ayrı görev** olur ve rutinine bağlanır: `tasks.routine_id` = `routine_group`, `routine_title`, `routine_icon`, `routine_position`. **İnceleme (onay) ve oyun görev görev çalışır:** her görevin kendi "Yaptım", onayı, coin'i ve sorumluluğu vardır; rutin bir gruplama etiketidir, ödül birimi değildir. ParentApp kendi hazır rutinlerini eklerken de aynı alanları yazar (yeni `routine_id`). | `tasks` (+ `task_assignments`) insert; öneriye `task_id` |
| 7 | [K] | **Uzmanın kendi rutinleri (C):** Öneriler › Günlük rutin › "Rutinlerim": ad, simge, tekrar, yaş grupları, 1–12 görev (katalogdan ya da kendi yazdığı; saat, gün, zorluk, ödül); "Ekibe açık" seçilirse kliniğin diğer uzmanları görür (düzenleyemez). Klinik sahibi hepsini görür ve düzenler. Aileye 4–6 gibi gider. | `clinic_routines` |
| 8 | [O] | **Oyunda rutin kartı (GameApp, kullanıcı onayı 28 Ekim 2026):** aynı `routine_id`'li görevler Ev Görevleri'nde tek bir "rutin kartı" altında `routine_position` sırasıyla görünür: başlık (`routine_title` + `routine_icon`), ilerleme "2 / 4", yapılanlar soluk ve üstü çizili, sıradaki adım vurgulu ve "Yaptım" yalnız onda, sonrakiler soluk. K grubunda (≤ 5) liste yok: yalnız sıradaki adım büyük + nokta göstergesi. Her adım yine **ayrı görevdir** (ayrı Yaptım, onay, coin); ebeveyn bir adımı reddederse yalnız o adım etkilenir. Rutin bitince **ek coin yok**, yalnız kısa kutlama; **başarısızlık durumu yok** (kırmızı/çarpı/"kaçırdın" yok); saat görünür, geri sayım yok. Tek adımlı rutin sıradan kart gibi görünür. Veri: `child_tasks` yanıtında `routine_id`, `routine_title`, `routine_icon`, `routine_position` (`20261028210000_child_tasks_routine`, uygulandı 28 Ekim 2026). | `child_tasks` |

**Günlük rutin önerisi — ilk sürüm (kullanıcı isteği 27 Ekim 2026; veritabanı değişmedi; tarihçe):** Uzman Öneriler sekmesinde hazır bir rutini (ör. "Güne hazır sabah", 6 görev) tek seferde önerir. Katalog `veri/hazir_rutinler.json` (ParentApp'in hazır rutinleriyle aynı; görevler `gorev_sablonlari.json` anahtarlarıyla). Uzman görevleri seçip çıkarabilir (çocukta aynı adlı görev ya da bekleyen öneri varsa baştan seçili gelmez); her görev **ayrı bir öneri** satırı olur (`clinic_task_suggestions`; hatırlatma saati rutinden, tekrar: hafta içi = haftalık Pzt–Cum, her gün = günlük, haftalık = görevin günleri), `note` = "<Rutin adı> rutini" (+ uzmanın notu). Ebeveyn ParentApp'te her öneriyi ayrı kabul/ret eder (bugünkü akış). Alternatifler (tek öneri olarak paket, uzmanın kendi rutini, takip planına bağlama, yaşa göre seçim) karar bekliyor (DURUM HATIRLATMA).

### 5.5 Davranış kaydı (ABC kaydı; eski adları "Zor an", "Gözlem notu"; ad kararı kullanıcı 28 Ekim 2026: iki uygulamada da "Davranış kaydı")
| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [P] | Ebeveyn zor bir anı kaydeder: Öncesi, Davranış (zorunlu), Sonucu, şiddet 1–5. | `abc_events` insert |
| 1a | [P] | Uzmanı hedef paylaştıysa (isteğe bağlı, 3 Kasım 2026 kullanıcı kararı): **"Hangi hedefle ilgili?"** uzmanın o çocuk için aileye gönderdiği etkin hedefler + "Diğer / emin değilim" (varsayılan). Seçilen hedefin açıklaması ipucu olarak görünür. Birden çok çocuk seçildiyse her çocuğun hedefi ayrı. Listede kaydın hedefi küçük etiketle görünür. Sunucu güncellemesi yoksa ya da hedef bu arada paylaşımdan çıktıysa kayıt hedefsiz kaydedilir (kayıt kaybolmaz). | `abc_events.goal_id` (`migrations/20261103120000_abc_goal.sql`, uygulandı 3 Kasım 2026; `abc_events_goal_guard`) |
| 2 | [K] | Rızalı bağlantısı olan uzman okur; hedefe bağlı kayıtları hedefe göre süzer (ClinicApp, Klinik penceresi). | `abc_events` (RLS `clinic_sees_child`) |

> **10 Kasım 2026 (kullanıcı kararı: "Davranışlar ve Olaylar güncel özelliğimiz"):** ClinicApp'te "Davranış Kayıtları" bölümü menüden kalktı (akış 24, hedef davranışlar ve bildirilen olaylar onun yerinde). Uzman eski kayıtları artık tek tek okuyamaz; sayıları raporda, ilerleme notunda, seans hazırlığında ve ana ekrandaki "Ebeveynden yeni" nedeninde durur, `abc_event` bildirimi Davranışlar ve Olaylar'ı açar. Veritabanı (`abc_events`, RLS, bildirim) değişmedi. **Açık karar:** ParentApp'teki "Davranış kaydı ekle" (1. adım) kalksın mı; kalana kadar ebeveynin bu yoldan girdiği kayıt uzmana yalnız sayı olarak ulaşır.

### 5.6 Uzmanın kendi çalışma alanı (aile görmez)
| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [K] | Not yazar. | `clinic_notes` |
| 2 | [K] | Hedef (GAS) tanımlar, haftalık −2 … +2 puan verir. | `clinic_goals`, `goal_ratings` |

### 5.7 Abonelik
| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [S] (service role) | Mağaza/web ödemesi aile aboneliğini yazar. | `family_subscriptions` (`free`/`premium`) |
| 2 | [S] | Aile, kendi aboneliği **ya da** etkin (deneme süresinde ya da ücretli) bir kliniğe bağlı çocuğu varsa premium sayılır. | `family_premium()`, `clinic_active()` |

### 5.8 ClinicApp üyeliği (`migrations/20261022200000_clinic_billing.sql`, uygulandı 23 Ekim)
| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [S] | Yeni klinik 14 gün ücretsiz dener (kart yok, 10 koltuk; 10 Kasım 2026'ya kadar 7 gün, `migrations/20261110130000_clinic_trial_14.sql`, uygulandı 10 Kasım 2026). | `clinics.plan='trial'`, `trial_ends_at` |
| 2 | [K] | Ana ekranda kalan gün; "Üyelik" ekranında iki paket (Bireysel / Klinik), aylık–yıllık, içerik listesi. Yalnız klinik sahibi satın alır. | `billing_plans`, `clinician_me()` |
| 3 | [K] iPhone/iPad | **Karar (kullanıcı, 22 Ekim 2026): klinik sahibi BİREY olarak öder** (şirket hesabı/fatura yok). App Store aboneliği **RevenueCat** ile (ParentApp ile aynı yol): ClinicApp RevenueCat'e uzmanın Supabase kimliğiyle giriş yapar → RevenueCat → `billing-webhook` → durum RevenueCat'ten yeniden okunur → `billing_apply('revenuecat', '<uzman>:<ürün>', …)`. Yalnız klinik sahibinin aboneliği yazılır; ek süre (grace) etkin sayılır; başka hesaba geçen (TRANSFER) satır biter. **Çalışma alanı (11 Kasım 2026):** ClinicApp satın almadan ve geri yüklemeden hemen önce RevenueCat abone niteliği `clinic_id` = seçili alan; yeni abonelik o kliniğe yazılır (uzman orada etkin sahip değilse yazılmaz), nitelik yoksa uzmanın varsayılan kliniğine; bilinen abonelik (`<uzman>:<ürün>`) hep ilk kliniğinde kalır (aynı ürün süresi bitip başka alanda yeniden alınsa da). ClinicApp (`react-native-purchases` 10.16.x, `clinic-app/src/lib/store.ios.ts`): entitlement `clinic`, offering `clinic`; fiyat mağazadan; yalnız sahip satın alır, ekip üyesine fiyat gösterilmez; satın almadan sonra `clinician_me()` birkaç saniye yeniden okunur. | `billing_apply` |
| 3w | [K] web | Web panelinde satın alma yok: "Üyeliği iPhone/iPad'deki ClinicApp'ten alın". Üyelik uzman hesabına bağlı olduğu için web'de de açılır. (`clinic-billing` iyzico/Apple yolları ileride kendi sisteme geçiş için durur, yayınlanmaz.) | — |
| 4 | [S] | Deneme/üyelik bitince `clinician_access()` false: çocuk verisi, notlar, hedefler, öneriler, davet kapanır; veriler silinmez. Uygulama panel yerine üyelik ekranını gösterir. | RLS |
| 5 | [S] | Bireysel pakette yalnız sahip erişir; ekip üyesinin ekranında "Ekip erişimi kapalı". | `clinician_access()` |
| 6 | [P] | Etkin kliniğe bağlı aile premium sayılmaya devam eder (deneme dahil). | `family_premium()` |

ClinicApp olay adları (`track_events`, bölüm 9'a ek): `screen.membership{status}`, `membership.choose{plan}`, `membership.checkout{plan}`, `membership.purchased{plan,source}`, `membership.restore`, `membership.manage`, `membership.team_row{open}` (1 Aralık 2026: üyelik ekranında "Ekibin mi var?" satırı, Moyo Mercek 9.4). Raporlar (1 Aralık 2026, `rapor.md` §9): `report.trend_open{weeks}`, `report.trend_weeks{weeks}`, `report.print{report,view}` (`trend` / `prep`, `u` / `a`), `report.share{v,sections,bytes}`, `report.ai_note{on,edited}`, `prep.open{cards}`, `summary.trend_open` (Özet'teki kısa özetten rapora). Rapor Aşama 2 (2 Aralık 2026): `behavior.phase{kind,task}`, `behavior.phase_update{kind,task}`, `behavior.phase_delete` (müdahale işareti; `kind` = `intervention` / `change`, `task` = adıma bağlı mı), `behavior.create` / `behavior.update` ek alanları `direction`, `antecedents`, `consequences` (liste uzunlukları); `report.share`'de `v` = 1 (grafiksiz) ya da 2 (grafikli, bayrak `report_content_v2`).

---

### 5.8a Moyo Mercek ücretsiz plan ve ücretli paketler (Pro, Klinik); Moyo Ebeveyn ücretsiz (`migrations/20261201120000_free_plans.sql`, 1 Aralık 2026; **uygulandı 7 Aralık 2026**; kullanıcı kararları 30 Kasım 2026: Moyo Mercek 17, 20, Moyo Ebeveyn 7; `ekonomi.md` 9, `veritabani.md` 46, `durumlar.md` P24; test `test_free_plans.sql`; 5.8'deki deneme adımının yerine geçer)

**Moyo Mercek:**
1. Yeni hesap ücretsiz planla açılır (`clinics.plan = 'free'`); deneme yok, ödeme duvarı yok (`clinician_me().access` açık). Panel durum alanları: `status` `free`, `tier` `free` / `premium`, `family_limit` (3, kullanıcı kararı 7 Aralık 2026; önceki 5; ücretli pakette boş), `family_count`, `locked_count`. Hesap seçicide `clinician_workspaces()[].tier`.
2. **Aile sayımı:** klinikte paylaşımı süren (`clinic_links.status = 'active'`) farklı aile sayısı; bir ailenin iki çocuğu bir aile. Ekip hesabında bütün kliniğin toplamı.
3. **4. aile:** ücretsiz planda 3 aile varken "Aileyi davet et" sunucuda `family_limit` (hint `premium_required`) ile reddedilir → Mercek üyelik ekranını açar ("4. aile için Pro'ya geç"). Ekranda `clinic_plan_status().can_invite` false iken düğme doğrudan üyelik ekranına gider. Ekip daveti etkilenmez.
4. **Kilitli aile:** bekleyen bir davet ya da ailenin "Uzman bağla" koduyla 3'ü aşan aile bağlanabilir (aileye hata gösterilmez). İlk bağlanma sırasıyla ilk 3 aile açık, ötekiler kilitli: uzman tablolardan ve işlevlerden o ailenin verisini göremez (`clinic_link_visible` false), aileden gelen olaylar uzmana bildirim olarak gitmez. Kilitli aileler `clinic_plan_status().locked` (`link_id`, `child_id`, `child`, `since`) ile panoda en altta "Kilitli · Pro'yla açılır" satırı olarak görünür; dokununca üyelik ekranı. Bir aile ayrılırsa sıradaki kendiliğinden açılır.
5. **Ücretli paket: Pro ya da Klinik** (görünen ad kararı 1 Aralık 2026, Moyo Mercek 9; Pro = eski "Bireysel"; App Store / RevenueCat, ürün kimlikleri değişmedi; sunucuda `tier = 'premium'`): bütün aileler açık, sınır yok. Paket bitince ücretsiz plana düşer (4. madde); veri silinmez. Bireysel paketin koltuğu 1 olduğundan ekip üyesi erişimi eskisi gibi pakete bağlı.
6. **Deneme yok (kullanıcı kararı 7 Aralık 2026: "deneme sayacını ve çalışma sistemini kaldır"):** SQL uygulanınca süren ve bitmiş denemeler ücretsiz plana geçer (bir kez; `app_config.clinic_free.trials_converted`); "deneme bitiyor" hatırlatmaları kapandı (`nudge_rules`); Mercek'te deneme sayacı, "Deneme süren bitti" ekranı ve cihaz içi deneme hatırlatması yok (`nudgeCore.ts`). `status` `trial` yalnız yönetim panelinden verilen **süreli sınırsız erişim**de döner (`admin_clinic_extend_trial`, destek aracı): Mercek bunu sayaçsız tek satırla gösterir ("Sınırsız erişim açık · <tarih> tarihine kadar"), süre bitince ücretsiz plan.
7. Metin: üyelik ekranı "Ücretsiz plan · 3 aileye kadar" / "Pro · sınırsız aile"; kilitli satır "Pro'yla açılır"; 4. davet "Ücretsiz planda 3 aileye kadar çalışabilirsin. 4. aile için Pro'ya geç." Sayı uygulamada tek yerden (`clinic-app` `src/lib/billing.ts` `FREE_FAMILIES`; sunucu `family_limit` döndürünce o geçerli). Fiyat ve paket metinleri `ekonomi.md` 9.

**Moyo Ebeveyn:**
1. Ücretsiz; deneme sayacı ve deneme bandı uygulamadan kalktı (kullanıcı kararı 7 Aralık 2026; bayraktan bağımsız). Bayrak `parent_paywall` (yoksa kapalı, `admin.md`) kapalıyken Üyelik ekranı, kilitler, "Aile davet et" ve davet kodu ödül metinleri görünmez (döküm `parent-app/docs/UYELIK_ENVANTERI.md`). Kod silinmez.
2. Sunucu: `family_access()` aynı biçimde döner, `full` her zaman true (`billing.enforce = false`); yeni davet kartı ve kod kullanımı `referral_off` ile reddedilir. Moyo bayrak kapalıyken `family_access`'i kısıt için kullanmaz.
3. App Store'da iki Moyo ürünü satıştan kaldırılır (kullanıcı, App Store Connect › Abonelikler › ürün › "Satışa sun" kapalı); mevcut abone yoksa başka iş yok.

## 6. Hesap silme

| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [P] | Ebeveyn Storage dosyalarını siler, sonra hesabı siler. | Storage `mail`; `delete_account()` |
| 2 | [S] | Ailede başka ebeveyn yoksa aile ve bağlı her şey (çocuklar, görevler, tamamlamalar, mesajlar, coin defteri, oyun yedekleri) silinir. | `families` → cascade |
| 3 | [O] | Çocuk satırı silindiği için oyun sonraki denetimde bağlantıyı kapalı görür ve **bu cihazdaki çocuk verisini siler** (oyun kaydı, oturum belirteci; 2 Kasım 2026, `hukuk/42` satır 30). Yalnız cihaz bağlantısı kaldırıldıysa sunucudaki yedek kalır, yeniden bağlanınca geri gelir. | `Revoked` |
| 4 | [K] (uygulandı, bölüm 9 veritabani.md) | Uzman "Hesabı sil": tek kişilik klinik (paylaşımlar, notlar, hedefler, davetler, üyelik kayıtları) silinir; ekipte başkası varsa klinik kalır, sahiplik en eski üyeye geçer. App Store aboneliği Apple'dan ayrıca kapatılır. uygulandı 22 Kasım 2026, `migrations/20261120200000` (karar 3A): ailenin ebeveyn eğitimi yanıtları, uygulama kayıtları ve davranış olayları silinmez, ailede salt okunur kalır (23, 24). | `delete_account()` |

---

## 7. Bildirimler (19 Ekim 2026'da uygulandı)

**Otomatik okundu** (uygulandı 18 Aralık 2026, `migrations/20261218100000_notifications_auto_read.sql`) Bir ebeveyn karar verdiğinde (onay, ret, ödül kararı, öneri, seans yanıtı) veya raporu açtığında ilgili bildirim tüm ebeveynlerde okundu olur; çocuğun mesajında yalnız okuyan ebeveynin bildirimi kapanır. Toplu öneri son karara kadar açık kalır. Uzmanın ekip daveti ve seans değişikliği isteği de yanıtlanınca kapanır.

> SQL: `supabase/migrations/20261019130000_notifications.sql`. Bildirim satırlarını **yalnız sunucu tetikleyicileri** yazar; uygulamalar okur, okundu işaretler (`mark_notifications_read`), siler.
> İşlemi yapan kişiye bildirim gitmez. Uzmana yalnız rızalı (`active`) paylaşım bildirilir; posta ve coin uzmana bildirilmez.

| Olay | Kimden → kime | `kind` | Uygulama (`app`) |
|---|---|---|---|
| Çocuk "Yaptım" (inceleme bekliyor ya da incelemesiz onay) | Oyun → ailenin bütün ebeveynleri | `task_done` | parent |
| Çocuk "Yapamam" | Oyun → ebeveynler | `task_declined` | parent |
| Çocuk "Yaptım" ya da "Yapamam" işaretini oyunda geri aldı (uygulandı 17 Aralık 2026, `migrations/20261217100000`; 7.2) | Oyun → ebeveynler | `task_undone` | parent |
| Çocuk ödül isteğini geri çekti (uygulandı 17 Aralık 2026, `migrations/20261217100000`; 7.2) | Oyun → ebeveynler | `reward_canceled` | parent |
| Çocuğun bugün planlı bütün adımları işaretlendi (son "Yaptım"la, onay beklemeden; çocuk başına günde en çok bir; uygulandı 22 Kasım 2026, `migrations/20261120210000`, 25 "5a") | Oyun → ebeveynler | `day_complete` ("<ad> bugünün adımlarını tamamladı" · "Onayını bekleyen n adım var.") | parent |
| Ebeveyn onayladı / reddetti / tekrar dene dedi | ParentApp → çocuk cihazı | `task_approved` / `task_rejected` ("… onaylanmadı") / `task_retry` ("…: bir daha dener misin?", 27 Ekim 2026) | child |
| Yeni görev atandı (yalnız yeni atama; düzenleme bildirim üretmez) | ParentApp → çocuk | `task_assigned` | child |
| Posta | çocuk → ebeveynler / ebeveyn → çocuk | `message` | parent / child |
| Çocuğun cihazı koda bağlandı | Oyun → ebeveynler | `device_linked` | parent |
| İkinci ebeveyn aileye katıldı | ParentApp → diğer ebeveynler | `parent_joined` | parent |
| Ebeveyn aileden ayrıldı (28 Aralık 2026, uygulandı 29 Aralık 2026; `aileden-ayrilma.md`) | ParentApp → kalan ebeveynler | `parent_left` | parent |
| Aile çocuk(lar)ı uzmanla paylaştı (aynı anda paylaşılanlar **tek** bildirimde, adlarıyla) | ParentApp → sorumlu uzman (yoksa kliniğin uzmanları) | `clinic_shared` | clinic |
| Paylaşım durduruldu | aile durdurduysa → uzman; uzman durdurduysa → ebeveynler | `clinic_revoked` | clinic / parent |
| Uzman görev önerdi | ClinicApp → ebeveynler | `clinic_suggestion` | parent |
| Ebeveyn öneriye karar verdi | ParentApp → öneriyi yapan uzman | `suggestion_decided` | clinic |
| Davranış kaydı | ParentApp → rızalı bağlantının uzmanı | `abc_event` | clinic |
| Uzman hedef davranış ekledi (ÖNERİ 7 Aralık 2026, `proposed/20261207200000`; 24 adım 1a: ilk kez aileye görünür olunca, art arda eklenenler tek bildirimde, davranışın adı yazılmaz) | Moyo Mercek → ebeveynler | `target_behavior_added` | parent |
| Ekibe yeni uzman katıldı | ClinicApp → klinik sahipleri | `team_joined` | clinic |
| Çocuk ödül istedi (ilkinde `data.first = true`, başlık "İlk ödül talebi: …"; P11 3c) | Oyun → ebeveynler | `reward_request` | parent |

Teslim yolları:
- **Uygulama içi (üçü de):** `notifications` tablosu + Realtime (`user_id=eq.<kendi id>`); açılışta son 100 satır.
- **Telefona push (iOS, ParentApp ve GameApp):** cihaz Apple (APNs) cihaz anahtarını `register_push_token(token, 'parent'|'child', 'ios')` ile kaydeder. Her yeni bildirimde tetikleyici pg_net ile Edge Function `push-apns`'e yalnız bildirim kimliğini yollar; fonksiyon .p8 anahtarıyla Apple'a gönderir (konu: parent → `com.parentapp.ios`, child → `com.gameapp.ios`, clinic → `com.clinicapp.uzman`), geçersiz anahtarı siler, bildirimi `apns_sent_at` ile işaretler. Çıkışta `unregister_push_token`. Kod: `supabase/functions/push-apns/index.ts`; secret'lar `APNS_KEY_P8`, `APNS_KEY_ID`, `APNS_TEAM_ID` (Supabase'de). Expo anahtarı (`ExponentPushToken[...]`) gelirse Expo Push API'ye gider (yedek yol). **Ebeveyn tercihi (uygulandı 22 Kasım 2026, `migrations/20261120210000`, 25 "5a"):** satırın `push` alanı false ise (ebeveyn `task_done` / `task_declined` için adım bildirimini, `day_complete` için gün bildirimini kapattı; adım bildirimi varsayılanda kapalı) telefona hiçbir yoldan gitmez, uygulama içi listede ve rozette yine görünür.
- **Çıkış yapılmış cihaz (uygulandı 26 Aralık 2026, `migrations/20261227090000_notification_recipients.sql`, üç uygulama):** cihaz anahtarı, kaydeden oturumla (`push_tokens.session_id`) yazılır. Oturum kapanınca (çıkış, şifre değişikliği, yönetimin oturum kapatması) o cihazın anahtarı bir sonraki gönderimden hemen önce silinir; hesabı kapalı telefona bildirim gitmez. Uygulamalarda değişiklik gerekmez.
- **Çocuğa push (K7 B, kullanıcı kararı 2 Kasım 2026; `migrations/20261102200000_child_push.sql`, uygulandı 22 Kasım 2026):** varsayılan **kapalı**. (1) [P] ebeveyn ParentApp'te çocuk başına "Çocuğa bildirim" anahtarını açar, sessiz saatleri seçer (`parent_set_child_push`; varsayılan gece 20:30–07:00 (uygulandı 26 Aralık 2026, `migrations/20261227130000_child_quiet_until_seven.sql`, Oguz kararı 26 Aralık 2026; önceki 08:00, ebeveynin değiştirdiği saat korunur) + hafta içi okul saati 08:00–15:30). (2) [O] **izni çocuk verir (kullanıcı kararı 26 Aralık 2026; ebeveyn kapısı ve "Ebeveynine göster" kalktı):** ilk girişte, arkadaş seçiminden sonra ve ada açılmadan önce tek kısa soru ("Sana adadan haber gönderelim mi?"), aynı boyda iki düğme (yeşil "Evet, gönder" → cihazın kendi izni · "Şimdi değil"); ebeveyn ayarı kapalıysa "Evet"ten sonra "Tamam! Ailen de onaylayınca haber göndereceğiz." yazar; en çok 2 kez sorulur (Oguz onayı 26 Aralık 2026): "Şimdi değil" denirse ikinci ve son soru, çocuk ilk kez "Yaptım" dedikten hemen sonra, beklemeden. Çocuk sonradan isterse aynı soruyu adadaki profil menüsü › "Haberler"den açar (izin verilmemişken görünür, ebeveyn kapısı yok, iki sorunun sayısına girmez). "Evet, gönder" diyene yeniden sorulmaz; ancak ebeveyn ayarı kapalıyken açarsa, telefon izni reddedilmemiş çocuğa bir kez daha sorulur. İzin tek başına bildirim başlatmaz: cihaz anahtarı `register_push_token(token, 'child', 'ios')` yalnız `child_push_settings_me().enabled` iken kaydedilir. (3) [S] `push-apns` çocuk bildiriminde `child_push_claim` sorar: günde en çok 1, sessiz saatte hiç; metin genel ("Adada yeni bir haber var!"), içerik yok. Gönderilmeyen haber oyunda görünür. **Tür süzgeci (kullanıcı kararı 30 Kasım 2026; 26 Aralık 2026'da eksik olduğu görüldü, aynı gün uygulandı: `migrations/20261227090000_notification_recipients.sql`):** çocuğun telefonuna yalnız yeni macera (`task_assigned`), onay (`task_approved`), ödül (`reward_given`, istediği ödülün onayı: `reward_decided` + `approved: true`) ve hatırlatma (`task_reminder`) gider; ret, "tekrar dene", taş düşme, mesaj, hediye ve sonradan eklenecek türler satırı `push = false` yazılır (oyunda görünür, günün haber hakkını harcamaz). **Geç ulaşma:** telefon kapalı ya da internetsizse Apple çocuk bildirimini en çok 1 saat bekletir (`apns-expiration`); akşam hatırlatması gece ulaşmaz. (4) [P] kapatınca çocuğun cihaz anahtarları silinir. Pet suçluluğu, geri sayım, "kaçırdın" yok (Radesky 2022; ICO).
- **Çocuğa hatırlatma (kullanıcı kararı 19 Aralık 2026, kurallar 1–6 onaylı; öneri `migrations/20261219130000_child_reminders.sql`; benchmark Joon "Child Reminder", Routine Kids, RoosterMoney):** adımda "hatırlatma saati" seçildiyse o saatte çocuğa sakin bir hatırlatma gider. Koşul: ebeveyn "Çocuğa bildirim"i açtı ve çocuğun cihaz anahtarı var. (1) [S] adım o gün işaretlendiyse ('retry' dışında her durum) gitmez; (2) **her rutine günde bir hatırlatma (Oguz kararı 26 Aralık 2026; uygulandı: `migrations/20261227120000_routine_daily_reminder.sql`, test `test_routine_daily_reminder.sql`):** rutinin yapılmamış ve saati gelmiş ilk adımında gider, sayı günün aynı bölümündeki yapılmamış adımlarıdır, o gün o rutine bir daha gitmez; (3) rutine bağlı olmayan adımlarda 30 dakika içindekiler tek bildirim, günde en çok `reminder_cap` (1–3, varsayılan 2; rutin hatırlatmaları bu sınıra sayılmaz), haber bildirimi (günde 1) ayrı; (4) sessiz saatte gitmez, o saat için yeniden denenmez; saat geçtikten 60 dakika sonra artık gönderilmez; adımın saati aynı gün ileri bir saate değiştirilirse adım yeni saatinde yeniden değerlendirilir (uygulandı 27 Aralık 2026: `migrations/20261228100000_reminder_retime.sql`, test `test_reminder_retime.sql`), giden hatırlatmalar günlük sınıra ve "rutine günde bir" kuralına yine sayılır; (5) son 3 hatırlatmaya rağmen yapılmayan adım gün aşırıya düşer, ebeveyne uygulama içi not ("Hatırlatma etkisiz görünüyor", 14 günde bir); çocuk yapınca her güne döner; (6) [P] ebeveyn duraklatabilir (tatil). Metin yalnız gün bölümü (`durumlar.md` gün bölümü aralıkları) ve adım sayısı, üç değişken cümle ("Sabah adımların seni bekliyor.", "Okti hatırlatıyor: akşam için 2 adımın var.", "Hazır olunca sabah adımlarına bir göz at."); rutin adı, görev başlığı, kişi adı yok. [P] Moyo: çocuk kartında sınır + duraklat, adımda saat sessiz saate düşerse o anda uyarı, `child_reminder_quiet` notunu gösterir; bilgi metni (26 Aralık 2026) adımda "Bu saatte çocuğuna hatırlatma gider. Yaptığı adım hatırlatılmaz. Saatinden önce yaparsa küçük bir ek ödül alır. Çocuğa bildirim açık olmalı.", hazır rutinde ilk cümle "Her rutin için günde tek hatırlatma gider." Rutinin bütün saatleri −30 / +30 dk birlikte kaydırılabilir (hazır rutin ve ekli rutin): `family_tasks_save` yalnız `reminder` + `day_part` gönderir; saat günün dışına taşmaz, işaretler ve onaylar değişmez, o gün hatırlatılmış rutine ikinci hatırlatma gitmez (`test_routine_shift.sql`). [O] Oyun: bildirim iznini ilk girişte çocuğa sorar (26 Aralık 2026'dan beri ebeveyn kapısı yok); cihaz anahtarını yalnız ebeveyn açtıysa kaydeder; hatırlatmaya dokununca Maceralar açılır.
- **GameApp (Unity):** uygulama içi liste + Realtime/yoklama; push için iOS cihaz anahtarını `app='child'` ile kaydetmesi yeterli.
- **ClinicApp (iPad/iPhone + web):** uygulama içi liste + Realtime; danışan listesinde çocuk başına okunmamış rozeti; dokununca ilgili danışan sekmesi (`abc_event` → Zor anlar, `suggestion_decided` → Öneriler, `clinic_shared` → danışan, `team_joined` → Ekip). iOS push: `register_push_token(token, 'clinic', 'ios')`, konu `com.clinicapp.uzman` (`push-apns` güncellemesi 21 Ekim 2026 — Edge Function yeniden yayınlanmalı). Web push sonra.
- `data` alanı: ilgili kimlikler (`task_id`, `child_id`, `date`, `message_id`, `suggestion_id`, `links` …) + push'ta `kind`, `notification_id`. Uygulama dokununca ekranı buna göre açar.

### 7.1 Toplu öneri bildirimi ve "bir daha denedi" (`migrations/20261201110000_grouped_notifications.sql`, 1 Aralık 2026; uygulandı 1 Aralık 2026; kullanıcının 30 Kasım listesi: Moyo Mercek 4, Moyo Ebeveyn 3; `veritabani.md` 45, `durumlar.md` 8; test `test_grouped_notifications.sql`)

1. **Uzman → ebeveyn (rutin ya da çoklu adım önerisi):** tek eklemede (Mercek bütün adımları bir istekte ekler, `clinic.ts` `addSuggestions`) çocuk başına **tek** `clinic_suggestion`:
   - rutin paketi: "Uzmanın <ad> için rutin önerdi" · "<rutin adı> · n adım" (`data.routine_group`);
   - karışık adımlar: "Uzmanın <ad> için n adım önerdi" · ilk iki adım + "ve k öneri daha";
   - tek öneri eskisi gibi. `data.suggestion_ids` hepsini, `data.suggestion_id` ilkini taşır (eski Moyo sürümleri ilkini açar).
   - Taslak (`draft`) bildirim üretmez; "Aileye gönder" (`care_plan_publish`) zaten tek bildirim gönderir (değişmedi).
   - **Moyo:** bildirime dokununca `routine_group` varsa paket kartı, yoksa öneri listesi açılır.
2. **Ebeveyn → uzman (kararlar):** her karar önce kısa bir sıraya (`suggestion_decision_queue`) girer; aynı danışan ve aynı öneren uzman için **tek** `suggestion_decided`:
   - rutin: "Rutin kararı: <rutin adı>" · "<ad> · a eklendi, b eklenmedi"; karışık: "Ebeveyn n öneriye karar verdi" · aynı gövde; tek karar eskisi gibi ("Öneri kabul edildi: …").
   - **Moyo** bir öneriye ya da paketin bütün adımlarına karar verdikten sonra **bir kez** `family_suggestions_decided()` çağırır → bildirim hemen gider. Çağırmayan (eski) sürümde sıra en geç ~2 dakikada boşalır (`pg_cron` `suggestion-decisions-flush` her dakika; `pg_cron` yoksa sonraki karar anında).
   - Paylaşım bittiyse bildirim yok (eskisi gibi). Alıcı kuralı değişmedi (öneriyi yazan uzman danışanı görüyorsa o, değilse danışanın alıcıları).
   - **Mercek:** bildirime dokununca danışanın Ev Rutinleri › Gönderilenler açılır (eskisi gibi); `routine_group` varsa o paket.
3. **"Bir daha denedi" (Moyo Ebeveyn 3, kullanıcı kararı 30 Kasım):** ebeveynin "Tekrar dene" dediği adımı (`completions.status = 'retry'`) çocuk yeniden "Yaptım" deyince (`pending`) ayrı bildirim `retry_done`: "<ad> bir daha denedi: <adım>" · "Onayını bekliyor."
   - Aynı adım ve gün için en çok bir; bu durumda ayrıca "adımı tamamladı" (`task_done`) gitmez.
   - O işaret günün son adımıysa yalnız bu gider (`day_complete` gitmez; gün yine "tamamlandı" sayılır, ikinci gün bildirimi de çıkmaz).
   - **26 Aralık 2026'dan beri (`migrations/20261226120000_notification_modes.sql`, uygulandı):** o işaret günü ya da rutini de bitirdiyse aynı bildirimde yazar: "Onayını bekliyor. Rutin de bitti: <rutin>." / "… Bugünün adımları da bitti." `day_complete` / `routine_done` listede kalır. `retry_done` kapalıysa (ya da bu adım için daha önce gittiyse) telefona onlar gider; "günde tek" seçen ebeveyne gün özeti gider. Önceden rutinin bittiği hiç söylenmiyordu.
   - Anlık bildirim ayarı `retry_done` (Moyo › Bildirimler; varsayılan **açık**, `parent_notification_prefs_set('retry_done', …)`); kapalıyken yalnız uygulama içi listede.
   - **Moyo:** dokununca o adımın inceleme ayrıntısı (`data.task_id`, `data.date`) açılır; ayarlar ekranına "Tekrar denenen adım yapılınca" anahtarı.
4. **Metin:** ebeveynin ve çocuğun "+n coin kazandı(n)" bildirimi "+n tane inci kazandı(n)." oldu (`ekonomi.md` §0).

### 7.2 Oyun → Moyo → uzman akış haritası (17 Aralık 2026; kullanıcı görevi "Oyundaki iletilerin moyoya eksiksiz gelmesini sağla")

Oyunun sunucuya yazdığı her ileti (game-app `claude/stoic-cannon-zxjgma`, 1.0.0 (46); varsayılan dal `claude/zen-noether-nlt3wm` eski) Moyo'da hem **bildirim** hem **okunabilir kayıt** olarak görünür; Moyo'nun kayıtları rızalı paylaşımda uzmana akar. Uçtan uca test: `supabase/test/test_akis_oyun_moyo_uzman.sql` (her satır orada denetlenir). Ayrıntılı tablo (durum, kanıt): ortak proje klasöründe `akis-haritasi/oyun-moyo-uzman.md`.

| Oyun işlevi | Kayıt (Moyo okur) | Moyo bildirimi | Uzman |
|---|---|---|---|
| `child_set_status(…, 'pending')` "Yaptım" | `completions` pending (incelemesizde approved) | `task_done` (adım ayarı, varsayılan yalnız uygulama içi); son adımda `day_complete`; "Tekrar dene"den sonra `retry_done` | `completions`, `completion_events` |
| `child_set_status(…, 'declined')` + `child_set_decline_reason` "Yapamam" + neden | `completions.decline_reason` | `task_declined`; **neden metinde** ("Nedeni: zor geldi.", `data.reason`; 7.2 öneri) | nedenle |
| `child_set_status(…, 'assigned')` "Geri al" | kayıt silinir | **`task_undone`** (öneri); eski `task_done` / `task_declined` / `retry_done` okundu sayılır | `completion_events` `undo` |
| `request_reward` / `cancel_reward_request` | `reward_requests` | `reward_request` / **`reward_canceled`** (öneri; yalnız uygulama içi, eski istek bildirimi okundu) | kapalı |
| `child_send_message` | `messages` | `message` | kapalı |
| `claim_weekly_goal` | `weekly_goal_claims`, taş defteri | `weekly_goal` | kapalı |
| `redeem_child_code` | `children.user_id` | `device_linked` | — |
| `claim_child_gift`, `claim_welcome_coins`, `spend_coins`, `child_record_boost`, `game_save_put`, `mark_*_read`, `register_push_token`, `track_*` | kendi tabloları | yok (bilinçli: haber değeri yok ya da ebeveynin kendi işlemi) | kapalı (`task_boosts` "rızayla sonra") |

Yeni kurallar (`migrations/20261217100000_game_messages_complete.sql`, uygulandı 17 Aralık 2026): `task_undone` yalnız çocuğun kendi cihazının silmesinde (zincirleme silmede yok); aynı adım ve gün için okunmamış `task_undone` varsa yeni satır açılmaz, güncellenir; çocuk adımı yeniden işaretleyince okunmamış `task_undone` okundu sayılır; anlık bildirimde `step_done` ayarına uyar. `reward_canceled` hep yalnız uygulama içi. "Yapamam" nedeni yeni satır ve yeni anlık bildirim üretmez, var olan `task_declined`'in metnini ve verisini günceller (Moyo Realtime yalnız eklemeyi dinler: metin uygulama öne gelince güncellenir). **Moyo:** iki yeni tür listede (geri alma → o günün Maceralar'ı, geri çekme → Ödüller), Maceralar'da "Yapamadı · zor geldi". **Okuma sınırı:** Supabase tek yanıtı 1000 satırda keser; büyüyen tablolar sayfa sayfa okunur (`fetchAll`: Moyo tamamlamalar ve posta, Mercek tamamlamalar, iz kaydı, olaylar, "bugün olmadı").

## 8. Uzmanla birden çok çocuk paylaşma (19 Ekim 2026'da uygulandı)

> SQL: `supabase/migrations/20261019120000_clinic_children.sql`.

| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [P] | Kod girilir, uzman önizlenir, **birden çok çocuk** seçilip tek onayla paylaşılır. Kod yine tek kullanımlık. | `redeem_clinic_invite_children(kod, çocuklar[])` (tek INSERT → uzmana tek bildirim) |
| 2 | [P] | Uzmanım'da her uzmanın altında ailenin bütün çocukları: paylaşılanda "Çıkar", paylaşılmayanda "Ekle". Ekle açık rıza ister, kod gerekmez (o uzmanla etkin paylaşım varsa). | `clinic_share_child(klinik, çocuk)` / `revoke_clinic_link(link)` |
| 3 | [P] | Liste klinik başına gruplanır. | `family_clinic_links()` artık `clinic_id` de döndürür |
| 4 | [K] | Uzman çıkarılan çocuğu hemen göremez (RLS `active` bağlantıya bakar). | — |

## 9. Kullanıcı kaydı ve takip (21 Ekim 2026'da uygulandı, `migrations/20261021100000_clinic_team_tracking.sql`)

> Rapor olayları (1 Aralık 2026): `sozlesme/rapor.md` §9.

> Birinci taraf; üçüncü taraf analitik/reklam SDK'si **yok**. Olaylarda kişisel veri ya da serbest metin (ad, not, zor an içeriği) **yazılmaz**; yalnız ekran/eylem adı ve kimlik dışı küçük alanlar (`tab`, `kind`, sayı).

| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | O, P, K | Açılışta ve öne gelişte oturum bildirilir (dakikada en çok bir oturum sayılır; gün değişince aktif gün +1). | `track_session(app, platform, sürüm)` → `user_activity` |
| 2 | O, P, K | Olaylar biriktirilir, toplu gönderilir (≤ 50/çağrı, kullanıcı başına ≤ 2000/gün). Ad biçimi `alan.eylem` (küçük harf, rakam, `_`, `.`). | `track_events(app, olaylar, platform, sürüm)` → `app_events` |
| 3 | — | İstemci bu tabloları **okuyamaz**. İş özetleri yalnız SQL Editor'den: `analytics.accounts`, `signups_daily`, `daily_active`, `events_daily`, `clinics_overview`, `families_overview`. | şema `analytics` (API'ye kapalı) |

ParentApp olayları (22 Ekim 2026): `app.open`, `screen.<tasks|review|progress|family|create_task|task_details|chat|notifications|observation|rewards|paywall>`, `task.create` (`n`), `task.delete`, `task.review` (`approve`, 27 Ekim 2026: + `decision` approved/rejected/retry, `motivation` 1–5), `task.review_undo` (18 Aralık 2026: hızlı onaydan sonra 5 sn içinde "Geri al"; parent-app PR 80), `template.custom`, `child.add`, `invite.create` (`kind`), `family.join`, `message.send` (`kind`), `notification.open` (`kind`), `observation.create`, `reward.create`/`reward.update` (`kind`), `reward.delete`, `reward.give` (`n`), `reward.decide` (`approve`), `stones.deduct` (`n`, `reason`: doğru/yanlış; metin gönderilmez), `onboarding.done` / `onboarding.skip` (`step`; ilk kullanım rehberi, 26 Ekim 2026; 3 Kasım 2026: + `mode` short/full/rewards; rewards = Ödüller ekranının 3 kartlık turu), `onboarding.start` (`mode`), `onboarding.later` ("Şimdi değil"), `first_steps.open` (`item`: child/link/task/approve/reward/clinic), `first_steps.collapse` / `first_steps.expand` (`n` tamamlanan; 3 Kasım 2026'ya kadar `first_steps.hide`), `first_steps.complete`, `observation.goal` (`n`: hedef seçilen çocuk sayısı) / `observation.goal_skip` (hedef sorulduğu hâlde seçilmedi; 3 Kasım 2026), `referral.redeem` (Apple hediye kodunu kullan), `code.redeem` (`kind`: invite/family/accepted), `code.skip`, `invite.accept` (`n`, `new`, `history`), `invite.decline`, `care.log` (`practiced`) (uzman daveti ve takip planı, 26 Ekim 2026). 27 Ekim 2026: `push.ask` (`yes`; bildirim ön sorusu).

ClinicApp olayları (ilk sürüm): `app.open`, `screen.home`, `screen.client` (`tab`), `screen.notifications`, `notification.open` (`kind`), `suggestion.send` (`n`), `suggestion.update`, `report.print`, `invite.family`, `invite.team`, `team.join`, `abc.play`, `onboarding.done` / `onboarding.skip` (`step`; ilk kullanım rehberi, 26 Ekim 2026), `invite.share` (`channel`), `invite.email` (`sent`, `reason`; sistem e-postası, 26 Ekim 2026), `survey.done` (`intent`, `profession`) / `survey.skip` (`step`) (karşılama anketi, 27 Ekim 2026), `plan.goal` (`edit`), `plan.module` (`edit`), `plan.package`, `plan.publish`, `verification.submit` (`profession`, `check`) (26 Ekim 2026); `sample.open`, `sample.tour` (`step`, kapatıldığı adım), `sample.hide` (listeden kaldırıldı), `start.hide` (örnek aile ve "Başlarken"), `export.abc` / `export.routine` (`rows`; CSV, dosya cihazda oluşur), `report.note_copy` (ilerleme notu), `settings.profile`, `settings.clinic`, `client.label` (28 Ekim 2026, Joon referanslı yeniden düzen). Takip planı yeniden tasarımı (2 Kasım 2026): `plan.routine_goal` (`link`), `plan.template_save` (`shared`, `modules`), `plan.template_apply` (`modules`, `routines`), `suggestion.change` (`n`, `remove`); `plan.publish`'e `drafts`, `plan`; `suggestion.routine` / `suggestion.send`'e `draft`, `from`. `screen.client`'te örnek ailede `sample: true`.

GameApp olayları (`track_events('child', …)`, 2 Kasım 2026; çocuk oyunu, anonim çocuk oturumu; **görev başlığı, ebeveyn notu, mesaj, ad gibi serbest metin gönderilmez** — istemci süzgeci `Logic/Analytics/Telemetry`: özellik değeri yalnız sayı, doğru/yanlış ya da `^[a-z0-9_.:-]{1,40}$` kimlik; aynı olay aynı oturumda tek satırda `n` ile sayılır; çağrı ≤ 50, istemci günlük üst sınırı 500; oturum `track_session('child', ios|web, sürüm)` açılışta ve 5 dk'dan uzun aradan sonra öne gelişte): `app.open` (`first_screen_ms`, `signed_in`; ilk ekrana kadar süre), `app.first_touch` (`ms`), `screen.<ad>` (`login`, `petselect`, `map`, `home`, `tasks`, `shop`, `wardrobe`, `minigame`, `garden`, `album`, `settings`, `decorate`, `festival`, `lighthouse`, `mail`, `cards`, `friend` …), `act.<sayaç>` (`n`; oyun içi eylem sayaçlarıyla aynı adlar: `pet_fed`, `pet_washed`, `pet_played` (K2 B: tamamlanan top oyunu), `pet_petted` (okşama), `quest_claimed` (K1 A), `home_entered`, `item_bought`, `minigames_played`, `runner_played`, `runner_finished`, `reward_requested`, `mail_sent`, `stone_placed`, `hut_built`, `gift_opened`, `tasks_approved` …), `guide.step` (`step`: rehber adımı kimliği, ör. `feed`), `level.up` (`level`), `task.done` / `task.cant` (`routine`: rutin adımı mı), `tips.off` / `tips.on` (K6 A: ipuçlarını kapatma/açma), `quest.claim` (`quest`: oyun görevi kimliği, ör. `dq_wash_1`; K1 A: biten görevin ödülü "Al" ile alındı). Sahte arka uçta (deneme kodları) hiçbir şey gönderilmez.

ClinicApp olayları (18 Kasım 2026; yüzen alt menü, iptal öncesi akış ve cihazda hatırlatmalar; bölüm 25–26 aşama 1): `tabbar.switch` (`to`: clients/calendar/library/settings); `membership.cancel_open`, `membership.cancel_reason` (`reason`: few_clients/expensive/team_small/families/pause/feature/switching/problem/other), `membership.cancel_alt` (`reason`, `action`: solo/monthly/yearly/help/support), `membership.cancel_exit` (`step`: reason/alt, `reason`; soru atlandıysa boş), `membership.resume`, `membership.billing_fix`; `nudge.plan` (`n`), `nudge.open` (`type`: invite_none/invite_expiring/training_none/training_draft/trial_ending), `nudge.pause`, `nudge.holdout`. Serbest metin toplanmaz; neden yalnız listedeki anahtardır.

ClinicApp olayları (24–30 Kasım 2026): `help.tour` (`step`, `end`), `help.sees` ("Nasıl kullanılır?" görsel turu; `help.open`, `help.show`, `onboarding.*` artık yok); `start.fold` (`open`: Başlarken kartı açıldı / kapandı); `calendar.swipe` (`dir`: 1 sonraki, -1 önceki gün / hafta). `client.label` artık yok (etiket kalktı, 30 Kasım 2026). 30112026 listesi (1 Aralık 2026): `client.bar` (`to`: telefon / iPad danışan sayfasının alt çubuğunda bölüm), `invite.header` ("Danışanlar" başlığındaki yuvarlak davet düğmesi); `client.sessions_strip` (danışan sayfasındaki "Sıradaki seans" şeridinden seans listesi); `plan.family_limit` `from` artık `card` / `header` / `invite`.

ClinicApp olayları (2 Aralık 2026; `rapor.md` §9, §12): `client.info` (dar düzende çocuğun adından Danışan Bilgileri), `prep.agenda_add` (`n`: Hazırlık'taki kaçıncı soru seans gündemine eklendi; metin kaydedilmez), `routine.card` (`open`: Ev Rutinleri'nde rutin kartı açıldı / kapandı), `routine.support` (dikkat satırından adım açıldı).

ClinicApp olayları (3 Aralık 2026; Davranışlar ve Olaylar yeni düzeni ve sekmelerde parmakla geçiş, önizlemede): `behavior.tab` (`to`: targets / other / archive; `via`: tap / swipe), `behavior.open` (`archived`: hedef davranışın ayrıntısı açıldı), `behavior.fold` (`part`: strategies / phases / incidents; `open`), `behavior.add_open` (`from`: fab), `tabs.swipe` (`screen`: behaviors / progress / session; `to`: parmakla geçilen sekme). Metin ve kimlik kaydedilmez.

ClinicApp olayları (7 Aralık 2026; kullanıcının 03&06-12 listesi, önizlemede): `topic.open` (`kind`: behavior / routine; `wide`, `session`), `topic.pin` (`on`, `kind`, `session`), `sample.data_open` (`where`: report / routines; "Örnek veri" penceresi; 7 Aralık ikinci turda `sample.fold`'un yerine), `routine.insight` (`key`, `open`), `settings.page` (`page`: Hesap alt sayfası), `behavior.suggest` (`key`, `score`, `habit`), `behavior.suggest_apply` (`field`), `behavior.suggest_routine` (`n`: standart öneri penceresinden gönderilen adım), `behavior.suggest_realign` (`action`: remove / keep, `n`), `behavior.phase_link` (`routines`: dönemle önerilen paket sayısı, `linked`: ailede olan adım bağlandı mı). Kalkan: `export.routine` (Ev Rutinleri'nde CSV yok). Ad, yazılan metin ve sayı değeri kaydedilmez.

ClinicApp olayları (7 Aralık 2026; yeni görünüm: çekmece, yan panel, açılış, görünüm ayarı, takvim görünümleri; çalışma dalında): `drawer.open`, `drawer.go` (`to`: clients / calendar / library / settings / client / sample / invites / invite / help / search; yan panelde de aynı olay), `drawer.quick` (`open`; "Hızlı erişim" daraltıldı / açıldı), `panel.toggle` (`open`; web yan paneli), `launch.open` (`to`: client / clients / sample; uygulama açılışında gidilen yer), `invite.drawer` (çekmecedeki "+"; `invite.header` Danışanlar başlığındaki düğme, 1 Aralık), `starter.invite`, `starter.tour` (danışanı olmayan hesapta örnek aile kartı), `settings.appearance` (`mode`: system / light / dark), `settings.accounts` (Hesap'ta hesap seçici), `calendar.view` (`view`: list / day / multi / month / week; `wide`). `tabbar.switch` artık gönderilmez (alt ana menü kalktı). Hiçbirinde ad, e-posta ya da danışan kimliği yok.

ParentApp olayları (14 Aralık 2026; §30–32): `device.link_share` (oyunu indirme bağlantısı paylaşım menüsüyle), `device.download_here` ("Bu cihaza indir"), `device.code_qr` (giriş kodunun QR'ı açıldı), `device.more` (bağlı çocukta "Başka bir cihaza da kur"), `settings.password` (şifre değişti), `settings.feedback` (Aile › Hesap › Geri bildirim gönder; destek sayfası açıldı, 15 Aralık 2026).

ClinicApp olayları (28 Aralık 2026; hesap güvenliği, `uzman-guvenligi.md`; kod, şifre ve kişisel veri yazılmaz): `mfa.setup` (kurulum bitti), `mfa.code` (girişte kod geçti), `mfa.lost` ("Doğrulama uygulamama erişemiyorum" › E-posta yaz), `mfa.add` / `mfa.remove` (doğrulama uygulaması eklendi / kaldırıldı; `mfa.*` olayları ParentApp'te de aynı adla), `lock.on` / `lock.off` (kilitlendi / açıldı), `lock.setting` (`on`: otomatik kilidi açtı / kapattı; 30 Aralık 2026'da `mfa.recover` ve `lock.shared` kalktı).

### 9.1 Uygulama hata kaydı (`migrations/20261225160000_app_errors.sql`, uygulandı 25 Aralık 2026; **kapalı gelir**; test `test_app_errors.sql`)

> Oguz onayladı (25 Aralık 2026): Sentry gibi yeni bir şirket yerine kendi hata kaydımız. Amaç: Moyo ya da Moyo Mercek'te bir ekran bozulunca panelde görmek. Panel tarafı `admin.md` "Uygulama hata kaydı", sabit değerler `durumlar.md` P25.

**Ne gönderilir:** `track_app_errors(p_app, p_platform, p_errors)`; `p_app` `parent` / `clinic`, `p_platform` `ios` / `android` / `web`, `p_errors` en çok 20 satır:
`{"day", "version", "build", "os", "screen", "kind", "cls", "place"}`. Hepsi hatanın **olduğu andaki** değerdir (gönderim sonraki açılışta olabilir).

| Alan | Uygulama nereden alır |
|---|---|
| `day` | Türkiye günü `YYYY-AA-GG`. Saat gönderilmez |
| `version`, `build` | Mağaza sürümü ve derleme numarası. Web'de `build` = yayın günü `YYYYAAGG` (derlerken yazılır). Okunamazsa `build` 0 |
| `os` | Yalnız ana sürüm: iOS `parseInt(Platform.Version)`, Android `Platform.constants.Release`'in ilk sayısı (API düzeyi değil). Web'de gönderilmez |
| `screen` | O an açık ekranın adı, parametresiz; yalnız `app_error_screens()` listesindekiler (Moyo: rota adı, Türkçe harfsiz `Uzmanim`, `Gelisim`; Mercek: `clients`, `client_report` …). Liste dışı `other` yazılır; yeni ekran eklenince liste küçük bir SQL ile uzar |
| `kind` | `screen` = `ScreenGuard` yakaladı; `uncaught` = yakalanmamış hata (`ErrorUtils.setGlobalHandler`, web'de `error` ve `unhandledrejection`; önceki işleyici çağrılmaya devam eder); `server` = beklenmeyen sunucu hatası |
| `cls` | `error.name` listedeyse o; değilse `other`. Sunucu çağrısında `timeout` (57014, 408, 504, iptal), `permission` (42501, 401, 403), `missing` (PGRST202, PGRST205, 42883, 42P01, 404), `invalid` (22…, 23…, 400, 422), `rate_limit` (429), `server` (kalanlar) |
| `place` | Kendi kodumuzdaki ilk işlev ya da bileşen adı (`RoutineCard`, `saveTask`); React ve React Native adları ve `anonymous` atlanır. Sunucu çağrısında işlevin ya da tablonun adı, Edge Function için `edge_<ad>` (tire yerine alt çizgi) |

**Gönderilmez:** hata iletisi (`error.message`), yığının kendisi, adres ve parametre, istek ya da yanıt içeriği, ekran görüntüsü, kullanıcı / aile / çocuk / danışan / klinik / oturum / cihaz kimliği. Sunucu başka alan gelse de okumaz; IP yazmaz.

**Kurallar**
1. Bayrak `app_errors` (`client_config().flags`; yoksa kapalı). Kapalıyken uygulama hiçbir şey biriktirmez ve göndermez; bekleyen kuyruğu siler.
2. Aynı hata (`kind` + `cls` + `place` + `screen`) bir açılışta **bir kez** gönderilir; sayaç bu yüzden "kaç açılışta görüldü" demektir.
3. Önce cihaza yazılır (en çok 20 satır), sonra gönderilir: uygulama kapanırsa kayıt sonraki açılışta gider. Girişten önceki hata girişten sonra gider. 7 günden eski satır atılır. Dönüş ne olursa olsun (0 dahil) gönderilen satır silinir; yalnız bağlantı hatasında kalır.
4. Bağlantı yokluğu ve sunucunun bilerek döndürdüğü iletiler (P0001, "kota doldu" gibi) hata sayılmaz, gönderilmez. Kaydın kendi hatası kaydedilmez ve kullanıcıya gösterilmez.
5. İşlev adları korunmalı: mağaza derlemelerinde korunur (Hermes, `--minify false`). **Web'de** Metro ayarına `keep_fnames` ve `keep_classnames` konur; yoksa adlar her yayında değişir ve her hata yeni sayılır.
6. "Bu ekran açılamadı" ekranı ve metni değişmez.

### 9.2 Yeni sayım (cv 2): alışkanlık ve huni için eksik kayıtlar (25 Aralık 2026; Oguz: "En çok kullanılan ... yetersiz")

> Okuyan taraf: `migrations/20261225190000_usage_habits.sql` (Alışkanlıklar) ve `migrations/20261225200000_funnel_stages.sql` (Huni). Sunucuda yeni tablo ya da RPC gerekmez; olaylar bugünkü `track_events` ile gider. Uygulamalar bunu sonraki sürümlerine koyar; ayrı sürüm çıkarılmaz.
> Neden: Moyo'da bugün Ben, Uzmanım ve onay ekranı hiç kaydedilmiyor (`track.ts` ekran listesinde yeni adları yok); öne gelen uygulamada açık duran ekran da yeniden yazılmıyor. Bu yüzden "Gelişim'e ne sıklıkla bakılıyor" bugün olduğundan az görünür.

**Üç uygulama için ortak kural**

1. `app.open` olayına `cv: 2` eklenir (sayı). Panel yeni satırların oranını yalnız bunu gönderen hesaplara böler; eski sürümde kalan hesap oranı düşürmez. Sözleşme ileride büyürse `cv: 3` olur.
2. Uygulama **arka plandan** öne döndüğünde açık olan ekran yeniden `screen.<ad>` olarak yazılır. Yalnız izin penceresi, bildirim merkezi ya da uygulama değiştirici açılıp kapandıysa (iPhone'da `inactive`, arka plana hiç geçmeden) hiçbir şey yazılmaz; yoksa sahte ziyaret oluşur. Aynı oturumda aynı ekran üst üste yazılmaz (bugünkü gibi).
   **Ziyareti uygulama değil panel tanımlar, üç üründe aynı:** aynı hesabın iki kaydı arasında 30 dakikadan uzun ara varsa yeni ziyaret. Uygulamaların kendi `session_id` yenileme süresi (Moyo 60 saniye, Moyo Oyun 5 dakika) ve `app.open` sayısı ziyaret sayımında kullanılmaz; bu yüzden değiştirilmesi gerekmez.
3. Oturum açıldıktan sonraki gezinmede her ekranın bir adı olur (karşılama, giriş ve kayıt ekranları sayılmaz; hesap yokken kayıt gönderilmez). Listede olmayan ekran sessizce atlanmaz: test, gezinmedeki adlarla listeyi karşılaştırır ve eksikte kırılır.
4. Ad, başlık, not, ileti, çocuk adı, rapor içeriği yazılmaz. Özellik yalnız sayı, doğru/yanlış ya da kısa sabit kimliktir. Dış araç ve reklam kimliği yoktur.
5. Örnek veride gezerken (`sample`) olay ya hiç yazılmaz ya da `sample: true` taşır; panel bunları saymaz.

**Moyo (`parent`)**

| Olay | Ne zaman | Özellik |
|---|---|---|
| `screen.me` | Ben sekmesi | |
| `screen.expert` | Uzmanım sekmesi | |
| `screen.review` | Onay ekranı (gezinmede `Review`; listede hâlâ `İnceleme` yazıyor) | |
| `screen.routine`, `screen.routine_chart` | Hazır rutin ayrıntısı, rutin tablosu | |
| `screen.care_plan`, `screen.report` | Takip planı, uzmanın gönderdiği rapor | |
| `screen.stones`, `screen.gift_shop`, `screen.clinician`, `screen.training`, `screen.lesson`, `screen.incident`, `screen.intake`, `screen.invite`, `screen.notification_settings`, `screen.setup`, `screen.device_setup`, `screen.guest_pass`, `screen.password_change`, `screen.delete_account`, `screen.legal` | Kalan ekranlar (alt ekranlar bir üst adla: `TrainingPlayer`, `TrainingTask`, `TrainingTodo` → `training`; `LegalDocs`, `LegalText`, `LegalUpdate`, `Kvkk` → `legal`) | |
| `progress.week` | Gelişim'de hafta değişti | `dir`: -1 / 1 |

Üyelik ekranı bugün kapalı bayrakta. Açılacağı sürümde şunlar da eklenir: `paywall.plan` (`plan`), `paywall.checkout`, `paywall.checkout_cancel`, `paywall.checkout_fail` (`code`).

**Moyo Mercek (`clinic`)**

| Olay | Ne zaman | Özellik |
|---|---|---|
| `membership.checkout` | Paket seçildi, mağaza ödeme penceresi açılıyor | `plan` |
| `membership.checkout_cancel` | Kullanıcı mağaza penceresini kapattı | `plan` |
| `membership.checkout_fail` | Mağaza hata döndürdü ya da pencere hiç açılamadı; bu yüzden önünde `membership.checkout` olmayabilir. Onay bekleyen ödeme hata yazmaz | `plan`, `code` (mağaza kütüphanesinin kısa hata kimliği ya da `not_connected` / `unavailable`; hata metni yazılmaz) |
| `screen.onboarding` | Yasal onay ve karşılama anketi | |
| `screen.home` | Danışanlar ekranı gerçekten göründü (cv 1 her açılışta yazıyordu; ikisi kıyaslanmaz) | |
| `screen.library`, `screen.settings` | Alt menü ya da çekmeceden bu bölüme geçildi | |

`membership.choose` ve `membership.purchased` aynen kalır. `membership.checkout` yalnız mağaza penceresi gerçekten açılırken yazılır; huninin ödeme adımı yalnız onu sayar. Telefonda Seanslar ve Danışan bilgileri (`screen.client` `tab`: sessions, details) cv 2'den önce yazılmıyordu, eski sürümle kıyaslanmaz. Örnek ailede danışan işleri `sample: true` taşır; davet, üyelik, ayar ve menü olayları taşımaz çünkü örnek aileye bağlı değildir.

**Moyo Oyun (`child`)**

Çocuk uygulaması: yalnız kimliksiz toplam için, dış araç yok, yeni kişisel alan yok.

| Olay | Ne zaman | Özellik |
|---|---|---|
| `app.open` | bugünkü gibi | + `cv`: 2 |
| `game.play` | Bir küçük oyun başladı | `game`: oyunun sabit kimliği. Liste: `runner`, `cards`, `coconut`, `cave`, `swim`, `dive`, `hike`, `ski`, `surf`, `fishing`, `sand`, `lighthouse`, `festival`. Skor, süre ve başarı yazılmaz. Yeni oyun eklenince önce buraya ve `usage_games()` listesine eklenir |

Rehber, bakım, coin ve görev kayıtları bugün yeterli; başka ek istenmiyor.

## 10. Uzman başlatır: aile davet bağlantısı (`migrations/20261026100000_family_invite_links.sql`, uygulandı 26 Ekim 2026)

Karar (kullanıcı isteği 26 Ekim): akışı uzman başlatır. Uzman isterse önce takip planını (hedefler + aile programı) kurar, sonra aileye **bağlantı** gönderir (WhatsApp / e-posta / SMS / kopyala). Aile bağlantıdan ParentApp'i yükler, kayıt olur; uzman kendiliğinden tanımlıdır. Çocuk verisi yine **ebeveynin çocuk seçip onay vermesiyle** paylaşılır (rıza kuralı değişmedi).

**Güncelleme — e-postayla davet (kullanıcı kararı 26 Ekim 2026, `migrations/20261027000000_invite_email.sql` + Edge Function `invite-email`, **uygulandı ve yayında 26 Ekim 2026**; test gönderimi Gmail):** kurumsal görünüm için davetin ana yolu **sistem e-postası**. Uzman ebeveynin e-postasını (ClinicApp'te **zorunlu**), isterse çocuğun adını + yaş grubunu ve kendi notunu yazar (ebeveyn adı alanı kalktı), **"E-posta gönder"** der; e-postayı sistem uzman adına gönderir (gönderen adı "Ad Soyad · ParentApp", yanıtlar uzmanın e-postasına). WhatsApp / SMS / sistem paylaşımı düğmeleri kalktı; **yedek**: kodu ya da davet metnini kopyalayıp uzmanın kendisi iletmesi (e-posta gönderilemezse ek olarak "E-posta uygulamasında aç"). Davet **3 gün** (72 saat; önce 48 saat). E-posta içeriği: marka başlığı, "**<unvan> <ad soyad>** (klinik) sizi ParentApp uygulamasına davet ediyor", büyük kod, son geçerlilik (İstanbul saati), yükleme/kod adımları, alan adı varken "Daveti aç" düğmesi, "hangi çocuğu paylaşacağınıza siz karar verirsiniz", altta kimin adına gönderildiği + yok sayma notu (+ `PRIVACY_URL` varsa aydınlatma bağlantısı). **Konu satırında unvan yok** ("Ece Kaya sizi ParentApp uygulamasına davet ediyor"; sağlık çağrışımı bildirim ekranında görünmesin); çocuk adı ve uzmanın notu e-postaya **girmez**. Gönderim yolu: test için kullanıcının Gmail hesabı (SMTP 465 + Google uygulama şifresi; Supabase Edge Function secret'ları `SMTP_USER`, `SMTP_PASS`), canlıda alan adı + Resend (`RESEND_API_KEY`, `MAIL_FROM`; CANLIYA ALMA 1–2; Resend varsa o kullanılır). Sınırlar: davet başına 3 e-posta, aynı davete 60 sn'de bir, uzman başına günde 30 davete e-posta; gönderilemeyen sayılmaz. Bağlanmış (aile kayıt olmuş), iptal edilmiş, reddedilmiş ya da süresi dolmuş davete e-posta gitmez.

**Güncelleme — davette ebeveyn adı, etiket yok (kullanıcı kararı 30 Kasım 2026, "bug fixings" Moyo Mercek: 3, 8, 16; sunucu değişmedi):** form = **ebeveynin adı soyadı (zorunlu, `p_parent_name` ≤ 60; aileye ve e-postaya gitmez)** + ebeveynin e-postası (zorunlu) + isteğe bağlı çocuğun adı ve yaş grubu. "Kendi notun" alanı kalktı (`p_label` boş gider); uzmanın danışana koyduğu klinik etiketi ClinicApp'te hiçbir yerde gösterilmez ve düzenlenmez (`clinic_links.label` sütunu durur). Davetlerim listesi ana ekrandan Ayarlar'a taşındı; satırda e-posta yerine uzmanın yazdığı ad görünür (adsız eski davette çocuğun adı ya da gönderim günü), e-posta yalnız davetin kendi penceresinde. Davet bildirimleri (`invite_claimed`, `invite_expired`, `invite_declined`) Ayarlar'ı açar.

| # | Kim | Adım | Veritabanı |
|---|---|---|---|
| 1 | [K] | "Aileyi davet et": isteğe bağlı ebeveyn adı, e-posta, **çocuğun adı + yaş grubu** (formda "Çocuğun adı"; kullanıcı kararı 26 Ekim 2026) (K ≤5 · A 6–8 · B 9–12 · C 13+), kendi notu (aile görmez). | `clinic_create_invite('family', label, parent_name, parent_email, child_name, child_age_group)` → `{code (6), token (32), expires_at}`; **3 gün** (72 saat, 27 Ekim göçü; önce 48 saat) |
| 2 | [K] | İsterse davete taslak takip planı ekler (paket seç → hedef/modül düzenle). | `clinic_goals` / `care_modules` (`invite_code`) |
| 3 | [K] | **"E-posta gönder"**: sistem e-postası (yukarıdaki güncelleme). Yedek: kodu / davet metnini kopyala, e-posta uygulamasında aç (eski sürüm: WhatsApp, `mailto:`, sistem paylaşımı). Kanal kaydedilir; sistem e-postasında `email_status` sending → sent / failed. | Edge Function `invite-email` → `clinic_invite_email_take(code, uzman)` / `clinic_invite_email_done(code, ok)` (yalnız service role); yedek `clinic_invite_mark(code, channel)` |
| 4 | Ebeveyn | Bağlantıya dokunur: `https://<alan adı>/d/<token>`. ParentApp yüklüyse doğrudan uygulama açılır (Universal Link); değilse açılış sayfası (`web/davet`): uzman adı + "App Store'dan yükle" + "Daveti uygulamada aç" (`parentapp://davet/<token>`) + kod. | Edge Function `invite-info` → `clinic_invite_open(token)` (açıldı işareti) |
| 5 | [P] | Bağlantıyla gelindiyse kayıt ekranında "Dr. X seni davet etti" bandı (oturum yok: `invite-info` bağlantı anahtarıyla; 6 karakterlik kodla kayıtta bant yok); kayıtta meta `clinic_invite = <token ya da kod>` gönderilir. | `handle_new_user` → davet aileye **bağlanır** (`claimed_family`); uzmana `invite_claimed` |
| 5a | [S] | Bağlantı/kod yoksa: davette e-posta yazılıysa, aynı e-postayla kayıt olan ebeveyn e-postasını **doğruladığında** davet kendiliğinden bağlanır (26 Ekim denetimi: doğrulanmamış e-postayla eşleşme yok; "Confirm email" kapalıyken kayıtla aynı anda yapılan kendiliğinden onay eşleşme yapmaz — o sürede ebeveyn kodu yazar). | `handle_user_email_confirmed` (auth.users `email_confirmed_at`) |
| 5b | [P] | Hesabı olan ebeveyn bağlantıyı açar ya da kodu yazar. | `claim_clinic_invite(token|kod)` |
| 6 | [P] | Bekleyen davet ekranı (kullanıcı kararı 26 Ekim 2026): **"Dr. X, Efe (6–8) için seni davet etti. Bilgiler doğru mu?"** Ad, yaş grubu (isteğe bağlı doğum günü, cinsiyet, simge) **dolu ve düzenlenebilir**; ebeveyn ayrıca çocuk eklemez. Aynı ekranda **uzman doğrulanmaz uyarısı** (aşağıda) ve tek onay kutusu "Bu uzmanı tanıyorum ve çocuğun velisiyim"; düğme **"Onayla ve paylaş"**. Ailede başka çocuk varsa onları da işaretleyebilir. Altta "Bu davet bana ait değil" (reddet; yalnız daveti kendi ailesine bağlamış ebeveyn). Öneri yoksa ebeveyn adı yazar (aynı ekran). | `family_pending_invites()` (+ `child_name`, `child_age_group`), `family_accept_invite(anahtar, çocuk, çocuklar, geçmiş, onay_sürümü, geçmiş_sürümü)`, `family_decline_invite(anahtar)` |
| 6b | [S] | Onayda çocuk sunucuda oluşur ve paylaşılır; ebeveyn öneriyi değiştirdiyse uzmana **"Ebeveyn çocuk bilgisini düzeltti: Efe (A) → Efecan (B)"**; onaylanan ad uzmanın danışan listesinde. Sonradan ParentApp'te yapılan düzeltmeler de danışan listesine kendiliğinden yansır. Reddedilirse uzmana "Aile davetini kabul etmedi", davet kapanır, öneri ve taslak plan silinir. | `invite_child_updated`, `invite_declined`, `clinic_clients()` |
| 6c | [P] | Ebeveyn "Çocuk ekle" ile **aynı adda** bir çocuk eklemeye kalkarsa: bekleyen davette bu ad varsa "Uzmanının davetinde Efe zaten var — davete git"; ailede varsa "Kayıtlarında Efe adında bir çocuk var — yine de ekle / vazgeç". Sunucu da `family_accept_invite`'ta aynı adı yakalar (`{"error":"duplicate_child", child_id, name}`; ebeveyn "yine de ekle" derse `allow_duplicate: true`). | ParentApp (istemci) + `family_accept_invite` |
| 6d | [P] | Çocuk eklenince aynı ekranda "Çocuğunun tabletini bağla": **QR + yazılı 15 dakikalık giriş kodu** (kullanıcı onayı 26 Ekim 2026); GameApp QR'ı okur ya da kod yazılır. Oyun giriş kodu davete **konmaz**. | `create_child_login_code` (bugünkü; QR yalnız aynı kodu taşır) |
| 7 | [S] | Paylaşım açılır; taslak plan **uzmanın önerdiği çocuğa** taşınır (öneri yoksa seçilen bütün çocuklara) ve aileye gönderilmiş sayılır; uzmana `clinic_shared` (mevcut), diğer ebeveyne `care_plan_shared` (aileye görünen bir şey varsa). Seçilen çocukların hepsi bu uzmanla zaten paylaşılıyorsa davet harcanmaz, hata döner. | `clinic_links`, `clinic_goals`/`care_modules` (`link_id`) |
| 8 | [S] | 3 günde kimse bağlamadıysa uzmana bir kez `invite_expired`. Zamanlayıcı (pg_cron, 15 dk) ya da ClinicApp açılışında. | `clinic_invites_expire()` / `clinic_invites_sweep()` |
| 9 | [K] | Davetlerim: durum (gönderildi / açıldı / kayıt oldu / paylaşıldı / süresi doldu / iptal / aile reddetti; kayıt olup 30 günde paylaşmayan da "süresi doldu") + e-posta durumu (gönderildi / gönderilemedi), e-postayı yeniden gönder, iptal. Sahip bütün ekibin istatistiğini görür (reddeden aile "kayıt" sayılmaz). | `clinic_invites_list(gün)`, `clinic_invite_stats(gün)`, `clinic_invite_mark(code, null, true)` |

**Uzman doğrulanmaz uyarısı (ParentApp, davet ekranında, kullanıcı kararı 26 Ekim 2026; metin sürümü `uzman-paylasim-v4` (parent-app PR 164, 28 Aralık 2026; destek ekibi maddesiyle `-v5`, PR 157), öncesinde `-v2` (24 Aralık 2026) ve `-v1`, `hukuk_notlari.md` 3F):**
> ☐ Bu uzmanı tanıyorum ve çocuğun velisiyim (yasal temsilcisiyim).
> Moyo uzmanın kimliğini ve mesleki yetkisini doğrulamaz; davet edenin uzmanın olduğundan emin ol.

v2'de ayrı uyarı kutusu yok, cümle rıza ayrıntısının sonundadır (parent-app#122); zaten bağlı uzmana başka çocuk eklerken yalnız ilk yarısı görünür. Ekranda açık duranlar: açık rıza cümlesi, işaretsiz veli kutusu ("Bu uzmanı tanıyorum ve çocuğun velisiyim (yasal temsilcisiyim)."), "Onayla ve paylaş", ret yolu. Cümle: "[Çocuk]'ın takibi için Takip Bilgileri'ni [uzman] ve kliniğiyle paylaşmaya açık rıza veriyorum." (ek ada göre değişir). **"Takip Bilgileri" tanımlı terimdir:** cümlede düz metin gibi yazılır; tanımı cümledeki altı çizili "açık rıza"ya dokununca, kutudan ve düğmeden önce açılır (ayrı "Ayrıntılı liste" bağlantısı yok; Oguz, 24 Aralık 2026); tanım "Uzman görür" altında yazanlarla sınırlı kapalı listedir, "bunlarla sınırlı olmamak üzere" yazılmaz (Kurul 20.05.2020, 2020/404). Sesli notlar cümlede değil tanımda yazar: "Davranış kaydına senin eklediğin sesli notlar. Moyo kendiliğinden ses kaydetmez; mikrofon yalnız sen kayda bastığında açılır." İçinde: tanım, kim görür, uzman ne görür / görmez / yapabilir, paylaşımı durdurma, uzmanın kimliği; liste rızanın parçasıdır, değişirse sürüm artar.

Davetteki çocuk (24 Aralık 2026): otomatik eşleştirme yok, seçim ebeveynin. Uzmanın yazdığı ad kayıtlı bir çocukla aynıysa o çocuk seçili gelir, değilse hiçbiri seçili gelmez; ailede çocuk yoksa "yeni çocuk" açık gelir. Aynı adla yeni kayıt istenirse sunucu durdurur (`duplicate_child`), ebeveyn kayıtlı olanı seçer ya da yine de ekler. "Önceki uzmanın kayıtlarını da paylaş" yalnız daha önce başka uzmanla paylaşılmış çocukta sorulur.

Çocuk önerisi (kullanıcı kararı 26 Ekim 2026): yalnız ad/takma ad (≤ 40) + yaş grubu; doğum günü, cinsiyet, fotoğraf alınmaz. Açılış sayfası (`invite-info`), mesaj metni ve daveti bağlamamış aile göremez; yalnız daveti kendi ailesine bağlamış ebeveyn (`claim_clinic_invite`, `family_pending_invites`, `clinic_invite_preview`). Davet kullanılınca, iptal edilince, 3 günde bağlanmayınca ya da bağlandıktan 30 gün sonra silinir; kullanılmadan biten davetin taslak planı bir hafta sonra silinir. Davetle oluşan çocukta yaş grubu (`age_band`): doğum günü verildiyse boş (doğum gününden otomatik), verilmediyse önerilen grup aynen (K/A/B/C; 26 Ekim denetimi, eskiden K→A, C→B). Uzmanın kendi notu (`label`) hiçbir aile yanıtında dönmez; paylaşımdaki not yalnız kliniğin okuyabildiği `clinic_link_labels` tablosundadır (aile `clinic_links`'ten okuyamaz).

Ret nedenleri (`reason`, ParentApp metni gösterir): `not_found`, `expired` (3 gün / bağlandıktan 30 gün), `used` (başka aile), `accepted` (bu daveti zaten kabul ettin), `declined` (bu daveti kapattın), `revoked` (uzman iptal etti).

Neden oyun kodu davette yok: çocuk hesabı davet anında yok (açmak için uzmanın çocuk hesabı açması gerekir, rıza kuralına aykırı); bağlantı ebeveynin telefonuna gelir, oyun çocuğun cihazında açılır; oyun kodu çocuk hesabının anahtarıdır (uzmanda ya da mesajın iletildiği kişide olursa çocuk gibi oyuna girip ebeveyn–çocuk mesajlarını görebilir); uzman hesapları doğrulanmıyor (kötü niyetli "uzman" riski); oyun kodu 15 dakika ve tek kullanımlık, davet 3 gün.

Kurallar: Bağlanmış davet 30 gün içinde çocuk paylaşımına kullanılabilir (3 gün yalnız bağlanana kadar). Bir davet tek aileye bağlanır. Kod yolu deneme sınırına tabidir (`code_attempts`); başarılı kullanım sayacı **silmez** (whitehat2 W2-1; 26 Ekim denetiminde geri gelmişti, düzeltildi). 32 karakterlik anahtar tahmin edilemez. Uzman yalnız kendi davetlerini, sahip kliniğin bütün davetlerini görür. Ekip kodu değişmedi (15 dakika).

Neden üçüncü taraf "ertelenmiş bağlantı" (Branch, AppsFlyer) yok: SDK, maliyet, izin/KVKK yükü. App Store'dan yükleme sonrası davet; (a) "Daveti uygulamada aç" dokunuşu, (b) e-posta eşleşmesi (doğrulanmış e-posta), (c) kod ile taşınır.

## 11. Uzman değişimi ve geçmiş aktarımı (aynı dosya, uygulandı)

| # | Kim | Adım | Veritabanı |
|---|---|---|---|
| 1 | [P] | Uzmanım › uzman › "Paylaşımı durdur" (eski uzmanın erişimi hemen biter). | `revoke_clinic_link` (değişmedi) |
| 2 | [P] | Yeni uzmanın bağlantısı/kodu (bölüm 10). Çocuk seçme ekranında, çocuk daha önce başka uzmanla paylaşıldıysa "Önceki uzmanın kayıtlarını da paylaş (adı ve bilgileri gizlenir)" (varsayılan açık) + açık rıza metni; onaylanan metnin sürümü kaydedilir. | `redeem_clinic_invite_children(…, p_share_history, p_consent_version)` |
| 3 | [S] | Yeni uzman önceki (**bitmiş**; çocuğun hâlâ gördüğü başka uzman sayılmaz, 26 Ekim denetimi) paylaşımların, o paylaşım bitene kadarki notlarını, hedeflerini ve haftalık puanlarını, önerilerini, aile programını ve ebeveynin uygulama kayıtlarını **salt okur**. **Önceki uzman adsızdır** (26 Ekim 2026, kullanıcı kararı): adı, unvanı, kliniği ve kimlikleri yeni uzmana dönmez; "Önceki uzman 1, 2…" ve dönem (ay) görünür; metinlerde geçen klinik adı (ve 4+ harfli anlamlı parçaları), o kliniğin uzman adları "[önceki uzman]", e-posta ve telefon "[iletişim]" ile değiştirilir; çocuğun kendi adı değiştirilmez; aynı klinik aynı numarayı alır (en iyi çaba). Tablolara doğrudan erişim yok, yalnız işlev. Görev/tamamlama/zor an verisini zaten görür. | `clinic_inherited_records(link)` |
| 4 | [P] | Aktarımı sonradan açıp kapatabilir (geri alınabilir rıza). Ebeveyn kendi ekranında uzman adlarını görür. | `clinic_link_history_set(link, açık, sürüm)`; `family_clinic_links()` → `history_shared`, `history_available` |

Not: Önceki uzmanın notları onun mesleki kaydıdır; aktarım yalnız ebeveyn rızasıyla, okuma olarak ve önceki uzmanın kimliği gizlenerek yapılır. Dayanak: uzman sözleşmesindeki aktarım maddesi + ebeveynin açık rızası (taslak maddeler `sozlesme/hukuk_notlari.md`). Canlıda açılmadan önce hukuk onayı gerekir.

## 12. Takip planı: hedefler ve aile programı (aynı dosya, uygulandı)

> **27 Aralık 2026: Moyo Mercek uygulamasından kodu çıktı** (clinic-app etiket `arsiv/kapali-ozellikler-2026-12`); sunucudaki tablo, işlev ve kayıtlar durur. Eski not, davranış kaydı ve seans kaydındaki bağlar okunur kalır.

Biz tedavi yapmıyoruz; uzmanın kendi planını hızlı kurması için şablon (iskelet) sunuyoruz. Şablon kataloğu: `veri/takip_sablonlari.json` (7 alan, 27 hedef, 13 modül — 12 + "Gözlem ve zor an kaydı" girişi, 8 paket; kaynaklarıyla).

| # | Kim | Adım | Veritabanı |
|---|---|---|---|
| 1 | [K] | Danışan › Plan (ya da davet taslağı): paket seç ya da tek tek ekle. Hedef: alan, gözlenebilir davranış, ölçüm (evet-hayır / yüzde / sıklık / süre / düzey), başlangıç, hedef düzey, süre (hafta), evde destek, "aile görür". **2 Kasım 2026 (kullanıcı kararı "B1"):** ClinicApp formu alan, davranış, hedef düzey, süre, aileye not (`description`), "aile görür"; `measure` / `baseline` / `home_support` formda yok (sütunlar duruyor; yeni hedefte `measure` şablondan ya da `level`, ötekiler boş; şablonun ev desteği `description`'a yazılır). ParentApp boş alanları göstermemeli. **3 Kasım 2026 (kullanıcı kararı "G1"):** "aile görür" anahtarı formdan da kalktı; yeni hedef `shared = true`, gizlemek yalnız hedef satırı ⋯ › "Aileden gizle" (sonraki gönderimde hedefin adı, düzeyi ve notu aileden kalkar; bağlı program ve rutinler gider). Kural ve şema değişmedi. **3 Kasım 2026 (kullanıcı kararı "N3"):** uzmanın hedefe özel notu: "Değerlendir" penceresinde isteğe bağlı not (`goal_ratings.note`) ve hedefin bej kutusunda not simgesi (`clinic_notes.goal_id`, `veritabani.md` 27); ikisi aileye gitmez. | `clinic_goals` (genişledi: `domain`, `measure`, `baseline`, `target`, `weeks`, `home_support`, `shared`, `status`, `position`, `template_key`) |
| 2 | [K] | Aile programı modülü: amaç, evde uygulama, kontrol listesi (≤ 8), durum (planlandı / etkin / tamamlandı). | `care_modules` |
| 3 | [K] | "Planı aileye gönder": aile planı **o anki hâliyle** görür; sonraki düzenlemeler yeniden gönderilene kadar ailede görünmez (26 Ekim denetimi; önceden her kayıt anında görünüyordu). Gönderilecek bir şey yoksa (aile görür hedef / etkin modül yok) hata; bildirim en çok 10 dakikada bir. | `care_plan_publish(link)` → `clinic_goals.pub` / `care_modules.pub` + ebeveynlere `care_plan_shared` |
| 4 | [P] | Uzmanım › çocuk › Takip planı: gönderilmiş hedefler (durumuyla) + etkin/tamamlanan modüller (aile tablolara doğrudan bakmaz, yalnız işlev); gönderilmiş etkin modülde günde tek dokunuş "Bugün uyguladım" (gün Türkiye saatiyle; ileri tarih yok, geriye en çok 14 gün), isteğe bağlı zorluk (1–5), uygulayamadıysa neden (vakit yoktu / unuttum / çocuk direndi / nasıl yapacağımı bilemedim). | `family_care_plan(link)`, `care_module_logs` |
| 5 | [K] | Uzman uygulama kayıtlarını görür (son 14 gün: kaç gün, ailenin bildirdiği zorluk sayıları — kolay / orta / zorlandı, engeller); paylaşım bitince kayıtlar uzmana görünmez. Hedefleri haftalık GAS (−2…+2) ile işaretler — **puanlar aileye görünmez**. | `care_module_logs`, `goal_ratings` |

Kurallar: Aileyle paylaşılmayan hedef (eski hedefler dahil, `shared=false`) yalnız klinikte. Planlandı durumundaki modül aileye görünmez. Ebeveynin zorluk bildirimi bir puan değildir, ekranda ölçek gibi gösterilmez. Hiçbir hedef tanı değildir; paket adları ihtiyaç alanıyla yazılır, tanı etiketi zorunlu değildir.

### 12.1 Takip planı yeniden tasarımı (kullanıcı kararları 30 Ekim ve 2 Kasım 2026, `migrations/20261102100000_plan_redesign.sql` uygulandı 2 Kasım 2026, veritabani.md 22)

**Ad (kullanıcı kararı 5 Kasım 2026):** ClinicApp'te takip planındaki hedefin adı **"Davranış hedefi"** (başlık, düğme, menü, kitaplık, rapor, ilerleme notu; eski "Hedef"). "Hedef düzey" (ulaşılacak düzey), "hedef davranış" (formdaki alan) ve GAS'ın "hedefe ulaşma" ölçeği değişmedi. Veritabanı (`care_goals`, `goal_id`) aynı. ParentApp'te de aynı ad (kullanıcı kararı 5 Kasım 2026): Takip planı'nda "Davranış hedefleri", davranış kaydında "Hangi davranış hedefiyle ilgili?", öneri ve rutin kartlarında "Davranış hedefi: …", hedefin ulaşılacak düzeyi "Hedef düzey: …".

Kararlar: ClinicApp'te **C · hedef hatları** (her hedef bir satır: hedef · aile programı · rutin/görev; ileride salt bakış "Harita"); bir program **birden çok hedefi** destekler; Şablonlarım paylaşımını **uzman seçer**; **tek "Aileye gönder"**; ailede ekli rutin/görev **değişiklik önerisiyle** düzenlenir; uzmanın kendi programı **yok** (sistem içerikleri kalır); iPad'de uzman **iPad görünümü / web görünümü** arasında seçer (sağ üstte düğme; yalnız uygulama ayarı). Taslaklar: https://claude.ai/artifact/MxXWHaP3MPLHp5o2GHj6VG, yan yana hikâye https://claude.ai/artifact/R3jRURSfeHDMyPcwLzYZNY.

| # | Kim | Adım | Veritabanı |
|---|---|---|---|
| 1 | [K] | Hedef satırında programı hedefe bağlar (sürükle ya da Ekle); bir program birden çok hedefe bağlanabilir. | `care_module_goals` |
| 1b | [K] | Rutin ya da tek görevi bir hedefe bağlar ya da bağı kaldırır (ailede ekli olsa da; yalnız klinik bilgisi, aile hedef gönderilmişse rutini o hedefin altında görür). | `clinic_set_suggestion_goal(ids, goal)` |
| 2 | [K] | Şablon uygular (hedef + programlar + rutin taslakları; rutin çocuğun yaşına uygun sürümle) ya da hedef satırını "Şablon olarak kaydet" (ad + yalnız ben / ekibim). | `clinic_plan_templates` |
| 3 | [K] | Rutin ve görev önerileri **taslak** yazılır; aile görmez, bildirim yok. Taslak ve bekleyen öneri doğrudan düzenlenir ya da geri çekilir. | `clinic_task_suggestions.status = 'draft'`, `clinic_update_suggestion` |
| 4 | [K] | **Aileye gönder**: plan anlık görüntüsü + bütün taslaklar `pending`; aileye **tek** bildirim. | `care_plan_publish(link)` |
| 4a | [K] | **Önce özet, istenen bekler** (kullanıcı kararı 2 Kasım 2026, "G1"; `migrations/20261102500000_plan_publish_selected.sql`, uygulandı 2 Kasım 2026): "Aileye gönder" önce gidecekleri hedef hedef listeler (değişen hedef, program, rutin/görev taslağı, değişiklik önerisi), hepsi işaretli; işareti kaldırılan bekler (hedef/program ailede önceki gönderilmiş hâlinde, taslak taslak kalır). GAS ve "Aile görür" kapalı hedef listede çıkmaz. Aile yine tek bildirim alır; yeni bir şey yoksa bildirim gitmez. Program aileye yalnız gönderilmiş hedefleriyle görünür. | `care_plan_publish_selected(link, hold[])` |
| 5 | [P] | Uzmanım: plan hedefe göre gruplu (hedef → bu haftaki program → çocuğun rutini) ve rutin paketi (5.4). | `family_care_plan(link)`: `modules[].goal_ids`, `routines[]` |
| 6 | [K] | Ailede ekli rutin/görevi düzenlemek: **değişiklik önerisi** (saat, gün, tekrar; görev çıkarmak = `change_remove`; rutine görev eklemek = aynı `routine_group` ile yeni öneri). Rutin değişikliği her görev için ayrı satır, aynı `routine_group`. | `clinic_task_suggestions.kind = 'change'`, `target_task_id` |
| 7 | [P] | "Uzmanın değişiklik önerisi" kartı: **Uygula** → ParentApp aynı görevi günceller (`reminder`, `repeat_kind`, `repeat_days`, `recurring`, `end_date`); `change_remove` → görevin `end_date`'i bugün (başlangıcı ileride olan görev silinir); sonra öneri `accepted`. **Şimdilik değil** → `declined`. Yapılan adımlar, onaylar ve coin değişmez. | `tasks` update; öneri `status` |
| 8 | [S] | Karar uzmana bildirilir: "Değişiklik uygulandı / şimdilik uygulanmadı". | `suggestions_notify` |

Kurallar: Aile `draft` öneriyi görmez ve karar veremez. Paylaşım bitince taslaklar silinir. Eski ClinicApp sürümü öneriyi doğrudan `pending` ekler ve eskisi gibi tek tek bildirir. GameApp etkilenmez (rutin kartı görev alanlarından; saat değişince kendiliğinden güncel).

## 13a. Aileye "Çocuk ekle" kalsın mı? (değerlendirme, 26 Ekim 2026)

Öneri: **kalsın**, ama uzman davetiyle gelen ailede ayrı bir adım olmasın (yukarıda 6). Gerekçe: (1) ParentApp aile aboneliğiyle uzmansız da satılıyor; GameApp'ten gelen aile çocuğunu kendisi ekler; (2) kardeşler ve uzmana gitmeyen çocuklar; (3) uzman çocuk önerisini boş bırakabilir; (4) Joon da uzman daveti olsa bile ebeveynin "Manage Family" ile çocuk ekleyip silmesine izin veriyor. Uzman davetinde çocuk hazır gelir, ebeveyn yalnız kontrol edip onaylar; elle eklemede aynı ad uyarısı (6c).

## 14. Uzman doğrulama — seçenekler ve karar

> **27 Aralık 2026: Moyo Mercek uygulamasından kodu çıktı** (clinic-app etiket `arsiv/kapali-ozellikler-2026-12`); sunucudaki tablo, işlev ve kayıtlar durur.

Bugün uzman hesabı doğrulanmıyor; herkes "uzman" olarak kayıt olabilir. Şimdilik ParentApp'te uyarı + veli beyanı + sözleşme maddeleri (yukarıda, `hukuk_notlari.md` 3F–3H).

| # | Seçenek | Nasıl | Güç | Maliyet / efor |
|---|---|---|---|---|
| 1 | Uyarı + veli beyanı (bugün) | Davet ekranında uyarı ve onay kutusu, sürümlü kayıt | Zayıf (sorumluluğu ebeveyne yazar) | Yok |
| 2 | Belge yükleme + yönetici incelemesi | Uzman diploma / e-Devlet barkodlu mezuniyet belgesi ya da meslek kuruluşu üyelik belgesi yükler; yönetim panelinde ekip barkodu turkiye.gov.tr'de doğrular → "Doğrulanmış uzman" rozeti | Orta-güçlü | Düşük yazılım, kişi başı birkaç dakika inceleme |
| 3 | Kurum doğrulaması (Klinik paketi) | Vergi no + sağlık kuruluşu ruhsatı / MERSİS; fatura bilgisiyle eşleşme | Orta (kurumu doğrular, kişiyi değil) | Düşük |
| 4 | Kurumsal e-posta alanı | Klinik alan adlı e-postayla doğrulama | Zayıf-orta | Çok düşük |
| 5 | Ekip içi güven | Doğrulanmış sahibin ekip koduyla katılan üye "klinik tarafından eklendi" | Orta (sahibe bağlı) | Yok |
| 6 | Üçüncü taraf kimlik doğrulama (KYC) | Kimlik + canlı fotoğraf hizmeti | Kimliği güçlü, mesleği değil | Kişi başı ücret, yeni veri işleyen |
| 7 | e-Devlet ile giriş / resmî kayıt sorgusu | Kurumsal entegrasyon | En güçlü | Yüksek (başvuru, sözleşme) |

**Görünürlük (kullanıcı, 26 Ekim 2026):** özellik bayrağa bağlı: `clinician_verification`, **ilk sürümde KAPALI** (bayrak uzmana göre değerlendirilir: kişiye istisna açılan uzmanın rozetini aileler de görür; "Diğer" meslekte rozet "Uzman"). Kapalıyken başvuru başlatılamaz, gönderilemez, kovaya dosya yüklenemez. Kapalıyken ClinicApp'te "Belgeni yükle" satırı ve sayfası görünmez, sunucu başvuru almaz; ParentApp'te rozet de "Belgesi incelenmedi" etiketi de gösterilmez (yalnız uyarı + veli beyanı); aile yanıtlarında `verified_as` null döner. Açmak: yönetim paneli → Bayraklar → `clinician_verification` (önce kişiye istisnayla denenebilir). Karar hatırlatması `DURUM.md` Açık işler.

**Karar (kullanıcı, 26 Ekim 2026): seçenek 2, yarı otomatik** — `migrations/20261026050000_clinician_verification.sql` (uygulandı 26 Ekim 2026), Edge Function `clinician-verify`, meslek eşlemesi `veri/uzman_meslekleri.json`. Uyarı + veli beyanı (1) rozet olsa da kalır.

### 14.1 Akış

| # | Kim | Adım | Veritabanı |
|---|---|---|---|
| 1 | [K] | "Hesabını doğrula": meslek seç (BCBA ise BACB sicil no), e-Devlet'ten indirdiği **Yükseköğretim Mezun Belgesi** PDF'ini yükle (fotoğraf/tarama yok; BCBA'da belge isteğe bağlı). | `clinician_verification_start(meslek, bacb)` → `{id, upload_path}`; Storage `verify/<uzman>/<id>.pdf`; `clinician_verification_submit(id)` |
| 2 | [S] | Ön kontrol (birkaç saniye, kendi sunucumuzda, PDF metin katmanı): belge okunuyor mu, e-Devlet izi, mezuniyet, barkod, **ad** (hesap adı belgede mi), **bölüm** (meslek ↔ bölüm), **derece** (klinik psikolog: yüksek lisans/doktora; ön lisans lisans yerine geçmez). Yalnız kesin durumlar kendiliğinden ret: okunamayan belge, öğrenci belgesi, başka uzmanda **onaylı/askıda** barkod (bekleyen başvurudaki aynı barkod yalnız uyarı). Elle incelenen meslekler (hekim, diğer) ve BCBA kendiliğinden reddedilmez; altyapı hatası (indirme, PDF okuyucu) ret değildir, başvuru bekler. Barkod biçimi tireyle ayrılmış harf/rakam grupları ve en az bir rakam (düz sözcük barkod sayılmaz). Her başvuru bir kez kontrol edilir. Kişinin adı, kimlik numarası ve üniversite satırı saklanmaz (26 Ekim denetimi). | Edge Function `clinician-verify` (Verify JWT kapalı; oturumu kendisi doğrular) → `clinician_verification_autocheck` |
| 3 | Yönetici (support/owner, iki adımlı) | Panelde ön kontrol özeti + belge. Barkodu **turkiye.gov.tr/belge-dogrulama**'da sorgular, açılan asıl belgeyi yüklenenle karşılaştırır; BCBA'da **BACB sicili** (ad + sertifika no, durum etkin, disiplin kaydı). Şüphede kısa telefon. Onay ya da nedenli ret. Belge görüntüleme ve karar denetim kaydına yazılır. | `admin_verifications`, `admin_verification_open`, `admin_verification_decide`, `admin_verification_suspend` |
| 4 | [S] | Onayda belge dosyası silinir (panel kovadan siler), yalnız özet kalır (üniversite, bölüm, derece, mezuniyet yılı); ön kontrolün çıkardığı ayrıntı da silinir, barkod çakışma denetimi için kalır. Kendiliğinden reddedilen, geri çekilen (yeniden başlatılan) ve hesabı silinen başvuruların dosyaları `storage_trash` kuyruğuna girer, `clinician-verify` her çağrıda kovadan siler (26 Ekim denetimi). Gönderimden sonra ad değişirse onay verilemez. Uzmana `verification_approved` / `verification_rejected` (neden + açıklama) / `verification_suspended`. | `clinician_verifications.summary`, `clinicians.verified_profession`, `verified_at` |
| 5 | [P] | Davet ekranı, açılış sayfası ve Uzmanım'da **"Belgesi incelendi: Klinik psikolog"** rozeti (14 Kasım 2026'dan beri Moyo Ebeveyn'de "Uzman diploma belgesini yükledi", meslek yazılmaz); rozet yoksa hiçbir şey yazılmaz (kullanıcı kararı 20 Kasım 2026; önceden "Belgesi incelenmedi"). Uyarı ve veli beyanı her durumda kalır. | `verified_as`: `clinic_invite_open`, `claim_clinic_invite`, `clinic_invite_preview`, `family_pending_invites`, `family_clinic_links` |
| 6 | [S] | Uzman adını değiştirirse rozet düşer (belgedeki adla eşleşme bozulur; yalnız büyük/küçük harf ya da boşluk değişikliği düşürmez), yeniden yükler. BCBA yılda bir yeniden bakılır (`recheck_at`). Şikâyette rozet askıya alınır. | tetikleyici `clinicians_verified_name_guard` |

### 14.2 İnceleme kriterleri ve teyit kaynakları

| Meslek | Aranan | Belge | Teyit kaynağı |
|---|---|---|---|
| Psikolog | Psikoloji lisans | e-Devlet Yükseköğretim Mezun Belgesi (barkodlu PDF) | turkiye.gov.tr/belge-dogrulama (barkod) |
| Klinik psikolog | Psikoloji lisans + klinik psikoloji yüksek lisans/doktora | Aynı (iki derece) | Aynı |
| PDR, ergoterapist, dil ve konuşma terapisti, özel eğitim öğretmeni, çocuk gelişimci | İlgili bölüm lisans | Aynı | Aynı |
| Davranış analisti (BCBA) | Etkin BACB sertifikası | BACB sicil no (+ mezun belgesi) | BACB herkese açık sicil sorgusu (bacb.com) |
| Yurt dışı mezun | Türkiye'de denklik | YÖK denklik belgesi | Barkodluysa e-Devlet, değilse elle |
| Çocuk ve ergen psikiyatristi | Tıp + uzmanlık | Mezun belgesi + uzmanlık belgesi | Uzmanlık için herkese açık sorgu bulunamadı: elle |

Ret nedenleri (`veri/uzman_meslekleri.json` `reasons`): `name_mismatch`, `barcode_invalid`, `program_mismatch`, `degree_mismatch`, `unreadable`, `student_doc`, `duplicate`, `bacb_inactive`, `name_changed`, `other`.

Sınırlar: e-Devlet sorgusu belgenin gerçek olduğunu gösterir, yükleyenin o kişi olduğunu değil (ad eşleşmesi + gerektiğinde telefon). Sağlık Bakanlığı diploma tescili / meslek icra yetkisi için herkese açık sorgu bulunamadı; yetki sorumluluğu uzman sözleşmesinde (`hukuk_notlari.md` A10). Rozet "Belgesi incelendi" der, "doğrulandı" demez (A11). Ön kontrol bir örnek belgeyle denendi; ilk gerçek belgelerde e-Devlet düzeni kontrol edilip gerekirse kurallar güncellenir.

## 15. Uzman karşılama anketi (`migrations/20261027100000_clinician_survey.sql`, uygulandı 27 Ekim 2026; kullanıcı isteği 27 Ekim 2026)

Kullanıcı Joon Health'in kayıt sonrası ekranlarını örnek gösterdi; Joon yalnız referanstır (metin ve düzen kopyalanmaz). Amaç: uzmanı tanımak (meslek, ihtiyaç, geliş nedeni), ilk adımı ona göre önermek ve ürün kararları için toplu veri.

| # | Kim | Adım | Veritabanı |
|---|---|---|---|
| 1 | [K] | Kayıttan sonraki **ilk girişte bir kez** (cevap ya da "geç" kaydı yoksa) tam ekran: "Hoş geldin, <ad>". **Her adımda küçük "Geç"** (kullanıcı kararı 20 Kasım 2026, `hukuk_notlari.md` P.6; 28 Ekim'deki "atlanamaz" kararının yerine): adım yanıtsız geçilir; son adımdan sonra kayıt yazılır ve anket bir daha sorulmaz. Hiç yanıt yoksa `skipped` = true, yarım yanıtta verilenler (`skipped` = false). Eski "geç" kayıtları (`skipped`) yeniden sorulmaz. | `clinician_survey_me()` → null ise gösterilir |
| 2 | [K] | 1/4 **Mesleğin ne?** (tek seçim, **28 seçenek**, 6 grup: Ruh sağlığı · Hekim ve hemşire · Gelişim ve rehabilitasyon · Eğitim · Oyun ve dışavurumcu terapiler · Diğer; 14 Kasım 2026 kullanıcının verdiği Joon "Type of therapist" listesi Türkiye'ye uyarlanarak: doğrulama meslekleri + çocuk ve ergen terapisti, aile ve çift terapisti, sosyal hizmet uzmanı, gelişimsel pediatri, çocuk doktoru, psikiyatri hemşiresi, davranış teknisyeni (RBT), ergoterapi teknikeri, öğretmen, okul rehber öğretmeni, okul psikoloğu, oyun / sanat / müzik / drama terapisti, koç, yüksek lisans öğrencisi ya da stajyer, doktora öğrencisi; anahtarlar sunucuda `clinician_survey_keys`, `migrations/20261114100000_survey_professions.sql` (uygulandı 14 Kasım 2026); Moyo Mercek sitesindeki "Kimler için" listesi bunlar, öğrenciler ve Diğer hariç). Kurumsal görünüm (28 Ekim 2026): grup başlıkları altında radyo listesi (Ruh sağlığı · Gelişim ve rehabilitasyon · Eğitim · Oyun ve dışavurumcu terapiler · Diğer; `veri/uzman_anketi.json` `groups` / `group`, yalnız görünüm) | — |
| 3 | [K] | 2/4 **Ailelerle çalışırken en çok neyde zorlanıyorsun?** (çoklu, 6) · 3/4 **Hangileri işine en çok yarar?** (çoklu, 6) | — |
| 4 | [K] (yalnız klinik sahibi) | 4/4 **Seni ClinicApp'e ne getirdi?** (tek, "en önemli nedenin"): denemek · bir aileyi bağlamak · kliniğimin ekibine katılmak · kliniğimde tek düzen. **Tek seçim bilinçli:** "Hazırsın" ekranındaki ilk adım (davet / ekip kodu / paketler) bu yanıta göre seçilir; çoklu seçimde tek ilk adım belirlenemez. Ekip üyesine sorulmaz (kodla katıldı). | `clinician_survey_save(meslek, zorluklar[], özellikler[], neden, geçti)` |
| 5 | [K] | **"Hazırsın"** ekranı nedene göre ilk adım: denemek / aile → "İlk aileni davet et" (davet penceresi açılır); ekip → ekip kodu kutusu + "Ekibe katıl" (`clinic_join_team`); tek düzen → "Paketleri gör"; her zaman "Panele geç". Ardından (davet/paket seçilmediyse) ilk kullanım rehberi. | — |

Seçenekler: `veri/uzman_anketi.json` (anahtar + Türkçe ad + simge; ClinicApp kopyası `src/data/survey.json`). Cevaplar **aileye ve diğer uzmanlara görünmez**; tablo doğrudan okunamaz (yalnız RPC). Yönetim paneli yalnız **toplam sayılar** görür: `admin_kpi_clinician_survey(gün)` → `{answered, skipped, profession{}, challenges{}, features{}, intent{}}` (kişi listesi yok). Hesap silinince cevap da silinir. Olaylar: `survey.done` (`intent`, `profession`, `skipped` = yanıtsız adım sayısı), `survey.skip` (`step`, `n`).

### 12.2 Lansman odağı: Takip Planı kapalı, merkez Ebeveyn Eğitimi (kullanıcı kararı 11 Kasım 2026, seçenek "A")

Kullanıcı: "Ürünün kullanımı basit olsun, lansmanda tek ya da iki özelliğe odaklanalım; Takip Planı eklenirse uzman içeride kaybolur." Karşılaştırma ve önizleme: https://claude.ai/artifact/G4p6zV2JTToh6RnfCG9xxA (seçilen: A, "tek iş: ebeveyn eğitimi"). **Veritabanı değişmedi**; Takip Planı'nın tabloları, işlevleri ve verisi durur, yalnız arayüz uzaktan ayar bayrağı `care_plan` arkasına alındı (varsayılan kapalı; `admin.md`).

| Ürün | `care_plan` kapalıyken |
|---|---|
| ClinicApp | Danışan menüsünde Takip Planı yok (8 bölüm, hepsi açık; menü ☰ ile kapanıp açılır, grup "Daha fazla" yok). Danışan **Ebeveyn Eğitimi**'yle açılır. Ana ekranda "Senin sıran" nedenleri eğitimden (incelemeyi bekleyen, taslakta bekleyen eğitim, eğitim yok). Başlarken: örnek aile · davet · ilk eğitim · Etkin yap. Örnek ailede (Deniz) uydurma bir eğitim ve yaptırarak öğreten tur. Uygulama görevleri ve Hızlı yapılacaklar'da ne olduğunu üç adım ve dokununca formu dolduran üç örnekle anlatan kart. Seans kaydında "aileye ev ödevi" (Takip Planı maddeleri) yerine Ebeveyn Eğitimi bağlantısı; rutin önerisinde "hangi davranış hedefi için" yok; raporda davranış hedefi yoksa GAS bölümü yazılmaz. Ev Rutinleri › "+ Aileye öner" (macera ve rutin paketi önerisi) aynen çalışır |
| ParentApp | Uzmanım'da Takip planı (davranış hedefleri, aile programı, "Bugün yapılacaklar"daki program satırları, uygulama kaydı), plan bildirimi ve davranış kaydındaki "Hangi davranış hedefiyle ilgili?" gizlenir (ParentApp penceresi). Kalır: macera ve rutin önerileri, Ebeveyn eğitimi (23), olay bildirme (24), randevular (20), paylaşılan çocuklar |
| GameApp | Etkilenmez |

Eski sürüm ParentApp bayrağı bilmez; ClinicApp kapalıyken plan gönderemediği için ailede yeni plan oluşmaz (TestFlight'ta daha önce gönderilmiş plan eski sürümde görünmeye devam eder). Bayrak açılırsa iki uygulamada da 12 ve 12.1'deki akış aynen geri gelir.

## 13. Kim kimi nasıl ekler — güncel tablo (26 Ekim 2026)

| Kim | Kimi / neyi | Nasıl | Geçerlilik | Durum |
|---|---|---|---|---|
| Ebeveyn | İkinci ebeveyn | ParentApp Aile › + › Ebeveyn › davet kodu; diğeri kayıttan ya da girişten önce "Davet kodun var mı?" ekranı ya da Aile › Hesap › "Kod gir" | 6 karakter, 15 dk | uygulandı |
| Ebeveyn | Çocuğun cihazı | Aile › çocuk › "Giriş kodu üret"; GameApp'te yazılır | çocuk başına, 15 dk, tek kullanım | uygulandı |
| Uzman | Aile | ClinicApp "Aileyi davet et" → **sistem e-postası** (kod + adımlar) + bağlantı (alan adı gelince). Kullanıcı kararı 28 Ekim 2026: süreç sistem üzerinden — davet metnini kopyalama / e-posta uygulamasında açma yok; kod yalnız e-posta gönderilemezse yedek olarak görünür. Davet penceresindeki taslak takip planı **gizli** (sunucu `invite_code` taslağını destekler; DURUM HATIRLATMA) | **3 gün** (bağlanınca 30 gün içinde çocuk paylaşımı) | e-posta: uygulandı `20261027000000` (bölüm 10) |
| Ebeveyn | Uzman → çocuk | Kayıtta bağlantı/e-posta ile ya da sonradan kod/bağlantıyla uzman tanımlanır; uzmanın önerdiği çocuğu kontrol edip düzeltir, uyarıyı okuyup "Onayla ve paylaş" (çocuk o an oluşur); istemezse reddeder | — | uygulandı (bölüm 10) |
| Ebeveyn | Aynı uzmana başka çocuk | Uzmanım'da "Ekle" (kodsuz) | — | uygulandı |
| Ebeveyn | Yeni uzmana geçmiş | Paylaşırken ya da sonradan "Önceki uzmanın kayıtlarını paylaş" | geri alınabilir | uygulandı (bölüm 11) |
| Ebeveyn / uzman | Paylaşımı durdurma | "Paylaşımı durdur" | hemen | uygulandı |
| Klinik sahibi | Ekibe uzman | "Ekibe uzman davet et"; yeni uzman kayıtta "Kodum var" ya da Ekip bölümünden | 8 karakter, 15 dk; koltuk sınırı; Bireysel pakette yok | uygulandı |
| Klinik sahibi | Ekip üyesine danışan | Danışan › "Ekip erişimi" (aç/kapat, sorumlu yap) | — | uygulandı |
| Ekip üyesi | Aile | Kendi davet e-postası; davet ettiği aileyi sahip de görür (sahip e-postayı yeniden gönderebilir) | 3 gün | bölüm 10 |

---

> **ParentApp penceresinin önerileri (22 Ekim 2026, uygulandı 19 Aralık 2026).** Bölüm numaraları `P` ile başlar.

## 16. ParentApp ilk kurulum ve tanışma soruları (`migrations/20261027120000_parent_setup_intake.sql`, uygulandı 27 Ekim 2026)

Kullanıcı kararları (27 Ekim 2026): önce kayıt, sonra sorular; akış kısaltıldı (ad kayıtta alınır, ayrı "ebeveyn bilgileri" ekranı yok; eşinin koduyla katılan çocuk sorularını görmez); yanıtlar yönetim panelinde **kişi bazlı** (avukat onayı canlıdan önce); tanı ve ilaç soruları **isteğe bağlı** (rıza sürümü `saglik-yanit-v1`). **14 Kasım 2026 (kullanıcı, avukat dosyası karar 1 ve 4; `hukuk_notlari.md` M):** tanı ve ilaç soruları ve sağlık rızası **kalktı**; yerine haftalık gözlem sorularına iki günlük davranış maddesi; kişi bazlı yanıtları panelde **yalnız owner** görür (`migrations/20261114200000_intake_observation_owner.sql`, uygulandı 14 Kasım 2026).

**Web (4 Kasım 2026, kullanıcı isteği):** aynı akış web'de de çalışır. ParentApp + Pofi Adası tanıtım sayfası (`parent-app/site/`, kök) "Hesap oluştur" → `/app/#kayit` (adım 2'den başlar), "Giriş yap" → `/app/#giris`. `/app/` ParentApp'in web derlemesidir (giriş, kayıt, kurulum, cihaz bağlama QR'ı büyük ekranda); web'de satın alma ve bildirim yok, üyelik uygulamadan başlatılır. E-posta bağlantıları web'de `/app/`e döner (Supabase Redirect URLs'e `https://<alan adı>/app/**`). Yayın alan adı ve App Store yayınıyla birlikte (web'den açılan hesapta deneme kayıtta başlar).

| # | Ekran | Ne olur | Veritabanı |
|---|---|---|---|
| 1 | Açılış | "Başla" / "Hesabım var" (→ giriş). Marka tasarımı sonra. Web'de tanıtım sayfasından gelince doğrudan 2 ya da giriş. | — |
| 2 | Davet kodu? | "Davet kodun var mı?" (3 Kasım 2026'dan beri: uzmandan ya da seni davet eden bir aileden) Hayır → kayıt · Evet → "Davet kodunu yaz" → kayıt · "Hesabım var" → giriş. Kodun türü kendiliğinden anlaşılır: 6 karakter uzman daveti, 8 karakter aile davet kodu (19 "Aile davet et"; kurulumun başında kullanılır, sonuç pencereyle söylenir). Davet bağlantısıyla gelen bu soruyu görmez. | kayıt meta `clinic_invite` (kod ya da bağlantı anahtarı); aile kodu `redeem_guest_pass` |
| 3 | Kayıt | Ad, e-posta, şifre (bugünkü ekran). | `handle_new_user` (davet aileye bağlanır) |
| 4 | Aile soruları | Giriş ekranı ("Seni ve aileni tanıyalım", ne kadar sürer, ne işe yarar), ana hedef, diğer hedefler (ana hedef burada tekrar edilmez), bizi nereden duydun, kısa giriş, üç sıklık sorusu (araya bir "yalnız değilsin" ekranı). Her yanıt hemen kaydedilir. **Her soru atlanabilir** (kullanıcı kararı 20 Kasım 2026, `hukuk_notlari.md` "Kullanıcının hukuk kararları" 7): sağ üst köşede küçük "Geç"; atlanan soru yanıtsız kalır (satır yazılmaz), olay `intake.skip`. 7a ve 11 için de geçerli. | `intake_answers` (`child_id` boş) |
| 5 | Sıradaki | "Çocuğunu ekle" · "Kodla aileye katıl". | — |
| 6a | Çocuk ekle | Uzman daveti bekliyorsa davet ekranı (öneri dolu, uyarı + veli beyanı, `family_accept_invite`); yoksa ad, cinsiyet, doğum günü, simge ya da ebeveynin fotoğraflarından fotoğraf (`photo:<yol>`, durumlar.md). | `children` (+ Storage `mail/<aile>/avatars/`) |
| 7a | Çocuk soruları | Çocuğu ekleyen ebeveyn yanıtlar (düzen, uzmanlar, geçen hafta 8 sıklık sorusu, hedefler, ilgi alanları, motive edenler). Bayrak `intake_sensitive_consent` açıkken uzman ve sıklık sorularından önce izin ekranı gelir (bölüm 36). 14 Kasım 2026'dan önce tanı ve ilaç soruları da vardı (isteğe bağlı, rıza satırı); kalktı, sunucu bu iki soruya yanıt yazmaz. | `intake_answers` (`child_id`) |
| 8a | Çocukların | Adlar (düzenlenebilir), "Sonra başka çocuk da ekleyebilirsin", Devam · Başka çocuk ekle (6a'ya döner). | `children.name` |
| 9 | Hazırlanıyor | ~1,5 sn "Her çocuk için odak alanlarını belirliyoruz". | — |
| 6b | Kodla katıl | Tek kutu (`CodeEntry`: önce uzman daveti, değilse `join_family`); uzman koduysa 6a'nın davet ekranına geçer. Aileye katılan tanışma sorularının ve çocuk adımlarının hiçbirini görmez (30 Aralık 2026); bu düğme ilk bilgi ekranında da var. | `join_family` |
| 10 | Seni nasıl görsün? | Takma ad + ebeveyn avatarı (oyunda çocuğun gördüğü). | `profiles.nickname/avatar` |
| 11 | Tanıdık mı? ×3 | Üç cümle + sade çizim, Evet/Hayır; sağ üstte "Geç". | `intake_answers` (`relate_*`) |
| 12 | Bitti | `parent_setup_complete()`; uygulamaya girilir. Sonra (planlandı): ekranın altında tek seferlik tanıtım teklifi. | `profiles.setup_completed_at` |
| 13 | Çocuğun cihazını kur | Uygulamada ilk iş: çocuk seç → "Başka cihaz" (Pofi Adası indirme bağlantısı paylaş + giriş kodu QR/yazılı) · "Bu cihaz" (App Store) · "Kurdum" / "Sonra yaparım". | `create_invite_code('child')` |
| 14 | Rehber ve İlk adımlar (3 Kasım 2026, kullanıcı kararı; benchmark: kısa ve kullanıcının açtığı turlar daha çok bitiriliyor) | Önce sorulur: "ParentApp nasıl çalışır?" → **Göster** / **Şimdi değil**. Göster → kısa tur (3 kart: görev ver → çocuk oyunda "Yaptım" der, ebeveyne bildirim → onayla, coin + Güneş Taşı). Aile › Hesap › "Nasıl kullanılır?" tam turu açar (+ ödüller, mesajlar, gelişim, sen de katıl, uzmanım). Ben'de **İlk adımlar** kartı (hesabın ilk 30 günü): çocuğunu ekle · oyuna bağla · ilk görevi ver · ilk onayı yap · bir ödül belirle; uzmanını bağla isteğe bağlı. Satır ilgili ekranı açar, yapılınca kendiliğinden işaretlenir; beşi bitince kaybolur. Başlıktaki ok kartı daraltır/açar (3 Kasım 2026, kullanıcı isteği: çarpı yok, kalan adımlar hep görülebilsin). Rehber kartlarında ilk kart dışında geri tuşu. | — (yalnız istemci; ödül sayısı `rewards`) |

Kurallar: Yanıt satırı kişi + çocuk + soru başına tek (`unique nulls not distinct`); her ebeveyn kendi yanıtını yazar, aile üyeleri okur, başka aile göremez. Uzman bu sürümde yanıtları görmez (ileride ebeveyn izniyle; paylaşım onay metni sürümü değişir). Çocuk profili (24 Aralık 2026, `durumlar.md` P16.1): yanıtlar öneri sistemi ve uzman için okunabilir hale getirildi, ikisi de bayrakla kapalı; bugünkü öneriler aynı dört soruyu kullanmayı sürdürür. Yönetim paneli: `admin_intake(aile, gerekçe)` kişi bazlı (14 Kasım 2026'dan beri yalnız owner, denetim kaydı), `admin_intake_summary(gün)` yalnız sayılar. Bu göçten önceki ebeveynler kurulumu yapmış sayılır (`setup_completed_at` dolu).

## 18. Ebeveyn görevleri, ebeveynin Güneş Taşı, hediye dükkânı (`migrations/20261027140000_parent_tasks_gifts.sql`, uygulandı 27 Ekim 2026; kullanıcı isteği 27 Ekim 2026)

Amaç: ailece ya da yalnız ebeveynin yapacağı görevler; ebeveyn de taş kazanır ve taşla çocuğuna oyunda hediye gönderir (Joon "parent quests + gift shop" örneği, kopya değil).

| # | Uygulama | Adım | Veritabanı |
|---|---|---|---|
| 1 | [P] | Görev ayrıntılarında çocukların altında **Ebeveynler (isteğe bağlı)**: kendini ya da ailedeki diğer ebeveyni seç, zorluk (Kolay/Orta/Zor = 1/2/3 taş). Çocukla birlikte seçilirse ailece görevdir; yalnız ebeveyn de olabilir (çocuk ataması yok). | `parent_assignments` (aile yazar; yalnız ailedeki ebeveyne) |
| 2 | [P] | Görevler'de ebeveyn avatarları görevde görünür; bana atanan görevde yuvarlak **Yaptım** düğmesi (bugün − 7 … bugün + 1). Yapan ebeveynin avatarında ✓. Süzgeçte **Ben** (bana atananlar). Ebeveyn görevi incelenmez. | `parent_task_done(görev, gün, yapıldı)` → `parent_completions` + `parent_stone_ledger` (`task` / `task_undo`) |
| 3 | [O] | Oyun değişmez: çocuğun görevi yine `child_tasks`'tan (ailece görevde yalnız çocuk satırı). | — |
| 4 | [P] | Aile › Ben › Genel: **Güneş Taşım** (kullanılabilir, bu hafta kazanılan / hediye) → **Geçmiş** (Güneş Taşı hesabı: bu hafta / bu ay / tümü, tarih, açıklama, taş, kalan) ve **Hediye dükkânı**. Aile › çocuk › Genel: **Güneş Taşı · N › Hesap** (çocuğun defteri: görev onayı, ödül, düşülen, hedef). Gelişim ayrıntıları Gelişim sekmesinde kalır. | `parent_stone_ledger`, `sun_stone_ledger` (aile okur) |
| 5 | [P] | Hediye dükkânı: çocuk seçilir, eşya (Giyecek / Ev / Süs), isteğe bağlı not (≤ 140) → **Hediye gönder**. Taş yetmezse düğme "Taş yetmiyor · N eksik". | `gift_items` (fiyat), `send_gift(çocuk, eşya, not)` → `child_gifts` + `parent_stone_ledger` (`gift`) + çocuğa `gift` bildirimi |
| 6 | [O] | Oyun her eşitlemede bekleyen hediyeleri alır; posta kutusunda paket kartı (kimden, eşya, not). Çocuk "Aç"a basınca eşya envantere ve kayda yazılır, sonra kapatılır; kapatma gitmezse sonraki eşitlemede yeniden denenir, eşya iki kez eklenmez. Tanınmayan `item_id` kapatılmaz ve gösterilmez. Hediye seviye kilidini aşar (`ekonomi.md` 5C). Oyun `gift` bildirim satırını okumaz; haber `child_gifts_pending`'den. Eski sürüm hediyeyi görmez; kayıt bekler. (game-app 2bd61af) | `child_gifts_pending()`, `claim_child_gift(id)` |

Olaylar (ParentApp): `task.parent_done` (`on`), `gift.send` (`item`, `stones`).

## P9. Kod süresi ve "yeni kod" (öneri, 21 Ekim 2026)

| # | Kim | Ne olur | Nerede |
|---|---|---|---|
| 1 | [P]/[K] | Kod üretilir; ekranda kalan süre (15:00'dan geri sayım) görünür. | `create_invite_code`, `clinic_create_invite` → `expires_at` |
| 2 | [P]/[K] | Süre bitince kod soluklaşır, "Süresi doldu" + **Yeni kod al** düğmesi. | uygulama |
| 3 | Kodu giren | Süresi dolmuş/kullanılmış kodda açık metin: "Kodun süresi doldu… Yeni kod iste." | `hint`: `code_expired` / `code_used` (durumlar 11) |
| 4 | [S] | 15 dakikada 10 hatalı denemeden sonra 15 dakika engel (429). | `code_attempts` |
| 5 | [K] kayıt | ClinicApp kayıt ekranı ekip kodunu hesap açmadan önce `clinic_team_code_status(kod)` ile denetler (girişsiz çağrılır). | — |

## P10. Ebeveyn ↔ çocuk mesajları (öneri, 21 Ekim 2026)

| # | Kim | Ne olur | Nerede |
|---|---|---|---|
| 1 | [P] | Aile › Mesajlar › çocuk: yazı, fotoğraf, sesli mesaj, çıkartma. | `messages` INSERT (fotoğraf/ses önce `mail` kovasına) |
| 2 | [S] | Çocuğa bildirim (+ push): "Yeni mesajın var". | `messages_notify` |
| 3 | [O] | Oyunda mesaj kutusu: `child_messages()` ile sohbet; açınca `mark_messages_read()`. Fotoğraf/ses için `storage.from('mail').createSignedUrl(media_path)`. Realtime: `messages` INSERT (`child_id=eq.<ben>`). | — |
| 4 | [O] | Çocuk yazı (≤ 500) ya da çıkartma ile yanıtlar. | `child_send_message('text'\|'sticker', body)` |
| 5 | [S] | İki ebeveyne bildirim: "<Çocuk> mesaj gönderdi". | `messages_notify` |
| 6 | [P] | Sohbet açılınca çocuğun mesajları okundu. Listede okunmamış sayısı. | `mark_messages_read(child_id)` |

Sınırlar: çocuk saatte 60, ebeveyn 200 mesaj; çocuk dosya gönderemez; kardeşler birbirinin sohbetini görmez; uzman mesajları göremez.

## P11. Ödüller ve Güneş Taşı (öneri, 21 Ekim 2026)

| # | Kim | Ne olur | Nerede |
|---|---|---|---|
| 1 | [P] | Görevler › + › **Ödül**: önerilen ödüllerden seçer ya da kendi ödülünü oluşturur (tür: eşya/etkinlik ya da değiş tokuş; taş fiyatı; hangi çocuklar; simge; ad). | `rewards` |
| 2 | [S] | Onaylanan görev taş verir (1/2/3). | tetikleyici `completions_stone` |
| 3a | [P] | Ödülü doğrudan verir (değiş tokuşta kaç kez) → taş düşer, çocuğa bildirim. | `give_reward(çocuk, ödül, adet)` |
| 3b | [O] | Çocuk oyunda ister (özellik oyunda birkaç seviye sonra açılır; seviye GameApp verisinde, sunucu seviye denetlemez) → ebeveynlere bildirim → [P] onaylar/reddeder. | `request_reward(ödül, adet)` → `{request_id, status, first}` → `decide_reward_request(istek, onay, not)` |
| 3c | [S → P] | **İlk talep bilgisi** (kullanıcı kararı, 24 Ekim 2026; göç `20261024100000_welcome_coins_first_reward`, uygulandı 24 Ekim 2026): çocuğun oyundan gelen **ilk** isteğinde (önceki hiçbir `source='child'` isteği yokken; durum fark etmez; ebeveynin doğrudan verdiği ödül sayılmaz) bildirim yine `kind='reward_request'`, ama `data.first = true` ve başlık "İlk ödül talebi: <ad> bir ödül istiyor". Yalnız bir kez; sonraki isteklerde `first` yok. ParentApp bildirimde ve istek kartında **"İlk ödül talebi"** etiketini gösterir (ör. "Nazlı ilk kez ödül istedi"). Oyun yanıttaki `first` ile çocuğa "ilk isteğin gönderildi" diyebilir. | `notifications.data.first`; `request_reward` yanıtı `first` |
| 4 | [P] | Bir ya da birkaç çocuk seçip taş düşer (ceza), isteğe bağlı nedenle → çocuğa bildirim. | `deduct_sun_stones(çocuk, adet, neden)` (çocuk başına) |
| 5 | [O] | Bakiye ve hareketler: `sun_stone_balance(ben)`, `sun_stone_ledger` (kendi satırları), `rewards` (kendine açık olanlar), `reward_requests` (kendi). | — |

## P12. Abonelik (öneri, 21 Ekim 2026)

| # | Kim | Ne olur | Nerede |
|---|---|---|---|
| 1 | [P] | Kayıt + e-posta doğrulama → **14 günlük** deneme başlar (kullanıcı kararı 18 Kasım 2026; `migrations/20261118200000_parent_trial_14.sql`, uygulandı 19 Kasım 2026). Görevler ekranında "Deneme: N gün kaldı". | `families.trial_started_at`, `family_access()` |
| 2 | [P] | Deneme bitince uygulama açılışta üyelik ekranını gösterir (Aylık / Yıllık). "Şimdilik ücretsiz devam et" seçilebilir. | uygulama |
| 3 | [P] | Satın alma mağazada (App Store); RevenueCat (karar 22 Ekim 2026) olayı sunucuya iletir; sunucu güncel durumu RevenueCat'ten yeniden okur (olay sırası, "geri yükle" ile hesap değişimi). ParentApp RevenueCat'e Supabase kullanıcı kimliğiyle giriş yapar (`app_user_id`). Elle verilen premium (`source` manual/web) mağaza aboneliği bitince ezilmez. ParentApp (2 Kasım 2026, `react-native-purchases` 10.16.x): ilk oturumda `configure(appUserID)`, kullanıcı değişince `logIn`, çıkışta `logOut`; entitlement `premium`, offering `default`; fiyat mağazadan. Satın alma / geri yüklemeden sonra `family_access()` birkaç saniye içinde yeniden okunur; webhook gelene kadar mağazadaki etkin üyelik kısıt göstermez (sunucu kısıtları webhook'la açılır). | `billing-webhook` → `set_family_subscription` |
| 4 | [S] | Ücretsiz planda: 3 etkin görev, 1 çocuk; ödül/taş düşme/ebeveyn mesajı/davranış kaydı kapalı. Onay, oyun, uzman paylaşımı açık. | tetikleyiciler (`hint = premium_required`) |
| 5 | [P] | Aile › Hesap › Üyelik: durum, plan, yenileme tarihi, "Satın alımları geri yükle", "Aboneliği yönet" (App Store). | uygulama |
| 6 | [P] | **Aile davet et** (önce misafir kartı, 28 Ekim 2026; 3 Kasım 2026 güncellendi, `migrations/20261028120000_guest_pass.sql`, uygulandı 3 Kasım 2026): davet edilen yeni ailenin denemesi 14 yerine 21 gün (18 Kasım 2026 kararıyla; önce 7 yerine 14); o aile mağazadan abone olunca davet eden 1 ay kazanır (yılda en çok 12). Ayrıntı 19. | `families.trial_days`, `guest_passes` |

Anahtar: `app_config.billing.enforce = false` iken (bugün) kimse kısıtlanmaz; ödeme bağlanınca açılır.

## 17. Yasal metin onayı ve KVKK başvurusu (`migrations/20261027200000_legal.sql`, uygulandı 27 Ekim 2026; metinler `hukuk/`)

| Adım | Kim | Ne | Sunucu |
|---|---|---|---|
| 1 | [P] / [K] | Kayıt ekranında koşullar için onay kutusu ("Kullanım Koşulları'nı okudum, kabul ediyorum"; işaretlenmeden hesap açılmaz) ve altında **kutusuz** aydınlatma satırı ("Kişisel verilerinin nasıl işlendiğini Aydınlatma Metni'nde anlatıyoruz"); bağlantılar `legal` adresine. Aydınlatma onay değil bilgilendirmedir; gösterildiği kaydedilir. Açık rızalar bu ekrana konmaz. Metinler `hukuk/50-uygulama-ici-metinler.md`. | kayıttan hemen sonra `legal_accept(app, legal_pending(app))`. E-posta doğrulaması yüzünden oturum kayıtta açılmıyorsa (ClinicApp): işaretlenen sürümler kayıt bilgisine `legal: {anahtar: sürüm}` yazılır (sürümler oturumsuz `legal?format=json` listesinden), ilk girişte `legal_pending` içinden sürümü eşleşenler `legal_accept` ile sessizce kaydedilir; eşleşmeyen kalırsa adım 2 ekranı |
| 2 | [P] / [K] | Her açılışta (ve ön plana gelince) `legal_pending(app)`; boş değilse "Koşullarımız güncellendi" ekranı (`summary` + bağlantı) → kabul etmeden devam edilmez; "Hesabımı sil" seçeneği görünür. **Kısa biçim (kullanıcı kararı 28 Ekim 2026):** büyük sayfa ve metin başına kart yok — küçük kart, tek satır (metin adları bağlantı), sözleşmeler için tek kutu, aydınlatma kutusuz; `summary` yalnız "Kısaca neler değişti?" açılır kutusunda. Kayıt ekranında da tek küçük satır ("Hizmet Sözleşmesi ve Veri İşleme Eki'ni kabul ediyorum. Aydınlatma · Gizlilik"). | `legal_accept` |
| 3 | [P] | Çocuğu oyuna bağlamadan önce (kod/QR göstermeden) `legal_pending('child')` boş değilse veli GameApp koşullarını ve çocuk aydınlatmasını çocuk adına onaylar. Kısa kart (28 Ekim 2026): iki cümle + tek kutu + aydınlatma bağlantısı; veli onayı ParentApp'in yeniden onay kartında da ayrı kutudur. ParentApp'te "Yasal ve gizlilik" Aile › Hesap'ta tek satır. | `legal_accept('child', …)` |
| 4 | [O] | Oyun ebeveyn kapısında "Bilgi": çocuk dilinde kısa not (`aydinlatma-cocuk` içindeki çocuk bölümü) + gizlilik bağlantısı. Çocuk onay vermez. | — |
| 5 | [P] / [K] | **Tek başlık (kullanıcı kararı 28 Ekim 2026):** Ayarlar › **Yasal ve gizlilik** — tek sayfada `legal_documents_for(app)` listesi (sürüm, onay tarihi) ve aynı sayfadan KVKK başvurusu formu (tür + açıklama) → `kvkk_request_create`; "Başvurularım" `my_kvkk_requests`. Ana ekranda ayrı ayrı yasal bağlantı yok; yeniden onay ve üyelik duvarı ekranlarının altında tek "Yasal ve gizlilik" bağlantısı. Abonelik satın alma ekranındaki sözleşme + gizlilik bağlantıları (App Store kuralı) kalır. | — |
| 6 | Yönetim paneli | Hukuk › KVKK başvuruları (30 gün), e-postayla gelenleri kayda alma; Hukuk › Yasal metinler › Yayımla (avukat onayından sonra). | `admin_*` |

## 19. ParentApp: Ben ve Uzmanım sekmeleri, uzman bağla, telefon, aile davet et (kullanıcı isteği 28 Ekim 2026; Joon "Me / Care" örnekleri, kopya değil)

Sekmeler: **Bugün** (ana sayfa, ev simgesi; rota adı `Ben`; kullanıcı kararı 3 Kasım 2026, benchmark Headspace/Cozi "Today", Apple/Google: simgeler ya hep yazılı ya hep yazısız) · **Uzmanım** (simge: artısız çanta) · Görevler · Gelişim · Aile. İnceleme ayrı sekme değil, Ben › "Onay bekleyen" kartından açılır (bildirim `task_done` da oraya gider). Veritabanı yalnız aile daveti için değişir (`migrations/20261028120000_guest_pass.sql`, uygulandı 3 Kasım 2026); geri kalanı mevcut işlevlerle.

**Ben:** onay bekleyen sayısı → İnceleme (bekleyen yoksa kart beyaz/gri, varsa yeşil; 3 Kasım 2026) · "Aile davet et" kartı (X ile kapanır, sağ üstte hediye simgesi olarak kalır) · "Seni bekleyenler" (3 Kasım 2026'ya kadar "Senin görevlerin"; uzmanın bekleyen daveti, uzmanın programındaki bugünkü uygulamalar, uzmanın görev önerileri, eksik tanışma soruları; her satır ilgili ekranı açar; boşsa bölüm görünmez; ebeveynin kendi görevleri Bugünün ilerlemesi › Ben satırında) · "Programına devam et" (yalnız takip planında etkin uygulama varsa; bu hafta kaç gün) · "Bugünün ilerlemesi" (ebeveyn **Ben** + her çocuk, %; dokununca o kişinin bugünkü görevleri; görevi yoksa "Görev ekle"; Ben yanında ⓘ: birlikte yapılan görevlere kendini de ekle, Güneş Taşı kazan › taşlarla çocuğuna oyunda hediye gönder) · hızlı düğmeler Görev ver / Ödül / Davranış kaydı (defter simgesi) · en altta "ParentApp'i tanı" (rehber). Ödül ekranı ilk açılışta (ve ⓘ ile) 3 kartlık "kullanıyormuş gibi" tur: Güneş Taşı görevden gelir → ödül ekle → ödülü ver (son kartta coin/taş yasal notu, hukuk/50 §8). Geniş ekranda (yatay iPad) iki sütun.

**Uzmanım:** uzman bağlıysa sekme **doğrudan uzmanın sayfasıyla** açılır (3 Kasım 2026, kullanıcı isteği): geri düğmesi yok, sağ üstte **"Uzman bağla"**; birden çok uzmanda üstte uzman seçici (bekleyen iş sayısıyla); bekleyen davetler sayfanın başında; altta acil durum notu. Ana sayfadaki uzman satırları sekmeyi o uzmanla açar. Uzman yoksa: bekleyen davetler, "Uzman bağla", "Uzmanına anlat". Uzman sayfası: bugün yapılacaklar (etkin uygulamalar "bugün uyguladım" kutusuyla → `care_module_logs`; davranış kaydı), çocuk başına **program** (takip planı: hedefler + aile programı = uzmanın verdiği eğitimler; ilerleme bu hafta uygulanan gün / 7), görev önerileri (kabul/ret, 5.4), paylaşılan çocuklar (geçmiş aktarımı aç/kapat, paylaşılmayan çocuğu ekle). Sağ üst ayar → **Uzmanı yönet**: çocuğu uzmandan ayır (`revoke_clinic_link`) ya da uzmanı kaldır (bütün paylaşımları `revoke_clinic_link`); uzman yeni veriyi göremez, aldığı notlar onda kalır. Yapay zekâ asistanı yok (şimdilik).

**Uzman bağla** (Uzmanım, davet bağlantısı, kurulum):

| Adım | Kim | Ne | Sunucu |
|---|---|---|---|
| 1 | [P] | "Uzmanından davet kodu aldın mı?" **Evet** → kod (6 karakter; bağlantıyla gelindiyse hazır) → aynı ekranda uzman kartı ve **"Bu kimin uzmanı?"**: ailedeki çocuklar + uzmanın önerdiği yeni çocuk (düzeltilebilir). **Hayır** → "Uzmanına anlat" paylaşım metni, "Şimdilik geç". | `claim_clinic_invite` (10 adım 5b) |
| 2 | [P] | Paylaşılanlar notu, zorunlu uyarı + veli beyanı (önceden işaretli değil), önceki uzman kayıtları (açık rıza, isteğe bağlı) → "Uzmanla bağlan". | `family_accept_invite` (10 adım 6–6d; onay sürümleri değişmedi) |
| 3 | [P] | Bayrak `parent_sms_verify` açıksa ve hesapta numara yoksa: **telefon numarası** (ülke kodu, varsayılan +90) → SMS ile 6 haneli kod → doğrula. "Şimdilik geç" her adımda. Sağlayıcı yoksa adım kendiliğinden geçilir. | Supabase Auth `updateUser({phone})` + `verifyOtp(phone_change)` → `auth.users.phone` |
| 4 | [P] | "Hesaplar başarıyla bağlandı" + (kurulum dışında) yeni çocuğun tabletini bağlama. | — |

Davetle gelen yeni aile (bağlantı ya da kayıttan önce yazılan kod): kurulum tanışma sorularıyla değil "Uzman bağla" ile başlar. Bağlanınca (kullanıcı kararı 3 Kasım 2026; benchmark NN/g: kısa, atlanabilir, nedeni söylenen sorular) **"Aileni tanıyalım"** (yaklaşık 3 dakika) → **Başlayalım**: aile soruları → her çocuğun soruları → "seni nasıl görsün" → tanıdık mı → cihaz kurulumu; **Sonra**: doğrudan "seni nasıl görsün". Böylece sorular uygulama rehberinden önce biter. Yanıtlanmayanlar Ben'de **"Tanışma sorularını tamamla"** satırı olarak kalır (aile + yanıtı olmayan çocuklar; kurulumdaki ekranların aynısı). Olay `intake.invited` (`start`). Davet ekranı kapatılırsa kurulum her zamanki gibi sürer. Telefonla iletişim (uzmanın SMS hatırlatması) henüz yok: numara yalnız doğrulanıp saklanır; SMS gönderimi ayrı karar (DURUM hatırlatması).

**Aile davet et** (`migrations/20261028120000_guest_pass.sql`, uygulandı 3 Kasım 2026; önce "30 günlük misafir kartı", 3 Kasım 2026 kullanıcı kararıyla ödemeye bağlı davet ödülü; benchmark: YNAB ve Babbel'de iki taraf da 1 ay, yalnız davet edilen ödeyince; YouTube Premium / Cineworld 12 sınırı; Headspace / Calm tek taraflı misafir geçişi. Apple: davet ödülüne izin var (3.2.2(x)), sahte davet yasak (5.6.3), ödeme yapan aboneye süre yalnız Apple teklif koduyla verilebilir):

| Adım | Kim | Ne | Sunucu |
|---|---|---|---|
| 1 | [P] | Ana sayfa › "Aile davet et" kartı ya da hediye simgesi → "Davet kodunu paylaş": kod açılınca üretilir (kullanılmamış kod varsa aynısı), paylaşım metniyle gönderilir, kopyalanabilir. Ekranda iki taraf: **Onlar** 7 yerine 14 gün · **Sen** aile abone olursa 1 ay (yılda en çok 12). Altta özet: kaç aile başladı, kaçı abone oldu, kaç ay kazanıldı (kimlik yok). | `create_guest_pass()`, `my_referrals()` |
| 2 | Yeni aile | ParentApp'i indirir; açılışta "Davet kodun var mı?" sorusunda (kayıttan önce; kurulumun başında kullanılır), kurulumda "Davet kodum var"da ya da Aile › Hesap › Kod gir kutusunda 8 karakterli kodu yazar. Tek kod kutusu türü kendiliğinden anlar (6: uzman ya da eşin kodu, 8: aile davet kodu). | `redeem_guest_pass(kod)` |
| 3 | [S] | Kod yeni ailede (deneme başlayalı ≤ varsayılan süre = 14 gün, daha önce kod yok, abone değil, kendi ailesi değil) bir kez geçerli: deneme **21 gün** olur (varsayılan + 7; 18 Kasım 2026 önerisi uygulanana kadar ≤ 7 gün ve 14 gün). | `families.trial_days = 21` |
| 4 | [S → P] | Kodu veren aileye `guest_pass_used` bildirimi ("Davetin kullanıldı", kullananın kimliği yok). | `notify_parents` |
| 5 | [S] | Davet edilen aile mağazadan ilk kez ücretli aboneliğe geçince (webhook → `family_subscriptions`): davet edene 1 ay. Davet eden abone değilse ücretsiz süresi hemen uzar (`bonus_until`); App Store'dan ödüyorsa ödül "kod bekliyor" olur. Son 365 günde 12 ödülden sonrası uygulanmaz. Bir aile için bir kez; iade edilen abonelikte geri alınmaz. | `referral_on_paid` → `referral_rewards`, `families.bonus_until` |
| 6 | [S → P] | Davet edene `referral_reward` bildirimi ("1 ay hediye kazandın"); bildirime dokununca davet sayfası. | `notify_parents` |
| 7 | [A → P] | App Store'dan ödeyen davet edene ekip **Apple teklif kodu** (1 ay ücretsiz, App Store Connect › abonelik › Offer Codes) gönderir; ParentApp davet sayfasında kod + **"Kodu kullan"** (kod panoya kopyalanır, Apple'ın kod sayfası açılır; ücretsiz ay bir sonraki yenilemede başlar). Kod **havuzdan kendiliğinden** atanır (ekip App Store Connect'ten indirdiği kod dosyasını yönetim paneli › Davetler'e yükler; ailenin aylık/yıllık ürününe uygun, en az 14 gün kalan kod); havuz boşsa ödül "kod bekliyor" kalır, kod yüklenince ya da panelden elle gönderilir. Kod hemen atanırsa 6. adımdaki bildirim tek bildirimdir ("kodun hazır"). | `referral_rewards.offer_code`, `status = 'code_sent'`; `offer_code_pool`, `referral_assign` (`veritabani.md` 28) |

ParentApp olayları (bu bölüm): `invite.code` (`suggested`), `invite.tell`, `invite.accept`, `invite.decline`, `phone.code_sent`, `phone.verified`, `phone.skip`, `care.log` (`from: clinician`), `clinic.unlink` (`all`), `clinic.remove` (`n`), `guest_pass.share`, `referral.redeem`, `intake.later_done` (`n`), `code.redeem` (`kind: guest`).


## 20. Seans planlama ve takip (uygulandı 5 Kasım 2026; ortak `migrations/20261105100000_sessions.sql`, `veritabani.md` 29, `durumlar.md` P18)

> **27 Aralık 2026: çalışma saatleri, odalar, aileye açık randevu, takvim aktarımı ve dış takvim Moyo Mercek uygulamasından çıktı** (30 Kasım'dan beri gizliydi; clinic-app etiket `arsiv/kapali-ozellikler-2026-12`); sunucu tarafı durur. Seans, seans kaydı, aileye not ve saat önerisi aynen sürer.

Kullanıcı isteği: "Önerdiğin beş alternatifin geliştirmesini yap; ParentApp'in yapması gereken adımları söyle." Belge ve benchmark: https://claude.ai/artifact/TiMrtycSVdzbeNTiii6oNP, önizleme: https://claude.ai/artifact/DpcEfMzky7SqNWfrivbAVd. Konum: seans, seanslar arası ev programıyla bağlanır (C "seans döngüsü"); A, B, D, E aynı tabloların üstünde.

**ClinicApp (uzman):**
1. **Takvim** (A): ana ekrandan; gün / hafta, durum renkleri, sahip için uzman süzgeci, dolu saatler (`clinic_busy`), dış takvim blokları (E). "+ Seans": danışan ya da danışansız blok, uzman (sahip başkasına atar), tür, yer (yüz yüze / online / ev), oda, süre, tekrar (her hafta / iki haftada bir, kaç seans), aileye göster, paket.
2. **Durum** (A): Yapıldı · Yapılmadı (`no_show`; 23 Kasım 2026'ya kadar "Gelmedi", `durumlar.md` P18) · İptal (süre içinde Geç iptal; affedilebilir) · Ertelendi; "notu bekleyen" listesi (yapıldı ama kaydı yok, son 14 gün).
3. **Seans öncesi özet** (C): son yapılan seanstan bu yana evde olanlar (rutin oranı ve önceki dönem, davranış kayıtları, bekleyen öneri, değerlendirme zamanı, ailenin yanıtı/notu) + kendiliğinden gündem; hesap ClinicApp'te mevcut verilerden.
4. **Seans kaydı** (C): katılanlar, gözlem / çalışılan / sonraki adım (yalnız klinik), gündem işaretleri, aileye ev ödevi = Takip Planı'nın gönderilmemiş maddeleri seçilip "Aileye gönder" (`care_plan_publish_selected`), sonraki seans. **30 Kasım 2026 (kullanıcı kararı, Moyo Mercek: 2, 9, 10, 13–15, 2.b.ii–iv; sunucu değişmedi):** ClinicApp'te bu sekmenin adı "Seans notları"; yazılanlar kendiliğinden kaydedilir (`clinic_session_record_save`, değişiklikten ~1 sn sonra; "Kaydet" düğmesi yok), gündem maddesi düzenlenir ve silinir. Takvim ayarlarında yalnız aileye hatırlatma görünür (çalışma saatleri, odalar, ailenin uygulamadan randevu alması, takvim aktarımı ve dış takvim ilk sürümde gizli; veri ve işlevler durur). Geçmiş tarihe ve saate seans açılmaz (ClinicApp ekranında; sunucu kuralı öneri bekliyor). Telefonda hafta listesinde her güne "+ Seans"; gün / hafta parmakla kaydırılır.
5. **Danışan › Seanslar**: devam (yapıldı / yapılmadı / geç iptal), son 10 hafta, her seansın ara döneminde evden gelenler, paket kullanımı, bekleme listesi. (23 Kasım 2026: paket, bekleme listesi ve geç iptal kalktı; 30 Kasım 2026: "son 10 hafta" göstergesi kalktı, kullanıcı kararı Moyo Mercek: 12.)
6. **Takvim ayarları** (D, E): çalışma saatleri ve "aileye açık" saatler, odalar ve şubeler (sahip), geç iptal süresi ve paket sayımı, aileye hatırlatma (1 Aralık 2026'dan beri **tek seçim**, varsayılan 2 saat; sunucu varsayılanı `{120}`, `migrations/20261201150000_session_reminder_default.sql`, uygulandı 1 Aralık 2026; Moyo dizideki her değer için bir yerel bildirim kurar), aileye randevu alma (aç/kapat, bildirim süresi, ufuk, süre), takvim aboneliği bağlantısı (kopyala, baş harf göster, yenile, kapat), dış takvim adresi ekle/kaldır + "Şimdi eşitle".
7. **Bekleme listesi** (D): danışanı listeye al; iptal ya da boş saatte "Bekleme listesine teklif et" → aile kabul ederse randevu.

**ParentApp (ebeveyn) — yapıldı 5 Kasım 2026 (parent-app acfa1d8; SQL uygulanana kadar bölüm görünmez):**
1. **Uzmanım › <uzman> › Randevular** (B): `family_sessions()`; yaklaşan (ilk 5) + geçmiş (son 60 gün); kart: gün, saat, süre, tür (`kind_label`), yer (`room` · `location`, `mode` online/ev), uzman; durum çipi (Planlandı / Yapıldı / Yapılmadı / Geç iptal / İptal / Ertelendi). Not, gündem, paket gösterilmez (gelmez). Kartta seans ücreti (27.1 adım 3).
2. **Yanıt** (B): gelecekteki planlı kartta "Geleceğiz" / "Uygun değil" (isteğe bağlı kısa not, ≤ 300) → `family_session_respond`; verilen yanıt kartta görünür, değiştirilebilir. Saat değişince yanıt sıfırlanır (sunucu).
3. **Hatırlatma** (B): her açılışta ve `session_*` bildiriminde `family_sessions()` → gelecekteki `planned` her seans için `reminders` dakikaları kadar önce **yerel bildirim** (expo-notifications, cihazda; eski planlananlar silinip yeniden kurulur). Metin: "Yarın 15:00 Nazlı'nın seansı · Elif Örnek" / "2 saat sonra …". Bildirim ayarından kapatılabilir.
4. **Takvime ekle**: kartta .ics paylaşımı (cihaz takvimi), yalnız o seans.
5. **Bildirimler**: `session_scheduled`, `session_changed`, `session_cancelled`, `session_offer` → dokununca Uzmanım › Randevular (o seans vurgulu).
6. **Boşalan saat teklifi** (D): `status = 'offered'` kart üstte, son geçerlilik (`offer_expires_at`) ile; "Kabul et" / "İstemiyorum" → `family_offer_respond`.
7. **Randevu al** (D): `family_booking_slots(link)` boş değilse Randevular'da "Randevu al" → gün seç → saat seç → onay → `family_book_slot`; hatalar `slot_not_available` ("Bu saat az önce doldu"), `too_many_bookings` ("En çok 2 randevu alabilirsin").
8. Paylaşım durdurulunca randevular kalkar (sunucu); yerel hatırlatmalar silinir.
9. Olaylar: `session.list`, `session.respond` (`response`), `session.offer` (`accept`), `session.book`, `session.ics`.

ClinicApp olayları: `screen.calendar`, `session.create` (`repeat`, `n`, `visible`, `client`), `session.update` (`scope`), `session.status` (`status`, `waive`), `session.record`, `session.homework`, `session.delete`, `session.package`, `waitlist.add`, `waitlist.offer`, `calendar.availability`, `calendar.feed`, `calendar.source`, `calendar.external`.

**E · dış takvim**: abonelik (ClinicApp → uzmanın takvimi) tek yönlü ve adsız (tür + isteğe bağlı baş harf); dış takvimi okuma uzmanın gizli iCal adresiyle, −14 … +60 gün, tekrarlar açılır; seansa çevrilmeyen etkinlik yalnız uzmana görünür.

**Bu öneride yok (karar ve hesap bekliyor):** seans ücreti tahsilatı ve e-fatura (Apple 3.1.3(e): uygulama dışında alınan hizmetin ödemesi App Store dışı yöntemle; ödeme ve e-fatura sağlayıcısı kullanıcı kararı), yeni ailelere açık herkese açık randevu sayfası (alan adı ve barındırma, ClinicApp açık soru 3), SMS / WhatsApp hatırlatması (İYS ve maliyet).

### 20.1 Seans değişikliği, iptal, aileye not, geçmişe seans yok (`migrations/20261201100000_session_changes.sql`, 1 Aralık 2026; uygulandı 1 Aralık 2026; kullanıcının 30 Kasım listesi: Moyo Mercek 2.a, 11, 15; Moyo Ebeveyn 5, 5.a, 5.a.i; `veritabani.md` 44, `durumlar.md` P18; test `test_session_changes.sql`)

**Moyo Ebeveyn (aile) — Uzmanım › Randevular, gelecekteki planlı kartta "İptal / değiştir":**
1. **Yeni gün / saat öner:** en çok 3 farklı gün (bugünden 60 gün ileriye kadar); her gün için günün bölümü (Sabah · Öğleden sonra · Akşam) **ya da** tam saat (`HH:MM`); isteğe bağlı not (≤ 300). → `family_session_change_request(p_id, p_options, p_note)` → `{id, expires_at}`. `p_options` = `[{"date":"2026-12-05","part":"morning"}, {"date":"2026-12-06","time":"15:00"}]`.
   - Öneri beklerken **eski seans geçerli**; kartta "Önerin uzmanda" + günler + "Öneriyi geri al" (`family_session_change_withdraw(p_request)`).
   - Seansa **3 saatten az** kala öneri yapılamaz (`request_too_late`); ekranda yalnız "İptal et" kalır. Son 24 saatte uyarı metni ekranda (sunucu kuralı değil).
   - Öneri **48 saatte** (seans daha yakınsa seans saatine kadar) yanıtlanmazsa düşer; aileye `session_change_expired` ("Önerine yanıt gelmedi · Randevu eski saatinde: …").
   - Bir seansta aynı anda tek bekleyen öneri (`request_pending`); 24 saatte en çok 3 öneri (`too_many_requests`). Tam saatli seçenek en az 3 saat sonrası olmalı; aynı gün iki kez seçilmez (`bad_options`).
2. **İptal et:** seans başlamadan önce, isteğe bağlı not → `family_session_cancel(p_id, p_note)`. Seans "İptal" olur (`cancelled_by = 'family'`), bekleyen öneri kapanır, uzmana `session_family_cancelled`. Geç iptal ayrımı yok (Mercek 23 Kasım kararıyla geç iptal kalktı); uzman ne zaman iptal edildiğini `status_at`'ten görür.
3. **Okuma:** `family_sessions()` her randevuda ek olarak `cancelled_by`, `clinician_note`, `clinician_note_at` ve `request` (son öneri: `id`, `status` — süresi geçmiş bekleyen öneri `expired` döner —, `options`, `note`, `created_at`, `expires_at`, `answer_note`, `answered_at`, `new_starts_at`) döndürür. Uzmanın yanıt notu (`answer_note`) ve aileye not (`clinician_note`) kartta görünür; bildirimde metin yok.
4. **Bildirimler** (dokununca Uzmanım › Randevular, o seans): `session_changed` ("Önerdiğin saat kabul edildi" / "Randevu saati değişti"), `session_change_kept` ("Randevu saati aynı kaldı"), `session_cancelled`, `session_change_expired`, `session_note` ("Seans notu · Uzmanın 05.12 seansı için not bıraktı.").

**Moyo Mercek (uzman):**
1. **Bekleyen öneri:** `clinic_session_requests` tablosu (RLS: seansı gören uzman okur; `status = 'pending' and expires_at > now()` bekleyenlerdir). Takvimde ve seans ayrıntısında "Aile yeni saat öneriyor" kartı: ailenin günleri, notu, kalan süre. Bildirim `session_change_requested` o seansı açar.
2. **Yanıt** → `clinic_session_request_answer(p_request, p_action, p_starts_at, p_note)` → `{status, conflicts}`:
   - `accept` **Kabul et**: ailenin önerdiği günlerden birinde saat seçilir (`option_mismatch`); seans taşınır, aile "Geleceğiz" sayılır.
   - `reschedule` **Saati güncelle**: başka bir gün / saat; seans taşınır, ailenin yanıtı sıfırlanır (aile yeniden öneri yapabilir).
   - `keep` **Eski saat kalsın**: seans değişmez.
   - `cancel` **Seansı iptal et**: seans "İptal" (`cancelled_by = 'clinic'`, neden = not).
   - `p_note` (≤ 300) aileye gider (uygulamada, bildirimde değil). Çakışma uyarısı kaydı engellemez (eskisi gibi).
   - Uzman seansı takvimden kendisi taşır ya da iptal ederse bekleyen öneri `superseded` olur; aile o durumda yalnız takvim değişikliği bildirimini alır.
3. **Aileye not** (Moyo Mercek 11, kullanıcı kararı 30 Kasım): Seans notlarının altında ayrı "Aileye not" alanı ve "Aileye gönder" → `clinic_session_family_note(p_session, p_note)` → `{saved, notified}`. Yalnız bu alan aileye gider; gözlem, çalışılan, sonraki adım, gündem klinikte kalır. Kendiliğinden kaydedilen seans notları (`clinic_session_record_save`) bu alana dokunmaz. Boş gönderim notu kaldırır. Aileye gösterilmeyen seansta alan kapalı (`session_not_visible_to_family`). En çok 1000 karakter. Bildirim aynı seansta 10 dakikada en çok bir kez (düzeltmeler yeni bildirim göndermez).
4. **Geçmişe seans yok** (Moyo Mercek 15): `clinic_session_create` ve saati değiştiren `clinic_session_update` geçmiş zamanı reddeder (`session_in_past`, 5 dakika pay); saati değişmeyen düzeltme (tür, ücret, oda) geçmiş seansta yapılır.
5. **Silme:** planlı ya da teklif edilmiş seans notu olsa da silinir (not da silinir); yapılmış ya da kapanmış seans kaydı varsa silinmez (`session_has_record`). Saati geçmiş planlı seansın notu da kayıttır, silinmez (öneri `20261228171000`).
6. Olaylar (öneri): `session.request_answer` (`action`), `session.family_note` (`notified`).

**Moyo Ebeveyn olayları (öneri):** `session.change_request` (`n` gün sayısı, `has_time`), `session.change_withdraw`, `session.family_cancel`.

**Sunucuda yoksa:** işlevler yoksa (PostgREST 404 / `42883`) "İptal / değiştir" ve "Aileye not" görünmez; `family_sessions` eski biçimde döner (yeni alanlar yok). Süre işi `pg_cron` ile 15 dakikada bir (`session-requests-expire`); `pg_cron` yoksa öneri ilgili işlev çağrıldıkça kapanır, aile kartında yine "düştü" görünür.

## 21. Çalışma alanları: uzman birden çok klinikte ve kendi danışanlarıyla (uygulandı 5 Kasım 2026; `migrations/20261105090000_workspaces.sql`, `veritabani.md` 30, `durumlar.md` P19)

Kullanıcı kararı (5 Kasım 2026): klinik uzmanı kendi kodunu paylaşarak davet etmez; her uzmanın tek kişisel kodu var, klinik bu kodu ister ve uzmanı ekibine ekler; Türkiye'de uzmanların çoğu birden çok yerde ya da kendi adına çalıştığı için uzman birden çok klinikte ve kendi bireysel alanında çalışır. Klinikteki uzmanlar aile davet edebilir (varsayılan açık, sahip kapatabilir). Benchmark: SimplePractice, Jane, Cliniko, TherapyNotes (bir hesap = bir muayenehane; ikinci e-posta / ayrı hesap), Practice Better (bireysel hesabı ekibe taşıma), Sessions Health, Allia, Fresha, GitHub (tek kimlik + alan seçici, iki taraflı onay); Joon (uzman başına koltuk, aile ücretsiz; çoklu klinik görünmüyor).

| # | Kim | Adım | Sunucu |
|---|---|---|---|
| 1 | [K] | Kayıt: "Bireysel uzman" → bireysel alan; "Klinik" → klinik alanı (sahip). Kayıtta ekip kodu sorulmaz. | `handle_new_user` |
| 2 | [K] (uzman) | Ayarlar › **Kişisel kodun**: 8 karakter, kopyala / paylaş, gerekirse "Yenile". | `clinician_personal_code` |
| 3 | [K] (klinik sahibi) | Ayarlar › Ekip › **"Uzman ekle"**: uzmanın kodunu yazar → uzmanın adı ve unvanı görünür, "İstek gönderildi" (7 gün). Bekleyen istekler ekip listesinde, geri çekilebilir. Koltuk doluysa istek gönderilmez. | `clinic_member_request`, `clinic_team`, `clinic_member_request_cancel` |
| 4 | [K] (uzman) | Bildirim `team_request` / ana ekranda "Ekibe katılma isteği" kartı: klinik adı, gönderen, ekip sayısı → **Kabul et** / **Reddet**. Kabulde klinik alan seçicide görünür; bireysel alanında danışanı yoksa o kliniğe geçer. | `clinic_member_requests_mine`, `clinic_member_respond` |
| 5 | [K] | **Hesap seçici** (kullanıcıya görünen ad "hesap"; kullanıcı kararı 5 Kasım 2026: hesap ayarıdır, sık değişmez → ana ekranda sol üstte "ClinicApp" yanında küçük düğme, başlıkta ok yok; başlık klinik alanında kliniğin adı, bireysel alanda uzmanın adı): "**Bireysel hesap**" (kendi danışanları; yoksa "Bireysel hesabını aç") · "**Ekip hesabı**" (her klinik için bir satır: kliniğin adı sistemden, altında uzmanın adı, rol, ekip sayısı). Ekip hesabını uzman **açmaz ve adlandırmaz**: klinik onu kişisel koduyla ekleyip uzman kabul edince (adım 3–4) görünür; hiç yoksa "Henüz klinik daveti yok" + (i) "Bir kliniğin davetini kabul ettiğinde hesap burada görünür; o kliniğin danışanlarıyla buradan çalışırsın." Seçim cihazda kalır, her istekte `x-clinic-id`. Danışanlar, davetler, notlar, plan, seanslar, üyelik seçili hesabındır. Bildirime dokununca o hesaba geçilir (`data.clinic_id`). Kendi kliniğini kurmak seçicide değil, **Ayarlar › Kişisel kodun altında küçük "Kendi kliniğini kur"** (kliniğin adını yalnız sahibi yazar; sahibi olduğu klinik varsa görünmez; kurunca o ekip hesabına geçilir; kullanıcı kararı 5 Kasım 2026). Klinik hesaplarının görünen adı "Ekip hesabı" (kullanıcı onayı aynı gün). | `clinician_workspaces`, `clinician_personal_workspace`, `clinic_workspace_create` |
| 6 | [K] | Aile daveti hangi alandan gönderilirse danışan o alanındır; davet penceresinde "Bu davet <alan> adına gider". Ekip üyesinin daveti klinik sahibine de görünür. Sahip Ayarlar › Ekip'te **"Ekip üyeleri aile davet edebilir"** (açık) anahtarını kapatabilir; kapalıyken üye klinik alanında davet gönderemez ("Bu klinikte aile davetini klinik sahibi gönderir"). | `clinic_create_invite`, `clinic_invite_policy_set` |
| 7 | [P] | Ebeveyn rıza ekranında ve Uzmanım'da: klinik alanı "<Klinik> · <Uzman>", bireysel alan yalnız "<Unvan> <Uzman>" (klinik adı ve ek etiket yok; kullanıcı kararı 5 Kasım 2026, ParentApp penceresi). **ParentApp penceresi yapar.** | `clinic_invite_preview().independent`, `family_clinic_links().independent` |
| 8 | [K] | Ayrılma: üye Ayarlar › Ekip › "Bu klinikten ayrıl"; sahip üyeyi "Ekipten çıkar". Kliniğin danışanları, notlar ve planlar klinikte kalır; uzmanın erişimi hemen biter; sorumlu olduğu danışanların sorumlusu boşalır (sahibe düşer), bekleyen davetleri iptal, gelecekteki seansları uzmansız kalır. Aile uzmanla devam etmek isterse uzmanın bireysel alanından yeni davetle (yeni rıza); önceki kayıtlar yalnız ebeveyn onayıyla (bölüm 11). | `clinic_leave`, `clinic_member_remove`, `clinic_member_end` |
| 9 | [K] | Takvim: seçili alanın takvimi + başka alanlardaki kendi seansları gri "<Alan>" blokları; sahip ekibinin başka yerdeki saatlerini yalnız "dolu" görür; çakışma uyarısı bunları da sayar. Kendi takvimine aktarma (feed) bütün alanları kapsar. | `clinic_busy_elsewhere`, `calendar_feed_events` |
| 10 | [K] | Üyelik ve ücret alan başına: klinik, ekibindeki uzmanlar için koltuk öder (yalnız sahip satın alır); bireysel alanda danışanı olan uzman Bireysel paket alır; yalnız klinikte çalışan uzman ödeme yapmaz. Ödeme duvarı yalnız seçili alanda; alan değiştirilebilir. Yeni alan yeni deneme süresi vermez. | `clinician_me().access`, `clinic-billing` (`x-clinic-id`) |

Olaylar (ClinicApp): `workspace.switch` (`personal`), `workspace.create` (`kind`), `team.code_copy`, `team.code_rotate`, `team.request` (`result`), `team.request_cancel`, `team.respond` (`accept`), `team.leave`, `team.remove`, `team.invite_policy` (`on`).

Eski ekip kodu yolu (`clinic_create_invite('clinician')`, `clinic_join_team`, kayıtta `team_code`) eski sürümler için sunucuda çalışır; yeni ClinicApp'te yok. Hukuk: klinik alanındaki danışanda veri sorumlusu klinik, bireysel alanda uzman (`hukuk_notlari.md` 23, avukata soru).


## 22. Gelişim › aile üyesi: ebeveyn eğitimi (**lansmanda kapalı**, bayrak `parent_training`, 27.4; uygulandı 5 Kasım 2026; `migrations/20261105200000_parent_lessons.sql`, `veritabani.md` 31, `durumlar.md` P20, taş `ekonomi.md` 5C)

Amaç: ebeveynin kendi becerisi (ABA / davranışçı ebeveyn eğitimi tarzı kısa dersler; içerik sonra hazırlanır). Benchmark (5 Kasım 2026, ParentApp penceresi): Triple P (kısa oturum + ev ödevi), PCIT (günlük 5 dk ev pratiği), Good Inside (kısa video + senaryo), Kinedu / Lovevery (haftalık etkinlik), NOCD / Manatee (terapistin atadığı ödev), Duolingo / Khan (kısa ders, ilerleme), Joon Health (ebeveyn modülleri). İşleyiş referansıdır; içerik, karakter ve metin kopyalanmaz. **Kullanıcı kararları (5 Kasım 2026):** (a) "Bu haftanın becerisi" kartı: 3–5 dk ders + "Bu hafta dene" + 5 günlük nokta şeridi ("bu hafta 2/5 gün"; seri yok, kayıpsız), altında "Öğrendiğin beceriler"; uzmanın önerdiği ders "Uzmanının önerisi" etiketiyle önde. (b) Güneş Taşı uygulanan güne: "Bugün uyguladım" başına 1, haftada en çok 3, ebeveynin cüzdanına; hediyeyi ebeveyn bugünkü dükkândan seçer; dersi açmak taş getirmez. (c) Uzman yoksa ya da önermediyse ebeveyn kütüphaneden kendisi seçer; içerik gelene kadar "Yakında" kartı.

| # | Kim | Adım | Veritabanı |
|---|---|---|---|
| 1 | [P] | (ParentApp yapıldı 5 Kasım 2026, parent-app cd532f2 + acfa1d8) Gelişim sekmesinin üstündeki seçicide çocuk avatarlarının yanında aile üyesi **"Ben"** (giriş yapan ebeveyn). Ben seçilince çocuk grafikleri yerine ebeveyn bölümü. | `family_lessons()` |
| 2 | [P] | Katalog boşsa (içerik henüz yok) tek kart: "Yakında: kısa ebeveyn dersleri" + bir cümle açıklama. Sunucu güncellemesi yoksa (işlev yok) aynı kart. | `catalog = []` |
| 3 | [P] | **Bu haftanın becerisi** kartı (bir ders `current`): ad, süre ("4 dk"), "Dersi aç", "Bu hafta dene" yönergesi, 5 nokta (bu hafta uygulanan günler; 5'ten fazlası da 5 dolu gösterilir), "Bugün uyguladım" (bugün işaretliyse ✓ ve geri al), "Öğrendim". Taş satırı: "Bu hafta n/3 taş". | `parent_lesson_start`, `parent_lesson_open`, `parent_lesson_practice`, `parent_lesson_finish` |
| 4 | [P] | Bu haftanın becerisi yoksa: önce **Uzmanının önerisi** (uzman adı Uzmanım'daki gösterimle, `link_id` → `family_clinic_links`; not varsa), sonra kütüphane (kısa liste, "Başla"). Başka bir derse başlamak öncekini kapatır: uygulandıysa "Öğrendiğin beceriler"e, uygulanmadıysa kütüphaneye döner (`paused`, kayıp yok). | `assigned[]`, `catalog[]`, `mine[]` |
| 5 | [P] | **Öğrendiğin beceriler**: öğrenilen dersler (ad, kaç gün uygulandı); dokununca ders yeniden açılır, istenirse yeniden "Bu haftanın becerisi" yapılır. | `mine[status = learned]` |
| 6 | [P] | Ders sayfası: başlık, süre, metin (`body_md`, sade markdown), "Bu hafta dene", altta tek satır: "Bu dersler bilgi amaçlıdır; tanı ya da tedavi yerine geçmez." Önerilen derste ek satır: "Uzmanın bu dersteki uygulama günlerini görür." | `parent_lessons.body_md` |
| 7 | [P] | Bildirim `lesson_assigned` → Gelişim › Ben. | `notifications` |
| 8 | [K] | Danışan › Takip planı (ya da ayrı "Ebeveyn dersleri" bölümü): kütüphaneden ders seç + isteğe bağlı not (≤ 300) → **Öner**; önerilenler listesi (her ebeveyn: başladı / öğrendi, dersi açtı mı, öneriden sonra uygulanan günler), **Geri çek**. Uzman ders içeriğini yazmaz (sistem kataloğu). | `clinic_assign_lesson`, `clinic_parent_lessons`, `clinic_withdraw_lesson` |
| 9 | [A] | İleride: panelde ders kataloğu düzenleme (taslak → yayın). Bugün SQL ile. | `parent_lessons` |

Kurallar: Dersler bilgi amaçlıdır, tanı ya da tedavi değildir; arayüzde puan, seri, "kaçırdın" ve "takip / izleme / kontrol" sözcükleri yok. Uzman yalnız **kendi önerdiği** derslerde, öneri tarihinden sonraki günleri görür (paylaşım rızasındaki "takip planı uygulama kayıtların" kapsamı; `hukuk_notlari.md` 26); ebeveynin kendi seçtiği dersler uzmana gitmez; paylaşım bitince uzman ebeveyn bilgisini görmez. Paylaşım ekranındaki "Paylaşılır" listesinde bu satır yazılır (ParentApp `SCOPE_FULL`). Her ebeveynin dersi ve taşı kendisinindir; aile içindeki öteki ebeveyn görebilir (aile okur). Taş kuralı `ekonomi.md` 5C. GameApp etkilenmez (hediye bugünkü yoldan).

Olaylar (ParentApp): `lesson.start` (`key`, `assigned`), `lesson.open` (`key`), `lesson.practice` (`key`, `on`, `stone`), `lesson.finish` (`key`).

## 23. Ebeveyn eğitimi (**lansmanda kapalı**, bayrak `parent_training`, 27.4; uygulandı 9 Kasım 2026; ortak `migrations/20261110100000_parent_trainings.sql`, `veritabani.md` 32, `durumlar.md` P21)

> **27 Aralık 2026: Moyo Mercek uygulamasından kodu çıktı** (clinic-app etiket `arsiv/kapali-ozellikler-2026-12`); sunucudaki tablo, işlev ve kayıtlar durur.

Kullanıcı isteği (9 Kasım 2026): rakibin "Parent training" ekranlarına ve kütüphanesine **sadık kal**; Takip planı aile programı (`care_modules`) ve 5 Kasım ders düzeniyle (22, `parent_lessons`) **birleştirilmedi**, "sonra değerlendiririz". İçerik `veri/ebeveyn_egitimi_kutuphane.json` (131 öğe: okuma, çoktan seçmeli test, açık uçlu; özgün Türkçe; gözden geçiren uzman bekliyor; video ve PDF yok).

| # | Kim | Adım | Veritabanı |
|---|---|---|---|
| 1 | [K] | Danışan › Ebeveyn Eğitimi › "+ Eğitim ekle" → "Yeni eğitim oluştur": "Ebeveyn deneyimini önizle", "Bu eğitim kimin için?" (ailenin ebeveynleri), "Eğitim hedefi" (başlık olur) → İleri → **Taslak** eğitim | `clinic_link_parents`, `parent_trainings` |
| 2 | [K] | Eğitim sayfası sekmeleri: **Özet** (özet kartları, "En uygun:" ekleme kartları, ustalık ölçütü + gözlem verisi %) · **Öğrenme modülleri** (kütüphaneden çoklu seçim, sıralama) · **Uygulama görevleri** (ad, açıklama, ölçüm Sıklık / Doğruluk / Süre / Ölçüm yok) · **Hızlı yapılacaklar** (ad, açıklama ≤ 255). Ana ekran › Kaynak kütüphanesi'nden de "Ebeveyn eğitimi olarak ata" (danışan → ebeveyn → eğitim ya da yeni) | `parent_training_modules`, `_tasks`, `_todos`, `_data` |
| 3 | [K] | Durum Taslak → **Etkin**: onay penceresi "Eğitim Etkin olarak işaretlensin mi? Bu işlem eğitimi ebeveyne gönderir." → ebeveyne `training_assigned` | tetikleyici `parent_trainings_notify` |
| 4 | [P] | Bildirim → Ben › "Görevlerin" (uzmanından n görev) ve "Derslere devam et" (eğitim + % çubuğu); Uzmanım › uzman › Günlük yapılacaklar. Eğitim sayfası: Öğrenme modülleri (tür etiketi + ad + işaret, %), Uygulama görevleri, Tek seferlik görevler, "Başla" | `family_trainings()` |
| 5 | [P] | Oynatıcı: "%x · n öğe kaldı"; **okuma** sayfa sayfa, son sayfada "Bu metni okudum" işaretlenmeden "Sonraki" açılmaz; **test** giriş kartı ("n soruluk çoktan seçmeli test"), "Cevabı kontrol et" → "✓ Doğru / ✗ Yanlış", "Sonraki soru" / "Bitir", sonuç kartı "%50 · 2 sorudan 1 tanesini doğru yanıtladın! Bu konuyu bir sonraki seansında uzmanınla gözden geçirmeni öneririz."; **açık uçlu** giriş kartı + soru başına sayfa "Yanıtını yaz…". %100'de kutlama yok, eğitim sayfasına dönülür | `family_training_module_complete(modül, yanıtlar, doğru, toplam)` |
| 6 | [P] | Uygulama görevi: "Parçası: <eğitim>", sarı başlık, açıklama, ölçüme göre sayı alanı ("Sıklık sayısı" / başarılı + toplam deneme / süre dk), "Paylaşmak istediğin bir düşünce var mı?" ≤ 255, Gönder | `family_training_log` (bugün ve önceki 14 gün) |
| 7 | [P] | Tek seferlik görev: "Atandı: Bugün", açıklama, atanma tarihi, "✓ Tamamlandı olarak işaretle" → "Nasıl geçti?" (1 Çok kötü … 5 Harika) + düşünce ≤ 140 ("Bu yalnızca uzmanınla paylaşılır.") → "🎉 Tamamlandı!" | `family_training_todo_set(yapılacak, true, puan, düşünce)` |
| 8 | [K] | Ebeveyn etkinliği → uzmana `training_activity` bildirimi, sol menüde nokta; Özet "• n incelemeye hazır · İncele"; modül / yapılacak satırında nokta, açınca incelendi (`reviewed_at`). "Etkileşimli modülü incele": sonuç tarihi, test "%50 (2 sorudan 1 doğru)", ebeveynin yanıtları. "Yapılacağı incele": puan etiketi + düşünce | tetikleyici `parent_training_activity_notify` |
| 9 | [K] | Uygulama görevleri kartında "Hatırlatma gönder" (eğitim başına 12 saatte bir) → ebeveyne `training_reminder` | `clinic_training_remind` |
| 10 | [K] | "Not oluştur": tarih aralığı (son 7 gün → bugün) → "Atananlar" listesi (tür: ad + atanma tarihi), Kopyala. Ustalaştı → ebeveyne `training_mastered` | — |

**ParentApp (yapıldı 9 Kasım 2026, parent-app `claude/parentapp-two-features-bn9o8e`):** adım 4–7. Ben › **Görevlerin** ("Uzmanından n görev": uygulama görevleri + tamamlanmamış tek seferlik görevler; tek eğitimde o eğitim, birden çokta "Görevlerin" listesi) ve **Derslere devam et** (eğitim + % çubuğu; Ustalaştı "Tamamlandı", öteki ebeveyne atanmış "<ad> için"); Uzmanım › uzman › Bugün yapılacaklar'da uygulama görevleri ve tek seferlik görevler; eğitim sayfası, oynatıcı (bitmiş öğe salt okunur, kayıtlı yanıtlarla), uygulama kaydı (bugünün günü), tek seferlik görev ("Geri al" ile işaret kaldırılır); bildirimler `training_*` → eğitim sayfası. İşlev yoksa (SQL uygulanmadı) bölümler görünmez. İçerik `src/data/trainingLibrary.json` ← `node tools/sync-training-library.mjs <ortak>/veri/ebeveyn_egitimi_kutuphane.json`. Kütüphanede ebeveyne görünen "Moyo Mercek" geçişi 6 Kasım kararına göre ("ebeveyn tarafında Mercek değil uzmanın") düzeltildi: `baslarken_r` başlığı "Uzmanınla eğitime başlarken" (ClinicApp yeniden eşitlemeli). Olaylar (ParentApp): `training.module` (`type`, `last`), `training.log` (`measure`, `note`), `training.todo` (`done`, `rating`).

Kurallar: aile tablolara yazamaz, yalnız işlevlerle; ebeveyn yalnız kendisine atanmış (ya da kimseye özel olmayan) **Etkin** eğitimde işlem yapar, aile içindeki öteki ebeveyn görür ama değiştiremez; uzman modül tamamlamasını ve yapılacak işaretini değiştiremez; gözlem verisini aile görmez; paylaşım bitince aile ve uzman erişimi kapanır. Test doğru sayısı ebeveynin bilgi yoklamasıdır, çocuğa ait puan değildir.

**Paylaşım kaydı ya da klinik silinince ailede kalır (uygulandı 22 Kasım 2026, `migrations/20261120200000_family_keeps_records.sql`; kullanıcı kararı 20 Kasım 2026, hukuk kararı 3A; `veritabani.md` 32):** uzman hesabını silince (tek kişilik klinik ya da bireysel alan) ya da panel uzman hesabını silince paylaşım kaydı da silinir. O zaman aileye açılmış (Etkin / Ustalaştı) eğitimler, ebeveynin modül yanıtları, uygulama kayıtları ve yapılacak işaretleri **ailede salt okunur kopya** olarak kalır; taslaklar, uzmanın gözlem verisi ve ustalık ölçütü silinir. Uzman tarafı (o klinik de, aynı çocukla çalışan başka uzman da) bu kopyaya erişemez; ebeveyn yeni kayıt giremez. Ebeveyn kopyayı `family_kept_trainings()` ile okur (uzman ve klinik adı yok). **ParentApp (yazıldı 21 Kasım 2026, parent-app#37; SQL uygulanınca birleşir):** Ben'de "Derslere devam et"in altında açılıp kapanan **"Önceki eğitimlerin"** bölümü (kullanıcı seçimi 20 Kasım 2026; benchmark: Google Classroom arşivi) ve açıklama "Uzmanla paylaşım sona erdi. Bu eğitimler, cevapların ve yapılacakların sende kalır; yalnızca görüntülenebilir."; salt okunur (oynatıcı ve görev ekranları bitmiş öğe gibi, kayıt ve işaret düğmeleri yok), uzman adı yok; işlev yoksa bölüm görünmez. `family_trainings()` bunları döndürmez. Aile ya da çocuk silinince hepsi silinir. Paylaşımı geri almak (durdurmak) satırı silmez; o durumda bugünkü kural sürer (aile de görmez). Olaylar (ClinicApp): `training.create`, `training.status`, `training.delete`, `training.modules`, `training.task`, `training.todo`, `training.data`, `training.remind`.

**Gizli (kullanıcı kararı 23 Kasım 2026):** bayrak `parent_training` kapalıyken iki uygulamada gizli, sunucu eğitim hatırlatması göndermez (27.4).

**İlk kullanıcıya anlatım (ClinicApp, 11 Kasım 2026; veritabanı değişmedi):** Uygulama görevleri = ebeveynin evde tekrar tekrar uyguladığı beceri, her uygulayışta kayıt (Sıklık / Doğruluk / Süre); Hızlı yapılacaklar = bir kez yapılıp işaretlenen iş, ölçüm yok. İki sekmenin başında tek cümle + üç adım + dokununca formu dolduran üç örnek; "Anladım" ile tek satıra iner. Örnek aile Deniz'de uydurma bir eğitim (cihazda, sunucuya gitmez) ve tur.

## 24. Hedef davranışlar ve bildirilen olaylar (uygulandı 9 Kasım 2026; ortak `migrations/20261110110000_target_behaviors.sql`, `veritabani.md` 33, `durumlar.md` P22)

Kullanıcı isteği (9 Kasım 2026): rakibin "Target behaviors & reported incidents" ekranlarına sadık; mevcut "Davranış hedefi" (`clinic_goals`) ve "Davranış kaydı" (`abc_events`) ile **birleştirilmedi**.

| # | Kim | Adım | Veritabanı |
|---|---|---|---|
| 1 | [K] | Danışan › Davranışlar ve Olaylar › "+ Hedef davranış ekle": "Ebeveyn deneyimini önizle", Hedef davranış (zorunlu), Açıklama (aileden istenen), Stratejiler (liste, en çok 10), Durum (Başlangıç ölçümü · Durağan · İyileşiyor · Geriliyor · Ustalaştı), "Ebeveyn davranış kaydı" (açık), Kayıt türü (Sıklık sayısı · ABC · Süre) | `clinic_target_behaviors` |
| 1a | [S] → [P] | **7 Aralık 2026, kullanıcının TestFlight geri bildirimi "Moyo Mercek: G1"; `migrations/20261207200000_target_behavior_notify.sql`, uygulandı 8 Aralık 2026):** hedef davranış aileye **ilk kez görünür olduğunda** (ebeveyn kaydı açık, arşivli değil, paylaşım açık) ailenin bütün ebeveynlerine `target_behavior_added`: "Uzmanın <ad> için bir hedef davranış ekledi" · "Olay olduğunda Moyo'dan bildirebilirsin." Metinde davranışın adı yok (kilit ekranında görünür). 10 dakika içinde art arda eklenenler ebeveynin okumadığı bildirimde toplanır ("… için n hedef davranış ekledi"; yeni satır ve yeni push yok). Bir hedef için en çok bir kez: düzeltme, ebeveyn kaydını kapatıp açma, arşivden geri alma yeniden bildirmez; ebeveyn kaydı kapalı eklenen hedef kayıt açılınca bildirilir. **Moyo:** dokununca olay bildirme ekranı; `data.count` 1 ise `data.behavior_id` seçili (2. adımdan başlar), birden çoksa o paylaşımın (`data.link_id`) davranış listesi | `clinic_target_behaviors.family_notified_at` (yalnız sunucu yazar), tetikleyici `clinic_target_behaviors_notify_family` |
| 2 | [P] | Ben › Görevlerin › "Çocuğunun davranış olayını bildir" (Uzmanım › uzman › Günlük yapılacaklar'da da): (1) "Hangi davranış oldu?" hedefler + "Hiçbiri"; (2) türe göre: sıklık → olay tarihi + "Kaç kez oldu?"; ABC → olay tarihi + "Bu olaydan önce ne oldu?" + "Bu olaydan sonra ne oldu?"; süre → olay tarihi + "Ne kadar sürdü?"; "Hiçbiri" → "Ne oldu?" + tarih + önce/sonra + süre + sıklık; (3) "Hangi stratejiyi denedin?" (hedefin stratejileri + "Hiçbiri"; diğer olayda serbest metin) + "Çocuğun bu uygulamaya ne kadar iyi tepki verdi?" (1 Kötü … 5 Çok iyi) → Gönder → "Bu olayı kaydettiğin için teşekkürler" · "Başka bir olay bildir" / "Ana sayfaya dön" | `family_target_behaviors()`, `family_incident_report` |
| 3 | [K] | Yeni olay → paylaşımın uzmanlarına `behavior_incident` bildirimi. Telefona giden metin yalnız konuyu ve çocuğun adını söyler ("Yeni davranış kaydı: Nazlı", tek satır; Oguz'un kararı 30 Aralık 2026, canlıda aynı gün 11.27): davranışın adı, şiddeti ve ebeveynin adı kilit ekranına ve bildirim sağlayıcısına gitmez; aynı kural `abc_event` için de geçerli (`push-apns`, 27 Aralık 2026; Apple 4.5.4, `hukuk/00-olgular.md`). Uygulama içi listenin metni değişmez. Hedef kartı (açılır): durum çipi, "Başlangıç: <tarih>", olay tablosu türe göre (Tarih · Bildiren · Sayı / Öncül · Sonuç / Süre · Uygulanan strateji · Çocuğun tepkisi). Altta "Diğer bildirilen olaylar" (Tarih · Bildiren · Davranış · Öncül · Sonuç · Süre · Sıklık · Uygulanan strateji · Çocuğun tepkisi). "Dışa aktar" (CSV) | — |

**ParentApp (yapıldı 9 Kasım 2026, parent-app `claude/parentapp-two-features-bn9o8e`):** adım 2. Giriş satırı yalnız ebeveyn kaydı açık en az bir hedef davranış varsa (Ben › Görevlerin, Uzmanım › uzman › Bugün yapılacaklar; o uzmanın paylaşımlarıyla). Birden çok çocuk paylaşılmışsa 1. adımda çocuk seçilir. Olay tarihi gün + saat (ileri değil, en çok 30 gün geri; sunucudaki kuralla aynı). Mevcut "Davranış kaydı" (`abc_events`) satırı yanında ayrı durur. Olay (ParentApp): `incident.report` (`type`: `frequency` / `abc` / `duration` / `other`, `strategy`).

Kurallar: aile tabloya yazamaz, yalnız `family_incident_report`; olay zamanı ileri olamaz, en çok 30 gün geri; türe göre zorunlu alan; ebeveyn kaydı kapalı ya da arşivli hedefe olay bildirilmez ve aile onu görmez; başka aile / klinik görmez; paylaşım bitince kapanır. Tepki ebeveynin gözlemidir, puan değildir.

**Kayıt türü çoklu seçim (ÖNERİ, 23 Kasım 2026):** sıklık / ABC / süre birlikte seçilebilir; olay formu seçili her türü sorar (27.3).

**Paylaşım kaydı ya da klinik silinince ailede kalır (uygulandı 22 Kasım 2026, `migrations/20261120200000_family_keeps_records.sql`; kullanıcı kararı 20 Kasım 2026, hukuk kararı 3A; `veritabani.md` 33):** olaylar silinmez, `link_id` boşalır; hedef davranış (uzmanın kaydı) silinir, adı olayda `behavior_title` olarak kalır (uzman adı değiştirince olaylarda da güncellenir). Aile olaylarını okur (`behavior_incidents`, RLS kendi ailesi; görünen ad `behavior_title`, boşsa `other_behavior`), uzman tarafı okuyamaz; silinen paylaşıma yeni olay bildirilemez. Aile ya da çocuk silinince olaylar da silinir. **ParentApp:** bugün olay listesi yok; gösterilecekse "Bildirdiğin olaylar" (çocuk başına, salt okunur) `link_id` boş olanları "Önceki uzmanın" diye ayırır.

**Rapor Aşama 2 (`migrations/20261202110000_report_phase2.sql`, uygulandı 2 Aralık 2026; `veritabani.md` 48, `rapor.md` §7):**

| # | Kim | Adım | Veritabanı |
|---|---|---|---|
| 4 | [K] | Hedef davranış formu: "Yön" (Azaltılacak · Artırılacak; varsayılan Azaltılacak), "Tetikleyiciler" ve "Sonuçlar" listeleri (her biri en çok 10 kısa seçenek, "Diğer" yazılmaz, ebeveyne kendiliğinden sunulur) | `clinic_target_behaviors.direction`, `antecedent_options`, `consequence_options` (tabloya doğrudan) |
| 5 | [K] | Davranış grafiğinde ya da kartta "Müdahale başlat": gün, kısa ad (1–60), isteğe bağlı bağlı rutin adımı; strateji listesi değişince "Yeni bir dönem mi başlıyor?" sorusu (evet → `change` işareti). Düzelt / sil. Aile görmez | `clinic_behavior_phases` (tabloya doğrudan) |
| 6 | [P] | Olay formunda öncül ve sonuç: listede seçenek varsa çipler + "Diğer" (Diğer seçilince serbest metin); liste boşsa bugünkü serbest metin. Eski Moyo sürümü seçim göndermez, aynen çalışır | `family_incident_report(…, p_antecedent_choice, p_consequence_choice)`; listeler `family_target_behaviors()` |
| 7 | [P] | "Bugün olmadı": ebeveyn kaydı açık her hedef davranış için günün sonunda tek dokunuş (bugün ve son 7 gün, geri alınabilir); o gün olay bildirilirse işaret kendiliğinden kalkar | `family_behavior_none(p_link, p_behavior, p_day, p_on)`; okuma `behavior_none_days` (aile kendi satırları) |
| 8 | [K] | Rapor: müdahale çizgisi ve önce / sonra, tetikleyici / sonuç dağılımı, "bugün olmadı" işlem günü sayılır, yön `increase` ise artış olumlu | okuma: `clinic_behavior_phases`, `behavior_incidents.*_choice`, `behavior_none_days` |

Uygulama sırası: SQL canlıya → Moyo Mercek (4, 5, 8) ve Moyo (6, 7) aynı anda geliştirebilir; alan ya da işlev yoksa (eski sunucu) ekranlar gizlenir. Bayrak yok: yeni alanlar boşken eski davranış sürer.

**Moyo Mercek tarafı (4, 5, 8) geliştirildi (2 Aralık 2026; clinic-app dalında, ana dala kullanıcı onayıyla):** sütun ya da tablo yoksa form alanları, müdahale işaretleri ve raporun Aşama 2 parçaları görünmez. 5'te "Yeni bir dönem mi başlıyor?" formun içinde bir anahtar (kaydetmeden önce; açılırsa bugün `change` işareti, adı değiştirilebilir; bugün işaret varsa sorulmaz). İşaret kartta listelenir ("Müdahale başlat" kartta; grafikte değil). Raporun bölüm 4b'si ("Veri kiti") yalnız uzman görünümünde.

### 24.1 Hedef davranış öneri kütüphanesi (7 Aralık 2026)

Kullanıcı isteği: uzman hedef davranışı yazarken form öneri sunsun (gözlenebilir ad, yön, açıklama, strateji, kayıt türü, tetikleyici / sonuç); alışkanlık gibi görünen ad için rutin önerisi. Yapay zekâ yok, ağ yok.

- **Kütüphane:** `veri/hedef_davranis_kutuphanesi.json` (**sürüm 2, 62 kayıt, 14'ü alışkanlık**; 13 Aralık 2026'da sürüm 3: `themes`, `pair`, 24.2; 7 Aralık 2026 kalite denetimi, kullanıcı: "öneri sisteminin doğru ve optimal öneri içerikleriyle çalıştığından emin olalım"; sürüm 1 40 kayıttı). Kayıt: `kind` `behavior` ya da `habit`; ad, kökler (boşluklu kök bir öbektir: her parça ayrı sözcükte geçmeli), yön, kayıt türü ve gerekçesi, işlemsel tanım, 3–6 strateji (en çok 70 karakter), 4–6 tetikleyici ve sonuç (en çok 60 karakter, birbirinden farklı, "Diğer" yok); alışkanlıkta hazır adım arama kökleri. Güvenlik gerektiren kayıtlarda (vurma, ısırma, eşya fırlatma, eşyaya zarar, kendine zarar, elinden kaçma) ilk strateji güvenliği sağlamaktır; kendine zarar kaydında "görmezden gel" yoktur. Metinler özgün; istatistik, araştırma iddiası, tanı adı, ceza yok. Yazım yardımıdır, klinik yönerge değildir; **bir uzmanın gözden geçirmesini bekliyor**. Moyo Mercek kopyası `src/data/behaviorLibrary.json` (`node tools/sync-behavior-library.mjs <ortak>/veri/hedef_davranis_kutuphanesi.json`).
- **Eşleme cihazda** (`src/lib/behaviorSuggest.ts`): ad yazıldıktan 350 ms sonra sözcük başıyla kök eşleşmesi (güçlü kök +3, zayıf +1, öbekte ek parça başına +1; 3 aday, 4 ve üstü emin); "kazandırmak", "azaltmak", "alışkanlığı" gibi hedef sözcükleri ayıklanır. Türkçe harfsiz yazım tek yönde eşleşir ("agliyor" → "ağl"; "dışarı" "diş" kökünü bulmaz); 6+ harfli kökte tek harf yazım hatası düşük puanla sayılır, tek başına öneri çıkarmaz. **Eşitlikte öneri yok:** en iyi iki aday aynı puandaysa ve emin eşiğinin altındaysa öneri verilmez (iki davranışlı ad, tanı adı gibi). Rutin önerisi yalnız artırılacak hedefte ("… alışkanlığını bırakmak" azaltılacak davranıştır). Ölçüm (uzmanın yazabileceği 66 ifadelik, ayar yapılmadan ölçülen küme): önerilerin yaklaşık %92'si doğru kayıt, ifadelerin yaklaşık %79'unda doğru kayıt önerildi, öneri verilmemesi gereken ifadelerin hepsi boş kaldı; önceki sürümde aynı kümede %70 / %56 / %67. Yazılan ad ve öneriler sunucuya gönderilmez; yalnız uzman kaydederse bugünkü gibi hedef davranış olarak yazılır.
- **Form (adım 1):** öneriler ilgili alanın altında, "Öneri" etiketli kutuda; "Kullan" / "Ekle" ile gelir, hiçbiri kendiliğinden uygulanmaz. Yön ve kayıt türünde "önerilen" rozeti (seçim değişmez).
- **Alışkanlıkta rutin önerisi standart akıştan (kullanıcı kararı 7 Aralık 2026 ikinci tur: "öneriyi oradan göndermesin; önerdiği rutinler seçilmiş gelecek şekilde mevcuttaki rutin öner sayfasına açsın; standardize adımlarımızı farklılaştırmayalım"):** "Rutin önerisi hazırla" formdan göndermez; bugünkü **Aileye öner** penceresini (5.4; hazır rutinler, Rutinlerim, tek adım) alttan açar ve kütüphanenin önerdiği adımlar (hazır adım kataloğundan, `veri/gorev_sablonlari.json`, çocuğun yaş grubuna uyan en çok 4 adım) rutin penceresinde **seçili** gelir; saat, tekrar ve not adımları standart akışınkidir, gönderim o pencerenin "Rutini öner" düğmesiyle (`clinic_task_suggestions`; veritabanı değişmedi). Ailede aynı adlı adım ya da bekleyen öneri varsa o adım seçili gelmez. Örnek ailede gönderilmez.
- **Önerilerin hedef davranışla hizası (aynı karar):** formda bir öneriden alınanlar (ad, açıklama, stratejiler, tetikleyici / sonuç seçenekleri) hangi kütüphane kaydından geldiğiyle birlikte izlenir. Uzman adı değiştirir ve eşleşen kayıt değişirse (ya da eşleşme kalmazsa) küçük bir onay penceresi çıkar: "Hedef davranış değişti · Önceki öneriden eklenenler duruyor: {özet}. Kaldırılsın mı?" → **Kaldır** (yalnız öneriden gelen ve uzmanın değiştirmediği metinler alanlardan çıkar; uzmanın kendi yazdıkları kalır) / **Kalsın**. Sonra yeni ad için öneriler aynı düzenle sunulur. Aynı ad değişikliği için bir kez sorulur.
- **Dönem ↔ rutin adımları (kullanıcı kararı 7 Aralık 2026 üçüncü tur; ikinci turdaki "seçim kipi" kalktı):** Davranışlar ve Olaylar › Dönemler › "+ Yeni dönem" penceresinde **"+ Adım bağla"** yalnız **ailede ekli adımları** listeler (rutin rutin gruplu; rutin başlığındaki kutu rutinin bütün adımlarını seçer) ve **birden çok adım** seçilebilir (en çok 12 = en büyük rutin). Seçilenler pencerede "Bağlı adımlar" altında durur (× ile çıkarılır); **Kaydet** dönemi adımlarıyla yazar. Bu pencereden yeni rutin önerilmez ve aileye hiçbir şey gönderilmez (kullanıcı: "yeni seçilen rutin ilgili hedef davranışla eşleşemeyecekse şimdilik kaldıralım"): henüz ailede olmayan bir adımın kaydı olmadığı için raporda karşılaştırılacak günü de yoktur. Yeni rutin Ev Rutinleri › Aileye öner'den ya da hedef davranış formundaki alışkanlık önerisinden gider; aile ekleyince döneme buradan bağlanır. **Sunucu:** `clinic_behavior_phases.task_ids` (`migrations/20261207100000_phase_task_ids.sql`, uygulandı 7 Aralık 2026; `veritabani.md` 44). Sütunu olmayan sunucuda Mercek tek adım seçtirir ("Birden çok adım için veritabanı güncellemesi bekleniyor"); birden çok adım sessizce düşürülmez. Rapor: "Rutinle aynı gün" (R15) her bağlı adım için ayrı hesaplanır (`rapor.md` §3.2 Ayrıntı 8). Olay `behavior.phase_link {steps}`.
- **Olaylar (9):** `behavior.suggest {key, score, habit}` (pencere başına anahtar başına bir kez), `behavior.suggest_apply {field: name | description | strategy | strategies | antecedents | consequences}`, `behavior.suggest_routine {n}`, `behavior.suggest_realign {action, n}`, `behavior.phase_link {routines, linked}`.

### 24.2 Öneri motoru ve Bulgu / Öneri kanıt düzeyi (13 Aralık 2026)

Kullanıcı isteği: hedef davranış ve rutin / adım önerileri geçmiş veriyle ve hedeflerle optimize edilsin, kendini kanıtlamış kaynaklarla; aynı ilkeler raporların Bulgu ve Öneri mekanizmasına da uygulansın. Araştırma ve karar notu: clinic-app `docs/arastirma/oneri-motoru-2026-12.md`. Kullanıcının önerdiği MCP + vektör veritabanı + DPO mimarisi bu ölçekte ve sağlık verisinde orantısız bulundu; yerine cihazda, kurallı, açıklanabilir sıralama ve kabul kaydı. **Veritabanı değişmedi; hiçbir danışan verisi yeni bir servise gitmez.**

- **Kütüphane sürüm 3** (`veri/hedef_davranis_kutuphanesi.json`): isteğe bağlı `themes` (kaydın ilişkili olduğu hazır rutin konuları, `hazir_rutinler.json` `theme`) ve `pair` (azaltılacak davranışın yerine öğretilebilecek artırılacak davranış kayıtları). Klinik içerik; uzman gözden geçirmesi bekliyor.
- **İlkeler:** bir yerde en çok 3 öneri, aynı kaynaktan en çok 2; eşiğin altında öneri yok; her öneride tek satır neden (sayı ve kaynakla); hiçbiri kendiliğinden uygulanmaz; var olan, bekleyen, ailenin 60 gün içinde eklemediği ve uzmanın gizlediği (bu cihazda 90 gün) öneri gelmez.
- **Hedef davranış** (Moyo Mercek › Davranışlar ve Olaylar › Hedef davranışlar'ın başında "Önerilen"): (a) ailenin hedefe bağlamadan bildirdiği olaylar (`behavior_incidents.behavior_id` boş, `other_behavior`) ve hedefsiz eski davranış kayıtları (`abc_events`), son 8 haftada kütüphane eşleşmesinde en az 2 ayrı gün, eşleşmeyen ad için 3 gün; (b) azaltılacak etkin hedefin `pair` karşı davranışı. "Ekle" formu ad ve yönle açar.
- **Rutin ve adım** (Aileye öner sayfasının başında): etkin hedefin `themes` konusundaki, çocuğun yaşına uyan hazır rutin (ailede olmayan en az 2 adımı varsa); hedef alışkanlığın adımları (`routine.find`); son 14 günde en az 5 kez planlı ve onayı %40'ın altında kalan adım için aynı becerinin daha kolay adımı. Hiç adımı ve rutine bağlanacak hedefi olmayan aileye başlangıç için sabah / akşam rutini.
- **Bulgu / Öneri:** rapor R2 / R2a olumlu bulgusuna kanıt düzeyi (muhafazakâr çift ölçüt; `rapor.md` R tablosu "Kanıt düzeyi"); hedef davranış kartının hapı ve seans hazırlığının Bak satırında iki eşit dönemin olay sayısı farkı iki Poisson oranının koşullu kesin testinden (p ≥ ,05 ise yön yok) geçer.
- **Olaylar (9):** `rec.show {surface: behavior | plan, keys, sources, n}`, `rec.open {surface, key, source, rank}`, `rec.hide {surface, key, source, rank}`, `rec.accept {surface, key, n | same}`; `behavior.add_open {from: 'rec'}`.
- **Sonraki aşama (karar bekliyor):** gizlemenin cihazlar arası eşitlenmesi ve uzmanın öteki danışanlarındaki geçmişinden öneri (sunucu okuması); `rec.*` biriktikçe kaynak / sıra başına kabul oranıyla ağırlık ayarı. Dil modeli ve ince ayar ancak öneri metni üretmek gerekirse ve KVKK kararından sonra.

## 25. Bildirim ve e-posta sistemi (ÖNERİ, 17–18 Kasım 2026; kullanıcı isteği "kişiselleştirilmiş bildirim sistemi kur, rahatsız etmesin, benchmark al"; karar bekleyen maddeler aşağıda; SQL yazılmadı)

> **27 Aralık 2026: Moyo Mercek'te cihazda planlanan hatırlatmalar (aşama 1) kalktı;** yalnız sunucu motoru, yalnız `invite_none` ve `invite_expiring`, bayrak `nudges_server_clinic` (kapalı).

Belge (benchmark, iki ürünün mesaj tabloları, sınırlar, hukuk, plan): https://claude.ai/artifact/HxWKqZ6dG8k3wF9jNjfeda · kaynaklı tam rapor `clinic-app/docs/arastirma/bildirim-benchmark.md`.

**İlke:** sayı değil isabet. Bir kişiye gidecek her mesaj tek karar adımından geçer; kişinin kendi kullanımına göre zamanlanır; işe yaramıyorsa durur; kampanya ayrı izne bağlıdır.

**Mesaj türleri (öncelik sırasıyla):** `T` hesap ve ödeme · `H` bir insanın yaptığı (uzman modül atadı, ebeveyn tamamladı, davet kabul edildi) · `O` kişinin kendi bekleyen işi (onay bekleyen adımlar, incelenecek kayıtlar, özet) · `L` hatırlatma ve ipucu · `M` kampanya. Aynı konuda üst türden mesaj gittiyse alt tür 48 saat düşer.

**Önerilen sınırlar (kullanıcı onayı bekliyor):**

| | Moyo Ebeveyn (app `parent`) | Moyo Mercek (app `clinic`) |
|---|---|---|
| Bildirim, `T` dışında | günde en çok 4 | günde en çok 4, yalnız hafta içi |
| `O` onay / aile kayıtları | günde 2, toplu (aynı konu tek bildirim; yenisi eskisinin yerine geçer) | günde 3, toplu |
| `L` | günde 1, haftada 3 | haftada 2 |
| `M` (yalnız ayrı izinle) | haftada 1, ayda 2 | haftada 1, ayda 2 |
| Sessiz saat (Türkiye saati; cihazın saat dilimi varsa o) | 21:00–08:00 | hafta içi 08:30–19:00 dışı ve hafta sonu |

**Durma:** üç `L` karşılıksız → 14 gün ara; 7 gün oturum yok → tek "hatırlatmaları durduruyoruz" mesajı; uzmanın atadığı açılmamış modül için en çok 1 bildirim + 1 e-posta.

**Kararlaşan (kullanıcı, 18 Kasım 2026):** deneme bitiş hatırlatması iyi özellik: iki üründe de bitmeden **3 gün önce** tek, tarafsız hatırlatma; satın alma ekranı bunu takvimle söyler ("bugün ödeme yok · 3 gün kala hatırlatırız · şu tarihte yenilenir"), ekrandaki gün sayıları ve tarihler birbirini tutar.

**Kararlaşan (kullanıcı, 20 Kasım 2026, bildirim sınırı 5a; uygulandı 22 Kasım 2026, `migrations/20261120210000_parent_notification_prefs.sql` + `test_parent_notification_prefs.sql`; şema `veritabani.md` 34):** Moyo Ebeveyn'de günde bir bildirimi geçmemeye çalışılır. Sistem her bildirimi üretir, ebeveyn uygulama içinden ayarlar; ayar ebeveyn başınadır (aynı ailedeki iki ebeveyn ayrı seçer) ve yalnız telefona giden anlık bildirimi etkiler, uygulama içi liste ve rozet aynı kalır.

| Anahtar | Ne | Varsayılan |
|---|---|---|
| `step_done` | Çocuk oyunda bir adımı işaretleyince ("Yaptım" `task_done`, "Yapamam" `task_declined`) her seferinde anlık bildirim (rutin adımında tek tek değil, aşağıdaki yeni kural) | **açık** (26 Aralık 2026'dan beri, `20261225230000`; önce kapalıydı) |
| `day_complete` | Çocuğun bugün planlı bütün adımları işaretlenince (son adımla, onay beklemeden) tek bildirim `day_complete`: "<ad> bugünün adımlarını tamamladı" · "Onayını bekleyen n adım var." (hepsi onaylıysa metin boş); çocuk başına günde en çok bir; geri alıp yeniden işaretlemek, sonradan eklenen adım ya da onay ikinci kez göndermez; "Yapamam" denen adım varsa o gün gitmez; dünün geç işareti göndermez | **açık** |

> `day_complete` ve "Yapamam": **19 Aralık 2026 (`migrations/20261219100000_day_complete_declined.sql`, uygulandı; kullanıcı 21 Aralık 2026 bildirdi):** "Yapamam" (`declined`) da yanıt sayılır; çocuk günün her adımına Yaptım ya da Yapamam dediyse gün biter. Yapamam varsa başlık "<ad> bugünün adımlarını bitirdi", gövdeye "n adımı yapamadı." eklenir, `data.declined`. Hepsi Yapamam ise başlık "<ad> bugün adımlarını yapamadı", gövde "n adımı yapamadı." (adım başı `task_declined` varsayılanda yalnız uygulama içi; telefona giden bu özet).

> **Adım ve rutin bildirimleri: yeni kural (Oguz, 25 Aralık 2026: "bu limitlemeyi kaldıralım … rutindeki adımlar tamamlanınca tek bildirim halinde gitsin"; `migrations/20261225230000_routine_notifications.sql`, uygulandı 26 Aralık 2026; test `test_routine_notifications.sql`).** 20 Kasım'daki "günde bir bildirimi geçmeme" hedefi çocuğun adımları için kalktı. Ebeveynin telefonuna:
> 1. **Rutin dışındaki adım:** çocuk işaretleyince hemen (`task_done` / `task_declined`).
> 2. **Rutin adımı:** tek tek gitmez, yalnız uygulama içi listede (`data.routine_id`). Rutinin o günkü adımlarının hepsi yanıtlanınca (Yaptım ya da Yapamam) **tek** `routine_done`: "<ad> rutini tamamladı: <rutin>" (Yapamam varsa "rutini bitirdi", hepsi Yapamam ise "rutini yapamadı") · "Onayını bekleyen n adım var. m adımı yapamadı." Çocuk, rutin ve gün başına bir; geri alıp yeniden işaretlemek ikinciyi üretmez.
> 3. **Yarım kalan rutin:** çocuk başladı ama bütün adımları yanıtlamadıysa akşam **tek** `routine_left` (bütün yarım rutinler bir arada): "<ad> için yarım kalan rutin: <rutin>" · "3 adım yapıldı, 2 adım yanıtsız. Onayını bekleyen 3 adım var." 21.30'dan sonra ve çocuk 20 dakikadır işaret koymuyorsa; en geç 22.30 (`routine_left_run`, `pg_cron` `routine-left`, 10 dakikada bir). Hiç başlanmamış rutin için gitmez. Sonradan bitirirse 2. madde yine gider.
> 4. **Günün son işareti:** telefona yalnız `day_complete` gider; aynı işaretin adım ve rutin bildirimi listede kalır. "Bir daha denedi" (`retry_done`) eskisi gibi. "Geri al" (`task_undone`) yalnız listede.
> 5. **Ayar:** 1–3 `step_done` anahtarında ("Adım ve rutin bildirimleri"), varsayılan **açık** oldu; kayıtlı tercihler öneri ilk uygulanınca bir kez açılır. Sel koruması: çocuğun adım haberleri saatte 30.
> 6. **Moyo:** `routine_done` ve `routine_left` dokununca onay bekleyen varsa İnceleme, yoksa o günün adımları. Rutinin bekleyen adımları karara bağlanınca bildirim kendiliğinden okunur. Eski sürümde bildirim gelir, dokununca liste açılır.

> **Ebeveynin seçimi: rutinler ve tek adımlar ayrı ayrı (Oguz, 26 Aralık 2026: "ebeveyn bunları kendi tercihine göre ayarlayabilsin"; `migrations/20261226120000_notification_modes.sql`, uygulandı 26 Aralık 2026; test `test_notification_modes.sql`).** Varsayılan yukarıdaki düzen. Ebeveyn başına iki seçim (`routine_mode`, `step_mode`), her biri:
> - `each` "Her rutin bitince" / "Hemen" (varsayılan): 1–3. maddeler.
> - `day` "Günde tek bildirim": çocuk günün bütün adımlarını yanıtlayınca `day_complete`. Yanıtsız adım kalırsa akşam (3. maddedeki saatler) yine `day_complete`, `data.unanswered` ile: "<ad> için günün özeti" · "8 adım yapıldı, 1 adım yapılamadı, 2 adım yanıtsız. Onayını bekleyen 8 adım var." Yalnız `day` seçilen grubun adımları sayılır; rutinler `each` iken yarım kalan rutinler de bu özete girer (akşam ikinci bildirim yok). Çocuk ve gün başına telefona bir kez: özetten sonra biten gün yalnız listede. Çocuk hiç işaretlemediyse gitmez; dünün geç işareti yalnız listede.
> - `off` "Kapalı": yalnız uygulama içi listede.
>
> Birinde `day` seçiliyken gün özeti `day_complete` anahtarı kapalı olsa da gider (Moyo'da anahtar açık ve kilitli görünür). "Bir daha denedi" kendi anahtarına bağlı kalır. Yazma `parent_notification_mode_set(anahtar, seçim)`; `parent_notification_prefs()` iki alanı da döndürür. Eski sürümün `step_done` anahtarı: kapatmak ikisini `off`, açmak `off` olanları `each` yapar. **Moyo:** Bildirim ayarları'nda iki seçim kartı; alanlar gelmezse eski tek anahtar.

Yer: **Moyo Ebeveyn › Ayarlar › Bildirimler** (bugün Aile › Hesap › Bildirimler bildirim listesini açar; iki anahtar o ekranda ya da onun ayar sayfasında). Okuma `parent_notification_prefs()`, yazma `parent_notification_prefs_set(anahtar, açık)`; `day_complete` bildirimine dokununca İnceleme açılır (`task_done` gibi). Öteki türler (haftalık hedef, posta, ödül isteği, uzman, üyelik) bu ayardan etkilenmez; sınırları yukarıdaki öneride. Başlıkta çocuğun adı var (`task_done` ile aynı; `hukuk/00` "Bildirim metinleri"); aşağıdaki N.2 kuralı bütün türlere uygulanırsa bu başlık da değişir.

**Kurallar (hukuk_notlari N):** bildirim metninde çocuk adı, ebeveyn adı ve davranış ayrıntısı yok; kampanya izni ayrı anahtar, varsayılanı kapalı, hizmetin koşulu değil; pazarlama mesajı yalnız hesap ve üyelik durumuna göre kişiselleştirilir (çocuğun rutinine, davranış kaydına, uzman içeriğine göre asla); her hesap dışı e-postada tür bazında tek tıkla çıkış.

**Aşamalar:** (1) uygulama içi, sunucu değişmeden: izin açıklaması yerinde (ilk rutin / ilk davet), Ayarlar'da hatırlatma anahtarı, cihazda planlanan `L` hatırlatmaları; uzaktan ayar bayrağı `lifecycle_nudges` (yoksa kapalı). **Moyo Mercek'te yapıldı (18 Kasım 2026; oturum dalında ve önizlemede, ana dala ve TestFlight'a alınmadı; gerçek cihazda denenmedi):** izin açıklaması davet gönderildikten sonra, Ayarlar › Bildirimler anahtarı, cihazda planlanan beş hatırlatma (ilk davet, süresi dolan davet, ilk eğitim, taslakta bekleyen eğitim, deneme bitişinden 3 gün önce); hafta içi 08:30–19:00, günde en çok bir, kayan 7 günde en çok iki hatırlatma, uygulamanın açıldığı gün hatırlatma yok; son üç hatırlatma açılmaz ve amaçları da 24 saat içinde gerçekleşmezse 14 gün ara; deneme bitişi hatırlatması bu sınırların dışında, tek sefer (hafta sonuna denk gelirse önceki cuma, gün sayısı gerçek farkla yazılır); uzmanların sabit %10'u karşılaştırma grubu (deneme bitişi dışında hatırlatma almaz, olay `nudge.holdout`; ölçüm içindir, kullanıcı isterse kaldırılır); metinde çocuk / ebeveyn adı yok. Sunucu olmadığı için uygulama yeniden açılmadan durum değişirse (ör. davet o arada kabul edildi) planlı hatırlatma yine düşer; bu, aşama 2'de kapanır. (2) Sunucu: tür anahtarları ve kampanya izni tablosu, gönderim kaydı, toplama, sessiz saat, özetler, e-posta → bu bölüm o zaman sözleşmeye çevrilir (`veritabani.md`, `proposed/` + test). (3) Deneme takvimi ve deneme / ödeme e-postaları. (4) Kampanya, geri kazanım, kontrol grubu, panel ölçümü (avukat yanıtından sonra).

### Sunucu motoru (aşama 2; uygulandı 22 Kasım 2026, `migrations/20261120230000_nudge_engine.sql` + `test_nudge_engine.sql`, 20 Kasım 2026; şema `veritabani.md` 36, panel `admin.md` "Otomatik bildirim motoru")

**İlke:** kararı tek sunucu adımı verir (`nudge_run()`): kişinin huni adımına (`admin_funnel` ile aynı adım tanımları) ve son davranışına göre kural seçer, sınırları uygular, gönderir ya da neden göndermediğini yazar (`nudge_log`). Metinler sabittir (yer tutucu yok): çocuk adı, ebeveyn adı, davranış ayrıntısı, indirim / kampanya, çocuğa doğrudan çağrı, sağlık iddiası yok (`hukuk_notlari` N). Bayrak `nudges_server` (ürüne özel `nudges_server_parent` / `nudges_server_clinic`), varsayılan **kapalı**; kapalıyken hiçbir şey yapmaz.

| Kural (`nudge_rules.key`) | Ürün | Tetik | Hedef (72 sa) | Tür | Metin (başlık "Moyo" / "Moyo Mercek") | `data.nudge` |
|---|---|---|---|---|---|---|
| `parent_child_none` | Moyo | kayıt oldu, çocuk yok, 24 sa | `child_added` | ipucu | Moyo'yu kurmanın ilk adımı çocuğunu eklemek. Adı ve yaş grubu yeterli. | `child_none` |
| `parent_game_link_1` / `_2` | Moyo | çocuk eklendi, Moyo Oyun bağlanmadı, 24 sa / 72 sa | `game_linked` | ipucu | Çocuğunun tabletinde Moyo Oyun'u açıp giriş kodunu yazdığında rutinler oyunda görünür. / Moyo Oyun henüz bağlanmadı. Moyo'dan yeni bir giriş kodu alabilirsin; kod 15 dakika geçerli. | `game_link` |
| `parent_routine_none` | Moyo | oyun bağlandı, rutin / adım yok, 24 sa | `first_routine` | ipucu | Moyo Oyun bağlandı. Hazır rutinlerden birini seçip adımlarını düzenleyerek başlayabilirsin. | `routine_none` |
| `parent_done_none` | Moyo | rutin var + oyun bağlı, ilk "Yaptım" yok, 48 sa | `first_done` | ipucu | Rutin hazır. Çocuğun bir adımı oyunda işaretlediğinde onayın için burada görünür. | `done_none` |
| `parent_review_waiting` | Moyo | onay bekleyen "Yaptım" 24 saattir bekliyor (en eski bekleyen başına bir kez; o işaretten sonra telefona `task_done` / `day_complete` gittiyse atlanır, en çok 7 gün geriye) | ilk onay (`review`) | ipucu | Onayını bekleyen adımlar var. İnceleme ekranından birkaç dakikada bakabilirsin. | `review_waiting` |
| `parent_trial_ending` | Moyo | deneme bitişinden 3 gün önce (Türkiye günü), 10:00'dan sonra; abone ve ücretli kliniğe bağlı aile almaz | `paid` | hesap | Ücretsiz denemen 3 gün sonra bitiyor. Kendiliğinden ücret alınmaz; planları Moyo'da görebilirsin. | `trial_ending` |
| `parent_inactive_7d` | Moyo | rutini / adımı olan aileden kimse 7 gündür açmadı (son görülme dönemi başına bir kez) | uygulamayı açtı (`active`) | ipucu | Bir haftadır Moyo'yu açmadın. Rutinleri ve bu haftanın adımlarını tek ekranda görebilirsin. | `inactive` |
| `clinic_trial_ending` | Moyo Mercek | kendi açtığı alanın denemesi: bitişten 3 gün önce, hafta sonuysa önceki cuma, 10:00'dan sonra; mağaza üyeliği yok | `paid` | hesap | Denemen birkaç gün içinde bitiyor. Paketleri iPhone ya da iPad'deki uygulamadan görebilirsin. | `trial_ending` |
| `clinic_invite_expiring` | Moyo Mercek | açık aile davetinin süresi 24 saat içinde doluyor (en geç 2 saat kala; davet başına bir kez) | davet bağlandı / kullanıldı / yeniden gönderildi ya da yeni davet | ipucu | Gönderdiğin bir davetin süresi dolmak üzere. İstersen yeniden gönderebilirsin. | `invite_expiring` (+ `code`) |
| `clinic_training_none` | Moyo Mercek | aile bağlanalı 48 sa, hiç eğitim yok (paylaşım başına bir kez; sorumlu uzman, yoksa kliniği açan) | o aileye eğitim | ipucu | Yeni bir aile bağlandı. İlk eğitimi oluşturmak ister misin? | `training_none` (+ `link_id`) |
| `clinic_training_draft` | Moyo Mercek | eğitim 72 saattir taslakta (eğitim başına bir kez) | eğitim Etkin | ipucu | Taslakta bekleyen bir eğitimin var. Etkin yaptığında ebeveyn görmeye başlar. | `training_draft` (+ `link_id`, `training_id`) |
| `clinic_invite_none_1` / `_2` | Moyo Mercek | kayıttan 24 sa / 5. gün, hiç davet ve paylaşım yok (kayıttan 30 gün içinde) | `first_invite` | ipucu | İlk aileni davet etmeye hazır mısın? Ebeveynin e-postasını yazman yeterli; daveti biz göndeririz. | `invite_none` |

Bayatlık: adım kuralları durumun başlamasından en çok 14 gün sonra (Mercek ilk davet 30 gün, eğitim 14 gün + bekleme) gönderilmez; bayrak açılınca eski hesaplara bildirim yağmaz. Ailede bildirimi aileyi açan ebeveyn alır (yoksa ailedeki ilk ebeveyn).

**Sınırlar (kullanıcı kararları 20 Kasım 2026; Türkiye saati, `Europe/Istanbul`):**
- Sessiz saat: Moyo 21:00–08:00 yok; Moyo Mercek yalnız hafta içi 08:30–19:00. Bütün motor bildirimleri (hesap bilgisi dahil).
- İpucu (tür `tip`): günde en çok 1 (Moyo'da o gün telefona başka bir bildirim gittiyse de yok: "günde 1 anlık bildirim hedefi"), kayan 7 günde en çok 2, o gün uygulama açıldıysa yok (`user_activity.last_seen_at`), son 3 ipucuna dokunulmadı ve 24 saatte hedefe de geçilmediyse en sonuncusundan 14 gün ara (`nudge_pauses`; aradan önceki üçü yeniden sayılmaz).
- Karşılaştırma grubu (holdout): kimliğin 32 bit FNV-1a özeti % 10 = 0 olan kişiler ipucu almaz, yalnız `holdout` kaydı yazılır (gönderilmiş gibi sınırlara sayılır, dönüşümü ölçülür). Özet Moyo Mercek'in cihaz içi `inHoldout`'u ile aynıdır: uzman sunucu motoruna geçince grubu değişmez.
- Hesap bilgisi (tür `account`: deneme bitişi): sınırların, tercihin, "bugün açtı" kuralının ve karşılaştırma grubunun dışında (Mercek cihaz içi kuralıyla aynı); yalnız sessiz saate ve kendi saatine (10:00) uyar; o gün ipucu gitmez.
- Tercih: Moyo › Ayarlar › Bildirimler › "Hatırlatmalar ve ipuçları" = `parent_notification_prefs_set('tips', açık)`; Moyo Mercek › Ayarlar › Bildirimler aynı adlı anahtar = `clinician_notification_prefs_set('tips', açık)` (cihazdaki anahtar değişince sunucuya da yazar). İkisi de varsayılan açık. Kapalıyken `skipped_pref`.
- Hesap ve güvenlik mesajları (şifre, üyelik, KVKK, ekip bildirimleri …) motorun dışındadır, bu sınırlara girmez.

**Gönderim ve açma:** `notifications` satırı (`kind = 'nudge'`, `app` ürün, başlık / metin kuralın sabit metni, `data` = `{nudge, rule, ref, id}` + `code` / `link_id` / `training_id`) → mevcut push yolu (`notifications_push` → `push-apns` / Expo; `notifications.push`). Moyo Mercek'te `data.nudge` cihaz içi türlerle aynı ve `data.id` cihaz kimliği biçiminde (`nudge.<tür>.<ref>`): ClinicApp'in bugünkü `kind === 'nudge'` dokunma yolu ilgili yeri açar (davet türleri davet penceresi, eğitim türleri o danışanın Ebeveyn Eğitimi, deneme üyelik ekranı); `code` / `link_id` olduğu için çalışma alanı (`clinic_id`) kendiliğinden eklenir. **ParentApp penceresi:** `nudge` türünü bildirim listesinde ve dokunmada açar: `child_none` → çocuk ekle, `game_link` → oyunu bağla (giriş kodu), `routine_none` → hazır rutinler, `done_none` → Rutinler, `review_waiting` → İnceleme, `trial_ending` → Üyelik, `inactive` → ana sayfa. (Yazıldı 21 Kasım 2026, parent-app#37; bilinmeyen tür ana sayfayı açar. Ayarlar: Bildirimler listesinin dişlisi ve Aile › Hesap › "Bildirim ayarları"; anahtar adları `hukuk/50` §14.1: "Adım bildirimleri" `step_done`, "Günün özeti" `day_complete`, "Hatırlatmalar ve ipuçları" `tips`; telefon izni kapalıysa bant + "Ayarları aç"; "Kampanya ve yenilikler" anahtarı sunucuda izin kaydı ve İYS olmadan eklenmedi.)

**Ölçüm:** okundu işareti (`notifications.read_at`; tetikleyici) → `nudge_log.opened_at` (liste açılınca hepsi okundu sayıldığı için "açıldı" iyimserdir; iş bitince kendiliğinden kapanan bildirim açılmış sayılmaz, `20261228192000`); `nudge_run` her çalışmada son 72 saatin gönderim ve karşılaştırma kayıtları için hedefe geçişi yazar (`converted_at`). Panel `admin_nudge_stats`: fark (`lift_pct`) yüzde puanıdır.

**Zamanlama:** pg_cron açıksa öneri işi kendisi kurar (`nudge-run`, `7,22,37,52 * * * *`; eklentiyi açmaz). Açık değilse: Edge Function (service role ile `rpc('nudge_run')`; gövde yok, yanıt özet) + dış zamanlayıcı (ör. GitHub Actions her 15 dakikada, `saglik.yml` gibi; anahtar Secrets'ta). İki çalışma üst üste binmez (danışma kilidi), aynı kural + kişi + ref ikinci kez gönderilmez.

**Moyo Mercek cihaz içi aşama 1 ile ilişki:** aynı kurallar ve sınırlar. Sunucu bayrağı açılınca (`client_config('clinic').flags`: `nudges_server_clinic`, tanımlı değilse `nudges_server`) ClinicApp cihaz içi planlamayı (`lifecycle_nudges`) kapatmalı ve planlı yerel hatırlatmaları silmeli, yoksa uzman iki kez alır (**Moyo Mercek penceresinin işi**). Fark: sunucu "süresi dolan davet" metninde yarın / bugün demez; deneme metninde gün sayısı yok (cuma kayması yüzünden).

## 26. İptal anında geri kazanım (ÖNERİ, 17–18 Kasım 2026; kullanıcı isteği "iptal etmeye çalışana özel teklif sun, benchmark al"; fiyat ve teklif derinliği kararı bekliyor)

> **27 Aralık 2026: Moyo Mercek uygulamasından kodu çıktı** (clinic-app etiket `arsiv/kapali-ozellikler-2026-12`); sunucudaki tablo, işlev ve kayıtlar durur. "Aboneliği yönet" doğrudan mağazanın sayfasını açar.

Belge: https://claude.ai/artifact/SyThEGYqrGKSf3bgHUzz6U · kaynaklı tam rapor `clinic-app/docs/arastirma/iptal-benchmark.md`.

**Çerçeve:** iptali Apple yapar; uygulama iptal edemez, engelleyemez. Üç yerde söz alınır: (a) uygulamada, Apple'ın sayfasından önce ("Aboneliği yönet" → plan özeti, atlanabilir neden sorusu, nedene uyan tek seçenek, her ekranda görünür "Aboneliği iptal et" → `Purchases.showManageSubscriptions()`); (b) Apple'ın "İptali onayla" sayfasında (App Store Connect › Retention Messaging; metinde fiyat geçmez; kod yok); (c) yenileme kapandıktan sonra (kart, bitişe 3 gün kala bilgi, +7 / +30 / +90 gün; teklif taşıyan bildirim ve e-posta yalnız kampanya izniyle).

**Nedene göre:** pahalı → aylıkta süreli indirim, yıllıkta yenileme hatırlatması ve aylığa geçiş · az kullanım / ara verme → 1 ay ücretsiz (App Store'da ara verme yok) · Mercek'te az danışan / ekip küçüldü → Klinik → Bireysel · sorun / eksik özellik → destek, teklif yok · ihtiyaç kalmadı / yanlışlıkla → teklif yok.

**Değişmez kurallar:** iptal düğmesi her ekranda, öteki ikincil düğmeyle aynı boy ve kontrastta; ziyaret başına tek teklif; geri sayım, uydurma kıtlık, "emin misin" döngüsü yok; indirim geçen her yerde indirimli fiyat + süre + sonraki fiyat + kendiliğinden yenilenme; teklif mağazadan okunur; Mercek'te yalnız sahip görür.

**Aşamalar:** (0) kullanıcı, kod yok: ödeme ek süresi 16 gün + yalnız metinli iptal sayfası mesajı. (1) Uygulama: yönetim ekranı, neden sorusu, plan değiştirme, iptal sonrası kart, ödeme bandı; neden ve adımlar şimdilik kullanım kaydıyla (`membership.cancel_*`), yeni tablo yok; bayrak `cancel_flow` (yoksa kapalı). **Moyo Mercek'te yapıldı (18 Kasım 2026; oturum dalında ve önizlemede, ana dala ve TestFlight'a alınmadı; gerçek cihazda denenmedi):** "Aboneliği yönet" penceresi (üyelik özeti → isteğe bağlı neden sorusu → nedene uyan tek seçenek → Apple'ın abonelik sayfası), iptal edilmiş üyelik kartı ("Yeniden başlat"), ödeme sorunu bandı. İndirim / ücretsiz ay yok; iptal düğmesi her ekranda öteki ikincil düğmeyle aynı görünümde, soru atlanabilir, geri sayım ve onay döngüsü yok. (2) Teklifler (fiyat kararı + App Store Connect) ve %10 kontrol grubu; sunucuda teklif geçmişi ve "bu aboneye şimdi ne sunulabilir" → o zaman sözleşmeye çevrilir. (3) Geri kazanım teklifleri ve zamanlı mesajlar (bölüm 25'in 2. aşamasına bağlı).

## 27. Moyo Mercek 23 Kasım güncellemeleri (`migrations/20261123100000_mercek_updates.sql`, uygulandı 23 Kasım 2026; `veritabani.md` 40, `durumlar.md` P18 / P22 / P23, `admin.md` bayrak `parent_training`, hukuk `hukuk_notlari.md` S)

Kullanıcı kararları (23 Kasım 2026, koordinatöre): seans ücreti elle yazılır; "Rapor oluştur"dan sonra rapor sistem içinden aileye gönderilir, ebeveyn bildirim alır ve Moyo'da uygulama içi sayfada görür, Moyo alınan raporları arşivde tutar; hedef davranışın kayıt türü çoklu seçim olur ve ebeveynin olay formu ona uyar; ebeveyn eğitimi iki uygulamada şimdilik gizlenir (kademeli açılabilir); seans durumu "Gelmedi" → "Yapılmadı".

### 27.1 Seans ücreti

| # | Kim | Adım | Veritabanı |
|---|---|---|---|
| 1 | [K] | Seans penceresinde "Ücret (TL)" (isteğe bağlı; boş = ücret yok). Tekrarlayan seansta her seansa aynı ücret; düzeltmede "Yalnız bu / Bu ve sonrakiler" ücrete de uyar | `clinic_session_create` / `clinic_session_update` `p.fee` (sayı ya da `"450.50"`; `fee_invalid`) |
| 2 | [K] | Takvim, seans ayrıntısı, danışan › Seanslar ücreti gösterebilir (toplam vb. uygulamada hesaplanır) | `clinic_sessions.fee` (`select` listesine eklenir) |
| 3 | [B] | **Uzmanım › <uzman> › Randevular, randevu kartı** (Moyo'da ayrı ayrıntı ekranı yok; kart seansın içeriğidir): süre / tür / yer satırının altında "Seans ücreti: 450 TL" (kuruş varsa "450,50 TL"; Türkçe biçim, binlik ayırıcı nokta). Ücret boşsa satır yok; iptal edilen randevuda gösterilmez. Bölümde ücretli en az bir kart varsa altta bir kez küçük satır "Ücretleri uzmanınız belirler; ödeme Moyo üzerinden alınmaz." | `family_sessions()` `fee` (`migrations/20261123200000_session_fee_family.sql`, uygulandı 24 Kasım 2026; eski sunucuda alan yok → satır yok) |
| 4 | [K] | Seans penceresinde ücret alanının altında: seans aileye gösteriliyorsa "Aile de Moyo'da görür.", gösterilmiyorsa "Aile bu seansı görmediği için ücreti de görmez." | `visible_to_family` |

Kullanıcı kararı (23 Kasım 2026, aynı gün ikinci karar): "seans ücreti ebeveyne aksın, görünür olsun onun tarafında da seans içeriğinde". Aile ücreti yalnız aileye gösterilen randevuda görür; bildirimlerde, uzmanın takvim beslemesinde ve başka hiçbir yolda ücret yok. Ödeme, tahsilat, fatura bu öneride yok (20'deki not geçerli). Ücret değişince aileye ayrı bildirim gitmez.

### 27.2 Raporu aileye gönder

| # | Kim | Adım | Veritabanı |
|---|---|---|---|
| 1 | [K] | Danışan › Rapor › "Rapor oluştur" (çocuk ebeveynin girdiği adla) → önizleme → **"Aileye gönder"**: başlık (varsayılan "Ev rutini gözlem raporu"), dönem, raporun bölümleri biçim v1'e çevrilir (özet `kv`, haftalık kart / adım / beceri / davranış tabloları `table`, ilerleme notu `text`, `footer` = `EXPORT_FOOTER`) | `clinic_report_share(link, title, start, end, content)` → rapor kimliği |
| 2 | [P] | Ailenin her ebeveynine `report_shared` ("Uzmanınızdan yeni rapor" · "Uzmanınız bir rapor paylaştı. Moyo'da açabilirsiniz.") → dokununca rapor sayfası | bildirim `data.report_id` |
| 3 | [P] | Moyo'da rapor sayfası: başlık, uzman (ad, unvan), dönem, bölümler sırayla (metin düz metin olarak; HTML yorumlanmaz), en altta `footer`. İlk açılış kaydedilir | `family_report(id)` |
| 4 | [P] | **Raporlar arşivi** yalnız çocuğun **Gelişim** sayfasında, "Uzmanından gelen raporlar" (Moyo penceresinde kullanıcı kararı 23 Kasım 2026: "Yalnız Gelişim'de"; seçilen çocuğun raporları, yani çocuk süzgeci sayfanın kendisi; parent-app, SQL uygulanınca); en yeni önce; açılmamış olan işaretli; çocuk süzgeci. Paylaşım bitse, uzman hesabını ya da kliniğini silse de raporlar kalır; aile ya da çocuk silinince silinir | `family_reports(child?)` |
| 5 | [K] | Rapor sekmesinde "Gönderilen raporlar": başlık, dönem, tarih, "Açıldı" (paylaşım bittikten sonraki açılış gösterilmez); içerik sunucudan yeniden okunmaz | `clinic_reports_sent(link)` |

Kurallar: yalnız seçili çalışma alanında, paylaşımı açık ve uzmana görünen aileye; paylaşım başına 24 saatte en çok 20 rapor (`too_many_reports`); içerik en çok 256 KB ve biçim v1 (`content_invalid`, `content_too_large`); uzman göndermeden önce raporu görür (taslak sunucuda tutulmaz); gönderilen rapor düzeltilemez ve geri çekilemez (yeni rapor gönderilir). Ebeveyn raporu silemez. Tablo istemciye kapalı, yalnız işlevler.

### 27.3 Kayıt türü çoklu seçim ve olay formu

| # | Kim | Adım | Veritabanı |
|---|---|---|---|
| 1 | [K] | Hedef davranış formunda "Kayıt türü" çoklu seçim: Sıklık sayısı · ABC · Süre (en az biri). Yeni uygulama yalnız `log_types` yazar | `clinic_target_behaviors.log_types` (tetikleyici `log_type`'ı ilk türe eşitler) |
| 2 | [P] | Olay formunun 2. adımı seçili türlerin hepsini sorar (aynı ekranda): sıklık → "Kaç kez oldu?", ABC → "Bu olaydan önce / sonra ne oldu?", süre → "Ne kadar sürdü? (dakika)"; **sayı da soruluyorsa ve birden büyükse "Her biri yaklaşık kaç dakika sürdü?"** (28 Aralık 2026: `duration_min` her zaman tek olayın süresidir, `rapor.md` §2.3 ortancası böyle okunur); sıra sayı, süre, önce / sonra; olay tarihi her zaman. Sınırlar formda da denetlenir: sayı 1–1000, süre 0–1440 | `family_target_behaviors()` `behaviors[].log_types`; `family_incident_report` seçili her türün alanını ister (`count_required`, `abc_required`, `duration_required`) |
| 3 | [K] | Olay tablosu sütunları olayın kendi türlerine göre (`behavior_incidents.log_types`; tür sonradan değişse de eski olay kendi alanlarıyla) | `behavior_incidents.log_types` |
| 4 | [P] | Uzman form açıkken davranışı kaldırır ya da istediği bilgiyi değiştirirse sunucunun reddi (`behavior_not_found`, `*_required`, `*_choice_invalid`) formu ilgili adıma döndürür, yazılanlar korunur. Yanıtı gelmeyen gönderim yeniden denenmeden önce aynı `link_id` + davranış + `occurred_at` satırı aranır: ikinci kayıt oluşmaz | `behavior_incidents` okuma (aile, RLS) |
| 5 | [P] | **Bildirilen olaylar** (yalnız okunur): formun ilk adımında son 30 gün, Bugün'deki davranış sayfasında son 7 gün; satır olayın kendi değerlerinden yazılır (davranış adı `behavior_title`). Bildirilen olayı düzeltme ve silme yoktur | `behavior_incidents` okuma (aile, RLS) |

Uyumluluk: eski Moyo yalnız `log_type` (ilk tür) alanını sorar; çok türlü davranışa eski sürümden olay gönderilemez (ilk eksik alanın hatası). Moyo güncellenmeden uzmanlara çoklu seçim açılmamalı (Moyo Mercek bunu bayrakla ya da Moyo sürümüyle sıralar).

### 27.4 Ebeveyn eğitimi gizli (bayrak `parent_training`)

Bayrak yoksa kapalı (`admin.md`). **Kapsam (kullanıcı kararı 23 Kasım 2026: "eğitimle ilgili özellikler ve içerikler bütün platformlardan kaldırılsın, çalışmaz / görünmez olsun; ileride bir güncellemeyle yeniden açarız"):** uzmanın ebeveyn eğitimi (23) ve Moyo'nun kısa ebeveyn dersleri (22, Gelişim › Ben) birlikte bu bayrağa bağlıdır.

| Katman | Bayrak kapalıyken | Kim |
|---|---|---|
| Moyo Mercek | danışan › Ebeveyn Eğitimi, Kaynak kütüphanesi (alt menü sekmesi, ana ekran satırı, "Ebeveyn eğitimi olarak ata"), Başlarken ve tur adımları, "Senin sıran" eğitim nedenleri, seans ayrıntısındaki eğitim bağlantısı, cihaz içi eğitim hatırlatmaları, üyelik paket listesindeki eğitim satırı, davet yardım metni ve hesap silme metnindeki eğitim sözleri gizli; karşılama anketinde "Aileye okuma, video ve çalışma kâğıdı göndermek" seçeneği yok (`veri/uzman_anketi.json`) | Moyo Mercek penceresi |
| Moyo | Ben › Görevlerin / Derslere devam et / Önceki eğitimlerin, Uzmanım'daki eğitim görevleri, Gelişim › Ben dersleri, eğitim / ders bildirimine dokununca açılan yerler gizli | Moyo penceresi |
| Sunucu (`migrations/20261123210000_parent_training_off.sql`, `veritabani.md` 41) | eğitim / ders bildirimleri (`training_assigned`, `training_mastered`, `training_reminder`, `training_activity`, `lesson_assigned`) yazılmaz, anlık bildirim gitmez; önceden yazılmışlar listede ve okunmamış sayısında görünmez; on eğitim / ders tablosu istemciye kapalı; aile ve uzmanın eğitim / ders işlevleri boş döner ya da reddeder (`feature_off`); bildirim motorunun eğitim kuralları (`clinic_training_none`, `clinic_training_draft`) gitmez; Moyo Mercek hunisinde "İlk Etkin eğitim" adımı yok (bayrak genelde açılınca geri gelir) | Koordinatör |
| Tanıtım siteleri, mağaza görselleri | Mercek sitesi ve moyoapp.com.tr eğitimsiz (başlık, açılış, görseller, fiyat ve güvenlik sayfaları, Hakkımızda, Güven); M1 mağaza seti eğitimsiz | Moyo Mercek + tanıtım sayfaları penceresi; mağaza metni Marketing |
| Yasal metinler | eğitim ve ders anlatımları taslaklardan çıktı; açılırken `hukuk/ek-ebeveyn-egitimi.md`'den geri eklenir (yeni sürüm). Açık rıza `uzman-paylasim-v1` değişmedi (`hukuk_notlari.md` S.7) | Koordinatör |

Veri silinmez: kayıtlar durur, KVKK dökümü ve hesap silme eskisi gibi. Kademeli açılış: önce tek kişiye `admin_set_user_flag(kullanıcı, 'parent_training', true, …)` (uygulama, sunucu ve bildirim o kişi için açılır), sonra `admin_set_flag('parent_training', true, yüzde, …)`. Açmadan önce siteler, mağaza görselleri ve yasal metinler eğitimle yeniden güncellenir.

## 28. Şifre güvenliği ve hesap silmede şifre (24 Kasım 2026; kullanıcı isteği; sunucu ÖNERİ `proposed/20261124100000_delete_recent_login.sql`, **uygulanmadı**; `veritabani.md` 42, bayrak `admin.md`, hukuk `hukuk_notlari.md` T.4–T.5)

**Olgu:** şifreler yalnız Supabase Auth'a gider (HTTPS; `signUp`, `signInWithPassword`, `updateUser`) ve orada tek yönlü özet olarak saklanır. Bizim tablolarımızda, işlevlerimizde, kullanım kaydında (`track_events`) ve yönetim panelinde şifre yoktur; panel yalnız "şifre sıfırlama e-postası gönder" der. Tarayıcının "şifre bir veri ihlalinde bulundu" uyarısı tarayıcının kendi denetimidir (yazılan şifre başka sitelerin sızıntı listelerinde var); sitemizde bir sızıntıyı göstermez.

| # | Kim | Adım | Sunucu |
|---|---|---|---|
| 1 | Kullanıcı (Supabase paneli) | Sızdırılmış şifre koruması + en az 8 karakter + harf ve rakam (`CANLIYA_ALMA.md` 1.10). Kayıt ve şifre değiştirmede sızdırılmış / zayıf şifre reddedilir | Auth hata kodu `weak_password` (nedenler `length`, `characters`, `pwned`) |
| 2 | [P] [K] | Kayıt ve "Yeni şifre" ekranında `weak_password` nedenine göre metin: `pwned` → "Bu şifre başka sitelerdeki sızıntı listelerinde var. Güvenliğin için başka bir şifre seç."; öteki → "Şifre en az 8 karakter olmalı, harf ve rakam içermeli." Şifre alanlarında kayıtta `new-password`, girişte `current-password` (tarayıcı güçlü şifre önerebilsin; bugün böyle) | — |
| 3 | [P] [K] | Girişte `signInWithPassword` yanıtında `weakPassword` gelirse (eski hesap, şifresi artık kurala uymuyor) giriş sürer, bir kez "Şifren güvenli değil; yenilemek ister misin?" önerisi (Şimdi yenile / Sonra) | — |
| 4 | [P] [K] | **Hesabı sil, son adım:** uyarı metninden sonra şifre penceresi ("Hesabını silmek için şifreni gir"). Uygulama `signInWithPassword(e-posta, şifre)` çağırır; yanlışsa "Şifre yanlış" der ve silmez; doğruysa hemen `delete_account()` | `delete_account()`; bayrak `delete_recent_login` açıkken oturumda son 10 dakikada şifreyle giriş yoksa hata ipucu `recent_login_required` (uygulama şifre penceresini yeniden açar) |

Sıra: önce uygulamaların şifre soran sürümleri yayınlanır, sonra SQL uygulanır ve bayrak önce tek hesapta, sonra herkese açılır. Bayrak kapalıyken eski sürümler eskisi gibi siler. Çocuk cihazının anonim hesabında şifre yoktur; denetim uygulanmaz.

## 29. Android (ÖNERİ, 11 Aralık 2026; kod dallarda, plan https://claude.ai/artifact/XWnAEzZGqA27AVp35LCQ8y)

- **Uygulamalar:** Moyo (parent-app) ve Moyo Mercek (clinic-app) aynı Expo koduyla Android'e derlenir; Moyo Oyun (game-app) aynı Unity projesiyle. Ayrıntı her depoda `docs/android/README.md`.
- **Paket adları (kullanıcı kararı 11 Aralık 2026):** `com.parentapp.ebeveyn`, `com.clinicapp.uzman`, `com.gameapp.oyun`. iOS kimlikleri (`com.parentapp.ios`, `com.clinicapp.uzman`, `com.gameapp.ios`) değişmez.
- **Bildirim:** uygulama Android'de `register_push_token(p_token: <FCM jetonu>, p_app, p_platform: 'android')` çağırır (şema değişmedi). `push-apns` işlevi `platform = 'android'` satırlarına FCM HTTP v1 ile gönderir (`index.ts` "Android (FCM)" bölümü; secret `FCM_SERVICE_ACCOUNT` yoksa göndermez). Kanal `default`; metin kuralları iOS ile aynı (bildirimde çocuk / ebeveyn adı ve davranış ayrıntısı yok). FCM `UNREGISTERED` dönerse jeton silinir. Veri alanı yalnız metin taşır: iç içe değerler JSON metni, bütün veri ayrıca `body` alanında. Çocuk uygulaması Android jetonu kaydetmez (K7 B iOS'ta; Android'de ayrı karar). Tetikleyici `notifications_push` push-apns'i yalnız iPhone ya da Android anahtarı olan kullanıcı için çağırır (`migrations/20261214120000_push_without_expo.sql`; önce yalnız iPhone'du, yalnız Android'deki kullanıcıya bildirim gitmiyordu).
- **Ödeme (yalnız Moyo Mercek):** Play abonelik kimlikleri Apple ürün kimlikleriyle aynı (`com.clinicapp.uzman.solo.monthly` …), her birinde tek temel plan; RevenueCat'in `abonelik:temel plan` adının `:` öncesi `billing_plans.apple_product_id` ile eşleşir (`billing-webhook`). Moyo ücretsiz, ödeme yok.
- **Google Play kuralları:** Moyo Oyun Aileler programında (üçüncü taraf reklam / analitik SDK'si yok); her uygulamada Veri güvenliği formu (kaynak `hukuk/00-olgular.md`); Android uygulamasında başka ödeme yoluna yönlendiren metin olmaz.


## 30. Auth e-posta bağlantıları her cihazda çalışır (ÖNERİ, 14 Aralık 2026; kullanıcı isteği: "şifremi unuttum bağlantısı telefonda uygulamayı açıyor, web'den tıklayınca boş sayfa; linklerin her platformda çalıştığından emin ol")

**Olgu (14 Aralık 2026, iki uygulamanın kodu):** Moyo (`parent-app/src/lib/auth.tsx`) ve Moyo Mercek (`clinic-app/src/lib/auth.tsx`) PKCE akışıyla (`flowType: 'pkce'`) çalışır ve dönüş adresini isteğin yapıldığı yere göre verir: telefonda `parentapp://auth` / `clinicapp://auth`, web'de o anki sayfa. E-posta başka cihazda açılınca iki sorun çıkar: (1) bilgisayardaki tarayıcı `parentapp://` adresini açamaz, boş sayfa kalır; (2) PKCE'nin doğrulama anahtarı (code verifier) yalnız isteği yapan cihazda saklanır, başka cihazda `exchangeCodeForSession` başarısız olur (Supabase "PKCE flow" belgesi). Sorun şifre sıfırlamada, kayıt onayında, davette, e-posta değiştirmede ve sihirli bağlantıda aynıdır.

**Kural (Supabase önerisi: "Email templates" belgesi, `token_hash` + `verifyOtp`):**

| # | Kim | Ne |
|---|---|---|
| 1 | [P] [K] | Dönüş adresi platformdan bağımsız, sabit bir **https** adresi olur: Moyo `https://ebeveyn.moyoapp.com.tr/auth`, Moyo Mercek `https://uzman.moyoapp.com.tr/auth` (yol uygulama penceresinin kararı; sorgu dizgesi olmadan). `resetPasswordForEmail`, `signUp`, `resend` aynı adresi verir. |
| 2 | Ortak (koordinatör) | Şablonlarda bağlantı `{{ .ConfirmationURL }}` yerine `{{ .RedirectTo }}?token_hash={{ .TokenHash }}&type=<tür>` olur. Tür: `recovery.html` → `recovery`, `confirm.html` → `email`, `invite.html` → `invite`, `magic_link.html` → `magiclink`, `email_change.html` → `email_change`. Dönüş adresi izinli listede yoksa Supabase Site URL'yi koyar; web uygulaması `token_hash`'ı her yolda karşılar. |
| 3 | [P] [K] web | Sayfa `token_hash` ile açılınca **hemen doğrulamaz**: "Devam et" düğmesi gösterir, dokununca `verifyOtp({ token_hash, type })`. Neden: Outlook Safe Links gibi e-posta tarayıcıları bağlantıyı önceden açıp tek kullanımlık anahtarı tüketebilir (Supabase "Email templates", e-posta ön taraması). `recovery` → yeni şifre formu (`updateUser({ password })`; sıfırlama oturumunda eski şifre sorulmaz); `email` / `invite` → "E-postan onaylandı" + "Uygulamada devam et" ve "Web'de devam et". |
| 4 | [P] [K] uygulama | Aynı https adresi iOS Universal Link ve Android App Link olur: uygulama yüklüyse bağlantı uygulamayı açar, uygulama `verifyOtp` ile doğrular (uygulama açılışı ön taramadan etkilenmez); yüklü değilse 3. satırdaki web sayfası açılır. Moyo: `ios.associatedDomains` + o alan adında AASA ve `assetlinks.json` (bugün AASA yalnız `moyoapp.com.tr/d/*`). Moyo Mercek: aynısı `uzman.moyoapp.com.tr` için; yapılana kadar iPad'de bağlantı Safari'de web formunu açar, yeni şifreyle uygulamaya girilir. |
| 5 | [P] [K] | Geçiş: eski bağlantı biçimi (`code`) ile yenisi (`token_hash`) bir süre ikisi birden karşılanır. |
| 6 | Kullanıcı (Supabase paneli) | Uygulamalar ve web hazır olunca: Authentication → URL Configuration → Redirect URLs'e iki `/auth` adresi; Emails → Templates'e yeni şablonlar (`supabase/templates/auth/`). |
| 7 | [P] [K] + koordinatör | Deneme tablosu: telefonda iste → bilgisayarda aç; web'de iste → uygulamalı telefonda aç; uygulamasız telefon; iPad; Gmail ve Outlook (web + uygulama içi tarayıcı); süresi geçmiş ve ikinci kez açılan bağlantı ("Bağlantının süresi dolmuş; yeni bağlantı iste"). |

Sıra: 1, 3, 4, 5 iki uygulamada (web anında, uygulamalar yeni derlemeyle) → 6 → 7. Şablonlar ortak olduğu için 6. adım iki uygulama birlikte hazır olunca yapılır; öncesinde şablon değişmez. Veritabanı değişmez.

## 31. Şifre değiştirme (ÖNERİ, 14 Aralık 2026; kullanıcı isteği ve kararı: Moyo ve Moyo Mercek'te, eski şifre sorulur, "Şifren değişti" e-postası gider)

Benchmark: OWASP Authentication Cheat Sheet (şifre değiştirmede mevcut şifre ve etkin oturum; değişince bildirim, öteki oturumlar kapanır), NIST SP 800-63B. Supabase: "Require current password when updating" ayarı ve `updateUser({ password, current_password })` (supabase-js ≥ 2.102.0; iki uygulama 2.117.3), şifre değişince sunucu o anki oturum dışındakileri kapatır, "Password changed" güvenlik e-postası (Supabase "Password security" ve "Email templates" belgeleri).

| # | Kim | Ne |
|---|---|---|
| 1 | Kullanıcı (Supabase paneli) | Authentication → Sign In / Providers → Email: **Require current password when updating** açık. **Secure password change** kapalı kalır (eski şifre zaten sorulur; ikinci bir e-posta kodu istemez). Emails → Templates → Security: **Password changed** açık, şablon `supabase/templates/auth/password_changed.html`. |
| 2 | [P] [K] | Yer: Moyo Ebeveyn hesap ekranı (bugün Aile › Hesap), Moyo Mercek hesap / ayarlar ekranı; web ve uygulama. Satır "Şifre değiştir". |
| 3 | [P] [K] | Form: Mevcut şifre (`current-password`), Yeni şifre ve Yeni şifre (tekrar) (`new-password`), göster / gizle, altta "Şifreni mi unuttun?" (§30 akışı). Yeni şifre kuralı kayıttakiyle aynı (§28 2. satır); iki alan aynı değilse "Şifreler aynı değil". |
| 4 | [P] [K] | Kaydet → `updateUser({ password: yeni, current_password: mevcut })`. Hata: mevcut şifre yanlış → "Mevcut şifren yanlış"; `same_password` → "Yeni şifre eskisiyle aynı olamaz"; `weak_password` → §28 2. satırdaki metinler. Başarı: "Şifren değişti. Öteki cihazlardaki oturumların kapatıldı." Bu cihazda oturum sürer. |
| 5 | Sunucu (Supabase) | Öteki cihazların oturumu kapanır; "Şifren değişti" e-postası gider (sen yapmadıysan → "Şifremi unuttum" ve destek). |

Şifresiz hesaplarda (çocuk cihazının anonim hesabı) satır yoktur. Veritabanı değişmez.

## 32. Moyo Ebeveyn: oyunu indirme kartı ve ödül zili (ÖNERİ, 14 Aralık 2026; kullanıcı isteği ve kararı; yalnız Moyo Ebeveyn, veritabanı değişmez)

**Oyunu indirme kartı (§2 bağlama kodu ekranı).** Oyun çocuğun cihazına kurulur; tek "App Store" düğmesi oyunu ebeveynin kendi telefonuna indirebilir. Benchmark: Greenlight (tek bağlantı + bilgisayarda QR, doğru mağazaya götürür), Life360 (kodu paylaşım menüsüyle gönder), Joon (aynı cihaz / başka cihaz). Kullanıcı kararı: üç adımlı kart.

1. **Çocuğun cihazına Moyo Oyun'u indir:** QR kod (çocuğun cihazının kamerasıyla okutulur) + "Bağlantıyı gönder" (paylaşım menüsü: WhatsApp, AirDrop, Mesajlar) + küçük "Bu cihaza indir" bağlantısı.
2. **Oyunu aç, kodu giriş ekranındaki kutuya yaz:** kod büyük harflerle ve kopyalama düğmesiyle; yanında oyunun kod giriş ekranının küçük görseli.
3. **Bağlandı:** çocuk bağlanınca kart kendiliğinden "Bağlandı" olur (bugünkü bağlanma denetimi).

Tek akıllı indirme bağlantısı **`https://leikki.com.tr/oyun/indir`** (`moyo-site`; karar 23 Aralık 2026, adres 29 Aralık 2026; eski `https://moyoapp.com.tr/oyun/indir` aynı sayfayı açmayı sürdürür, basılı ve paylaşılmış kareler kopmaz): iOS ve iPadOS → App Store sayfası (mağaza yayınından önce TestFlight genel bağlantısı), Android → Google Play (yoksa "Android sürümü yakında" sayfası), bilgisayar → QR ve iki mağaza rozeti. Mağaza adresleri sitede tek yerde durur; QR ve "Bağlantıyı gönder" hep bu adresi verir. Metin ebeveyne seslenir, çocuğa doğrudan çağrı yoktur (`hukuk/45`).

**Oyun adresleri (Oguz kararı 23 Aralık 2026).**

| Adres | Ne | Kaynak |
|---|---|---|
| `/oyun` | Leikki Oyun tanıtım sayfası | parent-app `site/` (metin Marketing) |
| `/oyun/indir` | Akıllı indirme bağlantısı; uygulamadaki QR, "Bağlantıyı gönder" ve sayfadaki QR | ortak `web/oyun/indir/index.html` → parent-app `site/oyun/indir/index.html` (eşit kopya) |

Geçiş sırası: (1) `/oyun/indir` canlıya alınır, `/oyun` bugünkü indirme sayfası olarak kalır; (2) Moyo Ebeveyn'deki bağlantı `/oyun/indir` olur, yalnız 1 canlıda açıldıktan sonra; (3) tanıtım sayfası Oguz'un ayrı yayın onayıyla `/oyun`'a konur. Eski uygulama sürümleri ve daha önce paylaşılan QR'lar `/oyun`'u açmayı sürdürür; bu yüzden tanıtım sayfasının üst bölümünde `/oyun/indir`'e giden belirgin bir "Moyo Oyun'u indir" düğmesi bulunur.

**Ödül zili.** Bugün › hızlı düğmeler › **Ödül** düğmesinin üstünde, çocuğun oyundan gelen bekleyen isteği varsa (`reward_requests.source = 'child'`, `status = 'pending'`; P11 3b) zil simgesi ve bekleyen sayısı. İstek onaylanınca, reddedilince ya da çocuk vazgeçince kalkar; Bugün açılışında ve bildirim gelince yenilenir. Apple HIG: rozet yalnız kullanıcının ilgilenmesi gereken bilgi için.

## 33. Google ve Apple ile kayıt ve giriş (SQL ve `apple-revoke` ve sağlayıcılar canlıda 23 Aralık 2026; kullanıcı isteği 23 Aralık 2026; iOS'ta Apple kullanıcı kararı aynı gün, "önerini uygula"; Moyo Ebeveyn ve Moyo Mercek; `migrations/20261223100000_social_signup.sql`)

**Yöntem (iki uygulamada aynı).** Supabase `signInWithOAuth({ provider: 'google' })` + PKCE. Telefonda sistemin tarayıcı penceresi (`expo-web-browser` `openAuthSessionAsync`), web'de aynı sayfada yönlenme. Uygulamalarda Google istemci kimliği ya da anahtarı **yoktur**; tek Google "Web application" istemcisi iki uygulamaya ortaktır, kimliği ve gizli anahtarı yalnız Supabase panelindedir. `@react-native-google-signin` seçilmedi: özel nonce yalnız ücretli sürümde, ücretsiz sürüm Supabase'de "Skip nonce check" ister (proje genelinde koruma gevşer).

| # | Kim | Adım | Veritabanı |
|---|---|---|---|
| 1 | [P] [K] | "Google ile devam et". Düğme yalnız `/auth/v1/settings` yanıtında `external.google` açıksa görünür. iOS'ta yalnız `external.apple` da açıksa görünür: ikisi yan yana, biri eksikse ikisi de gizli (App Review 4.8). | — |
| 2 | [P] [K] | Dönüş adresi `…/auth?google=1` (Moyo `parentapp://auth`, `https://ebeveyn.moyoapp.com.tr/auth`; Mercek `clinicapp://auth`, `https://uzman.moyoapp.com.tr/auth`). Aynı kod iki yoldan gelebilir, bir kez işlenir. | — |
| 3 | [S] | Google'dan gelen **yeni** kullanıcıda aile de klinik de açılmaz ("yarım kayıt"). | `handle_new_user` |
| 4 | [P] [K] | `account_kind()`: `parent`, `clinician`, `none`. | `account_kind()` |
| 5 | [P] [K] | `none` ise "Kaydını tamamla": ad (Google'dan dolu gelir) + Kullanım Koşulları kutusu (önceden işaretsiz) + aydınlatma bağlantısı; Mercek'te ayrıca çalışma biçimi ve kendi onayları. Kabul edilmeden hesap açılmaz. | `parent_signup_complete(p_name, p_clinic_invite)` · `clinician_signup_complete(p_name, p_title, p_practice, p_clinic_name)` |
| 6 | [P] [K] | Vazgeçerse yarım kayıt silinir, oturum kapanır. | `signup_cancel()` |

**Apple ile giriş (yalnız iPhone / iPad).** Apple 4.8, Google girişi olan iOS uygulamasından e-postayı gizleyebilen eşdeğer bir giriş ister; istisnalar bize uymaz (güncel metin 23 Aralık 2026'da okundu). Sistem penceresi `expo-apple-authentication`, sonra `signInWithIdToken({ provider: 'apple', token, nonce })`: her girişte yeni rastgele nonce, Apple'a SHA-256 özeti gider. 3–6. adımlar aynı. Supabase Apple sağlayıcısında **Client IDs** = `com.parentapp.ios,com.clinicapp.uzman`; web / Android'de Apple düğmesi olmadığı için gizli anahtar gerekmez. Apple adı yalnız ilk girişte verir; uygulama `full_name` olarak kullanıcı bilgisine yazar.
**E-postasını gizleyen kişi:** adres `…@privaterelay.appleid.com` olur; var olan e-posta hesabına bağlanmaz (yeni hesap), uzmanın e-postaya yazdığı davet eşleşmez (kod / bağlantı çalışır). Bizim e-postalarımızın ulaşması için gönderen alan adı Apple'da kayıtlı olmalı. Web'e girmek isterse "Şifremi unuttum" ile şifre belirler.
**Hesap silmede Apple izni:** silmeden önce Apple ile yeniden giriş; `authorizationCode` `apple-revoke` Edge Function'ına gider, izin kaldırılır (App Review 5.1.1(v), TN3194). Kaldırılamazsa silme yine yapılır. Tek anahtar iki uygulamaya yetsin diye Apple Developer'da `com.clinicapp.uzman`, birincil `com.parentapp.ios` ile gruplanır (Identifiers → Sign in with Apple → Configure).

**Aynı e-posta.** Daha önce e-posta + şifreyle açılmış hesap varsa Supabase, Google'ın doğruladığı aynı e-postayı **aynı kullanıcıya** bağlar: ikinci hesap açılmaz, veri aynıdır, şifre de çalışmayı sürdürür. Önceki kaydın e-postası hiç doğrulanmamışsa o kaydın şifresi geçersiz olur (başkasının önceden açtığı hesapla ele geçirme önlenir; Supabase kuralı).

**Roller karışmaz.** Bir e-posta ya ebeveyn ya uzmandır. Uzman hesabı Moyo'da, ebeveyn hesabı Mercek'te açılmaz: açıklama + çıkış. İki tamamlama işlevi aynı satırı kilitler, birbirini reddeder (`clinician_account`, `parent_account`).

**Şifresiz hesap.** `app_metadata.providers` içinde `email` yoksa "Şifre değiştir" görünmez; hesap silmede şifre yerine Google ile yeniden giriş istenir (Apple hesabında Apple ile). `recent_password_login` son 10 dakikadaki `oauth` girişini de sayar (28). Yeniden girişte başka bir Google hesabı seçilirse silme yapılmaz, oturum kapanır (seçilen hesap yarım bir kayıtsa o kayıt da silinir; içinde veri yoktur). Silmeden hemen önce oturumun hâlâ silmeyi başlatan hesap olduğu denetlenir (öteki sekmede hesap değişmişse silinmez). Son 10 dakikadaki giriş yalnız web'de yeterlidir (sayfa Google'a gidip döner); telefonda yeniden giriş her seferinde istenir.

**Yarım kayıt temizliği (canlıda, 23 Aralık 2026; `migrations/20261223210000_social_signup_cleanup.sql`, test `test_social_signup_cleanup.sql`):** uygulama "Kaydını tamamla" ekranında kapatılıp bir daha açılmazsa yarım kayıt (e-posta, Google adı) `auth.users`'ta kalır. Günlük iş `social_signup_cleanup()` 7 gündür tamamlanmamış ve bu sürede yeniden giriş yapılmamış Google / Apple kayıtlarını kalıcı olarak siler; ailesi, uzman hesabı, ekip rolü ya da koşul kabul kaydı olana dokunmaz. Uygulamalarda değişiklik gerekmez.

**Onaylanmamış kayıt (uygulandı 26 Aralık 2026; `migrations/20261226100000_unconfirmed_signup_release.sql`, test `test_unconfirmed_signup_release.sql`):** şifreli kayıtta aile / klinik e-posta onayından önce açılır; onaylanmayan kayıt adresi o türde tutar ve kişi öteki uygulamada hesap açamazdı. Adres ilk kez Google / Apple ile onaylanınca hiç giriş yapılmamış boş hesap kalkar, kişi "Kaydını tamamla"yı görür; kayıtta bağlanan uzman daveti serbest kalır. Çocuğu, başka ebeveyni, başka uzmanı ya da danışanı olan hesaba, ekip hesaplarına dokunulmaz. "Confirm email" kapalıyken açılmış kayıtlar onaylı sayılır, kapsam dışıdır. Uygulamalar değişmez.

**Hatırlatma ve silme (öneri, 26 Aralık 2026, uygulanmadı; Oguz: "ok"; `proposed/20261226120000_signup_reminder.sql`, test `test_signup_reminder.sql`, Edge Function `signup-reminder`):** onaylanmamış, hiç giriş yapılmamış, içi boş şifreli kayda ertesi gün hatırlatma e-postası gider, onay gelmezse bir gün sonra **aynısı bir kez daha** gider; en çok iki (35.7). E-postada son gün ve silinme yazmaz (Oguz, 26 Aralık 2026); süre gizlilik metninde yazar. Son gün kayıttan 7 gün, ilk hatırlatma geç giderse ondan 6 gün sonradır; geçince gece işi `unconfirmed_signup_cleanup` hesabı ve boş aile / klinik kaydını kalıcı siler.
- Hiç hatırlatma gitmediyse kayıt silinmez; ikincisinin gitmemesi silmeyi durdurmaz (sonucu belirsiz gönderim 50 dakika, kesin gitmeyen ertesi gün yeniden denenir; ilk hatırlatma 10 günde gitmediyse haftada bir, `20261228192000`). Son 24 saatte yeni onay bağlantısı isteyen bir gün daha beklenir.
- Kapsam dışı: davetle açılan, Google / Apple ve anonim çocuk hesapları; ekip hesapları; koşul onayı, çocuğu, başka ebeveyni, başka uzmanı ya da danışanı olan hesap.
- `signup_reminders` (kişi kimliği, son gün, kaçıncı e-posta, gönderim zamanı) hesap onaylanınca ya da silinince silinir. Geride yalnız kişisiz günlük sayı kalır (`signup_cleanup_daily`: gün, uygulama, hatırlatılan, silinen); huni sayıları silinen kayıt kadar düşer, fark buradan okunur.
- **Sıra:** gizlilik metni (3 ve 12) ve `hukuk/42` şifreli kayıtları kapsayacak biçimde yayımlanır → SQL → işlev → secret `SIGNUP_REMINDERS` = `1`. Secret yokken e-posta gitmez, bu yüzden hiçbir kayıt silinmez.

## 34. Tanıtım e-postası izni (SQL uygulandı 23 Aralık 2026, bayrak kapalı; Oguz "önerini uygula", ilk karar 20 Kasım 2026 D.16; Moyo Ebeveyn ve Moyo Mercek; `migrations/20261223140000_marketing_consent.sql`, `veritabani.md` 55)

1. Yer: Moyo › Bildirim ayarları ve Moyo Mercek › Hesap › Bildirimler, bildirim anahtarlarından **ayrı kart**. Kapalı başlar.
2. Ekran `marketing_consent(app)` okur. `available` false ise ya da işlev yoksa hiçbir şey göstermez. Başlık ve açıklama **sunucudan gelen** `title` / `body` ile aynen yazılır, uygulamada sabit metin tutulmaz.
3. Dokununca `marketing_consent_set(app, on, version, platform)`; `version` okunan yanıttaki sürümdür. Anahtar yanıttaki `on`'a göre durur; hata olursa eski hâline döner ve hata görünür. Açma iyimser gösterilmez, sunucu kaydı kesinleşince açık görünür.
4. Hiçbir ekranda izin istemek için pencere açılmaz, izin bir özelliğin şartı yapılmaz.
5. Listeden çıkma: uygulamadaki anahtar (her zaman) ve ileride her tanıtım e-postasındaki bağlantı (`marketing_unsubscribe`).
6. Hesabın e-postası değişince izin kapanır (kayda yazılır); eski adrese dönülse de kendiliğinden açılmaz.

**Bayrak açılmadan önce (sıra):** İYS hizmet sağlayıcı kaydı ve onayların 3 iş günü içinde İYS'ye yazılması; onay bilgisinin 24 saat içinde ret yoluyla birlikte e-postayla iletilmesi; yasal metinlere bu kaydın eklenmesi. Gerekçe `hukuk_notlari.md` "Tanıtım e-postası izni". **Henüz yok:** toplu gönderim ekranı, İYS bağlantısı, e-posta gönderimi, "listeden çık" sayfası.

## 35. E-postalar: marka kalıbı, hangi e-posta ne zaman (ÖNERİ, 24 Aralık 2026; Oguz: "email içeriklerini marka tasarım diliyle yapılandır, logo iconu ve marka ismi yer etsin, üyelik ayrıntıları olsun")

**Tek kalıp.** Üstte uygulama simgesi + marka adı, bir başlık, kısa metin, tek düğme, altta neden geldiği + site, destek, gizlilik. Kaynak `supabase/functions/_marka/marka.ts`; `tools/eposta/uret.mjs` şablonları ve işlevlerdeki kopyayı üretir, CI farkı ve Auth şablonlarını gerçek motorda (Go `html/template`) denetler. Simge kendi sitemizdeki sabit PNG'dir (`moyoapp.com.tr/img/apple-touch-icon.png`, `mercek.moyoapp.com.tr/assets/icon.png`; **bu iki adres kaldırılmaz**); kişiye özel adres ve izleme pikseli yoktur.

| E-posta | Marka | Gönderen | Ne zaman |
|---|---|---|---|
| Onay, davet, giriş bağlantısı, şifre yenileme, e-posta değişikliği, doğrulama kodu, şifren değişti | Leikki ya da Leikki Uzman | Supabase Auth (`templates/auth/`) | Hesap işlemi |
| Uzman daveti | Leikki | `invite-email` | Uzman aileyi davet edince. Altında ebeveyn aydınlatma metni bağlantısı her zaman var (Uzman Sözleşmesi 7.3); ayara bağlı değil |
| Destek "alındı" ve ekip yanıtı | Leikki Destek | `support` | destek@ yazışması |
| Üyelik: başladı, plan değişti, iptal edildi, iptal geri alındı, ödeme alınamadı, bitti, iade edildi | Leikki Uzman | `billing-webhook` (`mail.ts`) | RevenueCat olayı; secret `MEMBERSHIP_EMAILS` (`1` gerçek alımlar, `test` deneme alımları da, yoksa **kapalı**) |
| Yıllık üyelik yenileme bilgisi (canlıda, 26 Aralık 2026) | Leikki Uzman | `renewal-notice` | Yenilemeden 30 gün önce, dönem başına bir kez; secret `RENEWAL_EMAILS` (`1` gerçek üyelikler, `test` deneme alımları da, yoksa **kapalı**) |
| Kayıt onayı hatırlatması (öneri, 26 Aralık 2026) | Leikki ya da Leikki Uzman | `signup-reminder` | Onaylanmamış şifreli kayda ertesi gün, onay gelmezse bir gün sonra bir kez daha; secret `SIGNUP_REMINDERS` (`1`; yoksa **kapalı**) |
| Tanıtım | Leikki | yok, yalnız kalıp (`templates/tanitim/kalip.html`) | Gönderilmez; koşullar §34 |

1. **Marka seçimi (Auth).** Dönüş adresi `uzman.moyoapp.com.tr/auth` ise Moyo Mercek, `ebeveyn.moyoapp.com.tr/auth` ise Moyo; dönüş adresi bunlardan biri değilse hesabın türü (`account = clinician` → Moyo Mercek). Supabase'te gönderen adı projede tektir: "Moyo".
2. **Bağlantı (§30 satır 2, 6).** Bu iki adreste `token_hash` bağlantısı; başka her dönüşte (yönetim paneli, eski derlemeler) `{{ .ConfirmationURL }}` kalır.
3. **Üyelik ayrıntısı.** Plan, dönem, mağazadan gelen gerçek tutar (gelmezse satır yok, tahmin edilmez), sonraki yenileme ya da son gün, ödemenin alındığı mağaza, "Üyeliği yönet" düğmesi ve iptal yolu. Makbuzu mağaza gönderir; e-posta makbuz ya da fatura olmadığını yazar. Yenileme anında e-posta gitmez. Yıllık üyelikte yenilemeden önceki bilgi 6. maddede.
4. Üyelik e-postası satın alan klinik sahibine gider; abonelik kaydı yazılmadan ve başka süren ücretli abonelik varken "bitti" e-postası gitmez. Aynı olay iki kez gelirse ikinci e-posta gitmez (Resend `Idempotency-Key`). Yanıtlar destek@ kutusuna düşer.
5. Moyo (ebeveyn) ücretsizdir; üyelik e-postası yoktur.
6. **Yıllık yenileme bilgisi (Oguz, 25 Aralık 2026: "Yillik yenileme icin son 30gun email atma ve onay istememe ok uygula"; `migrations/20261225180000_renewal_notice.sql`, canlıda 26 Aralık 2026).** Yenilemede yeni onay istenmez; yenilemeden 30 gün önce klinik sahibine tek bilgi e-postası gider: plan, yenileme tarihi, son ödenen tutar, iptal ve değiştirme yolu. Tanıtım içeriği yoktur, bu yüzden tanıtım izni aranmaz.
   - *Kime:* yalnız App Store / Google Play'den alınmış, süren, kendiliğinden yenilenecek yıllık üyelik. İptal etmiş, aylık, sonraki dönemi aylığa dönecek, iade edilmiş, ödeme sorunu olan ve deneme üyeliğine gitmez. Göndermeden hemen önce durum RevenueCat'ten yeniden okunur.
   - *Bir kez:* abonelik başına 180 günde en çok bir kayıt (`renewal_notices`). Sonucu belirsiz gönderim 20 saat içinde aynı kimlikle denenir, Resend ikinciyi göndermez. İş yarıda kesilip 20 saat geçtiyse kayıt yeni kimlikle yeniden alınır (öneri `20261228192000`; önce o yıl hiç gitmiyordu). Özellik geç açılırsa yenilemeye 2 günden fazla kalmış olana yine gider.
   - *Tutar:* `billing-webhook` her olağan ödemede mağazanın bildirdiği tutarı `billing_subscriptions.paid_amount` alanına yazar. Bilinmiyorsa, ilk dönem indirimliyse ya da plan değişecekse tutar yazılmaz, mağazadaki abonelikler sayfası gösterilir.
   - *Çift bildirim:* Apple ve Google'ın okunan resmî sayfalarında olağan (aynı fiyatlı) yenileme öncesi bildirim yok; önceden bildirdikleri fiyat değişikliğidir. E-posta bu yüzden iki mağazada da gider.
7. **Kayıt onayı hatırlatması (Oguz, 26 Aralık 2026; kural 33 "Hatırlatma ve silme").** Metin yalnız onay ister: tek cümle, onay düğmesi, "kaydı sen açmadıysan yok say". Tarih, silinme bilgisi, özellik övgüsü, teklif ve tanıtım eklenmez (kayıtta tanıtım izni alınmadı, 34). Marka hesabın türünden gelir. Bağlantı Supabase'in kendi onay bağlantısıdır (`generate_link`, tür `signup`, şifre verilmeden: hesabın şifresi değişmez, arada silinen hesap yeniden açılmaz); yenisi üretilince eski e-postadaki bağlantı geçersiz olur, süresi geçen bağlantıda uygulama "Yeni bağlantı iste" gösterir. Yeniden denemede aynı `Idempotency-Key` kullanılır, aynı e-posta iki kez gitmez; ertesi günkü ikinci e-postanın anahtarı ayrıdır.

Kıyas kaynakları: Postmark şifre sıfırlama, makbuz ve ödeme sorunu rehberleri (https://postmarkapp.com/guides/password-reset-email-best-practices, https://postmarkapp.com/guides/receipt-and-invoice-email-best-practices, https://postmarkapp.com/guides/dunning/email-examples), Google gönderen kuralları (https://support.google.com/a/answer/81126), Apple abonelik iptali (https://support.apple.com/en-us/118428).

## 36. Tanışmadaki dokuz sorunun izni (24 Aralık 2026, Oguz "C ile ilerleyelim"; SQL uygulandı 25 Aralık 2026, bayrak kapalı; yalnız Moyo Ebeveyn; `migrations/20261224200000_intake_consent.sql`, `veritabani.md` 17, metin `hukuk/30` bölüm 3)

1. **Yer:** çocuk soruları, `child_routine`'den sonra, sıklık sorularından hemen önce (`child_therapists` 28 Aralık 2026'da kalktı). Ebeveyn × çocuk başına bir kez; geçerli izin varsa ekran gelmez. Kayıt ekranına kutu eklenmez.
2. **Ekran:** başlık "[Ad] için kişisel öneriler", amaç cümlesi, rıza cümlesi; "açık rıza" altı çizili, dokununca ayrıntı penceresi. **Atla** ve **Onayla** aynı büyüklükte, yan yana; altta "Reddetmen uygulamayı kullanmanı engellemez." Metin `hukuk/30` bölüm 3 ile aynıdır; değişirse `tanisma-yanitlari-vN` artar.
3. **Onayla:** `intake_consent_set(çocuk, true, sürüm, platform)`; kayıt kesinleşince dokuz soru sorulur. Hata olursa ekran kalır, hata görünür.
4. **Atla:** dokuz soru sorulmaz, `child_goals`'a geçilir. Hiçbir özellik kapanmaz, kayıt yazılmaz.
5. **Geri alma:** Aile › Hesap › "Kişisel öneri izni" (yalnız geçerli izin varken görünür), çocuk çocuk; onay penceresinden sonra `intake_consent_set(çocuk, false)`. Dokuz yanıt aynı işlemde silinir, öteki yanıtlar ve bugünkü öneriler değişmez.
6. **Bayrak** `intake_sensitive_consent` kapalıyken ya da işlev yokken akış bugünkü gibidir. Eski sürümde bayrak açıkken sorular görünür, izinsiz yanıtları yazılmaz (var olan eski yanıt da değişmez), hata çıkmaz, öteki sorular ve kurulum sürer (`test_intake_consent.sql`).
7. **İzinden önce verilmiş yanıtlar** (Oguz kararı, 25 Aralık 2026): deneme kayıtlarıdır, silinmez; yeniden izin istenmez. `supabase/ops/5_izinsiz_tanisma_yanitlari_sil.sql` **çalıştırılmaz** ve kilitlidir (çalıştırılırsa hata verir, silmez); `ops/4_izinsiz_tanisma_yanitlari_onizleme.sql` yalnız sayar. Bayrak açılmadan önce gerçek bir aile bu soruları yanıtlarsa karar Oguz'a yeniden sorulur.

**Bayrak açma sırası:** SQL (`20261224190000`, `20261224200000`; uygulandı 25 Aralık 2026) → yeni Moyo sürümü → tek oturumda: yasal metnin yayımlanması, bayrak. Eski yanıtların silinmesi adım değildir (madde 7).

## 37. Aile ya da çocuk silinince uzman kayıtları 30 gün salt okunur (uygulandı 29 Aralık 2026; Oguz, yasal son rapor Karar 5 "Ok"; SQL `migrations/20261228190000_clinic_kept_records.sql`, test `test_clinic_kept.sql`; e-posta `functions/kept-notice`)

20 Kasım B.8'in ("aile silinince uzman kayıtları da hemen silinir") yerine geçer. Metinler: hukuk 01 §13, 10 §7, 12, 22 Kısaca ve 6.4-b, 23 13.2-c, 42 satır 9, 50 (PR 485; bu akış canlıda olmadan yayımlanmaz).

1. **Ne zaman:** aile hesabı silinince (ailede başka ebeveyn yoksa) ya da tek çocuk profili silinince. Bağ (`clinic_links`) ve ona bağlı her şey eskisi gibi hemen silinir; aile verisine erişim o an biter. Ebeveyn paylaşımı geri alınca bağ silinmez, bu akış çalışmaz (uzmanın kendi notları zaten onda kalır). Uzman hesabını silerse (klinik silinir) kopya açılmaz, var olanlar da silinir.
2. **Kopya:** bağ silinmeden hemen önce uzmanın kendi kayıtları `clinic_kept_records`'a alınır: notlar (metin, tarih, yazan uzmanın adı), hedefler (başlık, açıklama, tarih, haftalık değerlendirmeler: hafta, puan, not), seans kayıtları (geçmiş seanslar ya da kaydı olanlar: tarih, durum, gözlem, çalışılan, sonraki adım). Çocuk, uzmanın gördüğü adla (`child`) ve uzmanın kendi etiketiyle (`label`) durur; soyadı, doğum tarihi, fotoğraf yok. **Aileye ait hiçbir şey kopyalanmaz:** ebeveyn adı ve e-postası, davranış olayları, rutinler ve adımlar, aileye giden metinler, ailenin yanıtları, ses, fotoğraf, tanışma yanıtları.
3. **Kim görür:** kliniğin etkin üyelerinden klinik sahibi ve bağı görebilenler (sorumlu uzman, erişim verilenler); seçili çalışma alanına göre (`x-clinic-id`). Kopya salt okunurdur: yazma işlevi yok.
4. **Ekran (Leikki Uzman):** `clinic_kept_list()` → `[{id, child, label, reason: 'family_deleted' | 'child_deleted', deleted_at, keep_until, notes, goals, sessions}]` (son üçü sayı; en yakın son gün önde). `clinic_kept_record(p_id, p_platform?)` → `{id, child, label, reason, deleted_at, keep_until, notes: [{body, created_at, author}], goals: [{title, description, created_at, ratings: [{week, rating, note}]}], sessions: [{starts_at, status, observation, worked, next_step}]}`; `status` seansın durumu (`done`, `no_show`, `late_cancel`, `cancelled`, `postponed`, `planned`, `offered`). Metin alanları boş olabilir: böyle seans da tarihi ve durumuyla gösterilir ve dökülür; kayıt yoksa, süresi dolduysa ya da görme yetkisi yoksa `null` ("Bu kayıtlar silindi"). Açılış erişim kaydına yazılır (Oguz 28 Aralık 2026 "aç"; öneri `20261228160000_clinic_access_log.sql` varsa: `action = 'open'`, `area = 'kept'`, `link_id` var, `child_id` yok, aynı kopya 5 dakikada bir satır); bu yüzden işlev yazar, `rpc` ile POST çağrılır (varsayılan). Yazdırma ya da PDF başlarken `clinic_kept_export(p_id, p_kind: 'pdf' | 'print' | 'share', p_platform?)` (erişim kaydı `export`, `kept-<tür>`). Erişim kaydı tablosu yoksa işlevler yine çalışır. İşlevler yoksa bölüm görünmez; kayıt ekranındaki yeni kısa bilgi de yalnız `clinic_kept_list` varken gösterilir. Uzman kayıtları ekrandan yazdırır ya da PDF olarak kaydeder ("notların dökümü").
5. **Bildirim:** `notifications.kind = 'records_kept'`, `app = 'clinic'`, `data = {kept_id, clinic_id}`; başlık "Bir aile hesabını sildi" ya da "Bir aile çocuk profilini sildi", metin "O çocuk için tuttuğun notlar 30 gün daha salt okunur açık; saklaman gerekenleri bu sürede kendin al." Kalan süre 29 günden kısaysa (yedekten dönüş, geciken iş) "30 gün daha" yerine gerçek gün: "… 17 Ocak 2027 gününe kadar salt okunur açık". Bitime 3 gün kala ikinci bildirim: aynı tür, `data.last = true`, "Notların 3 gün sonra silinecek"; metin nedene göre "Hesabını silen bir aileye ait…" ya da "Çocuk profilini silen bir aileye ait…". Bildirimde ve e-postada çocuğun adı yok. Zamanlı iş `clinic_kept_run` (`pg_cron` `clinic-kept-run`, 15 dakikada bir) bildirimleri yazar, e-posta kuyruğunu doldurur; bir kaydın bildirimi hata verirse ötekiler sürer, o kayıt sonraki çalışmada yeniden denenir.
6. **E-posta:** her alıcıya her aşamada bir e-posta (`clinic_kept_notices`), Leikki Uzman kalıbıyla, `kept-notice` işlevi (Verify JWT kapalı, `x-push-secret`; açma anahtarı secret `KEPT_NOTICES = 1`). Belirsiz gönderim 50 dakika sonra aynı anahtarla yeniden denenir, 20 saatten sonra bırakılır.
7. **Süre:** 30 gün (`keep_until`), uzatılamaz (tablo kısıtı). Süre dolunca kopya ve e-posta kayıtları silinir: ayrı zamanlı iş `clinic_kept_prune` (`clinic-kept-prune`, 15 dakikada bir), bildirimdeki hata silmeyi geri almaz (`retention_job_log` adımı `29b_clinic_kept`).
8. **Yedekten dönüş** (`yerel/yedekten-donme.md`, silinenler listesi): aynı bağ için ikinci kopya açılmaz. `deleted_replay` silmeden önce `set_config('leikki.kept_deleted_at', <özgün silme saati>, true)` verirse süre o saatten sayılır, 30 günü geçmişse kopya açılmaz; `deleted_replay` bu saati her satırda ister, türü, kimliği ya da saati eksik satır varsa hiçbir şey silmez. Kopyaya, o silme saatinden sonra başlayan seans girmez. Yedekten gelen süresi dolmuş kopyaları ilk zamanlı iş siler.
9. **Silme hiçbir koşulda durmaz:** kopya alınamazsa uyarı yazılır, silme sürer.

**Açma sırası:** SQL → `kept-notice` yayını (Verify JWT kapalı) → secret `KEPT_NOTICES = 1` → yeni Leikki Uzman sürümü (ekranlar) → yasal paket (PR 485). SQL tek başına uygulanırsa kopyalar alınır ve bildirim yazılır; ekran gelene kadar uzman yalnız bildirimi görür.

