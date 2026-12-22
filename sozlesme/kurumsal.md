# Kurumsal satış: okul, işveren (yan hak) ve merkez

Durum: **ÖNERİ, 22 Aralık 2026.** SQL `supabase/proposed/20261222100000_kurumsal.sql` (uygulanmadı), test `supabase/test/test_kurumsal.sql`. Her şey kapalı gelir: bayrak `kurumsal` kapalı, kurum paketleri satışta değil. Satışa açma kararı kullanıcınındır. Karşılaştırma ve kaynaklar kullanıcıya ayrı belgede verildi (bu depo herkese açık olduğu için rakip notu ve fiyat stratejisi burada durmaz).

## 1. Kararlar ve gerekçeleri

| # | Karar | Gerekçe |
|---|---|---|
| 1 | Sıra: özel okul ve özel eğitim merkezi, sonra işveren (pilot), en son sigorta. Devlet okuluna satış ilk hedef değil | Okul ve merkezde bugün paralı bir ürün var (Moyo Mercek). Moyo Ebeveyn herkese ücretsiz olduğundan işverene "premium" satılamaz. Devlet okullarında veli iletişimi resmî platformlara yönlendiriliyor (haberlerden; resmî metin teyit edilecek) |
| 2 | Okulun rehberlik servisi bir Moyo Mercek ekibidir; kurum paketi (10, 25, 50, 100 uzman), yıllık sözleşme ve fatura | Yeni bir okul uygulaması yazmadan aynı rıza ve yetki düzeni çalışır |
| 3 | Okul ya da merkez bir çocuğun verisini yalnız ebeveynin Moyo'da verdiği bireysel onayla görür; okul veli adına onay veremez | Mevcut `clinic_links` rızası; öğrenci bilgisi veli izni olmadan paylaşılamaz |
| 4 | İşverene "Moyo aile programı": çalışan, işverenin dağıttığı kodla katılır. Çalışan listesi, sicil no, iş e-postası alınmaz | En az veri. İşveren ile çalışan arasındaki güç dengesizliğinde "gönüllü" bilgi istemekten kaçınılır |
| 5 | İşveren kimin katıldığını hiçbir yoldan öğrenmez; Moyo da ailenin hangi kodu kullandığını kaydetmez. Kişiye özel kod yoktur, herkes ortak kodu kullanır | Çocuğuna destek arayan çalışan işyerinde görünür olmamalı. Tek kullanımlık kodda işveren, verdiği kodu sonradan deneyip kullanıldığını anlayabilirdi |
| 6 | Kuruma yalnız toplu özet: 10'dan küçük sayı gizli, öteki sayılar 5'in katına aşağı yuvarlanır; dönem tamamlanmış takvim çeyreğidir ve özet bir kez hesaplanıp saklanır | Küçük gruptan kişi tahmin edilmesini ve iki özet arasındaki farktan kişi bulunmasını zorlaştırır |
| 7 | Kod hiçbir özelliği açmaz | Apple 3.1.1: uygulama içinde özellik kod ya da lisans anahtarıyla açılamaz. Premium yeniden satılırsa kurumsal hak Apple teklif kodu ya da uygulama içi satın almayla uyumlu bir yolla verilir |
| 8 | İlk sürümde kurum portalı yok; özet panelden gönderilir | Az sayıda kurumda portal gereksiz bir erişim kapısıdır. 10 etkin kurumdan sonra yeniden bakılır |
| 9 | İlk sürümde uzman seansı satılmaz, seans havuzu yok | Moyo hizmet aracısına ya da sağlayıcısına dönüşür (avukat sorusu, `hukuk_notlari.md` Y) |
| 10 | Fiyat sözleşme başına yazılır; `billing_plans` kurum paketlerinin fiyatı boştur, gelir KPI'ına girmez | Fiyat listesi kullanıcı kararı bekliyor |
| 11 | Aile istediği an ayrılır; sözleşme bitince ailenin Moyo hesabı ve verisi değişmez | Ailenin verisi kurumun değildir |

## 2. Model

- Kurum türü: `okul`, `isveren`, `merkez`, `diger`.
- Aşama: `aday` → `gorusme` → `teklif` → `pilot` → `aktif` → `bitti`. Süren program geriye alınmaz, bitirilir. Biten kurum önce `aday`, `gorusme` ya da `teklif` aşamasına alınır; tarihler, takip listesi, kodlar, katılımlar ve ekip bağları sıfırlanır, verilmiş özetler değişmeden kalır. Süresi dolmuş sözleşme tarih değiştirilerek uzatılamaz: yenileme bitişten önce yapılır.
- **Sunucu kapısı:** `pilot` ya da `aktif` için tarihler girilmiş, `sozlesme` ve `veri` maddeleri işaretlenmiş olmalı; okulda ayrıca `izin`. İşverende aile kontenjanı en az 10 ("kontenjan doldu" iletisi küçük sayıyı ele vermesin). Kontenjan, katılan aile ve bağlı ekiplerin altına indirilemez.
- "Açık" kurum: aşama pilot ya da etkin ve bugün sözleşme tarihleri arasında. Kod yalnız açık kurumda ve bayrak açıkken çalışır; bayrağı sunucu da denetler. Ayrılma her zaman açıktır.
- Tablolar: `orgs`, `org_codes`, `org_families` (aile başına bir satır; kod ve ebeveyn yazılmaz), `org_clinics`, `org_reports` (kuruma verilen özetin değişmeyen kopyası). Hiçbirine istemci doğrudan erişemez.
- Moyo Mercek üyeliği sözleşme bitişinden 30 gün sonra biter, ekibin başka geçerli aboneliği varsa o devreye girer, yoksa ücretsiz plana döner; kayıt silinmez (`hukuk/22` md. 10.6 ve 10.7).
- Sözleşme bittikten 90 gün sonra katılım satırları ve kodlar silinir (`org-prune` zamanlayıcısı).

## 3. Uygulamaların çağıracağı işlevler (Moyo Ebeveyn)

Ekran yalnız `kurumsal` bayrağı açıkken görünür. Adı "Kurum programı".

| İşlev | Döner |
|---|---|
| `org_preview(p_code)` | Kurumun adı ve türü; katılmadan önce gösterilir |
| `org_join(p_code, p_notice_version)` | Katılım. `p_notice_version` = gösterilen metnin sürümü (`kurum-v1`, `hukuk/26`) |
| `org_mine()` | Ailenin programı ya da boş |
| `org_leave()` | Ayrılma; satır silinir |

- Bayrak kapalıysa `org_preview` ve `org_join` "Kurum programı şu an kapalı" hatası verir; `org_mine` ve `org_leave` çalışır.
- Yanlış, kapalı ya da süresi dolmuş kod HTTP 400 `{error:'invalid_code', message}`; çok deneme 429 `too_many_attempts`. `message` kullanıcıya olduğu gibi gösterilebilir.
- Bir aile aynı anda tek kurumda olur. Katılan ebeveynin eşi de aynı aile olarak görünür.
- Ekranda "hediye", "premium aç", "özellik aç" denmez; ödeme ya da dış satın alma bağlantısı konmaz.
- "Verilerimi indir" çıktısında `kurum_programi` bölümü vardır.

**Moyo Mercek:** kurum paketi `billing_subscriptions` satırı olarak gelir (`plan_id` = `kurum_10/25/50/100`). Üyelik ekranı paketi adıyla ve bitiş tarihiyle gösterir; App Store satın alma düğmesi göstermez.
Paketin kimliği `clinician_me()`'de görünmez (orada `plan = 'clinic'`, `seat_limit`, `period_end`); uygulama `clinic_org_plan()` okur (öneri `proposed/20261222120000_kurum_mercek_uyelik.sql`, test `test_kurum_mercek_uyelik.sql`): seçili çalışma alanının etkin üyesine `plan_id`, `seat_limit`, kurumun adı (`org`) ve türü, `stage`, `starts_on`, `ends_on` (sözleşme bitişi), `ended` (aşama `bitti` ya da bitiş günü İstanbul takvimiyle geçmiş), `active` (kurum aboneliği bugün erişim veriyor; billing_recompute'la aynı kural), `access_until` (geçiş süresi dahil erişim bitişi; kurumun kendi abonelik satırından, klinikteki başka bir aboneliğin tarihi değil); kurum yoksa boş. Fiyat, kontenjan ve iletişim dönmez. `billing_source = 'manual'` yalnız kurum paketi demek değildir (yönetim panelinden verilen abonelik de aynı kaynağı kullanır): uygulama manual kaynakta mağaza düğmelerini gizler ama kurum adını ve anlaşma metnini yalnız `clinic_org_plan()` sonucundan yazar. İşlev yoksa paket adı, koltuk ve `period_end` olduğu gibi gösterilir. Üyelik etkin değilse (ücretsiz plana dönmüş) kurum kartı gösterilmez.

## 4. Yönetim paneli (`#/kurumlar`)

Okur: finans, destek. Yazar: owner, finans. Her yazma gerekçe ister ve denetim kaydına düşer (`org.*`; iletişim bilgisi ve kodun kendisi yazılmaz).

`admin_orgs` · `admin_org` · `admin_org_save` · `admin_org_check` · `admin_org_stage` · `admin_org_code_add` · `admin_org_codes_disable` · `admin_org_clinic_attach` · `admin_org_clinic_detach` · `admin_org_report`.

Panelde görünen gerçek aile sayısı iç bilgidir; kuruma yalnız `admin_org_report` çıktısı verilir. Özet yalnız tamamlanmış takvim çeyreği için hazırlanır, gece işi çeyrek biter bitmez kaydeder ve sonra değişmez (iş çalışmadıysa paneldeki ilk "Hazırla" kaydeder). O ana kadar ayrılmış aile sayılmaz. Özet kişi bilgisi içermeyen bir hesap sonucudur; oluşması gerekçe istemez, denetim kaydına yazılmaz. Ölçüm yalnız sözleşmenin sürdüğü günleri kapsar. İşverene ekip bağlanmaz; bağlı aile sayısı yalnız okul ve merkez özetinde vardır. Ekipteki etkin uzman sayısından küçük paket bağlanamaz. Kurum paketi panelden elle üyelik olarak verilemez; elle üyelik kaldırma kurum üyeliğine dokunmaz.

## 5. Çalışma sistemi: adaydan yenilemeye

| Adım | Ne yapılır | Panelde |
|---|---|---|
| 1 Aday | Kurum eklenir. Soğuk e-posta ve aramada `hukuk/45` ve İYS kuralı geçerli | aşama `aday` |
| 2 Görüşme | İhtiyaç, uzman ya da çalışan sayısı, yetkili kişi; güvenlik ve KVKK özeti gönderilir | `yetkili`, `guvenlik` |
| 3 Teklif | Yıllık tutar (KDV hariç), kontenjan, tarih; vergi soruları mali müşavire | `teklif`, `mali` |
| 4 İmza | `hukuk/24` sözleşme ve `hukuk/25` veri eki; okul kendi izinlerini yazıyla teyit eder | `sozlesme`, `veri`, okulda `izin` |
| 5 Açılış | Okul: ekip bağlanır, uzman eğitimi, veli metni. İşveren: ortak kod ve duyuru metni (`hukuk/26`) | `pilot` ya da `aktif`, `veli`, `bordro`, `duyuru`, `egitim` |
| 6 Süreç | 30. günde görüşme, takvim çeyreği bitince toplu özet; destek mevcut Destek sayfasından | `rapor` |
| 7 Yenileme | Bitişe 60 gün kala panel uyarır; yeni tarih ve tutar ya da bitiriş | `yenileme` |
| 8 Bitiş | Aşama `bitti`: kodlar çalışmaz, 30 gün geçiş, 90 gün sonra silme | `bitti` |

Pilot önerisi: tek okul ya da merkez ve tek işveren.

- **Süre:** takvim çeyreğinin ilk iki haftasında başlar, çeyrek bittikten bir ay sonra biter (ör. 1 Nisan – 31 Temmuz). Özet çeyrek bitince hazırlanır, karar son ayda verilir. Pilot çeyrek sonunda bitirilmez: süresi dolan sözleşme uzatılamaz, yeniden açılınca kod ve katılımlar sıfırlanır. Çeyrek ortasında başlamak yasak değildir, yalnız ilk özet daha az günü kapsar.
- **Ölçüt (yalnız sistemin verdiği sayılar):** okul ve merkezde kurumun uzmanlarına bağlı aile (`linked_families`) ve ekibe katılan uzman sayısı (panelde, iç bilgi). İşverende katılan aile (`joined`) ve adım onaylayan aile (`approving`). `opened` ölçüt değildir: katıldığı gün uygulamayı açan aile de sayılır, yani kullanımın sürdüğünü göstermez.
- 10'dan az aile özette gizli kalır; o durumda karar görüşmeyle verilir, sayı ayrıca söylenmez.
- "İkinci ayda da açan aile" ve "haftalık etkin uzman" için yeni sayı üretilmez: her ek kırılım küçük grupta kişiyi belli etme riskini artırır.
- Sağlık, başarı ya da verim iddiası ölçülmez ve yazılmaz.

## 6. Açmadan önce

1. SQL uygulanır, panel sayfası yayına alınır. SQL Editor'de `select jobname from cron.job where jobname like 'org-%';` üç satır döndürmeli (`org-prune`, `org-refresh`, `org-reports`); dönmezse saklama süresi ve özet kendiliğinden işlemez, kurum açılmaz.
2. `hukuk/24`, `25`, `26` avukattan, vergi soruları mali müşavirden geçer (`hukuk_notlari.md` Y).
3. Aydınlatma metni ve veri işleme eki güncellenir ve toplu yasal güncellemede yayımlanır.
4. İşveren satışı için ayrıca: "Kurum programı" ekranı olan Moyo Ebeveyn sürümü yayında olur, sonra `kurumsal` bayrağı açılır. Okul ve merkez satışı bu bayrağı beklemez.
