import test from 'node:test';
import assert from 'node:assert/strict';
import { handle, purge, same, type Row } from './index.ts';

const SECRET = 'x'.repeat(24);
function fake(rows: Row[], bad: string[] = []) {
  const gone: string[] = [];
  const claimed = new Set<number>();
  return {
    gone, rows,
    take: async (n: number) => { const r = rows.filter((x) => !claimed.has(x.id)).slice(0, n); r.forEach((x) => claimed.add(x.id)); return r; },
    remove: async (b: string, p: string[]) => { if (bad.includes(b)) throw new Error('x'); gone.push(...p.map((x) => `${b}:${x}`)); },
    done: async (ids: number[]) => { for (const id of ids) rows.splice(rows.findIndex((r) => r.id === id), 1); },
  };
}
const many = (n: number, bucket = 'mail') => Array.from({ length: n }, (_, i) => ({ id: i + 1, bucket, path: `f/${i}` }));

test('kuyruk boşalana dek siler', async () => {
  const d = fake(many(250));
  assert.deepEqual(await purge(d), { removed: 250, failed: 0 });
  assert.equal(d.rows.length, 0);
  assert.equal(d.gone.length, 250);
});

test('bir kovadaki hata ötekini durdurmaz, hatalı satır kuyrukta kalır', async () => {
  const d = fake([{ id: 1, bucket: 'mail', path: 'a' }, { id: 2, bucket: 'abc', path: 'b' }], ['mail']);
  assert.deepEqual(await purge(d), { removed: 1, failed: 1 });
  assert.deepEqual(d.rows.map((r) => r.id), [1]);
});

test('silinemeyen 100 dosya sonrakini bekletmez', async () => {
  const d = fake([...many(100), { id: 101, bucket: 'abc', path: 's' }], ['mail']);
  assert.deepEqual(await purge(d), { removed: 1, failed: 100 });
  assert.deepEqual(d.gone, ['abc:s']);
});

test('kuyruktan düşürme yanıtı kaybolursa dosya ikinci kez silinmez', async () => {
  const d = fake(many(2)); let n = 0; const done = d.done;
  d.done = async (ids) => { if (!n++) { await done(ids); throw new Error('yanıt kayboldu'); } };
  assert.deepEqual(await purge(d), { removed: 2, failed: 0 });
  assert.equal(d.gone.length, 2);
});

test('hep silinemeyen on dosya arkadakini sonsuza dek bekletmez', async () => {
  const q = many(11); let sildi = 0;
  for (let tur = 0; tur < 200 && !sildi; tur++) {
    const d = fake([...q]);
    d.remove = async (_b, p) => { if (p.some((x) => x !== 'f/10')) throw new Error('x'); sildi++; };
    await purge(d);
  }
  assert.equal(sildi, 1);
});

test('anahtarsız, yanlış anahtarlı ya da anahtarı ayarlanmamış çağrı hiçbir şey yapmaz', async () => {
  const never = async () => { throw new Error('çağrılmamalı'); };
  const post = (h: Record<string, string> = {}) => new Request('https://x.test/', { method: 'POST', headers: h });
  assert.deepEqual(await (await handle(post(), SECRET, never)).json(), { skipped: true });
  assert.deepEqual(await (await handle(post({ 'x-push-secret': 'yanlis' }), SECRET, never)).json(), { skipped: true });
  assert.deepEqual(await (await handle(post({ 'x-push-secret': '' }), '', never)).json(), { skipped: true });
  assert.equal((await handle(new Request('https://x.test/'), SECRET, never)).status, 405);
  assert.equal(same('a', 'a'), true);
  assert.equal(same('a', 'ab'), false);
});

test('silme hatası 502, kuyruk okunamazsa 500', async () => {
  const req = () => new Request('https://x.test/', { method: 'POST', headers: { 'x-push-secret': SECRET } });
  assert.equal((await handle(req(), SECRET, async () => fake(many(1), ['mail']))).status, 502);
  assert.equal((await handle(req(), SECRET, async () => ({ ...fake([]), take: async () => { throw new Error('take'); } }))).status, 500);
  assert.equal((await handle(req(), SECRET, async () => fake(many(1)))).status, 200);
});

test('aynı gruptaki tek bozuk dosya ötekileri kuyrukta tutmaz', async () => {
  const d = fake(many(100));
  const remove = d.remove; d.remove = async (b, p) => { if (p.includes('f/7')) throw new Error('x'); return remove(b, p); };
  assert.deepEqual(await purge(d), { removed: 99, failed: 1 });
  assert.deepEqual(d.rows.map((r) => r.path), ['f/7']);
});
