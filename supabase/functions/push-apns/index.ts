// push-apns: bir bildirimi (notifications satırı) alıcının iPhone'larına Apple Push (APNs) ile, Android telefonlarına
// Firebase (FCM, aşağıdaki "Android" bölümü; FCM_SERVICE_ACCOUNT secret'ı varsa) ile gönderir. Ad tarihî: tetikleyici bu adı çağırıyor.
// Çağıran: veritabanı tetikleyicisi notifications_push (pg_net) → body {"notification_id": 123}.
// Aynı bildirim iki kez gönderilmez (apns_sent_at). "Verify JWT" kapalı çalışır; çağrı yalnız henüz gönderilmemiş
// gerçek bir bildirimi gönderebilir (yalnız son 10 dakikada oluşmuş olanı), başka bir şey yapamaz; yanıt cihaz
// bilgisi içermez.
// Secret'lar (Supabase → Edge Functions → Secrets): APNS_KEY_P8 (.p8 dosyasının tüm metni), APNS_KEY_ID, APNS_TEAM_ID.
// Zorunlu (11 Aralık 2026, ISO/IEC 27001 Ek A 8.5): PUSH_SECRET (Vault'taki `push_secret` ile aynı değer, en az 16
// karakter); çağrı `x-push-secret` başlığını taşımalı (sabit sürede karşılaştırılır). PUSH_SECRET yoksa ya da kısaysa hiçbir
// bildirim gönderilmez (günlüğe "PUSH_SECRET tanımlı değil" yazılır): yayından önce iki yerde de adın var olduğuna bakılır.
// Yanlış/eksik başlık, geçersiz gövde ve gönderilecek bildirim olmaması aynı yanıtı alır
// ({"skipped":true}, 200): dışarıdan anahtarın tanımlı olup olmadığı anlaşılmaz.
// İsteğe bağlı: APNS_SANDBOX=1 (yalnız Xcode'dan kurulan geliştirme sürümleri için; TestFlight/App Store üretimdir).
import { createClient } from 'jsr:@supabase/supabase-js@2';

const TOPIC: Record<string, string> = { parent: 'com.parentapp.ios', child: 'com.gameapp.ios', clinic: 'com.clinicapp.uzman' };
const PROD = 'api.push.apple.com';
const SANDBOX = 'api.sandbox.push.apple.com';

// ---- Android (FCM) ----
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
const fcmConfigured = () => serviceAccount() !== null;

const b64urlFcm = (b: ArrayBuffer | string) => {
  const bytes = typeof b === 'string' ? new TextEncoder().encode(b) : new Uint8Array(b);
  let s = '';
  bytes.forEach((x) => { s += String.fromCharCode(x); });
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
};

// Google OAuth erişim anahtarı (1 saat geçerli; 50 dk önbellek)
let fcmCached: { token: string; at: number } | null = null;
async function accessToken(sa: ServiceAccount): Promise<string> {
  if (fcmCached && Date.now() - fcmCached.at < 50 * 60e3) return fcmCached.token;
  const body = sa.private_key.replace(/\\n/g, '\n').replace(/-----(BEGIN|END) [A-Z ]*KEY-----/g, '').replace(/\s+/g, '');
  const der = Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const now = Math.floor(Date.now() / 1000);
  const head = b64urlFcm(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claims = b64urlFcm(JSON.stringify({
    iss: sa.client_email, scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600,
  }));
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(`${head}.${claims}`));
  const r = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${head}.${claims}.${b64urlFcm(sig)}`,
    }),
  });
  if (!r.ok) throw new Error(`fcm oauth ${r.status}`);
  fcmCached = { token: (await r.json()).access_token, at: Date.now() };
  return fcmCached.token;
}

// FCM veri alanı yalnız metin taşır: iç içe değerler JSON metni olur. iOS'taki gibi bütün veri "body" alanında da
// (expo-notifications veriyi oradan okur); uygulama tarafında Android'de denenecek (parent-app docs/android/README.md).
function fcmData(data: Record<string, unknown>): Record<string, string> {
  const out: Record<string, string> = { body: JSON.stringify(data) };
  for (const [k, v] of Object.entries(data)) {
    if (k === 'body' || v === undefined || v === null) continue;
    out[k] = typeof v === 'string' ? v : JSON.stringify(v);
  }
  return out;
}

type FcmResult = { ok: boolean; status: number; reason: string; unregistered: boolean };

async function sendFcm(token: string, alert: { title?: string; body: string }, data: Record<string, unknown>,
  badge: number, tag: string): Promise<FcmResult> {
  const sa = serviceAccount();
  if (!sa) return { ok: false, status: 0, reason: 'not_configured', unregistered: false };
  const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
    method: 'POST',
    headers: { authorization: `Bearer ${await accessToken(sa)}`, 'content-type': 'application/json' },
    body: JSON.stringify({
      message: {
        token,
        notification: alert,
        data: fcmData(data),
        android: { priority: 'HIGH', notification: { channel_id: 'default', notification_count: badge, tag } },
      },
    }),
  });
  if (r.ok) return { ok: true, status: r.status, reason: '', unregistered: false };
  const err = ((await r.json().catch(() => ({}))) as { error?: { status?: string; details?: { errorCode?: string }[] } }).error;
  const code = err?.details?.find((d) => d.errorCode)?.errorCode ?? err?.status ?? String(r.status);
  // Uygulama kaldırılmış ya da anahtar yenilenmiş: anahtar silinir (APNs'teki Unregistered gibi). Yalnız açıkça öyle denirse: düz 404 proje
  // ayarı hatasında da gelir, çalışan cihazların anahtarı silinmesin
  return { ok: false, status: r.status, reason: code, unregistered: code === 'UNREGISTERED' };
}
// ---- Android sonu ----

const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
  auth: { persistSession: false },
});

const b64url = (b: ArrayBuffer | Uint8Array | string) => {
  const bytes = typeof b === 'string' ? new TextEncoder().encode(b) : new Uint8Array(b);
  let s = '';
  bytes.forEach((x) => { s += String.fromCharCode(x); });
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
};

// Apple sağlayıcı anahtarı (JWT, ES256): 20–60 dk geçerli; 50 dk önbellek
let cached: { jwt: string; at: number } | null = null;
async function providerToken() {
  if (cached && Date.now() - cached.at < 50 * 60e3) return cached.jwt;
  const pem = Deno.env.get('APNS_KEY_P8') ?? '';
  const body = pem.replace(/\\n/g, '\n').replace(/-----(BEGIN|END) [A-Z ]*KEY-----/g, '').replace(/\s+/g, '');
  const der = Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign']);
  const head = b64url(JSON.stringify({ alg: 'ES256', kid: Deno.env.get('APNS_KEY_ID') }));
  const claims = b64url(JSON.stringify({ iss: Deno.env.get('APNS_TEAM_ID'), iat: Math.floor(Date.now() / 1000) }));
  const sig = await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, new TextEncoder().encode(`${head}.${claims}`));
  cached = { jwt: `${head}.${claims}.${b64url(sig)}`, at: Date.now() };
  return cached.jwt;
}

async function send(host: string, token: string, topic: string, payload: unknown, tag: string, ttl?: number) {
  const r = await fetch(`https://${host}/3/device/${token}`, {
    method: 'POST',
    headers: {
      authorization: `bearer ${await providerToken()}`,
      'apns-topic': topic, 'apns-push-type': 'alert', 'apns-priority': '10', 'apns-collapse-id': tag,
      ...(ttl ? { 'apns-expiration': String(Math.floor(Date.now() / 1000) + ttl) } : {}),
    },
    body: JSON.stringify(payload),
  });
  const reason = r.ok ? '' : ((await r.json().catch(() => ({}))) as { reason?: string }).reason ?? String(r.status);
  return { ok: r.ok, status: r.status, reason };
}

const RETRY_MS = Number(Deno.env.get('PUSH_RETRY_MS') ?? 1500);

// Metni telefona genel giden uzman bildirimleri
const BEHAVIOR = new Set(['abc_event', 'behavior_incident']);

// Sabit sürede karşılaştırma
function same(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return diff === 0;
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response('POST', { status: 405 });
  const secret = Deno.env.get('PUSH_SECRET') ?? '';
  if (secret.length < 16) {
    console.error('push-apns: PUSH_SECRET tanımlı değil ya da kısa; bildirim gönderilmedi');   // yalnız günlükte
    return Response.json({ skipped: true });
  }
  if (!same(secret, req.headers.get('x-push-secret') ?? '')) {
    console.warn('push-apns: x-push-secret eşleşmedi (Vault push_secret ile PUSH_SECRET aynı mı?)');   // yalnız günlükte
    return Response.json({ skipped: true });
  }
  const { notification_id } = await req.json().catch(() => ({}));
  if (!Number.isSafeInteger(notification_id) || notification_id <= 0) return Response.json({ skipped: true });

  // Sahiplen: yalnız henüz gönderilmemişse
  const recent = new Date(Date.now() - 10 * 60e3).toISOString();
  const { data: n } = await db.from('notifications').update({ apns_sent_at: new Date().toISOString() })
    .eq('id', notification_id).is('apns_sent_at', null).gte('created_at', recent).select('*').maybeSingle();
  if (!n) return Response.json({ skipped: true });
  // Yalnız uygulama içi satır (ebeveynin bildirim tercihi; migrations/20261120210000_parent_notification_prefs.sql): tetikleyici zaten
  // çağırmaz, bu satır elle yapılan çağrıya karşı. Sütun yoksa (SQL uygulanmadı) undefined döner, gönderim eskisi gibi sürer.
  if (n.push === false) return Response.json({ skipped: 'yalnız uygulama içi' });
  const topic = TOPIC[n.app];
  if (!topic) return Response.json({ skipped: 'uygulama için iOS kimliği yok' });

  const { data: tokens } = await db.from('push_tokens').select('token')
    .eq('user_id', n.user_id).eq('app', n.app).eq('platform', 'ios').not('token', 'like', 'ExponentPushToken[%');
  // Çocuk (K7 B, proposed/20261102200000_child_push.sql): yalnız ebeveyn açtıysa, sessiz saat dışında, günde en çok 1.
  // İşlev yoksa (SQL uygulanmadı) ya da izin yoksa gönderilmez; haber oyunda Mavi / posta kutusuyla görünür.
  const child = n.app === 'child';
  // Hatırlatma (proposed/20261219130000_child_reminders.sql): ayar, sessiz saat ve günlük sınır child_reminders_run'da denetlendi;
  // günlük haber hakkını (child_push_claim) kullanmaz. Metin satırdan gelir ve yalnız gün bölümü + adım sayısı içerir.
  const reminder = child && n.kind === 'task_reminder';
  // Okuma hata verirse bir kez daha denenir
  const look = async (ask: () => PromiseLike<{ data: unknown; error?: unknown }>) => {
    const a = await ask();
    return a.error ? await ask() : a;
  };
  // Sıraya girdikten sonra ebeveyn kapatmış ya da sessiz saat başlamış olabilir. İşlev yoksa (SQL uygulanmadı) sıraya girerken yapılan denetim
  // geçerli; ayar okunamadıysa gönderilmez
  const closed = async (): Promise<string> => {
    const { data: open, error } = await look(() => db.rpc('child_reminder_open', { p_user: n.user_id }));
    if (error) return (error as { code?: string }).code === 'PGRST202' ? '' : 'hatırlatma ayarı okunamadı';
    return open === true ? '' : 'hatırlatma kapatıldı ya da sessiz saat';
  };
  if (child) {
    if (!tokens?.length) return Response.json({ skipped: 'çocuk cihaz anahtarı yok' });
    if (!reminder) {
      const { data: ok, error } = await db.rpc('child_push_claim', { p_user: n.user_id });
      if (error || ok !== true) return Response.json({ skipped: 'çocuk bildirimi kapalı, sessiz saat ya da bugün gönderildi' });
    } else {
      const why = await closed();
      if (why) return Response.json({ skipped: why });
    }
  }
  const { count } = await db.from('notifications').select('id', { count: 'exact', head: true })
    .eq('user_id', n.user_id).eq('app', n.app).is('read_at', null);
  // Çocuğa metin genel ve sakin: görev başlığı, ad, not gibi içerik bildirimde yer almaz (Apple HIG; Radesky 2022)
  // child_id sütunu da gider: telefondan dokununca uygulama listedeki gibi doğru çocuğu açar (invite_child_updated yalnız sütunda taşır)
  const data = child ? { kind: n.kind, notification_id: n.id } :
    { ...(n.child_id ? { child_id: n.child_id } : {}), ...(n.data ?? {}), kind: n.kind, notification_id: n.id };
  // Çocukta başlık yok: iOS bildirimin üstünde uygulamanın adını (Leikki Oyun) zaten gösterir (Apple HIG: ad tekrarlanmaz)
  // Uzmana giden davranış bildirimi yalnız konuyu ve çocuğun adını söyler (öteki uzman bildirimleri gibi). Davranışın adı, şiddeti ve
  // ebeveynin adı telefona gitmez: kilit ekranında görünür, Apple ve Google üzerinden geçer (hukuk/00-olgular.md "Bildirim metinleri";
  // Apple 4.5.4). Uygulamadaki bildirim listesi ayrıntıyı göstermeye devam eder. Ad okunamazsa ya da birden çok çocuksa adsız gider. Tek satır:
  // başlık yok, telefon üstte uygulamanın adını gösterir.
  const behavior = n.app === 'clinic' && BEHAVIOR.has(n.kind);
  const kid = behavior && n.child_id
    ? (await look(() => db.from('children').select('name').eq('id', n.child_id).maybeSingle())).data as { name?: string } | null : null;
  const alert = child ? { body: reminder ? n.body : 'Adada yeni bir haber var!' } :
    behavior ? { body: 'Yeni davranış kaydı' + (kid?.name ? `: ${kid.name.slice(0, 60)}` : '') } : { title: n.title, body: n.body };
  // expo-notifications veriyi "body" alanından okur; Unity için üst düzeyde de var
  // Hatırlatmada rozet alanı gönderilmez: satır okunmuş yazılır, sayı eklemez; okunmamış haberin rozetini de silmez (badge: 0 silerdi)
  const aps = reminder ? { alert, sound: 'default' } : { alert, sound: 'default', badge: child ? 1 : (count ?? 0) };
  const payload = { aps, body: data, ...data };

  // Çocuk: telefon kapalı ya da internetsizse Apple bildirimi en çok 1 saat bekletir (verilmezse 30 güne kadar saklar; akşam
  // hatırlatması gece, sessiz saatte ulaşabiliyordu). Süre child_reminders_run'daki 60 dakikayla aynı; haber oyunda zaten görünür.
  const ttl = child ? 3600 : undefined;
  const first = Deno.env.get('APNS_SANDBOX') === '1' ? SANDBOX : PROD;
  const results: { ok: boolean; reason: string }[] = [];
  // Aynı etiketli ikinci gönderim telefonda yenisini açmaz, öncekinin yerine geçer: yeniden deneme çift bildirim yapmaz
  const tag = `n${n.id}`;
  // Her denemeden hemen önce (yeniden denemede de) bakılır: cihaz başka hesaba geçtiyse, paylaşım bitip bildirim silindiyse ya da
  // hatırlatma kapandıysa gönderilmez
  const stop = async (token: string): Promise<string> => {
    const own = await look(() => db.from('push_tokens').select('token').eq('token', token).eq('user_id', n.user_id).eq('app', n.app).maybeSingle());
    if (own.error) return 'cihaz kaydı okunamadı';
    if (!own.data) return 'başka hesapta';
    const row = await look(() => db.from('notifications').select('id').eq('id', n.id).maybeSingle());
    if (row.error) return 'bildirim okunamadı';
    if (!row.data) return 'bildirim silinmiş';
    return reminder ? await closed() : '';
  };
  const drop = (token: string) => db.from('push_tokens').delete().eq('token', token).eq('user_id', n.user_id).eq('app', n.app);
  // Apple ya da Google geçici hata verirse ya da ağ koparsa bir kez daha denenir
  type Sent = { ok: boolean; status: number; reason: string; unregistered?: boolean };
  const twice = async (token: string, send1: () => Promise<Sent>): Promise<Sent> => {
    const one = async (): Promise<Sent> => {
      const why = await stop(token);
      return why ? { ok: false, status: 0, reason: why } : await send1();
    };
    try {
      const r = await one();
      if (r.ok || !(r.status === 429 || r.status >= 500)) return r;
    } catch { /* aşağıda yeniden */ }
    await new Promise((go) => setTimeout(go, RETRY_MS));
    return one();
  };
  // Bildirim yukarıda sahiplenildi, işlev ikinci kez çalışmaz: bir cihazdaki ağ ya da anahtar hatası öteki cihazları (ve Android'i) durdurmaz
  const attempt = async (one: () => Promise<{ ok: boolean; reason: string }>) => {
    try {
      results.push(await one());
    } catch (e) {
      console.error('push-apns: cihaza gönderilemedi:', (e as Error)?.name ?? 'Error');   // yalnız hata türü; anahtar yazılmaz
      results.push({ ok: false, reason: 'exception' });
    }
  };
  for (const { token } of tokens ?? []) {
    await attempt(async () => {
      let r = await twice(token, () => send(first, token, topic, payload, tag, ttl));
      // Geliştirme sürümünün anahtarı üretim sunucusunda "BadDeviceToken" verir: bir kez diğer sunucuyu dene
      if (r.reason === 'BadDeviceToken') r = await twice(token, () => send(first === PROD ? SANDBOX : PROD, token, topic, payload, tag, ttl));
      if (r.status === 410 || r.reason === 'BadDeviceToken' || r.reason === 'Unregistered') {
        await drop(token);
      }
      return { ok: r.ok, reason: r.reason };
    });
  }
  // Android (FCM): çocuk uygulaması (Unity) henüz Android anahtarı kaydetmiyor; yalnız ebeveyn ve uzman
  if (!child && fcmConfigured()) {
    const { data: android } = await db.from('push_tokens').select('token')
      .eq('user_id', n.user_id).eq('app', n.app).eq('platform', 'android');
    for (const { token } of android ?? []) {
      await attempt(async () => {
          const r = await twice(token, () => sendFcm(token, alert, data, count ?? 0, tag));
        if (r.unregistered) await drop(token);
        return { ok: r.ok, reason: r.reason };
      });
    }
  }
  // Ayrıntılar (cihaz anahtarının geçerli olup olmadığı) yalnız sunucu günlüğünde
  console.log(JSON.stringify({ notification_id, results }));
  return Response.json({ sent: results.filter((x) => x.ok).length });
});
