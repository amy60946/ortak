# Aileden ayrılma (Leikki)

> 28 Aralık 2026, kullanıcı kararı: "App içinde kullanıcı kendi yapabilsin/çıkabilsin", "Ebeveyn uygulama içinden kendisini ayırabilmesi yeterli." Sunucu tarafı canlıda (**uygulandı 29 Aralık 2026**): `supabase/migrations/20261228180000_family_leave.sql`, test `test_family_leave.sql`. Ekranı Leikki (Ebeveyn) penceresi yapar. SQL ayrıca kullanıcı onayı ister.

Ebeveyn, ailesinden **yalnız kendisi** ayrılır. Öteki ebeveyni çıkarma düğmesi, destek ekibi yolu ve panel işlemi **yoktur** (karar). Hesap silmeden farkı: hesap, e-posta ve şifre aynen kalır.

## 1. Kural

| Konu | Ne olur |
|---|---|
| Kim ayrılabilir | Ailesinde en az bir ebeveyn daha olan ebeveyn. Tek ebeveyn ayrılamaz (`last_parent`); çocuklar ebeveynsiz kalmaz. İki ebeveyn aynı anda denerse ikincisi reddedilir |
| Ayrılanın hesabı | Açık kalır; yeni ve boş bir ailesi olur, kurulum baştan başlar. Çocuk ekleyebilir ya da davet koduyla başka aileye katılabilir |
| Eski ailenin kayıtları | Hiçbiri silinmez. Çocuklar, rutinler, davranış kayıtları, ödüller, fotoğraflar kalan ebeveynde sürer; ayrılanın yazdıkları da ailede kalır |
| Ayrılanın erişimi | O an biter: çocuk, kayıt, dosya, bildirim, uzman paylaşımı görünmez; eski ailenin bildirimleri silinir, o ailenin destek erişimi kapanır |
| Açık davet kodları | Eski ailenin kullanılmamış bütün ebeveyn ve çocuk cihazı kodları kapanır (geri dönüş yolu kalmasın). Kalan ebeveyn yenisini üretir |
| Geri dönme | Kalan ebeveynin yeni ebeveyn koduyla; boş ailesi silinir. Dersleri, taşları ve kendi tanışma yanıtları onunla gelir (`join_family` da taşır; davetle ilk kez katılan ebeveynde de) |
| Kodla başka aileye geçme | Eski ailede öteki ebeveyn kalıyorsa ayrılmayla aynı: açık kodlar kapanır, atamalar ve eğitim bağı kalkar, kuruculuk geçer, kalan ebeveyne `parent_left` gider (`family_left_behind`). Kimse kalmıyorsa boş aile silinir |
| Veri dökümü | Ayrılan ya da geçen ebeveynin dosyasında (`data_export_of`) eski ailenin kaydı olmaz; geri dönerse kendi yazdıkları yeniden görünür |
| Uzman paylaşımı | Sürer; kalan ebeveyn yönetir ve istediği an durdurur |
| Çocuğun cihazı (Leikki Oyun) | Bağlı kalır, oyun ve ilerleme değişmez. Ayrılanın telefonunda çocuk girişi varsa kalan ebeveyn çocuğun cihaz bağlantısını kaldırır (bugünkü `unlink_child_device`) |
| Kendi dersleri, taşları ve kendi hakkındaki tanışma yanıtları | Ayrılanla gider. Uzmanın ona verdiği eğitim ailede kalır, kişi bağı kalkar |
| Ona atanmış ebeveyn rutinleri | Atama kalkar, yaptığı günler ailenin geçmişinde kalır |
| Aileyi kuran ayrılırsa | Kuruculuk (`families.created_by`) kalan en eski ebeveyne geçer |
| Kalan ebeveyn | Bildirim alır: `parent_left`, "… aileden ayrıldı", "Çocuk kayıtları ve varsa uzman paylaşımı sende sürüyor." `data.profile_id` |
| Abonelik (yalnız sunucu kuralı; Leikki 8 Aralık 2026'dan beri ücretsiz, ekranda geçmez) | Mağaza aboneliği ödeyen **kişiye** bağlıdır. Ödeyen ayrılırsa eski aile ödenmiş dönemin sonuna kadar Premium kalır; sonraki yenileme ayrılanın yeni ailesine yazılır. Ayrılmak aboneliği iptal etmez. Ücretsiz deneme yeniden başlamaz (deneme hesabın onay tarihinden sayılır) |
| İki adımlı doğrulama | Açıksa kod girilmeden ayrılamaz (`mfa_required`, `uzman-guvenligi.md`) |

## 2. Sunucu

`family_leave()` → `{family_id}` (yeni aile). Giriş yapmış ebeveyn çağırır; çocuk cihazı ve uzman hesabı reddedilir (42501).

| Ret | Kod / ipucu | Ekranda |
|---|---|---|
| Tek ebeveyn | `P0001` / `last_parent` | "Ailedeki tek ebeveyn sensin, bu yüzden ayrılamazsın." + "Leikki'yi bırakmak istersen hesabını silebilirsin." + "Hesabımı sil" bağlantısı |
| Kod girilmemiş | `42501` / `mfa_required` | kod ekranı |
| İşlev yok | `PGRST202` | genel hata metni; bu duruma düşülmez, çünkü ekran SQL uygulanmadan yayımlanmaz (bölüm 5) |

Ölçüm: sunucu `family.left` olayını yazar (kişisel veri yok). Aynı dosya hata kaydının ekran listesine `LeaveFamily` ve `Security` adlarını ekler (`app_error_screens('parent')`); SQL uygulanana dek bu ekranlar `other` yazılır. Aynı dosya `account_delete_of` işlevine aile kilidi ekler: bir ebeveyn ayrılırken öteki hesabını silerse çocuklar ebeveynsiz kalmaz.

## 3. Ekran (Leikki: iPhone, iPad, Android, web)

Yapıldı: parent-app `claude/aileden-ayril` (d216a73, 28 Aralık 2026), yayımlanmadı.

Yer: Aile › Hesap › Hesabı yönet, "Aileden ayrıl". Yalnız ailede ikinci bir ebeveyn varken görünür.

1. Dokununca onay ekranı. "Vazgeç" öndedir, "Aileden ayrıl" kırmızı metin düğmesidir. Ad yazdırma ya da şifre sorma yok: işlem yeni davetle geri alınabilir.
2. Uzman paylaşımı varsa ve durdurmak istiyorsa ayrılmadan önce paylaşım ekranına bağlantı; ayrıldıktan sonra durduramaz.
3. Abonelik cümlesi ve veri indirme bağlantısı yoktur: uygulamada abonelik kalmadı; verisinin kopyasını isteyen uygulamadaki başvuru formunu kullanır ("Verilerimin bir kopyasını almak"). Ayrıldıktan sonra verilen dosyada eski ailenin kaydı olmaz.
4. Başarılı olunca uygulama yereldeki aile verisini, önbelleği, zamanlanmış seans hatırlatmalarını ve seçili çocuğu temizler, profili yeniden okur, "çocuk ekle / aileye katıl" başlangıcına döner.
5. Ağ hatasında hiçbir şey değişmemiş sayılmaz: profil yeniden okunur, `family_id` değişmişse işlem olmuştur.

| Yer | Metin |
|---|---|
| Düğme | Aileden ayrıl |
| Onay başlığı | Bu aileden ayrılmak istiyor musun? |
| Onay metni | Çocukların kayıtlarını, rutinlerini ve bildirimlerini artık görmezsin. Kayıtlar silinmez, ailedeki diğer ebeveynde kalır. Hesabın açık kalır. |
| Uzman varsa | Uzman paylaşımı sürer ve diğer ebeveyn yönetir. Durdurmak istersen ayrılmadan önce yap. |
| Geri dönüş | Fikrini değiştirirsen diğer ebeveynin göndereceği yeni davet koduyla geri katılabilirsin. |
| Sonuç | Aileden ayrıldın. Yeni bir başlangıç yapabilir ya da davet koduyla bir aileye katılabilirsin. |

Eski sürümler: düğme yoktur; aynı hesabın eski sürümlü öteki cihazı bir sonraki okumada boş aileyi görür. `parent_left` türünü tanımayan sürüm bildirimi olağan simgeyle gösterir.

## 4. Denenecekler

İki ebeveynden kuran ve davetle katılan ayrı ayrı; tek ebeveyn; iki cihaz açıkken ayrılma; çevrimdışı deneme; uzman paylaşımı ve seans takvimi; Leikki Oyun'da çocuğun oturumu; telefonda kurulu seans hatırlatmasının kalkması; geri katılma; dört platform.

## 5. Açma sırası

1. `20261228180000_family_leave.sql` uygulanır (Oguz'un ayrı onayıyla). Düğmesi olmayan sürümlerde hiçbir şey değişmez.
2. Ekranı taşıyan sürüm (`claude/aileden-ayril`) ancak bundan sonra yayımlanır; bayrak yoktur.
