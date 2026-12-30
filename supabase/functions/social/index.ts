// social: pazarlama paylaşımı köprüsü — Marketing iş akışı ↔ paylaşım servisi (Buffer, Zernio) ↔ yönetim paneli "Paylaşım" ekranı.
// Akış ve kurallar: sozlesme/paylasim.md, hukuk/45-pazarlama-kurallari.md §8.
// Hesap şifresi hiçbir yerde yok: sosyal hesaplar Zernio'ya platformun kendi izin ekranıyla bağlanır; servisin anahtarı yalnız burada.
// Secret (Supabase → Edge Functions → Secrets): ZERNIO_API_KEY. İsteğe bağlı: BUFFER_API_KEY (Instagram, TikTok, YouTube Buffer'dan çıkar), MARKETING_GITHUB_TOKEN (panel olayını Marketing'e
// hemen iletir), SOCIAL_REPO (varsayılan amy60946/marketing).
// "Verify JWT" KAPALI yayınlanır: Marketing GitHub'ın imzaladığı kimlikle gelir (verifyGithub); panel isteğinde yetkiyi
// yöneticinin kendi oturumuyla SQL denetler (admin_social_check, migrations/…_admin_social.sql).
// Testi index.test.ts (node --experimental-strip-types --test supabase/functions/social/*.test.ts); Deno.serve yalnız Deno'da çalışır.
//
// İstekler:
//   Marketing (GitHub Actions kimliği, yalnız amy60946/marketing ana dalı):
//     { action: 'upload', filename, contentType, size }  →  { uploadUrl, publicUrl }   dosyayı uploadUrl'e PUT et
//     { action: 'submit', paket }                        →  { id, warnings }           servis üzerinde TASLAK açar
//     { action: 'status' }                               →  { posts, usage }           durum, düzeltme notu, sonuç sayıları, gönderi hakkı
//   Panel (yöneticinin Supabase oturumu; rol ve iki adımlı doğrulama SQL'de: admin_social_check):
//     { action: 'overview' }                                              her admin
//     { action: 'approve', id, reason, scheduledFor, platforms, captions, yapay_zeka }   owner → taslak planlanır
//     { action: 'request_changes', id, reason }                           owner → taslak "düzeltme" olur, not Marketing'e döner
//     { action: 'delete', id, reason }                                    owner → yayımlanmamış gönderi silinir

// =============================================================================================
// 1. Paket kuralları (saf)
// =============================================================================================
// Paket = Marketing'in hazırladığı tek gönderi (video + platform metinleri + kontrol listesi). Gönderi paylaşım servisinde (Zernio)
// TASLAK olarak açılır; yalnız panelde owner onaylayınca planlanır. Marketing'in eli hiçbir zaman "yayınla"ya değmez.

export const PLATFORMS = ['instagram', 'tiktok', 'youtube', 'facebook', 'threads', 'linkedin'] as const;
export type Platform = (typeof PLATFORMS)[number];
export const TZ = 'Europe/Istanbul';
// Gönderi türü (29 Ekim 2026): video (Reels / TikTok / Shorts), kaydırmalı (2–20 görsel), hikâye (tek görsel ya da video, metinsiz)
export const TURLER = ['video', 'kaydirmali', 'hikaye'] as const;
export type Tur = (typeof TURLER)[number];
export const TUR_PLATFORMS: Record<Tur, Platform[]> = {
  video: [...PLATFORMS],
  kaydirmali: ['instagram', 'tiktok', 'facebook'],
  hikaye: ['instagram', 'facebook'],
};

// Platform metin sınırları (karakter); YouTube'da metin = açıklama
const MAX_TEXT: Record<Platform, number> = {
  instagram: 2200, tiktok: 2200, youtube: 5000, facebook: 5000, threads: 500, linkedin: 3000,
};
// Marketing'in işaretlemesi gereken kontrol listesi (hukuk/45): biri eksikse paket reddedilir
export const CHECKS = {
  saglik_iddiasi_yok: 'Sağlık iddiası yok (tanı, tedavi, iyileştirme vaadi yok)',
  cocuga_cagri_yok: 'Çocuğa doğrudan çağrı yok',
  gercek_cocuk_verisi_yok: 'Gerçek kullanıcı ya da çocuk verisi yok',
  muzik_telifsiz: 'Müzik ve görseller telifsiz ya da lisanslı',
} as const;

export type Paket = {
  id: string;
  surum: number;
  baslik: string;
  tur: Tur;
  video?: string;
  gorseller: string[];
  kapak?: string;
  platformlar: Platform[];
  metin: Partial<Record<Platform, string>>;
  youtube_baslik?: string;
  onerilen_zaman?: string;
  yapay_zeka: boolean;
  ticari: boolean;
  kaynaklar: string[];
  kontrol: Record<keyof typeof CHECKS, boolean>;
  not?: string;
};

// deno-lint-ignore no-explicit-any
type Any = any;
const str = (v: unknown) => (typeof v === 'string' ? v.trim() : '');
const https = (v: string) => /^https:\/\/[^\s]+$/.test(v);

export function parsePaket(raw: Any): { paket?: Paket; errors: string[] } {
  const e: string[] = [];
  if (!raw || typeof raw !== 'object') return { errors: ['Paket bir JSON nesnesi olmalı'] };
  const id = str(raw.id);
  if (!/^[a-z0-9][a-z0-9-]{2,79}$/.test(id)) e.push('id: küçük harf, rakam ve tire; 3–80 karakter');
  const surum = raw.surum === undefined ? 1 : Number(raw.surum);
  if (!Number.isInteger(surum) || surum < 1 || surum > 99) e.push('surum: 1–99 tam sayı');
  const baslik = str(raw.baslik);
  if (baslik.length < 3 || baslik.length > 120) e.push('baslik: 3–120 karakter');
  const tur = (raw.tur === undefined ? 'video' : str(raw.tur)) as Tur;
  if (!TURLER.includes(tur)) e.push(`tur: ${TURLER.join(', ')}`);
  const video = str(raw.video) || undefined;
  const gorseller: string[] = Array.isArray(raw.gorseller) ? raw.gorseller.map(str).filter(Boolean) : [];
  if (video && !https(video)) e.push('video: https bağlantısı (önce "upload" ile yükle)');
  if (gorseller.some((g) => !https(g))) e.push('gorseller: her biri https bağlantısı (önce "upload" ile yükle)');
  const list: unknown[] = Array.isArray(raw.platformlar) ? raw.platformlar : [];
  const platformlar = [...new Set(list.map(str))] as Platform[];
  if (tur === 'video') {
    if (!video) e.push('video: video türünde gerekli');
    if (gorseller.length) e.push('gorseller: video türünde olmaz');
  } else if (tur === 'kaydirmali') {
    const max = platformlar.includes('facebook') ? 10 : 20;
    if (video) e.push('video: kaydırmalıda olmaz (yalnız görsel)');
    if (gorseller.length < 2 || gorseller.length > max) e.push(`gorseller: kaydırmalıda 2–${max} görsel (${gorseller.length})`);
  } else if (tur === 'hikaye') {
    if ((video ? 1 : 0) + gorseller.length !== 1) e.push('hikâye: tek video ya da tek görsel');
  }
  const kapak = tur === 'video' ? str(raw.kapak) || undefined : undefined;
  if (kapak && !https(kapak)) e.push('kapak: https bağlantısı');

  if (!platformlar.length) e.push('platformlar: en az bir platform');
  for (const p of platformlar) {
    if (!PLATFORMS.includes(p)) e.push(`platformlar: "${p}" desteklenmiyor (${PLATFORMS.join(', ')})`);
    else if (TURLER.includes(tur) && !TUR_PLATFORMS[tur].includes(p)) e.push(`platformlar: "${p}" ${tur} türünde yok (${TUR_PLATFORMS[tur].join(', ')})`);
  }

  // Hikâyede metin olmaz (platformlar yazı almaz)
  const metin: Partial<Record<Platform, string>> = {};
  for (const p of tur === 'hikaye' ? [] : platformlar) {
    if (!PLATFORMS.includes(p)) continue;
    const t = str(raw.metin?.[p]);
    if (!t) e.push(`metin.${p}: boş olamaz`);
    else if (t.length > MAX_TEXT[p]) e.push(`metin.${p}: en çok ${MAX_TEXT[p]} karakter (${t.length})`);
    metin[p] = t;
  }
  const youtube_baslik = str(raw.youtube_baslik) || undefined;
  if (platformlar.includes('youtube')) {
    if (!youtube_baslik) e.push('youtube_baslik: YouTube için gerekli');
    else if (youtube_baslik.length > 100 || /[<>]/.test(youtube_baslik)) e.push('youtube_baslik: en çok 100 karakter, < > olmaz');
  }
  const onerilen_zaman = str(raw.onerilen_zaman) || undefined;
  if (onerilen_zaman && !isIsoWithZone(onerilen_zaman)) e.push('onerilen_zaman: saat dilimli ISO (ör. 2026-11-01T20:30:00+03:00)');
  if (typeof raw.yapay_zeka !== 'boolean') e.push('yapay_zeka: true/false açıkça yazılmalı (gerçekçi YZ görüntü/ses var mı)');
  if (typeof raw.ticari !== 'boolean') e.push('ticari: true/false açıkça yazılmalı (ürün/marka tanıtımı var mı)');
  const kaynaklar = Array.isArray(raw.kaynaklar) ? raw.kaynaklar.map(str).filter(Boolean) : [];
  if (kaynaklar.length > 10) e.push('kaynaklar: en çok 10');
  const kontrol = {} as Paket['kontrol'];
  for (const k of Object.keys(CHECKS) as (keyof typeof CHECKS)[]) {
    kontrol[k] = raw.kontrol?.[k] === true;
    if (!kontrol[k]) e.push(`kontrol.${k}: işaretlenmedi — ${CHECKS[k]}`);
  }
  const not = str(raw.not).slice(0, 1000) || undefined;
  if (e.length) return { errors: e };
  return {
    errors: [],
    paket: { id, surum, baslik, tur, video, gorseller, kapak, platformlar, metin, youtube_baslik, onerilen_zaman,
             yapay_zeka: raw.yapay_zeka, ticari: raw.ticari, kaynaklar: kaynaklar.slice(0, 10), kontrol, not },
  };
}

export function isIsoWithZone(s: string) {
  return /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2})$/.test(s) && !Number.isNaN(Date.parse(s));
}

// Uyarılar: reddetmez, panelde onaylayanın önüne konur (hukuk/45 §1.3 ve §2.1). Bilgi içeriğinde "tedavi" geçebilir;
// karar insanın.
const WATCH: [RegExp, string][] = [
  [/tedavi ed|tedavisi(dir| olur)|iyileştir|giderir|şifa/i, 'Tedavi / iyileştirme gibi okunabilecek ifade'],
  [/klinik olarak kanıtlan|bilimsel olarak kanıtlan|garantili|kesin sonuç|%\s?100/i, 'Kanıt / garanti iddiası'],
  [/terapi yerine|tanı koy|teşhis koy|zekâsını ölç|zekasını ölç|\biq\b/i, 'Tanı / ölçüm iddiası'],
  [/hemen indir|annene|babana|aldır|ailene söyle/i, 'Çocuğa doğrudan çağrı olabilir'],
  [/uzmanlar öneriyor|psikologlar öneriyor|doktorlar öneriyor|uzman onaylı/i, 'Belgesiz uzman önerisi iddiası'],
];
export function warnings(p: Paket): string[] {
  const text = [p.baslik, p.youtube_baslik ?? '', ...Object.values(p.metin)].join('\n');
  const out = WATCH.filter(([re]) => re.test(text)).map(([, label]) => label);
  if (/araştırma|çalışma(lar)?(a göre| gösteriyor)|bilim/i.test(text) && !p.kaynaklar.length) out.push('Araştırmaya dayanıyor ama kaynak yok');
  return out;
}

// --- Zernio gövdeleri ------------------------------------------------------------------------
export type Accounts = Partial<Record<Platform, string>>;
export type Settings = { yapay_zeka: boolean; ticari: boolean; youtube_baslik?: string; kapak?: string; tur: Tur };

// approved: owner panelde önizleyip onayladı (TikTok "önizledim" + "açık rıza" alanları yalnız o zaman true)
export function platformData(p: Platform, s: Settings, approved: boolean): Record<string, unknown> {
  switch (p) {
    case 'instagram':
      if (s.tur === 'hikaye') return { contentType: 'story', isAiGenerated: s.yapay_zeka };
      if (s.tur === 'kaydirmali') return { isAiGenerated: s.yapay_zeka };
      return { isAiGenerated: s.yapay_zeka, shareToFeed: true, ...(s.kapak ? { instagramThumbnail: s.kapak } : {}) };
    case 'tiktok': {
      const common = { privacyLevel: 'PUBLIC_TO_EVERYONE', allowComment: true, commercialContentType: s.ticari ? 'brand_organic' : 'none',
                       contentPreviewConfirmed: approved, expressConsentGiven: approved };
      // Fotoğraf kaydırmalısı: düet/birleştirme yok; işletme fotoğraf yolunda YZ beyan alanı yok (servis true'yu reddeder)
      if (s.tur === 'kaydirmali') return { ...common, mediaType: 'photo', photoCoverIndex: 0 };
      return { ...common, allowDuet: false, allowStitch: false, videoMadeWithAi: s.yapay_zeka };
    }
    case 'youtube':
      // Ebeveyne yönelik içerik: çocuklara yönelik değil (COPPA); kategori 27 = Eğitim
      return { title: s.youtube_baslik, visibility: 'public', madeForKids: false, containsSyntheticMedia: s.yapay_zeka, categoryId: '27' };
    case 'facebook':
      return s.tur === 'hikaye' ? { contentType: 'story' } : {};
    default:
      return {};
  }
}

// TikTok fotoğraf gönderisinde başlık 90 karakterde kesilir; tam metin açıklamaya (description, en çok 4000)
export function tiktokPhotoTitle(caption: string): string {
  const first = caption.split(/\r?\n/)[0].trim();
  return first.length <= 90 ? first : first.slice(0, 89).trimEnd() + '…';
}

// Tek platform girdisi (taslak ve onayda aynı)
export function entry(x: Platform, accountId: string, caption: string | undefined, s: Settings, approved: boolean) {
  const data = platformData(x, s, approved);
  if (s.tur === 'hikaye') return { platform: x, accountId, platformSpecificData: data };
  if (x === 'tiktok' && s.tur === 'kaydirmali') {
    return { platform: x, accountId, customContent: tiktokPhotoTitle(caption ?? ''), platformSpecificData: { ...data, description: caption } };
  }
  return { platform: x, accountId, customContent: caption, platformSpecificData: data };
}

export function mediaOf(p: Pick<Paket, 'tur' | 'video' | 'gorseller' | 'kapak'>) {
  if (p.tur === 'kaydirmali') return p.gorseller.map((url) => ({ type: 'image', url }));
  if (p.tur === 'hikaye') return p.video ? [{ type: 'video', url: p.video }] : [{ type: 'image', url: p.gorseller[0] }];
  return [{ type: 'video', url: p.video, ...(p.kapak ? { thumbnail: p.kapak } : {}) }];
}

const paketMeta = (p: Paket, source: string, now: Date) => ({
  kaynak: 'marketing', paket: p.id, surum: p.surum, tur: p.tur, durum: 'onay_bekliyor', onerilen_zaman: p.onerilen_zaman ?? null,
  yapay_zeka: p.yapay_zeka, ticari: p.ticari,
  youtube_baslik: p.youtube_baslik ?? null, kapak: p.kapak ?? null, kaynaklar: p.kaynaklar, not: p.not ?? null,
  uyarilar: warnings(p), gonderen: source, gonderim: now.toISOString(),
});
export function draftBody(p: Paket, accounts: Accounts, source: string, now = new Date()) {
  const missing = p.platformlar.filter((x) => !accounts[x]);
  if (missing.length) throw new Error(`Paylaşım servisinde bağlı hesap yok: ${missing.join(', ')}`);
  const s: Settings = { yapay_zeka: p.yapay_zeka, ticari: p.ticari, youtube_baslik: p.youtube_baslik, kapak: p.kapak, tur: p.tur };
  return {
    title: p.baslik,
    ...(p.tur === 'hikaye' ? {} : { content: p.metin[p.platformlar[0]] }),
    mediaItems: mediaOf(p),
    platforms: p.platformlar.map((x) => entry(x, accounts[x]!, p.metin[x], s, false)),
    isDraft: true,
    // Taslağa saat verilmez: servis saati geçmiş taslağı listeden düşürüyor (29 Ekim denemesi, sürüm 2). Öneri metadata'da;
    // gerçek saat onayda verilir.
    timezone: TZ,
    metadata: paketMeta(p, source, now),
  };
}
// Buffer'dan çıkacak paketin taslağı kendi tablomuzda durur (social_posts); biçimi servisteki gönderiyle aynı, panel ayırt etmez
export function kendiTaslak(p: Paket, source: string, now = new Date()) {
  const meta = paketMeta(p, source, now);
  if (p.kapak) meta.uyarilar.push('Özel kapak kullanılmaz: Buffer kapağı videodan alır');
  return {
    title: p.baslik, mediaItems: mediaOf(p),
    platforms: p.platformlar.map((x) => ({ platform: x, customContent: p.metin[x] ?? '', status: 'draft' })),
    metadata: { ...meta, servis: 'buffer' },
  };
}

// Panelden onay: taslak → planlı. Metinler ve platform listesi panelde düzeltilebilir; saat gelecekte olmalı.
export type Approval = { scheduledFor: string; platforms: Platform[]; captions: Partial<Record<Platform, string>>; yapay_zeka: boolean };
export function parseApproval(raw: Any, now = new Date(), tur: Tur = 'video'): { approval?: Approval; errors: string[] } {
  const e: string[] = [];
  const scheduledFor = str(raw?.scheduledFor);
  if (!isIsoWithZone(scheduledFor)) e.push('Saat geçersiz');
  else if (Date.parse(scheduledFor) < now.getTime() + 2 * 60_000) e.push('Saat en az 2 dakika sonrası olmalı');
  else if (Date.parse(scheduledFor) > now.getTime() + 180 * 86_400_000) e.push('Saat en çok 180 gün sonrası olabilir');
  const platforms = (Array.isArray(raw?.platforms) ? [...new Set(raw.platforms.map(str))] : []) as Platform[];
  if (!platforms.length) e.push('En az bir platform seç');
  for (const p of platforms) if (!PLATFORMS.includes(p)) e.push(`Bilinmeyen platform: ${p}`);
  const captions: Partial<Record<Platform, string>> = {};
  for (const p of tur === 'hikaye' ? [] : platforms) {
    if (!PLATFORMS.includes(p)) continue;
    const t = str(raw?.captions?.[p]);
    if (!t) e.push(`${p} metni boş`);
    else if (t.length > MAX_TEXT[p]) e.push(`${p} metni en çok ${MAX_TEXT[p]} karakter`);
    captions[p] = t;
  }
  if (typeof raw?.yapay_zeka !== 'boolean') e.push('Yapay zekâ etiketi seçilmedi');
  return e.length ? { errors: e } : { errors: [], approval: { scheduledFor, platforms, captions, yapay_zeka: raw.yapay_zeka } };
}

// Servisin kendi yazdığı defter alanları geri gönderilmez (Zernio: "do not set them")
export function ownMeta(post: Any): Record<string, Any> {
  const { usageCounted: _u, usageRefunded: _r, hidden: _h, ...rest } = (post?.metadata ?? {}) as Record<string, Any>;
  return rest;
}

export function approveBody(post: Any, a: Approval, now = new Date()) {
  const meta = ownMeta(post);
  const tur: Tur = TURLER.includes(meta.tur) ? meta.tur : 'video';
  const s: Settings = { yapay_zeka: a.yapay_zeka, ticari: meta.ticari === true, youtube_baslik: meta.youtube_baslik ?? undefined,
                        kapak: meta.kapak ?? undefined, tur };
  const accounts: Accounts = {};
  for (const t of post?.platforms ?? []) {
    const id = typeof t.accountId === 'string' ? t.accountId : t.accountId?._id;
    if (t.platform && id) accounts[t.platform as Platform] = id;
  }
  const missing = a.platforms.filter((x) => !accounts[x]);
  if (missing.length) throw new Error(`Taslakta bu platformun hesabı yok: ${missing.join(', ')}`);
  if (a.platforms.includes('youtube') && !s.youtube_baslik) throw new Error('YouTube başlığı yok');
  return {
    isDraft: false,
    scheduledFor: a.scheduledFor,
    timezone: TZ,
    platforms: a.platforms.map((x) => entry(x, accounts[x]!, a.captions[x], s, true)),
    metadata: { ...meta, durum: 'onaylandi', yapay_zeka: a.yapay_zeka, onay: now.toISOString() },
  };
}

export function changesBody(post: Any, note: string, now = new Date()) {
  return { metadata: { ...ownMeta(post), durum: 'duzeltme', duzeltme_notu: note.trim().slice(0, 1000), duzeltme: now.toISOString() } };
}

// --- Panel ve Marketing için özet --------------------------------------------------------------
export type Group = 'onay' | 'duzeltme' | 'planli' | 'yayinda' | 'sorun';
export function groupOf(post: Any): Group {
  const st = post?.status;
  if (st === 'draft') return post?.metadata?.durum === 'duzeltme' ? 'duzeltme' : 'onay';
  if (st === 'scheduled' || st === 'pending_approval' || st === 'publishing' || st === 'planning') return 'planli';
  if (st === 'published') return 'yayinda';
  if (st === 'partial') return (post.platforms ?? []).some((t: Any) => t.status === 'failed') ? 'sorun' : 'yayinda';
  return 'sorun';   // failed, cancelled
}

export function summarize(post: Any) {
  const meta = (post?.metadata ?? {}) as Record<string, Any>;
  const items = (post?.mediaItems ?? []) as Any[];
  // Türü yazmayan eski kayıt: uzantı görsel değilse video sayılır
  const isVideo = (m: Any) => m?.type ? m.type === 'video' : !/\.(jpe?g|png|webp|gif)(\?|$)/i.test(String(m?.url ?? ''));
  const video = items.find(isVideo);
  return {
    id: String(post?._id ?? ''),
    group: groupOf(post),
    status: post?.status ?? null,
    title: post?.title ?? meta.paket ?? '',
    tur: (TURLER.includes(meta.tur) ? meta.tur : 'video') as Tur,
    video: video?.url ?? null,
    images: items.filter((m) => !isVideo(m) && m?.url).map((m) => String(m.url)),
    cover: meta.kapak ?? video?.thumbnail ?? null,
    // Taslakta servis saat alanına oluşturulma anını yazıyor (30 Ekim): taslakta yalnız paketin önerisi gösterilir
    scheduledFor: post?.status === 'draft' ? (meta.onerilen_zaman ?? null) : (post?.scheduledFor ?? meta.onerilen_zaman ?? null),
    createdAt: post?.createdAt ?? null,
    fromMarketing: meta.kaynak === 'marketing',
    paket: meta.paket ?? null,
    surum: meta.surum ?? null,
    ai: meta.yapay_zeka === true,
    commercial: meta.ticari === true,
    youtubeTitle: meta.youtube_baslik ?? null,
    sources: Array.isArray(meta.kaynaklar) ? meta.kaynaklar : [],
    note: meta.not ?? null,
    warnings: Array.isArray(meta.uyarilar) ? meta.uyarilar : [],
    changesNote: meta.duzeltme_notu ?? null,
    platforms: (post?.platforms ?? []).map((t: Any) => ({
      platform: t.platform,
      status: t.status ?? null,
      caption: t.platformSpecificData?.description ?? t.customContent ?? post?.content ?? '',
      url: t.platformPostUrl ?? null,
      error: t.errorMessage ?? null,
      publishedAt: t.publishedAt ?? null,
    })),
  };
}

// Bağlı hesaplar: her platform için yayınlanabilir ilk hesap
export function pickAccounts(list: Any[]): Accounts {
  const out: Accounts = {};
  for (const a of list ?? []) {
    if (!PLATFORMS.includes(a?.platform) || out[a.platform as Platform]) continue;
    if (a.isActive === false || a.enabled === false || a.needsReconnection === true) continue;
    out[a.platform as Platform] = a._id;
  }
  return out;
}

export function accountRows(list: Any[]) {
  return (list ?? []).filter((a) => PLATFORMS.includes(a?.platform)).map((a) => ({
    platform: a.platform, username: a.username ?? a.displayName ?? '', ok: a.isActive !== false && a.enabled !== false && !a.needsReconnection,
    reconnect: a.needsReconnection === true,
  }));
}

// Aynı kimliğin anahtarı: aynı paket + sürüm iki kez gönderilirse servis aynı gönderiyi döner
export async function idempotencyKey(id: string, surum: number): Promise<string> {
  const d = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(`paylasim:${id}:${surum}`)));
  const h = [...d.slice(0, 16)].map((b) => b.toString(16).padStart(2, '0')).join('');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-5${h.slice(13, 16)}-${((parseInt(h[16], 16) & 3) | 8).toString(16)}${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

// --- Marketing'e geri bildirim --------------------------------------------------------------------
// Panel olayı (düzeltme / onay / silme) marketing deposundaki açık "geri bildirim" PR'ına yorum olarak düşer; Marketing
// oturumu o PR'a abone olduğu için hemen uyanır. Sonda makinenin okuyacağı satır var. Yorum yazılamasa da panel işlemi geçerlidir.
export const FEEDBACK_BRANCH = 'paylasim-geri-bildirim';
export type FeedbackKind = 'duzeltme' | 'onay' | 'silindi';
export function feedbackComment(kind: FeedbackKind, post: Any, extra: { note?: string; scheduledFor?: string; platforms?: string[] } = {}): string {
  const meta = ownMeta(post);
  const surum = Number(meta.surum) || null;
  const which = meta.paket ? `\`${meta.paket}\`${surum ? ` sürüm ${surum}` : ''}` : `"${post?.title ?? post?._id ?? ''}"`;
  const head = { duzeltme: '✏️ **Düzeltme istendi**', onay: '✅ **Onaylandı**', silindi: '🗑️ **Silindi**' }[kind];
  const lines = [`${head} · ${which}`, ''];
  const quote = (t?: string) => '> ' + String(t ?? '').trim().replace(/\r?\n/g, '\n> ');
  if (kind === 'duzeltme') {
    lines.push(quote(extra.note), '', `Yapılacak: aynı \`id\` ile \`"surum": ${(surum ?? 1) + 1}\` gönder; onay yine panelde (ortak \`sozlesme/paylasim.md\`).`);
  } else if (kind === 'onay') {
    lines.push(`Yayın: ${extra.scheduledFor ?? '—'} · ${(extra.platforms ?? []).join(', ')}`);
  } else {
    lines.push(`Gerekçe:`, quote(extra.note));
  }
  lines.push('', '_Yönetim paneli (otomatik)_',
    `<!-- paylasim:${JSON.stringify({ olay: kind, id: post?._id ?? null, paket: meta.paket ?? null, surum })} -->`);
  return lines.join('\n');
}

// --- GitHub Actions kimliği (Marketing deposu) --------------------------------------------------
// Marketing'in iş akışı GitHub'ın imzaladığı kısa ömürlü kimlik belgesini (OIDC) gönderir; paylaşılan bir sır yok.
export const GITHUB_ISSUER = 'https://token.actions.githubusercontent.com';
export const AUDIENCE = 'pofi-paylasim';

const b64url = (s: string) => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/').padEnd(Math.ceil(s.length / 4) * 4, '=')), (c) => c.charCodeAt(0));
export function peekIssuer(token: string): string | null {
  try {
    return JSON.parse(new TextDecoder().decode(b64url(token.split('.')[1] ?? ''))).iss ?? null;
  } catch {
    return null;
  }
}

export type Jwk = JsonWebKey & { kid?: string };
// Doğrulanırsa iddiaları döner, yoksa hata atar. repo: "sahip/ad", ref yalnız ana dal.
export async function verifyGithub(token: string, keys: Jwk[], repo: string, now = Date.now()): Promise<Record<string, Any>> {
  const [h, p, sig] = token.split('.');
  if (!h || !p || !sig) throw new Error('Kimlik belgesi bozuk');
  const header = JSON.parse(new TextDecoder().decode(b64url(h)));
  if (header.alg !== 'RS256') throw new Error('İmza türü desteklenmiyor');
  const jwk = keys.find((k) => k.kid === header.kid);
  if (!jwk) throw new Error('İmza anahtarı bulunamadı');
  const key = await crypto.subtle.importKey('jwk', { kty: jwk.kty, n: jwk.n, e: jwk.e }, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify']);
  const ok = await crypto.subtle.verify('RSASSA-PKCS1-v1_5', key, b64url(sig), new TextEncoder().encode(`${h}.${p}`));
  if (!ok) throw new Error('İmza geçersiz');
  const c = JSON.parse(new TextDecoder().decode(b64url(p)));
  const t = Math.floor(now / 1000);
  if (c.iss !== GITHUB_ISSUER) throw new Error('Yayıncı GitHub değil');
  if (!(c.aud === AUDIENCE || (Array.isArray(c.aud) && c.aud.includes(AUDIENCE)))) throw new Error('Hedef kitle yanlış');
  if (typeof c.exp !== 'number' || c.exp < t - 60) throw new Error('Kimlik belgesinin süresi dolmuş');
  if (typeof c.nbf === 'number' && c.nbf > t + 60) throw new Error('Kimlik belgesi henüz geçerli değil');
  if (String(c.repository ?? '').toLowerCase() !== repo.toLowerCase()) throw new Error(`Depo yetkili değil: ${c.repository}`);
  if (c.ref !== 'refs/heads/main') throw new Error('Yalnız ana daldan (main) gönderilebilir');
  return c;
}

// =============================================================================================
// 2. İstek yönlendirme (bağımlılıklar dışarıdan; testte sahte servis)
// =============================================================================================

export type ZernioCall = (method: string, path: string, body?: unknown, headers?: Record<string, string>) => Promise<{ status: number; data: Any }>;
export type Deps = {
  zernio: ZernioCall;
  checkAdmin: (action: string, ref?: string | null, reason?: string | null, after?: unknown, dry?: boolean) => Promise<string>;
  githubKeys: () => Promise<Jwk[]>;
  repo: string;
  now: () => Date;
  buffer?: BufferApi;     // BUFFER_API_KEY tanımlıysa Instagram, TikTok ve YouTube buradan çıkar
  kayit?: Kayitlar;       // Buffer paketlerinin taslak ve plan kaydı (social_posts)
  dosya?: Dosyalar;       // Buffer paketlerinin medyası (social-media kovası); servis, gönderiye bağlanmayan dosyayı saklamıyor
  // MARKETING_GITHUB_TOKEN tanımlı değilse yok; panel "otomatik bildirim kapalı" der
  notify?: (kind: FeedbackKind, text: string) => Promise<void>;
};
export type Out = { status: number; body: Any };
type Told = { ok: boolean; error?: string } | null;
async function tell(d: Deps, kind: FeedbackKind, post: Any, extra: Parameters<typeof feedbackComment>[2]): Promise<Told> {
  if (!d.notify) return null;
  try {
    await d.notify(kind, feedbackComment(kind, post, extra));
    return { ok: true };
  } catch (e) {
    return { ok: false, error: (e as Error).message };
  }
}

class Fail extends Error {
  status: number;
  extra: Record<string, unknown>;
  constructor(status: number, message: string, extra: Record<string, unknown> = {}) {
    super(message);
    this.status = status;
    this.extra = extra;
  }
}
const ok = (body: Any): Out => ({ status: 200, body });
const ID = /^[A-Za-z0-9_-]{1,64}$/;
const MEDIA = ['video/mp4', 'video/quicktime', 'image/jpeg', 'image/png'];

async function z(d: Deps, method: string, path: string, body?: unknown, headers?: Record<string, string>) {
  const r = await d.zernio(method, path, body, headers);
  if (r.status >= 400) {
    const msg = r.data?.error ?? r.data?.message ?? `Paylaşım servisi hatası (${r.status})`;
    throw new Fail(r.status === 401 || r.status === 403 ? 502 : r.status >= 500 ? 502 : 400, `Paylaşım servisi: ${msg}`);
  }
  return r.data ?? {};
}
// Değişikliğin gerçekten işlendiği gönderinin kendisinden doğrulanır; yanıt kaybolduysa gönderi yeniden okunur
async function change(d: Deps, id: string, body: unknown, done: (p: Any) => boolean): Promise<{ post: Any; warnings: Any[] }> {
  let r: Any = null, bad: unknown = null;
  try { r = await z(d, 'PUT', `/v1/posts/${id}`, body); } catch (e) { if (e instanceof Fail && e.status !== 502) throw e; bad = e; }
  const put = r?.post;
  const post = put?.status && done(put) ? put : await getPost(d, id);
  if (!done(post)) throw bad ?? new Fail(502, 'Paylaşım servisi değişikliği işlemedi; listeyi yenileyip yeniden dene');
  return { post, warnings: r?.warnings ?? [] };
}
// Denetim kaydı işlemden önce yazılır: kayıt yazılamazsa dışarıda hiçbir şey değişmez. İşlem olmazsa ikinci kayıt bunu söyler.
async function audited<T>(d: Deps, action: string, id: string, reason: string, after: Record<string, unknown> | null, run: () => Promise<T>): Promise<T> {
  await d.checkAdmin(action, id, reason, after, false);
  try { return await run(); } catch (e) {
    await d.checkAdmin(action, id, reason, { ...(after ?? {}), sonuc: 'olmadı' }, false).catch(() => {});
    throw e;
  }
}
// Aynı paketin eski, onaylanmamış sürümleri kaldırılır (onay kuyruğunda tek sürüm kalsın); silmeden önce hâlâ taslak mı bakılır
async function clearOlder(d: Deps, mine: Any[], surum: number) {
  for (const old of mine) {
    if (old.status !== 'draft' || !(Number(old.metadata.surum) < surum)) continue;
    const now = await getPost(d, old._id);
    if (now.status !== 'draft') continue;
    if (kendi(now)) { if (!acikIdler(now).length) await kayitSil(d, now); }   // yarım kalmış onayı olan kayıt owner'a kalır
    else await z(d, 'DELETE', `/v1/posts/${old._id}`);
  }
}
// Hesap listesi kayıtlı bilgidir (ad değişince eski ad kalabilir). Panel açılınca servis hesabı platforma sorar; sormazsa kayıtlı bilgi gösterilir
async function saglik(d: Deps, list: Any[]) {
  return Promise.all(list.map(async (a) => {
    const [row] = accountRows([a]);
    if (!row || (d.buffer && row.platform === 'tiktok')) return row;
    try {
      const r = await d.zernio('GET', `/v1/accounts/${a._id}/health`);
      if (r.status >= 400 || !r.data?.status) return row;
      const bad = r.data.tokenStatus?.valid === false || r.data.permissions?.canPost === false;
      return { ...row, username: r.data.username || row.username, ok: row.ok && !bad && r.data.status !== 'error', reconnect: row.reconnect || bad };
    } catch { return row; }
  })).then((x) => x.filter(Boolean));
}
const posts = async (d: Deps) => {
  const [servis, bizim] = await Promise.all([z(d, 'GET', '/v1/posts?limit=50&sortBy=created-desc'), d.kayit ? d.kayit.list() : []]);
  return [...((servis.posts ?? []) as Any[]), ...bizim.slice(0, 50).map((p) => guncel(p, d.now()))]
    .sort((x, y) => (Date.parse(y.createdAt) || 0) - (Date.parse(x.createdAt) || 0));
};
const accounts = async (d: Deps) => ((await z(d, 'GET', '/v1/accounts')).accounts ?? []) as Any[];
// Plan ve bu dönemin gönderi hakkı (servis vermezse null; panel ve Marketing durumu gösterir)
export function usageOf(u: Any) {
  if (!u || typeof u !== 'object') return null;
  return {
    plan: u.planName ?? null,
    used: typeof u.usage?.uploads === 'number' ? u.usage.uploads : null,
    limit: typeof u.limits?.uploads === 'number' && u.limits.uploads >= 0 ? u.limits.uploads : null,
    resetDay: u.billingAnchorDay ?? null,
    lastReset: u.usage?.lastReset ?? null,
    access: u.hasAccess !== false,
    // Kullandıkça öde planı (29 Ekim 2026: hesabımız bu planda): gönderi sınırı yok, ücret bağlı hesap başına
    accounts: typeof u.usage?.connectedAccounts === 'number' ? u.usage.connectedAccounts : null,
    spendCents: typeof u.spend?.currentPeriodCents === 'number' ? u.spend.currentPeriodCents : null,
    creditCents: typeof u.spend?.creditsRemainingCents === 'number' ? u.spend.creditsRemainingCents : null,
  };
}
async function usage(d: Deps) {
  try {
    const r = await d.zernio('GET', '/v1/usage');
    return r.status < 400 ? usageOf(r.data) : null;
  } catch {
    return null;
  }
}
async function getPost(d: Deps, id: string) {
  if (d.kayit && UUID.test(id)) {
    const own = await d.kayit.get(id);
    if (!own) throw new Fail(404, 'Gönderi bulunamadı');
    return guncel(own, d.now());
  }
  const post = (await z(d, 'GET', `/v1/posts/${id}`)).post;
  if (!post) throw new Fail(404, 'Gönderi bulunamadı');
  return post;
}

// Yayımlanmış olanların ölçümleri (servisin analizi; en çok 20 gönderi): toplam + platform başına, ölçüm zamanıyla
export function metrics(a: Any) {
  if (!a || typeof a !== 'object') return null;
  const n = (v: unknown) => (typeof v === 'number' && Number.isFinite(v) ? v : null);
  return {
    views: n(a.views) ?? 0, reach: n(a.reach), impressions: n(a.impressions),
    likes: n(a.likes) ?? 0, comments: n(a.comments) ?? 0, shares: n(a.shares) ?? 0, saves: n(a.saves) ?? 0,
    avgWatchMs: n(a.igReelsAvgWatchTime), totalWatchMs: n(a.igReelsVideoViewTotalTime),
    skipRate: n(a.reelsSkipRate), completionRate: n(a.completionRate), follows: n(a.follows), profileViews: n(a.profileViews),
  };
}
async function withAnalytics(d: Deps, list: ReturnType<typeof summarize>[]) {
  const live = list.filter((p) => p.group === 'yayinda').slice(0, 20);
  const at = d.now().toISOString();
  await Promise.all(live.map(async (p) => {
    try {
      const r = await d.zernio('GET', `/v1/analytics?postId=${p.id}`);
      if (r.status >= 400) return;
      const total = metrics(r.data?.analytics);
      if (total) (p as Any).stats = total;
      (p as Any).statsByPlatform = ((r.data?.platformAnalytics ?? []) as Any[]).map((x) => ({
        platform: x.platform ?? null, sync: x.syncStatus ?? null, url: x.platformPostUrl ?? null, ...(metrics(x.analytics) ?? {}),
      }));
      (p as Any).measuredAt = at;
    } catch { /* ölçüm isteğe bağlı */ }
  }));
  return list;
}

// --- Buffer (Instagram, TikTok, YouTube; 29 Aralık 2026) ------------------------------------------
// Kullanıcı kararı: üç hesap tek yerde, Buffer'ın ücretsiz planında. Taslak ve plan kaydı kendi tablomuzda (social_posts); Buffer'a hiçbir
// şey onaydan önce gitmez. BUFFER_API_KEY yoksa her şey Zernio'dan. Ücretsiz plan: 3 kanal, kanal başına 10 bekleyen gönderi, ayda 1.000 istek.
export type BufferApi = {
  gql: (query: string, variables?: Record<string, unknown>) => Promise<{ status: number; data: Any }>;
  upload: (url: string, filename: string, organizationId: string) => Promise<{ status: number; data: Any }>;
  sleep: (ms: number) => Promise<void>;
};
// Kayıt: { _id, _rev, status: draft | planning | scheduled, title, mediaItems, platforms, scheduledFor, createdAt, metadata }.
// Yazma ve silme yalnız okunan sürüm (_rev) hâlâ geçerliyse olur; değilse null / false döner (aynı anda iki onay tek plan açar)
export type Kayitlar = {
  list: () => Promise<Any[]>;
  get: (id: string) => Promise<Any | null>;
  add: (id: string, post: Any) => Promise<Any>;   // aynı kimlik varsa var olan döner
  put: (post: Any, next: Any) => Promise<Any | null>;
  del: (post: Any) => Promise<boolean>;
};
export type Dosyalar = {
  yer: (ad: string, contentType: string) => Promise<{ uploadUrl: string; publicUrl: string }>;
  list: () => Promise<{ ad: string; at: string }[]>;
  url: (ad: string) => string;
  del: (adlar: string[]) => Promise<void>;
};
const B_PLATFORMS: Platform[] = ['instagram', 'tiktok', 'youtube'];
const AD: Partial<Record<Platform, string>> = { instagram: 'Instagram', tiktok: 'TikTok', youtube: 'YouTube' };
const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
type Kanal = { org: string; id: string; name: string; ok: boolean; paused: boolean; kisisel: boolean };
type Kanallar = Partial<Record<Platform, Kanal>>;
const kendi = (post: Any) => post?.metadata?.servis === 'buffer';
// İşlev planlarken yarıda kaldıysa (en uzun çalışma 150 saniye) kayıt yeniden onay bekler; açılmış Buffer gönderileri `gonderiler`de yazılı
const guncel = (p: Any, now: Date) => (p.status === 'planning' && now.getTime() - (Date.parse(p.metadata?.deneme) || 0) > 180_000 ? { ...p, status: 'draft' } : p);
async function yaz(d: Deps, post: Any, next: Any): Promise<Any> {
  const x = await d.kayit!.put(post, next);
  if (!x) throw new Fail(409, 'Gönderi bu sırada değişti; listeyi yenile');
  return x;
}
// Kovadaki gereksiz dosyalar: iki günden eski olup hiçbir kayıtta geçmeyen ya da yalnız iki günden önce yayımlanmış gönderide geçen.
// Buffer dosyayı onayda kendine kopyalar; yayımlanan gönderinin videosu platformdaki bağlantıdan izlenir. Olmazsa sonraki çağrıda
const KAYIT_SINIRI = 200;
export async function dosyaTemizle(d: Deps) {
  if (!d.dosya || !d.kayit) return;
  try {
    const rows = await d.kayit.list();
    if (rows.length >= KAYIT_SINIRI) return;   // hepsi görülemiyorsa hiçbiri silinmez
    const esik = d.now().getTime() - 2 * 86_400_000;
    const bitti = (p: Any) => p.status === 'scheduled' && p.platforms.every((t: Any) => { const x = p.metadata.sonuc?.[t.platform]; return x?.status === 'published' && Date.parse(x.publishedAt) < esik; });
    const lazim = new Set(rows.filter((p) => !bitti(p)).flatMap((p) => [...(p.mediaItems ?? []).map((m: Any) => m.url), p.metadata.kapak]));
    const sil = (await d.dosya.list()).filter((f) => Date.parse(f.at) < esik && !lazim.has(d.dosya!.url(f.ad))).map((f) => f.ad);
    if (sil.length) await d.dosya.del(sil);
  } catch { /* isteğe bağlı */ }
}
async function kayitSil(d: Deps, post: Any) {
  if (!(await d.kayit!.del(post))) throw new Fail(409, 'Gönderi bu sırada değişti; listeyi yenile');
}

async function b(d: Deps, query: string, variables?: Record<string, unknown>): Promise<Any> {
  if (!d.buffer) throw new Fail(503, 'Buffer bağlı değil (BUFFER_API_KEY eksik)');
  let r;
  try { r = await d.buffer.gql(query, variables); } catch { throw new Fail(502, 'Buffer yanıt vermedi'); }
  const err = r.data?.errors?.[0];
  if (r.status === 401 || err?.extensions?.code === 'UNAUTHORIZED') throw new Fail(502, 'Buffer anahtarı kabul etmedi; anahtarı yenile');
  if (r.status === 429) throw new Fail(502, 'Buffer\'ın istek sınırı doldu; biraz sonra yeniden dene');
  if (r.status >= 400 || err || !r.data?.data) throw new Fail(502, `Buffer: ${err?.message ?? `hata ${r.status}`}`);
  return r.data.data;
}
async function kanallar(d: Deps): Promise<Kanallar> {
  const orgs = ((await b(d, 'query { account { organizations { id } } }')).account?.organizations ?? []) as Any[];
  const out: Kanallar = {};
  for (const o of orgs) {
    const list = ((await b(d, 'query($o: OrganizationId!) { channels(input: { organizationId: $o }) { id name service type isDisconnected isLocked isQueuePaused } }', { o: o.id })).channels ?? []) as Any[];
    for (const c of list) {
      const x = c.service as Platform;
      if (!B_PLATFORMS.includes(x) || out[x]?.ok) continue;
      const kisisel = x === 'instagram' && c.type === 'profile';   // kişisel hesapta Buffer yalnız hatırlatma gönderir
      const k = { org: o.id, id: c.id, name: c.name ?? '', ok: !c.isDisconnected && !c.isLocked && !kisisel, paused: c.isQueuePaused === true, kisisel };
      if (k.ok || !out[x]) out[x] = k;
    }
  }
  return out;
}
function acik(ks: Kanallar, x: Platform): Kanal {
  const k = ks[x];
  if (!k) throw new Fail(400, `Buffer'da bağlı ${AD[x]} hesabı yok`);
  if (k.kisisel) throw new Fail(400, 'Buffer\'daki Instagram hesabı kişisel türde; profesyonel hesaba geçir');
  if (!k.ok) throw new Fail(400, `Buffer'daki ${AD[x]} hesabının bağlantısı kopmuş; Buffer'dan yeniden bağla`);
  if (k.paused) throw new Fail(400, `Buffer'da ${AD[x]} kuyruğu duraklatılmış; Buffer'dan aç`);
  return k;
}
const POSTS = `query($i: PostsInput!, $n: Int) { posts(first: $n, input: $i) { edges { node {
  id status text dueAt sentAt externalLink error { message } metrics { type value } metricsUpdatedAt } } } }`;
async function bufferPosts(d: Deps, ks: Kanal[], filter: Record<string, unknown> = {}, first = 100): Promise<Any[]> {
  const out: Any[] = [];
  for (const org of new Set(ks.map((k) => k.org))) {
    const i = { organizationId: org, filter: { channelIds: ks.filter((k) => k.org === org).map((k) => k.id), ...filter }, sort: [{ field: 'dueAt', direction: 'desc' }] };
    out.push(...((await b(d, POSTS, { i, n: first })).posts?.edges ?? []).map((e: Any) => e.node));
  }
  return out;
}
async function bufferDelete(d: Deps, id: string) {
  const r = (await b(d, 'mutation($i: DeletePostInput!) { deletePost(input: $i) { __typename ... on DeletePostSuccess { id } ... on MutationError { message } } }', { i: { id } })).deletePost;
  if (r?.id !== id) throw new Fail(502, `Gönderi Buffer'dan silinemedi: ${r?.message ?? 'yanıt yok'}`);
}
// Medya Buffer'a kopyalanır (Buffer yalnız kendi sunucusundaki dosyayı paylaşır)
async function bufferAsset(d: Deps, k: Kanal, url: string): Promise<string> {
  const ext = /\.(mp4|mov|jpe?g|png)(?:\?|$)/i.exec(url)?.[1]?.toLowerCase();
  if (!ext) throw new Fail(400, 'Dosyanın türü tanınmadı');
  let r;
  try { r = await d.buffer!.upload(url, `medya.${ext}`, k.org); } catch { throw new Fail(502, 'Dosya Buffer\'a yüklenemedi'); }
  if (r.status >= 400 || !r.data?.id) throw new Fail(502, `Dosya Buffer'a yüklenemedi: ${r.data?.error ?? r.status}`);
  let status = r.data.status;
  for (const wait of [5000, 10000, 20000]) {
    if (status !== 'processing') break;
    await d.buffer!.sleep(wait);
    const q = await b(d, 'query($i: AssetsInput!) { assets(input: $i) { edges { node { id status } } } }', { i: { organizationId: k.org, ids: [r.data.id] } });
    status = q.assets?.edges?.[0]?.node?.status ?? 'failed';
  }
  if (status !== 'ready') throw new Fail(502, status === 'processing' ? 'Dosya Buffer\'da hâlâ işleniyor; birkaç dakika sonra yeniden onayla' : 'Buffer dosyayı okuyamadı');
  return r.data.id;
}
async function bufferMedya(d: Deps, k: Kanal, post: Any): Promise<string[]> {
  const files = ((post.mediaItems ?? []) as Any[]).map((m) => String(m.url ?? ''));
  if (!files.length) throw new Fail(400, 'Paylaşılacak dosya yok');
  return Promise.all(files.map((u) => bufferAsset(d, k, u)));
}
export function bufferInput(post: Any, a: Approval, x: Platform, channelId: string, assets: string[]) {
  const meta = post?.metadata ?? {};
  const items = (post?.mediaItems ?? []) as Any[];
  const text = a.captions[x] ?? '';
  const foto = meta.tur === 'kaydirmali';
  const isAiGenerated = a.yapay_zeka;
  return {
    channelId, ...(text ? { text } : {}), schedulingType: 'automatic', mode: 'customScheduled', dueAt: new Date(a.scheduledFor).toISOString(),
    assets: assets.map((id, i) => (foto || items[i]?.type === 'image' ? { image: { id } } : { video: { id } })),
    metadata: x === 'instagram' ? { instagram: { type: meta.tur === 'hikaye' ? 'story' : foto ? 'post' : 'reel', shouldShareToFeed: meta.tur !== 'hikaye', isAiGenerated } }
      // Ebeveyne yönelik içerik: çocuklara yönelik değil (COPPA); kategori 27 = Eğitim
      : x === 'youtube' ? { youtube: { type: 'short', title: meta.youtube_baslik, categoryId: '27', madeForKids: false, privacy: 'public', isAiGenerated } }
      : { tiktok: { isAiGenerated, isBrandOrganic: meta.ticari === true, ...(foto ? { title: tiktokPhotoTitle(text) } : {}) } },
  };
}
// Onaylanan gönderiyi planlar, Buffer'daki kimliğini döndürür. Aynı saat ve metinle yarım kalmış bir deneme varsa önce silinir (çift paylaşım
// olmasın). Hikâyenin metni yok, bu yolla tanınamaz: yanıt kaybolursa owner Buffer'a bakar
async function bufferSchedule(d: Deps, k: Kanal, x: Platform, post: Any, a: Approval, assets: string[]): Promise<string> {
  const due = Date.parse(a.scheduledFor);
  const at = new Date(due).toISOString();
  const text = a.captions[x] ?? '';
  const same = async () => (text ? await bufferPosts(d, [k], { status: ['scheduled'], dueAt: { start: at, end: at } }) : [])
    .filter((q) => q.status === 'scheduled' && Date.parse(q.dueAt) === due && q.text === text);
  for (const old of await same()) await bufferDelete(d, old.id);
  let made: Any = null;
  try {
    made = (await b(d, `mutation($i: CreatePostInput!) { createPost(input: $i) { __typename
      ... on PostActionSuccess { post { id status dueAt } } ... on MutationError { message } } }`, { i: bufferInput(post, a, x, k.id, assets) })).createPost;
  } catch (e) {
    const [lost] = await same().catch(() => []);   // yanıt kayboldu ama gönderi açılmış olabilir
    if (lost) return lost.id;
    if (!text) throw new Fail(502, `${AD[x]} hikâyesi için Buffer yanıt vermedi; yeniden onaylamadan önce Buffer'da açılmış mı bak`);
    throw e;
  }
  if (!made?.post?.id) throw new Fail(400, `Buffer (${AD[x]}): ${made?.message ?? 'gönderi açılamadı'}`);
  if (made.post.status !== 'scheduled' || Date.parse(made.post.dueAt) !== due) {
    await bufferDelete(d, made.post.id);
    throw new Fail(502, `Buffer ${AD[x]} gönderisini istenen saate planlamadı`);
  }
  return made.post.id;
}
const yayinda = (q: Any) => q?.status === 'sent' || q?.status === 'sending';
// Kendi kaydımızdaki paketin onayı: kayıt tutulur → medya bir kez kopyalanır → her platform aynı saate planlanır → kayıt planlı olur.
// Biri olmazsa hepsi geri alınır. Açılan her gönderinin kimliği hemen kayda yazılır; işlev yarıda kesilirse sonraki onay önce onları temizler
async function kendiOnay(d: Deps, post: Any, a: Approval): Promise<Any> {
  const { deneme: _d, sonuc: _s, gonderiler: eski = {}, ...meta } = post.metadata as Record<string, Any>;
  const yok = a.platforms.filter((x) => !post.platforms.some((t: Any) => t.platform === x));
  if (yok.length) throw new Fail(400, `Pakette bu platform yok: ${yok.join(', ')}`);
  if (a.platforms.includes('youtube') && !meta.youtube_baslik) throw new Fail(400, 'YouTube başlığı yok');
  const ks = await kanallar(d);
  const hedef = a.platforms.map((x) => [x, acik(ks, x)] as const);
  const now = d.now().toISOString();
  let gonderiler: Record<string, string> = { ...eski };
  let cur = await yaz(d, post, { status: 'planning', metadata: { ...meta, deneme: now, gonderiler } });
  const kaydet = async (next: Any = {}) => { cur = await yaz(d, cur, { status: 'planning', ...next, metadata: { ...meta, deneme: now, gonderiler, ...next.metadata } }); };
  const yeni: string[] = [];
  try {
    await bufferTemizle(d, post, ks);   // yarıda kesilmiş önceki deneme
    gonderiler = {};
    const medya: Record<string, string[]> = {};
    for (const [x, k] of hedef) {
      medya[k.org] ??= await bufferMedya(d, k, post);
      gonderiler = { ...gonderiler, [x]: await bufferSchedule(d, k, x, post, a, medya[k.org]) };
      yeni.push(x);
      await kaydet();
    }
    await kaydet({ status: 'scheduled', scheduledFor: a.scheduledFor, platforms: a.platforms.map((x) => ({ platform: x, customContent: a.captions[x] ?? '', status: 'scheduled' })),
                   metadata: { durum: 'onaylandi', yapay_zeka: a.yapay_zeka, onay: now, deneme: null } });
    return cur;
  } catch (e) {
    for (const x of yeni) await bufferDelete(d, gonderiler[x]).then(() => { delete gonderiler[x]; }, () => {});
    // Kayıt yazılamazsa üç dakika sonra yine onay bekler; açık kalan kimlikler onda yazılı
    await d.kayit!.put(cur, { status: 'draft', metadata: { ...meta, gonderiler } }).catch(() => null);
    const kaldi = yeni.filter((x) => gonderiler[x]);
    if (kaldi.length) throw new Fail(502, `Onay tamamlanmadı ve Buffer'da gönderi kaldı (${kaldi.map((x) => AD[x as Platform]).join(', ')}); Buffer'dan elle sil`);
    throw e;
  }
}
// Kaydın Buffer'daki bekleyen gönderileri silinir. Biri yayına çıktıysa ya da hesap bağlı olmadığı için görülemiyorsa hiçbirine dokunulmaz
const acikIdler = (post: Any) => Object.entries((post.metadata?.gonderiler ?? {}) as Record<string, string>) as [Platform, string][];
async function bufferTemizle(d: Deps, post: Any, ks?: Kanallar) {
  const ids = acikIdler(post);
  if (!ids.length) return;
  ks ??= await kanallar(d);
  const kopuk = ids.filter(([x]) => !ks[x]);
  if (kopuk.length) throw new Fail(502, `Buffer'da ${kopuk.map(([x]) => AD[x]).join(', ')} hesabı bağlı değil; planlı gönderi silinemedi`);
  const list = await bufferPosts(d, Object.values(ks));
  const acikta = ids.map(([x, id]) => [x, list.find((q) => q.id === id)] as const);
  const canli = acikta.filter(([x, q]) => (q ? yayinda(q) : post.metadata.sonuc?.[x]?.status === 'published'));
  if (canli.length) throw new Fail(409, `${canli.map(([x]) => AD[x]).join(', ')} yayında; önce platformun kendisinden kaldır`);
  for (const [, q] of acikta) if (q) await bufferDelete(d, q.id);
}

const B_STATUS: Record<string, string> = { scheduled: 'scheduled', sending: 'publishing', sent: 'published', error: 'failed' };
// Buffer'daki gönderinin panel satırı ve ölçümü. Buffer ağın vermediği ölçüyü de 0 yazar; izlenme "views" ya da "impressions" adıyla gelir. Günde bir yenilenir
function bufferSatir(q: Any, x: Platform) {
  const status = B_STATUS[q.status] ?? 'failed';
  const v = (...t: string[]) => { for (const n of t) { const m = (q.metrics ?? []).find((y: Any) => y.type === n); if (m) return m.value as number; } return null; };
  const avg = v('averageTimeWatched');
  return {
    status, url: q.externalLink ?? null, publishedAt: q.sentAt ?? null, error: status === 'failed' ? (q.error?.message ?? `${AD[x]} paylaşımı yapılamadı`) : null,
    olcum: status !== 'published' || !q.metricsUpdatedAt ? null : {
      ...metrics({ views: v('views', 'impressions'), reach: v('reach'), likes: v('reactions'), comments: v('comments'), shares: v('shares', 'reposts'), saves: v('saves') }),
      avgWatchMs: avg === null ? null : avg * 1000 } as Any,
    olculdu: status === 'published' ? q.metricsUpdatedAt ?? null : null,
  };
}
// Kendi kaydımızın özeti: gerçek durum Buffer'dan; son görülen sonuç kayda yazılır (Buffer listesi son 100 gönderiyi verir, ölçümü 30 gün yeniler)
export function kendiOzet(post: Any, found: Any[] | null, problem: string | null) {
  const p = summarize(post) as Any;
  if (post.status !== 'scheduled') return { p, sonuc: null };
  const eski = (post.metadata.sonuc ?? {}) as Record<string, Any>;
  const sonuc: Record<string, Any> = {};
  for (const row of p.platforms) {
    const q = found?.find((y) => y.id === post.metadata.gonderiler?.[row.platform]);
    if (q) sonuc[row.platform] = bufferSatir(q, row.platform);
    else if (eski[row.platform]?.status === 'published') sonuc[row.platform] = eski[row.platform];
    const son = sonuc[row.platform] ?? (found ? { status: 'failed', error: `${AD[row.platform as Platform]} gönderisi Buffer'da bulunamadı` } : { status: null, error: problem ?? 'Buffer okunamadı' });
    Object.assign(row, { status: son.status, url: son.url ?? null, publishedAt: son.publishedAt ?? null, error: son.error ?? null });
  }
  const st = p.platforms.map((t: Any) => t.status);
  p.group = st.includes('failed') ? 'sorun' : st.length && st.every((x: Any) => x === 'published') ? 'yayinda' : 'planli';
  const olculen = Object.entries(sonuc).filter(([, x]) => x.olcum);
  if (olculen.length) {
    p.statsByPlatform = olculen.map(([platform, x]) => ({ platform, sync: null, url: x.url, ...x.olcum }));
    const top = (k: string) => { const n = olculen.map(([, x]) => x.olcum[k]).filter((x) => typeof x === 'number'); return n.length ? n.reduce((t, x) => t + x, 0) : null; };
    p.stats = metrics(Object.fromEntries(['views', 'reach', 'likes', 'comments', 'shares', 'saves'].map((k) => [k, top(k)])));
    p.measuredAt = olculen.map(([, x]) => x.olculdu).sort().at(-1);
  }
  return { p, sonuc: found && JSON.stringify(sonuc) !== JSON.stringify(eski) ? sonuc : null };
}
type Hat = { ks: Kanallar | null; problem: string | null };
async function hat(d: Deps): Promise<Hat> {
  if (!d.buffer) return { ks: null, problem: 'Buffer bağlı değil (BUFFER_API_KEY eksik)' };
  try { return { ks: await kanallar(d), problem: null }; } catch (e) { return { ks: null, problem: (e as Error).message }; }
}
async function ozetler(d: Deps, raw: Any[], h?: Hat) {
  let found: Any[] | null = null, problem: string | null = null;
  if (raw.some((p) => kendi(p) && p.status === 'scheduled')) {
    const { ks, problem: e } = h ?? await hat(d);
    problem = e ?? (ks && !Object.keys(ks).length ? 'Buffer\'da bağlı hesap yok' : null);
    if (ks && !problem) try { found = await bufferPosts(d, Object.values(ks)); } catch (x) { problem = (x as Error).message; }
  }
  const servis = await withAnalytics(d, raw.filter((p) => !kendi(p)).map(summarize));
  const bizim = await Promise.all(raw.filter(kendi).map(async (post) => {
    const { p, sonuc } = kendiOzet(post, found, problem);
    if (sonuc) await d.kayit!.put(post, { metadata: { ...post.metadata, sonuc } }).catch(() => null);   // yazılamazsa sonraki açılışta
    return p;
  }));
  const sira = new Map(raw.map((p, i) => [String(p._id), i]));
  return [...servis, ...bizim].sort((x, y) => sira.get(x.id)! - sira.get(y.id)!);
}

async function marketing(body: Any, d: Deps, source: string): Promise<Out> {
  if (body.action === 'upload') {
    const filename = String(body.filename ?? '').replace(/[^A-Za-z0-9._-]/g, '_').slice(0, 120);
    const size = Number(body.size);
    if (!filename) throw new Fail(400, 'filename gerekli');
    if (!MEDIA.includes(body.contentType)) throw new Fail(400, `contentType: ${MEDIA.join(', ')}`);
    if (!Number.isFinite(size) || size <= 0 || size > 1_000_000_000) throw new Fail(400, 'size: 1 bayt – 1 GB');
    if (d.dosya) {
      if (size > 50_000_000) throw new Fail(400, 'Dosya en çok 50 MB olabilir');
      const uzanti = { 'video/mp4': 'mp4', 'video/quicktime': 'mov', 'image/jpeg': 'jpg', 'image/png': 'png' }[body.contentType as string];
      return ok(await d.dosya.yer(`${crypto.randomUUID()}.${uzanti}`, body.contentType));
    }
    const r = await z(d, 'POST', '/v1/media/presign', { filename, contentType: body.contentType, size });
    if (!r.uploadUrl || !r.publicUrl) throw new Fail(502, 'Yükleme bağlantısı alınamadı');
    return ok({ uploadUrl: r.uploadUrl, publicUrl: r.publicUrl });
  }
  if (body.action === 'submit') {
    const { paket, errors } = parsePaket(body.paket);
    if (!paket) throw new Fail(400, 'Paket kurallara uymuyor', { errors });
    const all = await posts(d);
    const mine = all.filter((p) => p?.metadata?.kaynak === 'marketing' && p?.metadata?.paket === paket.id);
    const same = mine.find((p) => Number(p.metadata.surum) === paket.surum);
    if (same) {
      if (same.status !== 'draft') throw new Fail(409, `Bu paket sürümü zaten ${same.status}; düzeltme için "surum"u artır`);
      await clearOlder(d, mine, paket.surum);   // ilk denemede kaldırılamamış olabilir
      return ok({ id: same._id, warnings: same.metadata.uyarilar ?? [], existing: true });
    }
    if (mine.some((p) => p.status !== 'draft' && Number(p.metadata.surum) > paket.surum)) throw new Fail(409, 'Daha yeni bir sürüm zaten onaylanmış');
    if (d.buffer && d.kayit && paket.platformlar.every((x) => B_PLATFORMS.includes(x))) {
      const ks = await kanallar(d);
      for (const x of paket.platformlar) acik(ks, x);
      const own = await d.kayit.add(await idempotencyKey(paket.id, paket.surum), kendiTaslak(paket, source, d.now()));
      await clearOlder(d, mine, paket.surum);
      return ok({ id: own._id, warnings: own.metadata.uyarilar ?? [] });
    }
    let draft;
    const acc = pickAccounts(await accounts(d));
    try { draft = draftBody(paket, acc, source, d.now()); } catch (e) { throw new Fail(400, (e as Error).message); }
    const created = await z(d, 'POST', '/v1/posts', draft, { 'Idempotency-Key': await idempotencyKey(paket.id, paket.surum) });
    const id = created.post?._id;
    if (!id) throw new Fail(502, 'Taslak açılamadı');
    await clearOlder(d, mine, paket.surum);
    return ok({ id, warnings: [...(created.post?.metadata?.uyarilar ?? []), ...(created.warnings ?? [])] });
  }
  if (body.action === 'status') {
    const raw = (await posts(d)).filter((p) => p?.metadata?.kaynak === 'marketing');
    const list = await ozetler(d, raw);
    await dosyaTemizle(d);
    return ok({ posts: list, usage: await usage(d) });
  }
  throw new Fail(400, 'action');
}

async function panel(body: Any, d: Deps): Promise<Out> {
  if (body.action === 'overview') {
    const role = await d.checkAdmin('view');
    const [acc, raw, use, h] = await Promise.all([accounts(d), posts(d), usage(d), hat(d)]);
    const list = await ozetler(d, raw, h);
    const rows = await saglik(d, d.buffer ? acc.filter((x) => !B_PLATFORMS.includes(x.platform)) : acc);
    const bizim = !d.buffer ? [] : B_PLATFORMS.map((platform) => {
      const k = h.ks?.[platform];
      return { platform, username: k?.name ?? h.problem ?? 'Buffer\'da bağlı değil', ok: !!k?.ok && !k.paused, reconnect: !!k && !k.ok };
    });
    return ok({ role, accounts: [...bizim, ...rows], posts: list, usage: use });
  }
  if (!['approve', 'request_changes', 'delete'].includes(body.action)) throw new Fail(400, 'action');
  const id = String(body.id ?? '');
  if (!ID.test(id)) throw new Fail(400, 'Gönderi kimliği geçersiz');
  const reason = String(body.reason ?? '');
  await d.checkAdmin(body.action, id, reason, null, true);
  const post = await getPost(d, id);

  if (body.action === 'approve') {
    if (post.status !== 'draft') throw new Fail(409, 'Yalnız onay bekleyen taslak onaylanır');
    const { approval, errors } = parseApproval(body, d.now(), TURLER.includes(post.metadata?.tur) ? post.metadata.tur : 'video');
    if (!approval) throw new Fail(400, errors.join(' · '), { errors });
    if (kendi(post)) {
      const son = await audited(d, 'approve', id, reason, { scheduledFor: approval.scheduledFor, platforms: approval.platforms, yapay_zeka: approval.yapay_zeka },
        () => kendiOnay(d, post, approval));
      return ok({ post: summarize(son), warnings: [], notify: await tell(d, 'onay', post, { scheduledFor: approval.scheduledFor, platforms: approval.platforms }) });
    }
    let upd: ReturnType<typeof approveBody>;
    try { upd = approveBody(post, approval, d.now()); } catch (e) { throw new Fail(400, (e as Error).message); }
    const r = await audited(d, 'approve', id, reason, { scheduledFor: approval.scheduledFor, platforms: approval.platforms, yapay_zeka: approval.yapay_zeka },
      () => change(d, id, upd, (p) => !['draft', 'failed', 'cancelled'].includes(p.status) && p.metadata?.onay === upd.metadata.onay));
    const notify = post.metadata?.kaynak === 'marketing' ? await tell(d, 'onay', post, { scheduledFor: approval.scheduledFor, platforms: approval.platforms }) : null;
    return ok({ post: summarize(r.post), warnings: r.warnings, notify });
  }
  if (body.action === 'request_changes') {
    if (post.status !== 'draft') throw new Fail(409, 'Yalnız taslak için düzeltme istenir');
    const upd = changesBody(post, reason, d.now());
    // Bu isteğin notu ve zamanı işlenmiş olmalı: gönderide önceki bir düzeltme isteği de durabilir
    const r = await audited(d, 'request_changes', id, reason, null,
      async () => {
        if (!kendi(post)) return change(d, id, upd, (p) => p.metadata?.durum === 'duzeltme' && p.metadata?.duzeltme === upd.metadata.duzeltme);
        await bufferTemizle(d, post);
        return { post: await yaz(d, post, { status: 'draft', metadata: { ...upd.metadata, gonderiler: {} } }) };
      });
    const notify = post.metadata?.kaynak === 'marketing' ? await tell(d, 'duzeltme', post, { note: reason }) : null;
    return ok({ post: summarize(r.post), notify });
  }
  // delete
  if (post.status === 'planning') throw new Fail(409, 'Gönderi şu an planlanıyor; birkaç dakika sonra dene');
  if (post.status === 'published' || post.status === 'partial') throw new Fail(409, 'Yayındaki gönderi buradan silinmez; platformun kendisinden kaldır');
  await audited(d, 'delete', id, reason, { status: post.status, paket: post.metadata?.paket ?? null }, async () => {
    if (kendi(post)) { await bufferTemizle(d, post); return kayitSil(d, post); }
    return z(d, 'DELETE', `/v1/posts/${id}`);
  });
  const notify = post.metadata?.kaynak === 'marketing' ? await tell(d, 'silindi', post, { note: reason }) : null;
  return ok({ deleted: id, notify });
}

export async function handle(auth: string, body: Any, d: Deps): Promise<Out> {
  try {
    const token = /^Bearer\s+(\S+)$/i.exec(auth.trim())?.[1];
    if (!token) return { status: 401, body: { error: 'Oturum yok' } };
    if (!body || typeof body !== 'object') return { status: 400, body: { error: 'Gövde JSON olmalı' } };
    if (peekIssuer(token) === GITHUB_ISSUER) {
      let claims;
      try { claims = await verifyGithub(token, await d.githubKeys(), d.repo, d.now().getTime()); } catch (e) { throw new Fail(403, (e as Error).message); }
      if (!['upload', 'submit', 'status'].includes(body.action)) throw new Fail(403, 'Marketing bu işlemi yapamaz');
      return await marketing(body, d, `${claims.repository}@${String(claims.sha ?? '').slice(0, 7)}`);
    }
    if (['upload', 'submit', 'status'].includes(body.action)) throw new Fail(403, 'Bu işlem yalnız Marketing iş akışından');
    try {
      return await panel(body, d);
    } catch (e) {
      if (e instanceof Fail) throw e;
      const m = (e as Error).message ?? '';
      // admin_social_check hataları (Yetkisiz, iki adımlı doğrulama, rol, gerekçe)
      throw new Fail(/Yetki|İki adımlı|rolün|42501/.test(m) ? 403 : 400, m);
    }
  } catch (e) {
    if (e instanceof Fail) return { status: e.status, body: { error: e.message, ...e.extra } };
    return { status: 500, body: { error: (e as Error).message ?? 'Sunucu hatası' } };
  }
}

// =============================================================================================
// 3. Deno sunucusu
// =============================================================================================
const headers = {
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const reply = (body: unknown, status = 200) => Response.json(body, { status, headers });

let jwks: { at: number; keys: Jwk[] } | null = null;
async function githubKeys(): Promise<Jwk[]> {
  if (jwks && Date.now() - jwks.at < 10 * 60_000) return jwks.keys;
  const r = await fetch('https://token.actions.githubusercontent.com/.well-known/jwks');
  if (!r.ok) throw new Error('GitHub anahtarları alınamadı');
  jwks = { at: Date.now(), keys: (await r.json()).keys ?? [] };
  return jwks.keys;
}

// Geri bildirim PR'ına yorum + paylaşım iş akışını çalıştır (durum.json tazelensin). Anahtar: ince yetkili GitHub anahtarı,
// yalnız marketing deposu; Pull requests: yazma, Actions: yazma (sozlesme/paylasim.md "Geri bildirim").
export function notifyGithub(token: string, repo: string) {
  const h = { Authorization: `Bearer ${token}`, Accept: 'application/vnd.github+json', 'X-GitHub-Api-Version': '2022-11-28', 'User-Agent': 'pofi-social' };
  return async (_kind: FeedbackKind, text: string) => {
    const owner = repo.split('/')[0];
    const list = await fetch(`https://api.github.com/repos/${repo}/pulls?state=open&head=${owner}:${FEEDBACK_BRANCH}`, { headers: h });
    if (!list.ok) throw new Error(`GitHub ${list.status} (anahtar ya da yetki)`);
    const n = (await list.json())[0]?.number;
    if (!n) throw new Error(`marketing deposunda açık geri bildirim PR'ı yok (${FEEDBACK_BRANCH})`);
    const c = await fetch(`https://api.github.com/repos/${repo}/issues/${n}/comments`, { method: 'POST', headers: h, body: JSON.stringify({ body: text }) });
    if (!c.ok) throw new Error(`Yorum yazılamadı (GitHub ${c.status})`);
    const w = await fetch(`https://api.github.com/repos/${repo}/actions/workflows/paylasim.yml/dispatches`, {
      method: 'POST', headers: h, body: JSON.stringify({ ref: 'main' }),
    }).catch(() => null);
    if (!w?.ok) throw new Error(`Yorum yazıldı, durum dosyası tazelenemedi (GitHub ${w?.status ?? 'yanıt yok'})`);
  };
}

// CORS-BAŞ (aynı blok sekiz işlevde; supabase/functions/cors.test.ts karşılaştırır, birini değiştirirsen hepsini değiştir)
// CORS (ISO/IEC 27001 Ek A 8.26, 11 Aralık 2026): tarayıcıda yanıtı yalnız kendi adreslerimiz okuyabilir. Origin göndermeyen
// çağrılar (iOS uygulamaları, sunucular, GitHub, zamanlanmış işler) etkilenmez; yetki yine işlevin içinde denetlenir.
// Ek adres gerekirse secret CORS_EXTRA_ORIGINS (virgülle ayrılmış https:// kökleri). Yönetim paneli: ADMIN_PANEL_URL'nin kökü.
// Alan adı 28 Aralık 2026'da leikki.com.tr oldu; önceki alan adı da çalıştığı sürece listede kalır.
const UZMAN_ORIGINS = ['https://uzman.leikki.com.tr', 'https://uzman.moyoapp.com.tr'];
const SITE_ORIGINS = ['leikki.com.tr', 'moyoapp.com.tr'].flatMap((d) =>
  [`https://${d}`, `https://www.${d}`, `https://ebeveyn.${d}`, `https://uzman.${d}`]).concat('https://mercek.moyoapp.com.tr');
const PANEL_ORIGINS = ['https://admin-panel.amy60946.workers.dev'];
export function corsAllowList(kinds: string[], env: (k: string) => string): string[] {
  const out: string[] = [];
  if (kinds.includes('site')) out.push(...SITE_ORIGINS);
  if (kinds.includes('uzman')) out.push(...UZMAN_ORIGINS);
  const extra = (env('CORS_EXTRA_ORIGINS') ?? '').split(',');
  if (kinds.includes('panel')) { out.push(...PANEL_ORIGINS); extra.push(env('ADMIN_PANEL_URL') ?? ''); }
  for (const s of extra) {
    try { const u = new URL(s.trim()); if (u.protocol === 'https:') out.push(u.origin); } catch { /* boş ya da geçersiz */ }
  }
  return out;
}
export async function withCors(req: Request, res: Response | Promise<Response>, allow: string[]): Promise<Response> {
  const r = await res;
  const out = new Response(r.body, r);
  out.headers.delete('Access-Control-Allow-Origin');
  const o = req.headers.get('origin');
  if (o && allow.includes(o)) out.headers.set('Access-Control-Allow-Origin', o);
  if (!/\borigin\b/i.test(out.headers.get('Vary') ?? '')) out.headers.append('Vary', 'Origin');
  return out;
}
// CORS-SON

export function bufferApi(key: string): BufferApi {
  const send = async (url: string, payload: unknown, extra: Record<string, string>, ms: number) => {
    const r = await fetch(url, { method: 'POST', headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json', ...extra },
                                 body: JSON.stringify(payload), signal: AbortSignal.timeout(ms) });
    const text = await r.text();
    try { return { status: r.status, data: text ? JSON.parse(text) : {} }; }
    catch { return { status: r.ok ? 502 : r.status, data: { error: 'okunamayan yanıt' } }; }
  };
  return {
    gql: (query, variables) => send('https://api.buffer.com', { query, variables: variables ?? {} }, {}, 20_000),
    upload: (url, filename, organizationId) => send('https://uploads.buffer.com/uploads/url', { url, metadata: { filename, organizationId } }, { Prefer: 'wait=40' }, 50_000),
    sleep: (ms) => new Promise((ok) => setTimeout(ok, ms)),
  };
}

// social_posts yalnız sunucu anahtarıyla okunur ve yazılır (satır düzeyi güvenlik açık, kural yok)
export function kayitlar(db: Any): Kayitlar {
  const T = 'social_posts', K = 'id, rev, status, post, created_at';
  const ac = (r: Any) => r && { ...r.post, _id: r.id, _rev: r.rev, status: r.status, createdAt: r.created_at };
  const al = async (q: Any) => { const { data, error } = await q; if (error) throw new Fail(502, `Paylaşım kaydı okunamadı ya da yazılamadı: ${error.message}`); return data; };
  const get = async (id: string) => ac(await al(db.from(T).select(K).eq('id', id).maybeSingle()));
  return {
    get,
    list: async () => ((await al(db.from(T).select(K).order('created_at', { ascending: false }).limit(KAYIT_SINIRI))) ?? []).map(ac),
    add: async (id, post) => { await al(db.from(T).upsert({ id, post }, { onConflict: 'id', ignoreDuplicates: true })); return get(id); },
    put: async (old, next) => {
      const { _id, _rev, status, createdAt: _c, ...post } = { ...old, ...next };
      return ac(await al(db.from(T).update({ status, post, rev: _rev + 1 }).eq('id', _id).eq('rev', _rev).select(K).maybeSingle()));
    },
    del: async (old) => ((await al(db.from(T).delete().eq('id', old._id).eq('rev', old._rev).select('id'))) ?? []).length === 1,
  };
}
// Kova herkese açık okunur (Buffer dosyayı bağlantıdan alır), adlar tahmin edilemez; yükleme yalnız tek kullanımlık bağlantıyla
export function dosyalar(db: Any): Dosyalar {
  const k = () => db.storage.from('social-media');
  const al = (r: Any) => { if (r.error) throw new Fail(502, `Dosya alanı: ${r.error.message}`); return r.data; };
  const url = (ad: string) => k().getPublicUrl(ad).data.publicUrl as string;
  return {
    url,
    yer: async (ad) => ({ uploadUrl: al(await k().createSignedUploadUrl(ad)).signedUrl, publicUrl: url(ad) }),
    list: async () => (al(await k().list('', { limit: 1000, sortBy: { column: 'created_at', order: 'asc' } })) as Any[]).filter((f) => f.id && f.created_at).map((f) => ({ ad: f.name, at: f.created_at })),
    del: async (adlar) => { al(await k().remove(adlar)); },
  };
}

if (typeof Deno !== 'undefined') {
  const serveRaw = async (req: Request): Promise<Response> => {
    if (req.method === 'OPTIONS') return new Response(null, { headers });
    if (req.method !== 'POST') return reply({ error: 'method' }, 405);
    const env = (k: string) => Deno!.env.get(k) ?? '';
    const key = env('ZERNIO_API_KEY');
    if (!key) return reply({ error: 'Paylaşım servisi bağlı değil (ZERNIO_API_KEY eksik)' }, 503);
    const auth = req.headers.get('Authorization') ?? '';
    const body = await req.json().catch(() => null);
    const { createClient } = await import('jsr:@supabase/supabase-js@2');
    const me = createClient(env('SUPABASE_URL'), env('SUPABASE_ANON_KEY'), {
      auth: { persistSession: false, autoRefreshToken: false }, global: { headers: { Authorization: auth } },
    });
    const sunucu = env('BUFFER_API_KEY') ? createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } }) : undefined;
    const deps: Deps = {
      zernio: async (method, path, payload, extra) => {
        const r = await fetch(`https://zernio.com/api${path}`, {
          method,
          headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json', ...(extra ?? {}) },
          body: payload === undefined ? undefined : JSON.stringify(payload),
        });
        const text = await r.text();
        try { return { status: r.status, data: text ? JSON.parse(text) : {} }; }
        catch { return { status: r.ok ? 502 : r.status, data: { error: 'okunamayan yanıt' } }; }   // hata sayfası başarı sayılmaz
      },
      buffer: env('BUFFER_API_KEY') ? bufferApi(env('BUFFER_API_KEY')) : undefined,
      kayit: sunucu && kayitlar(sunucu),
      dosya: sunucu && dosyalar(sunucu),
      checkAdmin: async (action, ref = null, reason = null, after = null, dry = true) => {
        const { data, error } = await me.rpc('admin_social_check', { p_action: action, p_ref: ref, p_reason: reason, p_after: after, p_dry: dry });
        if (error) throw new Error(error.message);
        return String(data);
      },
      githubKeys,
      repo: env('SOCIAL_REPO') || 'amy60946/marketing',
      now: () => new Date(),
      notify: env('MARKETING_GITHUB_TOKEN') ? notifyGithub(env('MARKETING_GITHUB_TOKEN'), env('SOCIAL_REPO') || 'amy60946/marketing') : undefined,
    };
    const out = await handle(auth, body, deps);
    return reply(out.body, out.status);
  };
  Deno.serve((req) => withCors(req, serveRaw(req), corsAllowList(['panel'], (k) => Deno!.env.get(k) ?? '')));
}
