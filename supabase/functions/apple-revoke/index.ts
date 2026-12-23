// Hesap silinirken Apple ile giriş iznini kaldırır (ortak sozlesme/akislar.md 33; ÖNERİ, 23 Aralık 2026).
// Apple, "Apple ile giriş" sunan uygulamadan hesap silmede izni REST API ile kaldırmasını ister (App Review 5.1.1(v), TN3194).
// Uygulama silmeden hemen önce Apple ile yeniden giriş yapar ve tek kullanımlık authorizationCode'u gönderir. Kod burada
// anahtara çevrilir ve anahtar hemen iptal edilir: hiçbir Apple anahtarı saklanmaz, günlüğe yazılmaz.
// Yalnız iPhone / iPad uygulamaları çağırır (tarayıcı değil): CORS başlığı bilerek yok.
// Ayar: Verify JWT AÇIK. Secret: APPLE_SIGNIN_KEY_P8 (.p8 dosyasının tüm metni), APPLE_SIGNIN_KEY_ID, APPLE_TEAM_ID.
// Yanıt { ok, reason? }: ok=false hesap silmeyi durdurmaz (TN3194: izin kaldırılamasa da silme yapılır).

declare const Deno: { env: { get(k: string): string | undefined }; serve(h: (r: Request) => Promise<Response>): void } | undefined;

export const APPS = ['com.parentapp.ios', 'com.clinicapp.uzman'];
export type Keys = { p8: string; keyId: string; teamId: string };

const b64url = (b: ArrayBuffer | string) => {
  const bytes = typeof b === 'string' ? new TextEncoder().encode(b) : new Uint8Array(b);
  let s = '';
  bytes.forEach((x) => { s += String.fromCharCode(x); });
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
};

// Apple istemci sırrı: ES256 imzalı, 5 dakikalık JWT
export async function clientSecret(k: Keys, app: string, nowMs = Date.now()): Promise<string> {
  const der = Uint8Array.from(atob(k.p8.replace(/\\n/g, '\n').replace(/-----(BEGIN|END) [A-Z ]*KEY-----/g, '').replace(/\s+/g, '')), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign']);
  const iat = Math.floor(nowMs / 1000);
  const body = `${b64url(JSON.stringify({ alg: 'ES256', kid: k.keyId, typ: 'JWT' }))}.${b64url(JSON.stringify({
    iss: k.teamId, iat, exp: iat + 300, aud: 'https://appleid.apple.com', sub: app }))}`;
  const sig = await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, new TextEncoder().encode(body));
  return `${body}.${b64url(sig)}`;
}

export const subOf = (idToken: unknown): string | null => {
  try {
    const p = String(idToken).split('.')[1].replace(/-/g, '+').replace(/_/g, '/');
    return JSON.parse(atob(p.padEnd(Math.ceil(p.length / 4) * 4, '='))).sub ?? null;
  } catch { return null; }
};

// appleSub: oturumdaki kullanıcının Apple kimliği; başka birinin kodu işlenmez
export async function revoke(k: Keys, app: string, code: string, appleSub: string, f: typeof fetch = fetch): Promise<{ ok: boolean; reason?: string }> {
  const client_secret = await clientSecret(k, app);
  const post = (path: string, form: Record<string, string>) => f(`https://appleid.apple.com/auth/${path}`, {
    method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ client_id: app, client_secret, ...form }),
  });
  const t = await post('token', { grant_type: 'authorization_code', code });
  if (!t.ok) return { ok: false, reason: `token_${t.status}` };
  const tok = await t.json();
  // id_token doğrudan Apple'dan TLS ile geldi: imza ayrıca doğrulanmaz
  if (subOf(tok.id_token) !== appleSub) return { ok: false, reason: 'other_account' };
  const r = await post('revoke', tok.refresh_token
    ? { token: tok.refresh_token, token_type_hint: 'refresh_token' } : { token: tok.access_token, token_type_hint: 'access_token' });
  return r.ok ? { ok: true } : { ok: false, reason: `revoke_${r.status}` };
}

if (typeof Deno !== 'undefined') {
  Deno.serve(async (req) => {
    const env = (n: string) => Deno!.env.get(n) ?? '';
    if (req.method !== 'POST') return Response.json({ ok: false, reason: 'method' }, { status: 405 });
    const { createClient } = await import('jsr:@supabase/supabase-js@2');
    const db = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } });
    const { data: who } = await db.auth.getUser((req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, ''));
    if (!who?.user) return Response.json({ ok: false, reason: 'auth' }, { status: 401 });
    const body = await req.json().catch(() => ({}));
    const app = String(body?.app ?? ''), code = String(body?.code ?? '');
    if (!APPS.includes(app) || !code || code.length > 2000) return Response.json({ ok: false, reason: 'input' }, { status: 400 });
    const sub = who.user.identities?.find((i: { provider: string }) => i.provider === 'apple')?.identity_data?.sub;
    if (!sub) return Response.json({ ok: false, reason: 'no_apple_identity' });
    const keys = { p8: env('APPLE_SIGNIN_KEY_P8'), keyId: env('APPLE_SIGNIN_KEY_ID'), teamId: env('APPLE_TEAM_ID') };
    if (!keys.p8 || !keys.keyId || !keys.teamId) return Response.json({ ok: false, reason: 'not_configured' });
    try {
      const r = await revoke(keys, app, code, String(sub));
      if (!r.ok) console.warn('apple-revoke', r.reason);
      return Response.json(r);
    } catch { console.error('apple-revoke failed'); return Response.json({ ok: false, reason: 'error' }); }
  });
}
