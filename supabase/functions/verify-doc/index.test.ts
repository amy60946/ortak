import test from 'node:test';
import assert from 'node:assert/strict';
import { drainTrash } from './index.ts';

function db(n: number, fail: { take?: boolean; done?: boolean } = {}) {
  let rows = Array.from({ length: n }, (_, i) => ({ id: i, path: `p/${i}` }));
  return {
    rpc: async (fn: string, a: { p_limit?: number; p_ids?: number[] }) => {
      if (fn === 'storage_trash_take') return fail.take ? { data: null, error: { message: 'x' } } : { data: rows.slice(0, a.p_limit), error: null };
      if (fail.done) return { error: { message: 'x' } };
      rows = rows.filter((r) => !a.p_ids!.includes(r.id));
      return { error: null };
    },
    storage: { from: () => ({ remove: async () => ({ error: null }) }) },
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
});
