// verify-doc: yönetim panelinin uzman belgesine tek kapısı (sozlesme/admin.md, migrations/20261026400000_verify_doc_server.sql).
// Kova `verify` yöneticiye doğrudan açık değil; belgeyi yalnız bu işlev, denetim kaydı yazdıktan sonra kısa süreli bağlantıyla verir.
//   POST { action: 'open', id }  →  { url }        admin_verification_open (support/owner + iki adımlı, denetim kaydı) → 2 dk imzalı bağlantı
//   POST { action: 'purge' }     →  { removed, remaining }    karar verilmiş / geri çekilmiş başvuruların dosyalarını siler (storage_trash)
// "Verify JWT" KAPALI yayınlanır (diğer işlevlerimiz gibi); yetkiyi işlevin içinde, yöneticinin kendi oturumuyla sunucu denetler
// (rol ve aal2 yalnız SQL'de: admin_verification_open / admin_can_review).

const headers = {
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const reply = (body: unknown, status = 200) => Response.json(body, { status, headers });
const LINK_SECONDS = 120;

// deno-lint-ignore no-explicit-any
// Kuyruğu boşaltır. `remaining`: bu çağrıdan sonra hâlâ silinmeyi bekleyen belge var mı (panel "silindi" demeden önce bakar).
// Kuyruk okunamazsa ya da işaretlenemezse hata verir; boş kuyruk sayılmaz.
// Alınan satır veritabanında 15 dakika sahiplenilir. Toplu silme olmazsa belgeler tek tek denenir: silinemeyen bir belge ötekileri bekletmez.
export async function drainTrash(db: any): Promise<{ removed: number; remaining: boolean }> {
  let removed = 0;
  for (let round = 0; round < 20; round++) {
    const { data, error: takeError } = await db.rpc('storage_trash_take', { p_bucket: 'verify', p_limit: 50 });
    if (takeError) throw new Error('Silme kuyruğu okunamadı');
    const rows = (data ?? []) as { id: number; path: string }[];
    if (!rows.length) break;
    let gone = rows;
    if ((await db.storage.from('verify').remove(rows.map((r) => r.path))).error) {
      gone = [];
      let miss = 0;   // art arda 10 hata: depo çalışmıyordur, gerisi sonraya kalır
      // Sıra her seferinde karışır: hep aynı on bozuk belgede takılıp arkadakine hiç gelmemesin
      for (const [, r] of rows.map((v) => [Math.random(), v] as const).sort((a, b) => a[0] - b[0])) {
        if (miss >= 10) break;
        if ((await db.storage.from('verify').remove([r.path])).error) miss++; else { miss = 0; gone.push(r); }
      }
    }
    if (gone.length) {
      const { error: doneError } = await db.rpc('storage_trash_done', { p_ids: gone.map((r) => r.id) });
      if (doneError) throw new Error('Silme kuyruğu güncellenemedi');
    }
    removed += gone.length;
    if (!gone.length) break;
  }
  const { data, error } = await db.rpc('storage_trash_left', { p_bucket: 'verify' });   // sahiplenilmiş ama silinememiş satırlar da sayılır
  if (error) throw new Error('Silme kuyruğu okunamadı');
  return { removed, remaining: Number(data ?? 0) > 0 };
}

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

if (typeof Deno !== 'undefined') {
  const serveRaw = async (req: Request): Promise<Response> => {
    if (req.method === 'OPTIONS') return new Response(null, { headers });
    if (req.method !== 'POST') return reply({ error: 'method' }, 405);
    const env = (k: string) => Deno!.env.get(k) ?? '';
    const { createClient } = await import('jsr:@supabase/supabase-js@2');
    const auth = req.headers.get('Authorization') ?? '';
    if (!/^Bearer\s+\S+/i.test(auth)) return reply({ error: 'auth' }, 401);
    const opts = { auth: { persistSession: false, autoRefreshToken: false } };
    // Yöneticinin oturumuyla: rol, iki adımlı doğrulama ve denetim kaydı SQL'de
    const me = createClient(env('SUPABASE_URL'), env('SUPABASE_ANON_KEY'), { ...opts, global: { headers: { Authorization: auth } } });
    const db = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), opts);
    const body = await req.json().catch(() => ({}));

    if (body.action === 'open') {
      if (typeof body.id !== 'string') return reply({ error: 'id' }, 400);
      const { data: path, error } = await me.rpc('admin_verification_open', { p_id: body.id });
      if (error || typeof path !== 'string') return reply({ error: error?.message ?? 'Belge yok' }, 403);
      const { data, error: e2 } = await db.storage.from('verify').createSignedUrl(path, LINK_SECONDS);
      if (e2 || !data) return reply({ error: 'Bağlantı alınamadı' }, 500);
      return reply({ url: data.signedUrl });
    }

    if (body.action === 'purge') {
      const { data: ok } = await me.rpc('admin_can_review');
      if (ok !== true) return reply({ error: 'Yetki yok (Destek/Sahip + iki adımlı doğrulama)' }, 403);
      try {
        return reply(await drainTrash(db));
      } catch (e) {
        return reply({ error: (e as Error).message }, 500);
      }
    }

    return reply({ error: 'action' }, 400);
  };
  Deno.serve((req) => withCors(req, serveRaw(req), corsAllowList(['panel'], (k) => Deno!.env.get(k) ?? '')));
}
