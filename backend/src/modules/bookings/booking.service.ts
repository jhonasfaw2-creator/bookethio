import { randomInt } from 'node:crypto';
import { and, count, eq, gt, inArray } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import type { Executor } from '../../db/client.js';
import {
  ACTIVE_STATUSES,
  bookings,
  type Booking,
  type BookingStatus,
  type Business,
  type Service,
  type User,
} from '../../db/schema.js';
import { formatAddisDateTime } from '../../lib/clock-time.js';
import { isExclusionViolation, isUniqueViolation } from '../../lib/db-errors.js';
import { conflict } from '../../lib/errors.js';
import { santimToEtb } from '../../lib/money.js';
import { normalizeEthiopianPhone } from '../../lib/phone.js';
import { notify } from '../notifications/service.js';
import { findBookable, isBookableSlot } from './availability.service.js';
import type { CreateBookingBody, CustomerBooking } from './schemas.js';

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
};

export function toCustomerBooking(
  b: Booking,
  business: Pick<Business, 'id' | 'name' | 'location'>,
  service: Pick<Service, 'id' | 'name'>,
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

  async create(customer: User, body: CreateBookingBody): Promise<CustomerBooking> {
    const now = this.now();
    const startsAt = new Date(body.scheduledAt);
    return mapSlotTaken(() =>
      this.deps.db.transaction(async (tx) => {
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
        const row = await insertWithReference(tx, {
          customerId: customer.id,
          businessId: business.id,
          serviceId: service.id,
          startsAt,
          endsAt: new Date(startsAt.getTime() + service.durationMins * 60_000),
          status: business.instantBooking ? 'CONFIRMED' : 'PENDING',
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
        return toCustomerBooking(row, business, service);
      }),
    );
  }
}

/** Inserts a booking with a fresh reference, retrying the rare reference collision. */
async function insertWithReference(
  exec: Executor,
  values: Omit<typeof bookings.$inferInsert, 'reference'>,
): Promise<Booking> {
  for (let attempt = 0; ; attempt++) {
    try {
      // A savepoint, so a reference collision doesn't abort the whole transaction.
      return await exec.transaction(async (sp) => {
        const [row] = await sp
          .insert(bookings)
          .values({ ...values, reference: newReference() })
          .returning();
        if (!row) throw new Error('insert returned nothing');
        return row;
      });
    } catch (err) {
      if (attempt < 4 && isUniqueViolation(err, 'bookings_reference_unique')) continue;
      throw err;
    }
  }
}
