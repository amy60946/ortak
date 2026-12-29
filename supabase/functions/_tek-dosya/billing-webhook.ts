// ÜRETİLDİ — elle düzenlenmez. Kaynak: supabase/functions/billing-webhook/index.ts + state.ts + mail.ts + apply.ts (tek dosyada birleşik).
// Neden: Supabase panelindeki editörde ikinci dosya eklemek hata verdi (11 Kasım 2026); bu dosya tek başına yapıştırılır.
// Kaynak değişirse yeniden üretilir (python3 tools/tek_dosya.py billing-webhook); iki sürümün derlenmiş çıktısı aynı olmalıdır.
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
// ---- state.ts (birleşik) ----
// billing-webhook için saf hesap: RevenueCat verisinden aile aboneliği satırını çıkarır (ağ ve veritabanı yok, testli).
// Test: node --experimental-strip-types --test supabase/functions/billing-webhook/state.test.ts

const PRODUCT_PREFIX = 'parentapp.premium.';
const CLINIC_PREFIX = 'com.clinicapp.uzman.';
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

type Sub = {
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

const entitled = (s: Sub | null | undefined): boolean => s?.plan === 'premium';

// RevenueCat'in kaydı okuduğu an. Yazmada "daha yeni okuma yazılmış mı" denetimi buna göre yapılır (p_as_of).
const snapshotMs = (body: any, fallbackMs: number): number =>
  (Number.isFinite(body?.request_date_ms) ? body.request_date_ms : fallbackMs);

// ParentApp: önce süren abonelikler, sonra en geç biteni (iade edilmiş yıllık, süren aylığın önüne geçmez). null = hiç abonelik yok.
function fromSubscriber(body: any, nowMs: number, allowSandbox: boolean): Sub | null {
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
type ClinicSub = { productId: string; status: 'active' | 'canceled' | 'expired' | 'refunded'; periodEnd: string | null; autoRenew: boolean };
function clinicSubs(body: any, nowMs: number, allowSandbox: boolean): ClinicSub[] {
  return subsWith(body, CLINIC_PREFIX, allowSandbox).map(([product, s]) => {
    const st = stateOf(product, s, nowMs);
    // Ek süre (grace) klinikte etkin sayılır: erişim ek süre bitene dek açık kalır.
    return { productId: product, status: st.status === 'grace' ? 'active' : st.status, periodEnd: st.periodEnd, autoRenew: st.autoRenew };
  });
}

// ClinicApp çalışma alanları (akislar.md 21): üyelik hangi klinik için alındı. Uygulama satın almadan ve geri yüklemeden
// hemen önce RevenueCat abone niteliği `clinic_id`'yi seçili alana yazar (clinic-app src/lib/store.ios.ts).
// Yoksa (eski sürüm) ya da biçimi bozuksa null: uzmanın varsayılan kliniği kullanılır.
function clinicAttribute(body: any): string | null {
  const v = body?.subscriber?.subscriber_attributes?.clinic_id?.value;
  return typeof v === 'string' && UUID.test(v) ? v.toLowerCase() : null;
}

// Olayın etkilediği kullanıcılar: normalde app_user_id; TRANSFER'de (geri yükleme başka hesaba geçti) iki taraf.
function affectedUsers(e: any): string[] {
  const ids = e.type === 'TRANSFER'
    ? [...(e.transferred_from ?? []), ...(e.transferred_to ?? [])]
    : [e.app_user_id];
  return [...new Set(ids.filter((x: unknown): x is string => typeof x === 'string'))];
}
// ---- index.ts devamı ----
// ---- mail.ts (birleşik) ----
// Leikki Uzman üyelik e-postaları (24 Aralık 2026; sozlesme/akislar.md 35): RevenueCat olayından konu + metin + HTML çıkarır.
// Ağ ve veritabanı yok, testli: node --experimental-strip-types --test supabase/functions/billing-webhook/mail.test.ts
// Makbuz ve fatura DEĞİLDİR: ödemeyi App Store / Google Play alır, makbuzu onlar gönderir; metin bunu söyler. Tutar yalnız olayda
// mağazadan gelen gerçek tutar varsa yazılır (fiyat tablomuzdan tahmin edilmez). Yenilemede e-posta gitmez (mağaza makbuzu yeter).
// Leikki (ebeveyn) ücretsizdir, onun ürünlerine e-posta yoktur.

// MARKA-BAŞ (tek kaynak supabase/functions/_marka/marka.ts; başka dosyada elle değiştirme: node tools/eposta/uret.mjs)
// E-posta kalıbı: Leikki ve Leikki Uzman aynı iskelet, marka simgesi + adı üstte. Simge kendi sitemizdeki sabit PNG'dir (SVG'yi
// Gmail göstermez); adreste kişiye özel bir şey yoktur, açılma izlenmez. Görsel kapalıysa marka adı yazı olarak yine görünür.
// Renkler uygulamalardaki açık / koyu paletle aynı (parent-app ve clinic-app src/theme.ts). HTML yorumu kullanılmaz: Supabase
// Auth şablon motoru (Go html/template) yorumları siler.
type MkBrand = { name: string; icon: string; tint: string; accent: string; site: string; siteName: string };
const MK_MOYO: MkBrand = {
  name: 'Leikki', icon: 'https://leikki.com.tr/img/apple-touch-icon.png', tint: '#EEF0FF', accent: '#4C57D9',
  site: 'https://leikki.com.tr', siteName: 'leikki.com.tr',
};
const MK_MERCEK: MkBrand = {
  name: 'Leikki Uzman', icon: 'https://leikki.com.tr/uzman/assets/icon.png', tint: '#F4F4F6', accent: '#171717',
  site: 'https://leikki.com.tr/uzman', siteName: 'leikki.com.tr/uzman',
};
const MK_SUPPORT_URL = 'https://leikki.com.tr/destek';
const MK_PRIVACY_URL = 'https://leikki.com.tr/yasal/gizlilik';
const MK_FONT = `-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif`;
const mkEsc = (s: string) => s.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]!));
// Parçalar: metin HTML olarak verilir (dışarıdan gelen değer önce mkEsc'ten geçer)
const mkP = (html: string) => `<p class="mk-t" style="margin:0 0 16px;font-size:16px;line-height:24px;color:#171717">${html}</p>`;
const mkNote = (html: string) => `<p class="mk-m" style="margin:0 0 12px;font-size:14px;line-height:21px;color:#5C5C5C">${html}</p>`;
const mkButton = (href: string, label: string) =>
  `<table role="presentation" cellpadding="0" cellspacing="0" style="margin:8px 0 24px"><tr><td class="mk-b" style="background:#171717;border-radius:999px">` +
  `<a class="mk-bt" href="${href}" style="display:inline-block;padding:15px 30px;font-size:16px;line-height:20px;font-weight:700;color:#ffffff;text-decoration:none">${label}</a></td></tr></table>`;
const mkCode = (label: string, code: string, sub: string) =>
  `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin:4px 0 22px"><tr><td class="mk-i" align="center" style="background:#F4F4F6;border-radius:16px;padding:20px 12px">` +
  `<div class="mk-m" style="font-size:13px;line-height:18px;color:#5C5C5C">${label}</div>` +
  `<div class="mk-t" style="font-size:32px;line-height:44px;font-weight:800;letter-spacing:6px;color:#171717;font-family:Menlo,Consolas,monospace">${code}</div>` +
  (sub ? `<div class="mk-m" style="font-size:13px;line-height:18px;color:#5C5C5C">${sub}</div>` : '') + `</td></tr></table>`;
const mkRows = (rows: [string, string][]) =>
  `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin:4px 0 22px"><tr><td class="mk-i" style="background:#F4F4F6;border-radius:16px;padding:8px 18px">` +
  `<table role="presentation" width="100%" cellpadding="0" cellspacing="0">` + rows.map(([k, v], i) => {
    const line = i ? 'border-top:1px solid #E4E4E7;' : '';
    return `<tr><td class="mk-m mk-l" valign="top" style="${line}padding:11px 12px 11px 0;font-size:14px;line-height:20px;color:#5C5C5C">${k}</td>` +
      `<td class="mk-t mk-l" align="right" valign="top" style="${line}padding:11px 0;font-size:14px;line-height:20px;font-weight:700;color:#171717">${v}</td></tr>`;
  }).join('') + `</table></td></tr></table>`;
const mkSteps = (steps: string[]) =>
  `<table role="presentation" cellpadding="0" cellspacing="0" style="margin:0 0 18px">` + steps.map((s, i) =>
    `<tr><td valign="top" style="padding:6px 12px 6px 0"><div class="mk-i mk-t" style="width:26px;height:26px;border-radius:13px;background:#F4F4F6;color:#171717;font-weight:700;font-size:13px;line-height:26px;text-align:center">${i + 1}</div></td>` +
    `<td class="mk-t" style="padding:7px 0;font-size:16px;line-height:24px;color:#171717">${s}</td></tr>`).join('') + `</table>`;
const mkLink = (href: string, label: string) => `<a class="mk-t" href="${href}" style="color:#171717;font-weight:700">${label}</a>`;
// Kalıp: ön izleme satırı, simge + ad, başlık, gövde, alt bilgi (neden geldi + destek + gizlilik; tanıtımda listeden çıkma)
function mkShell(o: { brand: MkBrand; label?: string; title: string; pre: string; heading?: string; body: string; foot: string; unsubscribe?: string }): string {
  const b = o.brand;
  const small = (href: string, label: string) => `<a class="mk-m" href="${href}" style="color:#5C5C5C;text-decoration:underline">${label}</a>`;
  return `<!doctype html>
<html lang="tr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="color-scheme" content="light dark"><meta name="supported-color-schemes" content="light dark"><title>${o.title}</title>
<style>
@media (max-width:480px){.mk-p{padding-left:22px !important;padding-right:22px !important}}
@media (prefers-color-scheme:dark){.mk-bg{background:#0E0E10 !important}.mk-c{background:#1B1B1E !important}.mk-h,.mk-i{background:#27272B !important}.mk-t{color:#F2F2F3 !important}.mk-m{color:#A6A6AC !important}.mk-l{border-color:#3A3A3E !important}.mk-ic{box-shadow:0 0 0 1px #55555C !important}.mk-b{background:#F2F2F3 !important}.mk-bt{color:#171717 !important}}
</style></head>
<body class="mk-bg" style="margin:0;padding:0;background:#EFEFF2;font-family:${MK_FONT}">
<div style="display:none;max-height:0;overflow:hidden">${o.pre}</div>
<table role="presentation" class="mk-bg" width="100%" cellpadding="0" cellspacing="0" style="background:#EFEFF2"><tr><td align="center" style="padding:28px 12px">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:560px">
<tr><td class="mk-h mk-p" style="background:${b.tint};border-radius:22px 22px 0 0;padding:20px 32px">
<table role="presentation" cellpadding="0" cellspacing="0"><tr>
<td style="padding-right:12px"><img class="mk-ic" src="${b.icon}" width="44" height="44" alt="" style="display:block;width:44px;height:44px;border:0;border-radius:10px"></td>
<td class="mk-t" style="font-size:20px;line-height:26px;font-weight:800;letter-spacing:-.2px;color:#171717">${o.label ?? b.name}</td>
</tr></table>
</td></tr>
<tr><td class="mk-c mk-p" style="background:#ffffff;border-radius:0 0 22px 22px;padding:32px 32px 22px">
${o.heading ? `<h1 class="mk-t" style="margin:0 0 16px;font-size:25px;line-height:31px;font-weight:800;letter-spacing:-.4px;color:#171717">${o.heading}</h1>\n` : ''}${o.body}
</td></tr>
<tr><td class="mk-m mk-p" style="padding:20px 32px;font-size:12px;line-height:19px;color:#5C5C5C">
${o.foot}<br>
${o.unsubscribe ? `${small(o.unsubscribe, 'Listeden çık')} &nbsp;·&nbsp; ` : ''}${small(b.site, b.siteName)} &nbsp;·&nbsp; ${small(MK_SUPPORT_URL, 'Destek')} &nbsp;·&nbsp; ${small(MK_PRIVACY_URL, 'Gizlilik')}
</td></tr>
</table></td></tr></table></body></html>
`;
}
// MARKA-SON

type MembershipKind = 'started' | 'changed' | 'resumed' | 'canceled' | 'payment' | 'ended' | 'refunded';
type MembershipMail = { kind: MembershipKind; productId: string; subject: string; text: string; html: string };

const PLAN_RE = /^com\.clinicapp\.uzman\.(solo|clinic)\.(monthly|yearly)(?::.*)?$/;
function planOf(product: unknown) {
  const m = typeof product === 'string' ? PLAN_RE.exec(product) : null;
  return m ? { name: `Leikki Uzman ${m[1] === 'solo' ? 'Pro' : 'Klinik'}`, period: m[2] === 'yearly' ? 'Yıllık' : 'Aylık', per: m[2] === 'yearly' ? 'yıl' : 'ay' } : null;
}
// of: "App Store'un", at: "App Store'da", from: "App Store'dan"
const STORES: Record<string, { name: string; at: string; url: string; cancel: string }> = {
  APP_STORE: { name: 'App Store', at: 'App Store’da', url: 'https://apps.apple.com/account/subscriptions',
               cancel: 'iPhone veya iPad’de Ayarlar\u00A0›\u00A0adın\u00A0›\u00A0Abonelikler' },
  PLAY_STORE: { name: 'Google Play', at: 'Google Play’de', url: 'https://play.google.com/store/account/subscriptions',
                cancel: 'Google Play › profilin › Ödemeler ve abonelikler › Abonelikler' },
};
STORES.MAC_APP_STORE = STORES.APP_STORE;

const dateText = (ms: unknown) => (typeof ms === 'number' && Number.isFinite(ms)
  ? new Date(ms).toLocaleDateString('tr-TR', { timeZone: 'Europe/Istanbul', day: 'numeric', month: 'long', year: 'numeric' }) : '');
function moneyText(amount: unknown, currency: unknown): string {
  if (typeof amount !== 'number' || !(amount > 0) || typeof currency !== 'string' || !/^[A-Z]{3}$/.test(currency)) return '';
  const n = new Intl.NumberFormat('tr-TR', { minimumFractionDigits: 2, maximumFractionDigits: 2 }).format(amount);
  return `${n} ${currency === 'TRY' ? 'TL' : currency}`;
}

function kindOf(e: any): MembershipKind | null {
  switch (e?.type) {
    case 'INITIAL_PURCHASE': return 'started';
    case 'PRODUCT_CHANGE': return planOf(e.new_product_id) && e.new_product_id !== e.product_id ? 'changed' : null;
    case 'UNCANCELLATION': return 'resumed';
    case 'BILLING_ISSUE': return 'payment';
    // BILLING_ERROR iptali BILLING_ISSUE ile birlikte gelir; ikinci e-posta gitmez
    case 'CANCELLATION': return e.cancel_reason === 'UNSUBSCRIBE' ? 'canceled' : e.cancel_reason === 'CUSTOMER_SUPPORT' ? 'refunded' : null;
    // İadenin ardından gelen bitiş olayı ikinci e-posta üretmez
    case 'EXPIRATION': return ['CUSTOMER_SUPPORT', 'SUBSCRIPTION_PAUSED'].includes(e.expiration_reason) ? null : 'ended';
    default: return null;
  }
}

// Secret MEMBERSHIP_EMAILS: "1" yalnız gerçek satın almalar, "test" deneme (sandbox) satın almaları da; başka değer ya da boş = kapalı
const mailAllowed = (flag: string, environment: unknown) =>
  (flag === '1' && environment === 'PRODUCTION') || (flag === 'test' && (environment === 'PRODUCTION' || environment === 'SANDBOX'));

function membershipMail(e: any, nowMs: number): MembershipMail | null {
  const kind = kindOf(e);
  const plan = planOf(e?.product_id);
  const store = STORES[String(e?.store ?? '')];
  if (!kind || !plan || !store) return null;
  const end = dateText(e.expiration_at_ms);
  const ahead = typeof e.expiration_at_ms === 'number' && e.expiration_at_ms > nowMs;
  if ((kind === 'canceled' || kind === 'resumed') && !ahead) return null;   // dönem zaten bitmiş: "Üyeliğin sona erdi" gider
  const price = moneyText(e.price_in_purchased_currency, e.currency);
  const planRow: [string, string] = ['Plan', plan.name];
  const base: [string, string][] = [planRow, ['Dönem', plan.period]];
  const pay: [string, string] = ['Ödeme', store.name];
  const receipt = `Ödemeyi ${store.name} alır, makbuzunu da ${store.name} gönderir. Bu e-posta makbuz ya da fatura değildir.`;
  const free = 'Hesabın ücretsiz planla açık. Kayıtların silinmedi; ücretsiz plan sınırını aşan aileler, yeniden üye olana kadar kilitli görünür.';
  let subject = '', lead = '', rows: [string, string][] = [], notes: string[] = [], button = 'Üyeliği yönet';
  switch (kind) {
    case 'started':
      subject = `${plan.name} üyeliğin başladı`;
      lead = 'Teşekkürler. Bütün ailelerinle sınırsız çalışabilirsin.';
      rows = [...base, ...(price ? [['Tutar', `${price} / ${plan.per}`] as [string, string]] : []), ...(ahead ? [['Sonraki yenileme', end] as [string, string]] : []), pay];
      notes = ['Üyeliğin her dönem kendiliğinden yenilenir. İptal edersen ödediğin dönemin sonuna kadar açık kalır.', `İptal yolu: ${store.cancel}.`, receipt];
      break;
    case 'changed': {
      const next = planOf(e.new_product_id)!;
      subject = 'Üyelik planın değişiyor';
      lead = 'Plan değişikliğin alındı.';
      rows = [['Şimdiki plan', `${plan.name} · ${plan.period}`], ['Yeni plan', `${next.name} · ${next.period}`], pay];
      notes = [`Yeni planın başlangıç günü ve tutarı ${store.at}ki abonelikler sayfanda yazar.`, receipt];
      break;
    }
    case 'resumed':
      subject = 'Üyeliğin yenilenmeye devam edecek';
      lead = 'İptalini geri aldın, üyeliğin kesintisiz sürüyor.';
      rows = [...base, ['Sonraki yenileme', end], pay];
      notes = [`İptal yolu: ${store.cancel}.`];
      break;
    case 'canceled':
      subject = 'Üyeliğin yenilenmeyecek';
      lead = `İptalin alındı, yeni ödeme alınmayacak. ${plan.name} ${end} tarihine kadar açık.`;
      rows = [...base, ['Açık kalacağı son gün', end], pay];
      notes = ['O günden sonra hesabın ücretsiz plana geçer. Kayıtların silinmez; ücretsiz plan sınırını aşan aileler kilitli görünür.', `Fikrini değiştirirsen abonelikler sayfandan yeniden başlatabilirsin.`];
      break;
    case 'payment': {
      const grace = typeof e.grace_period_expiration_at_ms === 'number' && e.grace_period_expiration_at_ms > nowMs ? dateText(e.grace_period_expiration_at_ms) : '';
      subject = 'Üyelik ödemen alınamadı';
      lead = `${store.name} üyelik ödemeni alamadı. Üyeliğinin kapanmaması için ödeme yöntemini kontrol et.`;
      rows = [...base, ...(grace ? [['Açık kalacağı son gün', grace] as [string, string]] : []), pay];
      notes = [`Sık görülen nedenler: süresi geçmiş kart, yetersiz bakiye, bankanın ek onay istemesi. ${store.name} ödemeyi yeniden dener.`, 'Kart bilgini biz görmeyiz ve e-postayla istemeyiz.'];
      button = 'Ödeme yöntemini kontrol et';
      break;
    }
    case 'ended':
      subject = 'Üyeliğin sona erdi';
      lead = `${plan.name} üyeliğin bitti. ${free}`;
      rows = [...base, ...(end ? [['Bittiği gün', end] as [string, string]] : [])];
      notes = ['Yeniden üye olmak istersen: Leikki Uzman › Hesap › Üyelik.'];
      break;
    case 'refunded':
      subject = 'Üyeliğin iade edildi';
      lead = `${store.name} üyelik ödemeni iade etti, ${plan.name} üyeliğin kapandı. ${free}`;
      rows = [...base, pay];
      notes = [`İadenin hesabına geçişiyle ilgili bilgiyi ${store.name} verir.`];
      break;
  }
  return { kind, productId: e.product_id, ...compose({ subject, lead, rows, notes, button, url: store.url,
    foot: 'Bu e-posta Leikki Uzman üyeliğindeki bir değişiklik nedeniyle gönderildi; tanıtım değildir.' }) };
}

function compose(o: { subject: string; lead: string; rows: [string, string][]; notes: string[]; button: string; url: string; foot: string }) {
  const support = 'Soruların için bu e-postayı yanıtlayabilirsin.';
  const html = mkShell({
    brand: MK_MERCEK, title: mkEsc(o.subject), pre: mkEsc(o.rows.map(([k, v]) => `${k}: ${v}`).join(' · ')), heading: mkEsc(o.subject),
    body: mkP('Merhaba,') + mkP(mkEsc(o.lead)) + mkRows(o.rows.map(([k, v]) => [mkEsc(k), mkEsc(v)])) + mkButton(o.url, mkEsc(o.button)) + o.notes.map((n) => mkNote(mkEsc(n))).join('') + mkNote(support),
    foot: o.foot,
  });
  const text = ['Merhaba,', o.lead, o.rows.map(([k, v]) => `${k}: ${v}`).join('\n'), `${o.button}: ${o.url}`, ...o.notes, support,
    `Leikki Uzman · ${MK_MERCEK.site}\nDestek: ${MK_SUPPORT_URL}\nGizlilik: ${MK_PRIVACY_URL}`].join('\n\n');
  return { subject: o.subject, text, html };
}

// Yıllık yenileme bilgisi (Oguz, 25 Aralık 2026): renewal-notice Edge Function'ı yenilemeden 30 gün önce bir kez gönderir.
// Tutar son ödemedir (billing_subscriptions.paid_amount); bilinmiyorsa ya da plan değişecekse yazılmaz. Yıllık olmayan üründe null.
type Renewal = { productId: string; store: string; expiresMs: number; amount: number | null; currency: string | null; planChanged: boolean };
function renewalMail(r: Renewal): { subject: string; text: string; html: string } | null {
  const plan = planOf(r.productId), store = STORES[r.store], date = dateText(r.expiresMs);
  if (!plan || plan.per !== 'yıl' || !store || !date) return null;
  const price = r.planChanged ? '' : moneyText(r.amount, r.currency);
  return compose({
    subject: `Yıllık üyeliğin ${date} tarihinde yenilenecek`,
    lead: `${plan.name} üyeliğin bu tarihte bir yıl daha uzar. Devam etmek istiyorsan bir şey yapman gerekmez.`,
    rows: [[r.planChanged ? 'Şimdiki plan' : 'Plan', plan.name], ['Dönem', plan.period], ['Yenileme tarihi', date],
      ...(price ? [['Tutar', `${price} / ${plan.per}`] as [string, string]] : []), ['Ödeme', store.name]],
    notes: [
      'Yenilenmesini istemiyorsan bu tarihten en az bir gün önce iptal et. İptal edersen üyeliğin yenileme tarihine kadar açık kalır.',
      `İptal etmek ya da planını değiştirmek için: ${store.cancel}.`,
      r.planChanged ? `Plan değişikliği yaptın. Yeni planın ve tutarı ${store.at}ki abonelikler sayfanda yazar.`
        : price ? `Tutar son ödemene göre yazıldı. Fiyat değişirse ${store.name} sana ayrıca bildirir.` : `Yenileme tutarı ${store.at}ki abonelikler sayfanda yazar.`,
      `Ödemeyi ${store.name} alır, makbuzunu da ${store.name} gönderir. Bu e-posta makbuz ya da fatura değildir.`,
    ],
    button: 'Üyeliği yönet', url: store.url,
    foot: 'Bu e-posta yıllık Leikki Uzman üyeliğinin yaklaşan yenilemesi için bir kez gönderildi; tanıtım değildir.',
  });
}

// Olaydan saklanacak ödeme bilgisi: ödeme olayında tutar (indirimli ilk dönem ve denemede boş, sonraki dönemin tutarı değildir),
// plan değişikliğinde yeni ürün. null = saklanacak bir şey yok.
type PriceNote = { productId: string; amount: number | null; currency: string | null; nextProduct: string | null };
function priceNote(e: any): PriceNote | null {
  if (!planOf(e?.product_id)) return null;
  if (e.type === 'PRODUCT_CHANGE') return planOf(e.new_product_id) ? { productId: e.product_id, amount: null, currency: null, nextProduct: e.new_product_id } : null;
  if (e.type !== 'INITIAL_PURCHASE' && e.type !== 'RENEWAL') return null;
  const known = e.period_type === 'NORMAL' && moneyText(e.price_in_purchased_currency, e.currency) !== '';
  return { productId: e.product_id, amount: known ? e.price_in_purchased_currency : null, currency: known ? e.currency : null, nextProduct: null };
}

// Resend isteği. Aynı olay yeniden gelirse (RevenueCat yeniden dener) aynı Idempotency-Key ikinci e-postayı önler (Resend: 24 saat).
function mailRequest(m: { subject: string; text: string; html: string }, o: { to: string; mailFrom: string; eventId: string; key: string }) {
  return {
    url: 'https://api.resend.com/emails',
    headers: { Authorization: `Bearer ${o.key}`, 'Content-Type': 'application/json', 'Idempotency-Key': `uyelik-${o.eventId}`.slice(0, 256) },
    body: { from: `Leikki Uzman <noreply@${o.mailFrom.split('@')[1]}>`, to: [o.to], reply_to: 'destek@leikki.com.tr', subject: m.subject, text: m.text, html: m.html },
  };
}
// ---- index.ts devamı ----
// ---- apply.ts (birleşik) ----
// billing-webhook'un yazma adımı: RevenueCat'in güncel kaydını aile aboneliğine ve klinik üyeliğine işler. Veritabanı ve ağ
// dışarıdan verilir (testli: apply.test.ts). Okuma ya da yazma hatası istisna fırlatır; çağıran 500 döner, RevenueCat yeniden dener.

// deno-lint-ignore no-explicit-any
type Any = any;
type Deps = { db: Any; read: (userId: string) => Promise<Any | undefined>; allowSandbox: boolean; now: () => number };

// Hatayı "kayıt yok"tan ayırır: geçici veritabanı hatası ödemenin sessizce kaybolmasına yol açmasın
async function rows(q: PromiseLike<{ data: Any; error: { message?: string } | null }>): Promise<Any> {
  const { data, error } = await q;
  if (error) throw new Error(error.message ?? 'veritabanı');
  return data;
}

async function snapshot(userId: string, d: Deps): Promise<Any> {
  const body = await d.read(userId);
  if (body === undefined) throw new Error('revenuecat okunamadı');
  return body;
}

// Yeni aboneliğin kliniği: abone niteliğindeki alan (uzman orada etkin sahipse); nitelik yoksa uzmanın varsayılan
// kliniği (sahipse). Nitelik var ama uzman orada sahip değilse null: başka bir kliniğe yazılmaz, günlüğe düşer.
async function clinicTarget(userId: string, attr: string | null, d: Deps): Promise<string | null> {
  if (attr) {
    const m = await rows(d.db.from('clinic_members').select('clinic_id')
      .eq('clinic_id', attr).eq('clinician_id', userId).eq('role', 'owner').eq('status', 'active').maybeSingle());
    return m ? attr : null;
  }
  const me = await rows(d.db.from('clinicians').select('clinic_id, role').eq('id', userId).maybeSingle());
  return me?.clinic_id && me.role === 'owner' ? me.clinic_id : null;
}

// Bitmiş üyelik aynı ürünle yeniden alındı: abone niteliği başka bir kliniği gösteriyorsa ve o kliniğin kendi satın alınmış üyeliği
// yoksa (elle verilen hak sayılmaz, bitince klinik ödediği üyelikle kalır) yeni klinik; yoksa null (eski klinikte kalır). Apple aynı ürünün yeniden alınışını da "yenileme" sayar, olay türünden ayrılamaz.
async function movedClinic(userId: string, row: Any, body: Any, d: Deps): Promise<string | null> {
  const attr = clinicAttribute(body);
  if (!attr || attr === row.clinic_id) return null;
  const target = await clinicTarget(userId, attr, d);
  if (!target) return null;
  const live = await rows(d.db.from('billing_subscriptions').select('id').eq('clinic_id', target).neq('source', 'manual')
    .in('status', ['active', 'canceled']).gt('period_end', new Date(d.now()).toISOString()).limit(1));
  return live?.length ? null : target;
}

// Klinik sahibinin klinik ürünlerini üyeliğe yazar.
async function applyClinic(userId: string, body: Any, e: Any, d: Deps): Promise<void> {
  const subs = clinicSubs(body, d.now(), d.allowSandbox);
  const asOf = new Date(snapshotMs(body, d.now())).toISOString();
  const known: Any[] = (await rows(d.db.from('billing_subscriptions').select('external_id, plan_id, status, clinic_id, period_end')
    .eq('source', 'revenuecat').like('external_id', `${userId}:%`))) ?? [];
  const write = async (x: Record<string, unknown>) => {
    const { error } = await d.db.rpc('billing_apply', { p_source: 'revenuecat', p_payload: { type: e.type }, p_as_of: asOf, ...x });
    if (error && error.code !== 'P0409') throw new Error(error.message);   // P0409: başka kliniğe bağlı, yeniden deneme anlamsız
  };
  // RevenueCat'te artık görünmeyen (ör. TRANSFER ile başka hesaba geçen) eski satırlar bugün biter.
  for (const o of known) {
    if ((o.status !== 'active' && o.status !== 'canceled') || subs.some((c) => `${userId}:${c.productId}` === o.external_id)) continue;
    await write({ p_external_id: o.external_id, p_clinic_id: null, p_plan_id: o.plan_id, p_status: 'expired',
      p_period_end: new Date(d.now()).toISOString(), p_auto_renew: false, p_environment: null });
  }
  let fresh: Promise<string | null> | null = null;
  for (const c of subs) {
    const ext = `${userId}:${c.productId}`;
    const row = known.find((o) => o.external_id === ext);
    // Süren abonelik kliniğinde kalır (klinik verilmez): sonradan başka alana geçmek yenilemeyi kaydırmaz.
    let clinic: string | null = null;
    if (!row) {
      clinic = await (fresh ??= clinicTarget(userId, clinicAttribute(body), d));
      if (!clinic) { console.error('klinik aboneliği sahibi olmayan hesapta', userId); continue; }
    } else if ((c.status === 'active' || c.status === 'canceled')
      && ((row.status !== 'active' && row.status !== 'canceled') || (row.period_end && Date.parse(row.period_end) <= d.now()))) {
      clinic = await movedClinic(userId, row, body, d);
    }
    // Google Play (Android hazırlığı, 11 Aralık 2026): RevenueCat Play ürününü "abonelik:temel plan" diye adlandırır; Play
    // abonelik kimlikleri Apple'dakilerle aynı seçildiği için ":"den önceki kısım aynı plana düşer (clinic-app docs/android/README.md)
    const plan = await rows(d.db.from('billing_plans').select('id').eq('apple_product_id', c.productId.split(':')[0]).maybeSingle());
    if (!plan) { console.error('bilinmeyen ürün', c.productId); continue; }
    await write({ p_external_id: ext, p_clinic_id: clinic, p_plan_id: plan.id, p_status: c.status, p_period_end: c.periodEnd,
      p_auto_renew: c.autoRenew, p_environment: e.environment ?? null });
  }
}

// Kullanıcının ailesine yazar: ailedeki ebeveynlerin mağaza abonelikleri birlikte okunur, geç biteni yazılır. Böylece ikinci ebeveynin
// kısa aboneliği birincinin uzun aboneliğini kısaltmaz, birinin bitmiş kaydı ötekini kapatmaz. Elle verilen premium'a dokunmaz:
// sunucu ikisini ayrı saklar ve süreni seçer (set_family_subscription).
async function applyFamily(userId: string, body: Any, d: Deps): Promise<void> {
  const own = fromSubscriber(body, d.now(), d.allowSandbox);
  const profile = await rows(d.db.from('profiles').select('family_id').eq('id', userId).maybeSingle());
  if (!profile?.family_id) return;
  const write = (sub: Sub, asOf: number) => rows(d.db.rpc('set_family_subscription', {
    p_family: profile.family_id, p_plan: sub.plan, p_billing: sub.billing, p_status: sub.status,
    p_period_end: sub.periodEnd, p_auto_renew: sub.autoRenew, p_product_id: sub.productId,
    p_transaction_id: sub.transactionId, p_source: 'store', p_as_of: new Date(asOf).toISOString(),
  }));
  let sub: Sub | null = own;
  let asOf = snapshotMs(body, d.now());
  if (!own) {
    // Hiç aboneliği olmayan kullanıcı: ailede de kayıt yoksa yazılacak bir şey yok
    const cur = await rows(d.db.from('family_subscriptions').select('source, plan').eq('family_id', profile.family_id).maybeSingle());
    if (!cur || (cur.source === 'store' && cur.plan !== 'premium')) return;
  }
  const ends = (x: Sub | null) => Date.parse(x?.periodEnd ?? '') || Infinity;
  try {
    const others = (await rows(d.db.from('profiles').select('id').eq('family_id', profile.family_id).neq('id', userId))) ?? [];
    for (const o of others) {
      const b = await snapshot(o.id, d);
      const s = fromSubscriber(b, d.now(), d.allowSandbox);
      if (entitled(s) && (!entitled(sub) || ends(s) > ends(sub))) sub = s;
      asOf = Math.min(asOf, snapshotMs(b, d.now()));
    }
  } catch (x) {
    // Öteki ebeveyn okunamadı: ödeyen kullanıcı beklemesin, kendi aboneliği yazılır; 500 döner, yeniden denemede birlikte hesaplanır.
    // Ailenin süren hakkı daha uzunsa dokunulmaz: okunamayan ebeveynin yıllık aboneliğini aylık olan kısaltmasın
    if (entitled(own)) {
      const cur = await rows(d.db.from('family_subscriptions').select('plan, status, period_end').eq('family_id', profile.family_id).maybeSingle());
      const until = cur?.plan === 'premium' && ['active', 'grace', 'canceled'].includes(cur.status) ? Date.parse(cur.period_end ?? '') || Infinity : 0;
      if (until <= d.now() || until < ends(own)) await write(own!, asOf);
    }
    throw x;
  }
  await write(sub ?? { plan: 'free', status: 'expired', billing: 'monthly', periodEnd: null, autoRenew: false, productId: null, transactionId: null }, asOf);
}

// Olayın etkilediği kullanıcılar için ikisi de. false = en az biri yazılamadı (500; RevenueCat yeniden dener).
async function reconcile(users: string[], e: Any, d: Deps): Promise<boolean> {
  let ok = true;
  for (const userId of users) {
    try {
      const body = await snapshot(userId, d);
      for (const step of [() => applyClinic(userId, body, e, d), () => applyFamily(userId, body, d)]) {
        try { await step(); } catch (x) { console.error((x as Error).message); ok = false; }
      }
    } catch (x) { console.error((x as Error).message); ok = false; }
  }
  return ok;
}
// ---- index.ts devamı ----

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
