# Supabase Auth e-posta şablonları (Leikki ve Leikki Mercek)

**Elle düzenlenmez:** metin `tools/eposta/uret.mjs`, görünüm `supabase/functions/_marka/marka.ts`. Üretim:
`node --experimental-strip-types tools/eposta/uret.mjs`. Kurallar `sozlesme/akislar.md` 35 (marka) ve 30 (bağlantı).

Supabase projesi tek olduğu için şablon da tektir; simge, ad ve bağlantı dönüş adresine, o yoksa hesabın türüne göre Leikki ya da
Leikki Mercek olur. Gönderen adı iki uygulamada da "Leikki" <noreply@leikki.com.tr> (Resend SMTP). Hitap "sen".

Yapıştırma: Supabase → **Authentication → Emails → Templates** → şablonu seç → **Subject** kutusuna konu, **Message body**
kutusuna dosyanın tamamı → **Save changes**.

| Supabase'teki ad | Dosya | Konu (Subject) |
|---|---|---|
| Confirm sign up | `confirm.html` | `E-posta adresini onayla` |
| Invite user | `invite.html` | `Davetin hazır` |
| Magic link | `magic_link.html` | `Giriş bağlantın` |
| Change email address | `email_change.html` | `Yeni e-posta adresini onayla` |
| Reset password | `recovery.html` | `Yeni şifreni belirle` |
| Reauthentication | `reauthentication.html` | `Doğrulama kodun` |
| Security › Password changed | `password_changed.html` | `Şifren değişti` |

Bağlantı: iki uygulamanın bilinen `/auth` adresinde `token_hash` (her cihazda açılır), başka her dönüşte `{{ .ConfirmationURL }}`.
Test: `cd supabase/test/eposta && go test ./...` (CI'da her değişiklikte). Tek görsel marka simgesidir; izleme yoktur.
