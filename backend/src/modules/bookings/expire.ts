import { and, eq, inArray, lte } from 'drizzle-orm';
import type { Db } from '../../db/client.js';
import { bookings, businesses, services } from '../../db/schema.js';
import { formatAddisDateTime } from '../../lib/clock-time.js';
import { notify } from '../notifications/service.js';

/** How long a provider has to answer a request (Airbnb gives hosts 24 hours, then it expires). */
export const REQUEST_RESPONSE_HOURS = 24;

/** When a request made (or moved) at `now` for `startsAt` must be answered by. */
export function respondByFor(now: Date, startsAt: Date): Date {
  const dayLater = new Date(now.getTime() + REQUEST_RESPONSE_HOURS * 3_600_000);
  return dayLater < startsAt ? dayLater : startsAt;
}

/** True when a request is past its respond-by time and can no longer be accepted. */
export function isOverdue(b: { status: string; respondBy: Date | null }, now: Date): boolean {
  return b.status === 'PENDING' && b.respondBy !== null && b.respondBy <= now;
}

/**
 * Expires every request nobody answered in time, which frees its slot, and tells each customer.
 * Safe to run on two servers at once: a row another run already expired no longer matches the
 * `status = 'PENDING'` check (Postgres re-checks it after waiting for the other update), so each
 * request is expired, and its customer told, exactly once. Returns how many expired.
 */
export async function expireRequests(deps: { db: Db }, now: Date): Promise<number> {
  return deps.db.transaction(async (tx) => {
    const expired = await tx
      .update(bookings)
      .set({ status: 'EXPIRED', updatedAt: now })
      .where(and(eq(bookings.status, 'PENDING'), lte(bookings.respondBy, now)))
      .returning();
    if (expired.length === 0) return 0;

    const names = await tx
      .select({ id: bookings.id, business: businesses.name, service: services.name })
      .from(bookings)
      .innerJoin(businesses, eq(businesses.id, bookings.businessId))
      .innerJoin(services, eq(services.id, bookings.serviceId))
      .where(
        inArray(
          bookings.id,
          expired.map((b) => b.id),
        ),
      );
    const byId = new Map(names.map((n) => [n.id, n]));
    for (const b of expired) {
      const n = byId.get(b.id);
      await notify(
        tx,
        {
          userId: b.customerId,
          type: 'BOOKING_EXPIRED',
          title: 'Request not answered',
          body: `${n?.business ?? 'The business'} didn't answer your request for ${n?.service ?? 'your booking'} on ${formatAddisDateTime(b.startsAt)}. The time is free again: you can book another time or another place.`,
          bookingId: b.id,
        },
        now,
      );
    }
    return expired.length;
  });
}
