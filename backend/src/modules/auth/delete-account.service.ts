import { and, eq, gt, inArray } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import type { Executor } from '../../db/client.js';
import {
  ACTIVE_STATUSES,
  bookings,
  businesses,
  idempotencyKeys,
  notificationPrefs,
  notifications,
  refreshTokens,
  reviews,
  services,
  users,
  type User,
  deviceTokens,
} from '../../db/schema.js';
import { formatAddisDateTime } from '../../lib/clock-time.js';
import { forbidden } from '../../lib/errors.js';
import { keyOf } from '../../lib/photos/store.js';
import { notify } from '../notifications/service.js';
import { recomputeRating } from '../reviews/service.js';

/**
 * Deletes a person's account (Apple App Review 5.1.1(v), Google Play account-deletion policy).
 *
 * Bookings are shared records: the business needs its history, the customer theirs. So the
 * person is erased instead of the row: name, phone and photo are gone, notes they wrote are
 * cleared, every session ends, and the phone number is free to sign up again as somebody new.
 * Upcoming bookings are cancelled so nobody waits for a visit that won't happen.
 */
export async function deleteAccount(deps: AppDeps, user: User): Promise<void> {
  if (user.role === 'ADMIN') {
    throw forbidden('ADMIN_CANNOT_DELETE', 'Admin accounts are removed by another admin.');
  }
  const now = deps.now?.() ?? new Date();

  await deps.db.transaction(async (tx) => {
    const upcoming = and(inArray(bookings.status, [...ACTIVE_STATUSES]), gt(bookings.endsAt, now));

    await tx
      .update(bookings)
      .set({ status: 'CANCELLED', cancelledBy: 'CUSTOMER', updatedAt: now })
      .where(and(eq(bookings.customerId, user.id), upcoming));
    await tx
      .update(bookings)
      .set({ notes: null, guestName: null, guestPhone: null, updatedAt: now })
      .where(eq(bookings.customerId, user.id));

    const [business] = await tx.select().from(businesses).where(eq(businesses.ownerId, user.id));
    if (business) await closeBusiness(tx, business.id, business.name, now);

    // Reviews are the person's own words: they go too, and the ratings are corrected.
    const reviewed = await tx
      .delete(reviews)
      .where(eq(reviews.customerId, user.id))
      .returning({ businessId: reviews.businessId });
    for (const businessId of new Set(reviewed.map((r) => r.businessId))) {
      await recomputeRating(tx, businessId);
    }

    await tx.delete(refreshTokens).where(eq(refreshTokens.userId, user.id));
    await tx.delete(deviceTokens).where(eq(deviceTokens.userId, user.id));
    await tx.delete(notifications).where(eq(notifications.userId, user.id));
    await tx.delete(notificationPrefs).where(eq(notificationPrefs.userId, user.id));
    await tx.delete(idempotencyKeys).where(eq(idempotencyKeys.userId, user.id));
    await tx
      .update(users)
      .set({
        // Not a phone number, so it can never match a login; unique because the id is.
        phone: `deleted:${user.id}`,
        name: null,
        photoUrl: null,
        isActive: false,
        tokenVersion: user.tokenVersion + 1,
        updatedAt: now,
      })
      .where(eq(users.id, user.id));
  });

  // The photo file goes once the database no longer points at it.
  const photoKey = keyOf(user.photoUrl);
  if (photoKey) await deps.photos?.remove(photoKey);
}

/** Hides the business and tells each customer with an upcoming visit that it's cancelled. */
async function closeBusiness(tx: Executor, businessId: string, name: string, now: Date) {
  await tx
    .update(businesses)
    .set({ status: 'SUSPENDED', acceptingBookings: false, updatedAt: now })
    .where(eq(businesses.id, businessId));

  const cancelled = await tx
    .update(bookings)
    .set({ status: 'CANCELLED', cancelledBy: 'PROVIDER', updatedAt: now })
    .where(
      and(
        eq(bookings.businessId, businessId),
        inArray(bookings.status, [...ACTIVE_STATUSES]),
        gt(bookings.endsAt, now),
      ),
    )
    .returning();

  for (const booking of cancelled) {
    const [service] = await tx
      .select({ name: services.name })
      .from(services)
      .where(eq(services.id, booking.serviceId));
    await notify(
      tx,
      {
        userId: booking.customerId,
        type: 'BOOKING_CANCELLED',
        title: 'Booking cancelled',
        body: `${name} closed on BookEthio and cancelled your ${service?.name ?? 'booking'} on ${formatAddisDateTime(booking.startsAt)}.`,
        bookingId: booking.id,
      },
      now,
    );
  }
}
