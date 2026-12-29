// clinic-billing: KAPALI — YAYINLANMAZ (21 Kasım 2026; güvenlik denetimi). ClinicApp ödemesi artık RevenueCat + Edge Function
//   `billing-webhook` ile (ortak CANLIYA_ALMA 1.8 D). Bu işlev canlıda yayında değil; kaynak tarihçe ve ileride kendi ödeme
//   sistemine geçiş için duruyor. CLINIC_BILLING_ENABLED tam olarak "1" değilse her yol 410 döner.
//   Açmadan önce tamamlanmalı: Apple bildiriminin (apple-notify) JWS imzası x5c zinciriyle Apple köküne doğrulanmalı (şimdi
//   imza doğrulanmadığı için yol 501 döner, üyelik yazmaz); sandbox/TestFlight satın alımları yalnız BILLING_ALLOW_SANDBOX=1
//   iken kabul edilir (canlıda asla); iyzico bildirimi imza başlığı (x-iyz-signature-v3) olmadan reddedilir.
//   Testi index.test.ts (node --experimental-strip-types --test supabase/functions/clinic-billing/*.test.ts); Deno.serve yalnız Deno'da.
//
// clinic-billing: ClinicApp üyeliği. Ödemeyi doğrular ve yalnız service role ile `billing_apply` çağırır;
// istemci planı kendisi yazamaz. "Verify JWT" KAPALI yayınlanır (Apple/iyzico bildirimleri JWT taşımaz);
// uzmandan gelen istekler aşağıda oturum anahtarıyla ayrıca doğrulanır.
//
// Yollar (POST, https://<proje>.supabase.co/functions/v1/clinic-billing/<yol>):
//   apple-verify     uzman (oturum) · {transactionId}  → App Store Server API'den doğrular, kliniği açar
//   apple-notify     Apple (App Store Server Notifications V2) · {signedPayload} → durumu Apple'dan yeniden okur
//   iyzico-start     uzman sahibi (oturum, web) · {plan_id, buyer{...}} → iyzico ödeme formu
//   iyzico-callback  iyzico (form POST, token) → sonucu iyzico'dan okur, kliniği açar, uygulamaya döner
//   iyzico-webhook   iyzico (abonelik yenileme/başarısız) → durumu iyzico'dan yeniden okur
//   iyzico-cancel    uzman sahibi (oturum, web) → yenilemeyi kapatır (dönem sonuna kadar açık)
//
// Secret'lar (Supabase → Edge Functions → Secrets):
//   APPLE_IAP_KEY_P8, APPLE_IAP_KEY_ID, APPLE_ISSUER_ID  (App Store Connect → Users and Access → Integrations → In-App Purchase)
//   IYZICO_API_KEY, IYZICO_SECRET_KEY, IYZICO_BASE_URL (https://api.iyzipay.com ya da https://sandbox-api.iyzipay.com)
//   APP_URL (ClinicApp web adresi; ödeme sonrası dönüş ve CORS)

// ---------------------------------------------------------------- saf yardımcılar (testli)
export const PROD_HOST = 'api.storekit.itunes.apple.com';
export const SANDBOX_HOST = 'api.storekit-sandbox.itunes.apple.com';
export const enabled = (env: (k: string) => string) => env('CLINIC_BILLING_ENABLED') === '1';
export const sandboxAllowed = (env: (k: string) => string) => env('BILLING_ALLOW_SANDBOX') === '1';
// App Store sunucuları: üretim; sandbox yalnız açıkça izin verilmişse
export const appleHosts = (env: (k: string) => string) => (sandboxAllowed(env) ? [PROD_HOST, SANDBOX_HOST] : [PROD_HOST]);
// Apple'ın bildirdiği ortam kabul edilebilir mi (Production her zaman; Sandbox/Xcode yalnız izinle)
export const environmentOk = (env: (k: string) => string, environment: unknown) =>
  environment === 'Production' || (sandboxAllowed(env) && (environment === 'Sandbox' || environment === 'Xcode'));

export function same(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return diff === 0;
}

// Yönlendiriciden önce: kapalıysa 410; imzası doğrulanamayan Apple bildirimi 501; imzasız iyzico bildirimi 401
export function preRoute(env: (k: string) => string, req: Request, route: string | undefined): Response | null {
  const plain = (body: unknown, status: number) => Response.json(body, { status, headers: { 'Cache-Control': 'no-store' } });
  if (!enabled(env)) return plain({ error: 'Bu işlev kapalı; ödeme billing-webhook ile' }, 410);
  if (route === 'apple-notify') return plain({ error: 'Apple bildirim imzası doğrulanmıyor; yol kapalı' }, 501);
  if (route === 'iyzico-webhook' && !req.headers.get('x-iyz-signature-v3')) return plain({ error: 'imza' }, 401);
  return null;
}

declare const Deno: { env: { get(k: string): string | undefined }; serve(h: (r: Request) => Response | Promise<Response>): void } | undefined;

export function addPeriod(from: Date, period: 'monthly' | 'yearly'): Date {
  const d = new Date(from);
  if (period === 'yearly') d.setUTCFullYear(d.getUTCFullYear() + 1); else d.setUTCMonth(d.getUTCMonth() + 1);
  d.setUTCDate(d.getUTCDate() + 1);  // yenileme günü ödeme gecikmesine bir gün pay
  return d;
}
// Ödenen dönemin sonu. Kayıtlı sonuna 5 günden fazla varsa o dönemin ödemesi zaten işlenmiştir: geç gelen tekrar bildirim süreyi uzatmaz.
export function paidUntil(current: string | null | undefined, now: Date, period: 'monthly' | 'yearly', renewed: boolean): string {
  const cur = current ? new Date(current).getTime() : 0;
  if (cur && (!renewed || cur - now.getTime() > 5 * 864e5)) return current!;
  return new Date(Math.max(addPeriod(now, period).getTime(), cur)).toISOString();
}

if (typeof Deno !== 'undefined') {
const { createClient } = await import('jsr:@supabase/supabase-js@2');

  const BUNDLE_ID = 'com.clinicapp.uzman';
  const env = (k: string) => Deno!.env.get(k) ?? '';
  const db = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } });

  const cors = () => ({
    'Access-Control-Allow-Origin': env('APP_URL') ? new URL(env('APP_URL')).origin : '*',
    'Access-Control-Allow-Headers': 'authorization, content-type, apikey, x-client-info, x-clinic-id',
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    Vary: 'Origin',
  });
  const json = (body: unknown, status = 200) => Response.json(body, { status, headers: cors() });

  const b64url = (b: ArrayBuffer | Uint8Array | string) => {
    const bytes = typeof b === 'string' ? new TextEncoder().encode(b) : new Uint8Array(b);
    let s = '';
    bytes.forEach((x) => { s += String.fromCharCode(x); });
    return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  };
  // JWS gövdesi (imza doğrulanmaz: yalnız Apple'a TLS ile doğrudan sorulan yanıtlarda ya da yeniden sorgulamak için kimlik okurken)
  const jwsPayload = (jws: string) => {
    const p = (jws ?? '').split('.')[1] ?? '';
    return JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(p.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0))));
  };

  type Plan = { id: string; package: string; period: 'monthly' | 'yearly'; apple_product_id: string | null; iyzico_plan_ref: string | null };
  async function plans(): Promise<Plan[]> {
    const { data } = await db.from('billing_plans').select('id, package, period, apple_product_id, iyzico_plan_ref');
    return (data ?? []) as Plan[];
  }

  // Oturumdaki uzman ve çalışma alanı: `x-clinic-id` başlığı (ClinicApp seçili alanı gönderir) etkin üyelikle denetlenir;
  // başlık yoksa varsayılan alan. Rol alandaki üyelikten (ortak migrations/20261105090000_workspaces.sql).
  async function caller(req: Request) {
    const token = (req.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '');
    if (!token) return null;
    const { data } = await db.auth.getUser(token);
    if (!data?.user) return null;
    const { data: me } = await db.from('clinicians').select('id, clinic_id, role, name').eq('id', data.user.id).maybeSingle();
    if (!me) return null;
    const want = (req.headers.get('x-clinic-id') ?? '').trim() || me.clinic_id;
    const { data: mem, error } = await db.from('clinic_members').select('clinic_id, role')
      .eq('clinic_id', want).eq('clinician_id', me.id).eq('status', 'active').maybeSingle();
    // üyelik tablosu yoksa (sunucu eski) eski davranış; başka hata (geçersiz alan) giriş yok sayılır
    if (error) return error.code === '42P01' || error.code === 'PGRST205' ? { ...me, email: data.user.email ?? '' } : null;
    if (!mem) return null;
    return { ...me, clinic_id: mem.clinic_id, role: mem.role, email: data.user.email ?? '' };
  }

  async function apply(source: string, externalId: string, clinicId: string | null, planId: string, status: string,
                       periodEnd: string | null, autoRenew: boolean, environment: string | null, payload: unknown) {
    const { data, error } = await db.rpc('billing_apply', {
      p_source: source, p_external_id: externalId, p_clinic_id: clinicId, p_plan_id: planId, p_status: status,
      p_period_end: periodEnd, p_auto_renew: autoRenew, p_environment: environment, p_payload: payload ?? {},
    });
    if (error) throw new Error(error.message);
    return data;
  }

  // ---------------------------------------------------------------- App Store
  let appleJwt: { jwt: string; at: number } | null = null;
  async function appleToken() {
    if (appleJwt && Date.now() - appleJwt.at < 30 * 60e3) return appleJwt.jwt;
    const body = env('APPLE_IAP_KEY_P8').replace(/\\n/g, '\n').replace(/-----(BEGIN|END) [A-Z ]*KEY-----/g, '').replace(/\s+/g, '');
    const key = await crypto.subtle.importKey('pkcs8', Uint8Array.from(atob(body), (c) => c.charCodeAt(0)),
      { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign']);
    const iat = Math.floor(Date.now() / 1000);
    const head = b64url(JSON.stringify({ alg: 'ES256', kid: env('APPLE_IAP_KEY_ID'), typ: 'JWT' }));
    const claims = b64url(JSON.stringify({ iss: env('APPLE_ISSUER_ID'), iat, exp: iat + 3000, aud: 'appstoreconnect-v1', bid: BUNDLE_ID }));
    const sig = await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, new TextEncoder().encode(`${head}.${claims}`));
    appleJwt = { jwt: `${head}.${claims}.${b64url(sig)}`, at: Date.now() };
    return appleJwt.jwt;
  }

  // Aboneliğin güncel durumu doğrudan Apple'dan (önce üretim, bulunamazsa sandbox/TestFlight)
  async function appleStatus(transactionId: string) {
    if (!/^\d{1,30}$/.test(transactionId)) throw new Error('Geçersiz işlem numarası');
    for (const host of appleHosts(env)) {
      const r = await fetch(`https://${host}/inApps/v1/subscriptions/${transactionId}`, {
        headers: { authorization: `Bearer ${await appleToken()}` },
      });
      if (r.status === 404) continue;
      if (!r.ok) throw new Error(`Apple ${r.status}`);
      const body = await r.json();
      if (body.bundleId && body.bundleId !== BUNDLE_ID) throw new Error('Başka uygulamanın aboneliği');
      if (!environmentOk(env, body.environment)) throw new Error('Test (sandbox) satın alımı kabul edilmez');
      for (const group of body.data ?? []) {
        for (const last of group.lastTransactions ?? []) {
          const tx = jwsPayload(last.signedTransactionInfo);
          const renewal = last.signedRenewalInfo ? jwsPayload(last.signedRenewalInfo) : {};
          return { tx, renewal, appleStatus: last.status as number, environment: body.environment as string };
        }
      }
      throw new Error('Abonelik bulunamadı');
    }
    throw new Error('Abonelik bulunamadı');
  }

  async function appleApply(transactionId: string, clinicId: string | null) {
    const { tx, renewal, appleStatus: st, environment } = await appleStatus(transactionId);
    if (tx.bundleId !== BUNDLE_ID) throw new Error('Başka uygulamanın aboneliği');
    if (!environmentOk(env, tx.environment ?? environment)) throw new Error('Test (sandbox) satın alımı kabul edilmez');
    const plan = (await plans()).find((p) => p.apple_product_id === tx.productId);
    if (!plan) throw new Error('Bilinmeyen ürün');
    // Satın alma, uygulamanın verdiği klinik kimliğiyle (appAccountToken) yapılmış olmalı
    if (clinicId && String(tx.appAccountToken ?? '').toLowerCase() !== clinicId.toLowerCase()) {
      throw new Error('Bu satın alma başka bir kliniğe ait');
    }
    const graceEnd = renewal.gracePeriodExpiresDate ? Number(renewal.gracePeriodExpiresDate) : 0;
    const end = Math.max(Number(tx.expiresDate ?? 0), st === 4 ? graceEnd : 0);
    const autoRenew = renewal.autoRenewStatus === 1;
    // 1 etkin · 2 bitti · 3 ödeme yeniden deneniyor · 4 ek süre · 5 iade/iptal
    const status = tx.revocationDate || st === 5 ? 'refunded' : st === 1 || st === 4 ? (autoRenew ? 'active' : 'canceled') : 'expired';
    return apply('app_store', String(tx.originalTransactionId), clinicId ?? (tx.appAccountToken ?? null), plan.id, status,
      end ? new Date(end).toISOString() : null, autoRenew && status === 'active', environment,
      { productId: tx.productId, appleStatus: st, transactionId: tx.transactionId });
  }

  // ---------------------------------------------------------------- iyzico
  async function iyzico(method: 'GET' | 'POST', path: string, body?: unknown) {
    const raw = body === undefined ? '' : JSON.stringify(body);
    const rnd = `${Date.now()}${crypto.getRandomValues(new Uint32Array(1))[0]}`;
    const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(env('IYZICO_SECRET_KEY')),
      { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
    const mac = new Uint8Array(await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(rnd + path + raw)));
    const sig = [...mac].map((b) => b.toString(16).padStart(2, '0')).join('');
    const auth = btoa(`apiKey:${env('IYZICO_API_KEY')}&randomKey:${rnd}&signature:${sig}`);
    const r = await fetch(env('IYZICO_BASE_URL') + path, {
      method,
      headers: { Authorization: `IYZWSv2 ${auth}`, 'x-iyzi-rnd': rnd, 'Content-Type': 'application/json', Accept: 'application/json' },
      body: method === 'POST' ? raw : undefined,
    });
    const out = await r.json().catch(() => ({}));
    if (!r.ok || out.status !== 'success') throw new Error(out.errorMessage ?? `iyzico ${r.status}`);
    return out;
  }

  // Aboneliğin durumunu iyzico'dan okuyup yazar. renewed: yeni bir dönem ödendi
  async function iyzicoSync(ref: string, clinicId: string | null, renewed: boolean, payload: unknown) {
    const sub = (await iyzico('GET', `/v2/subscription/subscriptions/${encodeURIComponent(ref)}`)).data ?? {};
    const plan = (await plans()).find((p) => p.iyzico_plan_ref && p.iyzico_plan_ref === sub.pricingPlanReferenceCode);
    if (!plan) throw new Error('Bilinmeyen iyzico paketi');
    // Aynı ödeme siparişi yeniden gelirse süre bir daha uzamaz. Önce sipariş, sonra süre okunur: iki bildirim aynı anda gelirse ikincisi eski süreyi geri yazmaz
    const order = String((payload as { order?: unknown } | null)?.order ?? '');
    if (renewed && order) {
      const { data: seen, error } = await db.from('billing_events').select('id').eq('source', 'iyzico').eq('external_id', ref)
        .eq('payload->>event', 'subscription.order.success').eq('payload->>order', order).limit(1);
      if (error) throw new Error('ödeme kaydı okunamadı');
      if (seen?.length) renewed = false;
    }
    // Okunamayan kayıt "yok" sayılmaz: iptalde süre yeniden başlardı
    const { data: cur, error: curError } = await db.from('billing_subscriptions').select('period_end, clinic_id')
      .eq('source', 'iyzico').eq('external_id', ref).maybeSingle();
    if (curError) throw new Error('üyelik okunamadı');
    const periodEnd = paidUntil(cur?.period_end, new Date(), plan.period, renewed);
    const s = String(sub.subscriptionStatus ?? '').toUpperCase();
    const status = s === 'ACTIVE' ? 'active' : s === 'CANCELED' ? 'canceled' : s === 'PENDING' ? 'pending' : 'expired';
    return apply('iyzico', ref, clinicId ?? cur?.clinic_id ?? null, plan.id, status, status === 'expired' ? new Date().toISOString() : periodEnd,
      status === 'active', env('IYZICO_BASE_URL').includes('sandbox') ? 'Sandbox' : 'Production', payload);
  }

  const clean = (v: unknown, max: number) => String(v ?? '').replace(/[<>]/g, '').trim().slice(0, max);

  // ---------------------------------------------------------------- yönlendirici
  Deno!.serve(async (req) => {
    const route = new URL(req.url).pathname.split('/').filter(Boolean).pop();
    const pre = preRoute(env, req, route);
    if (pre) return pre;
    if (req.method === 'OPTIONS') return new Response(null, { headers: cors() });
    if (req.method !== 'POST') return json({ error: 'POST gerekli' }, 405);
    try {
      if (route === 'apple-verify') {
        const me = await caller(req);
        if (!me) return json({ error: 'Giriş gerekli' }, 401);
        if (me.role !== 'owner') return json({ error: 'Üyeliği yalnız klinik sahibi alır' }, 403);
        const { transactionId } = await req.json();
        return json(await appleApply(String(transactionId ?? ''), me.clinic_id));
      }

      if (route === 'apple-notify') {   // preRoute 501 döndürür; imza doğrulaması eklenene dek buraya gelinmez
        const { signedPayload } = await req.json().catch(() => ({}));
        const n = jwsPayload(signedPayload ?? '');
        if (n?.data?.bundleId !== BUNDLE_ID || !n?.data?.signedTransactionInfo) return json({ ok: true });
        // Bildirimin içeriğine güvenilmez: yalnız işlem numarası alınır, durum Apple'dan yeniden okunur
        const tx = jwsPayload(n.data.signedTransactionInfo);
        await appleApply(String(tx.originalTransactionId ?? tx.transactionId ?? ''), null).catch((e) => console.error('apple-notify', e.message));
        return json({ ok: true });
      }

      if (route === 'iyzico-start') {
        const me = await caller(req);
        if (!me) return json({ error: 'Giriş gerekli' }, 401);
        if (me.role !== 'owner') return json({ error: 'Üyeliği yalnız klinik sahibi alır' }, 403);
        const { plan_id, buyer } = await req.json();
        const plan = (await plans()).find((p) => p.id === plan_id);
        if (!plan?.iyzico_plan_ref) return json({ error: 'Bu paket web ödemesine henüz açık değil' }, 400);
        const b = buyer ?? {};
        const identity = clean(b.identityNumber, 11);
        const gsm = clean(b.gsmNumber, 20).replace(/[^\d+]/g, '');
        if (!/^\d{11}$/.test(identity)) return json({ error: 'T.C. kimlik numarası 11 hane olmalı' }, 400);
        if (!/^\+?\d{10,13}$/.test(gsm)) return json({ error: 'Cep telefonu geçersiz' }, 400);
        const name = clean(b.name, 60), surname = clean(b.surname, 60), city = clean(b.city, 40), address = clean(b.address, 200);
        if (!name || !surname || !city || !address) return json({ error: 'Ad, soyad, şehir ve adres gerekli' }, 400);
        const out = await iyzico('POST', '/v2/subscription/checkoutform/initialize', {
          locale: 'tr', conversationId: me.clinic_id,
          callbackUrl: `${env('SUPABASE_URL')}/functions/v1/clinic-billing/iyzico-callback`,
          pricingPlanReferenceCode: plan.iyzico_plan_ref, subscriptionInitialStatus: 'ACTIVE',
          customer: {
            name, surname, email: me.email, identityNumber: identity,
            gsmNumber: gsm.startsWith('+') ? gsm : `+90${gsm.replace(/^0/, '')}`,
            billingAddress: { contactName: `${name} ${surname}`, city, country: 'Turkey', address },
          },
        });
        // Ödeme oturumu kaydedilemezse form verilmez (ödeme alınıp kliniğe bağlanamaması olmasın)
        const saved = await db.from('billing_checkouts').insert({ token: out.token, clinic_id: me.clinic_id, plan_id: plan.id, created_by: me.id });
        if (saved.error) throw new Error('Ödeme başlatılamadı, biraz sonra tekrar dene');
        return json({ token: out.token, checkoutFormContent: out.checkoutFormContent });
      }

      if (route === 'iyzico-callback') {
        const form = await req.formData().catch(() => null);
        const token = String(form?.get('token') ?? '');
        const back = (ok: boolean) => Response.redirect(`${env('APP_URL') || 'https://clinicapp.app'}/?billing=${ok ? 'ok' : 'fail'}`, 303);
        if (!token) return back(false);
        // Oturum tek kez sahiplenilir (aynı dönüş iki kez gelirse ikincisi hiçbir şey yapmaz)
        const { data: co } = await db.from('billing_checkouts').update({ completed_at: new Date().toISOString() })
          .eq('token', token).is('completed_at', null).select('*').maybeSingle();
        if (!co) return back(false);
        try {
          const res = await iyzico('GET', `/v2/subscription/checkoutform/${encodeURIComponent(token)}`);
          const ref = res?.data?.referenceCode;
          if (!ref) throw new Error('Ödeme tamamlanmadı');
          await iyzicoSync(ref, co.clinic_id, true, { checkout: token });
          return back(true);
        } catch (e) {
          await db.from('billing_checkouts').update({ completed_at: null }).eq('token', token);
          console.error('iyzico-callback', (e as Error).message);
          return back(false);
        }
      }

      if (route === 'iyzico-webhook') {
        const raw = await req.text();
        const ev = JSON.parse(raw || '{}');
        // İmza zorunlu (yoksa preRoute 401 döner); içerik değil, iyzico'dan yeniden okunan durum yazılır
        const given = req.headers.get('x-iyz-signature-v3') ?? '';
        {
          const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(env('IYZICO_SECRET_KEY')),
            { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
          const msg = env('IYZICO_SECRET_KEY') + (ev.merchantId ?? '') + (ev.iyziEventType ?? '') + (ev.subscriptionReferenceCode ?? '')
            + (ev.orderReferenceCode ?? '') + (ev.customerReferenceCode ?? '');
          const mac = [...new Uint8Array(await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(msg)))]
            .map((b) => b.toString(16).padStart(2, '0')).join('');
          if (!same(mac, given.toLowerCase())) return json({ error: 'imza' }, 401);
        }
        const ref = String(ev.subscriptionReferenceCode ?? '');
        if (!ref) return json({ ok: true });
        const { data: known, error: knownError } = await db.from('billing_subscriptions').select('id').eq('source', 'iyzico').eq('external_id', ref).maybeSingle();
        if (knownError) return json({ error: 'üyelik okunamadı' }, 500);  // iyzico yeniden dener; ödeme sessizce kaybolmaz
        if (!known) return json({ ok: true });  // bizim başlatmadığımız abonelik
        await iyzicoSync(ref, null, ev.iyziEventType === 'subscription.order.success', { event: ev.iyziEventType, order: ev.orderReferenceCode });
        return json({ ok: true });
      }

      if (route === 'iyzico-cancel') {
        const me = await caller(req);
        if (!me) return json({ error: 'Giriş gerekli' }, 401);
        if (me.role !== 'owner') return json({ error: 'Üyeliği yalnız klinik sahibi yönetir' }, 403);
        const { data: subs } = await db.from('billing_subscriptions').select('external_id').eq('clinic_id', me.clinic_id)
          .eq('source', 'iyzico').eq('status', 'active');
        for (const s of subs ?? []) {
          await iyzico('POST', `/v2/subscription/subscriptions/${encodeURIComponent(s.external_id)}/cancel`, {});
          await iyzicoSync(s.external_id, me.clinic_id, false, { cancel: true });
        }
        return json({ ok: true, canceled: (subs ?? []).length });
      }

      return json({ error: 'Bilinmeyen yol' }, 404);
    } catch (e) {
      console.error(route, (e as Error).message);
      return json({ error: (e as Error).message }, 400);
    }
  });
}
