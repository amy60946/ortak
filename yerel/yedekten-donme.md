# Yedekten geri dönme

Bir gün veritabanı bozulursa ya da yanlışlıkla silme olursa ne yapılacağı. Prova uydurma veriyle Mac'te yapılır; gerçek yedekle deneme ve canlıya dönüş yalnız Oguz'un o işe özel onayıyla.

## Ne döner, ne dönmez

| | |
|---|---|
| Döner | Hesaplar, aileler, çocuklar, rutinler, davranış kayıtları, uzman notları, ayarlar |
| Dönmez | Yedekten sonra girilen her şey (günlük yedekte en çok 24 saatlik kayıt) |
| Dönmez | **Fotoğraf ve ses dosyaları.** Supabase yedeği dosyaların yalnız listesini tutar ([Supabase](https://supabase.com/docs/guides/platform/backups)) |
| Yanlışlıkla geri gelir | O arada hesabını silen ailelerin kayıtları. Bunun için silinenler listesi tutulur (aşağıda) |

## Yapılmayacak şey

Supabase panelindeki **"Restore to a new project" düğmesi deneme için kullanılmaz.** Kopya, açılır açılmaz zamanlı işleri de çalıştırır ve bunu önceden durdurmanın yolu yoktur ([Supabase](https://supabase.com/docs/guides/platform/clone-project)). Bizde her dakika çalışan hatırlatma işi ve canlı adrese bağlı dört çağrı var: kopya, gerçek ailelere bildirim ve e-posta gönderebilir, dosya silme işini başlatabilir.

## Prova (uydurma veri, onay gerekmez)

```bash
cd tools/yedek-denemesi && npm i && node dene.mjs
```

Yaklaşık 10 saniye sürer. Boş bir kopya kurar, yedeği yükler, 299 bağı ve güvenlik kurallarını denetler, silinen aileyi yeniden siler, bozuk yedeği yakalayıp yakalamadığını da sınar. Son satır `GEÇTİ` olmalı. Her veritabanı değişikliğinden sonra ve üç ayda bir çalıştırılır.

| Tarih | Sonuç |
|---|---|
| 28 Aralık 2026 | GEÇTİ: 160 tablo bire bir aynı, 299 bağın hiçbiri kopuk değil |

## Gerçek yedekle deneme (ayrı onay ister)

Gerçek ailelerin verisi içerdiği için yalnız Oguz'un Mac'inde, disk şifrelemesi (FileVault) açıkken, internete kapalı yerel PostgreSQL'de yapılır. Buluta, sohbete ve depoya hiçbir parçası konmaz.

Adımlar ve betikler `elle-yedek.md`: `tools/yedek/al.sh` yedeği alır, `tools/yedek/dene.sh` internete kapalı geçici bir PostgreSQL'e döndürür, satır sayılarını canlıyla karşılaştırır, `denetle.sql` çalıştırır ve yerel veritabanını siler. Ekrana yalnız sayılar gelir.

## Canlı bozulursa

Önce karar: az sayıda kayıt silindiyse bütün veritabanı geri alınmaz; kopyadan yalnız o kayıtlar taşınır. Bütün veritabanı bozulduysa:

1. **Bakım ekranı:** panel › Ayarlar, üç uygulamada bakım açılır.
2. **Silinenler listesi:** SQL Editor'de `select public.deleted_ledger_export();` çalıştırılır, çıkan metin saklanır. Bakım açıldıktan en az 5 dakika sonra ve 4. adımdan hemen önce alınır (yarım kalan silmeler de girsin). **Veritabanı açılmıyorsa** nota yazılır ve 8. adıma geçilmez: yedekten sonra silinen hesaplar başka yoldan (silme talebi e-postaları, üyelik kayıtları) bulunup silinmeden uygulamalar açılmaz, karar Oguz'undur.
3. **Dış çağrıları kes:** Edge Functions › Secrets içinde `PUSH_SECRET` geçici, yeni bir değerle değiştirilir. Eski anahtarla gelen bildirim, e-posta ve dosya silme çağrıları artık reddedilir.
4. **Geri dön:** Supabase › Database › Backups › uygun gün › Restore. Bu sırada bütün uygulamalar kapalıdır.
5. **Zamanlı işleri durdur:** açılır açılmaz `select jobname, cron.alter_job(jobid, active := false) from cron.job where active;` çalıştırılır. Çıkan ad listesi saklanır; 8. adımda yalnız bunlar açılır. Dönüş ile bu adım arasında çalışan iş var mı `cron.job_run_details` içinden bakılır.
6. **Yeniden sil:** `select public.deleted_replay('<2. adımdaki metin>');` Sonuçta `kalan` 0 ve `bakilacak` boş olmalı. `bakilacak` içindeki hesap, yedekten sonra ailesine ya da kliniğine başkası katıldığı için kendiliğinden silinmemiştir: ailesi durur, hesabı elle silinir (`delete from auth.users where id = '<kimlik>';`) ve öteki ebeveyn yeniden bağlanır. Ayrıca `select * from public.retention_runs where results ? '29b_deleted_ledger_hata';` boş olmalı; satır varsa o günün silmeleri listede eksiktir.
7. **Denetle:** `tools/yedek-denemesi/denetle.sql` ("dış çağrı eklentisi" satırı canlıda false çıkar, beklenir).
8. **Aç:** yeni bir `PUSH_SECRET` hem Vault'a (`push_secret`) hem Edge Functions'a yazılır; `select cron.alter_job(jobid, active := true) from cron.job where jobname in (<5. adımdaki adlar>);`; bakım kapatılır.
9. **Bildir:** kaybolan kayıtlar için `hukuk/43` (veri ihlali prosedürü) aynı gün açılır ve bildirim gerekip gerekmediği orada değerlendirilir.

## Bugünkü durum (28 Aralık 2026, Oguz'un ekran görüntüsü)

**Yedek alınmıyor.** Proje ücretsiz planda; Supabase bu planda yedek tutmaz. Pro plana geçilene kadar yukarıdaki "Canlı bozulursa" adımları işlemez: silinen kayıt geri getirilemez.

- **Pro plan** (28 Aralık 2026'da ayda 25 $; ilk proje dahil): günlük yedek, 7 gün saklanır. En çok 24 saatlik kayıp demektir. `CANLIYA_ALMA.md` 1.1'e göre mağazaya çıkmadan önce zaten şarttı.
- **Zamana dönük geri yükleme (PITR)** ayrıca ayda yaklaşık 100 $: lansman için gerekmez, kullanıcı sayısı artınca yeniden bakılır.
- **Karar (Oguz, 28 Aralık 2026):** Pro plana ilk gerçek kullanıcıdan önce geçilir. Sıradaki SQL'lerden hemen önce elle yedek alınır ve denenir: `elle-yedek.md`.
