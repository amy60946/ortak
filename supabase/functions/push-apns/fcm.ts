// Android bildirimi: Firebase Cloud Messaging HTTP v1 (11 Aralık 2026, Android hazırlığı; sozlesme/akislar.md "Android").
// Secret (Supabase → Edge Functions → Secrets): FCM_SERVICE_ACCOUNT = Firebase → Proje ayarları → Hizmet hesapları →
// "Yeni özel anahtar oluştur" ile inen JSON'un tüm metni (project_id, client_email, private_key). Yoksa Android'e gönderilmez.
// Kanal adı uygulamalardaki kanalla aynı: `default` (parent-app ve clinic-app src/lib/notifications.ts ANDROID_CHANNEL).

type ServiceAccount = { project_id: string; client_email: string; private_key: string };

let account: ServiceAccount | null | undefined;
function serviceAccount(): ServiceAccount | null {
  if (account !== undefined) return account;
  try {
    const j = JSON.parse(Deno.env.get('FCM_SERVICE_ACCOUNT') ?? '');
    account = j?.project_id && j?.client_email && j?.private_key ? j : null;
  } catch {
    account = null;
  }
  return account;
}
export const fcmConfigured = () => serviceAccount() !== null;

const b64url = (b: ArrayBuffer | string) => {
  const bytes = typeof b === 'string' ? new TextEncoder().encode(b) : new Uint8Array(b);
  let s = '';
  bytes.forEach((x) => { s += String.fromCharCode(x); });
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
};

// Google OAuth erişim anahtarı (1 saat geçerli; 50 dk önbellek)
let cached: { token: string; at: number } | null = null;
async function accessToken(sa: ServiceAccount): Promise<string> {
  if (cached && Date.now() - cached.at < 50 * 60e3) return cached.token;
  const body = sa.private_key.replace(/\\n/g, '\n').replace(/-----(BEGIN|END) [A-Z ]*KEY-----/g, '').replace(/\s+/g, '');
  const der = Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const now = Math.floor(Date.now() / 1000);
  const head = b64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email, scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600,
  }));
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(`${head}.${claims}`));
  const r = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${head}.${claims}.${b64url(sig)}`,
    }),
  });
  if (!r.ok) throw new Error(`fcm oauth ${r.status}`);
  cached = { token: (await r.json()).access_token, at: Date.now() };
  return cached.token;
}

// FCM veri alanı yalnız metin taşır: iç içe değerler JSON metni olur. iOS'taki gibi bütün veri "body" alanında da
// (expo-notifications veriyi oradan okur); uygulama tarafında Android'de denenecek (parent-app docs/android/README.md).
export function fcmData(data: Record<string, unknown>): Record<string, string> {
  const out: Record<string, string> = { body: JSON.stringify(data) };
  for (const [k, v] of Object.entries(data)) {
    if (k === 'body' || v === undefined || v === null) continue;
    out[k] = typeof v === 'string' ? v : JSON.stringify(v);
  }
  return out;
}

export type FcmResult = { ok: boolean; reason: string; unregistered: boolean };

export async function sendFcm(token: string, alert: { title?: string; body: string }, data: Record<string, unknown>,
  badge: number): Promise<FcmResult> {
  const sa = serviceAccount();
  if (!sa) return { ok: false, reason: 'not_configured', unregistered: false };
  const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
    method: 'POST',
    headers: { authorization: `Bearer ${await accessToken(sa)}`, 'content-type': 'application/json' },
    body: JSON.stringify({
      message: {
        token,
        notification: alert,
        data: fcmData(data),
        android: { priority: 'HIGH', notification: { channel_id: 'default', notification_count: badge } },
      },
    }),
  });
  if (r.ok) return { ok: true, reason: '', unregistered: false };
  const err = ((await r.json().catch(() => ({}))) as { error?: { status?: string; details?: { errorCode?: string }[] } }).error;
  const code = err?.details?.find((d) => d.errorCode)?.errorCode ?? err?.status ?? String(r.status);
  // Uygulama kaldırılmış ya da anahtar yenilenmiş: anahtar silinir (APNs'teki Unregistered gibi)
  return { ok: false, reason: code, unregistered: code === 'UNREGISTERED' || r.status === 404 };
}
