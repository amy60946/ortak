// node --experimental-strip-types --test supabase/functions/calendar-import/ics_test.ts   (Deno: deno test)
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { allowedUrl, expand } from './index.ts';

const cal = (body: string) => `BEGIN:VCALENDAR\r\nVERSION:2.0\r\n${body}END:VCALENDAR\r\n`;
const from = Date.parse('2026-11-01T00:00:00Z'), to = Date.parse('2026-12-31T00:00:00Z');

test('tek etkinlik, TZID İstanbul', () => {
  const o = expand(cal('BEGIN:VEVENT\r\nUID:a\r\nDTSTART;TZID=Europe/Istanbul:20261111T150000\r\nDTEND;TZID=Europe/Istanbul:20261111T154500\r\nSUMMARY:Nazlı\\, seans\r\nEND:VEVENT\r\n'), from, to);
  assert.equal(o.length, 1);
  assert.equal(o[0].start, '2026-11-11T12:00:00.000Z');
  assert.equal(o[0].end, '2026-11-11T12:45:00.000Z');
  assert.equal(o[0].summary, 'Nazlı, seans');
});

test('haftalık tekrar, sayıyla, bir örnek hariç ve biri taşınmış', () => {
  const o = expand(cal(
    'BEGIN:VEVENT\r\nUID:w\r\nDTSTART:20261104T120000Z\r\nDURATION:PT45M\r\nRRULE:FREQ=WEEKLY;COUNT=5\r\nEXDATE:20261111T120000Z\r\nSUMMARY:Ege\r\nEND:VEVENT\r\n' +
    'BEGIN:VEVENT\r\nUID:w\r\nRECURRENCE-ID:20261118T120000Z\r\nDTSTART:20261118T140000Z\r\nDTEND:20261118T144500Z\r\nSUMMARY:Ege (taşındı)\r\nEND:VEVENT\r\n'), from, to);
  assert.deepEqual(o.map((x) => x.start.slice(0, 16)), ['2026-11-04T12:00', '2026-11-18T14:00', '2026-11-25T12:00', '2026-12-02T12:00']);
  assert.equal(o[1].summary, 'Ege (taşındı)');
});

test('haftada iki gün, UNTIL ile', () => {
  const o = expand(cal('BEGIN:VEVENT\r\nUID:b\r\nDTSTART;TZID=Europe/Istanbul:20261102T100000\r\nDTEND;TZID=Europe/Istanbul:20261102T110000\r\nRRULE:FREQ=WEEKLY;BYDAY=MO,TH;UNTIL=20261113T235959Z\r\nEND:VEVENT\r\n'), from, to);
  assert.deepEqual(o.map((x) => x.start.slice(0, 16)), ['2026-11-02T07:00', '2026-11-05T07:00', '2026-11-09T07:00', '2026-11-12T07:00']);
});

test('tüm gün, iptal ve pencere dışı atlanır; alarm bloğu karışmaz', () => {
  const o = expand(cal(
    'BEGIN:VEVENT\r\nUID:c\r\nDTSTART;VALUE=DATE:20261110\r\nSUMMARY:Tatil\r\nEND:VEVENT\r\n' +
    'BEGIN:VEVENT\r\nUID:d\r\nDTSTART:20261110T090000Z\r\nDTEND:20261110T100000Z\r\nSTATUS:CANCELLED\r\nEND:VEVENT\r\n' +
    'BEGIN:VEVENT\r\nUID:e\r\nDTSTART:20250110T090000Z\r\nDTEND:20250110T100000Z\r\nEND:VEVENT\r\n' +
    'BEGIN:VEVENT\r\nUID:f\r\nDTSTART:20261120T090000Z\r\nDTEND:20261120T100000Z\r\nBEGIN:VALARM\r\nTRIGGER:-PT15M\r\nDESCRIPTION:x\r\nEND:VALARM\r\nSUMMARY:Toplantı\r\nEND:VEVENT\r\n'), from, to);
  assert.deepEqual(o.map((x) => x.uid), ['f']);
  assert.equal(o[0].summary, 'Toplantı');
});

test('katlanmış satır ve günlük tekrar yaz saatli bölgede duvar saatini korur', () => {
  const o = expand(cal('BEGIN:VEVENT\r\nUID:g\r\nDTSTART;TZID=Europe/Berlin:20261023T090000\r\nDTEND;TZID=Europe/Berlin:20261023T093000\r\nRRULE:FREQ=DAILY;COUNT=12\r\nSUMMARY:Uzun bir\r\n  başlık\r\nEND:VEVENT\r\n'), from, to);
  assert.equal(o[0].summary, 'Uzun bir başlık');
  assert.equal(o[0].start, '2026-11-01T08:00:00.000Z');   // 1 Kasım: Berlin kış saati (UTC+1)
  assert.equal(o.length, 3);
});

test('izinli adresler', () => {
  assert.ok(allowedUrl('https://calendar.google.com/calendar/ical/x/private-abc/basic.ics'));
  assert.ok(allowedUrl('https://p52-caldav.icloud.com/published/2/abc'));
  assert.ok(!allowedUrl('http://calendar.google.com/x'));
  assert.ok(!allowedUrl('https://calendar.google.com.evil.io/x'));
  assert.ok(!allowedUrl('https://169.254.169.254/latest'));
});

const seri = (dt: string, rule: string, uid = 'z', ek = '') => `BEGIN:VEVENT\r\nUID:${uid}\r\nDTSTART${dt}\r\nDURATION:PT30M\r\nRRULE:${rule}\r\n${ek}END:VEVENT\r\n`;
const say = (body: string) => expand(cal(body), from, to);

test('yıllardır süren seri dönemde görünür (eskiden 8, 11 ve 20 yıl sonra sessizce kayboluyordu)', () => {
  assert.equal(say(seri(':19900101T090000Z', 'FREQ=DAILY')).length, 60);
  assert.equal(say(seri(':19900101T090000Z', 'FREQ=WEEKLY')).length, 9);   // 1 Ocak 1990 pazartesi: 2 Kasım … 28 Aralık
  assert.deepEqual(say(seri(':19900115T090000Z', 'FREQ=MONTHLY')).map((x) => x.start.slice(0, 10)), ['2026-11-15', '2026-12-15']);
  assert.deepEqual(say(seri(':19901120T090000Z', 'FREQ=YEARLY')).map((x) => x.start.slice(0, 10)), ['2026-11-20']);
});

test('sayılı seri: atlanan örnekler de sayılır', () => {
  // 1 Ekim 2026'dan 40 gün: son gün 9 Kasım
  assert.equal(say(seri(':20261001T090000Z', 'FREQ=DAILY;COUNT=40')).at(-1)?.start.slice(0, 10), '2026-11-09');
  // çarşamba başlar, haftada pzt+çar+cum; ilk haftada pazartesi yok: 2+3×… = 100. örnek
  const hepsi = expand(cal(seri(':20260401T090000Z', 'FREQ=WEEKLY;BYDAY=MO,WE,FR;COUNT=100')), Date.parse('2026-04-01T00:00:00Z'), to);
  assert.equal(hepsi.length, 100);
  assert.deepEqual(say(seri(':20260401T090000Z', 'FREQ=WEEKLY;BYDAY=MO,WE,FR;COUNT=100')), hepsi.filter((x) => x.end > new Date(from).toISOString()));
  assert.equal(say(seri(':20200115T090000Z', 'FREQ=MONTHLY;COUNT=83')).length, 1);   // 83. örnek 15 Kasım 2026
});

test('hafta içi her gün (DAILY + BYDAY) hafta sonunu göstermez', () => {
  const g = say(seri(':20261102T090000Z', 'FREQ=DAILY;BYDAY=MO,TU,WE,TH,FR')).map((x) => new Date(x.start).getUTCDay());
  assert.ok(g.length > 40 && g.every((d) => d >= 1 && d <= 5));
});

test('çok büyük ya da bozuk takvim işlevi oyalamaz', () => {
  const t0 = Date.now();
  for (const kural of ['FREQ=DAILY', 'FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR,SA,SU', 'FREQ=MONTHLY;COUNT=99999999', 'FREQ=YEARLY;BYMONTHDAY=30', 'FREQ=DAILY;INTERVAL=1000000000', 'FREQ=DAILY;INTERVAL=0'])
    try { assert.ok(say(Array.from({ length: 1500 }, (_, i) => seri(':19700101T090000Z', kural, 'u' + i)).join('')).length <= 1000); }
    catch (e) { assert.match(String(e), /too_many_(repeats|events)/); }   // yarım liste yerine açık hata
  assert.ok(Date.now() - t0 < 20000, `süre ${Date.now() - t0} ms`);
});
