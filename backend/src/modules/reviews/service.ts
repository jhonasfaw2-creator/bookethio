import { and, count, desc, eq, sql } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import type { Executor } from '../../db/client.js';
import { businesses, reviews, users, type Review, type User } from '../../db/schema.js';
import { AppError, conflict } from '../../lib/errors.js';
import { isUuid } from '../../lib/uuid.js';
import { lockBooking } from '../bookings/booking.service.js';
import { findVisibleBusiness } from '../providers/public.service.js';
import { businessNotFound } from '../providers/business.service.js';
import { isReviewable } from './eligibility.js';
import type { CreateReviewBody, ReviewResponse } from './schemas.js';

const notReviewable = () =>
  conflict('NOT_REVIEWABLE', 'Only completed visits from the last 30 days can be reviewed.');
const reviewNotFound = () => new AppError(404, 'REVIEW_NOT_FOUND', 'Review not found');

/** "Selam Tesfaye" → "Selam T.": enough to trust a review, not enough to find the person. */
export function shortName(name: string | null): string {
  const parts = (name ?? '').trim().split(/\s+/).filter(Boolean);
  const [first, ...rest] = parts;
  if (!first) return 'Customer';
  const last = rest.at(-1);
  return last ? `${first} ${last.charAt(0).toUpperCase()}.` : first;
}

function toReview(r: Review, authorName: string | null): ReviewResponse {
  return {
    id: r.id,
    authorName: shortName(authorName),
    rating: r.rating,
    comment: r.comment,
    reply: r.reply,
    createdAt: r.createdAt.toISOString(),
  };
}

/** Puts the business's average and count back in step with its reviews. */
export async function recomputeRating(exec: Executor, businessId: string): Promise<void> {
  await exec
    .update(businesses)
    .set({
      ratingAvg: sql`coalesce((select round(avg(${reviews.rating})::numeric, 1) from ${reviews} where ${reviews.businessId} = ${businessId}), 0)`,
      ratingCount: sql`(select count(*) from ${reviews} where ${reviews.businessId} = ${businessId})::int`,
    })
    .where(eq(businesses.id, businessId));
}

export class ReviewService {
  constructor(private readonly deps: AppDeps) {}

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  async create(customer: User, bookingId: string, body: CreateReviewBody): Promise<ReviewResponse> {
    const now = this.now();
    return this.deps.db.transaction(async (tx) => {
      const { booking } = await lockBooking(tx, bookingId, { customerId: customer.id });
      const [existing] = await tx
        .select({ id: reviews.id })
        .from(reviews)
        .where(eq(reviews.bookingId, booking.id));
      if (existing) throw conflict('ALREADY_REVIEWED', 'You already reviewed this visit.');
      if (!isReviewable(booking, false, now)) throw notReviewable();

      const [row] = await tx
        .insert(reviews)
        .values({
          bookingId: booking.id,
          businessId: booking.businessId,
          customerId: customer.id,
          rating: body.rating,
          comment: body.comment,
          createdAt: now,
        })
        .returning();
      if (!row) throw new Error('review insert failed');
      await recomputeRating(tx, booking.businessId);
      return toReview(row, customer.name);
    });
  }

  async listForBusiness(businessId: string, limit: number, offset: number) {
    const business = await findVisibleBusiness(this.deps.db, businessId);
    if (!business) throw businessNotFound();
    const mine = eq(reviews.businessId, business.id);
    const [rows, [total]] = await Promise.all([
      this.deps.db
        .select({ review: reviews, name: users.name })
        .from(reviews)
        .innerJoin(users, eq(users.id, reviews.customerId))
        .where(mine)
        .orderBy(desc(reviews.createdAt), desc(reviews.id))
        .limit(limit)
        .offset(offset),
      this.deps.db.select({ n: count() }).from(reviews).where(mine),
    ]);
    return { reviews: rows.map((r) => toReview(r.review, r.name)), total: total?.n ?? 0 };
  }

  async reply(owner: User, reviewId: string, text: string): Promise<ReviewResponse> {
    if (!isUuid(reviewId)) throw reviewNotFound();
    const now = this.now();
    return this.deps.db.transaction(async (tx) => {
      const [found] = await tx
        .select({ review: reviews, name: users.name })
        .from(reviews)
        .innerJoin(businesses, eq(businesses.id, reviews.businessId))
        .innerJoin(users, eq(users.id, reviews.customerId))
        .where(and(eq(reviews.id, reviewId), eq(businesses.ownerId, owner.id)))
        .for('update', { of: reviews });
      if (!found) throw reviewNotFound();
      if (found.review.reply !== null) {
        throw conflict('ALREADY_REPLIED', 'You already replied to this review.');
      }
      const [updated] = await tx
        .update(reviews)
        .set({ reply: text, repliedAt: now })
        .where(eq(reviews.id, reviewId))
        .returning();
      if (!updated) throw reviewNotFound();
      return toReview(updated, found.name);
    });
  }
}
