// node --experimental-strip-types --test supabase/functions/kept-notice/index.test.ts
import test from 'node:test';
import assert from 'node:assert/strict';
import { handle, keptMail, mailRequest, post, run, trDate, type Deps, type Row, type Send } from './index.ts';

const row = (x: Partial<Row> = {}): Row => ({ notice_id: 'n1', user_id: 'u1', stage: 'first', keep_until: '2027-01-27T09:00:00Z', retry: false, ...x });
function fake(rows: Row[], o: { email?: string | null; send?: Send; doneFails?: boolean } = {}) {
  const log = { mails: [] as { subject: string; text: string; html: string; to: string; key: string }[], done: [] as [string, boolean][] };
  const d: Deps = {
    take: async () => rows,
    email: async () => ('email' in o ? o.email! : 'ece@ornek.com'),
    send: async (m, to, key) => { log.mails.push({ ...m, to, key }); return o.send ?? 'sent'; },
    done: async (id, s) => { log.done.push([id, s]); if (o.doneFails) throw new Error('done'); },
  };
  return { d, log };
}

test('ilk e-posta: tarih, salt okunur, kendin al; çocuk ve aile adı, tanıtım yok', async () => {
  const { d, log } = fake([row()]);
  assert.deepEqual(await run(d), { sent: 1, failed: 0, unknown: 0 });
  const m = log.mails[0];
  assert.equal(trDate('2027-01-27T09:00:00Z'), '27 Ocak 2027');
  assert.equal(m.subject, 'Notların 27 Ocak 2027 tarihine kadar açık');
  for (const s of ['hesabını ya da çocuğun profilini sildi', 'Aile verisine erişimin bitti', '27 Ocak 2027 tarihine kadar', 'salt okunur', 'PDF', 'sonra silinir'])
    assert.ok(m.text.includes(s), s);
  assert.ok(!m.html.includes('30 gün daha'), 'kalan süre 30 günden kısa olabilir: başlık tarihi yazar');
  assert.ok(m.text.includes("Leikki Uzman'da salt okunur"));
  assert.ok(!/indirim|kampanya|fırsat|ücretsiz|abonelik/i.test(m.text));
  assert.deepEqual([m.to, m.key], ['ece@ornek.com', 'kayit-sakla-n1']);
  assert.deepEqual(log.done, [['n1', true]]);
});

test('son e-posta: 3 gün kala, silinme tarihi', () => {
  const m = keptMail(row({ stage: 'last' }));
  assert.equal(m.subject, 'Notların 3 gün sonra silinecek');
  assert.ok(m.text.includes('27 Ocak 2027 tarihinde silinecek') && m.html.includes('3 gün sonra silinecek'));
  assert.ok(m.text.includes('Hesabını ya da çocuğun profilini silen bir aileye ait'));   // yalnız çocuk silinmiş olabilir
});

test('gönderen ve yanıt adresi MAIL_FROM alanından; Idempotency-Key aynı', () => {
  const q = mailRequest(keptMail(row()), { to: 'a@b.c', mailFrom: 'davet@ornek.com.tr', idem: 'kayit-sakla-n1', key: 'k' });
  assert.ok(q.body.from.endsWith('<noreply@ornek.com.tr>'));
  assert.equal(q.body.reply_to, 'destek@ornek.com.tr');
  assert.equal(q.headers['Idempotency-Key'], 'kayit-sakla-n1');
});

test('adres yoksa e-posta gitmez; belirsiz ve kesin gitmeyen işaretlenmez; biri takılınca ötekiler sürer', async () => {
  const a = fake([row()], { email: null });
  assert.deepEqual(await run(a.d), { sent: 0, failed: 1, unknown: 0 });
  assert.deepEqual([a.log.mails.length, a.log.done], [0, []]);
  const b = fake([row()], { send: 'unknown' });
  assert.deepEqual(await run(b.d), { sent: 0, failed: 0, unknown: 1 });
  assert.deepEqual(b.log.done, []);
  const c = fake([row(), row({ notice_id: 'n2' })], { doneFails: true });
  assert.deepEqual(await run(c.d), { sent: 2, failed: 0, unknown: 0 });
});

test('Resend yanıtı', async () => {
  const q = { url: 'https://x', headers: {}, body: {} };
  const f = (status: number, body: unknown = {}) => (async () => new Response(JSON.stringify(body), { status })) as unknown as typeof fetch;
  assert.equal(await post(q, f(200)), 'sent');
  assert.equal(await post(q, f(409, { name: 'invalid_idempotent_request' })), 'sent');
  assert.equal(await post(q, f(409, { name: 'concurrent_idempotent_requests' })), 'unknown');
  assert.equal(await post(q, f(503)), 'unknown');
  assert.equal(await post(q, f(422)), 'failed');
});

test('yetki ve açma anahtarı: kapalıyken veritabanından kayıt alınmaz', async () => {
  const secret = 'x'.repeat(20);
  const req = (h: Record<string, string> = {}, method = 'POST') => new Request('https://x', { method, headers: h });
  let asked = 0;
  const { d } = fake([row()]);
  const deps = async () => { asked++; return d; };
  assert.equal((await handle(req({}, 'GET'), secret, '1', deps)).status, 405);
  assert.deepEqual(await (await handle(req({ 'x-push-secret': 'yanlis' }), secret, '1', deps)).json(), { skipped: true });
  for (const flag of ['', '0']) assert.deepEqual(await (await handle(req({ 'x-push-secret': secret }), secret, flag, deps)).json(), { skipped: 'kapalı' });
  assert.equal(asked, 0);
  assert.deepEqual(await (await handle(req({ 'x-push-secret': secret }), secret, '1', deps)).json(), { sent: 1, failed: 0, unknown: 0 });
});
