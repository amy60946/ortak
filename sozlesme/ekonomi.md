# Ekonomi sözleşmesi (coin, fiyat, XP, seviye, göstergeler)

Bu dosyadaki sayılar iki ya da daha fazla uygulamanın **aynı** kabul etmesi gereken değerlerdir. Değişiklik önce burada ve SQL'de
yapılır, sonra oyun verisi (`Resources/Data/*.json`) ve ParentApp güncellenir.

Kaynak:
- `game-app/supabase/proposed/20261015000000_pofi_game.sql` (uygulandı: `coin_ledger`, `completions_coin_trigger`, `spend_coins`, `game_items`)
- `parent-app/supabase/migrations/20261013000000_init.sql` (`task_assignments.coins`)
- `parent-app/src/theme.ts` (`difficultyMeta`), `src/screens/TaskDetailsScreen.tsx`, `src/screens/CreateTaskScreen.tsx`, `src/store.tsx`
- `game-app/Assets/_Pofi/Scripts/Logic/Economy/Wallet.cs`, `Economy/XpSystem.cs`, `Progression/Progression.cs`, `Pet/PetStats.cs`, `Pet/PetCare.cs`, `Profile/AgeBand.cs`, `Shop/ShopRules.cs`, `State/SyncCoordinator.cs`, `App/StarterKit.cs`, `App/TestAccess.cs`, `App/DemoParent.cs`, `Services/Mock/MockBackend.cs`, `MiniGames/MiniGames.cs`, `MiniGames/Expeditions.cs`, `Cards/CardGameFramework.cs`, `Fishing/Fishing.cs`, `Garden/Garden.cs`, `Island/Gathering.cs`, `Island/Events.cs`
- `game-app/Assets/_Pofi/Scripts/Runtime/Core/GameBootstrap.cs`, `Runtime/Screens/MapScreen.cs`, `Runtime/Screens/ShopScreen.cs`
- `game-app/Assets/_Pofi/Resources/Data/items.json`, `levels.json`, `start.json`, `daily_quests.json`, `badges.json`
- `game-app/docs/PLAN.md` (§3, §6 taslak sayılar), `M4_SUNUCU_ONERISI.md`

Son güncelleme: 2026-11-03 (görünen ad İnci, §0); 2026-10-24 (hoş geldin coini, §1 ve §2.4; komik eşyalar sunucu kataloğuna, §4.2 ve E9)

---

## 0. Görünen ad: **İnci** (kullanıcı kararı 3 Kasım 2026; aynı gün K3'te seçilen "Boncuk"un yerine)

Çocuğun ve ebeveynin gördüğü her yerde (oyun, ParentApp, ClinicApp raporu, ses, mağaza/pazarlama metni) gerçek görevden gelen oyun parasının adı **İnci**'dir. Bu belgede ve kodda teknik ad **coin** kalır: `coins`, `coin_ledger`, `spend_coins`, `claim_welcome_coins`, `task_assignments.coins`, olay adları değişmez (göç yok).

| Kural | Ayrıntı |
|---|---|
| Yazım | "İnci" (büyük harf cümle başında ya da düğme/başlıkta), çoğul "inciler", ek "incin, incilerinle". Sayıdan sonra cümlede **"tane"**: "20 tane inci" ("20 inci" sıra sayısı gibi okunabilir); sayaç ve fiyatta yalnız sayı + simge. "Coin", "boncuk", "jeton", "altın", "para" yazılmaz; bilgi notunda "gerçek para değil" anlatımı korunur. |
| Hikâye | İnci istiridyeden çıkar (ada yaşamı) — ama **yalnız onaylı gerçek görevden** gelir (§1): adada istiridye toplanıp inci bulunmaz. Önerilen gösteri (karar bekliyor): ebeveyn onayında istiridye açılır, inci çıkar. |
| Simge | **İ1b (deliksiz derin sedef)**: açık krem-beyaz, yanardöner, hacimli parlak yuvarlak inci, delik yok (kullanıcı seçimi 3 Kasım 2026; önce S, aynı gün Güneş Taşı K2 ile aynı çizim diline getirildi; oyunda `Icons/ui_coin.png`, kaynak `game-app/art/icons/inci/`). ParentApp/ClinicApp inci gösterirse aynı görünümü kullanır. Sarı/altın tonu kullanılmaz (Güneş Taşı), XP yıldızından ayrı. |
| Neden | Kullanıcı: "İnci daha mantıklı, istiridyeden çıkıyor, ada yaşamına uygun". GB20 değerlendirmesindeki eksiler (mücevher çağrışımı, "5 inci" okunuşu, kız adı) renk ve "tane" kuralıyla karşılanır. |
| Yasal metinler | `hukuk/` taslaklarında teknik terim "coin" geçer; avukat revizyonunda "İnci (oyun içi puan)" yazılır (`hukuk_notlari.md` 33). Uygulama içi bilgi notu `hukuk/50` §8 güncellendi. |

---

## 1. Temel ilkeler

| İlke | Nerede uygulanıyor |
|---|---|
| Coin **yalnızca gerçek görevden**, **yalnızca ebeveyn onayıyla** gelir. Oyun içi etkinlik coin vermez. **Tek istisna:** hoş geldin coini (aşağıda). | Tetikleyici `completions_coin` (SQL); `Wallet` istemcide coin ekleyemez; `StarterKit` coin vermez; bahçe hasadı yiyecek verir, coin değil. |
| **İstisna — hoş geldin coini** (kullanıcı kararı, 24 Ekim 2026: "ilk aksesuarını alabileceği bir coin … dükkânı kullanma alışkanlığı"): çocuk başına **bir kez** **20 coin**, defter nedeni `welcome`. Oyun **ilk beslemede** ister; ikinci istek yazılmaz. Başka hiçbir oyun içi eylem coin vermez. | `claim_welcome_coins()` (SQL, öneri `migrations/20261024100000_welcome_coins_first_reward.sql`); ayrıntı §2.4. |
| Bakiye her zaman **sunucunun** bakiyesidir; çakışmada sunucu kazanır. | `Wallet.ServerCoins`, `ApplyServerSnapshot`; `child_me().balance`. |
| Fiyatı **sunucu** belirler; istemcideki fiyat yalnız gösterim içindir. | `spend_coins` fiyatı `game_items`'tan okur; `ShopRules` yorumu. |
| XP yalnız oyun içi etkinliklerden gelir; **coin ile alınamaz**. XP ve seviye yalnız oyunda (cihaz + `game_saves` yedeği) tutulur; sunucuda XP sütunu yoktur. | `XpSystem`, `LevelTable`. |
| Pet asla ölmez/hastalanmaz; göstergeler bir tabanın altına inmez. | `PetStats.Tick`. |

---

## 2. Coin kazanma (gerçek görev; tek istisna §2.4)

### 2.1 Görev ödülü (`task_assignments.coins`)
| Zorluk | ParentApp varsayılanı | Değiştirilebilir mi? |
|---|---|---|
| `easy` (Kolay) | **5** | Evet, ebeveyn her çocuk için elle yazar |
| `medium` (Orta) | **10** | Evet |
| `hard` (Zor) | **20** | Evet |

- Sınır: **0–50** (`20261019100000_task_rewards.sql`, 19 Ekim 2026'da uygulandı). ParentApp girişi yalnız rakam kabul eder ve 0–50'ye sıkıştırır. Var olan 50 üstü satırlara dokunulmaz (kısıt `not valid`).
- Coin **görev başına değil, atama (görev × çocuk) başına** tutulur; aynı görev iki çocuğa farklı ödülle atanabilir.
- `coins = 0` ise onayda deftere satır yazılmaz.
- Sahte arka uç (yalnız oyun önizlemesi, `MockBackend.ParentAssign`) ödülü **1–50** aralığına sıkıştırır; demo görevler 5 / 10 / 10 / 5 / 20 coin (`DemoParent.Samples`). Üst sınır gerçek sunucuyla aynı (50).

### 2.2 Ne zaman yazılır (tetikleyici `completions_coin`)
| Olay (`completions`) | Defter satırı |
|---|---|
| `status` `approved` olur (INSERT ya da UPDATE) | `+coins`, `reason='task'` |
| `status` `approved`'dan başka bir değere geçer (ör. `rejected`, `pending`) | `−verilen`, `reason='task_undo'` |
| `approved` kayıt silinir (görev ve atama duruyor) | `−verilen`, `reason='task_undo'` |
| Görev ya da atama silinir (silme zinciri) | yazılmaz: kazanılmış coin çocukta kalır |
| Diğer geçişler (`pending`↔`declined` vb.) | yazılmaz |

- Onayda tutar **o anki** `task_assignments.coins`'tir. Geri almada "verilen" = o tamamlama için defterde kalan net tutar (`task` − `task_undo`); onaydan sonra ödül değişse de verilen kadar düşülür. (Karar ve uygulama 19 Ekim 2026, `20261019100000_task_rewards.sql`.)
- Geri alma, çocuk coini harcadıysa bakiyeyi eksiye düşürebilir (bilinçli: onay geri alınınca hak edilmemiş coin geri gelir).
- ParentApp onayı ve reddi **ikisi de** `review_completion` ile yapar.
- `ref = '<completion_id>:<epoch>'`; `unique (child_id, reason, ref)`.
- İnceleme gerektirmeyen görevde (`requires_review = false`) çocuğun "Yaptım"ı doğrudan `approved` yazılır → coin hemen gelir.

### 2.3 Oyunda kazancın görünmesi
- Oyun senkronunda (`SyncCoordinator`): görevler çekilir → `child_me().balance` alınır → `Wallet.ApplyServerSnapshot` artışı "kazanılan coin" olarak kutlar.
- Senkron sırası: (1) bekleyen görev niyetleri → (2) bekleyen harcamalar → (3) görevler (dün … +7 gün) → (4) bakiye → (5) kayıt yedeği.

### 2.4 Hoş geldin coini (tek istisna; göç `20261024100000_welcome_coins_first_reward`, uygulandı 24 Ekim 2026)

| Kural | Değer |
|---|---|
| Tutar | **20 coin** (fonksiyondaki tek sabit `welcome_coins`). Neden: en ucuz Sv1 giyilebilir eşya `glasses_round` 15 coin; 20 ile ilk aksesuar alınır, 5 coin kalır. Fiyatlar değişirse test (`test_welcome_coins.sql`) uyarır. |
| Kaç kez | Çocuk (`children.id`) başına **bir kez**: defterde `reason='welcome'`, `ref='welcome'`; çocuk başına tek satır (benzersiz dizin `coin_ledger_welcome_once`). Cihaz değişse, bağlantı yeniden kurulsa da ikinci kez verilmez. |
| Kim ister | Oyun (çocuk oturumu), **ilk beslemede** `claim_welcome_coins()`. Ebeveyn ya da bağlı çocuğu olmayan oturum: hata `42501`. |
| Yanıt | `jsonb {ok, coins, balance, error}`: ilk çağrı `{true, 20, yeni bakiye, null}`; sonrakiler `{false, 0, bakiye, 'already_claimed'}`. `balance` = `child_me().balance` ile aynı hesap. |
| Bakiye | Bakiye bütün defter satırlarının toplamıdır (`coin_balance`); `welcome` dahil. ParentApp `child_balance` ile görür. |
| Geri alma | Görev onayı geri alınınca yalnız o görevin coini düşer (`task`/`task_undo`); hoş geldin coini düşmez. |
| Eski oyuncular | Sunucu "ilk oyun" ayrımı yapmaz: henüz almamış her çocuk bir kez alabilir. Kimin ne zaman isteyeceğine oyun karar verir (ilk besleme). |

---

## 3. Coin harcama (`spend_coins`)

| Kural | Değer |
|---|---|
| İşlem kimliği `p_tx` | 8–64 karakter; oyun `Guid.NewGuid().ToString("N")` (32 karakter) üretir |
| Tekrar gönderim | Aynı `p_tx` ikinci kez düşülmez (`ok=true`, güncel bakiye) |
| Adet `p_quantity` | 1–20 (sunucu). Oyun dükkânında yiyecek, temizlik ve tohumda adet seçilir, toplam tek harcamada ödenir (`ShopRules.MaxQuantity`: en çok 20 ve incinin yettiği kadar); öteki eşyalar **1** adet (26 Aralık 2026) |
| Fiyat | `game_items.price × p_quantity` |
| Bakiye yetmezse | `ok=false`, `error='not_enough_coins'`, düşülmez |
| Bilinmeyen eşya / geçersiz adet | `ok=false`, `error='unknown_item'` |
| Eksi bakiye | Olamaz (aynı çocuğun harcamaları `for update` ile sıraya girer) |
| Seviye kilidi (`min_level`) | Oyunda `ShopRules`; sunucuda `spend_coins` → `level_locked` (`20261019020000_server_rules` (uygulandı); seviye = `child_level`: kayıttaki `Xp.TotalXp` + çocuğun grubunun `game_level_bands` tablosu; ulaşılan en yüksek seviye `Xp.BestLevel` korunur). `game_levels` eşikleri `levels.json` ile aynı tutulur. |

İstemci akışı (`Wallet`): harcama önce yerelde "bekleyen" olarak düşülür (`Available = ServerCoins − bekleyenler`), sunucu kabul edince kesinleşir; reddederse eşya envanterden geri alınır. Ağ hatası (HTTP 0 / 5xx) → kuyrukta kalır, tekrar denenir.

---

## 4. Dükkân fiyatları (`game_items` = `items.json`)

48 eşya; sunucu (`game_items`) ve oyun verisi (`items.json`) 2026-10-19'da karşılaştırıldı: **fiyat ve seviye birebir aynı**.
Oyuna 23 Ekim 2026'da 19 komik eşya eklendi (`fancy: true`); sunucuya ekleyen öneri `migrations/20261024110000_fancy_items_catalog.sql` (**uygulandı 24 Ekim 2026**, E9). Öneri uygulanınca katalog **67 eşya**.
Uzay kıyafetleri (26 Ekim 2026, kullanıcı onayı; Gezegen Koşusu): 3 takım + 3 kask/başlık + 3 sırt parçası (`space: true`, Sv 3; takım 80, kask 40, sırt 45 coin) — `migrations/20261026100000_space_items_catalog.sql` (**uygulandı 26 Ekim 2026**). Katalog **76 eşya**. Koşu başında çocuğun ücretsiz seçtiği takım yalnız o koşuda giyilir (oyun içi; satın alma ya da envanter değil).
Etkiler (gösterge artışı) yalnız oyun verisindedir.
Bekçi testi: `supabase/test/test_items_catalog.sql` her eşyanın sunucuda oyundakiyle aynı fiyat ve seviyede olduğunu, sunucuda oyunda olmayan eşya kalmadığını denetler (oyun deposu yandayken: `../game-app`, ya da `GAME_ITEMS_JSON`); yeni eşya önce burada ve `game_items` önerisinde, sonra oyunda.

### 4.1 Tüketilenler (yiyecek, temizlik, tohum)
| item_id | Ad (oyun) | Fiyat | Seviye | Etki |
|---|---|---|---|---|
| `food_apple` | Elma | 3 | 1 | tokluk +20 |
| `food_coconut` | Hindistan cevizi | 4 | 1 | tokluk +25, mutluluk +3 |
| `food_bread` | | 3 | 1 | tokluk +22 |
| `food_watermelon` | | 5 | 2 | tokluk +28, mutluluk +5 |
| `food_carrot` | | 3 | 2 | tokluk +20 |
| `food_fish` | | 6 | 3 | tokluk +35 |
| `food_icecream` | | 6 | 4 | tokluk +15, mutluluk +15 |
| `food_corn` | | 4 | 6 | tokluk +26 |
| `food_tomato` | | 3 | 6 | tokluk +18 |
| `clean_soap` | | 3 | 1 | temizlik +40 |
| `clean_bubble_bath` | | 8 | 4 | temizlik +70, mutluluk +8 |
| `seed_carrot` | | 2 | 6 | → `food_carrot`, 30 dk |
| `seed_corn` | | 2 | 6 | → `food_corn`, 60 dk |
| `seed_tomato` | | 2 | 6 | → `food_tomato`, 45 dk |
| `seed_watermelon` | | 3 | 7 | → `food_watermelon`, 120 dk |

### 4.2 Kalıcı eşyalar
| Grup | item_id — fiyat (seviye) |
|---|---|
| Gözlük | `glasses_round` 15 (1), `glasses_sun` 20 (2), `glasses_star` 25 (5) |
| Kıyafet | `shirt_stripes` 25 (2), `shirt_hawaii` 35 (2), `apron_sailor` 30 (2), `hoodie_soft` 45 (4), `vest_explorer` 50 (7), `raincoat` 60 (8) |
| Şapka / baş | `hat_cap` 20 (3), `hat_straw` 25 (3), `hat_beanie` 22 (3), `hat_crown` 40 (5), `headphones` 35 (4) |
| Aksesuar | `scarf_knit` 18 (2), `backpack_small` 30 (3), `cape_hero` 45 (5), `badge_patch` 12 (2), `sash_belt` 15 (3), `glove_mitten` 15 (4), `hand_flag` 10 (2) |
| Ev eşyası (etki: ev göstergesi, ilk yerleştirmede bir kez) | `home_bed` 60 (4) ev +25 · `home_rug` 40 (4) ev +15 · `home_lamp` 45 (4) ev +15 · `home_bookshelf` 80 (6) ev +20 · `home_aquarium` 100 (8) ev +30, mutluluk +5 |
| Süs | `decor_umbrella` 35 (3), `decor_sandcastle` 25 (2), `decor_palm` 50 (5), `decor_lanterns` 70 (12) |
| Özel setler | `set_captain` 180 (9), `set_captain_hat` 70 (9), `set_star_cape` 150 (14) |
| Komik eşyalar (F1–F17, `fancy`; göç `20261024110000_fancy_items_catalog`, uygulandı 24 Ekim 2026) | Baş: `hat_bucket` 25 (1), `hat_propeller` 30 (2), `hat_watermelon` 30 (2), `hat_cake` 35 (3), `hat_banana` 35 (3), `hat_crown_tilt` 45 (5), `hat_fishbowl` 60 (6), `hat_shark` 70 (7) · Göz: `glasses_heart` 25 (2), `glasses_nose` 30 (3), `glasses_snorkel` 40 (4), `mask_hero` 30 (4) · El (çift): `socks_arm` 25 (2), `pompom` 30 (3) · Gövde: `float_flamingo` 50 (4), `outfit_hula` 45 (5), `outfit_burger` 80 (8), `outfit_chicken` 80 (8) · Sırt: `backpack_rocket` 70 (6) |
| Uzay kıyafetleri (`space`, Gezegen Koşusu; göç `20261026100000_space_items_catalog`, uygulandı 26 Ekim 2026) | Takım: `outfit_astro`, `outfit_pilot`, `outfit_star` 80 (3) · Baş: `hat_astro_helmet`, `hat_pilot_goggles`, `hat_star_antenna` 40 (3) · Sırt: `back_astro_pack`, `back_pilot_jetpack`, `back_star_cape` 45 (3) |
| Yeni eşyalar (23 Aralık 2026, `fresh`; `migrations/20261223150000_new_items_catalog.sql`, uygulandı 23 Aralık 2026; dükkânda kendiliğinden görünür) | Yiyecek: `food_banana` 3 (1), `food_simit` 4 (1), `food_strawberry` 3 (3), `food_honey` 6 (3), `food_soup` 7 (5), `food_pumpkin` 5 (8) · Temizlik: `clean_sponge` 4 (2), `clean_brush` 5 (3), `clean_shampoo` 6 (5) · Tohum: `seed_strawberry` 2 (6), `seed_pumpkin` 3 (8) · Kıyafet: `outfit_knit` 55 (4), `outfit_kite` 65 (6), `outfit_bee` 70 (7), `outfit_maestro` 75 (8) · Aksesuar: `bracelet_rope` 20 (2), `hat_flowers` 30 (2), `hat_leaf` 28 (3), `glasses_swim` 28 (3), `bag_shell` 35 (4), `cape_leaf` 50 (5) · Ev: `home_desk` 75 (5), `home_tent` 90 (7), `home_swing` 85 (8), `home_telescope` 95 (9), `decor_chime` 40 (4), `decor_ship` 55 (6) |

### 4.3 Coin dışı başlangıç / test
| Ne | Değer | Not |
|---|---|---|
| Hoş geldin hediyesi (`start.json`) | `food_apple` ×3, `clean_soap` ×2 | Pet ilk adlandırılınca bir kez; **coin yok**; yalnız oyun envanterine (sunucuya yazılmaz). |
| Hoş geldin coini (sunucu) | 20 coin, bir kez | `start.json`'dan ayrı; sunucu yazar (`claim_welcome_coins`, §2.4). Oyun ilk beslemede ister. |
| Test erişimi (`TestAccess`) | 5000 coin, tüketilenlerden 20'şer, en üst seviye | **Yalnız sahte arka uç** (önizleme). Gerçek hesapta yok. |

---

## 5. XP ve günlük sınır (yalnız oyun)

### 5.1 Yaş bandına göre ayarlar (`AgeBandProfile.For`)

> Dört grup (22 Ekim 2026; `durumlar.md` §4): K ≤5 · A 6–8 · B 9–12 · C 13+. Oyundaki değerler (`AgeBandProfile.For`); değişirse önce burası güncellenir.

| Grup | Günlük XP sınırı | Tema | Ses hep açık | Ses varsayılan | Altyazı varsayılan | Mini oyun zorluğu | Düğme ölçeği |
|---|---|---|---|---|---|---|---|
| K | **200** | `rounded_icons` | evet | açık | açık | 0.2 | 1.3 |
| A | **250** | `rounded_icons` | evet | açık | açık | 0.3 | 1.25 |
| B | **300** | `balanced` | hayır | açık | açık | 0.6 | 1.0 |
| C | **350** | `compact` | hayır | kapalı | açık | 0.85 | 0.9 |

- Gün, cihazın **yerel** tarihine göre döner.
- Sınıra **sayılan** kaynaklar: `MiniGame`, `CardGame`, `Fishing`, `Garden`, `DailyQuest`. **Sayılmayan**: `TaskStreak` (gerçek görev serisi), `Achievement` (rozet, keşif, etkinlik, kulübe vb.).

### 5.2 XP kaynakları (koddaki sayılar)
| Kaynak | XP | Sınıra sayılır mı |
|---|---|---|
| **Gerçek görev onayı** (Ö2, `RealTaskRewards.Xp`; **karar 22 Ekim 2026**, XP takibi M7) | Zorluğa göre (`task_assignments.difficulty`): kolay **6**, orta **10**, zor **14** ("cüzî" XP; asıl ödül coin + Güneş Taşı + beceri yıldızı). Her onaylı görev örneği bir kez. **Görünmez günlük pay** (`XpSystem.AddRealTask`): bir günde gerçek görevden gelen XP, o günkü oyun içi XP'yi geçmez (en az 20). Pay dolunca çocuğa sınır değil sıcak bir "bugünkü yıldız hedefine ulaştın" haberi gösterilir; coin, taş ve yıldız tam gelir. (Eski: 20/35/50.) | Hayır (kendi payı var) |
| Gerçek görev serisi (`TaskStreak.Bonus`): art arda günlerde en az bir **onaylı** görev | 1. gün 10, her gün +5, 7. günden sonra **40**'ta sabit (10, 15, 20, 25, 30, 35, 40). Aynı gün ikinci onay bonus vermez; seri kırılırsa 1'den başlar, ceza yok. | Hayır |
| Mini oyun (`MiniGameXp.For`) | `min(40, 5 + skor × puanBaşı)`; hindistan cevizi puanBaşı 1, mağara 2 | Evet |
| **Gezegen Koşusu** (Oyun Kulübesi, **25 Ekim 2026**; `game-app` `Logic/Runner`, `RunnerRun.Result`; tema sonradan değişebilir: Mısır, Dinozor) | Mini oyun kuralı `min(40, 5 + x)`, ağırlık bitirmede: x = toplanan kristal ÷ 5 (aşağı yuvarlanır) + kapıya ulaşınca 15 + gezegen kartı bulunca 5 (bitiren 25–40, bitirmeyen çoğunlukla 5–15). Ekrandaki puan ayrı: kristal + 25 + 10. **Coin vermez.** Koşu sonsuz değil: her parkurun varış kapısı var (yaş grubuna göre ~55–75 sn). Günlük oyun içi görev `dq_runner_1` ("kapıya ulaş", veri ağırlığı 20). Kart oyunları beklemede; Oyun Kulübesi koşuyu açar (Sv3). | Evet |
| "Pet'e yardım" mini oyunu | `max(10, 25 − 2 × deneme)` | Evet |
| Dağ yürüyüşü | `min(40, 10 + round(25 × toplanan / en iyi))` | Evet |
| Masa oyunları (`CardRewards.Xp`) | Kazanınca `round(20 + 20 × zorluk)`, kaybedince 8 | Evet |
| Balık (`Fishing.Xp`) | `5 × nadirlik + (yeni tür ise 10)` (Runtime'da çağrısı bulunamadı — doğrulanmalı) | Evet (`Fishing`) |
| Günlük oyun içi görevler (`daily_quests.json`, günde 3; **22 Ekim 2026**, XP takibi S2) | Seviyeye oranlı (`DailyQuests.XpFor`): o seviyenin gereken XP'sinin %4'ü × görevin ağırlığı (veri XP'si / 15), verideki sayının (10–20) altına inmez. 3 görev ≈ seviyenin %12'si. Yeni görev `dq_harvest_2` (bahçeden 2 ürün, Sv bahçe). **Günlük sandık:** üç görev bitince bir kez açılır; coin **vermez** (ilke §1): yiyecek %60 (2 adet) · tohum %25 (2 adet) · sürpriz eşya %15 (sahip olunmayan, seviyesi açık aksesuar/süs; yoksa yiyecek). Oranlar sandıkta görünür. | **Hayır** (günde 3 ile kendiliğinden sınırlı; eskiden evet) |
| Rozetler (`badges.json`) | 20–100 (ör. `badge_first_task` 20, `badge_task_10` 40, `badge_streak_7` 60, `badge_master` 100) | Hayır |
| Adada parıltı keşfi (`MapScreen`) | yeni 10, tekrar 3 | Hayır |
| Kulübe yapma (`Gathering.HutXp`) | 40 (tarif: 6 odun, 4 dal, 3 taş) | Hayır |
| Kamp ateşini harla (`CampfireRules`; **24 Ekim 2026**, GB18) | Harlama başına **8** (2 odun yakılır), günde en çok **3** harlama (günde ≤ 24 XP). Odun adadaki kütüklerden (küçük kütük 3 vuruş → 2 odun, büyük kütük 6 vuruş → 5 odun). Coin vermez. | Hayır (günde 3 ile sınırlı) |
| İlk oyun rehberi (`Guide.Steps`, GB17) | Adım başına 10–30 (16 adım, her biri bir kez; yalnız canlı yapılan adım ödüllenir) | Hayır |
| Festival / final etkinliği (`Events`) | 25 / 100 | Hayır |

Not: Rozetlerden `badge_first_task` ve `badge_task_10` gerçek görev onayına (`tasks_approved` sayacı) bağlıdır; yani ParentApp onayı oyunda XP'yi de dolaylı etkiler.

---

## 5C. XP takibi ekleri (22 Ekim 2026; Y2/Y5/Y6 sunucu tarafı uygulandı)

| Kural | Değer | Nerede |
|---|---|---|
| Hatırlatmadan önce "Yaptım" (Y5) | Görev onaylanınca görev XP'sinin yarısı kadar ek XP (kolay 3 / orta 5 / zor 7); hatırlatma saati olmayan görevde yok. Gerçek görev günlük payına sayılır. | Oyun (`child_tasks.reminder`) |
| Zor görevde 2× XP (Y2) | "Yapamam" sonrası teklif: ilk "Yapamam"da bir kez, sonra yalnız zorlandığı görevlerde (son 4 haftada tamamlama oranı < %50), haftada en çok 1. "Deneyeceğim" + sonra onay → görev XP'si ×2 (payın içinde). Kayıt `task_boosts`. | Oyun + sunucu |
| Haftalık hedef (Y6) | Hedef: son 2 hafta onaylı ortalaması × 1,2 (yukarı), en az 3, en çok o haftaki görevlerin %90'ı; ebeveyn düşürebilir. Ulaşınca +2 Güneş Taşı (`goal`) + oyunda XP (seviye ihtiyacının %10'u, en az 30) + ebeveyne kutlama. Ceza yok. | Sunucu (`claim_weekly_goal`) + oyun |

## 5A. Güneş Taşı (Ö1; `20261019030000_sun_stones` (uygulandı), karar 19 Ekim 2026)

- **Yalnız ebeveyn onayıyla** gelir (oyun içi hiçbir eylem taş vermez). Zorluğa göre: kolay **1**, orta **2**, zor **3** (`stones_for_difficulty`). Coin'i 0 olan görev de taş verir.
- **İncelemede ayar (`migrations/20261027130000_review_detail.sql`, uygulandı 27 Ekim 2026; kullanıcı isteği 27 Ekim 2026):** ebeveyn onaylarken o tamamlamanın taşını **0–6** arasında seçebilir (`review_completion(..., p_stones)` → `completions.stones`; boş = zorluğa göre). 0 seçilirse defter satırı yazılmaz. Geri almada verilen kadar düşer (değişmedi). Coin ödülü bu ayardan etkilenmez. Üst sınır 6 = zor görevin iki katı (ada ilerlemesi dengesi; oyun değişmez, taş toplamı `child_me().sun_stones`'tan gelir).
- Sunucu: `sun_stone_ledger` (nedenler `task` / `task_undo` / `adjust`), yalnız tetikleyici `completions_sun_stone` yazar. Onay geri alınırsa o tamamlamanın verdiği taş düşer. Toplam `child_me().sun_stones` (en az 0).
- **Taş harcanmaz, adaya yerleştirilir**: onarım noktaları (sis, köprü, iskele, fener) oyun verisindedir (`Resources/Data/sun_spots.json`); yerleştirme oyun kaydında tutulur. Yerleştirilebilir = kazanılan toplam − yerleştirilen (en az 0). Onay geri alınıp toplam düşerse yerleştirilmiş taş geri alınmaz (ceza yok); yeni taşlar önce aradaki farkı kapatır.
- ParentApp taş toplamını defterden (RLS: aile okur) gösterebilir.
- **Simge** (kullanıcı seçimi 3 Kasım 2026): **K2 oval kehribar çakıl** — bal merkezden kızıl kenara derin kehribar, içten ışıma, birkaç ışıltılı pul (gerçek güneş taşı mineralini andırır), ışınsız, dış çizgi yok. Oyunda `Icons/ui_sunstone.png`, kaynak `game-app/art/icons/gunes_tasi/`. Sarı yıldızdan (XP) ve yuvarlak inciden biçimle ayrılır; ParentApp/ClinicApp taş gösterirse aynı görünümü kullanır.
- **Hediye taş (tek istisna, yalnız ada; karar 24 Ekim 2026, GameApp GB19; kaynağı 26 Ekim 2026'da değişti):** ilk oyunda çocuk
  **1 Güneş Taşı**'nı panodaki **hoş geldin görevi**yle kazanır (kullanıcı, 26 Ekim 2026: "taşın nereden, nasıl kazanıldığı
  örnekle aktarılsın"). Mavi "panoya sana bir hoş geldin görevi bıraktım" der; Ev Görevleri'nin en üstünde Mavi mühürlü kart
  ("Pofi Adası'na hoş geldin: oynamaya başla!", ödül 1 taş) → "Yaptım" → taş kazanma gösterisi + bilgi kartı ("hoş geldin
  görevini yaptın · taşı kulübe yerine götür, sis dağılsın · yeni taşları evdeki gerçek görevleri yapınca kazanırsın"). Bu kart
  **yalnız oyunda** çizilir (sunucuda görev satırı yok, ParentApp'te görünmez, ebeveyn onayı beklenmez); bir kez.
  Taş **yalnız oyun kaydında** tutulur (`SunStoneState.Gift`); **sunucuya yazılmaz**, `child_me().sun_stones`'a ve harcanabilir
  bakiyeye girmez, **gerçek ödüle harcanamaz**. Yalnız ilk onarım noktası olan **kulübe yerindeki sisi** (`spot_hut_fog`) açar;
  "yerleştirilebilir" = kazanılan + hediye − yerleştirilen. Kulübesini yapmış/başka sisi açmış eski oyuncuda hediye taş kulübe
  yerine kendiliğinden konur (sis hiç görünmez). Sunucu değişikliği yok; ParentApp/ClinicApp etkilenmez (ebeveyn ekranındaki
  taş sayısı hediyeyi göstermez; oyundaki sayı hediye konana kadar 1 fazla görünebilir).

## 5B. Beceriler (Ö2; karar 19 Ekim 2026; **güncellendi 23 Ekim 2026: kategori = beceri**)

Her görev kategorisi oyundaki **tek bir beceriye** bağlıdır (kullanıcı kararı, 23 Ekim 2026). Görev oluşturulurken
`tasks.skill` alanına **beceri anahtarı** yazılır ve anahtar görevin kategorisinden gelir. ParentApp görev ekranında ayrı
beceri seçimi yoktur: kategori seçilince beceri yazılır ("Bu görev Okti'nin Takım Çalışması becerisini geliştirir").
ClinicApp önerileri aynı kuralı izler. Şablon kataloğu: `sozlesme/gorev_sablonlari.md`.

| Kategori (`category`) | Kategori adı | Beceri anahtarı (`tasks.skill`) | Beceri adı (oyun) | Simge rengi |
|---|---|---|---|---|
| `home` | Ev İşleri | `teamwork` | Takım Çalışması | turuncu |
| `mind` | Ruh Sağlığı | `stamina` | Dayanıklılık | camgöbeği |
| `learn` | Öğrenme ve Eğitim | `knowledge` | Bilgi | mavi |
| `health` | Sağlık ve Spor | `strength` | Güç | yeşil |
| `focus` | Odak ve Öz Denetim | `focus` | Odak | pembe |
| `relation` | İlişki Kurma | `kindness` | Nezaket | sarı |

- Bir şablon birden çok kategoride listelenebilir (süzgeç etiketi); becerisi şablonun **ana kategorisinden** gelir.
- **Eski kayıtlar ve serbest etiketler** okuyan uygulamada eşlenir (oyun: `SkillCatalog`):
  Sorumluluk, Takım Çalışması, Bağımsızlık → `teamwork`; Sakinlik, Sakinleşme, Duygu Farkındalığı → `stamina`;
  Okuma, Dil, Temel Beceriler, Bilgi → `knowledge`; Öz Bakım, Hareket, Sağlıklı Alışkanlık, Güç → `strength`;
  Odak, Odaklanma, Öz Denetim, Sabır, Planlama → `focus`; Nezaket, Empati, Minnettarlık, Paylaşma, İletişim, Arkadaşlık → `kindness`.
  Kategori anahtarının kendisi (`home` …) ve İngilizce adlar (Teamwork, Stamina, Knowledge, Strength, Focus, Kindness) da kabul edilir.
  Eşleşmeyen (`Özel`, boş) beceri yıldızı vermez, yalnız XP/taş verir.
- **Sunucu tek biçim (uygulandı 23 Ekim 2026, `migrations/20261023020000_skill_keys.sql`):** `tasks.skill` ve `clinic_task_suggestions.skill` yazılırken
  yukarıdaki eski etiketler `public.skill_key()` ile anahtara çevrilir; uzman önerisinde eski `self` kategorisi `health` olur ve
  öneri kategorisi altı kategoriye açılır. Uygulanmadan önce ParentApp ve ClinicApp anahtarı Türkçe adla göstermelidir.
- Oyun kaydındaki eski yıldız anahtarları yeniye taşınır: `responsibility`, `independence` → `teamwork`; `calm` → `stamina`; `self_care` → `strength`.
- Her onaylı görev örneği becerisine **1 yıldız** ekler (oyun kaydında). Kademe: 5 yıldız bronz, 15 gümüş, 30 altın.
- Raporlar (ParentApp, ClinicApp) beceri dağılımını bu altı anahtarla gösterir; hiçbiri tanı ya da puan değildir.

## 5C. Ebeveynin Güneş Taşı ve hediye dükkânı (`migrations/20261027140000_parent_tasks_gifts.sql`, uygulandı 27 Ekim 2026; kullanıcı isteği 27 Ekim 2026)

- Ebeveyn, kendisine atanan görevde "Yaptım" deyince taş kazanır: kolay **1**, orta **2**, zor **3** (`stones_for_difficulty`, çocukla aynı). İnceleme yok. Geri alınırsa verilen düşer; görev silinirse kazanılan kalır.
- Ebeveynin taşı **ayrı defterdedir** (`parent_stone_ledger`); çocuğun ada ilerlemesine (`sun_stone_balance`) ve ödül bakiyesine (`stone_balance`) karışmaz.
- Tek harcama: **hediye**. Fiyat = oyundaki coin fiyatı / 10, yukarı yuvarlanır, en az 1 (ör. Yuvarlak gözlük 15 coin → 2 taş, Akvaryum 100 → 10). Dükkânda yalnız kalıcı eşyalar (giyilebilir, ev, süs); yiyecek, temizlik, tohum ve özel setler yok.
- Gerekçe: günde 1–2 ebeveyn göreviyle 1–2 haftada orta boy bir hediye; coin ekonomisini bozmaz (hediye çocuğun coin'ini artırmaz, eşyayı verir).
- **Hediye seviye kilidini aşar** (kullanıcı kararı 27 Ekim 2026, GameApp penceresi aracılığıyla; game-app 2bd61af): hediye edilen eşya hemen giyilir ya da yerleştirilir; hediye ev eşyası "Süsle" bölümünü Sv 4'ten önce açar. Dükkânda satın alma kilidi değişmez.
- **Ders uygulaması (`migrations/20261105200000_parent_lessons.sql`, uygulandı 5 Kasım 2026; kullanıcı kararı; `akislar.md` 22):** Gelişim › Ben'de "Bugün uyguladım" **uygulanan güne** 1 taş; aynı gün birden çok ders ya da ikinci dokunuş ek taş getirmez; **haftada (Pzt–Paz, Türkiye saati) en çok 3**. Dersi açmak ve "Öğrendim" taş getirmez. Hesap her işaretten sonra hafta için yeniden yapılır: hafta taşı = min(3, o hafta uygulanan farklı gün) (`parent_stone_ledger` `lesson` / `lesson_undo`); geri alınan gün düşer, hak boşalırsa haftanın başka günü sayılır. Gün en çok 6 gün geriye işaretlenir, ileri tarih yok. Taş ebeveynin cüzdanına gider; çocuğa hediyeyi ebeveyn bugünkü dükkândan kendisi seçer. Gerekçe: haftada 3 taş ≈ ayda bir orta boy hediye; görev taşının yanında küçük kalır, "uygulamak" ödüllenir, "okumak" değil.

## 5D. Arkadaşlar onaylanan maceralarla gelir (yalnız oyun; Oguz'un kararı 24 Aralık 2026)

- İlk arkadaş beşi arasından serbest seçilir (Seki önde). Öteki dördü sabit sırayla (Seki, Okti, Çıt, Tını, Kömür; seçilen atlanır)
  **toplam 3, 10, 20 ve 35 onaylı macerada** adaya gelir. Gelenler arasında geçiş her zaman serbest.
- İnci ve Güneş Taşı harcanmaz; süre, şans ve satın alma yok. Gelen arkadaş geri gitmez (ebeveyn onayı geri alsa da).
- Sayaç zorluktan bağımsız: her onaylı macera 1 sayılır. Hoş geldin görevi sayılmaz. Çocuk kaç macera kaldığını seçim ekranında ve
  Maceralar sayfasında görür.
- Yalnız oyun kaydında (`GameState.Friends`, `SkillState.Approved`); sunucu, Moyo Ebeveyn ve Moyo Mercek değişmez. Bu sürümden önce
  onaylanmış maceralar sayılır; o anda başka arkadaşla oynayan çocuk onu kaybetmez.

## 6. Seviye tablosu (`levels.json`, yalnız oyun)

En fazla seviye **15**. Büyüme evresi: Yavru Sv1, Genç **Sv5**, Yetişkin **Sv10**.

| Seviye | Bu seviyeye toplam XP | Sonrakine gereken |
|---|---|---|
| 1 | 0 | 100 |
| 2 | 100 | 135 |
| 3 | 235 | 182 |
| 4 | 417 | 246 |
| 5 | 663 | 332 |
| 6 | 995 | 448 |
| 7 | 1443 | 605 |
| 8 | 2048 | 817 |
| 9 | 2865 | 1103 |
| 10 | 3968 | 1489 |
| 11 | 5457 | 2010 |
| 12 | 7467 | 2714 |
| 13 | 10181 | 3664 |
| 14 | 13845 | 4946 |
| 15 | 18791 | — |

Seviyeyle açılanlar (özet; tam liste `levels.json` → `unlocks`): Sv1 ev, dükkân (temel yiyecek, sabun, gözlük), görev panosu, hindistan cevizi ve "pet'e yardım" oyunları · Sv2 yüzme koyu, kıyafet · Sv3 sörf, şapkalar, oyun kulübesi, renk eşleştirme · Sv4 domino, ev süsleme · Sv5 kayak tepesi, kule, Genç evre · Sv6 bahçe, tohumlar · Sv7 iskele, balık tutma · Sv8 koleksiyon kitabı, günlük etkinlik panosu · Sv9 özel setler · Sv10 Yetişkin evre, ev genişletme · Sv11 mağara · Sv12 festival · Sv13 dağ yürüyüşü · Sv14 özel pet seti · Sv15 deniz feneri, usta rozeti, final kutlaması.

Bahçe tarlası: Sv6'da 3, her iki seviyede +1, en fazla 6 (`Garden.PlotCountFor`).

---

## 7. Pet göstergeleri (yalnız oyun)

Dört gösterge (0–100): tokluk (`fullness`), temizlik (`cleanliness`), mutluluk (`happiness`), ev (`home`). Başlangıç her biri **80**.

| Ayar (`StatDecayConfig.Default`) | Değer |
|---|---|
| Saatte düşüş | **4** puan |
| Taban (altına inmez) | **10** |
| Bir takvim gününde en fazla düşüş (gösterge başına) | **60** puan (gün UTC'ye göre döner) |
| Üzgün eşiği | **30**'un altı |
| Saat geri alınırsa | Düşüş uygulanmaz |

| Eylem (`PetCare`) | Etki |
|---|---|
| Besle | Yiyeceğin etkisi (4.1). Tokluk ≥ **95** ise "zaten tok". |
| Yıka | Temizlik ürününün etkisi (4.1). |
| Oyna | Mutluluk +**12** |
| Evi düzenle | Ev +**10** |
| Ev eşyası yerleştir | Eşyanın etkisi, ilk yerleştirmede bir kez |
| Gece döngüsü | **Kapalı** (`NightCycle = false`); açılırsa 21:00–07:00 pet uyur |

Not: `PLAN.md` gösterge düşüşünde sunucu saatinin referans alınacağını yazar; kodda düşüş cihaz UTC saatiyle hesaplanır (doğrulanmalı).

---

## 8. Tutarsızlıklar ve açık noktalar

| # | Konu | Ayrıntı |
|---|---|---|
| E1 | ~~Görev ödülü üst sınırı~~ | **Karar (19 Ekim):** 0–50. SQL kısıtı uygulandı, ParentApp girişi sıkıştırıyor. |
| E2 | Sıfır fiyat | SQL `price >= 0` izin verir; oyun `Wallet.TrySpend` `unitPrice <= 0`'ı reddeder ve `GameData.Validate` "fiyat pozitif olmalı" der. Bugün 0 fiyatlı eşya yok. **Karar: fiyat > 0** (`game_items_price_positive`). |
| E3 | Adet sınırı | Sunucu 1–20; oyun `Wallet` yalnız `> 0` denetler. Bugün dükkân hep 1 alır. **Karar: oyun da 1–20 denetler** (`Wallet.TrySpend`). |
| E4 | `min_level` | Sunucuda tutulur ama `spend_coins` denetlemez; seviye yalnız oyunda bilinir. **Karar: sunucu denetler** — seviye, oyun kaydındaki `Xp.TotalXp` ve `game_levels` eşiklerinden (`child_level`); hata `level_locked`. Oyun harcamadan önce kaydı yedekler. |
| E5 | Plan adları eski | `PLAN.md` §3 `child_game_state`, `shop_prices`, `sync_game_state`, `game_config` adlarını kullanır; uygulanan SQL'de bunların yerine `game_saves`, `game_items`, `game_save_get/put` var; `game_config` (uzaktan XP sınırı/fiyat ayarı) **yok**. |
| E6 | ~~Onay sonrası ödül değişimi~~ | **Karar (19 Ekim):** geri alma verilen kadar düşer; görev/atama silinince coin kalır (bkz. 2.2). Uygulandı. |
| E7 | Bakiye ParentApp'te | ParentApp bakiyeyi `child_balance` ile okur; defter satırlarını (geçmiş) bugün göstermiyor (doğrulanmalı). |
| E8 | Klinik paylaşımı | Coin defteri uzmanla **paylaşılmaz** (klinik göçü, uygulandı). |
| E9 | ~~Komik eşyalar sunucuda yok~~ (24 Ekim 2026'da görüldü) | Oyunun `items.json`'ındaki 19 `fancy` eşya `game_items`'ta yoktu: gerçek sunucuda `spend_coins` bunlar için `unknown_item` dönüyordu. **Çözüm (öneri, 24 Ekim 2026; uygulandı 24 Ekim 2026):** `migrations/20261024110000_fancy_items_catalog.sql` 19 eşyayı `items.json`'daki fiyat ve seviyeyle ekler (liste §4.2; fiyat oyundaki gibi, yeni karar yok). Testler `test_fancy_items.sql` (19 eşya + satın alma, seviye kilidi, fiyat sunucuda) ve `test_items_catalog.sql` (bekçi: sunucu kataloğu = `items.json`). Uygulanana kadar gerçek sunucuda bu eşyalar alınamaz. |

---

> **ParentApp penceresinin önerileri (22 Ekim 2026, uygulanmadı).** Bölüm numaraları `P` ile başlar.

## P9. Güneş Taşı ile ödüller (uygulandı 22 Ekim 2026 — `migrations/20261022130000_sun_stones_rewards.sql`)

Taş kazanma canlıda (GameApp, `migrations/20261019030000_sun_stones.sql`). İki sayı: **kazanılan** (`child_me.sun_stones`, adaya yerleştirme; ödül/ceza değiştirmez) ve **harcanabilir** (`sun_stones_spendable`, `child_me.sun_stones_spendable`; ödüller ve taş düşme bununla).

**Hangi ekranda hangi sayı (kullanıcı kararı 2 Aralık 2026, "Yeni liste, Moyo Oyun 4" A; önceki durum: oyunun üst sayacı yerleştirilebilir taşı gösteriyordu, Moyo'dakiyle tutmuyordu):**

| Ekran | Gösterilen | Kaynak |
|---|---|---|
| Moyo › Ödüller (çocuğun bakiyesi) | harcanabilir | `sun_stones_spendable(p_child_id)` |
| Oyun › adadaki üst sayaç, Maceralar başlığı, Dükkân › Gerçek ödüller | **harcanabilir** (üçü aynı sayı, Moyo ile de aynı) | `child_me.sun_stones_spendable` (her eşitlemede; sunucudan henüz gelmediyse kazanılan toplam) |
| Oyun › adaya koyma: sisli yerin rozeti, "Taşı koy" düğmesi, "Adaya götür" düğmesi | **adaya konabilecek** = kazanılan + hediye − yerleştirilen (§5A) | oyun kaydı |

Tek istisna §5A'daki hediye taş: adaya konana kadar oyunun sayacı 1 fazla görünür (Moyo'da görünmez). Adaya koymak harcamak değildir (sayaç değişmez); ödül almak adaya konabilecek taşı azaltmaz. Sunucu değişmedi. Oyunda kural `Logic/Island/SunStones.cs` `SunStoneBook.Counter` (testli).

İkinci para; coin'den ayrı defter (`sun_stone_ledger`). Coin oyun içi dükkân için, Güneş Taşı **gerçek hayat ödülleri** için.

| Kural | Değer |
|---|---|
| Kazanç | Yalnız onaylanan gerçek görev: zorluk kolay **1**, orta **2**, zor **3** taş (atamadaki `difficulty`) |
| Geri alma | Onay geri alınırsa o tamamlama için verilen net taş düşülür; görev/atama silinirse kalır (coin kuralıyla aynı) |
| Ödül fiyatı | Eşya/etkinlik: 1–500 taş. Değiş tokuş (uygulamalarda görünen ad; kodda `exchange`): "N taş = M dakika ekran süresi" ya da "N taş = M TL harçlık", 1–20 kez alınır. Ebeveyn belirler; aile başına en çok 100 ödül |
| Harcama | Ödül verilince/onaylanınca; bakiye eksiye düşmez (çocuk satırı kilitlenerek denetlenir) |
| Ceza (taş düşme) | Ebeveyn 1–100 taş, isteğe bağlı neden (≤ 200); bakiyeden fazla düşülemez; çocuğa bildirim gider |
| Çocuk isteği | Bakiye yetmeli; en çok 5 bekleyen istek; aynı ödüle tek bekleyen istek; taş onayda düşer. Oyunda istek özelliği birkaç seviye sonra açılır (seviye oyun verisinde; sunucu seviye denetlemez). Çocuğun **ilk** isteği ebeveynlere bir kez "İlk ödül talebi" olarak bildirilir (`data.first = true`; göç `20261024100000`, `akislar.md` P11) |
| Başlangıç | 0. Uygulanmadan önce onaylanmış görevler taş vermez (geriye dönük yok) |

Adaya yerleştirme kazanılan toplamla sürer; ödül harcaması ve ceza adadaki ilerlemeyi geri almaz.

### Ödül kullanım ilkeleri (ParentApp, 21 Ekim 2026)

- Ebeveyn ödül listesini ve fiyatları belirler; çocuk taşı yetince listeden **ister**, ebeveyn **onaylar** (karma model). Aynı anda tek bekleyen istek önerilir (GameApp).
- Ödül, çocuğun zorlandığı işlere bağlanır; zaten severek yaptığı işlere bağlanmaz.
- Taş düşürme yalnız önceden konuşulmuş kurallar için ve seyrek: ParentApp, bir çocuk için son 7 günde düşürülen taş (yeni düşürme dahil) × 4 > kazanılan görev taşı olursa taş düşürme sayfasında uyarı gösterir (engellemez). Düşürme Ödüller ekranının üstünde değildir (kullanıcı kararı 3 Kasım 2026; benchmark Greenlight / ClassDojo): çocuğun bakiyesine dokununca o çocuğun Güneş Taşı hesabı açılır (hareketler), altta küçük "Güneş Taşı düşür" bağlantısı. Ebeveyn ekranlarında "taş" yerine **"Güneş Taşı"** yazılır (yalnız dar rozet ve tablo başlıklarında kısa "taş").
- İlk kullanımda kısa ipuçları (ödül oluşturma, ödül verme, taş düşürme, istek kararı) bir kez gösterilir; metinler `parent-app/src/data/rewardTips.ts`.

## 9. Abonelik fiyatları (gerçek para; kullanıcı kararı 20 Kasım 2026)

Coin, XP ve Güneş Taşı paraya bağlı değildir; bu bölüm yalnız App Store aboneliklerinin fiyatıdır. Fiyatlar **KDV dahil**, Türkiye mağazası. Yıllık = aylığın 10 katı (12 ay kullanılır, 10 ay ödenir; fark %16,67). Tanıtımda **"12 ay, 10 ay fiyatına"** ve yanında yıllık toplam ile aylık karşılığı ("₺X/yıl · ayda ₺Y'ye gelir"); "ücretsiz", "bedava", "indirim" ya da "%17" denmez (Oguz, 28 Aralık 2026; `hukuk/45` 1.5).

| Ürün | App Store ürün kimliği | Aylık | Yıllık | Yıllığın aylık karşılığı |
|---|---|---|---|---|
| Moyo Premium (Moyo Ebeveyn, bütün aile) | `parentapp.premium.monthly` / `parentapp.premium.yearly` | 349,99 TL | 3.499,99 TL | 291,67 TL |
| Moyo Mercek Pro (1 uzman; 1 Aralık 2026'ya kadar adı "Bireysel") | `com.clinicapp.uzman.solo.monthly` / `.solo.yearly` | 1.199,99 TL | 11.999,99 TL | 1.000,00 TL |
| Moyo Mercek Klinik (10 uzmana kadar) | `com.clinicapp.uzman.clinic.monthly` / `.clinic.yearly` | 3.999,99 TL | 39.999,99 TL | 3.333,33 TL |
| Moyo Oyun | — | Ücretsiz | — | — |

- **Nerede yazılı:** App Store Connect (asıl satış fiyatı; iOS uygulamaları fiyatı mağazadan okur, sabit yazmaz) · `billing_plans.price_try` (yalnız Moyo Mercek web panelinin gösterdiği fiyat; `migrations/20261120130000_billing_prices.sql`, uygulandı 20 Kasım 2026) · tanıtım sayfaları (Moyo Mercek `site/assets/site.js` `MERCEK_PRICES`, Moyo Ebeveyn fiyat sayfası `clinic-app/tools/cati-sayfa/f-metin.json` → `parent-app/site/moyo`). Fiyat değişirse bu dört yer birlikte değişir.
- **Ücretsiz planlar (kullanıcı kararları 30 Kasım 2026: Moyo Mercek 17, 20; Moyo Ebeveyn 7; `migrations/20261201120000_free_plans.sql`, uygulandı 7 Aralık 2026; bu madde aşağıdaki "Deneme" maddesinin yerine geçer):**
  - **Moyo Ebeveyn ücretsiz.** Abonelik satılmaz (App Store Connect'te iki ürün satıştan kaldırılır; kullanıcı), satın alma kodu silinmez, bayrak `parent_paywall` ile gizlenir (`admin.md`). Sunucu kısıtı kapalı kalır (`billing.enforce = false`). Aile davet ödülü kapanır (`billing.referral = false`). Moyo Premium fiyatı tabloda ileride açılırsa diye durur.
  - **Moyo Mercek: ücretsiz plan + ücretli paketler (Pro, Klinik), deneme yok.** Ad kararı (kullanıcı, 1 Aralık 2026, Moyo Mercek 9: "Pro uygun"): ücretli bireysel paketin görünen adı **Pro** (eski "Bireysel"), ekip paketi **Klinik** kalır; ürün kimlikleri değişmez; uygulamada ad tek yerde (`clinic-app` `src/lib/planName.ts`); App Store'daki görünen adlar ve yasal metin ücretsiz plan günüyle birlikte değişir. Sunucudaki teknik değer `tier = 'premium'` (Pro ya da Klinik) aynı kalır. Ücretsiz planda her özellik açık, sınır **3 aile** (kullanıcı kararı 7 Aralık 2026; önceki 5; çocuk sayısı fark etmez; ekip hesabında kliniğin toplamı). 4. aile için doğrudan ücretli paket (Pro ya da Klinik; fiyatlar tablodaki gibi). Ücretli paket biterse klinik ücretsiz plana düşer: paylaşımı süren ailelerden ilk bağlananlardan 3'ü açık kalır, ötekiler **kilitli** görünür (uzman verisini göremez, bildirim almaz), veri silinmez; ücretli paket alınınca hemen açılır. 14 günlük deneme kalkar; **deneme düzeni tümüyle kalktı (kullanıcı kararı 7 Aralık 2026):** SQL uygulanınca süren denemeler de ücretsiz plana geçer, uygulamalarda deneme sayacı ve "deneme bitiyor" hatırlatması yok; yönetim panelinden verilen süreli sınırsız erişim (destek aracı) durur, uygulamada sayaçsız tek satırla görünür. App Store ürün kimlikleri değişmez.
  - Tanıtım sayfaları, mağaza metinleri ve yasal metinler buna göre değişir (`hukuk_notlari.md` U).
- **Deneme:** Moyo 14 gün, Moyo Mercek 14 gün. Başka bir ailenin davet koduyla gelen Moyo ailesi **+7 gün** (21 gün) alır: bu ayrı bir deneme kuralı değil, "Aile davet et" programının davet edilene ödülüdür (davet eden, o aile ödeyince 1 ay kazanır; `hukuk_notlari.md` J3). Kullanıcı kararı 20 Kasım 2026: +7 gün kalır, herkese 14 güne eşitlenmez (eşitlenirse davet edilenin kodu girmek için sebebi kalmaz, davet edenin ödülü de işlemez). Dil: "Deneme 14 gün; bir ailenin davet koduyla +7 gün." Denemelerin ikisi de kartsız ve sunucuda; App Store ürününe ayrıca ücretsiz deneme (Introductory Offer) eklenmez.
- **Açık (lansmandan önceki son iş, `DURUM.md` HATIRLATMA):** uzmana bağlı ailenin ne ödeyeceği (bugün uzman ödüyorsa aile ücretsiz, `family_access_of` durum `clinic`).
- Önceki taslak (22 Ekim 2026): Moyo Mercek 749,99 / 7.499,99 / 2.999,99 / 29.999,99; Moyo için 249,99 / 1.499,99 önerisi ve tanıtım sayfasındaki 349 TL yer tutucusu bu kararla kapandı.
