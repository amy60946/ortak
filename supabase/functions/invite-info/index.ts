// invite-info: uzmanın aile davet bağlantısının açılış sayfası (web/davet) için herkese açık, salt okunur bilgi.
// GET https://<proje>.supabase.co/functions/v1/invite-info?t=<32 karakter anahtar>
// → {status: open|used|expired|revoked|not_found, clinic, clinician, title, code, expires_at}
// "Verify JWT" KAPALI yayınlanır (aile henüz hesap açmadı). Veritabanına yalnız service role ile `clinic_invite_open` çağrılır;
// anahtar 128 bit rastgele olduğundan tahmin edilemez. Kişisel veri yok: uzman adı/unvanı, klinik adı, kod.
import { createClient } from 'jsr:@supabase/supabase-js@2';

const env = (k: string) => Deno.env.get(k) ?? '';
const db = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } });
const headers = {
  'Access-Control-Allow-Headers': 'content-type',
  'Access-Control-Allow-Methods': 'GET, OPTIONS',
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

const serveRaw = async (req: Request): Promise<Response> => {
  if (req.method === 'OPTIONS') return new Response(null, { headers });
  if (req.method !== 'GET') return Response.json({ status: 'not_found' }, { status: 405, headers });
  const t = (new URL(req.url).searchParams.get('t') ?? '').trim().toLowerCase();
  if (!/^[0-9a-f]{32}$/.test(t)) return Response.json({ status: 'not_found' }, { headers });
  const { data, error } = await db.rpc('clinic_invite_open', { p_token: t });
  if (error) return Response.json({ status: 'error' }, { status: 500, headers });
  // açık olmayan davette kod gösterilmez
  const out = data as Record<string, unknown>;
  if (out.status !== 'open') delete out.code;
  return Response.json(out, { headers });
};
Deno.serve((req) => withCors(req, serveRaw(req), corsAllowList(['site'], env)));
