import test from 'node:test';
import assert from 'node:assert/strict';
import { drainTrash } from './index.ts';

function db(n: number, fail: { take?: boolean; done?: boolean; bad?: string[]; down?: boolean; left?: boolean } = {}) {
  const claimed = new Set<number>(); const calls = { remove: 0 };
  let rows = Array.from({ length: n }, (_, i) => ({ id: i, path: `p/${i}` }));
  return {
    calls,
    rpc: async (fn: string, a: { p_limit?: number; p_ids?: number[] }) => {
      if (fn === 'storage_trash_take') return fail.take ? { data: null, error: { message: 'x' } } : { data: rows.filter((r) => !claimed.has(r.id)).slice(0, a.p_limit).map((r) => { claimed.add(r.id); return r; }), error: null };
      if (fn === 'storage_trash_left') return fail.left ? { data: null, error: { message: 'x' } } : { data: rows.length, error: null };
      if (fail.done) return { error: { message: 'x' } };
      rows = rows.filter((r) => !a.p_ids!.includes(r.id));
      return { error: null };
    },
    storage: { from: () => ({ remove: async (p: string[]) => { calls.remove++; return { error: fail.down || p.some((x) => fail.bad?.includes(x)) ? { message: 'x' } : null }; } }) },
  };
}

test('200 belgeden fazlası da silinir', async () => {
  assert.deepEqual(await drainTrash(db(260)), { removed: 260, remaining: false });
});
test('sınırı aşarsa kalan olduğu söylenir', async () => {
  assert.deepEqual(await drainTrash(db(1000)), { removed: 1000, remaining: false });
  assert.deepEqual(await drainTrash(db(1001)), { removed: 1000, remaining: true });
});
test('kuyruk okunamaz ya da güncellenemezse başarı sayılmaz', async () => {
  await assert.rejects(drainTrash(db(3, { take: true })));
  await assert.rejects(drainTrash(db(3, { done: true })));
  await assert.rejects(drainTrash(db(3, { left: true })));
});
test('silinemeyen bir belge ötekileri bekletmez, kalan olduğu söylenir', async () => {
  assert.deepEqual(await drainTrash(db(51, { bad: ['p/0'] })), { removed: 50, remaining: true });
});
test('depo hiç çalışmıyorsa kısa sürede bırakır', async () => {
  const d = db(500, { down: true });
  assert.deepEqual(await drainTrash(d), { removed: 0, remaining: true });
  assert.ok(d.calls.remove <= 11, String(d.calls.remove));
});
