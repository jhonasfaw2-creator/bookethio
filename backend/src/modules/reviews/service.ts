import { and, count, desc, eq, isNull, max, sql } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import type { Executor } from '../../db/client.js';
import {
  businesses,
  reviewReports,
  reviews,
  users,
  type Review,
  type User,
} from '../../db/schema.js';
import { recordAudit } from '../admin/audit.js';
import { AppError, conflict } from '../../lib/errors.js';
import { isUuid } from '../../lib/uuid.js';
import { lockBooking } from '../bookings/booking.service.js';
import { findVisibleBusiness } from '../providers/public.service.js';
import { businessNotFound } from '../providers/business.service.js';
import { isReviewable } from './eligibility.js';
import {
  HIDE_AFTER_REPORTS,
  type CreateReviewBody,
  type ReportedReview,
  type ReviewResponse,
} from './schemas.js';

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
      // Hidden reviews (reported, or hidden by an admin) leave the rating too.
      ratingAvg: sql`coalesce((select round(avg(${reviews.rating})::numeric, 1) from ${reviews} where ${reviews.businessId} = ${businessId} and ${reviews.hiddenAt} is null), 0)`,
      ratingCount: sql`(select count(*) from ${reviews} where ${reviews.businessId} = ${businessId} and ${reviews.hiddenAt} is null)::int`,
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
    const mine = and(eq(reviews.businessId, business.id), isNull(reviews.hiddenAt));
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

  /**
   * Someone reports a review. Once per person (a second report changes nothing). After
   * [HIDE_AFTER_REPORTS] different people, it is hidden until an admin decides.
   */
  async report(reporter: User, reviewId: string, reason: string): Promise<void> {
    if (!isUuid(reviewId)) throw reviewNotFound();
    const now = this.now();
    await this.deps.db.transaction(async (tx) => {
      const [review] = await tx
        .select()
        .from(reviews)
        .where(eq(reviews.id, reviewId))
        .for('update');
      if (!review) throw reviewNotFound();
      await tx
        .insert(reviewReports)
        .values({ reviewId, reporterId: reporter.id, reason, createdAt: now })
        .onConflictDoNothing();
      const [n] = await tx
        .select({ n: count() })
        .from(reviewReports)
        .where(eq(reviewReports.reviewId, reviewId));
      if (review.hiddenAt === null && (n?.n ?? 0) >= HIDE_AFTER_REPORTS) {
        await tx.update(reviews).set({ hiddenAt: now }).where(eq(reviews.id, reviewId));
        await recomputeRating(tx, review.businessId);
      }
    });
  }

  /** Reviews with reports still waiting for a decision, most reported first. */
  async reported(): Promise<ReportedReview[]> {
    const rows = await this.deps.db
      .select({
        review: reviews,
        author: users.name,
        businessName: businesses.name,
        reports: count(reviewReports.id),
        reasons: sql<string[]>`array_agg(distinct ${reviewReports.reason})`,
        last: max(reviewReports.createdAt),
      })
      .from(reviewReports)
      .innerJoin(reviews, eq(reviews.id, reviewReports.reviewId))
      .innerJoin(users, eq(users.id, reviews.customerId))
      .innerJoin(businesses, eq(businesses.id, reviews.businessId))
      .groupBy(reviews.id, users.name, businesses.name)
      .orderBy(desc(count(reviewReports.id)), desc(max(reviewReports.createdAt)))
      .limit(100);
    return rows.map((r) => ({
      id: r.review.id,
      businessId: r.review.businessId,
      businessName: r.businessName,
      authorName: shortName(r.author),
      rating: r.review.rating,
      comment: r.review.comment,
      hidden: r.review.hiddenAt !== null,
      reports: r.reports,
      reasons: r.reasons,
      lastReportedAt: (r.last ?? r.review.createdAt).toISOString(),
    }));
  }

  /** An admin hides a review or keeps it; either way its reports are settled. */
  async moderate(admin: User, reviewId: string, hidden: boolean): Promise<void> {
    if (!isUuid(reviewId)) throw reviewNotFound();
    const now = this.now();
    await this.deps.db.transaction(async (tx) => {
      const [review] = await tx
        .update(reviews)
        .set({ hiddenAt: hidden ? now : null })
        .where(eq(reviews.id, reviewId))
        .returning();
      if (!review) throw reviewNotFound();
      await tx.delete(reviewReports).where(eq(reviewReports.reviewId, reviewId));
      await recomputeRating(tx, review.businessId);
      await recordAudit(
        tx,
        {
          adminId: admin.id,
          action: hidden ? 'REVIEW_HIDDEN' : 'REVIEW_KEPT',
          entityType: 'REVIEW',
          entityId: reviewId,
        },
        now,
      );
    });
  }
}
