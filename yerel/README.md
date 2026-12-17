# Moyo pencerelerini kendi bilgisayarında çalıştırmak

Kullanıcı kararı 17 Aralık 2026: buluttaki Moyo pencereleri (Koordinatör, Moyo, Moyo Mercek, Moyo Oyun, Marketing, Oyun seslendirme) kullanıcının bilgisayarına taşınır. Claude'da hepsi **Moyo** projesi altında durur. Her pencere kendi klasöründe çalışır ve o klasörde yalnız kendi depoları bulunur; bulutta olduğu gibi.

## Klasör düzeni (kurulum betiği kendisi yapar)

```
Moyo/
  Koordinator/       ortak, admin-panel  (+ okumak için parent-app, clinic-app, game-app)
  Moyo-Ebeveyn/      parent-app, ortak
  Moyo-Mercek/       clinic-app, ortak
  Moyo-Oyun/         game-app, ortak
  Marketing/         ortak, marketing
  Oyun-Seslendirme/  ortak, marketing, game-app
```

Her pencere klasörüne bir `CLAUDE.md` konur (`ortak/yerel/pencere/<klasör>.md`). Bu dosya oturuma hangi pencere olduğunu, hangi depolara yazacağını ve hangilerini yalnız okuyacağını söyler; ortak kuralları (`ortak/CLAUDE.md`) ve yerel farkları (`ortak/yerel/yerel-kurallar.md`) içe alır.

## Adımlar

### Adım 0: Bulut pencerelerini devre hazırla (her bulut penceresine bir kez)
Her bulut penceresine şu mesajı yapıştır:

> Bu pencereyi kendi bilgisayarıma taşıyorum. Yarım işin varsa dalına itip kaydet; DURUM.md'ye bugünkü satırını yaz; takip sayfasındaki satırını güncelle; açık PR aboneliklerini ve zamanlayıcıları kapat. Sonra yerel pencerenin ilk mesajını hazırla: bekleyen işler, açık dallar ve PR'lar, benden beklenen kararlar. Kısa tut.

Gelen "ilk mesaj" metnini bir yere kopyala (Adım 7'de lazım).

### Adım 1: Claude masaüstü uygulaması
https://claude.ai/download adresinden indir, kur, hesabınla giriş yap.

### Adım 2: Git
- **Mac:** Terminal'i aç (Spotlight: ⌘ + boşluk, "Terminal" yaz). `git --version` yaz, Enter. Kurulum penceresi çıkarsa "Yükle"ye bas, bitmesini bekle.
- **Windows:** https://git-scm.com/download/win → indir → bütün soruları varsayılanla geç (Next, Next … Install).

### Adım 3: GitHub girişi
1. https://cli.github.com adresinden GitHub CLI'yi indirip kur (Mac: `.pkg`, Windows: `.msi`).
2. Terminal'i (Windows'ta PowerShell'i) kapatıp yeniden aç, sırayla yaz:
   - `gh auth login` → "GitHub.com" → "HTTPS" → "Yes" → "Login with a web browser". Ekrandaki 8 haneli kodu tarayıcıda açılan sayfaya gir, onayla.
   - `gh auth setup-git`
3. (Önerilir) https://nodejs.org adresinden **LTS** sürümünü kur: pencereler testleri yerelde de çalıştırabilsin.

### Adım 4: Moyo klasörü
- **Mac:** Finder → Belgeler → yeni klasör: `Moyo`. Terminal'de: `cd ~/Documents/Moyo`
- **Windows:** Dosya Gezgini → Belgeler → yeni klasör: `Moyo`. Klasörü aç, üstteki adres çubuğuna `powershell` yaz, Enter (PowerShell bu klasörde açılır).

### Adım 5: Kurulum
Aynı pencerede tek komut:
- **Mac:** `curl -fsSL https://raw.githubusercontent.com/amy60946/ortak/main/yerel/kur.sh | bash`
- **Windows:** `irm https://raw.githubusercontent.com/amy60946/ortak/main/yerel/kur.ps1 | iex`

Sonunda altı klasör listelenir. "HATA … indirilemedi" görürsen Adım 3'ü yeniden yap ve komutu tekrar çalıştır (var olanlara dokunmaz).

### Adım 6: Claude'da Moyo projesi ve pencereler
1. Masaüstü uygulamasında **Code** bölümüne geç.
2. Yeni proje aç, adı **Moyo** olsun (uygulama proje sunuyorsa).
3. Her pencere için yeni oturum başlat: çalışma yeri olarak **yerel (bilgisayarım)** seç, klasör olarak `Moyo/<pencere klasörü>` seç (ör. `Moyo/Koordinator`). Oturuma pencere adını ver (Koordinatör, Moyo, Moyo Mercek, Moyo Oyun, Marketing, Oyun seslendirme).
4. Uygulama bir işlem için izin sorarsa (dosya yazma, `git push` gibi) oku, uygunsa izin ver.

Ekrandaki adlar burada yazandan farklıysa ekran görüntüsü gönder; yönlendirilirsin.

### Adım 7: İlk mesaj (her yerel pencereye)
> Sen bu klasörün CLAUDE.md'sinde yazan pencere olarak çalışıyorsun. Depoları güncelle, ortak/CLAUDE.md ve DURUM.md son kayıtlarını oku. Bulut penceresinin devir notu şu: (Adım 0'da kopyaladığın metni buraya yapıştır). Kaldığın yerden devam et; önce benden beklenen kararları sor.

### Adım 8: Bulut pencerelerini kapat
Yerel pencere ilk işini sorunsuz yapınca, bulutta aynı adlı pencereyi arşivle. İkisi aynı anda aynı dalda çalışmasın.

### Güncelleme
Yeni bir pencere eklenirse ya da klasör bozulursa Adım 4–5'i yeniden çalıştırmak yeter. Depolar Claude oturumlarınca güncellenir (`yerel-kurallar.md` madde 2).

## Kapsam dışı depolar
`okti-dunyasi` ve `travel-app` Moyo pencerelerinin parçası değildir; betik indirmez.
