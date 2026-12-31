// Çalıştır: node --experimental-strip-types --test supabase/functions/social/*.test.ts
import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  AUDIENCE, GITHUB_ISSUER, entry, feedbackComment, handle, metrics, notifyGithub, tiktokPhotoTitle, usageOf, type Deps, type Jwk, approveBody, changesBody, draftBody, groupOf, idempotencyKey, parseApproval, parsePaket, pickAccounts, summarize, warnings, bufferInput, dosyaTemizle, kayitlar,
} from './index.ts';

const good = () => ({
  id: '2026-11-01-uyku-rutini', baslik: 'Uyku rutini: 3 adım', video: 'https://media.zernio.com/v.mp4',
  platformlar: ['instagram', 'tiktok', 'youtube'],
  metin: { instagram: 'IG metni #uyku', tiktok: 'TikTok metni', youtube: 'YouTube açıklaması' },
  youtube_baslik: 'Uyku rutini: 3 adım', onerilen_zaman: '2026-11-01T20:30:00+03:00',
  yapay_zeka: true, ticari: false, kaynaklar: ['Mindell ve ark., 2015'],
  kontrol: { saglik_iddiasi_yok: true, cocuga_cagri_yok: true, gercek_cocuk_verisi_yok: true, muzik_telifsiz: true },
});
const NOW = new Date('2026-10-30T10:00:00Z');

test('geçerli paket: sürüm varsayılan 1, metinler kırpılır', () => {
  const r = parsePaket({ ...good(), metin: { ...good().metin, instagram: '  IG  ' } });
  assert.deepEqual(r.errors, []);
  assert.equal(r.paket!.surum, 1);
  assert.equal(r.paket!.metin.instagram, 'IG');
});

test('eksikler tek tek söylenir', () => {
  const raw: Record<string, unknown> = { ...good(), id: 'A B', video: 'http://x', platformlar: ['instagram', 'x'], metin: {},
    youtube_baslik: undefined, onerilen_zaman: '2026-11-01 20:30', kontrol: { saglik_iddiasi_yok: true } };
  delete raw.yapay_zeka;
  const e = parsePaket(raw).errors.join('\n');
  for (const s of ['id:', 'video:', '"x" desteklenmiyor', 'metin.instagram', 'onerilen_zaman', 'yapay_zeka', 'kontrol.cocuga_cagri_yok', 'kontrol.muzik_telifsiz'])
    assert.ok(e.includes(s), s);
  assert.ok(!e.includes('kontrol.saglik_iddiasi_yok'));
});

test('YouTube başlığı: gerekli, 100 karakter, açılı ayraç yok', () => {
  assert.ok(parsePaket({ ...good(), youtube_baslik: '' }).errors[0].startsWith('youtube_baslik'));
  assert.ok(parsePaket({ ...good(), youtube_baslik: 'a<b' }).errors[0].startsWith('youtube_baslik'));
  assert.deepEqual(parsePaket({ ...good(), platformlar: ['instagram'], youtube_baslik: '' }).errors, []);
});

test('uyarılar: sağlık/garanti/çocuğa çağrı; kaynaksız araştırma', () => {
  const p = parsePaket({ ...good(), kaynaklar: [], metin: { ...good().metin, instagram: 'Araştırmaya göre bu yöntem DEHB\'yi iyileştirir. Hemen indir!' } }).paket!;
  const w = warnings(p);
  assert.ok(w.includes('Tedavi / iyileştirme gibi okunabilecek ifade'));
  assert.ok(w.includes('Çocuğa doğrudan çağrı olabilir'));
  assert.ok(w.includes('Araştırmaya dayanıyor ama kaynak yok'));
  assert.deepEqual(warnings(parsePaket(good()).paket!), []);
});

test('taslak: isDraft, hesaplar, YZ etiketleri, TikTok onay alanları kapalı', () => {
  const p = parsePaket(good()).paket!;
  assert.throws(() => draftBody(p, { instagram: 'a1' }, 'r@s'), /bağlı hesap yok: tiktok, youtube/);
  const b = draftBody(p, { instagram: 'a1', tiktok: 'a2', youtube: 'a3' }, 'amy60946/marketing@abc1234', NOW);
  assert.equal(b.isDraft, true);
  assert.equal('scheduledFor' in b, false, 'taslağa saat verilmez');
  assert.equal(b.metadata.onerilen_zaman, '2026-11-01T20:30:00+03:00');
  assert.equal(summarize({ _id: 'x', status: 'draft', ...b }).scheduledFor, '2026-11-01T20:30:00+03:00', 'panel öneriyi görür');
  assert.equal(b.timezone, 'Europe/Istanbul');
  const by = Object.fromEntries(b.platforms.map((x) => [x.platform, x]));
  assert.equal(by.instagram.accountId, 'a1');
  assert.equal(by.instagram.platformSpecificData.isAiGenerated, true);
  assert.equal(by.tiktok.platformSpecificData.videoMadeWithAi, true);
  assert.equal(by.tiktok.platformSpecificData.contentPreviewConfirmed, false);
  assert.equal(by.tiktok.platformSpecificData.expressConsentGiven, false);
  assert.equal(by.tiktok.platformSpecificData.commercialContentType, 'none');
  assert.equal(by.youtube.platformSpecificData.madeForKids, false);
  assert.equal(by.youtube.platformSpecificData.containsSyntheticMedia, true);
  assert.equal(by.youtube.platformSpecificData.title, 'Uyku rutini: 3 adım');
  assert.equal(b.metadata.kaynak, 'marketing');
  assert.equal(b.metadata.durum, 'onay_bekliyor');
  assert.equal(b.metadata.gonderim, NOW.toISOString());
});

test('onay: gelecekte saat, platform ve metin; YZ seçimi zorunlu', () => {
  const ok = { scheduledFor: '2026-10-30T20:00:00+03:00', platforms: ['instagram'], captions: { instagram: 'x' }, yapay_zeka: false };
  assert.deepEqual(parseApproval(ok, NOW).errors, []);
  assert.match(parseApproval({ ...ok, scheduledFor: '2026-10-30T10:01:00Z' }, NOW).errors[0], /2 dakika/);
  assert.match(parseApproval({ ...ok, scheduledFor: '2027-06-01T10:00:00Z' }, NOW).errors[0], /180 gün/);
  assert.match(parseApproval({ ...ok, captions: {} }, NOW).errors[0], /instagram metni boş/);
  assert.match(parseApproval({ ...ok, yapay_zeka: undefined }, NOW).errors[0], /Yapay zekâ/);
  assert.match(parseApproval({ ...ok, platforms: [] }, NOW).errors[0], /En az bir/);
});

test('onay gövdesi: planlı, düzeltilmiş metin, TikTok önizleme + rıza açık, eski metadata korunur', () => {
  const p = parsePaket(good()).paket!;
  const draft = { _id: 'p1', status: 'draft', ...draftBody(p, { instagram: 'a1', tiktok: 'a2', youtube: 'a3' }, 'r', NOW) };
  const a = parseApproval({ scheduledFor: '2026-10-31T18:00:00+03:00', platforms: ['tiktok', 'youtube'],
    captions: { tiktok: 'Düzeltilmiş', youtube: 'Açıklama' }, yapay_zeka: false }, NOW).approval!;
  const b = approveBody(draft, a, NOW);
  assert.equal(b.isDraft, false);
  assert.deepEqual(b.platforms.map((x) => x.platform), ['tiktok', 'youtube']);
  const tt = b.platforms[0];
  assert.equal(tt.accountId, 'a2');
  assert.equal(tt.customContent, 'Düzeltilmiş');
  assert.equal(tt.platformSpecificData.contentPreviewConfirmed, true);
  assert.equal(tt.platformSpecificData.expressConsentGiven, true);
  assert.equal(tt.platformSpecificData.videoMadeWithAi, false);
  assert.equal(b.platforms[1].platformSpecificData.title, 'Uyku rutini: 3 adım');
  assert.equal(b.metadata.durum, 'onaylandi');
  assert.equal(b.metadata.paket, '2026-11-01-uyku-rutini');
  // taslakta olmayan platform eklenemez (hesap yok)
  const a2 = parseApproval({ ...a, platforms: ['facebook'], captions: { facebook: 'x' } }, NOW).approval!;
  assert.throws(() => approveBody(draft, a2, NOW), /hesabı yok: facebook/);
  // hesap nesne olarak gelirse de çalışır
  const d2 = { ...draft, platforms: [{ platform: 'tiktok', accountId: { _id: 'a9' } }] };
  const a3 = parseApproval({ ...a, platforms: ['tiktok'], captions: { tiktok: 'x' } }, NOW).approval!;
  assert.equal(approveBody(d2, a3, NOW).platforms[0].accountId, 'a9');
});

test('düzeltme isteği: not metadata\'ya, durum düzeltme; servisin defter alanları geri gönderilmez', () => {
  const b = changesBody({ metadata: { paket: 'x', durum: 'onay_bekliyor', usageCounted: true, hidden: false } }, '  kaynak ekle ', NOW);
  assert.deepEqual(b.metadata, { paket: 'x', durum: 'duzeltme', duzeltme_notu: 'kaynak ekle', duzeltme: NOW.toISOString() });
});

test('gruplar ve özet', () => {
  assert.equal(groupOf({ status: 'draft', metadata: {} }), 'onay');
  assert.equal(groupOf({ status: 'draft', metadata: { durum: 'duzeltme' } }), 'duzeltme');
  assert.equal(groupOf({ status: 'scheduled' }), 'planli');
  assert.equal(groupOf({ status: 'published' }), 'yayinda');
  assert.equal(groupOf({ status: 'partial', platforms: [{ status: 'published' }, { status: 'failed' }] }), 'sorun');
  assert.equal(groupOf({ status: 'failed' }), 'sorun');
  const s = summarize({ _id: 'p1', status: 'published', title: 'T', mediaItems: [{ url: 'https://v' }], content: 'genel',
    metadata: { kaynak: 'marketing', paket: 'x', yapay_zeka: true, uyarilar: ['u'] },
    platforms: [{ platform: 'instagram', status: 'published', platformPostUrl: 'https://ig/p' }, { platform: 'tiktok', customContent: 'tt' }] });
  assert.equal(s.fromMarketing, true);
  assert.equal(s.ai, true);
  assert.equal(s.video, 'https://v');
  assert.equal(s.platforms[0].caption, 'genel');
  assert.equal(s.platforms[1].caption, 'tt');
  assert.equal(s.platforms[0].url, 'https://ig/p');
});

test('hesap seçimi: yeniden bağlanması gereken ve kapalı hesap atlanır', () => {
  assert.deepEqual(pickAccounts([
    { _id: 'x1', platform: 'instagram', isActive: true, needsReconnection: true },
    { _id: 'x2', platform: 'instagram', isActive: true },
    { _id: 'x3', platform: 'tiktok', isActive: true, enabled: false },
    { _id: 'x4', platform: 'twitter', isActive: true },
  ]), { instagram: 'x2' });
});

test('aynı paket + sürüm aynı anahtarı verir (UUID biçimi)', async () => {
  const a = await idempotencyKey('x', 1);
  assert.equal(a, await idempotencyKey('x', 1));
  assert.notEqual(a, await idempotencyKey('x', 2));
  assert.match(a, /^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
});

// --- İstekler (sahte paylaşım servisi, gerçek RSA imzalı GitHub kimliği) ---

const enc = (o: unknown) => Buffer.from(JSON.stringify(o)).toString('base64url');

async function keys() {
  const k = await crypto.subtle.generateKey({ name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' }, true, ['sign', 'verify']);
  const pub = { ...(await crypto.subtle.exportKey('jwk', k.publicKey)), kid: 'k1' } as Jwk;
  const sign = async (claims: Record<string, unknown>, kid = 'k1') => {
    const h = enc({ alg: 'RS256', kid, typ: 'JWT' });
    const p = enc({ iss: GITHUB_ISSUER, aud: AUDIENCE, repository: 'amy60946/marketing', ref: 'refs/heads/main', sha: 'abcdef1234',
                    exp: NOW.getTime() / 1000 + 300, nbf: NOW.getTime() / 1000 - 10, ...claims });
    const s = new Uint8Array(await crypto.subtle.sign('RSASSA-PKCS1-v1_5', k.privateKey, new TextEncoder().encode(`${h}.${p}`)));
    return `${h}.${p}.${Buffer.from(s).toString('base64url')}`;
  };
  return { pub, sign };
}

// Bellekte sahte paylaşım servisi
function fakeZernio() {
  const posts = new Map<string, any>();
  const calls: string[] = [];
  let n = 0;
  const accounts = [
    { _id: 'acc_ig', platform: 'instagram', username: 'pofi', isActive: true },
    { _id: 'acc_tt', platform: 'tiktok', username: 'pofi', isActive: true },
    { _id: 'acc_yt', platform: 'youtube', username: 'Pofi', isActive: true, needsReconnection: true },
  ];
  const zernio: Deps['zernio'] = async (method, path, body, headers) => {
    calls.push(`${method} ${path}${headers?.['Idempotency-Key'] ? ' +key' : ''}`);
    const m = /^\/v1\/posts\/([^/?]+)$/.exec(path);
    if (method === 'GET' && path === '/v1/accounts') return { status: 200, data: { accounts } };
    if (method === 'POST' && path === '/v1/media/presign') return { status: 200, data: { uploadUrl: 'https://up/1', publicUrl: 'https://media/1.mp4' } };
    if (method === 'GET' && path.startsWith('/v1/posts?')) return { status: 200, data: { posts: [...posts.values()].reverse() } };
    if (method === 'POST' && path === '/v1/posts') {
      const id = `p${++n}`;
      const post = { _id: id, status: (body as any).isDraft ? 'draft' : 'scheduled', createdAt: NOW.toISOString(), ...(body as any) };
      posts.set(id, post);
      return { status: 200, data: { post } };
    }
    if (m && method === 'GET') return posts.has(m[1]) ? { status: 200, data: { post: posts.get(m[1]) } } : { status: 404, data: { error: 'Post not found' } };
    if (m && method === 'PUT') {
      const p = { ...posts.get(m[1]), ...(body as any) };
      if ((body as any).isDraft === false) p.status = 'scheduled';
      posts.set(m[1], p);
      return { status: 200, data: { post: p } };
    }
    if (m && method === 'DELETE') { posts.delete(m[1]); return { status: 200, data: {} }; }
    if (method === 'GET' && path.startsWith('/v1/analytics')) return { status: 200, data: { analytics: { views: 120, likes: 9 } } };
    return { status: 400, data: { error: `beklenmeyen ${method} ${path}` } };
  };
  return { zernio, posts, calls, accounts };
}

async function setup(role: string | null = 'owner') {
  const k = await keys();
  const z = fakeZernio();
  const logs: any[] = [];
  const deps: Deps = {
    zernio: z.zernio,
    checkAdmin: async (action, ref = null, reason = null, after = null, dry = true) => {
      if (!role) throw new Error('Yetkisiz');
      if (action !== 'view' && role !== 'owner') throw new Error(`Bu işlem için rolün yetmiyor (${role})`);
      if (action !== 'view' && String(reason ?? '').trim().length < 3) throw new Error('Gerekçe yaz (en az 3 harf)');
      if (!dry) logs.push({ action, ref, reason, after });
      return role;
    },
    githubKeys: async () => [k.pub],
    repo: 'amy60946/marketing',
    now: () => NOW,
  };
  const told: { kind: string; text: string }[] = [];
  const gh = async (body: unknown, claims = {}) => handle(`Bearer ${await k.sign(claims)}`, body, deps);
  const admin = (body: unknown) => handle('Bearer supabase-admin-jwt', body, deps);
  return { k, z, logs, deps, gh, admin, told };
}

test('oturumsuz istek reddedilir', async () => {
  const { deps } = await setup();
  assert.equal((await handle('', { action: 'overview' }, deps)).status, 401);
});

test('GitHub kimliği: yalnız marketing deposu, ana dal, doğru kitle, geçerli imza', async () => {
  const s = await setup();
  assert.equal((await s.gh({ action: 'status' })).status, 200);
  assert.match((await s.gh({ action: 'status' }, { repository: 'baskasi/marketing' })).body.error, /Depo yetkili değil/);
  assert.match((await s.gh({ action: 'status' }, { ref: 'refs/heads/deneme' })).body.error, /ana daldan/);
  assert.match((await s.gh({ action: 'status' }, { aud: 'baska' })).body.error, /kitle/);
  assert.match((await s.gh({ action: 'status' }, { exp: NOW.getTime() / 1000 - 120 })).body.error, /süresi dolmuş/);
  const other = await keys();   // başka anahtarla imzalanmış, aynı kid
  assert.match((await handle(`Bearer ${await other.sign({})}`, { action: 'status' }, s.deps)).body.error, /İmza geçersiz/);
  const t = await s.k.sign({});
  const [h, , sig] = t.split('.');
  const forged = `${h}.${enc({ iss: GITHUB_ISSUER, aud: AUDIENCE, repository: 'amy60946/marketing', ref: 'refs/heads/main', exp: 9e9 })}.${sig}`;
  assert.equal((await handle(`Bearer ${forged}`, { action: 'status' }, s.deps)).status, 403);
});

test('Marketing yalnız upload/submit/status yapar; panel işlemleri yapamaz', async () => {
  const s = await setup();
  for (const action of ['approve', 'delete', 'overview', 'request_changes'])
    assert.equal((await s.gh({ action, id: 'p1', reason: 'neden olmasın' })).status, 403, action);
  assert.equal((await s.admin({ action: 'submit', paket: good() })).status, 403);
});

test('upload: tür ve boyut denetlenir, servis bağlantısı döner', async () => {
  const s = await setup();
  assert.equal((await s.gh({ action: 'upload', filename: 'a.exe', contentType: 'application/x-msdownload', size: 10 })).status, 400);
  assert.equal((await s.gh({ action: 'upload', filename: 'v.mp4', contentType: 'video/mp4', size: 0 })).status, 400);
  const r = await s.gh({ action: 'upload', filename: 'v ü.mp4', contentType: 'video/mp4', size: 1234 });
  assert.deepEqual(r.body, { uploadUrl: 'https://up/1', publicUrl: 'https://media/1.mp4' });
});

test('submit: kurala uymayan paket hata listesiyle döner; bağlı olmayan hesap söylenir', async () => {
  const s = await setup();
  const bad = await s.gh({ action: 'submit', paket: { ...good(), kontrol: {} } });
  assert.equal(bad.status, 400);
  assert.ok(bad.body.errors.length >= 4);
  // YouTube hesabı yeniden bağlanmalı → taslak açılmaz
  const r = await s.gh({ action: 'submit', paket: good() });
  assert.equal(r.status, 400);
  assert.match(r.body.error, /bağlı hesap yok: youtube/);
});

test('uçtan uca: taslak → panelde düzeltme → yeni sürüm eskisini siler → onay → planlı + denetim', async () => {
  const s = await setup();
  const paket = { ...good(), platformlar: ['instagram', 'tiktok'], metin: { instagram: 'IG', tiktok: 'TT' } };
  const r1 = await s.gh({ action: 'submit', paket });
  assert.equal(r1.status, 200, JSON.stringify(r1.body));
  assert.ok(s.z.calls.includes('POST /v1/posts +key'));
  assert.equal(s.z.posts.get(r1.body.id).status, 'draft');
  // aynı sürüm ikinci kez: yeni taslak açılmaz
  const again = await s.gh({ action: 'submit', paket });
  assert.equal(again.body.id, r1.body.id);
  assert.equal(again.body.existing, true);

  const ov = await s.admin({ action: 'overview' });
  assert.equal(ov.status, 200);
  assert.equal(ov.body.role, 'owner');
  assert.deepEqual(ov.body.accounts.map((a: any) => [a.platform, a.ok]), [['instagram', true], ['tiktok', true], ['youtube', false]]);
  assert.equal(ov.body.posts[0].group, 'onay');

  assert.equal((await s.admin({ action: 'request_changes', id: r1.body.id, reason: 'ok' })).status, 400);   // kısa gerekçe
  const ch = await s.admin({ action: 'request_changes', id: r1.body.id, reason: 'Kaynak ekle, ilk cümle uzun' });
  assert.equal(ch.status, 200);
  assert.equal(ch.body.post.group, 'duzeltme');
  const st = await s.gh({ action: 'status' });
  assert.equal(st.body.posts[0].changesNote, 'Kaynak ekle, ilk cümle uzun');

  const r2 = await s.gh({ action: 'submit', paket: { ...paket, surum: 2 } });
  assert.equal(r2.status, 200);
  assert.equal(s.z.posts.has(r1.body.id), false, 'eski sürüm silindi');

  const ap = { action: 'approve', id: r2.body.id, reason: 'Kurallara uygun', scheduledFor: '2026-10-30T20:00:00+03:00',
               platforms: ['instagram', 'tiktok'], captions: { instagram: 'IG son', tiktok: 'TT' }, yapay_zeka: true };
  assert.equal((await s.admin({ ...ap, scheduledFor: '2026-10-30T09:00:00Z' })).status, 400);   // geçmiş saat
  const ok = await s.admin(ap);
  assert.equal(ok.status, 200, JSON.stringify(ok.body));
  assert.equal(ok.body.post.group, 'planli');
  const stored = s.z.posts.get(r2.body.id);
  assert.equal(stored.platforms.find((p: any) => p.platform === 'tiktok').platformSpecificData.expressConsentGiven, true);
  assert.equal(stored.platforms.find((p: any) => p.platform === 'instagram').customContent, 'IG son');
  assert.deepEqual(s.logs.map((l) => l.action), ['request_changes', 'approve']);
  assert.equal(s.logs[1].after.scheduledFor, '2026-10-30T20:00:00+03:00');

  // planlanmış sürüm yeniden gönderilemez; onaylı taslak yeniden onaylanamaz
  assert.equal((await s.gh({ action: 'submit', paket: { ...paket, surum: 2 } })).status, 409);
  assert.equal((await s.admin(ap)).status, 409);
});

test('silme: yayındaki gönderi silinmez; taslak silinir ve kaydedilir', async () => {
  const s = await setup();
  s.z.posts.set('pub1', { _id: 'pub1', status: 'published', platforms: [], metadata: {} });
  s.z.posts.set('dr1', { _id: 'dr1', status: 'draft', platforms: [], metadata: { paket: 'x' } });
  assert.equal((await s.admin({ action: 'delete', id: 'pub1', reason: 'yanlış' })).status, 409);
  const r = await s.admin({ action: 'delete', id: 'dr1', reason: 'vazgeçildi' });
  assert.equal(r.status, 200);
  assert.equal(s.z.posts.has('dr1'), false);
  assert.deepEqual(s.logs[0].after, { status: 'draft', paket: 'x' });
  assert.equal((await s.admin({ action: 'delete', id: '../x', reason: 'vazgeçildi' })).status, 400);
});

test('yetki: viewer görür ama onaylayamaz; admin olmayan göremez', async () => {
  const v = await setup('viewer');
  assert.equal((await v.admin({ action: 'overview' })).status, 200);
  v.z.posts.set('dr1', { _id: 'dr1', status: 'draft', platforms: [], metadata: {} });
  const r = await v.admin({ action: 'delete', id: 'dr1', reason: 'vazgeçildi' });
  assert.equal(r.status, 403);
  assert.equal(v.z.posts.has('dr1'), true);
  const n = await setup(null);
  assert.equal((await n.admin({ action: 'overview' })).status, 403);
});

test('yayımlananlara sonuç sayıları eklenir', async () => {
  const s = await setup();
  s.z.posts.set('pub1', { _id: 'pub1', status: 'published', platforms: [], metadata: { kaynak: 'marketing' } });
  const st = await s.gh({ action: 'status' });
  assert.equal(st.body.posts[0].stats.views, 120);
  assert.equal(st.body.posts[0].stats.likes, 9);
  assert.equal(st.body.posts[0].measuredAt, NOW.toISOString());
  assert.deepEqual(st.body.posts[0].statsByPlatform, []);
});

test('geri bildirim yorumu: düzeltme notu alıntılanır, sonraki sürüm söylenir, makine satırı var', () => {
  const post = { _id: 'p9', title: 'T', metadata: { kaynak: 'marketing', paket: 'deneme-1', surum: 1, usageCounted: true } };
  const t = feedbackComment('duzeltme', post, { note: 'Açıklamadan YZ satırını çıkar\nkısa olsun' });
  assert.ok(t.startsWith('✏️ **Düzeltme istendi** · `deneme-1` sürüm 1'));
  assert.ok(t.includes('> Açıklamadan YZ satırını çıkar\n> kısa olsun'));
  assert.ok(t.includes('`"surum": 2`'));
  assert.ok(t.endsWith('<!-- paylasim:{"olay":"duzeltme","id":"p9","paket":"deneme-1","surum":1} -->'));
  assert.ok(feedbackComment('onay', post, { scheduledFor: '2026-10-29T20:30:00+03:00', platforms: ['instagram', 'tiktok'] })
    .includes('Yayın: 2026-10-29T20:30:00+03:00 · instagram, tiktok'));
  assert.ok(feedbackComment('silindi', post, { note: 'vazgeçildi' }).includes('> vazgeçildi'));
});

test('panel olayı Marketing\'e bildirilir; bildirim hatası işlemi bozmaz; anahtar yoksa bildirim kapalı', async () => {
  const s = await setup();
  const paket = { ...good(), platformlar: ['instagram', 'tiktok'], metin: { instagram: 'IG', tiktok: 'TT' } };
  // anahtar yok → notify null
  const r0 = await s.gh({ action: 'submit', paket });
  const n0 = await s.admin({ action: 'request_changes', id: r0.body.id, reason: 'Kaynak ekle' });
  assert.equal(n0.status, 200);
  assert.equal(n0.body.notify, null);
  // anahtar var → yorum
  s.deps.notify = async (kind, text) => { s.told.push({ kind, text }); };
  const r1 = await s.gh({ action: 'submit', paket: { ...paket, surum: 2 } });
  const n1 = await s.admin({ action: 'request_changes', id: r1.body.id, reason: 'İlk cümle uzun' });
  assert.deepEqual(n1.body.notify, { ok: true });
  assert.equal(s.told[0].kind, 'duzeltme');
  assert.ok(s.told[0].text.includes('> İlk cümle uzun'));
  assert.ok(s.told[0].text.includes('`"surum": 3`'));
  // onay da bildirilir
  const r2 = await s.gh({ action: 'submit', paket: { ...paket, surum: 3 } });
  const ap = await s.admin({ action: 'approve', id: r2.body.id, reason: 'Uygun', scheduledFor: '2026-10-30T20:00:00+03:00',
    platforms: ['instagram'], captions: { instagram: 'IG' }, yapay_zeka: true });
  assert.deepEqual(ap.body.notify, { ok: true });
  assert.equal(s.told[1].kind, 'onay');
  // GitHub hatası: işlem yine başarılı, panel nedenini görür
  s.deps.notify = async () => { throw new Error('GitHub 401 (anahtar ya da yetki)'); };
  s.z.posts.set('dr9', { _id: 'dr9', status: 'draft', platforms: [], metadata: { kaynak: 'marketing', paket: 'x' } });
  const del = await s.admin({ action: 'delete', id: 'dr9', reason: 'vazgeçildi' });
  assert.equal(del.status, 200);
  assert.deepEqual(del.body.notify, { ok: false, error: 'GitHub 401 (anahtar ya da yetki)' });
  // Zernio'da elle açılmış gönderi Marketing'e bildirilmez
  s.z.posts.set('dr10', { _id: 'dr10', status: 'draft', platforms: [], metadata: {} });
  assert.equal((await s.admin({ action: 'delete', id: 'dr10', reason: 'vazgeçildi' })).body.notify, null);
});

test('GitHub bildirimi: açık geri bildirim PR\'ını bulur, yorum yazar, iş akışını çalıştırır; PR yoksa söyler', async () => {
  const real = globalThis.fetch;
  const calls: string[] = [];
  let prs: unknown[] = [{ number: 7 }];
  globalThis.fetch = (async (url: string, init?: RequestInit) => {
    calls.push(`${init?.method ?? 'GET'} ${url} ${(init?.headers as Record<string, string>)?.Authorization ?? ''} ${init?.body ?? ''}`);
    if (url.includes('/pulls?')) return new Response(JSON.stringify(prs), { status: 200 });
    if (url.endsWith('/comments')) return new Response('{}', { status: 201 });
    return new Response(null, { status: 204 });
  }) as typeof fetch;
  try {
    await notifyGithub('tok', 'amy60946/marketing')('duzeltme', 'not');
    assert.equal(calls[0], 'GET https://api.github.com/repos/amy60946/marketing/pulls?state=open&head=amy60946:paylasim-geri-bildirim Bearer tok ');
    assert.equal(calls[1], 'POST https://api.github.com/repos/amy60946/marketing/issues/7/comments Bearer tok {"body":"not"}');
    assert.equal(calls[2], 'POST https://api.github.com/repos/amy60946/marketing/actions/workflows/paylasim.yml/dispatches Bearer tok {"ref":"main"}');
    prs = [];
    await assert.rejects(notifyGithub('tok', 'amy60946/marketing')('duzeltme', 'not'), /açık geri bildirim PR'ı yok/);
  } finally {
    globalThis.fetch = real;
  }
});

const img = (n: number) => Array.from({ length: n }, (_, i) => `https://media.zernio.com/${String(i + 1).padStart(2, '0')}.jpg`);
const base = () => { const g = good() as Record<string, unknown>; delete g.video; delete g.youtube_baslik; return g; };

test('kaydırmalı: 2–20 görsel (Facebook varsa 10), yalnız Instagram/TikTok/Facebook, video olmaz', () => {
  const k = { ...base(), tur: 'kaydirmali', gorseller: img(5), platformlar: ['instagram', 'tiktok'], metin: { instagram: 'IG', tiktok: 'TT' } };
  assert.deepEqual(parsePaket(k).errors, []);
  assert.match(parsePaket({ ...k, gorseller: img(1) }).errors.join(), /2–20 görsel \(1\)/);
  assert.match(parsePaket({ ...k, gorseller: img(21) }).errors.join(), /2–20/);
  assert.match(parsePaket({ ...k, gorseller: img(11), platformlar: ['facebook'], metin: { facebook: 'x' } }).errors.join(), /2–10/);
  assert.match(parsePaket({ ...k, platformlar: ['youtube'], metin: { youtube: 'x' }, youtube_baslik: 'y' }).errors.join(), /"youtube" kaydirmali türünde yok/);
  assert.match(parsePaket({ ...k, video: 'https://v.mp4' }).errors.join(), /kaydırmalıda olmaz/);
  assert.match(parsePaket({ ...k, tur: 'slayt' }).errors.join(), /tur: video, kaydirmali, hikaye/);
});

test('kaydırmalı taslak: görseller sırayla; TikTok fotoğraf (başlık 90, tam metin açıklamada, düet/YZ alanı yok)', () => {
  const long = 'Akşam rutini için beş küçük adım: hepsi birlikte ve sırayla, telaşsız, oyun gibi; sonunda kitap var ve ışıklar kısılır\nİkinci satır';
  const p = parsePaket({ ...base(), tur: 'kaydirmali', gorseller: img(3), platformlar: ['instagram', 'tiktok'], metin: { instagram: 'IG', tiktok: long } }).paket!;
  const b = draftBody(p, { instagram: 'a1', tiktok: 'a2' }, 'r', NOW);
  assert.deepEqual(b.mediaItems, img(3).map((url) => ({ type: 'image', url })));
  const tt = b.platforms.find((x) => x.platform === 'tiktok')!;
  assert.equal(tt.customContent!.length, 90);
  assert.ok(tt.customContent!.endsWith('…'));
  assert.equal((tt.platformSpecificData as Record<string, unknown>).description, long);
  assert.equal((tt.platformSpecificData as Record<string, unknown>).mediaType, 'photo');
  assert.equal('allowDuet' in tt.platformSpecificData, false);
  assert.equal('videoMadeWithAi' in tt.platformSpecificData, false);
  const ig = b.platforms.find((x) => x.platform === 'instagram')!;
  assert.equal('shareToFeed' in ig.platformSpecificData, false);
  assert.equal(b.metadata.tur, 'kaydirmali');
  // onay: TikTok rıza alanları açılır, panelde tam metin görünür
  const draft = { _id: 'k1', status: 'draft', ...b };
  const sm = summarize(draft);
  assert.equal(sm.tur, 'kaydirmali');
  assert.deepEqual(sm.images, img(3));
  assert.equal(sm.video, null);
  assert.equal(sm.platforms.find((x) => x.platform === 'tiktok')!.caption, long);
  const a = parseApproval({ scheduledFor: '2026-10-30T20:00:00+03:00', platforms: ['tiktok'], captions: { tiktok: 'Kısa' }, yapay_zeka: false }, NOW, 'kaydirmali').approval!;
  const ap = approveBody(draft, a, NOW).platforms[0];
  assert.equal(ap.customContent, 'Kısa');
  assert.equal((ap.platformSpecificData as Record<string, unknown>).expressConsentGiven, true);
  assert.equal((ap.platformSpecificData as Record<string, unknown>).description, 'Kısa');
  assert.equal(tiktokPhotoTitle('kısa'), 'kısa');
});

test('hikâye: tek medya, metinsiz, yalnız Instagram/Facebook; onayda metin istenmez', () => {
  const h = { ...base(), tur: 'hikaye', gorseller: img(1), platformlar: ['instagram'], metin: {} };
  assert.deepEqual(parsePaket(h).errors, []);
  assert.match(parsePaket({ ...h, gorseller: img(2) }).errors.join(), /tek video ya da tek görsel/);
  assert.match(parsePaket({ ...h, gorseller: [] }).errors.join(), /tek video ya da tek görsel/);
  assert.match(parsePaket({ ...h, platformlar: ['tiktok'] }).errors.join(), /"tiktok" hikaye türünde yok/);
  const p = parsePaket({ ...h, gorseller: [], video: 'https://media.zernio.com/h.mp4', metin: { instagram: 'yok sayılır' } }).paket!;
  const b = draftBody(p, { instagram: 'a1' }, 'r', NOW);
  assert.deepEqual(b.mediaItems, [{ type: 'video', url: 'https://media.zernio.com/h.mp4' }]);
  assert.equal('content' in b, false);
  assert.deepEqual(b.platforms[0], { platform: 'instagram', accountId: 'a1', platformSpecificData: { contentType: 'story', isAiGenerated: true } });
  assert.deepEqual(parseApproval({ scheduledFor: '2026-10-30T20:00:00+03:00', platforms: ['instagram'], captions: {}, yapay_zeka: false }, NOW, 'hikaye').errors, []);
  assert.match(parseApproval({ scheduledFor: '2026-10-30T20:00:00+03:00', platforms: ['instagram'], captions: {}, yapay_zeka: false }, NOW).errors.join(), /instagram metni boş/);
  assert.deepEqual(entry('facebook', 'f1', undefined, { yapay_zeka: false, ticari: false, tur: 'hikaye' }, true),
    { platform: 'facebook', accountId: 'f1', platformSpecificData: { contentType: 'story' } });
});

test('gönderi hakkı özeti', () => {
  assert.deepEqual(usageOf({ planName: 'Free', billingAnchorDay: 28, hasAccess: true, limits: { uploads: 20 }, usage: { uploads: 4, lastReset: '2026-10-28T00:00:00Z' } }),
    { plan: 'Free', used: 4, limit: 20, resetDay: 28, lastReset: '2026-10-28T00:00:00Z', access: true, accounts: null, spendCents: null, creditCents: null });
  assert.deepEqual(usageOf({ planName: 'Usage-Based', billingSystem: 'metronome', hasAccess: true, limits: { uploads: -1, profiles: -1 },
    usage: { connectedAccounts: 2 }, spend: { currentPeriodCents: 0, creditsRemainingCents: 500 } }),
    { plan: 'Usage-Based', used: null, limit: null, resetDay: null, lastReset: null, access: true, accounts: 2, spendCents: 0, creditCents: 500 });
  assert.equal(usageOf({ planName: 'Usage', limits: { uploads: -1 }, usage: {} })!.limit, null);   // sınırsız
  assert.equal(usageOf(null), null);
});

test('ölçümler: eksik alan null, sayılar korunur', () => {
  assert.deepEqual(metrics({ views: 241, likes: 2, shares: 1, saves: 1, reach: 180, igReelsAvgWatchTime: 4300, reelsSkipRate: 41.5 }),
    { views: 241, reach: 180, impressions: null, likes: 2, comments: 0, shares: 1, saves: 1, avgWatchMs: 4300, totalWatchMs: null,
      skipRate: 41.5, completionRate: null, follows: null, profileViews: null });
  assert.equal(metrics(null), null);
});

test('taslakta saat: servisin yazdığı oluşturulma anı değil, paketin önerisi', () => {
  const d = { _id: 'd1', status: 'draft', scheduledFor: '2026-10-30T14:20:00.000Z', metadata: { onerilen_zaman: '2026-10-31T21:00:00+03:00' } };
  assert.equal(summarize(d).scheduledFor, '2026-10-31T21:00:00+03:00');
  assert.equal(summarize({ ...d, metadata: {} }).scheduledFor, null);
  assert.equal(summarize({ ...d, status: 'scheduled' }).scheduledFor, '2026-10-30T14:20:00.000Z');
});

test('denetim kaydı işlemden önce: kayıt yazılamazsa Zernio çağrılmaz, işlem olmazsa ikinci kayıt', async () => {
  const s = await setup();
  const r = await s.gh({ action: 'submit', paket: { ...good(), platformlar: ['instagram', 'tiktok'], metin: { instagram: 'IG', tiktok: 'TT' } } });
  const ap = { action: 'approve', id: r.body.id, reason: 'Kurallara uygun', scheduledFor: '2026-10-30T20:00:00+03:00', platforms: ['instagram', 'tiktok'], captions: { instagram: 'IG', tiktok: 'TT' }, yapay_zeka: true };
  const check = s.deps.checkAdmin;
  s.deps.checkAdmin = async (a, ref, reason, after, dry) => { if (dry === false) throw new Error('veritabanı yok'); return check(a, ref, reason, after, dry); };
  const n = s.z.calls.filter((c) => c.startsWith('PUT')).length;
  assert.ok((await s.admin(ap)).status >= 400);
  assert.equal(s.z.calls.filter((c) => c.startsWith('PUT')).length, n);
  assert.equal(s.z.posts.get(r.body.id).status, 'draft');
  s.deps.checkAdmin = check;
  const real = s.deps.zernio;
  s.deps.zernio = async (m, p, b, h) => (m === 'PUT' ? { status: 502, data: { error: 'okunamayan yanıt' } } : real(m, p, b, h));
  assert.equal((await s.admin(ap)).status, 502);
  assert.deepEqual(s.logs.map((l) => [l.action, l.after?.sonuc ?? null]), [['approve', null], ['approve', 'olmadı']]);
  // yanıt kaybolduysa ama gönderi planlandıysa başarı sayılır
  s.deps.zernio = async (m, p, b, h) => { const x = await real(m, p, b, h); return m === 'PUT' ? { status: 502, data: {} } : x; };
  const ok = await s.admin(ap);
  assert.deepEqual([ok.status, ok.body.post.group], [200, 'planli']);
});

test('200 dönen ama taslağı değiştirmeyen onay başarı sayılmaz', async () => {
  const s = await setup();
  const r = await s.gh({ action: 'submit', paket: { ...good(), platformlar: ['instagram', 'tiktok'], metin: { instagram: 'IG', tiktok: 'TT' } } });
  const real = s.deps.zernio;
  s.deps.zernio = async (m, p, b, h) => (m === 'PUT' ? { status: 200, data: {} } : real(m, p, b, h));
  const x = await s.admin({ action: 'approve', id: r.body.id, reason: 'Kurallara uygun', scheduledFor: '2026-10-30T20:00:00+03:00', platforms: ['instagram', 'tiktok'], captions: { instagram: 'IG', tiktok: 'TT' }, yapay_zeka: true });
  assert.equal(x.status, 502);
});

test('eski taslak ilk denemede silinemezse yinelenen gönderimde silinir', async () => {
  const s = await setup();
  const iki = { ...good(), platformlar: ['instagram', 'tiktok'], metin: { instagram: 'IG', tiktok: 'TT' } };
  const v1 = await s.gh({ action: 'submit', paket: iki });
  const real = s.deps.zernio;
  s.deps.zernio = async (m, p, b, h) => (m === 'DELETE' ? { status: 503, data: { error: 'meşgul' } } : real(m, p, b, h));
  assert.equal((await s.gh({ action: 'submit', paket: { ...iki, surum: 2 } })).status, 502);
  s.deps.zernio = real;
  const again = await s.gh({ action: 'submit', paket: { ...iki, surum: 2 } });
  assert.deepEqual([again.status, again.body.existing, s.z.posts.has(v1.body.id)], [200, true, false]);
});

test('onaydan sonra "olmadı" durumundaki gönderi ve önceki düzeltme notu başarı sayılmaz', async () => {
  const s = await setup();
  const r = await s.gh({ action: 'submit', paket: { ...good(), platformlar: ['instagram', 'tiktok'], metin: { instagram: 'IG', tiktok: 'TT' } } });
  const ap = { action: 'approve', id: r.body.id, reason: 'Kurallara uygun', scheduledFor: '2026-10-30T20:00:00+03:00', platforms: ['instagram', 'tiktok'], captions: { instagram: 'IG', tiktok: 'TT' }, yapay_zeka: true };
  const real = s.deps.zernio;
  assert.equal((await s.admin({ action: 'request_changes', id: r.body.id, reason: 'ilk not' })).status, 200);
  s.deps.zernio = async (m, p, b, h) => (m === 'PUT' ? { status: 502, data: {} } : real(m, p, b, h));
  s.deps.now = () => new Date(NOW.getTime() + 60000);
  assert.equal((await s.admin({ action: 'request_changes', id: r.body.id, reason: 'ikinci not' })).status, 502);
  s.deps.zernio = async (m, p, b, h) => { const x = await real(m, p, b, h); if (m === 'PUT') { s.z.posts.get(r.body.id).status = 'failed'; return { status: 502, data: {} }; } return x; };
  assert.equal((await s.admin(ap)).status, 502);
});

// --- Buffer (Instagram, TikTok, YouTube): sahte Buffer ve sahte kayıt, gerçek akış ---
function fakeBuffer() {
  const ch = (id: string, service: string, type = 'business') => ({ id, name: `${service}_ad`, service, type, isDisconnected: false, isLocked: false, isQueuePaused: false });
  const s = { posts: new Map<string, any>(), calls: [] as string[], uploads: [] as string[], channels: [ch('c_ig', 'instagram'), ch('c_tt', 'tiktok'), ch('c_yt', 'youtube'), ch('c_th', 'threads')],
              fail: null as null | string, failOn: null as null | string, lost: false, status: 'ready', polls: ['ready'], limitOn: null as null | string, naps: 0 };
  let n = 0;
  const data = (d: unknown) => ({ status: 200, data: { data: d } });
  const buffer: Deps['buffer'] = {
    sleep: async () => { s.naps++; },
    upload: async (url) => { s.uploads.push(url); return { status: 200, data: { id: `as${s.uploads.length}`, status: s.status } }; },
    gql: async (q, v: any) => {
      const op = /organizations/.test(q) ? 'account' : /channels\(/.test(q) ? 'channels' : /createPost/.test(q) ? 'create' : /deletePost/.test(q) ? 'delete' : /assets\(input/.test(q) ? 'assets' : 'posts';
      s.calls.push(op);
      if (s.fail === op) return { status: 429, data: {} };
      if (op === 'account') return data({ account: { organizations: [{ id: 'org1' }] } });
      if (op === 'channels') return data({ channels: s.channels });
      if (op === 'assets') return data({ assets: { edges: [{ node: { id: v.i.ids[0], status: s.polls.shift() ?? 'processing' } }] } });
      if (op === 'delete') { if (!s.posts.delete(v.i.id)) return data({ deletePost: { message: 'yok' } }); return data({ deletePost: { id: v.i.id } }); }
      if (op === 'create') {
        if (s.limitOn === v.i.channelId) return data({ createPost: { __typename: 'LimitReachedError', message: 'limit' } });
        const p = { id: `b${++n}`, status: 'scheduled', ...v.i };
        s.posts.set(p.id, p);
        if (s.lost) throw new Error('ağ');
        return data({ createPost: { post: p } });
      }
      const f = v.i.filter;
      return data({ posts: { edges: [...s.posts.values()].filter((p) => f.channelIds.includes(p.channelId) && (!f.status || f.status.includes(p.status)) && (!f.dueAt || p.dueAt === f.dueAt.start)).map((node) => ({ node })) } });
    },
  };
  return { s, buffer };
}
function fakeKayit(now: () => Date) {
  const rows = new Map<string, any>();
  const k = { rows, bozuk: 0 };
  const kayit: Deps['kayit'] = {
    list: async () => structuredClone([...rows.values()].reverse()),
    get: async (id) => structuredClone(rows.get(id) ?? null),
    add: async (id, post) => { if (!rows.has(id)) rows.set(id, structuredClone({ ...post, _id: id, _rev: 0, status: 'draft', createdAt: now().toISOString() })); return structuredClone(rows.get(id)); },
    put: async (old, next) => {
      if (k.bozuk && --k.bozuk === 0) throw new Error('veritabanı yanıt vermedi');
      if (rows.get(old._id)?._rev !== old._rev) return null;
      rows.set(old._id, structuredClone({ ...old, ...next, _id: old._id, _rev: old._rev + 1 }));
      return structuredClone(rows.get(old._id));
    },
    del: async (old) => rows.get(old._id)?._rev === old._rev && rows.delete(old._id),
  };
  return { k, kayit };
}
async function withB(paket: any = good()) {
  const x = await setup();
  const { s, buffer } = fakeBuffer();
  const { k, kayit } = fakeKayit(() => x.deps.now());
  x.deps.buffer = buffer; x.deps.kayit = kayit;
  const sub = await x.gh({ action: 'submit', paket });
  const id = sub.body.id as string;
  const ap = (over = {}) => x.admin({ action: 'approve', id, reason: 'Kurallara uygun', scheduledFor: '2026-10-30T20:00:00+03:00', platforms: ['instagram', 'tiktok', 'youtube'],
    captions: { instagram: 'IG', tiktok: 'TT', youtube: 'YT' }, yapay_zeka: true, ...over });
  const view = async () => (await x.admin({ action: 'overview' })).body;
  const plan = () => [...s.posts.values()].filter((p) => p.status === 'scheduled').map((p) => p.channelId).sort();
  return { ...x, s, k, sub, id, ap, view, plan };
}

test('Buffer: taslak kendi kaydımızda durur; onaydan önce Buffer\'a, hiçbir zaman Zernio\'ya gönderi gitmez', async () => {
  const x = await withB();
  assert.equal(x.sub.status, 200, JSON.stringify(x.sub.body));
  assert.match(x.id, /^[0-9a-f-]{36}$/);
  assert.equal(x.z.posts.size, 0);
  assert.equal(x.s.posts.size + x.s.uploads.length, 0);
  const v = await x.view();
  assert.equal(v.posts[0].group, 'onay');
  assert.deepEqual(v.posts[0].platforms.map((p: any) => [p.platform, p.status]), good().platformlar.map((p: string) => [p, 'draft']));
  assert.deepEqual(v.accounts.slice(0, 3).map((a: any) => [a.platform, a.username, a.ok]), [['instagram', 'instagram_ad', true], ['tiktok', 'tiktok_ad', true], ['youtube', 'youtube_ad', true]]);
  assert.equal(v.accounts.filter((a: any) => a.platform === 'instagram').length, 1);
  // aynı sürüm yeniden gelirse aynı kayıt; yeni sürüm eskisini kaldırır
  assert.equal((await x.gh({ action: 'submit', paket: good() })).body.id, x.id);
  const yeni = await x.gh({ action: 'submit', paket: { ...good(), surum: 2 } });
  assert.equal(yeni.status, 200, JSON.stringify(yeni.body));
  assert.notEqual(yeni.body.id, x.id);
  assert.deepEqual([...x.k.rows.keys()], [yeni.body.id]);
});

test('Buffer: onayda üçü aynı saate planlanır, medya bir kez kopyalanır, etiketler doğru', async () => {
  const x = await withB();
  const r = await x.ap();
  assert.equal(r.status, 200, JSON.stringify(r.body));
  assert.equal(r.body.post.group, 'planli');
  assert.equal(x.s.uploads.length, 1);
  const by = Object.fromEntries([...x.s.posts.values()].map((p) => [p.channelId, p]));
  assert.deepEqual(Object.keys(by).sort(), ['c_ig', 'c_tt', 'c_yt']);
  for (const p of Object.values(by) as any[]) assert.deepEqual([p.dueAt, p.mode, p.schedulingType, p.assets], ['2026-10-30T17:00:00.000Z', 'customScheduled', 'automatic', [{ video: { id: 'as1' } }]]);
  assert.deepEqual([by.c_ig.text, by.c_ig.metadata], ['IG', { instagram: { type: 'reel', shouldShareToFeed: true, isAiGenerated: true } }]);
  assert.deepEqual([by.c_yt.text, by.c_yt.metadata.youtube.madeForKids, by.c_yt.metadata.youtube.title, by.c_yt.metadata.youtube.categoryId], ['YT', false, good().youtube_baslik, '27']);
  assert.equal(by.c_tt.metadata.tiktok.isAiGenerated, true);
  assert.equal(x.z.posts.size, 0);
  assert.deepEqual(x.logs.map((l) => l.action), ['approve']);
  assert.equal((await x.ap()).status, 409);                      // ikinci onay yeni gönderi açmaz
  assert.equal(x.s.posts.size, 3);
});

test('Buffer: seçilmeyen platforma hiçbir şey gitmez; tek platform da olur', async () => {
  const x = await withB();
  const r = await x.ap({ platforms: ['tiktok'], captions: { tiktok: 'TT' } });
  assert.equal(r.status, 200);
  assert.deepEqual(x.plan(), ['c_tt']);
  assert.deepEqual((await x.view()).posts[0].platforms.map((p: any) => p.platform), ['tiktok']);
});

test('Buffer: aynı anda iki onaydan yalnız biri planlar', async () => {
  const x = await withB();
  const [a, b2] = await Promise.all([x.ap(), x.ap({ scheduledFor: '2026-10-31T20:00:00+03:00' })]);
  assert.deepEqual([a.status, b2.status].sort(), [200, 409]);
  assert.equal(x.s.posts.size, 3);
});

test('Buffer: biri planlanamazsa hiçbiri çıkmaz, taslak yeniden onaylanabilir', async () => {
  const x = await withB();
  x.s.limitOn = 'c_yt';
  const r = await x.ap();
  assert.equal(r.status, 400);
  assert.match(r.body.error, /YouTube.*limit/);
  assert.equal(x.s.posts.size, 0);
  assert.equal((await x.view()).posts[0].group, 'onay');
  assert.equal(x.logs.at(-1).after.sonuc, 'olmadı');
  x.s.limitOn = null;
  assert.equal((await x.ap()).status, 200);
  assert.equal(x.s.posts.size, 3);
});

test('Buffer: geri alınamayan gönderi owner\'a söylenir ve sonraki onayda önce o silinir', async () => {
  const x = await withB();
  x.s.limitOn = 'c_yt'; x.s.fail = null;
  const real = x.deps.buffer!.gql;
  x.deps.buffer!.gql = async (q, v) => (/deletePost/.test(q) ? { status: 500, data: {} } : real(q, v));
  const r = await x.ap();
  assert.equal(r.status, 502);
  assert.match(r.body.error, /Instagram, TikTok.*elle sil/);
  x.deps.buffer!.gql = real; x.s.limitOn = null;
  assert.equal((await x.ap({ scheduledFor: '2026-10-31T20:00:00+03:00' })).status, 200);
  assert.equal(x.s.posts.size, 3);
  assert.ok([...x.s.posts.values()].every((p) => p.dueAt === '2026-10-31T17:00:00.000Z'));
});

test('Buffer: işlev yarıda kesilirse kayıt üç dakika sonra yeniden onay bekler, çift gönderi olmaz', async () => {
  const x = await withB();
  await x.ap();
  const row = x.k.rows.get(x.id);
  row.status = 'planning'; row.metadata.deneme = NOW.toISOString();   // son yazma hiç olmamış gibi
  assert.equal((await x.view()).posts[0].group, 'planli');
  assert.equal((await x.ap()).status, 409);
  assert.equal((await x.admin({ action: 'delete', id: x.id, reason: 'vazgeçtim' })).status, 409);
  x.deps.now = () => new Date(NOW.getTime() + 200_000);
  assert.equal((await x.view()).posts[0].group, 'onay');
  // yeni sürüm gelse de açık gönderisi olan kayıt silinmez
  await x.gh({ action: 'submit', paket: { ...good(), surum: 2 } });
  assert.ok(x.k.rows.has(x.id));
  assert.equal((await x.ap({ scheduledFor: '2026-10-31T20:00:00+03:00' })).status, 200);
  assert.equal(x.s.posts.size, 3);
  assert.ok([...x.s.posts.values()].every((p) => p.dueAt === '2026-10-31T17:00:00.000Z'));
});

test('Buffer: kayıt yazılamazsa planlananlar geri alınır', async () => {
  for (const kacinci of [1, 2, 3, 4, 5]) {
    const x = await withB();
    x.k.bozuk = kacinci;
    const r = await x.ap();
    assert.ok(r.status >= 400, `${kacinci}. yazma`);
    assert.equal(x.s.posts.size, 0, `${kacinci}. yazma`);
  }
});

test('Buffer: yanıt kaybolursa gönderi aranıp bulunur, ikincisi açılmaz', async () => {
  const x = await withB();
  x.s.lost = true;
  assert.equal((await x.ap()).status, 200);
  assert.deepEqual(x.plan(), ['c_ig', 'c_tt', 'c_yt']);
});

test('Buffer: kopuk, duran, kişisel ya da olmayan hesap onayı ve paketi durdurur', async () => {
  const x = await withB();
  const ig = x.s.channels[0], tt = x.s.channels[1];
  tt.isDisconnected = true;
  assert.match((await x.ap()).body.error, /TikTok hesabının bağlantısı kopmuş/);
  assert.equal((await x.view()).accounts.find((a: any) => a.platform === 'tiktok').reconnect, true);
  tt.isDisconnected = false; tt.isQueuePaused = true;
  assert.match((await x.ap()).body.error, /TikTok kuyruğu duraklatılmış/);
  tt.isQueuePaused = false; ig.type = 'profile';
  assert.match((await x.ap()).body.error, /kişisel türde/);
  ig.type = 'business'; x.s.channels.splice(1, 1);
  assert.match((await x.ap()).body.error, /bağlı TikTok hesabı yok/);
  assert.equal((await x.gh({ action: 'submit', paket: { ...good(), surum: 2 } })).status, 400);
  assert.equal(x.s.posts.size + x.s.uploads.length, 0);
  assert.equal(x.k.rows.get(x.id).status, 'draft');
});

test('Buffer: dosya işlenirken beklenir, bitmezse ya da bozuksa onay olmaz', async () => {
  const x = await withB();
  x.s.status = 'processing'; x.s.polls = ['processing', 'ready'];
  assert.equal((await x.ap()).status, 200);
  assert.equal(x.s.naps, 2);
  for (const [status, polls, m] of [['processing', [], /hâlâ işleniyor/], ['failed', [], /okuyamadı/]] as const) {
    const y = await withB();
    y.s.status = status; y.s.polls = [...polls];
    const r = await y.ap();
    assert.match(r.body.error, m);
    assert.equal(y.s.posts.size, 0);
    assert.equal((await y.view()).posts[0].group, 'onay');
  }
});

test('Buffer: sonuç, hata ve ölçüm panelde görünür ve kayda yazılır; Buffer okunamazsa liste yine açılır', async () => {
  const x = await withB();
  await x.ap();
  const [ig, tt, yt] = ['c_ig', 'c_tt', 'c_yt'].map((c) => [...x.s.posts.values()].find((p) => p.channelId === c));
  Object.assign(ig, { status: 'sent', sentAt: '2026-10-30T17:00:05Z', externalLink: 'https://ig/1', metricsUpdatedAt: '2026-10-31T03:00:00Z', metrics: [{ type: 'views', value: 100 }, { type: 'reactions', value: 5 }] });
  assert.equal((await x.view()).posts[0].group, 'planli');
  Object.assign(tt, { status: 'sent', sentAt: '2026-10-30T17:00:07Z', externalLink: 'https://tt/1', metricsUpdatedAt: '2026-10-31T04:00:00Z', metrics: [{ type: 'impressions', value: 40 }, { type: 'averageTimeWatched', value: 6 }] });
  Object.assign(yt, { status: 'error', error: { message: 'başlık reddedildi' } });
  let p = (await x.view()).posts[0];
  assert.equal(p.group, 'sorun');
  assert.equal(p.platforms.find((t: any) => t.platform === 'youtube').error, 'başlık reddedildi');
  assert.equal((await x.admin({ action: 'delete', id: x.id, reason: 'kaldır' })).status, 409);
  Object.assign(yt, { status: 'sent', error: null, sentAt: '2026-10-30T17:01:00Z', externalLink: 'https://yt/1' });
  p = (await x.view()).posts[0];
  assert.deepEqual([p.group, p.stats.views, p.stats.likes, p.measuredAt], ['yayinda', 140, 5, '2026-10-31T04:00:00Z']);
  assert.equal(p.statsByPlatform.find((t: any) => t.platform === 'tiktok').avgWatchMs, 6000);
  // Buffer'ın listesinden düşse de sonuç kayıtta kalır
  x.s.posts.clear();
  p = (await x.view()).posts[0];
  assert.deepEqual([p.group, p.platforms[0].url, p.stats.views], ['yayinda', 'https://ig/1', 140]);
  assert.equal((await x.gh({ action: 'status' })).body.posts[0].stats.views, 140);
  x.s.fail = 'account';
  const v = await x.view();
  assert.equal(v.posts[0].group, 'yayinda');
  assert.match(v.accounts[0].username, /istek sınırı/);
});

test('Buffer: planlı gönderi silinince üçü de silinir; biri yayındaysa hiçbirine dokunulmaz', async () => {
  const x = await withB();
  await x.ap();
  const ilk = [...x.s.posts.values()][0];
  ilk.status = 'sent';
  assert.equal((await x.admin({ action: 'delete', id: x.id, reason: 'vazgeçtim' })).status, 409);
  assert.equal(x.s.posts.size, 3);
  ilk.status = 'scheduled';
  assert.equal((await x.admin({ action: 'delete', id: x.id, reason: 'vazgeçtim' })).status, 200);
  assert.equal(x.s.posts.size + x.k.rows.size, 0);
  const y = await withB();
  await y.ap();
  y.s.channels.splice(1, 1);
  assert.match((await y.admin({ action: 'delete', id: y.id, reason: 'vazgeçtim' })).body.error, /TikTok hesabı bağlı değil/);
  assert.equal(y.k.rows.size, 1);
});

test('Buffer: düzeltme isteği notu yazar, Marketing görür', async () => {
  const x = await withB();
  const r = await x.admin({ action: 'request_changes', id: x.id, reason: 'ilk cümleyi kısalt' });
  assert.deepEqual([r.status, r.body.post.group, r.body.post.changesNote], [200, 'duzeltme', 'ilk cümleyi kısalt']);
  assert.equal((await x.gh({ action: 'status' })).body.posts[0].changesNote, 'ilk cümleyi kısalt');
});

test('Buffer: hikâye ve kaydırmalı doğru türde gider', () => {
  const a = { scheduledFor: '2026-10-30T20:00:00+03:00', platforms: ['instagram'], captions: { instagram: 'IG' }, yapay_zeka: false } as any;
  const gorsel = (n: number) => Array.from({ length: n }, (_, i) => ({ type: 'image', url: `https://x/${i}.jpg` }));
  const kay = bufferInput({ metadata: { tur: 'kaydirmali' }, mediaItems: gorsel(2) }, a, 'instagram', 'c', ['a1', 'a2']) as any;
  assert.deepEqual([kay.assets, kay.metadata.instagram.type], [[{ image: { id: 'a1' } }, { image: { id: 'a2' } }], 'post']);
  const hik = bufferInput({ metadata: { tur: 'hikaye' }, mediaItems: gorsel(1) }, { ...a, captions: {} }, 'instagram', 'c', ['a1']) as any;
  assert.deepEqual([hik.assets, hik.metadata.instagram.type, hik.metadata.instagram.shouldShareToFeed, 'text' in hik], [[{ image: { id: 'a1' } }], 'story', false, false]);
  const vid = bufferInput({ metadata: { tur: 'hikaye' }, mediaItems: [{ type: 'video', url: 'https://x/v.mp4' }] }, { ...a, captions: {} }, 'instagram', 'c', ['a1']) as any;
  assert.deepEqual(vid.assets, [{ video: { id: 'a1' } }]);
});

test('Buffer: dosyalar kendi alanımızda; gereksiz olanlar iki gün sonra silinir', async () => {
  const x = await withB();
  const f = new Map<string, string>();
  const url = (ad: string) => `https://biz/${ad}`;
  x.deps.dosya = { url, list: async () => [...f].map(([ad, at]) => ({ ad, at })), del: async (a) => { a.forEach((ad) => f.delete(ad)); },
    yer: async (ad) => { f.set(ad, x.deps.now().toISOString()); return { uploadUrl: `https://yukle/${ad}`, publicUrl: url(ad) }; } };
  const al = async () => (await x.gh({ action: 'upload', filename: 'video.mp4', contentType: 'video/mp4', size: 1000 })).body.publicUrl as string;
  const [video, sahipsiz] = [await al(), await al()];
  assert.match(video, /^https:\/\/biz\/[0-9a-f-]{36}\.mp4$/);
  assert.equal((await x.gh({ action: 'upload', filename: 'v.mp4', contentType: 'video/mp4', size: 60_000_000 })).status, 400);
  x.k.rows.get(x.id).mediaItems = [{ type: 'video', url: video }];
  const tazele = async () => { await x.view(); await dosyaTemizle(x.deps); };
  const var_ = (u: string) => f.has(u.slice('https://biz/'.length));
  await x.gh({ action: 'status' });
  assert.ok(var_(video) && var_(sahipsiz));                     // yeni yüklenen, henüz pakete bağlanmamış olabilir
  x.deps.now = () => new Date(NOW.getTime() + 3 * 86_400_000);
  await tazele();
  assert.ok(var_(video) && !var_(sahipsiz));
  assert.equal((await x.ap({ scheduledFor: '2026-11-05T20:00:00+03:00' })).status, 200);
  await tazele();
  assert.ok(var_(video));                                       // planlı
  for (const p of x.s.posts.values()) Object.assign(p, { status: 'sent', sentAt: '2026-11-05T17:00:05Z' });
  x.deps.now = () => new Date('2026-11-06T17:00:00Z');
  await tazele();
  assert.ok(var_(video));                                       // yeni yayımlandı
  x.deps.now = () => new Date('2026-11-08T17:00:00Z');
  await tazele();
  assert.equal(f.size, 0);
  // liste sınıra dayandıysa hiçbir şey silinmez
  const eski = (await x.deps.dosya.yer('eski.mp4', 'video/mp4')).publicUrl;
  x.deps.now = () => new Date('2026-11-20T17:00:00Z');
  x.deps.kayit!.list = async () => Array.from({ length: 200 }, () => x.k.rows.get(x.id));
  await dosyaTemizle(x.deps);
  assert.ok(var_(eski));
});

test('Buffer: kaydı veritabanında tutan katman yalnız okunan sürümü değiştirir', async () => {
  const cagri: any[] = [];
  const db = { from: (t: string) => { const q: any = { t, f: [] as any[] }; const z: any = new Proxy({}, { get: (_o, k: string) => {
    if (k === 'then') return (ok: any) => { cagri.push(q); ok({ data: q.liste ? [] : null, error: null }); };
    return (...a: any[]) => { q.f.push([k, ...a]); if (k === 'order' || k === 'delete') q.liste = true; return z; };
  } }); return z; } };
  const k = kayitlar(db);
  const old = { _id: 'i', _rev: 4, status: 'draft', createdAt: 'x', title: 'T', metadata: { a: 1 } };
  assert.equal(await k.put(old, { status: 'planning' }), null);
  assert.deepEqual(cagri[0].f[0], ['update', { status: 'planning', post: { title: 'T', metadata: { a: 1 } }, rev: 5 }]);
  assert.deepEqual(cagri[0].f.filter((x: any) => x[0] === 'eq'), [['eq', 'id', 'i'], ['eq', 'rev', 4]]);
  assert.equal(await k.del(old), false);
  assert.deepEqual(cagri[1].f.filter((x: any) => x[0] === 'eq'), [['eq', 'id', 'i'], ['eq', 'rev', 4]]);
  assert.deepEqual(await k.list(), []);
});

test('hesaplar: panel açılınca platforma sorulan sonuç gösterilir; sorulamazsa kayıtlı bilgi kalır', async () => {
  const x = await setup();
  const old = x.deps.zernio;
  const h = (reply: any) => { x.deps.zernio = async (m, p, b, e) => (p === '/v1/accounts/acc_ig/health' ? reply : old(m, p, b, e)); };
  const ig = async () => (await x.admin({ action: 'overview' })).body.accounts.find((a: any) => a.platform === 'instagram');
  assert.deepEqual(await ig(), { platform: 'instagram', username: 'pofi', ok: true, reconnect: false });
  h({ status: 200, data: { status: 'healthy', username: 'yeni', tokenStatus: { valid: true }, permissions: { canPost: true } } });
  assert.deepEqual(await ig(), { platform: 'instagram', username: 'yeni', ok: true, reconnect: false });
  h({ status: 200, data: { status: 'error', username: 'pofi', tokenStatus: { valid: false } } });
  assert.deepEqual(await ig(), { platform: 'instagram', username: 'pofi', ok: false, reconnect: true });
  h({ status: 200, data: { status: 'warning', username: 'pofi', tokenStatus: { valid: true }, permissions: { canPost: true } } });
  assert.equal((await ig()).ok, true);
});
