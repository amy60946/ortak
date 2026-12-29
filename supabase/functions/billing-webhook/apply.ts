// billing-webhook'un yazma adımı: RevenueCat'in güncel kaydını aile aboneliğine ve klinik üyeliğine işler. Veritabanı ve ağ
// dışarıdan verilir (testli: apply.test.ts). Okuma ya da yazma hatası istisna fırlatır; çağıran 500 döner, RevenueCat yeniden dener.
import { clinicAttribute, clinicSubs, entitled, fromSubscriber, snapshotMs, type Sub } from './state.ts';

// deno-lint-ignore no-explicit-any
type Any = any;
export type Deps = { db: Any; read: (userId: string) => Promise<Any | undefined>; allowSandbox: boolean; now: () => number };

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
export async function applyClinic(userId: string, body: Any, e: Any, d: Deps): Promise<void> {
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
export async function applyFamily(userId: string, body: Any, d: Deps): Promise<void> {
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
export async function reconcile(users: string[], e: Any, d: Deps): Promise<boolean> {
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
