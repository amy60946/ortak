// node --experimental-strip-types --test supabase/functions/billing-webhook/apply.test.ts
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { reconcile } from './apply.ts';

const NOW = Date.parse('2026-12-28T12:00:00Z');
const A = '00000000-0000-4000-8000-00000000000a', B = '00000000-0000-4000-8000-00000000000b';
const K1 = '00000000-0000-4000-8000-0000000000c1', K2 = '00000000-0000-4000-8000-0000000000c2';
const SOLO = 'com.clinicapp.uzman.solo.monthly', CLINIC = 'com.clinicapp.uzman.clinic.monthly', AY = 'parentapp.premium.monthly';
type Row = Record<string, any>;

// supabase-js'in burada kullanılan kadarı: süzgeçler gerçekten uygulanır; `fail` tablosu okunurken hata döner
function fake(tables: Record<string, Row[]>, fail: string[] = []) {
  const calls: { fn: string; a: Row }[] = [];
  const from = (t: string) => {
    let r = [...(tables[t] ?? [])], one = false;
    const q: Row = {
      select: () => q, eq: (c: string, v: any) => { r = r.filter((x) => x[c] === v); return q; },
      neq: (c: string, v: any) => { r = r.filter((x) => x[c] !== v); return q; },
      in: (c: string, v: any[]) => { r = r.filter((x) => v.includes(x[c])); return q; },
      gt: (c: string, v: any) => { r = r.filter((x) => x[c] > v); return q; },
      like: (c: string, v: string) => { r = r.filter((x) => String(x[c]).startsWith(v.replace('%', ''))); return q; },
      limit: (n: number) => { r = r.slice(0, n); return q; }, maybeSingle: () => { one = true; return q; },
      then: (ok: any, no: any) => Promise.resolve(fail.includes(t) ? { data: null, error: { message: `${t} okunamadı` } } : { data: one ? r[0] ?? null : r, error: null }).then(ok, no),
    };
    return q;
  };
  return { calls, db: { from, rpc: async (fn: string, a: Row) => { calls.push({ fn, a }); return { data: null, error: fail.includes(fn) ? { message: fn } : null }; } } };
}
const body = (subs: Row, clinic?: string, at = NOW) => ({ request_date_ms: at,
  subscriber: { subscriptions: subs, subscriber_attributes: clinic ? { clinic_id: { value: clinic } } : {} } });
const run = (f: ReturnType<typeof fake>, bodies: Record<string, any>, users = [A], type = 'RENEWAL') =>
  reconcile(users, { type }, { db: f.db, read: async (u) => bodies[u], allowSandbox: false, now: () => NOW });
const quiet = async (fn: () => Promise<void>) => { const e = console.error; console.error = () => {}; try { await fn(); } finally { console.error = e; } };

const family = (cur?: Row) => ({ profiles: [{ id: A, family_id: 'F' }, { id: B, family_id: 'F' }], family_subscriptions: cur ? [{ family_id: 'F', ...cur }] : [] });

test('öteki ebeveynin boş ya da bitmiş kaydı süren aboneliği kapatmaz', async () => {
  for (const mine of [{}, { [AY]: { expires_date: '2026-11-01T00:00:00Z' } }]) {
    const f = fake(family({ source: 'store', plan: 'premium' }));
    assert.equal(await run(f, { [B]: body(mine), [A]: body({ [AY]: { expires_date: '2027-01-20T00:00:00Z', store_transaction_id: 't1' } }) }, [B]), true);
    assert.equal(f.calls.length, 1);
    assert.deepEqual([f.calls[0].a.p_plan, f.calls[0].a.p_transaction_id], ['premium', 't1']);
  }
});

test('ailede süren abonelik kalmadıysa kapanır; hiç aboneliği olmayan aile değişmez', async () => {
  const f = fake(family({ source: 'store', plan: 'premium' }));
  await run(f, { [A]: body({}), [B]: body({}) });
  assert.deepEqual([f.calls[0].a.p_plan, f.calls[0].a.p_status], ['free', 'expired']);
  const g = fake(family());
  await run(g, { [A]: body({}), [B]: body({}) });
  assert.equal(g.calls.length, 0);
  // Elle verilen premium sürerken mağaza kaydı yine kapanır; elle verileni sunucu ayrı saklar (set_family_subscription)
  const h = fake(family({ source: 'manual', plan: 'premium' }));
  await run(h, { [A]: body({}), [B]: body({}) });
  assert.deepEqual(h.calls.map((c) => [c.a.p_plan, c.a.p_source]), [['free', 'store']]);
});

test('iki ebeveynin aboneliği birlikte: kısa olan uzunu kısaltmaz; öteki okunamazsa ödeyen beklemez, olay yeniden denenir', async () => {
  const yil = body({ 'parentapp.premium.yearly': { expires_date: '2027-12-01T00:00:00Z', store_transaction_id: 'yil' } });
  const ay = body({ [AY]: { expires_date: '2027-01-28T00:00:00Z', store_transaction_id: 'ay' } });
  const f = fake(family({ source: 'store', plan: 'premium' }));
  assert.equal(await run(f, { [A]: yil, [B]: ay }, [B], 'INITIAL_PURCHASE'), true);
  assert.deepEqual(f.calls.map((c) => c.a.p_transaction_id), ['yil']);
  await quiet(async () => {
    const g = fake(family());
    assert.equal(await run(g, { [B]: ay }, [B], 'INITIAL_PURCHASE'), false);
    assert.deepEqual(g.calls.map((c) => c.a.p_transaction_id), ['ay']);
    const h = fake(family({ source: 'store', plan: 'premium', status: 'active', period_end: '2027-12-01T00:00:00Z' }));
    assert.equal(await run(h, { [B]: ay }, [B], 'RENEWAL'), false);
    assert.deepEqual(h.calls, [], 'okunamayan ebeveynin yıllık hakkı kısalmaz');
    const k = fake(family({ source: 'store', plan: 'premium', status: 'active', period_end: '2026-12-01T00:00:00Z' }));
    assert.equal(await run(k, { [B]: ay }, [B], 'RENEWAL'), false);
    assert.deepEqual(k.calls.map((c) => c.a.p_transaction_id), ['ay'], 'bitmiş hak engellemez');
  });
});

test('devir: yeni hesabın ailesi alır, eskisi bırakır', async () => {
  const f = fake({ profiles: [{ id: A, family_id: 'F1' }, { id: B, family_id: 'F2' }], family_subscriptions: [{ family_id: 'F1', source: 'store', plan: 'premium' }] });
  await run(f, { [A]: body({}), [B]: body({ [AY]: { expires_date: '2027-01-20T00:00:00Z' } }) }, [A, B], 'TRANSFER');
  assert.deepEqual(f.calls.map((c) => [c.a.p_family, c.a.p_plan]), [['F1', 'free'], ['F2', 'premium']]);
});

test('okuma zamanı yazmaya gider (geç gelen eski okuma sunucuda elenir)', async () => {
  const f = fake(family());
  await run(f, { [A]: body({ [AY]: { expires_date: '2027-01-20T00:00:00Z' } }, undefined, NOW - 5000) });
  assert.equal(f.calls[0].a.p_as_of, new Date(NOW - 5000).toISOString());
});

const clinics = (rows: Row[]) => ({ profiles: [], billing_subscriptions: rows, billing_plans: [{ id: 'solo_monthly', apple_product_id: SOLO }, { id: 'clinic_monthly', apple_product_id: CLINIC }],
  clinicians: [{ id: A, clinic_id: K1, role: 'owner' }], clinic_members: [K1, K2].map((c) => ({ clinic_id: c, clinician_id: A, role: 'owner', status: 'active' })) });
const sub = (o: Row) => ({ id: 1, source: 'revenuecat', external_id: `${A}:${SOLO}`, plan_id: 'solo_monthly', clinic_id: K1, status: 'active', period_end: '2027-01-10T00:00:00Z', ...o });
const live = { [SOLO]: { expires_date: '2027-01-28T00:00:00Z' } };

test('bitmiş üyelik aynı ürünle başka klinik için alındı: yeni kliniğe yazılır', async () => {
  const f = fake(clinics([sub({ status: 'expired', period_end: '2026-11-10T00:00:00Z' })]));
  assert.equal(await run(f, { [A]: body(live, K2) }), true);
  assert.deepEqual([f.calls[0].fn, f.calls[0].a.p_clinic_id, f.calls[0].a.p_status], ['billing_apply', K2, 'active']);
  // Hedef klinikte elle verilen hak sürse de satın alınan üyelik o kliniğe yazılır
  const g = fake(clinics([sub({ status: 'expired', period_end: '2026-11-10T00:00:00Z' }), { ...sub({ source: 'manual', external_id: 'elle', clinic_id: K2 }), id: 3 }]));
  assert.equal(await run(g, { [A]: body(live, K2) }), true);
  assert.equal(g.calls[0].a.p_clinic_id, K2);
});

test('süren üyelik, kendi üyeliği olan hedef ve sahibi olunmayan klinik: eski klinikte kalır', async () => {
  const old = sub({ status: 'expired', period_end: '2026-11-10T00:00:00Z' });
  const other = { ...sub({ external_id: `${A}:${CLINIC}`, plan_id: 'clinic_monthly', clinic_id: K2 }), id: 2 };
  for (const [rows, attr, subs] of [[[sub({})], K2, live], [[old, other], K2, { ...live, [CLINIC]: { expires_date: '2027-01-10T00:00:00Z' } }],
    [[old], '00000000-0000-4000-8000-0000000000c9', live], [[old], undefined, live]] as const) {
    const f = fake(clinics([...rows]));
    await run(f, { [A]: body(subs, attr) });
    assert.equal(f.calls.find((c) => c.a.p_external_id === `${A}:${SOLO}`)?.a.p_clinic_id, null);
  }
});

test('ilk alımda klinik niteliği; artık görünmeyen abonelik bugün biter', async () => {
  const f = fake(clinics([{ ...sub({ external_id: `${A}:${CLINIC}`, plan_id: 'clinic_monthly' }) }]));
  await run(f, { [A]: body(live, K2) });
  assert.deepEqual(f.calls.map((c) => [c.a.p_external_id.split(':')[1], c.a.p_status, c.a.p_clinic_id]), [[CLINIC, 'expired', null], [SOLO, 'active', K2]]);
});

test('her okumanın hatası 500 olur, ödeme sessizce kaybolmaz', () => quiet(async () => {
  for (const t of ['billing_subscriptions', 'billing_plans', 'clinic_members', 'profiles', 'billing_apply'])
    assert.equal(await run(fake({ ...clinics([]) }, [t]), { [A]: body(live, K2) }), false, t);
  assert.equal(await run(fake(family({ source: 'store', plan: 'premium' }), ['family_subscriptions']), { [A]: body({}), [B]: body({}) }), false);
  assert.equal(await run(fake(family({ source: 'store', plan: 'premium' })), { [A]: body({}) }), false, 'öteki ebeveynin kaydı okunamadı');
  assert.equal(await run(fake(family()), {}), false, 'RevenueCat okunamadı');
}));
