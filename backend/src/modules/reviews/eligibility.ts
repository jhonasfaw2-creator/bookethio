import { eq } from 'drizzle-orm';
import type { Executor } from '../../db/client.js';
import { reviews } from '../../db/schema.js';
import { REVIEW_WINDOW_DAYS } from './schemas.js';

const DAY_MS = 24 * 60 * 60_000;

/** Fresha's rule: completed visits only, within 30 days of the visit. */
export function isReviewable(
  booking: { status: string; endsAt: Date },
  hasReview: boolean,
  now: Date,
): boolean {
  return (
    booking.status === 'COMPLETED' &&
    !hasReview &&
    now.getTime() - booking.endsAt.getTime() < REVIEW_WINDOW_DAYS * DAY_MS
  );
}

/** For the customer's booking list: which bookings have a review, and what it says. */
export async function reviewsByBooking(
  exec: Executor,
  customerId: string,
): Promise<Map<string, { rating: number; comment: string | null }>> {
  const rows = await exec
    .select({ bookingId: reviews.bookingId, rating: reviews.rating, comment: reviews.comment })
    .from(reviews)
    .where(eq(reviews.customerId, customerId));
  return new Map(rows.map((r) => [r.bookingId, { rating: r.rating, comment: r.comment }]));
}
