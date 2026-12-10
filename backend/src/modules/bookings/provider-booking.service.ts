import { and, asc, eq, gte, lt, type SQL } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import {
  bookings,
  services,
  users,
  type Booking,
  type BookingStatus,
  type Business,
  type User,
} from '../../db/schema.js';
import { addDays, addisDayStart, addisToday, formatAddisDateTime } from '../../lib/clock-time.js';
import { santimToEtb } from '../../lib/money.js';
import { notify } from '../notifications/service.js';
import type { NotificationType } from '../notifications/schemas.js';
import { bookingNotFound, invalidTransition, lockBooking } from './booking.service.js';
import { isOverdue } from './expire.js';
import { dropPast } from './reminders.js';
import { AppError } from '../../lib/errors.js';

import type { ProviderAppointment, ProviderBookingsQuery, ProviderChangeBody } from './schemas.js';

const requestExpired = () =>
  new AppError(409, 'REQUEST_EXPIRED', 'This request was not answered in time and has expired.');

/** Default window of the provider's booking list, in days around today. */
const DAYS_BACK = 30;
const DAYS_AHEAD = 60;
const MAX_ROWS = 500;
const MINUTE_MS = 60_000;

type When = 'any' | 'beforeStart' | 'fromStartMinus15' | 'afterStart';

/** What a provider may do to a booking, and when (spec §8.3). Anything else is refused. */
const TRANSITIONS: {
  from: readonly BookingStatus[];
  to: ProviderChangeBody['status'];
  when: When;
  tell?: { type: NotificationType; title: string; verb: string };
}[] = [
  {
    from: ['PENDING'],
    to: 'CONFIRMED',
    when: 'any',
    tell: { type: 'BOOKING_CONFIRMED', title: 'Booking confirmed', verb: 'confirmed' },
  },
  {
    from: ['PENDING'],
    to: 'DECLINED',
    when: 'any',
    tell: { type: 'BOOKING_DECLINED', title: 'Booking declined', verb: "couldn't take" },
  },
  { from: ['CONFIRMED'], to: 'IN_PROGRESS', when: 'fromStartMinus15' },
  { from: ['CONFIRMED', 'IN_PROGRESS'], to: 'COMPLETED', when: 'afterStart' },
  { from: ['CONFIRMED'], to: 'NO_SHOW', when: 'afterStart' },
  {
    from: ['CONFIRMED'],
    to: 'CANCELLED',
    when: 'beforeStart',
    tell: { type: 'BOOKING_CANCELLED', title: 'Booking cancelled', verb: 'cancelled' },
  },
];

function allowedAt(when: When, startsAt: Date, now: Date): boolean {
  switch (when) {
    case 'any':
      return true;
    case 'beforeStart':
      return now < startsAt;
    case 'fromStartMinus15':
      return now.getTime() >= startsAt.getTime() - 15 * MINUTE_MS;
    case 'afterStart':
      return now >= startsAt;
  }
}

/**
 * The provider's view of a booking. For a booking made for someone else, the name and phone are
 * the guest's (the person who walks in); the account holder is in `bookedBy`.
 */
export function toAppointment(
  b: Booking,
  customer: User,
  serviceName: string,
): ProviderAppointment {
  const holder = { name: customer.name ?? 'Customer', phone: customer.phone };
  return {
    id: b.id,
    reference: b.reference,
    customerName: b.guestName ?? holder.name,
    customerPhone: b.guestPhone ?? holder.phone,
    serviceName,
    start: b.startsAt.toISOString(),
    durationMinutes: b.durationMins,
    priceETB: santimToEtb(b.priceSantim),
    status: b.status,
    notes: b.notes,
    bookedBy: b.guestName ? holder : null,
  };
}

/** A provider's bookings: the dashboard list and accept/decline/finish. */
export class ProviderBookingService {
  constructor(private readonly deps: AppDeps) {}

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  async list(business: Business, query: ProviderBookingsQuery): Promise<ProviderAppointment[]> {
    const today = addisToday(this.now());
    const from = query.from ?? addDays(today, -DAYS_BACK);
    const to = query.to ?? addDays(today, DAYS_AHEAD);
    const filters: SQL[] = [
      eq(bookings.businessId, business.id),
      gte(bookings.startsAt, addisDayStart(from)),
      lt(bookings.startsAt, addisDayStart(addDays(to, 1))),
    ];
    if (query.status) filters.push(eq(bookings.status, query.status));
    const rows = await this.deps.db
      .select({ booking: bookings, customer: users, serviceName: services.name })
      .from(bookings)
      .innerJoin(users, eq(users.id, bookings.customerId))
      .innerJoin(services, eq(services.id, bookings.serviceId))
      .where(and(...filters))
      .orderBy(asc(bookings.startsAt), asc(bookings.createdAt))
      .limit(MAX_ROWS);
    return rows.map((r) => toAppointment(r.booking, r.customer, r.serviceName));
  }

  async change(owner: User, id: string, body: ProviderChangeBody): Promise<ProviderAppointment> {
    const now = this.now();
    return this.deps.db.transaction(async (tx) => {
      const { booking, business, service } = await lockBooking(tx, id, {
        businessOwnerId: owner.id,
      });
      // Older app builds decline a request by sending CANCELLED.
      const to =
        body.status === 'CANCELLED' && booking.status === 'PENDING' ? 'DECLINED' : body.status;
      const rule = TRANSITIONS.find((r) => r.to === to && r.from.includes(booking.status));
      if (!rule || !allowedAt(rule.when, booking.startsAt, now)) throw invalidTransition();
      if (to === 'CONFIRMED' && isOverdue(booking, now)) throw requestExpired();

      const [updated] = await tx
        .update(bookings)
        .set({
          status: to,
          cancelledBy: to === 'CANCELLED' ? 'PROVIDER' : null,
          respondBy: null,
          // A request accepted late skips the reminders that came due while it waited.
          ...(to === 'CONFIRMED' && {
            remind24hAt: dropPast(booking.remind24hAt, now),
            remind2hAt: dropPast(booking.remind2hAt, now),
          }),
          updatedAt: now,
        })
        .where(eq(bookings.id, booking.id))
        .returning();
      const [customer] = await tx.select().from(users).where(eq(users.id, booking.customerId));
      if (!updated || !customer) throw bookingNotFound();

      if (rule.tell) {
        await notify(
          tx,
          {
            userId: customer.id,
            type: rule.tell.type,
            title: rule.tell.title,
            body: `${business.name} ${rule.tell.verb} your ${service.name} on ${formatAddisDateTime(booking.startsAt)}.`,
            bookingId: booking.id,
          },
          now,
        );
      }
      return toAppointment(updated, customer, service.name);
    });
  }
}
