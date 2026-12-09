import { describe, expect, test } from 'vitest';
import { daySlots, type DayHours } from './slots.js';

// Wed 2026-12-09 in Addis starts at 2026-12-08T21:00Z, so 08:00 Addis is 05:00Z.
const date = '2026-12-09';
const at = (hhmm: string) => {
  const [h = 0, m = 0] = hhmm.split(':').map(Number);
  return new Date(Date.UTC(2026, 11, 9, h - 3, m));
};
const longAgo = new Date('2026-12-01T00:00:00Z');
const hours = (open: number, close: number, brk?: [number, number]): DayHours => ({
  openMin: open * 60,
  closeMin: close * 60,
  breakStartMin: brk ? brk[0] * 60 : null,
  breakEndMin: brk ? brk[1] * 60 : null,
});
const starts = (r: ReturnType<typeof daySlots>) =>
  r.slots.map((s) => s.start.toISOString().slice(11, 16));
const base = { date, isDayOff: false, durationMins: 30, busy: [], now: longAgo };

describe('daySlots', () => {
  test('every 30 minutes from opening, as long as the service fits before closing', () => {
    const r = daySlots({ ...base, hours: hours(8, 10) });
    expect(r.isOpen).toBe(true);
    expect(starts(r)).toEqual(['05:00', '05:30', '06:00', '06:30']);
    expect(r.slots.every((s) => s.available)).toBe(true);

    expect(starts(daySlots({ ...base, hours: hours(8, 10), durationMins: 60 }))).toEqual([
      '05:00',
      '05:30',
      '06:00',
    ]);
  });

  test('slots that overlap the break are left out', () => {
    const r = daySlots({ ...base, hours: hours(11, 14, [12, 13]), durationMins: 60 });
    // 11:00 and 13:00 (08:00Z, 10:00Z): 11:30 runs into the break, 12:00 and 12:30 are in it.
    expect(starts(r)).toEqual(['08:00', '10:00']);
  });

  test('a slot needs at least 60 minutes notice', () => {
    const nineAt = (minutesBefore: number) =>
      daySlots({
        ...base,
        hours: hours(8, 10),
        now: new Date(at('09:00').getTime() - minutesBefore * 60_000),
      }).slots.find((s) => s.start.getTime() === at('09:00').getTime())?.available;
    expect(nineAt(60)).toBe(true);
    expect(nineAt(59)).toBe(false);
  });

  test('a booked time blocks every slot that would overlap it', () => {
    const busy = [{ start: at('09:00'), end: at('09:30') }];
    const thirty = daySlots({ ...base, hours: hours(8, 11), busy });
    expect(thirty.slots.filter((s) => !s.available).map((s) => s.start)).toEqual([at('09:00')]);

    const sixty = daySlots({ ...base, hours: hours(8, 11), busy, durationMins: 60 });
    expect(sixty.slots.filter((s) => !s.available).map((s) => s.start)).toEqual([
      at('08:30'),
      at('09:00'),
    ]);
  });

  test('no hours that weekday, or a day off, is closed', () => {
    expect(daySlots({ ...base, hours: null })).toEqual({ isOpen: false, slots: [] });
    expect(daySlots({ ...base, hours: hours(8, 10), isDayOff: true })).toEqual({
      isOpen: false,
      slots: [],
    });
  });
});
