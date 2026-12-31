// node --experimental-strip-types --test supabase/functions/billing-webhook/state.test.ts
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { affectedUsers, clinicAttribute, clinicSubs, fromSubscriber } from './state.ts';

const NOW = Date.parse('2026-11-01T00:00:00Z');
const one = (product: string, s: Record<string, unknown>) => ({ subscriber: { subscriptions: { [product]: s } } });

test('etkin aylık abonelik', () => {
  const r = fromSubscriber(one('parentapp.premium.monthly', { expires_date: '2026-11-20T00:00:00Z', store_transaction_id: 't1' }), NOW, false);
  assert.deepEqual(r, { billing: 'monthly', productId: 'parentapp.premium.monthly', transactionId: 't1',
    plan: 'premium', status: 'active', periodEnd: '2026-11-20T00:00:00Z', autoRenew: true });
});

test('yenileme kapalı: dönem sonuna kadar premium', () => {
  const r = fromSubscriber(one('parentapp.premium.yearly', { expires_date: '2027-01-01T00:00:00Z', unsubscribe_detected_at: '2026-10-30T00:00:00Z' }), NOW, false);
  assert.equal(r?.plan, 'premium');
  assert.equal(r?.status, 'canceled');
  assert.equal(r?.billing, 'yearly');
  assert.equal(r?.autoRenew, false);
});

test('ödeme sorunu, ek süre içinde', () => {
  const r = fromSubscriber(one('parentapp.premium.monthly', {
    expires_date: '2026-10-30T00:00:00Z', billing_issues_detected_at: '2026-10-30T00:00:00Z',
    grace_period_expires_date: '2026-11-15T00:00:00Z' }), NOW, false);
  assert.equal(r?.plan, 'premium');
  assert.equal(r?.status, 'grace');
  assert.equal(r?.periodEnd, '2026-11-15T00:00:00Z');
});

test('süresi dolmuş', () => {
  const r = fromSubscriber(one('parentapp.premium.monthly', { expires_date: '2026-10-01T00:00:00Z' }), NOW, false);
  assert.equal(r?.plan, 'free');
  assert.equal(r?.status, 'expired');
});

test('iade: hemen biter', () => {
  const r = fromSubscriber(one('parentapp.premium.monthly', { expires_date: '2026-11-20T00:00:00Z', refunded_at: '2026-10-31T00:00:00Z' }), NOW, false);
  assert.equal(r?.plan, 'free');
  assert.equal(r?.status, 'refunded');
});

test('sandbox yalnız izinliyse; başka ürün sayılmaz; en geç biten seçilir', () => {
  const body = { subscriber: { subscriptions: {
    'parentapp.premium.monthly': { expires_date: '2026-11-05T00:00:00Z' },
    'parentapp.premium.yearly': { expires_date: '2027-10-01T00:00:00Z', is_sandbox: true },
    'com.clinicapp.uzman.solo.monthly': { expires_date: '2028-01-01T00:00:00Z' },
  } } };
  assert.equal(fromSubscriber(body, NOW, false)?.productId, 'parentapp.premium.monthly');
  assert.equal(fromSubscriber(body, NOW, true)?.productId, 'parentapp.premium.yearly');
  assert.equal(fromSubscriber({ subscriber: { subscriptions: {} } }, NOW, false), null);
  assert.equal(fromSubscriber(null, NOW, false), null);
});

test('ek süre dönem bitmeden bildirildi: erişim ek sürenin sonuna kadar', () => {
  const g = { expires_date: '2026-11-05T00:00:00Z', billing_issues_detected_at: '2026-10-31T00:00:00Z', grace_period_expires_date: '2026-11-12T00:00:00Z' };
  const r = fromSubscriber(one('parentapp.premium.monthly', g), NOW, false);
  assert.deepEqual([r?.plan, r?.status, r?.periodEnd], ['premium', 'grace', '2026-11-12T00:00:00Z']);
  const [c] = clinicSubs(one('com.clinicapp.uzman.solo.monthly', g), NOW, false);
  assert.deepEqual([c.status, c.periodEnd], ['active', '2026-11-12T00:00:00Z']);
  // Geçmiş bir ek süre sonradan yenilenen dönemi kısaltmaz
  assert.equal(fromSubscriber(one('parentapp.premium.monthly', { expires_date: '2026-12-05T00:00:00Z', grace_period_expires_date: '2026-10-12T00:00:00Z' }), NOW, false)?.periodEnd, '2026-12-05T00:00:00Z');
});

test('iade edilmiş ya da bitmiş ürün, süren aboneliğin önüne geçmez', () => {
  const y = ['parentapp.premium.yearly', { expires_date: '2027-10-01T00:00:00Z', refunded_at: '2026-10-20T00:00:00Z' }] as const;
  const m = ['parentapp.premium.monthly', { expires_date: '2026-11-15T00:00:00Z' }] as const;
  for (const order of [[y, m], [m, y]]) {
    const r = fromSubscriber({ subscriber: { subscriptions: Object.fromEntries(order) } }, NOW, false);
    assert.deepEqual([r?.plan, r?.billing], ['premium', 'monthly']);
  }
});

test('ücretsiz deneme: premium, ama işlem kimliği yok (davet ödülü ilk ödemeyi bekler)', () => {
  const r = fromSubscriber(one('parentapp.premium.monthly', { expires_date: '2026-11-15T00:00:00Z', period_type: 'trial', store_transaction_id: 't9' }), NOW, false);
  assert.deepEqual([r?.plan, r?.transactionId], ['premium', null]);
});

test('TRANSFER iki tarafı da etkiler', () => {
  assert.deepEqual(affectedUsers({ type: 'TRANSFER', transferred_from: ['a'], transferred_to: ['b', 'a'] }), ['a', 'b']);
  assert.deepEqual(affectedUsers({ type: 'RENEWAL', app_user_id: 'x' }), ['x']);
});

test('ClinicApp: her klinik ürünü ayrı; ek süre etkin sayılır; aile ürünü karışmaz', () => {
  const body = { subscriber: { subscriptions: {
    'com.clinicapp.uzman.solo.monthly': { expires_date: '2026-10-01T00:00:00Z' },
    'com.clinicapp.uzman.clinic.monthly': { expires_date: '2026-10-30T00:00:00Z', billing_issues_detected_at: '2026-10-30T00:00:00Z',
      grace_period_expires_date: '2026-11-10T00:00:00Z' },
    'parentapp.premium.monthly': { expires_date: '2026-12-01T00:00:00Z' },
  } } };
  const r = clinicSubs(body, NOW, false);
  assert.deepEqual(r.map((x) => [x.productId, x.status]), [
    ['com.clinicapp.uzman.solo.monthly', 'expired'],
    ['com.clinicapp.uzman.clinic.monthly', 'active'],
  ]);
  assert.equal(r[1].periodEnd, '2026-11-10T00:00:00Z');
  assert.equal(fromSubscriber(body, NOW, false)?.productId, 'parentapp.premium.monthly');
});

test('ClinicApp: abone niteliği clinic_id (çalışma alanı); yoksa ya da bozuksa null', () => {
  const id = '3F2504E0-4F89-41D3-9A0C-0305E82C3301';
  const at = (v: unknown) => ({ subscriber: { subscriber_attributes: { clinic_id: { value: v, updated_at_ms: 1 } }, subscriptions: {} } });
  assert.equal(clinicAttribute(at(id)), id.toLowerCase());
  assert.equal(clinicAttribute(at('x')), null);
  assert.equal(clinicAttribute(at(42)), null);
  assert.equal(clinicAttribute({ subscriber: { subscriptions: {} } }), null);
  assert.equal(clinicAttribute(null), null);
});
