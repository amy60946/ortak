# Rapor tanımı: Davranış trendi (R1) ve Seans öncesi hazırlık (R2)

Durum: kabul edildi, 1 Aralık 2026 (kullanıcı: Karar 0 = S1, 1–13 sayfadaki öneriler; "S1 formatında geliştir ve TestFlight'a koy"). Açık sorular §10'da; yanıtlanmayanlarda öneri geçerlidir. Uygulayan: Moyo Mercek penceresi (iki rapor, PDF, aileye gönderim); Moyo penceresi (aile görünümü, Aşama 1b ve 2); Oyun penceresi ("Yapamam" nedeni, Aşama 2).
Karar sayfası ve tam örnek (uydurma veri): https://claude.ai/artifact/Pa2k7oHWLEJyppGyhUqPtd. Bu dosyadaki şablonlar o sayfadaki örnek cümleleri üretir; bir sayı ya da cümle ikisinde farklıysa bu dosya geçerlidir.

Okuma: sayımlar ondan küçükse yazıyla ("biri, ikisi, üç hedef davranış"), öteki sayılar rakamla yazılır. Kurallar kodludur (R1–R15 kural kütüphanesi, Ö özet, H hazırlık, Y yazdırma). `{…}` yer tutucudur. "Aşama 1" bugünkü veriyle, ortak SQL değişikliği olmadan yapılır; "Aşama 1b" yalnız aileye gönderilen içeriğin biçimini genişletir, yeni veri toplamaz; "Aşama 2" yeni veri ister (§7).

---

## 1. Kapsam ve kararlar (kullanıcı, 1 Aralık 2026)

Karar 0 = S1 (iki rapor). 1–13 numaralı kararlarda karar sayfasındaki öneriler kabul edildi.

| # | Karar | Bu tanımda |
|---|---|---|
| 0 | S1: iki rapor | R1 Davranış trendi + R2 Seans öncesi hazırlık. Üçüncü rapor yok. |
| 1 | A → R2; B ve C → R1'in bölümleri | §3, §4 |
| 2 | R1'de dört bölüm | 1 Hedef davranışlar · 2 Rutin adımları · 3 Zaman dağılımı · 4 Strateji ve tepki. Başta yönetici özeti. Veri kiti (tetikleyici, sonuç, durum başına strateji) Aşama 2'de 4. bölümün altına gelir. |
| 3 | Pencere 12 hafta, uzman değiştirebilir | §2.1: seçenekler 4 · 8 · 12 · 16 · 26 hafta |
| 4 | Aileye grafikli sade sürüm (önce ortak, sonra Moyo) | Aşama 1: grafiksiz, içerik biçimi v1. Aşama 1b: v2 grafik bölümleri (§6.3). |
| 5 | Müdahale başlangıcını uzman işaretler; strateji listesi değişince sorulur | Aşama 2 (§7). Aşama 1'de dönem karşılaştırması ilk yarı / son yarı (R2a). |
| 6 | R2, Seans › Hazırlık'ın yerine geçer | Bugünkü `sessionCore.ts` `prepSummary` ekranının yerine (§4). |
| 7 | Tetikleyici ve sonuç: uzmanın kısa listesi, ebeveyn seçer, "Diğer" serbest | Aşama 2 |
| 8 | Bir strateji ya da durum için en az 5 olay | R11, R2 tablo kuralları |
| 9 | Puan yok; örüntü ve soru | §8 |
| 10 | Uzman metni kuralla; aile metni için yapay zekâ taslağı: bayrak arkasında, uzman onaylı, sayı denetimli, varsayılan kapalı | §3.7, §6.4. İlk sürümde sağlayıcı bağlantısı yok. |
| 11 | "Bugün olmadı" kaydı | Aşama 2 |
| 12 | Oyunda "Yapamam" nedeni sorulur (tek dokunuş, geçilebilir) | Aşama 2 (Oyun; sunucu hazır) |
| 13 | Kayıt türü renkleri: sıklık mavi ●, ABC turuncu ◆, süre mor ■ | §2.5 |

Yer:
- **R1**: danışan › Rapor (Planla grubu) › "Davranış trendi". Bugünkü "Ev rutini gözlem raporu" ve ilerleme notuyla ilişkisi açık soru (§10.1).
- **R2**: seans ayrıntısı › Hazırlık. Danışan › Seanslar'da sıradaki seanstan da açılır.
- Hesap Moyo Mercek'te, cihazda yapılır (bugünkü rapor gibi; `metrics.ts`). Aşama 1'de yeni sunucu işlevi yoktur.

---

## 2. Ortak kurallar

### 2.1 Zaman ve pencere

- Saat dilimi Europe/Istanbul (Mercek `trDay`). Gün, yerel takvim günüdür. `completions.date` oyunun yerel günüdür ve olduğu gibi alınır. `occurred_at`, `created_at`, `at`, `reviewed_at` yerel güne çevrilir.
- Hafta Pazartesi–Pazar (ISO).
- **R1 penceresi:**
  - Bitiş, dünden geriye ilk Pazar'dır (dün Pazar ise dün).
  - Başlangıç, bitişten N hafta önceki Pazartesi'dir. N = 12; uzman 4, 8, 12, 16 ya da 26 seçer.
  - Bugün ve yarım hafta sayılmaz. Mercek `windowStarts` dünü içeren yarım haftayı alır; trend raporu almaz, çünkü yarım hafta sayıyı düşük gösterir.
- **Verinin ilk haftası:** hedef davranışta `started_at` haftası, adımda `tasks.start_date` haftası. Ondan önceki haftalar "kayıt yok" sayılır, 0 değil: grafikte boş kalır, ortancaya girmez.
- **R2 penceresi (dönem):**
  - Dönem, son yapılan seansın günü (`clinic_sessions.status = 'done'`, aynı `link_id`, `starts_at` < şimdi) ile dün arasıdır; iki uç da dahil.
  - Seans yoksa son 14 gündür.
  - Dönem 7 günden kısaysa son 7 gün, 28 günden uzunsa son 28 gün alınır.
  - Karşılaştırma, hemen önceki eşit uzunluktaki dönemdir.
  - Örnek: seans 15 Mart, hazırlık 29 Mart. Dönem 15–28 Mart (14 gün), karşılaştırma 1–14 Mart.

### 2.2 Veri kaynakları (`sozlesme/veritabani.md` ile doğrulandı, 1 Aralık 2026)

| Ne | Tablo / işlev (bölüm) | Kullanılan alanlar | Not |
|---|---|---|---|
| Çocuk | `children` (1.1) | `name`, `birthday`, `age_band` | Raporda çocuğun Moyo'daki adı (Mercek kararı, 23 Kasım). Yaş doğum gününden; doğum günü yoksa yaş grubu. |
| Paylaşım | `clinic_links` (4), `clinic_link_visible` | `id`, `status = 'active'` | Uzman yalnız görebildiği etkin paylaşımı okur (`clinic_sees_child`). |
| Hedef davranış | `clinic_target_behaviors` (33, 40.3) | `id`, `title`, `strategies`, `status`, `parent_logging`, `log_types` (eski: `log_type`), `started_at`, `archived`, `created_at` | Arşivli davranış rapora girmez. |
| Bildirilen olay | `behavior_incidents` (33, 40.3) | `behavior_id`, `behavior_title`, `other_behavior`, `log_types`, `occurred_at`, `count`, `duration_min`, `antecedent`, `consequence`, `strategy`, `response` (1–5), `created_at` | Olay = bir satır. `antecedent` ve `consequence` Aşama 1'de serbest metindir; sayılmaz, rapora girmez. |
| Eski davranış kaydı | `abc_events` (26) | `occurred_at`, `day_part`, `created_at` | R1'de yalnız sayısı yazılır (bölüm 3 Ayrıntı); grafik ve kurallara girmez. |
| Rutin adımı | `tasks` (1.1, 21), `task_assignments` | `id`, `title`, `routine_id`, `routine_title`, `start_date`, `end_date`, `recurring`, `repeat_kind`, `repeat_days`, `reminder`, `requires_review` | Planlı gün `occursOn` ile (Mercek `metrics.ts`, sunucudaki `task_occurs_on` ile aynı). |
| Günün durumu | `completions` (1.1) | `task_id`, `child_id`, `date`, `status`, `reviewed_at`, `decline_reason` | `assigned` saklanmaz: kayıt yok = işaretlenmedi (`durumlar.md` D1). |
| Durum izi | `completion_events` (43) | `task_id`, `day`, `event`, `actor`, `old_status`, `new_status`, `decline_reason`, `at` | 1 Aralık 2026'dan beri; geçmiş doldurulmaz. Öncesinde iz yok. |
| Uzman önerisi | `clinic_task_suggestions` (4, 21) | `status`, `created_at`, `decided_at`, `task_id`, `routine_title` | Bekleyen öneri (R2 hatırlatıcı). |
| Seans | `clinic_sessions` (29), `clinic_session_records`, `clinic_session_requests` (44) | `starts_at`, `status`, `link_id` · `next_step`, `observation` · `status = 'pending'` | Seans işaretleri (R1), dönem ve hatırlatıcılar (R2). |
| Gönderilen rapor | `clinic_reports_sent` (40.2) | `created_at`, `seen_at` | R2 hatırlatıcı |
| Bayrak | `client_config('clinic')` (`admin.md`) | `flags` | Tanımsız bayrak kapalıdır. |

### 2.3 Ortak hesaplar

**Haftalık değer** (kayıt türüne göre):

| Kayıt türü (`log_types`) | Grafikteki haftalık değer | İkinci değer (Ayrıntı) |
|---|---|---|
| sıklık | Haftadaki olayların `count` toplamı (boş `count` = 1) | — |
| yalnız ABC | Haftadaki olay sayısı | — |
| süre | Haftadaki olayların `duration_min` ortancası (dakika) | Haftadaki olay sayısı |
| birden çok tür | Öncelik: sıklık > süre > ABC; öteki türün değeri Ayrıntı'da | — |

- Olay sayıları (zaman dağılımı, strateji, tepki) satır başınadır; `count` yalnız sıklık dizisinde kullanılır.
- **Rutin onay oranı** havuzlu hesaplanır: Σ onaylanan adım-gün ÷ Σ planlanan adım-gün.
  - Adım-gün, `occursOn(adım, gün)` doğru olan, çocuğa atanmış her adım ve gündür.
  - Onaylanan, o günün `completions.status = 'approved'` satırıdır. İncelemesiz adımda "Yaptım" doğrudan `approved` olur.
  - Haftalık oran aynı formülle hafta içinde hesaplanır. Dönem oranı haftalık oranların ortalaması değildir.
- **Ortanca:** sıralı dizinin ortası; çift sayıda iki ortadakinin ortalaması.
- **Seyir (Theil–Sen eğimi):** bütün hafta çiftlerinin eğimlerinin ortancası (birim/hafta).
- **Göreli değişim:** (sonra − önce) ÷ önce × 100. Yalnız R2'de ve önce ≥ 2 iken yazılır; küçük tabanda abartır.
- **Puan farkı:** oranlarda sonra − önce, yüzde puanı.
- **Yuvarlama:** yalnız yazarken yapılır, hesap yuvarlanmamış değerle.
  - Yüzde ve puan tam sayı (yarım yukarı).
  - Ortanca ve dakika 0,5 adımla ("13,5").
  - Eğim bir ondalık.
  - Ondalık ayırıcı virgül (`dec`), yüzde işareti önde ("%43").
- **Ebeveyn işlem günü:** yerel günde en az biri olan gün:
  - `behavior_incidents.created_at`
  - `abc_events.created_at`
  - `completions.reviewed_at`
  - `completion_events` satırı (`actor = 'parent'`, `at`)
  - Aşama 2'den sonra: `behavior_none_days.day` ("bugün olmadı"; işaretlenen gün sayılır, işaretin yapıldığı gün değil)
  Uygulamayı açmak sayılmaz; açılış kaydı yok.
- **Eksik kayıt haftası (R1 kuralı):** ebeveyn işlem günü 4'ten az olan hafta. Grafikte içi boş nokta, tabloda `*`. Aşama 2'de "bugün olmadı" da işlem günü sayılır; o zamana kadar sakin bir hafta da eksik görünebilir.

**En az veri:**

| Kural | En az |
|---|---|
| R2 (müdahale önce / sonra) | önce 3, sonra 5 hafta |
| R2a (ilk yarı / son yarı) | 6 hafta |
| R3 seyir | 6 hafta; 12'den az ise "(erken)" eki |
| R4 başlangıç aralığı | 8 hafta |
| R7 rutin seyri | 4 hafta (3 değişim) |
| R8 adım sınıfı | Her uçta en az 10 planlı gün |
| R9 geri alma | 4 haftada en az 2 olay |
| R10 zaman dağılımı | 30 gün ve 15 olay |
| R11 strateji payı | Satırda 5 olay; bölüm için strateji alanı dolu 10 olay |
| R12 tetikleyici (Aşama 2) | 10 olay; tetikleyici olayların en az %30'u ve en az 5 olay |
| R14 sonuç (Aşama 2) | Her dönemde 10 olay |
| R15 aynı gün eşleştirme (Aşama 2) | 10 olay, 20 planlı gün |

### 2.4 Yön ve olumluluk

- Hedef davranışta azalma olumludur.
  - Aşama 1 varsayımı: Mercek'te hedef davranış azaltılacak davranıştır.
  - **Yön alanı (kullanıcı kararı 2 Aralık 2026: "evet, varsayılan azalt"; `migrations/20261202110000_report_phase2.sql`, uygulandı 2 Aralık 2026):** `clinic_target_behaviors.direction` = `decrease` (varsayılan, var olan bütün hedef davranışlar) ya da `increase`. `increase`'te artış olumlu, azalma olumsuz yazılır; etiket metni aynı ("↑ Arttı · olumlu"). Sürede de aynı yön geçerli. Alan yoksa (eski sunucu) `decrease` sayılır.
- Sürede kısalma olumludur. Rutin ve adım onay oranında artış olumludur.
- Etiketler: "↓ Azaldı · olumlu", "↑ Arttı · olumsuz", "= Değişmedi", "az veri". Renk yalnız etiket zemininde: olumlu yeşil, olumsuz bej, değişmedi gri.
- **Eşikler:**
  - Sayıda fark en az 1 ve en az %20.
  - Sürede fark en az 1 dakika ve en az %20.
  - Oranda fark en az 5 puan.
  - Eşik altı "değişmedi" olur.

### 2.5 Grafik ve renk standardı

| Öge | Açık tema | Koyu tema | Şekil | Kullanım |
|---|---|---|---|---|
| Sıklık | `#0072B2` | `#56B4E9` | ● | Yalnız kayıt türü |
| ABC | `#B86E00` (yumuşak `#F3D9AE`) | `#F0A93A` (`#5A4220`) | ◆ | Yalnız kayıt türü (veri kitinde önce / sonra) |
| Süre | `#A8508A` | `#E39BCB` | ■ | Yalnız kayıt türü |
| Nötr çizgi / çubuk | `#4A4670` | `#C9C5E6` | — | Rutin, adım, strateji, pay |
| Vurgulu satır, eksen yazısı | `#16113A` | `#F2F1FA` | — | Durumun bütün olayları, son değer |
| Isı haritası | `#F1F1F6` · `#E1E0EB` · `#C9C7DA` · `#A9A6C2`; öne çıkan `#16113A` + kalın yazı | `#1E1A45` … `#4E4888`; öne çıkan `#F2F1FA` | — | Zaman dağılımı |

Kayıt türü renkleri Okabe–Ito paletindendir. Başka hiçbir kodlamada kullanılmaz ve her zaman şekil ile adla birlikte gösterilir.

- **Haftalık çizgi (hedef davranış):**
  - x ekseninde 1. hafta, müdahale haftası ve son hafta yazılır; y ekseninde 3 ızgara çizgisi.
  - Müdahale başlangıcı kesikli dikey çizgidir, üstünde uzmanın verdiği ad yazar.
  - Her dönemin ortancası yatay gri çizgidir.
  - Yapılan seans x ekseninde ▲ ile gösterilir.
  - Eksik kayıt haftası içi boş noktadır.
  - Başlangıç aralığı (R4) gri banttır; yalnız uzman görür.
  - Son değer etiketlidir.
- **Rutin çizgisi:** rutinler çizgi deseniyle ayrılır (düz, kesikli, noktalı), renkle değil; en çok 4 rutin. Pencere içinde eklenen ya da çıkarılan adım kesikli dikey çizgi ve "{adım} eklendi" yazısıyla gösterilir.
- **Dambıl:** adım başına ○ ilk 4 hafta → ● son 4 hafta, ölçek %0–100.
- **Pay çubuğu:** çubuk payı gösterir; kesikli dikey çizgi bütün olaylardaki payı.
- **Isı haritası:** 7 gün × 4 gün bölümü. Ton, hücre ortalamasına göre seçilir: < 0,5×, < 1×, < 1,5×, ≥ 1,5×.
- **Kullanılmayanlar:** radar, pasta, 3B, çift eksen, renkli risk ölçeği.
- **Erişilebilirlik:**
  - Her grafikte değerleri sayan `aria-label` bulunur.
  - Ayrıntı'daki haftalık değer tablosu grafiğin metin karşılığıdır.
  - Renk tek başına anlam taşımaz.

### 2.6 Sütun standardı (kullanıcı isteği, 1 Aralık 2026)

Raporda her yüzde ve sayı listesi başlıklı, hizalı sütunlarda gösterilir.
- Düzen: etiket | (çubuk) | değer sütunları.
- Yüzde kendi sütununda, olay sayısı ayrı sütunda durur.
- Sayılar sağa hizalıdır ve eşit genişlikli rakamla yazılır (`font-variant-numeric: tabular-nums`).
- Çubuk sütununun başında ölçek yazar: %0 · %50 · %100.

| Liste | Sütun başlıkları |
|---|---|
| Strateji ve tepki, durum başına strateji | Olumlu tepki payı · Olay |
| Tetikleyici (Aşama 2) | Olayların payı · Olay |
| Sonuç (Aşama 2) | Öncesi · Sonrası |
| Adım dambılı | İlk 4 hafta ○ · Son 4 hafta ● |
| Adım sayımları (Ayrıntı) | Onay / planlı · "Yapamam" · Ret, tekrar dene · Onay bekliyor · İşaretlenmedi · Geri aldı |
| Haftalık değer tablosu (Ayrıntı) | Hafta 1 … N; müdahale sütununda kesikli sol çizgi; eksik kayıt `*` |
| R2 durum tablosu | Ölçüm · Son {N} gün · Önceki {N} gün · Yön |

- **Tanım dipnotu:** her sütunlu listenin altında, kısaltmasız. Örnek: "**Olumlu tepki payı:** çocuğun tepkisinin 4 (iyi) ya da 5 (çok iyi) işaretlendiği olayların, o satırdaki olaylara oranı. **Olay:** stratejinin uygulandığı olay sayısı. Kesikli çizgi: bütün olaylarda olumlu tepki payı. —: 5 olaydan az, oran yazılmaz."
- **"—":** eşik altında oran yazılmaz; satır soluk gösterilir.
- **Metinde sayı dizisi yok.** "7, 8, 6 …" gibi diziler haftalık değer tablosunda durur.
- **Telefon (≤ 560 px):**
  - Değer sütunları yerinde kalır, çubuk alt satıra iner.
  - R2 tablosunda yön etiketi satırın altına iner.

### 2.7 Dil kuralları

- **Özne kayıttır.** Örnekler: "Haftalık olay sayısının ortancası …", "… kaydedildi". Çocuk hakkında hüküm kurulmaz.
- Her değerlendirme yönü ve olumlu ya da olumsuz olduğunu söyler.
- **Yasak:**
  - Neden-sonuç ve sonuç iddiası: "işe yaradı", "etkili", "düzeldi", "iyileşti", "başarı", "tedavi", "sayesinde", "çünkü".
  - Tanı ve kişilik: "tanı" ve tanı adları, "dikkat eksikliği", "dürtüsel", kişilik ya da zekâ sözcükleri.
  - Değer yüklü dil: "endişe verici".
  - Puan.
- Birliktelik "birlikte görüldü" diye yazılır. Hipotez "olası ortam olayı (hipotez)" ve "seansta sınayın" diye yazılır.
- **Aile metni:**
  - "siz" diliyle yazılır ve öneri içermez.
  - Olumsuz değişim "uzmanınız seansta sizinle konuşacak" diye bağlanır.
  - Ebeveyni suçlar gibi okunabilecek çözümleme yer almaz ("ardından ne oldu", sonuç payı).
- **Ad:** çocuğun Moyo'daki adı kullanılır. Ebeveyn adı yazılmaz. Uzman adı yalnız başlıkta yer alır.

---

## 3. Rapor 1 · Davranış trendi

Sıra:
1. Başlık
2. Kayıt yeterliliği (uzman)
3. Yönetici özeti
4. 1 Hedef davranışlar
5. 2 Rutin adımları
6. 3 Zaman dağılımı
7. 4 Strateji ve tepki
8. (Aşama 2) 4b Durum başına strateji
9. Uzman yorumu (uzman) ya da aile için yorum ve uzmanın notu (aile)
10. Alt bilgi
11. (yalnız baskıda) Ekler

Her bölüm aynı katmanlardan oluşur:
- Görünen kısım: ad, kayıt türü, yön etiketi, grafik, **Değerlendirme**, **Öneri**.
- Kapalı **Ayrıntı:** sayılar, tablo, n ve kaynak, en altta yöntem satırı (kural kodları).

Uzman ve aile görünümü aynı ekranda bir anahtarla değişir.

### 3.0 Başlık ve kayıt yeterliliği

- **Başlık:** "Davranış trendi" · çocuk adı ve yaşı · dönem ("4 Ocak – 28 Mart 2027, 12 hafta") · hazırlanma tarihi · uzman adı ve unvanı.
- **Kayıt yeterliliği** (yalnız uzman, rozetler):
  - "{n} olay, {k} hedef davranış"
  - "Ebeveyn {g} günün {i}'sinde işlem yaptı"
  - Uyarı rozetleri:
    - "Tetikleyici serbest metin" (Aşama 1'de her zaman)
    - "'Yapamam' nedeni boş" (pencerede `decline_reason` dolu "Yapamam" yoksa)
    - "Durum izi {tarih}'ten beri" (pencere 1 Aralık 2026'dan önce başlıyorsa)
    - "Haftaların yarısından çoğunda kayıt az" (eksik kayıt haftası ≥ N/2)

### 3.1 Yönetici özeti

Özet yalnız uzmanda görünür, kurallarla üretilir ve PDF'te tek başına okunur.
- **Madde sayısı:** 4–6. Ö1 ve Ö5 her zaman yazılır; Ö2–Ö4 veri varsa.
- **Sayı:** madde başına en çok bir anahtar sayı (yüzde ya da ortanca); sayımlar ("ikisi") sayılmaz. Özet yeni sayı üretmez; her sayı bölümünde de vardır.
- **Bağlantı:** her madde bölüm numarasını metin olarak taşır ("bölüm 1"). Ekranda bu metin bağlantıdır; kâğıtta bağlantı olmadan okunur.

| Kod | Madde | Koşul ve seçim | Şablon |
|---|---|---|---|
| Ö1 | Genel yön | Her hedef davranışın R2 (yoksa R2a) sonucu; rutinler R7 ya da dönem karşılaştırması | "{H} hedef davranışın {k}'si olumlu yönde değişti ({adlar}), {m}'i olumsuz yönde ({adlar}){, {d}'inde belirgin değişim yok}. {Rutin cümlesi}." Rutin cümlesi: "{rutin} arttı" / "{rutin} {h1}.–{h2}. haftalarda azaldı, sonra yeniden artıyor". |
| Ö2 | En önemli değişim | R2 sonucu olan hedef davranışlar arasında mutlak göreli değişimi en büyük olan; eşitlikte olay sayısı büyük olan. R2 yoksa en büyük rutin puan farkı. Hiçbiri yoksa yazılmaz. | "{davranış}{de/da} {ölçü}, {müdahale adı} {eklendikten/başladıktan} sonra %{p} {azaldı/kısaldı/arttı/uzadı} (bölüm 1)." |
| Ö3 | Dikkat gereken alan | Öncelik sırası: (a) R4 olumsuz, (b) R2 ya da R2a olumsuz, (c) R8 desteğe ihtiyaç duyan adım, (d) R7 olumsuz seyir son haftaya kadar sürüyor. En çok 2 öge. | "{davranış} {k}. haftadan beri artıyor ve son haftalarda başlangıç aralığının üstünde (bölüm 1)." · "{adım} adımında belirgin değişim yok (bölüm 2)." Yoksa: "Dikkat gereken alan yok: değişimler olumlu ya da eşik altında." |
| Ö4 | Örüntü | R10 yoğunlaşma ve R11 "genelin üzerinde" stratejisi (hangisi varsa) | "Olaylar en çok {küme} {bölüm}larında kaydedildi (bölüm 3); "{strateji}" olumlu tepkiyle genelden daha sık birlikte görüldü (bölüm 4)." |
| Ö5 | Önerilen sonraki adım | Ö3'teki ilk iki ögenin Öneri kuralından ilk eylemleri (en çok 2). Ö3 boşsa R2 olumlu davranışın "sürdürün" önerisi. | "Seansta {eylem 1}; {eylem 2}." |

{k}. hafta (artışın başladığı hafta), başlangıç aralığının üstünde kalan ilk haftadır; sonraki 3 haftanın en az 2'si de aralığın üstündedir.

**Aile özeti "Kısaca" (A1–A4)** aile görünümünde yer alır:
- Sayı yoktur ve en çok 4 madde yazılır.
- Sıra: olumlu değişimler, rutin, olumsuz değişim ("uzmanınız seansta sizinle konuşacak"), zaman.
- Öneri yoktur.

Şablonlar:
- A1: "{davranışlar} azaldı{; {süre davranışı} artık daha kısa sürüyor}."
- A2: "{rutin} {N} haftada {çok daha sık / daha sık} tamamlandı. {desteğe ihtiyaç duyan adım} adımı hâlâ en zorlayıcı adım."
- A3: "{davranış} son haftalarda daha sık kaydedildi; uzmanınız bunu seansta sizinle konuşacak."
- A4: "Zorlanmalar en çok {küme} {bölüm}ları kaydedildi."

"Çok daha sık" puan farkı ≥ 20 olduğunda, "daha sık" 5–19 olduğunda kullanılır.

### 3.2 Bölüm 1 · Hedef davranışlar

- **Gösterilen:** her arşivsiz hedef davranış için bir kart, Mercek'teki sırayla (`created_at`).
  - Kartın başlığında ad, "Hedef davranış (uzmanın tanımı)", kayıt türü işaretleri ve yön etiketi yer alır.
  - Altında grafik, Değerlendirme, Öneri ve Ayrıntı gelir.
  - Pencerede olayı olmayan davranış kart yerine tek satırdır: "{ad}: bu dönemde kayıt yok". `parent_logging` kapalıysa "Ebeveyn kaydı kapalı" eklenir.
- **Kaynak:** `behavior_incidents` (`behavior_id` = davranış, `occurred_at` pencerede) ve `clinic_sessions` (yapılan seanslar). Aşama 2'de müdahale başlangıcı eklenir.
- **Hesap:**
  - Haftalık değer §2.3'e göre hesaplanır.
  - Müdahale işareti varsa (Aşama 2) R2 uygulanır: önce ve sonra dönemlerinin ortancaları.
  - Yoksa R2a uygulanır: ilk yarı ve son yarı. Tek sayıda haftada ortadaki hafta iki yarıya da girmez.
  - Göreli yüzde yalnız R2'de yazılır.

| Kod | Ne zaman | Değerlendirme şablonu | Değişkenler |
|---|---|---|---|
| R2 | Müdahale var; önce ≥ 3, sonra ≥ 5 hafta; fark eşiği aşar (§2.4) | "Haftalık {ölçü} ortancası müdahale öncesi {a} haftada {m0}, müdahale sonrası {b} haftada {m1}: %{p} {azaldı/arttı} ({olumlu/olumsuz} yönde)." | ölçü: "olay sayısının" · "olay başına süre" (süre: "{m0} dakika") |
| R2a | Müdahale yok; ≥ 6 hafta; fark eşiği aşar | "Haftalık {ölçü} ortancası ilk {h} haftada {m0}, son {h} haftada {m1}: {azaldı/arttı} ({olumlu/olumsuz} yönde)." | h = ⌊N/2⌋ |
| R2 / R2a eşik altı | Fark eşiğin altında | "Haftalık {ölçü} ortancası {m0} ve {m1}: belirgin değişim yok." | |
| R4 | ≥ 8 hafta; son 4 haftanın en az 3'ü, ilk 4 haftanın en küçük–en büyük aralığı dışında | Değerlendirmeye eklenir: "Son 4 haftanın {k}'si başlangıç aralığının {üstünde/altında}." | Bant grafikte gri |
| Süre eki | Süre davranışında olay sayısı da eşiği aşarak değişti | "Haftalık olay sayısı da {önce aralığı}'ten {sonra aralığı}'e {azaldı/arttı}." | Aralık: dönemin en küçük–en büyük haftalık sayısı |
| Az veri | Kural için en az veri yok | "Kayıt {n} hafta; karşılaştırma için en az 6 hafta gerekir." | Öneri yazılmaz |

**Öneri kuralları:**

| Koşul | Öneri |
|---|---|
| R2 olumlu ve R3 seyri aynı yönde sürüyor | "Müdahaleyi sürdürün." Aşama 2'de veri kiti varsa ek: "Sıradaki odak "{durum}" durumu olsun: olumlu tepki payı en düşük durum bu{ ve hiçbir strateji 5 kez denenmedi} (durum başına strateji). Seansta aileyle bu durum için bir strateji belirleyin." |
| R2 olumlu, R15 eşleşmesi var (Aşama 2) | "{adım}ı sürdürün. Son 4 haftada olayların çoğu adımın onaylanmadığı {gün bölümü}larda (Ayrıntı); adımın uygulanmadığı günleri aileyle konuşun." |
| R4 ya da R2/R2a olumsuz | Liste: "Artış {k}. haftada başladı; o dönemde evde neyin değiştiğini sorun." · (R13: kayıt türünde ABC yok) "Tetikleyiciyi görmek için bu hedef davranışa ABC kaydını açın." · (müdahale işareti yok) "Artış sürerse seansta bir müdahale belirleyin." |
| Eşik altı | "Bu davranışın tanımını ve kaydını seansta aileyle gözden geçirin." |

**Ayrıntı** (yalnız uzman):
1. Haftalık değer tablosu: satırlar ana dizi ve varsa olay sayısı; müdahale sütunu ve `*` işaretli.
2. Seyir: "{dönem} {yatay / azalma sürüyor / artış sürüyor} (haftada yaklaşık {eğim} {birim})" (R3).
3. Oynama: önce ve sonra aralıkları, son 4 haftanın aralığı (R5).
4. Yalnız R2'de: ilk değişim (R6: önceki son 3 ile sonraki ilk 3 haftanın ortancaları) ve örtüşmeyen hafta ("müdahale sonrası {b} haftanın {k}'si, önceki dönemin en düşük haftasından ({x}) daha düşük").
5. Eksik kayıt haftaları.
6. Müdahale adı, tarihi ve kaynağı (Aşama 2).
7. Strateji tablosu, bu davranış bölüm 4'te değilse: Ebeveynin uyguladığı strateji · Olay · Olumlu tepki payı · En sık zaman.
8. R15 tablosu (Aşama 2): Akşam · Olay · Akşam başına olay; satırlar adım onaylandı / onaylanmadı ya da işaretlenmedi / bütün.
9. n ve kaynak ("ebeveyn bildirimi").
10. Yöntem satırı, örnek: "Yöntem: R2 dönem karşılaştırması (önce en az 3, sonra en az 5 hafta; ortanca farkı en az 1 olay ve en az %20) · R3 seyir · R1 eksik kayıt haftası." Müdahale varsa satıra eklenir: "'Müdahale işe yaradı' denmez: tekrarlanan bir karşılaştırma yok."

**Aile "Bu dönemde":**
- Olumlu (sayı): "Müdahaleden önce haftada {önce aralığı} kez, sonra {sonra aralığı} kez kaydettiniz; azaldı." Müdahale yoksa (R2a) "İlk {h} haftada …, son {h} haftada …".
- Olumlu (süre): "{müdahale adı} {eklendikten/başladıktan} sonra {davranış} daha kısa sürdü: önce {önce aralığı} dakika, son 4 haftada {son 4 hafta aralığı} dakika." Müdahale yoksa: "{davranış} ilk haftalara göre daha kısa sürdü: …".
- Olumsuz: "Son haftalarda daha sık kaydedildi. Uzmanınız bunu seansta sizinle konuşacak."
- Değişmedi: "Haftadan haftaya benzer sayıda kaydedildi."
- Aralık, dönemin en küçük ve en büyük haftalık değeridir ("6–8").

### 3.3 Bölüm 2 · Rutin adımları

- **Kaynak:** çocuğa atanmış `tasks` (rutin: `routine_id` dolu; rutinsiz adımlar "Rutin dışı adımlar" grubu), `completions`, `completion_events`.
- **Gösterilen:**
  - (a) Rutin başına haftalık onay oranı çizgisi. En çok 4 rutin gösterilir: planlı adım-günü en çok olanlar. Ötekiler Ayrıntı'dadır.
  - (b) Değerlendirme ve Öneri.
  - (c) Adım başına dambıl, sınıfıyla. Rutin dışı adımlar dambılda yer alır.
  - (d) Değerlendirme ve Öneri.
  - (e) Ayrıntı.
- **Hesap:**
  - Dönem karşılaştırması: ilk 4 ve son 4 haftanın havuzlu oranı.
  - R7 seyri: en az 3 hafta üst üste aynı yönde değişim (her hafta bir öncekinden ya hep yüksek ya hep düşük) ve toplam en az 10 puan. En uzun iki seyir yazılır.
  - Ustalık: son 4 haftanın her biri ≥ %90 (Mercek `MASTERY_WEEKS = 4`, `MASTERY_RATE = 90`).
  - Seyrin başlangıcı bir adımın eklenmesinden (`start_date`) en çok 2 hafta sonraysa cümleye "{adım} eklendikten sonra" eklenir.
  - **R8 adım sınıfı** (her uçta en az 10 planlı gün):

    | Sınıf | Koşul |
    |---|---|
    | Yerleşen | Son 4 hafta ≥ %80 |
    | Gelişen | Artış ≥ 10 puan ve son 4 hafta < %80 |
    | Desteğe ihtiyaç duyan | Son 4 hafta < %60 ve artış < 10 puan |
    | Değişmedi | Öteki durumlar |

    Adım pencerede başladıysa "ilk 4 hafta" adımın ilk 4 haftasıdır.
  - **Günün son durumu:** planlı gün = onay + "Yapamam" + ret ya da tekrar dene + onay bekliyor (`pending`) + işaretlenmedi (satır yok).
  - **Geri aldı (R9):** `completion_events` `event = 'undo'` ve `old_status = 'pending'` olay sayısıdır; günün son durumundan ayrıdır. İzden önceki günlerde "—" yazılır.

**Değerlendirme şablonları:**
- Dönem: "{rutin} rutininin onay oranı ilk 4 haftada %{a}, son 4 haftada %{b}: {arttı/azaldı} ({olumlu/olumsuz})." Eşik altıysa "… : belirgin değişim yok."
- R7: "{rutin} {"{adım} eklendikten sonra "}{h1}.–{h2}. haftalarda {d} puan {azaldı/arttı} ({olumsuz/olumlu})." Seyir son haftada bitiyorsa "son {k} haftada" yazılır.
- R8 ve R9: "Yerleşen adım: {adlar}. Gelişen adımlar: {adlar}. Desteğe ihtiyaç duyan adım: {ad}; belirgin değişim yok{ ve "Yaptım"ı geri alma en çok bu adımda (Ayrıntı)}." Boş sınıf yazılmaz.

**Öneri:**

| Koşul | Öneri |
|---|---|
| Son 4 hafta ≥ %80, ustalık yok | "{rutin} rutininde ustalık ölçütü (4 hafta üst üste %90) henüz karşılanmadı; karşılanınca hatırlatmayı azaltmayı konuşun." |
| Ustalık var | "{rutin} rutininde ustalık ölçütü karşılandı; hatırlatmayı azaltmayı konuşun." |
| R7 olumsuz ve adım eklenmesiyle birlikte | "{rutin}daki azalma {adım} eklendikten sonra başladı; rutinin uzayıp uzamadığını sorun." |
| Desteğe ihtiyaç duyan adım | "{adım} adımını küçültmeyi (ör. ilk hareketi ayrı adım yapmak) ya da saatini değiştirmeyi aileyle konuşun." |
| İşaretlenmeyen gün ≥ 5 ve ≥ planlının %15'i | "İşaretlenmeyen gün en çok {adım}da (Ayrıntı): adımın mı, kaydın mı eksik olduğunu sorun." |

**Ayrıntı:**
- Haftalık değer tablosu: rutin başına satır, adım eklendi sütunu işaretli.
- Dönem oranının tanımı.
- Sayım tablosu (son 4 hafta): Adım · Onay / planlı · "Yapamam" · Ret, tekrar dene · Onay bekliyor · İşaretlenmedi · Geri aldı.
- Tanımlar: işaretlenmedi ve olası nedenleri, geri aldı, sınıflar.
- "Yapamam" nedeni dağılımı (Zor · Vakit yok · İstemedim · Başka · Boş). Aşama 1'de yalnız dolu neden varsa; yoksa "nedeni boş: oyun nedeni sormuyor" yazılır.
- Yöntem satırı (R7, R8, R9).

**Aile:**
- "Bu dönemde" cümleleri:
  - Rutin yönü A2 diliyle yazılır. R7 olumsuz ve sonra olumlu seyirde: "{rutin} {adım} eklendikten sonra birkaç hafta daha az tamamlandı, son haftalarda yeniden artıyor."
  - Adım: ""{yerleşen adım}" adımı artık neredeyse her gün yapılıyor. "{desteğe ihtiyaç duyan}" adımı hâlâ en zorlayıcı adım."
- Dambıl ailede görünür. Sayım tablosu görünmez.

### 3.4 Bölüm 3 · Zaman dağılımı (yalnız uzman; aileye tek cümle)

- **Kaynak:** hedef davranışlara bağlı `behavior_incidents` (`occurred_at`).
  - "Diğer bildirilen olaylar" (`behavior_id` boş) ve `abc_events` haritaya girmez; sayıları Ayrıntı'da yazılır.
- **Gün bölümü:** ortak `durumlar.md` §9 aralıklarıyla belirlenir: sabah 05–11, öğle 11–16, akşam 16–21, gece 21–05 (Mercek `dayPart`). Olay kendi takvim gününe yazılır.
- **R10:** en az 30 gün ve 15 olay gerekir.
  - Hücre değeri olay sayısıdır. Ortalama = toplam ÷ 28.
  - Öne çıkan hücre: ≥ 2 × ortalama ve ≥ 5 olay.
  - Yoğunlaşma: bir küme ile gün bölümünün birleşimi (hafta içi Pzt–Cum ya da hafta sonu) olayların ≥ %40'ını içerir.
- **Değerlendirme:** "Olaylar {küme} {bölüm}larında yoğunlaştı: {n} olayın {k}'si. {günler} {bölüm}ları ortalamanın iki katını aştı (koyu hücreler)." Yoğunlaşma yoksa: "Olaylar gün ve saatlere dağılmış; öne çıkan zaman yok."
- **Öneri:**
  - "Bu {sayı} {bölüm}ın ortak yanını sorun: kurs, ekran süresi, kim evde."
  - Bir küme × bölüm olaylarının ≥ %60'ı tek davranışsa ek: "{küme} {bölüm} olaylarının çoğu "{davranış}". Olası ortam olayı (hipotez): {küme} {bölüm} programın değişmesi (ör. {örnek}). Aileye sorarak sınayın."
  - Örnek: gece → "yatma saati", sabah → "uyanma saati", öğle → "ev dışı etkinlik", akşam → "ekran ve yemek saati".
- **Ayrıntı:** ortam olayının tanımı · olaysız günlerin kaydedilmediği (Aşama 2) · gün bölümü aralıkları · haritaya girmeyen kayıt sayıları · n ve kaynak · yöntem (R10; dayanak Touchette 1985, Kahng 1998, Kennedy ve Itkonen 1993).
- **Aile:** "Zorlanmaların çoğu {küme} {bölüm}ları kaydedildi ({n} kaydın {k}'si), en çok {gün 1} ve {gün 2} {bölüm}ları."

### 3.5 Bölüm 4 · Strateji ve tepki

- **Hangi davranış:** strateji alanı dolu olayı en çok olan hedef davranış (≥ 10 olay). Uzman raporda başka bir davranışı seçebilir. Öteki davranışların strateji tablosu kendi Ayrıntı'sındadır (§3.2).
- **Kaynak:** `behavior_incidents.strategy` ve `response`.
  - Strateji metni uzmanın listesiyle (`strategies`) tam eşleşirse o satıra girer.
  - Dolu ama listede olmayan metin "Diğer (listede yok)" satırına girer.
  - Boş metin "Strateji yazılmadı" satırına girer.
- **Hesap:**
  - Olumlu tepki, `response` 4 ya da 5 olan olaydır.
  - Pay = olumlu ÷ tepkisi işaretlenen olay. Tepkisi boş olan olay paydaya girmez; sayısı Ayrıntı'dadır.
  - Genel pay, bölümdeki bütün tepkisi işaretli olaylarda hesaplanır.
- **R11 etiketleri:**
  - Satır ≥ 5 olayda pay yazılır.
  - Pay ≥ genel + 20 puan ve olumlu ≥ 3 ise "genelin üzerinde".
  - Pay ≤ genel − 20 puan ise "genelin altında".
- **Satır sırası:** uzmanın listesi, sonra "Strateji yazılmadı", sonra "Diğer".
- **Grafik:** pay çubuğu ve sütunlar (Olumlu tepki payı · Olay), dipnot (§2.6).
- **Değerlendirme:** "'{üstündeki}' olumlu tepkiyle genelden daha sık birlikte görüldü. '{altındakiler}' {ve strateji yazılmayan olaylar} genelin altında." Fark yoksa: "Hiçbir strateji genelden belirgin farklı değil."
- **Öneri:**
  - Üstünde olan için: "'{strateji}'yi sürdürmeyi konuşun."
  - Altında olan için: "Genelin altındaki stratejilerin hangi durumda seçildiğine bakın; zor anlarda seçilmiş olabilirler." Aşama 2'de "veri kitinden bakın" eklenir.
- **Ayrıntı:**
  - Tepki dağılımı tablosu: Strateji · İyi (4–5) · Orta (3) · Kötü (1–2) · Tepki işaretlenmedi.
  - Not: "Tepki ebeveynin değerlendirmesidir. Strateji rastgele seçilmediği için 'işe yaradı' denmez, 'birlikte görüldü' denir."
  - n ve yöntem (R11).
- **Aile:**
  - Çubuklar etiketsiz görünür ("genelin üzerinde / altında" yok).
  - Cümle: "{strateji} uyguladığınız {n} olayın {k}'sinde {çocuk}'un tepkisini "iyi" ya da "çok iyi" diye işaretlediniz." Payı en yüksek ve ≥ 5 olaylı strateji için yazılır.

### 3.6 Bölüm 4b · Durum başına strateji (veri kiti; Aşama 2)

Tetikleyici ve sonuç listeden seçilince (§7, iş 2) bölüm 4'ün altında görünür:
- **Tetikleyici çubukları** (R12; sütunlar: Olayların payı · Olay).
- **Sonuç önce / sonra** (R14; yalnız uzman; müdahale işareti gerekir; sütunlar: Öncesi · Sonrası). Ayrıntı'da sayım tablosu yer alır. Not: göreli değişim yazılmaz; ev kaydı işlevi kanıtlamaz.
- **Durum başına strateji:**
  - Her durumun ilk satırı bütün olaylardır.
  - Altında ≥ 5 olaylı stratejiler sıralanır.
  - 5'ten az olanlar tek satırda toplanır: "5 olaydan az: {adlar}" ya da "Hiçbir strateji 5 olaya ulaşmadı: {adlar}"; pay "—", olay toplamı yazılır.
  - Ayrıntı'da tetikleyici × strateji tablosunun tamamı (hücre: olumlu / olay) bulunur.

Şablonlar karar sayfasındaki veri kitiyle aynıdır.

### 3.7 Uzman yorumu, aileye not, aile için yorum kutusu

- **Uzman yorumu** (yalnız uzman, yalnız baskıda): boş satır ve "Seans gözlemim kayıtlarla ☐ örtüşüyor ☐ örtüşmüyor". Kaydedilmez.
- **Uzmanın aileye notu:** metin alanı, ≤ 2000 karakter. Aileye gönderilirse "Uzmanınızın notu" başlıklı `text` bölümüdür.
- **Aile için yorum kutusu:**
  - Bayrak: `report_ai_family_note`; tanımsızsa kapalı; kapalıyken kutu hiç görünmez.
  - Yer: aile görünümünde, uzmanın notunun üstünde, açılır kutu.
  - **Aşama 1 (sağlayıcı yok):**
    - Taslak, aile özetinin ve "Bu dönemde" cümlelerinin birleşimidir. Uzman düzeltir.
    - Kutunun adı "Aile için yorum · taslak"; "yapay zekâ" yazmaz.
  - **Sayı denetimi:**
    - Metindeki her sayı ve aralık raporun izinli değerleriyle karşılaştırılır.
    - İzinli değerler: grafik etiketleri, haftalık değerler, ortancalar, dönem aralıkları, yüzdeler, sayımlar.
    - "{n}. hafta" ve "{n} hafta" pencere içindeyse geçerlidir.
    - Uyumsuz sayıda öneri gösterilir: aynı üst sınırlı rapor aralığı ya da en yakın değer.
  - **Dil denetimi:** §2.7 yasak listesi.
  - **Anahtar:**
    - Uyumsuzluk varken "Aileye gönderirken ekle" açılamaz.
    - Anahtar açıksa metin aileye "Uzmanınızın yorumu" başlıklı `text` bölümü olarak gider.
    - Açıklama ve denetim satırları gitmez.
  - **Aşama 3 (yapay zekâ sağlayıcısı):** §6.4 ön koşulları tamamlanınca. Sağlayıcıya yalnız kimliksiz toplu sayılar gider; ad, serbest metin ve hedef davranış adı yer tutucuyla gider, bizim sunucumuzda yerine konur.

### 3.8 Alt bilgi

- **Uzman:** "Ailenin uygulamada bıraktığı kayıtların özetidir; tanı ya da değerlendirme değildir. Karşılaştırma yalnız çocuğun kendi önceki haftalarıyladır." İlk cümle `EXPORT_FOOTER`'dır.
- **Aile:** "Sizin Moyo'da bıraktığınız kayıtların özetidir; tanı ya da değerlendirme değildir."

---

## 4. Rapor 2 · Seans öncesi hazırlık

Yalnız uzman okur ve aileye gitmez. Telefon, iPad ve web'de sıra aynıdır:
1. Başlık
2. Özet
3. Bakılacak konular
4. Durum tablosu
5. Hatırlatıcılar
6. Ayrıntı
7. Alt bilgi

Hedef: bir dakikada okunması.

### 4.1 Başlık

"Seans › Hazırlık · {seans tarihi, saati} · dönem: son seanstan ({tarih}) bu yana {N} gün, önceki {N} günle". Seans yoksa: "dönem: son {N} gün, önceki {N} günle".

### 4.2 Özet (2–3 satır)

| Kod | Şablon |
|---|---|
| S1 | "Bu seansta öncelik {konu 1} ({yön ifadesi}){ ve {konu 2} ({…})}{; üçüncü konu {konu 3}}." Konu yoksa: "Bu dönemde öne çıkan konu yok." |
| S2 | "{değişmeyenler} değişmedi{, {olumlu artan/azalanlar} {arttı/azaldı}}." |
| S3 | Varsa: "{n} rutin önerisi ailenin kararını bekliyor." · "Ailenin bir seans değişikliği isteği var." · "Gönderilen rapor açılmadı." |

Yön ifadesi örnekleri: "son {N} günde arttı, olumsuz", "onay azaldı, olumsuz". Sayı yazılmaz.

### 4.3 Bakılacak konular (en çok 3 kart)

Kartlar aşağıdaki öncelikle seçilir; aynı davranış ya da adım tek kart olur.

| Öncelik | Tür | Koşul | Soru şablonu | Seanstan sonra |
|---|---|---|---|---|
| 1 | Hedef davranış | H1 olumsuz (dönemde) ya da R1'de R4 olumsuz | "Son haftalarda "{davranış}" öncesinde evde ne değişti?" | ABC yoksa "bu davranış için ABC kaydını açın.", varsa "tetikleyiciyi aileyle birlikte yazın." |
| 2 | Rutin adımı | H1 onay ≥ 5 puan düştü, ya da R8 desteğe ihtiyaç duyan ve dönemde "Yapamam" ya da geri alma var | ""{adım}" adımına başlarken mi, bitirirken mi zorlanıyor?" | "adımı küçültün ya da saatini değiştirin." |
| 3 | Durum (Aşama 2) | Veri kitinde olumlu tepki payı en düşük durum ve hiçbir strateji 5 olaya ulaşmadı | ""{durum}" durumunda ne yapıyorsunuz?" | "seçilen stratejiyi listeye ekleyin." |
| 3 (Aşama 1) | Strateji | R11 "genelin altında" strateji, dönemde ≥ 3 kez | ""{strateji}" hangi durumlarda seçiliyor?" | "uygun durumu aileyle netleştirin." |
| 4 | Sessizlik | Ebeveyn işlem günü dönemin yarısından az | "Kayıt tutmayı ne zorlaştırıyor?" | "kayıt saatini aileyle belirleyin." |

Kart düzeni: ad, kayıt türü, yön etiketi; "Sayılar: durum tablosu, satır {n}" ve R1'e bağlantı ("12 haftalık seyir: Rapor 1, bölüm {k}"); "Soru · …"; "Seanstan sonra · …". Kartta sayı yoktur; sayılar durum tablosundadır.

### 4.4 Durum tablosu

Sütunlar: Ölçüm · Son {N} gün · Önceki {N} gün · Yön.

İki grup vardır:
- **Bakılacak konular:** kartların satırları, numaralı. Adım kartında üç satır: onay oranı, "Yaptım" geri alındı, "Yapamam".
- **Öteki hedef davranışlar ve rutinler:** her etkin hedef davranışın ana ölçüsü ve her rutinin onay oranı.

**H1 yön kuralı:**

| Ölçü | "Arttı / azaldı" için | "Az veri" |
|---|---|---|
| Oran | Fark ≥ 5 puan | Planlı gün < 5 |
| Sayı | Fark ≥ %20 | İki dönemin toplamı 10'dan az; yön yazılmaz |
| Süre ortancası | Fark ≥ %20 | Her dönemde en az 3 olay yoksa |

Oran ≥ %80 ve değişmedi ise etiket "= Değişmedi, yüksek" olur. Tablonun altında dipnot yön eşiklerini yazar.

### 4.5 Hatırlatıcılar

- Bekleyen öneri: `clinic_task_suggestions.status = 'pending'`. Metin: "{n} rutin önerisi {g} gündür ailenin kararını bekliyor ({ad})."
- Son seans notu: son yapılan seansın `clinic_session_records.next_step`'i, yoksa `observation`'ın ilk 200 karakteri. Yanında "yalnız sen" etiketi.
- Ailenin seans değişikliği isteği: `clinic_session_requests.status = 'pending'`.
- Gönderilen raporun açılıp açılmadığı: `clinic_reports_sent.seen_at`.
- Dönemde eklenen ve hiç kayıt gelmeyen hedef davranış.

### 4.6 Ayrıntı ve alt bilgi

- **Ayrıntı:**
  - Ebeveyn işlem günü ve olay toplamı.
  - Kart satırlarının paydaları ("10 planlı günün 4'ü onaylı").
  - Dönemde öne çıkan strateji: olay ve olumlu tepki.
  - Rapor açıldı mı.
  - Yöntem satırı: "Rapor 1'le aynı kurallar (R4, R8, R9, R11) ve H1 yön eşiği."
- **Alt bilgi:** "Aileye gitmez. Grafikler ve 12 haftalık seyir: Raporlar › Davranış trendi."

---

## 5. Yazdırma (PDF)

| Kod | Kural |
|---|---|
| Y1 | Yalnız raporun kendisi basılır, seçili görünümle (uzman ya da aile). Ekran denetimleri (görünüm anahtarı, düğmeler, alt çubuk) basılmaz. |
| Y2 | Açık basılır: başlık, kayıt yeterliliği (uzman), yönetici özeti (ya da "Kısaca"), grafik açıklaması, her bölümün grafiği ve sütunlu listesi, Değerlendirme, Öneri, uzman yorumu ya da aileye not, alt bilgi. |
| Y3 | Ayrıntı kutusu kapalı basılır; yerinde "Ayrıntı ekte · Ek {n}" yazar. İçerikler raporun sonunda "Ekler · Ayrıntılar" başlığıyla bir kez basılır. R1'de ekler yeni sayfada başlar. Ek başlığı "Ek {n} · {bölüm adı}{ · {alt başlık}}", numaralar rapordaki sırayla verilir. |
| Y4 | Uzmanın ekranda açtığı ya da kapattığı kutular baskıyı değiştirmez. |
| Y5 | Kart, grafik, tablo, özet ve ek bölümü sayfa arasında bölünmez; başlık içeriğinden ayrılmaz. R1 ve R2 birlikte basılırsa R2 yeni sayfada başlar. |
| Y6 | Koyu temada da açık renklerle basılır. Renkli zeminler (yön etiketi, ısı haritası, çubuk) basılır (`print-color-adjust: exact`). |
| Y7 | A4, kenar boşlukları üst 14, yan 13, alt 16 mm. Gövde 10 pt. |
| Y8 | Aile görünümünde Ayrıntı, ekler ve R2 basılmaz. "Uzmanınızın yorumu" yalnız eklendiyse basılır. |
| Y9 | Uygulama: web'de `@media print`. Bugünkü rapor web'de betiksiz `iframe sandbox` içinde basılır, iPad'de `expo-print` ile. İkisi için de rapor statik HTML olarak üretilir: kutu yerine "Ayrıntı ekte" satırı ve sonda ek. Mercek `report.ts` `buildReportHtml` düzeni izlenir. |

Gerekçe:
- Kâğıtta açılır kutu yoktur; tarayıcılar kapalı `details` içeriğini basmaz.
- Bütün kutuları yerinde açmak raporu yaklaşık iki katına çıkarır ve değerlendirmeleri sayıların arasına gömer.
- Hiç basmamak, sayıların kaynağını kâğıttan siler.
- Klinik değerlendirme raporlarının yaygın düzeni de böyledir: önce bulgu ve öneri, sayısal tablolar ekte.

Ölçüm (karar sayfasındaki örnek, A4):
- Uzman PDF'i 11 sayfa: R1 5 sayfa, ekler 4 sayfa, R2 2 sayfa (R2'nin eki dahil).
- Aile PDF'i 4 sayfa.

---

## 6. Aile sürümü

### 6.1 Ne gider, ne gitmez

| Gider | Gitmez |
|---|---|
| Başlık, dönem, çocuğun adı | Kayıt yeterliliği, yöntem satırları, kural kodları |
| "Kısaca" (aile özeti) | Yönetici özeti (uzman), Değerlendirme cümleleri (uzman dili) |
| Her hedef davranış: ad, kayıt türü adı, "Bu dönemde" cümlesi; Aşama 1b'de grafik (müdahale çizgisi ve adı, dönem ortancaları, seans, eksik kayıt) | Öneri, Ayrıntı, haftalık değer tabloları (Aşama 1'de grafik yerine gider: §6.2), başlangıç aralığı bandı |
| Rutin: "Bu dönemde" cümleleri; Aşama 1b'de rutin çizgisi ve dambıl | Adım sayım tablosu, sınıf adları |
| Zaman: tek cümle | Isı haritası |
| Strateji: pay ve olay (etiketsiz), tek cümle | "Genelin üzerinde / altında" etiketleri, veri kiti, sonuç (ardından ne oldu) çözümlemesi |
| Uzmanın notu; bayrak açık ve eklendiyse "Uzmanınızın yorumu" | Uzman yorumu kutusu, R2'nin tamamı, uzmanın kendi notları |
| Aile alt bilgisi (`footer`) | — |

### 6.2 İçerik biçimi v1 yeterli mi?

Aşama 1 için yeterlidir; ancak aile sürümü grafiksiz gider. `clinic_report_share(p_link, p_title, p_period_start, p_period_end, p_content)` ile gönderilir (`veritabani.md` 40.2).

| R1 parçası | v1 bölümü |
|---|---|
| Kısaca | `list` (title "Kısaca", ≤ 4 öge) |
| Her hedef davranış | `text` (title = davranış adı, body = "Bu dönemde" cümlesi) + `table` (columns ["Hafta", "{ölçü}"], satır başına "4–10 Oca" ve değer; müdahale haftası etiketinde " · {müdahale adı} başladı") |
| Rutin | `text` + `table` (["Hafta", "{rutin 1} %", …]) |
| Adımlar | `table` (["Adım", "İlk 4 hafta", "Son 4 hafta"]) |
| Zaman | `text` |
| Strateji | `text` + `table` (["Strateji", "Olumlu tepki payı", "Olay"]) |
| Uzmanın notu, Uzmanınızın yorumu | `text` |
| Alt bilgi | `footer` |

- Toplam yaklaşık 10–14 bölüm; sınırlar 40 bölüm ve 256 KB.
- `child.name` ebeveynin girdiği ad; `period` R1 penceresi.
- Başlık: "Davranış trendi · {dönem}".

### 6.3 v2 (Aşama 1b): aileye grafik

Karar 4 için yeni bölüm türleri gerekir. Sunucu: `migrations/20261202100000_report_content_v2.sql` (**uygulandı 2 Aralık 2026**; test `test_report_content_v2.sql`).

```json
{ "v": 2,
  "sections": [
    { "type": "series", "title": "≤ 200", "unit": "olay | dk | %", "direction": "down_good | up_good",
      "weeks": ["2027-01-04", "…"],                       // 2–26 hafta başı (Pazartesi), artan
      "lines": [ { "name": "≤ 60", "kind": "frequency | abc | duration | rate", "style": "solid | dash | dot",
                   "values": [7, 8, null, "…"],            // weeks ile aynı uzunluk; sayı ya da null (kayıt yok)
                   "hollow": [8] } ],                      // eksik kayıt haftası indeksleri
      "phases": [ { "index": 5, "label": "≤ 60" } ],       // ≤ 3; müdahale ya da "{adım} eklendi"
      "medians": true, "sessions": [1, 3],                 // dönem ortancası çizilsin mi; seans haftaları
      "caption": "≤ 300", "alt": "≤ 500" },                // alt zorunlu: grafiğin metin karşılığı
    { "type": "bars", "title": "≤ 200", "columns": ["≤ 40", "≤ 40"], "ref": 47, "ref_label": "≤ 60",
      "rows": [ { "label": "≤ 80", "pct": 68, "values": ["%68", "22"], "dim": false } ],  // ≤ 20 satır; pct 0–100 ya da null
      "note": "≤ 500" },
    { "type": "dumbbell", "title": "≤ 200", "columns": ["İlk 4 hafta", "Son 4 hafta"],
      "rows": [ { "label": "≤ 80", "from": 70, "to": 89 } ], "note": "≤ 500" }   // ≤ 20 satır; 0–100
  ] }
```

- **v1 türleri v2'de aynen geçerlidir.** Sayı (`number`) yalnız yeni türlerin tanımlı alanlarında kabul edilir; her sayı sonlu ve |x| ≤ 100 000 olmalı. Bilinmeyen anahtar v1'deki gibi reddedilir.
- **Alan kuralları (sunucu denetler, 2 Aralık 2026):**
  - `series`: zorunlu `unit` (`olay` · `dk` · `%`), `weeks`, `lines`, `alt` (boş olamaz); öteki alanlar isteğe bağlı. `weeks` YYYY-MM-DD Pazartesi ve **ardışık** (her biri öncekinden 7 gün sonra; kayıtsız hafta `null` değerle durur, atlanmaz). Çizgide `name` (1–60, boş olamaz), `kind` ve `values` zorunlu; `values` hafta sayısı kadar, her biri 0–100 000 ya da `null`, birim `%` ise 0–100. `hollow` ve `sessions` hafta indeksleri (0'dan; tam sayı, kesin artan). `phases` indeksi kesin artan: aynı haftada iki evre çizgisi olmaz, Mercek adları birleştirir ("A · B", ≤ 60). `medians` true / false.
  - `bars`: `rows` 1–20; satırda `label` (1–80) ve `pct` (0–100 ya da `null`; anahtar her satırda yazılır) zorunlu. `columns` ≤ 4 başlık (≤ 40); varsa her satırda `values` aynı sayıda metin (≤ 40), yoksa `values` yazılmaz. `ref` 0–100; `ref_label` yalnız `ref` ile. `dim` true / false.
  - `dumbbell`: `rows` 1–20; satırda `label`, `from`, `to` zorunlu; `from` / `to` 0–100 ya da `null` (az veri: "{adım} eklendi" ya da < 10 planlı gün). `columns` varsa tam iki başlık.
  - Hata ayrıntısı (`detail`) alanı söyler, ör. `sections[2].lines[0].values[3]` (bölüm 1'den, içindekiler 0'dan sayılır).
- **Sınırlar:** `lines` ≤ 4, `weeks` ≤ 26, `phases` ≤ 3; toplam boyut yine 256 KB.
- **Gizlilik:** v2'de başlangıç aralığı bandı ve ısı haritası yoktur.
- **Sunucu:** `report_content_check` v1 ve v2'yi kabul eder; hata anahtarları aynıdır (`content_invalid`, `detail`). Test: ortak `supabase/test`.
- **Moyo:** v2'yi çizer. Bilinmeyen tür için başlığı ve `alt` metnini gösterir.
- **Uyumluluk:** eski Moyo v2 bölümünü göstermez. Mercek v2'yi yalnız `report_content_v2` bayrağı açıkken gönderir (yoksa kapalı; v2'yi çizen Moyo mağazada yayına girince açılır), kapalıyken v1 gönderir. Örnek: `behavior_log_types` bayrağı.

### 6.4 Yapay zekâ kutusu

- **Bayrak:** `report_ai_family_note` (Mercek, `client_config('clinic')`); yoksa kapalı.
  - Ortak `admin.md` bayrak listesine bir satır eklenir; SQL gerekmez.
- **Aşama 1:** yalnız arayüz ve kural tabanlı sayı ve dil denetimi; sağlayıcı bağlantısı yoktur. Taslak kural tabanlı aile cümlelerinden kurulur.
- **Gönderim:** v1 `text` bölümü, başlığı "Uzmanınızın yorumu".
- **Aşama 3, sağlayıcıya bağlanmadan önce gerekenler** (hukuk; kontrol edilecek):
  - KVKK m.6: kayıtlar özel nitelikli veri içerebilir.
  - Çocuk verisi.
  - m.9 yurt dışı aktarım: standart sözleşme ve 5 iş günü içinde bildirim.
  - Açık rıza ve aydınlatma metni.
  - Alt işleyenler listesi (`hukuk/41`).
  - Sağlayıcının veriyi saklamama ve eğitimde kullanmama koşulu, yazılı.
- **Aşama 3 etiketi:** Moyo'da yorumun altında "Yapay zekâ yardımıyla taslak hazırlandı; uzmanınız okudu ve onayladı" yazar (metin hukuk onayına bağlıdır). Bunun için `text` bölümüne v2'de `origin: "ai_draft_reviewed"` alanı eklenir; alan Aşama 1b önerisinde **yok** (hukuk ön koşulları kapanınca ayrı sunucu değişikliğiyle gelir, o güne kadar reddedilir).
- **Değişmeyen:** uzman metni kural tabanlıdır; onaylı çıktılarla iç model eğitilmez.

---

## 7. Aşamalar

### Aşama 1: bugünkü veri, ilk TestFlight (Moyo Mercek penceresi; ortak SQL değişikliği yok)

Aşama 1'de yeni veri gerektiren hiçbir şey yoktur. Aşağıdakiler bugünkü tablolardan hesaplanır:

- R1 başlık ve kayıt yeterliliği, yönetici özeti (uzman) ve "Kısaca" (aile).
- Bölüm 1: haftalık grafik (seans ▲, eksik kayıt, başlangıç aralığı bandı), R2a, R3, R4, R5, Öneri (R13 dahil), Ayrıntı.
- Bölüm 2: rutin çizgisi ("{adım} eklendi" çizgisi `tasks.start_date`'ten), R7, ustalık, dambıl, R8, sayım tablosu. R9 geri alma 1 Aralık 2026'dan beri; öncesi "—".
- Bölüm 3: R10.
- Bölüm 4: R11.
- Uzmanın aileye notu, alt bilgi, PDF (§5), aileye gönderim (v1, grafiksiz).
- R2'nin tamamı: kart türleri 1, 2, 3 (Aşama 1 strateji) ve 4; durum tablosu; hatırlatıcılar.
- Aile için yorum kutusu: arayüz ve denetim, bayrak kapalı.

**Aşama 1'de yapılmayanlar** (karar sayfasındaki örnekte görünür, Aşama 2 verisi ister):
- Müdahale başlangıcı çizgisi ve buna bağlı R2, R6, örtüşmeyen hafta. Örnekteki "Geçiş uyarısı ve sayaç" ve "Yatma kartı eklendi" hedef davranış çizgileri bu gruptadır. Rutin grafiğindeki "adım eklendi" çizgisi Aşama 1'dedir.
- R15 aynı gün eşleştirme.
- Bölüm 4b veri kiti ve R2 kart türü 3 (durum).
- "Yapamam" nedeni dağılımı (boş kalır).
- Olay ÷ gün oranı.

| Öge | Pencere | Ortak |
|---|---|---|
| İki rapor, PDF, v1 gönderim | Moyo Mercek | Yok |
| `report_ai_family_note` bayrağı | Koordinatör (`admin.md` satırı, panelde tanım) | Yalnız belge |
| Olay adları (§9) | Moyo Mercek + Koordinatör (`akislar.md` 9) | Yalnız belge |

### Aşama 1b: aileye grafik (yeni veri yok)

| Öge | Pencere | Ortak |
|---|---|---|
| İçerik biçimi v2 (`series`, `bars`, `dumbbell`), `report_content_check`, test | Koordinatör (`migrations/20261202100000_report_content_v2.sql`, uygulandı 2 Aralık 2026) | SQL önerisi + test + `veritabani.md` 40.2 + `durumlar.md` P23 |
| v2 çizimi (rapor sayfası) | Moyo | — |
| v2 gönderimi, `report_content_v2` bayrağı | Moyo Mercek; bayrağı Koordinatör açar | `admin.md` satırı |

### Aşama 2: yeni veri

**Sunucu: `migrations/20261202110000_report_phase2.sql`** (**uygulandı 2 Aralık 2026**; test `test_report_phase2.sql`; ayrıntı `veritabani.md` 48). İş 1, 2, 3 ve 5 bu dosyada; iş 4'ün sunucusu zaten canlıda. Tablodaki "ör." adları kesinleşti; iş 3 tablosu ailenin kaydı olduğu için `child_id` ile birlikte `family_id`, `link_id` (paylaşım silinince boşalır) ve `behavior_title` (davranış silinince adı kalır) taşır.

| # | Öge (karar) | Gereken | Rapora katkısı | Pencere | Ortak |
|---|---|---|---|---|---|
| 1 | Müdahale başlangıcı (5) | Yeni tablo, ör. `clinic_behavior_phases`: `link_id`, `behavior_id`, `starts_on` (date), `label` (1–60), `kind` (`intervention` / `change`), isteğe bağlı `task_id` (müdahale bir rutin adımıysa), `created_by`, `created_at`; RLS klinik (`clinic_link_visible`); Mercek grafikte "Müdahale başlat" ve strateji listesi değişince soru | R2, R6, örtüşmeyen hafta, müdahale çizgisi; `task_id` ile R15 | Koordinatör, Moyo Mercek | Evet |
| 2 | Tetikleyici ve sonuç listesi (7) | `clinic_target_behaviors.antecedent_options`, `consequence_options` (jsonb, ≤ 10, 1–80); `behavior_incidents.antecedent_choice`, `consequence_choice` (listedeki metin ya da "Diğer"); `family_incident_report` yeni isteğe bağlı parametreler; `family_target_behaviors` listeleri döndürür. Serbest metin alanları kalır. | Bölüm 4b (R12, R14, durum × strateji), R2 kart türü 3 | Koordinatör, Moyo Mercek (form), Moyo (olay formu) | Evet |
| 3 | "Bugün olmadı" (11) | Yeni tablo, ör. `behavior_none_days`: `child_id`, `behavior_id`, `day`, `created_by`, `created_at`; tekil (`behavior_id`, `day`); `family_behavior_none(p_link, p_behavior, p_day)`; Moyo'da günün sonunda tek dokunuş | Eksik kayıt ile sıfır ayrılır (R1 kuralı: "bugün olmadı" işlem günü sayılır); olay ÷ gün oranı | Koordinatör, Moyo, Moyo Mercek | Evet |
| 4 | "Yapamam" nedeni (12) | Sunucu hazır (`child_set_decline_reason`, `completion_events.decline_reason`); oyun "Yapamam"dan sonra sorar: Zor · Vaktim yok · İstemedim · Başka; geçilebilir | Ayrıntı'da neden dağılımı; R8 önerisi nedene göre | Oyun | Hayır |
| 5 | Hedef davranış yönü (karar: kullanıcı 2 Aralık 2026, "evet, varsayılan azalt") | `clinic_target_behaviors.direction` (`decrease` varsayılan / `increase`) | Artırılacak davranışta "olumlu" doğru yöne bakar | Koordinatör, Moyo Mercek | Evet |

### Aşama 3: yapay zekâ sağlayıcısı

§6.4 ön koşulları tamamlanınca. Gerekenler: ortak Edge Function, alt işleyen listesi, aydınlatma ve rıza metinleri, `origin` alanı. Pencere: Koordinatör (hukuk + sunucu), Moyo Mercek, Moyo.

Sonraya bırakılanlar (karar verilmedi): olayda birden çok strateji, ortam olayları, seansta uzmanın sayımı, işaretin cihaz saati (karar sayfası "Ölçmek için gerekenler" 6–9).

---

## 8. Sınırlar, boş ve az veri durumları, deneme verisi

**Klinik sınır:**
- Hiçbir gösterge tanı, zekâ, dikkat ya da kişilik puanı değildir. Puan, sten ya da uyum puanı üretilmez.
- "Etkili oldu", "işe yaradı" yazılmaz. Tekrarlanmayan önce–sonra karşılaştırması neden göstermez.
- Ev kaydı işlevi kanıtlamaz; hipotez seansta sınanır.
- Karşılaştırma yalnız çocuğun kendi önceki haftalarıyla yapılır; norm yoktur.
- Uzman verisi yalnız ebeveyn rızasıyla görülür; paylaşım bitince rapor açılmaz. Aileye gönderilmiş rapor ailede kalır (40.2).

| Durum | Davranış |
|---|---|
| Paylaşım yok ya da bitti | Rapor açılmaz: "Bu aileyle paylaşım açık değil." |
| Hedef davranış yok | Bölüm 1, 3 ve 4 yerine tek satır: "Hedef davranış yok; Davranışlar ve Olaylar'dan ekleyebilirsiniz." Özet yalnız rutinle. |
| Davranış var, pencerede olay yok | Kart yerine satır: "{ad}: bu dönemde kayıt yok"; kayıt kapalıysa "Ebeveyn kaydı kapalı". |
| < 6 hafta veri | Grafik çizilir. Değerlendirme: "Kayıt {n} hafta; karşılaştırma için en az 6 hafta gerekir." Öneri yazılmaz. |
| 6–11 hafta | R3 seyir cümlesine "(erken)" eklenir. |
| Rutin yok | Bölüm 2 yerine satır: "Rutin yok." |
| Adımda < 10 planlı gün | Dambılda "az veri", sınıf yok. |
| < 15 olay ya da < 30 gün | Isı haritası yok: "Zaman dağılımı için kayıt az ({n} olay)." |
| Strateji alanı dolu < 10 olay | Bölüm 4 yerine satır; satır < 5 olay ise "—". |
| Pencere 1 Aralık 2026'dan önce başlıyor | "Geri aldı" önceki günler için "—"; dipnot: "durum izi 1 Aralık 2026'dan beri". |
| Eksik kayıt haftası ≥ N/2 | Kayıt yeterliliğinde uyarı; Ö1'in sonuna "Kayıt az olduğu için değerlendirmeler temkinli okunmalı." |
| R2: dönemde hiç kayıt yok | Özet: "Son seanstan bu yana kayıt yok." Kartlar yok; hatırlatıcılar durur. |
| Örnek aile (Mercek `sample.ts`) | Rapor örnek veriden üretilir; aileye gönderme yok (mevcut kural). |

**Deneme verisi önerisi** (Moyo Mercek):
- Önizleme deneme veritabanına (`preview/demo-*.ts`) karar sayfasındaki örneğin verisi eklenir: Deniz, 12 hafta, 3 hedef davranış, 2 rutin, 5 adım, 66 + 35 + 44 olay. Beklenen cümleler sayfadakilerle aynıdır (Aşama 1'de R2 yerine R2a).
- Birim test, ör. `tests/trendReport.test.mjs`, kural çıktılarını bu dosyadaki şablonlarla karşılaştırır:
  1. Tam örnek.
  2. 3 haftalık veri.
  3. Hedef davranış yok.
  4. Bütün değişimler eşik altında.
  5. Pencere 1 Aralık 2026'dan önce (iz yok).
  6. Tepkisi boş olaylar.
  7. Çok türlü davranış (sıklık + süre).
  8. Artış ve ABC yok (R13).
  9. Ustalık karşılandı.
  10. Tek sayıda hafta (R2a ortası).
- PDF denetimi: uzman ve aile görünümü, koyu tema; sayfa sayısı ve "Ayrıntı ekte · Ek n" numaralarının ekle eşleşmesi.
- Aşama 1b ve 2 için ortak `supabase/test`'te SQL testleri (v2 biçim kabul ve ret örnekleri, yeni tabloların RLS'i).

---

## 9. Kullanım kaydı (öneri; ortak `akislar.md` 9'a eklenir)

| Olay | Alanlar |
|---|---|
| `report.trend_open` | `weeks` |
| `report.trend_weeks` | `weeks` (uzman pencereyi değiştirdi) |
| `report.print` | `report` (`trend` / `prep`), `view` (`u` / `a`) |
| `report.share` (var) | + `v` (1 / 2) |
| `report.ai_note` | `on`, `edited` |
| `prep.open` | `cards` (kart sayısı) |

Kişisel veri, metin ve sayı değeri kaydedilmez.

---

## 10. Açık sorular

1. R1, danışan › Rapor'daki bugünkü "Ev rutini gözlem raporu"nun yerine mi geçer, yanına mı eklenir? İlerleme notu nerede kalır? Öneri: yerine geçer; ilerleme notu R1'in altında "Not oluştur" olarak kalır.
2. ~~Hedef davranış yönü (azalt / artır)~~ Karar (kullanıcı, 2 Aralık 2026): evet, varsayılan azalt (§2.4, §7 Aşama 2 iş 5).
3. Aşama 3 yapay zekâ etiketinin metni ve hukuk ön koşulları (§6.4).
4. Ebeveyn işlem günü tanımı yeterli mi? Uygulama açılışı sayılmıyor; "bugün olmadı" gelene kadar sakin hafta eksik görünebilir.
5. Pencere seçenekleri (4–26 hafta) ve 26 haftada telefon görünümü.

## 11. Aşama 1 uygulama kararları (1 Aralık 2026; Moyo Mercek penceresinin soruları, Koordinatör kararı; bu bölüm yukarıdaki şablonların önüne geçer)

**Onaylanan uyarlamalar (Moyo Mercek, dal 74a26dd):**
- **a.** R2a olumlu ve seyir aynı yönde, müdahale işareti yokken (Aşama 1): "Bugünkü yaklaşımı sürdürün." Aşama 2'de müdahale işareti varsa "Müdahaleyi sürdürün."
- **b.** Ö2, R2 yokken rutin cümlesi: "{rutin}in onay oranı ilk 4 haftadan son 4 haftaya {d} yüzde puan arttı / azaldı (bölüm 2)." ("puan" yerine "yüzde puan": oran farkı.)
- **c.** Ö3 (b), R2a olumsuz: "{davranış} son haftalarda daha sık kaydedildi / daha uzun sürdü (bölüm 1)." Bütün davranışlarda kayıt azsa Ö3: "{n} hedef davranışta karşılaştırma için kayıt az; dikkat gereken alan için erken."
- **d.** Aile strateji cümlesinin paydası tepkisi işaretlenmiş olaylardır (yüzdeyle aynı taban): "{strateji} uyguladığınız ve tepki işaretlediğiniz {n} olayın {k}'sinde {çocuk}'un tepkisi "iyi" ya da "çok iyi" oldu."
- **e.** R4 tek başına olumsuzsa (ortanca farkı eşiğin altında) etiket: "↑ Başlangıç aralığının üstünde · olumsuz". Aynı kartta "Arttı" ile "belirgin değişim yok" birlikte yazılmaz.
- **f.** Pencere 1 Aralık 2026'dan önce bitiyorsa rozet: "Geri alma kaydı bu dönemde yok (1 Aralık 2026'dan beri tutuluyor)."

**Kararlar:**
1. **"Değerlendirme" başlığı → "Bulgu"** (birden çok cümlede "Bulgular"). Alt bilgideki yasal cümle ("…tanı ya da değerlendirme değildir", `hukuk_notlari.md` M) değişmez; başlık onunla çelişmesin diye değişir. Bu belgede "Değerlendirme" bölüm adı olarak geçen her yer "Bulgu" okunur; "Öneri" aynı kalır.
2. **"Kısaca"da sayı kuralı:** ölçüm sayısı, oran ve yüzde yazılmaz; dönem uzunluğu yazılabilir ("son 12 haftada"). A2'deki "{N} haftada" geçerlidir.
3. **R2'de tekrar:** ailenin seans isteği (yeni saat önerisi, iptal, yanıt) yalnız **Hatırlatıcılar**'da görünür; özet satırlarından (S3) ve durum tablosundan çıkar. Özette yer kalırsa sıradaki madde gelir.
4. **R10 eşiği:** "30 gün" pencere uzunluğu değildir. Koşul: pencere içindeki ilk ve son olay arası **en az 28 gün (4 hafta)** ve **en az 15 olay**. 4 haftalık en kısa pencereyle uyumlu olsun diye 30 yerine 28 gün. §3.4 ve §8'deki "30 gün" bu anlamda okunur.
5. **§10 soru 1** öneriyle uygulandı: R1 bugünkü "Ev rutini gözlem raporu"nun yerine geçti; ilerleme notu R1'in altında "Not oluştur".

