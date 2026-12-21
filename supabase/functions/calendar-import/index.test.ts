// Dış takvim okuyucusu: saat dilimi adları (Outlook / Windows), tanınmayan dilim, aylık "n'inci gün" tekrarı.
import test from 'node:test';
import assert from 'node:assert/strict';
import { expand, normalizeTz } from './index.ts';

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
