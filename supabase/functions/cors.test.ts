// CORS bloğu: her işlevde aynı mı ve doğru mu çalışıyor (ISO/IEC 27001 Ek A 8.26; 11 Aralık 2026). site-beacon 11 Aralık 2026 eklendi; bloktaki "sekiz" yazısı değişmesin diye yeniden yayın gerekmesin.
// node --experimental-strip-types --test supabase/functions/cors.test.ts
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { corsAllowList, withCors } from './support/index.ts';

const FNS = ['calendar-import', 'clinician-verify', 'invite-email', 'invite-info', 'legal', 'site-beacon', 'social', 'support', 'verify-doc'];
const block = (s: string) => s.slice(s.indexOf('// CORS-BAŞ'), s.indexOf('// CORS-SON'));

test('blok her işlevde birebir aynı, joker (*) yok', () => {
  const files = FNS.map((f) => readFileSync(new URL(`./${f}/index.ts`, import.meta.url), 'utf8'));
  const first = block(files[0]);
  assert.ok(first.length > 200);
  files.forEach((s, i) => {
    assert.equal(block(s), first, FNS[i]);
    assert.doesNotMatch(s, /'Access-Control-Allow-Origin':\s*'\*'/, FNS[i]);
  });
});

const env = (m: Record<string, string>) => (k: string) => m[k] ?? '';
const rq = (origin: string | null) => new Request('https://x.supabase.co/functions/v1/f', { headers: origin ? { origin } : {} });
const ok = () => new Response('{}', { headers: { 'Access-Control-Allow-Origin': '*', 'Content-Type': 'application/json' } });

test('izin listesi türe göre', () => {
  const site = corsAllowList(['site'], env({}));
  for (const d of ['leikki.com.tr', 'moyoapp.com.tr'])   // ikincisi önceki alan adı
    for (const h of ['', 'www.', 'ebeveyn.', 'uzman.']) assert.ok(site.includes(`https://${h}${d}`), h + d);
  assert.ok(site.includes('https://mercek.moyoapp.com.tr'));   // uzman tanıtımı artık leikki.com.tr/uzman; eski adres çalışıyor
  assert.equal(site.length, 9);
  assert.ok(!site.includes('https://admin-panel.amy60946.workers.dev'));
  assert.deepEqual(corsAllowList(['uzman'], env({})), ['https://uzman.leikki.com.tr', 'https://uzman.moyoapp.com.tr']);
  const panel = corsAllowList(['panel'], env({ ADMIN_PANEL_URL: 'https://admin.leikki.com.tr/destek?x=1' }));
  assert.deepEqual(panel, ['https://admin-panel.amy60946.workers.dev', 'https://admin.leikki.com.tr']);
  // ADMIN_PANEL_URL yalnız panel türünde; http ve bozuk adres alınmaz
  assert.ok(!corsAllowList(['uzman'], env({ ADMIN_PANEL_URL: 'https://admin.leikki.com.tr' })).includes('https://admin.leikki.com.tr'));
  const extra = corsAllowList(['uzman'], env({ CORS_EXTRA_ORIGINS: ' https://a.example/x , http://b.example, bozuk ' }));
  assert.deepEqual(extra, ['https://uzman.leikki.com.tr', 'https://uzman.moyoapp.com.tr', 'https://a.example']);
});

test('izinli kaynak yansıtılır, öteki kaynakta başlık yok, Origin yoksa dokunulmaz', async () => {
  const allow = corsAllowList(['uzman'], env({}));
  const a = await withCors(rq('https://uzman.leikki.com.tr'), ok(), allow);
  assert.equal(a.headers.get('access-control-allow-origin'), 'https://uzman.leikki.com.tr');
  assert.match(a.headers.get('vary') ?? '', /Origin/);
  const b = await withCors(rq('https://evil.example'), ok(), allow);
  assert.equal(b.headers.get('access-control-allow-origin'), null);
  const c = await withCors(rq(null), Promise.resolve(ok()), allow);
  assert.equal(c.headers.get('access-control-allow-origin'), null);
  assert.equal(c.status, 200); assert.equal(await c.text(), '{}');
  // yönlendirme (değiştirilemez başlıklı) yanıt da çalışır, Location korunur
  const d = await withCors(rq('https://leikki.com.tr'), Response.redirect('https://leikki.com.tr/destek', 302), corsAllowList(['site'], env({})));
  assert.equal(d.status, 302); assert.equal(d.headers.get('location'), 'https://leikki.com.tr/destek');
  assert.equal(d.headers.get('access-control-allow-origin'), 'https://leikki.com.tr');
  // Vary iki kez yazılmaz
  const e = await withCors(rq(null), new Response(null, { status: 204, headers: { Vary: 'Origin' } }), allow);
  assert.equal(e.headers.get('vary'), 'Origin');
});

test('ziyaret sayımı: leikki.com.tr/uzman uzman sitesi, öteki yollar ana site', async () => {
  const s = readFileSync(new URL('./site-beacon/index.ts', import.meta.url), 'utf8');
  const harita = s.slice(s.indexOf('const SITES'), s.indexOf('};', s.indexOf('const SITES')) + 2).replace(': Record<string, string>', '');
  const kod = `${harita}\n${s.slice(s.indexOf('// SITE-BAŞ'), s.indexOf('// SITE-SON'))}\nexport { siteOf };`;
  const { siteOf } = await import(`data:text/javascript,${encodeURIComponent(kod)}`);
  const L = 'https://leikki.com.tr', M = 'https://mercek.moyoapp.com.tr';
  assert.deepEqual(siteOf(L, '/uzman'), { site: 'mercek', path: '/' });
  assert.deepEqual(siteOf(L, '/uzman/'), { site: 'mercek', path: '/' });
  assert.deepEqual(siteOf(L, '/uzman/fiyat'), { site: 'mercek', path: '/fiyat' });
  assert.deepEqual(siteOf(L, '/uzmanlik'), { site: 'moyo', path: '/uzmanlik' });
  assert.deepEqual(siteOf(L, '/blog/x'), { site: 'moyo', path: '/blog/x' });
  assert.deepEqual(siteOf(M, '/fiyat'), { site: 'mercek', path: '/fiyat' });
  assert.deepEqual(siteOf('https://moyoapp.com.tr', '/uzman'), { site: 'moyo', path: '/uzman' });
  assert.equal(siteOf('https://evil.example', '/uzman').site, '');
});
