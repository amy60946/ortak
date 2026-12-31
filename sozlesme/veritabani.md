# Veritabanı sözleşmesi (tablolar, fonksiyonlar, erişim kuralları)

Üç uygulama (GameApp oyunu, ParentApp, ClinicApp) **tek bir Supabase projesini** kullanır:
`https://uhelhxqgpcjemadhsifx.supabase.co`. Aralarındaki bütün iletişim bu veritabanı üzerinden olur.

Kaynak:
- `parent-app/supabase/migrations/20261013000000_init.sql` (temel şema)
- `parent-app/supabase/migrations/20261014000000_task_repeat_order.sql` (görev tekrarı ve sırası)
- `game-app/supabase/proposed/20261015000000_pofi_game.sql` (oyun eklemeleri, M4; 15 Ekim 2026'da uygulandı)
- `ortak/supabase/migrations/20261019000000_clinic.sql` (klinik; 19 Ekim 2026'da uygulandı); `parent-app/src/lib/clinic.ts`, `clinic-app/src/lib/clinic.ts`
- `parent-app/src/store.tsx`, `parent-app/src/lib/auth.tsx`
- `game-app/Assets/_Pofi/Scripts/Logic/Services/Supabase/SupabaseGameService.cs`, `SupabaseAuthService.cs`
- `game-app/docs/M4_SUNUCU_ONERISI.md`, `M4_UYGULAMA.md`, `parent-app/docs/SUPABASE.md`, `parent-app/docs/DURUM.md`

Son güncelleme: 2026-10-19

---

## 0. Kısaltmalar ve temel kavramlar

| Kavram | Anlamı |
|---|---|
| **Oyun** | GameApp (GameApp, Unity C#). Çocuk **anonim Supabase oturumu** açar, giriş koduyla bir `children` satırına bağlanır (`children.user_id = auth.uid()`). |
| **ParentApp** | Ebeveyn uygulaması (Expo). E-posta/şifre ile giriş; her ebeveyn bir `profiles` satırıdır ve bir aileye (`family_id`) bağlıdır. |
| **ClinicApp** | Uzman paneli (Expo: web + iPad). Tabloları aşağıda 4. bölümde (uygulandı). |
| `my_family_id()` | Oturumdaki **ebeveynin** ailesi (`profiles.family_id`). |
| `my_child_id()` | Oturumdaki **çocuğun** kimliği (`children.user_id = auth.uid()`). |
| `my_any_family_id()` | Ebeveyn ya da çocuk fark etmeksizin oturumun ailesi. |
| RLS | Satır düzeyi güvenlik. Her tabloda açıktır; politikalar "kim hangi satırı görür/yazar" kuralıdır. |
| `security definer` | Fonksiyon kendi yetkisiyle çalışır (RLS'yi aşar); içerideki kontroller güvenliği sağlar. |

Anahtarlar: istemcilere yalnız **publishable/anon** anahtar girer. `service_role` / `sb_secret_` hiçbir uygulamada yoktur
(oyunda `ServerConfig.LooksSecret` gizli anahtarı reddeder).

---

## 1. Uygulanmış — tablolar

"Yazar / Okur" sütunları: **O** = Oyun, **P** = ParentApp, **K** = ClinicApp (aşağıda 4. bölüm).
"Sunucu" = yalnızca tetikleyici/fonksiyon yazar, istemci doğrudan yazamaz.

### 1.1 Temel şema (ParentApp göçleri)

| Tablo | Amaç | Önemli sütunlar | Yazar | Okur |
|---|---|---|---|---|
| `families` | Aile | `id`, `name` (varsayılan `'Ailem'`), `created_by` | Sunucu (kayıtta `handle_new_user`); P yalnız `name` günceller | P (kendi ailesi), O (çocuğun ailesi, `my_any_family_id`) |
| `profiles` | Ebeveyn profili (auth.users ile bire bir) | `id` (= auth.users.id), `family_id`, `nickname` (`'Ben'`), `name`, `avatar` (`'erkek'`) | Sunucu (kayıt, `join_family`); P yalnız `nickname`, `name`, `avatar` | P (kendisi + aynı ailedeki ebeveynler) |
| `children` | Çocuk | `id`, `family_id`, `name` (1–60 karakter), `avatar`, `gender` (`'kız'`/`'erkek'`/null), `birthday`, `user_id` (oyunun anonim oturumu; unique), `age_band` (M4) | P (ekle/düzenle/sil; `user_id` hariç); `user_id` yalnız `redeem_child_code` / `unlink_child_device` ile | P (aile), O (yalnız kendi satırı: `user_id = auth.uid()`) |
| `tasks` | Görev (tekrarlı görev **tek satır**) | `title` (1–120), `emoji` (`'⭐'`), `skill`, `description`, `start_date`, `recurring`, `end_date`, `reminder` (`HH:MM`), `requires_review` (varsayılan `true`), `repeat_kind`, `repeat_days`, `sort_order` | P | P, O (yalnız kendisine atanmışlar; oyun pratikte `child_tasks` RPC'si üzerinden okur) |
| `task_assignments` | Görev ↔ çocuk ataması ve ödülü | PK (`task_id`, `child_id`), `family_id`, `difficulty` (`easy`/`medium`/`hard`), `coins` (0–50) | P | P, O (kendi atamaları) |
| `completions` | Bir görevin bir gündeki durumu | `task_id`, `child_id`, `date`, `status`, `parent_note` (M4, ≤ 300), `reviewed_at`, `reviewed_by`, `created_at`; `20261027130000`, uygulandı: `motivation` (1–5), `stones` (0–6); **unique (`task_id`, `child_id`, `date`)** | O (`child_set_status` RPC'si), P (doğrudan + `review_completion`) | P, O (kendi satırları) |
| `messages` | Posta (ebeveyn ↔ çocuk) | `child_id`, `sender` (`parent`/`child`), `sender_id`, `kind` (`text`/`image`/`audio`), `body` (≤ 2000), `media_path`, `duration_ms` | P (sender=`parent`); çocuk (sender=`child`) RLS ile izinli | P, çocuk (kendi mesajları) |
| `saved_templates` | Kaydedilen hazır/özel görev şablonları | `template_key` (ör. `t1`), `is_custom`, `saved`, `title`, `emoji`, `category` (`home`/`mind`/`learn`/`self`), `difficulty`, `skill` | P | P |
| `task_templates` (uygulandı `20261023010000`, 23 Ekim 2026) | Ev Görevleri şablon kataloğu (Türkçe; `gorev_sablonlari.md`; sürüm 2 temizliği `migrations/20261023030000`) | `key` (`gs_<kategori>_<sıra>`), `title`, `emoji`, `category` (ana = beceri), `categories` (süzgeç etiketleri), `age_bands` (K/A/B/C), `difficulty`, `coins`, `skill`, `sort`, `active` | yalnız göç | P, K, O (oturumlu herkes okur; RLS select `active`) |
| `invite_codes` | İkinci ebeveyn daveti ve çocuk giriş kodu | `code` (`^[A-Z0-9]{6}$`), `family_id`, `kind` (`parent`/`child`), `child_id` (yalnız `child` türünde dolu), `expires_at`, `used_at`, `used_by` | Sunucu (yalnız fonksiyonlarla) | P (kendi ailesinin kodları) |

Notlar:
- **Oyunda Posta yok:** Oyun kodunda `messages` tablosunu kullanan bir yer bulunamadı. RLS çocuğun okuyup göndermesine izin verir; bugün yalnız ParentApp kullanır.
- Görev tekrarı (`20261014000000_task_repeat_order.sql`): `repeat_kind` ∈ `daily`/`weekly`/`monthly` (varsayılan `daily`); `repeat_days` haftalıkta 1 = Pazartesi … 7 = Pazar, aylıkta 1 … 31 (ayda o gün yoksa ayın son günü). `sort_order` küçük olan üstte.
- **Realtime** yayını: `messages`, `completions`, `tasks`, `task_assignments`, `children`. ParentApp bunları dinler; oyun Realtime kullanmaz (senkron sırasında RPC ile çeker).
- **Storage** kovası `mail` (gizli, en fazla 10 MB; jpeg/png/heic/webp ve mp4/m4a/x-m4a/aac/mpeg). Dosya yolu `<family_id>/<dosya>`. Aile (ebeveyn **ve** çocuk) okur/yükler; yalnız ebeveyn siler. **uygulandı 22 Kasım 2026, `migrations/20261121100000` (§37):** ebeveyn okur/yükler; çocuk cihazı yalnız kendi mesajının dosyasını ve kendi fotoğrafını okur, yüklemez.

### 1.2 Oyun eklemeleri (M4, uygulandı)

| Tablo / sütun | Amaç | Önemli sütunlar | Yazar | Okur |
|---|---|---|---|---|
| `children.age_band` | Ebeveynin seçtiği yaş grubu (isteğe bağlı) | `'K'` (≤5) / `'A'` (6–8) / `'B'` (9–12) / `'C'` (13+) / null = otomatik (doğum gününden, `durumlar.md` §4) | P (doğrudan sütun izni + `set_child_age_band`) | O (`redeem_child_code`, `child_me` yanıtında), P |
| `completions.parent_note` | Ebeveynin ret/onay/tekrar dene notu | ≤ 300 karakter | P (`review_completion`) | O (`child_tasks`), P |
| `completions.motivation` (uygulandı 27 Ekim 2026) | "Motive etmek ne kadar zordu?" ebeveyn gözlemi | 1 çok kolay … 5 çok zor, null = yanıtsız | P (`review_completion`) | P, K (bağlı ve rızalı; "tamamlama: bağlı klinik okur") |
| `completions.stones` (uygulandı 27 Ekim 2026) | Onayda verilen Güneş Taşı | 0–6, null = zorluğa göre (yalnız `approved`'da dolu) | P (`review_completion`) | P, K |
| `coin_ledger` | Coin defteri. Bakiye = `sum(amount)` | `id` (bigserial), `family_id`, `child_id`, `amount` (≠ 0), `reason` (`task`/`task_undo`/`spend`/`adjust`; öneri §12: + `welcome`), `ref`, `item_id`, `quantity`; **unique (`child_id`, `reason`, `ref`)** | **Sunucu** (tetikleyici `completions_coin` + `spend_coins`; öneri §12: `claim_welcome_coins`). İstemci yazamaz. | P (aile), O (kendi satırları; pratikte bakiye `child_me` ile gelir) |
| `sun_stone_ledger` | Güneş Taşı defteri (`20261019030000_sun_stones`, uygulandı 19 Ekim). Toplam = `sum(amount)` (en az 0) | `family_id`, `child_id`, `amount` (≠ 0), `reason` (`task`/`task_undo`/`adjust`), `ref`; unique (`child_id`, `reason`, `ref`) | yalnız tetikleyici `completions_sun_stone` | P (aile), O (kendi) |
| `game_items` | Dükkân fiyatları (**sunucu esas**) | `item_id` (PK), `price` (≥ 0), `min_level` (varsayılan 1) | Sunucu (SQL ile tohumlanır; istemci yazamaz) | Herkes (oturum açmış) |
| `game_levels` | Seviye eşikleri (`20261019020000_server_rules`, uygulandı 19 Ekim) | `level` (PK), `total_xp` | Sunucu (SQL ile tohumlanır; `levels.json` ile aynı) | Herkes (oturum açmış) |
| `code_attempts` | Hatalı kod denemeleri (`20261019020000_server_rules`, uygulandı 19 Ekim) | `user_id`, `at` | yalnız `redeem_child_code` | kimse (RLS açık, politika yok) |
| `review_child_codes` | App Review kalıcı çocuk kodu (uygulandı 22 Kasım 2026, `migrations/20261110200000_review_child_code`, akış `akislar.md` 2.0a) | `code` (`^O[A-Z0-9]{5}$`), `child_id`, `active`, `note`, `created_at`, `last_used_at`, `use_count` | yalnız `review_code_set` / `review_code_off` (SQL Editor) ve `redeem_child_code` | kimse (RLS açık, politika yok) |
| `game_saves` | Oyun kaydı yedeği | `child_id` (PK), `family_id`, `data` (jsonb, en fazla 262 144 bayt), `updated_at` | O (`game_save_put`) | O (`game_save_get`), P (aile; ParentApp bugün okumuyor) |

`game_items` içeriği oyunun `Resources/Data/items.json` dosyasıyla birebir aynıdır (48 eşya; fiyat ve seviye 2026-10-19'da karşılaştırıldı, fark yok). Liste: `ekonomi.md`.
Oyuna 23 Ekim'de eklenen 19 komik eşya (`fancy`) için öneri `migrations/20261024110000_fancy_items_catalog.sql` (uygulandı 24 Ekim 2026; §13). Bekçi testi `test_items_catalog.sql` sunucu kataloğunu `items.json` ile karşılaştırır.

---

## 2. Uygulanmış — fonksiyonlar (RPC)

"Çağıran": **O** = Oyun, **P** = ParentApp, **iç** = yalnız politika/diğer fonksiyonlar (istemciye kapalı ya da kullanılmıyor).

### 2.1 Temel şema

| Fonksiyon | Dönüş | Çağıran | Ne yapar |
|---|---|---|---|
| `create_invite_code(p_kind text default 'parent', p_child_id uuid default null)` | `table(code text, expires_at timestamptz)` | P | Ebeveyn oturumu gerekir. `parent` (ikinci ebeveyn) ya da `child` (çocuk girişi) kodu üretir. **24 saat** geçerli, tek kullanımlık. `child` türünde aynı çocuğun kullanılmamış eski kodları silinir. Ailenin süresi dolmuş kullanılmamış kodları temizlenir. |
| `join_family(p_code text)` | `uuid` (yeni aile); öneride `json {family_id}` + kod deneme sınırı (bölüm 9) | P | İkinci ebeveyn davet koduyla aileye katılır. Eski ailesinde başka ebeveyn yoksa eski aile ve tüm verisi silinir. |
| `redeem_child_code(p_code text)` | `json {child_id, family_id, name, avatar, age_band}` | O | Anonim oturum gerekir; ebeveyn hesabıyla çağrılamaz. Kodu tüketir, `children.user_id = auth.uid()` yapar (aynı oturumun önceki çocuk bağlantısı kaldırılır). M4 ile yanıta `age_band` eklendi. Öneri `20261019020000_server_rules`: hatalı kod 400 `{error:'invalid_code'}`, 15 dk'da 10 hata → 429 `{error:'too_many_attempts'}` (`code_attempts`, RLS açık, politika yok). |
| `review_code_set(p_parent_email text, p_child_name text, p_note text default 'App Review')` / `review_code_off(p_code text)` | `text` kod / `boolean` | yalnız sunucu (SQL Editor) | İnceleme ailesinin çocuğuna kalıcı kod verir (eskisini kapatır) / kapatır. `redeem_child_code` aile kodu bulamazsa etkin inceleme koduna bakar (kod tükenmez). Öneri `20261110200000_review_child_code`. |
| `delete_account()` | `void` | P | Hesabı siler; ailede başka ebeveyn yoksa ailenin tüm verisi de silinir (Storage dosyaları önce uygulama tarafından silinir). |
| `my_family_id()`, `my_child_id()`, `my_any_family_id()` | `uuid` | iç | Politikalarda oturumun ailesi / çocuğu. |
| `task_family(uuid)`, `child_family(uuid)`, `task_assigned_to_me(uuid)` | `uuid` / `boolean` | iç | Politikalarda tablolar arası kontrol. |
| `child_may_complete(p_task_id, p_status)` | `boolean` | iç | Eskiden çocuğun doğrudan `completions` yazımında izindi. **`20261022150000_security_game` (uygulandı 22 Ekim):** çocuk doğrudan yazım politikaları kaldırılır, bu fonksiyon kimseye açık değildir; çocuk yalnız `child_set_status` ile yazar. |
| `random_code()` | `text` | iç | 6 karakter, alfabe `ABCDEFGHJKMNPQRSTUVWXYZ23456789` (I, L, O, 0, 1 yok). |
| `handle_new_user()` (tetikleyici) | — | iç | Yeni **anonim olmayan** kullanıcıda aile + profil oluşturur. Anonim (çocuk) oturumlarda hiçbir şey yapmaz. |
| `set_updated_at()` (tetikleyici) | — | iç | `profiles`, `tasks` için `updated_at`. |

### 2.2 Oyun eklemeleri (M4)

| Fonksiyon | Dönüş | Çağıran | Ne yapar |
|---|---|---|---|
| `child_me()` | `json {child_id, name, avatar, age_band, balance, sun_stones}` (`sun_stones`: `20261019030000_sun_stones` (uygulandı)) | O | Oturumdaki çocuk + coin bakiyesi. Bağlantı yoksa hata `42501` ("Bağlantı yok"). Oyun bakiyeyi buradan alır. |
| `child_tasks(p_from date, p_to date)` | `table(task_id, date, title, description, emoji, coins, recurring, repeat_kind, requires_review, status, parent_note, skill, difficulty, reminder, routine_id, routine_title, routine_icon, routine_position)` (`skill`, `difficulty`: `20261019030000_sun_stones` (uygulandı); `reminder`: `20261022210000` (uygulandı); `routine_*`: `20261028210000_child_tasks_routine` (uygulandı), rutinsiz görevde null) | O | Tarih aralığındaki görev **örnekleri** (en fazla 31 gün). Tekrarlar sunucuda açılır (`task_occurs_on`). Kayıt yoksa `status = 'assigned'`. Sıra: gün, sonra `sort_order`. Oyun dünden 7 gün sonrasına kadar çeker. |
| `task_templates_for(p_category text, p_band text)` | `setof task_templates` | P, K | Süzgeç: kategori etiketlerde ve yaş grubu (null = hepsi), `sort` sırasıyla. anon çağıramaz. |
| `skill_key(p)` | P, K, O (uygulandı: `migrations/20261023020000_skill_keys.sql`, 23 Ekim 2026) | Eski beceri etiketi → anahtar (`teamwork` … `kindness`); eşleşmeyen aynen. Tetikleyiciler `tasks_skill_key`, `cts_skill_key` yazarken uygular |
| `child_set_status(p_task_id uuid, p_date date, p_status text)` | `text` (yazılan durum) | O | Çocuğun niyeti: `pending` (yaptım), `declined` (yapamam), `assigned` (geri al → kaydı siler). Ebeveyn karar verdiyse (`approved`/`rejected`) hata. İnceleme gerektirmeyen görevde `pending` → `approved` yazılır. Gelecek gün (`> current_date + 1`) ve (`20261019020000_server_rules`, uygulandı 19 Ekim) iki gün öncesi ve daha eskisi (`< current_date - 1`) işaretlenemez. |
| `spend_coins(p_tx text, p_item_id text, p_quantity integer)` | `json {ok, error, balance}` | O | Harcama. Fiyat `game_items`'tan; `p_tx` 8–64 karakter, aynı `p_tx` ikinci kez düşmez (idempotent); `p_quantity` 1–20; bakiye eksiye düşmez. `error` ∈ `null`/`unknown_item`/`not_enough_coins`. Öneri `20261019020000_server_rules`: `min_level > child_level` → `level_locked`. |
| `game_save_get()` | `jsonb` (yoksa null) | O | Oyun kaydı yedeğini okur. |
| `game_save_put(p_data jsonb)` | `void` | O | Yedeği yazar (en fazla 262 144 bayt). |
| `set_child_age_band(p_child_id uuid, p_band text)` | `void` | P | Grubu yazar (`K`/`A`/`B`/`C`; null = otomatik). |
| `review_completion(p_task_id, p_child_id, p_date, p_status, p_note default null, p_motivation default null, p_stones default null)` | `void` | P | Ebeveyn kararı: `approved`/`rejected`/`pending`/`retry` (`20261027130000`, uygulandı: + `retry`, motivasyon 1–5, taş 0–6; retry yalnız bugün, hint `retry_past`). Kayıt yoksa oluşturur; `parent_note`, `reviewed_at`, `reviewed_by` yazar. ParentApp onay ve ret için bunu çağırır (19 Ekim kararı). Eski 5 parametreli çağrılar aynen çalışır. |
| `unlink_child_device(p_child_id uuid)` | `void` | P | `children.user_id = null`. Oyun bir sonraki kontrolde "bağlantın kapatıldı" der. |
| `child_balance(p_child_id uuid)` | `integer` | P | Aynı ailedeki çocuğun coin bakiyesi. |
| `suggest_age_band(p_birthday date)` | `text` | P, iç | `age_band(p_birthday)` ile aynı (eski ad, korunur). |
| `age_band(p_birthday date, p_on date default null)` | `text` | P, iç | Yaş grubunun tek kaynağı: < 6 `K`, < 9 `A`, < 13 `B`, aksi `C`; doğum günü yok `A`; gün yoksa Türkiye'nin bugünü (`20261023040000`). |
| `age_years(p_birthday date, p_on date default null)` | `integer` | P, iç | Verilen gündeki gerçek yaş (analiz ve raporlar bunu kullanır). |
| `child_age_band(uuid)`, `coin_balance(uuid)` | `text` / `integer` | iç | İstemciye kapalı. |
| `task_occurs_on(t tasks, d date)` | `boolean` | iç | Görev o gün var mı (tek seferlik: başlangıç günü; tekrarlı: günlük / haftanın / ayın günleri; ayda olmayan gün → ayın son günü). |
| `completions_coin_trigger()` (tetikleyici `completions_coin`) | — | iç | `approved`'a geçişte `+coins` (`reason='task'`), `approved`'dan çıkışta ya da silinişte `-coins` (`reason='task_undo'`). Onayda tutar o andaki `task_assignments.coins`; geri almada o tamamlama için verilmiş net tutar, görev/atama silinmişse geri alma yok (`20261019100000_task_rewards.sql`, uygulandı). Ayrıntı: `ekonomi.md`. |

### 2.3 Oyunun doğrudan tablo okuması
- `GET /rest/v1/children?select=id&user_id=eq.<uid>`: Oyun bağlantının hâlâ açık olup olmadığını böyle denetler (`SupabaseAuthService.ValidateAsync`). Boş liste = bağlantı kaldırıldı (`Revoked`).

---

## 3. RLS ilkeleri (uygulanmış)

| Kim | Ne görür / ne yapar |
|---|---|
| **Ebeveyn** | Yalnız kendi ailesinin satırları (`family_id = my_family_id()`): çocuklar, görevler, atamalar, tamamlamalar, mesajlar, şablonlar, kodlar (yalnız okur), coin defteri (yalnız okur), oyun kayıtları (yalnız okur). Aynı ailedeki diğer ebeveyn profillerini görür. `families.name` ve kendi profilinin `nickname/name/avatar` alanlarını değiştirebilir. `children.user_id` sütununa doğrudan yazamaz. |
| **Çocuk (oyun, anonim oturum)** | Yalnız kendi `children` satırı; kendisine atanmış görevler ve atamalar; kendi tamamlamaları (okur; yazım **yalnız `child_set_status` RPC'si** ile — dün/bugün/yarın, ebeveyn kararı değişmez; doğrudan insert/delete `20261022150000_security_game` ile kapandı); kendi mesajları (okur, `sender='child'` ile gönderir); kendi coin defteri ve oyun kaydı (yalnız okur). Coin ekleyemez, fiyat belirleyemez. |
| **Herkes (oturum açmış)** | `game_items` (fiyat listesi) okunur. |
| **İstemci hiçbir zaman** | `invite_codes`, `coin_ledger`, `game_items`, `game_saves`, `families`(ekleme/silme), `profiles`(ekleme/silme) tablolarına doğrudan yazamaz. Bunlar yalnız fonksiyon/tetikleyiciyle değişir. |

---

## 4. Klinik (ClinicApp) — uygulandı

> **Uygulandı (19 Ekim 2026).** Kaynak: `supabase/migrations/20261019000000_clinic.sql`.
> Önkoşul: 1–2. bölümdeki şema. ParentApp'in "Aile › Hesap › Uzmanım" ekranı (aynı dalda, `src/lib/clinic.ts`) bu tabloları kullanır.
> İlkeler (SQL başlığından): uzman çocuğun verisini **yalnız ebeveynin açık rızasıyla** (`clinic_links.status = 'active'`) görür; ebeveyn rızayı her an geri alır; uzman **yalnız okur** (görev, tamamlama, ABC) ve görev **önerir**; Posta ve coin defteri uzmanla paylaşılmaz; klinik notları ve hedef puanları ailede görünmez.

### 4.1 Tablolar

| Tablo | Amaç | Önemli sütunlar | Yazar | Okur |
|---|---|---|---|---|
| `clinics` | Klinik | `name` (1–120), `plan` (`trial`/`solo`/`clinic`/`small`/`business`/`custom`/`inactive`, varsayılan `trial`), `seat_limit` (varsayılan 10 öneride; 1–1000), `trial_ends_at` (varsayılan +7 gün öneride; eskiden 14), üyelik alanları bölüm 8 | Sunucu (kayıtta); K sahibi yalnız `name`; plan/koltuk yalnız service role | K (kendi kliniği) |
| `clinicians` | Uzman (auth.users ile bire bir) | `id`, `clinic_id`, `name` (≤ 80), `title` (≤ 80), `role` (`owner`/`member`) | Sunucu (kayıtta); K yalnız kendi `name`, `title` | K (aynı klinik) |
| `clinic_invites` | Klinik davet kodları | `code`, `clinic_id`, `clinician_id`, `kind` (`family`/`clinician`), `label` (≤ 60), `expires_at` (varsayılan **+7 gün**), `used_at`, `used_by` | Sunucu (`clinic_create_invite`) | K (kendi kliniği) |
| `clinic_links` | **Rıza bağlantısı** klinik ↔ çocuk | `clinic_id`, `clinician_id`, `family_id`, `child_id`, `label`, `status` (`active`/`revoked`), `consent_by`, `consent_at`, `revoked_at`, `revoked_by`; bir klinik–çocuk çifti için tek `active` satır | Sunucu (`redeem_clinic_invite`, `revoke_clinic_link`); K yalnız `label`, `clinician_id` | K (kendi kliniği), P (kendi ailesi) |
| `clinic_notes` | Uzman notları (aile görmez) | `link_id`, `clinic_id`, `author_id`, `body` (1–4000), `goal_id` (isteğe bağlı, §27) | K | K |
| `clinic_goals` | Hedef (GAS) | `link_id`, `title` (1–120), `description` (≤ 600), `archived` | K | K |
| `goal_ratings` | Haftalık hedef puanı | PK (`goal_id`, `week`), `week` (haftanın pazartesisi), `rating` (−2 … +2), `note` (≤ 300) | K | K |
| `abc_events` | Davranış kaydı (Öncesi–Davranış–Sonucu) | `family_id`, `child_id`, `occurred_at`, `antecedent` (≤ 400), `behavior` (1–400), `consequence` (≤ 400), `intensity` (1–5, varsayılan 3) | P | P, K (rızalı bağlantı varsa) |
| `clinic_task_suggestions` | Uzmanın aileye görev önerisi | `link_id`, `family_id`, `child_id`, `title`, `emoji`, `skill`, `difficulty` (`easy`/`medium`/`hard`), `recurring` (varsayılan true), `note` (≤ 300), `status` (`pending`/`accepted`/`declined`), `decided_at`, `task_id` (kabulde oluşan görev; yalnız aynı ailenin görevi). **20261019140000 ile:** ParentApp görev alanları `description` (≤ 1000), `category` (`home`/`mind`/`learn`/`self`/null), `template_key` (ParentApp şablonu, ör. `t9`; özel görevde null), `coins` (0–50; null = zorluğun varsayılanı), `start_date` (null/geçmiş = kabul günü), `repeat_kind` (`daily`/`weekly`/`monthly`), `repeat_days` (haftalık 1–7, aylık 1–31), `end_date`, `reminder` (`HH:MM`/null), `requires_review` (varsayılan true), `updated_at` | K (ekler; `pending` iken `clinic_update_suggestion` ile günceller ya da geri çeker); P yalnız `status`, `decided_at`, `task_id` | K, P |
| `family_subscriptions` | Aile aboneliği | `family_id` (PK), `plan` (`free`/`premium`), `source` (`store`/`web`/`manual`), `period_end` | Sunucu (service role) | P (kendi ailesi) |
| `completions.child_done_at` (yeni sütun) | Çocuğun "Yaptım"/"Yapamam" dediği an | tetikleyici `completions_child_done_at` doldurur | Sunucu | P, K |
| `completions.decline_reason` (yeni sütun) | "Yapamam" nedeni | `hard`/`no_time`/`did_not_want`/`other`/null | O (`child_set_decline_reason`; oyun çağırır: game-app 0c9da5a, 2 Aralık 2026, sürüme sonraki TestFlight ile girer; çocuk soruyu geçerse null kalır) | P, K |

Realtime'a eklenecekler: `clinic_links`, `clinic_task_suggestions`, `abc_events`.

### 4.2 Fonksiyonlar

| Fonksiyon | Dönüş | Çağıran | Ne yapar |
|---|---|---|---|
| `clinic_create_invite(p_kind text default 'family', p_label text default '')` | `json {code, expires_at}` | K | Uzman, aile (`family`) ya da ekip (`clinician`, yalnız `owner`) daveti üretir. Kod `random_code()`; `invite_codes` ile çakışmaz. 7 gün geçerli. |
| `clinic_invite_preview(p_code text)` | `json {clinic, clinician, title}` | P | Ebeveyn, rıza vermeden önce kimin istediğini görür. |
| `redeem_clinic_invite(p_code text, p_child_id uuid)` | `json {link_id}` | P | Ebeveynin açık rızası: `clinic_links` satırı (`active`) oluşturur, kodu tüketir. Aynı klinik–çocuk için etkin bağlantı varsa hata. |
| `revoke_clinic_link(p_link_id uuid)` | `void` | P ya da K | Paylaşımı sonlandırır (`status='revoked'`). Erişim hemen biter. |
| `family_clinic_links()` | `table(link_id, child_id, clinic, clinician, title, consent_at)` | P | Ailenin etkin paylaşımları. |
| `clinician_me()` | `json {id, name, title, role, clinic_id, clinic, plan, seat_limit, trial_ends_at, active}` | K | Uzmanın kendi kaydı ve kliniği. |
| `clinic_clients()` (20261019140000) | `table(link_id, clinic_id, family_id, child_id, child_name, avatar, birthday, label, consent_at, parents)` | K | Etkin rızalı danışanlar; `parents` = ailedeki ebeveynlerin adı (yoksa takma adı), virgülle. `profiles` uzmana açılmaz. |
| `clinic_update_suggestion(p_id uuid, p jsonb)` (20261019140000) | `void` | K | Uzman kendi kliniğinin **bekleyen** önerisini günceller; yalnız `p`'de gelen alanlar değişir; karar verilmişse ya da paylaşım bittiyse hata. |
| `my_clinic_id()`, `clinic_sees_child(uuid)`, `clinic_sees_task(uuid)`, `clinic_link_mine(uuid)` | — | iç | Politikalar için. |
| `clinic_active(p_clinic_id)` | `boolean` | iç | Plan `small`/`business`/`custom` ya da `trial` ve deneme süresi bitmemiş. |
| `family_premium(p_family_id default null)` | `boolean` | P (doğrulanmalı: ParentApp'te çağrı bulunamadı) | Aile kendi aboneliğiyle premium **ya da** etkin bir kliniğe bağlı çocuğu var. |
| `handle_new_user()` (değişir) | — | iç | `raw_user_meta_data.account = 'clinician'` ise aile yerine klinik oluşturur (`owner`) ya da `team_code` ile ekibe katılır (`member`; koltuk sınırı denetlenir). Ebeveyn davranışı aynı kalır. |
| `completions_child_done_at()` (tetikleyici) | — | iç | `child_done_at` boşsa ve durum `pending`/`declined`'e (ya da **çocuğun** yazdığı `approved`'a) geçince `now()` yazar; ebeveynin doğrudan onayı "Yaptım" anı sayılmaz. Durum `declined` değilse `decline_reason`'ı siler. |
| `child_set_decline_reason(p_task_id uuid, p_date date, p_reason text)` | `void` | O | "Yapamam"dan sonra nedeni yazar (`hard`/`no_time`/`did_not_want`/`other`/null). Yalnız çocuğun kendi `declined` kaydına; yoksa hata. `child_set_status` değişmez. |

### 4.3 RLS ilkeleri

| Kim | Ne görür / ne yapar |
|---|---|
| **Uzman** | Kendi kliniği, ekip arkadaşları, kendi davetleri, kendi kliniğinin bağlantıları/notları/hedefleri/puanları/önerileri. Rızalı (`active`) bağlantısı olan çocuğun `children`, `tasks` (atanmış), `task_assignments`, `completions`, `abc_events` satırlarını **yalnız okur**. `messages`, `coin_ledger`, `game_saves` erişimi **yoktur**. Plan/koltuk sütunlarını değiştiremez. |
| **Ebeveyn** | Kendi ailesinin `clinic_links`, `clinic_task_suggestions` (yalnız `status`/`decided_at` günceller), `abc_events` (tam erişim), `family_subscriptions` (yalnız okur). `clinic_notes`, `clinic_goals`, `goal_ratings` **görmez**. |
| **Çocuk (oyun)** | Klinik tablolarının hiçbirine erişimi yok. |

---

## 5. Bildirimler ve çoklu çocuk paylaşımı (19 Ekim 2026'da uygulandı)

**Otomatik okundu** (uygulandı 18 Aralık 2026, `migrations/20261218100000_notifications_auto_read.sql`) Kaynak kayıttaki karar veya okuma, aynı uygulama ve olaya ait okunmamış satırlara aile genelinde (mesajda yalnız okuyan ebeveyn) veya ilgili uzmanda `read_at = now()` yazar. Push rozeti kullanıcı ve uygulama bazında sayılır.

SQL: `supabase/migrations/20261019120000_clinic_children.sql`, `20261019130000_notifications.sql`. Akış: `akislar.md` 7–8.

| Tablo | Ne | Alanlar | Yazar | Okur |
|---|---|---|---|---|
| `notifications` | Kullanıcı başına bildirim kutusu | `id` (bigserial), `user_id`, `app`, `kind`, `title` (≤120), `body` (≤300), `data` (jsonb), `family_id`, `child_id`, `created_at`, `read_at`, `push` (uygulandı 22 Kasım 2026, `migrations/20261120210000`, bölüm 34: varsayılan true; false = yalnız uygulama içi, telefona gönderilmez) | **Yalnız sunucu tetikleyicileri**; kullanıcı yalnız `read_at` günceller ve siler | Kendi satırları (O, P, K) — Realtime yayınında |
| `push_tokens` | Cihaz push anahtarı | `token` (PK), `user_id`, `app`, `platform`, `updated_at`, `session_id` (uygulandı 26 Aralık 2026, `migrations/20261227090000_notification_recipients.sql`: kaydeden oturum; kapanınca satır silinir) | Yalnız RPC | Kendi satırları |
| `child_push_settings` (uygulandı 22 Kasım 2026, `migrations/20261102200000_child_push.sql`, K7 B) | Çocuğa anlık bildirim ayarı (çocuk başına; satır yoksa kapalı) | `child_id` (PK), `family_id`, `enabled` (varsayılan false), `quiet_from` (20:30), `quiet_to` (07:00: uygulandı 26 Aralık 2026, `migrations/20261227130000_child_quiet_until_seven.sql`, Oguz kararı 26 Aralık 2026; önceki 08:00), `school_quiet` (true: hafta içi 08:00–15:30), `last_sent_at`, `updated_by`, `updated_at` | Yalnız RPC | Ailenin ebeveynleri (RLS); çocuk yalnız `child_push_settings_me()` |

| Fonksiyon | Kim | Ne |
|---|---|---|
| `register_push_token(p_token, p_app, p_platform)` | O, P, K | Anahtarı bu kullanıcıya bağlar (cihaz hesap değiştirdiyse taşınır) |
| `unregister_push_token(p_token)` | O, P, K | Çıkışta / bildirim kapatılınca |
| `mark_notifications_read(p_ids bigint[] default null)` | O, P, K | Verilenleri ya da hepsini okundu yapar; sayı döndürür |
| `parent_set_child_push(p_child, p_enabled, p_quiet_from '20:30', p_quiet_to '07:00', p_school_quiet true)` (öneri) | P | Çocuğa bildirimi açar/kapatır, sessiz saatleri yazar; kapatınca çocuğun cihaz anahtarları silinir; güncel ayarı döndürür |
| `child_push_settings_me()` (öneri) | O | `{enabled, quiet_from, quiet_to, school_quiet}`; oyun izin akışını yalnız `enabled` ise gösterir |
| İç: `child_push_claim(p_user, p_now)` (öneri; yalnız service_role), `child_push_quiet(…)` | sunucu | `push-apns` çocuk bildiriminden önce sorar: açık mı, sessiz saat dışı mı (Türkiye saati), bugün gönderilmedi mi; izin verirse günü işaretler |
| `child_push_settings.reminder_cap` (1–3, vars. 2), `.reminders_paused_until` (date, dahil) (öneri `migrations/20261219130000_child_reminders.sql`, kullanıcı kararı 19 Aralık 2026) | P okur (RLS aile) | Rutine bağlı olmayan adımlar için günde en çok kaç hatırlatma (her rutine ayrıca günde bir; `migrations/20261227120000_routine_daily_reminder.sql`); tatilde duraklatma. Haber bildirimi (günde en çok 1) ayrı sayılır |
| `child_reminder_log` (öneri; aynı dosya) | P okur (RLS aile), sunucu yazar | `child_id, family_id, task_id, day` (Türkiye günü, adım başına günde bir geçerli satır), `notification_id` (gönderildiyse), `skipped` null/`done`/`quiet`/`cap`/`fade`, `retimed` (`migrations/20261228100000_reminder_retime.sql`: adımın saati sonradan ileri alındı, satır yalnız sınır için sayılır; tetikleyici `tasks_reminder_retime`); 30 gün sonra silinir |
| `parent_set_child_reminders(p_child, p_cap smallint 2, p_paused_until date null)` (öneri) | P | Günlük sınır (1–3) ve duraklatma (bugün … bugün+90 ya da null). Satır yoksa bildirim kapalı olarak açılır. Dönen `{child_id, enabled, reminder_cap, reminders_paused_until}` |
| İç: `child_reminders_run(p_now)` (öneri; yalnız service_role, pg_cron `child-reminders` her dakika), `child_reminder_text(…)`, `child_reminder_fades(…)` | sunucu | Saati gelen (son 60 dk) adımları toplar → `notifications` (`app='child'`, `kind='task_reminder'`, okunmuş yazılır, `data {count}`); seyrelmede ebeveyne `kind='child_reminder_quiet'` (uygulama içi, `push=false`, `data {child_id, task_id}`). Kurallar `akislar.md` "Çocuğa hatırlatma" |
| `redeem_clinic_invite_children(p_code, p_child_ids uuid[])` | P | Tek kodla birden çok çocuk; `{link_ids, clinic_id}` |
| `clinic_share_child(p_clinic_id, p_child_id)` | P | O klinikle etkin paylaşım varsa kodsuz çocuk ekler |
| `family_clinic_links()` | P | Dönüşe `clinic_id` eklendi |
| İç: `notify`, `notify_parents`, `notify_child`, `notify_clinic`, `child_name`, olay tetikleyicileri, `notifications_push` (pg_net → Edge Function `push-apns` / Expo) | — | İstemci çağıramaz |
| Edge Function `push-apns` (`supabase/functions/push-apns`) | sunucu | Bildirimi Apple'a gönderir; `notifications.apns_sent_at` yazar. Çocuğa (`app='child'`): yalnız `child_push_claim` izin verirse, genel metinle ("Adada yeni bir haber var!", başlık yok: iOS uygulama adını "Moyo Oyun" gösterir; görev başlığı/ad/not yok), `data` yalnız `kind` + `notification_id` (2 Kasım 2026) |

## 6. Klinik ekibi ve kullanıcı takibi (21 Ekim 2026'da uygulandı, `migrations/20261021100000_clinic_team_tracking.sql`)

Akış: `akislar.md` 5.1 (4a, 5) ve 9.

| Tablo | Ne | Alanlar | Yazar | Okur |
|---|---|---|---|---|
| `user_activity` | Kullanıcı × uygulama etkinliği | PK (`user_id`, `app`), `first_seen_at`, `last_seen_at`, `last_active_date`, `sessions`, `active_days`, `platform`, `app_version` | Yalnız `track_session` | **Kimse** (RLS açık, politika yok); SQL Editor / service_role |
| `app_events` | Uygulama olayları | `id`, `user_id`, `app`, `event` (`^[a-z][a-z0-9_.]{1,59}$`), `props` (nesne, ≤ 1000 karakter), `session_id`, `platform`, `app_version`, `occurred_at` (istemci saati, −2 gün…+5 dk), `created_at` | Yalnız `track_events` | **Kimse**; SQL Editor / service_role |

| Fonksiyon | Kim | Ne |
|---|---|---|
| `clinician_me()` | K | Dönüşe `owner_name`, `invited_by_name`, `joined_at` eklendi |
| `clinic_join_team(p_code)` | K | Giriş yapmış uzman ekip koduyla katılır (eski klinik boşsa silinir, doluysa hata). `{clinic_id}` |
| `track_session(p_app, p_platform, p_version)` | O, P, K | Oturum / aktif gün |
| `track_events(p_app, p_events jsonb, p_platform, p_version)` | O, P, K | Toplu olay; yazılan sayı döner |
| `app_errors`, `app_error_marks` | istemciye kapalı | Uygulama hata sayacı (gün, uygulama, platform, sürüm, derleme, işletim sistemi ana sürümü, ekran, tür, sınıf, konum, `n`, parmak izi `fp`) ve "Bakıldı" işareti; kimlik, saat ve ileti yok; en çok 90 gün (`migrations/20261225160000_app_errors.sql`, uygulandı 25 Aralık 2026, kapalı; `akislar.md` 9.1) |
| `track_app_errors(p_app, p_platform, p_errors jsonb)` | P, K | Hata sayacı; yazılan satır döner, kapalıyken 0 (aynı öneri) |
| İç: `clinicians_notify_move` | — | Sonradan katılan uzman için sahibe `team_joined` |

Görünümler (şema `analytics`, anon/authenticated erişemez): `accounts` (her `auth.users` satırı: e-posta, kayıt, son giriş, tür `parent`/`clinician`/`child`/`other`, aile/klinik, son görülme, uygulama sürümleri), `signups_daily`, `daily_active`, `events_daily`, `clinics_overview`, `families_overview`.

## 7. Güvenlik sertleştirmesi (21 Ekim 2026'da uygulandı, `migrations/20261021200000_security_hardening.sql`)

- Girişsiz rol (`anon`) hiçbir `public` fonksiyonu çağıramaz (bugünkü ve sonraki fonksiyonlar; uzantılar hariç). Bütün uygulamalar girişten sonra çağırır; GameApp önce anonim oturum açar (`authenticated`).
- `family_premium(p_family_id)`: giriş yapmış kullanıcı yalnız kendi ailesini sorar; başka aile kimliği `false` döner. Oturumsuz (SQL Editor/service_role) bütün aileler.
- Güvenlik matrisi testi: `supabase/test/test_security_matrix.sql` (girişsiz, ebeveyn, başka aile, çocuk cihazı, klinik sahibi, ekip üyesi, başka klinik; rıza geri alınması).

## 7.1 Tek seferlik veri işleri (uygulandı 23 Ekim 2026, `migrations/20261023050000_age_band_reset_auto.sql`)

| Tablo | Ne | Kim okur/yazar |
|---|---|---|
| `one_time_jobs` | `key` (birincil), `done_at`. Tek seferlik veri işinin yapıldığı işareti (ör. `age_band_reset_auto_20261023`: eski yaş grupları Otomatik'e). | Hiçbir uygulama (RLS açık, politika yok; `public`, `anon`, `authenticated` yetkisiz). Yalnız SQL Editor. |

## 8. ClinicApp üyeliği (`migrations/20261022200000_clinic_billing.sql`, uygulandı 23 Ekim)

Paketler: **Bireysel** (`solo`, 1 uzman) ve **Klinik** (`clinic`, ekip dahil en çok 10 uzman); aylık ya da yıllık. Yeni klinik **14 gün** ücretsiz dener (kart yok, denemede 10 koltuk; kullanıcı kararı 10 Kasım 2026, `migrations/20261110130000_clinic_trial_14.sql`, **uygulandı** 10 Kasım 2026; süren denemeler uzmanın ilk alanının açılışından 14 güne tamamlanır). Deneme ya da üyelik bitince uzman çocuk verisine erişemez; veriler silinmez.

| Tablo / alan | Ne | Yazan | Okuyan |
|---|---|---|---|
| `clinics.plan` | `trial` / `solo` / `clinic` / (eski: `small`/`business`/`custom` elle, etkin) / `inactive` | Sunucu (`billing_apply`) | K |
| `clinics.billing_period`, `period_end`, `billing_source` (`app_store`/`iyzico`/`manual`), `auto_renew` | Üyelik dönemi | Sunucu | K (`clinician_me`) |
| `billing_plans` | Paket kataloğu: `id` (`solo_monthly`, `solo_yearly`, `clinic_monthly`, `clinic_yearly`), `package`, `period`, `seat_limit`, `price_try` (KDV dahil), `apple_product_id` (`com.clinicapp.uzman.<paket>.<dönem>`), `iyzico_plan_ref` | service role (SQL Editor) | K (yalnız `active`) |
| `billing_subscriptions` | Mağaza/iyzico aboneliği ↔ klinik: `source` + `external_id` (App Store `originalTransactionId` / iyzico abonelik referansı) tekil; `status` (`active`/`canceled`/`expired`/`refunded`/`pending`), `period_end`, `auto_renew` | yalnız `billing_apply` | kimse (RLS açık, politika yok) |
| `billing_subscriptions.paid_amount`, `paid_currency`, `next_plan_id` (26 Aralık 2026) | Son olağan ödemenin tutarı; bekleyen plan değişikliği | `billing_price_note` (`billing-webhook`) | kimse |
| `renewal_notices` (26 Aralık 2026) | Yıllık yenileme bilgisi gönderim kaydı: abonelik başına tek satır (`period_end`, `claimed_at`, `sent_at`); e-posta adresi yok; abonelikle silinir. `renewal_notice_due/take/done/kick`, saatlik iş `renewal-notice` | `renewal-notice` (service role) | kimse |
| `signup_reminders` (öneri, 26 Aralık 2026) | Onaylanmamış kayıt hatırlatması: kişi başına tek satır (`last_day`, `round` 1 / 2, `first_sent_at`, `sent_at`, `failed`); e-posta adresi yok; hesap onaylanınca ya da silinince silinir. `signup_reminder_due/second/retry/take/done/kick`, saatlik iş `signup-reminder`; silme `unconfirmed_signup_cleanup` (gece) | `signup-reminder` (service role) | kimse |
| `signup_cleanup_daily` (öneri, 26 Aralık 2026) | Günlük kişisiz sayı: uygulama (`parent` / `clinic`), hatırlatılan, silinen | veritabanı işleri | kimse |
| `billing_checkouts` | Web ödeme oturumu (iyzico token → klinik, paket); tek kullanımlık | Edge Function | kimse |
| `billing_events` | Ödeme günlüğü | `billing_apply` | kimse; `analytics.clinic_billing` görünümü SQL Editor'den |

| Fonksiyon | Kim | Ne yapar |
|---|---|---|
| `clinician_access()` | iç / K | Oturumdaki uzman paneli kullanabilir mi: klinik etkin **ve** (sahip ya da paket ekibe izin veriyor). `clinic_sees_child`, `clinic_link_mine`, `clinic_clients`, notlar/hedefler/öneriler bunu ister. |
| `clinic_active(p_clinic_id)` | iç | `trial` süresi bitmemiş, `solo`/`clinic` `period_end` geçmemiş ya da eski elle verilmiş plan. |
| `clinician_me()` | K | Dönüşe `access`, `status` (`trial`/`active`/`expired`), `billing_period`, `period_end`, `billing_source`, `auto_renew`, `member_count` eklendi. |
| `billing_apply(source, external_id, clinic_id, plan_id, status, period_end, auto_renew, environment, payload)` | yalnız service role | Doğrulanmış ödemeyi yazar; aynı abonelik başka kliniğe bağlanamaz; kliniğin planını en geniş etkin abonelikten yeniden hesaplar (`billing_recompute`). Elle pilot üyelik: `select billing_apply('manual','pilot-1','<klinik>','clinic_yearly','active', now()+interval '90 days', false);` |
| `clinic_create_invite` | K | Üyelik etkin olmalı; Bireysel pakette ekip daveti yok. |

Ödeme yolu (kullanıcı kararı 22 Ekim 2026): **RevenueCat**, klinik sahibi birey olarak öder. Edge Function `billing-webhook` (Verify JWT kapalı; `REVENUECAT_API_KEY` zorunlu) klinik ürünlerini `billing_apply('revenuecat', '<uzman kimliği>:<ürün>', klinik, paket, …)` ile yazar (klinik: RevenueCat abone niteliği `clinic_id`, uzman orada `clinic_members` etkin sahibiyse; nitelik yoksa `clinicians.clinic_id`; bilinen abonelikte klinik verilmez, ilk kliniğinde kalır); paket `billing_plans.apple_product_id`'den bulunur. `clinic-billing` (Apple doğrudan + iyzico) ileride kendi sisteme geçiş için depoda durur, yayınlanmaz.

## 9. Sızma denemesi düzeltmeleri (öneri, `proposed/20261022010000_security_pentest.sql`)

- **Kod deneme sınırı:** `join_family`, `clinic_invite_preview`, `redeem_clinic_invite`, `redeem_clinic_invite_children`, `clinic_join_team` hatalı kodda artık exception değil **HTTP 400** + `{"error":"invalid_code","message":"…"}` döner (deneme `code_attempts`'e yazılır); kullanıcı başına 15 dakikada 10 hatalı denemeden sonra **HTTP 429** `{"error":"too_many_attempts"}`. supabase-js bunu yine `error.message` olarak verir. `join_family` dönüşü `uuid` yerine `json {family_id}` (ParentApp yalnız hatayı okuyor).
- Ekip kodu **8 karakter, 48 saat**; aile kodu 6 karakter, 7 gün.
- Ekibe katılımda koltuk sayımı klinik satırı kilitlenerek yapılır (yarışla koltuk aşımı yok).
- `clinic_links.clinician_id` yalnız aynı klinikten bir uzman olabilir.
- Uzman hesabı `redeem_child_code` kullanamaz.
- `clinic_notes`: herkes okur; yalnız yazarı ya da klinik sahibi değiştirir/siler; `author_id`/`link_id` değiştirilemez.
- `clinic_task_suggestions` eklemede `created_by = auth.uid()`, `task_id`/`decided_at` boş olmalı.
- `track_events`/`track_session`: uygulama adı hesap türüyle eşleşmezse satır yazılmaz.
- `delete_account()` uzman hesabını da kapsar: tek kişilik klinik bütün verisiyle silinir; ekip varsa klinik kalır, sahiplik en eski üyeye geçer.
- `notifications_push` Vault'ta `push_secret` varsa `x-push-secret` başlığı gönderir; `push-apns` `PUSH_SECRET` tanımlıysa bu başlığı ister.
- TRUNCATE `anon`/`authenticated`'dan alınır.
- Test: `supabase/test/test_security_pentest.sql`.

---

> **ParentApp penceresinin önerileri (22 Ekim 2026, uygulanmadı).** Bölüm numaraları `P` ile başlar.

## P6. Kodlar, abonelik, mesajlar, Güneş Taşı, güvenlik (öneri, 21 Ekim 2026 — uygulanmadı)

SQL: `supabase/migrations/20261022100000_codes_15min.sql`, `20261022110000_subscriptions.sql`, `20261022120000_messages.sql`,
`20261022130000_sun_stones_rewards.sql`, `20261022140000_whitehat_fixes.sql`. Testler: `test_codes`, `test_subscriptions`,
`test_messages`, `test_rewards`, `test_whitehat`. Akış: `akislar.md` 9–12. Değerler: `durumlar.md` 11–14, `ekonomi.md` 9.

### 6.1 Tablolar

| Tablo / alan | Ne | Alanlar | Yazar | Okur |
|---|---|---|---|---|
| `code_attempts` (+alan) | `ip` eklendi (IP başına sınır) | — | Yalnız fonksiyonlar | Kimse (istemci) |
| `families.trial_started_at` | E-posta doğrulama anı (önce deneme başlangıcı; deneme 7 Aralık 2026'da kalktı, alan `pending` durumu ve panelin "e-posta doğrulandı" adımı için durur; `start_family_trial` yalnız bu alanı doldurur) | — | Sunucu tetikleyicisi | P (`family_access`) |
| `trial_history` | **Kullanılmıyor (`migrations/20261208100000_trial_history_stop.sql`, uygulandı 8 Aralık 2026; kullanıcı kararı 8 Aralık 2026):** deneme kalktığı için e-posta özeti yazılmaz ve okunmaz, var olan satırlar silindi; tablo, imha adımı 16 ve `email_hash` işlevleri durur. Önce: deneme almış e-postaların SHA-256 özeti (yeniden kayıtla yeni deneme alınmasın) | `email_hash`, `started_at` | Kimse | Kimse |
| `family_subscriptions` (+alan) | `billing`, `status`, `product_id`, `store_transaction_id`, `auto_renew`, `started_at` | — | Yalnız service role (`set_family_subscription`) | P (kendi ailesi) |
| `app_config` | Uygulama ayarı (`billing`) | `key`, `value` (jsonb) | Yalnız SQL Editor | Giriş yapmış herkes (`billing`) |
| `messages` (+alan) | `read_at`; `kind` += `sticker` | — | P/O INSERT (politika), `read_at` yalnız RPC | P (aile), O (kendi sohbeti) |
| `sun_stone_ledger` (+alan) | Güneş Taşı defteri (GameApp'ten): `note`, `created_by` eklendi; `reason` += `reward`, `penalty` | — | Yalnız tetikleyici/RPC | P (aile), O (kendi) — Realtime |
| `rewards` | Ebeveynin ödülleri | `title` (1–60), `kind` (`item` eşya/etkinlik · `exchange` değiş tokuş), `cost` (1–500 taş), `unit` (`minute` ekran süresi / `money` TL; yalnız değiş tokuş), `unit_amount` (cost taş karşılığı miktar), `child_ids` (boş = hepsi), `icon` (simge anahtarı), `active` | P (ücretsiz planda kapalı) | P, O (kendine açık + etkin) — Realtime |
| `reward_requests` | Ödül istekleri / verilen ödüller | `child_id`, `reward_id`, `title`, `quantity` (1–20), `cost` (toplam taş), `unit`, `amount` (toplam dakika/TL), `source`, `status`, `note`, `decided_*` | Yalnız RPC | P (aile), O (kendi) — Realtime |

### 6.2 Fonksiyonlar

| Fonksiyon | Kim | Ne |
|---|---|---|
| `join_family`, `redeem_child_code`, `clinic_invite_preview`, `redeem_clinic_invite(_children)`, `clinic_join_team` | P / O / K | Kod hatasında `reason` (expired/used/not_found) eklendi; durumlar P11 |
| `family_access()` | P | `{state, full, enforced, trial_started_at, trial_ends_at, days_left, plan, period_end, auto_renew, subscription_status, limits}` |
| `family_premium(p_family_id)` | P, K | premium / ücretli klinik / deneme sürüyor |
| `set_family_subscription(...)` | service role | Ödeme webhook'u (Edge Function `billing-webhook`, RevenueCat; secret'lar `BILLING_WEBHOOK_SECRET`, `REVENUECAT_API_KEY`) |
| `mark_messages_read(p_child_id)` | P (çocuğun mesajları), O (ebeveyn mesajları; parametresiz) | Okundu sayısı |
| `child_send_message(p_kind, p_body)` | O | `text` (≤ 500) / `sticker` → `{id, created_at}` |
| `child_messages(p_limit default 100)` | O | Sohbet (eskiden yeniye) + `from_name` + `from_avatar` (ebeveyn satırında gönderenin `profiles.avatar`'ı; `migrations/20261027220000_parent_avatar_game.sql`, uygulandı 3 Kasım 2026) |
| `sun_stones_spendable(p_child_id)` | P (aile), O (yalnız kendisi) | Harcanabilir bakiye (`child_me.sun_stones_spendable` da). `child_me.sun_stones` = kazanılan (ada), değişmedi |
| `give_reward(p_child_id, p_reward_id, p_quantity default 1)` | P | `{request_id, balance}` |
| `deduct_sun_stones(p_child_id, p_amount, p_note, p_request_id?)` | P | `{balance}`; `p_request_id` (uuid, öneri `20261228191000`) aynı isteğin tekrarını ikinci kez düşmez |
| `request_reward(p_reward_id, p_quantity default 1)` | O | `{request_id, status}` (öneri §12: + `first`; ilk talepte ebeveyn bildirimi `data.first = true`) |
| `cancel_reward_request(p_request_id)` | O | Bekleyen isteği geri çeker |
| `decide_reward_request(p_request_id, p_approve, p_note)` | P | `{status, balance}` |
| `register_push_token` (değişti) | O, P, K | Kullanıcı başına en yeni 5 anahtar |

### 6.3 Güvenlik değişiklikleri

- Çocuğun `completions`'a doğrudan INSERT izni kaldırıldı (yalnız `child_set_status`): istediği tarihe "onaylandı" yazıp coin basabiliyordu.
- Klinik denemesi (trial) aileye premium vermez; yalnız ücretli klinik planı.
- `clinic_goals.created_by`, `goal_ratings.rated_by` sunucu doldurur. Metin alanlarına uzunluk sınırı. Push anahtarı kullanıcı başına 5.
- Edge Function `push-apns`: yalnız son 10 dakikada oluşmuş bildirim; yanıtta cihaz bilgisi yok (gizli başlık kuralı korunur).

## 10. Klinik içi danışan ataması (22 Ekim 2026'da uygulandı, `migrations/20261022100000_clinic_assignments.sql`)

- **Görünürlük:** klinik sahibi kliniğin bütün paylaşımlarını görür. Ekip üyesi yalnız sorumlusu olduğu (`clinic_links.clinician_id`, ailenin kullandığı kodu üreten uzman) ve sahibin ona atadığı paylaşımları görür. Kural çocuk, görev, tamamlama, zor an + ses, not, hedef/puan, öneri ve danışan listesine (`clinic_clients`) sunucuda uygulanır (`clinic_link_visible`, `clinic_sees_child`, `clinic_link_mine`).
- **`clinic_link_access`** (`link_id`, `clinician_id`, `clinic_id`, `granted_by`): sahibin atamaları. RLS: sahip kliniğin bütün satırlarını, üye yalnız kendi satırlarını okur; yazma yalnız RPC.
- **RPC:** `clinic_assign(link_id, clinician_id, assigned bool)` (yalnız sahip; atanan üyeye `client_assigned` bildirimi), `clinic_set_responsible(link_id, clinician_id)` (yalnız sahip). Sorumlu uzmanı başka kimse değiştiremez (tetikleyici; kendi sorumluluğunu bırakma ve hesap silme hariç).
- **`clinic_clients()`** dönüşüne `clinician_id`, `clinician_name`, `assigned uuid[]` eklendi.
- **Bildirim alıcıları** (`clinic_link_recipients`): sorumlu + atananlar; kimse yoksa klinik sahibi. Kardeşlerin ortak zor an/paylaşım bildirimi kişi başına yalnız görebildiği çocukları içerir. Yeni bildirim türü: `client_assigned`.
- Uzman paylaşımı yalnız görebildiği danışan için sonlandırabilir.

## 11. XP takibi: hatırlatma, 2× XP teklifi, dört yaş grubu, haftalık hedef (22 Ekim 2026'da uygulandı)

Dosyalar sırayla: `migrations/20261022210000_task_reminder_boost.sql`, `migrations/20261022220000_age_bands_four.sql`, `migrations/20261022230000_weekly_goal.sql` (testler `test_task_reminder_boost.sql`, `test_age_bands.sql`, `test_weekly_goal.sql`).

| Ad | Tür | Ne | Yazan | Okuyan |
|---|---|---|---|---|
| `child_tasks(p_from, p_to)` | RPC (değişti) | Yanıta `reminder` (`HH:MM`/null) eklendi (Y5: hatırlatmadan önce "Yaptım" bonusu oyunda hesaplanır) | — | O |
| `task_boosts` | Tablo | 2× XP teklifi (Y2): `child_id`, `task_id`, `date`, `family_id`, `choice` (`accepted` "Deneyeceğim" / `skipped` "Şimdi değil"), `offered_at`; görev örneği başına tek kayıt | O (`child_record_boost`) | P (aile), O (kendi) — K rızayla sonra |
| `child_record_boost(p_task_id, p_date, p_choice)` | RPC | Teklif cevabı; yalnız kendi atanmış görevi, bugün/dün; 7 günde en çok 3 farklı teklif | O | — |
| `children.age_band` | Sütun (kısıt değişti) | `K`/`A`/`B`/`C` (`durumlar.md` §4) | P | O, P |
| `game_level_bands` | Tablo | Gruba göre seviye eşikleri (`band`, `level`, `total_xp`); herkes okur, yazan yok | — | herkes (authenticated) |
| `child_level(uuid)` | iç (değişti) | Çocuğun grubunun tablosu; yoksa `game_levels` | — | `spend_coins` |
| `weekly_goal_claims` | Tablo | Haftalık hedef ödülü alındı (`child_id`, `week_start` pazartesi, `target`) | fonksiyon | P (aile), O (kendi) |
| `child_goal_settings` | Tablo | Ebeveynin hedef üst sınırı `weekly_cap` (1–200, null = otomatik) | fonksiyon (`set_weekly_goal_cap`) | P (aile) |
| `child_weekly_goal()` / `weekly_goal(p_child_id)` | RPC | `{week_start, target, auto, cap, done, assigned, claimed}`; hedef = son 2 hafta onaylı ortalaması × 1,2 (yukarı), en az 3, en çok bu haftaki görevlerin %90'ı; geçmişsiz çocukta ya da <3 görevde `target` null | — | O / P |
| `set_weekly_goal_cap(p_child_id, p_cap)` | RPC | Ebeveyn hedefi düşürür (null = otomatik) | P | — |
| `claim_weekly_goal()` | RPC | Hedefe ulaşan çocuk haftada bir kez: +2 Güneş Taşı (defter nedeni `goal`, ada ilerlemesine sayılır) + ebeveyne bildirim (`kind = 'weekly_goal'`). Hata: `no_goal`, `not_reached`, `already_claimed` | O | — |

## 12. Hoş geldin coini ve ilk ödül talebi (`migrations/20261024100000_welcome_coins_first_reward.sql`, uygulandı 24 Ekim 2026)

Kullanıcı kararı (24 Ekim 2026). Testler `test_welcome_coins.sql`, `test_reward_first.sql`. Kurallar `ekonomi.md` §1, §2.4; akış `akislar.md` 3.1a, P11 3c; değerler `durumlar.md` §5, P14.

| Ad | Tür | Ne | Yazan | Okuyan |
|---|---|---|---|---|
| `coin_ledger.reason` | Kısıt (değişti) | + `welcome` (hoş geldin coini) | — | — |
| `coin_ledger_welcome_once` | Benzersiz dizin | `(child_id) where reason = 'welcome'`: çocuk başına en çok bir hoş geldin satırı | — | — |
| `claim_welcome_coins()` | RPC (yeni) | `jsonb {ok, coins, balance, error}`. Oturumdaki çocuğa bir kez **+20 coin** (`reason='welcome'`, `ref='welcome'`); sonraki çağrılar yazmaz (`ok=false`, `coins=0`, `error='already_claimed'`). `balance` = `coin_balance` (= `child_me().balance`). Çocuk yoksa `42501` "Bağlantı yok". `anon` çağıramaz; `authenticated` çağırır. | O (ilk beslemede) | — |
| `request_reward(p_reward_id, p_quantity default 1)` | RPC (değişti) | Gövde aynı; yanıta `first` (boolean) eklendi. Çocuğun ilk isteğinde (önceki `source='child'` satırı yokken, durum fark etmez) ebeveyn bildirimi `kind='reward_request'`, `data = {request_id, child_id, first: true}`, başlık "İlk ödül talebi: <ad> bir ödül istiyor". Sonrakilerde `data = {request_id, child_id}`, başlık "<ad> bir ödül istiyor". | O | P (bildirim) |

Bakiye hesapları değişmedi: `coin_balance` bütün satırları toplar (`welcome` dahil); onay geri alma (`completions_coin_trigger`) yalnız `task`/`task_undo` satırlarına bakar.

## 13. Komik eşyalar kataloğu (`migrations/20261024110000_fancy_items_catalog.sql`, uygulandı 24 Ekim 2026)

`ekonomi.md` E9 (24 Ekim 2026). Yeni tablo, sütun ya da fonksiyon yok; yalnız `game_items` satırları (`insert … on conflict (item_id) do update`, tekrar çalıştırılabilir).

| Ad | Tür | Ne | Yazan | Okuyan |
|---|---|---|---|---|
| `game_items` | Veri (19 satır eklenir) | Oyunun 19 komik eşyası (`items.json` `fancy: true`), fiyat ve seviye `items.json`'daki gibi; liste `ekonomi.md` §4.2. Uygulanınca katalog 67 eşya; `spend_coins` bunlar için artık `unknown_item` değil, fiyatı ve seviye kilidini (`level_locked`) sunucudan uygular. | Sunucu (SQL) | Herkes (oturum açmış), `spend_coins` |

Testler: `test_fancy_items.sql` (19 eşyanın fiyat/seviyesi, bağlı çocuğun `hat_bucket` alması, seviye kilidi, fiyatın sunucudan düşülmesi, istemcinin katalogu değiştirememesi), `test_items_catalog.sql` (bekçi: oyun deposu yandayken — `../game-app` ya da `GAME_ITEMS_JSON` — `items.json`'daki her eşya sunucuda aynı fiyat ve seviyede, sunucuda oyunda olmayan eşya yok; dosya yoksa uyarıyla atlanır).

## 14. Beyaz şapka taraması 2 (`migrations/20261025000000_whitehat2.sql`, uygulandı 25 Ekim 2026)

24 Ekim 2026 güvenlik turu (kullanıcı: "kodda ve oyunda güvenlik açıklarını kontrol et, beyaz şapka olarak bir kez daha geç"). Test `test_whitehat2.sql` (bulgu + engellenen ~40 saldırı gerileme testi olarak).

| Ad | Tür | Ne |
|---|---|---|
| W2-1 · `redeem_child_code`, `join_family`, `redeem_clinic_invite_children`, `clinic_join_team` | RPC (değişti) | Başarılı kod kullanımı artık `code_attempts` satırlarını **silmez**. Önce siliyordu; satırlar IP damgasını da taşıdığı için oturum (10), IP (30) ve genel (200) sınırlar birlikte sıfırlanıyordu: kendi ailesine sınırsız kod üretebilen biri her 9 hatalı denemeden sonra kendi koduyla girip sayacı temizleyerek başka ailelerin kodlarını sınırsız deneyebiliyordu. Gövdelerin geri kalanı aynı; eski denemeler `code_throttled` içindeki 1 günlük temizlikle gider, 15 dakikalık pencere kendiliğinden kayar. Gerçek kullanıcı etkilenmez (yalnız hatalı denemeler sayılır). |

Canlıda girişsiz denemeler (24 Ekim 2026, yalnız okuma): 49 tablonun hiçbirinden satır okunamadı, 143 fonksiyonun hepsi `42501` ile reddetti, `mail`/`abc` kovaları listelenemedi. Ayar notu (24 Ekim; **e-posta doğrulaması 24 Aralık 2026'da açıldı**): e-posta doğrulaması kapalı (`mailer_autoconfirm`), anonim giriş açık (çocuk cihazı için gerekli) — doğrulama SMTP ile birlikte açılmalı (`CANLIYA_ALMA.md`).
## 15. Aile davet bağlantısı, geçmiş aktarımı, takip planı (`migrations/20261026100000_family_invite_links.sql`, uygulandı 26 Ekim 2026)

Akışlar: `akislar.md` 10–13. Durum adları: `durumlar.md` P15.

### 15.1 Tablolar
| Tablo | Ne | Alanlar | Okur | Yazar |
|---|---|---|---|---|
| `clinic_invites` (genişledi) | Aile daveti bağlantısı | `token` (32 hex, tekil), `parent_name` (≤ 60), `parent_email`, `channel`, `opened_at`, `claimed_at`, `claimed_family`, `expired_notified_at`, `revoked_at`, `child_name` (≤ 40, uzmanın önerisi), `child_age_group` (`K`/`A`/`B`/`C`; davet bitince ikisi de silinir), `declined_at` | K: yalnız kendi davetleri, sahip hepsi (önceden bütün ekip) | yalnız RPC |
| `clinic_goals` (genişledi) | Hedef: GAS + takip planı | `link_id` artık boş olabilir; `invite_code` (davet taslağı), `domain`, `measure`, `baseline`, `target`, `weeks`, `home_support`, `shared`, `status`, `position`, `template_key`, `updated_at`, `pub` (aileye gönderilen sürüm; yalnız sunucu yazar) | K (paylaşım ya da kendi davet taslağı); **P tabloyu okumaz, yalnız `family_care_plan` (gönderilen sürüm);** eskiden: P yalnız `shared` ve etkin paylaşım**; devralan K okur | K |
| `care_modules` | Aile programı modülü | `link_id` ya da `invite_code`, `title`, `aim`, `practice`, `checklist` (jsonb ≤ 8), `position`, `status`, `template_key`, `created_by`, `pub` (gönderilen sürüm) | K; P tabloyu okumaz (`family_care_plan`); devralan K (işlevle) | K |
| `care_module_logs` | Ebeveynin uygulama kaydı | `module_id`, `family_id` (sunucu), `day`, `practiced`, `difficulty` (1–5), `barrier`, `note` (≤ 300); kişi+gün tekil | P (kendi ailesi); K (yalnız **etkin** paylaşım; devralınan işlevle) | P (yalnız gönderilmiş etkin modüle; gün Türkiye saatiyle, ileri tarih yok, ≤ 14 gün geri) |
| `clinician_verifications` (`20261026050000`, uygulandı) | Uzman belge başvurusu | `clinician_id`, `profession`, `bacb_number`, `file_path` (karar sonrası null), `status`, `auto` (ön kontrol), `barcode`, `reason`, `note`, `summary` (onayda özet; ad/kimlik yok), `submitted_at`, `submitted_name` (gönderimdeki ad; onayda karşılaştırılır), `decided_at/by`, `recheck_at` | yok (yalnız RPC) | `clinician_verification_*`, `admin_verification*` |
| `clinicians` (genişledi) | Rozet | `verified_profession`, `verified_at` (uzman yazamaz; ad değişince düşer) | değişmedi | yönetici kararı |
| `clinic_links` (genişledi) | Paylaşım | `consent_version` (ebeveynin onayladığı paylaşım metni, ör. `uzman-paylasim-v1`), `plan_published_at`; `label` sütunu artık hep boş (not `clinic_link_labels`'ta) | değişmedi | `family_accept_invite` yazar |
| `clinic_link_history` | Geçmiş aktarımı rızası | `link_id` (yeni), `from_link_id` (önceki), `granted_by`, `granted_at`, `consent_version` (onaylanan metin sürümü) | P (kendi) | yalnız RPC |
| `clinic_link_labels` (`20261026300000`, uygulandı 26 Ekim 2026) | Uzmanın paylaşım notu (etiket) | `link_id`, `clinic_id`, `label` (≤ 60) | K (görünür paylaşım); **aile okumaz** | `clinic_links.label` yazımı tetikleyiciyle buraya taşınır |
| `storage_trash` (`20261026300000`, uygulandı 26 Ekim 2026) | Silinecek kova dosyaları | `bucket`, `path` | yalnız service_role (`storage_trash_take/done`) | tetikleyici (`clinician_verifications`) |

`goal_ratings` (GAS puanı) aileye **kapalı** kalır; devralan uzman yalnız `clinic_inherited_records` ile okur (önceki uzman adsız).

### 15.2 Fonksiyonlar
| Fonksiyon | Kim | Ne |
|---|---|---|
| `clinic_create_invite(kind, label, parent_name, parent_email, child_name, child_age_group)` | K | Aile: **3 gün** (72 saat, `20261027000000`, uygulandı 26 Ekim 2026; önce 48 saat), `{code, token, expires_at}`; ekip: 15 dk (imza değişti; eski 2 ve 4 argümanlı çağrılar aynen çalışır). Çocuk önerisi yalnız aile davetinde; yaş grubu `K`/`A`/`B`/`C` |
| `clinic_invite_mark(code, channel, revoke)` | K (davet sahibi / klinik sahibi) | Kanal kaydı ya da iptal (iptal taslak planı siler) |
| `clinic_invites_list(gün)` / `clinic_invite_stats(gün)` | K | Davet listesi + durum / uzman başına gönderilen, açılan, bağlanan, paylaşılan, süresi dolan |
| `clinic_invites_sweep()` | K | Kendi kliniğinin süresi dolan davetleri için `invite_expired` (zamanlayıcı yoksa) |
| `clinic_invites_expire(clinic?)` | yalnız sunucu (pg_cron) | Aynısı, bütün klinikler |
| `clinic_invite_email_take(code, uzman)` / `clinic_invite_email_done(code, ok)` | yalnız service_role (Edge Function `invite-email`) | Sistem e-postası (`20261027000000`, uygulandı 26 Ekim 2026): hak al (davet açık, e-postası var, üyelik etkin; davet başına 3, 60 sn'de bir, uzman başına günde 30 davet) → `{code, token, expires_at, to, clinician, title, clinic}` (çocuk önerisi ve not yok) ya da `{error}`; sonuç `sent`/`failed` (gönderilemeyen sayılmaz). `clinic_invites` + `email_count`, `email_sent_at`, `email_status`; `clinic_invites_list` bu üçünü de döndürür |
| `clinic_invite_open(token)` | yalnız service_role (Edge Function `invite-info`) | Açılış sayfası bilgisi + `opened_at` |
| `claim_clinic_invite(token|kod)` | P | Daveti aileye bağlar (çocuk paylaşılmaz); `{code, clinic_id, clinic, clinician, title, child_name, child_age_group, has_plan}` (uzmanın notu `label` dönmez) |
| `family_pending_invites()` | P | Bağlı, henüz paylaşılmamış davetler (30 gün): `code, clinic, clinician, title, child_name, child_age_group, claimed_at, has_plan` |
| `clinic_invite_preview(token|kod)` | P | Kod ya da anahtar; bağlanmış davet 30 gün |
| `redeem_clinic_invite_children(token|kod, çocuklar, paylaş_geçmiş=false, geçmiş_sürümü=null, plan_çocuğu=null, paylaşım_sürümü=null)` | P | Paylaşım + taslak planın taşınması (yalnız `plan_çocuğu`na, yoksa hepsine) ve aileye gönderilmesi (+ isteğe bağlı geçmiş aktarımı). Çocukların hepsi zaten paylaşılıyorsa hata (davet harcanmaz). Davet akışında `family_accept_invite` tercih edilir Öneri (`20261228100000`): `p_plan_child` verilip o çocuğa yeni paylaşım açılmıyorsa davet harcanmaz, hint `plan_child` döner (plan kardeşe uygulanmaz) |
| `family_accept_invite(token|kod, çocuk jsonb?, çocuklar uuid[]?, paylaş_geçmiş, onay_sürümü, geçmiş_sürümü)` | P | Uzmanın önerdiği çocuğu ebeveynin düzelttiği haliyle oluşturur (`{name, age_group, birthday?, gender?, avatar?, allow_duplicate?}`; yaş grubu → `age_band`: doğum günü varsa boş (otomatik), yoksa önerilen grup K/A/B/C; 26 Ekim denetimi) ve/veya var olan çocukları ekler, paylaşır; `clinic_links.consent_version`. Aynı ad: `{"error":"duplicate_child", child_id, name, message}` (HTTP 200). Düzeltildiyse uzmana `invite_child_updated`. `{link_ids, child_ids, clinic_id}` |
| `clinician_verification_start(meslek, bacb?)` / `clinician_verification_submit(id)` / `clinician_verification_me()` | K | Belge başvurusu: `{id, upload_path}` → Storage `verify` → gönder; durum `{verified_label, verified_at, last: {status, reason, note, …}}` |
| `clinician_verification_autocheck(id, auto, barkod, kesin)` / `clinician_verification_for_check(id, kullanıcı)` | yalnız service_role (Edge Function `clinician-verify`) | Ön kontrol sonucu (başvuru başına bir kez); başka uzmanda onaylı/askıdaki barkod → `duplicate`, bekleyendeki → uyarı; hekim/diğer/BCBA kendiliğinden reddedilmez |
| `storage_trash_take(kova, n)` / `storage_trash_done(idler)` | yalnız service_role | Silinecek belge kuyruğu (karar, kendiliğinden ret, geri çekilme, hesap silme) |
| Aile yanıtlarında `verified_as` | P | `clinic_invite_open`, `claim_clinic_invite`, `clinic_invite_preview`, `family_pending_invites`, `family_clinic_links`: "Klinik psikolog" ya da null |
| `clinic_share_child(klinik, çocuk, onay_sürümü=null)` | P | Aynı uzmana başka çocuk ekler (kod gerekmez); onay metni sürümü kaydedilir (`20261026300000`) |
| `family_decline_invite(token|kod)` | P | "Bu davet bana ait değil" (yalnız daveti kendine bağlamış aile): davet `declined`, öneri + taslak plan silinir, uzmana `invite_declined` |
| `clinic_link_history_set(link, açık, rıza_sürümü=null)` | P | Önceki uzman kayıtlarını bu uzmana aç/kapat; onaylanan metin sürümü kaydedilir |
| `clinic_inherited_records(link)` | K | Devralınan kayıtlar, önceki paylaşım başına: `{n, label: "Önceki uzman n", from, to (ay), notes, suggestions, goals (+ratings), modules (+logs)}`; ad, unvan, klinik ve kimlik yok; metinlerde adlar "[önceki uzman]", e-posta/telefon "[iletişim]"; yalnız bitmiş paylaşımlar, bitiş tarihine kadarki kayıtlar |
| `family_clinic_links()` | P | + `history_shared`, `history_available` (yalnız bitmiş önceki paylaşım varsa) |
| `care_plan_publish(link)` | K | Planın o anki hâlini aileye gönderir (`pub`); boş plan hata; ebeveynlere `care_plan_shared` (10 dakikada en çok bir) |
| `family_care_plan(link)` | P | Gönderilmiş hedefler + etkin/tamamlanan modüller + bu hafta (Türkiye günü) uygulanan gün sayısı |
| `handle_new_user` | tetikleyici | Ebeveyn kaydında meta `clinic_invite` (anahtar/kod) ile daveti bağlar; hata kaydı engellemez |
| `handle_user_email_confirmed` | tetikleyici (auth.users `email_confirmed_at`) | E-posta doğrulanınca (kayıttan ≥ 1 dk sonra) davetteki e-postayla eşleşen açık daveti bağlar |

Edge Function `invite-info` (Verify JWT kapalı): `GET ?t=<token>` → `{status, clinic, clinician, title, code?, expires_at}`. Açılış sayfası: `web/davet/index.html` (+ `apple-app-site-association.example.json`).

## 16. Uzman karşılama anketi (`migrations/20261027100000_clinician_survey.sql`, uygulandı 27 Ekim 2026; akış `akislar.md` 15)

| Tablo | Ne | Alanlar | Kim yazar | Kim okur |
|---|---|---|---|---|
| `clinician_surveys` | Uzmanın kayıt sonrası anket cevabı (uzman başına bir satır) | `clinician_id` (pk, uzman silinince silinir), `profession`, `challenges text[]`, `features text[]`, `intent`, `skipped`, `version`, `created_at`, `updated_at` | yalnız RPC | yalnız RPC (RLS açık, doğrudan erişim yok) |

| Fonksiyon | Kim | Ne |
|---|---|---|
| `clinician_survey_me()` | K | Kendi cevabı `{profession, challenges, features, intent, skipped, version, updated_at}` ya da null (anket gösterilir) |
| `clinician_survey_save(meslek, zorluklar[], özellikler[], neden, geçti=false)` | K | Kaydet/güncelle; bilinmeyen anahtar reddedilir, tekrarlar tekilleşir |
| `clinician_survey_keys(tür)` | K | Geçerli anahtarlar (`profession`, `challenges`, `features`, `intent`); `veri/uzman_anketi.json` ile aynı |
| `admin_kpi_clinician_survey(gün)` | yönetim paneli (`admin_require`, 2 adımlı) | Toplam sayılar: cevaplayan, geçen, seçenek başına sayı; kişi kimliği dönmez |

## 17. ParentApp ilk kurulum ve tanışma soruları (`migrations/20261027120000_parent_setup_intake.sql`, uygulandı 27 Ekim 2026)

| Tablo / alan | Kim okur | Kim yazar | Not |
|---|---|---|---|
| `intake_answers` (`family_id`, `user_id`, `child_id?`, `question_key`, `answer` jsonb dizi, `version`, `consent_version?`) | aile üyeleri | yalnız yanıtlayan (kendi satırı; aile/kişi kimliği sunucudan) | Kişi + çocuk + soru başına tek satır (`unique nulls not distinct`), upsert `onConflict: user_id,child_id,question_key`. Çocuk aileye ait olmalı; seçenekler `^[a-z0-9_]{1,40}$`. `consent_version` yalnız dokuz hassas soruda dolar ve istemciden alınmaz, `intake_consents`'ten yazılır (`migrations/20261224200000_intake_consent.sql`, uygulandı 25 Aralık 2026). Uzman erişimi yok. |
| `intake_consents` (`user_id`, `child_id`, `granted`, `text_version`, `platform`, `created_at`) | kimse (yalnız RPC) | `intake_consent_set` | Dokuz sorunun izin defteri, ebeveyn × çocuk; yalnız eklenir (onay ve geri alma ayrı satır), geçerli durum son satır. Hesap ya da çocuk silinince gider. Veri dökümünde `tanisma_izinleri` (`migrations/20261224200000_intake_consent.sql`, uygulandı 25 Aralık 2026) |
| `profiles.setup_completed_at` | aile | `parent_setup_complete()` | İlk kurulum bitti mi; göçten önceki ebeveynler dolu. İstemci doğrudan yazamaz (sütun izni yok). |

| Fonksiyon | Kim | Ne yapar |
|---|---|---|
| `parent_setup_complete()` | ebeveyn | Kurulumu bitti olarak işaretler (bir kez) |
| `intake_consents()` | ebeveyn | `{available, children: [{child_id, version, at}]}`: `available` = bayrak `intake_sensitive_consent` (izin ekranı gösterilsin mi), `children` = kendi geçerli izinleri (`migrations/20261224200000_intake_consent.sql`, uygulandı 25 Aralık 2026) |
| `intake_consent_set(çocuk, açık, sürüm?, platform?)` | ebeveyn (kendi çocuğu) | İzin verir (sürüm `tanisma-yanitlari-vN` zorunlu, bayrak açık olmalı) ya da geri alır; geri alınca kendi verdiği dokuz yanıt aynı işlemde silinir. Geri alma bayraktan bağımsızdır. Yanıtı `intake_consents()` (`migrations/20261224200000_intake_consent.sql`, uygulandı 25 Aralık 2026) |
| `admin_intake(aile, gerekçe)` | admin owner (2FA; 14 Kasım 2026'ya kadar support da; `20261114200000`, uygulandı) | Kişi bazlı yanıtlar (üye adı/takma adı, çocuk adı, soru, yanıt, sürüm); her açılış `admin_audit` (`intake.view`) |
| `admin_intake_summary(gün=90)` | her admin rolü | Soru × seçenek başına yanıt ve aile sayısı; kimlik yok, sağlık soruları (`child_diagnosis`, `child_medication`) hariç (hukuk_notlari I4); rızaya bağlı dokuz soru (`child_therapists` + sekiz haftalık sıklık) hariç: yalnız öneri sistemini hazırlamak için kullanılır, istatistik, KPI ya da raporda kullanılmaz (`migrations/20261224230000_intake_summary_scope.sql`, uygulandı 25 Aralık 2026) |
| `child_recommendation_profile(çocuk)` | aile üyesi (kendi çocuğu) | Çocuk profili (`durumlar.md` P16.1); bayrak `intake_recommendations` kapalıyken `null`. Bugün çağıran yok (`migrations/20261224190000_child_intake_profile.sql`, uygulandı 25 Aralık 2026) |
| `clinic_child_profile(çocuk)` | çocuğu gören uzman | Aynı profil, aile yanıtları hariç; bayrak `intake_for_clinician` + onay `uzman-paylasim-v3` yoksa `null` (v3 ayrılmış ad, hiçbir uygulama yazmaz; v4 ve v5 tanışma yanıtlarını kapsamaz; açılacaksa yeni metin ve yeni ad (v6), koşul o adla değişir; `durumlar.md` onay metni sürümleri). Çağıran: Moyo Mercek, Danışan Bilgileri (clinic-app#171), ayar kapalı; alan adları ya da `cocuk-profili-v1` değişirse Mercek bölümü çizmez, önce o pencereye haber verilir (`migrations/20261224190000_child_intake_profile.sql`, uygulandı 25 Aralık 2026) |
| `admin_child_profile(çocuk, gerekçe)` | admin owner (2FA) | Çocuk profili, aile yanıtlarıyla; her açılış `admin_audit` (`intake.child_view`, aile kaydında) (`migrations/20261224190000_child_intake_profile.sql`, uygulandı 25 Aralık 2026) |

## 18. Yasal metinler, onay kaydı, KVKK başvuruları (`migrations/20261027200000_legal.sql` + `20261027210000_legal_seed.sql`, uygulandı 27 Ekim 2026; Edge Function `legal` yayında; metinler `hukuk/`)

| Tablo | Ne | Erişim |
|---|---|---|
| `legal_documents` | `key` + `version` (pk), başlık, `apps` (parent/child/clinic/web), `requires_acceptance`, `summary` (yeniden onayda "ne değişti"), `body_md`, `status` draft/published/retired | Tablo kapalı; uygulamalar RPC, herkese açık okuma Edge Function `legal`. Yayındaki metin değişmez (tetikleyici) |
| `legal_identity` (`migrations/20261209100000_legal_identity.sql`, kullanıcı kararı 9 Aralık 2026, Koordinatör 6 A; uygulandı 9 Aralık 2026) | tek satır: işletenin adı, tebligat adresi, isteğe bağlı KEP ve MERSİS/VKN, yürürlük günü. Herkese açık depoya yazılmaz; yalnız SQL Editor'de `legal_identity_set(ad, adres[, yürürlük, kep, mersis_vkn])`. Taslak yasal metne yer tutuculu metin yazılınca tetikleyici `legal_documents_fill` özgününü `legal_documents.body_tpl`'ye saklar, `body_md`'ye doldurulmuşunu yazar (`legal_fill`: `[AD SOYAD]`, `[ADRES]`, `[TARİH]`, `[YÜRÜRLÜK TARİHİ]`; KEP ve MERSİS/VKN yoksa geçtikleri satır ya da ifade çıkar). Yayımlanmış metne dokunulmaz. `[SÜRE]` kapsam dışı | RLS açık, politika yok: kimse okumaz / yazmaz; işlevler yalnız sunucuda (anon ve authenticated çağıramaz). Test `test_legal_identity.sql` |
| `legal_review_mode(bool)`, `legal_review_clean(text)` (`migrations/20261209200000_legal_review_mode.sql`, kullanıcı kararı 9 Aralık 2026; uygulandı, canlıda açık) | Apple incelemesi için geçici temiz görünüm: açılınca taslak metinlerden "Kısaca" bölümü, `[SÜRE]`'ler (öneri değeriyle; önerisi yoksa "makul bir süre"), köşeli parantezli iç notlar ve Açık Rıza metnindeki taslak satırları çıkar; özgün metin `body_tpl`'de kalır, kapanınca geri yazılır. Yalnız SQL Editor (anon ve authenticated çağıramaz). Sayfadaki taslak bandı ve sürüm satırı yönetim paneli Worker'ında (`REVIEW_CLEAN`) | — |
| `legal_acceptances` | kullanıcı × metin × sürüm, `app`, zaman | kendi satırını okur; yazma `legal_accept` |
| `kvkk_requests` | başvuru: kullanıcı (silinse null), yanıt e-postası, app, kanal, tür, açıklama, durum, alınış, `due_at` (+30 gün), iç not | kendi başvurusunun iç not dışı alanlarını okur; yazma RPC |

| RPC | Kim | Ne |
|---|---|---|
| `legal_documents_for(app)` | authenticated | Uygulamanın güncel metinleri (yayındaki; yoksa en yeni taslak) + kullanıcının onay zamanı |
| `legal_pending(app)` | authenticated | Güncel sürümü onaylanmamış, onay isteyen metinler (kayıt sonrası ve açılışta) |
| `legal_accept(app, [{key, version}])` | authenticated | Yalnız o uygulamanın güncel, onay isteyen sürümleri; `app='child'` yalnız veli (ParentApp) çağırır. Dönüş: kalan bekleyenler |
| `kvkk_request_create(app, tür, açıklama)` / `my_kvkk_requests()` | authenticated | Başvuru (en çok 5 açık; düzeltme/itiraz/zarar/diğer açıklama ister) ve listesi |
| Edge Function `legal` | herkes (Verify JWT kapalı) | `GET ?doc=<anahtar>[&v=<sürüm>][&format=json]` HTML/JSON; `GET` liste. Supabase alan adında HTML düz metin gider: secret `LEGAL_PUBLIC_URL` tanımlıysa tarayıcı isteği `<LEGAL_PUBLIC_URL>/yasal/<anahtar>[?v=]` sayfasına 302 ile yönlenir (yönetim paneli Worker'ı, `admin-panel/worker/`; adres `https://moyoapp.com.tr`, 6 Kasım 2026); JSON isteği yönlenmez |

## 19. Ebeveyn görevleri ve hediye dükkânı (`migrations/20261027140000_parent_tasks_gifts.sql`, uygulandı 27 Ekim 2026; akış `akislar.md` 18)

| Tablo | Ne | Alanlar | Kim yazar | Kim okur |
|---|---|---|---|---|
| `parent_assignments` | Görevin ebeveyn ataması | pk (`task_id`, `user_id`), `family_id`, `difficulty` (easy/medium/hard) | P (aile; tetikleyici: görev ve kişi aynı aileden, kimlik alanları değişmez) | P (aile) |
| `parent_completions` | Ebeveynin "Yaptım" işareti | pk (`task_id`, `user_id`, `date`), `family_id`, `done_at` | yalnız `parent_task_done` | P (aile) |
| `parent_stone_ledger` | Ebeveynin taş defteri; bakiye = toplam (en az 0) | `user_id`, `family_id`, `amount` (≠ 0), `reason` (`task`/`task_undo`/`gift`), `ref` (görev\|gün:zaman ya da hediye kimliği), `item_id?`, `child_id?`; unique (`user_id`, `reason`, `ref`) | yalnız işlevler | P (aile) |
| `gift_items` | Hediye dükkânı (oyunun kalıcı eşyaları) | `item_id` (→ `game_items`), `stones` (= ceil(coin / 10)), `sort` | göç | herkes (giriş yapmış) |
| `child_gifts` | Gönderilen hediye | `id`, `family_id`, `child_id`, `item_id`, `from_user`, `from_name` (gönderenin takma adı), `note?` (≤ 140), `stones`, `created_at`, `claimed_at?` | yalnız `send_gift` / `claim_child_gift` | P (aile), O (kendi) |

| Fonksiyon | Kim | Ne |
|---|---|---|
| `parent_task_done(görev, gün, yapıldı=true)` → yeni bakiye | P | Kendi atamasını işaretler / geri alır; gün bugün − 7 … + 1 (hint `date_range`), görev o gün olmalı (`not_on_date`), atanmış olmalı (`not_assigned`) Öneri (`20261228100000`): geri alma adımın bugünkü gününe ve atamasına bakmaz |
| `send_gift(çocuk, eşya, not)` → `{ok, balance, gift_id, error}` | P | `error`: `unknown_item` / `not_enough_stones`; başarıda taş düşer, çocuğa `gift` bildirimi |
| 28 Aralık 2026 (`migrations/20261228140000_send_gift_once.sql`): `send_gift(…, p_expected_stones?, p_gift_id?)` | P | Gösterilen fiyat değiştiyse `price_changed` + `price`, taş düşmez; aynı `p_gift_id` ile yinelenen istek ilk hediyeyi döndürür. Eski üç alanlı çağrı aynen çalışır; yeni Moyo, öneri uygulanana kadar üç alanlı çağrıya döner |
| `child_gifts_pending()` → (id, item_id, from_name, note, created_at, from_avatar) | O | Kapatılmamış hediyeler, eskiden yeniye; `from_avatar` gönderenin bugünkü avatarı (`migrations/20261027220000_parent_avatar_game.sql`, uygulandı 3 Kasım 2026; hesabı silinmişse null) |
| `claim_child_gift(id)` → boolean | O | İlk çağrı true (kapatır), sonrakiler false |

## 20. Aile davet et (önce "misafir kartı"; `migrations/20261028120000_guest_pass.sql`, uygulandı 3 Kasım 2026; akış `akislar.md` 19)

3 Kasım 2026 (kullanıcı kararı): davet edilen aile 7 + 7 = **14 gün** dener; davet edilen aile ilk kez mağazadan ücretli aboneliğe geçince davet eden aile **1 ay** kazanır (son 365 günde en çok 12). Öneri henüz uygulanmadığı için dosyanın kendisi güncellendi.

| Tablo / alan | Ne | Alanlar | Kim yazar | Kim okur |
|---|---|---|---|---|
| `families.trial_days` | Ailenin kendi deneme süresi (gün, 1–90); boşsa `app_config.billing.trial_days` (14; 19 Kasım 2026 göçünden önce 7) | smallint | yalnız `redeem_guest_pass` (varsayılan + 7 = 21; önce 14) | `family_access_of` |
| `families.bonus_until` | Davet ödülüyle kazanılan ücretsiz sürenin sonu (deneme sonundan sonraysa erişim buna kadar `trial`) | timestamptz | yalnız `referral_on_paid` | `family_access_of`, `my_referrals` |
| `guest_passes` | Ailenin davet kodu | `code` pk (`^[A-Z2-9]{8}$`), `family_id`, `created_by`, `created_at`, `expires_at` (+60 gün), `redeemed_family?`, `redeemed_at?`, `rewarded_at?` (davet edilen aile abone oldu, ödül yazıldı) | yalnız `create_guest_pass` / `redeem_guest_pass` / `referral_on_paid` (istemci yazamaz) | P (kendi ailesinin kodları; RLS) |
| `referral_rewards` | Davet ödülü (davet eden aile başına) | `id`, `family_id` (davet eden), `pass_code` (tekil), `created_at`, `status` (`applied` / `code_pending` / `code_sent` / `capped`), `days` (30), `bonus_until?`, `offer_code?` (Apple teklif kodu), `code_sent_at?` | yalnız sunucu (`referral_on_paid`; Apple kodu havuzdan ya da panelden `referral_assign`, §28) | yalnız `my_referrals` (RLS açık, istemciye hiçbir yetki yok) |

| Fonksiyon | Kim | Ne |
|---|---|---|
| `create_guest_pass()` → `{code, expires_at, new}` | P | Ailenin kullanılmamış, süresi dolmamış kartı varsa aynısı (paylaşılan kod değişmesin); yoksa yeni. Aile başına en çok 20 kart (hint `limit`) |
| `redeem_guest_pass(kod)` → `{ok, trial_ends_at}` ya da `{ok:false, error}` | P | Kod denemesi ortak sınırda (`code_throttled`; hatalı kod `code_attempts`'e yazılır). `error`: `not_found` / `used` / `expired` / `own` (kendi ailesinin kartı) / `already` (aile daha önce kart kullandı) / `premium` (abone) / `not_new` (deneme başlayalı 7 günden fazla) / `too_many_attempts`. Başarıda `trial_days = 30`, deneme başlamadıysa bugün başlar; kartın sahibi ailenin ebeveynlerine `guest_pass_used` bildirimi (kullananın kimliği yok) |
| `family_access_of(aile)` (değişti) | — | Deneme sonu `trial_started_at + coalesce(trial_days, ayar)`, `bonus_until` daha geçse o; dönüşe `trial_days`, `guest_pass` (aile kod kullandı mı) ve `bonus_until` eklendi. Diğer kurallar aynı |
| `referral_on_paid()` (tetikleyici, `family_subscriptions` insert/update of plan, status) | sunucu | Aile mağazadan (`source = 'store'`) ilk kez `premium` + `active`/`grace` olunca, kullandığı davet kodu ödüllenmediyse: kodu `rewarded_at` işaretler; davet eden ailede son 365 günde 12 ödül varsa `capped`; davet eden mağazadan ödüyorsa `code_pending` (Apple teklif kodu gerekir, sunucu Apple aboneliğini uzatamaz); değilse `bonus_until = max(şimdi, bonus_until, deneme sonu) + 30 gün` ve `applied`. `applied` ve `code_pending`'de davet edene `referral_reward` bildirimi (davet edilenin kimliği yok). İade edilen abonelikte ödül geri alınmaz. Ürünlerde App Store ücretsiz denemesi (intro offer) yok; eklenirse webhook dönem türünü geçirmeli |
| `my_referrals()` → `{joined, paid, months, year_left, pending_codes, codes[{code, sent_at}], bonus_until}` | P | Ailenin davet özeti; kimlik yok |

Telefon numarası (ParentApp "Uzman bağla" sonrası, bayrak `parent_sms_verify`; `akislar.md` 19): yeni tablo yok. Numara Supabase Auth'un kendi akışıyla (`auth.updateUser({phone})` → SMS kodu → `verifyOtp(type: 'phone_change')`) `auth.users.phone`'a yazılır; uzmana ve öteki ebeveyne gösterilmez. SMS sağlayıcısı Supabase → Authentication → Sign In / Providers → Phone'da tanımlanınca çalışır (ücretli).

## 21. Günlük rutin v2 (`migrations/20261028200000_routines_v2.sql`, uygulandı 28 Ekim 2026; akış `akislar.md` 5.4 "Günlük rutin v2")

| Tablo / sütun | Ne | Yazar | Okur |
|---|---|---|---|
| `clinic_task_suggestions.routine_group` (uuid), `routine_title` (1–60), `routine_icon` (≤ 40), `routine_position` (0–30), `routine_key` (≤ 60) | Aynı rutin paketinin öneri satırları; grupta ad ve sıra zorunlu | K (insert) | K, P |
| `clinic_task_suggestions.goal_id` | Takip planı hedefi (yalnız aynı paylaşımın hedefi; `cts_goal_guard`); hedef silinince boşalır | K | K, P (ParentApp hedefi `family_care_plan` `goals[].id` ile eşler) |
| `tasks.routine_id` (uuid), `routine_title` (1–60), `routine_icon` (≤ 40), `routine_position` (0–30) | Görevin bağlı olduğu rutin (paketten kabul ya da ParentApp hazır rutini); `routine_id` varsa ad zorunlu. Ödül, onay ve oyun görev görev çalışır | P | P, K (rızalı), O (`child_tasks`, `20261028210000_child_tasks_routine`, uygulandı) |
| `clinic_routines` | Uzmanın kendi rutinleri: `clinic_id` + `created_by` (sunucu yazar, değiştirilemez), `title`, `icon`, `repeat` (`weekdays`/`daily`/`weekly`), `ages` (K/A/B/C alt kümesi; boş = hepsi), `items` jsonb (1–12: `key?`, `title`, `emoji`, `skill?`, `category?`, `difficulty`, `coins` 0–50, `time` HH:MM, `days` 1–7; başka alan reddedilir), `shared`, `archived` | K: oluşturan; klinik sahibi düzenler/siler | K: kendi + ekibe açık; sahip hepsi. Aile ve oyun görmez |

RLS: `clinic_routines` okuma `clinic_id = my_clinic_id()` + `clinician_access()` + (oluşturan / `shared` / sahip); ekleme yalnız uzman (klinik ve oluşturan tetikleyiciyle); güncelleme ve silme oluşturan ya da sahip. Öneri ve görev politikaları değişmedi (ebeveyn öneride yine yalnız `status`, `decided_at`, `task_id` yazar). Test: `test_routines_v2.sql`.

## 22. Takip planı yeniden tasarımı (uygulandı 2 Kasım 2026, `migrations/20261102100000_plan_redesign.sql`, 2 Kasım 2026; akış `akislar.md` 12.1)

| Tablo / sütun | Ne | Yazar | Okur |
|---|---|---|---|
| `care_module_goals` (`module_id`, `goal_id`, `clinic_id`) | Aile programı ↔ hedef, çoklu (bir program birden çok hedefi destekler). Program ve hedef aynı planda olmalı (`care_module_goals_guard`); klinik programdan yazılır | K | K. Aile tabloyu okumaz; gönderilen sürümde `care_modules.pub.goal_ids` (yalnız aileye açık hedefler) |
| `clinic_plan_templates` | Şablonlarım: `title` (1–80), `shared` (false: yalnız ben · true: ekibim), `content` jsonb (`goal` {title 1–120, template_key, domain, measure, target, weeks 1–52, home_support, description} · `modules` ≤ 12 {template_key, title, aim, practice, checklist ≤ 8, weeks} · `routines` ≤ 6 {key, title, icon}; en çok 20 KB), `archived`. Çocuğa ait kayıt (onay, GAS, not) girmez | K: oluşturan (klinik ve yazar sunucuda); oluşturan ya da sahip düzenler/siler | K: kendi + ekibe açık; sahip hepsi. Aile görmez |
| `clinic_task_suggestions.status` | `draft` eklendi: aile görmez, karar veremez, bildirim yok; `care_plan_publish` hepsini `pending` yapar | K | K; P yalnız `draft` olmayanı |
| `clinic_task_suggestions.kind` (`new` / `change`), `target_task_id`, `change_remove` | `change`: ailede ekli göreve değişiklik önerisi; hedef görev bu ailenin ve bu çocuğa atanmış olmalı (`cts_change_guard`); görev başına tek açık öneri (`cts_one_open_change`). Yeni değerler öneri sütunlarında (`reminder`, `repeat_kind`, `repeat_days`, `recurring`, `end_date`); `change_remove` = görevi bitir | K | K, P (ParentApp "Uygula" ile görevi günceller) |
| `care_plan_publish(link)` | Plan anlık görüntüsü + taslak öneriler `pending`; plan ve öneriler için **tek** bildirim (`care_plan_shared`; yalnız öneri varsa `clinic_suggestion`). Gönderilecek hiçbir şey yoksa hata | K | — |
| `care_plan_publish_selected(link, hold[])` (`20261102500000_plan_publish_selected`, uygulandı 2 Kasım 2026) | Aynı gönderim, `hold` içindeki hedef / program / öneri kimlikleri bekler (hedef ve program ailede eski `pub`'ında, taslak taslak kalır). Plan değişmediyse ve öneri yoksa bildirim yok, hata yok. Programın `pub.goal_ids`'i yalnız `pub`'ı dolu hedefler (iç işlev `care_plan_snapshot_hold`, yalnız sunucu; `care_plan_snapshot(link)` ona yönlenir) | K | — |
| `care_plan_draft_token(link)` → metin; `care_plan_publish_selected(link, hold[], p_expected text)` (`migrations/20261222230000_plan_publish_expected.sql`, uygulandı 22 Aralık 2026; test `test_plan_publish_expected.sql`) | Görülmeyen taslak aileye gitmez: özet açılırken önce imza alınır, **sonra** taslaklar okunur; gönderirken imza `p_expected` olarak verilir. Arada hedef, program, program–hedef bağı ya da taslak öneri değiştiyse (bekletilen dahil) hiçbir şey gönderilmez, ipucu `drafts_changed`: uygulama yeniden okur ve özeti yeniden gösterir. `p_expected` yoksa eski davranış; işlev yoksa (PGRST202) uygulama eski yola döner |
| `family_care_plan(link)` | `modules[].goal_ids` ve `routines[]` {id (rutin grubu ya da tek öneri), title, icon, single, goal_id (yalnız aileye gönderilmiş hedef), task_ids} eklendi | — | P |
| `clinic_set_suggestion_goal(ids uuid[], goal uuid)` | Uzman kendi önerilerinin (ailede ekli rutin dahil) hedef bağını değiştirir ya da kaldırır (`null`); yalnız `goal_id` değişir, hedef aynı paylaşımın olmalı (`cts_goal_guard`). Dönüş: değişen satır sayısı | K | — |

RLS ve kurallar: `care_module_goals` uzmanın programı görebildiği/yazabildiği kadar (`care_modules` "modül: klinik" ile aynı). `clinic_plan_templates` `clinic_routines` ile aynı kalıp. Öneri ekleme `status in ('draft','pending')`; geri çekme taslak ya da bekleyen; aile okuma ve karar `status <> 'draft'`. `clinic_update_suggestion` taslak ya da bekleyeni günceller (+ `goal_id`, `change_remove`). Paylaşım bitince taslaklar silinir (`clinic_links_drop_drafts`). Eski ClinicApp doğrudan `pending` ekler ve eskisi gibi tek tek bildirir. Test: `test_plan_redesign.sql`.

## 23. KVKK işletme ve izleme (`migrations/20261102200000_kvkk_ops.sql`, 2 Kasım 2026, **uygulandı**: canlıda doğrulandı 10 Kasım 2026; panel `admin.md` "KVKK işletme", envanter `hukuk/46-veri-envanteri.md`)

| Tablo | Ne | Erişim |
|---|---|---|
| `retention_runs` | İmha kaydı: başlangıç/bitiş, tetik (`cron`/`admin`; `migrations/20261224100000_retention_job_log.sql` ile `job`: ayrı çalışan günlük silme işleri, yalnız silinen kayıt varsa), kuru mu, adım başına sayı (`results`), hata (`errors`), `ok`. Kişisel veri yok; en az 3 yıl | Tablo kapalı (RLS, izin yok); panel `admin_retention_status` |
| `usage_daily_totals` | Süresi dolan kullanım kayıtlarının anonim günlük toplamı: gün, uygulama, `metric` (`active` ya da `event:<olay>`), kişi ve olay sayısı | Tablo kapalı |
| `app_config` `retention` | Süreler (gün; kod denemesi saat) ve `live` (varsayılan **false** = kuru çalıştırma, yalnız sayar) | yalnız panel |

| Fonksiyon | Kim | Ne |
|---|---|---|
| `retention_run(tetik, kuru?)` | yalnız sunucu (pg_cron `retention-nightly`, 00:17 UTC = 03:17 TR) | `hukuk/42` §4 satır 10, 16, 17, 19, 20, 21, 22, 24, 27 + `cron.job_run_details` (7 gün). Her adım ayrı (biri hata verirse diğerleri sürer). 21: hiçbir çocuğa bağlı olmayan ve 30 gün girişsiz **anonim oyun oturumu** silinir (bağlı tablolar zincirleme). 22: denetim kaydı yalnız bu işle ve en az 1 yıl eski kesimle silinir (`admin_audit_immutable` istisnası) |
| `my_data_export()` | authenticated (anonim değil) | **"Verimi indir"**: JSON (`bicim: veri-disa-aktarma-v1`). Ebeveyn: hesap, profil, aile, abonelik, çocuklar (cihaz kimliği yerine `oyun_cihazi_bagli`), görevler + atamalar, tamamlamalar, ödüller, istekler, coin/taş defterleri, haftalık hedef, oyun kayıtları, mesajlar, davranış kayıtları, ev programı kayıtları, uzman paylaşımları, tanışma yanıtları, ebeveyn görevleri + "Yaptım" + taş cüzdanı, ebeveyn dersleri + uygulama günleri, ebeveyn eğitimi (kendi tamamladığı modül + yanıtlar, uygulama kayıtları, yapılacaklar), davranış olayları (kendi bildirdikleri), hediyeler, haftalık hedef ayarları, görev hatırlatmaları, kayıtlı şablonlar, misafir geçişleri, davet ödülleri (`migrations/20261110120000_kvkk_export_v2.sql`, uygulandı 10 Kasım 2026; eğitim ve olay bölümleri tabloları varsa; uygulandı 22 Kasım 2026, `migrations/20261120200000`: eğitim kayıtlarında `egitim` (eğitimin adı), uygulama kaydında `uygulama` (görevin adı), `ailede_kalan` (paylaşım silindi), olayda `behavior_title`); **diğer ebeveynin yazdıkları ayıklanır** (`ayiklanan` sayıları; hediyede not + gönderen adı), dosyalar `dosyalar` listesinde (kova + yol; uygulama imzalı bağlantı üretir). Uzman: hesap, klinik, üyelik (sahipse), belge incelemeleri (dosya yolu yok), anket; danışan kayıtları yok. Herkes: bildirimler, yasal onaylar, KVKK başvuruları, kullanım özeti (olay adı başına sayı, uygulama açılış günleri), cihazlar (jeton yok), kişiye özel ayarlar, hesabındaki ekip işlemleri (yalnız işlem + zaman). Günde en çok 5 (`app_events` `kvkk.data_export`) |
| `ops_health()` | yalnız sunucu (Edge Function `health`) | Sistem sağlığı `{status, checked_at, checks:[{key, level ok/info/warn/fail, label, detail}]}`: `cron`, `retention`, `kvkk` (süresi geçen kırmızı, 7 gün içinde sarı), `verifications` (3 günden eski), `clinic_trials` (3 gün içinde biten), `billing` (son RevenueCat olayı; ödeme açıkken 14 gün sessizlik sarı), `push` (Apple anahtarı olana 10 dk'dır gitmeyen), `net` (pg_net 5xx, son 6 saat), `storage_trash`, `legal`. Kişisel veri yok |
| Edge Function `health` | herkes (Verify JWT **kapalı**) | `GET` → 200 `{status}` / 503 `{status:"fail"}`; başlık `x-health-key: <HEALTH_KEY>` (secret, isteğe bağlı) ile denetim adları + düzeyleri. Sayı/ayrıntı dönmez |

**Uygulamaların yapacağı (SQL uygulanınca):** ParentApp ve ClinicApp › Ayarlar › Gizlilik › **"Verimi indir"**: yeniden giriş (şifre) iste → `my_data_export()` → JSON dosyası paylaşım sayfasıyla kaydedilir; `dosyalar` için istenirse kısa süreli imzalı bağlantılar (`mail`/`abc` kovası, kullanıcının zaten okuyabildiği dosyalar). GameApp: 30 gün girişsiz ve çocuğa bağlanmamış anonim oturum sunucuda silinebilir; oyun oturum yenileme hatasında yeniden anonim oturum açıp kod ekranına dönmeli (bağlı cihazlar silinmez).

## 24. Destek talepleri (`migrations/20261102210000_support.sql`, 2 Kasım 2026, **uygulandı**: canlıda doğrulandı 10 Kasım 2026; panel `admin.md` "Destek")

| Tablo | Ne | Erişim |
|---|---|---|
| `support_requests` | `ref` (`D-` + 6 karakter, kişiye gösterilir), uygulama (parent/child/clinic/other), konu (account/subscription/bug/privacy/clinic/other), e-posta (küçük harf), ad (isteğe bağlı), mesaj (10–3000), durum (new/in_progress/answered/closed/spam), iç not, ilgilenen, yanıt zamanı | Tablo kapalı; yazma yalnız `support_request_create` (sunucu), okuma panel |

| Fonksiyon | Kim | Ne |
|---|---|---|
| `support_request_create(app, konu, e-posta, ad, mesaj)` | yalnız sunucu (Edge Function `support`) | `{ref}` ya da `{error: invalid / too_many / busy}`; e-posta başına 24 saatte 3, saatte toplam 60 |
| Edge Function `support` | herkes (Verify JWT **kapalı**) | `GET` → 302 `<LEGAL_PUBLIC_URL kökü>/destek`; `POST {app, topic, email, name, message, adult, website, elapsed_ms}` → `{ok, ref}`; tuzak alanı dolu ya da 3 saniyeden kısa → sessizce `{ok}` (kayıt yok); `adult` değilse 400 |

**Uygulamaların yapacağı:** ParentApp ve ClinicApp › Ayarlar › "Yardım ve iletişim" → `https://uhelhxqgpcjemadhsifx.supabase.co/functions/v1/support` (tarayıcıda açılır). GameApp: ebeveyn kapısı › Bilgi › "Destek" aynı adres, Safari'de; adrese çocuk/cihaz kimliği eklenmez (`hukuk/50` §10). App Store Connect Support URL: aynı adres.

## 25. Tüm danışanlar dikkat panosu (`migrations/20261102600000_clinic_attention_summary.sql`, uygulandı 2 Kasım 2026; kullanıcı kararı "liste + neden"; `migrations/20261130110000_attention_incidents.sql`, 30 Kasım 2026, uygulandı 1 Aralık 2026: + `incidents_7d`, `incidents_last_at`; `last_family_at` bildirilen olayı da sayar)

Tablo değişmez. Salt okunur özet işlevi; ClinicApp ana ekranında danışan başına tek satır, yalnız olgu söyleyen nedenler (puan, renkli risk, sıralama yok).

| İşlev | Ne | Çağıran |
|---|---|---|
| `clinic_attention_summary()` | `table(link_id, last_family_at, done_7d, abc_7d, abc_last_at, logs_7d, decided_7d, decided_last_at, pending, drafts, plan_unsent, goals_active, review_due, plan_published_at)`. Erişim `clinic_clients` ile aynı (kendi kliniği, etkin paylaşım, `clinician_access`, `clinic_link_visible`). `last_family_at` = ailenin son kaydı (görev "yaptım"/onay, davranış kaydı, program uygulaması, öneri kararı); `drafts` rutin paketini tek sayar; `plan_unsent` = `care_plan_snapshot_hold`'un yazacağı hâlden farklı `pub`; `review_due` = süren hedefte son değerlendirmeden (yoksa eklenişten) 28 gün ya da süre doldu ve son haftasında değerlendirilmedi (ClinicApp `planCore.reviewDue` ile aynı). Yalnız sayı ve zaman döner, metin yok. **(`migrations/20261130110000_attention_incidents.sql`, uygulandı 1 Aralık 2026; test `test_clinic_attention_summary.sql` 4b):** yanıtın sonuna iki alan: `incidents_7d` = son 7 günde ebeveynin bildirdiği olay (`behavior_incidents.created_at`, `abc_7d` ile aynı kural), `incidents_last_at` = son olayın bildirim zamanı. Olay paylaşıma göre sayılır (`behavior_incidents.link_id`; "olay: klinik okur" ile aynı kapsam): bağı boşalmış (ailede kalan) olay ve çocuğun başka klinikle paylaşımındaki olay sayılmaz. Eski 14 alanın adı, sırası ve hesabı aynı (`last_family_at` olayı **saymaz**; "Sessiz kalanlar" için uygulama ikisinin büyüğünü alır); eski sürüm fazla alanı yok sayar. Dönüş tipi değiştiği için işlev düşürülüp yeniden kurulur, izinler aynı. | K |

## 26. Davranış kaydı ↔ uzmanın hedefi (`migrations/20261103120000_abc_goal.sql`, uygulandı 3 Kasım 2026; kullanıcı kararı 3 Kasım 2026)

| Tablo / sütun | Ne | Yazar | Okur |
|---|---|---|---|
| `abc_events.goal_id` | İsteğe bağlı: kaydın ilgili olduğu uzman hedefi (`clinic_goals.id`); hedef silinince boşalır | P (kayıt eklerken ya da düzenlerken; "Hangi hedefle ilgili?") | P, K (rızalı paylaşım; mevcut kural) |
| `abc_events_goal_guard` (tetikleyici, insert / update of goal_id, child_id) | Hedef aynı çocuğun **etkin** paylaşımına ait ve aileye **gönderilmiş** (`pub` dolu) olmalı; değilse hata `goal_mismatch` (23514). Paylaşım sonradan bitse de eski kayıtların bağı kalır | sunucu | — |

ParentApp hedefleri `family_care_plan(link).goals` (yalnız gönderilenler, `status = 'active'`) ile gösterir; seçilmezse "Diğer / emin değilim" (boş). ClinicApp kayıtları hedefe göre süzer ve hedef sayfasında listeler (Klinik penceresi). Test: `test_abc_goal.sql`.

## 27. Hedefe bağlı uzman notu (`migrations/20261103100000_goal_notes.sql`, uygulandı 3 Kasım 2026; ClinicApp kullanıcı kararı "N3")

- `clinic_notes.goal_id uuid null → clinic_goals(id) on delete set null`: not bir hedefe bağlanabilir; hedef silinirse not kalır, bağ boşalır. Tetikleyici `clinic_notes_goal_check`: hedef, notun bağlantısının (`link_id`) hedefi olmalı (`goal_link_mismatch`, 23514). `goal_id` sonradan değiştirilemez (güncelleme izni yok).
- RLS değişmez: not yalnız klinikte (yetkili ekip), aile görmez. Değerlendirme notu ayrıca `goal_ratings.note` (≤ 300, 19 Ekim'den beri; ClinicApp "Değerlendir" penceresinde isteğe bağlı). Önceki uzmanın kayıtlarına (`clinic_inherited_records`) değerlendirme notu girmez.
- ClinicApp: Takip Planı'nda hedefin bej kutusunda not simgesi (sayıyla) + son not; danışan › Notlar'da hedefin adıyla. Sütun yoksa simge görünmez (yalnız değerlendirme notu). Test `test/test_goal_notes.sql`.

## 28. Davet ödülü kod havuzu (`migrations/20261103200000_referral_codes.sql`, uygulandı 3 Kasım 2026; kullanıcı kararı: seçenek B "kod havuzu", elle giriş yedek; panel `admin.md` "Davet ödülleri")

App Store'dan ödeyen davet edene ödül yalnız Apple teklif koduyla verilebilir (§20). Ekip App Store Connect'te **tek kullanımlık** kod üretir (aylık ve yıllık ürün için ayrı, "1 ay ücretsiz", en çok 6 ay geçerli) ve dosyayı panele yükler; ödül yazılınca kod kendiliğinden atanır. Benchmark (3 Kasım 2026): Apple tek kullanımlık kod her biri bir kez, en çok 6 ay; özel kod çok kişiye açık (ödülde yayılır, seçilmedi); RevenueCat: uygulama içi kod penceresi güvenilmez, App Store kod sayfası sorunsuz (ParentApp öyle yapar), mevcut abonede ücretsiz ay sonraki yenilemede başlar, kodlar sandbox'ta denenemez.

| Tablo | Ne | Alanlar | Yazar | Okur |
|---|---|---|---|---|
| `offer_code_pool` | Atanmamış ve atanmış Apple kodları (kişisel veri yok; aileye bağ `referral_rewards.offer_code`) | `code` pk (`^[A-Z0-9]{6,64}$`), `billing` (`monthly` / `yearly`), `batch` (parti adı), `expires_at` (App Store Connect'teki son tarihin başlangıcı, İstanbul), `added_at`, `added_by?`, `assigned_at?` | yalnız `admin_offer_codes_add` / `admin_offer_codes_remove` / `referral_assign` | yalnız sunucu (RLS açık, istemciye kapalı) |

| Fonksiyon | Kim | Ne |
|---|---|---|
| `referral_assign(ödül, kod?, bildir)` → kod ya da null | iç | Ödül `code_pending` değilse null. Kod boşsa havuzdan: ailenin `family_subscriptions.billing`'ine (yoksa aylık) uyan, **en az 14 gün** kalan, en erken bitecek kod (`for update skip locked`). Kod doluysa elle (harf/rakam 4–64; başka aileye gitmiş ya da havuzda atanmış kod olmaz). `status = 'code_sent'`, `offer_code`, `code_sent_at`; bildir: `referral_reward` "Hediye kodun hazır" |
| `referral_assign_pending()` → sayı | iç | Bekleyen ödüllere sırayla havuzdan kod |
| `referral_on_paid()` (değişti) | tetik | §20 ile aynı; `code_pending` yazınca hemen `referral_assign` dener: kod atanırsa **tek** bildirim "1 ay hediye kazandın … kodun hazır", atanmazsa eski "birkaç gün içinde" bildirimi |
| `admin_referral_overview()` | her admin | `invites` (oluşturulan / kullanılan / abone olan, toplam ve son 30 gün), `rewards` (durum sayıları, son 30 günde verilen ay), `pending[]` (aile, tarih, ürün), `sent[]` (son 20, kodun yalnız son 4 karakteri), `pool` (kullanılabilir aylık/yıllık, 30 günde bitecek, süresi geçmiş, atanmış), `batches[]`. Atanmamış kod dönmez |
| `admin_offer_codes_add(kodlar[], ürün, son_tarih, parti?, gerekçe)` | finance | 1–25000 kod; son tarih bugün+15 gün ile 6 ay arası; boşluklar silinir, büyük harfe çevrilir; geçersiz ve tekrar eden atlanır; ardından bekleyenlere atanır. Döner `{batch, added, invalid, duplicate, assigned}`. Denetim `referral.codes_add` (`system`/`offer_codes:<parti>`, yalnız sayılar) |
| `admin_offer_codes_remove(parti?, gerekçe)` | finance | Partideki **atanmamış** kodları siler (yanlış dosya); parti boşsa süresi geçmiş atanmamış kodlar. Denetim `referral.codes_remove` |
| `admin_referral_send_code(ödül, kod?, gerekçe)` | finance, support | Tek ödüle kod: boşsa havuzdan, doluysa elle (yedek yol). Denetim `referral.send_code` (`family`, yalnız son 4 karakter) |

Sağlık (`ops_health`, `kvkk_ops` önerisine eklendi): anahtar `referral` — kod bekleyen ödül ya da aylık kod 5'ten az → sarı; havuz boş ya da kodların bir kısmının süresi 30 gün içinde bitiyor → bilgi.

## 29. Seans planlama ve takip (`migrations/20261105100000_sessions.sql`, uygulandı 5 Kasım 2026; kullanıcı isteği "beş alternatifin geliştirmesini yap"; akış `akislar.md` 20, durumlar `durumlar.md` P18)

Seans uzmanın kendi kaydıdır. Tablolara **yalnız okuma** politikası var; yazma işlevlerle (çalışma saatleri hariç). Aile tablolara bakmaz, yalnız `family_*` işlevleriyle görür.

| Tablo | Ne | Kim okur |
|---|---|---|
| `clinic_sessions` | randevu: uzman, paylaşım (`link_id`, boşsa danışansız blok + `title`), `series_id`, `starts_at`, `duration_min`, `kind`, `mode`, `room_id`, `status`, `cancel_reason`, `visible_to_family`, `booked_by`, ailenin yanıtı (`family_response`, `family_note`), `package_id`, bekleme teklifi (`waitlist_id`, `offer_expires_at`), dış takvim `external_uid` | klinik: danışanlı seansı paylaşımı görebilen (`clinic_link_visible`), danışansızı kendisi ve sahip |
| `clinic_session_records` | seans kaydı: `attendees[]`, `observation`, `worked`, `next_step`, `agenda` [{text, done, source}], `homework` [{kind, id, title}] | seansı gören klinik; **aile görmez** |
| `clinic_rooms` | oda + şube (`location`), `active` | klinik; yazma sahip (`clinic_room_save`) |
| `clinic_session_settings` | klinik başına: `cancel_hours` (24), `count_late_cancel`, `count_no_show`, `reminders` int[] dakika ({120}; `migrations/20261201150000_session_reminder_default.sql`, uygulandı 1 Aralık 2026: önce {1440,120}, Mercek artık tek seçim gönderir), `booking_enabled` (kapalı), `booking_notice_hours` (24), `booking_horizon_days` (21), `slot_minutes` (45) | klinik; yazma sahip (`clinic_session_settings_save`) |
| `clinic_availability` | uzman çalışma saati: `weekday` (ISO 1–7), `start_time`, `end_time`, `room_id`, `bookable` (aile alabilir) | klinik; **doğrudan yazılır**: kendisi ya da sahip |
| `clinic_session_packages` | seans paketi: `title`, `total`, `starts_on`, `ends_on`, `note`, `closed_at` (ödeme yok; kullanılan = paketteki yapıldı + ayara göre gelmedi/geç iptal) | paylaşımı gören klinik |
| `clinic_waitlist` | bekleme listesi: `link_id` başına tek açık satır, `note`, `status` | paylaşımı gören klinik |
| `clinic_calendar_feeds` | uzmanın takvim aboneliği belirteci (48 hex), `show_initials` | yalnız kendisi |
| `clinic_calendar_sources` | uzmanın dış takvim adresi (izinli sunucular: calendar.google.com, pNN-caldav.icloud.com, outlook.office365.com, outlook.live.com; en çok 3) | yalnız kendisi |
| `clinic_external_events` | dış takvimden okunan etkinlik: `uid`, `starts_at`, `ends_at`, `summary`, `session_id`, `ignored` | yalnız kendisi |

| İşlev | Kim | Ne yapar |
|---|---|---|
| `clinic_session_create(p jsonb) → {ids, conflicts}` | uzman | tek ya da `repeat` weekly/biweekly + `count` (≤ 52). `visible_to_family` ise aileye **tek** `session_scheduled`. Çakışmalar (oda / uzman) uyarı olarak döner, engellemez |
| `clinic_session_update(id, p jsonb, scope 'one'\|'following') → {updated, conflicts}` | uzman | saat kayması serideki sonraki planlılara aynı ölçüde; saat değişince aile yanıtı sıfırlanır, aileye tek `session_changed` |
| `clinic_session_set_status(id, status, reason?, waive?) → status` | uzman | `cancelled` iptal süresinin (`cancel_hours`) içindeyse `late_cancel` olur (`waive` ile iptal kalır); `done`/`no_show` başlamadan (30 dk öncesine kadar) yazılmaz; gelecekteki planlı iptal/ertelemede aileye `session_cancelled` |
| `clinic_session_delete(id, scope)` | uzman | kaydı olan seans silinmez (`session_has_record`); öneri `20261228171000`: saati geçmiş planlı seansın notu da kayıttır |
| `clinic_session_record_save(session, p jsonb)` | uzman | kaydı yazar (upsert) |
| `clinic_busy(from, to)` | uzman | klinikteki dolu saatler (uzman, oda), danışan bilgisi olmadan; ≤ 62 gün |
| `clinic_session_settings()`, `clinic_session_settings_save(p)` | uzman / sahip | ayar |
| `clinic_room_save(id?, name, location?, active)` | sahip | oda |
| `clinic_package_save(id?, link, title, total, starts?, ends?, note?, closed?)` | uzman | paket |
| `clinic_waitlist_save(link, note?, remove?)`, `clinic_waitlist_offer(waitlist, starts_at, duration, room?, hours)` | uzman | bekleme listesi; teklif `status='offered'`, aileye `session_offer` |
| `clinic_calendar_feed(action 'get'\|'rotate'\|'set'\|'delete', initials?)` | uzman | abonelik belirteci; adres `…/functions/v1/calendar-feed?t=<belirteç>` |
| `clinic_calendar_source_save(url, label?, remove?)`, `clinic_external_event_mark(event, link?, kind, mode, ignore?)` | uzman | dış takvim; eşitleme Edge Function `calendar-import` (POST, oturumla). Tekrar kuralları: günlük (gün seçimiyle, ör. hafta içi), haftalık, aylık, yıllık; `BYSETPOS` (ayın ikinci salısı gibi) desteklenmez. Tekrar, istenen pencereye atlanarak hesaplanır (en çok 50 bin adım) |
| `family_sessions(from?, to?) → json[]` | ebeveyn | etkin paylaşımın görünür randevuları (−60 … +180 gün; süresi geçmiş teklif yok): id, link_id, child_id, child, clinician, clinic, starts_at, duration_min, kind, kind_label, mode, room, location, status, family_response, family_note, booked_by, offer_expires_at, series, reminders; `fee` (seans ücreti, TL ya da null; `migrations/20261123200000_session_fee_family.sql`, uygulandı 24 Kasım 2026, 40.1) |
| `family_session_respond(id, 'ok'\|'unavailable', note?)` | ebeveyn | gelecekteki planlı seans; "uygun değil" uzmana `session_family_response` |
| `family_offer_respond(id, accept) → 'planned'\|'cancelled'` | ebeveyn | boşalan saat teklifi; uzmana `session_offer_answered` |
| `family_booking_slots(link) → [{starts_at, duration_min}]` | ebeveyn | klinik açtıysa sorumlu uzmanın `bookable` saatlerinden, dolu saatler, bildirim süresi ve ufuk dışı çıkarılarak (≤ 60) |
| `family_book_slot(link, starts_at) → id` | ebeveyn | listedeki saat; en çok 2 gelecek aile randevusu; uzmana `session_booked` |
| `calendar_feed_events(token)`, `calendar_import_sources(clinician)`, `calendar_import_store(...)` | yalnız service_role | Edge Function'lar |

Seans ücreti `clinic_sessions.fee` (yalnız klinik; `migrations/20261123100000_mercek_updates.sql`, uygulandı 23 Kasım 2026): 40.1.

Paylaşım `active`'ten çıkınca (tetikleyici `clinic_sessions_on_link_end`) gelecekteki planlı seanslar ve açık teklifler `cancelled` ("Paylaşım sona erdi"), bekleme satırı `removed`; uzmanın geçmiş seansları ve kayıtları kalır. Testi `supabase/test/test_sessions.sql`; takvim okuyucu testi `supabase/functions/calendar-import/ics_test.ts` (`node --experimental-strip-types --test`).

## 30. Çalışma alanları: uzman birden çok klinikte ve kendi danışanlarıyla (`migrations/20261105090000_workspaces.sql`, uygulandı 5 Kasım 2026; kullanıcı kararı; akış `akislar.md` 21, durumlar `durumlar.md` P19)

Seans önerisinden (29) **önce** uygulanır. Bir uzman (`clinicians`, kişi) birden çok **çalışma alanının** (`clinics`) üyesidir: kendi bireysel alanı (`clinics.personal_of` = uzman) ve ekibine katıldığı klinikler. Danışan, davetin gönderildiği alanındır; alanlar birbirini görmez.

| Tablo / sütun | Ne | RLS |
|---|---|---|
| `clinics.personal_of` | bireysel alanın sahibi (uzman başına en çok bir); aileye `independent = true` (ParentApp yalnız unvan + ad gösterir, klinik adı ve etiket yok) | — |
| `clinics.members_can_invite` | ekip üyeleri aile davet edebilir mi (varsayılan `true`; sahip değiştirir) | — |
| `clinic_members` (clinic_id, clinician_id, role `owner`/`member`, status `active`/`left`, invited_by, joined_at, left_at) | üyelik; rol alandan alana değişir | okuma: kendi satırları + etkin alanın ekibi; yazma yalnız işlevlerle |
| `clinician_codes` (clinician_id, code 8 karakter) | uzmanın kalıcı kişisel kodu | hiç kimse doğrudan okumaz; `clinician_personal_code()` |
| `clinic_member_requests` (clinic_id, clinician_id, requested_by, status, expires_at 7 gün) | kliniğin ekibe ekleme isteği | okuma: hedef uzman + etkin alanın sahibi; yazma işlevlerle |

**Etkin alan:** `my_clinic_id()` istek başlığı `x-clinic-id`'yi (ClinicApp her REST isteğine ekler) etkin üyelikle denetler; geçersizse `null` (hiçbir klinik satırı görünmez, `clinician_me().workspace_invalid`). Başlık yoksa varsayılan alan `clinicians.clinic_id` (etkin üyelik şartıyla): eski uygulama sürümleri ve hizmet rolü çağrıları böyle çalışır. `my_clinic_role()` alandaki rol; `clinic_is_owner()`, `clinician_access()`, `clinic_link_visible()`, `clinic_link_recipients()`, `notify_clinic()` (bildirime `clinic_id` ekler), `clinic_assign`, `clinic_set_responsible`, `clinic_create_invite`, `clinic_invite_email_take`, `suggestions_notify`, `clinic_redact_names`, `account_delete_of` üyelikten okur. Bildirim tetikleyicisi `notifications_clinic_scope` uzman bildirimine `data.clinic_id` yazar (paylaşım, davet kodu, seans ya da çocuk üzerinden); uygulama dokununca o alana geçer. Ses kaydı (Storage `abc`) başlık taşımadığı için `clinic_sees_child_any()` (herhangi bir etkin alan). `clinicians_member_sync` tetikleyicisi eski tek alanlı yazımları (ekip kodu, yönetim araçları) üyeliğe yansıtır.

| İşlev | Kim | Ne |
|---|---|---|
| `clinician_me()` | K | etkin alanla: `role` (alandaki), `personal`, `members_can_invite`, `default_clinic_id`, `workspace_invalid`, `workspaces` (sayı), `has_personal`, `requests` (bekleyen istek sayısı) + eski alanlar |
| `clinician_workspaces() → [{clinic_id, name, role, personal, active, access, default, members, joined_at}]` | K | alan seçici; bireysel alan önce |
| `clinician_personal_workspace() → uuid` | K | bireysel alanı açar (yoksa); deneme süresi uzmanın açtığı alanlarla ortak |
| `clinic_workspace_create(name) → uuid` | K | yeni klinik alanı (sahip); en çok 3; deneme ortak. ClinicApp: Ayarlar › "Kendi kliniğini kur" (hesap seçicide değil; `akislar.md` 21 adım 5) |
| `clinician_personal_code(rotate default false) → text` | K | kalıcı kod; `rotate` yeniler (gönderilmiş istekler geçerli kalır) |
| `clinic_member_request(code) → {status sent/pending, id, name, title, expires_at} \| {error}` | K (etkin klinik alanının sahibi) | `invalid_code` (deneme sınırı `code_throttled`), `self`, `already_member`, `seat_full` (etkin üye + bekleyen istek ≥ koltuk), `personal_workspace`; uzmana `team_request` (`data.request_id`) |
| `clinic_member_requests_mine()` | K | bekleyen isteklerim (klinik adı, gönderen, ekip sayısı, süre) |
| `clinic_member_respond(id, accept) → {status} \| {error closed/seat_full}` | K (hedef uzman) | kabul: üyelik (`member`, `invited_by`), sahiplere `team_joined`; ret: gönderene `team_request_declined` |
| `clinic_member_request_cancel(id)` | K (sahip) | bekleyen isteği geri çeker |
| `clinic_team() → {members[{id,name,title,role,joined_at,invited_by_name,verified_as}], requests[], seat_limit, members_can_invite, personal}` | K | etkin alanın ekibi; istekler yalnız sahibe |
| `clinic_member_remove(clinician)` | K (sahip) | üyeyi çıkarır (sahip çıkarılmaz); ona `team_removed` |
| `clinic_leave()` | K (üye) | etkin klinik alanından ayrılır (sahip ve bireysel alan ayrılamaz); sahiplere `team_left` |
| `clinic_invite_policy_set(bool)` | K (sahip) | ekip üyeleri aile davet edebilir mi; kapalıyken üyenin klinik adına daveti `invite_owner_only` |
| `clinic_member_end(clinic, clinician)` | iç | üyelik `left`; o klinikte atama, sorumluluk (`clinic_links.clinician_id` → null), bekleyen aile davetleri (iptal), gelecekteki seanslar (uzmansız) ve çalışma saatleri kapanır; danışanlar ve uzmanın yazdıkları klinikte kalır; varsayılan alan buysa bireysel alana geçer |
| `family_clinic_links()` | P | yeni sütun `independent` (bireysel alan) |
| `clinic_invite_preview(code)` | P | yeni alan `independent` |
| `clinic_busy_elsewhere(from, to)` (seans önerisinde) | K | etkin alanın uzmanlarının başka alanlardaki seansları: kendisinde alan adıyla, sahipte yalnız "dolu" |

Hesap silme (`account_delete_of`): her etkin alanda ayrı karar: tek kişilikse alan silinir, sahipse alan en eski üyeye (önce başka sahip) geçer, üyeyse sorumlulukları boşalır; bireysel alan silinir.

Eski ekip kodu (`clinic_create_invite('clinician')`, `clinic_join_team`, kayıtta `team_code`) yalnız eski uygulama sürümleri için çalışır ve üyeliği yazar; yeni ClinicApp göstermez (kaldırma DURUM Açık işler). Yönetim paneli işlevleri (`admin_clinic`, `admin_customers`) üye listesini hâlâ `clinicians.clinic_id`'den okur; üyelik tablosuna geçişi yönetim paneli penceresinin işi (DURUM).


## 31. Ebeveyn eğitimi: Gelişim › Ben (`migrations/20261105200000_parent_lessons.sql`, uygulandı 5 Kasım 2026; kullanıcı kararları; akış `akislar.md` 22, taş `ekonomi.md` 5C, durumlar `durumlar.md` P20)

Kısa dersler (3–5 dk) ebeveynin kendisi için; uzman kütüphaneden önerebilir. Dersler bilgi amaçlıdır, tanı ya da tedavi değildir. Bugünkü takip planı programı (`care_modules`, `care_module_logs`; uzmanın yazdığı, çocuğa bağlı ev programı) **değişmez**; ders kataloğu sistem içeriğidir, uzman yazmaz.

| Tablo / sütun | Ne | RLS |
|---|---|---|
| `parent_lessons` (key, title, summary, minutes, body_md, try_text, domain, sources, position, status `draft`/`published`/`retired`) | ders kataloğu; içerik sonra (boşken ParentApp "Yakında") | okuma: girişli herkes, `published` + `retired`; yazma yok (SQL / ileride panel) |
| `parent_lesson_assignments` (clinic_id, link_id, family_id, lesson_key, note ≤ 300, status `active`/`withdrawn`, assigned_by) | uzmanın aileye önerdiği ders; paylaşım başına aynı ders bir kez etkin | okuma: aile (etkin paylaşımdaki etkin öneri), klinik (görebildiği paylaşım); yazma işlevlerle |
| `parent_lesson_progress` (user_id, lesson_key, family_id, assignment_id, status `current`/`learned`/`paused`, started_at, opened_at, learned_at) | ebeveynin dersi; kişi başına en çok bir `current` | okuma: aile; yazma işlevlerle |
| `parent_lesson_practice` (user_id, lesson_key, family_id, day) | "Bugün uyguladım" günleri | okuma: aile; yazma işlevlerle |
| `parent_stone_ledger.reason` | + `lesson`, `lesson_undo` (ref `lesson|<hafta başı>|<an>`) | değişmedi |

| İşlev | Kim | Ne |
|---|---|---|
| `family_lessons() → {today, week_start, catalog[], assigned[{id, lesson_key, link_id, note, created_at}], mine[{lesson_key, status, assignment_id, started_at, opened_at, learned_at, days, week_days[]}], week_practiced, week_stones, week_cap 3, balance}` | P | Gelişim › Ben'in bütün verisi (hafta Pzt–Paz, Türkiye saati) |
| `parent_lesson_start(key) → family_lessons()` | P | "Bu haftanın becerisi" yapar; önceki uygulandıysa `learned`, uygulanmadıysa `paused`; önerisi varsa bağlanır. `lesson_not_found` |
| `parent_lesson_open(key)` | P | ilk açılışı yazar (taş yok) |
| `parent_lesson_finish(key) → family_lessons()` | P | "Öğrendim". `lesson_not_started` |
| `parent_lesson_practice(key, day = bugün, done = true) → {ok, day, week_start, week_days[], week_practiced, week_stones, week_cap, stone_given, balance}` | P | gün bugün ve önceki 6 gün (`date_range`); hafta taşı yeniden hesaplanır (en çok 3). `lesson_not_started` |
| `clinic_assign_lesson(link, key, note) → uuid` | K | önerir (varsa notu günceller); ebeveynlere `lesson_assigned`. `link_not_visible`, `link_not_active`, `lesson_not_found` |
| `clinic_withdraw_lesson(id)` | K | öneriyi geri çeker. `assignment_not_found` |
| `clinic_parent_lessons(link) → [{id, lesson_key, title, note, status, created_at, withdrawn_at, parents[{name, status, opened, days[]}]}]` | K | yalnız kendi önerdiği dersler, öneri tarihinden sonraki günler; paylaşım bitince `parents` boş. `link_not_visible` |
| `tr_today()` | P, K | Türkiye tarihi (yardımcı) |

## 32. Ebeveyn eğitimi (`migrations/20261110100000_parent_trainings.sql`, uygulandı 9 Kasım 2026; kullanıcı isteği; akış `akislar.md` 23, durumlar `durumlar.md` P21; test `test_parent_trainings.sql`)

| Tablo | Ne | Alanlar | Yazar | Okur |
|---|---|---|---|---|
| `parent_trainings` | Uzmanın ebeveyne verdiği eğitim | `clinic_id`, `link_id` (ikisi de paylaşım ya da klinik silinince boşalır: ailede kalan kopya; uygulandı 22 Kasım 2026, `migrations/20261120200000`), `family_id`, `child_id` (sunucu paylaşımdan doldurur; aile ya da çocuk silinince eğitim de silinir; ÖNERİ), `detached_at` (ailede kaldığı an; ÖNERİ), `parent_id` (atanan ebeveyn; boşsa ailedeki ebeveynler), `parent_name` (sunucu doldurur), `title` (eğitim hedefi, 1–200), `status`, `criterion` (≤ 400), `started_at`, `activated_at`, `mastered_at`, `seen_at` (uzmanın son bakışı), `created_by` | K (etkin paylaşım; başka danışana taşınamaz; ebeveyn o aileden); ailede kalan kopyayı kimse değiştiremez | K (bağ duruyorsa); P taslak dışını (`family_trainings`; ailede kalanı `family_kept_trainings`) |
| `parent_training_modules` | Öğrenme modülü (kütüphane öğesi anahtarı) | `item_key`, `position`, `archived`, `completed_at`, `completed_by`, `correct`, `total`, `answers` (jsonb dizi), `reviewed_at` (uzman inceledi) | K ekler / sıralar / arşivler / inceler; tamamlamayı yalnız P (`family_training_module_complete`) | K; P (arşivsiz, taslak dışı) |
| `parent_training_tasks` | Uygulama görevi | `title` (1–80), `description` (≤ 600), `measure`, `position`, `archived` | K | K; P |
| `parent_training_logs` | Ebeveynin uygulama kaydı | `task_id`, `training_id`, `family_id`, `day`, `count` / `successes` + `attempts` / `minutes` (ölçüme göre), `reflection` (≤ 255), `created_by` | yalnız P (`family_training_log`) | K; P (kendi ailesi) |
| `parent_training_todos` | Hızlı yapılacak | `title`, `description` (≤ 255), `position`, `archived`, `done_at`, `done_by`, `rating` (1–5), `reflection` (≤ 140), `reviewed_at` | K yazar / inceler; işaret yalnız P (`family_training_todo_set`) | K; P |
| `parent_training_data` | Uzmanın gözlem verisi | `day`, `value` (0–100) | K | yalnız K |

| İşlev | Kim | Ne |
|---|---|---|
| `clinic_link_parents(link)` | K | Paylaşımdaki ailenin ebeveynleri: `user_id`, `name` (iletişim yok) |
| `family_trainings()` | P | Taslak dışı eğitimlerim (etkin paylaşımlar): modüller, görevler, son 120 günün kayıtları, yapılacaklar; `mine` = bana ya da herkese atanmış |
| `family_kept_trainings()` (uygulandı 22 Kasım 2026, `migrations/20261120200000`) | P | Paylaşımı silinmiş (uzmanın hesabı ya da kliniği kapanmış) eğitimlerim, salt okunur: `family_trainings` biçimi + `detached_at`, `link_id` boş, kayıtların hepsi; uzman ve klinik adı yok |
| `family_training_module_complete(modül, yanıtlar?, doğru?, toplam?)` | P | Modülü bir kez tamamlar (etkin eğitim, atanan ebeveyn); açık uçlu yanıt ≤ 1000 |
| `family_training_log(görev, gün?, sayı?, başarılı?, deneme?, dakika?, düşünce?)` | P | Ölçüme göre zorunlu alan; gün bugün ya da önceki 14 gün (Türkiye) Öneri (`20261228100000`): birebir aynı kayıt 2 dakika içinde yeniden gelirse ilk kaydın kimliği döner |
| `family_training_todo_set(yapılacak, tamam, puan?, düşünce?)` | P | Tamamla (puan 1–5, düşünce ≤ 140) ya da geri al |
| `clinic_training_remind(eğitim)` | K | Etkin eğitimde atanan ebeveyne `training_reminder`; eğitim başına 12 saatte bir (true/false) |

Tetikleyiciler: `parent_trainings_notify` (Etkin → `training_assigned`, Ustalaştı → `training_mastered`; atanan ebeveyn ya da ailedeki ebeveynler), `parent_training_activity_notify` (modül tamamlama, uygulama kaydı, yapılacak tamamlama → `clinic_link_recipients` uzmanlarına `training_activity`). RLS: uzman `my_clinic_id`, `clinician_access`, etkin ve görebildiği paylaşım (`clinic_link_mine` + `clinic_link_visible`); aile `family_link_active` + taslak değil; kayıtlar `my_family_id`.

**Paylaşım silinince ailede kalır (uygulandı 22 Kasım 2026, `migrations/20261120200000_family_keeps_records.sql` + `test_family_keeps_records.sql`; kullanıcı kararı 20 Kasım 2026, hukuk kararı 3A):** paylaşım kaydı (`clinic_links`) yalnız klinik silinince (uzman `delete_account` / panel `admin_delete_user` → `account_delete_of`: tek kişilik klinik ve bireysel alan), aile silinince ya da çocuk silinince silinir; paylaşımı geri almak satırı silmez. Klinik ya da paylaşım kaydı silinince Etkin / Ustalaştı eğitimler ile modül, uygulama görevi, uygulama kaydı ve yapılacak satırları kalır (`link_id`, `clinic_id` boşalır, `detached_at` yazılır); taslaklar, gözlem verisi (`parent_training_data`), ustalık ölçütü, `seen_at`, `created_by` ve ailenin girdisi olmayan arşivli modül / görev / yapılacak silinir (tetikleyici `clinic_links_keep_family_records`, `parent_trainings_guard`). Aile salt okur (RLS `link_id` boşsa `family_id = my_family_id()`; `family_kept_trainings`), yeni kayıt giremez; uzman tarafı (her klinik, aynı çocukla paylaşımı olan başkası da) bağ boşken hiçbir yoldan erişemez. Aile ya da çocuk silinince hepsi silinir (`family_id` / `child_id` zincirleme). Aynı öneride düzeltme: ailede başka ebeveyn varken modül tamamlamış / yapılacak işaretlemiş ebeveyn hesabını silebilir (koruma `completed_by` / `done_by` bağının boşalmasına izin verir); eğitimi kuran uzmanın hesabı silinince `created_by` boşalır.

## 33. Hedef davranışlar ve bildirilen olaylar (`migrations/20261110110000_target_behaviors.sql`, uygulandı 9 Kasım 2026; akış `akislar.md` 24, durumlar `durumlar.md` P22; test `test_target_behaviors.sql`)

| Tablo | Ne | Alanlar | Yazar | Okur |
|---|---|---|---|---|
| `clinic_target_behaviors` | Uzmanın hedef davranışı | `clinic_id`, `link_id`, `title` (1–80), `description` (≤ 1000), `strategies` (jsonb metin dizisi, ≤ 10, her biri 1–200), `status`, `parent_logging`, `log_type`, `started_at`, `archived`, `created_by` | K | K; P (arşivsiz, ebeveyn kaydı açık, etkin paylaşım) |
| `behavior_incidents` | Ebeveynin bildirdiği olay | `link_id` (boş = paylaşım ya da klinik silindi, olay ailede kaldı; uygulandı 22 Kasım 2026, `migrations/20261120200000`), `family_id`, `child_id`, `behavior_id` (boş = diğer ya da hedef silindi), `behavior_title` (hedef davranışın adı, ≤ 80; sunucu yazar, uzman adı değiştirince güncellenir, hedef silinince son ad kalır; görünen ad `behavior_title`, boşsa `other_behavior`; ÖNERİ), `log_type`, `other_behavior` (≤ 120), `occurred_at`, `count`, `duration_min`, `antecedent` / `consequence` (≤ 500), `strategy` (≤ 200), `response` (1–5), `reporter_id`, `reporter_name` | yalnız P (`family_incident_report`) | K (etkin, görebildiği paylaşım; bağ boşsa hiç); P (kendi ailesi, bağ boşken de) |

| İşlev | Kim | Ne |
|---|---|---|
| `family_target_behaviors()` | P | Etkin paylaşım başına `{link_id, child_id, child_name, clinic_id, behaviors[]}` (id, title, description, strategies, log_type, status) |
| `family_incident_report(paylaşım, hedef?, zaman?, sayı?, dakika?, öncül?, sonuç?, strateji?, tepki?, diğer_davranış?)` | P | Olay bildirir; hedefe bağlıysa türe göre zorunlu alan (sıklık → sayı, ABC → öncül + sonuç, süre → dakika), değilse davranışın adı zorunlu; zaman ileri değil, en çok 30 gün geri |

Kayıt türü çoklu seçim (`log_types`; `migrations/20261123100000_mercek_updates.sql`, uygulandı 23 Kasım 2026): 40.3.

Müdahale işareti, tetikleyici / sonuç listesi, "bugün olmadı" ve yön (`direction`; `migrations/20261202110000_report_phase2.sql`, uygulandı 2 Aralık 2026): 48.

Tetikleyici `behavior_incidents_notify` → `clinic_link_recipients` uzmanlarına `behavior_incident`. **ÖNERİ (7 Aralık 2026, `migrations/20261207200000_target_behavior_notify.sql`, uygulandı 8 Aralık 2026; test `test_target_behavior_notify.sql`; `akislar.md` 24 adım 1a):** `clinic_target_behaviors.family_notified_at timestamptz` (aileye "hedef davranış eklendi" bildirimi gittiği an; yalnız sunucu yazar: eklemede boşaltılır, güncellemede eski değer korunur; var olan hedefler sütun eklenirken `created_at` ile doldurulur, yani eski hedef düzeltilince bildirim gitmez) ve BEFORE tetikleyici `clinic_target_behaviors_notify_family` (ekleme ve güncelleme): işaret boş, `parent_logging` açık, `archived` kapalı ve paylaşım `active` ise ailenin her ebeveynine `target_behavior_added` (app `parent`, `child_id` dolu, `data` `{behavior_id, behavior_ids, link_id, count}`); aynı ebeveynin aynı paylaşım için son 10 dakikada gelmiş okunmamış bildirimi varsa yeni satır yerine o güncellenir (başlık "… n hedef davranış ekledi", `behavior_ids` ve `count` büyür; push yalnız ilk satırda gider). İşlev `authenticated`'a kapalı. uygulandı 22 Kasım 2026, `migrations/20261120200000`: `behavior_incidents_fill` (yeni olayda `behavior_title`), `clinic_target_behaviors_title_sync` (ad değişince olaylarda da). Paylaşım kaydı ya da klinik silinince olay silinmez, `link_id` boşalır; hedef davranış (uzmanın kaydı) silinir, adı olayda kalır; aile okur, uzman okuyamaz; aile ya da çocuk silinince olay da silinir (32'deki not).

## 34. Ebeveyn bildirim tercihleri ve "günün adımları tamamlandı" (uygulandı 22 Kasım 2026, `migrations/20261120210000_parent_notification_prefs.sql`, 20 Kasım 2026; kullanıcı kararı bildirim sınırı 5a; akış `akislar.md` 7 ve 25, durumlar `durumlar.md` 8; test `test_parent_notification_prefs.sql`)

| Tablo / alan | Ne | Alanlar | Yazar | Okur |
|---|---|---|---|---|
| `parent_notification_prefs` | Ebeveyn başına anlık bildirim tercihi; satır yoksa varsayılan | `user_id` (PK → `profiles`, hesapla silinir), `step_done` (varsayılan **true**, 26 Aralık 2026'dan beri), `day_complete` (varsayılan **true**), `updated_at` | Yalnız RPC | Kendi satırı (P); aynı ailedeki öteki ebeveyn de göremez |
| `notifications.push` | Telefona gönderilsin mi | boolean, varsayılan true. Tetikleyici `notifications_push_pref` (insert öncesi): app `parent` ve kind `task_done` / `task_declined` → `step_done`, kind `day_complete` → `day_complete`; öteki türler true kalır | sunucu | P, O, K (kendi satırı) |
| `children.day_complete_on` | Çocuk için son gönderilen "günün adımları tamamlandı" günü (günde bir kez) | date | sunucu (istemciye yazma yetkisi yok) | aile, çocuk, bağlı klinik (satırın öteki alanları gibi) |

| İşlev | Kim | Ne |
|---|---|---|
| `parent_notification_prefs()` | P | `{step_done, day_complete}` (satır yoksa varsayılanlar; okumak satır açmaz). Ebeveyn hesabı değilse 42501 |
| `parent_notification_prefs_set(p_key, p_on)` | P | `p_key` `step_done` / `day_complete`, `p_on` true / false; güncel `{step_done, day_complete}` döner. Bilinmeyen anahtar ya da boş değer 22023 |
| İç: `parent_notification_prefs_of(kullanıcı)`, `notifications_push_pref` (tetikleyici), `completions_notify_day` (tetikleyici) | — | İstemci çağıramaz |

- **Push:** satır her durumda yazılır (uygulama içi liste ve rozet aynı). `notifications_push` `push = false` satırda pg_net'i hiç çağırmaz (Apple da Expo da). Edge Function `push-apns` da `push = false` satırı atlar (elle çağrıya karşı; sütun yokken eskisi gibi çalışır).
- **`day_complete`:** `completions` tetikleyicisi `completions_notify_day` (`completions_notify`'dan sonra). Koşullar: durum `pending` ya da `approved` oldu (önceden işaretli değildi), işareti çocuğun cihazı yaptı (`children.user_id = auth.uid()`), gün Türkiye günü bugün (`tr_today()`; dünün geç işareti tetiklemez), çocuğun o gün planlı bütün adımları (`task_assignments` + `task_occurs_on`, `child_tasks` ile aynı) `pending` ya da `approved`, `children.day_complete_on` bu gün değil. Çocuk satırı kilitlenerek sayılır (eşzamanlı son işaretlerden biri bildirimi üretir, ikisi birden üretmez). Alıcı ailenin ebeveynleri (`notify_parents`); başlık "<ad> bugünün adımlarını tamamladı", metin onay bekleyen varsa "Onayını bekleyen n adım var.", yoksa boş; `data` `{child_id, date, steps, pending}`.
- **`tips` ("Hatırlatmalar ve ipuçları"):** üçüncü anahtar `migrations/20261120230000_nudge_engine.sql`'de (bölüm 36; varsayılan **true**); `parent_notification_prefs()` ve `_set` o öneriyle `{step_done, day_complete, tips}` döner, `_set` `tips`'i de kabul eder (son tanım orada).
- KVKK dökümü: `migrations/20261201140000_kvkk_completion_events.sql` (1 Aralık 2026, uygulandı 1 Aralık 2026) ebeveynin dökümüne `adim_gecmisi` bölümünü ekler (ailenin çocuklarının olayları, `family_id` çıkarılır; tablo yoksa bölüm yazılmaz; test `test_kvkk_completion_events.sql`). Saklama süresi notu (`hukuk/42`) açık.

## 35. Huni analitiği, abonelik sağlığı, kıyas (uygulandı 22 Kasım 2026, `migrations/20261120220000_funnel_analytics.sql`, 20 Kasım 2026; panel `admin.md` "Huni, abonelik sağlığı ve kıyas"; test `test_funnel_analytics.sql`)

| Tablo | Ne | Alanlar | Yazar | Okur |
|---|---|---|---|---|
| `store_funnel_daily` | App Store Connect günlük toplamları (kişi yok) | PK (`product` parent / clinic, `day`), `impressions`, `page_views`, `downloads` (≥ 0, boş olabilir), `source` (`manual` / `import`), `updated_by`, `updated_at` | `admin_store_funnel_set` (owner) | `admin_funnel` |
| `kpi_benchmarks` | Kıyas değerleri (yalnız iç karşılaştırma) | PK (`key`, `product`), `label`, `value`, `low`, `high` (alt ≤ üst), `unit` (`%` / `TRY` / `days` / `hours` / `count`), `better` (`high` / `low`), `source`, `source_url` (`https://`), `as_of` (metin, ≤ 40), `note`, `updated_at`. Verilmeyen ad / birim / yön tetikleyici `kpi_benchmarks_fill` ile anahtarın sabit eşlemesinden | `admin_benchmark_set` (owner) ya da seed (SQL Editor) | `admin_benchmarks` |

İkisi de RLS açık, politika yok (istemci okuyamaz / yazamaz). Moyo Premium fiyatı ayrı tabloda değil `app_config.kpi`'de (`parent_monthly_try` / `parent_yearly_try`; öneri 0 ise 349,99 / 3.499,99 yazar).

| İşlev | Kim | Ne |
|---|---|---|
| `admin_funnel`, `admin_funnel_people`, `admin_subscription_health`, `admin_benchmarks`, `admin_benchmark_set`, `admin_store_funnel_set` | panel (`admin.md`) | JSON biçimleri `admin.md` |
| İç: `funnel_step_defs(ürün)` (sıra, anahtar, ad), `funnel_parent_steps(aile, an)` / `funnel_clinic_steps(uzman, an)` (`{adım: ilk zaman}`; anlık değerden sonrası yok), `funnel_depth(ürün, adımlar)` (art arda ulaşılan son adımın sırası), `funnel_cohort(ürün, başlangıç, bitiş, an)`, `funnel_person_trace(ürün, kimlik)` (son olay, son `screen.*`, son görülme), `clinic_billing_state(klinik)` (`paid` / `manual` / `trial` / `expired`), `funnel_kpi(pay, payda)` (`{value, n}`), `funnel_check_args`, `kpi_benchmark_keys()`, `kpi_benchmark_meta(anahtar)`, tetikleyici `kpi_benchmarks_fill` | — | İstemci çağıramaz (bildirim motoru da adım işlevlerini kullanır) |

### Analiz ve öneriler (öneri `migrations/20261225090000_analysis.sql`, `migrations/20261225100000_insights.sql`, `migrations/20261225105000_analysis_engine.sql`, 25 Aralık 2026)

| Tablo / fonksiyon | Ne tutar | Erişim |
|---|---|---|
| `internal_accounts` | Ekip ve deneme hesabı işareti: PK (`kind` family / clinic, `id`), `added_by`, `created_at`; hesap silinince tetikleyici siler | istemciye kapalı; `admin_set_internal` |
| `insight_rules` | Kural ayarı: `key`, tür, ad, açık mı, en az örnek | istemciye kapalı; `admin_insight_rules`, `admin_insight_rule_set` |
| `insights` | Bulgu: `rule_key` + `ref` tek, `level`, `title`, `body`, `action`, `evidence` (yalnız sayı), `status`, ilk/son görülme, sayaç | istemciye kapalı; `admin_insights`, `admin_insight_set` |
| `insight_runs` | Çalışma kaydı: zaman, kural ve bulgu sayısı, hatalar, süre, haftanın özeti (`brief`) | istemciye kapalı |
| `insight_actions` | Uygulanan iş: `insight_id`, `measure` (gösterge ve grup), `done_on`, `verdict`, `result` (yalnız toplam) | istemciye kapalı; `admin_insight_action`, `admin_insight_actions`, `admin_insight_action_cancel` |
| `analysis_calendar` | Tatil, bayram ve elle not: `label`, `day_from`, `day_to` | istemciye kapalı; `admin_calendar`, `admin_calendar_add`, `admin_calendar_remove` |
| `admin_analysis_catalog`, `admin_analysis` | Kimliksiz toplamlar, en az 10 aile | panel, owner (`admin.md`) |
| İç: `is_internal`, `analysis_min_cell`, `analysis_behavior_on`, `analysis_metrics`, `analysis_facts`, `insight_run`, `insight_rule_run`, `insight_put`, `insight_name` | | istemciye kapalı; `insight_run` `service_role` ve zamanlayıcı |

### Platform analizi (öneri `migrations/20261225170000_platform_analysis.sql`, 25 Aralık 2026; kapalı gelir, kurallar `admin.md`)

| Tablo / fonksiyon | Ne tutar | Erişim |
|---|---|---|
| `platform_signals` | Haftalık toplam: `week`, `topic`, `age_band`, `people` (≥ 10, 5'in katı), `rate`, `rest`, `state`, `reason`; kişi bilgisi yok | istemciye kapalı; ileride öneri sisteminin kaynağı |
| `insights.options`, `insights.rice` | Bulgunun seçenekleri ve öncelik hesabı (`reach`, `impact`, `confidence`, `effort`, `score`) | `admin_insights` ile |
| `admin_platform`, `admin_platform_groups`, `admin_platform_topics` | İşlev haritası, gruplara göre kullanım, konu kümeleri | panel, owner |
| İç: `analysis_topics`, `analysis_topic`, `analysis_topics_on`, `platform_functions`, `platform_load`, `platform_map`, `platform_reason`, `platform_hide`, `platform_options`, `platform_advice`, `platform_rule_run`, `platform_signals_save` | | istemciye kapalı |

### Aile grupları, destek erişimi, uzman izni (öneri `migrations/20261225110000_support_access.sql`, `migrations/20261225120000_clinician_grants.sql`, 25 Aralık 2026; kapalı gelir, kurallar `admin.md`)

| Tablo / fonksiyon | Ne tutar | Erişim |
|---|---|---|
| `app_config.panel_access` | `{legal_ready, segments, support, clinician}`; hepsi `false` gelir | `admin_panel_access`, `admin_panel_access_set` |
| `support_access` | Destek erişimi: aile, talep, talebi yazan ebeveyn, davranış metni açık mı, gerekçe, 24 saat geçerli (26 Aralık 2026'ya kadar 60 dakika); 3 yıl | istemciye kapalı; `admin_support_*` |
| `support_edits` | Destek düzeltmesi: kayıt, alan, eski ve yeni değer, talep, gerekçe, dayandığı onay iletisi; yalnız eklenir; 3 yıl; aile silinince değer ve kimlikler boşalır | istemciye kapalı; KVKK dökümünde `destek_duzeltmeleri` |
| `clinic_support_grants` | Uzmanın süreli izni: tür (`note` / `session` / `report`), kayıt, düzeltme var mı, talep, 72 saat, geri alma, ilk açılış; 3 yıl | istemciye kapalı; KVKK dökümünde `destek_izinleri` |
| `clinic_support_edits` | Uzman kaydındaki destek düzeltmesi: alan, eski ve yeni değer; yalnız eklenir; 3 yıl; kayıt ya da klinik silinince boşalır | istemciye kapalı |
| `approval_decisions` | Onay kuyruğu kararı (`20261226210000`): talep, tür, karar, yapılan iş, gidecek e-posta; talep silinince silinir | istemciye kapalı; `admin_approval_*` |
| `breach_log` | Veri ihlali envanteri (`20261226210000`; hukuk/43 §9): ne oldu, veri türleri, kişi sayısı, ciddiyet, önlem, sonuç; kapanınca 5 yıl | istemciye kapalı; `admin_breach_save` |
| `abc_events`, `behavior_incidents`, `clinic_notes`, `clinic_session_records` `.support_edited_at` | Desteğin düzelttiği an; uygulama "Destek tarafından düzeltildi (tarih)" yazar | satırı okuyan okur |
| `support_grant_create(ref, kind, record, edit)` | **Kalktı (26 Aralık 2026, uygulandı: `20261226180000_support_report_only.sql`):** her çağrı hata verir (hint `removed`); Moyo Mercek'te ekran yapılmaz | giriş yapan uzman |
| `support_grant_revoke(grant)` / `support_grants_mine()` | **Moyo Mercek:** izni geri al; izinlerim ve yapılan düzeltmeler (bölüm kapalıyken de çalışır) | giriş yapan uzman |

İç: `panel_gate_open`, `panel_gate`, `family_segments`, `support_access_of`, `support_edit_state`, `support_edit_fields`, `clinic_record_author`, `clinic_grant_of`; `approval_guess`, `approval_state`, `approval_state_kvkk`, `approval_of` (onay kuyruğu, `20261226210000`; alanlar `support_requests.approval_kind`, `support_requests.kvkk_request_id`, `kvkk_requests.approval_kind`); `support_access_prune()` her gece 04.23 (pg_cron `support-access-prune`).

**Karar bekleyen seçenekler** (öneri `…130000_panel_options.sql`, `…140000_option_children.sql`, `…150000_option_clinician_direct.sql`; kapalı, seçilmeyen uygulanmaz; `admin.md` "Karar bekleyen seçenekler"): `app_config.panel_options` (`children`: `legal`, `on`, `model` = `optout`; `clinician_direct`: `legal`, `on`); `support_suggestion_optouts` (destek önerilerini kapatan ebeveyn, istemciye kapalı, KVKK dökümünde `destek_onerileri_kapali`; uygulandı: `20261226160000`); eski izin defteri `child_analysis_consents` `20261226170000_support_suggestions_basis.sql` ile kalktı; `clinic_support_grants.basis` (`clinician` / `direct`) ve `admin_id`. İç: `panel_option_legal`, `panel_option_open`, `panel_option_gate`, `child_analysis_children`, `child_analysis_age`, `child_analysis_facts`, `child_analysis_lists`. **Daraltma (uygulandı: `20261226180000_support_report_only.sql`):** `clinician_direct` işaretine `scope: "report"` eklenir (eski `legal`/`on` sıfırlanır); `clinic_support_grants.purpose`'a `service`; iç `clinic_report_system_part(content)` raporun "Uzmanınızın " ile başlayan metin bölümlerini çıkarır (`admin_clinic_record` ve `admin_user_export` kullanır; `my_data_export` değişmez).

## 36. Sunucu bildirim motoru (uygulandı 22 Kasım 2026, `migrations/20261120230000_nudge_engine.sql`, 20 Kasım 2026; akış `akislar.md` 25 "Sunucu motoru", panel `admin.md` "Otomatik bildirim motoru", durumlar `durumlar.md` 8; test `test_nudge_engine.sql`)

| Tablo / alan | Ne | Alanlar | Yazar | Okur |
|---|---|---|---|---|
| `nudge_rules` | Kural ve sabit metin (kişiye bağ yok) | `key` (PK), `product`, `label`, `trigger` (`step` / `review_waiting` / `inactive` / `trial_ending` / `invite_expiring` / `training_none` / `training_draft`), `from_step`, `requires[]`, `stops[]`, `target_step`, `wait_hours`, `max_age_hours`, `local_from` (en erken saat), `category` (`tip` / `account`), `title` (≤ 120), `body` (≤ 300), `route` (`data.nudge`), `sort`, `enabled`, `updated_at` | Öneri (seed; yeniden çalışınca metin güncellenir, `enabled` korunur), `admin_nudge_rule_set` (yalnız aç / kapat) | motor, panel |
| `nudge_log` | Karar kaydı (kişi kendi kaydını da okumaz) | `user_id` (hesapla silinir), `product`, `rule_key`, `ref` (davet kodu / paylaşım / eğitim / bekleyen "Yaptım" kimliği, gün; boş olabilir), `result` (`sent` / `skipped_limit` / `skipped_quiet` / `skipped_pref` / `holdout`), `detail` (`opened_today` / `daily` / `weekly` / `pause`), `day` (Türkiye günü), `at`, `notification_id`, `opened_at`, `converted_at`. Gönderim ve karşılaştırma kaydı kural + kişi + ref başına tek (benzersiz dizin); atlama kaydı aynı gün tek | yalnız motor (`nudge_run`) ve okundu tetikleyicisi | `admin_nudge_stats` |
| `nudge_pauses` | 14 günlük ara | `user_id` (PK, hesapla silinir), `paused_until`, `started_at` | motor | motor |
| `clinician_notification_prefs` | Moyo Mercek uzman tercihi | `user_id` (PK → `clinicians`, hesapla silinir), `tips` (varsayılan **true**), `updated_at` | yalnız RPC | kendi satırı (K) |
| `parent_notification_prefs.tips` | Moyo "Hatırlatmalar ve ipuçları" | boolean, varsayılan **true** | `parent_notification_prefs_set('tips', …)` | kendi satırı (P) |
| `notifications` (`kind = 'nudge'`) | Motorun bildirimi | `data` `{nudge, rule, ref, id}` (+ `code`, `link_id`, `training_id`; Mercek'te `clinic_id` kendiliğinden) | motor | P, K (kendi satırı) |

Kuralın özellik bayrağı `nudge_rules.feature_flag` (eğitim kuralları → `parent_training`; `migrations/20261123100000_mercek_updates.sql`, uygulandı 23 Kasım 2026): 40.4.

RLS: dört yeni tabloda açık; `nudge_rules`, `nudge_log`, `nudge_pauses` politikasız (istemciye kapalı), `clinician_notification_prefs` yalnız kendi satırını okur, yazma yalnız RPC.

| İşlev | Kim | Ne |
|---|---|---|
| `clinician_notification_prefs()` | K | `{tips}` (satır yoksa varsayılan). Uzman hesabı değilse 42501 |
| `clinician_notification_prefs_set(p_key, p_on)` | K | `p_key` yalnız `tips`; bilinmeyen anahtar ya da boş değer 22023 |
| `nudge_run(p_now default null)` | zamanlayıcı (pg_cron `nudge-run`), `service_role` | Bayrak yoksa `{"ran": false, "reason": "flag_off"}`; varsa son 72 saatin dönüşümünü yazar, adayları sınırlarla değerlendirir: `{"ran": true, "at", "converted", "results": {"sent", "holdout", "skipped_*", "done", "wait", "flag_off"}}`. `p_now` yalnız test içindir. anon / authenticated çağıramaz |
| `admin_nudge_stats`, `admin_nudge_rules`, `admin_nudge_rule_set` | panel | `admin.md` |
| İç: `nudge_candidates(an, moyo, mercek)`, `nudge_try(kişi, kural, ref, ek veri, an)`, `nudge_skip`, `nudge_paused`, `nudge_goal_at`, `nudge_convert`, `nudge_hash` / `nudge_holdout` (FNV-1a % 10 = 0, Mercek `nudgeCore.ts` ile aynı), `nudge_flag_on` / `nudge_flag_any`, `nudge_tips_on`, `family_primary_parent(aile)`, `nudge_clinic_trial_day(bitiş)`, tetikleyici `notifications_nudge_read` (okundu → `opened_at`) | — | İstemci çağıramaz |

- KVKK ve saklama (`migrations/20261120231000_nudge_kvkk.sql`, koordinatör 20 Kasım 2026): `nudge_log` KVKK dökümünde `hatirlatmalar` bölümünde (kural, sonuç, zaman, açılma, hedefe geçiş; metnin kendisi `bildirimler`de). Saklama **12 ay** (bildirimlerle aynı; `hukuk/42` satır 19a): `nudge_log_prune()` her gece 03:41 UTC (pg_cron), `app_config.retention.nudge_log_days` (varsayılan 365, en az 30); imha işi canlı değilken (`retention.live` kapalı) yalnız sayar.


## 37. Güvenlik denetimi düzeltmeleri (uygulandı 22 Kasım 2026, `migrations/20261121100000_security_audit_fixes.sql`, 21 Kasım 2026; test `test_security_audit_fixes.sql`)

Bağımsız doğrulanmış bulgular. İmza değişmedi; uygulamalardaki çağrılar aynı.

| Konu | Değişen | Davranış |
|---|---|---|
| Paylaşım bitince eski uzman | `clinic_link_open(bağ)` (görünür + `status = 'active'`); politikalar: `care_modules`, `clinic_goals`, `care_module_goals`, `goal_ratings`, `clinic_task_suggestions` (okuma, geri çekme), `clinic_link_labels`, `clinic_session_packages`, `clinic_waitlist`, `parent_lesson_assignments`; `suggestions_notify` | Paylaşım bitince bu satırlar uzmana okunmaz, yazılmaz, silinmez; öneri kararı bildirimi gitmez. Bilerek değişmeyenler: `clinic_notes` (uzmanın kendi notu klinikte kalır ve okunur, yazılamaz), `clinic_links` satırı, `clinic_sessions` / seans kaydı (randevu geçmişi), `clinic_inherited_records`. |
| Aile kaydı zincirleme silinmez | tetikleyici `care_modules_keep_family_logs` | Ailenin `care_module_logs` kaydı olan program doğrudan silinemez (`module_has_family_logs`; uzman "Tamamlandı" yapar). Klinik / paylaşım / çocuk / aile silinirken zincirleme silme sürer. |
| `mail` kovası | `mail_object_readable(yol)`; politikalar "posta: aile okur", "posta: aile yükler" | Ebeveyn aile önekinin tamamını okur ve yükler; çocuk cihazı yalnız `messages.child_id` kendisi olan mesajın `media_path` dosyasını ve kendi fotoğrafını (`children.avatar = 'photo:<yol>'`) okur, yükleyemez. Silme yalnız ebeveyn (değişmedi). |
| İstemci zamanları | tetikleyici `client_time_guard` (`completions`: `created_at`, `reviewed_at`, `child_done_at`, `date`; `tasks`: `created_at`, `updated_at`, `start_date`, `end_date`; `clinic_notes.created_at`; `clinic_task_suggestions`: `created_at`, `updated_at`, `decided_at`, `start_date`, `end_date`) | İstemcinin doğrudan yazdığı değer: olay zamanı 2020-01-01'den eski olamaz, şimdi + 5 dakikadan ilerisi **şimdiye çekilir** (saati ileri telefon çalışır; geçmiş değer kalır), plan tarihi 2020-01-01 … bugün + 10 yıl (`22008`, `invalid_time`). `parent_trainings` zamanları da (olay zamanı). Sunucu işlevleri ve service_role bu aralık denetimine girmez. `admin_kpi_summary` / `admin_kpi_apps` medyanı sonsuz değeri atlar. |
| Sonsuz tarih | `finite_time_guard` (tetikleyici, her tablo), `finite_time_guard_attach()` | `infinity` / `-infinity` hiçbir tarih / zaman sütununa yazılamaz (istemci, sunucu, service_role; `22008`, `invalid_time`); yalnız tarih sütunları denetlenir, metin değil. **Kural:** tablo ya da tarih sütunu ekleyen her göç sonunda `select public.finite_time_guard_attach();` çağırır (`test_security.sql` istemcinin yazabildiği her tabloda denetler). Huni adımları (`funnel_parent_steps`, `funnel_clinic_steps`) sonsuz zamanı almaz. |
| Ücretsiz plan | `tasks_free_limit` artık `insert or update of recurring, start_date, end_date, family_id`; `children_free_limit` | Biten adımı yeniden etkinleştirmek de sınıra sayılır; etkin olmayan adım (eklenirken de) sayılmaz. Sayım aile başına `pg_advisory_xact_lock` ile (eşzamanlı ekleme sınırı aşamaz). Davranış kaydı ve mesaj sınırlarında sayım yok. |
| Üyelik bitince takvim | `clinic_member_end`, `calendar_feed_events`, `clinic_external_event_mark` | Üyelik bitince o kliniğe bağlı besleme belirteci, dış takvim kaynakları ve etkinlikleri silinir (uzman yeni alanında yeniden kurar). Besleme yalnız etkin üyesi olunan kliniklerin seanslarını verir; dış etkinlik yalnız seçili alanında seansa çevrilir. |
| KVKK başvurusu | `kvkk_request_create` | Anonim oturum ve çocuk cihazı başvuramaz (`account_required`; çocuk adına veli başvurur, `hukuk/44`). Hesap başına 5 açık başvuru ve kayan 24 saatte en çok 3 başvuru (durum fark etmez; `busy`, e-posta yolu açık); sistem geneli sayaç yok. Sayım hesap başına kilitle. |
| Deneme tekrarı | `email_hash` (Gmail), `email_hash_legacy`, `start_family_trial` | Tam bir `@` olan `gmail.com` / `googlemail.com` adreslerinde nokta atılır, alan birleşir; `+etiket` kuralı aynı. Eşleşme yeni ve eski özetle yapılır (eski satırlar korunur). |
| Sağlamlaştırma | `redeem_guest_pass`, `anon` yetkileri, `clinic_notes_goal_check` | Davet kodu kullanımı deneme sayaçlarını silmez, "kullanılmış" / "süresi dolmuş" yanıtı da deneme sayılır; `anon` rolünün public tablo ve dizilerde hiçbir yetkisi yok, yeni işlevlerde de varsayılan EXECUTE yok (`test_security.sql` denetler); arama yolu `''`. `ops_health` "push" yalnız `push = true` satırları sayar. |
| Destek kaynağı denetimi | `ops_health` anahtar `support_source` ("Destek formu kaynak sınırı"; yalnız `support_requests.source_hash` varsa, 38) | Son 24 saatte "istenmeyen" olmayan kaynaksız destek talebi varsa sarı: `SUPPORT_FORWARD_KEY` Worker'da ve Supabase'de yok ya da eski `support` işlevi yayında (bütün form saatte 30 / KVKK 10 kaynaksız kovayı paylaşır). Ayrıntıda yalnız sayı ve yönerge, kişisel veri yok. |
| Bildirim seli | tablo `notification_push_log` (RLS açık, politika yok), tetikleyici `notifications_push_throttle` (`notifications_push_pref`'ten sonra), `notification_push_exempt(tür)` | Aynı gönderen (`auth.uid()`) → aynı alıcı → aynı tür için kayan 1 saatte en çok 6 anlık bildirim; fazlası ve 10 dakika içinde aynı kayıt (tür + çocuk + `data`) için yinelenen `push = false` (uygulama içinde görünür). Sayım (gönderen, alıcı, tür) başına kilitle. Dışında kalanlar yalnız kişinin tetikleyemediği türler: sunucu / zamanlanmış iş (`auth.uid()` boş), kendine bildirim, `nudge*`, `trial*`, `billing*`, `membership*`, `invite_expired`, `invite_expiring`, `referral_reward` ve yalnız yönetici işlevlerinin yazdığı `verification_*`, `kvkk*`, `admin_message`, `support_answered`. `team_*`, `clinic_shared`, `clinic_revoked`, `invite_claimed` vb. kişi işlemiyle giden türler olağan sınıra tabi (paylaş / sonlandır ya da istek / geri çek döngüsü saatte 6'yı aşmaz). |
| Ders taşı | `parent_lesson_practice`, `parent_lesson_week_stones` | Haftalık taş hesabı `send_gift` ile aynı kilitle (`parent_stones:<kullanıcı>`); eşzamanlı işaretleme haftada 3'ü aşmaz. |
| Bitmiş paylaşımda ders listesi | `clinic_parent_lessons` | Paylaşım etkin değilse `[]` (tablo politikası gibi `clinic_link_open`); görünmeyen bağda hata aynı (`link_not_visible`). |
| Davet ödülü | tablo `referral_paid_transactions` (RLS açık, politika yok), `referral_on_paid` | Ödül yalnız mağaza işlem kimliği (`store_transaction_id`) olan, başka bir aileye bağlı olmayan ve daha önce ödül üretmemiş aboneliğe; kimlik yoksa davet ödülsüz bekler. Yıllık 12 sınırı aynı. |
| Çocuk fotoğrafı | tetikleyici `children_avatar_path_check`, `mail_object_readable` | `photo:<yol>` yalnız `<aile_id>/<dosya>` biçiminde (`..` yok; `invalid_avatar`); eski satırlara dokunulmaz. Çocuk cihazı yalnız kendi ailesinin önekindeki avatarını okur. |

## 38. Destek formu ve davet e-postası sınırları (uygulandı 22 Kasım 2026, `migrations/20261121110000_support_invite_limits.sql`, 21 Kasım 2026; test `test_support_invite_limits.sql`; panel `admin.md` Destek)

| Nesne | Ne |
|---|---|
| `support_requests.source_hash` · `source_wide_hash` | Gönderen kaynağın (adres ya da IPv6 /64) ve geniş ağının (IPv4 /24, IPv6 /48) günlük tuzlu SHA-256 özetleri (adres ve ağ düz yazılmaz; ikisi de 2 gün sonra boşaltılır; panel kuyruğu `admin_support_requests` ikisini de döndürmez). Kaynaksız talepte ikisi de boş. |
| `support_source_salts` | Günlük rastgele tuz; yalnız sunucu, RLS açık, kimse okuyamaz; en çok 2 gün. |
| `support_source_net(adres)` · `support_source_wide(adres)` · `support_salted_hashes(değer)` · `support_source_hashes(adres)` · `support_source_wide_hashes(adres)` · `support_source_hash(adres)` | Adres `inet` ile ayrıştırılır (IPv4'e eşlenmiş IPv6 → IPv4, IPv6 /64; geniş ağ /24, /48; adres olmayan her değer tek ortak kova `invalid`); özetler bugünün ve dünün tuzuyla (sayım ikisine bakar; geniş ağ `wide|` önekiyle). Yalnız sunucu. |
| `support_request_create(…, p_source)` | Kaynak 5/saat, 15/24 saat (`too_many_source`) → e-posta 3/24 saat (`too_many`; kaynak biliniyorsa aynı kaynaktan, kaynaksızsa yalnız kaynaksız talepler; `privacy` muaf) → kaynaksız kova (paylara ek; yalnız kaynaksız satırlar: 30/saat, KVKK 10/saat; `busy`) → KVKK payı 100/saat, genel pay 300/saat (`busy`; doluyken son saatte yazmamış ve geniş ağından da yazılmamış bilinen kaynak bir talep: KVKK 200'e, genel 600'e kadar). "İstenmeyen" işaretliler hiçbir paya sayılmaz. Danışma kilitleri: kaynak → e-posta → pay (kova, geniş ağ ve KVKK sayımı pay kilidinde). Eski 5 parametreli imza kaynaksız. |
| `invite_email_sends` | Gönderim kaydı: uzman (`on delete set null`), davet kodu, alıcı özeti `to_hash`, `pool` (`main` / `new`), zaman; RLS açık, kimse okuyamaz; 8 gün. |
| `invite_email_key(e-posta)` · `invite_email_to_hash(e-posta)` | Alıcı anahtarı: NFKC, görünmez / biçim karakterleri (Unicode Cf, bölünmez boşluk) ve boşluklar atılır, küçük harf; tek `@` varsa yerel kısmı saran çift tırnak, alan adı sonundaki nokta ve `+etiket` atılır; gmail.com / googlemail.com'da nokta atılır, googlemail → gmail; proton.me / protonmail.com / protonmail.ch / pm.me'de `.` `-` `_` atılır, alan adı proton.me; yandex.ru / yandex.com / yandex.com.tr / yandex.ua / yandex.by / yandex.kz / ya.ru'da `.` → `-`, alan adı yandex.ru; me.com / mac.com → icloud.com; ASCII olmayan ya da `xn--` ile başlayan alan adı parçası `*` (Unicode, Punycode ve büyük harf IDN yazımları tek alıcı, yerel ayardan bağımsız; başka IDN alan adlarında aynı yerel kısım da aynı alıcı sayılır, yalnız sıkılaştırır). Kalan: Fastmail alt alan adı adreslemesi (`x@kullanici.fastmail.com`) birleşmez. |
| `invite_email_valid(e-posta)` · `clinic_invites_email_check` (tetikleyici, `clinic_invites` `parent_email` ekleme / değişme) | Adres kırpılır, küçük harfe ve NFC'ye çevrilir. Yerel kısım ASCII harf, rakam ve RFC atext işaretleri (``.!#$%&'*+/=?^_`{\|}~-``; baştaki, sondaki, çift nokta yok; ASCII olmayan yerel kısım reddedilir); alan adı noktayla ayrılmış parçalar: ASCII harf / rakam / tire ya da ASCII olmayan harf (`ali@şirket.com.tr`), son parça en az 2 karakter. Boşluk (her tür), tırnak, köşeli ayraç, `,;:<>\()`, Unicode Cf, bölünmez boşluk, dolgu harfleri, değişim seçicileri, denetim karakterleri, `。．｡`, NFKC'ye göre değişen karakter (tam genişlikli harf, benzer nokta) ve sondaki nokta → `E-posta adresi geçersiz` (`clinic_create_invite`'ın metniyle aynı). Yasak karakterler açıkça listelenir (`[[:alpha:]]` C yerel ayarında ASCII dışını tanımadığı için kullanılmaz). Eski satırlar değiştirilmez; adres boşaltılabilir. |
| `clinic_invite_email_take(kod, uzman)` | Sistem payı: yerleşik hesap (uzman 7 günden eski ya da davetin kliniği ücretli pakette) `main` 200/saat, öteki `new` 60/saat (`rate_global`; yerleşik olmayan hesabın kayan 24 saatteki ilk 2 gönderimi `new` dolu diye reddedilmez (deneme süresinin 2.–7. günü de), paya sayılır, sert tavan 150/saat); alıcı 3/24 saat, 6/7 gün (`rate_recipient`, uzmandan bağımsız, silinen uzmanın satırları dahil; bir davetin 3 gönderimi sığar); uzman 20/24 saat, ilk 24 saatte 5 (`rate_clinician`). Danışma kilitleri: davet satırı → alıcı → uzman → pay (bütün sayımlar pay kilidinden sonra). |

## 39. Destek kutusu: destek@ e-postaları panelde (`migrations/20261122100000_support_inbox.sql`, uygulandı 22 Kasım 2026, canlıda denendi; kullanıcı kararları 1A–5A; test `test_support_inbox.sql`; panel `admin.md` Destek)

Akış: `destek@moyoapp.com.tr` → Cloudflare Email Routing ("Send to a Worker": `admin-panel`) → Worker `email()` (MIME çözülür, düz metin en çok 20 000 karakter, eklerin yalnız adı/boyutu/türü) → Edge Function `support` `POST /support/inbound` → `support_inbound_email` → `support_requests` + `support_messages`. Yanıt: panel → `POST /support/reply` (yöneticinin oturumu) → `admin_support_reply` → Resend (Kimden `SUPPORT_FROM` ya da `Moyo Destek <destek@moyoapp.com.tr>`) → `support_message_sent`. Gmail "farklı adresten gönder" gerekmez.

| Nesne | Ne |
|---|---|
| `support_requests` yeni sütunlar | `channel` (`form` / `email`), `subject` (≤ 200, tek satır), `last_message_at` (eklenirken `created_at`; gelen ve giden iletiyle yenilenir), `kvkk_due_at` (konu `privacy` olunca `created_at + 30 gün`; formdan gelen, e-postada panelden konusu değişen; konu değişince kalkar). `message`: e-postada 1–3000, formda 10–3000. Tetikleyici: form talebinin mesajı konuşmanın ilk gelen iletisi olur (eski talepler geri dolduruldu). |
| `support_messages` | Konuşma: `direction` `in` / `out` / `note`, `auto` (otomatik "alındı"), `author` (ekip üyesi, `on delete set null`), `from_email`, `body` (1–20 000), `message_id` (gelen iletinin Message-ID'si, köşeli ayraçsız, boş değilse benzersiz: yinelenen teslim yazılmaz), `attachments` (`[{name, size, type}]`, en çok 20, içerik yok), `auth` (`pass` / `fail` / `none`; yalnız e-postayla gelende dolu, formun iletisinde boş), `send_status` (yalnız `out`: `pending` / `sent` / `failed`), `sent_at`, `send_error` (kısa kod, ≤ 80). RLS açık, politika yok; taleple birlikte silinir (`on delete cascade`). |
| `support_canned_replies` | Hazır yanıtlar: `title` (1–80), `body` (1–5000), `position`, `updated_at`; tablo boşken beş tohum (Şifre sıfırlama, Aboneliği iptal etme, Uygulama hatası, Uzman hesabı, KVKK başvurusu alındı). RLS açık, politika yok. |
| `support_inbound_drops` | Sınır nedeniyle alınmayan gelen e-posta sayacı (saat, sayı; kişisel veri yok; 8 gün). RLS açık, politika yok. |
| `support_inbound_email(from, from_name, subject, body, message_id, refs, attachments, auto, auth)` | Yalnız service_role. Eşleşme: konudaki `[D-XXXXXX]` ve talebin e-postası gönderenle aynı; yoksa References / In-Reply-To'daki Message-ID aynı gönderenin gelen iletisi; yoksa yeni talep (`app`/`topic` `other`, ad ≤ 80). Başkasının numarası yeni talep açar. Eski konuşma: `answered`/`closed` → `new` (yeniden açılır), `spam` kalır. Sınır (e-postayla gelen iletiler, 24 saat): aynı adresten 20'den sonra istenmeyen talebe (gövde 2000; aynı günün istenmeyen talebine eklenir), 100'den ya da sistemde 2000'den sonra `{"ok":false,"error":"dropped"}`. `ack` (otomatik yanıt): yeni talep, otomatik ileti değil, gönderen `moyoapp.com.tr` (alt alan adları dahil) değil, `auth` `fail` değil, o adrese 24 saatte 3'ten az. Dönüş `{ok, ref, request_id, new, reopened, ack, ack_message_id, ack_body, notify}` ya da `{ok, duplicate, ref}`. Danışma kilitleri: Message-ID → gönderen → sistem. |
| `support_message_sent(ileti, ok, hata)` | Yalnız service_role. Bekleyen giden iletiye bir kez; öneri `20261228181000`: sonradan gelen "gönderildi" bilgisi "gönderilemedi"nin yerine geçer, tersi olmaz; gönderilemeyen insan yanıtında talep `in_progress`. |
| `admin_support_requests(durum, limit)` | `open` · `answered` · `closed` · `spam` · `all` · `kvkk` (konu `privacy`, kapanmamış, istenmeyen değil; `kvkk_due_at` sırası). Öteki sekmeler `last_message_at` en yeni önce. Alanlara `message_count` eklendi; kaynak özetleri dönmez. |
| `admin_support_thread(id)` | `{request, messages[{id, created_at, direction, auto, author_name, from_email, body, attachments, auth, send_status, send_error}], previous[{id, ref, created_at, status, subject}] (aynı e-posta, en çok 10), account{kind: parent / clinician / both / null, user_id}}` |
| `admin_support_reply(id, gövde, kapat=false)` | Giden ileti (`pending`), durum `answered` / `closed`, denetim `support.reply`; dönüş `{message_id, to, subject, ref, body, name}`, konu `Re: <konu ya da Destek talebiniz> [D-XXXXXX]` (numara bir kez). Boş gövde ve `spam` talep reddedilir. |
| `admin_support_note(id, metin)` | İç not; denetim `support.note` (metin yok). Dönüş `{message_id, created_at}`. |
| `admin_support_update(id, durum, iç not, gerekçe, konu=null)` | Eski 4 parametreli çağrı aynen çalışır; durum boşsa değişmez; konu ve KVKK sayacı. |
| `admin_support_canned()` · `admin_support_canned_save(id, başlık, metin, sıra, gerekçe)` · `admin_support_canned_delete(id, gerekçe)` | Hazır yanıtlar (en çok 100); denetimde başlık ve sıra. |
| `ops_health` | `support_mail`: son 24 saatte gönderilemeyen ya da 15 dakikadır bekleyen giden ileti veya alınmayan gelen e-posta → sarı (yalnız sayı). `support`: "2 günden uzun yanıtsız" artık son iletiye göre. |

Edge Function `support` (Verify JWT kapalı): `POST /support` (form, değişmedi; ekip uyarısı yalnız `SUPPORT_NOTIFY_TO` tanımlı ve `moyoapp.com.tr` dışındaysa), `POST /support/inbound` (`x-moyo-forward-key`; 256 KB; 200 `{ok, ref}` · 200 `dropped` · 400 · 401 · 413 · 503), `POST /support/reply` (oturum + `apikey`; CORS yalnız panel; 200 `{ok, status}` · 400 `invalid` · 401/403 `forbidden` · 502/503 `send_failed`). Saklama: imha işi adım 25 (iletiler taleple; her ileti `updated_at`'i yeniler).

## 40. Moyo Mercek 23 Kasım güncellemeleri (`migrations/20261123100000_mercek_updates.sql`, uygulandı 23 Kasım 2026; kullanıcı kararları 23 Kasım 2026; akış `akislar.md` 27, durumlar `durumlar.md` P18 / P22 / P23 / 8, bayrak `admin.md`; test `test_mercek_updates.sql`)

### 40.1 Seans ücreti

| Alan | Ne | Yazar | Okur |
|---|---|---|---|
| `clinic_sessions.fee` | `numeric(10,2)`, boş olabilir, 0–1.000.000 (TL); uzmanın elle yazdığı ücret. Ödeme / tahsilat / fatura yok | K (`clinic_session_create`, `clinic_session_update`) | K (tablo politikası "seans: klinik okur"; Moyo Mercek `select` listesine `fee` ekler); aile yalnız `family_sessions` ile, aileye gösterilen randevuda (`20261123200000`, uygulandı) |

- `clinic_session_create(p)` ve `clinic_session_update(id, p, scope)`: `p.fee` sayı (`450.5`) ya da noktalı metin (`"450.50"`), en çok iki ondalık; boş metin ya da `null` → ücret yok; virgül, eksi, üç ondalık, 1.000.000 üstü → hata `fee_invalid` (22023). Oluştururken serideki her seansa aynı ücret; düzeltirken `fee` anahtarı varsa kapsamdaki her seansa (`one` yalnız bu, `following` bu ve serideki sonraki planlılar), anahtar yoksa ücret değişmez. Öteki her şey önceki tanımla aynı (29).
- **Aile ücreti yalnız aileye gösterilen randevuda görür** (kullanıcı kararı 23 Kasım 2026; `migrations/20261123200000_session_fee_family.sql`, uygulandı 24 Kasım 2026): `family_sessions` her randevuda `fee` döndürür (sayı ya da null). Aileye gösterilmeyen seans (`visible_to_family` false, danışansız blok, paylaşımı bitmiş) ve ücreti hiçbir yoldan gitmez; tabloda aileye politika yok. `family_session_respond`, `family_offer_respond`, `family_booking_slots`, `family_book_slot`, `session_notify_family` (bildirimde yalnız tarih / saat), `calendar_feed_events` (uzmanın kendi .ics'i) `fee` okumaz; KVKK dökümünde seans yok. Ücret bilgi alanıdır: ödeme, tahsilat, fatura yok. Test bunu, başka ailenin görmediğini ve `family_sessions` dışındaki `family_*` kaynaklarında `fee` geçmediğini denetler.

### 40.2 Raporu aileye gönder

| Tablo | Alanlar | Yazar | Okur |
|---|---|---|---|
| `clinic_shared_reports` | `id`, `link_id` (→ `clinic_links`, silinince boş), `clinic_id` (→ `clinics`, silinince boş), `family_id` (→ `families`, zincirleme), `child_id` (→ `children`, zincirleme), `sent_by` (→ `auth.users`, silinince boş), `clinician_name` (≤ 120; gönderim anındaki "ad, unvan"), `title` (1–120), `period_start` / `period_end` (ikisi birlikte ya da ikisi boş, başlangıç ≤ bitiş), `content` (jsonb, biçim v1), `created_at`, `seen_at` (bir ebeveynin ilk açışı) | yalnız `clinic_report_share` | yalnız işlevler (RLS açık, politika ve tablo yetkisi yok) |

Rapor ailede kalır: paylaşım bitince, paylaşım kaydı ya da klinik silinince de (`family_keeps_records` ilkesi, 32–33); yalnız aile ya da çocuk silinince silinir. Başka hiçbir şey silmez (imha işinde adımı yok).

**İçerik biçimi v1** (`report_content_check`; bilinmeyen anahtar her düzeyde **reddedilir**: yeni alan yeni `v` ve sunucu değişikliğiyle gelir; metin dışı değer yalnız `v`'de):

```json
{ "v": 1,
  "child":  { "name": "Mira" },                              // isteğe bağlı, ≤ 120 (ebeveynin girdiği ad)
  "period": { "start": "2026-10-26", "end": "2026-11-22" },  // isteğe bağlı, YYYY-MM-DD, başlangıç ≤ bitiş
  "footer": "…",                                             // isteğe bağlı, ≤ 500 (Mercek EXPORT_FOOTER'ı yazar)
  "sections": [                                              // 1–40 bölüm; her bölümde isteğe bağlı "title" ≤ 200
    { "type": "text",  "title": "Özet", "body": "≤ 8000" },
    { "type": "kv",    "rows": [["Tamamlama", "%72"]] },     // ≤ 60 satır, her satır tam 2 metin ≤ 300
    { "type": "table", "columns": ["Hafta", "Oran"], "rows": [["26.10 – 01.11", "%71"]] },  // sütun ≤ 12, satır ≤ 200, hücre ≤ 12 metin ≤ 300
    { "type": "list",  "items": ["≤ 500"] }                  // ≤ 60 öge
  ] }
```

**İçerik biçimi v2** (`migrations/20261202100000_report_content_v2.sql`, **uygulandı 2 Aralık 2026**; rapor Aşama 1b, tanım ve alan kuralları `rapor.md` §6.3; test `test_report_content_v2.sql`): `"v": 2`; v1'in dört türü aynen, üç grafik türü eklenir: `series` (haftalık çizgi: 2–26 ardışık Pazartesi, ≤ 4 çizgi, ≤ 3 evre çizgisi, seans ve eksik kayıt haftaları, zorunlu metin karşılığı `alt`), `bars` (pay çubukları, ≤ 20 satır, isteğe bağlı başvuru çizgisi), `dumbbell` (ilk → son dönem, ≤ 20 satır, 0–100 ya da boş). Sayı yalnız bu türlerin tanımlı alanlarında; başlangıç aralığı bandı ve ısı haritası alanı yok (gizlilik). Hata anahtarları aynı. Mercek v2'yi yalnız `report_content_v2` bayrağı açıkken gönderir (`admin.md`); eski Moyo v2 bölümünü göstermez. Yeni iç yardımcılar `report_num_ok`, `report_int_ok`, `report_label_ok`, `report_enum_ok`, `report_arr_ok`, `report_idx_ok`, `report_chart_check` istemciye kapalı.

Bütün içerik (jsonb metni) ≤ 256 KB (`content_too_large`). Biçim hatası `content_invalid` (hata ayrıntısında `detail`: hangi alan, ör. `sections[3].rows`). Moyo içerikteki metni düz metin olarak gösterir (HTML yorumlamaz).

| İşlev | Kim | Ne |
|---|---|---|
| `clinic_report_share(p_link uuid, p_title text, p_period_start date, p_period_end date, p_content jsonb) → uuid` | K | Seçili çalışma alanının uzmanı (`clinician_access`), paylaşım açık ve ona görünür (`clinic_link_mine`: etkin + bu alanın + `clinic_link_visible`). Başlık kırpılır. Paylaşım başına kayan 24 saatte en çok 20 (paylaşım kilidiyle sırayla). Uzman adı + unvanı kopyalanır. Ebeveynlere `report_shared` (aşağıda). Dönen: rapor kimliği |
| `clinic_reports_sent(p_link uuid) → jsonb` | K | `[{id, title, period_start, period_end, clinician_name, mine, created_at, seen_at}]`, en yeni önce; içerik yok. Paylaşım bu alanda ve uzmana görünürken (`clinic_link_visible`; paylaşım bitse de liste kalır). `seen_at` yalnız paylaşım etkinken ya da bitmeden önce açıldıysa döner (bittikten sonraki açılış uzmana gösterilmez) |
| `family_reports(p_child uuid default null) → jsonb` | P | Ailenin arşivi: `[{id, child_id, child_name, title, clinician_name, period_start, period_end, created_at, seen_at}]`, en yeni önce; içerik yok; `p_child` ile tek çocuk. Paylaşım bitse ya da silinse de. Ailesi olmayan hesapta `[]` |
| `family_report(p_id uuid) → jsonb` | P | `{id, link_id, child_id, child_name, title, clinician_name, period_start, period_end, created_at, seen_at, content}` (gönderen kimliği, klinik ve aile kimliği dönmez). İlk açışta `seen_at` yazılır; sonraki açışlar değiştirmez |

Hatalar (ileti Türkçe, `hint` sabit anahtar): `no_access` (P0402 "Üyelik etkin değil"; ebeveyn de bunu alır), `link_not_visible` (42501 "Bu aileyle paylaşım açık değil": paylaşım yok, bitti, başka klinik, başka alan), `title_invalid`, `period_invalid`, `content_invalid`, `content_too_large` (22023), `too_many_reports` (P0001), `report_not_found` (P0002; başka aile, uzman, oturumsuz).

**Bildirim** `report_shared` (app `parent`, ailenin bütün ebeveynleri; `child_id` dolu): başlık "Uzmanınızdan yeni rapor", metin "Uzmanınız bir rapor paylaştı. Moyo'da açabilirsiniz." (çocuk adı ve klinik ayrıntı yok); `data` `{report_id, link_id}` → dokununca `family_report(report_id)` sayfası. Gönderen uzman olduğu için olağan anlık bildirim sınırına tabi (`notification_push_exempt` dışında; aynı uzmandan aynı ebeveyne saatte 6 bu tür, 12 toplam; satır her zaman yazılır). İç yardımcılar `report_content_check`, `report_content_fail`, `report_str_ok`, `report_strs_ok`, `report_keys_ok` istemciye kapalı.

### 40.3 Kayıt türü çoklu seçim

| Alan | Ne |
|---|---|
| `clinic_target_behaviors.log_types` | `text[] not null default '{frequency}'`, 1–3 tekil değer `frequency` / `abc` / `duration`, sunucu sabit sıraya dizer (frequency, abc, duration) ve tekrarı düşürür. Var olan satırlar `{log_type}` ile doldu |
| `clinic_target_behaviors.log_type` | eskisi gibi durur, her zaman `log_types[1]` |
| `behavior_incidents.log_types` | bildirim anındaki türlerin kopyası (hedefe bağlı değilse boş); `log_type` = ilk tür. Var olan olaylar `{log_type}` ile doldu |

- Tetikleyici `clinic_target_behaviors_log_types` (ekleme ve güncelleme): eklemede `log_types` verilmediyse (boş, ya da varsayılan `{frequency}` kalmış ve `log_type` başka bir tür: eski Moyo Mercek) `{log_type}`; güncellemede `log_types` değişmeden yalnız `log_type` değiştiyse (eski Moyo Mercek) `log_types = {log_type}`; öteki her durumda `log_types` kazanır. Boş dizi, boş öge ya da bilinmeyen tür `check_violation`. **Yeni Moyo Mercek yalnız `log_types` yazar** (`log_type` göndermez). `behavior_incidents_fill` aynı eşitlemeyi olayda yapar.
- `family_target_behaviors()` her davranışta `log_types` da döndürür (`log_type` kalır). Uzman tabloları doğrudan okur (`select *` ile `log_types` gelir); olaylar da öyle (aile RLS'iyle, uzman "olay: klinik okur").
- `family_incident_report` (imza ve hata anahtarları aynı): hedefe bağlı olayda **seçili her türün** alanı zorunlu ve yazılır (sıklık → `p_count` `count_required`, ABC → `p_antecedent` + `p_consequence` `abc_required`, süre → `p_duration_min` `duration_required`); seçili olmayanın alanı yazılmaz. "Diğer" olay değişmedi. **Uyumluluk:** eski Moyo yalnız ilk türün alanını gönderir; çok türlü davranışa eski sürümden bildirim ilk eksik alanın hatasıyla reddedilir (tek türlü davranışlar eskisi gibi). Moyo güncellenmeden uzmanların çoklu seçimi kullanmaması önerilir.

### 40.4 Ebeveyn eğitimi bayrağı ve bildirim motoru

- Bayrak `parent_training` (`admin.md`): satır yoksa kapalı; uygulamalar `client_config` ile okur.
- `nudge_rules.feature_flag` (yeni sütun, boş olabilir): kural yalnız bu bayrağı açık kişiye gider (`flag_on`: kişiye istisna → genel bayrak + yüzde). `clinic_training_none` ve `clinic_training_draft` → `parent_training`; ötekiler boş. `nudge_try` bayrak kapalıysa `flag_off` döner ve kayıt yazmaz (bayrak açılınca kuralın süresi dolmamışsa gönderilir). `admin_nudge_rules()` `feature_flag`'i de döndürür. Moyo'da ebeveyn eğitimine / derslere yönelik kural yok.

Ayrıca `finite_time_guard_attach()` yeni tabloya takılır.

## 41. Ebeveyn eğitimi sunucuda kapalı (`migrations/20261123210000_parent_training_off.sql`, uygulandı 24 Kasım 2026; kullanıcı kararı 23 Kasım 2026; akış `akislar.md` 27.4, bayrak `admin.md`; test `test_parent_trainings.sql` 9, `test_parent_lessons.sql` son bölüm, `test_funnel_analytics.sql`)

Bayrak `parent_training` (satır yoksa kapalı) uzmanın ebeveyn eğitimini (32) ve Moyo'nun kısa ebeveyn derslerini (31) sunucuda da açar / kapatır. Kişiye özel açılış (`user_flags`) o kişi için her şeyi açar.

| Ne | Bayrak kapalıyken |
|---|---|
| `parent_training_on()` | çağıranın bayrağı (`flag_on(auth.uid(), 'parent_training')`); authenticated çağırır (politikalarda kullanılıyor) |
| `parent_training_require()` | bayrak kapalıysa hata `feature_off` (42501); yalnız sunucu içi |
| `parent_training_kinds()` | `training_assigned`, `training_mastered`, `training_reminder`, `training_activity`, `lesson_assigned` |
| Tetikleyici `notifications_feature_gate` (BEFORE INSERT) | bu türlerden satır, **alıcının** bayrağı kapalıysa yazılmaz (anlık bildirim de gitmez) |
| Politika "bildirim: kapalı özellik görünmez" (kısıtlayıcı, select) | bu türlerdeki eski satırlar listede, okunmamış sayısında ve canlı akışta görünmez; bayrak açılınca geri gelir |
| Politika "eğitim: bayrak kapalıyken kapalı" (kısıtlayıcı, all) | `parent_trainings`, `parent_training_modules`, `parent_training_tasks`, `parent_training_logs`, `parent_training_todos`, `parent_training_data`, `parent_lessons`, `parent_lesson_assignments`, `parent_lesson_progress`, `parent_lesson_practice`: istemci okuyamaz, yazamaz (eski uygulama sürümü de) |
| `training_family_actor`, `training_clinic_mine` | false → `family_training_module_complete`, `family_training_log`, `family_training_todo_set`, `clinic_training_remind` reddeder |
| `parent_lesson_require` | `feature_off` → `family_lessons`, `parent_lesson_start`, `parent_lesson_open`, `parent_lesson_finish`, `parent_lesson_practice` reddeder |
| `family_trainings`, `family_kept_trainings`, `clinic_parent_lessons` | boş liste |
| `clinic_assign_lesson`, `clinic_withdraw_lesson` | `feature_off` |
| `funnel_step_defs` (stable) | Moyo Mercek hunisinde `first_training` yalnız bayrak genelde açıkken (`feature_flag_global`). **`migrations/20261208120000_funnel_free_plans.sql` (kullanıcı kararı 8 Aralık 2026, uygulandı 8 Aralık 2026):** `trial_end` iki üründe kalkar; Mercek'te `first_training` yerine `first_suggestion` (aileye giden ilk öneri, `clinic_task_suggestions`, taslak sayılmaz; `funnel_clinic_steps` yazar); Moyo'da `paid` / `renewed` yalnız `billing.enforce` açıkken. Aynı öneride `admin_subscription_health` kıyas göstergeleri: Moyo'da `trial_to_paid` yok, Mercek'te `signup_to_paid`; `kpi_benchmarks`'ın `trial_to_paid` satırları silindi. **`migrations/20261208130000_funnel_survey_seen.sql` (Koordinatör 5 A, uygulandı 8 Aralık 2026):** Mercek'te `survey_done` atlanmış anketi de sayar, adı "Karşılama anketi geçildi" (`funnel_clinic_steps`) |
| `admin_nudge_stats` | her kurala `feature_flag` ve `flag_on` (bayrak genelde açık mı) |

Etkilenmeyen: sunucu işlevleri (KVKK dökümü `data_export_of`, hesap silme, "kayıtlar ailede kalır" tetikleyicileri) sahip yetkisiyle çalışır; veri silinmez.

## 42. Hesap silmede yeni giriş şartı (ÖNERİ `proposed/20261124100000_delete_recent_login.sql`, 24 Kasım 2026; **uygulanmadı**; akış `akislar.md` 28; test `test_delete_recent_login.sql`)

| Ne | Davranış |
|---|---|
| `recent_password_login(p_minutes default 10) → boolean` | Çağıranın oturum belirtecindeki `amr` listesinde son `p_minutes` dakikada `password` yöntemi var mı (ileri tarihli ve bozuk kayıt sayılmaz). authenticated çağırır; yalnız kendi oturumunu söyler |
| `delete_account()` | Bayrak `delete_recent_login` çağıran için açıksa ve hesap anonim değilse, `recent_password_login(10)` yoksa reddeder: 42501, ipucu `recent_login_required`. Bayrak kapalıyken önceki davranış |

Şifre SQL'e gönderilmez (sunucu günlüklerine düşmez); denetim Supabase Auth'un imzaladığı oturum belirtecine dayanır.

## 43. Tamamlama iz kaydı (`migrations/20261130100000_completion_events.sql`, 30 Kasım 2026; uygulandı 1 Aralık 2026; olay adları `durumlar.md` 1.2; test `test_completion_events.sql`)

Neden: `completions` satırı durum değiştikçe ezilir, çocuğun "Geri al"ı satırı siler; uzman raporu "Yaptım"ı geri çekmeyi, "Yapamam"ı ve "Tekrar dene" sayısını gösteremiyordu. İz, dosyanın uygulandığı andan başlar (geçmiş doldurulmaz).

| Tablo | Ne | Alanlar | Yazar | Okur |
|---|---|---|---|---|
| `completion_events` | Tamamlamanın her durum değişimi için bir satır (yalnız eklenir) | `id` (sıra), `family_id`, `child_id` (çocuk ya da aile silinince olay da silinir), `task_id` (adım silinince boşalır, olay kalır), `day` (tamamlamanın günü = `completions.date`), `event`, `actor` (`child` / `parent` / `system`), `old_status` (boş = kayıt yoktu), `new_status` (boş = kayıt silindi), `decline_reason` (yalnız `decline` olayında), `at`. Serbest metin (ebeveyn notu, adım başlığı) ve kişi kimliği (hangi ebeveyn) **yok** | yalnız sunucu (tetikleyici `completions_events`) | P (kendi ailesi); K (`completions` ile aynı koşul: `clinic_sees_child`, yani etkin paylaşım, kendi çalışma alanı, üyelik açık, ekip içi görünürlük); O okumaz |

Kurallar (tetikleyici `completions_events_trigger`, `completions` üzerinde ekleme / `status`, `decline_reason` güncellemesi / silme sonrası):
- Yalnız **durum değişimi** olay yazar. Not, motivasyon, taş güncellemesi ve aynı durumla yeniden yazım (çocuğun ikinci "Yaptım"ı, ebeveynin aynı kararı yeni notla vermesi) olay yazmaz.
- Kim (`actor`) oturumdan çıkarılır: çocuğun cihazı (`my_child_id()` = satırın çocuğu) → `child`; ailenin ebeveyni (`my_family_id()` = satırın ailesi) → `parent`; oturumsuz sunucu işi ve yönetim → `system`. Hangi ebeveyn olduğu yazılmaz.
- "Yapamam" nedeni: oyun önce `child_set_status(…, 'declined')`, sonra `child_set_decline_reason` çağırır; neden o "Yapamam"ın olay satırına işlenir (yeni satır yazılmaz, neden değişirse satır güncellenir). Tablonun tek güncellenen alanı budur.
- Zincirleme silme (adım, çocuk ya da aile silinince `completions` da silinir) olay yazmaz ve hata vermez. Adım silinince olaylar kalır (`task_id` boş); çocuk ya da aile silinince (hesap silme dahil) olaylar da silinir.
- Erişim: RLS açık, yalnız okuma politikaları; `authenticated` yalnız `select`, `anon` hiçbir şey. Yazma yetkisi ve politikası yok (ebeveyn, çocuk cihazı, uzman ekleyemez / değiştiremez / silemez).
- Sıralama `id` ile (aynı işlemdeki olaylarda `at` eşit olabilir).

Uygulamalar: Moyo Mercek rapor ve Ev Rutinleri için `completion_events`'i çocuk + gün aralığıyla okur (`task_id, day, event, actor, old_status, new_status, decline_reason, at`); tablo henüz yoksa bölümü göstermez (öteki önerilerdeki "sunucuda yoksa sessizce düş" kuralı). Moyo Ebeveyn ve oyun değişmez. **Yapılmadı:** KVKK dökümü (`data_export_of`) bu tabloyu içermiyor; ayrı öneri gerekir (`hukuk/46` Ek A notu).

## 44. Seans değişikliği, iptal, aileye not (`migrations/20261201100000_session_changes.sql`, 1 Aralık 2026; uygulandı 1 Aralık 2026; akış `akislar.md` 20.1, durumlar `durumlar.md` P18; test `test_session_changes.sql`)

| Tablo / alan | Ne | Yazar | Okur |
|---|---|---|---|
| `clinic_session_requests` | Ebeveynin seans için yeni gün / saat önerisi: `session_id`, `clinic_id`, `family_id`, `options` (1–3 gün, `{date, part, time}`), `note` ≤ 300, `status`, `expires_at` (48 saat ya da seans saati), `created_by`, `answered_by`, `answered_at`, `answer_note` ≤ 300, `new_starts_at`, `closed_at`. Seans başına tek `pending` (benzersiz kısmi dizin). Seans silinince silinir. | yalnız işlevler | uzman (RLS `clinic_session_visible`); aile `family_sessions` ile son öneriyi |
| `clinic_sessions.cancelled_by` | `clinic` / `family` / boş | işlevler | uzman (tablo), aile (`family_sessions`) |
| `clinic_session_records.note_to_family`, `note_to_family_at`, `note_to_family_notified_at` | Uzmanın aileye ayrı seans notu (≤ 1000) | `clinic_session_family_note` | uzman (tablo), aile yalnız not ve tarihi (`family_sessions` `clinician_note`, `clinician_note_at`) |

| İşlev | Kim | Ne |
|---|---|---|
| `family_session_change_request(p_id uuid, p_options jsonb, p_note text default null) → {id, expires_at}` | ebeveyn | yeni gün / saat önerisi; uzmana `session_change_requested` |
| `family_session_change_withdraw(p_request uuid)` | ebeveyn | bekleyen öneriyi geri al |
| `family_session_cancel(p_id uuid, p_note text default null)` | ebeveyn | seansı iptal et; uzmana `session_family_cancelled` |
| `clinic_session_request_answer(p_request uuid, p_action text, p_starts_at timestamptz default null, p_note text default null) → {status, conflicts}` | uzman | `accept` · `reschedule` · `keep` · `cancel`; aileye tek bildirim |
| `clinic_session_family_note(p_session uuid, p_note text) → {saved, notified}` | uzman | aileye not; `session_note` (10 dakikada bir) |
| `family_sessions(...)` | ebeveyn | + `cancelled_by`, `clinician_note`, `clinician_note_at`, `request` |
| `clinic_session_create`, `clinic_session_update` | uzman | + geçmiş zaman reddi (`session_in_past`) |
| `clinic_session_set_status` | uzman | + `cancelled_by = 'clinic'` (iptal / geç iptal / ertele) |
| `clinic_session_delete` | uzman | planlı / teklif edilmiş seans kaydı (notu) olsa da silinir |
| `session_requests_expire(p_session uuid default null) → int` | sunucu (`pg_cron` `session-requests-expire`, 15 dk) | süresi geçen öneriyi kapatır, aileye `session_change_expired` |

Tetikleyici `clinic_session_requests_on_change` (`clinic_sessions` durum ya da saat değişince): bekleyen öneri `superseded`. Bütün yeni işlevlerde `revoke … from public, anon`; ailenin ve uzmanın işlevleri `authenticated`'a açık, yardımcılar (`session_options_norm`, `session_options_text`, `session_requests_expire`) kimseye açık değil.

## 45. Toplu öneri bildirimi ve "bir daha denedi" (`migrations/20261201110000_grouped_notifications.sql`, 1 Aralık 2026; uygulandı 1 Aralık 2026; akış `akislar.md` 7.1, durumlar `durumlar.md` 8; test `test_grouped_notifications.sql`)

| Tablo / alan | Ne | Yazar | Okur |
|---|---|---|---|
| `suggestion_decision_queue` | Ebeveyn kararlarının uzmana toplu bildirimi için kısa sıra: `suggestion_id` (birincil, öneri silinince silinir), `link_id`, `family_id`, `child_id`, `created_by`, `status` (`accepted` / `declined`), `kind`, `title`, `routine_group`, `routine_title`, `queued_at`. Bildirim gidince satır silinir. | tetikleyici `suggestions_notify` | kimse (RLS açık, politika yok) |
| `parent_notification_prefs.retry_done` | "bir daha denedi" anlık bildirimi, varsayılan `true` | `parent_notification_prefs_set` | ebeveyn (`parent_notification_prefs()`) |

| İşlev / tetikleyici | Kim | Ne |
|---|---|---|
| `suggestions_notify_insert` (deyim düzeyi, `after insert … referencing new table`) | sunucu | eklemede çocuk başına tek `clinic_suggestion` |
| `suggestions_notify` (satır düzeyi, yalnız `after update of status`) | sunucu | kararı sıraya yazar; eski sıraları boşaltır |
| `family_suggestions_decided() → int` | ebeveyn | kendi ailesinin sırasını hemen boşaltır (gönderilen bildirim sayısı) |
| `suggestion_decisions_flush(p_family uuid default null, p_min_age interval default '2 minutes') → int` | sunucu (`pg_cron` `suggestion-decisions-flush`, her dakika) | sırayı gruplar ve gönderir |
| `completions_notify`, `completions_notify_day`, `notifications_push_pref`, `parent_notification_prefs_of` / `_set` | sunucu / ebeveyn | `retry_done` türü ve ayarı; "inci" metni |

## 45a. Oyun iletileri Moyo'ya eksiksiz (`migrations/20261217100000_game_messages_complete.sql`, 17 Aralık 2026; **uygulandı 17 Aralık 2026**; akış `akislar.md` 7.2, durumlar `durumlar.md`; test `test_akis_oyun_moyo_uzman.sql`)

Tablo ve sütun yok; yalnız tetikleyiciler.

| İşlev / tetikleyici | Kim | Ne |
|---|---|---|
| `decline_reason_text(text) → text` | ebeveyn, sunucu | "Yapamam" nedeninin ebeveyne görünen adı |
| `completions_notify_undo` (`after delete on completions`) | sunucu | çocuğun "Geri al"ı → `task_undone`; eski okunmamış `task_done` / `task_declined` / `retry_done` okundu |
| `completions_undo_seen` (`after insert or update of status`) | sunucu | yeniden işaretlenince okunmamış `task_undone` okundu |
| `completions_notify_reason` (`after update of decline_reason`) | sunucu | `task_declined` metni ve `data.reason` |
| `reward_requests_notify_cancel` (`after update of status on reward_requests`) | sunucu | çocuk geri çekince `reward_canceled`; eski `reward_request` okundu |
| `notifications_push_pref_game` (`before insert on notifications`, `notifications_push_pref`'ten sonra) | sunucu | `task_undone` → `step_done` ayarı; `reward_canceled` → yalnız uygulama içi |

## 46. Ücretsiz planlar (`migrations/20261201120000_free_plans.sql`, 1 Aralık 2026; **uygulandı 7 Aralık 2026**; akış `akislar.md` 5.8a, durumlar `durumlar.md` P24, fiyat `ekonomi.md` 9; test `test_free_plans.sql`)

Yeni tablo yok. `clinic_active()` anlamını korur: **sınırsız** erişim (ücretli paket, panelden verilen süreli sınırsız erişim, elle verilen plan). Göç uygulanınca `plan = 'trial'` satırları bir kez `free` olur (7 Aralık 2026; `app_config.clinic_free.trials_converted`); ücretli aile durumu (`family_access_of` `clinic`), yönetim KPI'ları ona bakmaya devam eder.

| İşlev | Kim | Ne |
|---|---|---|
| `clinic_usable(p_clinic) → boolean` | sunucu | klinik kullanılabilir mi (yalnız `inactive` değil); `clinician_access`, `clinic_sees_child_any`, davet e-postası artık buna bakar |
| `clinic_free_max_families() → int` | sunucu | `app_config.clinic_free.max_families` (3) |
| `clinic_family_count(p_clinic) → int` | sunucu | paylaşımı süren farklı aile |
| `clinic_open_families(p_clinic) → setof uuid` | sunucu | açık aileler (sınırsızda hepsi; ücretsizde ilk bağlanan 3) |
| `clinic_link_unlocked(p_link) → boolean` | sunucu | bağlantı kilitsiz mi (bitmiş paylaşım kilitlenmez) |
| `clinic_link_visible(p_link)` | sunucu | + kilitsiz olma şartı (bütün uzman politikaları bunu kullanır) |
| `clinic_link_recipients(p_link)` | sunucu | kilitli bağlantıda boş (bildirim yok) |
| `clinician_me()`, `clinician_workspaces()` | uzman | `access` ücretsiz planda açık; `status` `free`; `tier`, `family_limit`, `family_count`, `locked_count` |
| `clinic_plan_status() → {tier, family_limit, family_count, can_invite, locked[]}` | uzman | plan durumu ve kilitli aileler (yalnız uzmanın normalde göreceği bağlantılar) |
| tetikleyici `clinic_invites_family_limit` (`clinic_invites` ekleme öncesi) | sunucu | ücretsizde 3 aileyle aile daveti `family_limit` |
| tetikleyici `guest_passes_program_gate` (`guest_passes` ekleme / kullanma öncesi) | sunucu | `billing.referral` kapalıyken `referral_off` |
| `clinic_billing_state(p_clinic)` | yönetim | ücretsiz plandaki klinik `free` |

Not: `clinic_invite_email_take` tanımı veritabanından okunup yalnız erişim ifadesi (`clinic_active` → `clinic_usable`) değiştirilerek yeniden kurulur (önceki tanım `migrations/20261121110000_support_invite_limits.sql`; biçim beklenmezse göç durur).

## 47. Oyunda görevi veren ebeveyn (`migrations/20261201130000_child_tasks_from.sql`, 1 Aralık 2026; uygulandı 1 Aralık 2026; kullanıcının 30 Kasım listesi: Moyo Oyun 10; test `test_child_tasks_from.sql`)

`child_tasks(p_from, p_to)` her satıra iki alan ekler: `from_name` (adımı ekleyen ebeveynin Moyo'daki adı, `profiles.nickname`) ve `from_avatar` (Okti avatar kimliği, `profiles.avatar`; `durumlar.md` §6a). Kaynak `tasks.created_by` (Moyo adım eklerken yazar; uzman önerisini kabul eden ebeveyn de "veren"dir). Ekleyen artık o ailede değilse ya da bilinmiyorsa ikisi de `null`. Dönüş tipi değiştiği için işlev düşürülüp yeniden kurulur; eski oyun sürümü fazla alanı yok sayar. Tablo değişmez.

## 48. Rapor Aşama 2: müdahale işareti, tetikleyici ve sonuç listesi, "bugün olmadı", yön (`migrations/20261202110000_report_phase2.sql`, **uygulandı 2 Aralık 2026**; `rapor.md` §7 Aşama 2, kullanıcı kararları 1 Aralık 2026 "Karar 5, 7, 11" ve 2 Aralık 2026 yön "evet, varsayılan azalt"; durumlar `durumlar.md` P22; akış `akislar.md` 24; test `test_report_phase2.sql`)

| Tablo / alan | Ne | Alanlar | Yazar | Okur |
|---|---|---|---|---|
| `clinic_behavior_phases` | Müdahale başlangıcı ya da değişiklik işareti (raporda kesikli dikey çizgi, önce / sonra) | `id`, `clinic_id`, `link_id` (paylaşım silinince silinir), `behavior_id` (hedef davranış silinince silinir), `starts_on` (date; bugün − 730 … bugün + 30), `label` (1–60, kırpılır), `kind` (`intervention` varsayılan / `change`), `task_id` (isteğe bağlı; o çocuğa atanmış adım, adım silinince boşalır), **`task_ids uuid[]`** (`migrations/20261207100000_phase_task_ids.sql`, uygulandı 7 Aralık 2026: döneme bağlı adımlar, en çok 12, sıra korunur; sunucu eş tutar: `task_id` = ilk adım, yalnız `task_id` yazan eski sürümde liste = {`task_id`}; yalnız yeni eklenen adımın ataması denetlenir, silinmiş adım listeden düşer; gün yalnız eklemede ya da değişince denetlenir), `created_by`, `created_at`, `updated_at`; tekil (`behavior_id`, `starts_on`); bir davranışta en çok 20 | klinik (tabloya doğrudan; `link_id` / `clinic_id` davranıştan dolar, işaret başka davranışa taşınamaz) | klinik (`clinic_target_behaviors` ile aynı kural). **Aile görmez**; adı aileye yalnız gönderilen raporla gider |
| `clinic_target_behaviors.antecedent_options`, `consequence_options` | Uzmanın yazdığı tetikleyici (öncül) ve sonuç seçenekleri | jsonb dizi, en çok 10, her biri 1–80 (kırpılır), tekrar yok, "Diğer" yazılmaz (ebeveyne her zaman sunulur); varsayılan `[]` | klinik (tablo) | klinik; aile `family_target_behaviors()` ile |
| `clinic_target_behaviors.direction` | Hedef davranışın yönü | `decrease` (varsayılan; var olan bütün satırlar) / `increase` | klinik | klinik (aileye dönmez; aile raporu metni yön uygulanmış gelir) |
| `behavior_incidents.antecedent_choice`, `consequence_choice` | Ebeveynin olayda seçtiği seçenek | listedeki metin (tam eşleşme) ya da `Diğer`, en çok 80; boş olabilir. Serbest metin alanları (`antecedent`, `consequence`) kalır | aile (`family_incident_report`) | klinik, aile (olaylarla aynı) |
| `behavior_none_days` | "Bugün olmadı": ebeveyn bir hedef davranışın o gün hiç olmadığını işaretler | `id`, `behavior_id` (davranış silinince boşalır), `behavior_title` (≤ 80, davranışın adı), `day` (date, Türkiye günü), `link_id` (paylaşım / klinik silinince boşalır), `family_id`, `child_id` (aile / çocuk silinince silinir), `created_by`, `created_at`; tekil (`behavior_id`, `day`) | aile (`family_behavior_none`); tabloya doğrudan yazma yok | aile (kendi ailesi), klinik (etkin, görünür paylaşım) |

**İşlevler (hepsi `revoke … from public, anon`):**

| İşlev | Kim | Ne |
|---|---|---|
| `family_target_behaviors()` | aile (`authenticated`) | önceki alanlara ek her davranışta `antecedent_options`, `consequence_options` |
| `family_incident_report(p_link, p_behavior, p_occurred_at, p_count, p_duration_min, p_antecedent, p_consequence, p_strategy, p_response, p_other_behavior, p_antecedent_choice, p_consequence_choice)` | aile | son iki parametre yeni ve isteğe bağlı (varsayılan boş). Eski 10 parametreli imza kaldırılır; eski çağrılar (adlı ya da sıralı) aynen çalışır. Seçim listede yoksa, liste boşsa ya da "Diğer bildirilen olay"da seçim gelirse `antecedent_choice_invalid` / `consequence_choice_invalid`. ABC türünde öncül ve sonucun her biri için "Diğer" dışında bir seçim **ya da** serbest metin yeter (`abc_required`). Seçim yapıldıysa serbest metin, davranışın türü ne olursa olsun yazılır Öneri (`20261228100000`): aynı kişinin birebir aynı kaydı 10 dakika içinde yeniden gelirse ikinci satır açılmaz, ilk kaydın kimliği döner |
| `family_behavior_none(p_link, p_behavior, p_day default bugün, p_on default true) → boolean` | aile | `p_on` true: işaretler (zaten varsa değişmez), true döner; false: kaldırır, false döner. Gün bugün ya da son 7 gün, davranışın başlangıcından önce değil (`date_out_of_range`); o gün o davranış için olay varsa `incident_exists`; arşivli ya da ebeveyn kaydı kapalı davranış `behavior_not_found`; etkin olmayan / başka ailenin paylaşımı `link_not_found` |
| iç yardımcılar `behavior_options_norm`, `behavior_choice_of`, tetikleyiciler `clinic_behavior_phases_guard`, `clinic_target_behaviors_options`, `behavior_incidents_clear_none` | yalnız sunucu | `authenticated`'a da kapalı |

**Kurallar:**
- Olay bildirilince aynı davranışın o Türkiye günündeki "bugün olmadı" işareti kendiliğinden kalkar (olay doğrudur).
- Raporda "bugün olmadı" ebeveyn işlem günüdür: eksik kayıt ile sıfır ayrılır (`rapor.md` §2.3).
- Hata ipuçları (Türkçe metinle, `hint`): `phase_behavior_fixed`, `behavior_not_found`, `phase_date_invalid`, `task_not_found`, `too_many_phases`, `options_invalid`. Aile işlevleri eski düzende ham anahtar döndürür (`link_not_found`, `behavior_not_found`, `date_out_of_range`, `incident_exists`, `antecedent_choice_invalid`, `consequence_choice_invalid`, `abc_required`, …).
- Ailenin kaydı (hukuk kararı 3A): "bugün olmadı" günleri paylaşım, klinik ya da hedef davranış silinse de ailede kalır; KVKK dökümünde (`data_export_of`) `davranis_olmayan_gunler` bölümü (`child_id`, `behavior_id`, `behavior_title`, `day`, `created_at`). Müdahale işaretleri uzmanın kaydıdır, davranışla birlikte silinir. Saklama `hukuk/42` satır 9, envanter `hukuk/46` Ek A.
- Eski uygulama sürümleri etkilenmez: yeni alanlar varsayılanlı, yeni parametreler isteğe bağlı, eski Moyo seçim göndermez.

## 49. Tanıtım siteleri ziyaret sayımı (`migrations/20261211100000_site_analytics.sql`, 11 Aralık 2026; **uygulandı 11 Aralık 2026**; `admin.md` "Tanıtım siteleri"; test `test_site_analytics.sql`)

- Tablo `site_daily` (gün, site `moyo`/`mercek`, yol, tür `view`/`entry`/`cta`, düğme adı, yönlendiren alan adı, utm üçlüsü, cihaz türü → `n`): RLS açık, politika yok, istemcilere hiçbir yetki yok. Kişisel veri yok (hukuk/46 Ek A).
- `site_track(p_site, p_path, p_kind, p_name, p_ref_host, p_utm_source, p_utm_medium, p_utm_campaign, p_device)`: yalnız `service_role` (Edge Function `site-beacon`). Okuma `admin_site_stats(p_days, p_site)` (yönetici).

## 50. Yer sağlayıcı trafik kaydı (`migrations/20261222110000_traffic_log.sql`, 22 Aralık 2026; uygulandı 22 Aralık 2026; test `test_traffic_log.sql`; araştırma `hukuk/surumler/arastirma-2026-12-22.md` 4c)

5651 sayılı Kanun md. 5/3: aile mesajları barındırıldığı için yer sağlayıcı sayılma ihtimaline karşı asgari kayıt (Koordinatör kararı, Oguz'un 21 Aralık 2026 yetkisiyle).

| Tablo | Sütunlar | Kim yazar | Kim okur |
|---|---|---|---|
| `traffic_log` | `user_id`, `app` (`parent`/`child`), `action` (`session`/`message`), `ip`, `ref` (mesaj kimliği), `kind` (mesaj türü), `bytes` (metin mesajının bayt boyutu; içerik değil), `at` | Tetikleyiciler: `user_activity` ekleme/güncelleme (yalnız Moyo ve Moyo Oyun; aynı kullanıcı/uygulama/IP 10 dakikada bir) ve `messages` ekleme | Yalnız sunucu (service role); istemci ve panel okuyamaz. Yetkili makam talebinde SQL Editor'den çıkarılır |

- İçerik yazılmaz (mesaj gövdesi ve dosya yolu yok). IP `request_ip()` ile ağ geçidi başlıklarından alınır; yoksa açılış kaydı yazılmaz.
- Saklama 1 yıl; gece işi `traffic_log_prune` (pg_cron `traffic-log-prune`). Hesap silinse de süre dolana kadar kalır (yabancı anahtar yok; KVKK md. 5/2-ç, md. 7).
- Kayıt hatası açılışı ya da mesajı durdurmaz. Uygulamalarda kod değişikliği gerekmez.
- Moyo Mercek açılışları kaydedilmez (aile içeriği barındırılmaz; uzman metinleri değişmez).

## 52. Eşzamanlı değişiklik, dosya temizliği, küçük düzeltmeler (uygulandı 22 Aralık 2026; `migrations/20261222200000_media_cleanup.sql`, `20261222210000_conflict_guards.sql`, `20261222220000_audit_small_fixes.sql`; test `test_audit_1222.sql`)

İlke: iki ebeveyn (ya da iki yönetici) aynı kaydı açıkken ikincinin eski ekrandan verdiği karar birincininkini sessizce ezmez. Yeni parametrelerin hepsi isteğe bağlıdır; göndermeyen eski uygulama bugünkü gibi çalışır. Eski sunucu tanımadığı parametre adında `PGRST202` döner: uygulama aynı çağrıyı yeni parametresiz yineler.

### 52.1 Değişen ve yeni işlevler
| İşlev | Yeni | Davranış |
|---|---|---|
| `review_completion` | `p_expected text` | Ekranda görülen durum (`pending` / `approved` / `rejected`, kayıt yoksa `none`). Farklıysa hiçbir şey yazılmaz, hint `review_conflict`; uygulama listeyi yeniler Öneri (`20261228100000`): kayıt yokken çocuğa atanmamış ya da o gün olmayan adıma karar verilemez (hint `not_on_date`); onaylı adımın `p_stones` değeri değişirse yalnız fark deftere yazılır, `p_stones` gönderilmezse önceki korunur |
| `give_reward` | `p_expected_cost int` | Ekranda görülen **toplam** fiyat. Değiştiyse hint `price_changed`, `detail` = bugünkü toplam Öneri (`20261228100000`): isteğe bağlı `p_request_id uuid`; aynı kimlik yeniden gelirse ikinci ödül yazılmaz, ilk sonuç döner |
| `mark_messages_read` | `p_until timestamptz` | Yalnız ekranda gösterilen en yeni iletiye kadar okundu sayılır |
| `family_tasks_save(p_items jsonb)` → integer | yeni | En çok 50 görev ve atamaları tek işlemde: `[{id, task?, children?, parents?}]`. Gönderilmeyen bölüme dokunulmaz; gönderilen atama listesi eskisinin yerine geçer; hata olursa hiçbiri yazılmaz. Çağıranın yetkisiyle çalışır (RLS aynen) |
| `family_suggestions_accept(p_accept jsonb, p_decline uuid[])` → integer | öneri (`20261227260000`) | Uzman önerisine karar ve rutini ekleme tek işlemde, en çok 50: `[{suggestion_id, id, task, children?, parents?}]`. Yarım kayıt olmaz; aynı istek yeniden gelirse 0 döner; başka karar verilmişse hata, ipucu `already_decided`. Değişiklik önerisinde hedef rutin güncellenir, "artık yapılmasın" bugün bitirir. Kabul edilen rutin önerinin yapıldığı çocuğa atanmış olmalı; kaldırma önerisi kabul edilip rutin silinince öneri kaydı uzmanda durur, hedefi boşalır. |
| `family_links_revoke(p_link_ids uuid[])` → integer | öneri (`20261227260000`) | Aile seçtiği paylaşımları birlikte bitirir (en çok 50). Listede ailenin olmayan bir paylaşım varsa hiçbiri değişmez. |
| `parent_stone_balance()` → integer | yeni | Ebeveynin taş bakiyesi sunucuda toplanır (istemci defteri sayfalayıp toplamaz) |
| `clinic_session_record_patch(p_session, p jsonb)` → timestamptz | yeni | Yalnız gönderilen alanlar yazılır (`attendees`, `observation`, `worked`, `next_step`, `agenda`, `homework`); boşaltmak için `""` / `[]`. Boş istek ya da tanınmayan alan hata. `clinic_session_record_save` **değişmedi** (gönderilmeyeni boşaltır); ayırt etmek için ad bilerek yeni |
| `game_save_read()` → `{data, updated_at}` (yedek yoksa null) | yeni | Oyun yedeği ve sunucudaki kayıt zamanı |
| `game_save_sync(p_data jsonb, p_seen timestamptz)` → `{ok, updated_at, data?}` | yeni | `p_seen` = en son okunan ya da yazılan `updated_at` (metin olarak aynen geri gönderilir). Aynıysa yazar; arada başka cihaz yazdıysa ya da `p_seen` boşken yedek varsa yazmaz, `ok:false` + güncel `data` döner. `game_save_put` / `game_save_get` değişmedi Öneri (`20261228100000`): bir kez bu yolla yazılan yedeği `game_save_put` artık ezmez (`game_saves.synced`) |
| `admin_*` | | `admin.md` "Eşzamanlı işlem" |

### 52.2 Silinen kaydın dosyası
İleti, davranış kaydı, çocuk ya da ebeveyn fotoğrafı silinince (hesap ve aile silme dahil) dosyası `storage_trash` kuyruğuna girer. Yalnız kaydın kendi ailesinin klasöründeki yol kabul edilir; başka bir kayıt aynı dosyayı kullanıyorsa dosya kalır; kuyruktaki dosya yeniden kullanılırsa kuyruktan düşer, tam o anda siliniyorsa kayıt hint `media_gone` ile reddedilir (yeniden yüklenir). `media_purge_kick()` (pg_cron `media-purge`, 10 dakikada bir, kuyruk doluysa) Edge Function **`media-purge`**'ü çağırır (Verify JWT kapalı, `x-push-secret`; yeni anahtar gerekmez), o `media_trash_take` → kovadan silme → `storage_trash_done` yapar. `media_orphans_queue()` (gecelik `media-orphans`) yalnız **ailesi artık olmayan** klasörlerin 1 günden eski dosyalarını kuyruğa alır; ailesi yaşayan ama kaydı bulunmayan dosyalar silinmez, `ops_health` `media_unlinked` satırında sayılır. Bu işlevlerin hepsi yalnız sunucuya açık.

### 52.3 Küçük düzeltmeler
Haftalık hedef işlevleri Türkiye gününü kullanır (`tr_today()`); `clinic_invite_stats` yalnız o kliniğin davetlerini sayar; veri dökümüne (`data_export_of`) altı bölüm eklendi: `uzman_onerileri` (taslak hariç), `uzman_raporlari`, `seans_saat_onerileri`, `cocuk_bildirim_ayarlari`, `bildirim_tercihleri`, `uzmanin_verdigi_dersler`; misafir kartı kodu güvenli rastgele üreticiden gelir.

## 53. Raporun sayısal hedefleri (`migrations/20261222180000_report_targets.sql`, uygulandı 23 Aralık 2026; test `test_report_targets.sql`; kurallar `rapor.md` §15)

| Tablo | Ne | Alanlar | Yazar | Okur |
|---|---|---|---|---|
| `clinic_report_targets` | Uzmanın Davranış trendi raporundaki bir konu için sayısal hedefi | `clinic_id`, `link_id`, `behavior_id`, `routine_id` (`tasks.routine_id`) **ya da** `task_id` (tek adım; üçünden yalnız biri), `measure` (`frequency` / `abc` / `duration` / `rate`), `bound` (`max` / `min`), `value` (0–999, oranda ≤ 100, bir ondalık), `streak_weeks` (1–12), `review_on`, `created_by` | K | K; **P okumaz** |

- Ayrı tablo olmasının nedeni: aile `clinic_target_behaviors` satırlarını doğrudan okuyabilir; oraya eklenen sütun aileye açılırdı.
- Konu başına tek satır (`unique (behavior_id)`, `unique (link_id, routine_id)`); yeni hedef `upsert`, var olan hedef kimliğiyle `update` edilir (günü geçmiş hedefin değeri düzeltilebilsin). Rutinde `measure = 'rate'`, `bound = 'min'`.
- Tetikleyici `clinic_report_targets_guard`: paylaşım ve klinik hedef davranıştan alınır; konu değişmez (`target_topic_fixed`); rutin bu çocuğa atanmış olmalı (`routine_not_found`), adım da öyle (`task_not_found`); yetkisi olmayan kullanıcı kaydın varlığını hatadan öğrenemez; gün yazılırken bugün … 2 yıl (`target_date_invalid`).
- Hedef davranış, paylaşım ya da klinik silinince silinir. RLS hedef davranışla aynı (seçili alanın uzmanı, görünür paylaşım).

## 54. Google ile kayıt (`migrations/20261223100000_social_signup.sql`, uygulandı 23 Aralık 2026; test `test_social_signup.sql`; akış `akislar.md` 33)

Yeni tablo yok. `handle_new_user`: `raw_app_meta_data.provider` `google` / `apple` ise hesap açmaz.

| İşlev | Ne | Çağıran |
|---|---|---|
| `account_kind()` | `parent` / `clinician` / `none` | [P] [K] |
| `parent_signup_complete(p_name, p_clinic_invite)` | aile + profil; uzman davetini bağlar | [P] |
| `clinician_signup_complete(p_name, p_title, p_practice, p_clinic_name)` | klinik / bireysel alan + uzman | [K] |
| `signup_cancel()` | rolü olmayan yarım kaydı siler | [P] [K] |
| `is_social_signup`, `social_signup_lock` | iç işlevler, uygulamadan çağrılamaz | [S] |

İpuçları (`hint`): `name_required`, `practice_required`, `clinician_account`, `parent_account`, `not_social_signup`.

**Uygulandı 23 Aralık 2026:** `migrations/20261223210000_social_signup_cleanup.sql` günlük iş `social_signup_cleanup()` (7 günden eski yarım Google / Apple kayıtlarını siler; uygulamalardan çağrılamaz; `akislar.md` 33).

## 55. Tanıtım e-postası izni (`migrations/20261223140000_marketing_consent.sql`, uygulandı 23 Aralık 2026; test `test_marketing_consent.sql`; akış `akislar.md` 34)

| Tablo | Ne | Erişim |
|---|---|---|
| `marketing_consents` | yalnız eklenen defter: kullanıcı × `app` (`parent` / `clinic`) × `channel` (`email`), `granted`, o anki `email`, `text_version`, `source` (`settings` / `unsubscribe_link` / `email_change`), `platform`, `token`, zaman | uygulama doğrudan okuyamaz; değiştirilemez; hesapla silinir |
| `marketing_consent_texts` | anahtarın sürümlü metni (`title`, `body`, `is_current`) | değiştirilemez, yeni metin = yeni sürüm |

| İşlev | Ne | Çağıran |
|---|---|---|
| `marketing_consent(p_app)` | `{on, available, version, title, body, changed_at}` | [P] [K] |
| `marketing_consent_set(p_app, p_on, p_version, p_platform)` | açar / kapatır, aynı biçimi döner; açarken `p_version` gösterilen metnin sürümü | [P] [K] |
| `marketing_consent_state(p_user, p_app)` | izin bugün geçerli mi (son satır açık **ve** adres hesabın bugünkü adresi) | [S] gönderimden hemen önce |
| `marketing_unsubscribe(p_token)` | e-postadaki "listeden çık"; giriş gerekmez | [S] |

Bayrak `marketing_consent` (varsayılan kapalı): yalnız **açmayı** ve görünürlüğü yönetir; kapatmak her zaman mümkündür. Veri dökümünde `tanitim_izinleri`.

## 56. Adım ve rutin bildirimleri (`migrations/20261225230000_routine_notifications.sql`, uygulandı 26 Aralık 2026; test `test_routine_notifications.sql`; akış `akislar.md` 25 "yeni kural")

Yeni tablo ve sütun yok. `parent_notification_prefs.step_done` varsayılanı `true` olur; kayıtlı satırlar yalnız ilk uygulamada bir kez açılır.

| İşlev / tetikleyici | Ne | Çağıran |
|---|---|---|
| `completions_notify_routine` (`after insert or update of status on completions`) | çocuğun işareti rutinin son yanıtıysa ebeveynlere tek `routine_done` | [S] |
| `child_routine_days(p_child, p_day)` | çocuğun o günkü rutinleri: planlı, yapılan, yapılamayan, bekleyen, yanıtsız adım sayısı | [S] |
| `parent_notification_prefs.routine_mode`, `.step_mode`; `parent_notification_mode_set(p_key, p_mode)` (`migrations/20261226120000_notification_modes.sql`, uygulandı 26 Aralık 2026) | rutin ve tek adım bildirimi seçimi: `each` (varsayılan), `day`, `off`; `step_done` ikisinden türer | [P] |
| `routine_left_run(p_now)` | yarım kalan rutinlerin akşam özeti `routine_left`; `pg_cron` `routine-left` 10 dakikada bir, 21.30–22.40 dışında hiçbir şey yapmaz | [S] |
| `completions_day_notify` (tetikleyici adı; önceki `completions_notify_day`, işlev aynı) | gün özeti adım haberinden önce yazılır; aynı işaretin adım ve rutin bildirimi telefona gitmez | [S] |
| `notifications_push_pref`, `notifications_push_pref_game`, `notifications_push_throttle`, `notifications_auto_read`, `nudge_candidates`, `completions_notify`, `parent_notification_prefs_of` | yeni türleri ve kuralı tanır; öteki davranışları aynı | [S] |

## 61. Derin inceleme düzeltmeleri (28 Aralık 2026; uygulandı 29 Aralık 2026)

Sırayla çalıştırılır; hepsi yayındaki uygulamalarla da çalışır. Edge Function'lar ilgili SQL'den **sonra** yayınlanır.

**`20261228151000_billing_safe.sql`** (test `test_billing_safe.sql`; işlev `billing-webhook`)

| Ne | Kural |
|---|---|
| `billing_apply(..., p_as_of)` | Okunduğu anla yazılır: geç yazılan eski okuma yeni durumu (iade, bitiş) geri çevirmez. |
| `billing_price_note(..., p_at)` | Tutar ve bekleyen plan değişikliği olay zamanına göre; yeniden gelen eski ödeme yenisini silmez. |
| `family_entitlements` (yeni tablo, yalnız sunucu) | Ailenin premium hakkı kaynağına göre ayrı satırdır: `store`, `web`, `manual`. `family_subscriptions` bunlardan türetilir: süren hak, birden çoksa geç biten; hiçbiri sürmüyorsa son yazılan. Uygulamalar eskisi gibi `family_subscriptions` okur. |
| `set_family_subscription` | Kendi kaynağının satırını yazar; elle verilen premium ile mağaza aboneliği birbirini ezmez. Zamanı olmayan yazma, son 10 dakikada zamanlı yazılmış kaydı değiştirmez. `admin_revoke_premium` yalnız elle verileni kaldırır. |
| İki ebeveynin aboneliği | `billing-webhook` iki ebeveyni birlikte okur; ötekinin kaydı okunamazsa olay yeniden denenir. |
| Klinik ödemesi | İlk alımda ve klinik değişiminde kilit sırası sabittir; aynı sipariş süreyi ikinci kez uzatmaz. |
| Klinik üyeliği | Bitmiş üyelik aynı ürünle başka klinikte yeniden alınırsa yeni kliniğe geçer; süren üyelik klinik değiştirmez. |

**`20261228161000_access_end.sql`** (test `test_access_end.sql`; işlev `push-apns`)

| Ne | Kural |
|---|---|
| Erişim bitince | Paylaşım durdu, uzman ekipten çıktı, sorumlu değişti, ebeveyn başka aileye geçti ya da cihaz ayrıldı: o kişiye gitmiş, o çocuğu ya da aileyi anlatan bildirimler silinir, bekleyen telefon bildirimi gitmez. "Paylaşım durduruldu" haberi kalır. |
| Uzmanı kalmamış ya da sorumlusu değişmiş randevu | Haber o danışanı bugün görebilenlere, yoksa klinik sahibine gider. |
| Toplu bildirim (`abc_event`, `clinic_shared`) | `clinic_id` taşır; paylaşım bitince o da silinir. |
| Telefon bildirimi | Her denemeden (yeniden deneme dahil) hemen önce cihazın sahibi, bildirimin durduğu ve hatırlatma izni yeniden okunur; okunamazsa gönderilmez. |
| Ekipten çıkan uzman | Eski ekip isteği kapanır. |
| Kapanan randevu önerisi | Aynı bekleme kaydının başka saati alındıysa yeniden açılmaz (`session_closed`). |
| Rutin onayı | Kaydın kimliği, çocuğu ve günü doğrudan yazmayla değişmez; "kim onayladı" yazan kişidir. |

**`20261228171000_appointments_safe.sql`** (test `test_appointments_safe.sql`): `akislar.md` randevu ve bekleme listesi bölümleri. "Kabul et" farklı bir saatle gelirse yanıt `status: 'rescheduled'` olur; paylaşımı bitmiş danışanın iptal randevusunu yeniden açma `link_not_visible` verir.

**`20261228181000_admin_support_safe.sql`** (test `test_admin_support_safe.sql`; işlevler `support`, `invite-email`, `renewal-notice`, `signup-reminder`)

| Ne | Kural |
|---|---|
| `support_messages.op_id`, `admin_support_reply(..., p_op)` | Aynı işlem kimliği tek ileti: yarım kalan gönderim aynı satırı tamamlar, gönderilmişse `already: true`. |
| `admin_approval_export` | Veri kopyası onay başına tek ileti (`_op` = karar kimliği). |
| `approval_mailed(uuid)` | [iç] Kararın e-postası gitti mi: kararın kimliğini ya da (eski kayıtta) birebir metnini taşıyan ileti. Araya giren sıradan yanıt sayılmaz. |
| `clinic_invite_email_take` | `attempt` de döner; işlev sağlayıcıya deneme başına tek anahtar verir. |
| `admin_kvkk_request_update` | Sonuçlanmış karar tersine çevrilmez. |
| Boş gönderilen not | `null` eski notu korur, boş metin siler (`admin_support_update`, `admin_breach_save`). |

**`20261228191000_limits_and_trash.sql`** (test `test_limits_and_trash.sql`, `es_zamanli.sh`; işlevler `verify-doc`, `clinician-verify`, `media-purge`)

| Ne | Kural |
|---|---|
| `code_throttled()` | Hesap ve ağ adresi başına sıraya girer: aynı anda gelen istekler sınırı aşamaz. |
| `spend_coins` | Aynı `p_tx` başka ürün ya da adetle gelirse `tx_mismatch`; coin düşmez. |
| `deduct_sun_stones(..., p_request_id)` | Yinelenen istek bir kez düşer; aynı kimlik başka miktar, not ya da kişiyle gelirse `tx_mismatch`. Kimliksiz çağrı eskisi gibi. |
| `storage_trash_take` | Alınan satır 15 dakika sahiplenilir (`claimed_at`); silinemeyen belge ötekileri bekletmez. |
| `storage_trash_left(kova)` | [S] Silinmeyi bekleyen satır sayısı (sahiplenilenler dahil). |

**Sunucu içi işler** (`migrations/20261228192000_internal_safe.sql`, test `test_internal_safe.sql`):

| Ne | Kural |
|---|---|
| `invite_claimed` bildirimi | `family_id` taşır: aile hesabını silince uzmandaki bildirim (ve adı) da silinir. |
| `retention_run` | Aynı anda bir kez çalışır. Kabul edilmiş ama kullanılmamış davet, kabulden 30 gün sonra bitmiş sayılır; ad ve e-posta saklama süresi sonunda boşalır. |
| Uzmanın hesap silmesi | `clinic_routines`, `clinic_plan_templates`, `clinic_behavior_phases`, `clinic_report_targets`, `clinic_target_behaviors`: `created_by` boşalır, denetim silmeyi durdurmaz. `created_by`'ı yabancı anahtarla boşalan her yeni tabloda koruma tetikleyicisi bunu geçirmelidir. |
| Bekleme listesi, hedef davranış bildirimi | Aynı anda gelen iki işlem birbirini görür. |
| `admin_support_reply` | Gitmiş yanıt yinelenince `status` gerçek durumu döner; kapatma isteği yalnız talep `answered` ise ve kişi o iletiden sonra yazmadıysa yerine gelir. Veri kopyası taşıyan ileti konuşmadan yeniden gönderilmez, onay kartından gönderilir. |
| `admin_funnel_stages` | Adımda `passed` (geçen sayısı); çocuk hunisinde yalnız oran (`pass`). |

## 57. İki adımlı doğrulama (isteğe bağlı) ve uzman erişim kaydı (28 Aralık 2026, uygulandı 29 Aralık 2026; testler `test_account_mfa.sql`, `test_clinic_access_log.sql`)

Davranış, ekran sırası ve açma adımları `uzman-guvenligi.md`. Burada yalnız veritabanı tarafı.

- **`migrations/20261228150000_account_mfa.sql`**: doğrulanmış TOTP kaydı olan hesabın aal1 oturumunda `my_clinic_id()`, `clinic_link_visible(link)`, `my_family_id()`, `my_any_family_id()` (ebeveyn dalı) kapalıdır (`account_mfa_ok()`; bayrak `account_mfa`, kapalı). `clinic_calendar_feeds` ve `notifications` için kısıtlayıcı okuma kuralı; `profiles` güncelleme, `app_events` `kvkk.data_export` ve `auth.users` silme tetikleyicileri (`mfa_required`). Tablo `account_mfa_recovery` istemciye kapalı.
- **`migrations/20261228160000_clinic_access_log.sql`**: `clinic_access_log` (yalnız ekleme; değiştirme ve silme tetikleyiciyle engelli), `clinic_open_grants`. On bir klinik tablosunda `erisim_kaydi_insert / update / delete` tetikleyicileri. `clinic_notes`, `abc_events`, `behavior_incidents`, `behavior_none_days`, `completions`, `completion_events` için kısıtlayıcı "uzman: önce dosya açılır" kuralı ve `clinic_inherited_records` denetimi (bayrak `clinic_access_required`, kapalı).
- **Yeni ebeveyn işlevi yazarken:** aile verisi `my_family_id()` ile okunur; `profiles`'tan `auth.uid()` ile doğrudan aile kimliği alan işlev ikinci adımı atlar, `account_mfa_require()` çağırır.
- **Yeni klinik işlevi yazarken:** çocuk verisi veren her işlev `clinician_access()`, `clinic_link_visible()` ya da `my_clinic_id()` üzerinden geçer; doğrudan `clinician_id = auth.uid()` ile çocuk verisi okunmaz (ikinci adımı atlar). Yeni ayrıntı tablosuna "uzman: önce dosya açılır" kuralı ve değişiklik tetikleyicisi eklenir.

## 58. Silinenler listesi ve yedekten dönme (28 Aralık 2026, uygulandı 29 Aralık 2026; test `test_deleted_ledger.sql`)

`migrations/20261228170000_deleted_ledger.sql`: hesap (`auth.users`), çocuk, aile ve klinik silinince rastgele kimlik numarası `deleted_ledger`'a yazılır (en çok 30 gün; `hukuk/42` "İmha kaydı" sözü). `deleted_ledger_export()` ve `deleted_replay(liste)` yalnız SQL Editor'den. Dışa alınan her satır özgün silme saatini taşır (`{kind, id, at}`); yeniden silerken `deleted_replay` bu saati `leikki.kept_deleted_at` ayarıyla tetikleyicilere verir, böylece bu listenin ve uzmanın 30 gün salt okunur kayıtlarının (`akislar.md` 37) süresi dönüş gününden değil ilk silmeden sayılır. Türü, kimliği ya da saati eksik satır varsa hiçbir şey silinmez. Aile ve klinik satırı yeniden silinmez, yalnız kanıttır: yedekte tek ebeveyn (tek uzman) görünen hesabın ailesi (kliniği) listede yoksa hesap silinmez, `bakilacak` içinde döner. Sonuç `{hesap, cocuk, kalan, bakilacak}`. Silme, liste yazılamasa da sürer; iz `retention_runs` içinde `29b_deleted_ledger_hata` olarak kalır. Adımlar ve prova `yerel/yedekten-donme.md`, araç `tools/yedek-denemesi/`.

## 59. Aileden ayrılma (28 Aralık 2026, uygulandı 29 Aralık 2026; test `test_family_leave.sql`)

`migrations/20261228180000_family_leave.sql`: `family_leave()` → `{family_id}`; giriş yapmış ebeveyn. Ret ipuçları `last_parent`, `mfa_required`. Kural ve ekran `aileden-ayrilma.md`. Aynı dosya `join_family` işlevine kişisel kayıtların taşınmasını, `intake_answers_guard` koruyucusuna kişinin kendi yanıtının yeni ailesine geçebilmesini, `account_delete_of(uuid)` işlevine `families` satır kilidi ekler; bu işlevi yeniden tanımlayan her öneri kilit satırını korur (test denetler).

## 60. Uzman kayıtları 30 gün salt okunur (uygulandı 29 Aralık 2026; `migrations/20261228190000_clinic_kept_records.sql`; test `test_clinic_kept.sql`; akış `akislar.md` 37)

| Tablo | Ne | Ebeveyn | Uzman |
|---|---|---|---|
| `clinic_kept_records` | aile ya da çocuk silinince uzmanın kendi kayıtlarının 30 günlük kopyası: `clinic_id`, `link_id` (tek), `reason`, `child_label`, `link_label`, `viewers`, `deleted_at`, `keep_until` (en çok 30 gün), `notes`, `goals`, `sessions` (jsonb), bildirim zamanları | — | yalnız işlevle okur |
| `clinic_kept_notices` | e-posta kuyruğu: kopya, alıcı, aşama (`first`, `last`), `notice_id`, sahiplenme ve gönderim zamanı; adres ve içerik yok | — | — |

RLS açık, istemciye politika yok.

| İşlev / tetikleyici | Ne | Çağıran |
|---|---|---|
| `clinic_links_keep` (`before delete on clinic_links`), `children_keep_clinic` (`before delete on children`) | klinik duruyor ve aile ya da çocuk silinmişse kopyayı `clinic_kept_take` ile alır; hata silmeyi durdurmaz | [S] |
| `clinic_kept_list()`, `clinic_kept_record(p_id, p_platform)`, `clinic_kept_export(p_id, p_kind, p_platform)` | Leikki Uzman ekranı (biçim `akislar.md` 37.4); açma ve dışa aktarma erişim kaydına (`clinic_access_log` varsa) | [C] |
| `clinic_kept_visible`, `clinic_kept_log`, `clinic_kept_take`, `clinic_kept_recipients` | iç yardımcılar | [S] |
| `clinic_kept_run()` | `pg_cron` `clinic-kept-run` 15 dakikada bir: `records_kept` bildirimleri ve e-posta kuyruğu, `clinic_kept_notice_kick` | [S] |
| `clinic_kept_prune()` | `pg_cron` `clinic-kept-prune` 15 dakikada bir: süresi dolanı siler; bildirimden ayrı işlem | [S] |
| `clinic_kept_notice_take(p_limit)`, `clinic_kept_notice_done(p_notice, p_sent)` | `kept-notice` işlevi (service_role) | [S] |

## 61. Paylaşım kaydı (uygulandı 29 Aralık 2026; `migrations/20261229200000_social_posts.sql`; test `test_social_posts.sql`; akış `paylasim.md` "Buffer")

`social_posts` (`id`, `rev`, `status` draft / planning / scheduled, `post` jsonb, `created_at`) ve herkese açık okunan `social-media` kovası. Yalnız `social` Edge Function'ı sunucu anahtarıyla kullanır; uygulamalar ve panel doğrudan erişemez. Aile, çocuk ya da uzman verisi içermez.
