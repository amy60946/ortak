// renewal-notice: yıllık Leikki Uzman üyeliği yenilenmeden 30 gün önce klinik sahibine tek bilgi e-postası (sozlesme/akislar.md 35.6).
// Veritabanı çağırır (pg_cron → renewal_notice_kick, yalnız gönderilecek kayıt varken); istemci çağırmaz.
// "Verify JWT" KAPALI yayınlanır (media-purge gibi). Yetki: x-push-secret başlığı = secret PUSH_SECRET (yeni anahtar gerekmez).
// Secret: RENEWAL_EMAILS = 1 (gerçek üyelikler) ya da test (deneme satın almaları da); yoksa hiçbir şey gitmez ve kayıt alınmaz.
//   RESEND_API_KEY, MAIL_FROM, REVENUECAT_API_KEY zaten tanımlı.
// Kime gideceğine veritabanı karar verir (renewal_notice_take). Göndermeden hemen önce durum RevenueCat'ten yeniden okunur: arada
// iptal, iade ya da ödeme sorunu olduysa e-posta gitmez. Günlüğe adres ve kimlik yazılmaz, yalnız sayı.
// Panele yapıştırılacak hâli: supabase/functions/_tek-dosya/renewal-notice.ts
import { mailRequest, renewalMail } from '../billing-webhook/mail.ts';

export type Row = { subscription_id: string; notice_id: string; retry: boolean; user_id: string; product_id: string; amount: number | string | null; currency: string | null; plan_changed: boolean };
export type Send = 'sent' | 'failed' | 'unknown';
export type Deps = {
  take: () => Promise<Row[]>;
  subscriber: (userId: string) => Promise<any | undefined>;   // undefined = okunamadı
  email: (userId: string) => Promise<string | null>;
  send: (mail: { subject: string; text: string; html: string }, to: string, eventId: string) => Promise<Send>;
  done: (noticeId: string, sent: boolean) => Promise<void>;
};
const DAY = 86400000;

// Mağazadaki güncel durum: gerçekten yıllık dönemin sonunda yenilenecek mi? null = e-posta gitmez.
export function willRenew(body: any, product: string, nowMs: number, sandbox: boolean): { store: string; expiresMs: number } | null {
  const s = body?.subscriber?.subscriptions?.[product];
  if (!s || (s.is_sandbox && !sandbox)) return null;
  if (s.refunded_at || s.unsubscribe_detected_at || s.billing_issues_detected_at || s.period_type === 'trial') return null;
  const expiresMs = Date.parse(s.expires_date ?? '');
  const left = expiresMs - nowMs;
  if (!(left > (s.is_sandbox ? 0 : 2 * DAY) && left <= 30 * DAY + 3600000)) return null;
  return { store: String(s.store ?? '').toUpperCase(), expiresMs };
}

export async function run(d: Deps, nowMs: number, sandbox: boolean): Promise<{ sent: number; skipped: number; failed: number; unrecorded: number }> {
  const out = { sent: 0, skipped: 0, failed: 0, unrecorded: 0 };
  for (const r of await d.take()) {
    let result: Send | 'skipped' = 'failed';
    try {
      const body = await d.subscriber(r.user_id);
      if (body !== undefined) {
        const live = willRenew(body, r.product_id, nowMs, sandbox);
        const mail = live && renewalMail({ productId: r.product_id, ...live, amount: r.amount === null ? null : Number(r.amount), currency: r.currency, planChanged: r.plan_changed });
        const to = mail ? await d.email(r.user_id) : null;
        result = mail && to ? await d.send(mail, to, `yenileme-${r.notice_id}`) : 'skipped';
      }
    } catch {
      result = 'failed';   // e-posta isteğinden önceki hata (send kendi hatasını 'unknown' döner)
    }
    if (result === 'sent') out.sent++; else if (result === 'skipped') out.skipped++; else out.failed++;
    // Kesin gitmediyse kayıt bırakılır. Sonucu belirsiz gönderim ve onun yeniden denemesi bırakılmaz: ikinci e-posta gitmesin.
    // Bir kaydın yazılamaması ötekileri durdurmaz; yazılamayan kayıt sonra aynı anahtarla yeniden gelir (ikinci e-posta gitmez).
    try {
      if (result === 'sent') await d.done(r.notice_id, true);
      else if (result !== 'unknown' && !r.retry) await d.done(r.notice_id, false);
    } catch { out.unrecorded++; }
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

export async function handle(req: Request, secret: string, flag: string, deps: (sandbox: boolean) => Promise<Deps | null>, nowMs = Date.now()): Promise<Response> {
  if (req.method !== 'POST') return new Response('POST', { status: 405 });
  if (secret.length < 16 || !same(secret, req.headers.get('x-push-secret') ?? '')) return Response.json({ skipped: true });
  if (flag !== '1' && flag !== 'test') return Response.json({ skipped: 'kapalı' });
  try {
    const d = await deps(flag === 'test');
    if (!d) return Response.json({ skipped: 'ayar eksik' });
    const out = await run(d, nowMs, flag === 'test');
    console.log(JSON.stringify({ renewal_notice: out }));
    return Response.json(out, { status: out.failed || out.unrecorded ? 502 : 200 });
  } catch (e) {
    console.error('renewal-notice:', (e as Error)?.name ?? 'Error');
    return Response.json({ error: 'queue' }, { status: 500 });
  }
}

// Resend yanıtı: 2xx gitti; 409 aynı anahtarlı istek sürüyor (belirsiz); öteki hatalar kesin gitmedi; ağ hatası belirsiz.
export async function post(q: { url: string; headers: Record<string, string>; body: unknown }, f: typeof fetch = fetch): Promise<Send> {
  try {
    const r = await f(q.url, { method: 'POST', headers: q.headers, body: JSON.stringify(q.body), signal: AbortSignal.timeout(10000) });
    if (r.ok) return 'sent';
    console.error('yenileme e-postası', r.status);
    return r.status === 409 || r.status >= 500 ? 'unknown' : 'failed';
  } catch {
    return 'unknown';
  }
}

declare const Deno: { serve: (h: (r: Request) => Promise<Response>) => void; env: { get: (k: string) => string | undefined } } | undefined;
if (typeof Deno !== 'undefined') {
  const env = (k: string) => Deno!.env.get(k) ?? '';
  Deno.serve((req) => handle(req, env('PUSH_SECRET'), env('RENEWAL_EMAILS'), async (sandbox) => {
    const key = env('RESEND_API_KEY'), mailFrom = env('MAIL_FROM'), rc = env('REVENUECAT_API_KEY');
    if (!key || !mailFrom.includes('@') || !rc) return null;
    const { createClient } = await import('jsr:@supabase/supabase-js@2');
    const db = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } });
    return {
      take: async () => {
        const { data, error } = await db.rpc('renewal_notice_take', { p_limit: 50, p_sandbox: sandbox });
        if (error) throw new Error('take');
        return (data ?? []) as Row[];
      },
      subscriber: async (id) => {
        const r = await fetch(`https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(id)}`, {
          headers: { authorization: `Bearer ${rc}`, accept: 'application/json' }, signal: AbortSignal.timeout(10000),
        }).catch(() => null);
        return r?.ok ? await r.json().catch(() => undefined) : undefined;
      },
      email: async (id) => (await db.auth.admin.getUserById(id)).data?.user?.email ?? null,
      send: (mail, to, eventId) => post(mailRequest(mail, { to, mailFrom, eventId, key })),
      done: async (id, sent) => {
        const { error } = await db.rpc('renewal_notice_done', { p_notice: id, p_sent: sent });
        if (error) throw new Error('done');
      },
    };
  }));
}
