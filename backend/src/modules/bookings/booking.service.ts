import { randomInt } from 'node:crypto';
import { and, count, desc, eq, gt, inArray } from 'drizzle-orm';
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
  PENDING: 'pending',
  CONFIRMED: 'confirmed',
  IN_PROGRESS: 'confirmed',
  COMPLETED: 'completed',
  CANCELLED: 'cancelled',
  NO_SHOW: 'cancelled',
  DECLINED: 'declined',
  EXPIRED: 'expired',
};

export function toCustomerBooking(
  b: Booking,
  business: Pick<Business, 'id' | 'name' | 'location'>,
  service: Pick<Service, 'id' | 'name'>,
  now: Date,
  review: { rating: number; comment: string | null } | null = null,
): CustomerBooking {
  return {
    id: b.id,
    reference: b.reference,
    status: CUSTOMER_STATUS[b.status],
    scheduledAt: b.startsAt.toISOString(),
    priceETB: santimToEtb(b.priceSantim),
    notes: b.notes,
    provider: { id: business.id, name: business.name, location: business.location },
    service: { id: service.id, name: service.name, durationMinutes: b.durationMins },
    guestName: b.guestName,
    guestPhone: b.guestPhone,
    canReview: isReviewable(b, review !== null, now),
    review,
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

export const bookingNotFound = () => new AppError(404, 'BOOKING_NOT_FOUND', 'Booking not found');
export const invalidTransition = () =>
  conflict('INVALID_STATUS_TRANSITION', "This booking can't be changed that way any more.");

/** Statuses a customer may still cancel or move, before the start time. */
const CUSTOMER_CHANGEABLE: readonly BookingStatus[] = ['PENDING', 'CONFIRMED'];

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
    const row = await insertInFreeSeat(tx, business, {
      customerId: customer.id,
      businessId: business.id,
      serviceId: service.id,
      startsAt,
      endsAt: new Date(startsAt.getTime() + service.durationMins * 60_000),
      status: business.instantBooking ? 'CONFIRMED' : 'PENDING',
      respondBy: business.instantBooking ? null : respondByFor(now, startsAt),
      ...remindersDue(startsAt, now),
      priceSantim: service.priceSantim,
      durationMins: service.durationMins,
      notes: body.notes === undefined || body.notes === '' ? null : body.notes,
      guestName,
      guestPhone: body.guestPhone ? normalizeEthiopianPhone(body.guestPhone) : null,
    });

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
      .where(eq(bookings.customerId, customer.id))
      .orderBy(desc(bookings.startsAt), desc(bookings.createdAt))
      .limit(100);
    const reviewed = await reviewsByBooking(this.deps.db, customer.id);
    const now = this.now();
    return rows.map((r) =>
      toCustomerBooking(r.booking, r.business, r.service, now, reviewed.get(r.booking.id) ?? null),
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

        let updated: Booking | undefined;
        if (body.scheduledAt === undefined) {
          [updated] = await tx
            .update(bookings)
            .set({ status: 'CANCELLED', cancelledBy: 'CUSTOMER', updatedAt: now })
            .where(eq(bookings.id, booking.id))
            .returning();
          await notify(
            tx,
            {
              userId: business.ownerId,
              type: 'BOOKING_CANCELLED',
              title: 'Booking cancelled',
              body: `${whoIsComing(customer, booking.guestName)} cancelled ${service.name} on ${formatAddisDateTime(booking.startsAt)}.`,
              bookingId: booking.id,
            },
            now,
          );
        } else {
          const startsAt = new Date(body.scheduledAt);
          if (!(await isBookableSlot(tx, business, booking.durationMins, startsAt, now))) {
            throw slotUnavailable();
          }
          updated = await moveToFreeSeat(tx, business, booking, {
            startsAt,
            endsAt: new Date(startsAt.getTime() + booking.durationMins * 60_000),
            status: business.instantBooking ? 'CONFIRMED' : 'PENDING',
            respondBy: business.instantBooking ? null : respondByFor(now, startsAt),
            ...remindersDue(startsAt, now),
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
        return toCustomerBooking(updated, business, service, now);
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
async function insertInFreeSeat(
  exec: Executor,
  business: Business,
  values: Omit<typeof bookings.$inferInsert, 'reference' | 'seat'>,
): Promise<Booking> {
  for (let attempt = 0; attempt <= business.capacity + 4; attempt++) {
    const [seat] = await freeSeatsAt(exec, business, values.startsAt, values.endsAt);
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
    const [seat] = await freeSeatsAt(exec, business, changes.startsAt, changes.endsAt, booking.id);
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
