# Elle yedek (Pro plana geçene kadar)

Oguz'un kararı, 28 Aralık 2026: toplu yayından önce elle yedek alınır; Pro plana ilk gerçek kullanıcıdan önce geçilir. Yedek yayın günü, SQL'lerden hemen önce, koordinatör haber verince alınır. Betikler `tools/yedek/`. Prova (uydurma veri, canlıya bağlanmaz, yaklaşık 10 saniye): `bash tools/yedek/prova.sh` → `PROVA GEÇTİ` (28 Aralık 2026: 159 tablo, 1548 satır, 297 bağ). Canlıda ilk kez 29 Aralık 2026'da çalıştı: yedek alındı, geri dönme denemesi `GEÇTİ`. Canlıda yüklü dosya olmadığı için dosyaların inmesi henüz gerçek veriyle denenmedi. Bağlantı havuzu `PGOPTIONS`'ı yok saydığından rol ve salt okuma bağlandıktan sonra ayarlanır (`al.sh`, `oku`).

## Ne yedeklenir

| | |
|---|---|
| Alınır | Veritabanı: `public`, giriş hesapları (`auth`), dosya kayıtları (`storage`); tablolar, işlevler, kurallar ve veri (`pg_dump`) |
| Alınır | Bütün dosyalar (fotoğraf, ses), kova kova; sayı ve boyut canlıyla karşılaştırılır |
| Alınır | Zamanlı işlerin listesi, eklentiler, tablo başına satır sayısı |
| Alınmaz | Vault ve Edge Functions gizli değerleri, giriş ayarları (Google, Apple, e-posta kalıpları), işlevlerin kodu (depoda) |

## Nerede durur

`~/MoyoYedek/leikki.sparsebundle`: git'in ve iCloud'un dışında, AES-256 ile şifreli disk görüntüsü. Şifresi rastgele üretilir ve yalnız bu Mac'in Anahtar Zinciri'nde durur (`leikki-yedek`). Tek kopyadır: Mac bozulursa yedek de gider. Pro plandaki ilk günlük yedek görülünce, en geç 30 gün sonra silinir (silinen ailenin kaydı yedekte daha uzun kalmasın).

## 1. Hazırlık (yapıldı, 28 Aralık 2026, Oguz'un onayıyla; EDB ve Supabase imzaları doğrulandı)

1. PostgreSQL 17 araçları (EDB, yaklaşık 360 MB) indirilip `~/MoyoYedek/arac/pgsql` içine açılır; canlının sürümü 17'den yeniyse o sürüm alınır. Sisteme kurulum yapılmaz.
2. `cd ~/MoyoYedek/arac/cli && npm i supabase@3.8.0`
3. Betik değişirse prova yeniden çalıştırılır.

## 2. Yayın günü

1. Panelden bakım açılır (yedek sırasında kayıt değişmesin).
2. Oguz bir kez izin verir: `~/MoyoYedek/arac/cli/node_modules/.bin/supabase login`, açılan tarayıcı sayfasında onay. Veritabanı şifresi gerekmez, yazılmaz.
3. `tools/yedek/al.sh` → son satır `YEDEK ALINDI`.
4. `tools/yedek/dene.sh` → yedek, internete kapalı geçici bir yerel veritabanına döndürülür, satır sayıları ve bütün bağlar denetlenir, kopya silinir. Son satır `GEÇTİ` olmadan SQL çalıştırılmaz.
5. `supabase logout`: verilen izin Mac'ten kalkar.

## 3. SQL'den sonra bir şey bozulursa

1. SQL dosyası hata verdiyse hiçbir şey değişmemiştir (tek işlem); yedeğe gerek yoktur.
2. İşlev ya da kural bozulduysa eskisi depodaki göçlerden ya da yedekten tek tek geri konur; veri geri alınmaz.
3. Veri bozulduysa yalnız o kayıtlar yerel kopyadan taşınır. Bütün veritabanını geri almak `yedekten-donme.md` "Canlı bozulursa" sırasıyla ve Oguz'un ayrı onayıyla yapılır; 4. adımdaki panel düğmesi ücretsiz planda olmadığı için yerini `pg_restore` alır.
