import { expect, test } from 'vitest';
import {
  addDays,
  addisDayStart,
  addisToday,
  addisWeekday,
  formatAddisDateTime,
  hhmmToMinutes,
  minutesToHhmm,
} from './clock-time.js';

test('"HH:mm" parses to minutes since midnight', () => {
  expect(hhmmToMinutes('08:30')).toBe(510);
  expect(hhmmToMinutes('00:00')).toBe(0);
  expect(hhmmToMinutes('24:00')).toBe(1440);
});

test('anything else is null', () => {
  for (const bad of ['24:30', '8:3', 'ab:cd', '12:60', '', '08:30:00', '-1:00']) {
    expect(hhmmToMinutes(bad)).toBeNull();
  }
});

test('minutes format back to "HH:mm"', () => {
  expect(minutesToHhmm(510)).toBe('08:30');
  expect(minutesToHhmm(0)).toBe('00:00');
  expect(minutesToHhmm(1440)).toBe('24:00');
});

test("today's date is taken in Addis Ababa time (UTC+3)", () => {
  expect(addisToday(new Date('2026-12-08T20:59:00Z'))).toBe('2026-12-08');
  expect(addisToday(new Date('2026-12-08T21:00:00Z'))).toBe('2026-12-09');
});

test('an Addis date starts at 21:00 UTC the day before', () => {
  expect(addisDayStart('2026-12-09').toISOString()).toBe('2026-12-08T21:00:00.000Z');
});

test('days add across month and year ends', () => {
  expect(addDays('2026-12-31', 1)).toBe('2027-01-01');
  expect(addDays('2026-03-01', -1)).toBe('2026-02-28');
});

test('the weekday of an Addis date, Sunday = 0', () => {
  expect(addisWeekday('2026-12-09')).toBe(3);
  expect(addisWeekday('2026-12-13')).toBe(0);
});

test('a time is written for people in Addis time, with plain spaces', () => {
  expect(formatAddisDateTime(new Date('2026-12-09T12:30:00Z'))).toBe('Wed, Dec 9, 3:30 PM');
  expect(formatAddisDateTime(new Date('2026-12-09T21:00:00Z'))).toBe('Thu, Dec 10, 12:00 AM');
});
