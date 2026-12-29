// Dış takvim okuyucusu: saat dilimi adları (Outlook / Windows), tanınmayan dilim, aylık "n'inci gün" tekrarı.
import test from 'node:test';
import assert from 'node:assert/strict';
import { checkIcs, expand, normalizeTz, reason } from './index.ts';

const cal = (...lines: string[]) => ['BEGIN:VCALENDAR', 'BEGIN:VEVENT', 'UID:a', 'SUMMARY:Seans', ...lines, 'END:VEVENT', 'END:VCALENDAR'].join('\r\n');
const from = Date.UTC(2026, 11, 1), to = Date.UTC(2027, 1, 28);
const starts = (ics: string) => expand(ics, from, to).map((x) => x.start);

test('Windows saat dilimi adı tekrarlı etkinlikte hata vermez (Outlook)', () => {
  for (const rule of ['FREQ=DAILY;COUNT=2', 'FREQ=WEEKLY;COUNT=2', 'FREQ=MONTHLY;COUNT=2']) {
    const got = starts(cal('DTSTART;TZID="Turkey Standard Time":20261207T150000', 'DTEND;TZID="Turkey Standard Time":20261207T160000', `RRULE:${rule}`));
    assert.equal(got.length, 2, rule);
    assert.equal(got[0], '2026-12-07T12:00:00.000Z', rule);
  }
});

test('Windows adı doğru dilime çevrilir, tanınmayan ad İstanbul sayılır', () => {
  assert.equal(normalizeTz('W. Europe Standard Time'), 'Europe/Berlin');
  assert.equal(normalizeTz('Europe/London'), 'Europe/London');
  assert.equal(normalizeTz('Ofis Saati'), 'Europe/Istanbul');
  assert.equal(normalizeTz(undefined), 'Europe/Istanbul');
  assert.deepEqual(starts(cal('DTSTART;TZID=W. Europe Standard Time:20261207T150000', 'RRULE:FREQ=DAILY;COUNT=1')), ['2026-12-07T14:00:00.000Z']);
  assert.deepEqual(starts(cal('DTSTART;TZID=Ofis Saati:20261207T150000', 'RRULE:FREQ=DAILY;COUNT=1')), ['2026-12-07T12:00:00.000Z']);
});

test('aylık: ikinci salı ve son cuma', () => {
  assert.deepEqual(starts(cal('DTSTART;TZID=Europe/Istanbul:20261208T100000', 'RRULE:FREQ=MONTHLY;BYDAY=2TU;COUNT=3')),
    ['2026-12-08T07:00:00.000Z', '2027-01-12T07:00:00.000Z', '2027-02-09T07:00:00.000Z']);
  assert.deepEqual(starts(cal('DTSTART;TZID=Europe/Istanbul:20261225T100000', 'RRULE:FREQ=MONTHLY;BYDAY=-1FR;COUNT=3')),
    ['2026-12-25T07:00:00.000Z', '2027-01-29T07:00:00.000Z', '2027-02-26T07:00:00.000Z']);
});

test('aylık: ayın 31\'i olmayan ay atlanır', () => {
  assert.deepEqual(starts(cal('DTSTART;TZID=Europe/Istanbul:20261231T100000', 'RRULE:FREQ=MONTHLY')),
    ['2026-12-31T07:00:00.000Z', '2027-01-31T07:00:00.000Z']);
});

const at = (dt: string, rule: string) => expand(`BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:u\r\nDTSTART${dt}\r\nRRULE:${rule}\r\nEND:VEVENT\r\nEND:VCALENDAR`,
  Date.UTC(2026, 0, 1), Date.UTC(2026, 11, 31)).map((o) => o.start.slice(0, 16));

test('UTC başlangıçlı aylık tekrar UTC gününe göre açılır', () => {
  assert.deepEqual(at(':20260210T223000Z', 'FREQ=MONTHLY;BYDAY=2TU;COUNT=2'), ['2026-02-10T22:30', '2026-03-10T22:30']);
});
test('yılın seçilen ayları (BYMONTH) sayılır, öteki aylar etkinlik üretmez', () => {
  assert.deepEqual(at(':20260115T090000Z', 'FREQ=YEARLY;BYMONTH=1,7;COUNT=2'), ['2026-01-15T09:00', '2026-07-15T09:00']);
  assert.deepEqual(at(':20250115T090000Z', 'FREQ=YEARLY;BYMONTH=1,7;COUNT=2'), []);
  assert.deepEqual(at(':20240115T090000Z', 'FREQ=YEARLY;INTERVAL=2;BYMONTH=3'), ['2026-03-15T09:00']);
  assert.deepEqual(at(':20250115T090000Z', 'FREQ=YEARLY;INTERVAL=2;BYMONTH=3'), []);
});
test('adım sınırı aşılınca yarım liste dönmez, hata verir', () => {
  const seri = (i: number) => `BEGIN:VEVENT\r\nUID:s${i}\r\nDTSTART:20000101T090000Z\r\nRRULE:FREQ=MONTHLY;COUNT=300\r\nEND:VEVENT\r\n`;
  const ics = (k: number) => `BEGIN:VCALENDAR\r\n${Array.from({ length: k }, (_, i) => seri(i)).join('')}BEGIN:VEVENT\r\nUID:tek\r\nDTSTART:20261210T090000Z\r\nEND:VEVENT\r\nEND:VCALENDAR`;
  const ac = (k: number) => expand(ics(k), Date.UTC(2026, 11, 1), Date.UTC(2027, 0, 31)).map((o) => o.uid);
  assert.deepEqual(ac(20), ['tek']);
  assert.throws(() => ac(100), /too_many_repeats/);
});
test('aynı güne düşen iki sıra tek etkinliktir', () => {
  assert.deepEqual(at(':20260223T100000Z', 'FREQ=MONTHLY;BYDAY=4MO,-1MO;COUNT=2'), ['2026-02-23T10:00', '2026-03-23T10:00']);
});

test('günlük tekrar + gün seçimi: aralık birden büyükken yalnız seçili günler, COUNT doğru sayılır', () => {
  assert.deepEqual(expand(cal('DTSTART:20261228T090000Z', 'RRULE:FREQ=DAILY;INTERVAL=2;BYDAY=MO;COUNT=2'), Date.UTC(2026, 11, 1), Date.UTC(2027, 1, 28)).map((x) => x.start.slice(0, 10)),
    ['2026-12-28', '2027-01-11']);
  // sayısız seri uzak dönemden de aynı günleri bulur
  assert.deepEqual(expand(cal('DTSTART:20240101T090000Z', 'RRULE:FREQ=DAILY;INTERVAL=2;BYDAY=MO'), Date.UTC(2026, 11, 14), Date.UTC(2027, 0, 12)).map((x) => x.start.slice(0, 10)),
    ['2026-12-14', '2026-12-28', '2027-01-11']);
});
test('1.000 sınırı aşılırsa yarım liste dönmez; tam 1.000 kabul', () => {
  const ics = (k: number) => `BEGIN:VCALENDAR\r\n${Array.from({ length: k }, (_, i) => `BEGIN:VEVENT\r\nUID:e${i}\r\nDTSTART:20261210T090000Z\r\nEND:VEVENT\r\n`).join('')}END:VCALENDAR`;
  assert.equal(expand(ics(1000), from, to).length, 1000);
  assert.throws(() => expand(ics(1001), from, to), /too_many_events/);
  assert.equal(expand(ics(3).replace(/UID:e\d/g, 'UID:ayni'), from, to).length, 1, 'aynı kimlik ve saat tek etkinlik');
});
test('boş, yarım ya da takvim olmayan yanıt reddedilir; geçerli boş takvim kabul', () => {
  for (const t of ['', '<html>', 'BEGIN:VCALENDAR\r\nVERSION:2.0\r\n', 'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nSUMMARY:END:VCALENDAR değil\r\n']) assert.throws(() => checkIcs(t), /not_ical|truncated/, t);
  const bos = 'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nEND:VCALENDAR\r\n';
  assert.equal(checkIcs(bos), bos); assert.equal(checkIcs('\uFEFF' + bos), '\uFEFF' + bos);
});
test('hata nedeni uzmana Türkçe yazılır', () => {
  assert.equal(reason(new Error('truncated')), 'takvim eksik geldi');
  assert.equal(reason(new Error('http_404')), 'adres 404 yanıtı verdi');
  assert.equal(reason(new TypeError('fetch failed')), 'bağlantı kurulamadı');
});

test('birden çok takvimli yanıtın sonu kesilmişse okunmaz', () => {
  const bir = 'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:1\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n';
  assert.equal(checkIcs(bir + bir), bir + bir);
  assert.throws(() => checkIcs(bir + 'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:2\r\n'), /truncated/);
  assert.throws(() => checkIcs(bir + 'BEGIN:VEVENT\r\nUID:2\r\n'), /truncated/);
});

test('aynı anda iki etkinlik: uzun emojili kimlikler karışmaz; tekrar eden etkinlik sınırı doldurmaz', () => {
  const ev = (uid: string, at: string) => `BEGIN:VEVENT\r\nUID:${uid}\r\nDTSTART:${at}\r\nDTEND:${at}\r\nSUMMARY:x\r\nEND:VEVENT\r\n`;
  const wrap = (x: string) => `BEGIN:VCALENDAR\r\n${x}END:VCALENDAR\r\n`;
  const a = new Date('2026-12-01T00:00:00Z'), b = new Date('2027-01-31T00:00:00Z');
  const e = '🌱'.repeat(150);
  assert.equal(expand(wrap(ev(e + 'A', '20261210T100000Z') + ev(e + 'B', '20261210T100000Z')), a, b).length, 2);
  const cok = Array.from({ length: 1000 }, (_, i) => ev(`k${i}`, '20261210T100000Z')).join('');
  assert.equal(expand(wrap(cok + ev('k5', '20261210T100000Z')), a, b).length, 1000);
  assert.throws(() => expand(wrap(cok + ev('yeni', '20261210T100000Z')), a, b), /too_many_events/);
});
