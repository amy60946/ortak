# Durum ve sabit değer sözleşmesi

Uygulamalar arasında taşınan bütün "durum" ve sabit metin değerleri. **Yazım birebir aynı olmalı** (küçük harf, İngilizce;
yalnız `gender` Türkçe). Yeni bir değer eklenecekse önce bu dosya ve SQL güncellenir, sonra uygulamalar.

Kaynak:
- `parent-app/supabase/migrations/20261013000000_init.sql`, `20261014000000_task_repeat_order.sql`
- `game-app/supabase/proposed/20261015000000_pofi_game.sql` (uygulandı)
- `ortak/supabase/migrations/20261019000000_clinic.sql` (uygulandı); `parent-app`, `src/lib/clinic.ts`
- `game-app/Assets/_Pofi/Scripts/Logic/Tasks/ChildTask.cs`, `Services/Supabase/SupabaseGameService.cs`, `Services/IGameServices.cs`, `Services/IAuthService.cs`, `Profile/AgeBand.cs`, `Auth/LoginThrottle.cs`, `Services/ServerConfig.cs`, `Data/Definitions.cs`
- `parent-app/src/store.tsx`, `src/theme.ts`, `src/data/ageBands.ts`, `src/data/templates.ts`, `src/screens/TasksScreen.tsx`, `src/screens/ReviewScreen.tsx`
- `game-app/docs/PLAN.md`, `M4_SUNUCU_ONERISI.md`; `clinic-app/CLAUDE.md`

Son güncelleme: 2026-10-19

---

## 1. Görev tamamlama durumu (`completions.status`)

SQL kısıtı (M4 sonrası): `status in ('pending', 'approved', 'declined', 'rejected')`; `20261027130000_review_detail`, uygulandı ile + `'retry'`.

| Sunucu değeri | Anlamı | Kim yazar | Oyun (C# `ChildTaskStatus`) | ParentApp (TS `CompletionStatus`, etiket) | Coin |
|---|---|---|---|---|---|
| *(kayıt yok)* → `'assigned'` | Atanmış, henüz işaretlenmedi | — (`child_tasks` kayıt yoksa `'assigned'` döndürür; **tabloda saklanmaz**) | `Assigned` | (durum yok, etiket gösterilmez) | — |
| `pending` | Çocuk "Yaptım" dedi, ebeveyn bakacak | Oyun (`child_set_status`) | `ChildDone` | `pending` — "Onay bekliyor" | — |
| `approved` | Ebeveyn onayladı (ya da inceleme gerektirmeyen görevde çocuk "Yaptım" dedi) | ParentApp; inceleme yoksa sunucu `pending`→`approved` çevirir | `Approved` | `approved` — "Tamamlandı" | **+coins** (tetikleyici) |
| `declined` | Çocuk "Yapamam" dedi | Oyun (`child_set_status`) | `DeclinedByChild` | `declined` — "Yapamadı" | — |
| `rejected` | Ebeveyn not yazarak reddetti | ParentApp (`review_completion`) | `RejectedByParent` | `rejected` — "Reddedildi" | — (önce `approved` idiyse **−coins**) |
| `retry` (uygulandı 27 Ekim 2026) | Ebeveyn "Tekrar dene" dedi: görev çocuğa geri döner, notu oyunda görünür | ParentApp (`review_completion(..., 'retry', not)`) | eski oyun: bilinmeyen → `Assigned` (yapılacaklara döner); GameApp önerisi: `RetryByParent` (Atandı gibi işaretlenebilir + not) | `retry` — "Tekrar denesin" | — (önce `approved` idiyse **−coins**, −taş) |

Ek kurallar:
- `approved` ve `rejected` **nihai** durumdur: çocuk değiştiremez (`child_set_status` "Ebeveyn karar verdi" hatası; C# `ChildTask.IsFinal`).
- `retry` nihai **değildir**: çocuk yeniden `pending` (Yaptım) ya da `declined` diyebilir. Ebeveyn yalnız bugünün (± 1 gün) görevi için `retry` verebilir (hint `retry_past`); geçmiş gün oyunda "kaçırıldı"dır.
- İnceleme ayrıntısı (aynı öneri): `completions.motivation` 1 (çok kolay) … 5 (çok zor) = "motive etmek ne kadar zordu?" (ebeveyn gözlemi, isteğe bağlı; puan ya da tanı değildir; paylaşım açıksa uzman okur). `completions.stones` 0–6 = onayda verilen taş (boş = zorluğa göre, `ekonomi.md` 5A).
- Çocuğun geçişleri (C# `TaskRules.CanChange` ve SQL `child_set_status` ile aynı): `Assigned → pending | declined`; `pending | declined → assigned` (geri al = kaydı sil).
- `child_set_status` girdisi yalnız `pending` / `declined` / `assigned` kabul eder. C# `StatusText`: `ChildDone→"pending"`, `DeclinedByChild→"declined"`, `Assigned→"assigned"`, onay/ret için `null` (gönderilmez).
- C# `ParseStatus`: bilinmeyen her değer `Assigned` sayılır.
- **"Kaçırıldı" (missed)** yalnız oyunda hesaplanır, sunucuda yoktur: durum `Assigned` ve yerel saat görev gününün sonunu (23:59:59.9999999) geçtiyse. Ceza yok; oyun o görevin işaretlenmesine izin vermez.
- ParentApp görev listesinde birden fazla çocuğa atanmış görev için tek etiket seçer: herhangi biri `pending` → `pending`; hepsi `approved` → `approved`; biri `rejected` → `rejected`; biri `declined` → `declined`.
- ParentApp **İnceleme** ekranı yalnız `pending` olanları listeler. Birden çok çocuklu görev etiketinde `retry`, `pending`'den sonra gelir.

### 1.1 Tutarsızlıklar / dikkat edilecekler
| # | Konu | Ayrıntı |
|---|---|---|
| D1 | `assigned` hiç saklanmaz | `'assigned'` yalnız RPC girdisi/çıktısıdır; `completions` kısıtında yoktur. ClinicApp raporlarında "atanmış" = **kayıt yok** olarak hesaplanmalı. |
| D2 | ~~Onay iki farklı yolla~~ | **Karar (19 Ekim):** ParentApp onayı da reddi de `review_completion` ile yapar (ParentApp güncellendi; sunucu değişikliği gerekmez). |
| D3 | Tarih sınırı farklı | Oyun "kaçırıldı" görevi (geçmiş gün) işaretletmez; sunucu `child_set_status` yalnız **gelecek** günü (`p_date > current_date + 1`) reddeder, geçmiş günlere sınır koymaz. `current_date` sunucu saat dilimine göredir (doğrulanmalı: Supabase varsayılanı UTC), oyun yerel tarihi kullanır. |
| D4 | ParentApp `toggleCompletion` | `store.tsx`'te ebeveynin kendi adına `pending`/`approved` yazdığı bir fonksiyon var ama hiçbir ekranda kullanılmıyor (Görevler'deki tamamla yuvarlağı kaldırıldı, `DURUM.md`). |
| D5 | Ret sonrası coin | `rejected` coin vermez; daha önce `approved` olan bir kayıt `rejected`'a çekilirse tetikleyici coini geri düşer (`task_undo`). |

### 1.2 Tamamlama olayları (`completion_events.event`; `migrations/20261130100000_completion_events.sql`, 30 Kasım 2026, uygulandı 1 Aralık 2026; `veritabani.md` 43)

Tamamlamanın her durum değişimi bir olay satırıdır; yalnız sunucu yazar. `old_status` / `new_status` = `completions.status`; boş = kayıt yok (`assigned`).

| `event` | Geçiş (`old_status` → `new_status`) | `actor` | Anlamı |
|---|---|---|---|
| `done` | kayıt yok / `declined` → `pending`; incelemesiz adımda çocuk: → `approved` | `child` (ebeveyn çocuk adına işaretlerse `parent`) | "Yaptım" |
| `redo` | `retry` → `pending` (incelemesiz adımda çocuk: `retry` → `approved`) | `child` | "Tekrar dene"den sonra yeniden "Yaptım" |
| `undo` | `pending` / `declined` / `retry` → kayıt yok (satır silinir) | `child` (ebeveyn doğrudan silerse `parent`) | "Geri al"; neyin geri alındığını `old_status` söyler ("Yaptım"ı geri çekme = `pending`, "Yapamam"dan vazgeçme = `declined`) |
| `decline` | kayıt yok / `pending` / `retry` → `declined` | `child` | "Yapamam"; nedeni `decline_reason` (`hard`, `no_time`, `did_not_want`, `other`; oyun sonradan yazar, boş kalabilir) |
| `approve` | herhangi → `approved` (çocuk dışında biri yazdıysa) | `parent` | Onay |
| `reject` | herhangi → `rejected` | `parent` | Ret |
| `retry` | herhangi → `retry` | `parent` | "Tekrar dene" |
| `reopen` | `approved` / `rejected` → `pending` | `parent` | Ebeveyn kararını geri aldı (yeniden onay bekliyor) |
| `other` | bilinmeyen yeni durum | — | Bugün üretilmez; ileride durum eklenirse tamamlama yazımı bozulmasın diye |

`actor`: `child` (çocuğun cihazı), `parent` (ailenin bir ebeveyni; hangisi olduğu yazılmaz), `system` (oturumsuz sunucu işi, yönetim). Durumu değiştirmeyen güncelleme ve zincirleme silme (adım / çocuk / aile silme) olay yazmaz.

---

## 2. Görev alanları

| Alan | Değerler | Kaynak | Not |
|---|---|---|---|
| `task_assignments.difficulty` | `easy` / `medium` / `hard` | SQL, TS `Difficulty` | ParentApp etiketleri: Kolay / Orta / Zor. Varsayılan coin: 5 / 10 / 20 (`ekonomi.md`). Oyun zorluğu kullanmaz (`child_tasks` döndürmez). |
| `tasks.repeat_kind` | `daily` / `weekly` / `monthly` (varsayılan `daily`) | SQL, TS `RepeatKind` | Yalnız `recurring = true` iken anlamlı. C# `Recurrence`: `Once` (recurring=false), `Daily`, `Weekly`, `Monthly`; bilinmeyen tür `Daily` sayılır. |
| `tasks.repeat_days` | haftalık: 1 = Pazartesi … 7 = Pazar (ISO); aylık: 1 … 31 | SQL | Ayda o gün yoksa ayın son günü. |
| `tasks.reminder` | `HH:MM` (regex `^[0-2][0-9]:[0-5][0-9]$`) | SQL | |
| `tasks.requires_review` | `true` (varsayılan) / `false` | SQL | `false` ise çocuğun "Yaptım"ı doğrudan `approved` olur. |
| `saved_templates.category` | `home` / `mind` / `learn` / `self` | SQL, `templates.ts` | Etiketler: Ev İşleri / Ruh Sağlığı / Öğrenme / Kişisel Bakım. |
| Oyun görev anahtarı | `"<task_id>|<yyyy-MM-dd>"` | C# `ChildTask.Key` | ParentApp yerel anahtarı farklı: `"<task_id>|<child_id>|<date>"`. Yalnız istemci içinde; sunucuya gitmez. |

---

## 3. Kod türleri

| Tablo / alan | Değer | Anlamı | Geçerlilik | Kaynak |
|---|---|---|---|---|
| `invite_codes.kind` | `parent` | İkinci ebeveyn daveti (`join_family`) | 24 saat, tek kullanım | SQL (uygulandı) |
| `invite_codes.kind` | `child` | Çocuğun oyuna giriş kodu (`redeem_child_code`); `child_id` zorunlu | 24 saat, tek kullanım; aynı çocuğa yeni kod eskisini geçersiz kılar | SQL (uygulandı) |
| `clinic_invites.kind` | `family` | Uzmanın aile daveti: 6 karakter kod + 32 karakter bağlantı anahtarı (`token`, `https://<alan adı>/d/<token>`) | 15 dk → 48 saat (`20261026100000`) → **3 gün** (`20261027000000`); aileye bağlanınca 30 gün | uygulandı (26 Ekim 2026) |
| `clinic_invites.kind` | `clinician` | Klinik ekibine katılım kodu (yalnız `owner` üretir; kayıtta `team_code`) | 7 gün, tek kullanım | uygulandı |

Kod biçimi:
- Sunucu üretimi (`random_code`): 6 karakter, alfabe `ABCDEFGHJKMNPQRSTUVWXYZ23456789` (I, L, O, 0, 1 **yok**). `invite_codes.code` kısıtı `^[A-Z0-9]{6}$`. `clinic_invites.code` için kısıt yok (öneri).
- Oyun girişi (`ChildCode.Normalize`): küçük harf büyütülür, harf/rakam dışı karakterler atılır, uzunluk tam 6 olmalı. ParentApp: `trim().toUpperCase()`.
- Oyunun deneme kodları `A1A1A1`, `B2B2B2`, `C3C3C3`: `ServerConfig.DemoCodes = true` iken `RoutedAuthService` bunları sahte arka uca yönlendirir (sunucuya gitmez). `A1A1A1` sunucu alfabesinde olmayan `1` içerdiği için gerçek bir kodla çakışamaz; `B2B2B2` ve `C3C3C3` ise sunucu alfabesine uyar, yani çok düşük olasılıkla gerçek bir kodla aynı olabilir ve o durumda oyun gerçek kodu sahte arka uca gönderir. Mağaza sürümünde `DemoCodes` kapatılmalı (doğrulanmalı).
- Oyunda hatalı kod beklemesi (istemci, `LoginThrottle`): 3 deneme serbest, sonra 15 sn'den başlayıp her hatada ikiye katlanır, en fazla 300 sn. **Sunucu** (`20261019020000_server_rules`, uygulandı 19 Ekim): oturum başına 15 dakikada 10 hatalı deneme → HTTP 429 `{"error":"too_many_attempts"}`; hatalı kod → HTTP 400 `{"error":"invalid_code"}` (artık hata fırlatılmaz ki deneme sayılabilsin). Oyun 429'u `Throttled` sayar.

---

## 4. Yaş bandı (`children.age_band`)

> **UYGULANDI (22 Ekim 2026, kullanıcı kararı — XP takibi S1; `migrations/20261022220000_age_bands_four.sql`):** dört grup. Canlı kısıt `age_band in ('K', 'A', 'B', 'C')`.
>
> | Değer | Yaş | ParentApp etiketi | `suggest_age_band` | Oyun günlük XP sınırı |
> |---|---|---|---|---|
> | `K` | 5 ve altı | "5 ve altı" | yaş < 6 | 200 |
> | `A` | 6–8 | "6–8 yaş" | doğum günü yok ya da 6 ≤ yaş < 9 | 250 |
> | `B` | 9–12 | "9–12 yaş" | 9 ≤ yaş < 13 | 300 |
> | `C` | 13 ve üstü | "13 ve üstü" | yaş ≥ 13 | 350 |
>
> Seviye eşikleri gruba göre (`game_level_bands`, oyun `levels.json` `xpToNextByBand`); sunucunun harcama seviye kilidi (`child_level`) çocuğun grubunu kullanır. B tablosu bugünküyle aynı. Eski oyun sürümü `K`'yı A sayar. Aşağıdaki iki bantlı metin (19–21 Ekim) tarihe geçti.
> **ParentApp penceresi:** çocuk ekleme/düzenleme ekranında dört seçenek (`set_child_age_band` K/A/B/C).

**Tek kaynak (23 Ekim 2026; `20261023040000_age_band_single_source.sql`):**
- Sınırlar yalnız sunucudaki `public.age_band(doğum_günü, gün)` işlevinde: yaş < 6 → `K`, < 9 → `A`, < 13 → `B`, aksi `C`; doğum günü yoksa `A`. Gün verilmezse **Türkiye'nin bugünü** (`Europe/Istanbul`). Uygulamalar bu sınırları kendileri hesaplarsa yalnız gösterim içindir ve aynı kuralı kullanır.
- `children.age_band` **yalnız ebeveynin bilerek seçtiği** gruptur; `null` = **otomatik** (doğum gününden, çocuk büyüdükçe kendiliğinden değişir). ParentApp çocuk eklerken grup yazmaz; düzenleme ekranında "Otomatik (doğum gününden)" + K/A/B/C seçenekleri vardır.
- Etkin grup her yerde `child_age_band(child) = coalesce(age_band, age_band(birthday))`: `redeem_child_code`, `child_me` ve seviye kilidi (`child_level`) aynı değeri verir. **Oyun grubu her eşitlemede `child_me`'den okur** (girişte dondurmaz).
- Seviye düşmez: grup büyüyünce aynı XP daha küçük seviyeye denk gelebilir; oyun ulaşılan en yüksek seviyeyi kaydında tutar (`Xp.BestLevel`), sunucu `child_level` bunu korur (aynı XP ile K tablosunun verebileceğinden yüksek olamaz).
- **Eski kayıtlar Otomatik'e** (kullanıcı kararı, 23 Ekim 2026; uygulandı `migrations/20261023050000_age_band_reset_auto.sql`): daha önce elle ya da eski ParentApp'in kendiliğinden yazdığı gruplar bir kez silinir (`null`); iş `one_time_jobs`'a işaretlenir, yeniden çalıştırılınca sonradan bilerek seçilen grup korunur.
- **Raporlar ve ayrıntılı analizler** kaydedilmiş gruba bakmaz (değişebilir, geçmişi yok): olay günündeki gerçek yaşı `age_years(doğum_günü, olay_günü)` ile hesaplar; grup gerekirse `age_band(doğum_günü, olay_günü)`.
- Oyun bilinmeyen/boş değeri **`A`** (en güvenli) sayar (`AgeBandProfile.Parse`).
- Tarih: doğum günü takvim günüdür (saat dilimi yok); uygulamalar `YYYY-MM-DD`'yi yerel gün olarak okur, UTC'ye çevirmez.

- Banda bağlı oyun ayarları (tema, ses, günlük XP sınırı …): `ekonomi.md` 5. bölüm.
- Apple Kids kategorisi bantları (5 ve altı / 6–8 / 9–11) mağaza seçimidir, oyun bantlarından ayrıdır (`game-app/docs/PLAN.md` §9).

### 4.1 App Store / Google Play
- Mağaza **Kids Category dışında**, yaş derecelendirmesi en düşük (4+); Kids kurallarına gönüllü uyulur: üçüncü taraf reklam/analitik yok, dış bağlantı ve satın alma ebeveyn kapısının (`ParentGate`) arkasında. Kaynak: `game-app/docs/PLAN.md` §9 (Seçenek A).
- Apple Kids bantları (5 ve altı / 6–8 / 9–11) mağaza sınıflandırmasıdır; oyunun iç bantlarıyla aynı olmak zorunda değildir.
- Yaş **çocuktan sorulmaz**: doğum gününü ebeveyn ParentApp'te girer (ebeveyn onayı orada). Oyun yalnız bandı alır.

---

## 5. Coin defteri nedeni (`coin_ledger.reason`)

| Değer | Anlamı | Yazan | İşaret | `ref` |
|---|---|---|---|---|
| `task` | Görev onaylandı | Tetikleyici `completions_coin` | + | `<completion_id>:<epoch>` |
| `task_undo` | Onay geri alındı (durum değişti ya da kayıt silindi) | Tetikleyici | − | `<completion_id>:<epoch>` |
| `spend` | Oyunda harcama | `spend_coins` | − | istemcinin işlem kimliği (`p_tx`) |
| `adjust` | Elle düzeltme | Kısıtta var; **yazan fonksiyon yok** (yalnız service role) | ± | — |
| `welcome` | Hoş geldin coini (coin kuralının tek istisnası; `ekonomi.md` §2.4). Öneri `20261024100000_welcome_coins_first_reward`, uygulandı 24 Ekim 2026. | `claim_welcome_coins()` (oyun, ilk beslemede) | + (20) | `welcome` (çocuk başına tek satır) |

`spend_coins` hata kodları (`error`): `null` (başarılı), `unknown_item`, `not_enough_coins`, `level_locked` (`20261019020000_server_rules`, uygulandı 19 Ekim).
`claim_welcome_coins` hata kodları (`error`): `null` (başarılı, 20 coin yazıldı), `already_claimed` (daha önce alındı, yazılmadı). Ekranda gösterim: ParentApp coin geçmişi gösterirse `welcome` = "Hoş geldin hediyesi". Oyun eşlemesi (`ServiceError`): `NotEnoughCoins`, `UnknownItem`, diğerleri `Rejected`; HTTP 0/5xx → `Network` (kuyrukta kalır), 401/403 → `Unauthorized`.

---

## 5A. Güneş Taşı defteri nedeni (`sun_stone_ledger.reason`, `20261019030000_sun_stones` (uygulandı))

| Değer | Anlam | Yazan | İşaret | `ref` biçimi |
|---|---|---|---|---|
| `task` | Ebeveyn onayı | Tetikleyici `completions_sun_stone` | + (1/2/3) | `<completion_id>:<epoch>` |
| `task_undo` | Onay geri alındı | Tetikleyici | − (o tamamlamanın net taşı) | `<completion_id>:<epoch>` |
| `adjust` | Elle düzeltme (yönetici) | SQL | ± | serbest |

## 5B. Kalıcı adlar (karar: 19 Ekim 2026, kullanıcı)

| Kavram | Ad | Not |
|---|---|---|
| Oyunun görünen adı (telefondaki ad, giriş ve yükleme ekranı) · App Store adı | **Moyo Oyun** · App Store'da **Moyo Oyun: Pofi Adası** (kullanıcı kararı 20 Kasım 2026; 10 Kasım'daki "Moyo Pofi Adası"nın yerine geçer) | İç ad GameApp, bundle `com.gameapp.ios`, şema `pofiadasi://` aynı. Ebeveyn uygulaması **Moyo** (9 Kasım), oyundaki karakter **Okti**. Oyun içinde adanın kendisi (harita başlığı, "Pofi Adası'na hoş geldin") Pofi Adası olarak kalır. Oyundaki ebeveyn uygulaması atıfları Moyo ("Moyo › Aile", "Moyo'dan yazınca"). Ana ekrandaki ad mağaza adının başıyla aynı, aramada "Pofi Adası" da çıkar; ürün ailesi Moyo, Moyo Mercek, Moyo Oyun (tanıtım sayfası kilidi "moyo Oyun"). |
| Ebeveynin gerçek görevlerinin adadaki panosu (eski geçici ad "Quests"; 19 Ekim–5 Kasım 2026 "Ev Görevleri") | **Maceralar** (kullanıcı kararı 5 Kasım 2026) | Sağ üstteki oyun içi seviye görevleri "Görev" olarak kalır; ikisi karışmasın diye oyunda pano adı ve düğmesi açıkça "Maceralar". |
| Ebeveynin verdiği görev / sorumluluk: **aile ve uzman tarafı (kullanıcı kararı 14 Kasım 2026)** | Aile (Moyo) ve uzman (Moyo Mercek) ekranlarında, uygulamalarında ve tanıtım sayfalarında **rutin**; oyunda (Moyo Oyun) **macera** kalır. Aile ve uzmanla ilgili yerde kısa bilgi verilir: "Eklediğiniz her rutin oyunda çocuğunuz için bir macera olur." | Tanıtım sayfalarında uygulandı (14 Kasım). **Paket / tek iş (kullanıcı kararı 14 Kasım 2026: "sabah rutini 6 adım uygun"):** paket **rutin**, paketin içindeki tek iş **adım** ("Sabah rutini · 6 adım", "Bugün 4 / 6 adım", "Rutin ve adımlar"); tek başına eklenen iş de "adım" sayılır, sayaçlar "n adım". **Uygulamalarda geçiş:** ParentApp yapıldı 14 Kasım 2026 (parent-app#25: sekme "Rutinler", rota adı `Maceralar` aynı; "Rutin ekle", "Yeni bir adım oluştur", sayaçlar "n adım"; not oluşturma ekranında); ClinicApp yapıldı 17 Kasım 2026 (Moyo Mercek penceresi); sunucu bildirim metinleri `migrations/20261120100000_rutin_server_texts.sql` (koordinatör, **uygulandı 20 Kasım 2026**; üretici `tools/macera_sunucu_metinleri.py`, işlev adıyla: ebeveyne ve uzmana giden 17 işlevde "n adım önerisi", "… adımı tamamladı: …", "Ücretsiz planda en çok n etkin adım", "Rutinde 1–12 adım olmalı"; çocuğa gidenler ("Yeni macera: …", "Macera bulunamadı") aynı; `migrations/20261105210000_macera_server_texts.sql`'in yerine geçer; test `test_rutin_server_texts.sql`). Aşağıdaki 5 Kasım satırı oyun için geçerli; aile ve uzman arayüzü için bu satır onun yerine geçer. Veritabanı adları değişmez. |
| Ebeveynin verdiği görev / sorumluluk (üç üründe arayüz adı) | **Macera** · cümle içinde **sorumluluk** (kullanıcı kararı 5 Kasım 2026) | Ekran adı, sekme, düğme, sayaç ve kart etiketi "macera" ("Maceralar" sekmesi, "Macera ekle", "1 macera onayını bekliyor", "Uzmanından 4 macera önerisi", hazır rutin "6 macera"); açıklama cümlelerinde "sorumluluk" ("Verdiğin sorumluluklar Pofi Adası'nda macera olarak görünür"). Veritabanı adları değişmez (`tasks`, `task_assignments`, `completions`, `clinic_task_suggestions`). Sunucunun ürettiği bildirim metinleri de bu kurala uyar: öneri `migrations/20261105210000_macera_server_texts.sql` (üretici `tools/macera_sunucu_metinleri.py`, test `test_macera_server_texts.sql`): "<Ad> macerayı tamamladı: <başlık>", "Yeni macera: …", "n macera önerisi", "n macera tamamladı", "Maceraları ve kayıtları artık görebilirsin", "Maceralar artık oyunda görünüyor" ve hata iletileri ("Macera bulunamadı", "Bu macera sana atanmamış", "Ücretsiz planda en çok 3 etkin macera olabilir" …); ipucu kodları ve veritabanı adları değişmedi. Bilerek değişmeyen: sürümlü yasal metinler (avukata soru 25), yönetim paneli KPI adı "İlk görev" (iç ekran). Menüdeki "M" harfi ileride marka (Moyo) tasarım çalışmasındaki harfle çizilecek (kullanıcı bilgisi, henüz iş yok). |
| Uzman ürününün aileye dönük adı (kullanıcı kararı 17 Kasım 2026) | Aileye dönük yüzeylerde (moyoapp.com.tr çatı sayfa, Moyo Ebeveyn sayfası ve uygulaması) **Moyo Uzman**; **Moyo Mercek** adı yalnız uzman platformunda (mercek.moyoapp.com.tr, uzman uygulaması, App Store adı) | Kullanıcı: "burada bu şekilde konumlandıralım, sadece uzman platformunda Mercek olarak isimlendirelim". Ürün adları kilit logoyla yazılır: kalın "moyo" + ince "Ebeveyn" / "Oyun" / "Uzman" (Mercek logosuyla aynı kural; `clinic-app/tools/logo/gen.py`). Tanıtım sayfaları 17 Kasım sürümünde uygulandı (önizleme); Moyo uygulamasındaki "Moyo Mercek" geçen metinler Moyo penceresinde. İç adlar (ClinicApp, depo, sözleşme) değişmez. |
| Onaylı gerçek görevin verdiği, adaya yerleştirilen taş | **Güneş Taşı** | Çoğul: Güneş Taşları. |
| Gerçek görevden gelen oyun parası (teknik ad `coins`) | **İnci** (görünen ad; kullanıcı kararı 3 Kasım 2026, aynı gün K3'teki "Boncuk"un yerine: "istiridyeden çıkıyor, ada yaşamına uygun") | Çoğul: inciler; sayıyla "15 inci", cümlede sayıdan sonra **"tane"** ("20 tane inci": "20 inci" sıra sayısı gibi okunmasın). Simge açık renkli parlak inci (sarı/altın değil: Güneş Taşı'yla karışmasın). **Yalnız ekranda, seste ve pazarlama metninde** değişir: `coins`, `coin_ledger`, `spend_coins`, `claim_welcome_coins`, olay adları **aynen**. "Altın", "jeton", "coin", "boncuk" çocuk ekranında kullanılmaz. İnci yalnız onaylı gerçek görevden gelir: adada istiridye toplanıp inci bulunmaz. Ayrıntı `ekonomi.md` §0. |

## 6. Diğer sabit değerler (uygulanmış)

| Alan | Değerler |
|---|---|
| `children.gender` | `kız` / `erkek` / null (Türkçe, `ı` harfiyle) |
| `profiles.avatar` varsayılanı | `erkek` (eski kimlik; Okti karşılığı `okti_baba_1`, aşağıda §6a) |
| `messages.sender` | `parent` / `child` |
| `messages.kind` | `text` (body zorunlu) / `image` / `audio` (media_path zorunlu) |
| Storage kovası | `mail`, yol `<family_id>/<dosya>` |
| Eşya kategorisi (oyun verisi, sunucuya gitmez) | `food`, `cleaning`, `clothes`, `accessory`, `home`, `seed`, `decor` |
| Oyun giriş hataları (`AuthErrorKind`, yalnız oyun içi) | `None`, `InvalidCode`, `Revoked`, `Network`, `Throttled`, `Unknown` |

---


## 6a. Hazır profil resimleri: oyunun beş arkadaşı (Oguz onayı 26 Aralık 2026)

Karakterler Seki, Okti, Çıt, Tını, Kömür; oyunun yeni görünümündeki modeller ve oyundaki takılar. Kaynak dosyalar parent-app `assets/avatars/<kimlik>.jpg` (384 px, kare, kendi pastel zeminli), çizim aracı parent-app `tools/profil-resimleri/ciz.py`. Önceki resimlerin hepsi eski Okti'ydi (27 ve 28 Ekim 2026). **Kimlikler değişmedi**, yalnız resim ve ad değişti: kayıtlı veri olduğu gibi kalır, eski seçim aynı ya da en yakın takılı yeni karakterle görünür. Kimlikteki `kiz` / `erkek` / `anne` / `baba` yalnız eski addır; seçenekler cinsiyete göre ayrılmaz. **Yayın:** Moyo ve oyun birlikte değişir, oyunun yeni görünümüyle aynı anda; o güne kadar canlıda eski resimler durur.

**Ebeveyn.** Değer `profiles.avatar`'a yazılır; çocuk oyunda `child_messages` / `child_gifts_pending` yanıtındaki `from_avatar` ile görür (`migrations/20261027220000_parent_avatar_game.sql`, uygulandı 3 Kasım 2026). Oyunun kopyası `Resources/UI/Avatars/<kimlik>.png` (yuvarlak, 256 px).

| Kimlik | Yeni ad | Önceki ad |
|---|---|---|
| `okti_anne_1` | Çiçekli Okti | Çiçekli |
| `okti_anne_2` | Şapkalı Çıt | Hasır şapkalı |
| `okti_anne_3` | Gözlüklü Tını | Fiyonklu (gözlüklü) |
| `okti_baba_1` | Kâşif Okti (gözlüklü) | Bıyıklı (gözlüklü) |
| `okti_baba_2` | Kaptan Seki | Kaptan |
| `okti_baba_3` | Kasketli Kömür | Kasketli |

Eski değerler: `kadın` → `okti_anne_1`, `erkek` → `okti_baba_1` gibi gösterilir (veri değiştirilmez). Tanınmayan değer, `photo:…` ya da `null`: oyunda varsayılan yüz `okti`, sade Okti.

**Çocuk.** Değer `children.avatar`'a yazılır (Moyo: çocuk ekle, çocuk düzenle, uzman daveti). Yeni beş kimlik: `seki`, `okti`, `cit`, `tini`, `komur` (sade hâlleri). Elle seçilmediyse kardeşlerde olmayan ilk sade karakter gelir.

| Kimlik | Yeni ad | Önceki ad | Kimlik | Yeni ad | Önceki ad |
|---|---|---|---|---|---|
| `okti_kiz_1` | Çiçek taçlı Seki | Kurdeleli | `okti_erkek_1` | Kasketli Çıt | Kasketli |
| `okti_kiz_2` | Çiçek taçlı Okti | Çiçek tokalı | `okti_erkek_2` | Pervaneli Okti | Pervaneli |
| `okti_kiz_3` | Taçlı Seki | Taçlı | `okti_erkek_3` | Pilot Kömür | Pilot |
| `okti_kiz_4` | Kalp gözlüklü Tını | Kalp gözlüklü | `okti_erkek_4` | Güneş gözlüklü Okti | Güneş gözlüklü |
| `okti_kiz_5` | Bereli Çıt | Bereli | `okti_erkek_5` | Antenli Tını | Antenli |
| `okti_kiz_6` | Kulaklıklı Kömür | Kulaklıklı | `okti_erkek_6` | Köpek balığı şapkalı Seki | Köpek balığı şapkalı |

Eski hayvan kimlikleri (veri değiştirilmez, gösterirken eşlenir): sıra `martı, kedi, sincap, köpek, kuş, caretta, ayı, kurt, keçi, flamingo, fil, zebra, at` (0'dan); sıra *i* → `okti_<cinsiyet>_<(i mod 6)+1>`; cinsiyet `children.gender`'dan (`kız` → `kiz`, `erkek` → `erkek`), boşsa sırası çift olan kız, tek olan erkek. Örnek: `flamingo` (9) kız → `okti_kiz_4`, `keçi` (8) erkek → `okti_erkek_3`. Oyun şu an çocuğun profil resmini göstermez; gösterirse aynı kuralı uygular. ClinicApp çocuk simgesi gösteriyorsa aynı eşlemeyi kullanır.

## 7. Klinik (ClinicApp) — uygulandı

| Alan | Değerler | Anlamı |
|---|---|---|
| `clinic_links.status` | `active` (varsayılan) / `revoked` | Rıza etkin / ebeveyn ya da uzman sonlandırdı. Bir klinik–çocuk çifti için en fazla bir `active`. |
| `clinics.plan` | `trial` (varsayılan; 14 gün — kullanıcı kararı 10 Kasım 2026, `migrations/20261110130000_clinic_trial_14.sql`, uygulandı 10 Kasım 2026; 23 Ekim–10 Kasım 7 gün, ilk sürümde 14) / `solo` (Bireysel) / `clinic` (Klinik, 10 uzman) / `small` / `business` / `custom` / `inactive` | Etkin sayılanlar: süresi dolmamış `trial`, `period_end`'i geçmemiş `solo`/`clinic`, elle verilmiş `small`/`business`/`custom`. Üyelik ayrıntısı `veritabani.md` 8. |
| `clinics.billing_source` | `revenuecat` (bugünkü yol) / `app_store` / `iyzico` (ileride kendi sistem) / `manual` / null | Ödeme kaynağı (öneri). |
| `billing_subscriptions.status` | `active` / `canceled` (dönem sonuna kadar açık) / `expired` / `refunded` / `pending` | Öneri. |
| `clinicians.role` | `owner` / `member` | Klinik sahibi ekibe davet eder, klinik adını değiştirir, bütün danışanları görür ve danışanları üyelere atar (`20261022100000`, uygulandı). Üye yalnız sorumlusu olduğu ve kendisine atanan danışanları görür. |
| `clinic_task_suggestions.status` | `pending` (varsayılan) / `accepted` / `declined` | Ebeveyn kararı. `accepted` olunca görevi **ParentApp kendisi** oluşturur (sunucu otomatik görev açmaz). |
| `clinic_task_suggestions.status` (öneri `20261102100000_plan_redesign`) | `draft` eklendi | Uzmanın gönderilmemiş taslağı; aile görmez. "Aileye gönder" (`care_plan_publish`) `pending` yapar. |
| `clinic_task_suggestions.kind` | `new` (varsayılan) / `change` | `change`: ailede ekli göreve (`target_task_id`) değişiklik önerisi; kabulde ParentApp görevi günceller, `change_remove` ise bitiş tarihi koyar. |
| `clinic_task_suggestions.difficulty` | `easy` / `medium` / `hard` (varsayılan `easy`) | Görevdeki ile aynı. |
| `family_subscriptions.plan` | `free` (varsayılan) / `premium` | Aile aboneliği. Etkin kliniğe bağlı çocuğu olan aile de premium sayılır (`family_premium`). |
| `family_subscriptions.source` | `store` (varsayılan) / `web` / `manual` | Ödeme kaynağı. |
| `completions.decline_reason` | `hard` / `no_time` / `did_not_want` / `other` / null | "Yapamam" nedeni. |
| `goal_ratings.rating` | −2, −1, 0, +1, +2 | GAS haftalık puanı. |
| `abc_events.intensity` | 1 … 5 (varsayılan 3) | Davranış kaydındaki olayın şiddeti. |
| Kayıt meta verisi | `raw_user_meta_data.account = 'clinician'`, `team_code`, `clinic_name`, `name`, `title`, `practice` (`solo` / `clinic`) | Uzman kaydı (aile oluşturulmaz). `practice` sunucuda kullanılmaz (ikisi de klinik açar); ClinicApp bireyselde ekip bölümünü gizler. |

### 7.1 Klinikle ilgili tutarsızlıklar
| # | Konu | Ayrıntı |
|---|---|---|
| K1 | ~~`decline_reason` yazılamıyor~~ **çözüldü** | Ayrı RPC `child_set_decline_reason(p_task_id, p_date, p_reason)`; `child_set_status` imzası değişmedi (eski oyun sürümü bozulmaz). Oyun "Yapamam"dan sonra kısa, geçilebilir bir soruyla nedeni alır ve bunu çağırır (game-app 0c9da5a, 2 Aralık 2026; sürüme sonraki TestFlight ile girer); çocuk soruyu geçerse ya da eski sürümde neden null kalır. |
| K2 | ~~`child_done_at` anlamı~~ **çözüldü**: tetikleyici artık yalnız çocuğun işaretinde doldurur | Tetikleyici, ebeveynin `review_completion` ile kayıt **yokken** `approved` yazmasında da (çocuk hiç "Yaptım" demeden) `child_done_at` doldurur. "Çocuğun yaptım dediği an" raporu bu durumda yanıltıcı olabilir. |
| K3 | ~~Kabul edilen öneri ↔ görev bağı~~ **çözüldü**: `clinic_task_suggestions.task_id` | `accepted` öneri ile ParentApp'in oluşturduğu `tasks` satırı arasında sütun bağı yok (öneri kimliği görevde saklanmıyor). Uzman, önerisinin hangi göreve dönüştüğünü sunucudan izleyemez (doğrulanmalı). |

---

## 8. Bildirim (19 Ekim 2026'da uygulandı)

| Alan | Değerler |
|---|---|
| `notifications.app` | `parent` / `child` / `clinic` |
| `notifications.kind` | `task_done`, `task_declined`, `task_approved`, `task_rejected`, `task_retry` (27 Ekim 2026), `gift` (çocuğa: hediye geldi; `20261027140000`, uygulandı), `task_assigned`, `message`, `device_linked`, `parent_joined`, `clinic_shared`, `clinic_revoked`, `clinic_suggestion`, `suggestion_decided`, `abc_event`, `team_joined`, `client_assigned`, `admin_message`; `20261026100000` (uygulandı): `invite_claimed` (uzmana: aile daveti kabul etti), `invite_expired` (uzmana: 48 saatte kullanılmadı), `care_plan_shared` (ebeveyne: takip planı paylaşıldı/güncellendi), `invite_child_updated` (uzmana: ebeveyn önerilen çocuk bilgisini düzeltti; `child_id` dolu), `invite_declined` (uzmana: aile daveti kabul etmedi); `20261026050000` (uygulandı): `verification_approved`, `verification_rejected` (`data.reason`), `verification_suspended` (uzmana); `migrations/20261028120000_guest_pass.sql` (uygulandı 3 Kasım 2026): `guest_pass_used` (kodu veren ailenin ebeveynlerine: davetin kullanıldı; `data.code`, kullananın kimliği yok), `referral_reward` (davet edene: davet ettiğin aile abone oldu, 1 ay; `data.status` `applied` / `code_pending`); uygulandı 22 Kasım 2026, `migrations/20261120210000_parent_notification_prefs.sql`: `day_complete` (ebeveynlere: çocuğun bugün planlı bütün adımları işaretlendi, günde en çok bir; `data` `{child_id, date, steps, pending}`); `migrations/20261123100000_mercek_updates.sql`, uygulandı 23 Kasım 2026: `report_shared` (ebeveynlere: uzman sistem içinden rapor gönderdi; "Uzmanınızdan yeni rapor" · "Uzmanınız bir rapor paylaştı. Moyo'da açabilirsiniz."; `data` `{report_id, link_id}`, `child_id` dolu; olağan anlık bildirim sınırına tabi) (anlamları: `akislar.md` 7, 10, 12, 14, 19, 25, 27); ÖNERİ 7 Aralık 2026, `migrations/20261207200000_target_behavior_notify.sql` (uygulanmadı): `target_behavior_added` (ebeveynlere: uzman hedef davranış ekledi; P22) |
| Toplu ve yeni bildirimler (`20261201110000`, uygulandı 1 Aralık 2026; `akislar.md` 7.1) | `retry_done` (ebeveyne: "<ad> bir daha denedi: <adım>"; "Tekrar dene" denen adım yeniden yapıldı; `data` = `task_done` alanları + `retry: true`) · `clinic_suggestion` artık eklemede çocuk başına tek satır: `data.suggestion_ids` (hepsi), `data.suggestion_id` (ilki, eski sürümler için), rutin paketinde `data.routine_group` · `suggestion_decided` artık danışan + öneren uzman başına tek satır: `data.suggestion_ids`, `accepted`, `declined`, rutinde `routine_group`. `20261201100000` seans türleri `durumlar.md` P18'de |
| Oyun iletileri (uygulandı 17 Aralık 2026, `migrations/20261217100000_game_messages_complete.sql`; `akislar.md` 7.2) | `task_undone` (ebeveyne: "<ad> geri aldı: <adım>" · "Artık onayını beklemiyor." ya da "\"Yapamam\" işaretini kaldırdı."; `data` = `task_id`, `child_id`, `date`, `undone` = geri alınan durum) · `reward_canceled` (ebeveyne: "<ad> ödül isteğini geri çekti" · ödülün adı; `data.request_id`, `child_id`; hep yalnız uygulama içi) · `task_declined` `data.reason` (`hard` / `no_time` / `did_not_want` / `other`; metin "Nedeni: zor geldi / vakti yoktu / istemedi / başka bir neden.") |
| Rutin bildirimleri (`migrations/20261225230000_routine_notifications.sql`, uygulandı 26 Aralık 2026; `akislar.md` 25 "yeni kural") | `routine_done` (rutinin o günkü bütün adımları yanıtlandı; `data` = `child_id`, `date`, `routine_id`, `steps`, `pending`, varsa `declined`) · `routine_left` (yarım kalan rutinlerin akşam özeti; `data` = `child_id`, `date`, `routines` [kimlikler], `pending`, `unanswered`) · rutin adımının `task_done` / `task_declined` satırında `data.routine_id` |
| `notifications.push` (uygulandı 22 Kasım 2026, `20261120210000`) | `true` telefona da gider (varsayılan) / `false` yalnız uygulama içi (ebeveynin tercihi) |
| Ebeveyn bildirim anahtarı (`parent_notification_prefs_set` `p_key`; uygulandı 22 Kasım 2026, `20261120210000`) | `step_done` (adım bildirimi: `task_done`, `task_declined`; önce varsayılan kapalı; `20261225230000` ile `routine_done`, `routine_left` de bunda ve varsayılan açık) · `day_complete` (gün bildirimi; varsayılan açık) · `tips` ("Hatırlatmalar ve ipuçları": sunucu motorunun ipuçları; varsayılan açık; uygulandı 22 Kasım 2026, `20261120230000`) · `20261201110000`: `retry_done` ("bir daha denedi"; varsayılan açık) |
| Ebeveyn bildirim seçimi (`parent_notification_mode_set` `p_key` · `p_mode`; `migrations/20261226120000_notification_modes.sql`, uygulandı 26 Aralık 2026) | `routine_mode`, `step_mode` · `each` (varsayılan), `day` (günde tek), `off`. Akşam özeti `day_complete` + `data.unanswered` |
| Tanıtım e-postası izni (uygulandı 23 Aralık 2026, `20261223140000`) | bayrak `marketing_consent` (kapalı) · `app` `parent` / `clinic` · `channel` `email` · `source` `settings` / `unsubscribe_link` / `email_change` · metin sürümü `tanitim-eposta-v1` |
| Uzman bildirim anahtarı (`clinician_notification_prefs_set` `p_key`; uygulandı 22 Kasım 2026, `20261120230000`) | `tips` ("Hatırlatmalar ve ipuçları"; varsayılan açık) |
| `notifications.kind` `nudge` (uygulandı 22 Kasım 2026, `20261120230000`) | Sunucu motorunun hatırlatması (Moyo ve Moyo Mercek); `data.nudge` açılacak yer: Moyo `child_none`, `game_link`, `routine_none`, `done_none`, `review_waiting`, `trial_ending`, `inactive`; Moyo Mercek `invite_none`, `invite_expiring`, `training_none`, `training_draft`, `trial_ending` (cihaz içi türlerle aynı); `data.rule` kural anahtarı, `data.ref`, `data.id` (`nudge.<tür>[.<ref>]`) |
| `nudge_log.result` (uygulandı 22 Kasım 2026, `20261120230000`) | `sent` (gönderildi) · `holdout` (karşılaştırma grubu; gönderilmedi, ölçülür) · `skipped_quiet` (sessiz saat) · `skipped_limit` (`detail`: `opened_today` o gün açtı · `daily` günde 1 · `weekly` 7 günde 2 · `pause` 14 günlük ara) · `skipped_pref` (tercih kapalı) |
| `nudge_rules.category` | `tip` (hatırlatma / ipucu: sınırlara ve karşılaştırma grubuna tabi) · `account` (hesap bilgisi: deneme bitişi; yalnız sessiz saate uyar) |
| `nudge_rules.trigger` | `step` (huni adımında takılı) · `review_waiting` · `inactive` · `trial_ending` · `invite_expiring` · `training_none` · `training_draft` |
| `nudge_rules.feature_flag` (`20261123100000`, uygulandı) | boş (bayraksız) · `parent_training` (`training_none`, `training_draft`: ebeveyn eğitimi bayrağı kapalı kişiye gitmez) |
| Huni adım anahtarları (`admin_funnel`; uygulandı 22 Kasım 2026, `20261120220000`) | Moyo: `store_impression`, `store_page_view`, `store_download`, `signup`, `email_verified`, `child_added`, `game_linked`, `first_routine`, `first_done`, `first_approved`, `active_d7`, `paid`, `renewed` (`paid`, `renewed` yalnız ödeme kısıtı `billing.enforce` açıkken) · Moyo Mercek: `store_*`, `signup`, `survey_done`, `first_invite`, `family_linked`, `first_suggestion`, `active_w2`, `paid`, `renewed`. `migrations/20261208120000_funnel_free_plans.sql` (kullanıcı kararı 8 Aralık 2026, uygulandı 8 Aralık 2026): `trial_end` iki üründe, `first_training` Mercek'te kalktı |
| Kıyas anahtarları (`kpi_benchmarks.key`) | `store_tap_through`, `store_page_conversion`, `download_to_signup`, `signup_to_activation`, `signup_to_paid` (yalnız Moyo Mercek; 8 Aralık 2026'dan beri, `trial_to_paid`'in yerine), `monthly_churn`, `monthly_renewal_m1`, `annual_renewal`, `annual_share`, `refund_rate`, `billing_issue_rate`, `d1_retention`, `d7_retention`, `d30_retention`; `better` `high` / `low` |
| `push_tokens.app` | `parent` / `child` / `clinic` |
| `push_tokens.platform` | `ios` / `android` / `web` |
| Push gönderilen anahtar biçimi | Apple cihaz anahtarı (onaltılık, `platform='ios'`) → `push-apns`; `ExponentPushToken[...]` → Expo |

---

## 9. Kategori, gün bölümü, davranış kaydı (uygulandı — `migrations/20261019140000_parent_features.sql`; 21 Ekim 2026 doğrulandı)

| Alan | Değerler | Etiket (ParentApp) |
|---|---|---|
| `saved_templates.category` (ve şablon kategorisi) | `home` / `mind` / `learn` / `health` / `focus` / `relation` (`self` → `health` taşındı) | Ev İşleri / Ruh Sağlığı / Öğrenme ve Eğitim / Sağlık ve Spor / Odak ve Öz Denetim / İlişki Kurma |
| Kategori → beceri (`tasks.skill`, 23 Ekim 2026) | `home`→`teamwork`, `mind`→`stamina`, `learn`→`knowledge`, `health`→`strength`, `focus`→`focus`, `relation`→`kindness` | Takım Çalışması / Dayanıklılık / Bilgi / Güç / Odak / Nezaket (`ekonomi.md` 5B) |
| Şablon yaş grubu | `K` (5 ve altı) / `A` (6–8) / `B` (9–12) / `C` (13 ve üstü) — oyunun yaş grubuyla aynı (§4) | ParentApp süzgeci; bir şablon birden çok grupta olabilir (`gorev_sablonlari.md`) |
| `tasks.day_part` | `morning` / `noon` / `evening` / `null` | Sabah / Öğlen / Akşam / Serbest (Anytime; ebeveyn ekranındaki adı 7 Aralık 2026'dan beri "Serbest", önceki "Herhangi"; Rutinler süzgecinde yalnız o gün böyle bir adım varken görünür) |
| `abc_events.day_part` | `morning` / `noon` / `evening` / `night` | Sabah / Öğlen / Akşam / Gece |
| `abc_events.occurred_at` | seçilen gün + gün bölümünün temsil saati: 08:00 / 13:00 / 19:00 / 22:00 (yerel) | — |
| Gün bölümü saat aralığı (eski kayıtlar ve hatırlatma saatinden öneri) | sabah 05–11, öğle 11–16, akşam 16–21, gece 21–05 | — |
| `abc_events.group_id` | aynı olay birden çok çocuğu ilgilendiriyorsa ortak kimlik (her çocuğa bir satır) | — |
| Storage kovası `abc` | ses: `<family_id>/<dosya>.m4a`; uzman yalnız rızalı çocuğun kaydına bağlı sesi okur | — |

---

## 10. Avatar ve ebeveyn rolü (21 Ekim 2026)

| Alan | Değer | Not |
|---|---|---|
| `children.avatar` | Okti çocuk kimliği (`okti_kiz_1..6`, `okti_erkek_1..6`, §6a; eski hayvan kimlikleri `flamingo`, `kedi` … geçerli kalır) **ya da** `photo:<storage yolu>` | Fotoğraf: kova `mail`, yol `<family_id>/avatars/<dosya>.jpg`. Aile (ebeveyn + çocuk cihazı) okuyabilir; **uzman okuyamaz**. Oyun ve ClinicApp `photo:` ile başlayan değeri tanımazsa varsayılan avatar göstermeli. |
| `families.created_by` | aileyi kuran ebeveyn | Aileden çıkarılamaz; başka ebeveynin profilini / aile sahibini değiştiren yetki yok. |
| `profiles.invited_by` | davet kodunu üreten ebeveyn | Öneri `20261021000000_family_roles.sql`; uygulamada gösterilmez. |

---

> **ParentApp penceresinin önerileri (22 Ekim 2026, uygulanmadı).** Bölüm numaraları `P` ile başlar.

## P11. Kod hataları (uygulandı 22 Ekim 2026 — `migrations/20261022100000_codes_15min.sql`)

Deneme sınırı ve hata gövdesi canlıda (`migrations/20261021300000_security_pentest.sql`). Bu öneri: bütün kodlar **15 dakika**,
nedenli ret, IP sınırı. Yanıt geriye uyumlu (`error` değişmedi):
`{"error":"invalid_code","reason":"expired|used|not_found","hint":"<reason>","message":"<metin>"}` + HTTP 400;
çok deneme `{"error":"too_many_attempts","hint":"too_many_attempts","message":…}` + HTTP 429.

| `reason` | Metin | Uygulama |
|---|---|---|
| `expired` | Kodun süresi doldu (kodlar 15 dakika geçerli). Yeni kod iste. | "Yeni kod iste" |
| `used` | Bu kod daha önce kullanıldı. Yeni kod iste. | Aynı |
| `not_found` | Kod bulunamadı. Harfleri kontrol et ya da yeni kod iste. | Yeniden yazdırır |

- Sınır: oturum 15 dakikada 10, IP 30 hatalı deneme. Süresi dolan kod 1 gün tabloda kalır.
- Kodlar: ikinci ebeveyn, çocuk girişi, uzman aile kodu (6 karakter), ekip kodu (8 karakter, `clinic_join_team`) hepsi 15 dakika.

## P12. Abonelik durumu (uygulandı 22 Ekim 2026 — `migrations/20261022110000_subscriptions.sql`)

| `family_access().state` | Anlam | Erişim |
|---|---|---|
| `pending` | Aileyi kuran ebeveyn e-postasını henüz doğrulamadı (deneme başlamadı) | Tam |
| `trial` | 14 günlük deneme sürüyor (`trial_ends_at`, `days_left`; 10 Kasım 2026'ya kadar 7 gün) | Tam |
| `premium` | Ücretli abonelik: `plan` = `monthly` / `yearly`; iptal edilse de `period_end`'e kadar | Tam |
| `clinic` | Ücretli plandaki (`small`/`business`/`custom`) bir kliniğe bağlı çocuğu var | Tam |
| `expired` | Deneme bitti, abonelik yok | `enforced` ise ücretsiz plan |

- `family_access().full`: kısıt uygulanacak mı (false yalnız `expired` + `enforced`).
- `app_config.billing`: `enforce` (şimdilik **false**: ödeme bağlanınca true), `trial_days` **14** (kullanıcı kararı 18 Kasım 2026; `migrations/20261118200000_parent_trial_14.sql`, uygulandı 19 Kasım 2026), `free_max_tasks` 3, `free_max_children` 1.
- Ücretsiz plan sınırı hatası: `hint = 'premium_required'` (uygulama üyelik ekranını açar).
- `family_subscriptions.status`: `active` / `grace` (ödeme sorunu, ek süre) / `canceled` (yenileme kapalı, dönem sonuna kadar premium) / `expired` / `refunded`. `billing`: `monthly` / `yearly`.
- Mağaza ürün kimlikleri: `parentapp.premium.monthly`, `parentapp.premium.yearly`.

## P13. Mesaj türleri (uygulandı 22 Ekim 2026 — `migrations/20261022120000_messages.sql`)

| `messages.kind` | Kim gönderir | İçerik |
|---|---|---|
| `text` | Ebeveyn (≤ 2000), çocuk (≤ 500) | `body` |
| `sticker` | Ebeveyn, çocuk | `body` = çıkartma anahtarı (aşağıda) |
| `image` | Yalnız ebeveyn | `media_path` = `<aile>/<dosya>` (kova `mail`) |
| `audio` | Yalnız ebeveyn | `media_path`, `duration_ms` |

Çıkartma anahtarları ve Türkçe etiketleri: `heart` Kalp, `star` Yıldız, `thumbs_up` Harika, `hug` Sarılma, `smile` Gülümseme,
`laugh` Kahkaha, `wow` Vay, `sad` Üzgün, `sleepy` Uykulu, `party` Kutlama, `thanks` Teşekkürler, `love_you` Seni seviyorum.
Görselleri her uygulama kendi çizer (anahtar ortak). `read_at`: karşı taraf okudu.

## P14. Güneş Taşı ve ödül (uygulandı 22 Ekim 2026 — `migrations/20261022130000_sun_stones_rewards.sql`)

| Alan | Değerler |
|---|---|
| `sun_stone_ledger.reason` | `task` (onay), `task_undo` (onay geri alındı), `reward` (ödül verildi/onaylandı), `penalty` (ebeveyn düştü), `adjust` (ileride) |
| `reward_requests.source` | `child` (oyunda istedi) / `parent` (ebeveyn doğrudan verdi) |
| `reward_requests.status` | `pending` (bekliyor) / `approved` (verildi, taş düştü) / `rejected` (olmadı) / `canceled` (çocuk vazgeçti) |
| Hata `hint` | `not_enough_stones`, `too_many_requests` (5 bekleyen istek), `premium_required` |
| Bildirim `kind` | `reward_request` (ebeveynlere), `reward_given`, `reward_decided`, `stones_deducted` (çocuğa; diğer ebeveyne bilgi) |
| `reward_request` bildiriminin `data` alanı | `{request_id, child_id}`; çocuğun **ilk** isteğinde (oyundan gelen hiçbir önceki isteği yokken; durum fark etmez) ayrıca `"first": true` ve başlık `İlk ödül talebi: <ad> bir ödül istiyor`. Sonraki isteklerde `first` yok. Yeni `kind` yok. Öneri `20261024100000_welcome_coins_first_reward`, uygulandı 24 Ekim 2026. |

## P15. Aile daveti, geçmiş aktarımı, takip planı (`migrations/20261026100000_family_invite_links.sql`, uygulandı 26 Ekim 2026)

| Alan | Değerler | Anlam |
|---|---|---|
| davet durumu (`clinic_invite_status`, `clinic_invites_list.status`) | `sent`, `opened`, `claimed`, `shared`, `expired`, `revoked`, `declined` | gönderildi · bağlantı açıldı · aile kayıt oldu/kodu girdi · çocuk paylaşıldı · 48 saat doldu (ya da kayıt olup 30 günde paylaşmadı) · uzman iptal etti · aile reddetti |
| bayrak `clinician_verification` | `false` (ilk sürüm) / `true` | belge incelemesi görünür mü (ClinicApp satırı + sayfası, ParentApp rozeti/etiketi, sunucu başvurusu ve `verified_as`) |
| `clinician_surveys.profession` | `psikolog`, `klinik_psikolog`, `pdr`, `ergoterapist`, `dil_konusma`, `ozel_egitim`, `cocuk_gelisimi`, `bcba`, `hekim`, `oyun_terapisti`, `sanat_terapisti`, `aile_danismani`, `okul_rehber`, `ogrenci`, `diger` | karşılama anketi mesleği (ilk dokuzu + `diger` doğrulama meslekleriyle aynı; Türkçe adlar `veri/uzman_anketi.json`) |
| `clinician_surveys.challenges` | `home_followthrough`, `home_data`, `unpaid_time`, `no_system`, `between_sessions`, `progress_report` | evde düzenli uygulama · evden gözlem bilgisi · seans dışı ücretsiz zaman · düzenli sistem yok · seanslar arası iletişim · ilerlemeyi ölçme/gösterme |
| `clinician_surveys.features` | `plan_templates`, `parent_logging`, `reward_routines`, `progress_report`, `report_export`, `parent_materials` | hazır şablonlar · ebeveynin telefondan kaydı · ödüllü rutin · ilerleme raporu · PDF rapor · aileye materyal |
| `clinician_surveys.intent` | `trial`, `family`, `team`, `org` | denemek · bir aileyi bağlamak · ekibe katılmak · klinikte tek düzen (yalnız klinik sahibine sorulur) |
| `clinician_verifications.status` | `pending`, `auto_rejected`, `approved`, `rejected`, `withdrawn`, `suspended` | incelemede · ön kontrol geri çevirdi · belgesi incelendi · reddedildi · yerine yenisi geldi · askıya alındı |
| `clinician_verifications.profession` / `clinicians.verified_profession` | `psikolog`, `klinik_psikolog`, `pdr`, `ergoterapist`, `dil_konusma`, `ozel_egitim`, `cocuk_gelisimi`, `bcba`, `hekim`, `diger` | Türkçe ad `clinician_profession_label()`; eşleme `veri/uzman_meslekleri.json` |
| onay metni sürümleri | `uzman-paylasim-v2` (`clinic_links.consent_version`; v2 24 Aralık 2026, parent-app#122: "Paylaşılır" listesinde ses kaydı; eski onaylar `uzman-paylasim-v1` kalır), `uzman-paylasim-v4` (parent-app PR 164, 28 Aralık 2026: daraltılmış, takip planı ve dersler listeden çıktı), `uzman-paylasim-v5` (parent-app PR 157: v4 + `hukuk/30` 1.1'deki "Moyo ekibi" maddesi; tanışma yanıtlarını kapsamaz). Bundan sonraki onaylar PR 164 yayımlanınca v4, PR 157 yayımlanınca v5 adıyla alınır; v1 ve v2 onayları geçerli kalır, yeniden onay istenmez. `uzman-paylasim-v3` ayrılmış, kullanılmıyor (sunucuda `intake_for_clinician` koşulunun beklediği ad; hiçbir uygulama yazmaz). `uzman-gecis-v2` (`clinic_link_history.consent_version`; 28 Aralık 2026, daraltılmış: aile programı ve uygulama kayıtları çıktı; eski onaylar `uzman-gecis-v1` kalır, yeniden onay istenmez), `tanisma-yanitlari-v1` (`intake_consents.text_version`; metin `hukuk/30` bölüm 3) | metin değişince sürüm adı artar (`hukuk_notlari.md`) |
| `clinic_invites.channel` | `whatsapp`, `email`, `sms`, `copy`, `other` | uzmanın paylaşım yolu (istatistik); sistem e-postası da `email` yazar (ayrımı `email_status`) |
| `clinic_invites.email_status` | `sending`, `sent`, `failed` / boş | sistem e-postası: gönderiliyor · gönderildi · gönderilemedi · hiç gönderilmedi (`20261027000000`, uygulandı) |
| `invite-email` yanıtı (`reason`) | `not_configured`, `not_found`, `no_email`, `closed`, `expired`, `no_access`, `limit_invite`, `too_soon`, `limit_day`, `send_failed` (+ `detail`, ör. `EAUTH`) | e-posta ayarı yok · davet yok/yetki yok · davette e-posta yok · aile bağladı/iptal/ret/kullanıldı · süresi doldu · üyelik etkin değil · davet başına 3 · 60 sn dolmadı · günde 30 davet · gönderilemedi (SMTP kullanıcı/uygulama şifresi hatalıysa `EAUTH`) |
| `clinic_invites.child_age_group` | `K`, `A`, `B`, `C` | 5 ve altı · 6–8 · 9–12 · 13 ve üstü (şablon yaş grupları). Davetle oluşan çocukta `age_band`: doğum günü varsa boş (otomatik), yoksa bu grup aynen (§4; 26 Ekim denetiminde K→A, C→B çevirisi kaldırıldı) |
| davet ret nedeni (`reason`) | `not_found`, `expired`, `used`, `accepted`, `declined`, `revoked`, `too_many_attempts` (hint) | bulunamadı · süresi doldu (3 gün / bağlandıktan 30 gün) · başka ailede kullanıldı · bu daveti zaten kabul ettin · bu daveti kapattın · uzman iptal etti · çok fazla hatalı deneme (`20261026300000`) |
| `invite-info` durumu | `open`, `used`, `expired`, `revoked`, `not_found` | açılış sayfası |
| `clinic_goals.measure` | `yesno`, `percent`, `frequency`, `duration`, `level` | evet-hayır (gün) · yüzde · sıklık · süre (dk) · düzey (yalnız GAS) |
| `clinic_goals.status` | `active`, `achieved`, `paused` | sürüyor · ulaşıldı · ara verildi |
| `clinic_goals.shared` | `true` / `false` | aile görür / yalnız klinik (eski hedefler `false`); aile, uzman "Planı aileye gönder" deyince görür (`pub`, `20261026300000`) |
| `care_modules.status` | `planned`, `active`, `done` | planlandı (aile görmez) · etkin · tamamlandı |
| `care_module_logs.barrier` | `no_time`, `forgot`, `child_resisted`, `unsure` | vakit yoktu · unuttum · çocuk direndi · nasıl yapacağımı bilemedim |
| `care_module_logs.difficulty` | 1–5 (boş olabilir) | ebeveynin "ne kadar zorlandım" öz bildirimi; puan değildir |
| hedef alanı (`clinic_goals.domain`, katalog) | `routine`, `attention`, `rules`, `emotion`, `social`, `sleep`, `school` | `veri/takip_sablonlari.json` `domains` (ekranda Türkçe adı) |

## P16. Tanışma soruları (`migrations/20261027120000_parent_setup_intake.sql`, uygulandı 27 Ekim 2026)

Türkçe soru ve seçenek adları, sırası ve sağlık/çoklu seçim bilgisi: `veri/tanisma_sorulari.json` (ParentApp `src/data/intake.ts`'ten `tools/intake_json.sh` ile üretilir; yönetim paneli bunu kullanır).

`intake_answers.question_key` ve seçenek anahtarları (`answer` = seçenek anahtarları dizisi; tek seçimde tek eleman). Soru metinleri ParentApp'te (`parent-app/src/data/intake.ts`), sürüm `v1`.

| Anahtar | Kime | Tür | Seçenekler |
|---|---|---|---|
| `main_goal` | ebeveyn | tek | `motivation`, `structure`, `behavior`, `executive`, `relationship`, `my_stress` |
| `other_goals` | ebeveyn | çoklu | aynı + `other`; `main_goal`'da seçilen seçenek burada gösterilmez (yanıtlar ayrık: ana hedef + diğerleri) |
| `heard_from` | ebeveyn | tek | `expert`, `friend_family`, `social_ad`, `google`, `app_store`, `tiktok`, `other` |
| `task_conflict_freq`, `reminder_freq`, `prompt_conflict_freq` | ebeveyn | tek | `every_day`, `most_days`, `some_days`, `never` |
| `relate_reminding`, `relate_rewards_fade`, `relate_no_energy` | ebeveyn | tek | `yes`, `no` |
| `child_routine` | çocuk | tek | `yes`, `struggle`, `not_really` |
| ~~`child_diagnosis`~~, ~~`child_medication`~~ (14 Kasım 2026'da kalktı; sunucu yazmaz, eski yanıtlar silinir) | çocuk | | |
| `child_therapists` | çocuk | çoklu | `behavior`, `speech_ot`, `psych`, `other`, `none` |
| `child_organizing`, `child_effort_avoid`, `child_waiting`, `child_rules_argue`, `child_tantrums`, `child_feelings`, `child_worry`, `child_transitions` | çocuk | tek | `every_day`, `most_days`, `some_days`, `never` (geçen hafta) |
| `child_goals` | çocuk | çoklu | `chores`, `focus`, `impulses`, `bedtime`, `siblings`, `emotions`, `other` |
| `child_interests` | çocuk | çoklu | `sports`, `books`, `games_tech`, `arts`, `music_dance`, `animals_nature`, `other` |
| `child_motivators` | çocuk | çoklu | `screen_time`, `allowance`, `family_activity`, `friends_time`, `treats`, `other` |

Tanışma sorularında sağlık sorusu yok (14 Kasım 2026; önce tanı ve ilaç soruları `saglik-yanit-v1` rızasıyla isteğe bağlıydı). Yeni iki madde (kullanıcı kararı): `child_waiting` "yerinde durmakta ya da sırasını beklemekte zorlandı", `child_transitions` "plan değişince ya da bir işten ötekine geçerken zorlandı". Hiçbir yanıt tanı, zekâ ya da dikkat puanı değildir; ebeveynin beyanıdır.

### P16.1 Çocuk profili (`cocuk-profili-v1`; `migrations/20261224190000_child_intake_profile.sql`, uygulandı 25 Aralık 2026)

Tanışma yanıtlarından her çocuk için okunabilir tek kayıt (Oguz, 24 Aralık 2026). Yanıtlar `intake_answers`'ta durur, profil her okumada oradan üretilir; ikinci kopya yoktur. İki ebeveyn aynı soruyu yanıtladıysa en yenisi geçerlidir. `heard_from` profile girmez.

| Alan | Kaynak soru | Anlamı |
|---|---|---|
| `routine` | `child_routine` | günlük düzen: `yes`, `struggle`, `not_really` |
| `goals`, `interests`, `motivators` | `child_goals`, `child_interests`, `child_motivators` | seçenek anahtarları dizisi |
| `works_with` | `child_therapists` | çalıştığı uzman türleri (`none` = yok) |
| `frequency.<konu>` | sekiz "Geçen hafta…" sorusu (`organizing`, `effort_avoid`, `waiting`, `rules_argue`, `tantrums`, `feelings`, `worry`, `transitions`) | `value` (seçenek) + `level`: `never` 0, `some_days` 1, `most_days` 2, `every_day` 3 |
| `often` | aynı sekiz soru | düzeyi 2 ve üstü olan konular, sıktan seyreğe |
| `family` | `main_goal`, `other_goals`, `*_freq`, `relate_*` | aile yanıtları (uzmana verilmez) |
| `answered`, `updated_at`, `answered_at` | hepsi | kaç çocuk sorusu yanıtlandı (13 soru), son yanıt, soru başına zaman |

Yanıtlanmayan soru `null` ya da alan yok demektir; "sorun yok" diye okunmaz. Toplam puan, tarama sonucu ya da tanı üretilmez. Türkçe adlar `veri/tanisma_sorulari.json`.

| Bayrak | Varsayılan | Açar |
|---|---|---|
| `intake_recommendations` | kapalı | `child_recommendation_profile` veri döndürür |
| `intake_for_clinician` | kapalı | `clinic_child_profile` veri döndürür; ayrıca `uzman-paylasim-v3` onayı ister (v3 = tanışma yanıtlarını kapsayan onay için ayrılmış ad, metni yok; hiçbir uygulama bu adı yazmaz, v1, v2, v4 ve v5 kapsamaz; yanıtlar uzmana kapalı kalır. Tanışma yanıtları uzmana açılacaksa önce yeni onay metni ve yeni ad (v6) gelir, sunucu koşulu o adla değişir; 28 Aralık 2026) |
| `intake_sensitive_consent` | kapalı | izin ekranı (`akislar.md` 36) ve kuralı: dokuz soru (`child_therapists` + sekiz sıklık) yalnız ebeveynin o çocuk için geçerli izniyle (`intake_consents`) tutulur; izinsiz eski yanıt profile girmez. Yeni Moyo sürümü testçilere ulaşınca ve yasal metin yayımlanınca açılır |

**Bugünkü öneriler değişmez:** `main_goal`, `other_goals`, `child_goals`, `child_routine` eskisi gibi doğrudan okunur (parent-app `src/lib/plan.ts`). İki bayrağı açma kararı 21 Ocak 2027'de Oguz'a hatırlatılır; ondan önce yasal metinler (aydınlatma, uzman için rıza listesi) güncellenir.

## P17. Yasal metinler ve KVKK başvuruları (`migrations/20261027200000_legal.sql`, uygulandı 27 Ekim 2026)

| Alan | Değerler | Anlam |
|---|---|---|
| `legal_documents.key` | `gizlilik`, `aydinlatma-ebeveyn`, `aydinlatma-cocuk`, `aydinlatma-uzman`, `kosullar-parentapp`, `kosullar-gameapp`, `sozlesme-uzman`, `veri-isleme-eki`, `acik-riza-metinleri`, `cerez-clinicapp-web`, `alt-isleyenler`, `kvkk-basvuru` | kaynak `hukuk/` (dizin `hukuk/README.md`) |
| `legal_documents.version` | `v1`, `v2` … | yeni metin = yeni sürüm |
| `legal_documents.status` | `draft`, `published`, `retired` | taslak · yayında · eski |
| `legal_documents.apps` / `legal_acceptances.app` | `parent`, `child`, `clinic`, `web` (onayda web yok) | `child` = GameApp metni, veli onaylar |
| `kvkk_requests.kind` | `info`, `access`, `correct`, `delete`, `object`, `third_parties`, `damages`, `other` | md. 11 hakları: bilgi · erişim/kopya · düzeltme · silme · itiraz · aktarılan kişiler · zarar giderimi · diğer |
| `kvkk_requests.status` | `received`, `in_progress`, `answered`, `rejected` | alındı · işlemde · yanıtlandı · reddedildi |
| `kvkk_requests.channel` | `app`, `email`, `written`, `kep` | uygulama · e-posta · yazılı · KEP |
| bildirim `kind` | `kvkk_answered` | başvuru kapandı (yanıt e-postada) |

## Aile davet et (önce misafir kartı) ve telefon doğrulaması (28 Ekim, 3 Kasım 2026; `akislar.md` 19)

| Ad | Değerler | Not |
|---|---|---|
| Aile davet kodu | 8 karakter, `A–Z` ve `2–9` (`^[A-Z2-9]{8}$`); ekranda `ABCD EFGH` | Uzman/eş kodu 6 karakter: "Kod gir" kutusu uzunluktan ayırt eder |
| Kod süresi | oluşturulunca 60 gün geçerli; kullanan ailenin denemesi **21 gün** (14 + 7; `families.trial_days = 21`; 18 Kasım 2026 kararı, önce 7 + 7 = 14; 3 Kasım 2026'dan önce 30) | Varsayılan deneme 14 gün (`app_config.billing.trial_days`; 18 Kasım 2026'ya kadar 7) |
| Davet ödülü | davet edilen aile mağazadan ilk kez ücretli aboneliğe geçince davet edene **30 gün**; son 365 günde en çok **12** | `referral_rewards.status`: `applied` (süre uzadı, `families.bonus_until`) · `code_pending` (davet eden App Store'dan ödüyor; Apple teklif kodu bekliyor) · `code_sent` (kod gönderildi; havuzdan kendiliğinden ya da panelden elle, `offer_code_pool` ürün `monthly` / `yearly`, en az 14 gün kalan kod) · `capped` (yıllık sınır) |
| `redeem_guest_pass` hataları | `not_found`, `used`, `expired`, `own`, `already`, `premium`, `not_new` (deneme başlayalı varsayılan süreden, 14 günden fazla olmuş; önce 7), `too_many_attempts` | ParentApp metinleri `src/lib/guestPass.ts` |
| Özellik bayrağı `parent_sms_verify` | varsayılan **kapalı** | Açıkken ParentApp uzman bağlandıktan sonra "Telefon numaranı ekle" (SMS kodu) adımını gösterir; "Şimdilik geç" her zaman var. Açmadan önce: SMS sağlayıcısı + aydınlatma metni (hukuk_notlari J) |


## P18. Seans (`migrations/20261105100000_sessions.sql`, uygulandı 5 Kasım 2026; `akislar.md` 20)

| Alan | Değerler | Türkçe |
|---|---|---|
| `clinic_sessions.status` | `planned`, `done`, `no_show`, `late_cancel`, `cancelled`, `postponed`, `offered` | Planlandı, Yapıldı, **Yapılmadı** (`no_show`; kullanıcı kararı 23 Kasım 2026, önce "Gelmedi"; anahtar değişmedi), Geç iptal, İptal, Ertelendi, Teklif edildi (bekleme listesindeki aileye) |
| `clinic_sessions.kind` | `individual`, `family`, `parent`, `group`, `intake`, `other` | Bireysel seans, Aile görüşmesi, Ebeveyn görüşmesi, Grup seansı, İlk görüşme, Diğer (danışansız blokta ör. toplantı) |
| `clinic_sessions.mode` | `in_person`, `online`, `home` | Yüz yüze, Online, Ev ziyareti |
| `clinic_sessions.family_response` | `ok`, `unavailable` | Geleceğiz, Uygun değil |
| `clinic_sessions.booked_by` | `clinic`, `family` | uzman açtı, aile uygun saatten aldı |
| `clinic_waitlist.status` | `waiting`, `offered`, `booked`, `removed` | Bekliyor, Teklif gönderildi, Randevu aldı, Listeden çıktı |
| Bildirim (ebeveyn, `app='parent'`) | `session_scheduled`, `session_changed`, `session_cancelled`, `session_offer`; `20261201100000` (uygulandı 1 Aralık 2026): `session_change_kept` (uzman eski saati korudu), `session_change_expired` (önerine 48 saatte yanıt gelmedi, eski saat geçerli), `session_note` (uzman seans notu bıraktı; not metni bildirimde yok) | `data.session_id`; dokununca Uzmanım › Randevular |
| Bildirim (uzman, `app='clinic'`) | `session_family_response`, `session_booked`, `session_offer_answered`; `20261201100000` (uygulandı 1 Aralık 2026): `session_change_requested` (aile yeni saat öneriyor; metinde günler ve ailenin notu), `session_family_cancelled` (aile iptal etti) | `data.session_id`, `data.link_id`; dokununca Takvim'de o seans |
| `clinic_sessions.cancelled_by` (`20261201100000`) | `clinic`, `family`, boş | iptal eden: uzman (iptal, geç iptal, ertele, öneriye "iptal" yanıtı) · aile ("İptal / değiştir" › iptal); boş = eski kayıt ya da paylaşım bittiği için sistem. Mercek'te aile iptali "Aile iptal etti" diye ayrı görünür |
| `clinic_session_requests.status` (`20261201100000`) | `pending`, `accepted`, `rescheduled`, `kept`, `cancelled`, `withdrawn`, `expired`, `superseded` | Yanıt bekliyor · Kabul edildi (ailenin günlerinden birinde) · Uzman başka saat verdi · Eski saat kaldı · Uzman seansı iptal etti · Aile geri aldı (ya da seansı iptal etti) · Yanıt gelmedi, düştü (48 saat ya da seans saati) · Seans başka yoldan değişti (uzman takvimden taşıdı / iptal etti, paylaşım bitti) |
| `clinic_session_requests.options[].part` | `morning`, `afternoon`, `evening` | Sabah, Öğleden sonra, Akşam (ya da `time` `HH:MM`; ikisinden tam olarak biri) |
| `clinic_sessions.fee` (`20261123100000`, uygulandı) | `numeric(10,2)`, boş ya da 0–1.000.000 TL | Seans ücreti (uzman elle yazar; aile yalnız aileye gösterilen randevuda `family_sessions` ile görür, `20261123200000`, uygulandı; `veritabani.md` 40.1) |
| Hatalar | `session_not_found`, `session_not_started`, `session_has_record`, `session_closed`, `slot_not_available`, `too_many_bookings`, `offer_expired`, `offer_not_found`, `link_not_visible`, `link_not_active`, `only_owner`, `only_owner_assigns`, `room_not_in_clinic`, `package_link_mismatch`, `calendar_url_not_allowed`, `too_many_sources`; `fee_invalid` (`20261123100000` (uygulandı): ücret sayı değil, eksi, ikiden çok ondalık ya da 1.000.000 üstü); `20261201100000`: `session_in_past` (geçmiş zamana seans açılmaz / taşınmaz), `bad_options`, `request_too_late` (seansa 3 saatten az), `request_pending`, `too_many_requests` (seans başına 24 saatte 3 öneri), `request_not_found`, `request_not_pending`, `request_expired`, `option_mismatch` (kabul ailenin önerdiği bir günde olmalı), `bad_action`, `session_not_visible_to_family`, `note_too_long` | uygulama metinleri `clinic-app/src/lib/sessions.ts` ve ParentApp'te |

## P19. Çalışma alanları (`migrations/20261105090000_workspaces.sql`, uygulandı 5 Kasım 2026; `akislar.md` 21)

| Alan | Değerler | Türkçe |
|---|---|---|
| `clinic_members.role` | `owner`, `member` | Klinik sahibi, Ekip üyesi (alana göre) |
| `clinic_members.status` | `active`, `left` | Ekipte, Ayrıldı |
| `clinic_member_requests.status` | `pending`, `accepted`, `declined`, `cancelled` | Bekliyor (7 gün), Kabul edildi, Reddedildi, Geri çekildi |
| Bildirim (app `clinic`) | `team_request` (uzmana), `team_joined`, `team_request_declined`, `team_left` (sahibe), `team_removed` (uzmana) | "<Klinik> seni ekibine eklemek istiyor", "… ekibe katıldı", "… kabul etmedi", "… ekipten ayrıldı", "<Klinik> ekibinden çıkarıldın" |
| İstek başlığı | `x-clinic-id: <clinic uuid>` | ClinicApp'in seçili alanı (yalnız REST; Edge Function'larda yalnız `clinic-billing`) |
| Kişisel uzman kodu | 8 karakter (`random_code` alfabesi), süresiz, yenilenebilir | Ayarlar › Kişisel kodun |

## P20. Ebeveyn eğitimi (`migrations/20261105200000_parent_lessons.sql`, uygulandı 5 Kasım 2026; `akislar.md` 22; **lansmanda kapalı**, bayrak `parent_training`: işlevler `feature_off` ipucuyla reddeder, `veritabani.md` 41)

| Alan | Değerler | Türkçe |
|---|---|---|
| `parent_lessons.status` | `draft`, `published`, `retired` | Taslak (görünmez), Yayında, Kaldırıldı (yeni başlanmaz; öğrenilmişlerde adı görünür) |
| `parent_lesson_progress.status` | `current`, `learned`, `paused` | Bu haftanın becerisi, Öğrendiğin beceri, Ara verildi (uygulanmadan bırakıldı; kütüphanede kalır) |
| `parent_lesson_assignments.status` | `active`, `withdrawn` | Uzmanının önerisi, Geri çekildi |
| `parent_stone_ledger.reason` | + `lesson`, `lesson_undo` | Ders uygulaması, Ders uygulaması geri alındı |
| Bildirim (ebeveyn, `app='parent'`) | `lesson_assigned` | "Uzmanın sana bir ders önerdi" · "<ders> · Gelişim › Ben bölümünde."; `data.assignment_id`, `data.lesson_key`, `data.link_id`; dokununca Gelişim › Ben |
| Hatalar (ipucu) | `lesson_not_found`, `lesson_not_started`, `date_range`, `link_not_visible`, `link_not_active`, `assignment_not_found` | |
| Arayüz sözcükleri | "Bu haftanın becerisi", "Bu hafta dene", "Bugün uyguladım", "bu hafta n/5 gün", "Öğrendiğin beceriler", "Uzmanının önerisi", "Yakında" | seri, puan, "kaçırdın", "takip/izleme/kontrol" yok |

## P21. Ebeveyn eğitimi (`migrations/20261110100000_parent_trainings.sql`, uygulandı 9 Kasım 2026; `akislar.md` 23; **lansmanda kapalı**, bayrak `parent_training`: bildirimleri yazılmaz, tablolar istemciye kapalı, işlevler boş döner ya da reddeder, `veritabani.md` 41)

| Alan | Değerler | Ekranda |
|---|---|---|
| `parent_trainings.status` | `draft`, `active`, `mastered` | Taslak (aile görmez, sarı), Etkin (yeşil), Ustalaştı (mor) |
| `parent_training_tasks.measure` | `frequency`, `accuracy`, `duration`, `none` | Sıklık, Doğruluk (başarılı / toplam deneme), Süre (dk), Ölçüm yok (yalnız düşünce) |
| `parent_training_todos.rating` | 1–5 | Ebeveyn: Çok kötü … Harika · Uzman: Çok kötü geçti, Daha iyi olabilirdi, Beklendiği gibi, Beklenenden iyi, Harika geçti |
| Kütüphane öğe türü (`veri/ebeveyn_egitimi_kutuphane.json`) | `reading`, `quiz`, `short` (ileride `video`, `pdf`) | Okuma, Çoktan seçmeli (ebeveyne "Test"), Açık uçlu |
| Bildirim (app `parent`) | `training_assigned`, `training_mastered`, `training_reminder` | "Uzmanından yeni bir eğitim", "Eğitimi tamamladın", "Uygulama görevlerin seni bekliyor" → Ben › Derslere devam et |
| Bildirim (app `clinic`) | `training_activity` | "Ebeveyn eğitimi: <eğitim>" → danışan › Ebeveyn Eğitimi |

## P22. Hedef davranışlar ve olaylar (`migrations/20261110110000_target_behaviors.sql`, uygulandı 9 Kasım 2026; `akislar.md` 24)

| Alan | Değerler | Ekranda |
|---|---|---|
| `clinic_target_behaviors.status` | `baselining`, `stable`, `improving`, `regressing`, `mastered` | Başlangıç ölçümü (gri), Durağan (mavi), İyileşiyor (yeşil), Geriliyor (turuncu), Ustalaştı (mor) |
| `clinic_target_behaviors.log_type` | `frequency`, `abc`, `duration` | Sıklık sayısı, ABC (öncül ve sonuç), Süre |
| `clinic_target_behaviors.log_types` (`20261123100000`, uygulandı) | 1–3 tekil değer, sabit sıra `frequency`, `abc`, `duration` | Kayıt türü çoklu seçim; `log_type` = ilk tür (`veritabani.md` 40.3) |
| `behavior_incidents.log_types` (`20261123100000`, uygulandı) | bildirim anındaki türler (diğer olayda boş) | Olay formu seçili her türün alanını ister: sayı, öncül + sonuç, süre |
| `behavior_incidents.response` | 1–5 | Çocuğun tepkisi: 1 Kötü … 5 Çok iyi |
| `behavior_incidents.behavior_id` | boş | "Diğer bildirilen olaylar" (davranışın adı `other_behavior`) |
| Bildirim (app `clinic`) | `behavior_incident` | "Yeni davranış olayı: <davranış>" → danışan › Davranışlar ve Olaylar |
| Bildirim (app `parent`; ÖNERİ 7 Aralık 2026, `migrations/20261207200000_target_behavior_notify.sql`, uygulandı 8 Aralık 2026) | `target_behavior_added` | "Uzmanın <ad> için bir hedef davranış ekledi" (toplanınca "… n hedef davranış ekledi") · "Olay olduğunda Moyo'dan bildirebilirsin." → Moyo'da olay bildirme ekranı. `data` `{behavior_id, behavior_ids, link_id, count}`; `child_id` dolu; davranışın adı metinde yok |
| `clinic_target_behaviors.direction` (`migrations/20261202110000`, uygulandı 2 Aralık 2026; kullanıcı kararı 2 Aralık 2026) | `decrease` (varsayılan), `increase` | Azaltılacak davranış · Artırılacak davranış (raporda artış olumlu yazılır; `rapor.md` §2.4) |
| `clinic_behavior_phases.kind` (`migrations/20261202110000`) | `intervention` (varsayılan), `change` | Müdahale başladı · Değişiklik (grafikte kesikli dikey çizgi + etiket; `veritabani.md` 48) |
| `behavior_incidents.antecedent_choice`, `consequence_choice` (`migrations/20261202110000`) | uzmanın listesindeki metin ya da `Diğer`; boş | Olay formunda seçenek çipleri + "Diğer" (Diğer seçilince serbest metin) |
| `behavior_none_days` (`migrations/20261202110000`) | tekil (`behavior_id`, `day`) | "Bugün olmadı" (bugün ve son 7 gün; o gün olay bildirilirse kalkar) |
| Hata ipuçları (`migrations/20261202110000`) | `phase_behavior_fixed`, `phase_date_invalid`, `task_not_found`, `too_many_phases`, `options_invalid`; aile işlevlerinde `antecedent_choice_invalid`, `consequence_choice_invalid`, `incident_exists`, `date_out_of_range` | Uygulama Türkçe metne çevirir (`errorText`) |

## P23. Aileye gönderilen rapor (`migrations/20261123100000_mercek_updates.sql`, uygulandı 23 Kasım 2026, 23 Kasım 2026; `akislar.md` 27, `veritabani.md` 40.2)

| Alan | Değerler | Ekranda |
|---|---|---|
| `clinic_shared_reports.content.v` | `1`; `2` (`migrations/20261202100000_report_content_v2.sql`, uygulandı 2 Aralık 2026) | İçerik biçimi sürümü |
| Bölüm türü (`content.sections[].type`) | `text`, `kv`, `table`, `list`; v2'de ayrıca `series`, `bars`, `dumbbell` | Metin, etiket–değer satırları, tablo, madde listesi; haftalık çizgi, pay çubukları, ilk → son dönem (dambıl) |
| `series.unit` · `series.direction` (v2) | `olay`, `dk`, `%` · `down_good`, `up_good` | Eksen birimi · hangi yön olumlu (Moyo renk vermez, yalnız okur) |
| `series.lines[].kind` · `style` (v2) | `frequency`, `abc`, `duration`, `rate` · `solid`, `dash`, `dot` | Kayıt türü rengi ve şekli (`rapor.md` §2.5; `rate` nötr) · rutin çizgi deseni |
| `clinic_shared_reports.seen_at` | boş / zaman | Moyo'da açılmadı / ilk açılış (Moyo Mercek listesinde "Açıldı"; paylaşım bittikten sonraki açılış gösterilmez) |
| Bildirim (app `parent`) | `report_shared` | "Uzmanınızdan yeni rapor" → Moyo'da rapor sayfası (`data.report_id`) |
| Hatalar (`hint`) | `no_access`, `link_not_visible`, `title_invalid`, `period_invalid`, `content_invalid` (`detail`: alan), `content_too_large`, `too_many_reports`, `report_not_found` | İleti Türkçe; uygulama gösterebilir |

## P24. Ücretsiz planlar (`migrations/20261201120000_free_plans.sql`, 1 Aralık 2026; **uygulandı 7 Aralık 2026**; `akislar.md` 5.8a)

| Alan | Değerler | Türkçe |
|---|---|---|
| `clinics.plan` | + `free` (yeni kliniklerin varsayılanı; önce `trial`) | Ücretsiz plan |
| `clinician_me().status` | `trial` (7 Aralık 2026'dan beri yalnız panelden verilen süreli sınırsız erişim; deneme yok), `active`, + `free`, `expired` (yalnız elle kapatılan `inactive` klinik) | Sınırsız erişim (süreli) · Pro / Klinik · Ücretsiz · Kapalı |
| `clinician_me().tier`, `clinician_workspaces()[].tier`, `clinic_plan_status().tier` | `free`, `premium` | Ücretsiz plan, ücretli paket (görünen ad Pro ya da Klinik; 1 Aralık 2026 kararı) |
| `clinic_billing_state()` (yönetim) | `paid`, `manual`, `trial`, + `free`, `expired` | — |
| Hatalar | `family_limit` (hint `premium_required`: ücretsiz planda 3 aile varken aile daveti) · `referral_off` (hint; ileti "Aile davet programı şu an kapalı") | Mercek üyelik ekranını açar · Moyo davet ekranını göstermez |
| Ayarlar | `app_config.clinic_free.max_families` = 3 (7 Aralık 2026; önceki 5) · `app_config.billing.referral` = false · `billing.enforce` = false (değişmedi) | — |
| Bayrak | `parent_paywall` (yoksa kapalı) | Moyo üyelik ve kilitleri gizli |

## P25. Uygulama hata kaydı (`migrations/20261225160000_app_errors.sql`, uygulandı 25 Aralık 2026; `akislar.md` 9.1)

| Ne | Değer | Anlamı |
|---|---|---|
| `kind` | `screen` / `uncaught` / `server` | Ekran bozuldu / Yakalanmamış hata / Sunucu çağrısı |
| `cls` (uygulama) | `Error`, `TypeError`, `RangeError`, `ReferenceError`, `SyntaxError`, `URIError`, `EvalError`, `AggregateError`, `Invariant`, `NotFoundError`, `QuotaExceededError`, `SecurityError`, `ChunkLoadError`, `other` | Hata sınıfı; React'in "Invariant Violation"ı `Invariant` |
| `cls` (sunucu) | `timeout`, `permission`, `missing`, `invalid`, `rate_limit`, `server`, `other` | Zaman aşımı, yetki, işlev ya da tablo yok, geçersiz veri, çok sık istek, sunucu hatası, başka |
| durum | `new` / `back` / `spike` / `known` / `seen` | Yeni / Yeni sürümde yine görüldü / Arttı / Bilinen / Bakıldı |
| Bayrak | `app_errors` (kapalı); kilit `app_config.app_errors.legal_ready` | Metin yayımlanmadan açılamaz |
