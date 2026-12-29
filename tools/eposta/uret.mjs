// E-posta kalıbını üretir (sozlesme/akislar.md 35).
//   node --experimental-strip-types tools/eposta/uret.mjs
// 1) supabase/functions/_marka/marka.ts içindeki MARKA bloğunu e-posta gönderen işlevlere kopyalar (panelde her işlev tek dosya)
// 2) supabase/templates/auth/*.html (Supabase Auth şablonları) ve supabase/templates/tanitim/kalip.html dosyalarını yazar
// Üretilen dosyalar elle düzenlenmez; metin burada, görünüm marka.ts'te değişir. CI üretip farka bakar (.github/workflows/test.yml).
import { readFileSync, writeFileSync } from 'node:fs';

const root = new URL('../../', import.meta.url);
const file = (p) => new URL(p, root);
const START = '// MARKA-BAŞ', END = '// MARKA-SON';
const marka = readFileSync(file('supabase/functions/_marka/marka.ts'), 'utf8');
const block = marka.slice(marka.indexOf(START), marka.indexOf(END));
for (const p of ['invite-email/index.ts', 'support/index.ts', 'billing-webhook/mail.ts', 'signup-reminder/index.ts', 'kept-notice/index.ts']) {
  const f = file(`supabase/functions/${p}`);
  const s = readFileSync(f, 'utf8');
  const a = s.indexOf(START), b = s.indexOf(END);
  if (a < 0 || b < a) throw new Error(`${p}: MARKA işaretleri yok`);
  writeFileSync(f, s.slice(0, a) + block + s.slice(b));
}

const { MK_MOYO, MK_MERCEK, mkButton, mkCode, mkLink, mkNote, mkP, mkShell } = await import('../../supabase/functions/_marka/marka.ts');

// ---- Supabase Auth şablonları (Go html/template) ----
// Hangi marka: bağlantının döneceği uygulama; bağlantısı olmayan e-postalarda hesabın türü (kayıtta yazılan account alanı).
// Her listede ikinci adres önceki alan adıdır (28 Aralık 2026): telefonda eski sürümü kalan kişi onu göndermeyi sürdürür.
const q = (a) => a.map((x) => `"${x}"`).join(' ');
const AILE_AUTH = q(['https://ebeveyn.leikki.com.tr/auth', 'https://ebeveyn.moyoapp.com.tr/auth']);
const MERCEK_AUTH = q(['https://uzman.leikki.com.tr/auth', 'https://uzman.moyoapp.com.tr/auth']);
const VARS = `{{ $r := printf "%v" .RedirectTo }}{{ $m := or (eq $r ${MERCEK_AUTH}) (and (not (eq $r ${AILE_AUTH})) (eq (printf "%v" .Data.account) "clinician")) }}`;
const pick = (mercek, moyo) => (mercek === moyo ? moyo : `{{ if $m }}${mercek}{{ else }}${moyo}{{ end }}`);
const BRAND = Object.fromEntries(Object.keys(MK_MOYO).map((k) => [k, pick(MK_MERCEK[k], MK_MOYO[k])]));
const NAME = BRAND.name;
// Bağlantı her cihazda çalışsın diye token_hash (akislar.md 30). Yalnız iki uygulamanın bilinen adresinde; yönetim paneli, eski
// derlemeler (parentapp://, clinicapp://) ve başka adresler Supabase'in kendi bağlantısını (ConfirmationURL) almayı sürdürür.
const link = (type) => `{{ if eq $r ${MERCEK_AUTH} ${AILE_AUTH} }}{{ $r }}?token_hash={{ .TokenHash }}&amp;type=${type}{{ else }}{{ .ConfirmationURL }}{{ end }}`;
const action = (type, label) => mkButton(link(type), label);
const raw = (type) => mkNote(`Düğme açılmazsa: <a class="mk-m" href="${link(type)}" style="color:#5C5C5C">bu bağlantıyı aç</a>`);
const ONCE = 'Bağlantı kısa bir süre geçerlidir ve bir kez kullanılır. Süresi geçerse uygulamadan yenisini isteyebilirsin.';
const FOOT = `Bu e-posta ${NAME} hesabın ({{ .Email }}) için gönderildi.`;
const IGNORE = `${FOOT} Bu isteği sen yapmadıysan yok sayabilirsin; hesabında bir şey değişmez.`;

const AUTH = {
  confirm: { title: 'E-posta adresini onayla', pre: `${NAME} hesabını açmak için son adım.`, foot: IGNORE,
    body: mkP(`${NAME}’ya hoş geldin. Hesabını açmayı bitirmek için e-posta adresini onayla.`) + action('email', 'E-postamı onayla') + mkNote(ONCE) + raw('email') },
  invite: { title: 'Davetin hazır', pre: `${NAME} hesabını açmak için daveti kabul et.`, foot: IGNORE,
    body: mkP(`Senin için bir ${NAME} hesabı açıldı. Daveti kabul et ve şifreni belirle.`) + action('invite', 'Daveti kabul et') + mkNote(ONCE) + raw('invite') },
  magic_link: { title: 'Giriş bağlantın', pre: `${NAME} hesabına giriş bağlantın.`, foot: IGNORE,
    body: mkP(`${NAME} hesabına girmek için düğmeye dokun.`) + action('magiclink', 'Giriş yap') + mkNote(ONCE) + raw('magiclink') },
  recovery: { title: 'Yeni şifreni belirle', pre: `${NAME} şifreni yenileme bağlantın.`, foot: IGNORE,
    body: mkP(`${NAME} hesabın için şifre yenileme isteği aldık. Şifren henüz değişmedi.`) + action('recovery', 'Yeni şifre belirle') + mkNote(ONCE) + raw('recovery') },
  email_change: { title: 'Yeni e-posta adresini onayla', pre: `${NAME} hesabının e-posta adresi değişiyor.`, foot: IGNORE,
    body: mkP(`${NAME} hesabının e-posta adresi <strong>{{ .Email }}</strong> yerine <strong>{{ .NewEmail }}</strong> olacak.`) + action('email_change', 'Değişikliği onayla') +
      mkNote(`Onaylamazsan adresin değişmez. ${ONCE}`) + raw('email_change') },
  reauthentication: { title: 'Doğrulama kodun', pre: `${NAME} işlemini onaylama kodun.`, foot: IGNORE,
    body: mkP('İşlemi onaylamak için bu kodu uygulamaya yaz.') + mkCode('Doğrulama kodun', '{{ .Token }}', 'Kısa bir süre geçerlidir') +
      mkNote('Kodu kimseyle paylaşma. Ekibimiz senden asla kod istemez.') },
  password_changed: { title: 'Şifren değişti', pre: `${NAME} hesabının şifresi değiştirildi.`,
    foot: `${FOOT} Güvenlik bildirimidir; şifren her değiştiğinde gönderilir.`,
    body: mkP(`${NAME} hesabının şifresi az önce değiştirildi. Öteki cihazlardaki oturumların kapatıldı.`) + mkP('Sen değiştirdiysen yapman gereken bir şey yok.') +
      mkP(`<strong>Sen değiştirmediysen</strong> giriş ekranındaki “Şifremi unuttum” ile hemen yeni şifre belirle ve ${mkLink('https://leikki.com.tr/destek', 'bize yaz')}.`) },
};
for (const [name, t] of Object.entries(AUTH)) {
  // "Leikki Uzman’a" / "Leikki’ye": ek marka adına göre
  const html = mkShell({ brand: BRAND, title: t.title, pre: t.pre, heading: t.title, body: t.body, foot: t.foot })
    .replaceAll(`${NAME}’ya`, pick('Leikki Uzman’a', 'Leikki’ye'));
  writeFileSync(file(`supabase/templates/auth/${name}.html`), VARS + html);
}

// ---- Tanıtım e-postası kalıbı: GÖNDERİLMEZ (marketing_consent bayrağı kapalı; koşullar akislar.md 34). [[…]] yerleri doldurulur. ----
writeFileSync(file('supabase/templates/tanitim/kalip.html'), mkShell({
  brand: MK_MOYO, title: '[[baslik]]', pre: '[[on_izleme]]', heading: '[[baslik]]',
  body: mkP('[[metin]]') + mkButton('[[baglanti]]', '[[dugme]]'),
  foot: 'Bu tanıtım e-postasını izin verdiğin için aldın. İznini istediğin an geri alabilirsin.<br>Gönderen: [[gonderen_unvan_ve_iletisim]]', unsubscribe: '[[listeden_cik]]',
}));
console.log('üretildi: 5 işlevde kalıp, 7 Auth şablonu, 1 tanıtım kalıbı');
