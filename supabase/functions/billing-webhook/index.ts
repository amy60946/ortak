// billing-webhook: RevenueCat abonelik olaylarını aile aboneliğine (family_subscriptions) ve klinik üyeliğine
// (billing_apply, kaynak 'revenuecat') yazar.
// Karar (kullanıcı, 22 Ekim 2026): ParentApp ve ClinicApp ödemesi RevenueCat ile; klinik sahibi birey olarak öder. HENÜZ YAYINDA DEĞİL — kurulum CANLIYA_ALMA.md 1.8.
//   RevenueCat → Project → Integrations → Webhooks: URL = https://<proje>.supabase.co/functions/v1/billing-webhook,
//   Authorization header = "Bearer <BILLING_WEBHOOK_SECRET>".
//   ParentApp, RevenueCat'e oturumdaki kullanıcının kimliğiyle (Supabase auth user id) giriş yapar: app_user_id → ailesi.
// Secret'lar (Supabase → Edge Functions → Secrets): BILLING_WEBHOOK_SECRET (≥ 24 karakter),
//   REVENUECAT_API_KEY (RevenueCat gizli anahtarı, sk_…; zorunlu, yoksa 503: durum her olayda RevenueCat'ten yeniden okunur,
//   böylece olay sırası karışsa da ve "geri yükle" başka hesaba geçse de (TRANSFER) doğru yazılır),
//   MEMBERSHIP_EMAILS=1 Leikki Uzman üyelik e-postalarını açar ("test": deneme satın almaları da; yoksa kapalı; RESEND_API_KEY + MAIL_FROM ister),
//   BILLING_ALLOW_SANDBOX=1 yalnız denemede. "Verify JWT" kapalı (çağıran RevenueCat).
// Ürün kimlikleri: parentapp.premium.monthly / parentapp.premium.yearly; ClinicApp com.clinicapp.uzman.{solo,clinic}.{monthly,yearly}
//   (yalnız klinik sahibi; klinik yolu REVENUECAT_API_KEY ister; klinik = abone niteliği `clinic_id`, yoksa varsayılan alan).
//   Elle verilen (manual/web) premium,
//   mağaza aboneliği bitince ezilmez.
import { createClient } from 'jsr:@supabase/supabase-js@2';
import { affectedUsers, UUID } from './state.ts';
import { mailAllowed, mailRequest, membershipMail, priceNote } from './mail.ts';
import { reconcile } from './apply.ts';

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

// Son ödenen tutar ve bekleyen plan değişikliği (yıllık yenileme bilgisi için, akislar.md 35.6). Hata ödeme kaydını bozmaz.
async function notePrice(e: any): Promise<void> {
  const n = priceNote(e);
  if (!n || !UUID.test(String(e.app_user_id ?? ''))) return;
  const { error } = await db.rpc('billing_price_note', {
    p_external_id: `${e.app_user_id}:${n.productId}`, p_amount: n.amount, p_currency: n.currency, p_next_product: n.nextProduct,
    p_at: Number.isFinite(e.event_timestamp_ms) ? new Date(e.event_timestamp_ms).toISOString() : null,
  });
  if (error) throw new Error(error.code ?? 'tutar kaydı');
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
  // Durum olaydan değil, RevenueCat'in güncel kaydından yazılır: olay sırası karışsa da, abonelik başka hesaba geçse de doğru kalır.
  const key = Deno.env.get('REVENUECAT_API_KEY') ?? '';
  if (!key) { console.error('REVENUECAT_API_KEY tanımlı değil'); return Response.json({ error: 'yapılandırma eksik' }, { status: 503 }); }

  const ok = await reconcile(users, e, { db, read: (u) => readSubscriber(u, key), allowSandbox, now: Date.now });
  if (ok) {
    // Yazılamayan tutar ya da plan değişikliği yıllık yenileme bilgisini yanıltır: 500 döner, RevenueCat yeniden dener (yazım tekrarlanabilir)
    try { await notePrice(e); } catch (x) {
      console.error('tutar kaydı', (x as Error)?.message);
      return Response.json({ error: 'kaydedilemedi' }, { status: 500 });
    }
    await sendMembershipMail(e);
  }
  return ok ? Response.json({ ok: true }) : Response.json({ error: 'kaydedilemedi' }, { status: 500 });
});
