// node --experimental-strip-types --test supabase/functions/billing-webhook/mail.test.ts
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { kindOf, mailAllowed, mailRequest, membershipMail, priceNote } from './mail.ts';

const NOW = Date.parse('2026-12-24T12:00:00Z');
const ev = (x: Record<string, unknown> = {}) => ({ id: 'E1', type: 'INITIAL_PURCHASE', product_id: 'com.clinicapp.uzman.solo.monthly', store: 'APP_STORE',
  environment: 'PRODUCTION', expiration_at_ms: Date.parse('2027-01-24T12:00:00Z'), price_in_purchased_currency: 1199.99, currency: 'TRY', ...x });
const get = (x: Record<string, unknown> = {}) => membershipMail(ev(x), NOW)!;

test('başlangıç: plan, dönem, gerçek tutar, yenileme günü, iptal yolu, makbuz notu; marka üstte', () => {
  const m = get();
  assert.equal(m.subject, 'Leikki Mercek Pro üyeliğin başladı');
  for (const s of ['Plan: Leikki Mercek Pro', 'Dönem: Aylık', 'Tutar: 1.199,99 TL / ay', 'Sonraki yenileme: 24 Ocak 2027', 'Ayarlar\u00A0›\u00A0adın\u00A0›\u00A0Abonelikler',
    'https://apps.apple.com/account/subscriptions', 'makbuz ya da fatura değildir']) assert.ok(m.text.includes(s), s);
  assert.ok(m.html.includes('https://mercek.leikki.com.tr/assets/icon.png') && m.html.includes('>Leikki Mercek</td>'));
});

test('tutar yoksa ya da sıfırsa satır yok (fiyat tahmin edilmez)', () => {
  for (const x of [{ price_in_purchased_currency: null }, { price_in_purchased_currency: 0 }, { currency: null }]) assert.ok(!get(x).text.includes('Tutar'));
});

test('Klinik yıllık, Google Play (temel plan ekiyle)', () => {
  const m = get({ product_id: 'com.clinicapp.uzman.clinic.yearly:yillik', store: 'PLAY_STORE', price_in_purchased_currency: 39999.99 });
  for (const s of ['Leikki Mercek Klinik', 'Yıllık', '39.999,99 TL / yıl', 'https://play.google.com/store/account/subscriptions']) assert.ok(m.text.includes(s), s);
  assert.ok(!m.text.includes('App Store'));
});

test('hangi olay hangi e-posta', () => {
  assert.equal(kindOf(ev({ type: 'RENEWAL' })), null);
  assert.equal(kindOf(ev({ type: 'CANCELLATION', cancel_reason: 'UNSUBSCRIBE' })), 'canceled');
  assert.equal(kindOf(ev({ type: 'CANCELLATION', cancel_reason: 'BILLING_ERROR' })), null);
  assert.equal(kindOf(ev({ type: 'CANCELLATION', cancel_reason: 'CUSTOMER_SUPPORT' })), 'refunded');
  assert.equal(kindOf(ev({ type: 'EXPIRATION', expiration_reason: 'UNSUBSCRIBE' })), 'ended');
  assert.equal(kindOf(ev({ type: 'EXPIRATION', expiration_reason: 'CUSTOMER_SUPPORT' })), null);
  assert.equal(kindOf(ev({ type: 'PRODUCT_CHANGE' })), null);
  assert.equal(kindOf(ev({ type: 'PRODUCT_CHANGE', new_product_id: 'com.clinicapp.uzman.clinic.monthly' })), 'changed');
  assert.equal(kindOf(ev({ type: 'TRANSFER' })), null);
});

test('iptal: son gün yazar, kayıtların silinmediğini söyler; dönem geçmişse e-posta yok', () => {
  const x = { type: 'CANCELLATION', cancel_reason: 'UNSUBSCRIBE' };
  assert.ok(get(x).text.includes('24 Ocak 2027 tarihine kadar açık') && get(x).text.includes('Kayıtların silinmez'));
  assert.equal(membershipMail(ev({ ...x, expiration_at_ms: NOW - 1 }), NOW), null);
});

test('ödeme sorunu: ek süre varsa son gün; kart bilgisi istenmez', () => {
  const m = get({ type: 'BILLING_ISSUE', grace_period_expiration_at_ms: Date.parse('2027-02-09T12:00:00Z') });
  assert.ok(m.text.includes('Açık kalacağı son gün: 9 Şubat 2027') && m.text.includes('Kart bilgini biz görmeyiz'));
  assert.ok(!get({ type: 'BILLING_ISSUE', grace_period_expiration_at_ms: null }).text.includes('son gün'));
});

test('Leikki (ebeveyn) ürünü, bilinmeyen ürün ve mağaza dışı kaynakta e-posta yok', () => {
  assert.equal(membershipMail(ev({ product_id: 'parentapp.premium.monthly' }), NOW), null);
  assert.equal(membershipMail(ev({ product_id: 'x' }), NOW), null);
  assert.equal(membershipMail(ev({ store: 'PROMOTIONAL' }), NOW), null);
});

test('anahtar: boşken kapalı; "1" yalnız gerçek; "test" deneme de', () => {
  assert.deepEqual([mailAllowed('', 'PRODUCTION'), mailAllowed('1', 'PRODUCTION'), mailAllowed('1', 'SANDBOX'), mailAllowed('test', 'SANDBOX'), mailAllowed('test', undefined)],
    [false, true, false, true, false]);
});

test('Resend isteği: gönderen adı Leikki Mercek, yanıt destek@, aynı olayda aynı anahtar', () => {
  const o = { to: 'uzman@example.com', mailFrom: 'davet@leikki.com.tr', eventId: 'E1', key: 'k' };
  const r = mailRequest(get(), o);
  assert.equal(r.body.from, 'Leikki Mercek <noreply@leikki.com.tr>');
  assert.equal(r.body.reply_to, 'destek@leikki.com.tr');
  assert.equal(r.headers['Idempotency-Key'], 'uyelik-E1');
  assert.deepEqual(mailRequest(get(), o), r);
});

test('saklanan tutar: yalnız olağan ödeme; indirimli dönemde ve denemede boş; plan değişikliği yeni ürünü taşır', () => {
  const P = 'com.clinicapp.uzman.solo.monthly';
  assert.deepEqual(priceNote(ev({ type: 'RENEWAL', period_type: 'NORMAL' })), { productId: P, amount: 1199.99, currency: 'TRY', nextProduct: null });
  for (const t of ['INTRO', 'TRIAL', 'PROMOTIONAL', undefined]) assert.equal(priceNote(ev({ period_type: t }))!.amount, null);
  assert.equal(priceNote(ev({ period_type: 'NORMAL', price_in_purchased_currency: 0 }))!.currency, null);
  assert.equal(priceNote(ev({ type: 'PRODUCT_CHANGE', new_product_id: 'com.clinicapp.uzman.solo.yearly' }))!.nextProduct, 'com.clinicapp.uzman.solo.yearly');
  for (const x of [{ type: 'CANCELLATION' }, { type: 'PRODUCT_CHANGE', new_product_id: 'baska' }, { product_id: 'parentapp.premium.yearly' }]) assert.equal(priceNote(ev(x)), null);
});
