import { and, gt, gte, inArray, lt } from 'drizzle-orm';
import type { Executor } from '../../db/client.js';
import {
  ACTIVE_STATUSES,
  bookings,
  daysOff,
  workingHours,
  type Business,
} from '../../db/schema.js';
import { addDays, addisDayStart, addisToday, addisWeekday } from '../../lib/clock-time.js';
import { daySlots, type BusyRange, type DayHours } from './slots.js';

/** How many days ahead a business card looks for its next free time. */
export const NEXT_FREE_DAYS = 7;

/** Paused, suspended or rejected businesses take no bookings: every day shows closed. */
export const takesBookings = (b: Business) =>
  b.acceptingBookings && (b.status === 'PENDING' || b.status === 'APPROVED');

/**
 * The first bookable start in the next week for each business, for a service of the given length
 * (its shortest), or null when it is full, closed or paused. Loads hours, days off and bookings for
 * all of them in three queries, then runs the same slot rules as the booking calendar.
 */
export async function nextFreeStarts(
  exec: Executor,
  items: { business: Business; durationMins: number }[],
  now: Date,
  days = NEXT_FREE_DAYS,
): Promise<Map<string, Date | null>> {
  const result = new Map<string, Date | null>();
  const open = items.filter((i) => takesBookings(i.business));
  for (const i of items) result.set(i.business.id, null);
  if (open.length === 0) return result;

  const ids = open.map((i) => i.business.id);
  const from = addisToday(now);
  const until = addDays(from, days);
  const [hours, offs, busy] = await Promise.all([
    exec.select().from(workingHours).where(inArray(workingHours.businessId, ids)),
    exec
      .select({ businessId: daysOff.businessId, date: daysOff.date })
      .from(daysOff)
      .where(
        and(inArray(daysOff.businessId, ids), gte(daysOff.date, from), lt(daysOff.date, until)),
      ),
    exec
      .select({
        businessId: bookings.businessId,
        start: bookings.startsAt,
        end: bookings.endsAt,
        seat: bookings.seat,
        party: bookings.partySize,
      })
      .from(bookings)
      .where(
        and(
          inArray(bookings.businessId, ids),
          inArray(bookings.status, [...ACTIVE_STATUSES]),
          lt(bookings.startsAt, addisDayStart(until)),
          gt(bookings.endsAt, addisDayStart(from)),
        ),
      ),
  ]);

  for (const { business, durationMins } of open) {
    const week = new Map<number, DayHours>(
      hours.filter((h) => h.businessId === business.id).map((h) => [h.dayOfWeek, h]),
    );
    const off = new Set(offs.filter((o) => o.businessId === business.id).map((o) => o.date));
    const held: BusyRange[] = busy.filter((b) => b.businessId === business.id);
    for (let i = 0; i < days; i++) {
      const date = addDays(from, i);
      const slot = daySlots({
        date,
        hours: week.get(addisWeekday(date)) ?? null,
        isDayOff: off.has(date),
        durationMins,
        busy: held,
        seats: business.capacity,
        now,
      }).slots.find((s) => s.available);
      if (slot) {
        result.set(business.id, slot.start);
        break;
      }
    }
  }
  return result;
}
