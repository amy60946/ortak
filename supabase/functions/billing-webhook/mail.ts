// Leikki Mercek üyelik e-postaları (24 Aralık 2026; sozlesme/akislar.md 35): RevenueCat olayından konu + metin + HTML çıkarır.
// Ağ ve veritabanı yok, testli: node --experimental-strip-types --test supabase/functions/billing-webhook/mail.test.ts
// Makbuz ve fatura DEĞİLDİR: ödemeyi App Store / Google Play alır, makbuzu onlar gönderir; metin bunu söyler. Tutar yalnız olayda
// mağazadan gelen gerçek tutar varsa yazılır (fiyat tablomuzdan tahmin edilmez). Yenilemede e-posta gitmez (mağaza makbuzu yeter).
// Leikki (ebeveyn) ücretsizdir, onun ürünlerine e-posta yoktur.

// MARKA-BAŞ (tek kaynak supabase/functions/_marka/marka.ts; başka dosyada elle değiştirme: node tools/eposta/uret.mjs)
// E-posta kalıbı: Leikki ve Leikki Mercek aynı iskelet, marka simgesi + adı üstte. Simge kendi sitemizdeki sabit PNG'dir (SVG'yi
// Gmail göstermez); adreste kişiye özel bir şey yoktur, açılma izlenmez. Görsel kapalıysa marka adı yazı olarak yine görünür.
// Renkler uygulamalardaki açık / koyu paletle aynı (parent-app ve clinic-app src/theme.ts). HTML yorumu kullanılmaz: Supabase
// Auth şablon motoru (Go html/template) yorumları siler.
export type MkBrand = { name: string; icon: string; tint: string; accent: string; site: string; siteName: string };
export const MK_MOYO: MkBrand = {
  name: 'Leikki', icon: 'https://leikki.com.tr/img/apple-touch-icon.png', tint: '#EEF0FF', accent: '#4C57D9',
  site: 'https://leikki.com.tr', siteName: 'leikki.com.tr',
};
export const MK_MERCEK: MkBrand = {
  name: 'Leikki Mercek', icon: 'https://mercek.leikki.com.tr/assets/icon.png', tint: '#F4F4F6', accent: '#171717',
  site: 'https://mercek.leikki.com.tr', siteName: 'mercek.leikki.com.tr',
};
export const MK_SUPPORT_URL = 'https://leikki.com.tr/destek';
export const MK_PRIVACY_URL = 'https://leikki.com.tr/yasal/gizlilik';
const MK_FONT = `-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif`;
export const mkEsc = (s: string) => s.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]!));
// Parçalar: metin HTML olarak verilir (dışarıdan gelen değer önce mkEsc'ten geçer)
export const mkP = (html: string) => `<p class="mk-t" style="margin:0 0 16px;font-size:16px;line-height:24px;color:#171717">${html}</p>`;
export const mkNote = (html: string) => `<p class="mk-m" style="margin:0 0 12px;font-size:14px;line-height:21px;color:#5C5C5C">${html}</p>`;
export const mkButton = (href: string, label: string) =>
  `<table role="presentation" cellpadding="0" cellspacing="0" style="margin:8px 0 24px"><tr><td class="mk-b" style="background:#171717;border-radius:999px">` +
  `<a class="mk-bt" href="${href}" style="display:inline-block;padding:15px 30px;font-size:16px;line-height:20px;font-weight:700;color:#ffffff;text-decoration:none">${label}</a></td></tr></table>`;
export const mkCode = (label: string, code: string, sub: string) =>
  `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin:4px 0 22px"><tr><td class="mk-i" align="center" style="background:#F4F4F6;border-radius:16px;padding:20px 12px">` +
  `<div class="mk-m" style="font-size:13px;line-height:18px;color:#5C5C5C">${label}</div>` +
  `<div class="mk-t" style="font-size:32px;line-height:44px;font-weight:800;letter-spacing:6px;color:#171717;font-family:Menlo,Consolas,monospace">${code}</div>` +
  (sub ? `<div class="mk-m" style="font-size:13px;line-height:18px;color:#5C5C5C">${sub}</div>` : '') + `</td></tr></table>`;
export const mkRows = (rows: [string, string][]) =>
  `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin:4px 0 22px"><tr><td class="mk-i" style="background:#F4F4F6;border-radius:16px;padding:8px 18px">` +
  `<table role="presentation" width="100%" cellpadding="0" cellspacing="0">` + rows.map(([k, v], i) => {
    const line = i ? 'border-top:1px solid #E4E4E7;' : '';
    return `<tr><td class="mk-m mk-l" valign="top" style="${line}padding:11px 12px 11px 0;font-size:14px;line-height:20px;color:#5C5C5C">${k}</td>` +
      `<td class="mk-t mk-l" align="right" valign="top" style="${line}padding:11px 0;font-size:14px;line-height:20px;font-weight:700;color:#171717">${v}</td></tr>`;
  }).join('') + `</table></td></tr></table>`;
export const mkSteps = (steps: string[]) =>
  `<table role="presentation" cellpadding="0" cellspacing="0" style="margin:0 0 18px">` + steps.map((s, i) =>
    `<tr><td valign="top" style="padding:6px 12px 6px 0"><div class="mk-i mk-t" style="width:26px;height:26px;border-radius:13px;background:#F4F4F6;color:#171717;font-weight:700;font-size:13px;line-height:26px;text-align:center">${i + 1}</div></td>` +
    `<td class="mk-t" style="padding:7px 0;font-size:16px;line-height:24px;color:#171717">${s}</td></tr>`).join('') + `</table>`;
export const mkLink = (href: string, label: string) => `<a class="mk-t" href="${href}" style="color:#171717;font-weight:700">${label}</a>`;
// Kalıp: ön izleme satırı, simge + ad, başlık, gövde, alt bilgi (neden geldi + destek + gizlilik; tanıtımda listeden çıkma)
export function mkShell(o: { brand: MkBrand; label?: string; title: string; pre: string; heading?: string; body: string; foot: string; unsubscribe?: string }): string {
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

export type MembershipKind = 'started' | 'changed' | 'resumed' | 'canceled' | 'payment' | 'ended' | 'refunded';
export type MembershipMail = { kind: MembershipKind; productId: string; subject: string; text: string; html: string };

const PLAN_RE = /^com\.clinicapp\.uzman\.(solo|clinic)\.(monthly|yearly)(?::.*)?$/;
function planOf(product: unknown) {
  const m = typeof product === 'string' ? PLAN_RE.exec(product) : null;
  return m ? { name: `Leikki Mercek ${m[1] === 'solo' ? 'Pro' : 'Klinik'}`, period: m[2] === 'yearly' ? 'Yıllık' : 'Aylık', per: m[2] === 'yearly' ? 'yıl' : 'ay' } : null;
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

export function kindOf(e: any): MembershipKind | null {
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
export const mailAllowed = (flag: string, environment: unknown) =>
  (flag === '1' && environment === 'PRODUCTION') || (flag === 'test' && (environment === 'PRODUCTION' || environment === 'SANDBOX'));

export function membershipMail(e: any, nowMs: number): MembershipMail | null {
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
      notes = ['Yeniden üye olmak istersen: Leikki Mercek › Hesap › Üyelik.'];
      break;
    case 'refunded':
      subject = 'Üyeliğin iade edildi';
      lead = `${store.name} üyelik ödemeni iade etti, ${plan.name} üyeliğin kapandı. ${free}`;
      rows = [...base, pay];
      notes = [`İadenin hesabına geçişiyle ilgili bilgiyi ${store.name} verir.`];
      break;
  }
  return { kind, productId: e.product_id, ...compose({ subject, lead, rows, notes, button, url: store.url,
    foot: 'Bu e-posta Leikki Mercek üyeliğindeki bir değişiklik nedeniyle gönderildi; tanıtım değildir.' }) };
}

function compose(o: { subject: string; lead: string; rows: [string, string][]; notes: string[]; button: string; url: string; foot: string }) {
  const support = 'Soruların için bu e-postayı yanıtlayabilirsin.';
  const html = mkShell({
    brand: MK_MERCEK, title: mkEsc(o.subject), pre: mkEsc(o.rows.map(([k, v]) => `${k}: ${v}`).join(' · ')), heading: mkEsc(o.subject),
    body: mkP('Merhaba,') + mkP(mkEsc(o.lead)) + mkRows(o.rows.map(([k, v]) => [mkEsc(k), mkEsc(v)])) + mkButton(o.url, mkEsc(o.button)) + o.notes.map((n) => mkNote(mkEsc(n))).join('') + mkNote(support),
    foot: o.foot,
  });
  const text = ['Merhaba,', o.lead, o.rows.map(([k, v]) => `${k}: ${v}`).join('\n'), `${o.button}: ${o.url}`, ...o.notes, support,
    `Leikki Mercek · ${MK_MERCEK.site}\nDestek: ${MK_SUPPORT_URL}\nGizlilik: ${MK_PRIVACY_URL}`].join('\n\n');
  return { subject: o.subject, text, html };
}

// Yıllık yenileme bilgisi (Oguz, 25 Aralık 2026): renewal-notice Edge Function'ı yenilemeden 30 gün önce bir kez gönderir.
// Tutar son ödemedir (billing_subscriptions.paid_amount); bilinmiyorsa ya da plan değişecekse yazılmaz. Yıllık olmayan üründe null.
export type Renewal = { productId: string; store: string; expiresMs: number; amount: number | null; currency: string | null; planChanged: boolean };
export function renewalMail(r: Renewal): { subject: string; text: string; html: string } | null {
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
    foot: 'Bu e-posta yıllık Leikki Mercek üyeliğinin yaklaşan yenilemesi için bir kez gönderildi; tanıtım değildir.',
  });
}

// Olaydan saklanacak ödeme bilgisi: ödeme olayında tutar (indirimli ilk dönem ve denemede boş, sonraki dönemin tutarı değildir),
// plan değişikliğinde yeni ürün. null = saklanacak bir şey yok.
export type PriceNote = { productId: string; amount: number | null; currency: string | null; nextProduct: string | null };
export function priceNote(e: any): PriceNote | null {
  if (!planOf(e?.product_id)) return null;
  if (e.type === 'PRODUCT_CHANGE') return planOf(e.new_product_id) ? { productId: e.product_id, amount: null, currency: null, nextProduct: e.new_product_id } : null;
  if (e.type !== 'INITIAL_PURCHASE' && e.type !== 'RENEWAL') return null;
  const known = e.period_type === 'NORMAL' && moneyText(e.price_in_purchased_currency, e.currency) !== '';
  return { productId: e.product_id, amount: known ? e.price_in_purchased_currency : null, currency: known ? e.currency : null, nextProduct: null };
}

// Resend isteği. Aynı olay yeniden gelirse (RevenueCat yeniden dener) aynı Idempotency-Key ikinci e-postayı önler (Resend: 24 saat).
export function mailRequest(m: { subject: string; text: string; html: string }, o: { to: string; mailFrom: string; eventId: string; key: string }) {
  return {
    url: 'https://api.resend.com/emails',
    headers: { Authorization: `Bearer ${o.key}`, 'Content-Type': 'application/json', 'Idempotency-Key': `uyelik-${o.eventId}`.slice(0, 256) },
    body: { from: `Leikki Mercek <noreply@${o.mailFrom.split('@')[1]}>`, to: [o.to], reply_to: 'destek@leikki.com.tr', subject: m.subject, text: m.text, html: m.html },
  };
}
