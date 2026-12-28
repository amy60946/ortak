// site-beacon: tanıtım sitelerinin (leikki.com.tr ve leikki.com.tr/uzman) çerezsiz, toplu ziyaret sayımı.
// POST https://<proje>.supabase.co/functions/v1/site-beacon  (gövde text/plain JSON, navigator.sendBeacon)
// {k: 'view'|'entry'|'cta', p: '/yol', n?: 'appstore', r?: 'instagram.com', us?, um?, uc?, d?: 'mobile'|'tablet'|'desktop'}
// "Verify JWT" KAPALI yayınlanır (ziyaretçinin oturumu yok). Ziyaretçi kimliği, çerez, IP, tarayıcı izi YOK:
// işlev isteğin IP'sini ve tarayıcı bilgisini okumaz ve yazmaz; yalnız günlük toplam sayaç artar (public.site_track).
// Site, istemcinin yazdığından değil isteğin Origin başlığından belirlenir; başka adresten gelen sayılmaz.
// Sözleşme: sozlesme/admin.md "Tanıtım siteleri", hukuk/46 Ek A site_daily.
import { createClient } from 'jsr:@supabase/supabase-js@2';

const env = (k: string) => Deno.env.get(k) ?? '';
const db = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } });
const headers = {
  'Access-Control-Allow-Headers': 'content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Cache-Control': 'no-store',
};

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

const SITES: Record<string, string> = {
  'https://leikki.com.tr': 'moyo',
  'https://www.leikki.com.tr': 'moyo',
  'https://moyoapp.com.tr': 'moyo',
  'https://www.moyoapp.com.tr': 'moyo',
  'https://mercek.moyoapp.com.tr': 'mercek',
};
// Uzman tanıtımı 28 Aralık 2026'dan beri ana adresin altında (leikki.com.tr/uzman): 'mercek' diye, yolu öneksiz sayılır ki
// önceki adresin (mercek.moyoapp.com.tr) sayılarıyla aynı satırlarda dursun. Testi cors.test.ts
// SITE-BAŞ
const siteOf = (origin = '', path = '') => {
  const site = SITES[origin] ?? '';
  const m = /^https:\/\/(www\.)?leikki\.com\.tr$/.test(origin) ? /^\/uzman(\/.*)?$/i.exec(path) : null;
  return m ? { site: 'mercek', path: m[1] || '/' } : { site, path };
};
// SITE-SON
const BOT = /bot|crawl|spider|slurp|preview|headless|lighthouse|monitor|curl|wget|python|axios|node-fetch/i;
const str = (v: unknown, max: number) => (typeof v === 'string' ? v.slice(0, max) : '');

const serveRaw = async (req: Request): Promise<Response> => {
  if (req.method === 'OPTIONS') return new Response(null, { headers });
  if (req.method !== 'POST') return new Response(null, { status: 405, headers });
  const origin = req.headers.get('origin') ?? '';
  // sayılmayan istekte de 204: sayfa hiçbir zaman hata görmez
  if (!SITES[origin] || BOT.test(req.headers.get('user-agent') ?? '')) return new Response(null, { status: 204, headers });
  const text = await req.text();
  if (text.length > 2048) return new Response(null, { status: 204, headers });
  let b: Record<string, unknown>;
  try { b = JSON.parse(text); } catch { return new Response(null, { status: 204, headers }); }
  if (!b || typeof b !== 'object') return new Response(null, { status: 204, headers });
  const { site, path } = siteOf(origin, str(b.p, 200));
  const { error } = await db.rpc('site_track', {
    p_site: site,
    p_path: path,
    p_kind: str(b.k, 10),
    p_name: str(b.n, 40),
    p_ref_host: str(b.r, 80),
    p_utm_source: str(b.us, 40),
    p_utm_medium: str(b.um, 40),
    p_utm_campaign: str(b.uc, 40),
    p_device: str(b.d, 10),
  });
  if (error) console.error('site_track', error.code);
  return new Response(null, { status: 204, headers });
};
Deno.serve((req) => withCors(req, serveRaw(req), corsAllowList(['site'], env)));
