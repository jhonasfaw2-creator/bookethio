import { and, eq, gte, gt, inArray, isNull, lt } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import type { Executor } from '../../db/client.js';
import {
  ACTIVE_STATUSES,
  bookings,
  daysOff,
  services,
  workingHours,
  type Business,
  type Service,
} from '../../db/schema.js';
import { addDays, addisDayStart, addisToday, addisWeekday } from '../../lib/clock-time.js';
import { notFound } from '../../lib/errors.js';
import { isUuid } from '../../lib/uuid.js';
import { findVisibleBusiness } from '../providers/public.service.js';
import { MAX_DAYS_AHEAD, type SlotsResponse } from './schemas.js';
import { daySlots, freeSeats, type BusyRange, type DayHours } from './slots.js';

/** Paused, suspended or rejected businesses take no bookings: every day shows closed. */
const takesBookings = (b: Business) =>
  b.acceptingBookings && (b.status === 'PENDING' || b.status === 'APPROVED');

/** A visible business and one of its bookable services, or 404. */
export async function findBookable(
  exec: Executor,
  providerId: string,
  serviceId: string,
): Promise<{ business: Business; service: Service }> {
  const business = await findVisibleBusiness(exec, providerId);
  if (!business || !isUuid(serviceId)) throw notFound('Service not found');
  const [service] = await exec
    .select()
    .from(services)
    .where(
      and(
        eq(services.id, serviceId),
        eq(services.businessId, business.id),
        eq(services.isActive, true),
        isNull(services.deletedAt),
      ),
    );
  if (!service) throw notFound('Service not found');
  return { business, service };
}

interface Calendar {
  week: Map<number, DayHours>;
  offs: Set<string>;
  busy: BusyRange[];
}

/** Hours, days off and active bookings for the Addis dates [from, from + days). */
async function loadCalendar(
  exec: Executor,
  businessId: string,
  from: string,
  days: number,
  opts: { ignoreBookingId?: string } = {},
): Promise<Calendar> {
  const until = addDays(from, days);
  const [week, offs, busy] = await Promise.all([
    exec.select().from(workingHours).where(eq(workingHours.businessId, businessId)),
    exec
      .select({ date: daysOff.date })
      .from(daysOff)
      .where(
        and(eq(daysOff.businessId, businessId), gte(daysOff.date, from), lt(daysOff.date, until)),
      ),
    exec
      .select({
        id: bookings.id,
        start: bookings.startsAt,
        end: bookings.endsAt,
        seat: bookings.seat,
      })
      .from(bookings)
      .where(
        and(
          eq(bookings.businessId, businessId),
          inArray(bookings.status, [...ACTIVE_STATUSES]),
          lt(bookings.startsAt, addisDayStart(until)),
          gt(bookings.endsAt, addisDayStart(from)),
        ),
      ),
  ]);
  return {
    week: new Map(week.map((w) => [w.dayOfWeek, w])),
    offs: new Set(offs.map((o) => o.date)),
    busy: busy.filter((b) => b.id !== opts.ignoreBookingId),
  };
}

/**
 * True when `startsAt` is one of the business's open, bookable slots for a service of this length
 * (on the grid, within hours, outside the break, not a day off, enough notice, within 60 days).
 * Other bookings are ignored: the database's no-overlap constraint decides those.
 */
export async function isBookableSlot(
  exec: Executor,
  business: Business,
  durationMins: number,
  startsAt: Date,
  now: Date,
): Promise<boolean> {
  if (!takesBookings(business)) return false;
  const date = addisToday(startsAt);
  const today = addisToday(now);
  if (date < today || date >= addDays(today, MAX_DAYS_AHEAD)) return false;
  const cal = await loadCalendar(exec, business.id, date, 1);
  const day = daySlots({
    date,
    hours: cal.week.get(addisWeekday(date)) ?? null,
    isDayOff: cal.offs.has(date),
    durationMins,
    busy: [],
    seats: 1,
    now,
  });
  return day.slots.some((s) => s.available && s.start.getTime() === startsAt.getTime());
}

/**
 * The business's chairs that are free for the whole of [start, end), lowest first. Reads the
 * latest committed bookings, so a retry after losing a chair to someone else sees their booking.
 */
export async function freeSeatsAt(
  exec: Executor,
  business: Business,
  start: Date,
  end: Date,
  ignoreBookingId?: string,
): Promise<number[]> {
  const busy = await exec
    .select({
      id: bookings.id,
      start: bookings.startsAt,
      end: bookings.endsAt,
      seat: bookings.seat,
    })
    .from(bookings)
    .where(
      and(
        eq(bookings.businessId, business.id),
        inArray(bookings.status, [...ACTIVE_STATUSES]),
        lt(bookings.startsAt, end),
        gt(bookings.endsAt, start),
      ),
    );
  return freeSeats(
    busy.filter((b) => b.id !== ignoreBookingId),
    business.capacity,
    start.getTime(),
    end.getTime(),
  );
}

/** The free-slot calendar customers see on a provider's page (spec §8.2). */
export class AvailabilityService {
  constructor(private readonly deps: AppDeps) {}

  async forProvider(providerId: string, serviceId: string, days: number): Promise<SlotsResponse> {
    const { db } = this.deps;
    const now = this.deps.now?.() ?? new Date();
    const { business, service } = await findBookable(db, providerId, serviceId);
    const today = addisToday(now);
    const dates = Array.from({ length: days }, (_, i) => addDays(today, i));

    if (!takesBookings(business)) {
      return { days: dates.map((date) => ({ date, isOpen: false, slots: [] })) };
    }
    const cal = await loadCalendar(db, business.id, today, days);
    return {
      days: dates.map((date) => {
        const day = daySlots({
          date,
          hours: cal.week.get(addisWeekday(date)) ?? null,
          isDayOff: cal.offs.has(date),
          durationMins: service.durationMins,
          busy: cal.busy,
          seats: business.capacity,
          now,
        });
        return {
          date,
          isOpen: day.isOpen,
          slots: day.slots.map((s) => {
            const start = s.start.toISOString();
            return { id: start, start, available: s.available };
          }),
        };
      }),
    };
  }
}
