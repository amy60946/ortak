// node --experimental-strip-types --test supabase/functions/apple-revoke/*.test.ts
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync, verify } from 'node:crypto';
import { clientSecret, revoke } from './index.ts';

const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
const keys = { p8: privateKey.export({ type: 'pkcs8', format: 'pem' }) as string, keyId: 'KID1234567', teamId: 'TEAM123456' };
const idToken = (sub: string) => `x.${Buffer.from(JSON.stringify({ sub })).toString('base64url')}.x`;
const fake = (sub: string, tokenStatus = 200) => {
  const calls: { url: string; body: URLSearchParams }[] = [];
  const f = (async (url: string, init: { body: URLSearchParams }) => {
    calls.push({ url, body: init.body });
    return url.endsWith('/token') ? Response.json({ id_token: idToken(sub), refresh_token: 'r1' }, { status: tokenStatus }) : new Response(null);
  }) as unknown as typeof fetch;
  return { f, calls };
};

test('istemci sırrı ES256 ile imzalı, uygulamaya özel, kısa ömürlü', async () => {
  const jwt = await clientSecret(keys, 'com.parentapp.ios', 1_800_000_000_000);
  const [h, p, s] = jwt.split('.');
  assert.ok(verify('sha256', Buffer.from(`${h}.${p}`), { key: publicKey, dsaEncoding: 'ieee-p1363' }, Buffer.from(s, 'base64url')));
  assert.deepEqual(JSON.parse(Buffer.from(p, 'base64url').toString()),
    { iss: 'TEAM123456', iat: 1_800_000_000, exp: 1_800_000_300, aud: 'https://appleid.apple.com', sub: 'com.parentapp.ios' });
});

test('kod anahtara çevrilir ve anahtar iptal edilir', async () => {
  const { f, calls } = fake('apple-1');
  assert.deepEqual(await revoke(keys, 'com.parentapp.ios', 'kod', 'apple-1', f), { ok: true });
  assert.deepEqual(calls.map((c) => c.url), ['https://appleid.apple.com/auth/token', 'https://appleid.apple.com/auth/revoke']);
  assert.equal(calls[1].body.get('token'), 'r1');
});

test('başka Apple hesabının kodu iptal edilmez; geçersiz kod silmeyi durdurmayan yanıt verir', async () => {
  const a = fake('apple-2');
  assert.deepEqual(await revoke(keys, 'com.parentapp.ios', 'kod', 'apple-1', a.f), { ok: false, reason: 'other_account' });
  assert.equal(a.calls.length, 1);
  assert.deepEqual(await revoke(keys, 'com.parentapp.ios', 'kod', 'apple-1', fake('apple-1', 400).f), { ok: false, reason: 'token_400' });
});
