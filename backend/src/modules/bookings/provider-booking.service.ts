import { mapSlotTaken, reasonText } from './booking.service.js';
import { remindersDue } from './reminders.js';
import { afterVisitCompleted } from '../growth/service.js';
import { normalizeEthiopianPhone } from '../../lib/phone.js';
import { and, asc, eq, gte, lt, ne, type SQL } from 'drizzle-orm';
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
import {
  bookingNotFound,
  insertInFreeSeat,
  invalidTransition,
  lockBooking,
} from './booking.service.js';
import { isOverdue } from './expire.js';
import { dropPast } from './reminders.js';
import { AppError } from '../../lib/errors.js';
import { fullRefundOf, paidPaymentOf, queueRefund } from '../payments/service.js';
import { DISPUTE_HOURS, paymentFacts, type PaymentFacts } from '../payments/views.js';

const etbText = (santim: number) => `ETB ${santimToEtb(santim).toLocaleString('en-US')}`;

/** The deposit the business has from this booking: paid and not refunded. */
const depositKept = (f: PaymentFacts | undefined) => (f?.refund === null ? f.paidSantim : 0);

import type {
  ProviderAppointment,
  ProviderBookingsQuery,
  ProviderChangeBody,
  WalkInBody,
} from './schemas.js';

const requestExpired = () =>
  new AppError(409, 'REQUEST_EXPIRED', 'This request was not answered in time and has expired.');

/** Default window of the provider's booking list, in days around today. */
const DAYS_BACK = 30;
const DAYS_AHEAD = 60;
const MAX_ROWS = 500;
const MINUTE_MS = 60_000;

type When = 'any' | 'beforeStart' | 'fromStartMinus15' | 'afterStart' | 'fromStartPlus15';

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
  // 15 minutes' grace for a late customer before the time is the business's again (decision 24).
  { from: ['CONFIRMED'], to: 'NO_SHOW', when: 'fromStartPlus15' },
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
    case 'fromStartPlus15':
      return now.getTime() >= startsAt.getTime() + 15 * MINUTE_MS;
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
  depositPaidSantim = 0,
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
    // The list never includes a time still held for payment.
    status: b.status as ProviderAppointment['status'],
    notes: b.notes,
    // A walk-in is kept under the owner's account; nobody "booked it for" them.
    bookedBy: b.guestName && b.source === 'ONLINE' ? holder : null,
    depositPaidETB: santimToEtb(depositPaidSantim),
    cancelledBy:
      b.status === 'DECLINED'
        ? 'business'
        : b.status === 'CANCELLED'
          ? b.cancelledBy === 'PROVIDER'
            ? 'business'
            : 'customer'
          : null,
    cancelReason: b.cancelReason,
    source: b.source === 'WALK_IN' ? 'walk_in' : b.source === 'QUEUE' ? 'queue' : 'online',
    partySize: b.partySize,
    home: b.homeAddress ? { address: b.homeAddress, lat: b.homeLat, lng: b.homeLng } : null,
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
      // A time held while the customer pays isn't a booking yet (decision 25).
      ne(bookings.status, 'AWAITING_PAYMENT'),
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
    const facts = await paymentFacts(
      this.deps.db,
      rows.filter((r) => r.booking.depositSantim > 0).map((r) => r.booking.id),
    );
    return rows.map((r) =>
      toAppointment(r.booking, r.customer, r.serviceName, depositKept(facts.get(r.booking.id))),
    );
  }

  async change(owner: User, id: string, body: ProviderChangeBody): Promise<ProviderAppointment> {
    const now = this.now();
    return this.deps.db.transaction(async (tx) => {
      const { booking, business, service } = await lockBooking(tx, id, {
        businessOwnerId: owner.id,
      });
      if (booking.status === 'AWAITING_PAYMENT') throw bookingNotFound();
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
          cancelReason: to === 'CANCELLED' || to === 'DECLINED' ? (body.reason ?? null) : null,
          ...(to === 'NO_SHOW' && { noShowAt: now }),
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

      // The business cancels: the customer gets the whole deposit back (decision 24).
      let refundNote = '';
      const paid = booking.depositSantim > 0 ? await paidPaymentOf(tx, booking.id) : null;
      if (to === 'CANCELLED' && paid) {
        const amount = await queueRefund(tx, paid, fullRefundOf(paid), 'BUSINESS_CANCELLED', now);
        if (amount > 0) {
          refundNote = ` Your ${etbText(amount)} deposit is on its way back.`;
        }
      }
      // A completed visit may fill the customer's loyalty card.
      if (to === 'COMPLETED') {
        await afterVisitCompleted(tx, business, updated, customer.phone, now);
      }
      if (rule.tell) {
        await notify(
          tx,
          {
            userId: customer.id,
            type: rule.tell.type,
            title: rule.tell.title,
            body: `${business.name} ${rule.tell.verb} your ${service.name} on ${formatAddisDateTime(booking.startsAt)}.${to === 'CANCELLED' || to === 'DECLINED' ? reasonText(body.reason) : ''}${refundNote}`,
            bookingId: booking.id,
          },
          now,
        );
      }
      // A paid no-show: the customer is told, and may dispute it for a day (decision 28).
      if (to === 'NO_SHOW' && paid) {
        await notify(
          tx,
          {
            userId: customer.id,
            type: 'BOOKING_NO_SHOW',
            title: 'Marked as a no-show',
            body: `${business.name} marked your ${service.name} on ${formatAddisDateTime(booking.startsAt)} as a no-show, so they keep the ${etbText(paid.amountSantim)} deposit. If you were there, you can dispute it in your bookings within ${String(DISPUTE_HOURS)} hours.`,
            bookingId: booking.id,
          },
          now,
        );
      }
      const kept = to === 'CANCELLED' ? null : paid;
      return toAppointment(updated, customer, service.name, kept?.amountSantim ?? 0);
    });
  }

  /**
   * Adds a customer who walked in. They take a free seat like any booking, so the time can't
   * be booked online over them; with every seat busy it is refused (SLOT_TAKEN). Starting now
   * (within 10 minutes) they are already with the business; later today, confirmed.
   */
  async walkIn(owner: User, business: Business, body: WalkInBody): Promise<ProviderAppointment> {
    const now = this.now();
    const startsAt = body.startsAt ? new Date(body.startsAt) : now;
    if (
      startsAt.getTime() < now.getTime() - 15 * 60_000 ||
      addisToday(startsAt) !== addisToday(now)
    ) {
      throw new AppError(400, 'WALK_IN_TODAY', 'A walk-in is for now or later today.');
    }
    const [service] = await this.deps.db
      .select()
      .from(services)
      .where(and(eq(services.id, body.serviceId), eq(services.businessId, business.id)));
    if (!service) throw new AppError(404, 'SERVICE_NOT_FOUND', 'Service not found');
    const phone = body.phone ? normalizeEthiopianPhone(body.phone) : null;
    const withYou = startsAt.getTime() <= now.getTime() + 10 * 60_000;
    const row = await mapSlotTaken(() =>
      this.deps.db.transaction((tx) =>
        insertInFreeSeat(tx, business, {
          customerId: owner.id,
          businessId: business.id,
          serviceId: service.id,
          source: 'WALK_IN',
          startsAt,
          endsAt: new Date(startsAt.getTime() + service.durationMins * 60_000),
          status: withYou ? 'IN_PROGRESS' : 'CONFIRMED',
          respondBy: null,
          // Reminders only reach a walk-in who left a number; never the owner.
          ...(phone && !withYou ? remindersDue(startsAt, now) : {}),
          depositSantim: 0,
          cancelWindowHours: business.cancelWindowHours,
          priceSantim: service.priceSantim,
          durationMins: service.durationMins,
          notes: body.notes ?? null,
          guestName: body.name ?? 'Walk-in',
          guestPhone: phone,
        }),
      ),
    );
    return toAppointment(row, owner, service.name);
  }
}
