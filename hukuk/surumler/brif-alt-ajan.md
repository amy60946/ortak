# Alt ajan brifi (10 Aralık 2026 yasal metin incelemesi) — iç belge

Amaç: Size verilen `hukuk/*.md` dosyalarını `hukuk/surumler/kontrol-listesi-2026-12-10.md`'deki ölçüte göre gözden geçirip **v2 taslağını yerinde yazmak** ve her değişikliği kayda geçirmek. Hedef: avukata gidecek daha temiz, olgulara uygun, mağaza ve KVKK kontrol listesini karşılayan metin. Avukat görüşü değildir.

Önce oku: `hukuk/surumler/kontrol-listesi-2026-12-10.md`, `hukuk/README.md` (açık sorunlar tablosu), `hukuk/00-olgular.md` (ürün gerçekleri; tek doğruluk kaynağı), `sozlesme/hukuk_notlari.md` bölüm 5 madde 33 (İnci) ve bölüm U (ücretsiz planlar), sonra kendi dosyaların. Gerekirse `sozlesme/akislar.md`, `sozlesme/veritabani.md`, `supabase/migrations/` ile doğrula.

Yazma kuralları:
1. Yalnız kendi dosyalarına yaz. `hukuk/surumler/v1-2026-12-10/` (eski sürüm) ve başka dosyalara dokunma. git komutu çalıştırma (add, commit, checkout yok).
2. Künye tablosunda `| Sürüm | v1 |` → `| Sürüm | v2 |`. Künyenin altındaki `>` iç not bloğunun SONUNA tek satır ekle: `> 10 Aralık 2026: v2 taslağı (KVKK İlke Kararı 2026/347, Apple 5.1.1, olgu denetimi; değişiklik listesi hukuk/surumler/degisiklikler-2026-12-10/). Yayımlanmadı.`
3. Hedefli değişiklik yap, metni baştan yazma. Madde numaralarını koru. Ürünün yapmadığı bir şeyi vaat etme, olgu dosyasında olmayan bir veri/özellik ekleme. Emin olmadığın hukuki noktayı değiştirme; dosyanın "## Avukata notlar" bölümüne yeni numaralı not olarak ekle.
4. Yer tutucuları (`[AD SOYAD]`, `[ADRES]`, `[MERSİS/VKN]`, `[KEP ADRESİ]`, `[SÜRE]`, `[TARİH]`) doldurma, uydurma.
5. Kesin yapılacaklar (dosyanda varsa): "coin" → ilk geçtiği yerde "İnci (oyun içi puan)", sonra "İnci" (teknik ad `coins` yazmaz; Türkçe eklerle: İnci'yi, İnci'ler); deneme/14 gün/davet ödülü kalıntısı varsa ücretsiz plan kararına göre düzelt; aydınlatma metnine onay/kabul beyanı istenmiyor olmalı ("okudum, kabul ediyorum" aydınlatma için değil, sözleşmeler için); aydınlatma ile açık rıza aynı metinde birleşiyorsa ayrı başlık ve ayrı beyan; "5. ve 6. maddeler kapsamında" gibi genel atıf varsa her amaç için somut hukuki sebebe çevir; Apple 5.1.1(i)'nin istediği üç unsur (toplanan veri ve kullanımı; üçüncü tarafların eşdeğer koruması; saklama/silme ve rızayı geri alma, silme isteğinin yolu) gizlilik politikasında açıkça bulunsun; yurt dışı aktarımda 2024 md. 9 dili (standart sözleşme vb.) olgulara uygun olsun; çocuk verisinde üçüncü taraf analiz/reklam olmadığı açık olsun.
6. Dil: Türkçe, sade, kısa cümle; metnin mevcut hitabını koru ("siz"). Tire/uzun çizgi yerine nokta, iki nokta ya da virgül.
7. Her dosya için `hukuk/surumler/degisiklikler-2026-12-10/<dosya-adı>` yaz (aynı ad). Biçim:

```
# <dosya> — v1 → v2
| No | Bölüm | Önce (kısa alıntı) | Sonra (kısa alıntı) | Neden (kaynak: A1…C3 ya da olgu) | Tür (zorunlu / öneri / tutarlılık / dil) |
```
Sonra `## Avukata sorulacaklar (yeni)` (madde madde) ve `## Bakıp değiştirmediklerim` (2–6 madde, neden).

Doğrulama: `python3 tools/legal_seed.py /tmp/seed-test.sql` hatasız çalışmalı (çıktıyı depoya koyma, /tmp'de kalsın); `diff hukuk/surumler/v1-2026-12-10/<dosya> hukuk/<dosya> | head` ile farkın hedefli olduğuna bak.

Teslim notu (kısa, 15 satırı geçmesin): dosya başına değişiklik sayısı, en önemli 3 değişiklik, avukata yeni soru sayısı, emin olmadığın şey.
