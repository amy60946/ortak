# Adlar ve adresler (28 Aralık 2026)

Ürün ailesinin adı **Leikki** oldu; alan adı `leikki.com.tr`. Bu depodaki eski belgelerde ve kayıtlarda geçen "Moyo", "Moyo Mercek" ve "Moyo Oyun" sırasıyla Leikki, Leikki Uzman ve Leikki Oyun demektir. Eski DURUM kayıtları ve uygulanmış göçler değiştirilmez.

## 1. Adlar

| Eski | Yeni | Ekler |
|---|---|---|
| Moyo | Leikki | Leikki'de, Leikki'den, Leikki'nin, Leikki'yi, Leikki'ye, Leikki'yle |
| Moyo Mercek | **Leikki Uzman** (Oguz, 28 Aralık 2026; "Leikki Mercek" kullanılmaz) | Uzman'da, Uzman'dan, Uzman'ın, Uzman'ı, Uzman'a, Uzman'la |
| Moyo Oyun | Leikki Oyun | değişmez (Oyun'da, Oyun'un) |

Pofi Adası, Okti ve öteki içerik adları aynı kalır. Her cümle yeni ada göre okunur; ünlü uyumu değişir (Moyo'da → Leikki'de).
İşaret ve uygulama simgeleri aynı kalır. "moyo" yazısı aynı yuvarlak harflerle "leikki" olur (kullanıcı kararı 28 Aralık 2026); tek kaynak clinic-app `tools/logo/kaynak/leikki-yazi.svg`. Görselin erişilebilirlik adı Leikki olur.

## 2. Adresler

| Eski | Yeni |
|---|---|
| moyoapp.com.tr | leikki.com.tr |
| www.moyoapp.com.tr | www.leikki.com.tr (köke yönlenir) |
| ebeveyn.moyoapp.com.tr | ebeveyn.leikki.com.tr |
| uzman.moyoapp.com.tr (web uygulaması) | uzman.leikki.com.tr |
| mercek.moyoapp.com.tr (uzman tanıtım sitesi) | **leikki.com.tr/uzman** (alt sayfalar /uzman/fiyat, /uzman/guvenlik …) |
| destek@, noreply@, davet@ moyoapp.com.tr | aynı ad, @leikki.com.tr |
| admin panel | değişmez, workers.dev adresinde kalır |

Gönderilen e-postalar 28 Aralık 2026'dan beri yalnız @leikki.com.tr'den çıkar; Resend anahtarları eski alan adıyla göndermez.

Gelen e-posta için tek adres destek@leikki.com.tr'dir (Oguz'un 20 Kasım 2026 kararı). kvkk@ adresi açılmaz ve metinlerde kullanılmaz.

`mercek.leikki.com.tr` açılmaz. Uzman uygulaması iki yerde "Uzman" adını taşır: tanıtım `leikki.com.tr/uzman`, uygulama `uzman.leikki.com.tr`. Paketler Leikki Uzman Pro ve Leikki Uzman Klinik olur.

Öteki yollar aynı kalır: /yasal/*, /destek, /hesap-silme, /oyun/indir, /rutin-kartlari, /davet, /d/*, /auth, /blog/*, /.well-known/*.
leikkiapp.com, leikkiapp.com.tr, leiki.com.tr, leyki.com.tr yalnız leikki.com.tr'ye yönlenir; hiçbir metinde ve kodda kullanılmaz.

## 3. Kod kuralı: yeniyi yaz, eskiyi de kabul et

- Kullanıcıya gösterilen ve uygulamanın ürettiği her adres yeni olur.
- Gelen bağlantıda iki adres de kabul edilir (davet /d/*, /auth, QR). Eski adres listeden çıkarılmaz.
- iOS `associatedDomains` ve Android `intentFilters`: eski satırlar kalır, yeniler eklenir (parent-app: leikki.com.tr ve ebeveyn.leikki.com.tr; clinic-app: uzman.leikki.com.tr).
- `/.well-known/apple-app-site-association` ve `assetlinks.json` içeriği değişmez; aynı dosya iki adreste de durur.
- Sitelerde canonical, sitemap, og:url ve JSON-LD yeni adrese döner. Eski site şimdilik yönlendirilmez, çalışmaya devam eder.

## 4. Değişmeyecekler

Paket kimlikleri, uygulama şemaları (parentapp, clinicapp, pofiadasi), abonelik ürün kodları, Supabase proje adresi, telefonda saklanan anahtarlar (ör. moyo.appearance.v1), veritabanındaki `mercek` site anahtarı ve koddaki iç adlar (MK_MERCEK gibi), Cloudflare Worker adları (moyo-site, moyo-ebeveyn, moyo-mercek, moyo-uzman, moyo-www, admin-panel), `x-moyo-*` başlıkları, tablo, sütun, işlev ve bayrak adları, eski DURUM kayıtları.

## 5. Sunucu işlevleri ve e-posta

- Tarayıcı izin listesi (CORS) iki alan adını da tanır: `supabase/functions/*/index.ts` içindeki ortak blok, denetimi `cors.test.ts`.
- Ziyaret sayımı (`site-beacon`): `leikki.com.tr/uzman` ve altı `mercek` sitesi olarak, yolu öneksiz sayılır; önceki adresin sayılarıyla aynı satırda durur.
- E-posta şablonları (`tools/eposta/uret.mjs`) iki alan adının `/auth` adresini de tanır: eski sürümü kullanan kişinin onay ve şifre bağlantısı çalışmaya devam eder.
- `support` iki alan adını da "kendi adresimiz" sayar; oraya otomatik yanıt gitmez (döngü olmaz).
- Yayın sırası: önce DNS, siteler ve Resend'de `leikki.com.tr` doğrulaması; sonra işlevler, şablonlar ve gizli değerler (`MAIL_FROM`, `BRAND_NAME`, `LEGAL_PUBLIC_URL`, varsa `INVITE_BASE_URL`); en son uygulama sürümleri.
