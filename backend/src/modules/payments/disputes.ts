import { eq } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import { noShowDisputes, type User } from '../../db/schema.js';
import { formatAddisDateTime } from '../../lib/clock-time.js';
import { isUniqueViolation } from '../../lib/db-errors.js';
import { conflict } from '../../lib/errors.js';
import { lockBooking } from '../bookings/booking.service.js';
import { notify } from '../notifications/service.js';
import { paidPaymentOf } from './service.js';
import { disputeDeadline } from './views.js';

const cannotDispute = () =>
  conflict(
    'DISPUTE_NOT_ALLOWED',
    'Only a paid booking marked as a no-show can be disputed, within a day.',
  );
const alreadyDisputed = () =>
  conflict('DISPUTE_EXISTS', 'You already disputed this booking. We will let you know.');

/**
 * A customer says they were not a no-show (decision 28). Allowed once, for a paid booking, within
 * a day of it being marked. The deposit stays where it is until an admin decides; the business is
 * told so it can answer.
 */
export async function openDispute(
  deps: AppDeps,
  customer: User,
  bookingId: string,
  reason: string,
): Promise<void> {
  const now = deps.now?.() ?? new Date();
  await deps.db.transaction(async (tx) => {
    const { booking, business, service } = await lockBooking(tx, bookingId, {
      customerId: customer.id,
    });
    if (booking.status !== 'NO_SHOW' || !booking.noShowAt) throw cannotDispute();
    if (now >= disputeDeadline(booking.noShowAt)) throw cannotDispute();
    if (!(await paidPaymentOf(tx, booking.id))) throw cannotDispute();
    const existing = await tx
      .select({ id: noShowDisputes.id })
      .from(noShowDisputes)
      .where(eq(noShowDisputes.bookingId, booking.id));
    if (existing.length > 0) throw alreadyDisputed();
    try {
      await tx
        .insert(noShowDisputes)
        .values({ bookingId: booking.id, reason, createdAt: now, updatedAt: now });
    } catch (err) {
      if (isUniqueViolation(err)) throw alreadyDisputed();
      throw err;
    }
    await notify(
      tx,
      {
        userId: business.ownerId,
        type: 'NO_SHOW_DISPUTED',
        title: 'No-show disputed',
        body: `${booking.reference}: the customer says they came to the ${service.name} on ${formatAddisDateTime(booking.startsAt)}. BOTA will look at it and let you know.`,
        bookingId: booking.id,
      },
      now,
    );
  });
}
