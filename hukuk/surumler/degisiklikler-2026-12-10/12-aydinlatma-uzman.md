# 12-aydinlatma-uzman.md — v1 → v2

| No | Bölüm | Önce (kısa alıntı) | Sonra (kısa alıntı) | Neden (kaynak: A1…C3 ya da olgu) | Tür (zorunlu / öneri / tutarlılık / dil) |
|---|---|---|---|---|---|
| 1 | Künye | "Sürüm \| v1" | "Sürüm \| v2" | C1, C3 | tutarlılık |
| 2 | Künye › Nerede | "kayıt ekranında onay düğmesinden önce bağlantı; Ayarlar › Yasal ve gizlilik" | "… (aydınlatma için onay kutusu yoktur, yalnız gösterildiği kaydedilir); Hesap (eski sürümlerde Ayarlar) › Yasal ve gizlilik" | A3; olgu (`50` §1; Moyo Mercek menüsü 7 Aralık 2026'dan beri "Hesap", Gizlilik Politikası v2) | zorunlu |
| 3 | Künye iç notu | (yok) | "10 Aralık 2026: v2 taslağı (…). Yayımlanmadı." | C1, brif | tutarlılık |
| 4 | Kısaca › Haklarınız | "Hesabınızı uygulama içinden silebilirsiniz." | "… uygulamayı açamıyorsanız silmeyi e-postayla da isteyebilirsiniz (9.5)." | B4; Gizlilik Politikası v2 13. bölüm | zorunlu |
| 5 | Kısaca (yeni madde) | (yok) | "Bu metin bilgilendirme içindir: sizden onay ya da kabul istemez. Kullanım şartları Uzman Hizmet Sözleşmesi'ndedir ve orada ayrıca kabul edilir." | A3 (aydınlatma sözleşme gibi yazılmaz, onay istenmez) | zorunlu |
| 6 | 2.1 Karşılama anketi satırı | "eski sürümde anketi geçtiyseniz bu bilgi \| İlk girişte bir kez gösterilen anket ekranı" | "anketi ya da bir adımını geçtiyseniz bu bilgi \| … her adım \"Geç\" ile atlanabilir" | olgu (`hukuk_notlari.md` P.6, 20 Kasım 2026 kararı) | tutarlılık |
| 7 | 3. tablo, anket satırı | "Anket ilk girişte bir kez sorulur;" | "Anket ilk girişte bir kez sorulur ve her adımı atlanabilir;" | olgu (P.6); A4 ölçülülük | tutarlılık |
| 8 | 4.5 tablo | (Expo satırı yok) | "Expo \| Yedek bildirim yolu … \| ABD" | olgu (`00-olgular` §5); Ebeveyn metni 5.5 ile aynı; v1 not 9 | zorunlu |
| 9 | 4.5 tablo altı | "Bu sağlayıcılar verilerinizi yalnız bu hizmetler için işler, kendi amaçlarıyla kullanmaz." | "+ … aynı ya da ona eşdeğer bir düzeyde korumakla yükümlüdür … Alıcı grupları: barındırma ve veritabanı hizmeti, uygulama mağazası ve bildirim hizmeti, …" | B1; A2 (alıcı grupları) | zorunlu |
| 10 | 7. Ailelerle ilgili kayıtlarınız | "raporla, ilerleme notuyla ya da CSV olarak kendiniz indirir" | "raporla (yazdırarak ya da PDF olarak) ya da ilerleme notuyla kendiniz alır" | olgu (CSV dışa aktarma 23 Kasım ve 7 Aralık 2026'da kalktı, `clinic-app` CLAUDE.md; kullanılmayan `ExportButton`) | zorunlu |
| 11 | 9.1 | "Ayarlar › Yasal ve gizlilik › KVKK başvurusu" | "Hesap (eski sürümlerde Ayarlar) › Yasal ve gizlilik › KVKK başvurusu (hesabınıza bağlıdır, …)" | A5; olgu (menü adı) | tutarlılık |
| 12 | 9.5 Hesap silme | "Moyo Mercek içinden (\"Hesabı sil\") … App Store üyeliğiniz … ayrıca iptal edilmelidir" | "Hesap (eski sürümlerde Ayarlar) › Hesabı sil … Uygulamaya giremiyorsanız … `destek@moyoapp.com.tr` … ya da `https://moyoapp.com.tr/destek` … en geç 30 gün içinde siler … Ücretli paketiniz varsa App Store üyeliğiniz …" | B2, B4; olgu (ücretsiz plan, `hukuk_notlari.md` U); Gizlilik Politikası v2 13. bölüm | zorunlu |
| 13 | Avukata notlar 7, 9, 11, 16 | menü "Ayarlar"; Expo "tabloda yok"; anket "atlanamıyor"; 3A "uygulanmadı" | menü "Hesap"; Expo eklendi; anket notu kapandı; 3A göçü `migrations/` altında | olgu (P.6; `migrations/20261120200000_family_keeps_records.sql`; Ebeveyn metni not 17) | tutarlılık |
| 14 | Avukata notlar 19–21 | (yok) | aydınlatmada onay; uygulamayı açmadan silme; CSV ile dışa aktarma | brif 3 | öneri |

## Avukata sorulacaklar (yeni)

- (19) Kayıtta aydınlatmanın kutusuz gösterilip "gösterildi" kaydı tutulması ile `legal_seed.py`'nin "onay ister" yüklemesi arasındaki fark.
- (20) Uygulamayı açmadan silme: destek formu Başvuru Usul Tebliği kanalı sayılır mı, kayıtlı e-postayla kimlik doğrulama yeterli mi (Gizlilik Politikası not 18 ile birlikte)?
- (21) CSV dışa aktarmanın kalkmasıyla uzmanın kayıt saklama yükümlülüğü için yalnız rapor ve ilerleme notu yeterli mi; Uzman Hizmet Sözleşmesi 3.x / Ek-3'te CSV hâlâ geçiyor (başka grubun dosyası).

## Bakıp değiştirmediklerim

- 3. tablo başlığındaki "Hukuki sebep (öneri)": her amaç için somut sebep yazılı (A2, A3); "öneri" taslak durumunu anlatıyor.
- 1.3-a'daki "takip planı, etiketler": Moyo Mercek'te etiket ve takip planı arayüzde kapalı ama veri sütunları duruyor ve eski kayıtlar var; kapsam tanımı olarak doğru kaldı.
- 5. Yurt dışı aktarım: md. 9 (2024) dili (yeterlilik kararı, standart sözleşme, 5 iş günü, md. 9/6 arızi aktarım) zaten yazılı.
- 4.5'teki Google (Gmail SMTP) satırı: olgu "yalnız test" diyor; canlıdan önce kaldırılması ayrı iş (Ebeveyn metni not 11).
- 7. tablodaki dış takvim etkinlikleri `[SÜRE]`: brif 4 gereği doldurulmadı (not 6).
- `[AD SOYAD]`, `[ADRES]`, `[MERSİS/VKN]`: brif 4 gereği doldurulmadı.
