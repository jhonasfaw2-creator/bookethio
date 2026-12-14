import { randomInt } from 'node:crypto';
import { and, count, desc, eq, gt, inArray, ne } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import type { Executor, Tx } from '../../db/client.js';
import {
  ACTIVE_STATUSES,
  bookings,
  businesses,
  services,
  type Booking,
  type BookingStatus,
  type Business,
  type Service,
  type User,
} from '../../db/schema.js';
import { formatAddisDateTime } from '../../lib/clock-time.js';
import { isExclusionViolation, isUniqueViolation } from '../../lib/db-errors.js';
import { AppError, conflict } from '../../lib/errors.js';
import { requestFingerprint, withIdempotency } from '../../lib/idempotency.js';
import { isUuid } from '../../lib/uuid.js';
import { remindersDue } from './reminders.js';
import { santimToEtb } from '../../lib/money.js';
import { normalizeEthiopianPhone } from '../../lib/phone.js';
import { respondByFor } from './expire.js';
import { notify } from '../notifications/service.js';
import { isReviewable, reviewsByBooking } from '../reviews/eligibility.js';
import { findBookable, freeSeatsAt, isBookableSlot } from './availability.service.js';
import type { ChangeMyBookingBody, CreateBookingBody, CustomerBooking } from './schemas.js';
import { depositFor, isBeforeCancelWindow } from '../payments/deposit.js';
import { paidPaymentOf, paymentsOn, queueRefund } from '../payments/service.js';
import { depositView, paymentFacts, type PaymentFacts } from '../payments/views.js';

/** Upcoming active bookings one customer may hold at one business, so nobody fills a day. */
export const MAX_ACTIVE_PER_BUSINESS = 3;

/** No 0/O or 1/I, so a reference can be read out over the phone. */
const REFERENCE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

export function newReference(): string {
  let code = '';
  for (let i = 0; i < 6; i++)
    code += REFERENCE_ALPHABET.charAt(randomInt(REFERENCE_ALPHABET.length));
  return `BE-${code}`;
}

const CUSTOMER_STATUS: Record<BookingStatus, CustomerBooking['status']> = {
  AWAITING_PAYMENT: 'awaiting_payment',
  PENDING: 'pending',
  CONFIRMED: 'confirmed',
  IN_PROGRESS: 'confirmed',
  COMPLETED: 'completed',
  CANCELLED: 'cancelled',
  NO_SHOW: 'cancelled',
  DECLINED: 'declined',
  EXPIRED: 'expired',
};

/** " Reason: …" for a notification, or nothing. */
export function reasonText(reason: string | undefined | null): string {
  return reason ? ` Reason: ${reason.replace(/[.\s]+$/, '')}.` : '';
}

/** "you" or "business" for a cancelled or declined booking, from the customer's side. */
function whoCancelled(b: Booking): 'you' | 'business' | null {
  if (b.status === 'DECLINED') return 'business';
  if (b.status !== 'CANCELLED') return null;
  return b.cancelledBy === 'PROVIDER' ? 'business' : 'you';
}

export function toCustomerBooking(
  b: Booking,
  business: Pick<
    Business,
    'id' | 'name' | 'location' | 'phone' | 'fullAddress' | 'latitude' | 'longitude'
  >,
  service: Pick<Service, 'id' | 'name'>,
  now: Date,
  review: { rating: number; comment: string | null } | null = null,
  facts?: PaymentFacts,
): CustomerBooking {
  return {
    id: b.id,
    reference: b.reference,
    status: CUSTOMER_STATUS[b.status],
    scheduledAt: b.startsAt.toISOString(),
    priceETB: santimToEtb(b.priceSantim),
    notes: b.notes,
    provider: {
      id: business.id,
      name: business.name,
      location: business.location,
      // The business's public contact number, for the Call button on the booking.
      phone: business.phone,
      address: business.fullAddress,
      coords:
        business.latitude !== null && business.longitude !== null
          ? { lat: business.latitude, lng: business.longitude }
          : null,
    },
    service: { id: service.id, name: service.name, durationMinutes: b.durationMins },
    guestName: b.guestName,
    guestPhone: b.guestPhone,
    canReview: isReviewable(b, review !== null, now),
    cancelledBy: whoCancelled(b),
    cancelReason: b.cancelReason,
    partySize: b.partySize,
    atHome: b.homeAddress ? { address: b.homeAddress } : null,
    review,
    deposit: depositView(b, facts, now),
  };
}

const slotTaken = () => conflict('SLOT_TAKEN', 'Sorry, someone just booked that time.');
export const slotUnavailable = () =>
  conflict('SLOT_UNAVAILABLE', 'That time is not available. Please pick another.');

/** Who is coming, as the provider should read it. */
const whoIsComing = (customer: User, guestName: string | null) =>
  guestName
    ? `${guestName} (booked by ${customer.name ?? 'a customer'})`
    : (customer.name ?? 'A customer');

const etbText = (santim: number) => `ETB ${santimToEtb(santim).toLocaleString('en-US')}`;

export const bookingNotFound = () => new AppError(404, 'BOOKING_NOT_FOUND', 'Booking not found');
export const invalidTransition = () =>
  conflict('INVALID_STATUS_TRANSITION', "This booking can't be changed that way any more.");

/** Statuses a customer may still cancel or move, before the start time. */
const CUSTOMER_CHANGEABLE: readonly BookingStatus[] = ['AWAITING_PAYMENT', 'PENDING', 'CONFIRMED'];

/** A booking with its business and service, the booking row locked for the transaction. */
export async function lockBooking(
  exec: Executor,
  id: string,
  owner: { customerId: string } | { businessOwnerId: string },
) {
  if (!isUuid(id)) throw bookingNotFound();
  const [row] = await exec
    .select({ booking: bookings, business: businesses, service: services })
    .from(bookings)
    .innerJoin(businesses, eq(businesses.id, bookings.businessId))
    .innerJoin(services, eq(services.id, bookings.serviceId))
    .where(
      and(
        eq(bookings.id, id),
        'customerId' in owner
          ? eq(bookings.customerId, owner.customerId)
          : eq(businesses.ownerId, owner.businessOwnerId),
      ),
    )
    .for('update', { of: bookings });
  if (!row) throw bookingNotFound();
  return row;
}

/** Turns the database's no-overlap refusal into the error the app shows. */
export async function mapSlotTaken<T>(work: () => Promise<T>): Promise<T> {
  try {
    return await work();
  } catch (err) {
    if (isExclusionViolation(err, 'bookings_no_overlap')) throw slotTaken();
    throw err;
  }
}

/** Creating and changing bookings (spec §8.3). */
export class BookingService {
  constructor(private readonly deps: AppDeps) {}

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  /**
   * Books a slot. With an idempotency key, a repeat of the same request returns the first
   * booking instead of booking twice (docs/ENGINEERING-PRINCIPLES.md decision 3).
   */
  async create(
    customer: User,
    body: CreateBookingBody,
    idempotencyKey?: string,
  ): Promise<{ booking: CustomerBooking; replayed: boolean }> {
    const now = this.now();
    const result = await mapSlotTaken(() =>
      withIdempotency(
        this.deps.db,
        {
          userId: customer.id,
          key: idempotencyKey,
          fingerprint: requestFingerprint('POST', '/bookings', body),
          now,
        },
        async (tx) => ({ code: 201, body: await this.book(tx, customer, body, now) }),
      ),
    );
    return { booking: result.body, replayed: result.replayed };
  }

  private async book(
    tx: Tx,
    customer: User,
    body: CreateBookingBody,
    now: Date,
  ): Promise<CustomerBooking> {
    const startsAt = new Date(body.scheduledAt);
    const { business, service } = await findBookable(tx, body.providerId, body.serviceId);
    if (business.ownerId === customer.id) {
      throw conflict('OWN_BUSINESS', "You can't book your own business.");
    }
    if (!(await isBookableSlot(tx, business, service.durationMins, startsAt, now))) {
      throw slotUnavailable();
    }
    const [held] = await tx
      .select({ n: count() })
      .from(bookings)
      .where(
        and(
          eq(bookings.customerId, customer.id),
          eq(bookings.businessId, business.id),
          inArray(bookings.status, [...ACTIVE_STATUSES]),
          gt(bookings.endsAt, now),
        ),
      );
    if ((held?.n ?? 0) >= MAX_ACTIVE_PER_BUSINESS) {
      throw conflict(
        'TOO_MANY_BOOKINGS',
        `You already have ${String(MAX_ACTIVE_PER_BUSINESS)} upcoming bookings here.`,
      );
    }

    const guestName = body.guestName ?? null;
    // With payments on, a priced service is paid upfront: the time is held while the customer
    // pays, then confirmed without an accept step (decisions 24, 25).
    // A group needs that many chairs side by side; a home visit needs the service to travel.
    const party = body.partySize ?? 1;
    if (party > business.capacity) {
      throw conflict(
        'PARTY_TOO_BIG',
        `${business.name} serves up to ${String(business.capacity)} people at once.`,
      );
    }
    if (body.atHome && !service.atHome) {
      throw conflict('NO_HOME_VISITS', `${service.name} is only done at ${business.name}.`);
    }
    const priceSantim = service.priceSantim * party + (body.atHome ? business.homeFeeSantim : 0);
    const deposit = paymentsOn(this.deps.payments) ? depositFor(priceSantim, business) : 0;
    const timing =
      deposit > 0
        ? {
            status: 'AWAITING_PAYMENT' as const,
            respondBy: null,
            paymentDueBy: new Date(now.getTime() + this.deps.config.payments.holdMinutes * 60_000),
          }
        : {
            status: business.instantBooking ? ('CONFIRMED' as const) : ('PENDING' as const),
            respondBy: business.instantBooking ? null : respondByFor(now, startsAt),
            ...remindersDue(startsAt, now),
          };
    const row = await insertInFreeSeat(tx, business, {
      customerId: customer.id,
      businessId: business.id,
      serviceId: service.id,
      startsAt,
      endsAt: new Date(startsAt.getTime() + service.durationMins * 60_000),
      ...timing,
      depositSantim: deposit,
      cancelWindowHours: business.cancelWindowHours,
      priceSantim,
      partySize: party,
      homeAddress: body.atHome?.address ?? null,
      homeLat: body.atHome?.lat ?? null,
      homeLng: body.atHome?.lng ?? null,
      durationMins: service.durationMins,
      notes: body.notes === undefined || body.notes === '' ? null : body.notes,
      guestName,
      guestPhone: body.guestPhone ? normalizeEthiopianPhone(body.guestPhone) : null,
    });

    // A held time isn't a booking yet: the business hears about it once it is paid.
    if (row.status === 'AWAITING_PAYMENT') return toCustomerBooking(row, business, service, now);
    const when = formatAddisDateTime(startsAt);
    await notify(
      tx,
      {
        userId: business.ownerId,
        type: 'BOOKING_REQUESTED',
        title: 'New booking',
        body: business.instantBooking
          ? `${whoIsComing(customer, guestName)} booked ${service.name} for ${when}.`
          : `${whoIsComing(customer, guestName)} asked for ${service.name} on ${when}. Please accept or decline.`,
        bookingId: row.id,
      },
      now,
    );
    return toCustomerBooking(row, business, service, now);
  }

  async listMine(customer: User): Promise<CustomerBooking[]> {
    const rows = await this.deps.db
      .select({ booking: bookings, business: businesses, service: services })
      .from(bookings)
      .innerJoin(businesses, eq(businesses.id, bookings.businessId))
      .innerJoin(services, eq(services.id, bookings.serviceId))
      // Walk-ins are kept under the owner's account; they aren't the owner's own bookings.
      .where(and(eq(bookings.customerId, customer.id), ne(bookings.source, 'WALK_IN')))
      .orderBy(desc(bookings.startsAt), desc(bookings.createdAt))
      .limit(100);
    const reviewed = await reviewsByBooking(this.deps.db, customer.id);
    const facts = await paymentFacts(
      this.deps.db,
      rows.filter((r) => r.booking.depositSantim > 0).map((r) => r.booking.id),
    );
    const now = this.now();
    return rows.map((r) =>
      toCustomerBooking(
        r.booking,
        r.business,
        r.service,
        now,
        reviewed.get(r.booking.id) ?? null,
        facts.get(r.booking.id),
      ),
    );
  }

  /** One of the customer's own bookings, as the list shows it. */
  async getMine(customer: User, id: string): Promise<CustomerBooking> {
    const { booking, business, service } = await lockBooking(this.deps.db, id, {
      customerId: customer.id,
    });
    const facts = await paymentFacts(this.deps.db, [booking.id]);
    const reviewed = await reviewsByBooking(this.deps.db, customer.id);
    return toCustomerBooking(
      booking,
      business,
      service,
      this.now(),
      reviewed.get(booking.id) ?? null,
      facts.get(booking.id),
    );
  }

  /** Cancel or move one of the customer's own bookings (spec §8.3). */
  async changeMine(
    customer: User,
    id: string,
    body: ChangeMyBookingBody,
  ): Promise<CustomerBooking> {
    const now = this.now();
    return mapSlotTaken(() =>
      this.deps.db.transaction(async (tx) => {
        const { booking, business, service } = await lockBooking(tx, id, {
          customerId: customer.id,
        });
        if (!CUSTOMER_CHANGEABLE.includes(booking.status) || booking.startsAt <= now) {
          throw invalidTransition();
        }
        // Decision 24: a paid deposit comes back on an early cancel, and allows one early move.
        const paid = booking.depositSantim > 0 ? await paidPaymentOf(tx, booking.id) : null;
        const early = isBeforeCancelWindow(booking.startsAt, booking.cancelWindowHours, now);

        let updated: Booking | undefined;
        if (body.scheduledAt === undefined) {
          [updated] = await tx
            .update(bookings)
            .set({
              status: 'CANCELLED',
              cancelledBy: 'CUSTOMER',
              cancelReason: body.reason ?? null,
              paymentDueBy: null,
              updatedAt: now,
            })
            .where(eq(bookings.id, booking.id))
            .returning();
          // Never paid: the business was never told about it. A payment that still lands is
          // refunded (decision 25).
          if (booking.status !== 'AWAITING_PAYMENT') {
            let deposit = '';
            if (paid && early) {
              await queueRefund(
                tx,
                paid,
                paid.amountSantim - paid.gatewayFeeSantim,
                'CUSTOMER_CANCELLED_EARLY',
                now,
              );
              deposit = ' Their deposit goes back to them.';
            } else if (paid) {
              deposit = ` You keep the ${etbText(paid.amountSantim)} deposit.`;
            }
            await notify(
              tx,
              {
                userId: business.ownerId,
                type: 'BOOKING_CANCELLED',
                title: 'Booking cancelled',
                body: `${whoIsComing(customer, booking.guestName)} cancelled ${service.name} on ${formatAddisDateTime(booking.startsAt)}.${reasonText(body.reason)}${deposit}`,
                bookingId: booking.id,
              },
              now,
            );
          }
        } else {
          if (booking.status === 'AWAITING_PAYMENT') {
            throw conflict('PAY_FIRST', 'Pay for this booking first, or cancel it and book again.');
          }
          if (booking.partySize > 1) {
            throw conflict(
              'MOVE_NOT_ALLOWED',
              "A group booking can't be moved. Cancel it and book the new time.",
            );
          }
          if (paid && (!early || booking.moveCount >= 1 || booking.status !== 'CONFIRMED')) {
            throw conflict(
              'MOVE_NOT_ALLOWED',
              `A paid booking can be moved once, up to ${String(booking.cancelWindowHours)} hours before it starts.`,
            );
          }
          const startsAt = new Date(body.scheduledAt);
          if (!(await isBookableSlot(tx, business, booking.durationMins, startsAt, now))) {
            throw slotUnavailable();
          }
          const confirmed = paid !== null || business.instantBooking;
          updated = await moveToFreeSeat(tx, business, booking, {
            startsAt,
            endsAt: new Date(startsAt.getTime() + booking.durationMins * 60_000),
            status: confirmed ? 'CONFIRMED' : 'PENDING',
            respondBy: confirmed ? null : respondByFor(now, startsAt),
            ...remindersDue(startsAt, now),
            moveCount: booking.moveCount + 1,
            updatedAt: now,
          });
          await notify(
            tx,
            {
              userId: business.ownerId,
              type: 'BOOKING_RESCHEDULED',
              title: 'Booking moved',
              body: `${whoIsComing(customer, booking.guestName)} moved ${service.name} from ${formatAddisDateTime(booking.startsAt)} to ${formatAddisDateTime(startsAt)}.`,
              bookingId: booking.id,
            },
            now,
          );
        }
        if (!updated) throw bookingNotFound();
        const facts = await paymentFacts(tx, [updated.id]);
        return toCustomerBooking(updated, business, service, now, null, facts.get(updated.id));
      }),
    );
  }
}

/** Inserts a booking with a fresh reference, retrying the rare reference collision. */
/**
 * Inserts the booking into the first free chair. Each try is a savepoint: if someone else took
 * that chair a moment earlier (the database's no-overlap rule refuses it), the next free chair is
 * tried, so three people tapping the same time at a two-chair shop get two bookings, not one.
 */
export async function insertInFreeSeat(
  exec: Executor,
  business: Business,
  values: Omit<typeof bookings.$inferInsert, 'reference' | 'seat'>,
): Promise<Booking> {
  for (let attempt = 0; attempt <= business.capacity + 4; attempt++) {
    const [seat] = await freeSeatsAt(
      exec,
      business,
      values.startsAt,
      values.endsAt,
      undefined,
      values.partySize ?? 1,
    );
    if (seat === undefined) throw slotTaken();
    try {
      return await exec.transaction(async (sp) => {
        const [row] = await sp
          .insert(bookings)
          .values({ ...values, seat, reference: newReference() })
          .returning();
        if (!row) throw new Error('insert returned nothing');
        return row;
      });
    } catch (err) {
      if (isUniqueViolation(err, 'bookings_reference_unique')) continue;
      if (isExclusionViolation(err, 'bookings_no_overlap')) continue;
      throw err;
    }
  }
  throw slotTaken();
}

/** Moves a booking to a new time, in the first free chair there (same retry as above). */
async function moveToFreeSeat(
  exec: Executor,
  business: Business,
  booking: Booking,
  changes: { startsAt: Date; endsAt: Date } & Partial<typeof bookings.$inferInsert>,
): Promise<Booking | undefined> {
  for (let attempt = 0; attempt <= business.capacity; attempt++) {
    const [seat] = await freeSeatsAt(
      exec,
      business,
      changes.startsAt,
      changes.endsAt,
      booking.id,
      booking.partySize,
    );
    if (seat === undefined) throw slotTaken();
    try {
      return await exec.transaction(async (sp) => {
        const [row] = await sp
          .update(bookings)
          .set({ ...changes, seat })
          .where(eq(bookings.id, booking.id))
          .returning();
        return row;
      });
    } catch (err) {
      if (isExclusionViolation(err, 'bookings_no_overlap')) continue;
      throw err;
    }
  }
  throw slotTaken();
}
