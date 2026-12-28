# Taslak: tanışmadaki sıklık soruları için açık rıza (`tanisma-yanitlari-v2`)

> **Yayımlanmaz.** Bu dosya yasal metin paketine girmez (`tools/legal_seed.py` listesinde yok). 28 Aralık 2026, Oguz'un kararları: kişisel öneriler sekiz sıklık yanıtıyla daha iyi çalışıyorsa yanıtlar öneriye girsin (Karar 2); App Store etiketine Sağlık eklenmesin, bu yüzden sorular ilk mağaza sürümünde hiç olmasın (Karar 3); "hangi uzmanla çalışıyor" sorusu kalıcı olarak kalksın. Sıklık soruları sonraki bir Leikki sürümüyle, bu metin ve güncel mağaza etiketiyle birlikte gelir. Hukuki görüş değildir.
>
> Kaynak: parent-app `claude/kisisel-oneri` (öneri kuralı `src/lib/recommendCore.ts`, bayraklar `personal_steps`, `intake_recommendations`); sunucu `child_recommendation_profile`, `intake_consent_set` (sürüm adı `tanisma-yanitlari-v[0-9]` kabul edilir, sunucu değişmez). Kör puanlama: adım önerisi bugün 1,7, hedef yanıtlarıyla 3,6, sekiz sıklık yanıtı da eklenince 4,2 (`parent-app/docs/arastirma/kisisel-oneriler-2026-12.md`).

## 1. Ekran metni (Leikki, çocuk başına bir kez, sorulardan önce)

- **Başlık:** "[Çocuğun adı] için kişisel öneriler"
- **Açıklama:** "Çocuğuna önerdiğimiz rutin sırası ve adımlar daha kişisel olsun diye, geçen hafta bazı davranışların ne sıklıkta olduğunu soracağız (sekiz soru)."
- **Onay kutusu (önceden işaretsiz):** "Yanıtlarımın, çocuğuma kişisel rutin ve adım önerileri için saklanıp kullanılmasına **açık rıza** veriyorum."
- **Düğmeler:** "Atla" ve "Onayla", aynı büyüklükte. Altında: "Reddetmen uygulamayı kullanmanı engellemez; öneriler yine hedeflerine göre gelir."
- **"açık rıza" ayrıntısı:**
  - **Hangi yanıtlar:** geçen hafta bazı davranışların ne sıklıkta olduğu (sekiz soru).
  - **Ne için:** yalnız çocuğuna önerdiğimiz rutin sırasını ve adımları kişiselleştirmek. Öneriyi uygulama hesaplar; öneri tanı, puan ya da değerlendirme değildir.
  - **Kim görür:** Leikki ekibinden yalnız yetkili tek kişi, gerekçe yazarak ve yalnız önerilerin doğru çalışıp çalışmadığını denetlemek için bakabilir; her bakış kayda geçer. Yanıtlar başka bir amaçla (genel istatistik, pazarlama gibi) kullanılmaz. Uzman bu yanıtları görmez.
  - **Ne kadar:** onayını geri alana ya da hesabını ya da çocuğun profilini silene kadar. Aile › Hesap › Kişisel öneri izni'nden istediğin an geri alabilirsin; geri alınca yanıtlar silinir, öneriler hedeflerine göre sürer.
- **Kayıt:** sürüm adı `tanisma-yanitlari-v2`, onay ve geri alma zamanı, platform (`intake_consents`).

## 2. Sorular

Sekiz soru, bugünkü sıklık anahtarları: `child_organizing`, `child_effort_avoid`, `child_waiting`, `child_rules_argue`, `child_tantrums`, `child_feelings`, `child_worry`, `child_transitions` (metinleri `admin-panel/src/data/tanisma_sorulari.json`); "Geçen hafta ne sıklıkta …?" kalıbı. `child_therapists` yoktur; sunucudaki `intake_sensitive()` listesinden de çıkar.

## 3. Aynı sürümle değişecek yasal metinler

| Dosya | Değişiklik |
|---|---|
| `30` | 3. bölüm bu metinle yeniden yazılır; başlık tablosuna `tanisma-yanitlari-v2`; Kısaca'ya bir madde |
| `10` | Tanışma satırına "yalnız açık rızanızla: geçen hafta bazı davranışların sıklığı (sekiz soru)"; amaç 7-a yeniden: kişisel rutin ve adım önerisi, md. 6/3-a; 6, 7 ve 7-b'de "rızaya bağlı sekiz yanıt hariç"; saklama satırında geri almada silme |
| `01` | Tanışma paragrafı ve 9. bölüm ekip erişimi (yetkili tek kişi, yalnız öneri denetimi için) |
| `42` | 5-a süreleri |
| `46` | `intake_consents` satırı |
| App Store | Leikki gizlilik etiketi: sıklık yanıtları için Health ya da öneriye göre uygun tür (o günkü Apple tanımıyla yeniden bakılır) |

v1 hiç yayımlanmadığı için v2 doğrudan yayımlanır; önceki onay ya da haber verme gerekmez.
