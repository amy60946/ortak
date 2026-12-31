// media-purge: silinen kayıtların fotoğraf ve ses dosyalarını kovalardan kaldırır (migrations/20261222200000_media_cleanup.sql).
// Veritabanı çağırır (pg_cron → media_purge_kick, 10 dakikada bir, yalnız kuyruk doluyken); istemci çağırmaz.
// "Verify JWT" KAPALI yayınlanır (push-apns gibi). Yetki: x-push-secret başlığı = secret PUSH_SECRET (push-apns ile aynı anahtar,
// yeni anahtar gerekmez). Hangi dosyanın silineceğine yalnız veritabanı karar verir (media_trash_take); istekten yol alınmaz.
// Günlüğe dosya yolu yazılmaz, yalnız sayı.

export type Row = { id: number; bucket: string; path: string };
export type Deps = {
  take: (limit: number) => Promise<Row[]>;
  remove: (bucket: string, paths: string[]) => Promise<void>;
  done: (ids: number[]) => Promise<void>;
};
const BUCKETS = ['mail', 'abc'];
const BATCH = 100;
const ROUNDS = 10;

// Sabit sürede karşılaştırma
export function same(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return diff === 0;
}

const shuffled = <T>(x: T[]): T[] => x.map((v) => [Math.random(), v] as const).sort((a, b) => a[0] - b[0]).map((v) => v[1]);

// Kuyruk satırı yalnız dosya gerçekten silinince düşer. Alınan satır veritabanında 15 dakika sahiplenilir:
// silinemeyen satır sonraki satırları bekletmez, süresi dolunca yeniden denenir.
export async function purge(deps: Deps): Promise<{ removed: number; failed: number }> {
  let removed = 0, failed = 0;
  for (let round = 0; round < ROUNDS; round++) {
    const rows = await deps.take(BATCH);
    if (!rows.length) break;
    for (const bucket of BUCKETS) {
      const mine = rows.filter((r) => r.bucket === bucket);
      if (!mine.length) continue;
      let gone = mine;
      try {
        await deps.remove(bucket, [...new Set(mine.map((r) => r.path))]);
      } catch {
        // Toplu silme olmadıysa tek tek: silinemeyen bir dosya ötekileri kuyrukta tutmaz. Sıra her seferinde karışır: hep aynı on
        // bozuk dosyada takılıp arkadakine hiç gelmemesin
        gone = [];
        let miss = 0;   // art arda 10 hata: depo çalışmıyordur, gerisi 15 dakika sonraya kalır
        for (const r of mine.length > 1 ? shuffled(mine) : []) {
          if (miss >= 10) break;
          try { await deps.remove(bucket, [r.path]); gone.push(r); miss = 0; } catch { miss++; }
        }
      }
      failed += mine.length - gone.length;
      if (!gone.length) continue;
      // Kuyruktan düşürme ayrı: yanıtı kaybolduysa yalnız bu yinelenir, dosya bir daha silinmez (aynı yola yeni dosya konmuş olabilir)
      const ids = gone.map((r) => r.id);
      try { await deps.done(ids).catch(() => deps.done(ids)); removed += gone.length; } catch { failed += gone.length; }
    }
    if (rows.length < BATCH) break;
  }
  return { removed, failed };
}

export async function handle(req: Request, secret: string, deps: () => Promise<Deps>): Promise<Response> {
  if (req.method !== 'POST') return new Response('POST', { status: 405 });
  if (secret.length < 16 || !same(secret, req.headers.get('x-push-secret') ?? '')) return Response.json({ skipped: true });
  try {
    const out = await purge(await deps());
    console.log(JSON.stringify({ media_purge: out }));
    return Response.json(out, { status: out.failed ? 502 : 200 });
  } catch (e) {
    console.error('media-purge:', (e as Error)?.name ?? 'Error');
    return Response.json({ error: 'queue' }, { status: 500 });
  }
}

declare const Deno: { serve: (h: (r: Request) => Promise<Response>) => void; env: { get: (k: string) => string | undefined } } | undefined;
if (typeof Deno !== 'undefined') {
  const env = (k: string) => Deno!.env.get(k) ?? '';
  Deno.serve((req) => handle(req, env('PUSH_SECRET'), async () => {
    const { createClient } = await import('jsr:@supabase/supabase-js@2');
    const db = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } });
    return {
      take: async (limit) => {
        const { data, error } = await db.rpc('media_trash_take', { p_limit: limit });
        if (error) throw new Error('take');
        return (data ?? []) as Row[];
      },
      remove: async (bucket, paths) => {
        const { error } = await db.storage.from(bucket).remove(paths);
        if (error) throw new Error('remove');
      },
      done: async (ids) => {
        const { error } = await db.rpc('storage_trash_done', { p_ids: ids });
        if (error) throw new Error('done');
      },
    };
  }));
}
