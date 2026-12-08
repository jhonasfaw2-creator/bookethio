import { expect, test } from 'vitest';
import { addisToday, hhmmToMinutes, minutesToHhmm } from './clock-time.js';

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
