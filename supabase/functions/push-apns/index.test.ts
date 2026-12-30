// push-apns: bildirimin telefona gönderim adımı. İşlevin kendisi çalışır; veritabanı, Apple ve Google yerine kayıt tutan taklitler konur.
// node --experimental-strip-types --test supabase/functions/push-apns/index.test.ts
import test from 'node:test';
import assert from 'node:assert/strict';
import { registerHooks } from 'node:module';

type Row = Record<string, any>;
const SECRET = 's'.repeat(24);
const HEX = (c: string) => c.repeat(64);
const state = { notifications: [] as Row[], push_tokens: [] as Row[], children: [] as Row[], claim: true as boolean, open: { data: true, error: null } as Row, claims: 0, sent: [] as Row[], reply: (_: Row): [number, string] => [200, ''] };

// supabase-js yerine: yalnız işlevin kullandığı zincir
function from(table: 'notifications' | 'push_tokens' | 'children') {
  const f: ((r: Row) => boolean)[] = [];
  let op = 'select', patch: Row = {}, head = false;
  const run = () => {
    const hit = state[table].filter((r) => f.every((x) => x(r)));
    if (op === 'update') hit.forEach((r) => Object.assign(r, patch));
    if (op === 'delete') state[table] = state[table].filter((r) => !hit.includes(r));
    return head ? { count: hit.length, data: null } : { data: hit };
  };
  const q: any = {
    select: (_: string, o?: Row) => { head = !!o?.head; return q; },
    update: (p: Row) => { op = 'update'; patch = p; return q; }, delete: () => { op = 'delete'; return q; },
    eq: (k: string, v: unknown) => { f.push((r) => r[k] === v); return q; },
    is: (k: string, v: unknown) => { f.push((r) => (r[k] ?? null) === v); return q; },
    gte: (k: string, v: string) => { f.push((r) => r[k] >= v); return q; },
    not: (k: string, _op: string, v: string) => { f.push((r) => !String(r[k]).startsWith(v.replace('%', ''))); return q; },
    maybeSingle: async () => ({ data: run().data?.[0] ?? null }),
    then: (ok: (x: unknown) => unknown, bad: (e: unknown) => unknown) => Promise.resolve(run()).then(ok, bad),
  };
  return q;
}
(globalThis as any).__db = { from, rpc: async (n: string) => { if (n === 'child_reminder_open') return state.open; assert.equal(n, 'child_push_claim'); state.claims++; return { data: state.claim, error: null }; } };
registerHooks({
  resolve: (s, c, next) => s.startsWith('jsr:') ? { url: 'data:text/javascript,export const createClient=()=>globalThis.__db', shortCircuit: true } : next(s, c),
});

const pem = async (alg: any, use: KeyUsage[]) => {
  const k = await crypto.subtle.generateKey(alg, true, use) as CryptoKeyPair;
  // Anahtar her koşuda yeniden üretilir, dosyada anahtar yoktur (işaret satırı ayrı kurulur: Gitleaks şablonu anahtar sanıyordu)
  const mark = (w: string) => `-----${w} PRIVATE KEY-----`;
  return [mark('BEGIN'), Buffer.from(await crypto.subtle.exportKey('pkcs8', k.privateKey)).toString('base64'), mark('END')].join('\n');
};
const env: Record<string, string> = {
  PUSH_SECRET: SECRET, PUSH_RETRY_MS: '1', APNS_KEY_ID: 'K', APNS_TEAM_ID: 'T', SUPABASE_URL: 'https://x.test', SUPABASE_SERVICE_ROLE_KEY: 'x',
  APNS_KEY_P8: await pem({ name: 'ECDSA', namedCurve: 'P-256' }, ['sign', 'verify']),
  FCM_SERVICE_ACCOUNT: JSON.stringify({ project_id: 'p', client_email: 'e@x.test',
    private_key: await pem({ name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' }, ['sign', 'verify']) }),
};
let handler: (r: Request) => Promise<Response> = async () => new Response();
(globalThis as any).Deno = { env: { get: (k: string) => env[k] }, serve: (h: typeof handler) => { handler = h; } };
globalThis.fetch = (async (url: string, init: any) => {
  if (url.startsWith('https://oauth2.')) return Response.json({ access_token: 'a' });
  const b = JSON.parse(init.body);
  const call = url.includes('fcm.') ? { via: 'android', token: b.message.token, body: b.message } :
    { via: new URL(url).host, token: url.split('/').pop(), topic: init.headers['apns-topic'], until: Number(init.headers['apns-expiration'] ?? 0) - Date.now() / 1000, body: b };
  state.sent.push(call);
  const [status, reason] = state.reply(call);
  if (status === 0) throw new Error('ağ');
  return new Response(status === 200 ? null : JSON.stringify({ reason, error: { status: reason } }), { status });
}) as typeof fetch;
console.log = () => {}; console.warn = () => {}; console.error = () => {};
await import('./index.ts');

let id = 0;
function world(n: Row, tokens: [string, string, string, string?][]) {
  Object.assign(state, { claim: true, open: { data: true, error: null }, claims: 0, sent: [], reply: () => [200, ''] });
  const row = { id: ++id, user_id: 'u1', app: 'parent', kind: 'task_done', title: 'Nazlı adımı tamamladı: Kitap oku', body: 'Onayını bekliyor.',
    data: { task_id: 't1' }, push: true, read_at: null, apns_sent_at: null, created_at: new Date().toISOString(), ...n };
  state.notifications = [row];
  state.push_tokens = tokens.map(([token, user_id, app, platform = 'ios']) => ({ token, user_id, app, platform }));
  return row;
}
const call = async (nid: unknown, secret = SECRET) => (await handler(new Request('https://x.test/', {
  method: 'POST', headers: { 'x-push-secret': secret }, body: JSON.stringify({ notification_id: nid }) }))).json();
const to = () => state.sent.map((s) => s.token);

test('ebeveyn: yalnız kendi Leikki cihazlarına (iPhone ve Android) gider; başka kişiye ve başka uygulamaya gitmez', async () => {
  const n = world({}, [[HEX('a'), 'u1', 'parent'], ['android-1', 'u1', 'parent', 'android'], [HEX('b'), 'u2', 'parent'], [HEX('c'), 'u1', 'clinic'], ['ExponentPushToken[x]', 'u1', 'parent']]);
  assert.deepEqual(await call(n.id), { sent: 2 });
  assert.deepEqual(to(), [HEX('a'), 'android-1']);
  assert.equal(state.sent[0].topic, 'com.parentapp.ios');
  assert.deepEqual(state.sent[0].body.aps, { alert: { title: n.title, body: n.body }, sound: 'default', badge: 1 });
  assert.deepEqual([state.sent[0].body.kind, state.sent[0].body.task_id, state.sent[0].body.notification_id], ['task_done', 't1', n.id]);
  assert.equal(state.sent[1].body.notification.title, n.title);
  assert.ok(state.sent[0].until < 0, 'ebeveyn bildirimi telefon açılınca da ulaşır (süre sınırı yok)');
});
test('uzman: Mercek kimliğiyle ve çocuğun kimliğiyle gider', async () => {
  const n = world({ app: 'clinic', kind: 'invite_child_updated', child_id: 'c1', data: { code: 'AB12CD' } }, [[HEX('c'), 'u1', 'clinic']]);
  await call(n.id);
  assert.equal(state.sent[0].topic, 'com.clinicapp.uzman');
  assert.deepEqual([state.sent[0].body.body.child_id, state.sent[0].body.child_id], ['c1', 'c1'], 'dokununca doğru danışan açılır');
});
test('uzman, davranış kaydı: birden çok çocukta ya da ad okunamazsa adsız gider', async () => {
  for (const child_id of [null, 'yok']) {
    const n = world({ app: 'clinic', kind: 'abc_event', title: 'Yeni davranış kaydı: Nazlı, Efe', body: 'Şiddet 4/5', child_id }, [[HEX('c'), 'u1', 'clinic']]);
    await call(n.id);
    assert.deepEqual(state.sent[0].body.aps.alert, { title: 'Yeni davranış kaydı', body: 'Görmek için dokun.' });
  }
});
test('uzman, davranış kaydı: iPhone ve Android bildiriminde yalnız konu ve çocuğun adı yazar; dokununca doğru danışan açılır', async () => {
  state.children = [{ id: 'c1', name: 'Nazlı' }];
  for (const [kind, title, body] of [['abc_event', 'Yeni davranış kaydı: Nazlı', 'Şiddet 4/5 · 🎤 sesli kayıt'],
    ['behavior_incident', 'Yeni davranış olayı: Kardeşine vurma', 'Ayşe yeni bir davranış olayı bildirdi.']]) {
    const n = world({ app: 'clinic', kind, title, body, child_id: 'c1', data: { incident_id: 'i1' } }, [[HEX('c'), 'u1', 'clinic'], ['android-2', 'u1', 'clinic', 'android']]);
    assert.deepEqual(await call(n.id), { sent: 2 });
    assert.deepEqual(state.sent[0].body.aps.alert, { title: 'Yeni davranış kaydı: Nazlı', body: 'Görmek için dokun.' });
    assert.deepEqual(state.sent[1].body.notification, state.sent[0].body.aps.alert);
    assert.doesNotMatch(JSON.stringify(state.sent), /Kardeşine|Ayşe|Şiddet|sesli/);
    assert.equal(state.sent[0].body.child_id, 'c1');
    assert.equal(n.title, title, 'uygulamadaki listenin metni değişmez');
  }
});
test('aynı bildirim ikinci kez, 10 dakikadan eski ya da yalnız uygulama içi olan gönderilmez', async () => {
  let n = world({}, [[HEX('a'), 'u1', 'parent']]);
  await call(n.id); assert.deepEqual(await call(n.id), { skipped: true }); assert.equal(state.sent.length, 1);
  n = world({ created_at: new Date(Date.now() - 11 * 60e3).toISOString() }, [[HEX('a'), 'u1', 'parent']]);
  assert.deepEqual(await call(n.id), { skipped: true });
  n = world({ push: false }, [[HEX('a'), 'u1', 'parent']]);
  await call(n.id); assert.equal(state.sent.length, 0);
});
test('gizli anahtar yanlışsa hiçbir şey gönderilmez, bildirim sahiplenilmez', async () => {
  const n = world({}, [[HEX('a'), 'u1', 'parent']]);
  assert.deepEqual(await call(n.id, 'yanlis'), { skipped: true });
  assert.equal(n.apns_sent_at, null); assert.equal(state.sent.length, 0);
});
test('çocuk haberi: genel metin; başlık, görev adı ve ek veri telefona gitmez', async () => {
  const n = world({ app: 'child', kind: 'task_approved', child_id: 'cocuk-kimligi', title: 'Aferin! Kitap oku onaylandı', body: '+5' }, [[HEX('d'), 'u1', 'child']]);
  assert.deepEqual(await call(n.id), { sent: 1 });
  assert.equal(state.sent[0].topic, 'com.gameapp.ios');
  assert.deepEqual(state.sent[0].body.aps.alert, { body: 'Adada yeni bir haber var!' });
  assert.doesNotMatch(JSON.stringify(state.sent[0].body), /Kitap|Aferin|t1|cocuk-kimligi/);
  assert.equal(state.claims, 1);
  assert.ok(Math.abs(state.sent[0].until - 3600) < 5, 'telefon kapalıysa en çok 1 saat bekler');
});
test('çocuk haberi: kapalı, sessiz saat ya da bugün gönderilmişse gitmez; telefon kaydı yoksa günün hakkı harcanmaz', async () => {
  let n = world({ app: 'child', kind: 'task_approved' }, [[HEX('d'), 'u1', 'child']]);
  state.claim = false; await call(n.id); assert.equal(state.sent.length, 0);
  n = world({ app: 'child', kind: 'task_approved' }, []);
  await call(n.id); assert.equal(state.claims, 0);
});
test('hatırlatma: kendi metniyle gider, günün haber hakkını harcamaz', async () => {
  const n = world({ app: 'child', kind: 'task_reminder', title: 'Hatırlatma', body: 'Akşam adımın seni bekliyor.', read_at: 'x' }, [[HEX('d'), 'u1', 'child']]);
  state.claim = false;
  assert.deepEqual(await call(n.id), { sent: 1 });
  assert.deepEqual(state.sent[0].body.aps, { alert: { body: 'Akşam adımın seni bekliyor.' }, sound: 'default' });
  assert.ok(Math.abs(state.sent[0].until - 3600) < 5, 'akşam hatırlatması gece ulaşmaz');
  assert.equal(state.sent[0].body.kind, 'task_reminder');   // dokununca Maceralar (oyun)
  assert.equal(state.claims, 0);
});
test('geçersiz cihaz silinir, geçici hatada kalır; bir cihazın hatası ötekini durdurmaz', async () => {
  const n = world({}, [[HEX('a'), 'u1', 'parent'], [HEX('b'), 'u1', 'parent'], [HEX('c'), 'u1', 'parent'], [HEX('e'), 'u1', 'parent'], ['android-1', 'u1', 'parent', 'android']]);
  state.reply = (c) => c.token === HEX('a') ? [410, 'Unregistered'] : c.token === HEX('b') ? [400, 'BadDeviceToken'] : c.token === HEX('c') ? [0, ''] : c.token === HEX('e') ? [503, 'ServiceUnavailable'] : [200, ''];
  assert.deepEqual(await call(n.id), { sent: 1 });
  assert.deepEqual(state.push_tokens.map((t) => t.token), [HEX('c'), HEX('e'), 'android-1']);
  assert.deepEqual(state.sent.filter((s) => s.token === HEX('b')).map((s) => s.via), ['api.push.apple.com', 'api.sandbox.push.apple.com']);
});
test('geçici hata bir kez daha denenir ve aynı etiketle gider; kalıcı hata yeniden denenmez', async () => {
  for (const bad of [[503, 'ServiceUnavailable'], [429, 'TooManyRequests'], [0, '']] as [number, string][]) {
    const n = world({}, [[HEX('a'), 'u1', 'parent'], ['android-1', 'u1', 'parent', 'android']]);
    const seen: Row = {};
    state.reply = (c) => (seen[c.token] = (seen[c.token] ?? 0) + 1) === 1 ? bad : [200, ''];
    assert.deepEqual(await call(n.id), { sent: 2 });
    assert.deepEqual(to(), [HEX('a'), HEX('a'), 'android-1', 'android-1']);
    assert.equal(state.sent[3].body.android.notification.tag, `n${n.id}`);
  }
  const n = world({}, [[HEX('a'), 'u1', 'parent']]);
  state.reply = () => [400, 'PayloadTooLarge'];
  assert.deepEqual(await call(n.id), { sent: 0 }); assert.equal(state.sent.length, 1);
});
test('gönderim sürerken başka hesaba geçen cihaza eski sahibin bildirimi gitmez, yeni kaydı silinmez', async () => {
  const n = world({}, [[HEX('a'), 'u1', 'parent'], [HEX('b'), 'u1', 'parent']]);
  state.reply = () => { state.push_tokens[1].user_id = 'u2'; return [200, '']; };
  assert.deepEqual(await call(n.id), { sent: 1 });
  assert.deepEqual(to(), [HEX('a')]);
  const m = world({}, [[HEX('a'), 'u1', 'parent']]);
  state.reply = () => { state.push_tokens[0].user_id = 'u2'; return [410, 'Unregistered']; };
  await call(m.id);
  assert.equal(state.push_tokens.length, 1);
});
test('ilk deneme hata aldı, beklerken paylaşım bitti: silinen bildirim yeniden denenmez', async () => {
  const n = world({ app: 'clinic', kind: 'abc_event' }, [[HEX('a'), 'u1', 'clinic']]);
  state.reply = () => { state.notifications = []; return [503, '']; };
  assert.deepEqual(await call(n.id), { sent: 0 });
  assert.equal(state.sent.length, 1);
});

test('Android: anahtar yalnız "kayıtlı değil" denince silinir, düz 404 cihazı düşürmez', async () => {
  for (const [reason, left] of [['NOT_FOUND', 1], ['UNREGISTERED', 0]] as const) {
    const n = world({}, [['android-1', 'u1', 'parent', 'android']]);
    state.reply = () => [404, reason];
    await call(n.id);
    assert.equal(state.push_tokens.length, left, reason);
  }
});
test('çocuk hatırlatması: sırada beklerken kapatıldıysa ya da sessiz saat başladıysa gitmez; denetim işlevi yoksa gider', async () => {
  const kid = () => world({ app: 'child', kind: 'task_reminder', body: 'Akşam: 2 adım' }, [[HEX('d'), 'u1', 'child']]);
  let n = kid(); state.open = { data: false, error: null };
  await call(n.id); assert.equal(state.sent.length, 0);
  n = kid(); state.open = { data: null, error: { code: 'PGRST202', message: 'yok' } };
  await call(n.id); assert.equal(state.sent.length, 1);
  // ayar okunamadıysa gönderilmez
  n = kid(); state.open = { data: null, error: { code: '57014', message: 'zaman aşımı' } };
  await call(n.id); assert.equal(state.sent.length, 0);
  // ilk deneme geçici hata aldı, yeniden denemeden önce sessiz saat başladı
  n = kid(); state.reply = () => { state.open = { data: false, error: null }; return [503, '']; };
  await call(n.id); assert.equal(state.sent.length, 1);
});
