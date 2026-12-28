// calendar-import: uzmanın dış takvimini (Google, Apple, Outlook gizli iCal adresi) okur, önümüzdeki 60 gün ve geçen 14 günün
// etkinliklerini clinic_external_events'e yazar. ClinicApp Takvim'de bunlar gri "dış takvim" blokları olarak görünür; uzman
// isterse seansa çevirir (`clinic_external_event_mark`). POST, oturumla (Authorization: Bearer <uzman oturumu>).
// "Verify JWT" KAPALI yayınlanır (diğer işlevlerimiz gibi); oturum işlevin içinde doğrulanır. Adres yalnız izinli
// takvim sunucularına gider (SSRF yok), yönlendirme izlenmez, en çok 2 MB, 10 sn. Takvim adresi gizlidir; günlüğe yazılmaz.

// ---------------------------------------------------------------------
// Okuyucu (tek dosyada, panelden yapıştırarak yayınlanabilsin diye)
// ---------------------------------------------------------------------
// Küçük iCalendar (RFC 5545) okuyucu: VEVENT'leri bir zaman penceresinde tekil etkinliklere açar.
// Desteklenen: DTSTART/DTEND/DURATION (UTC "Z", TZID'li ya da yerel), RRULE FREQ=DAILY|WEEKLY|MONTHLY + INTERVAL, COUNT,
// UNTIL, BYDAY (haftalık; aylıkta "2TU", "-1FR"), EXDATE, RECURRENCE-ID (tekil değişiklik), STATUS:CANCELLED (atlanır). Tüm gün etkinlikleri
// (VALUE=DATE) seans olmadığından atlanır. Saat dilimi tanımsızsa Europe/Istanbul kabul edilir.

export type Occ = { uid: string; start: string; end: string; summary: string };

type Prop = { name: string; params: Record<string, string>; value: string };

const unfold = (text: string) => text.replace(/\r\n[ \t]/g, '').replace(/\n[ \t]/g, '').split(/\r?\n/);

function parseLine(line: string): Prop | null {
  const i = line.indexOf(':');
  if (i < 0) return null;
  const head = line.slice(0, i), value = line.slice(i + 1);
  const [name, ...ps] = head.split(';');
  const params: Record<string, string> = {};
  for (const p of ps) { const j = p.indexOf('='); if (j > 0) params[p.slice(0, j).toUpperCase()] = p.slice(j + 1).replace(/^"|"$/g, ''); }
  return { name: name.toUpperCase(), params, value };
}

const unesc = (s: string) => s.replace(/\\n/gi, ' ').replace(/\\([,;\\])/g, '$1').trim();

// Outlook / Exchange, TZID'de Windows adlarını yazar ("Turkey Standard Time"); Intl bunları tanımaz ve hata verir.
// Sık görülenler IANA adına çevrilir, tanınmayan her ad Europe/Istanbul sayılır (tek takvim satırı bütün aktarımı durdurmasın).
const WINDOWS_TZ: Record<string, string> = {
  'turkey standard time': 'Europe/Istanbul', 'gtb standard time': 'Europe/Athens', 'utc': 'UTC', 'gmt standard time': 'Europe/London',
  'greenwich standard time': 'Atlantic/Reykjavik', 'w. europe standard time': 'Europe/Berlin', 'romance standard time': 'Europe/Paris',
  'central europe standard time': 'Europe/Budapest', 'central european standard time': 'Europe/Warsaw', 'fle standard time': 'Europe/Kiev',
  'e. europe standard time': 'Europe/Chisinau', 'russian standard time': 'Europe/Moscow', 'azerbaijan standard time': 'Asia/Baku',
  'arabian standard time': 'Asia/Dubai', 'arab standard time': 'Asia/Riyadh', 'middle east standard time': 'Asia/Beirut',
  'eastern standard time': 'America/New_York', 'central standard time': 'America/Chicago', 'mountain standard time': 'America/Denver',
  'pacific standard time': 'America/Los_Angeles',
};
// Biçimleyici kurmak pahalıdır (tekrarlı etkinlikte binlerce kez çağrılır): dilim başına bir kez
const formatters = new Map<string, Intl.DateTimeFormat>();
function wallClock(ms: number, tz: string) {
  let f = formatters.get(tz);
  if (!f) {
    f = new Intl.DateTimeFormat('en-US', { timeZone: tz, hourCycle: 'h23', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit' });
    formatters.set(tz, f);
  }
  const p = Object.fromEntries(f.formatToParts(new Date(ms)).map((x) => [x.type, x.value]));
  return { y: +p.year, mo: +p.month, d: +p.day, h: +p.hour % 24, mi: +p.minute, s: +p.second };
}
export function normalizeTz(tz: string | undefined): string {
  const name = (tz ?? '').trim();
  const known = WINDOWS_TZ[name.toLowerCase()];
  if (known) return known;
  if (!name) return 'Europe/Istanbul';
  if (formatters.has(name)) return name;
  try { new Intl.DateTimeFormat('en-US', { timeZone: name }); return name; } catch { return 'Europe/Istanbul'; }
}

// Bir saat dilimindeki duvar saatini UTC milisaniyeye çevirir (Intl ile; iki adım yaz saati düzeltmesi).
// `tz` normalizeTz'den geçmiş olmalıdır.
function zoned(y: number, mo: number, d: number, h: number, mi: number, s: number, tz: string): number {
  const guess = Date.UTC(y, mo - 1, d, h, mi, s);
  const off = (t: number) => {
    const p = wallClock(t, tz);
    return Date.UTC(p.y, p.mo - 1, p.d, p.h, p.mi, p.s) - t;
  };
  let t = guess - off(guess);
  t = guess - off(t);
  return t;
}

// DTSTART gibi bir değeri UTC milisaniyeye çevirir; tüm gün ise null
function toMs(p: Prop, fallbackTz: string): number | null {
  if (p.params.VALUE === 'DATE' || /^\d{8}$/.test(p.value)) return null;
  const m = /^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z?)$/.exec(p.value.trim());
  if (!m) return null;
  const [, y, mo, d, h, mi, s, z] = m;
  if (z) return Date.UTC(+y, +mo - 1, +d, +h, +mi, +s);
  return zoned(+y, +mo, +d, +h, +mi, +s, normalizeTz(p.params.TZID || fallbackTz));
}

function durMs(v: string): number {
  const m = /^([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$/.exec(v.trim());
  if (!m) return 0;
  const [, sign, w, d, h, mi, s] = m;
  const ms = (((+(w || 0) * 7 + +(d || 0)) * 24 + +(h || 0)) * 60 + +(mi || 0)) * 60000 + +(s || 0) * 1000;
  return sign === '-' ? -ms : ms;
}

const DAYS: Record<string, number> = { SU: 0, MO: 1, TU: 2, WE: 3, TH: 4, FR: 5, SA: 6 };

// Yerel duvar saatini koruyarak gün ekler (yaz saati değişse de 15:00 15:00 kalır)
function addDaysLocal(ms: number, days: number, tz: string): number {
  const p = wallClock(ms, tz);
  const base = new Date(Date.UTC(p.y, p.mo - 1, p.d + days));
  return zoned(base.getUTCFullYear(), base.getUTCMonth() + 1, base.getUTCDate(), p.h, p.mi, p.s, tz);
}
function weekdayLocal(ms: number, tz: string): number {
  const p = wallClock(ms, tz);
  return new Date(Date.UTC(p.y, p.mo - 1, p.d)).getUTCDay();
}

type Raw = { uid: string; summary: string; start: number; dur: number; tz: string; rrule?: Record<string, string>; exdates: Set<number>;
             recurrenceId?: number; cancelled: boolean };

const DAY = 24 * 3600e3, MAX_STEPS = 50000;
export function expand(text: string, fromMs: number, toMs_: number, fallbackTz = 'Europe/Istanbul', limit = 1000): Occ[] {
  const lines = unfold(text);
  const raws: Raw[] = [];
  let cur: Raw | null = null, depth = 0;
  for (const line of lines) {
    if (/^BEGIN:VEVENT/i.test(line)) { cur = { uid: '', summary: '', start: NaN, dur: 0, tz: fallbackTz, exdates: new Set(), cancelled: false }; depth = 1; continue; }
    if (!cur) continue;
    if (/^BEGIN:/i.test(line)) { depth++; continue; }            // VALARM gibi iç bloklar
    if (/^END:VEVENT/i.test(line)) { if (depth === 1) { if (cur.uid && !Number.isNaN(cur.start)) raws.push(cur); cur = null; } continue; }
    if (/^END:/i.test(line)) { depth--; continue; }
    if (depth !== 1) continue;
    const p = parseLine(line);
    if (!p) continue;
    if (p.name === 'UID') cur.uid = p.value.trim();
    else if (p.name === 'SUMMARY') cur.summary = unesc(p.value).slice(0, 200);
    else if (p.name === 'STATUS') cur.cancelled = p.value.trim().toUpperCase() === 'CANCELLED';
    else if (p.name === 'DTSTART') { const v = toMs(p, fallbackTz); cur.start = v === null ? NaN : v; if (p.params.TZID) cur.tz = normalizeTz(p.params.TZID); else if (/Z$/i.test(p.value.trim())) cur.tz = 'UTC'; }
    else if (p.name === 'DTEND') { const v = toMs(p, fallbackTz); if (v !== null && !Number.isNaN(cur.start)) cur.dur = v - cur.start; else if (v !== null) (cur as Raw & { endMs?: number }).endMs = v; }
    else if (p.name === 'DURATION') cur.dur = durMs(p.value);
    else if (p.name === 'RRULE') cur.rrule = Object.fromEntries(p.value.split(';').map((kv) => { const [k, v] = kv.split('='); return [k.toUpperCase(), v ?? '']; }));
    else if (p.name === 'EXDATE') for (const v of p.value.split(',')) { const t = toMs({ ...p, value: v }, fallbackTz); if (t !== null) cur.exdates.add(t); }
    else if (p.name === 'RECURRENCE-ID') { const t = toMs(p, fallbackTz); if (t !== null) cur.recurrenceId = t; }
  }
  for (const r of raws) {
    const e = (r as Raw & { endMs?: number }).endMs;
    if (e !== undefined && r.dur === 0) r.dur = e - r.start;
    if (r.dur <= 0) r.dur = 60 * 60000;
  }
  // tekil değişiklikler (RECURRENCE-ID) ana serinin o örneğinin yerine geçer
  const overrides = new Map<string, Raw>();
  for (const r of raws) if (r.recurrenceId !== undefined) overrides.set(`${r.uid}|${r.recurrenceId}`, r);
  // Aynı kimlik ve saatle iki kez gelen etkinlik tektir (sonraki geçerli); yoksa kayıt bütünüyle reddedilir. Kimlik veritabanındaki
  // gibi 300 karakterde kesilir (emoji tek karakter), sınır da tekrarlar düşüldükten sonra sayılır
  const out = new Map<string, Occ>();
  let full = false;
  const push = (r: Raw, start: number) => {
    if (r.cancelled || start + r.dur <= fromMs || start >= toMs_) return;
    const at = new Date(start).toISOString(), key = `${[...r.uid].slice(0, 300).join('')}|${at}`;
    if (out.size >= limit && !out.has(key)) { full = true; return; }
    out.set(key, { uid: r.uid, start: at, end: new Date(start + r.dur).toISOString(), summary: r.summary });
  };
  // Eski ya da çok sayıda seri işlevi oyalamasın: her seri doğrudan istenen döneme atlanarak açılır, toplam adım da sınırlıdır
  let steps = 0;
  for (const r of raws) {
    if (full || steps > MAX_STEPS) break;
    if (r.recurrenceId !== undefined) { push(r, r.start); continue; }
    if (!r.rrule) { push(r, r.start); continue; }
    let freq = (r.rrule.FREQ || '').toUpperCase();
    let interval = Math.min(10000, Math.max(1, parseInt(r.rrule.INTERVAL || '1', 10) || 1));
    const count = r.rrule.COUNT ? parseInt(r.rrule.COUNT, 10) : Infinity;
    const untilP = r.rrule.UNTIL ? toMs({ name: 'UNTIL', params: {}, value: r.rrule.UNTIL.length === 8 ? r.rrule.UNTIL + 'T235959Z' : r.rrule.UNTIL }, r.tz) : null;
    const until = untilP ?? Infinity;
    const byday = (r.rrule.BYDAY || '').split(',').map((x) => DAYS[x.replace(/^[+-]?\d+/, '').toUpperCase()]).filter((x, i, a) => x !== undefined && a.indexOf(x) === i);
    if (freq === 'DAILY' && byday.length && interval === 1) freq = 'WEEKLY';   // "hafta içi her gün" (FREQ=DAILY;BYDAY=MO,TU,WE,TH,FR)
    const months = (r.rrule.BYMONTH || '').split(',').map(Number).filter((m) => m >= 1 && m <= 12);
    const years = freq === 'YEARLY' && months.length ? interval : 0;   // "her yıl ocak ve temmuzda": aylar tek tek gezilir, yalnız seçilenler sayılır
    if (freq === 'YEARLY') { freq = 'MONTHLY'; interval = years ? 1 : interval * 12; }
    const wait = fromMs - r.dur - r.start;   // dönemin başına kalan süre; öncesindeki örnekler yalnız sayılır
    let n = 0;
    const emit = (t: number) => {
      if (t > until || n >= count || full || ++steps > MAX_STEPS) return false;
      n++;
      if (!r.exdates.has(t)) { const ov = overrides.get(`${r.uid}|${t}`); if (!ov) push(r, t); }
      return true;
    };
    const hardStop = toMs_ + 24 * 3600e3;
    if (freq === 'DAILY') {
      // "İki günde bir, yalnız pazartesi" (INTERVAL=2;BYDAY=MO): gün uymayan adım atlanır ve sayılmaz; sayılı seride baştan sayılır
      let i = byday.length && count !== Infinity ? 0 : Math.max(0, Math.floor(wait / (interval * DAY)) - 1);
      n = i;
      for (let t = addDaysLocal(r.start, interval * i, r.tz); t < hardStop; t = addDaysLocal(r.start, interval * ++i, r.tz)) {
        if (byday.length && !byday.includes(weekdayLocal(t, r.tz))) { if (t > until || ++steps > MAX_STEPS) break; continue; }
        if (!emit(t)) break;
      }
    } else if (freq === 'WEEKLY') {
      const days = byday.length ? byday : [weekdayLocal(r.start, r.tz)];
      const startDow = weekdayLocal(r.start, r.tz);
      let stop = false;
      const skip = Math.max(0, Math.floor(wait / (7 * interval * DAY)) - 1);
      if (skip) n = skip * days.length - days.filter((d) => (d + 6) % 7 < (startDow + 6) % 7).length;   // ilk haftada başlangıçtan önceki günler sayılmaz
      for (let w = skip * interval; !stop; w += interval) {
        const weekStart = addDaysLocal(r.start, w * 7 - ((startDow + 6) % 7), r.tz);   // o haftanın pazartesisi, aynı saat
        if (weekStart > hardStop) break;
        for (const d of [...days].sort((a, b) => ((a + 6) % 7) - ((b + 6) % 7))) {
          const t = addDaysLocal(weekStart, (d + 6) % 7, r.tz);
          if (t < r.start) continue;
          if (!emit(t)) { stop = true; break; }
        }
      }
    } else if (freq === 'MONTHLY') {
      const p = wallClock(r.start, r.tz);
      // "Her ayın ikinci salısı" (BYDAY=2TU) ya da "son cuması" (-1FR); sıra yoksa ayın aynı günü
      const nth = (r.rrule.BYDAY || '').split(',').map((x) => /^([+-]?\d+)([A-Z]{2})$/i.exec(x.trim()))
        .filter((m) => m !== null && DAYS[m[2].toUpperCase()] !== undefined).map((m) => ({ k: parseInt(m![1], 10), dow: DAYS[m![2].toUpperCase()] }));
      let stop = false;
      // Sayılı seride (COUNT) baştan sayılır; ötekiler döneme atlar
      const first = count === Infinity ? Math.max(0, Math.floor(wait / (31 * interval * DAY)) - 1) * interval : 0;
      for (let i = first; !stop; i += interval) {
        const base = new Date(Date.UTC(p.y, p.mo - 1 + i, 1));
        if (!(base.getTime() <= hardStop + DAY) || ++steps > MAX_STEPS) break;
        if (months.length && (!months.includes(base.getUTCMonth() + 1) || (years && (base.getUTCFullYear() - p.y) % years))) continue;
        const dim = new Date(Date.UTC(base.getUTCFullYear(), base.getUTCMonth() + 1, 0)).getUTCDate();
        const firstDow = base.getUTCDay();
        const days = nth.length
          ? [...new Set(nth.map(({ k, dow }) => {
            const head = 1 + ((dow - firstDow + 7) % 7);
            const last = head + 7 * Math.floor((dim - head) / 7);
            return k > 0 ? head + 7 * (k - 1) : last + 7 * (k + 1);
          }))].filter((d) => d >= 1 && d <= dim).sort((a, b) => a - b)   // 4MO ve -1MO aynı gün olabilir
          : p.d <= dim ? [p.d] : [];
        for (const d of days) {
          const t = zoned(base.getUTCFullYear(), base.getUTCMonth() + 1, d, p.h, p.mi, p.s, r.tz);
          if (t < r.start) continue;
          if (t > hardStop || !emit(t)) { stop = true; break; }
        }
      }
    } else {
      push(r, r.start);   // desteklenmeyen tekrar: yalnız ilk örnek
    }
  }
  // yarım liste kaydedilirse listede olmayan etkinlikler silinir: hata verilir, önceki aktarım durur
  if (steps > MAX_STEPS) throw new Error('too_many_repeats');
  if (full) throw new Error('too_many_events');
  return [...out.values()].sort((a, b) => a.start.localeCompare(b.start));
}

// İzinli takvim adresleri (veritabanındaki calendar_url_allowed ile aynı)
export const allowedUrl = (u: string) =>
  /^https:\/\/(calendar\.google\.com|p[0-9]{1,3}-caldav\.icloud\.com|outlook\.office365\.com|outlook\.live\.com)\/\S+$/i.test(u);

// ---------------------------------------------------------------------
// İşlev
// ---------------------------------------------------------------------
const headers = {
  'Access-Control-Allow-Headers': 'authorization, content-type, apikey, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Cache-Control': 'no-store',
};

async function fetchIcs(url: string): Promise<string> {
  const ctl = new AbortController();
  const timer = setTimeout(() => ctl.abort(), 10_000);
  try {
    const res = await fetch(url, { redirect: 'manual', signal: ctl.signal, headers: { Accept: 'text/calendar' } });
    if (res.status >= 300 && res.status < 400) {
      const next = res.headers.get('location') ?? '';
      if (!allowedUrl(next)) throw new Error('redirect_not_allowed');
      const res2 = await fetch(next, { redirect: 'manual', signal: ctl.signal });
      if (!res2.ok) throw new Error(`http_${res2.status}`);
      return await readLimited(res2);
    }
    if (!res.ok) throw new Error(`http_${res.status}`);
    return await readLimited(res);
  } finally {
    clearTimeout(timer);
  }
}
async function readLimited(res: Response): Promise<string> {
  const reader = res.body?.getReader();
  if (!reader) throw new Error('not_ical');   // 204 ya da gövdesiz yanıt: boş takvim sayılırsa kayıtlı etkinlikler silinirdi
  const chunks: Uint8Array[] = [];
  let size = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    size += value.length;
    if (size > 2_000_000) { await reader.cancel(); throw new Error('too_large'); }
    chunks.push(value);
  }
  const all = new Uint8Array(size);
  let o = 0;
  for (const c of chunks) { all.set(c, o); o += c.length; }
  const text = new TextDecoder().decode(all);
  return checkIcs(text);
}
// Yarım gelen takvim okunmaz: eksik etkinlikler silinmiş sanılmasın
export function checkIcs(text: string): string {
  if (!/^\s*\uFEFF?BEGIN:VCALENDAR/im.test(text)) throw new Error('not_ical');
  // Her takvim ve etkinlik kapanmış olmalı: birden çok takvim taşıyan yanıtın sonu kesilmiş olabilir
  const n = (x: string) => (text.match(new RegExp(`^\\s*\\uFEFF?${x}\\s*$`, 'gim')) ?? []).length;
  if (!n('END:VCALENDAR') || n('BEGIN:VCALENDAR') !== n('END:VCALENDAR') || n('BEGIN:VEVENT') !== n('END:VEVENT')) throw new Error('truncated');
  return text;
}
// Uygulama bu metni "Okunamadı (…)" içinde gösterir
const REASONS: Record<string, string> = {
  not_ical: 'takvim dosyası gelmedi', truncated: 'takvim eksik geldi', too_large: 'takvim çok büyük', too_many_repeats: 'çok fazla tekrar var',
  too_many_events: 'dönemde 1.000’den fazla etkinlik var', url_not_allowed: 'adres desteklenmiyor', redirect_not_allowed: 'adres desteklenmiyor', store: 'kaydedilemedi, yeniden denenecek',
};
export function reason(e: unknown): string {
  const m = String((e as Error)?.message ?? '');
  const http = /^http_?\s?(\d{3})$/.exec(m);
  return REASONS[m] ?? (http ? `adres ${http[1]} yanıtı verdi` : 'bağlantı kurulamadı');
}

// Deno'da yayın; Node testleri (ics_test.ts) yalnız okuyucuyu kullanır
declare const Deno: { serve: (h: (r: Request) => Promise<Response>) => void; env: { get: (k: string) => string | undefined } } | undefined;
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

if (typeof Deno !== 'undefined') {
const serveRaw = async (req: Request): Promise<Response> => {
  const env = (k: string) => Deno!.env.get(k) ?? '';
  const { createClient } = await import('jsr:@supabase/supabase-js@2');
  const db = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } });
  if (req.method === 'OPTIONS') return new Response(null, { headers });
  if (req.method !== 'POST') return Response.json({ error: 'method' }, { status: 405, headers });
  const jwt = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
  const { data: who } = await db.auth.getUser(jwt);
  const uid = who?.user?.id;
  if (!uid) return Response.json({ error: 'auth' }, { status: 401, headers });
  const { data: sources, error } = await db.rpc('calendar_import_sources', { p_clinician: uid });
  if (error) return Response.json({ error: 'db' }, { status: 500, headers });
  const from = Date.now() - 14 * 864e5, to = Date.now() + 60 * 864e5;
  let events = 0, failed = 0;
  for (const s of (sources ?? []) as { id: string; url: string }[]) {
    try {
      if (!allowedUrl(s.url)) throw new Error('url_not_allowed');
      const occ = expand(await fetchIcs(s.url), from, to);
      const { data: n, error: bad } = await db.rpc('calendar_import_store', {
        p_source: s.id, p_events: occ, p_from: new Date(from).toISOString(), p_to: new Date(to).toISOString(), p_error: null,
      });
      if (bad) { console.error('calendar_import_store', bad.code); throw new Error('store'); }
      events += (n as number) ?? 0;
    } catch (e) {
      failed++;
      const { error: bad } = await db.rpc('calendar_import_store', {
        p_source: s.id, p_events: [], p_from: new Date(from).toISOString(), p_to: new Date(to).toISOString(),
        p_error: reason(e),
      });
      if (bad) console.error('calendar_import_store (hata kaydı)', bad.code);
    }
  }
  return Response.json({ sources: (sources ?? []).length, events, failed }, { headers });
};
Deno.serve((req) => withCors(req, serveRaw(req), corsAllowList(['uzman'], (k) => Deno!.env.get(k) ?? '')));
}
