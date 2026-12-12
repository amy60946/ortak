// invite-email: aile davetini sistem uzman adına e-postayla gönderir (sozlesme/akislar.md 10, migrations/20261027000000_invite_email.sql).
// ClinicApp daveti oluşturduktan sonra uzman oturumuyla çağırır:
//   POST { code }  →  { sent: true } | { sent: false, reason }
//   reason: not_configured (e-posta ayarı yok) · not_found · no_email · closed · expired · no_access · limit_invite · too_soon
//           · limit_day · rate_recipient (aynı adrese günde 3 / haftada 6: bir davetin 3 gönderimi sığar; Gmail noktası,
//           +etiket, googlemail, Proton . - _, Yandex alan adları ve . = -, me.com / mac.com = icloud.com, IDN alan adı
//           yazımları, tırnak, sondaki nokta ve görünmez karakter takma adları aynı adres)
//           · rate_clinician (uzman günde 20, yeni hesap ilk 24 saatte 5) · rate_global (sistem saatte 200 yerleşik hesaplara,
//           7 günden yeni ve ücretsiz hesaplara ayrı 60; böyle bir hesabın kayan 24 saatteki ilk 2 gönderimi 150'ye kadar
//           reddedilmez)
//           · send_failed (migrations/20261121110000_support_invite_limits.sql)
// "Verify JWT" KAPALI yayınlanır (diğer işlevlerimiz gibi); oturum işlevin içinde doğrulanır (auth.getUser).
// Gönderim yolu (Supabase → Edge Functions → Secrets; anahtar sohbete ya da depoya yazılmaz):
//   Canlı: RESEND_API_KEY + MAIL_FROM (alan adındaki adres, ör. davet@alanadi.com)
//   Test:  SMTP_USER + SMTP_PASS (Gmail adresi + Google "uygulama şifresi"; SMTP_HOST varsayılan smtp.gmail.com, SMTP_PORT 465)
//   İsteğe bağlı: INVITE_BASE_URL (ör. https://alanadi.com/d/), PARENTAPP_STORE_URL, PRIVACY_URL, BRAND_NAME (varsayılan Moyo)
// İçerik: uzmanın unvanı + adı, kod, yükleme adımları, son geçerlilik. Çocuğun adı ve uzmanın notu e-postaya girmez; konu satırında
// unvan yok (sağlık çağrışımı bildirim ekranında görünmesin). Yanıtlar uzmanın e-postasına gider (Reply-To).
// Kod adımı ParentApp'in iki akışında da doğru (27 Ekim): yeni ilk kurulumda kod kayıttan önce sorulur ("Bir uzmandan davet kodu
// aldın mı?" → Evet), eski sürümde kayıttan sonra ("Kodun var mı?"); hesabı olan Aile › Hesap › Kod gir.
// Saf işlevlerin testi: email.test.ts.

export type InviteMail = { code: string; token: string | null; expires_at: string; to: string; clinician: string; title: string; clinic: string };
export type MailEnv = { brand: string; baseUrl: string; storeUrl: string; privacyUrl: string };
export type Built = { subject: string; text: string; html: string; fromName: string };

const esc = (s: string) => s.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]!));
// başlık alanları: satır sonu ve adres karakterleri atılır
export const headerSafe = (s: string) => s.replace(/[\r\n<>"]+/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 80);
// Uzmanın kendi yazdığı alanlar (ad, unvan, klinik adı; konu, gönderen adı ve gövdede) e-postada bağlantı, adres ya da telefon
// numarası taşımasın (sistem göndericisinden istenmeyen tanıtım/oltalama metni gitmesin). Reddetmek yerine temizlenir: gerçek
// bir uzman adında bunlar olmaz, olursa e-posta yine gider (davet akışı bozulmaz). Sıra:
//   1) benzer noktalar (· ˙ ˑ ․ ‧ ﹒ ． 。 ｡ ⸱ ⸳ ꞏ ꓸ ॱ ٠ ۰ …) "." olur: NFKC'den ÖNCE (˙ gibi bazıları NFKC'de boşluk +
//      birleştiriciye döner) ve NFKC'den sonra bir kez daha (NFKC'nin ürettikleri: Yunanca ano teleia → ·, ･ → ・);
//   2) NFKC + NFC (tam genişlikli harf ve nokta düz biçime; Türkçe harfler birleşik kalır);
//   3) görünmez ve biçim karakterleri (Unicode Cf: sıfır genişlikli, yön işaretleri ve yalıtıcıları, yumuşak tire, BOM …),
//      değişim seçicileri ve NFC'den sonra kalan birleştirici işaretler silinir (yerine boşluk girmez: gizlenmiş adres birleşir
//      ve aşağıda yakalanır);
//   4) http(s)://…, www.…, e-posta adresi ve alan adı biçimli parçalar çıkarılır;
//   5) izin listesi: Latin alfabesinin harfleri, ASCII rakam, boşluk ve . ' ’ - & dışındaki her karakter boşluk olur (başka
//      alfabelerin noktaya benzeyen harf ve rakamları, köşeli ayraç, bölü, iki nokta, @, satır sonu, denetim karakterleri;
//      "hxxps[:]//evil[.]com" bağlantıya dönüşmez);
//   6) 5 ya da daha uzun rakam dizisi (arada boşluk, nokta, tire ya da ayraç olabilir: telefon numarası) çıkarılır
//      ("Klinik 2", "Dr. Ali 3" kalır);
//   7) boşluklar teklenir; iki boşluk olmayan karakter arasındaki her noktanın arkasına boşluk konur ("kotu.example"
//      kendiliğinden bağlantı olmasın; "Dr. Ayşe" değişmez); en çok 80 karakter (headerSafe).
// Sonuçta harf ya da rakam kalmazsa (boş ya da yalnız noktalama) buildInviteEmail yansız metne düşer (realText).
const LOOKALIKE_DOTS = /[\u00B7\u0387\u02D1\u02D9\u0660\u06F0\u0971\u1427\u2024\u2027\u2219\u22C5\u2E31\u2E33\u3002\u30FB\uA4F8\uA78F\uFE52\uFF0E\uFF61\uFF65]/g;
const INVISIBLE = /[\p{Cf}\u034F\u115F\u1160\u3164\uFFA0\u180B-\u180F\uFE00-\uFE0F\u{E0100}-\u{E01EF}]/gu;
const MARKS = /\p{M}/gu;
const PHONE = /\d(?:[\s.()\-]*\d){4,}/g;
export const nameSafe = (s: string) => headerSafe(String(s ?? '')
  .replace(LOOKALIKE_DOTS, '.')
  .normalize('NFKC')
  .normalize('NFC')
  .replace(LOOKALIKE_DOTS, '.')
  .replace(INVISIBLE, '')
  .replace(MARKS, '')
  .replace(/\b[a-z][a-z0-9+.-]*:\/\/\S*/gi, ' ')
  .replace(/\bwww\.\S*/gi, ' ')
  .replace(/\S+@\S+/g, ' ')
  .replace(/\b[a-z0-9-]+(\.[a-z0-9-]+)*\.(com|net|org|info|io|co|tr|xyz|me|link|app|site|online|ru|cn|top|biz|ly|gl|to|cc|ws)\b\S*/gi, ' ')
  .replace(/[^\p{Script=Latin}0-9 .'’&-]/gu, ' ')
  .replace(PHONE, ' ')
  .replace(/\s+/g, ' ')
  .replace(/(\S)\.(?=\S)/g, '$1. '));
// Temizlenmiş alan bir ad mı (en az bir harf ya da rakam)? Değilse boş: kişi için "Uzmanınız", klinik adı hiç yazılmaz.
export const realText = (s: string) => (/[\p{L}\p{N}]/u.test(s) ? s : '');

export function untilText(iso: string) {
  return new Date(iso).toLocaleString('tr-TR', { timeZone: 'Europe/Istanbul', day: 'numeric', month: 'long', hour: '2-digit', minute: '2-digit' });
}

export function buildInviteEmail(m: InviteMail, e: MailEnv): Built {
  const brand = e.brand || 'Moyo'; // görünen ad (kullanıcı kararı 9 Kasım 2026; eskisi ParentApp). Supabase secret BRAND_NAME varsa o kullanılır
  // ad temizlikten sonra boşsa (ya da yalnız noktalama) "Uzmanınız"; o durumda unvan da yazılmaz ("Uzm. Uzmanınız" olmasın)
  const person = realText(nameSafe(m.clinician));
  const name = person || 'Uzmanınız';
  const who = person ? [realText(nameSafe(m.title)), person].filter(Boolean).join(' ') : name;
  const clinic = realText(nameSafe(m.clinic));
  const from = clinic && clinic !== name ? ` (${clinic})` : '';
  const until = untilText(m.expires_at);
  const link = m.token && e.baseUrl ? `${e.baseUrl.replace(/\/?$/, '/')}${m.token}` : '';
  const subject = `${name} sizi ${brand} uygulamasına davet ediyor`;

  const text = [
    'Merhaba,',
    '',
    `${who}${from} sizi ${brand} uygulamasına ${m.code} koduyla davet ediyor.`,
    '',
    link ? `Daveti açın: ${link}` : `1) ${brand} uygulamasını yükleyin${e.storeUrl ? `: ${e.storeUrl}` : ' (App Store)'}.`,
    link ? `Uygulama kod sorarsa: ${m.code}` : `2) Uygulamayı açın; davet kodu sorulduğunda ("Bir uzmandan davet kodu aldın mı?") bu kodu yazın: ${m.code}`,
    `Hesabınız varsa: Aile › Hesap › Kod gir bölümüne kodu yazın.`,
    '',
    `Davet ${until} tarihine kadar geçerli.`,
    'Hangi çocuğunuzu paylaşacağınıza siz karar verirsiniz; paylaşımı istediğiniz an durdurabilirsiniz.',
    '',
    `Bu e-postayı ${name} sizin için ${brand} üzerinden gönderdi. Yanıtlarsanız yanıtınız doğrudan uzmanınıza gider.`,
    'Bu daveti beklemiyorsanız e-postayı yok sayabilirsiniz.',
    ...(e.privacyUrl ? [`Kişisel verileriniz: ${e.privacyUrl}`] : []),
  ].join('\n');

  const navy = '#0F1B3D';
  const btn = (href: string, label: string, primary: boolean) =>
    `<a href="${esc(href)}" style="display:inline-block;padding:13px 22px;border-radius:12px;font-weight:700;font-size:15px;text-decoration:none;` +
    (primary ? `background:${navy};color:#ffffff;` : `background:#ffffff;color:${navy};border:1px solid #E8EAEF;`) + `">${esc(label)}</a>`;
  const step = (n: number, body: string) =>
    `<tr><td valign="top" style="padding:6px 10px 6px 0;width:26px"><div style="width:24px;height:24px;border-radius:12px;background:#E6EAF5;color:${navy};font-weight:700;font-size:13px;line-height:24px;text-align:center">${n}</div></td>` +
    `<td style="padding:6px 0;font-size:15px;line-height:22px;color:${navy}">${body}</td></tr>`;
  const html = `<!doctype html><html lang="tr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${esc(subject)}</title></head>
<body style="margin:0;padding:0;background:#F5F6F8;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif">
<div style="display:none;max-height:0;overflow:hidden">Davet kodunuz: ${esc(m.code)} · ${esc(until)} tarihine kadar geçerli</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#F5F6F8"><tr><td align="center" style="padding:24px 12px">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:560px">
<tr><td style="background:${navy};border-radius:18px 18px 0 0;padding:20px 28px">
  <span style="color:#ffffff;font-size:20px;font-weight:800;letter-spacing:.3px">${esc(brand)}</span><span style="display:inline-block;width:8px;height:8px;border-radius:4px;background:#E9B22B;margin-left:6px"></span>
</td></tr>
<tr><td style="background:#ffffff;border-radius:0 0 18px 18px;padding:28px">
  <p style="margin:0 0 14px;font-size:15px;line-height:22px;color:${navy}">Merhaba,</p>
  <p style="margin:0 0 22px;font-size:17px;line-height:25px;color:${navy}"><strong>${esc(who)}</strong>${esc(from)} sizi <strong>${esc(brand)}</strong> uygulamasına davet ediyor.</p>
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#F5F6F8;border-radius:14px"><tr><td align="center" style="padding:18px">
    <div style="font-size:12px;color:#8A91A3;margin-bottom:6px">Davet kodunuz</div>
    <div style="font-size:32px;font-weight:800;letter-spacing:6px;color:${navy};font-family:Menlo,Consolas,monospace">${esc(m.code)}</div>
    <div style="font-size:12px;color:#8A91A3;margin-top:6px">${esc(until)} tarihine kadar geçerli</div>
  </td></tr></table>
  <table role="presentation" cellpadding="0" cellspacing="0" style="margin:22px 0 8px">
    ${link ? step(1, `Aşağıdaki düğmeyle daveti açın.`) : step(1, e.storeUrl
      ? `<a href="${esc(e.storeUrl)}" style="color:${navy};font-weight:700">App Store'dan ${esc(brand)} uygulamasını yükleyin</a>.`
      : `App Store'dan ${esc(brand)} uygulamasını yükleyin.`)}
    ${step(2, `Uygulamayı açın; <strong>davet kodu sorulduğunda</strong> bu kodu yazın.`)}
    ${step(3, `Hesabınız varsa: <strong>Aile › Hesap › Kod gir</strong> bölümüne kodu yazın.`)}
  </table>
  ${link || e.storeUrl ? `<p style="margin:18px 0 6px">${link ? btn(link, 'Daveti aç', true) : btn(e.storeUrl, `${brand} uygulamasını yükle`, true)}</p>` : ''}
  <p style="margin:22px 0 0;font-size:14px;line-height:21px;color:#5B6275">Hangi çocuğunuzu paylaşacağınıza siz karar verirsiniz; paylaşımı istediğiniz an durdurabilirsiniz.</p>
</td></tr>
<tr><td style="padding:18px 28px;font-size:12px;line-height:18px;color:#8A91A3">
  Bu e-postayı ${esc(name)} sizin için ${esc(brand)} üzerinden gönderdi. Yanıtlarsanız yanıtınız doğrudan uzmanınıza gider.
  Bu daveti beklemiyorsanız e-postayı yok sayabilirsiniz.${e.privacyUrl ? ` <a href="${esc(e.privacyUrl)}" style="color:#8A91A3">Kişisel verileriniz</a>` : ''}
</td></tr>
</table></td></tr></table></body></html>`;
  return { subject, text, html, fromName: `${name} · ${brand}` };
}

// ---------------------------------------------------------------------------------------------------------------------
declare const Deno: { env: { get(k: string): string | undefined }; serve(h: (r: Request) => Response | Promise<Response>): void } | undefined;

const headers = {
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const reply = (body: unknown, status = 200) => Response.json(body, { status, headers });

export type Mail = { fromName: string; to: string; replyTo?: string; subject: string; text: string; html: string };

// Canlı: Resend (alan adı doğrulanmış olmalı)
async function sendResend(key: string, fromAddr: string, m: Mail) {
  const r = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ from: `${m.fromName} <${fromAddr}>`, to: [m.to], ...(m.replyTo ? { reply_to: m.replyTo } : {}),
                           subject: m.subject, text: m.text, html: m.html }),
  });
  if (!r.ok) throw new Error(`resend ${r.status}`);
}

// Test: SMTP (Gmail: 465, uygulama şifresi). Gönderen adres SMTP hesabının kendisidir; görünen ad uzmanın adı.
export async function sendSmtp(o: { host: string; port: number; user: string; pass: string }, m: Mail) {
  const nodemailer = (await import('npm:nodemailer@7.0.9')).default;
  const t = nodemailer.createTransport({ host: o.host, port: o.port, secure: o.port === 465, auth: { user: o.user, pass: o.pass } });
  await t.sendMail({ from: { name: m.fromName, address: o.user }, to: m.to, replyTo: m.replyTo, subject: m.subject, text: m.text, html: m.html });
}

// CORS-BAŞ (aynı blok sekiz işlevde; supabase/functions/cors.test.ts karşılaştırır, birini değiştirirsen hepsini değiştir)
// CORS (ISO/IEC 27001 Ek A 8.26, 11 Aralık 2026): tarayıcıda yanıtı yalnız kendi adreslerimiz okuyabilir. Origin göndermeyen
// çağrılar (iOS uygulamaları, sunucular, GitHub, zamanlanmış işler) etkilenmez; yetki yine işlevin içinde denetlenir.
// Ek adres gerekirse secret CORS_EXTRA_ORIGINS (virgülle ayrılmış https:// kökleri). Yönetim paneli: ADMIN_PANEL_URL'nin kökü.
const SITE_ORIGINS = ['https://moyoapp.com.tr', 'https://www.moyoapp.com.tr', 'https://ebeveyn.moyoapp.com.tr',
  'https://mercek.moyoapp.com.tr', 'https://uzman.moyoapp.com.tr'];
const PANEL_ORIGINS = ['https://admin-panel.amy60946.workers.dev'];
export function corsAllowList(kinds: string[], env: (k: string) => string): string[] {
  const out: string[] = [];
  if (kinds.includes('site')) out.push(...SITE_ORIGINS);
  if (kinds.includes('uzman')) out.push('https://uzman.moyoapp.com.tr');
  const extra = (env('CORS_EXTRA_ORIGINS') ?? '').split(',');
  if (kinds.includes('panel')) { out.push(...PANEL_ORIGINS); extra.push(env('ADMIN_PANEL_URL') ?? ''); }
  for (const s of extra) {
    try { const u = new URL(s.trim()); if (u.protocol === 'https:') out.push(u.origin); } catch { /* boş ya da geçersiz */ }
  }
  return out;
}
export async function withCors(req: Request, res: Response | Promise<Response>, allow: string[]): Promise<Response> {
  const r = await res;
  const out = new Response(r.body, r);
  out.headers.delete('Access-Control-Allow-Origin');
  const o = req.headers.get('origin');
  if (o && allow.includes(o)) out.headers.set('Access-Control-Allow-Origin', o);
  if (!/\borigin\b/i.test(out.headers.get('Vary') ?? '')) out.headers.append('Vary', 'Origin');
  return out;
}
// CORS-SON

if (typeof Deno !== 'undefined') {
  const serveRaw = async (req: Request): Promise<Response> => {
    if (req.method === 'OPTIONS') return new Response(null, { headers });
    if (req.method !== 'POST') return reply({ error: 'method' }, 405);
    const env = (k: string) => Deno!.env.get(k) ?? '';
    const resend = env('RESEND_API_KEY') && env('MAIL_FROM');
    const smtp = env('SMTP_USER') && env('SMTP_PASS');
    const { createClient } = await import('jsr:@supabase/supabase-js@2');
    const db = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } });
    const jwt = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
    const { data: who } = await db.auth.getUser(jwt);
    if (!who?.user) return reply({ error: 'auth' }, 401);
    const { code } = await req.json().catch(() => ({ code: null }));
    if (typeof code !== 'string' || !/^[A-Za-z0-9]{6}$/.test(code)) return reply({ error: 'code' }, 400);
    if (!resend && !smtp) return reply({ sent: false, reason: 'not_configured' });

    const { data: inv, error } = await db.rpc('clinic_invite_email_take', { p_code: code, p_user: who.user.id });
    if (error) return reply({ error: 'take' }, 500);
    if (inv?.error) return reply({ sent: false, reason: inv.error });
    const b = buildInviteEmail(inv as InviteMail, {
      brand: env('BRAND_NAME'), baseUrl: env('INVITE_BASE_URL'), storeUrl: env('PARENTAPP_STORE_URL'), privacyUrl: env('PRIVACY_URL'),
    });
    const mail: Mail = { fromName: b.fromName, to: String(inv.to), replyTo: who.user.email ?? undefined, subject: b.subject, text: b.text, html: b.html };
    let ok = true;
    let detail = '';
    try {
      if (resend) await sendResend(env('RESEND_API_KEY'), env('MAIL_FROM'), mail);
      else await sendSmtp({ host: env('SMTP_HOST') || 'smtp.gmail.com', port: Number(env('SMTP_PORT') || 465), user: env('SMTP_USER'), pass: env('SMTP_PASS') }, mail);
    } catch (e) {
      ok = false;
      // yalnız hata kodu günlüğe yazılır (adres ve içerik yazılmaz); EAUTH = SMTP kullanıcı/uygulama şifresi hatalı
      const x = e as { code?: string; responseCode?: number; message?: string };
      detail = x.code ?? (String(x.message ?? '').startsWith('resend') ? String(x.message) : 'error');
      console.error('invite-email gönderilemedi:', detail, x.responseCode ?? '');
    }
    await db.rpc('clinic_invite_email_done', { p_code: code, p_ok: ok });
    return reply(ok ? { sent: true } : { sent: false, reason: 'send_failed', detail });
  };
  Deno.serve((req) => withCors(req, serveRaw(req), corsAllowList(['uzman'], (k) => Deno!.env.get(k) ?? '')));
}
