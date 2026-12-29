// node --experimental-strip-types --test supabase/functions/signup-reminder/index.test.ts
import test from 'node:test';
import assert from 'node:assert/strict';
import { handle, mailRequest, post, reminderMail, run, type Deps, type Row, type Send } from './index.ts';

const row = (x: Partial<Row> = {}): Row => ({ user_id: 'u1', notice_id: 'n1', app: 'parent', ...x });
function fake(rows: Row[], o: { link?: { email: string; hash: string } | null; send?: Send; doneFails?: boolean } = {}) {
  const log = { mails: [] as { subject: string; text: string; html: string; to: string; app: string; key: string }[], links: [] as string[][], done: [] as [string, boolean][] };
  const d: Deps = {
    take: async () => rows,
    link: async (id, to) => { log.links.push([id, to]); return 'link' in o ? o.link! : { email: 'ayse@ornek.com', hash: 'abc123' }; },
    send: async (m, to, app, key) => { log.mails.push({ ...m, to, app, key }); return o.send ?? 'sent'; },
    done: async (id, s) => { log.done.push([id, s]); if (o.doneFails) throw new Error('done'); },
  };
  return { d, log };
}

test('Leikki: yalnız onay ister; tarih, silinme ve tanıtım yok; bir kez işaretlenir', async () => {
  const { d, log } = fake([row()]);
  assert.deepEqual(await run(d), { sent: 1, failed: 0, unknown: 0, unrecorded: 0 });
  const m = log.mails[0], url = 'https://ebeveyn.leikki.com.tr/auth?token_hash=abc123&type=email';
  assert.equal(m.subject, 'Leikki kaydını onayla');
  for (const s of ['Leikki kaydını tamamlamak için e-posta adresini onayla.', url, 'Kaydı sen açmadıysan']) assert.ok(m.text.includes(s), s);
  assert.ok(!/silin|son gün|kayıt tarihi|20\d\d/i.test(m.text + m.html.replace(/<style>[\s\S]*?<\/style>/, '')));
  assert.ok(m.html.includes(url.replace('&', '&amp;')) && m.html.includes('https://leikki.com.tr/img/apple-touch-icon.png') && !m.html.includes('Mercek'));
  assert.ok(!/indirim|avantaj|fırsat|kampanya|keşfet|kaçırma|ücretsiz/i.test(m.text));
  assert.deepEqual([m.to, m.key], ['ayse@ornek.com', 'kayit-n1']);
  assert.deepEqual(log.links, [['u1', 'https://ebeveyn.leikki.com.tr/auth']]);
  assert.deepEqual(log.done, [['n1', true]]);
});

test('Leikki Uzman: kendi adı, simgesi, adresi ve göndereni', async () => {
  const { d, log } = fake([row({ app: 'clinic' })]);
  await run(d);
  const m = log.mails[0];
  assert.equal(m.subject, 'Leikki Uzman kaydını onayla');
  assert.ok(m.text.includes('https://uzman.leikki.com.tr/auth?token_hash=abc123&type=email') && m.html.includes('https://leikki.com.tr/uzman/assets/icon.png'));
  const q = mailRequest(m, { to: 'a@b.c', app: 'clinic', mailFrom: 'davet@leikki.com.tr', idem: 'kayit-n1', key: 'k' });
  assert.equal(q.body.from, 'Leikki Uzman <noreply@leikki.com.tr>');
  assert.equal(q.headers['Idempotency-Key'], 'kayit-n1');
});

test('bağlantı HTML içine kaçışlı girer', () => {
  const m = reminderMail(row(), 'a"b&c');
  assert.ok(m.html.includes('token_hash=a%22b%26c&amp;type=email'));
});

test('bağlantı alınamazsa e-posta gitmez, ertesi güne kalır; belirsiz gönderim işaretlenmez; biri takılınca ötekiler sürer', async () => {
  const a = fake([row()], { link: null });
  assert.deepEqual(await run(a.d), { sent: 0, failed: 1, unknown: 0, unrecorded: 0 });
  assert.deepEqual([a.log.mails.length, a.log.done], [0, [['n1', false]]]);
  const b = fake([row()], { send: 'unknown' });
  assert.deepEqual(await run(b.d), { sent: 0, failed: 0, unknown: 1, unrecorded: 0 });
  assert.deepEqual(b.log.done, []);
  const c = fake([row(), row({ user_id: 'u2', notice_id: 'n2' })], { doneFails: true });
  assert.deepEqual(await run(c.d), { sent: 2, failed: 0, unknown: 0, unrecorded: 2 });
});

test('Resend yanıtı: önceki deneme gittiyse 409 gitti sayılır', async () => {
  const q = { url: 'https://x', headers: {}, body: {} };
  const f = (status: number, body: unknown = {}) => (async () => Response.json(body, { status })) as unknown as typeof fetch;
  assert.equal(await post(q, f(200)), 'sent');
  assert.equal(await post(q, f(409, { name: 'invalid_idempotent_request' })), 'sent');
  assert.equal(await post(q, f(409, { name: 'concurrent_idempotent_requests' })), 'unknown');
  assert.equal(await post(q, f(503)), 'unknown');
  assert.equal(await post(q, f(422)), 'failed');
  assert.equal(await post(q, (async () => { throw new Error('ağ'); }) as unknown as typeof fetch), 'unknown');
});

test('yetki ve açma anahtarı: kapalıyken veritabanından kayıt alınmaz', async () => {
  const secret = 'x'.repeat(20);
  const req = (h: Record<string, string> = {}, method = 'POST') => new Request('https://x', { method, headers: h });
  let asked = 0;
  const { d } = fake([row()]);
  const deps = async () => { asked++; return d; };
  assert.equal((await handle(req({}, 'GET'), secret, '1', deps)).status, 405);
  assert.deepEqual(await (await handle(req(), secret, '1', deps)).json(), { skipped: true });
  assert.deepEqual(await (await handle(req({ 'x-push-secret': 'yanlis' }), secret, '1', deps)).json(), { skipped: true });
  for (const flag of ['', '0', 'test']) assert.deepEqual(await (await handle(req({ 'x-push-secret': secret }), secret, flag, deps)).json(), { skipped: 'kapalı' });
  assert.equal(asked, 0);
  assert.deepEqual(await (await handle(req({ 'x-push-secret': secret }), secret, '1', deps)).json(), { sent: 1, failed: 0, unknown: 0, unrecorded: 0 });
  assert.equal((await handle(req({ 'x-push-secret': secret }), secret, '1', async () => null)).status, 200);
});

test('gönderildi kaydı yazılamazsa yanıt başarısız sayılır (sağlık denetimi görsün)', async () => {
  const c = fake([row()], { doneFails: true });
  assert.equal((await handle(new Request('https://x', { method: 'POST', headers: { 'x-push-secret': 'deneme-deneme-deneme-deneme' } }), 'deneme-deneme-deneme-deneme', '1', async () => c.d)).status, 502);
});
