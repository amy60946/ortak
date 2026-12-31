// billing-webhook için saf hesap: RevenueCat verisinden aile aboneliği satırını çıkarır (ağ ve veritabanı yok, testli).
// Test: node --experimental-strip-types --test supabase/functions/billing-webhook/state.test.ts

export const PRODUCT_PREFIX = 'parentapp.premium.';
export const CLINIC_PREFIX = 'com.clinicapp.uzman.';
export const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export type Sub = {
  plan: 'premium' | 'free';
  status: 'active' | 'grace' | 'canceled' | 'expired' | 'refunded';
  billing: 'monthly' | 'yearly';
  periodEnd: string | null;
  autoRenew: boolean;
  productId: string | null;
  transactionId: string | null;
};

const billingOf = (product: string): Sub['billing'] => (/year|annual|yillik/i.test(product) ? 'yearly' : 'monthly');
const ms = (iso: string | null | undefined) => (iso ? Date.parse(iso) : NaN);

// RevenueCat REST v1 `GET /subscribers/{id}` yanıtındaki tek aboneliğin güncel durumu.
function stateOf(product: string, s: any, nowMs: number): Sub {
  // Ücretsiz denemede ödeme yoktur: işlem kimliği verilmez, davet ödülü ilk ödemeyi bekler (referral_on_paid)
  const base = { billing: billingOf(product), productId: product, transactionId: s.period_type === 'trial' ? null : s.store_transaction_id ?? null };
  if (s.refunded_at) {
    return { ...base, plan: 'free', status: 'refunded', periodEnd: s.expires_date ?? null, autoRenew: false };
  }
  const exp = ms(s.expires_date);
  const grace = ms(s.grace_period_expires_date);
  const autoRenew = !s.unsubscribe_detected_at;
  // Erişim, dönem sonu ile Apple'ın ödeme sorunu ek süresinden geç olanına kadar sürer: ek süre dönem bitmeden bildirilir.
  const end = grace > exp ? s.grace_period_expires_date : s.expires_date ?? null;
  if (!Number.isFinite(exp) || ms(end) > nowMs) {
    const status = s.billing_issues_detected_at || !(exp > nowMs || !Number.isFinite(exp)) ? 'grace' : autoRenew ? 'active' : 'canceled';
    return { ...base, plan: 'premium', status, periodEnd: end, autoRenew };
  }
  return { ...base, plan: 'free', status: 'expired', periodEnd: s.expires_date ?? null, autoRenew: false };
}

function subsWith(body: any, prefix: string, allowSandbox: boolean): [string, any][] {
  const subs: Record<string, any> = body?.subscriber?.subscriptions ?? {};
  return Object.entries(subs).filter(([p, s]) => p.startsWith(prefix) && (!s?.is_sandbox || allowSandbox));
}

export const entitled = (s: Sub | null | undefined): boolean => s?.plan === 'premium';

// RevenueCat'in kaydı okuduğu an. Yazmada "daha yeni okuma yazılmış mı" denetimi buna göre yapılır (p_as_of).
export const snapshotMs = (body: any, fallbackMs: number): number =>
  (Number.isFinite(body?.request_date_ms) ? body.request_date_ms : fallbackMs);

// ParentApp: önce süren abonelikler, sonra en geç biteni (iade edilmiş yıllık, süren aylığın önüne geçmez). null = hiç abonelik yok.
export function fromSubscriber(body: any, nowMs: number, allowSandbox: boolean): Sub | null {
  const end = (s: Sub) => (s.periodEnd ? ms(s.periodEnd) || 0 : Infinity);
  let best: Sub | null = null;
  for (const [product, raw] of subsWith(body, PRODUCT_PREFIX, allowSandbox)) {
    const s = stateOf(product, raw, nowMs);
    if (!best || (entitled(s) !== entitled(best) ? entitled(s) : end(s) > end(best))) best = s;
  }
  return best;
}

// ClinicApp (kullanıcı kararı 22 Ekim 2026: klinik sahibi birey olarak öder): uzmanın her klinik ürünü ayrı satır;
// klinik planını sunucu en geniş etkin abonelikten seçer (billing_recompute). status billing_subscriptions değerleriyle.
export type ClinicSub = { productId: string; status: 'active' | 'canceled' | 'expired' | 'refunded'; periodEnd: string | null; autoRenew: boolean };
export function clinicSubs(body: any, nowMs: number, allowSandbox: boolean): ClinicSub[] {
  return subsWith(body, CLINIC_PREFIX, allowSandbox).map(([product, s]) => {
    const st = stateOf(product, s, nowMs);
    // Ek süre (grace) klinikte etkin sayılır: erişim ek süre bitene dek açık kalır.
    return { productId: product, status: st.status === 'grace' ? 'active' : st.status, periodEnd: st.periodEnd, autoRenew: st.autoRenew };
  });
}

// ClinicApp çalışma alanları (akislar.md 21): üyelik hangi klinik için alındı. Uygulama satın almadan ve geri yüklemeden
// hemen önce RevenueCat abone niteliği `clinic_id`'yi seçili alana yazar (clinic-app src/lib/store.ios.ts).
// Yoksa (eski sürüm) ya da biçimi bozuksa null: uzmanın varsayılan kliniği kullanılır.
export function clinicAttribute(body: any): string | null {
  const v = body?.subscriber?.subscriber_attributes?.clinic_id?.value;
  return typeof v === 'string' && UUID.test(v) ? v.toLowerCase() : null;
}

// Olayın etkilediği kullanıcılar: normalde app_user_id; TRANSFER'de (geri yükleme başka hesaba geçti) iki taraf.
export function affectedUsers(e: any): string[] {
  const ids = e.type === 'TRANSFER'
    ? [...(e.transferred_from ?? []), ...(e.transferred_to ?? [])]
    : [e.app_user_id];
  return [...new Set(ids.filter((x: unknown): x is string => typeof x === 'string'))];
}
