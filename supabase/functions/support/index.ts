// support: destek talebi (herkese açık /destek formu) ve sabit destek adresi.
//   GET  /functions/v1/support → 302 <LEGAL_PUBLIC_URL kökü>/destek  (App Store "Support URL" ve uygulamalardaki "Yardım ve
//        iletişim" bu sabit adresi kullanır; alan adı alınınca yalnız LEGAL_PUBLIC_URL değişir, uygulama sürümü gerekmez)
//   POST { app, topic, email, name?, message, adult: true, website?, elapsed_ms? } → 200 {ok, ref} · 400/429/503 {error}
//        `adult`: "18 yaşından büyüğüm" kutusu (form yetişkinler içindir; çocuk ürünü, Apple 1.3/5.1.4).
//        `website` gizli tuzak alanıdır (insan doldurmaz); 3 saniyeden kısa doldurulan form sessizce yok sayılır.
// Kayıt SQL'de: support_request_create (migrations/20261121110000_support_invite_limits.sql): kaynak (gönderenin adresi, günlük
//   tuzla özetlenir) başına saatte 5 ve 24 saatte 15; e-posta başına 24 saatte 3 (kaynak biliniyorsa aynı kaynaktan; KVKK
//   muaf); genel saatte 300 (son çare; istenmeyen ve KVKK sayılmaz; doluyken son saatte yazmamış, geniş ağından da (/24, /48)
//   yazılmamış kaynak 600'e kadar bir talep açar); KVKK ("privacy") ayrı paydan saatte 100 (aynı istisnayla 200'e kadar);
//   kaynaksız talepler ayrıca saatte 30 + KVKK 10'luk ortak kovada. Sınır iletilerinin hepsi destek@leikki.com.tr'yi önerir.
// Kaynak adresi: Worker (admin-panel/worker) formu gönderenin adresini `x-moyo-client-ip` başlığıyla, paylaşılan gizli anahtarı
//   `x-moyo-forward-key` ile iletir. Anahtar (secret SUPPORT_FORWARD_KEY) sabit sürede eşleşirse iletilen adres kullanılır;
//   eşleşmezse ya da başlık yoksa işlevin kendi gördüğü istemci adresi (her doğrudan çağıran gibi; `cf-worker` başlığına
//   bakılmaz: her Cloudflare Worker'ı bu başlıkla gelir, anahtarsız yol sınırsız olmasın). SUPPORT_FORWARD_KEY hiç tanımlı
//   değilse kaynak yok (SQL'de kaynaksız kova). Yayın sırası: önce Worker'a, sonra Supabase'e; arada geçen birkaç dakikada
//   Worker'dan gelen talepler kaynaksız kovada, sıra ters olursa Worker'ın tek adresinin kovasında sayılır (geçici).
//   Adresler normIp ile denetlenir (IPv4'e eşlenmiş IPv6 → IPv4).
// Gövde en çok 20 000 karakter (Content-Length olmasa da akış kesilir).
// Ekip uyarısı (kullanıcı kararları 20 Kasım 2026 ve 22 Kasım 2026 "2A"): yeni talepte (form ya da e-posta) ve e-postayla
//   yeniden açılan talepte SUPPORT_NOTIFY_TO adresine tek satırlık e-posta: talep no (formda uygulama ve konu), "Panelde aç".
//   Kişinin e-postası, adı ve mesajı uyarıya GİRMEZ. SUPPORT_NOTIFY_TO tanımlı değilse ya da @leikki.com.tr (ya da alt alan
//   adı) ise uyarı GİTMEZ: destek@ artık panele düşüyor, oraya giden uyarı yeni talep açardı (döngü). Eski varsayılan
//   (destek@) kalktı. Gönderim Resend (RESEND_API_KEY + MAIL_FROM; gönderen MAIL_FROM'un alan adında noreply@) ya da test
//   SMTP'si (SMTP_USER + SMTP_PASS). Başarısız uyarı talebi düşürmez (en çok 4 sn beklenir, yalnız hata kodu günlüğe yazılır).
//
// Destek kutusu (migrations/20261122100000_support_inbox.sql; sözleşme sozlesme/veritabani.md §39):
//   POST /support/inbound  Worker'ın email() işleyicisi (destek@leikki.com.tr → Cloudflare Email Routing → Worker). Başlık
//        x-moyo-forward-key = SUPPORT_FORWARD_KEY (sabit sürede; yoksa 401). Gövde JSON en çok 256 KB:
//        {from, fromName, subject, text, messageId, refs, attachments:[{name,size,type}], auto, auth}. RPC support_inbound_email
//        (service_role). Yeni konuşmada otomatik "alındı" yanıtı (Resend; Kimden SUPPORT_FROM ya da Leikki Destek
//        <destek@leikki.com.tr>; Auto-Submitted: auto-replied; In-Reply-To / References = gelen Message-ID) →
//        support_message_sent. Yanıt: 200 {ok:true, ref} · 200 {ok:false, error:"dropped"} (sınır: Worker başka yere iletmesin)
//        · 400 invalid · 401 unauthorized · 413 too_large · 503 server (Worker yeniden dener / yedek adrese iletir).
//   POST /support/reply  Panel; Authorization: Bearer <yöneticinin oturumu> + apikey. Gövde {request_id, body, close}.
//        admin_support_reply çağıranın oturumuyla (yetki SQL'de: destek rolü + iki adımlı giriş) → Resend (Kimden SUPPORT_FROM,
//        Reply-To destek@, düz metin + basit HTML, In-Reply-To yok) → support_message_sent. Yanıt 200 {ok:true, status}
//        · 400 invalid · 401/403 forbidden · 502/503 send_failed (talep "işlemde"ye döner). CORS yalnız panel adresleri
//        (ADMIN_PANEL_URL ve admin-panel.amy60946.workers.dev).
//   POST /support/export  /reply ile aynı gövde ve yetki; önce admin_approval_export (yalnız owner, onay kuyruğunda onaylanmış ve
//        henüz gönderilmemiş veri kopyası), sonra yanıt kopya dosyaları ekiyle gider. Kopya alınamazsa yanıt da yazılmaz ve gitmez.
//   Günlüğe yalnız hata kodu yazılır (adres, konu, gövde, ek adı yazılmaz).
// Yayın: Supabase → Edge Functions → support, "Verify JWT" KAPALI. Secret: LEGAL_PUBLIC_URL (zaten var), SUPPORT_FORWARD_KEY,
//   RESEND_API_KEY; isteğe bağlı ADMIN_PANEL_URL ("Panelde aç" ve CORS), SUPPORT_NOTIFY_TO (ekip uyarısı), SUPPORT_FROM.
// Testi index.test.ts (node --experimental-strip-types --test supabase/functions/support/*.test.ts); Deno.serve yalnız Deno'da.

export const APPS = ['parent', 'child', 'clinic', 'other'] as const;
export const TOPICS = ['account', 'subscription', 'bug', 'privacy', 'clinic', 'other'] as const;
export const EMAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
export const MIN_FILL_MS = 3000;

// CORS-BAŞ (aynı blok sekiz işlevde; supabase/functions/cors.test.ts karşılaştırır, birini değiştirirsen hepsini değiştir)
// CORS (ISO/IEC 27001 Ek A 8.26, 11 Aralık 2026): tarayıcıda yanıtı yalnız kendi adreslerimiz okuyabilir. Origin göndermeyen
// çağrılar (iOS uygulamaları, sunucular, GitHub, zamanlanmış işler) etkilenmez; yetki yine işlevin içinde denetlenir.
// Ek adres gerekirse secret CORS_EXTRA_ORIGINS (virgülle ayrılmış https:// kökleri). Yönetim paneli: ADMIN_PANEL_URL'nin kökü.
// Alan adı 28 Aralık 2026'da leikki.com.tr oldu; önceki alan adı da çalıştığı sürece listede kalır.
const UZMAN_ORIGINS = ['https://uzman.leikki.com.tr', 'https://uzman.moyoapp.com.tr'];
const SITE_ORIGINS = ['leikki.com.tr', 'moyoapp.com.tr'].flatMap((d) =>
  [`https://${d}`, `https://www.${d}`, `https://ebeveyn.${d}`, `https://uzman.${d}`]).concat('https://mercek.moyoapp.com.tr');
const PANEL_ORIGINS = ['https://admin-panel.amy60946.workers.dev'];
export function corsAllowList(kinds: string[], env: (k: string) => string): string[] {
  const out: string[] = [];
  if (kinds.includes('site')) out.push(...SITE_ORIGINS);
  if (kinds.includes('uzman')) out.push(...UZMAN_ORIGINS);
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

const CORS = {
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' } });

export const MESSAGES: Record<string, [number, string]> = {
  invalid: [400, 'Bilgiler eksik ya da hatalı: geçerli bir e-posta ve en az 10 karakterlik bir mesaj yazın.'],
  adult: [400, 'Bu form yetişkinler içindir; "18 yaşından büyüğüm" kutusunu işaretleyin. Çocuğunuz adına siz yazabilirsiniz.'],
  too_many: [429, 'Bu e-posta adresinden bugün yeterince talep aldık; yanıtımızı bekleyin, yarın yeniden deneyin ya da destek@leikki.com.tr adresine yazın.'],
  too_many_source: [429, 'Bu bağlantıdan kısa sürede çok fazla talep geldi; bir süre sonra yeniden deneyin ya da destek@leikki.com.tr adresine yazın.'],
  busy: [503, 'Şu an çok fazla talep var; birkaç dakika sonra yeniden deneyin ya da destek@leikki.com.tr adresine yazın.'],
  server: [503, 'Talep kaydedilemedi; biraz sonra yeniden deneyin.'],
};

export const MAX_BODY = 20000;

// Sabit sürede karşılaştırma (anahtar zamanlamadan tahmin edilemesin)
export function same(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return diff === 0;
}

// Adresi gerçek ayrıştırıcıyla denetler ve tek biçime getirir; adres değilse null.
// IPv4 (her bölüm 0–255, baştaki sıfır yok) olduğu gibi; IPv6 URL ayrıştırıcısıyla kısaltılmış küçük harf biçime;
// IPv4'e eşlenmiş IPv6 (::ffff:a.b.c.d) IPv4'e çevrilir (yoksa bütün bu adresler SQL'de tek /64 kovasına düşerdi).
const V4 = /^(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(\.(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)){3}$/;
export function normIp(s: string): string | null {
  const v = (s ?? '').trim();
  if (!v || v.length > 45) return null;
  if (V4.test(v)) return v;
  if (!v.includes(':') || !/^[0-9A-Fa-f:.]+$/.test(v)) return null;
  let host: string;
  try { host = new URL(`http://[${v}]/`).hostname.slice(1, -1); } catch { return null; }
  const m = /^::ffff:([0-9a-f]{1,4}):([0-9a-f]{1,4})$/.exec(host);
  if (m) {
    const hi = parseInt(m[1], 16), lo = parseInt(m[2], 16);
    return `${hi >> 8}.${hi & 255}.${lo >> 8}.${lo & 255}`;
  }
  return host;
}

// Talebin kaynağı: anahtar eşleşirse Worker'ın ilettiği adres; yoksa işlevin kendi gördüğü adres (geçersizse 'unknown',
// SQL'de tek ortak kova); anahtar tanımlı değilse null (kaynaksız kova). Anahtarsız gelen istek hangi başlığı taşırsa taşısın
// (ör. `cf-worker`: her Cloudflare Worker'ının alt isteğinde vardır) kaynaksız yola düşmez.
// Worker'ın paylaşılan anahtarı (SUPPORT_FORWARD_KEY) sabit sürede eşleşiyor mu; 16 karakterden kısa anahtar hiç eşleşmez
export function forwardKeyOk(req: Request, env: (k: string) => string): boolean {
  const key = env('SUPPORT_FORWARD_KEY');
  const given = req.headers.get('x-moyo-forward-key');
  return !!key && key.length >= 16 && given !== null && same(key, given);
}

export function sourceOf(req: Request, env: (k: string) => string): string | null {
  if (!env('SUPPORT_FORWARD_KEY')) return null;
  const fwd = normIp(req.headers.get('x-moyo-client-ip') ?? '');
  if (forwardKeyOk(req, env) && fwd) return fwd;
  const own = normIp((req.headers.get('cf-connecting-ip') ?? req.headers.get('x-real-ip')
               ?? (req.headers.get('x-forwarded-for') ?? '').split(',')[0]).trim());
  return own ?? 'unknown';
}

// Gövdeyi en çok max karakter okur; aşarsa null (Content-Length olmasa da)
export async function readLimited(req: Request, max = MAX_BODY): Promise<string | null> {
  if (Number(req.headers.get('content-length') ?? 0) > max * 4) return null;
  if (!req.body) return '';
  const reader = req.body.getReader();
  const dec = new TextDecoder();
  let text = '';
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      text += dec.decode(value, { stream: true });
      if (text.length > max) { await reader.cancel().catch(() => {}); return null; }
    }
  } catch {
    return '';
  }
  text += dec.decode();
  return text.length > max ? null : text;
}

export type Input = { app: string; topic: string; email: string; name: string; message: string; adult: boolean; website: string; elapsed_ms: number | null };

export function clean(body: any): Input {
  const s = (v: unknown, max: number) => (typeof v === 'string' ? v.trim().slice(0, max) : '');
  const n = Number(body?.elapsed_ms);
  return {
    app: s(body?.app, 20), topic: s(body?.topic, 20), email: s(body?.email, 254), name: s(body?.name, 80),
    message: s(body?.message, 3000), adult: body?.adult === true || body?.adult === '1',
    website: s(body?.website, 200), elapsed_ms: Number.isFinite(n) ? n : null,
  };
}

// Kayda gitmeden reddedilecek mi: 'bot' (sessizce yok say), 'invalid' ya da null (geçerli)
export function precheck(x: Input): 'bot' | 'invalid' | 'adult' | null {
  if (x.website) return 'bot';
  if (x.elapsed_ms !== null && x.elapsed_ms < MIN_FILL_MS) return 'bot';
  if (!(APPS as readonly string[]).includes(x.app) || !(TOPICS as readonly string[]).includes(x.topic)) return 'invalid';
  if (!EMAIL.test(x.email) || x.email.length < 6 || x.message.length < 10) return 'invalid';
  if (!x.adult) return 'adult';
  return null;
}

export function supportPage(publicUrl: string): string | null {
  const base = publicUrl.replace(/\/+$/, '').replace(/\/yasal$/, '');
  return base ? `${base}/destek` : null;
}

export const APP_LABELS: Record<string, string> = { parent: 'Leikki', child: 'Leikki Oyun', clinic: 'Leikki Uzman', other: 'Diğer' };
export const TOPIC_LABELS: Record<string, string> = {
  account: 'Hesap ve giriş', subscription: 'Abonelik ve ödeme', bug: 'Hata', privacy: 'Kişisel veriler (KVKK)',
  clinic: 'Klinik ve ekip', other: 'Diğer',
};
export const OWN_DOMAINS = ['leikki.com.tr', 'moyoapp.com.tr'];   // ikincisi önceki alan adı; ona gelen ileti de aynı kutuya düşer
export const SUPPORT_ADDRESS = 'destek@leikki.com.tr';

// Adres bizim alan adımızda (ya da alt alan adında) mı: oraya otomatik yanıt ve ekip uyarısı gitmez (döngü)
export function isOwnDomain(addr: string): boolean {
  const d = (addr ?? '').trim().toLowerCase().replace(/\.+$/, '').split('@').pop() ?? '';
  return OWN_DOMAINS.some((o) => d === o || d.endsWith('.' + o));
}

// Ekip uyarısının adresi: SUPPORT_NOTIFY_TO tek ve geçerli bir adresse ve bizim alan adımızda değilse; yoksa uyarı gitmez
export function notifyTarget(env: (k: string) => string): string | null {
  const v = (env('SUPPORT_NOTIFY_TO') ?? '').trim().toLowerCase();
  if (!v || v.length > 254 || /[,;<>"\s]/.test(v) || !EMAIL.test(v) || isOwnDomain(v)) return null;
  return v;
}

// Ekibe giden bildirim: yalnız talep no, uygulama, konu ve panel bağlantısı (e-posta, ad, mesaj yok).
const esc = (t: string) => t.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]!);

// Uyarının gövdesi: tek satır + panel bağlantısı (yalnız https adresi; yoksa "Yönetim paneli › Destek")
function noticeOf(line: string, panelUrl: string) {
  const base = (panelUrl ?? '').trim().replace(/\/+$/, '');
  const link = /^https:\/\/[^\s"'<>]+$/.test(base) ? `${base}/#/destek` : '';
  return {
    subject: line,
    text: link ? `${line}\nPanelde aç: ${link}` : `${line}\nYönetim paneli › Destek`,
    html: `<p>${esc(line)}</p><p>${link ? `<a href="${esc(link)}">Panelde aç</a>` : 'Yönetim paneli › Destek'}</p>`,
  };
}

export function teamNotice(ref: string, x: Pick<Input, 'app' | 'topic'>, panelUrl: string) {
  const app = APP_LABELS[x.app] ?? 'Diğer', topic = TOPIC_LABELS[x.topic] ?? 'Diğer';
  return noticeOf(`Yeni destek talebi ${ref} · ${app} · ${topic}`, panelUrl);
}

// E-postayla gelen talebin uyarısı: yalnız numara (konu satırı, gönderen ve gövde yok)
export function inboxNotice(ref: string, kind: 'new' | 'reopened', panelUrl: string) {
  return noticeOf(kind === 'reopened' ? `Destek talebine yeni ileti ${ref}` : `Yeni destek talebi ${ref}`, panelUrl);
}

export async function handle(req: Request, env: (k: string) => string,
                             create: (x: Input, source: string | null) => Promise<{ ref?: string; error?: string } | null>,
                             notify?: (ref: string, x: Input) => Promise<void>): Promise<Response> {
  if (req.method === 'OPTIONS') return new Response(null, { headers: CORS });
  if (req.method === 'GET' || req.method === 'HEAD') {
    const to = supportPage(env('LEGAL_PUBLIC_URL'));
    if (!to) return new Response('Destek sayfası adresi tanımlı değil', { status: 404, headers: CORS });
    return new Response(null, { status: 302, headers: { ...CORS, Location: to, 'Cache-Control': 'public, max-age=300' } });
  }
  if (req.method !== 'POST') return new Response('method', { status: 405, headers: CORS });
  const text = await readLimited(req);
  if (text === null) return json({ error: MESSAGES.invalid[1] }, 413);
  let body: any = null;
  try { body = JSON.parse(text); } catch { body = null; }
  const x = clean(body);
  const pre = precheck(x);
  if (pre === 'bot') return json({ ok: true });
  if (pre) return json({ error: MESSAGES[pre][1] }, MESSAGES[pre][0]);
  let r: { ref?: string; error?: string } | null = null;
  try { r = await create(x, sourceOf(req, env)); } catch { r = null; }
  if (r?.ref) {
    if (notify) {
      let timer: ReturnType<typeof setTimeout> | undefined;
      const limit = new Promise<void>((done) => { timer = setTimeout(done, 4000); });
      await Promise.race([notify(r.ref, x).catch(() => {}), limit]);
      clearTimeout(timer);
    }
    return json({ ok: true, ref: r.ref });
  }
  const [status, msg] = MESSAGES[r?.error ?? 'server'] ?? MESSAGES.server;
  return json({ error: msg }, status);
}

// =====================================================================================================================
// Destek kutusu: gelen e-posta ve panelden yanıt
// =====================================================================================================================
export type Route = 'form' | 'inbound' | 'reply' | 'export' | null;

// Yol: …/support → form (GET yönlendirme, POST form), …/support/inbound, …/support/reply, …/support/export; başka alt yol yok (404)
export function routeOf(url: string): Route {
  let path = '/';
  try { path = new URL(url).pathname; } catch { return null; }
  const seg = path.split('/').filter(Boolean);
  const last = seg[seg.length - 1];
  if (last === 'inbound' || last === 'reply' || last === 'export') return last;
  if (!last || last === 'support') return 'form';
  return null;
}

export const INBOUND_MAX_BYTES = 256 * 1024;
export const REPLY_MAX_BYTES = 128 * 1024;
export const BODY_MAX = 20000;

// Gövdeyi en çok max BAYT okur; aşarsa null (Content-Length olmasa da akış kesilir)
export async function readBytes(req: Request, max: number): Promise<string | null> {
  if (Number(req.headers.get('content-length') ?? 0) > max) return null;
  if (!req.body) return '';
  const reader = req.body.getReader();
  const parts: Uint8Array[] = [];
  let n = 0;
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      n += value.byteLength;
      if (n > max) { await reader.cancel().catch(() => {}); return null; }
      parts.push(value);
    }
  } catch {
    return '';
  }
  const all = new Uint8Array(n);
  let at = 0;
  for (const p of parts) { all.set(p, at); at += p.byteLength; }
  return new TextDecoder().decode(all);
}

// Metin alanı: NUL ve eşsiz vekil karakterler atılır (veritabanı reddederdi), en çok max karakter
const LONE = /[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/g;
const txt = (v: unknown, max: number) =>
  typeof v === 'string' ? v.replace(/\u0000/g, '').slice(0, max).replace(LONE, '\uFFFD') : '';
// Tek satır (ad, konu): denetim karakterleri ve satır ayırıcılar boşluk, boşluklar tekleşir
export const oneLine = (v: unknown, max: number) =>
  [...txt(v, max * 2).replace(/[\u0000-\u001f\u007f\u2028\u2029\ufeff]/g, ' ').replace(/\s+/g, ' ').trim()].slice(0, max).join('').trim();

export type Attachment = { name: string; size: number | null; type: string };
export type InboundInput = {
  from: string; fromName: string; subject: string; text: string; messageId: string; refs: string;
  attachments: Attachment[]; auto: boolean; auth: 'pass' | 'fail' | 'none';
};

// Worker'ın gönderdiği iletiyi denetler; gönderen geçerli bir adres değilse null. Ekte yalnız ad, boyut, tür (içerik yok).
export function cleanInbound(b: any): InboundInput | null {
  if (!b || typeof b !== 'object' || Array.isArray(b)) return null;
  let from = txt(b.from, 400).trim();
  const inner = /<([^<>\s]+@[^<>\s]+)>/.exec(from);
  if (inner) from = inner[1];
  from = from.toLowerCase();
  if (from.length < 6 || from.length > 254 || !EMAIL.test(from)) return null;
  const attachments: Attachment[] = (Array.isArray(b.attachments) ? b.attachments : [])
    .filter((a: unknown) => !!a && typeof a === 'object' && !Array.isArray(a)).slice(0, 20)
    .map((a: any) => ({
      name: oneLine(a.name, 200),
      size: typeof a.size === 'number' && Number.isFinite(a.size) && a.size >= 0 ? Math.floor(a.size) : null,
      type: oneLine(a.type, 100).toLowerCase(),
    }));
  const auth = b.auth === 'pass' || b.auth === 'fail' ? b.auth : 'none';
  return {
    from, fromName: oneLine(b.fromName, 80), subject: oneLine(b.subject, 998), text: txt(b.text, BODY_MAX),
    messageId: oneLine(b.messageId, 500), refs: oneLine(b.refs, 8000), attachments, auto: b.auto === true, auth,
  };
}

// Yanıt konusu (SQL'deki support_reply_subject ile aynı kural): "Re: <konu ya da Destek talebiniz> [D-XXXXXX]";
// konudaki bütün [D-…] numaraları ve baştaki Re: / Ynt: / Fwd: / İlt: / AW: / SV: önekleri atılır; numara bir kez; ≤ 200.
const PREFIX = /^(re|ynt|yan[ıi]t|fwd?|[iİı]lt|aw|wg|sv|vs|antw|tr)\s*(\[[0-9]+\])?\s*:/i;
export function replySubject(subject: string | null | undefined, ref: string): string {
  let s = oneLine(subject ?? '', 998).replace(/\[\s*[Dd]-[A-Za-z0-9]{6}\s*\]/g, ' ').replace(/\s+/g, ' ').trim();
  while (PREFIX.test(s)) s = s.slice(s.indexOf(':') + 1).trim();
  if (!s) s = 'Destek talebiniz';
  return `Re: ${[...s].slice(0, 180).join('').trim()} [${ref}]`;
}

// Otomatik "alındı" yanıtının metni (SQL'deki support_ack_body ile aynı; RPC'nin ack_body'si önceliklidir)
export function ackBody(ref: string): string {
  return ['Merhaba,', '', `İletinizi aldık. Talep numaranız: ${ref}. En kısa sürede bu adresten yanıt vereceğiz.`, '',
    'Yanıtlarken konu satırındaki numarayı silmeyin; böylece yazışmanız aynı talepte kalır. Lütfen e-postayla şifre ya da kart bilgisi göndermeyin.',
    '', 'Bu e-posta otomatik gönderildi.', '', 'Leikki Destek'].join('\n');
}

// Düz metinden basit HTML (kaçışlı; bağlantı ve biçim yok)
export function textToHtml(text: string): string {
  const paras = text.replace(/\r\n?/g, '\n').split(/\n{2,}/).map((p) => mkP(esc(p).replace(/\n/g, '<br>')));
  return mkShell({ brand: MK_MOYO, label: 'Leikki Destek', title: 'Leikki Destek', pre: esc(oneLine(text, 140)), body: paras.join(''),
                   foot: `Bu e-postayı ${SUPPORT_ADDRESS} adresine yazdığınız için aldınız. Yanıtınız doğrudan destek ekibimize gelir.` });
}

// MARKA-BAŞ (tek kaynak supabase/functions/_marka/marka.ts; başka dosyada elle değiştirme: node tools/eposta/uret.mjs)
// E-posta kalıbı: Leikki ve Leikki Uzman aynı iskelet, marka simgesi + adı üstte. Simge kendi sitemizdeki sabit PNG'dir (SVG'yi
// Gmail göstermez); adreste kişiye özel bir şey yoktur, açılma izlenmez. Görsel kapalıysa marka adı yazı olarak yine görünür.
// Renkler uygulamalardaki açık / koyu paletle aynı (parent-app ve clinic-app src/theme.ts). HTML yorumu kullanılmaz: Supabase
// Auth şablon motoru (Go html/template) yorumları siler.
export type MkBrand = { name: string; icon: string; tint: string; accent: string; site: string; siteName: string };
export const MK_MOYO: MkBrand = {
  name: 'Leikki', icon: 'https://leikki.com.tr/img/apple-touch-icon.png', tint: '#EEF0FF', accent: '#4C57D9',
  site: 'https://leikki.com.tr', siteName: 'leikki.com.tr',
};
export const MK_MERCEK: MkBrand = {
  name: 'Leikki Uzman', icon: 'https://leikki.com.tr/uzman/assets/icon.png', tint: '#F4F4F6', accent: '#171717',
  site: 'https://leikki.com.tr/uzman', siteName: 'leikki.com.tr/uzman',
};
export const MK_SUPPORT_URL = 'https://leikki.com.tr/destek';
export const MK_PRIVACY_URL = 'https://leikki.com.tr/yasal/gizlilik';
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

// Kimden: SUPPORT_FROM ("Ad <adres>" ya da yalnız adres) geçerliyse o, yoksa Leikki Destek <destek@leikki.com.tr>
export function fromAddress(env: (k: string) => string): string {
  const v = (env('SUPPORT_FROM') ?? '').trim();
  const named = /^([^<>"\r\n,;]{1,80})<([^<>\s@]+@[^<>\s@]+\.[^<>\s@]+)>$/.exec(v);
  if (named) return `${named[1].trim()} <${named[2]}>`;
  if (v && v.length <= 254 && EMAIL.test(v) && !/[<>",;\s]/.test(v)) return v;
  return `Leikki Destek <${SUPPORT_ADDRESS}>`;
}

// Message-ID başlığı: "<id>"; boşluk, köşeli ayraç ya da satır sonu içeren değer kullanılmaz
export function messageIdHeader(id: string): string | null {
  const v = (id ?? '').trim().replace(/^<|>$/g, '');
  return v && v.length <= 500 && /^[^\s<>()"]+$/.test(v) ? `<${v}>` : null;
}

export type Mail = { from: string; to: string; replyTo?: string; subject: string; text: string; html: string; headers?: Record<string, string>; attachments?: Attachment[] };
export type Attachment = { filename: string; content: string };   // content: base64

export function ackMail(x: { ref: string; subject: string; body?: string | null; messageId: string; to: string }, env: (k: string) => string): Mail {
  const text = x.body && x.body.trim() ? x.body : ackBody(x.ref);
  const mid = x.messageId.endsWith('@no-message-id.invalid>') ? null : messageIdHeader(x.messageId);   // Worker'ın verdiği yedek kimlik başlığa girmez
  return {
    from: fromAddress(env), to: x.to, replyTo: SUPPORT_ADDRESS, subject: replySubject(x.subject, x.ref), text, html: textToHtml(text),
    headers: { 'Auto-Submitted': 'auto-replied', 'X-Auto-Response-Suppress': 'All', ...(mid ? { 'In-Reply-To': mid, References: mid } : {}) },
  };
}

export type ReplyData = { message_id: string; to: string; subject: string; ref: string; body: string; name: string | null; already?: boolean; status?: string };

// Panelden yanıt: alıcı (ad varsa "Ad" <adres>), konu (SQL'den), gövde + numara satırı; Reply-To destek@; In-Reply-To yok
export function replyMail(d: ReplyData, env: (k: string) => string): Mail {
  const name = oneLine(d.name ?? '', 80).replace(/[<>"\\,;]/g, '').trim();
  const ref = /^D-[A-Z0-9]{6}$/.test(d.ref) ? d.ref : '';
  const text = `${d.body}${ref ? `\n\nTalep numaranız ${ref}. Yanıtlarken konu satırındaki numarayı silmeyin.` : ''}`;
  return {
    from: fromAddress(env), to: name ? `"${name}" <${d.to}>` : d.to, replyTo: SUPPORT_ADDRESS,
    subject: oneLine(d.subject, 200) || replySubject(null, ref), text, html: textToHtml(text),
  };
}

// Veri kopyası: okunabilir sayfa (HTML) ve aynı verinin makine biçimi (JSON). Sınırı aşarsa null.
export const COPY_MAX_BYTES = 20 * 1024 * 1024;
const copyLabel = (k: string) => { const t = k.replace(/_/g, ' '); return t.charAt(0).toLocaleUpperCase('tr') + t.slice(1); };
function copyValue(v: unknown): string {
  if (v === null || v === undefined || v === '') return '–';
  if (typeof v === 'boolean') return v ? 'Evet' : 'Hayır';
  if (Array.isArray(v)) return v.length ? v.map((x) => `<div class="k">${copyValue(x)}</div>`).join('') : 'Kayıt yok';
  if (typeof v === 'object') {
    return `<table>${Object.entries(v).map(([k, x]) => `<tr><th>${esc(copyLabel(k))}</th><td>${copyValue(x)}</td></tr>`).join('')}</table>`;
  }
  const t = String(v);
  if (/^\d{4}-\d\d-\d\dT\d\d:\d\d/.test(t) && !Number.isNaN(Date.parse(t))) {
    return esc(new Date(t).toLocaleString('tr-TR', { timeZone: 'Europe/Istanbul', dateStyle: 'medium', timeStyle: 'short' }));
  }
  return esc(t).replace(/\n/g, '<br>');
}
export function copyFiles(data: unknown): Attachment[] | null {
  if (!data || typeof data !== 'object' || Array.isArray(data)) return null;
  const html = `<!doctype html><html lang="tr"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">`
    + `<title>Leikki veri kopyası</title><style>body{font:15px/1.5 system-ui,sans-serif;max-width:900px;margin:24px auto;padding:0 16px;color:#222}`
    + `table{border-collapse:collapse;width:100%}th,td{border:1px solid #ddd;padding:6px 8px;text-align:left;vertical-align:top;overflow-wrap:anywhere}`
    + `th{width:30%;background:#f6f6f4;font-weight:600}.k{margin:0 0 8px}</style><h1>Leikki veri kopyası</h1>`
    + Object.entries(data).map(([k, v]) => `<h2>${esc(copyLabel(k))}</h2>${copyValue(v)}`).join('') + '</html>';
  const files: [string, string][] = [['leikki-veri-kopyasi.html', html], ['leikki-veri-kopyasi.json', JSON.stringify(data, null, 2)]];
  const out: Attachment[] = [];
  let size = 0;
  for (const [filename, text] of files) {
    const bytes = new TextEncoder().encode(text);
    size += bytes.length;
    if (size > COPY_MAX_BYTES) return null;
    let bin = '';
    for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
    out.push({ filename, content: btoa(bin) });
  }
  return out;
}

// CORS: yalnız yönetim paneli adresleri (ADMIN_PANEL_URL'nin kökü ve workers.dev paneli)
export const PANEL_WORKERS_DEV = 'https://admin-panel.amy60946.workers.dev';
export function panelOrigins(env: (k: string) => string): string[] {
  const out = [PANEL_WORKERS_DEV];
  try {
    const u = new URL((env('ADMIN_PANEL_URL') ?? '').trim());
    if (u.protocol === 'https:') out.push(u.origin);
  } catch { /* tanımlı değil */ }
  return out;
}
// İstek kaynağına göre CORS başlıkları; kaynak (Origin) varsa ve panel değilse null
export function replyCors(origin: string | null, env: (k: string) => string): Record<string, string> | null {
  const base = { 'Access-Control-Allow-Methods': 'POST, OPTIONS', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
                 'Access-Control-Max-Age': '600', Vary: 'Origin' };
  if (origin === null) return base;
  return panelOrigins(env).includes(origin) ? { ...base, 'Access-Control-Allow-Origin': origin } : null;
}

const res = (body: unknown, status: number, headers: Record<string, string> = {}) =>
  new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' } });

// Gönderim hatasının kısa kodu (günlüğe ve support_message_sent'e; adres ya da içerik yok)
export function errCode(e: unknown): string {
  const x = e as { name?: string; code?: string; message?: string };
  if (x?.name === 'TimeoutError' || x?.name === 'AbortError') return 'timeout';
  const m = /^resend (\d{3})$/.exec(String(x?.message ?? ''));
  if (m) return `resend_${m[1]}`;
  if (x?.message === 'not_configured') return 'not_configured';
  return typeof x?.code === 'string' && /^[A-Z0-9_]{2,40}$/.test(x.code) ? x.code : 'error';
}

export type InboundResult = {
  ok: boolean; error?: string; duplicate?: boolean; ref?: string; request_id?: string; new?: boolean; reopened?: boolean;
  ack?: boolean; ack_message_id?: string | null; ack_body?: string | null; notify?: boolean;
};
export type ReplyInput = { request_id: string; body: string; close: boolean; op?: string | null };   // op: yeniden denemede aynı kalan işlem kimliği
export type Deps = {
  create: (x: Input, source: string | null) => Promise<{ ref?: string; error?: string } | null>;
  notify?: (ref: string, x: Input) => Promise<void>;
  inbound: (x: InboundInput) => Promise<InboundResult | null>;
  reply: (jwt: string, apikey: string, x: ReplyInput) => Promise<{ data?: ReplyData | null; error?: { code?: string } | null }>;
  copy: (jwt: string, apikey: string, requestId: string) => Promise<{ data?: unknown; error?: { code?: string } | null }>;   // onaylanmış veri kopyası
  sent: (id: string, ok: boolean, error: string | null) => Promise<void>;
  sendMail: (m: Mail, idempotencyKey: string) => Promise<void>;   // Resend; hata fırlatır
  sendNotice?: (to: string, m: { subject: string; text: string; html: string }) => Promise<void>;
  mailReady: () => boolean;                                        // RESEND_API_KEY var mı
};

const within = <T>(p: Promise<T>, ms: number) => {
  let timer: ReturnType<typeof setTimeout> | undefined;
  const limit = new Promise<void>((done) => { timer = setTimeout(done, ms); });
  return Promise.race([p.then(() => {}, () => {}), limit]).finally(() => clearTimeout(timer));
};

// Gönder ve sonucu yaz (sonuç yazılamasa da hata yukarı çıkmaz)
async function sendAndRecord(deps: Deps, id: string, m: Mail): Promise<boolean> {
  let ok = false, code: string | null = null;
  if (!deps.mailReady()) code = 'not_configured';
  else {
    try { await deps.sendMail(m, `support-${id}`); ok = true; } catch (e) { code = errCode(e); }
  }
  try { await deps.sent(id, ok, code); } catch { /* sağlık denetimi bekleyen iletiyi gösterir */ }
  return ok;
}

export async function handleInbound(req: Request, env: (k: string) => string, deps: Deps): Promise<Response> {
  if (req.method !== 'POST') return res({ ok: false, error: 'method' }, 405);
  if (!forwardKeyOk(req, env)) return res({ ok: false, error: 'unauthorized' }, 401);
  const text = await readBytes(req, INBOUND_MAX_BYTES);
  if (text === null) return res({ ok: false, error: 'too_large' }, 413);
  let body: unknown = null;
  try { body = JSON.parse(text); } catch { body = null; }
  const x = cleanInbound(body);
  if (!x) return res({ ok: false, error: 'invalid' }, 400);
  let r: InboundResult | null = null;
  try { r = await deps.inbound(x); } catch { r = null; }
  if (!r) return res({ ok: false, error: 'server' }, 503);
  if (!r.ok) {
    if (r.error === 'dropped') return res({ ok: false, error: 'dropped' }, 200);
    return r.error === 'invalid' ? res({ ok: false, error: 'invalid' }, 400) : res({ ok: false, error: 'server' }, 503);
  }
  // Yinelenen teslim: ilk seferde gönderilemeden kalan "talebiniz alındı" varsa aynı kimlikle tamamlanır, ekip uyarısı gitmez
  if (!r.ref || (r.duplicate && !r.ack)) return res({ ok: true, ref: r.ref ?? null }, 200);
  const jobs: Promise<unknown>[] = [];
  if (r.ack && r.ack_message_id) {
    if (isOwnDomain(x.from) || x.auto) {
      jobs.push(deps.sent(r.ack_message_id, false, 'skipped').catch(() => {}));
    } else {
      jobs.push(sendAndRecord(deps, r.ack_message_id,
        ackMail({ ref: r.ref, subject: x.subject, body: r.ack_body, messageId: x.messageId, to: x.from }, env)));
    }
  }
  const to = r.notify ? notifyTarget(env) : null;
  if (to && deps.sendNotice) jobs.push(deps.sendNotice(to, inboxNotice(r.ref, r.reopened ? 'reopened' : 'new', env('ADMIN_PANEL_URL'))));
  await Promise.all(jobs.map((j) => within(j, 12000)));
  return res({ ok: true, ref: r.ref }, 200);
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export function cleanReply(b: any): ReplyInput | null {
  if (!b || typeof b !== 'object' || typeof b.request_id !== 'string' || !UUID.test(b.request_id) || typeof b.body !== 'string') return null;
  const body = txt(b.body, BODY_MAX + 1).trim();
  if (!body || body.length > BODY_MAX) return null;
  if (b.op !== undefined && b.op !== null && (typeof b.op !== 'string' || !UUID.test(b.op))) return null;
  return { request_id: b.request_id.toLowerCase(), body, close: b.close === true, ...(b.op ? { op: b.op.toLowerCase() } : {}) };
}

export async function handleReply(req: Request, env: (k: string) => string, deps: Deps, withCopy = false): Promise<Response> {
  const cors = replyCors(req.headers.get('origin'), env);
  if (!cors) return res({ ok: false, error: 'forbidden' }, 403, { Vary: 'Origin' });
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
  if (req.method !== 'POST') return res({ ok: false, error: 'invalid' }, 405, cors);
  const jwt = (req.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '').trim();
  if (!jwt || jwt === (req.headers.get('authorization') ?? '').trim()) return res({ ok: false, error: 'forbidden' }, 401, cors);
  const text = await readBytes(req, REPLY_MAX_BYTES);
  if (text === null) return res({ ok: false, error: 'invalid' }, 413, cors);
  let body: unknown = null;
  try { body = JSON.parse(text); } catch { body = null; }
  const x = cleanReply(body);
  if (!x) return res({ ok: false, error: 'invalid' }, 400, cors);
  const apikey = env('SUPABASE_ANON_KEY') || (req.headers.get('apikey') ?? '');
  const refused = (e: { code?: string }) => {
    const code = e.code ?? '';
    const denied = code === '42501' || /^PGRST30\d$/.test(code);
    return res({ ok: false, error: denied ? 'forbidden' : 'invalid' }, denied ? 403 : 400, cors);
  };
  let files: Attachment[] | null = null;
  if (withCopy) {   // kopya hazır değilse yanıt yazılmaz
    let c: { data?: unknown; error?: { code?: string } | null };
    try { c = await deps.copy(jwt, apikey, x.request_id); } catch { return res({ ok: false, error: 'copy_failed' }, 503, cors); }
    if (c.error) return refused(c.error);
    // İşlem kimliği onay kararınındır: aynı kopya iki kez istenirse tek ileti olur
    const { _op, ...copy } = (c.data && typeof c.data === 'object' && !Array.isArray(c.data) ? c.data : {}) as Record<string, unknown>;
    x.op = typeof _op === 'string' && UUID.test(_op) ? _op : null;
    files = Object.keys(copy).length ? copyFiles(copy) : null;
    if (!files) return res({ ok: false, error: 'copy_failed' }, 422, cors);
  }
  let r: { data?: ReplyData | null; error?: { code?: string } | null };
  // İstisnada kaydın yazılıp yazılmadığı bilinmez: 'unknown' (panel yazılan metni silmez)
  try { r = await deps.reply(jwt, apikey, x); } catch { return res({ ok: false, error: 'unknown' }, 503, cors); }
  if (r.error) return refused(r.error);
  const d = r.data;
  if (!d || typeof d.message_id !== 'string' || typeof d.to !== 'string' || !EMAIL.test(d.to)) {
    return res({ ok: false, error: 'invalid' }, 400, cors);
  }
  if (d.already) return res({ ok: true, status: d.status ?? (x.close ? 'closed' : 'answered') }, 200, cors);   // önceki deneme gitmiş; talebin gerçek durumu
  const ok = await sendAndRecord(deps, d.message_id, { ...replyMail(d, env), ...(files ? { attachments: files } : {}) });
  return ok ? res({ ok: true, status: x.close ? 'closed' : 'answered' }, 200, cors)
            : res({ ok: false, error: 'send_failed', status: 'in_progress' }, 502, cors);
}

// Yönlendirici: form (GET / POST), /inbound, /reply; başka yol 404
export async function serve(req: Request, env: (k: string) => string, deps: Deps): Promise<Response> {
  const route = routeOf(req.url);
  if (route === 'inbound') return handleInbound(req, env, deps);
  if (route === 'reply' || route === 'export') return handleReply(req, env, deps, route === 'export');   // yalnız panel (replyCors)
  if (route === 'form') return withCors(req, handle(req, env, deps.create, deps.notify), corsAllowList(['site', 'panel'], env));
  return new Response('Bulunamadı', { status: 404, headers: { 'Cache-Control': 'no-store' } });
}

// Canlı: Resend (alan adı doğrulanmış; 10 sn'de kesilir). Yalnız durum kodu hata olarak çıkar.
async function sendResend(key: string, m: Mail, idem?: string) {
  const r = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json', ...(idem ? { 'Idempotency-Key': idem } : {}) },
    body: JSON.stringify({ from: m.from, to: [m.to], subject: m.subject, text: m.text, html: m.html,
                           ...(m.replyTo ? { reply_to: m.replyTo } : {}), ...(m.headers ? { headers: m.headers } : {}), ...(m.attachments ? { attachments: m.attachments } : {}) }),
    signal: AbortSignal.timeout(m.attachments ? 30000 : 10000),
  });
  // Aynı anahtarla farklı içerik: önceki deneme Resend'e ulaşmış demektir, ikinci e-posta gitmez
  if (r.status === 409 && idem && (await r.json().catch(() => null))?.name === 'invalid_idempotent_request') return;
  if (!r.ok) throw new Error(`resend ${r.status}`);
}

if (typeof Deno !== 'undefined') {
  const env = (k: string) => Deno!.env.get(k) ?? '';
  const service = async () => {
    const { createClient } = await import('jsr:@supabase/supabase-js@2');
    return createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } });
  };
  // Ekip uyarısı: Resend (noreply@<MAIL_FROM alan adı>) ya da test SMTP'si; hiçbiri yoksa gönderilmez
  const sendNotice = async (to: string, m: { subject: string; text: string; html: string }) => {
    try {
      if (env('RESEND_API_KEY') && env('MAIL_FROM')) {
        const from = `noreply@${env('MAIL_FROM').split('@')[1]}`;
        await sendResend(env('RESEND_API_KEY'), { from: `Leikki Destek <${from}>`, to, subject: m.subject, text: m.text, html: m.html });
      } else if (env('SMTP_USER') && env('SMTP_PASS')) {
        const nodemailer = (await import('npm:nodemailer@7.0.9')).default;
        const port = Number(env('SMTP_PORT') || 465);
        const t = nodemailer.createTransport({ host: env('SMTP_HOST') || 'smtp.gmail.com', port, secure: port === 465,
                                               auth: { user: env('SMTP_USER'), pass: env('SMTP_PASS') } });
        await t.sendMail({ from: { name: 'Leikki Destek', address: env('SMTP_USER') }, to, subject: m.subject, text: m.text, html: m.html });
      }
    } catch (e) {
      console.error('support notify', errCode(e));
    }
  };
  Deno.serve((req) => serve(req, env, {
    create: async (x, source) => {
      const db = await service();
      const { data, error } = await db.rpc('support_request_create',
        { p_app: x.app, p_topic: x.topic, p_email: x.email, p_name: x.name, p_message: x.message, p_source: source });
      if (error) { console.error('support_request_create', error.code); return null; }
      return data as { ref?: string; error?: string };
    },
    notify: async (ref, x) => {
      const to = notifyTarget(env);
      if (to) await sendNotice(to, teamNotice(ref, x, env('ADMIN_PANEL_URL')));
    },
    inbound: async (x) => {
      const db = await service();
      const { data, error } = await db.rpc('support_inbound_email', {
        p_from: x.from, p_from_name: x.fromName, p_subject: x.subject, p_body: x.text, p_message_id: x.messageId || null,
        p_refs: x.refs, p_attachments: x.attachments, p_auto: x.auto, p_auth: x.auth });
      if (error) { console.error('support_inbound_email', error.code); return null; }
      return data as InboundResult;
    },
    reply: async (jwt, apikey, x) => {
      const { createClient } = await import('jsr:@supabase/supabase-js@2');
      const db = createClient(env('SUPABASE_URL'), apikey, {
        global: { headers: { Authorization: `Bearer ${jwt}` } }, auth: { persistSession: false, autoRefreshToken: false } });
      const { data, error } = await db.rpc('admin_support_reply', { p_id: x.request_id, p_body: x.body, p_close: x.close, ...(x.op ? { p_op: x.op } : {}) });
      if (error) console.error('admin_support_reply', error.code);
      return { data: data as ReplyData | null, error: error ? { code: error.code } : null };
    },
    copy: async (jwt, apikey, requestId) => {
      const { createClient } = await import('jsr:@supabase/supabase-js@2');
      const db = createClient(env('SUPABASE_URL'), apikey, {
        global: { headers: { Authorization: `Bearer ${jwt}` } }, auth: { persistSession: false, autoRefreshToken: false } });
      const { data, error } = await db.rpc('admin_approval_export', { p_request: requestId });
      if (error) console.error('admin_approval_export', error.code);
      return { data, error: error ? { code: error.code } : null };
    },
    sent: async (id, ok, code) => {
      const db = await service();
      const { error } = await db.rpc('support_message_sent', { p_message: id, p_ok: ok, p_error: code });
      if (error) console.error('support_message_sent', error.code);
      if (!ok) console.error('support mail', code);
    },
    sendMail: (m, idem) => sendResend(env('RESEND_API_KEY'), m, idem),
    sendNotice,
    mailReady: () => !!env('RESEND_API_KEY'),
  }));
}
