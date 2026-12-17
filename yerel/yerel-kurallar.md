# Yerel çalışma kuralları (kullanıcının bilgisayarı)

Kullanıcı kararı 17 Aralık 2026: pencereler buluttan kullanıcının bilgisayarına taşınır; Claude'da **Moyo** projesi altında, her pencere kendi klasöründe. Kurulum ve adımlar `ortak/yerel/README.md`. Ortak kurallar (`ortak/CLAUDE.md`) aynen geçerlidir; yalnız aşağıdakiler yerelde farklıdır.

1. **Klasör = pencere.** Oturum, açıldığı klasörün `CLAUDE.md`'sinde yazan pencere olarak çalışır; yalnız orada "yazar" denen depolara yazar, ötekileri yalnız okur (kural 6). Her pencerenin depoları kendi klasöründedir; başka pencerenin klasörüne dokunulmaz (aynı depo iki pencerede ayrı kopyadır, dallar karışmaz).
2. **İşe başlamadan güncelle:** her depoda `git fetch origin` ve ana daldan güncel durum (`git switch main && git pull --ff-only`; game-app'in ana dalı yoksa varsayılan dalı). Okunan depolar da her seferinde güncellenir.
3. **Dal ve PR bulutta olduğu gibi:** iş `claude/<konu>` dalında yapılır, itilir, PR açılır; ana dala doğrudan itme yok. Birleştirme bulut pencerelerindeki uygulamayla aynı (ortak belge PR'ları koordinatör; ürün kodu kullanıcı onayıyla).
4. **Gizli bilgi:** şifre ve anahtar depoya ya da sohbete yazılmaz; gerekiyorsa yerel `.env` (git'e girmez) ya da GitHub Secrets. Derlemeler (TestFlight, Android, ASC aracı) GitHub Actions'ta çalışmaya devam eder; Unity, Xcode ya da Expo yerelde gerekmez.
5. **Bulutta olup yerelde olmayanlar:**
   - Cloudflare: bulutta bağlı hesap vardı; yerelde gerekirse `npx wrangler login` (kullanıcı tarayıcıda onaylar).
   - claude.ai bağlayıcıları (takip sayfası Docs, Google Drive, artifact): yerel oturumda yoksa kullanıcıya söylenir; takip sayfası tarayıcıdan güncellenir ya da metni kullanıcıya verilir.
   - Pencereler arası mesaj aracı yerelde olmayabilir: bilgi `DURUM.md`'ye, karşı pencerenin şimdi yapması gereken iş tek mesaj metni olarak kullanıcıya verilir, kullanıcı o pencereye yapıştırır.
6. **Bilgisayar uyursa oturum durur.** Uzun iş (derleme bekleme) GitHub Actions'ta sürer; oturum açılınca sonucu okur.
7. **Kota:** ortak `CLAUDE.md` kural 8 aynen: konu bitince yeni oturum, uzun çıktı yok, görsel incelemesi alt ajanda.
8. **Proje ana sohbeti yalnız yönlendirir; bütün işler Mac'te, pencere klasöründeki thread'lerde (kullanıcı kararı 18 Aralık 2026).**
   - Ana sohbet dinler, işi anlar, soru sorar, hangi pencerenin yapacağını söyler ve thread açar. Kendisi dosya yazmaz, kod değiştirmez, commit/push/PR yapmaz, komut çalıştırmaz, App Store / Supabase / Cloudflare işlemi yapmaz.
   - Her geliştirme, düzeltme, belge değişikliği ve aksiyon, ilgili pencerenin yerel klasöründe açılan thread'de yapılır ("Work in a local folder"): `Koordinator`, `Moyo-Ebeveyn`, `Moyo-Mercek`, `Moyo-Oyun`, `Marketing`, `Oyun-Seslendirme`. Hangi işin hangi pencereye ait olduğu `ortak/CLAUDE.md`'de ve bu dosyada.
   - Bulut thread'i açılmaz. Bir iş yalnız bulutta yapılabiliyorsa önce kullanıcıya nedeni söylenip sorulur; onaysız bulutta iş yapılmaz.
   - Thread açarken doğru klasör seçilir; ilk mesaj işi, okunacak dosyaları ve bitince raporlanacakları içerir. Thread'in ilk işi `pwd` ile Mac'teki klasörde çalıştığını doğrulamaktır; yol `/Users/op/` ile başlamıyorsa durur ve kullanıcıya söyler.
