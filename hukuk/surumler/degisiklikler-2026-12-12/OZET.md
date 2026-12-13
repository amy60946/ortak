# 12 Aralık 2026 değişiklik özeti (v2 son taslak)

Kaynak: `hukuk/surumler/arastirma-2026-12-12.md` (46 soru, §3.2 benchmark, §5 avukata kalanlar, §6 ürün kararları), `hukuk/surumler/degisiklikler-2026-12-10/ek-tanitim-siteleri-cerez.md`, `sozlesme/akislar.md` 29 (Android). "Önce" hâli commit 2fd68f2. Bu çalışma avukat görüşü değildir. Hiçbir metin yayımlanmadı; künyelerdeki sürümler değişmedi (v2; 46 ve 47 v1).

## Dosya başına değişiklik sayısı

| Dosya | Satır |
|---|---|
| 00-olgular | 7 |
| 01-gizlilik-politikasi | 29 |
| 10-aydinlatma-ebeveyn | 20 |
| 11-aydinlatma-cocuk-ve-veli | 11 |
| 12-aydinlatma-uzman | 10 |
| 20-kullanim-kosullari-parentapp | 11 |
| 21-kullanim-kosullari-gameapp | 7 |
| 22-uzman-hizmet-sozlesmesi | 11 |
| 23-veri-isleme-eki | 10 |
| 30-acik-riza-metinleri | 6 |
| 40-cerez-politikasi | 13 |
| 41-alt-isleyenler | 16 |
| 44-kvkk-basvuru-usulu | 9 |
| 46-veri-envanteri | 8 |
| 47-cerez-politikasi-tanitim-siteleri | 8 |
| **Toplam** | **176** |

`50-uygulama-ici-metinler` değişmedi (uygulama içi kısa metinlerde bu turun konusu yok).

## Avukata kalan konular (araştırma §5 ile aynı: 6 konu, 11 soru)

| Sıra | Konu | Sorular | Metinde nerede |
|---|---|---|---|
| A2 | GA ve Meta pikseli için yurt dışı aktarım dayanağı (en yüksek) | 42 | `47` 4.3 ve not 1a; `41` 3.9, 3.10 ve not 15; `01` 5A ve not 22; `46` K16 ve not 5. Ara çözüm bugün geçerli: kimlik girilmediği için iki araç yüklenmiyor |
| A1 | Alt işleyenlere aktarımın dayanağı, standart sözleşme imzası, "eşdeğer koruma" | 1, 31, 37 | `01` 10. bölüm ve not 3, 17; `41` 3. bölüm aktarım satırları ve not 1, 12; `23` 8.2 ve not 23 |
| A3 | Tek taraflı değişiklik, "olduğu gibi", tüketici yolu | 16, 17, 22, 25 | `20` 13.1, 13.2, 17.2, 18 ve not 19, 20, 21; `21` 1.3, 11 ve not 7; `22` 3.6, 16.1, 16.2 ve not 22 |
| A4 | Velinin çocuk adına oyun koşullarını kabulü | 21 | `21` 1.2, 3.4 ve not 6 |
| A5 | Meta pikselinin yalnız genel sayfalarda çalışması çıkarımı önler mi | 43 | `47` not 2a; `41` 3.10 ve not 15 |
| A6 | Tanıtım iletisinde KVKK hukuki sebebi | 3 | `01` 15. bölüm ve not 19; `20` 16.10 ve not 14; `22` 17 ve not 20 (bugün özellik yok, metin "şu an göndermiyoruz" diyor) |

Ayrıca notlarda avukata soru olarak duran olgu dışı konular: Google Play'de satıcının kim sayıldığı (`22` not 25), yeniden inceleme cümlesinin KVKK md. 14 süresine etkisi (`44` not 14, koruyucu yazıldı).

## Oguz'un kararları: metne öneri olarak işlenenler

Her biri metinde ya da notta "(öneri uygulandı, Oguz onayına bağlı)" diye işaretli.

| Karar | Uygulanan seçenek | Nerede |
|---|---|---|
| 18 | Koşul değişikliği bildirimi 30 gün, uygulamada ve e-postayla, hak ve yükümlülük değişiminde yeniden onay | `20` Kısaca, 17.2, not 21. Benzer gerekçeyle `22` 3.6 ve 16.1 de 30 gün |
| 30 | Alt işleyen değişikliği 30 gün önce, itiraz hakkı | `23` 8.3, not 22; `41` 6. bölüm, not 4 |
| 32 | Rıza sürümü `uzman-paylasim-v1` kalır; "coin" yerine "İnci" yalnız adlandırma | `30` not 12; kayıt `30-acik-riza-metinleri.md` satır 5 |
| 36 | Moyo Ebeveyn web var (`ebeveyn.moyoapp.com.tr`): aynı politikada ayrı tablo | `40` başlık, 3.2, not 7 |
| 41 | "Hesap (eski sürümlerde Ayarlar)" yerine yalnız "Hesap" | `01`, `12`, `22`, `23`, `40`, `44` |
| 3 (ara) | İki uygulamada tanıtım iletisi anahtarı yok: "Şu an göndermiyoruz; başlarsak ayrıca izin isteriz." | `01` 15, `10` 4. tablo satır 14, `20` Kısaca ve 16.10, `22` 17 |
| 42 (ara) | GA ve Meta yüklenmez, çerezsiz sayım | Kodda zaten böyle (`clinic-app` `site/assets/cerez.js` kimliksiz); metinler bunu anlatır |

Kod değişikliği isteyen kararlarda metin bugünkü ürünü anlatır, öneri notta durur:

| Karar | Bugünkü metin | Not |
|---|---|---|
| 8, 20 (tanışma yanıtları) | başvuruyla değiştirme ve silme | `10` not 23, `20` not 23 |
| 12 (tek profil, oyun yedeği) | başvuruyla silme | `01` 7 ve 13, `11` 10 ve not 12, `21` 8.4 |
| 15, 26, 29 (uzman kayıtlarının iadesi) | rapor ve ilerleme notu; CSV yok | `12` not 21, `22` not 23, `23` not 21 |
| 38 (RevenueCat'e Moyo Ebeveyn kimliği) | Doğrulandı: parent-app origin/main `src/billing.tsx` `storeIdentify`, `src/lib/purchases.ts` yalnız iOS'ta ve `appl_` anahtarıyla `configure`. Metin "iPhone ve iPad'de kimlik iletilir" der | `01` 10 ve not 23, `10` 3. tablo ve 5.5, `41` satır 4 ve 3.4, `00` §5. Öneri (b) uygulanırsa bu satırlar daralır |
| §3.2-10 (önceki sürümler) | uygulanmadı | Oguz'un tercihi |

## Benchmark önerileri (§3.2)

| No | Öneri | Durum |
|---|---|---|
| 1 | Her bölümde "Kısaca" | Uygulanmadı: kısa ve hedefli değişiklik kuralı; metinlerin başında zaten Kısaca var |
| 2 | Temel ilkeler | `01` "Ne yapmıyoruz" ve Kısaca zaten karşılıyor; yalnız tanıtım sitesi ayrımı eklendi |
| 3 | "Kaldırmak silmez" | Uygulandı: `01`, `10`, `12`, `20`, `21`, `22`, `44` |
| 4 | Saklama tablosu | `01` 12. bölüm ve `10` 7. bölümde zaten var |
| 5 | Rol ayrımı | Uygulandı: `01` 13 (uzmanın kayıtları), `41` 3.8 (Google Play'de bağımsız sorumlu); `12` 9.4 zaten |
| 6 | İletişim tercihleri | Uyarlandı: anahtar yok, "şu an göndermiyoruz" cümlesi |
| 7 | Cihazda kalanlar | Uygulandı: `01` 5, `10` 9, `12` 4 |
| 8 | İkinci inceleme | Uygulandı: `44` 10. bölüm (Kurul süresi işler) |
| 9 | Oyunda ebeveyn kapısı tek cümle | Uygulandı: `11` Kısım B |
| 10 | Önceki sürümler sayfası | Uygulanmadı: Oguz'un tercihi ve yayımlama kararı |

## Doldurulan `[SÜRE]`'ler

| Dosya | Yer | Değer | Dayanak |
|---|---|---|---|
| 23 | Kısaca, 10.1, Ek tablo | gecikmeksizin ve her durumda en geç 24 saat | Q28 (koruyucu) |
| 23 | 8.3 | 30 gün | karar 30 |
| 41 | 6. bölüm (uzmanlara bildirim) | 30 gün | karar 30 |
| 20 | 17.2 | 30 gün | karar 18 |
| 22 | 3.6, 16.1 | 30 gün | karar 18 ile aynı gerekçe (metindeki "öneri: 30 gün") |

## Kalan yer tutucular

- Her metinde: `[AD SOYAD]`, `[ADRES]`, `[MERSİS/VKN]`, `[KEP ADRESİ]`, `[TARİH]` (`10`, `11`, `20`, `21`'deki `[YÜRÜRLÜK TARİHİ]` `[TARİH]` oldu).
- Araştırmada değeri olmayan `[SÜRE]`'ler: `12` dış takvim okuma satırı; `20` 13.4 (hizmeti sonlandırma bildirimi) ve not 6; `22` 14.3 (iki yer, fesih bildirim süresi, metinde "öneri: 30 gün"); `23` 11.1 (başvuru iletme, metinde "öneri: 5 iş günü") ve 13.2-b; `41` acil değişiklik satırı.
- Yer tutucu sayılmayanlar: `44` e-posta şablonlarındaki çalışma anı alanları (`[NO]`, `[SON TARİH]`, `[ALINIŞ TARİHİ]`, `[BAĞLANTI]`, `[KLİNİK ADI]`, `[hangi veriler]`); `00` örnek kayıt numarası.

## Teyit bekleyen olgular

- Moyo Ebeveyn iOS derlemesinde RevenueCat anahtarının (`EXPO_PUBLIC_REVENUECAT_IOS_KEY`) gerçekten verildiği (kod anahtar yoksa kimlik göndermez; secret buradan görülemez).
- Moyo Oyun'un Android sürümünde bildirim: `akislar.md` 29'a göre oyun Android jetonu kaydetmez; metin koruyucu yazıldı ("Android sürümünde Google"). game-app ana dalı bu oturumda okunmadı (Oyun penceresi).
- Ebeveyn bildirimlerinde çocuğun adı: `00` §61 adın geçebildiğini, `akislar.md` 29 Android bildiriminde ad olmadığını söylüyor; `01` 5 ve `41` 3.8 bugünkü olguyu (ad geçebilir; sağlık bilgisi ve davranış ayrıntısı yok) anlatır.
- Açmadan silmede doğrulama iletisinin elle mi, otomatik mi gönderildiği (destek akışı, Koordinatör).
- Takip planı bayrağının (`care_plan`) canlıdaki durumu (`30` not 14).
- Her alt işleyen için kabul edilen belge ve tarih (A1, Koordinatör).
