// signup-reminder: e-postası onaylanmamış şifreli kayda ertesi gün tek hatırlatma (sozlesme/akislar.md 33 ve 35.7; proposed/20261226120000_signup_reminder.sql).
// Veritabanı çağırır (pg_cron → signup_reminder_kick, yalnız gönderilecek kayıt varken); istemci çağırmaz.
// "Verify JWT" KAPALI yayınlanır (renewal-notice gibi). Yetki: x-push-secret başlığı = secret PUSH_SECRET (yeni anahtar gerekmez).
// Secret: SIGNUP_REMINDERS = 1; yoksa hiçbir şey gitmez ve kayıt alınmaz. RESEND_API_KEY ve MAIL_FROM zaten tanımlı.
// Kime gideceğine veritabanı karar verir (signup_reminder_take). Bağlantı Supabase'in kendi onay bağlantısıdır (generate_link, tür signup):
// şifre VERİLMEZ, böylece var olan hesabın şifresine dokunulmaz ve arada silinen hesap yeniden açılmaz (sunucu şifresiz kaydı reddeder).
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

export type Row = { user_id: string; notice_id: string; app: 'parent' | 'clinic'; created_day: string; last_day: string };
export type Mail = { subject: string; text: string; html: string };
export type Send = 'sent' | 'failed' | 'unknown';
export type Deps = {
  take: () => Promise<Row[]>;
  link: (userId: string, redirectTo: string) => Promise<{ email: string; hash: string } | null>;   // null = bağlantı alınamadı
  send: (mail: Mail, to: string, app: Row['app'], key: string) => Promise<Send>;
  done: (noticeId: string, sent: boolean) => Promise<void>;
};
const AUTH = { parent: 'https://ebeveyn.moyoapp.com.tr/auth', clinic: 'https://uzman.moyoapp.com.tr/auth' };
const dayText = (d: string) => new Intl.DateTimeFormat('tr-TR', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'UTC' }).format(new Date(`${d}T12:00:00Z`));

// İçerik yalnız onay hatırlatmasıdır: özellik övgüsü, teklif ve tanıtım eklenmez (tanıtım izni alınmadı, akislar.md 34)
export function reminderMail(r: Row, email: string, hash: string): Mail {
  const b = r.app === 'clinic' ? MK_MERCEK : MK_MOYO, last = dayText(r.last_day);
  const url = `${AUTH[r.app]}?token_hash=${encodeURIComponent(hash)}&type=email`;
  const lead = `Bu adresle bir ${b.name} kaydı açıldı ama e-posta adresi henüz onaylanmadı. Kaydını tamamlamak için adresini onayla.`;
  const rows: [string, string][] = [['Kayıt tarihi', dayText(r.created_day)], ['Onay için son gün', last]];
  const warn = `${last} gününün sonuna kadar onaylamazsan kaydın silinir. İstersen sonra yeniden kayıt olabilirsin.`;
  const once = 'Bağlantı kısa bir süre geçerlidir ve bir kez kullanılır. Süresi geçerse uygulamadan yenisini isteyebilirsin.';
  const foot = (to: string) => `Bu e-posta ${to} adresiyle açılan ${b.name} kaydı için bir kez gönderildi; tanıtım değildir. Kaydı sen açmadıysan bir şey yapma: onaylanmayan kayıt kendiliğinden silinir.`;
  const subject = `${b.name} kaydını onayla`;
  return {
    subject,
    text: ['Merhaba,', lead, rows.map(([k, v]) => `${k}: ${v}`).join('\n'), warn, `E-postamı onayla: ${url}`, once, foot(email),
      `${b.name} · ${b.site}\nDestek: ${MK_SUPPORT_URL}\nGizlilik: ${MK_PRIVACY_URL}`].join('\n\n'),
    html: mkShell({
      brand: b, title: subject, pre: `Onay için son gün: ${last}`, heading: 'E-posta adresini onayla',
      body: mkP(lead) + mkRows(rows) + mkP(warn) + mkButton(mkEsc(url), 'E-postamı onayla') + mkNote(once) +
        mkNote(`Düğme açılmazsa: <a class="mk-m" href="${mkEsc(url)}" style="color:#5C5C5C">bu bağlantıyı aç</a>`),
      foot: foot(mkEsc(email)),
    }),
  };
}

export async function run(d: Deps): Promise<{ sent: number; failed: number; unknown: number }> {
  const out = { sent: 0, failed: 0, unknown: 0 };
  for (const r of await d.take()) {
    let result: Send = 'failed';
    try {
      const l = await d.link(r.user_id, AUTH[r.app]);
      if (l) result = await d.send(reminderMail(r, l.email, l.hash), l.email, r.app, `kayit-${r.notice_id}`);
    } catch {
      result = 'failed';   // e-posta isteğinden önceki hata (send kendi hatasını 'unknown' döner)
    }
    out[result]++;
    // Belirsiz gönderim işaretlenmez: veritabanı 50 dakika sonra aynı anahtarla yeniden verir
    if (result !== 'unknown') await d.done(r.notice_id, result === 'sent').catch(() => {});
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
    console.log(JSON.stringify({ signup_reminder: out }));
    return Response.json(out, { status: out.failed || out.unknown ? 502 : 200 });
  } catch (e) {
    console.error('signup-reminder:', (e as Error)?.name ?? 'Error');
    return Response.json({ error: 'queue' }, { status: 500 });
  }
}

export function mailRequest(m: Mail, o: { to: string; app: Row['app']; mailFrom: string; idem: string; key: string }) {
  const b = o.app === 'clinic' ? MK_MERCEK : MK_MOYO;
  return {
    url: 'https://api.resend.com/emails',
    headers: { Authorization: `Bearer ${o.key}`, 'Content-Type': 'application/json', 'Idempotency-Key': o.idem.slice(0, 256) },
    body: { from: `${b.name} <noreply@${o.mailFrom.split('@')[1]}>`, to: [o.to], reply_to: 'destek@moyoapp.com.tr', subject: m.subject, text: m.text, html: m.html },
  };
}

// Resend yanıtı: 2xx gitti. Yeniden denemede bağlantı değiştiği için içerik farklıdır; aynı anahtarla önceki istek başarılı olduysa
// Resend 409 invalid_idempotent_request döner, yani ilk e-posta gitmiştir. Öteki 409, 5xx ve ağ hatası belirsiz; kalanı kesin gitmedi.
export async function post(q: { url: string; headers: Record<string, string>; body: unknown }, f: typeof fetch = fetch): Promise<Send> {
  try {
    const r = await f(q.url, { method: 'POST', headers: q.headers, body: JSON.stringify(q.body), signal: AbortSignal.timeout(10000) });
    if (r.ok) return 'sent';
    if (r.status === 409 && (await r.json().catch(() => null))?.name === 'invalid_idempotent_request') return 'sent';
    console.error('kayıt hatırlatması', r.status);
    return r.status === 409 || r.status >= 500 ? 'unknown' : 'failed';
  } catch {
    return 'unknown';
  }
}

declare const Deno: { serve: (h: (r: Request) => Promise<Response>) => void; env: { get: (k: string) => string | undefined } } | undefined;
if (typeof Deno !== 'undefined') {
  const env = (k: string) => Deno!.env.get(k) ?? '';
  Deno.serve((req) => handle(req, env('PUSH_SECRET'), env('SIGNUP_REMINDERS'), async () => {
    const key = env('RESEND_API_KEY'), mailFrom = env('MAIL_FROM');
    if (!key || !mailFrom.includes('@')) return null;
    const { createClient } = await import('jsr:@supabase/supabase-js@2');
    const db = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } });
    return {
      take: async () => {
        const { data, error } = await db.rpc('signup_reminder_take', { p_limit: 50 });
        if (error) throw new Error('take');
        return (data ?? []) as Row[];
      },
      link: async (id, redirectTo) => {
        const email = (await db.auth.admin.getUserById(id)).data?.user?.email;
        if (!email) return null;
        const { data, error } = await db.auth.admin.generateLink({ type: 'signup', email, options: { redirectTo } } as any);   // şifresiz: yukarıdaki not
        const hash = data?.properties?.hashed_token;
        return !error && hash && data?.user?.id === id ? { email, hash } : null;
      },
      send: (mail, to, app, idem) => post(mailRequest(mail, { to, app, mailFrom, idem, key })),
      done: async (id, sent) => {
        const { error } = await db.rpc('signup_reminder_done', { p_notice: id, p_sent: sent });
        if (error) throw new Error('done');
      },
    };
  }));
}
