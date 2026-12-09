import { and, asc, eq, gte, inArray } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import type { Executor } from '../../db/client.js';
import { daysOff, workingHours, type Business } from '../../db/schema.js';
import { addisToday, addisWeekday, hhmmToMinutes, minutesToHhmm } from '../../lib/clock-time.js';
import type {
  AvailabilityBody,
  AvailabilityResponse,
  DayOffInput,
  WorkingHourInput,
} from './schemas.js';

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

/** Opening hours as whole hours, the way the app shows them. Null when closed. */
export interface HourSpan {
  openTime: number | null;
  closeTime: number | null;
}

const CLOSED: HourSpan = { openTime: null, closeTime: null };

/** Earliest opening to latest closing of some working-hours rows, rounded outward to whole hours. */
export function hourSpan(rows: { openMin: number; closeMin: number }[]): HourSpan {
  if (rows.length === 0) return CLOSED;
  const open = Math.min(...rows.map((r) => r.openMin));
  const close = Math.max(...rows.map((r) => r.closeMin));
  return { openTime: Math.floor(open / 60), closeTime: Math.ceil(close / 60) };
}

/** A business's hours across the whole week (for the provider's own view). */
export async function weekHours(exec: Executor, businessId: string): Promise<HourSpan> {
  return hourSpan(
    await exec.select().from(workingHours).where(eq(workingHours.businessId, businessId)),
  );
}

/**
 * Today's hours (Addis Ababa) for each business, from the weekly hours: closed when today has no
 * hours or is a day off. One query each for hours and days off, however many businesses.
 */
export async function todayHours(
  exec: Executor,
  businessIds: string[],
  now: Date,
): Promise<Map<string, HourSpan>> {
  const result = new Map<string, HourSpan>();
  if (businessIds.length === 0) return result;
  const today = addisToday(now);
  const [rows, offs] = await Promise.all([
    exec
      .select()
      .from(workingHours)
      .where(
        and(
          inArray(workingHours.businessId, businessIds),
          eq(workingHours.dayOfWeek, addisWeekday(today)),
        ),
      ),
    exec
      .select({ businessId: daysOff.businessId })
      .from(daysOff)
      .where(and(inArray(daysOff.businessId, businessIds), eq(daysOff.date, today))),
  ]);
  const off = new Set(offs.map((o) => o.businessId));
  for (const id of businessIds) {
    result.set(id, off.has(id) ? CLOSED : hourSpan(rows.filter((r) => r.businessId === id)));
  }
  return result;
}

const optionalHhmm = (m: number | null) => (m === null ? null : minutesToHhmm(m));

/** A provider's weekly hours and days off. Saving replaces both at once. */
export class HoursService {
  constructor(private readonly deps: AppDeps) {}

  async get(business: Business): Promise<AvailabilityResponse> {
    const { db } = this.deps;
    const today = addisToday(this.deps.now?.() ?? new Date());
    const [week, offs] = await Promise.all([
      db
        .select()
        .from(workingHours)
        .where(eq(workingHours.businessId, business.id))
        .orderBy(asc(workingHours.dayOfWeek)),
      db
        .select()
        .from(daysOff)
        .where(and(eq(daysOff.businessId, business.id), gte(daysOff.date, today)))
        .orderBy(asc(daysOff.date)),
    ]);
    return {
      workingHours: week.map((d) => ({
        dayOfWeek: d.dayOfWeek,
        openTime: minutesToHhmm(d.openMin),
        closeTime: minutesToHhmm(d.closeMin),
        breakStart: optionalHhmm(d.breakStartMin),
        breakEnd: optionalHhmm(d.breakEndMin),
      })),
      daysOff: offs.map((d) => ({ date: d.date, reason: d.reason })),
    };
  }

  async replace(business: Business, body: AvailabilityBody): Promise<AvailabilityResponse> {
    await this.deps.db.transaction(async (tx) => {
      await tx.delete(workingHours).where(eq(workingHours.businessId, business.id));
      await tx.delete(daysOff).where(eq(daysOff.businessId, business.id));
      const week = workingHourRows(business.id, body.workingHours);
      if (week.length > 0) await tx.insert(workingHours).values(week);
      const offs = dayOffRows(business.id, body.daysOff);
      if (offs.length > 0) await tx.insert(daysOff).values(offs);
    });
    return this.get(business);
  }
}
