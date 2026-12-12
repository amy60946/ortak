# Android (üç ürün) — ayrı kayıt

Kullanıcı isteği (11 Aralık 2026): Android'in kodu ve kayıtları iOS'tan ayrı ve düzenli tutulur, birbirine karışmaz.

## Nerede ne var

| Yer | Ne |
| --- | --- |
| `ortak/android/DURUM.md` | Android günlüğü (bu klasör). Ana `DURUM.md`'de yalnız tek satırlık gösterge. |
| `ortak/sozlesme/akislar.md` 29 | Android sözleşmesi (paket adları, bildirim, ödeme, Play kuralları) |
| `ortak/supabase/functions/push-apns/index.ts` "Android (FCM)" bölümü | Android bildirim gönderimi; tek dosya (Supabase panelinden yayın kolay olsun), iOS kodundan ayrı bölümde |
| parent-app, clinic-app: `docs/android/`, `tools/android/`, `.github/workflows/android.yml` | Android belgeleri, derleme betikleri, derleme işi. iOS karşılıkları `docs/TESTFLIGHT.md`, `tools/ci/`, `ios-testflight.yml` |
| clinic-app: `src/lib/store.android.ts` | Android mağaza girişi (ortak gövde `storeRevenueCat.ts`) |
| game-app: `docs/android/`, `Assets/_Pofi/Plugins/Android/`, `Runtime/Core/AndroidSecureStore.cs` | Android belgesi ve yerel parça; iOS karşılığı `Plugins/iOS/` |

Kural: Android'e özgü yeni dosya bu klasörlere girer; iOS dosyasına Android satırı eklenmesi gerekiyorsa `Platform.OS === 'android'` (Expo) ya da `#if UNITY_ANDROID` (Unity) dalında, iOS davranışı değişmeden.

Plan belgesi: https://claude.ai/artifact/XWnAEzZGqA27AVp35LCQ8y
