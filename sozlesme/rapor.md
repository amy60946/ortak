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
| 2 | R1'de dört bölüm | 1 Hedef davranışlar · 2 Rutin adımları · 3 Zaman dağılımı · 4 Strateji ve tepki. Başta özet ("Özet ve öneriler"; 2 Aralık 2026'ya kadar "Yönetici özeti"). Veri kiti (tetikleyici, sonuç, durum başına strateji) Aşama 2'de 4. bölümün altına gelir. |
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
| birden çok tür | Öncelik: sıklık > ABC > süre (28 Aralık 2026; önce sıklık > süre > ABC). Süre yalnız tek başına seçiliyse ana değerdir; öteki durumda Ayrıntı'dadır. Neden: olay sayısı her türde vardır, sonradan süre eklenen davranışın grafiği geçmişini kaybetmez | Süre seçiliyse süre ortancası |

- Olay sayıları (zaman dağılımı, strateji, tepki) satır başınadır; `count` yalnız sıklık dizisinde kullanılır.
- **Rutin onay oranı** havuzlu hesaplanır: Σ onaylanan adım-gün ÷ Σ planlanan adım-gün. Kayıtsız hafta orana girmez (§18 madde 15).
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

- **Haftalık sütun (hedef davranış; uzman ve aile sürümü, §16.2 ve §16.3):**
  - x ekseninde 1. hafta, müdahale haftası ve son hafta yazılır; y ekseninde 3 ızgara çizgisi.
  - Müdahale başlangıcı kesikli dikey çizgidir, üstünde uzmanın verdiği ad yazar.
  - Her dönemin ortancası yatay gri çizgidir.
  - Yapılan seans x ekseninde ▲ ile gösterilir.
  - Eksik kayıt haftası taralı sütundur.
  - Başlangıç aralığı (R4) gri banttır; yalnız uzman görür.
  - Son değer etiketlidir.
- **Rutin çizgisi:** uzman ekranında ve uzman baskısında her rutin kendi grafiğinde, kendi rengiyle (§16.1). Aile sürümünde rutinler çizgi deseniyle ayrılır (düz, kesikli, noktalı), renkle değil; en çok 4 rutin. Pencere içinde eklenen ya da çıkarılan adım kesikli dikey çizgi ve "{adım} eklendi" yazısıyla gösterilir.
- **Kısa dönem görünümü: günlük (kullanıcı isteği 14 Aralık 2026; uygulama içi kartlar ve dönem grafikleri; 15 Aralık 2026 güncellemesi §13: bugün sayılmaz, dönem seçicide gün çipi, G1 ve HD1):** grafiğin gösterdiği aralık en çok 14 günse x ekseni gündür. Bu aralık iki durumda çıkar: kaydın başladığı ilk iki hafta (`dataStage`: "İlk izlenim", "Erken sinyal · 2 hafta") ya da seçilen dönemin "son 7 gün" veya "son 2 hafta" olması. Aralık 14 günü geçince grafik kendiliğinden haftalık olur; bir grafik iki ölçeği karışık göstermez. **Ek (Koordinatör, 14 Aralık 2026, Moyo Mercek uygulamasından):** izleme 14 günü geçmiş ama haftalık grafikte en az 2 değer çıkmıyorsa grafik yine son 14 günü günlük çizer. Örnek: 21 gündür izlenen, süresi yalnız son haftada yazılmış davranış; böyle olmasa grafik hiç çizilmezdi. Bulgu cümleleri haftalık hesaptan gelir ve haftalık dilde kalır; günlük grafik cümleleri değiştirmez.
  - **Değer:** gün başına bir nokta ya da sütun. Hedef davranışta o günün olay sayısı (süre türünde toplam dakika). Rutinde o günün onay oranı: onaylanan / planlanan.
  - **Kayıt yok ile 0:** ebeveynin o gün hiç işlemi yoksa gün "kayıt yok" sayılır, boş kalır. Ebeveynin işlemi var ama olay yoksa değer 0'dır. Planlanmış rutin adımı olmayan gün boştur. Bu, haftalık kuraldaki "kayıt yok, 0 değil" ilkesinin aynısıdır.
  - **Etiket:**
    - Başlıkta ölçek yazılır: "Son 14 gün · günlük", aralık 14 günü geçince "… · haftalık".
    - y ekseni adı birimi söyler: "Günlük olay", "Günlük onay %".
    - x ekseninde ilk gün, her pazartesi ve bugün yazılır (ör. "Pzt 8 Ara").
    - İçinde bulunulan gün içi boş noktadır (gün bitmedi).
  - **Haftalık ögeler günlük grafiğe taşınmaz:**
    - Dönem ortancası çizgisi, eksik kayıt haftası noktası ve R4 bandı günlük grafikte çizilmez.
    - Müdahale başlangıcı yalnız aralığın içindeyse kesikli dikey çizgi olarak çizilir.
    - Seans ▲ ile o günün üstünde gösterilir.
  - **Değerlendirme cümleleri değişmez:** günlük noktalardan yeni otomatik cümle, eğilim ya da yön rengi üretilmez. Kural cümleleri haftalık değerlerle kalır. Az veride "Ön bulgu · son 2 hafta" (son 14 gün ile önceki 14 gün) aynen sürer. Günlük grafik yalnız görseldir.
  - **R1 ve R2 raporları:** PDF ve aile sürümü en az 4 haftalık pencereyle üretildiği için haftalık kalır.
  - **Erişilebilirlik:** `aria-label` günleri ve değerleri sayar, boş günleri "kayıt yok" diye okur.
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
3. Özet ve öneriler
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
- Kapalı **Ayrıntı:** sayılar ve tablolar. Yöntem satırı (kural kodları), dayanak ve "kaynak: …" notu yazılmaz (kullanıcı kararı 2 Aralık 2026, §12); kurallar bu belgededir, rapor okuyana kural kodu göstermez.

Uzman ve aile görünümü aynı ekranda bir anahtarla değişir. **7 Aralık 2026 (kullanıcı kararı): Moyo Mercek'te "Aile görünümü" anahtarı şimdilik gizli** (`ReportTab` `FAMILY_VIEW = false`; kod ve aile sürümü durur, geliştirme sürer). "Aileye gönder" durur ve raporun aile için yazılmış sürümünü gönderir; onay penceresi bunu söyler. "Hangi durumda hangi strateji?" (§3.6) tablosunda stratejiler durum satırının altında açılır kapanır.

### 3.0 Başlık ve kayıt yeterliliği

- **Başlık:** "Davranış trendi" · çocuk adı ve yaşı · dönem ("4 Ocak – 28 Mart 2027, 12 hafta") · hazırlanma tarihi · uzman adı ve unvanı.
- **Kayıt yeterliliği** (yalnız uzman, rozetler):
  - "{n} olay, {k} hedef davranış"
  - "Ebeveyn {g} günün {i}'sinde işlem yaptı"
  - Uyarı rozetleri:
    - "Tetikleyici serbest metin" (Aşama 1'de her zaman)
    - "'Yapamam' nedeni boş" (pencerede `decline_reason` dolu "Yapamam" yoksa)
    - "Geri alma kaydı {tarih}'ten beri tutuluyor" (pencere 1 Aralık 2026'dan önce başlıyorsa; 7 Aralık 2026'ya kadar "Durum izi {tarih}'ten beri")
    - "Haftaların yarısından çoğunda kayıt az" (eksik kayıt haftası ≥ N/2)

### 3.1 Özet ve öneriler

Kullanıcı kararı 2 Aralık 2026 (§12): ad **"Özet ve öneriler"** (önceki "Yönetici özeti"), sunum **etiketli satırlar** (önceki Ö1–Ö5 cümleleri). Yalnız uzmanda görünür, kurallarla üretilir ve PDF'te tek başına okunur. Başlık: "Özet ve öneriler · son {N} hafta".

Her satır bir etiket ve karşısında kısa bir listedir; satır yalnız içeriği varsa yazılır, "Seansta" her zaman yazılır. Sıra sabittir:

| Etiket | Ne girer | Biçim |
|---|---|---|
| **Olumlu** | Sonucu olumlu hedef davranışlar (R2, yoksa R2a; R4 olumsuz olan girmez) ve onay oranı artan rutinler (R7 dönem karşılaştırması) | Adlar virgülle. Rutinde arada azalma olduysa not: "({h1}.–{h2}. haftalarda azaldı, yeniden artıyor)" |
| **Olumsuz** | R4 olumsuz hedef davranış: "({k}. haftadan beri başlangıç aralığının üstünde / altında)" (28 Aralık 2026; "artıyor" yazılmaz, aralığın üstünde kalırken düşüyor olabilir), başlangıç haftası yoksa "(başlangıç aralığının üstünde / altında)" · R2 ya da R2a olumsuz hedef davranış: "(daha sık kaydedildi / daha uzun sürdü)" · onay oranı azalan rutin: "(onay azaldı)" · son haftaya kadar süren azalma (R7): "(onay son haftalarda azalıyor)" · "Gerileyen" adım ve en az 10 puan düşen "Desteğe ihtiyaç duyan" adım: "{adım} adımı" | Ad + parantez içinde kısa not |
| **Değişmedi** | Belirgin değişim olmayan hedef davranışlar ve 10 puandan az değişen "Desteğe ihtiyaç duyan" adımlar ("{adım} adımı") | Adlar virgülle |
| **Kayıt az** | Karşılaştırma için kaydı yetmeyen hedef davranışlar; eksik kayıt haftası ≥ N/2 ise sonuna "Haftaların yarısından çoğunda kayıt az; değerlendirmeler temkinli okunmalı." | Yalnız böyle bir durum varsa |
| **Örüntü** | R10 yoğunlaşma: "Olaylar en çok {küme} {bölüm}." · R11 "genelin üzerinde" stratejisi: ""{strateji}" olumlu tepkiyle genelden daha sık birlikte görüldü." | Hangisi varsa; ikisi de yoksa satır yok |
| **Seansta** | Dikkat gereken ilk iki konunun eylemi. Öncelik: (a) R4 olumsuz, (b) R2 ya da R2a olumsuz, (c) desteğe ihtiyaç duyan adım, (d) rutinde son haftaya kadar süren azalma. Hiçbiri yoksa olumlu ilk davranış için ""{davranış}" için müdahaleyi / bugünkü yaklaşımı sürdürmeyi konuşun." O da yoksa "Kayıtları aileyle birlikte gözden geçirin." | En çok iki cümle; ekranda ve baskıda açık zeminli son satır |

Kurallar:
- **Sayı:** özetin tamamında en çok **bir** anahtar sayı, ait olduğu adın yanında parantez içinde: en güçlü R2 sonucu ("(%40 azaldı)"), R2 yoksa en büyük rutin farkı ("(19 yüzde puan arttı)"). Hafta numaraları sayı sayılmaz. Özet yeni sayı üretmez; her sayı bölümünde de vardır.
- **Uzunluk:** bir satırda en çok 5 ad; fazlası "ve {n} konu daha".
- **Bağlantı:** ekranda hedef davranış adı bölüm 1'e, rutin ve adım adı bölüm 2'ye, zaman kümesi bölüm 3'e, strateji adı bölüm 4'e götürür (web'de ve iPhone / iPad'de o bölüme kaydırır). Kâğıtta bağlantı olmadan okunur; "bölüm n" yazısı yoktur.
- **Dil:** §2.7 geçerlidir. Etiketler kaydın yönünü söyler ("Olumlu" = kayıt hedeflenen yönde değişti); çocuk ya da aile için hüküm değildir.
- **Kısa özet (danışan › Gelişim):** aynı özetin Olumlu, Olumsuz, Değişmedi ve Seansta satırları + "Raporun tamamı ›". Örüntü ve Kayıt az yalnız raporda. Bölümün **en üstünde** durur; Dönem seçici (4 / 8 hafta) ve onun göstergeleri altındadır.

Örnek (örnek aile, 12 hafta): Olumlu "Ekranı kapatırken ağlama (%40 azaldı), Yatma saati direnci, Sabah rutini, Akşam rutini" · Olumsuz "Kardeşine vurma (8. haftadan beri artıyor)" · Değişmedi "Çanta hazırlama adımı" · Seansta ""Kardeşine vurma" için artışın başladığı dönemde evde neyin değiştiğini sorun. "Çanta hazırlama" adımını küçültmeyi ya da saatini değiştirmeyi konuşun."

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

### 3.1a Konu kartı, izleme listesi ve iğne (kullanıcı kararı 7 Aralık 2026: "C: B ve isteyene iğne", "seans penceresinde de")

Her hedef davranış ve her rutin bir **konu**dur ve dört yerde **aynı kapalı kartla** gösterilir: Gelişim › Özet (izleme listesi), Ev Rutinleri (kapalı rutin kartı), Seans › Hazırlık › Bak, Davranış › Hedef davranışlar (çizgisiz). Yeni hesap yoktur; sayılar raporun (§3.2, §3.3) ve rutin kartının (§3.3a) sayılarıdır. Hesap `clinic-app/src/lib/topics.ts` (saf, testli). Aileye gitmez.

- **Kart:** solda ad, altında kısa satır (hedef davranış: "{kayıt türü} · {azaltılacak / artırılacak}"; rutin: "{n} adım, {tekrar}"); sağda **tek büyük değer** + küçük açıklaması (hedef davranış: son tam haftanın değeri, "{n} olay" ya da "{x} dk", "son hafta"; rutin: "%{oran}", "son 7 gün"). Altında ölçeksiz küçük çizgi ({N} hafta) ve "{N} hafta  {değişim}": hedef davranışta dönem ortancaları "{a} → {b}" (R2 / R2a), rutinde "%{ilk 4 hafta} → %{son 4 hafta}" (R7); yanında raporun etiketi (renk yalnız etikette; "Değişmedi" ve "Az veri" nötr). Karşılaştırma yapılamıyorsa "kayıt az".
- **Çizgi çizilemiyorsa** (üç haftalık değerden az): çizgi yeri boş kalır (7 Aralık 2026 ikinci tur: "Örnek gösterim" kalktı, §8a). Hedef davranışlar listesinde çizgi hiç yoktur; etiket adın altındadır.
- **İzleme listesi** (Gelişim › "Özet" sekmesi; sekmenin önceki adı "Gelişim", menü adı "Gelişim" aynı): en üstte açık lacivert **"Seansta"** kutusu (§3.1'in "Seansta" satırı; kullanıcı kararı: Olumlu / Olumsuz / Değişmedi satırları kartların etiketleriyle verildiği için kalktı, "Seansta" kaldı), "Hedef davranışlar · son {N} hafta" ve "Rutinler" başlıkları altında konu kartları (sıra raporun sırası; puanla sıralama yok), "Raporun tamamı ›". Altında dönem seçici ve eski göstergeler durur.
- **Konuya dokununca** (telefon ve iPad görünümü): alttan pencere; başlıkta ad ve **"İğnele" / "İğneli"**; içerik raporun o bölümü (hedef davranış: grafik, Bulgu, Öneri, Ayrıntı; rutin: o rutinin çizgisi, o rutine ait Bulgu / Öneri cümleleri ve adım karşılaştırması). Yana kaydırma ya da alttaki "‹ i / N ›" sıradaki konuya geçer. **İçerik rapordakinin aynısıdır; grafik zorunlu değildir** (çizilemeyen konuda metin kalır).
- **İğne:** danışan başına bir konu; **cihazda saklanır** (`clinic.pin.v1.<bağ>`), sunucuya ve aileye gitmez. İğnelenen konu danışanın bütün bölümlerinde alt çubuğun üstünde **hap** olur (iğne simgesi, ad, değer, küçük çizgi); dokununca aynı pencere açılır. Konu arşivlenir ya da kaybolursa hap görünmez.
- **Seans penceresi (T2):** iğnelenen konu seans ayrıntısının altında da durur; dokununca içerik **aynı pencerenin içinde** tam alan açılır ("Seansa dön"), ikinci pencere açılmaz. Bak satırındaki konuya dokunmak da aynı yeri açar ve oradan iğnelenebilir.
- **Web (geniş düzen):** hap yok; izleme listesi solda (360 px), seçilen konunun içeriği sağda.
- **Bak satırları** (§4.2) aynı kartla çizilir: değer ve değişim §4.2'deki gibidir (dönem "son {N} gün"); konunun 12 haftalık çizgisi varsa görünür.
- Moyo Ebeveyn'de hap yoktur (kullanıcı kararı 7 Aralık 2026).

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
| Kanıt düzeyi (CDC, 13 Aralık 2026) | R2 ya da R2a olumlu, sonraki dönem ≥ 5 hafta, muhafazakâr çift ölçüt (Fisher, Kelley ve Lomas 2003) karşılanmadı | Değerlendirmeye eklenir: önceki dönemde de aynı yönde eğilim varsa "Bu {azalma/artış/kısalma/uzama} henüz kesin değil: {müdahale öncesinde de / ilk haftalarda da} {…} vardı; o eğilimin sürmesi olabilir.", yoksa "Bu {…} henüz kesin değil: {müdahale sonrası/son} {n} haftanın {k}'si önceki düzeyin ve eğilimin ötesinde (en az {g} gerekir)." Öneri: "{Müdahaleyi / Bugünkü yaklaşımı} sürdürün; değişimin oturduğunu görmek için kaydı 2–3 hafta daha izleyin." Özet "Olumlu" satırında ad "(henüz kesin değil)" notuyla. Olumsuz bulgu çekincesiz kalır; ölçüt her karşılaştırmada Ayrıntı'da: "Çift ölçüt (CDC): …" | Önceki dönemin ortalama ve en küçük kareler eğilim çizgileri, beklenen yöne 0,25 SD kaydırılır; sonraki dönemde ikisinin de ötesindeki hafta sayısı tek yönlü binom (p = ,5) ile p < ,05. Rutin onay oranında uygulanmaz (oran %100'le sınırlı; ilk haftalar öğrenme dönemi). Kod `trendCore.ts` `cdc`, `binomNeed` |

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
8. R15 tablosu (Aşama 2): Akşam · Olay · Akşam başına olay; satırlar adım onaylandı / onaylanmadı ya da işaretlenmedi / bütün. **Döneme birden çok adım bağlıysa (7 Aralık 2026; `clinic_behavior_phases.task_ids`, `akislar.md` 24.1):** her adım ayrı hesaplanır (koşul adım başına aynı: son 4 haftada 10 olay ve adımın 20 planlı günü), tablolar bağlama sırasıyla ve en çok üç tane yazılır, başlık "Rutinle aynı gün · {adım}" olur (tek adımda başlık "Rutinle aynı gün" kalır); "{adım}ı sürdürün" önerisi eşleşen ilk adım için bir kez yazılır. Adımlar birleştirilip tek sayı yapılmaz (payda adımın kendi planlı günleridir). Aynı haftaya düşen işaretlerin adımları birleşir.
9. (Kalktı, 2 Aralık 2026) "n ve kaynak" notu ve yöntem satırı yazılmaz; tablolar durur. Müdahale varsa şu not kalır: "'Müdahale işe yaradı' denmez: tekrarlanan bir karşılaştırma yok."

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
    | Desteğe ihtiyaç duyan | Son 4 hafta < %60 ve artış < 10 puan (düşenler dahil) |
    | Gerileyen | Son 4 hafta %60–79 ve düşüş ≥ 10 puan (Oguz'un kararı 24 Aralık 2026) |
    | Değişmedi | Öteki durumlar |

    Adım pencerede başladıysa "ilk 4 hafta" adımın ilk 4 haftasıdır.
  - **Günün son durumu:** planlı gün = onay + "Yapamam" + ret ya da tekrar dene + onay bekliyor (`pending`) + işaretlenmedi (satır yok).
  - **Geri aldı (R9):** `completion_events` `event = 'undo'` ve `old_status = 'pending'` olay sayısıdır; günün son durumundan ayrıdır. İzden önceki günlerde "—" yazılır.

**Değerlendirme şablonları:**
- Dönem: "{rutin} rutininin onay oranı ilk 4 haftada %{a}, son 4 haftada %{b}: {arttı/azaldı} ({olumlu/olumsuz})." Eşik altıysa "… : belirgin değişim yok."
- R7: "{rutin} {"{adım} eklendikten sonra "}{h1}.–{h2}. haftalarda {d} puan {azaldı/arttı} ({olumsuz/olumlu})." Seyir son haftada bitiyorsa "son {k} haftada" yazılır.
- R8 ve R9: "Yerleşen adım: {adlar}. Gelişen adımlar: {adlar}. Gerileyen adım: {ad}. Desteğe ihtiyaç duyan adım: {ad}; belirgin değişim yok (10 puan ve üstü düşen varsa bu söz yazılmaz){ ve "Yaptım"ı geri alma en çok bu adımda (Ayrıntı)}." Boş sınıf yazılmaz.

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
- Yöntem satırı yazılmaz (2 Aralık 2026).

**Aile:**
- "Bu dönemde" cümleleri:
  - Rutin yönü A2 diliyle yazılır. R7 olumsuz ve sonra olumlu seyirde: "{rutin} {adım} eklendikten sonra birkaç hafta daha az tamamlandı, son haftalarda yeniden artıyor."
  - Adım: ""{yerleşen adım}" adımı artık neredeyse her gün yapılıyor. "{desteğe ihtiyaç duyan}" adımı hâlâ en zorlayıcı adım."
- Dambıl ailede görünür. Sayım tablosu görünmez.

### 3.3a Ev Rutinleri ekranı: rutin kartları (kullanıcı kararı 2 Aralık 2026, "R2" + dikkat satırı)

Danışan › Ev Rutinleri raporun bölüm 2'siyle **aynı veriyi ve aynı kuralları** kullanır; sekme yoktur (önceki Haftalık · Zaman içinde · Oranlar kalktı), tek sayfadır. Aileye gitmez.

- **Dikkat satırı** (sayfanın başında, tek satır): "Desteğe ihtiyaç duyan adım(lar): {adım} ({rutin}), …". Yalnız R8 sınıfı "Desteğe ihtiyaç duyan" olan adımlar; sıra kartların sırasıdır, **puanla ya da "kötüden iyiye" sıralama yoktur**. Böyle adım yoksa satır görünmez. Ada dokununca adımın gün gün geçmişi açılır.
- **Rutin kartı** (her rutin bir kart; `routine_id` boş adımlar "Rutin dışı adımlar" kartı, en sonda; sıra bölüm 2'deki gibi planlı adım-günü çok olan önce):
  - Başlık: rutinin adı · "{n} adım, {her gün / hafta içi / hafta sonu / haftada k gün}" (adımların tekrarı aynı değilse yalnız "{n} adım").
  - **Son 7 gün:** kartın büyük yüzdesi = son 7 tam günde (dün dahil, **bugün sayılmaz**) onaylanan adım-gün ÷ planlanan adım-gün.
  - **{N} hafta çizgisi:** raporun varsayılan penceresindeki (12 hafta) haftalık onay oranı, ölçeksiz küçük çizgi; yanında "%{ilk 4 hafta} → %{son 4 hafta}" (R7 dönem karşılaştırması; karşılaştırma yapılamıyorsa "kayıt az").
  - **Adım satırları** (kart açıkken): Adım (+ etiket: Yerleşen · Gelişen · Desteğe ihtiyaç duyan renkli; "Değişmedi" ve sınıf için kaydı yetmeyen adımda "Az veri" nötr gri; her satırda bir etiket) · **Son 7 gün** (gün başına bir kutu) · **4 hafta** (raporun son 4 haftası: onaylanan ÷ planlanan gün).
  - Kutular: dolu = onaylandı · açık dolu = onay bekliyor ("Yaptım" dedi) · kesikli çerçeve = işaretlenmedi · kırmızı çerçeve = "Yapamam", ret ya da tekrar dene · alt çizgi = planlı değil. Ayrım yalnız renkle değil biçimledir; açıklaması açık kartın altında gösterge satırındadır, satırın sonunda "Bugün sayılmaz" yazar (7 Aralık 2026 ikinci tur: "Kutular {gün} – {gün} …" paragrafı kalktı).
  - Kartta yalnız **süren** adımlar görünür (son 4 haftada, bugün dahil, en az bir planlı günü olan). Biten adım raporda kalır.
- İlk kart açık, ötekiler kapalı gelir (web'de birden çok kart varsa iki sütun, ilk ikisi açık; tek kart satırı tek başına doldurur); kapalı kartta başlık, yüzde ve çizgi görünür.
- Adıma dokununca adım ayrıntısı (son 12 hafta gün gün: durum, "Yapamam" nedeni, ebeveynin notu, motive etmek).
- Sayfanın altında: **"Rutin analizi · son 12 hafta"** ("Raporda aç ›" kalktı, kullanıcı kararı 7 Aralık 2026 ikinci tur) (§3.3b; 7 Aralık 2026'ya kadar kapalı gelen ham listeler). "Zaman içinde"deki süzgeçler (ekleyen, günün bölümü, beceri) ve dönem seçici (4 / 8 hafta) bu ekranda yoktur.
- Üstte tek satır "{n} rutin · {m} adım" (sağ ucunda küçük **"Örnek veri"** düğmesi, §8a), altında "+ Aileye öner" ve "Önerdiklerin (n)" (7 Aralık 2026'ya kadar "Gönderilenler"). "İndir (CSV)" kalktı (kullanıcı kararı 7 Aralık 2026).
- **7 Aralık 2026:** kapalı rutin kartı **konu kartı**dır (§3.1a). Gün kutuları yalnız kart açıkken görünür; açıklaması (dolu, açık dolu, kesikli, kırmızı, alt çizgi) açık kartın altında tek satırdır ve adım ayrıntısındaki gün gün listede **aynı kutular** kullanılır.

### 3.3b Ev Rutinleri alt analizi (7 Aralık 2026)

Kullanıcı isteği (madde 16): Ev Rutinleri sayfasının altındaki kapalı "Beceri alanı, "Yapamam" nedenleri, ebeveyn notları · son 12 hafta" bölümü (ham listeler) kalktı; yerinde **"Rutin analizi · son 12 hafta"**: tek beyaz kartta dört kapalı satır. Aileye gitmez. Hesap `clinic-app/src/lib/routineInsights.ts` (saf, kural tabanlı, yapay zekâ yok), ekran `src/screens/client/RoutineInsights.tsx`.

- **Pencere:** raporun varsayılan penceresi (`trendWindow(bugün, 12)`: geçen pazara kadar 12 tam hafta). İlk 4 hafta / son 4 hafta = pencerenin ilk ve son 28 günü; ilk 6 hafta / son 6 hafta = pencerenin iki yarısı. Pencere dışındaki kayıt sayılmaz.
- **Satır (kapalı):** solda başlık, altında renkli etiket (olumlu yeşil · olumsuz koyu sarı · değişmedi / az veri nötr); sağda tek sayı (kalın) + kısa açıklama (gri); en sağda ok. Aynı anda bir satır açık; hepsi kapalı gelir. Dokunma alanı en az 48.
- **Satır (açık):** "Bulgu(lar)" ve "Öneri(ler)" (raporun bölüm kartlarıyla aynı görünüm), altında birkaç kısa satır (ad · değer · küçük not); ret bölümünde "Ebeveynin notları".
- **Kayıt az:** etiket ve sayı görünmez; açılınca yalnız neyin gerektiği yazar (örnek için sayfadaki "Örnek veri" düğmesi, §8a).
- Cümlelerde çocuğun adı geçmez; adım adları tırnak içinde; sayılar tamsayı, oranlar "%{tamsayı}".
- **Ortak küme kuralı** (C ve D): bir adımda / bir gün bölümünde **en az 3 kayıt ve toplamın ≥ %40'ı** varsa küme sayılır. Gün bölümü adımın hatırlatma saatinden (sabah < 12, öğle < 17, akşam < 21, gece; saat yoksa gün bölümü yok). Hafta sonu (Cmt–Paz) en az 3 ve ≥ %40 ise "Çoğu hafta sonunda."; hafta içi yalnız en az 3 ve ≥ %80 ise "Çoğu hafta içinde.".

**A. Beceri alanı** (adımın becerisi; yoksa "Diğer")
- Her alan için ilk 4 ve son 4 haftada planlı ve onaylanan adım-günleri; oranlar a, b. Yön `rateDir(a, b)` (≥ 5 puan) yalnız iki uçta da **≥ 10 planlı adım-günü** varsa; değilse "az veri".
- Satırlar: alan · "%a → %b" (ilk 4 haftada 10 planlı adım-günü yoksa yalnız "%b") · etiket (artış olumlu; karşılaştırma yapılamıyor ama son 4 hafta yeterliyse etiket yazılmaz; son 4 hafta da yetersizse "az veri").
- Başlık sayısı: son 4 haftada en düşük oranlı alanın "%b"si (yalnız son 4 haftada ≥ 10 planlı günü olan alanlar), açıklaması alanın adı; etiket o alanınki (karşılaştırma yapılamıyorsa etiket yok).
- Bulgu: yönü olan her alan için "{Alan}: onay oranı ilk 4 haftada %a, son 4 haftada %b: arttı (olumlu)." / "… azaldı (olumsuz)."; en düşük alan **%60'ın altındaysa** "En düşük onay oranı {Alan} alanında (%b){küme}." Küme: son 4 haftada o alanın kaçan (planlı, onaylanmamış) adım-günü **en az 5** ise ve bunların **≥ %60'ı** aynı rutinde ve / veya aynı gün bölümündeyse ": kaçan günlerin çoğu {rutin} içinde, {gün bölümü} saatlerinde". Hiçbiri yoksa "Beceri alanlarında belirgin değişim yok."
- Öneri (en çok 2): en düşük alan < %60 ya da azaldıysa "{Alan} adımlarını küçültmeyi ya da saatini değiştirmeyi aileyle konuşun."; son 4 haftada ≥ %90 ve ≥ 20 planlı günü olan başka alan için "{Alan} alanında hatırlatmayı azaltmayı konuşun."
- Kayıt az: hiçbir alanda son 4 haftada 10 planlı adım-günü yoksa ("Bir beceri alanında son 4 haftada en az 10 planlı adım günü olunca görünür.").
- Hiçbir alanda karşılaştırma yapılamıyorsa Bulgu: "İlk 4 haftayla karşılaştırmak için yeterli planlı gün yok; son 4 haftanın oranları aşağıda."; karşılaştırma var ama yön yoksa "Beceri alanlarında belirgin değişim yok."

**B. Motive etme zorluğu** (ebeveynin Moyo'daki incelemede isteğe bağlı yanıtı "Motive etmek ne kadar zordu?": 1–2 kolay, 3 orta, 4–5 zor)
- Satırlar: Kolay · Orta · Zor sayıları. Başlık sayısı "{zor} / {yanıt}", açıklaması "zor yanıt".
- Eğilim: ilk 6 hafta ile son 6 haftanın ortalaması, her yarıda **≥ 5 yanıt**, fark **≥ 0,5**: düşüş "↓ Kolaylaşıyor · olumlu", artış "↑ Zorlaşıyor · olumsuz"; aksi "= Değişmedi" ya da "az veri".
- Bulgu: "Ebeveyn {n} incelemede yanıt verdi: {k} kolay, {o} orta, {z} zor." + varsa "Son 6 haftada motive etmek kolaylaşıyor (olumlu)." / "… zorlaşıyor (olumsuz)." + en çok "zor" alan adım **≥ 3** ve bütün "zor"ların **≥ %40'ı** ise "Zor yanıtların {k} tanesi "{adım}" adımında{, çoğu {gün bölümü} saatlerinde}." (gün bölümü "zor"ların ≥ %60'ını taşıyorsa).
- Öneri (yalnız zor ≥ 3): adım kümesi varsa ""{adım}" adımına başlamayı kolaylaştıran bir ilk hareketi (ör. birlikte başlamak) aileyle konuşun.", yoksa "Motive etmenin zor olduğu adımlara başlamayı kolaylaştıran bir ilk hareketi (ör. birlikte başlamak) aileyle konuşun."
- Kayıt az: < 5 yanıt ("Ebeveyn incelemede bu soruyu en az 5 kez yanıtlayınca görünür.").

**C. "Yapamam" nedenleri**
- Satırlar: her neden (Zor geldi · Vaktim yok · İstemedim · Başka · Neden belirtilmedi) "{k} kez", çoktan aza, sıfırlar yazılmaz. Başlık sayısı "{n} kez", açıklaması ""Yapamam"".
- Etiket: toplam **≥ 10** ise `countDir`(ilk 6 hafta, son 6 hafta) (azalma olumlu), değilse "az veri".
- Bulgu: bir neden ≥ 3 ve ≥ %40 ise "Çocuk {n} kez "Yapamam" dedi; en sık neden: {neden} ({k})."; değilse "Çocuk {n} kez "Yapamam" dedi; nedenler dağınık." + küme cümleleri: "{k} tanesi "{adım}" adımında.", "Çoğu {gün bölümü} saatlerinde.", "Çoğu hafta sonunda." / "Çoğu hafta içinde.".
- Öneri (baskın nedene göre): zor geldi → "Adımı küçültmeyi (ör. ilk hareketi ayrı adım yapmak) aileyle konuşun."; vaktim yok → "Adımın saatini ya da gününü değiştirmeyi aileyle konuşun."; istemedim → "Adımın sırasını ya da zamanını çocuğun seçmesini aileyle konuşun."; başka, belirtilmedi ya da baskın neden yok → "Nedenini seansta sorun.". Adım kümesi varsa başına adım: ""{adım}": adımı küçültmeyi …".
- Kayıt az: < 3 kayıt ("En az 3 "Yapamam" kaydı olunca görünür.").

**D. Ebeveynin onaylamadıkları** (durum "onaylanmadı" ya da "tekrar dene")
- Satırlar: en çok onaylanmayan üç adım "{k} kez". Başlık sayısı "{n} kez", açıklaması "onaylanmadı"; etiket C'deki gibi (azalma olumlu).
- Ebeveynin notları: notu olan son 5 kayıt, yeniden eskiye ("9 Kas · {adım}: {not}").
- Bulgu: "Ebeveyn {n} kez onaylamadı; {m} tanesinde not yazdı." (not yoksa "hiç not yazmadı") + küme cümleleri (C'deki gibi: adım, gün bölümü, hafta sonu / içi).
- Öneri: adım kümesi varsa ""{adım}" adımında neyin "yapıldı" sayılacağını aileyle netleştirin.", yoksa "Onaylanmayan adımlarda beklentiyi seansta netleştirin."
- Kayıt az: < 3 kayıt ("En az 3 onaylanmayan kayıt olunca görünür.").

### 3.4 Bölüm 3 · Zaman dağılımı (yalnız uzman; aileye tek cümle)

- **Kaynak:** hedef davranışlara bağlı `behavior_incidents` (`occurred_at`).
  - "Diğer bildirilen olaylar" (`behavior_id` boş) ve `abc_events` haritaya girmez; sayıları Ayrıntı'da yazılır.
- **Gün bölümü:** ortak `durumlar.md` §9 aralıklarıyla belirlenir: sabah 05–11, öğle 11–16, akşam 16–21, gece 21–05 (Mercek `dayPart`). Olay kendi takvim gününe yazılır.
- **R10:** pencere içindeki ilk ve son olay arası en az 28 gün ve en az 15 olay (tek değer §13.6; 4 haftalık dönemde sağlanmaz).
  - Hücre değeri olay sayısıdır. Ortalama = toplam ÷ 28.
  - Öne çıkan hücre: ≥ 2 × ortalama ve ≥ 5 olay.
  - Yoğunlaşma: bir küme ile gün bölümünün birleşimi (hafta içi Pzt–Cum ya da hafta sonu) olayların ≥ %40'ını içerir.
- **Değerlendirme:** "Olaylar {küme} {bölüm}larında yoğunlaştı: {n} olayın {k}'si. {günler} {bölüm}ları ortalamanın iki katını aştı (koyu hücreler)." Yoğunlaşma yoksa: "Olaylar gün ve saatlere dağılmış; öne çıkan zaman yok."
- **Öneri:**
  - "Bu {sayı} {bölüm}ın ortak yanını sorun: kurs, ekran süresi, kim evde."
  - Bir küme × bölüm olaylarının ≥ %60'ı tek davranışsa ek: "{küme} {bölüm} olaylarının çoğu "{davranış}". Olası ortam olayı (hipotez): {küme} {bölüm} programın değişmesi (ör. {örnek}). Aileye sorarak sınayın."
  - Örnek: gece → "yatma saati", sabah → "uyanma saati", öğle → "ev dışı etkinlik", akşam → "ekran ve yemek saati".
- **Ayrıntı:** ortam olayının tanımı · olaysız günlerin kaydedilmediği (Aşama 2) · gün bölümü aralıkları · haritaya girmeyen kayıt sayıları. Yöntem ve dayanak satırı yazılmaz (2 Aralık 2026); R10'un dayanağı bu belgede kalır: Touchette 1985, Kahng 1998, Kennedy ve Itkonen 1993.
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
  - Yöntem satırı yazılmaz (2 Aralık 2026).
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

Yalnız uzman okur ve aileye gitmez. Kullanıcı kararı 2 Aralık 2026 (§12, "H1" + gündeme ekle): ekran **üç sabit bloktur**, her seansta aynı sırada; telefon, iPad ve web'de sıra aynıdır:
1. Başlık
2. **Bak** (konu · son dönemin değeri · yön)
3. **Sor** (en çok üç soru; "+ Gündem")
4. **Hatırla** (hatırlatıcılar)
5. Ayrıntı (kapalı): durum tablosu, "seanstan sonra" satırları, sayımlar
6. Alt bilgi

Hedef: bir dakikada okunması. (Önceki düzen: Özet S1–S3, kartlar, durum tablosu, hatırlatıcılar. Kart seçme kuralları ve durum tablosu aynen geçerlidir; yalnız sunum değişti.)

### 4.1 Başlık

"Seans › Hazırlık · {seans tarihi, saati} · dönem: son seanstan ({tarih}) bu yana {N} gün, önceki {N} günle". Seans yoksa: "dönem: son {N} gün, önceki {N} günle".

### 4.2 Bak

Başlık "BAK · son {N} gün", sağında "önceki {N} güne göre". Her satır: **ad · son dönemin değeri · değişim**. Telefonda (dar ekran) satır iki satırdır: üstte ad, altında "değer · değişim" (ad dar sütunda bölünmesin).

- **Önce konular** (§4.3'ün seçtiği kartlar, aynı sırayla; ad kalın), sonra öteki hedef davranışlar ve rutinler (değişenler önce, olumsuz olan olumludan önce).
- **Değer:** hedef davranışta "{n} olay" ya da "{x} dk" (ana ölçü), rutinde ve adımda "%{oran}", kayıt tutmada "{i} / {N} gün".
- **Değişim** (H1, §4.4): "↑ {önceki}'den, olumsuz" · "↓ {önceki}'den, olumlu" · "= değişmedi" · "= değişmedi, yüksek" · "az veri". Kart türüne göre: R4 tek başına "↑ aralığın üstünde, olumsuz" · adım "desteğe ihtiyaç duyan adım" · durum "olumlu tepki payı en düşük" · strateji "genelin altında" · sessizlik "işlem günü az".
- Olumlu ve olumsuz, yön etiketlerinin renkleriyle yazılır (§2.5); ok ve sözcük renkten bağımsız okunur.
- **Açık gelenler:** konular ve değişen satırlar (toplam en çok 5 satır). Ötekiler tek satırda toplanır: "+ {n} konu: değişmedi ya da az veri" (dokununca açılır).
- Boş durumlar: kayıt yoksa "Son seanstan bu yana kayıt yok.", satır yoksa "Bu dönemde öne çıkan konu yok."

### 4.2a Sor

Başlık "SOR · bu seansta". §4.3'ün seçtiği kartların **soru** cümleleri, numaralı (en çok 3). Kart yoksa: "Bu dönemde öne çıkan konu yok." (kayıt da yoksa "Kayıt olmadığı için soru yok.").

- **"+ Gündem":** sorunun yanındaki düğme soruyu tek dokunuşla **seans gündemine** ekler (`clinic_session_records.agenda`, bugünkü kendiliğinden kayıtla yazılır); eklenen soruda düğmenin yerinde "✓ Gündemde" yazar. Gündem yalnız uzmanındır, aileye gitmez. Seans dışı açılışta (ör. baskı) düğme yoktur.
- Kartların **"Seanstan sonra"** cümleleri Ayrıntı'dadır (baskıda sorunun altında).

### 4.3 Konu seçimi (en çok 3 konu; Bak'ın ilk satırları ve Sor'un soruları)

Konular aşağıdaki öncelikle seçilir; aynı davranış ya da adım tek konu olur.

Davranışın izlenmesi önceki dönemin ilk gününden sonra başladıysa karşılaştırma yapılmaz ("az veri"; HD1 ile aynı kural, §13.5): izlenmeyen gün 0 olay değildir. Rutinin oranına dönemde en az bir gün planlı olan her adım girer. Yalnız "Bugün olmadı" işaretlenen dönem boş sayılmaz. (27 Aralık 2026)

| Öncelik | Tür | Koşul | Soru şablonu | Seanstan sonra |
|---|---|---|---|---|
| 1 | Hedef davranış | H1 olumsuz (dönemde) ya da R1'de R4 olumsuz | "Son haftalarda "{davranış}" öncesinde evde ne değişti?" | ABC yoksa "bu davranış için ABC kaydını açın.", varsa "tetikleyiciyi aileyle birlikte yazın." |
| 2 | Rutin adımı | H1 onay ≥ 5 puan düştü, ya da R8 desteğe ihtiyaç duyan ve dönemde "Yapamam" ya da geri alma var | ""{adım}" adımına başlarken mi, bitirirken mi zorlanıyor?" | "adımı küçültün ya da saatini değiştirin." |
| 3 | Durum (Aşama 2) | Veri kitinde olumlu tepki payı en düşük durum ve hiçbir strateji 5 olaya ulaşmadı | ""{durum}" durumunda ne yapıyorsunuz?" | "seçilen stratejiyi listeye ekleyin." |
| 3 (Aşama 1) | Strateji | R11 "genelin altında" strateji, dönemde ≥ 3 kez | ""{strateji}" hangi durumlarda seçiliyor?" | "uygun durumu aileyle netleştirin." |
| 4 | Sessizlik | Ebeveyn işlem günü dönemin yarısından az | "Kayıt tutmayı ne zorlaştırıyor?" | "kayıt saatini aileyle belirleyin." |

Ekranda ayrı kart yoktur (2 Aralık 2026): konunun adı, değeri ve yönü **Bak**'ta, sorusu **Sor**'da, "Seanstan sonra" cümlesi ve bütün sayılar **Ayrıntı**'dadır. R1'e bağlantı sayfanın altında tek satırdır: "12 haftalık seyir: Raporda aç ›".

### 4.4 Durum tablosu (Ayrıntı'da; baskıda açık)

Sütunlar: Ölçüm · Son {N} gün · Önceki {N} gün · Yön.

İki grup vardır:
- **Bakılacak konular:** kartların satırları, numaralı. Adım kartında üç satır: onay oranı, "Yaptım" geri alındı, "Yapamam". Hedef davranış yalnız R4 ile konu olduysa (iki dönem arasında fark yok, değer başlangıç aralığının dışında) satırın yönü de "↑ Başlangıç aralığının üstünde" / "↓ … altında" yazılır; Bak "aralığın üstünde" derken tablo "Değişmedi" demez (§11 e).
- **Öteki hedef davranışlar ve rutinler:** her etkin hedef davranışın ana ölçüsü ve her rutinin onay oranı.

**H1 yön kuralı:**

| Ölçü | "Arttı / azaldı" için | "Az veri" |
|---|---|---|
| Oran | Fark ≥ 5 puan | Planlı gün < 5 |
| Sayı (sıklık, ABC) | Fark ≥ %30 ve iki yönlü binom testi p < 0,05 (§13.5 ile aynı kural) | İki dönemin toplamı 10'dan az; yön yazılmaz |
| Süre: olay başına ortalama | Fark ≥ %30 (§13.5 ile aynı kural) | Her dönemde süresi yazılmış en az 3 olay yoksa |

Oran ≥ %80 ve değişmedi ise etiket "= Değişmedi, yüksek" olur. Tablonun altında dipnot yön eşiklerini yazar.

### 4.5 Hatırla

Başlık "HATIRLA"; bej kutu (yalnız uzmanın gördüğü alan rengi). Hatırlatıcı yoksa "Hatırlatıcı yok." yazar. Kaynaklar:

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
  - Yöntem satırı yazılmaz (2 Aralık 2026). Durum tablosunun altındaki yön eşikleri dipnotu durur.
  - "Seanstan sonra" satırları (konu başına).
- **Alt bilgi:** "Aileye gitmez." + "12 haftalık seyir: Raporda aç ›" (web'de "Yazdır").

---

## 5. Yazdırma (PDF)

| Kod | Kural |
|---|---|
| Y1 | Yalnız raporun kendisi basılır, seçili görünümle (uzman ya da aile). Ekran denetimleri (görünüm anahtarı, düğmeler, alt çubuk) basılmaz. |
| Y2 | Açık basılır: başlık, kayıt yeterliliği (uzman), "Özet ve öneriler" (ya da "Kısaca"), grafik açıklaması, her bölümün grafiği ve sütunlu listesi, Değerlendirme, Öneri, uzman yorumu ya da aileye not, alt bilgi. |
| Y3 | Ayrıntı kutusu kapalı basılır; yerinde "Ayrıntı ekte · Ek {n}" yazar. İçerikler raporun sonunda "Ekler · Ayrıntılar" başlığıyla bir kez basılır. R1'de ekler yeni sayfada başlar. Ek başlığı "Ek {n} · {bölüm adı}{ · {alt başlık}}", numaralar rapordaki sırayla verilir. |
| Y4 | Uzmanın ekranda açtığı ya da kapattığı kutular baskıyı değiştirmez. |
| Y5 | Kart, grafik, tablo, özet ve ek bölümü sayfa arasında bölünmez; başlık içeriğinden ayrılmaz. R1 ve R2 birlikte basılırsa R2 yeni sayfada başlar. |
| Y6 | Koyu temada da açık renklerle basılır. Renkli zeminler (yön etiketi, ısı haritası, çubuk) basılır (`print-color-adjust: exact`). |
| Y7 | A4, kenar boşlukları üst 14, yan 13, alt 16 mm. Gövde 10 pt. |
| Y8 | Aile görünümünde Ayrıntı, ekler ve R2 basılmaz. "Uzmanınızın yorumu" yalnız eklendiyse basılır. |
| Y2a | R2 baskısında sıra: başlık · Bak (tablo) · Sor (numaralı; her sorunun altında "Seanstan sonra: …") · Hatırla · Durum tablosu · Sayımlar. "+ Gündem" basılmaz. |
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
| "Kısaca" (aile özeti) | "Özet ve öneriler" (uzman), Değerlendirme cümleleri (uzman dili) |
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

- R1 başlık ve kayıt yeterliliği, özet (uzman; 2 Aralık 2026'dan beri "Özet ve öneriler") ve "Kısaca" (aile).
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
| Adımda < 10 planlı gün | Dambılda (baskı) "az veri", sınıf yok; ekranda G1 (§13.3). Sınıf en az 8 haftalık kayıtla. |
| < 15 olay ya da ilk–son olay arası < 28 gün | Yoğunlaşma cümlesi yok; ekranda sayılı 7 × 4 ızgara (§13.6), not "Yoğunlaşma değerlendirmesi 8 haftalık kayıtla yazılır." Baskıda: "Zaman dağılımı için kayıt az ({n} olay)." |
| Strateji alanı dolu < 10 olay | Ekranda "n / N olumlu" sayım çubuğu, yüzde ve etiket yok (§13.6); baskıda satır, < 5 olay ise "—". |
| Veri kiti: tetikleyici / sonuç listesi yok | Yalnız uzmana bilgi notu, düğme yok (§13.6). |
| Pencere 1 Aralık 2026'dan önce başlıyor | "Geri aldı" önceki günler için "—"; dipnot: "Geri aldı: kayıt 1 Aralık 2026'dan beri tutuluyor". |
| Eksik kayıt haftası ≥ N/2 | Kayıt yeterliliğinde uyarı; özetin "Kayıt az" satırına "Haftaların yarısından çoğunda kayıt az; değerlendirmeler temkinli okunmalı." |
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

### 8a. Örnek veri (kullanıcı kararı 7 Aralık 2026 ikinci tur; önceki "Örnek gösterim"in yerine)

Kullanıcı: "Rapor ekranında 'Örnek veri' diye bir tuş koy; açıldığında örnek danışan Deniz'in içeriğini göster. Mevcuttaki örnek veri gösterimlerini kaldır, daha minimal bir ekran olsun. Benzerini Rutin menüsü için de yap."

- **Düğme:** Rapor'da (başlıkta, "Yazdır / PDF"in yanında) ve Ev Rutinleri'nde ("{n} rutin · {m} adım" satırının sağ ucunda; adım yokken boş durum metninin altında) küçük, ikincil **"Örnek veri"** düğmesi. Örnek ailenin kendi sayfasında görünmez.
- **Pencere:** alttan açılır; başlık "Örnek veri · Deniz", tek satır not: "Örnek danışan Deniz'in verisi; sayılar örnektir. Yeterli kayıt toplanınca rapor böyle görünür." (Rutin'de "… rutinler böyle görünür."). İçerik örnek ailenin aynı ekranı, salt okunur: Rapor'da Davranış trendi (uzman görünümü, 12 hafta; gönderme, yazdırma, yorum taslağı ve gönderilenler listesi yok), Rutin'de rutin kartları (ilki açık) ve Rutin analizi (öneri düğmeleri, adım ayrıntısı yok).
- Örnek sayılar danışanın verisi değildir; **baskıya, aileye gönderilen içeriğe ve ilerleme notuna girmez** (pencere ayrı; danışanın ekranına hiçbir örnek karışmaz).
- **Kalkanlar:** kayıt azken bloğun yerinde açılan "Örnek gösterim ⌄" satırları (konu kartının çizgisi, Gelişim › Özet göstergeleri, rapor bölümleri, Rutin analizi satırları). Kayıt az olan blok yalnız neyin gerektiğini yazar.

## 9. Kullanım kaydı (öneri; ortak `akislar.md` 9'a eklenir)

| Olay | Alanlar |
|---|---|
| `report.trend_open` | `weeks` |
| `report.trend_weeks` | `weeks` (uzman pencereyi değiştirdi) |
| `report.print` | `report` (`trend` / `prep`), `view` (`u` / `a`) |
| `report.share` (var) | + `v` (1 / 2) |
| `report.ai_note` | `on`, `edited` |
| `prep.open` | `cards` (konu sayısı) |
| `prep.agenda_add` | `n` (kaçıncı soru; metin kaydedilmez) |
| `routine.card` | `open` (rutin kartı açıldı / kapandı) |
| `routine.support` | — (dikkat satırından adım açıldı) |
| `topic.open` | `kind` (`behavior` / `routine`), `wide`, `session` (konu açıldı; 7 Aralık 2026) |
| `topic.pin` | `on`, `kind`, `session` |
| `sample.data_open` | `where` (`report` / `routines`; "Örnek veri" penceresi açıldı; önceki `sample.fold` kalktı) |
| `routine.insight` | `key`, `open` (Rutin analizi satırı) |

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
- (b ve c'deki Ö2 / Ö3 cümleleri 2 Aralık 2026'da etiketli satırlara dönüştü, §3.1; "yüzde puan" ifadesi ve kayıt az kuralı aynı.)
- **b.** Ö2, R2 yokken rutin cümlesi: "{rutin}in onay oranı ilk 4 haftadan son 4 haftaya {d} yüzde puan arttı / azaldı (bölüm 2)." ("puan" yerine "yüzde puan": oran farkı.)
- **c.** Ö3 (b), R2a olumsuz: "{davranış} son haftalarda daha sık kaydedildi / daha uzun sürdü (bölüm 1)." Bütün davranışlarda kayıt azsa Ö3: "{n} hedef davranışta karşılaştırma için kayıt az; dikkat gereken alan için erken."
- **d.** Aile strateji cümlesinin paydası tepkisi işaretlenmiş olaylardır (yüzdeyle aynı taban): "{strateji} uyguladığınız ve tepki işaretlediğiniz {n} olayın {k}'sinde {çocuk}'un tepkisi "iyi" ya da "çok iyi" oldu."
- **e.** R4 tek başına olumsuzsa (ortanca farkı eşiğin altında) etiket: "↑ Başlangıç aralığının üstünde · olumsuz". Aynı kartta "Arttı" ile "belirgin değişim yok" birlikte yazılmaz.
- **f.** Pencere 1 Aralık 2026'dan önce bitiyorsa rozet: "Geri alma kaydı bu dönemde yok (1 Aralık 2026'dan beri tutuluyor)."

**Kararlar:**
1. **"Değerlendirme" başlığı → "Bulgu"** (birden çok cümlede "Bulgular"). Alt bilgideki yasal cümle ("…tanı ya da değerlendirme değildir", `hukuk_notlari.md` M) değişmez; başlık onunla çelişmesin diye değişir. Bu belgede "Değerlendirme" bölüm adı olarak geçen her yer "Bulgu" okunur; "Öneri" aynı kalır.
2. **"Kısaca"da sayı kuralı:** ölçüm sayısı, oran ve yüzde yazılmaz; dönem uzunluğu yazılabilir ("son 12 haftada"). A2'deki "{N} haftada" geçerlidir.
3. **R2'de tekrar:** ailenin seans isteği (yeni saat önerisi, iptal, yanıt) yalnız **Hatırlatıcılar**'da görünür; özet satırlarından (S3; 2 Aralık 2026'dan beri Bak satırlarından) ve durum tablosundan çıkar.
4. **R10 eşiği:** "30 gün" pencere uzunluğu değildir. Koşul: pencere içindeki ilk ve son olay arası **en az 28 gün (4 hafta)** ve **en az 15 olay**. 4 haftalık en kısa pencereyle uyumlu olsun diye 30 yerine 28 gün. §3.4 ve §8'deki "30 gün" bu anlamda okunur. **Düzeltme (15 Aralık 2026, §13.6):** 28 günlük pencerede ilk ve son olay arası en çok 27 gün olabildiği için 4 haftalık dönemde koşul sağlanmaz; eşik 28 gün kalır, yoğunlaşma pratikte 8 hafta ve üstü dönemde yazılır.
5. **§10 soru 1** öneriyle uygulandı: R1 bugünkü "Ev rutini gözlem raporu"nun yerine geçti; ilerleme notu R1'in altında "Not oluştur".

## 12. 2 Aralık 2026 geri bildirimi (kullanıcı kararları; bu bölüm yukarıdaki şablonların önüne geçer)

Kullanıcının 13 maddelik geri bildirimi (Koordinatör iletisi) ve 4. tur seçenek sayfasındaki seçimleri. Uygulayan: Moyo Mercek penceresi; önizlemede, ana dala kullanıcı onayıyla.

| Madde | Karar | Nerede |
|---|---|---|
| 1 | Ayrıntı'da tablolar durur; "Yöntem:", "Dayanak:" ve "kaynak: …" satırları yazılmaz. Alt bilgideki yasal cümle aynı. | §3 katmanlar, §3.2–3.5, §4.6 |
| 2 | Bulgu ve Öneri birden çok maddeyse madde imli liste (başlık çoğul: Bulgular, Öneriler). | §3.2–3.5 |
| 3 | Özetin sunumu **B: etiketli özet** (Olumlu · Olumsuz · Değişmedi · Kayıt az · Örüntü · Seansta). | §3.1 |
| 4 | Özetteki bağlantılar cümlenin içinde; iPhone ve iPad'de de o bölüme kaydırır. | §3.1 |
| 5 | Özetin adı **"Özet ve öneriler"**. | §3.1 |
| 9 | "Sıradaki seans" şeridi geniş düzende (web) de görünür. | Mercek `SessionStrip` |
| 10 | Ev Rutinleri **R2: rutin kartları, tek sayfa**; başında tek satır "Desteğe ihtiyaç duyan adımlar". | §3.3a |
| 11 | Hazırlık **H1: Bak · Sor · Hatırla**; "Sor" maddesi tek dokunuşla seans gündemine eklenir. | §4 |
| 12 | Dar düzende çocuğun adına dokununca (ad + küçük ok) Danışan Bilgileri alttan pencerede açılır. | Mercek `ClientScreen` |
| 13 | Danışan menüsünde "Özet" bölümünün adı **"Gelişim"** (telefon alt çubuğu, web sol menü, "Gelişim \| Rapor" seçicisi). Resmî "gelişim raporu" anlamı taşımaz: ekran ailenin kayıtlarının özetidir, alt bilgi cümlesi geçerlidir. | Mercek `ClientScreen` |

Uygulama notları:
- "Kayıt az" satırı seçenek sayfasındaki çizimde yoktu; yalnız kayıt yetmediğinde görünür (az veriyle "Değişmedi" denmesin diye).
- Ev Rutinleri'nde kartın büyük yüzdesi "son 7 gün"dür (çizimde "bu hafta" yazıyordu): kutularla aynı günleri sayar, bugün sayılmaz.
- Hazırlık'ta soru yoksa "Sor" bloğu kaybolmaz, "Bu dönemde öne çıkan konu yok." yazar (üç blok her seansta aynı yerde).


## 13. 15 Aralık 2026 kararları: kısa dönem, dönem seçici, G1 ve HD1 (kullanıcı kararları, Moyo Mercek penceresi; Koordinatör işledi; bu bölüm yukarıdaki şablonların önüne geçer)

Kaynak: clinic-app `docs/arastirma/rapor-kisa-donem-2026-12.md` (üç tur + "İleride"), önizleme `tools/tasarim-alternatif/rapor-kisa-donem-2.html`, kod dalı `claude/gunluk-eksen` (TestFlight 1.0.0 (184), (185)). **Aileye giden içerik (v1 / v2) ve haftalık baskı (PDF) değişmez.**

### 13.1 Dönem seçici (§1 karar 3 ve §2.1'in yerine)

- Seçenekler: **"[n gün] | 4 · 8 · 12 · 16 · 26 hafta"**. "2 hafta" seçeneği yok.
- Gün çipinin etiketi tamamlanmış gün sayısıdır (en çok 14; bugün sayılmaz, §13.2).
- **Varsayılan:** verisi en az 28 gün olan bir konu varsa 12 hafta, yoksa gün.
- Bütün konular 4 haftadan gençken hafta çipleri soluk görünür; dokununca not: "Haftalık görünüm 4 haftalık veriyle açılır · {n} gün kaldı."
- **Gün görünümü** yalnız verisi 4 haftadan az olan konuları listeler. Uzun izlenen danışanda bu kısmi görünümde bölüm 3, 4, 4b ve "Aileye gönder" yoktur; Yazdır ekrandakini basar.
- **Gün görünümünden aileye rapor gönderilmez (27 Aralık 2026, hata düzeltmesi):** bütün konular yeniyken de. Aileye giden içerik haftalıktır ve geçen pazarda biter; uzmanın önizlemede gördüğü son günler rapora girmiyordu. Düğmenin yerinde "Aileye rapor en az 4 haftalık kayıtla gider · {n} gün kaldı." yazar.
- **Bu hafta başlayan konu** gün görünümünde ve bütün konuları yeni olan raporda düne kadarki kayıtlarıyla görünür (önce "bu dönemde kayıt yok" yazıyordu).
- Seçilen dönem veriden uzunsa haftalar veriyle sınırlanır (en az 4) ve not yazılır: "Veri {n} hafta: grafikler yalnız veri olan haftaları gösterir."
- İleride (bugün yok): haftalık verisi olan bir konuyu gün gün açmak; Özet'te "Şimdi | Trend" (4 haftalık kayan onay oranı, en az 5 hafta veri, adı "onay oranı seyri", puan değildir); rutinleri plan türüne göre gruplamak.

### 13.2 Günlük aralık: bugün sayılmaz (§2.5 "Kısa dönem görünümü"nün yerine geçen kısım)

- Günlük grafik **tamamlanmış son 14 gün + bugün**dür. Bugün kesikli çizilir ve hiçbir sayıma, orana ve karşılaştırmaya girmez (14 Aralık metnindeki "bugün dahil son 14 gün" ve "içi boş nokta" kalktı).
- Bütün "son n gün" metinleri ve `aria-label`'lar bugünsüz sayar. Ev Rutinleri'ndeki "son 7 gün" kuralıyla (§12) aynıdır.

### 13.3 G1: rutin gösterimi, her yerde (kullanıcı kararı; R2 "Moyo K1 tarzı" ve L1 / L2 seçeneklerinin yerine)

- **Şekil:** gri zeminli mini sütun. Zemin = planlı gün; yeşil dolgunun boyu = o günün (ya da haftanın) onay payı; %0 boş zemin; planlı olmayan gün kısa çizgi; bugün ya da "bu hafta" kesikli, karşılaştırmaya girmez. Adım satırında sütun ikilidir (onaylandı / onaylanmadı).
- Renk: §2.5'teki "nötr" kuralının tek istisnası yeşil dolgudur (`PALETTE.ok`; renk tek başına anlam taşımaz, sayı yanında yazılır).
- **"% | ½" tuşu:** oran ya da kesir; cihazda saklanır, bütün uygulamada geçerlidir.
- **Bölüm 2, kısa görünüm (gün):** günlük rutin çizgisi yerine G1 gün şeridi + adım satırları (G1 ikili, sonda "a / p").
- **Bölüm 2, uzun görünüm (hafta):** haftalık rutin çizgisi kalır (23 Aralık 2026'dan beri rutin başına ayrı grafikte, §16.1). Adımlar ekranda dambıl yerine **G1 haftalık** + sınıf etiketi (Yerleşen · Gelişen · Değişmedi · Gerileyen · Desteğe ihtiyaç duyan) + "ilk 4 hafta %a → son 4 hafta %b" + son 4 haftanın onaylanan / planlı sayısı. Sınıf ve "ilk 4 → son 4" yazısı en az 8 haftalık kayıtla yazılır (iki ayrı 4 haftalık uç); altında: "Adım sınıfı 8 haftalık kayıtla yazılır." **Aile sürümündeki dambıl değişmez;** uzman PDF'inde yerini §16.1 aldı.
- Öteki gösterimler (çeyrek dolgulu daire G0, halka yayı G3) ileride uzmanın seçebileceği ek gösterim olabilir.

### 13.4 Rutin kartı (Gelişim › Özet ve Rutin menüsü; §3.1a kartının rutin tarafı)

- Büyük değer **son 7 gün**ün onay oranı; o 7 günde 5'ten az planlı adım varsa oran yerine kesir.
- Alt satır: "a / b adım · son 7 gün" ve ince çubuk.
- Boşsa: "Planlı gün yok · son 7 gün" + "İlk planlı gün: …".
- Açılınca: "önceki 7 gün a / b → son 7 gün c / d" (yalnız sayı; yön etiketi yok).

### 13.5 HD1: hedef davranış kartı (Özet, açılan pencere, Davranış menüsü, Seans › Hazırlık › Bak, iğneli hap; tek hesap Mercek `src/lib/behaviorStrip.ts`)

- **Karşılaştırma:** tamamlanmış son 14 gün ↔ önceki 14 gün; yalnız izleme iki dönemi de kapsıyorsa (izleme başlangıcı ≤ bugün − 28 gün).
- **Sayı:** sıklıkta yazılan sayıların toplamı; ABC'de olay sayısı; sürede olay başına ortalama dakika (süresi yazılmamış olay ortalamaya girmez; "n olay, m tanesinde süre").
- **Etiket:** iki dönemde de en az 3 olay (sürede süreli olay) **ve** en az %30 fark; sayımda (sıklık, ABC) ayrıca iki yönlü binom testi p < 0,05. Koşul sağlanırsa "Olumlu / Olumsuz · azalıyor / artıyor / kısalıyor / uzuyor" (yön §2.4'teki istenen yönden), sağlanmazsa "Değişmedi"; az veride etiket yok.
- Davranış menüsündeki hap da bu kuralla ve bugünsüz sayar (önceden bugün dahildi ve sıklıktaki sayıyı tek olay sayıyordu). §2.5'teki "Ön bulgu · son 2 hafta" bu kuraldır.
- **Gün sütunu:** her olay bir kutu (en çok 4, fazlası "+"); sürede kutu boyu = dakika (30 dk tavan); "Bugün olmadı" = taban noktası (0); kayıt yok = kısa çizgi.
- Açılan pencerede davranışın verisi 4 haftadan azsa haftalık çizgi çizilmez; Bulgu ve Öneri kalır.
- Bu etiket tanı ya da puan değildir; haftalık R1–R3 kural cümlelerinin yerine geçmez (onlar haftalık değerlerle kalır).
- **Raporda da HD1 sütunu (kullanıcı kararı 21 Aralık 2026, "B"; ekran ve Yazdır):** bölüm 1'de hedef davranışın günlük grafiği (gün görünümü ve haftalık görünümde haftalık değeri 2'den az olan davranış) çizgi değil, bu maddedeki gün sütunudur. Grafiğin altındaki sayım satırı (§13.6) kalır; sütunlardan yön rengi ya da etiket üretilmez (etiket yalnız yukarıdaki 28 gün kuralıyla).
  - **15–27 günlük konu:** sütunlar iki satıra bölünür: üstte "Önceki {n} gün" (izlemenin başladığı günden son 14 günün öncesine kadar), altta "Son 14 gün" (+ kesikli bugün). Böylece izlemenin bütün günleri görünür. Karşılaştırma etiketi yok (iki tam 14 günlük dönem 28 gün ister); 28. günde rapor haftalık görünüme geçer. Sayım satırı son 14 günü sayar ve bunu yazar.
  - 14 gün ve altı: tek satır (son 14 gün ya da izlemenin başladığı günden).
  - **Gün sütunu ve günlük rutin çizgisi yalnız uzmanda (27 Aralık 2026, düzeltme):** aile görünümü ve aile baskısı aileye giden veriyle aynı haftalık grafiği çizer.
  - Aileye giden içerik (v1 / v2) değişmez. Rutin tarafı (§13.3 G1 gün şeridi) aynı iki satır kuralını izler.

### 13.6 Kısa görünümün öteki bölümleri ve ham kayıt kuralı

- **Ham kayıt görünümü** (adım şeridi, gün × gün bölümü sayım ızgarası, olay şeridi, "n / N" sayım): bunlardan cümle, etiket, yön rengi ya da yüzde üretilmez; renk nötrdür; yalnız ekrandadır. (HD1 etiketi §13.5'in kendi kuralından gelir.)
- **Sayım satırları:** "{n} olay · {k} kayıtlı gün · {m} gün kayıt yok"; "{a} / {p} adım-günü onaylandı · {g} planlı gün".
- **Bölüm 3 (zaman):** 7 gün × 4 gün bölümü, hücrede sayı; kısa görünümde eşik, koyu "öne çıkan" hücre ve yoğunlaşma cümlesi yok. Not: "Her hafta günü bu dönemde {k} kez var; {m} gün kayıt yok."
- **R10 eşiği (tek değer; §3.4, §8 ve §11.4'teki yazımların yerine):** pencere içindeki ilk ve son olay arası **en az 28 gün** ve **en az 15 olay** (kod 28). 28 günlük pencerede iki olay arası en çok 27 gün olabildiği için **4 haftalık dönemde R10 sağlanmaz; yoğunlaşma değerlendirmesi pratikte 8 hafta ve üstü dönemde yazılır** (Koordinatör kararı 15 Aralık 2026: eşik düşürülmedi; saat örüntüsü iddiası için daha uzun kayıt). Eşik altı not: "Yoğunlaşma değerlendirmesi 8 haftalık kayıtla yazılır."
- **Bölüm 4 (strateji):** strateji yazılı olay 10'dan azsa satır düzeninde "n / N olumlu" sayım çubuğu; yüzde, etiket ve genel çizgisi yok. Payda: tepkisi işaretlenmiş olaylar. Dipnot: "Olumlu: tepkisi "iyi" ya da "çok iyi" işaretlenen olay. Tepkisi işaretlenmeyen sayılmaz." Eşik notu: "Pay ve 'genelin üzerinde / altında' etiketi en az 10 stratejili olayla yazılır."
- **Bölüm 4b (veri kiti):** tetikleyici / sonuç listesi **yalnız ABC kayıt türünde** tanımlanır. Liste yokken yalnız bilgi notu, düğme ve yönlendirme yok: "Bu hedef davranış için hesaplanmıyor: tetikleyici ve sonuç listesi tanımlı değil. Listeler kayıt türünde ABC seçiliyken tanımlanır." Liste var ve seçimli olay 10'dan azsa "n / N" sayımı; not: "Pay, önce / sonra ve durum başına strateji en az 10 listeden seçimli olayla yazılır." Sıklık ve süre türünde liste: ileride.
- **Kısa görünümde yok:** dambıl, "ilk 4 hafta · son 4 hafta" açıklaması, boş Ayrıntı tablosu.
- **Erişilebilirlik:** ızgara ve şeritlerin `aria-label`'ı günleri ve durumu sayar, boş günü "kayıt yok" diye okur.

### 13.7 Kısa görünüm metinleri (Koordinatör onayı, 15 Aralık 2026)

Bulgu ("İlk izlenim" / "Son N günde"; yön, neden ve karşılaştırma söylemez):
- Rutin: "{İlk izlenim: | Son N günde} {rutin} için planlanan {P} adımın {M}'{i} onaylandı (%{r}). Eğilim için en az 5 haftalık kayıt gerekir." (Mercek taslağındaki "planlı N adımından M'si" yerine.)
- Hedef davranış: "{İlk izlenim: N günde | Son N günde} {X} olay. Eğilim için en az 6 haftalık kayıt gerekir."
- Özet satırı: "Kayıt {n} gün; karşılaştırma yok, ilk sayımlar gösteriliyor."
- Strateji: "İlk izlenim: strateji yazılan {N} olayın {k}'{inde} tepki "iyi" ya da "çok iyi" işaretlendi. Karşılaştırma için en az 10 stratejili olay gerekir."
- Zaman: "İlk izlenim: {N} olayın {k}'{i} {bölüm} saatlerinde kaydedildi. Saat örüntüsü için en az 15 olay ve 4 haftadan uzun kayıt gerekir."
- Veri kiti: "İlk izlenim: listeden seçim yapılan {N} olayın {k}'{inde} tetikleyici "{tetikleyici}". Pay için en az 10 seçimli olay gerekir."

Öneri:
- Hedef davranış: "Kayıt olmayan {iki} günü aileye sorun: olay olmadıysa "Bugün olmadı" işaretlenebilir."
- Strateji: "Hangi stratejinin hangi durumda seçildiğini seansta sorun."
- Zaman: "{Bölüm} olaylarının öncesinde ne olduğunu seansta sorun."

Ekler ünlü uyumuyla yazılır: {i} → 26'sı, 30'u, 7'si; {inde} → 4'ünde, 6'sında, 9'unda.

### 13.8 Açık (kullanıcı notu, bugün değişmiyor)

- **ABA grafik kuralı:** uygulandı (22 Aralık 2026, §14.4): veri çizgisi müdahale çizgisinde kesilir.
- Kullanıcı uzmana bir anda çok işlev sunmak istemiyor; §13.1'deki "ileride" maddeleri adım adım eklenecek.

## 14. Rapor standardı: eylem planı, sayısal özet, yöntem (22 Aralık 2026; Moyo Mercek penceresi, kullanıcının "optimal kararları sen al" isteğiyle; bu bölüm yukarıdaki şablonların önüne geçer)

Araştırma ve gerekçeler: clinic-app `docs/arastirma/rapor-literatur-2026-12.md`. Hesap Mercek `src/lib/reportPlan.ts` (saf; testi `tests/reportPlan.test.mjs`). Yalnız **uzman görünümü**; aileye giden sürümde 14.1–14.3, 14.5 yok, içerik v1 / v2 değişmedi. Veritabanı değişmedi.

### 14.1 Eylem planı

Özetin hemen altında, basılı raporun ilk sayfasında; en çok 6 satır. Her satır: konu ve dayanak sayı · ne yapılacak · kim, nerede · yeniden bakma günü ve ölçüt. Özetin "Seansta" satırı plan varken raporda gösterilmez; Gelişim › Özet'teki "Seansta" kutusu planın ilk üç satırıdır.

| Sıra | Ne zaman | Yeniden bakma |
|---|---|---|
| 1 Olumsuz değişen hedef davranış | R2 / R2a / R4 olumsuz | 28 gün: başlangıç aralığına dönmediyse müdahale belirlenir |
| 2 Desteğe ihtiyaç duyan adım (en çok 2); yoksa en çok kaçan adım; onayı sürekli azalan rutin; veri kitinde olumlu tepki payı en düşük durum | R8, R7, 4b | 28 gün (en çok kaçan adım 14) |
| 3 Verisi az hedef davranış (neden başına tek satır) | izleme yeni · 6 hafta geçti ama kayıtlı hafta yetmiyor · seçilen dönem 6 haftadan kısa | yeni: izlemenin başladığı haftadan sonraki 6 tam hafta; ötekiler 14 gün |
| 4 Değişmeyen; olumlu ama kesinleşmemiş davranış | R2 "aynı"; CDC karşılanmadı | 35 gün; 21 gün |
| 5 Kayıt kalitesi (tek satır) | tanım boş; en az 5 olayın %20'sinde strateji yok; en az 2 eksik kayıt haftası; hiç kaydı olmayan davranış | 14 gün |
| 6 Sürdürülecek davranış | olumlu ve kesin | 28 gün |

Altı satıra sığmayan olursa olumsuz değişen davranış hiç düşmez; kalan yerde "Kayıt" satırına ve bir "sürdür" satırına yer ayrılır. Ebeveyn kaydı kapalı davranışta kaydı sürdürmek değil, açmak önerilir. Süreler ve %60 ölçütü Moyo'nun kuralıdır, norm değildir. Dil §2.7'ye uyar: nedensellik, tanı, puan yok.

### 14.2 Tanım ve sayısal özet

- Hedef davranışın `description` alanı kartın başında "Tanım: …"; boşsa "gözlenebilir tanım yazılmamış" ve plana iş olarak girer.
- **Sayısal özet**, karşılaştırma varken: önce ve sonra ortanca (aralık) n=hafta · fark · NAP [%95 GA] · CDC (ötesinde / hafta, en az gereken) · strateji yazılan olay; rutinlerde ilk ve son 4 hafta. Karşılaştırma yokken yalnız sayım (kayıtlı gün ya da hafta, ortanca, aralık).
- **Kayıtsız hafta 0 değildir (bütün raporda):** ebeveynin hiç işlem yapmadığı ve olay yazılmayan hafta boş bırakılır (`null`), karşılaştırmaya ve ortancaya girmez; gün görünümüyle aynı kural. İşlem yapılan ama olay yazılmayan hafta 0 sayılır.
- NAP güven aralığı Newcombe (2006) yöntem 5; haftaların bağımsız olduğunu varsaydığı raporun sonunda yazar.
- Strateji tablosunda payın altında olumlu / tepkisi işaretli olay ("15 / 20"). Özetin "Olumlu" satırına, rutini listede olmayan en çok 2 yerleşen adım girer.

### 14.3 Ölçüm, yöntem ve kaynaklar

Basılı uzman raporunun sonunda tek bölüm: kaydı kimin tuttuğu, tek gözlemci, şiddetin kaydedilmediği, hesap kuralları, önce-sonra karşılaştırmasının neden göstermediği, numaralı kaynaklar. Bölüm başına "Yöntem / Dayanak" satırları geri gelmedi (§12). Alt bilgideki yasal cümle aynı.

### 14.4 Grafikler (iki görünümde)

Veri çizgisi müdahale işaretinde kesilir. İlk evre "Müdahale öncesi" (yer azsa "Önce"). Eksen başlığı tam yazılır ("Haftalık olay sayısı", "Olay başına süre, haftalık ortanca (dakika)", "Haftalık onay oranı (%)"). Yatay eksende hafta numarası ve o haftanın pazartesi günü; sığmayan seyrelir, ilk ve son hafta kalır.

### 14.5 Baskı

Başlıkta "Veri kaynağı" ve "Karşılaştırma"; sayfa altında ad · dönem ve sayfa / toplam (destekleyen tarayıcıda). Uzun kartlar sayfada bölünebilir, satır ve grafik bölünmez. "Uzman yorumu" Rapor ekranında yazılabilir: yalnız basılır, sunucuya ve cihaza yazılmaz, aileye gitmez; boşsa elle yazma çizgileri basılır.

### 14.6 Yeni veri isteyenler (öneri, yapılmadı)

Sayısal hedef ve hedef çizgisi yapıldı (§15) · olayın şiddeti ve zarar bilgisi · ikinci gözlemci · stratejinin plana uygun uygulandığına dair kısa kontrol listesi. Kalanlar Moyo (ebeveyn) tarafını da ister; kullanıcı kararı bekler.

## 15. Sayısal hedefler (Oguz'un onayı 22 Aralık 2026: "olur bu şekilde ilerleyelim."; sunucu `migrations/20261222180000_report_targets.sql`, uygulandı 23 Aralık 2026)

Ayrı bir "Gelişim özeti" raporu **şimdi yapılmaz**, lansmandan sonra ele alınır (aynı karar). Mevcut Davranış trendi raporuna tek ek girer.

**Ne yazılır.** Uzman bir konu (hedef davranış, rutin ya da tek adım) için üç alan girer: hedef değer, ölçüt (art arda 1–12 hafta), hedefe bakılacak gün. Konu başına tek hedef. Moyo değer önermez, puan vermez. Alanlar boş açılır.

**Rakam neyin rakamı.** Hedef davranışta raporun ana ölçümü: Sıklık seçiliyse haftalık toplam sayı, Süre seçiliyse olay başına süre, yalnız ABC ise haftalık olay sayısı (ABC'nin öncül ve sonuç bilgisine rakam konmaz; ekranda hedef değerin yanındaki "i" bunu anlatır). Yön azaltılacaksa "en çok", artırılacaksa "en az". Rutin ve adımda haftalık onay oranı (onaylanan ÷ planlanan), "en az".

**Nereden konur (Oguz onayı 22 Aralık 2026).** (1) Yeni hedef davranış formunun sonunda isteğe bağlı bölüm. (2) Hedef davranışın ayrıntısı, rutin kartı ve adım ayrıntısı. (3) Raporun sonu. Rutin ailenin kabulüyle başladığı için öneri penceresinde sorulmaz. Gerekçe: ölçüt başlangıç verisi görüldükten sonra konur; uzman başlangıcı biliyorsa oluştururken yazabilir.

**Başlangıç hazır.** Hedefi olmayan konuda kaydı tam en az 3 hafta varsa "Başlangıç hazır" satırı çıkar ve o ana kadarki haftaların ortancasını gösterir (karşılaştırma varsa rapordaki başlangıç ve son dönem). Üç hafta Moyo'nun kuralıdır. Bildirim gönderilmez.

**Adlar karışmasın.** Bu kaydın adı "Sayısal hedef"tir. Takip Planı'ndaki "Davranış hedefi" (`clinic_goals`; metin, GAS) ayrı kalır ve bu ekte görünmez. Takip Planı lansmanda kapalı olduğu için uzman aynı hedefi iki yerde yazmaz; plan açılırsa bağ o zaman kararlaştırılır.

**Nerede görünür.** Yalnız uzman görünümünde ve uzman baskısında, raporun sonunda "Sayısal hedefler" tablosu: Konu · Başlangıç · Son dönem · Hedef ve ölçüt · Bakılacak gün · Durum. Hiç hedef yoksa ya da tablo sunucuda yoksa ek görünmez. Aileye giden içerik (v1, v2) ve aile görünümü değişmez; aile bu tabloyu okuyamaz. Açıklama ekranda başlığın yanındaki "i" simgesinde, baskıda tablonun altında tek satır: "Başlangıç ve son dönem aile kayıtlarından hesaplanır. Kaydı eksik haftalar hedefe sayılmaz." Rapor **ekranında** alt bilgi cümlesi ("…kayıtların özetidir…") yok (Oguz, 22 Aralık 2026); yazdırılan ve aileye giden raporda durur.

**Hesap: ikinci bir hesap yok.**

| Alan | Kaynak |
|---|---|
| Başlangıç, Son dönem | Raporun karşılaştırdığı iki dönemin ortancası (R2 / R2a); rutinde ilk ve son 4 haftanın onay oranı. Karşılaştırma yoksa "az veri" |
| Hedefe uyan hafta | Haftalık değer hedefi karşılayan hafta. Kayıtsız hafta ve eksik kayıt haftası (§2.3) hedefe ulaşmış sayılmaz ve diziyi keser |
| Şu anki dizi | Dönemin son haftasından geriye art arda uyan hafta ("2 / 3 hafta") |

**Durum**, sırayla ilk uyan:

1. Hedef yazıldıktan sonra davranışın kayıt türü ya da yönü değiştiyse "Hedefi yenileyin" (eski sayı yeni ölçümle karşılaştırılmaz).
2. Karşılaştırma yoksa ya da gün görünümündeyse durum yazılmaz: "Az veri". Dizi ölçütü karşılıyor olsa da böyledir. İstisna tek adım: haftada bir planlanan adım karşılaştırma için gereken 10 planlı güne ulaşmaz, haftalık görünümde dizi dolunca "Ulaşıldı" yazar.
3. Dizi ölçütü karşılıyorsa "Ulaşıldı".
4. Son dönem değeri hedefi karşılıyor, dizi dolmadıysa "Hedef düzeyinde, süre dolmadı".
5. Değilse raporun yön kararı: olumlu "Yaklaşıyor", olumsuz "Uzaklaşıyor", değişmedi "Değişmedi".

Yön hedef davranışta §2.4'ten: azaltılacakta "en çok", artırılacakta "en az"; rutinde hep "en az". Ulaşılmamış hedefin günü geçtiyse günün yanında "günü geçti" yazar.

**Bağlı yerler.** Uzman görünümünde haftalık davranış grafiğinde yatay "Hedef" çizgisi (rutin grafiğinde birden çok rutin tek eksende olduğu için çizilmez). Eylem planında o konunun satırı varsa yeniden bakma günü hedefinki olur ve ölçüte hedef yazılır; hedefin günü geçtiyse planın kendi günü kalır, hedef cümlesi durur. "Verisi az" satırları kendi gününü korur.

**İkinci adım (yapılmadı):** "evdeki uygulama" hedefleri (strateji yazılan olay payı, kayıt tutulan gün). Haftalık tanımları yok; önce §2.3'e hesap kuralı gerekir.

## 16. Rutin grupları ve haftalık sütun (Oguz'un kararı 23 Aralık 2026: "A4" ve "B2"; yukarıdaki şablonların önüne geçer)

§16.1 yalnız uzman ekranı ve uzman baskısıdır. Haftalık sütun (§16.2) 25 Aralık 2026'dan beri aile sürümünde de geçerlidir (§16.3). **Aileye giden içeriğin biçimi (v1, v2) değişmez.** Hesap, Bulgu ve Öneri cümleleri değişmez; yalnız gösterim. Seçenekler ve gerekçe: clinic-app `tools/tasarim-alternatif/rapor-rutin-renk`.

### 16.1 Bölüm 2: rutin başına bir satır (A4)

- Her rutin bir satırdır: ad, adım sayısı, küçük grafik ve "ilk 4 hafta → son 4 hafta" onay oranı. "Rutin dışı adımlar" kendi satırıdır ve **en sonda** durur; öteki sıra değişmez (planlı adım-günü çok olan önce).
- **Vurgu:** satırın grafiğinde o rutinin çizgisi kalın ve renkli, öteki rutinler arkada ince ve soluk gridir. Bütün grafiklerin ölçeği aynıdır (%0–100, aynı haftalar), bu yüzden rutinler karşılaştırılabilir.
- **Açılınca** eksenli büyük grafik, "{adım} eklendi" işaretleri ve yalnız o rutinin adımları (§13.3) görünür. İlk satır açık gelir. Baskıda bütün satırlar açık basılır.
- Dörtten çok rutinde fazlası da satır olarak görünür; grafiğin arkasındaki gri çizgiler ilk dört satırdır.
- Oran çifti Bulgu'daki karşılaştırmanın aynısıdır (§3.3); karşılaştırma yapılamıyorsa (ör. dönem 8 haftadan kısa) yerine "az veri" yazılır.
- Kaydı kısa olan rutinde (§13.6) küçük grafik yerine son 14 günün sayımı ("a / b"), açılınca G1 gün şeridi ve gün gün adımlar vardır.
- **Renkler** (açık / koyu): mor `#4A3AB0` / `#7C64E8`, mavi `#1490C8` / `#2FA8C4`, eflatun `#B83280` / `#D9508F`, dördüncü ve sonrası vurgu rengi (`#16113A` / `#F2F1FA`), rutin dışı gri `#6E6E73` / `#A1A1A6`. Renk rutine kimliğiyle bağlanır; sırası seçili döneme bakmaz (süren rutin önce, eski başlayan önce), dönem değişince renk değişmez. İyi ya da kötü anlamı yoktur, yazıda kullanılmaz; ad ve kalınlık her zaman yanındadır, siyah beyaz baskıda kalınlık yeter.

### 16.2 Bölüm 1: haftalık sütun (B2)

- Haftalık değeri en az 2 olan hedef davranışta çizgi yerine her hafta bir sütundur; değer sütunun üstünde yazar (dar grafikte sığmıyorsa yalnız en yüksek ve son değer). Sütun nötr gridir (HD1 ile aynı); kayıt türü başlıkta adı ve işaretiyle durur.
- 0 olay = tabanda nokta (eksik kayıt haftasında içi boş). Kayıt yok = tabanda kısa çizgi. Eksik kayıt haftası = taralı sütun (sayısı durur).
- Dönem ortancası, başlangıç aralığı bandı, müdahale başlangıcı, evre adı, seans ▲, sayısal hedef çizgisi (§15) ve yatay eksen (§14.4) aynen kalır. §14.4'teki "çizgi müdahalede kesilir" kuralı sütunda gerekmez: evreleri dikey çizgi ayırır.

### 16.3 Aile sürümünde de haftalık sütun (Oguz'un kararı 25 Aralık 2026)

- Hedef davranış grafiği ailede de sütundur: Moyo'daki rapor, Mercek'in aile görünümü ve aile baskısı. Sütun, 0 olay, kayıt yok ve eksik kayıt haftası §16.2 ile aynı çizilir.
- **Ailede farkı:** dönem ortancası, sütunların arkasında düz gri çizgidir ve "o dönemde tipik bir haftanın değeri" diye açıklanır. Başlangıç aralığı bandı ve sayısal hedef çizgisi ailede yoktur.
- **Veri biçimi değişmez** (§6.3 `series`). Çizim yalnız `lines[].kind` alanına bakar: `frequency`, `abc` ve `duration` haftalık sütun, `rate` çizgi. Eskiden gönderilmiş v2 raporlar da sütunla, v1 raporlar tabloyla açılır. Yeni alan ve SQL yoktur.
- Konu penceresinde az süre kaydı olunca çıkan günlük çizgi grafik de kalktı; o günleri üstteki HD1 şeridi gösterir. Hedef davranışta çizgi grafik kalmadı.
- **Genel kural: haftalık sayı sütun, karşılaştırılan oran çizgi.** Rutinlerin haftalık onay oranı (`rate`) çizgi kalır; rutinler aynı eksende karşılaştırılır (§16.1).

## 17. Kısa aile raporu (Oguz onayı 26 Aralık 2026; clinic-app PR 191, parent-app PR 150 ana dalda)

8 haftadan kısa raporda ilk 4 ve son 4 hafta ayrı dönemler değildir. Aile sürümünde o karşılaştırmaya dayanan parçaların yerine dönemin kendisi yazılır. Uzman ekranı, uzman baskısı, içerik biçimi (v1, v2) ve sunucu değişmez. 8 hafta ve üstünde yalnız kaydı az olan davranışın cümlesi değişir.

- **Adımlar:** adım başına bütün dönemin onay oranı (onaylanan ÷ planlanan gün). v2'de `bars` ("Adımlar", sütun "Tamamlanan"), v1'de iki sütunlu tablo. 5'ten az planlı günde oran yazılmaz ("—").
- **"Bu dönemde" (davranış, karşılaştırma yapılamıyorsa):**
  - Sayı: "{N} haftada toplam {toplam} kez kaydettiniz; son hafta {değer}." Kayıtsız hafta varsa "Kayıt olan {n} haftada …". Tek kayıtlı hafta: "Kayıt olan tek haftada {toplam} kez kaydettiniz." Olay yoksa: "Bu dönemde olay kaydedilmedi."
  - Süre: "Tipik bir olay haftalara göre {aralık} dakika sürdü; son hafta {değer} dakika."
  - 8 hafta ve üstünde kayıt azsa aynı cümlenin ardından "Karşılaştırma için kayıt henüz az." gelir.
- **"Kısaca":** öne çıkan değişim yoksa "En sık tamamlanan adım "{adım}", en az tamamlanan "{adım}"." (aradaki fark en az 20 puan) ve kayıt daha eskiye gidiyorsa "Bu rapor {N} haftayı gösteriyor; değişimi karşılaştırmak için daha uzun bir dönem gerekiyor." Kayıt gerçekten yeniyse önceki cümle kalır. Sayı ve öneri yine yoktur.
- **Gitmez:** strateji bölümü (az olayda %0 ya da %100 yanıltır) ve cümlesi olmayan zaman bölümü. Aile baskısında "az veri" etiketi de yoktur.
- **Moyo bölümleri başlığından tanır (v2, rapor sayfası ve baskısı).** Şu başlıklar Mercek'te (`trendShare.ts`) değişirse aynı işte Moyo da (`reportLayout.ts`) değişir: "Kısaca", "Uzmanınızın notu", "Uzmanınızın yorumu", "Kaydı olmayan hedef davranışlar", "Rutin adımları", "Haftalık tamamlama oranı", "Adımlar" ile başlayanlar ve içinde "strateji" geçenler. Tanınmayan bölüm kaybolmaz, "Diğer bilgiler" altında kalır; "Zaman dağılımı" bugün oradadır.
- **Sıra:** davranışın cümlesi (`text`, başlığı davranışın adı) kendi grafiğinin (`series`) hemen önünde gönderilir. Moyo ikisini bu sırayla eşler ve grafiği üste alır.

## 18. Hesap ve metin düzeltmeleri (28 Aralık 2026; kullanıcının kontrol turu isteği, inceleme Astra 6.3, geliştirme Moyo Mercek; yukarıdaki şablonların önüne geçer)

Yeni veri ve yeni ekran yoktur; aileye giden içeriğin biçimi ve bölüm adları değişmez. Testler clinic-app `tests/periodCompare`, `trendAstra`, `newTopics`, `routineInsights`.

1. **İki dönem karşılaştırması tek kuraldır:** hedef davranış kartı (§13.5), Davranış menüsündeki hap ve seans hazırlığı (§4.4 H1) aynı işlevi kullanır (`src/lib/periodCompare.ts`). Karar yuvarlanmamış değerle verilir, ekrana yuvarlanmış değer yazılır.
2. **Eşikte duran fark sayılır:** "≥ 5 puan", "≥ %80" gibi eşikler ondalık hesabın küçük hatasından etkilenmez (11 / 20 → 13 / 20 tam 10 puandır).
3. **Kısa görünümde bütün sayımlar aynı aralıktandır:** rozet, Ayrıntı ve adım satırları izlemenin başından düne kadar sayar.
4. **Sıklık türünde olay sayısı toplamdır:** ebeveynin yazdığı sayıların toplamı yazılır, kayıt sayısı farklıysa ayrıca söylenir ("8 olay, 2 kayıtta").
5. **Strateji önerisi yalnız adı yazılan stratejiye verilir:** "Strateji yazılmadı" ve "Diğer (listede yok)" grupları için "sürdürmeyi konuşun" denmez.
6. **R15 davranışın yönünü bilir:** azaltılacak davranışta olayların azı, artırılacak davranışta çoğu adımın onaylandığı akşamlardaysa "adımı sürdürün" denir. Onaysız gün için "uygulanmadı" yazılmaz (ebeveyn işaretlememiş olabilir).
7. **"Çoğu" yalnız yarıdan fazlaysa** yazılır; değilse sayı ya da "en çok". "Haftaların yarısından çoğunda kayıt az" tam yarıda "yarısında" olur.
8. **Artırılacak davranış aile metninde "zorlanma" değildir:** "Kayıtlar en çok …".
9. **Süre değişmediyse** aile metni olay sayısına bakmaz: "Süresi haftadan haftaya benzer kaldı."
10. **Grafiğin ilk haftaları boşsa** metin ve gri bant "ilk 4 kayıtlı hafta" der.
11. **Eylem planı:** tek adımın ve verisi az tek davranışın satırı o konunun sayısal hedefine bağlanır; birden çok davranışı birleştiren satır hiçbirinin hedefini taşımaz.
12. **Rutin analizi:** tek adıma yazılan öneri o adımın kendi "Yapamam" nedeninden gelir. Dört kartın veri süresi aynıysa etiket yalnız başlıktadır.
13. **Grafik:** müdahale adı çizginin sağında, uygulandığı dönemin üstündedir (sağda yer yoksa solda, okla); önceki dönemin adı kendi bölümünün ortasındadır. Açıklama satırlarının her birinin başında grafikteki işaret durur. HD1 birimi sürede "ort. · 14 gün"; bugünün kesikli kutusu alçaktır.
14. **Ekran okuyucu** bugünün rutin yüzdesini okumaz (gün bitmeden oran yanıltır).
15. **Kayıtsız hafta (Oguz kararı, 28 Aralık 2026):** ebeveynin hiç işlem yapmadığı bitmiş hafta (pazartesi–pazar) rutinde de "kayıt yok"tur, onay oranının ne payına ne paydasına girer. İşlem §2.3'teki gibidir; o haftanın adımlarına sonradan verilen onay ya da ret de haftayı kayıtlı yapar, çocuğun yalnız kendi işareti yapmaz. Süren hafta kayıtsız sayılmaz. İşlem yapılan haftada onaysız gün paydada kalır. Kural rapor, aile sürümü, rutin kartı, rutin analizi, Hazırlık, ilerleme notu ve sayısal hedeflerde aynıdır; bütün dönem kayıtsızsa oran yerine "Kayıt yok" yazar. Ayrıntı'da kayıtsız hafta sayısı verilir.

## 19. Rapor dili: ilk kayıtlar, karar uzmanda (Oguz'un kararı 28 Aralık 2026; yukarıdaki şablonların önüne geçer; clinic-app `claude/mercek-guvenlik`, yayın ayrı onay ister)

İlke: rapor ölçüleni ve sorulacak soruyu yazar; müdahale kararını uzman verir. Gerekçe ve karşılaştırma clinic-app `docs/arastirma/rapor-literatur-2026-12.md` §7. Aile sürümünün metni değişmedi.

| Yer | Önceki | Yeni |
|---|---|---|
| Veri süresi etiketi, eğilimden kısa veri | "İlk izlenim · n hafta", "Erken sinyal · n hafta", "Ön bulgu · son N gün" | "İlk kayıtlar · n hafta" (bu hafta başladıysa "İlk kayıtlar · bu hafta"), "İlk kayıtlar · son N gün"; "Eğilim · n hafta" aynı |
| Kısa veri Bulgu cümlesi (§13 dahil) | "İlk izlenim: …", "Erken sinyal (ön bulgu): …" | "İlk kayıtlar: …" (cümlenin kalanı aynı) |
| Öneri: R2 ya da R2a olumlu | "Müdahaleyi sürdürün.", "Bugünkü yaklaşımı sürdürün." | Ebeveyn kaydı açıkken "Kayıt aynı biçimde sürsün; düzeyin korunup korunmadığına sonraki raporda bakın."; kapalıyken "Düzeyin korunup korunmadığını görmek için ebeveyn kaydını açın." |
| Aynı satır, değişim ölçütü karşılanmadıysa | "… sürdürün; değişimin oturduğunu görmek için kaydı 2–3 hafta daha izleyin." | "Kayıt aynı biçimde sürsün; 2–3 hafta sonra yeniden karşılaştırın."; kapalıyken "Değişimin sürüp sürmediğini görmek için ebeveyn kaydını açın." |
| R15 eşleşmesi | "{adım} adımını sürdürün. Son 4 haftada olayların çoğu adımın …" | "Son 4 haftada olayların çoğu {adım} adımının …" |
| Veri kiti | "Sıradaki odak {durum} durumu olsun: … bir strateji belirleyin." | "Olumlu tepki payı en düşük durum {durum}…; bu durumda ne yapıldığını seansta aileyle konuşun." |
| Olumsuz, işaret yok | "… sürerse seansta bir müdahale belirleyin." | "… sürerse planı seansta gözden geçirin." |
| Strateji | "{strateji} stratejisini sürdürmeyi konuşun." | "{strateji} stratejisini aileyle gözden geçirin." |
| Özet › Seansta (yalnız olumlu konu varken) | "… için bugünkü yaklaşımı sürdürmeyi konuşun." | "… için evde neyin işe yaradığını sorun." |
| Eylem planı (§14) | "müdahaleyi belirleyin ya da değiştirin", "Adımı küçültün … birini seçin", "… sürdürün" | "planı seansta gözden geçirin", "Adımı küçültmeyi … aileyle konuşun", "Kayıt aynı biçimde sürsün." |

"Kanıt düzeyi" yalnız bu belgedeki kural adıdır; ekranda ve baskıda "Değişim ölçütü (çift ölçüt, CDC)" yazar.
