# Avukata sorular: 14 Aralık 2026

İç belge, yayımlanmaz. Avukat görüşü değildir. `dogrulama-2026-12-14.md` §3'teki iki sorudan biri kapandı; aşağıda kalan tek soru ve kapananlar.

## Kalan soru

> **22 Aralık 2026:** bu soru araştırmayla kapandı (`arastirma-2026-12-22.md` 1. bölüm): DPA md. 9'u karşılamaz; Supabase ve Google için Türkiye standart sözleşmesi yolu var, Apple için kabul edilen kalan risk. Karar Oguz'da.

**Standart sözleşme imzalanamayan sağlayıcılar için md. 9'da hangi yol kalır?**

Apple (APNs, iOS anlık bildirim) ve Google (Firebase Cloud Messaging, Android anlık bildirim; Android yayında değil) Türkiye standart sözleşmesini sunmuyor; anlık bildirimin başka yolu yok. RevenueCat, Resend ve Cloudflare'den imza talep ediliyor; imzalamazlarsa yazılı ret dosyalanacak ve yedek plana geçilecek (`48-yurt-disi-aktarim-takibi.md` 3. bölüm), ama geçiş sürerken aynı soru onlar için de doğar.

Alınan önlem: bildirim metninde çocuk ya da ebeveyn adı, sağlık bilgisi ve davranış ayrıntısı olmayacak (bugün iOS'ta bazı bildirimler adı içeriyor, düzeltme ürün pencerelerinde; `48` 4. bölüm). Geçen veri: bildirim jetonu ve adsız kısa metin.

Sorulan: Bu en aza indirmeyle, md. 9/6-b ("sözleşmenin kurulması ya da ifası için zorunlu", arızi aktarım) ya da başka bir istisna sürekli bildirim gönderimini taşır mı? Taşımıyorsa bildirim jetonu ve adsız metin kişisel veri aktarımı sayılmaya devam eder mi, ve bu durumda önerilen yol nedir (açık rıza md. 9/6-a, bildirimin kapatılması, başka bir düzen)?

Ek olarak aynı görüşmede: Supabase yalnız veri sorumlusundan veri işleyene (Modül 2) formunu imzalıyor; uzman kayıtlarında Platform veri işleyen olduğundan bu kayıtların aktarımı veri işleyenden veri işleyene oluyor (`23` Avukata notlar 7, `48` Avukata notlar 2).

**14 Aralık 2026 kararı (Oguz):** şimdilik standart sözleşme talebi gönderilmiyor; metinler aktarımı sağlayıcıların veri işleme sözleşmelerine (DPA) dayandırıyor ve bağlantılarını veriyor (`41`). Soru buna göre genişler: **Supabase (Türkiye standart sözleşmesini sunuyor), RevenueCat, Resend, Cloudflare, Apple APNs ve Google FCM için yalnız sağlayıcının DPA'sına (çoğunda AB standart sözleşme maddeleri) dayanmak md. 9 bakımından ne kadar risk taşır; hangi sağlayıcıyla Türkiye standart sözleşmesini önceliklendirmeliyiz?** Hazır adımlar `48` 2. ve 3. bölümde.

## Kapananlar

1. **Özel nitelikli olabilecek kayıtlar için md. 6 dayanağı** (`dogrulama-2026-12-14.md` §3 madde 2): ebeveynden uzmana paylaşımda velinin açık rızası (md. 6/3-a; veli yasal temsilci, TMK md. 342); uzmanın kendi kayıtlarında md. 6/3-e (sır saklama yükümlülüğü altındaki kişilerce tıbbi teşhis, tedavi ve bakım); her durumda md. 6/4 yeterli önlemler (Kurul'un 31.01.2018 tarihli ve 2018/10 sayılı kararı; `23` Ek-A eşlemesi, `22` 6.3). Metinlere işlendi: `01`, `10`, `23`, `22` (değişiklik listesi `degisiklikler-2026-12-14/`).
2. **Expo yedek bildirim yolu:** kaldırıldı (`supabase/proposed/20261214120000_push_without_expo.sql`); standart sözleşme ve "listeye eklendi" bildirimi sorusu düştü.
3. **Herkese açık metindeki aktarım cümlesi:** "Kurul'un standart sözleşmesi; imzadan sonra 5 iş günü içinde bildirim" kalır; sağlayıcı başına takip `48`.
4. Daha önce kapananlar (`dogrulama-2026-12-14.md` §3): A2 ve A5 (Google Analytics ve Meta pikseli standart sözleşme olmadan yüklenmez), A3, A4 (TMK 342), A6.
