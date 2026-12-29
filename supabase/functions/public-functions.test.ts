// Oturumsuz açılan küçük işlevler: calendar-feed, invite-info, legal, site-beacon (27 Aralık 2026 taraması; daha önce testleri yoktu).
// Dosyanın kendisi çalıştırılır; yalnız `jsr:` / `npm:` içe aktarımları ve Deno yerine deneme karşılıkları konur.
// node --experimental-strip-types --test supabase/functions/public-functions.test.ts
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

type Yanit = { data: unknown; error: { code: string } | null };
const dir = mkdtempSync(join(tmpdir(), 'islev-'));
writeFileSync(join(dir, 'supa.ts'), 'export const createClient = () => (globalThis as any).__db;\n');
writeFileSync(join(dir, 'marked.ts'), 'export const marked = { parse: (s: string) => "<p>" + s + "</p>" };\n');
let sira = 0;
async function ac(ad: string, yanit: (fn: string, a: Record<string, unknown>) => Yanit, envs: Record<string, string> = {}) {
  const cagri: [string, Record<string, unknown>][] = [];
  const sorgu = (fn: string, a: Record<string, unknown>) => { cagri.push([fn, a]); return yanit(fn, a); };
  (globalThis as any).__db = {
    rpc: async (fn: string, a: Record<string, unknown>) => sorgu(fn, a),
    from: (t: string) => { const a: Record<string, unknown> = {}; const q: any = { select: () => q, in: (k: string, v: unknown) => { a[k] = v; return q; }, eq: (k: string, v: unknown) => { a[k] = v; return q; }, order: () => q, then: (r: (y: Yanit) => unknown) => r(sorgu(t, a)) }; return q; },
  };
  let serve: (r: Request) => Promise<Response> = async () => new Response();
  (globalThis as any).Deno = { env: { get: (k: string) => envs[k] }, serve: (f: typeof serve) => { serve = f; } };
  const src = readFileSync(new URL(`./${ad}/index.ts`, import.meta.url), 'utf8').replace(/jsr:@supabase\/supabase-js@2/g, './supa.ts').replace(/npm:marked@[\d.]+/g, './marked.ts');
  const f = join(dir, `${ad}-${++sira}.ts`); writeFileSync(f, src);
  await import(pathToFileURL(f).href);
  return { serve: (u: string, i?: RequestInit) => serve(new Request('https://x.supabase.co/functions/v1/' + ad + u, i)), cagri };
}
const T48 = 'a1'.repeat(24), T32 = 'b2'.repeat(16);

test('calendar-feed: geçersiz belirteç veritabanına gitmez, hata 500', async () => {
  const f = await ac('calendar-feed', () => ({ data: null, error: { code: 'XX000' } }));
  for (const u of ['', '?t=', '?t=abc', `?t=${T48}'`, `?t=${T48}00`]) assert.equal((await f.serve(u)).status, 404, u);
  assert.equal((await f.serve(`?t=${T48}`, { method: 'POST' })).status, 405);
  assert.equal(f.cagri.length, 0);
  assert.equal((await f.serve(`?t=${T48}`)).status, 500);
});
test('calendar-feed: satır enjekte edilemez, uzun satır harf bölmeden katlanır, iptal işaretlenir', async () => {
  const ev = { uid: 'u1', start: '2026-12-28T07:00:00Z', end: '2026-12-28T07:50:00Z', summary: 'Seans; A,B\\C\r\nATTENDEE:x\rURL:y ' + 'ğüşıöç'.repeat(20), location: 'Oda 1', cancelled: false };
  const f = await ac('calendar-feed', () => ({ data: [ev, { ...ev, uid: 'u2', cancelled: true, location: '' }], error: null }));
  const r = await f.serve(`?t=${T48.toUpperCase()}`);
  assert.deepEqual(f.cagri[0], ['calendar_feed_events', { p_token: T48 }]);
  assert.match(r.headers.get('content-type') ?? '', /text\/calendar/); assert.match(r.headers.get('cache-control') ?? '', /private/);
  const b = await r.text(), satir = b.split('\r\n');
  assert.ok(satir.every((l) => new TextEncoder().encode(l).length <= 75), 'katlama');
  assert.ok(!/[\r\n]/.test(b.replaceAll('\r\n', '')), 'tek başına satır sonu yok');
  assert.ok(!satir.some((l) => /^(ATTENDEE|URL):/.test(l)));
  assert.ok(b.replaceAll('\r\n ', '').includes('SUMMARY:Seans\\; A\\,B\\\\C\\nATTENDEE:x\\nURL:y ' + 'ğüşıöç'.repeat(20)));
  assert.equal(satir.filter((l) => l === 'BEGIN:VEVENT').length, 2); assert.equal(satir.filter((l) => l === 'STATUS:CANCELLED').length, 1);
  assert.equal(satir.filter((l) => l.startsWith('LOCATION:')).length, 1); assert.ok(satir.includes('DTSTART:20261228T070000Z'));
});

test('invite-info: kod yalnız açık davette; geçersiz anahtar sorgulanmaz', async () => {
  let durum = 'open';
  const f = await ac('invite-info', () => (durum === 'hata' ? { data: null, error: { code: 'x' } } : { data: { status: durum, clinic: 'K', code: 'ABC234' }, error: null }));
  assert.equal((await (await f.serve('?t=kisa')).json()).status, 'not_found'); assert.equal(f.cagri.length, 0);
  assert.equal((await f.serve(`?t=${T32}`, { method: 'POST' })).status, 405);
  assert.equal((await (await f.serve(`?t=${T32}`)).json()).code, 'ABC234');
  for (durum of ['used', 'expired', 'revoked']) assert.equal('code' in await (await f.serve(`?t=${T32}`)).json(), false, durum);
  durum = 'hata'; const r = await f.serve(`?t=${T32}`); assert.equal(r.status, 500); assert.equal((await r.json()).status, 'error');
  assert.equal((await f.serve(`?t=${T32}`, { headers: { origin: 'https://kotu.example' } })).headers.get('access-control-allow-origin'), null);
  assert.equal((await f.serve(`?t=${T32}`, { headers: { origin: 'https://moyoapp.com.tr' } })).headers.get('access-control-allow-origin'), 'https://moyoapp.com.tr');
});

test('site-beacon: yalnız kendi sitelerimiz sayılır, her durumda 204', async () => {
  const f = await ac('site-beacon', () => ({ data: null, error: null }));
  const at = (origin: string | null, body: string, ua = 'Mozilla/5.0 (iPhone)') => f.serve('', { method: 'POST', body, headers: { ...(origin ? { origin } : {}), 'user-agent': ua } });
  const iyi = JSON.stringify({ k: 'view', p: '/' + 'x'.repeat(400), r: 'google.com', us: 5, d: 'mobile' });
  for (const r of [await at(null, iyi), await at('https://moyoapp.com.tr.kotu.com', iyi), await at('https://moyoapp.com.tr', iyi, 'Googlebot/2.1'), await at('https://moyoapp.com.tr', '{bozuk'),
    await at('https://moyoapp.com.tr', 'null'), await at('https://moyoapp.com.tr', JSON.stringify({ p: 'x'.repeat(3000) }))]) assert.equal(r.status, 204);
  assert.equal(f.cagri.length, 0);
  assert.equal((await at('https://mercek.moyoapp.com.tr', iyi)).status, 204);
  const [fn, a] = f.cagri[0]; assert.equal(fn, 'site_track'); assert.equal(a.p_site, 'mercek'); assert.equal((a.p_path as string).length, 200); assert.equal(a.p_utm_source, '');
  assert.equal((await f.serve('')).status, 405);
});

test('legal: yayındaki sürüm önce, geçersiz istek 400, okunamayan liste boş görünmez', async () => {
  const d = (key: string, version: string, status: string) => ({ key, version, status, title: `<b>${key}</b>`, body_md: 'metin', published_at: status === 'published' ? '2026-12-01T00:00:00Z' : null });
  let hata = false;
  const f = await ac('legal', () => (hata ? { data: null, error: { code: 'x' } } : { data: [d('gizlilik', 'v9', 'draft'), d('gizlilik', 'v8', 'published'), d('gizlilik', 'v10', 'draft')], error: null }));
  const l = await (await f.serve('?format=json')).json(); assert.deepEqual(l.map((x: { version: string }) => x.version), ['v8']);
  assert.equal((await (await f.serve('?doc=gizlilik&format=json')).json()).version, 'v8');
  const h = await (await f.serve('')).text(); assert.ok(h.includes('&lt;b&gt;gizlilik') && !h.includes('<b>gizlilik'));
  for (const u of ['?doc=../x', '?doc=gizlilik&v=1', '?doc=%3Cscript%3E']) assert.equal((await f.serve(u)).status, 400, u);
  hata = true; assert.equal((await f.serve('?format=json')).status, 500); assert.equal((await f.serve('?doc=gizlilik')).status, 500);
});
test('legal: herkese açık sayfaya yönlendirme yalnız bilinen biçimdeki adla', async () => {
  const f = await ac('legal', () => ({ data: [], error: null }), { LEGAL_PUBLIC_URL: 'https://panel.example/yasal/' });
  assert.equal((await f.serve('?doc=gizlilik&v=v8')).headers.get('location'), 'https://panel.example/yasal/gizlilik?v=v8');
  assert.equal((await f.serve('')).headers.get('location'), 'https://panel.example/yasal');
  assert.equal((await f.serve('?doc=//kotu.com')).status, 400);
  assert.equal((await f.serve('?doc=yok&format=json')).status, 404);
});
