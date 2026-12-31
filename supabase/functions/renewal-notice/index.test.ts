// node --experimental-strip-types --test supabase/functions/renewal-notice/index.test.ts
import test from 'node:test';
import assert from 'node:assert/strict';
import { handle, post, run, willRenew, type Deps, type Row, type Send } from './index.ts';

const NOW = Date.parse('2027-11-26T07:10:00Z');
const P = 'com.clinicapp.uzman.solo.yearly';
const END = '2027-12-25T09:00:00Z';
const body = (x: Record<string, unknown> = {}, product = P) => ({ subscriber: { subscriptions: { [product]: { expires_date: END, store: 'app_store', period_type: 'normal', is_sandbox: false,
  unsubscribe_detected_at: null, billing_issues_detected_at: null, refunded_at: null, ...x } } } });
const row = (x: Partial<Row> = {}): Row => ({ subscription_id: 's1', notice_id: 'n1', retry: false, user_id: 'u1', product_id: P, amount: '11999.99', currency: 'TRY', plan_changed: false, ...x });
function fake(rows: Row[], o: { body?: any; email?: string | null; send?: Send } = {}) {
  const log = { mails: [] as { subject: string; text: string; html: string; to: string; id: string }[], done: [] as [string, boolean][] };
  const d: Deps = {
    take: async () => rows, subscriber: async () => ('body' in o ? o.body : body()), email: async () => (o.email === undefined ? 'uzman@ornek.com' : o.email),
    send: async (m, to, id) => { log.mails.push({ ...m, to, id }); return o.send ?? 'sent'; }, done: async (id, s) => { log.done.push([id, s]); },
  };
  return { d, log };
}

test('yenileme tarihi, tutar, iptal ve değiştirme yolu yazar; tanıtım yok; bir kez işaretlenir', async () => {
  const { d, log } = fake([row()]);
  assert.deepEqual(await run(d, NOW, false), { sent: 1, skipped: 0, failed: 0, unrecorded: 0 });
  const m = log.mails[0];
  assert.equal(m.subject, 'Yıllık üyeliğin 25 Aralık 2027 tarihinde yenilenecek');
  for (const s of ['Plan: Leikki Uzman Pro', 'Dönem: Yıllık', 'Yenileme tarihi: 25 Aralık 2027', 'Tutar: 11.999,99 TL / yıl', 'Ödeme: App Store', 'en az bir gün önce iptal et',
    'İptal etmek ya da planını değiştirmek için: iPhone', 'https://apps.apple.com/account/subscriptions', 'makbuz ya da fatura değildir']) assert.ok(m.text.includes(s), s);
  assert.ok(m.html.includes('tanıtım değildir') && m.html.includes('https://leikki.com.tr/uzman/assets/icon.png'));
  assert.ok(!/indirim|avantaj|fırsat|kampanya/i.test(m.text));
  assert.equal(m.id, 'yenileme-n1');
  assert.deepEqual(log.done, [['n1', true]]);
});

test('Google Play: kendi adı ve yolu', async () => {
  const p = 'com.clinicapp.uzman.clinic.yearly:yillik';
  const { d, log } = fake([row({ product_id: p })], { body: body({ store: 'play_store' }, p) });
  await run(d, NOW, false);
  assert.ok(log.mails[0].text.includes('Leikki Uzman Klinik') && log.mails[0].text.includes('play.google.com/store/account/subscriptions') && !log.mails[0].text.includes('App Store'));
});

test('tutar bilinmiyorsa ya da plan değişecekse tahmin yazılmaz', async () => {
  for (const x of [{ amount: null, currency: null }, { plan_changed: true }]) {
    const { d, log } = fake([row(x)]);
    await run(d, NOW, false);
    assert.ok(!log.mails[0].text.includes('Tutar:') && log.mails[0].text.includes('abonelikler sayfanda yazar'));
  }
});

test('mağazada iptal, iade, ödeme sorunu, deneme, deneme satın alması ya da uzak tarih: e-posta gitmez, kayıt bırakılır', async () => {
  for (const x of [{ unsubscribe_detected_at: END }, { refunded_at: END }, { billing_issues_detected_at: END }, { period_type: 'trial' }, { is_sandbox: true },
    { expires_date: '2028-01-25T09:00:00Z' }, { expires_date: '2027-11-27T09:00:00Z' }, { expires_date: null }, { store: 'promotional' }]) {
    const { d, log } = fake([row()], { body: body(x) });
    assert.deepEqual(await run(d, NOW, false), { sent: 0, skipped: 1, failed: 0, unrecorded: 0 }, JSON.stringify(x));
    assert.equal(log.mails.length, 0);
    assert.deepEqual(log.done, [['n1', false]]);
  }
});

test('aylık ürün hiçbir zaman gitmez', async () => {
  const p = 'com.clinicapp.uzman.solo.monthly';
  const { d, log } = fake([row({ product_id: p })], { body: body({}, p) });
  await run(d, NOW, false);
  assert.equal(log.mails.length, 0);
});

test('deneme satın alması yalnız test ayarında', () => {
  const b = body({ is_sandbox: true, expires_date: new Date(NOW + 1800000).toISOString() });
  assert.equal(willRenew(b, P, NOW, false), null);
  assert.equal(willRenew(b, P, NOW, true)?.store, 'APP_STORE');
});

test('hesap silinmişse ya da RevenueCat okunamazsa gitmez; kesin hata bırakılır, belirsiz sonuç bırakılmaz', async () => {
  for (const [o, done] of [[{ email: null }, [['n1', false]]], [{ body: undefined }, [['n1', false]]], [{ send: 'failed' }, [['n1', false]]], [{ send: 'unknown' }, []]] as [any, any][]) {
    const { d, log } = fake([row()], o);
    await run(d, NOW, false);
    assert.deepEqual(log.done, done);
  }
  const again = fake([row({ retry: true })], { send: 'failed' });
  await run(again.d, NOW, false);
  assert.deepEqual(again.log.done, []);
});

test('Resend yanıtı: 2xx gitti, 4xx gitmedi, 409, 5xx ve ağ hatası belirsiz', async () => {
  const q = { url: 'https://x.test', headers: {}, body: {} };
  for (const [s, r] of [[200, 'sent'], [422, 'failed'], [401, 'failed'], [409, 'unknown'], [500, 'unknown']] as [number, Send][]) {
    assert.equal(await post(q, (async () => new Response('', { status: s })) as any), r);
  }
  assert.equal(await post(q, (async () => { throw new Error('ağ'); }) as any), 'unknown');
});

test('anahtarsız çağrı ve kapalı ayar hiçbir kayda dokunmaz', async () => {
  const S = 'x'.repeat(24);
  const never = async () => { throw new Error('çağrılmamalı'); };
  const req = (h: Record<string, string> = {}) => new Request('https://x.test/', { method: 'POST', headers: h });
  assert.deepEqual(await (await handle(req(), S, '1', never)).json(), { skipped: true });
  assert.deepEqual(await (await handle(req({ 'x-push-secret': '' }), '', '1', never)).json(), { skipped: true });
  for (const f of ['', '0', 'true']) assert.deepEqual(await (await handle(req({ 'x-push-secret': S }), S, f, never)).json(), { skipped: 'kapalı' });
  assert.deepEqual(await (await handle(req({ 'x-push-secret': S }), S, '1', async () => fake([row()]).d, NOW)).json(), { sent: 1, skipped: 0, failed: 0, unrecorded: 0 });
});

test('bir kaydın yazılamaması ötekileri durdurmaz; yanıt başarısız sayılır', async () => {
  const { d, log } = fake([row(), row({ subscription_id: 's2', notice_id: 'n2', user_id: 'u2' })]);
  const done = d.done; d.done = async (id, s) => { if (id === 'n1') throw new Error('db'); return done(id, s); };
  assert.deepEqual(await run(d, NOW, false), { sent: 2, skipped: 0, failed: 0, unrecorded: 1 });
  assert.deepEqual([log.mails.map((m) => m.id), log.done], [['yenileme-n1', 'yenileme-n2'], [['n2', true]]]);
  assert.equal((await handle(new Request('https://x', { method: 'POST', headers: { 'x-push-secret': 'deneme-deneme-deneme-deneme' } }), 'deneme-deneme-deneme-deneme', '1', async () => d, NOW)).status, 502);
});
