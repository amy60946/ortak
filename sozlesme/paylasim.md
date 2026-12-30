# Sosyal medya paylaşımı (Marketing → onay → yayın)

> 28 Ekim 2026, kullanıcı kararı: içerikler Marketing penceresinde standart paketle hazırlanır, **her paylaşım panelde owner onayıyla** yayımlanır; paylaşım servisi **Zernio** (ücretsiz plan, 2 hesap: Instagram + TikTok; YouTube Shorts sonra ücretli 3. hesap). X şimdilik yok (her gönderi ücretli, kitle zayıf); Facebook ayrı kanal değil (Instagram'ın "Facebook'ta da paylaş" ayarı denenecek). Kurallar: `hukuk/45-pazarlama-kurallari.md` §8.

> 29 Aralık 2026, kullanıcı kararı: **Instagram, TikTok ve YouTube Buffer'ın ücretsiz planından** çıkar ("hepsi bir arada olsun"); panelde tek onay. Ayrıntı: "Buffer". Bilgisayar kapalıyken de çıkar: sıra Buffer'da durur. Zernio başka hesaplar için kalır.

## Kim ne yapar

| Kim | Ne |
|---|---|
| Marketing penceresi (`amy60946/marketing`, özel) | Paketi hazırlar (video + platform metinleri + kontrol listesi), ana dala gönderir; GitHub iş akışı `tools/paylasim/gonder.mjs` ile servise **taslak** olarak yükler. Onay durumunu ve düzeltme notlarını `durum` ile okur. Yayınlayamaz. |
| `social` Edge Function (bu depo) | Tek kapı. Marketing'i GitHub'ın imzaladığı kimlikle (OIDC) tanır: yalnız `amy60946/marketing`, yalnız `main`. Paketi denetler, taslak açar. Panel isteğinde yetkiyi SQL'e sordurur. Zernio anahtarı yalnız burada. |
| Yönetim paneli › Paylaşım (owner) | Videoyu izler, metinleri düzeltir, saat ve platform seçer, **Onayla** / **Düzeltme iste** / **Sil**. Her biri gerekçeli ve denetim kaydında. |
| Zernio | Onaylanan gönderiyi saatinde platformlara yollar; sonuç sayılarını verir. Sosyal hesaplar Zernio'ya **platformun kendi izin ekranıyla** bağlanır; şifre kimseye verilmez. |

## Akış

1. Marketing: `paylasim/hazir/<id>/` klasörüne `paket.json` + medyayı koyar ve ana dala alır. Video: `video.mp4` (+ isteğe bağlı `kapak.jpg`); kaydırmalı: `01.jpg`, `02.jpg` … (sırayla); hikâye: `video.mp4` ya da tek `01.jpg`.
2. İş akışı: `upload` → dosya servise yüklenir → `submit` → servis üzerinde **taslak** (`isDraft`). Kurala uymayan paket hata listesiyle geri döner, taslak açılmaz.
3. Panel › Paylaşım › **Onay bekliyor**: owner videoyu izler; uyarılar (sağlık iddiası, çocuğa çağrı, kaynaksız araştırma) üstte. Onaylayınca taslak **planlı** olur (TikTok'un "içeriği önizledim" ve "yayın için açık rıza" alanları yalnız bu anda işaretlenir).
4. **Düzeltme iste**: not taslağa yazılır ve **hemen** Marketing'e gider (aşağıda "Geri bildirim"); Marketing aynı `id` ile `surum`u artırıp yeniden gönderir, kullanıcıya "panelde yeni sürüm hazır" der; eski taslak kendiliğinden silinir. Onay ya da yeniden düzeltme yine panelde (döngü).
5. Yayından sonra sonuç sayıları (izlenme, beğeni, yorum, paylaşım, kaydetme) panelde ve `durum` çıktısında görünür. Servis planı analizi kapsamıyorsa boş kalır.

## Paket (`paket.json`)

| Alan | Zorunlu | Kural |
|---|---|---|
| `id` | evet | küçük harf, rakam, tire; 3–80 (ör. `2026-11-03-uyku-rutini`) |
| `surum` | hayır | 1–99, varsayılan 1. Düzeltmede artırılır |
| `baslik` | evet | 3–120; panelde ve servis kaydında görünen iç başlık |
| `tur` | hayır | `video` (varsayılan) · `kaydirmali` · `hikaye` (29 Ekim 2026). Aşağıdaki "Türler" tablosu |
| `platformlar` | evet | `instagram`, `tiktok`, `youtube`, `facebook`, `threads`, `linkedin` (servise bağlı hesabı olanlar) |
| `metin.<platform>` | seçilen her platform (hikâyede yok) | Instagram/TikTok 2200, YouTube açıklaması 5000, Threads 500, LinkedIn 3000 karakter. Etiketler metnin içine yazılır |
| `youtube_baslik` | YouTube varsa | en çok 100, `<` `>` olmaz |
| `onerilen_zaman` | hayır | saat dilimli ISO, ör. `2026-11-03T20:30:00+03:00`; panelde değiştirilebilir. Servisteki taslağa saat olarak verilmez (saati geçen taslak servis listesinden düşüyor), metadata'da durur; gerçek saat onayda verilir |
| `yapay_zeka` | evet (true/false) | **Kullanıcı kararı 29 Ekim 2026: `false` gönderilir** (etiket açılmaz, `hukuk/45` 8.4). `true` olursa Instagram "AI info", TikTok "AI-generated", YouTube "değiştirilmiş/sentetik içerik" etiketi açılır. Panelde anahtar yok; değer paketten |
| `ticari` | evet (true/false) | Ürün/marka tanıtımı varsa `true` → TikTok "Your brand" beyanı |
| `kaynaklar` | bilgi içeriğinde | en çok 10; araştırma/literatür künyesi (`hukuk/45` 1.4) |
| `kontrol` | evet, dördü de `true` | `saglik_iddiasi_yok`, `cocuga_cagri_yok`, `gercek_cocuk_verisi_yok`, `muzik_telifsiz` |
| `not` | hayır | onaylayana not (en çok 1000) |
| `video`, `gorseller`, `kapak` | — | gönderici doldurur (yükleme sonrası adresler; `gorseller` sırayla) |

### Türler

| `tur` | Medya | Platformlar | Metin | Not |
|---|---|---|---|---|
| `video` | tek dikey video (9:16), isteğe bağlı kapak | hepsi (YouTube yalnız burada) | evet | Instagram Reels, TikTok video, YouTube Shorts |
| `kaydirmali` | 2–20 görsel, JPG önerilir (1080×1350 ya da 1080×1920); Facebook seçiliyse en çok 10 | `instagram`, `tiktok`, `facebook` | evet | TikTok'ta fotoğraf gönderisi: başlık ilk satırdan 90 karakter, tam metin açıklamada; düet/birleştirme yok |
| `hikaye` | tek görsel ya da en çok 60 sn video | `instagram`, `facebook` | **yok** (platformlar hikâyede yazı almaz) | 24 saat görünür; yazı/etiket görselin içine işlenir |

Sabit platform ayarları (sunucuda): TikTok herkese açık, yorum açık, düet/birleştirme kapalı; YouTube herkese açık, **çocuklara yönelik değil** (`madeForKids: false` — içerik ebeveyne), kategori Eğitim; Instagram Reels akışta da görünür.

## Marketing iş akışı (örnek, `amy60946/marketing/.github/workflows/paylasim.yml`)

```yaml
name: Paylaşım
on:
  push:
    branches: [main]
    paths: ['paylasim/hazir/**']
  schedule: [{ cron: '17 6 * * *' }]   # her gün durum
  workflow_dispatch:
permissions:
  contents: write
  id-token: write        # GitHub kimliği (sır yok)
jobs:
  gonder:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/checkout@v4
        with: { repository: amy60946/ortak, path: ortak }
      - uses: actions/setup-node@v4
        with: { node-version: 22 }
      - name: Yeni paketleri gönder
        if: github.event_name == 'push'
        run: |
          dirs=$(git diff --name-only ${{ github.event.before }} ${{ github.sha }} -- paylasim/hazir | cut -d/ -f1-3 | sort -u | while read d; do [ -f "$d/paket.json" ] && echo "$d"; done)
          [ -z "$dirs" ] || node ortak/tools/paylasim/gonder.mjs gonder $dirs
      - name: Durum
        if: always()
        run: node ortak/tools/paylasim/gonder.mjs durum paylasim/durum.json
      - name: Durumu kaydet
        if: always()
        run: |
          git config user.name "paylasim-bot"; git config user.email "paylasim-bot@users.noreply.github.com"
          git add paylasim/durum.json; git commit -m "paylaşım durumu" || true; git push || true
```

## Geri bildirim (panel → Marketing, 29 Ekim 2026)

Kullanıcı isteği: "Düzeltme istediğimde talebim Marketing'e doğrudan aksın; Marketing düzeltsin, bana tekrar göndersin."

- Panelde **Düzeltme iste**, **Onayla** ya da **Sil** (yalnız Marketing'in gönderdiği gönderiler) başarılı olunca `social` işlevi `amy60946/marketing` deposundaki **açık geri bildirim PR'ına** (dal `paylasim-geri-bildirim`, taslak PR, hiç birleştirilmez) bir yorum yazar ve paylaşım iş akışını çalıştırır (`durum.json` tazelenir).
- Marketing oturumu bu PR'a abonedir (`subscribe_pr_activity`); yorum gelince uyanır. Yorum: başlık (✏️ Düzeltme istendi / ✅ Onaylandı / 🗑️ Silindi), paket ve sürüm, alıntılanmış not, sonraki sürüm numarası; sonda makine satırı `<!-- paylasim:{"olay","id","paket","surum"} -->`.
- Düzeltmede Marketing: notu uygular, `surum`+1 paketi kullanıcının onayıyla ana dala alır, kullanıcıya "panelde yeni sürüm hazır" der. Yayın kararı yalnız panelde.
- Bildirim gidemezse panel işlemi yine geçerlidir; panel "Marketing'e bildirilemedi: <neden>" gösterir, günlük iş akışı yedektir.
- Anahtar: `MARKETING_GITHUB_TOKEN` (Supabase → Edge Functions → Secrets). GitHub **ince yetkili** anahtar (fine-grained): yalnız `amy60946/marketing`; izinler **Pull requests: Read and write**, **Actions: Read and write** (Metadata: Read kendiliğinden). Süre en çok 1 yıl; bitmeden yenilenir. Anahtar yoksa panel "otomatik bildirim kapalı" der.
- Yorumlar anahtarın sahibinin (kullanıcının) adıyla görünür; sondaki _Yönetim paneli (otomatik)_ satırı ayırır.

## Takvim (Marketing'in planı görmesi, 10 Kasım 2026)

Kullanıcı isteği: "Panele giden içeriklerin hangi gün, saat planda olduğunu Marketing penceresi görsün." Gönderici `durum` her çalıştığında (günde iki kez, her yeni pakette, panelde Onayla / Düzeltme iste / Sil sonrasında) `paylasim/durum.json`'un başına `takvim` yazar (`tools/paylasim/takvim.mjs`, testi `takvim.test.mjs`). Kaynak `status` çıktısı; `social` işlevi değişmedi, Marketing deposunda değişiklik gerekmez. İşleyiş referansı: Buffer "Queue", Later ve Hootsuite "Planner" (gün başlığı altında saat sırası, durum, platform, boş aralıklar).

| Alan | Ne |
|---|---|
| `takvim.ozet` | `planli`, `onay_bekliyor`, `duzeltme_istendi`, `sorun` sayıları; `siradaki_yayin` (bir sonraki planlı gönderi satırı), `son_planli_gun`, `bos_gun_sayisi` |
| `takvim.gunler[]` | Türkiye saatiyle gün gün (son 7 gün + ileri tarihler, saat sırasıyla): `tarih` (YYYY-MM-DD), `gun` ("11 Kasım Çarşamba"), `bugun`, `gonderiler[]` |
| `gonderiler[]` (takvimde) | `saat` ("21:00"), `durum` (Onay bekliyor · Düzeltme istendi · Planlı · Yayında · Sorun), `kesin` (true = panelde onaylanmış ya da yayımlanmış saat; false = paketin `onerilen_zaman`'ı, gerçek saat onayda verilir), `gecikti` (önerilen saat geçti, hâlâ onay bekliyor), `satir` (tek satırlık özet), `paket`, `surum`, `tur`, `baslik`, `platformlar`, `platform_durumu`, `baglantilar` (yayımlanan gönderi adresleri), düzeltmede `duzeltme_notu` |
| `takvim.saatsiz[]` | saati olmayan bekleyen gönderiler |
| `takvim.bos_gunler[]` | bugünden itibaren 14 gün içinde planlı, onay bekleyen ya da düzeltilen gönderisi olmayan günler ("15 Kasım Pazar") |

İş akışı günlüğü de ileri tarihli günleri ve boş günleri yazar. Saat panelde onayda değişir; değişiklik Marketing'e onay yorumu (`Yayın: …`) ve tazelenen `durum.json` ile gelir.

## Ölçümler (30 Ekim 2026)

Kaynak: Zernio'nun gönderi analizi (`GET /v1/analytics?postId=`); ayrı Instagram/TikTok anahtarı gerekmez. `status` ve panel yayımlanan son 20 gönderi için verir:
`stats` (toplam) ve `statsByPlatform[]` (`platform`, `sync`, `url` + aynı alanlar), `measuredAt` (ölçüm zamanı). Alanlar: `views` izlenme, `reach` erişim, `impressions` gösterim,
`likes`, `comments`, `shares` paylaşım/gönderme, `saves` kaydetme, `avgWatchMs` ortalama izlenme süresi (ms), `totalWatchMs` toplam izlenme (ms), `skipRate` ilk 3 sn'de geçme (%, Instagram Reels),
`completionRate` sonuna kadar izleme (0–1, TikTok işletme), `follows`, `profileViews`. Platform vermezse `null`. Saniye saniye izlenme eğrisi ve yeniden paylaşım yok.
Gönderici `durum` her çalıştığında `paylasim/olcum/<paket>.jsonl`'a satır ekler: `{t, id, surum, toplam, platformlar}`.

## `social` işlevi

`POST https://uhelhxqgpcjemadhsifx.supabase.co/functions/v1/social` — "Verify JWT" **kapalı**. Secret: `BUFFER_API_KEY` (isteğe bağlı, TikTok) ve `ZERNIO_API_KEY` (Supabase → Edge Functions → Secrets). Kod ve testleri: `supabase/functions/social/index.ts`, `index.test.ts`.

| Kim | `action` | Gövde | Döner |
|---|---|---|---|
| Marketing | `upload` | `filename, contentType (video/mp4, video/quicktime, image/jpeg, image/png), size ≤ 1 GB` | `uploadUrl` (1 saat, PUT), `publicUrl` |
| Marketing | `submit` | `paket` | `id, warnings` · 400 `errors[]` · 409 sürüm zaten onaylı |
| Marketing | `status` | — | `posts[]` (özet + `tur` + `images` + `changesNote` + `stats`; gönderici bundan `takvim` üretir, yukarıda), `usage` (plan, bu dönem kullanılan / hak, yenilenme günü; kullandıkça öde planında bağlı hesap sayısı ve bu dönem harcama; servis vermezse `null`). 29 Ekim 2026: hesap **Usage-Based** (kullandıkça öde) planında → gönderi sınırı yok, ücret bağlı hesap başına |
| Panel (her admin) | `overview` | — | `role, accounts[], posts[], usage` |
| Panel (owner) | `approve` | `id, reason, scheduledFor (≥ 2 dk sonra, ≤ 180 gün), platforms, captions, yapay_zeka` | `post, notify` |
| Panel (owner) | `request_changes` | `id, reason` (not Marketing'e gider) | `post, notify` |
| Panel (owner) | `delete` | `id, reason` (yayımlanmış olan silinmez) | `deleted, notify` |

`notify`: `null` (anahtar yok ya da Marketing'in gönderisi değil), `{ok: true}` ya da `{ok: false, error}`.

Gönderi grupları (`group`): `onay` (taslak), `duzeltme` (düzeltme istenmiş taslak), `planli`, `yayinda`, `sorun` (başarısız / kısmen başarısız).

Yetki: `admin_social_check(action, ref, reason, after, dry)` (`migrations/20261028300000_admin_social.sql`, uygulandı 28 Ekim 2026): `view` her admin; `approve`, `request_changes`, `delete` yalnız owner + iki adımlı doğrulama; değişiklik servis çağrısından **önce** `admin_audit`'e (`system`, `social:<id>`) yazılır, kayıt yazılamazsa işlem yapılmaz; servis işlemi olmazsa ikinci kayıt `sonuc: 'olmadı'` düşer (28 Aralık 2026, `social` işlevi; yayınlanmadı). Panel başarıyı gönderinin kendisini yeniden okuyarak söyler. Bu veritabanında içerik ya da hesap bilgisi tutulmaz.

## Buffer

- `BUFFER_API_KEY` tanımlıysa platformları yalnız `instagram`, `tiktok`, `youtube` olan paketler Buffer'dan çıkar; başka platform içeren paket ve anahtar yokken her şey Zernio'dan. Paket biçimi, Marketing iş akışı ve panel değişmez.
- **Taslak ve plan kaydı** kendi veritabanımızda: `social_posts` (`migrations/20261229200000_social_posts.sql`; yalnız sunucu anahtarı). Kimlik paket + sürümden üretilir. Durum `draft` → `planning` (onay sürüyor) → `scheduled`. Her yazma okunan sürümü (`rev`) denetler: aynı anda iki onaydan biri 409 alır.
- **Medya** `social-media` kovasında (okuma açık, ad rastgele, dosya en çok 50 MB; ücretsiz planda toplam 1 GB uygulamalarla ortak). Hiçbir kayıtta geçmeyen ya da iki gün önce yayımlanmış gönderinin dosyası `status` çağrısında silinir; yayımlananın videosu platformdaki bağlantıdan izlenir.
- **Buffer'a onaydan önce hiçbir şey gitmez.** Onayda sıra: hesaplar bağlı mı ve kuyruk açık mı → medya Buffer'a bir kez kopyalanır → seçilen platformlar aynı saate planlanır → kayıt planlı olur. Biri olmazsa hepsi geri alınır. Açılan gönderinin kimliği hemen kayda yazılır; işlev yarıda kesilirse üç dakika sonra paket yeniden onay bekler ve sonraki onay önce eskileri siler. Yanıt kaybolursa gönderi Buffer'da aranır, ikinci kez açılmaz.
- Panel ve `status` gerçek durumu, bağlantıyı ve ölçümü Buffer'dan okur ve son görüleni kayda yazar (Buffer listesi son 100 gönderi; ölçüm günde bir, YouTube'da 90, ötekilerde 30 gün yenilenir). Buffer okunamazsa liste yine açılır.
- Planlı gönderi silinince Buffer'dakilerin hepsi silinir. Biri yayındaysa ya da hesap bağlı değilse hiçbirine dokunulmaz.
- Etiketler: Instagram `reel` / `post` / `story`; YouTube Shorts, herkese açık, çocuklara yönelik değil, kategori Eğitim; yapay zekâ beyanı üçünde de onaydaki seçim.
- Farklar: özel kapak görseli kullanılmaz (Buffer'ın ücretsiz planında yok; kapak videodan alınır, paket uyarı alır); TikTok'ta yorum, düet ve görünürlük ayarı hesabın kendi ayarıdır. Instagram hesabı profesyonel türde olmalı.
- Ücretsiz plan sınırları (Buffer belgeleri, 29 Aralık 2026): 3 kanal, kanal başına aynı anda 10 planlı gönderi, 1 anahtar, 15 dakikada 150, günde 600, 30 günde kanal başına 1.000 istek. Panelin her açılışı 3 istektir.
- Denendi: bütün istekler Buffer'ın yayımladığı şemaya göre geçerli; akış sahte servisle testli. **Gerçek hesapta denenmedi.**

## Kurulum (kullanıcı)

1. ✔ Pazarlama e-postası; Instagram profesyonel hesap, TikTok işletme hesabı; ikisinde iki adımlı doğrulama.
2. ✔ zernio.com → ücretsiz plan → Accounts → Instagram ve TikTok'u bağla (platformun izin ekranı).
3. ✔ Zernio → API Keys → yeni anahtar → **Supabase → Edge Functions → Secrets → `ZERNIO_API_KEY`** (anahtar sohbete ya da depoya yazılmaz).
4. SQL: `migrations/20261028300000_admin_social.sql` ✔ uygulandı; işlev `social` ✔ yayında (Verify JWT kapalı) — 28 Ekim 2026.
5. ✔ Marketing penceresi: iş akışı ve ilk paket (29 Ekim 2026, deneme-1 → düzeltme → sürüm 2).
6. Geri bildirim: Marketing penceresi `paylasim-geri-bildirim` dalından taslak PR açar ve abone olur; kullanıcı ince yetkili GitHub anahtarını `MARKETING_GITHUB_TOKEN` olarak ekler; `social` işlevi yeniden yayımlanır.
