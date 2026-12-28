// billing-webhook: RevenueCat abonelik olaylarını aile aboneliğine (family_subscriptions) ve klinik üyeliğine
// (billing_apply, kaynak 'revenuecat') yazar.
// Karar (kullanıcı, 22 Ekim 2026): ParentApp ve ClinicApp ödemesi RevenueCat ile; klinik sahibi birey olarak öder. HENÜZ YAYINDA DEĞİL — kurulum CANLIYA_ALMA.md 1.8.
//   RevenueCat → Project → Integrations → Webhooks: URL = https://<proje>.supabase.co/functions/v1/billing-webhook,
//   Authorization header = "Bearer <BILLING_WEBHOOK_SECRET>".
//   ParentApp, RevenueCat'e oturumdaki kullanıcının kimliğiyle (Supabase auth user id) giriş yapar: app_user_id → ailesi.
// Secret'lar (Supabase → Edge Functions → Secrets): BILLING_WEBHOOK_SECRET (≥ 24 karakter),
//   REVENUECAT_API_KEY (RevenueCat gizli anahtarı, sk_…; önerilir: durum her olayda RevenueCat'ten yeniden okunur,
//   böylece olay sırası karışsa da ve "geri yükle" başka hesaba geçse de (TRANSFER) doğru yazılır),
//   MEMBERSHIP_EMAILS=1 Leikki Mercek üyelik e-postalarını açar ("test": deneme satın almaları da; yoksa kapalı; RESEND_API_KEY + MAIL_FROM ister),
//   BILLING_ALLOW_SANDBOX=1 yalnız denemede. "Verify JWT" kapalı (çağıran RevenueCat).
// Ürün kimlikleri: parentapp.premium.monthly / parentapp.premium.yearly; ClinicApp com.clinicapp.uzman.{solo,clinic}.{monthly,yearly}
//   (yalnız klinik sahibi; klinik yolu REVENUECAT_API_KEY ister; klinik = abone niteliği `clinic_id`, yoksa varsayılan alan).
//   Elle verilen (manual/web) premium,
//   mağaza aboneliği bitince ezilmez.
import { createClient } from 'jsr:@supabase/supabase-js@2';
import { affectedUsers, clinicAttribute, clinicSubs, fromEvent, fromSubscriber, UUID, type Sub } from './state.ts';
import { mailAllowed, mailRequest, membershipMail, priceNote } from './mail.ts';

const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
  auth: { persistSession: false },
});

// Sabit sürede karşılaştırma (secret tahmini zamanlamadan öğrenilemesin)
function same(a: string, b: string) {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return diff === 0;
}

// RevenueCat'ten kullanıcının güncel kaydı. undefined = okunamadı (RevenueCat yeniden denesin).
async function readSubscriber(userId: string, key: string): Promise<any | undefined> {
  const r = await fetch(`https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(userId)}`, {
    headers: { authorization: `Bearer ${key}`, accept: 'application/json' },
  }).catch(() => null);
  if (!r?.ok) {
    console.error('revenuecat', r?.status);
    return undefined;
  }
  return await r.json().catch(() => undefined);
}

// Yeni aboneliğin kliniği: abone niteliğindeki alan (uzman orada etkin sahipse); nitelik yoksa uzmanın varsayılan
// kliniği (sahipse). Nitelik var ama uzman orada sahip değilse null: başka bir kliniğe yazılmaz, günlüğe düşer.
async function clinicTarget(userId: string, attr: string | null): Promise<string | null> {
  if (attr) {
    const { data } = await db.from('clinic_members').select('clinic_id')
      .eq('clinic_id', attr).eq('clinician_id', userId).eq('role', 'owner').eq('status', 'active').maybeSingle();
    return data ? attr : null;
  }
  const { data: me } = await db.from('clinicians').select('clinic_id, role').eq('id', userId).maybeSingle();
  return me?.clinic_id && me.role === 'owner' ? me.clinic_id : null;
}

// Klinik sahibinin klinik ürünlerini üyeliğe yazar. false = hata (500, RevenueCat yeniden dener).
async function applyClinic(userId: string, body: any, allowSandbox: boolean, e: any): Promise<boolean> {
  const subs = clinicSubs(body, Date.now(), allowSandbox);
  const { data: rows } = await db.from('billing_subscriptions').select('external_id, plan_id, status')
    .eq('source', 'revenuecat').like('external_id', `${userId}:%`);
  // Bilinen abonelik kliniğinde kalır (billing_apply'a klinik verilmez): sonradan başka alana geçmek yenilemeyi kaydırmaz.
  const known = new Set((rows ?? []).map((o) => o.external_id));
  // RevenueCat'te artık görünmeyen (ör. TRANSFER ile başka hesaba geçen) eski satırlar bugün biter.
  const gone = (rows ?? []).filter((o) => (o.status === 'active' || o.status === 'canceled')
    && !subs.some((c) => `${userId}:${c.productId}` === o.external_id));
  let ok = true;
  for (const o of gone) {
    const { error } = await db.rpc('billing_apply', {
      p_source: 'revenuecat', p_external_id: o.external_id, p_clinic_id: null, p_plan_id: o.plan_id, p_status: 'expired',
      p_period_end: new Date().toISOString(), p_auto_renew: false, p_environment: null, p_payload: { type: e.type },
    });
    if (error) { console.error(error.message); ok = false; }
  }
  if (!subs.length) return ok;
  const fresh = subs.filter((c) => !known.has(`${userId}:${c.productId}`));
  const target = fresh.length ? await clinicTarget(userId, clinicAttribute(body)) : null;
  for (const c of subs) {
    const ext = `${userId}:${c.productId}`;
    if (!known.has(ext) && !target) {
      console.error('klinik aboneliği sahibi olmayan hesapta', userId);
      continue;
    }
    // Google Play (Android hazırlığı, 11 Aralık 2026): RevenueCat Play ürününü "abonelik:temel plan" diye adlandırır; Play
    // abonelik kimlikleri Apple'dakilerle aynı seçildiği için ":"den önceki kısım aynı plana düşer (clinic-app docs/android/README.md)
    const { data: plan } = await db.from('billing_plans').select('id').eq('apple_product_id', c.productId.split(':')[0]).maybeSingle();
    if (!plan) { console.error('bilinmeyen ürün', c.productId); continue; }
    const { error } = await db.rpc('billing_apply', {
      p_source: 'revenuecat', p_external_id: ext, p_clinic_id: known.has(ext) ? null : target, p_plan_id: plan.id,
      p_status: c.status, p_period_end: c.periodEnd, p_auto_renew: c.autoRenew,
      p_environment: e.environment ?? null, p_payload: { type: e.type },
    });
    if (error && error.code !== 'P0409') { console.error(error.message); ok = false; }   // P0409: başka kliniğe bağlı, yeniden deneme anlamsız
  }
  return ok;
}

// Bir kullanıcının ailesine yazar. false = hata (500 dön, RevenueCat yeniden dener).
async function apply(userId: string, sub: Sub | null): Promise<boolean> {
  const { data: profile } = await db.from('profiles').select('family_id').eq('id', userId).maybeSingle();
  if (!profile?.family_id) return true;
  const { data: cur } = await db.from('family_subscriptions').select('source, plan')
    .eq('family_id', profile.family_id).maybeSingle();
  if (!sub) {
    // Bu kullanıcıda hiç abonelik yok (ör. TRANSFER ile başka hesaba geçti): yalnız mağaza kaynaklı premium kapanır.
    if (cur?.source !== 'store' || cur?.plan !== 'premium') return true;
    sub = { plan: 'free', status: 'expired', billing: 'monthly', periodEnd: null, autoRenew: false, productId: null, transactionId: null };
  }
  if (sub.plan === 'free' && cur && cur.source !== 'store') return true;   // elle verilen istisna korunur
  const { error } = await db.rpc('set_family_subscription', {
    p_family: profile.family_id, p_plan: sub.plan, p_billing: sub.billing, p_status: sub.status,
    p_period_end: sub.periodEnd, p_auto_renew: sub.autoRenew, p_product_id: sub.productId,
    p_transaction_id: sub.transactionId, p_source: 'store',
  });
  if (error) console.error(error.message);
  return !error;
}

// Son ödenen tutar ve bekleyen plan değişikliği (yıllık yenileme bilgisi için, akislar.md 35.6). Hata ödeme kaydını bozmaz.
async function notePrice(e: any): Promise<void> {
  const n = priceNote(e);
  if (!n || !UUID.test(String(e.app_user_id ?? ''))) return;
  const { error } = await db.rpc('billing_price_note', {
    p_external_id: `${e.app_user_id}:${n.productId}`, p_amount: n.amount, p_currency: n.currency, p_next_product: n.nextProduct,
  });
  if (error) console.error('tutar kaydı', error.code);
}

// Üyelik e-postası (sozlesme/akislar.md 35): kayıt başarıyla yazıldıktan sonra, yalnız kliniğe gerçekten bağlı abonelik için.
// Hata webhook'u bozmaz: yalnız kod günlüğe düşer (adres ve içerik yazılmaz).
async function sendMembershipMail(e: any): Promise<void> {
  try {
    const key = Deno.env.get('RESEND_API_KEY') ?? '', mailFrom = Deno.env.get('MAIL_FROM') ?? '';
    if (!key || !mailFrom.includes('@') || !e.id || !mailAllowed(Deno.env.get('MEMBERSHIP_EMAILS') ?? '', e.environment)) return;
    const mail = membershipMail(e, Date.now());
    if (!mail || !UUID.test(String(e.app_user_id ?? ''))) return;
    const { data: row } = await db.from('billing_subscriptions').select('clinic_id')
      .eq('source', 'revenuecat').eq('external_id', `${e.app_user_id}:${mail.productId}`).maybeSingle();
    if (!row) return;
    if (mail.kind === 'ended' || mail.kind === 'refunded') {
      // Klinikte süren başka bir ücretli abonelik varsa (ör. Pro'dan Klinik'e geçiş) "ücretsiz plana geçtin" denmez
      const { data: other, error } = await db.from('billing_subscriptions').select('id').eq('clinic_id', row.clinic_id)
        .in('status', ['active', 'canceled']).gt('period_end', new Date().toISOString()).limit(1);
      if (error || other?.length) return;
    }
    const { data: owner } = await db.auth.admin.getUserById(e.app_user_id);
    const to = owner?.user?.email;
    if (!to) return;
    const q = mailRequest(mail, { to, mailFrom, eventId: String(e.id), key });
    const r = await fetch(q.url, { method: 'POST', headers: q.headers, body: JSON.stringify(q.body), signal: AbortSignal.timeout(10000) });
    if (!r.ok) console.error('üyelik e-postası', mail.kind, r.status);
  } catch (x) {
    console.error('üyelik e-postası', (x as Error)?.name ?? 'hata');
  }
}

Deno.serve(async (req) => {
  const secret = Deno.env.get('BILLING_WEBHOOK_SECRET') ?? '';
  if (req.method !== 'POST') return new Response('POST', { status: 405 });
  if (secret.length < 24 || !same(req.headers.get('authorization') ?? '', `Bearer ${secret}`)) {
    return new Response('yetkisiz', { status: 401 });
  }
  const body = await req.json().catch(() => null);
  const e = body?.event;
  if (!e?.type) return Response.json({ error: 'olay yok' }, { status: 400 });
  const allowSandbox = Deno.env.get('BILLING_ALLOW_SANDBOX') === '1';
  if (e.environment === 'SANDBOX' && !allowSandbox) return Response.json({ skipped: 'sandbox' });

  const users = affectedUsers(e).filter((u) => UUID.test(u));
  if (!users.length) return Response.json({ skipped: 'anonim RevenueCat kullanıcısı' });
  const key = Deno.env.get('REVENUECAT_API_KEY') ?? '';

  let ok = true;
  for (const userId of users) {
    let sub: Sub | null | undefined;
    if (key) {
      const body = await readSubscriber(userId, key);
      if (body === undefined) { ok = false; continue; }
      sub = fromSubscriber(body, Date.now(), allowSandbox);
      ok = (await applyClinic(userId, body, allowSandbox, e)) && ok;
    } else {
      if (e.type === 'TRANSFER') continue;   // anahtarsız yolda iki tarafın durumu bilinemez
      sub = fromEvent(e);
      if (!sub) continue;
    }
    ok = (await apply(userId, sub)) && ok;
  }
  if (ok) {
    await notePrice(e).catch(() => console.error('tutar kaydı'));
    await sendMembershipMail(e);
  }
  return ok ? Response.json({ ok: true }) : Response.json({ error: 'kaydedilemedi' }, { status: 500 });
});
