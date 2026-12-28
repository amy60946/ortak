// kept-notice: aile ya da çocuk silinince uzmanın kendi kayıtları 30 gün salt okunur kalır; uzmana e-postayla haber
// (hemen ve bitime 3 gün kala). sozlesme/akislar.md 37; proposed/20261228190000_clinic_kept_records.sql.
// Veritabanı çağırır (pg_cron → clinic_kept_run → clinic_kept_notice_kick, yalnız gönderilecek kayıt varken); istemci çağırmaz.
// "Verify JWT" KAPALI yayınlanır (renewal-notice gibi). Yetki: x-push-secret başlığı = secret PUSH_SECRET (yeni anahtar gerekmez).
// Secret: KEPT_NOTICES = 1; yoksa hiçbir şey gitmez ve kayıt alınmaz. RESEND_API_KEY ve MAIL_FROM zaten tanımlı.
// Kime gideceğine veritabanı karar verir (clinic_kept_notice_take). E-postada çocuğun adı, ailenin adı ve kaydın içeriği yoktur.
// Günlüğe adres ve kimlik yazılmaz, yalnız sayı.
// MARKA-BAŞ (tek kaynak supabase/functions/_marka/marka.ts; başka dosyada elle değiştirme: node tools/eposta/uret.mjs)
// E-posta kalıbı: Moyo ve Moyo Mercek aynı iskelet, marka simgesi + adı üstte. Simge kendi sitemizdeki sabit PNG'dir (SVG'yi
// Gmail göstermez); adreste kişiye özel bir şey yoktur, açılma izlenmez. Görsel kapalıysa marka adı yazı olarak yine görünür.
// Renkler uygulamalardaki açık / koyu paletle aynı (parent-app ve clinic-app src/theme.ts). HTML yorumu kullanılmaz: Supabase
// Auth şablon motoru (Go html/template) yorumları siler.
export type MkBrand = { name: string; icon: string; tint: string; accent: string; site: string; siteName: string };
export const MK_MOYO: MkBrand = {
  name: 'Moyo', icon: 'https://moyoapp.com.tr/img/apple-touch-icon.png', tint: '#EEF0FF', accent: '#4C57D9',
  site: 'https://moyoapp.com.tr', siteName: 'moyoapp.com.tr',
};
export const MK_MERCEK: MkBrand = {
  name: 'Moyo Mercek', icon: 'https://mercek.moyoapp.com.tr/assets/icon.png', tint: '#F4F4F6', accent: '#171717',
  site: 'https://mercek.moyoapp.com.tr', siteName: 'mercek.moyoapp.com.tr',
};
export const MK_SUPPORT_URL = 'https://moyoapp.com.tr/destek';
export const MK_PRIVACY_URL = 'https://moyoapp.com.tr/yasal/gizlilik';
const MK_FONT = `-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif`;
export const mkEsc = (s: string) => s.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]!));
// Parçalar: metin HTML olarak verilir (dışarıdan gelen değer önce mkEsc'ten geçer)
export const mkP = (html: string) => `<p class="mk-t" style="margin:0 0 16px;font-size:16px;line-height:24px;color:#171717">${html}</p>`;
export const mkNote = (html: string) => `<p class="mk-m" style="margin:0 0 12px;font-size:14px;line-height:21px;color:#5C5C5C">${html}</p>`;
export const mkButton = (href: string, label: string) =>
  `<table role="presentation" cellpadding="0" cellspacing="0" style="margin:8px 0 24px"><tr><td class="mk-b" style="background:#171717;border-radius:999px">` +
  `<a class="mk-bt" href="${href}" style="display:inline-block;padding:15px 30px;font-size:16px;line-height:20px;font-weight:700;color:#ffffff;text-decoration:none">${label}</a></td></tr></table>`;
export const mkCode = (label: string, code: string, sub: string) =>
  `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin:4px 0 22px"><tr><td class="mk-i" align="center" style="background:#F4F4F6;border-radius:16px;padding:20px 12px">` +
  `<div class="mk-m" style="font-size:13px;line-height:18px;color:#5C5C5C">${label}</div>` +
  `<div class="mk-t" style="font-size:32px;line-height:44px;font-weight:800;letter-spacing:6px;color:#171717;font-family:Menlo,Consolas,monospace">${code}</div>` +
  (sub ? `<div class="mk-m" style="font-size:13px;line-height:18px;color:#5C5C5C">${sub}</div>` : '') + `</td></tr></table>`;
export const mkRows = (rows: [string, string][]) =>
  `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin:4px 0 22px"><tr><td class="mk-i" style="background:#F4F4F6;border-radius:16px;padding:8px 18px">` +
  `<table role="presentation" width="100%" cellpadding="0" cellspacing="0">` + rows.map(([k, v], i) => {
    const line = i ? 'border-top:1px solid #E4E4E7;' : '';
    return `<tr><td class="mk-m mk-l" valign="top" style="${line}padding:11px 12px 11px 0;font-size:14px;line-height:20px;color:#5C5C5C">${k}</td>` +
      `<td class="mk-t mk-l" align="right" valign="top" style="${line}padding:11px 0;font-size:14px;line-height:20px;font-weight:700;color:#171717">${v}</td></tr>`;
  }).join('') + `</table></td></tr></table>`;
export const mkSteps = (steps: string[]) =>
  `<table role="presentation" cellpadding="0" cellspacing="0" style="margin:0 0 18px">` + steps.map((s, i) =>
    `<tr><td valign="top" style="padding:6px 12px 6px 0"><div class="mk-i mk-t" style="width:26px;height:26px;border-radius:13px;background:#F4F4F6;color:#171717;font-weight:700;font-size:13px;line-height:26px;text-align:center">${i + 1}</div></td>` +
    `<td class="mk-t" style="padding:7px 0;font-size:16px;line-height:24px;color:#171717">${s}</td></tr>`).join('') + `</table>`;
export const mkLink = (href: string, label: string) => `<a class="mk-t" href="${href}" style="color:#171717;font-weight:700">${label}</a>`;
// Kalıp: ön izleme satırı, simge + ad, başlık, gövde, alt bilgi (neden geldi + destek + gizlilik; tanıtımda listeden çıkma)
export function mkShell(o: { brand: MkBrand; label?: string; title: string; pre: string; heading?: string; body: string; foot: string; unsubscribe?: string }): string {
  const b = o.brand;
  const small = (href: string, label: string) => `<a class="mk-m" href="${href}" style="color:#5C5C5C;text-decoration:underline">${label}</a>`;
  return `<!doctype html>
<html lang="tr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="color-scheme" content="light dark"><meta name="supported-color-schemes" content="light dark"><title>${o.title}</title>
<style>
@media (max-width:480px){.mk-p{padding-left:22px !important;padding-right:22px !important}}
@media (prefers-color-scheme:dark){.mk-bg{background:#0E0E10 !important}.mk-c{background:#1B1B1E !important}.mk-h,.mk-i{background:#27272B !important}.mk-t{color:#F2F2F3 !important}.mk-m{color:#A6A6AC !important}.mk-l{border-color:#3A3A3E !important}.mk-ic{box-shadow:0 0 0 1px #55555C !important}.mk-b{background:#F2F2F3 !important}.mk-bt{color:#171717 !important}}
</style></head>
<body class="mk-bg" style="margin:0;padding:0;background:#EFEFF2;font-family:${MK_FONT}">
<div style="display:none;max-height:0;overflow:hidden">${o.pre}</div>
<table role="presentation" class="mk-bg" width="100%" cellpadding="0" cellspacing="0" style="background:#EFEFF2"><tr><td align="center" style="padding:28px 12px">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:560px">
<tr><td class="mk-h mk-p" style="background:${b.tint};border-radius:22px 22px 0 0;padding:20px 32px">
<table role="presentation" cellpadding="0" cellspacing="0"><tr>
<td style="padding-right:12px"><img class="mk-ic" src="${b.icon}" width="44" height="44" alt="" style="display:block;width:44px;height:44px;border:0;border-radius:10px"></td>
<td class="mk-t" style="font-size:20px;line-height:26px;font-weight:800;letter-spacing:-.2px;color:#171717">${o.label ?? b.name}</td>
</tr></table>
</td></tr>
<tr><td class="mk-c mk-p" style="background:#ffffff;border-radius:0 0 22px 22px;padding:32px 32px 22px">
${o.heading ? `<h1 class="mk-t" style="margin:0 0 16px;font-size:25px;line-height:31px;font-weight:800;letter-spacing:-.4px;color:#171717">${o.heading}</h1>\n` : ''}${o.body}
</td></tr>
<tr><td class="mk-m mk-p" style="padding:20px 32px;font-size:12px;line-height:19px;color:#5C5C5C">
${o.foot}<br>
${o.unsubscribe ? `${small(o.unsubscribe, 'Listeden çık')} &nbsp;·&nbsp; ` : ''}${small(b.site, b.siteName)} &nbsp;·&nbsp; ${small(MK_SUPPORT_URL, 'Destek')} &nbsp;·&nbsp; ${small(MK_PRIVACY_URL, 'Gizlilik')}
</td></tr>
</table></td></tr></table></body></html>
`;
}
// MARKA-SON

export type Row = { notice_id: string; user_id: string; stage: 'first' | 'last'; keep_until: string; retry: boolean };
export type Mail = { subject: string; text: string; html: string };
export type Send = 'sent' | 'failed' | 'unknown';
export type Deps = {
  take: () => Promise<Row[]>;
  email: (userId: string) => Promise<string | null>;   // null = adres alınamadı
  send: (mail: Mail, to: string, key: string) => Promise<Send>;
  done: (noticeId: string, sent: boolean) => Promise<void>;
};

export const trDate = (iso: string) =>
  new Intl.DateTimeFormat('tr-TR', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'Europe/Istanbul' }).format(new Date(iso));

// Bilgi e-postasıdır: tanıtım, teklif yok. Çocuğun ve ailenin adı yok (e-posta başkasının gözüne düşebilir).
export function keptMail(r: Row): Mail {
  const b = MK_MERCEK;
  const date = trDate(r.keep_until);
  const first = r.stage === 'first';
  const subject = first ? `Notların ${date} tarihine kadar açık` : 'Notların 3 gün sonra silinecek';
  const lead = first
    ? 'Birlikte çalıştığın bir aile, hesabını ya da çocuğun profilini sildi. Aile verisine erişimin bitti.'
    : 'Hesabını silen bir aileye ait kayıtların yakında silinecek.';
  const what = first
    ? `O çocuk için tuttuğun notlar, hedefler ve seans kayıtları ${date} tarihine kadar ${b.name}'te salt okunur açık. Saklaman gerekenleri bu sürede yazdırarak ya da PDF olarak kendin al; sonra silinir.`
    : `O çocuk için tuttuğun notlar, hedefler ve seans kayıtları ${date} tarihinde silinecek. Saklaman gerekenleri şimdi yazdırarak ya da PDF olarak al.`;
  const foot = `Bu e-postayı, ${b.name}'teki kayıtların silinmeden önce haber vermek için gönderiyoruz.`;
  return {
    subject,
    text: [lead, what, `${b.name}'i aç: ${b.site}`, foot, `${b.name} · ${b.site}\nDestek: ${MK_SUPPORT_URL}\nGizlilik: ${MK_PRIVACY_URL}`].join('\n\n'),
    html: mkShell({ brand: b, title: subject, pre: lead, heading: first ? 'Notların 30 gün daha açık' : 'Notların 3 gün sonra silinecek',
      body: mkP(mkEsc(lead)) + mkP(mkEsc(what)) + mkButton(b.site, `${mkEsc(b.name)}'i aç`), foot: mkEsc(foot) }),
  };
}

export async function run(d: Deps): Promise<{ sent: number; failed: number; unknown: number }> {
  const out = { sent: 0, failed: 0, unknown: 0 };
  for (const r of await d.take()) {
    let result: Send = 'failed';
    try {
      const to = await d.email(r.user_id);
      if (to) result = await d.send(keptMail(r), to, `kayit-sakla-${r.notice_id}`);
    } catch {
      result = 'failed';
    }
    out[result]++;
    // Belirsiz ya da kesin gitmeyen gönderim işaretlenmez: veritabanı 50 dakika sonra aynı anahtarla yeniden verir (20 saat boyunca)
    if (result === 'sent') await d.done(r.notice_id, true).catch(() => {});
  }
  return out;
}

// Sabit sürede karşılaştırma
export function same(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return diff === 0;
}

export async function handle(req: Request, secret: string, flag: string, deps: () => Promise<Deps | null>): Promise<Response> {
  if (req.method !== 'POST') return new Response('POST', { status: 405 });
  if (secret.length < 16 || !same(secret, req.headers.get('x-push-secret') ?? '')) return Response.json({ skipped: true });
  if (flag !== '1') return Response.json({ skipped: 'kapalı' });
  try {
    const d = await deps();
    if (!d) return Response.json({ skipped: 'ayar eksik' });
    const out = await run(d);
    console.log(JSON.stringify({ kept_notice: out }));
    return Response.json(out, { status: out.failed || out.unknown ? 502 : 200 });
  } catch (e) {
    console.error('kept-notice:', (e as Error)?.name ?? 'Error');
    return Response.json({ error: 'queue' }, { status: 500 });
  }
}

export function mailRequest(m: Mail, o: { to: string; mailFrom: string; idem: string; key: string }) {
  return {
    url: 'https://api.resend.com/emails',
    headers: { Authorization: `Bearer ${o.key}`, 'Content-Type': 'application/json', 'Idempotency-Key': o.idem.slice(0, 256) },
    body: { from: `${MK_MERCEK.name} <noreply@${o.mailFrom.split('@')[1]}>`, to: [o.to], reply_to: `destek@${o.mailFrom.split('@')[1]}`,
            subject: m.subject, text: m.text, html: m.html },
  };
}

// Resend yanıtı: 2xx gitti; aynı anahtarla önceki istek gittiyse 409 invalid_idempotent_request. Öteki 409, 5xx ve ağ hatası belirsiz.
export async function post(q: { url: string; headers: Record<string, string>; body: unknown }, f: typeof fetch = fetch): Promise<Send> {
  try {
    const r = await f(q.url, { method: 'POST', headers: q.headers, body: JSON.stringify(q.body), signal: AbortSignal.timeout(10000) });
    if (r.ok) return 'sent';
    if (r.status === 409 && (await r.json().catch(() => null))?.name === 'invalid_idempotent_request') return 'sent';
    console.error('kayıt saklama e-postası', r.status);
    return r.status === 409 || r.status >= 500 ? 'unknown' : 'failed';
  } catch {
    return 'unknown';
  }
}

declare const Deno: { serve: (h: (r: Request) => Promise<Response>) => void; env: { get: (k: string) => string | undefined } } | undefined;
if (typeof Deno !== 'undefined') {
  const env = (k: string) => Deno!.env.get(k) ?? '';
  Deno.serve((req) => handle(req, env('PUSH_SECRET'), env('KEPT_NOTICES'), async () => {
    const key = env('RESEND_API_KEY'), mailFrom = env('MAIL_FROM');
    if (!key || !mailFrom.includes('@')) return null;
    const { createClient } = await import('jsr:@supabase/supabase-js@2');
    const db = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } });
    return {
      take: async () => {
        const { data, error } = await db.rpc('clinic_kept_notice_take', { p_limit: 50 });
        if (error) throw new Error('take');
        return (data ?? []) as Row[];
      },
      email: async (id) => (await db.auth.admin.getUserById(id)).data?.user?.email ?? null,
      send: (mail, to, idem) => post(mailRequest(mail, { to, mailFrom, idem, key })),
      done: async (id, sent) => {
        const { error } = await db.rpc('clinic_kept_notice_done', { p_notice: id, p_sent: sent });
        if (error) throw new Error('done');
      },
    };
  }));
}
