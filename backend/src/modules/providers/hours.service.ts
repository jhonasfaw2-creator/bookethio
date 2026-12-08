import { hhmmToMinutes } from '../../lib/clock-time.js';
import type { DayOffInput, WorkingHourInput } from './schemas.js';

const mins = (v: string) => hhmmToMinutes(v) ?? 0;
const optionalMins = (v: string | null | undefined) => (v ? mins(v) : null);

/** Rows for `working_hours`, from input the schema already checked. */
export function workingHourRows(businessId: string, days: WorkingHourInput[]) {
  return days.map((d) => ({
    businessId,
    dayOfWeek: d.dayOfWeek,
    openMin: mins(d.openTime),
    closeMin: mins(d.closeTime),
    breakStartMin: optionalMins(d.breakStart),
    breakEndMin: optionalMins(d.breakEnd),
  }));
}

/** Rows for `days_off`; a date sent twice is kept once. */
export function dayOffRows(businessId: string, days: DayOffInput[]) {
  const byDate = new Map<string, DayOffInput>();
  for (const d of days) byDate.set(d.date, d);
  return [...byDate.values()].map((d) => ({ businessId, date: d.date, reason: d.reason ?? null }));
}

/** Monday to Saturday, opening to closing: used when onboarding sends no hours. */
export function defaultWeek(openHour: number, closeHour: number): WorkingHourInput[] {
  const hh = (h: number) => `${String(h).padStart(2, '0')}:00`;
  return [1, 2, 3, 4, 5, 6].map((dayOfWeek) => ({
    dayOfWeek,
    openTime: hh(openHour),
    closeTime: hh(closeHour),
  }));
}
