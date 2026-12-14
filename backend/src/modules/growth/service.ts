import { and, desc, eq, gt, inArray, lt, sql } from 'drizzle-orm';
import { z } from 'zod';
import type { AppDeps } from '../../app.js';
import type { Db, Executor } from '../../db/client.js';
import {
  bookings,
  businesses,
  categories,
  comeBackSent,
  loyaltyRedemptions,
  offers,
  users,
  type Business,
  type User,
} from '../../db/schema.js';
import { AppError, conflict } from '../../lib/errors.js';
import { isUuid } from '../../lib/uuid.js';
import { notify } from '../notifications/service.js';
import { visibleBusiness } from '../providers/public.service.js';

/**
 * Growth tools a business turns on itself:
 * - a loyalty card ("every 5 visits = a free haircut"), counted from completed visits;
 * - offers shown on its page and on Home until they end;
 * - come-back reminders to customers who haven't returned after a few weeks.
 * Rewards and offers are honoured at the business; BOTA only shows and counts them.
 */

export const loyaltyView = z.object({
  every: z.number().int(),
  reward: z.string(),
  /** Completed visits since the last reward. */
  progress: z.number().int(),
  due: z.boolean(),
});
export type LoyaltyView = z.infer<typeof loyaltyView>;

export const offerView = z.object({
  id: z.string(),
  title: z.string(),
  details: z.string().nullable(),
  endsAt: z.string(),
});
export const offerBody = z.object({
  title: z.string().trim().min(3).max(60),
  details: z
    .string()
    .trim()
    .max(200)
    .optional()
    .transform((v) => (v === '' ? undefined : v)),
  /** Last day, 1 to 60 days ahead. */
  days: z.number().int().min(1).max(60),
});
export const homeOffer = offerView.extend({
  businessId: z.string(),
  businessName: z.string(),
  categoryName: z.string(),
});
export const offerIdParams = z.object({ id: z.string() });

const MAX_OFFERS = 3;

/** Completed visits a phone has had at a business (guest bookings count for the guest). */
async function completedVisits(exec: Executor, businessId: string, phone: string) {
  const [row] = await exec
    .select({ n: sql<number>`count(*)::int` })
    .from(bookings)
    .innerJoin(users, eq(users.id, bookings.customerId))
    .where(
      and(
        eq(bookings.businessId, businessId),
        eq(bookings.status, 'COMPLETED'),
        sql`coalesce(${bookings.guestPhone}, ${users.phone}) = ${phone}`,
      ),
    );
  return row?.n ?? 0;
}

async function lastRedeemedAt(exec: Executor, businessId: string, phone: string) {
  const [row] = await exec
    .select({ at: sql<number | null>`max(${loyaltyRedemptions.atVisits})` })
    .from(loyaltyRedemptions)
    .where(and(eq(loyaltyRedemptions.businessId, businessId), eq(loyaltyRedemptions.phone, phone)));
  return row?.at ?? 0;
}

/** Where a phone stands on a business's loyalty card, or null when the card is off. */
export async function loyaltyFor(
  exec: Executor,
  business: Pick<Business, 'id' | 'loyaltyEvery' | 'loyaltyReward'>,
  phone: string,
): Promise<LoyaltyView | null> {
  if (business.loyaltyEvery === null || business.loyaltyReward === null) return null;
  const progress =
    (await completedVisits(exec, business.id, phone)) -
    (await lastRedeemedAt(exec, business.id, phone));
  return {
    every: business.loyaltyEvery,
    reward: business.loyaltyReward,
    progress: Math.max(0, progress),
    due: progress >= business.loyaltyEvery,
  };
}

/**
 * Call after a booking is completed: tells the customer when this visit filled their card.
 * Walk-ins kept under the owner's account have no customer to tell.
 */
export async function afterVisitCompleted(
  exec: Executor,
  business: Business,
  booking: { customerId: string; guestPhone: string | null; source: string },
  customerPhone: string,
  now: Date,
): Promise<void> {
  if (booking.source === 'WALK_IN') return;
  const card = await loyaltyFor(exec, business, booking.guestPhone ?? customerPhone);
  if (!card || card.progress !== card.every) return;
  await notify(
    exec,
    {
      userId: booking.customerId,
      type: 'LOYALTY_REWARD',
      title: 'Your loyalty card is full',
      body: `You've earned ${card.reward} at ${business.name}. Ask for it on your next visit.`,
      bookingId: null,
    },
    now,
  );
}

export class GrowthService {
  constructor(private readonly deps: AppDeps) {}

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  async myLoyalty(customer: User, businessId: string): Promise<LoyaltyView | null> {
    if (!isUuid(businessId)) return null;
    const [business] = await this.deps.db
      .select()
      .from(businesses)
      .where(eq(businesses.id, businessId));
    if (!business) return null;
    return loyaltyFor(this.deps.db, business, customer.phone);
  }

  /** The business hands over the reward; the card starts again. */
  async redeem(business: Business, phone: string): Promise<LoyaltyView> {
    const card = await loyaltyFor(this.deps.db, business, phone);
    if (!card) throw conflict('LOYALTY_OFF', 'Turn on a loyalty card first.');
    if (!card.due) throw conflict('LOYALTY_NOT_DUE', 'This customer has no reward yet.');
    const visits = await completedVisits(this.deps.db, business.id, phone);
    await this.deps.db
      .insert(loyaltyRedemptions)
      .values({ businessId: business.id, phone, atVisits: visits, createdAt: this.now() });
    const after = await loyaltyFor(this.deps.db, business, phone);
    if (!after) throw conflict('LOYALTY_OFF', 'Turn on a loyalty card first.');
    return after;
  }

  async activeOffers(businessId: string) {
    const rows = await this.deps.db
      .select()
      .from(offers)
      .where(and(eq(offers.businessId, businessId), gt(offers.endsAt, this.now())))
      .orderBy(desc(offers.createdAt));
    return rows.map((o) => ({
      id: o.id,
      title: o.title,
      details: o.details,
      endsAt: o.endsAt.toISOString(),
    }));
  }

  async addOffer(business: Business, body: z.infer<typeof offerBody>) {
    if ((await this.activeOffers(business.id)).length >= MAX_OFFERS) {
      throw conflict('TOO_MANY_OFFERS', `Up to ${String(MAX_OFFERS)} offers at a time.`);
    }
    const now = this.now();
    await this.deps.db.insert(offers).values({
      businessId: business.id,
      title: body.title,
      details: body.details ?? null,
      endsAt: new Date(now.getTime() + body.days * 86_400_000),
      createdAt: now,
    });
    return this.activeOffers(business.id);
  }

  async removeOffer(business: Business, id: string) {
    if (!isUuid(id)) throw new AppError(404, 'OFFER_NOT_FOUND', 'Offer not found');
    const gone = await this.deps.db
      .delete(offers)
      .where(and(eq(offers.id, id), eq(offers.businessId, business.id)))
      .returning();
    if (gone.length === 0) throw new AppError(404, 'OFFER_NOT_FOUND', 'Offer not found');
    return this.activeOffers(business.id);
  }

  /** Offers on Home: the newest from businesses customers can see. */
  async homeOffers() {
    const rows = await this.deps.db
      .select({ offer: offers, business: businesses, categoryName: categories.name })
      .from(offers)
      .innerJoin(businesses, eq(businesses.id, offers.businessId))
      .innerJoin(users, eq(users.id, businesses.ownerId))
      .innerJoin(categories, eq(categories.id, businesses.categoryId))
      .where(visibleBusiness([gt(offers.endsAt, this.now())]))
      .orderBy(desc(offers.createdAt))
      .limit(20);
    return rows.map((r) => ({
      id: r.offer.id,
      title: r.offer.title,
      details: r.offer.details,
      endsAt: r.offer.endsAt.toISOString(),
      businessId: r.business.id,
      businessName: r.business.name,
      categoryName: r.business.customCategory ?? r.categoryName,
    }));
  }
}

/**
 * The come-back job: for each business that turned reminders on, customers whose last visit
 * (completed, booked through the app) was that many weeks ago, with nothing booked since, get
 * one "it's been a while" notice per visit. In-app and push only, so it costs nothing.
 */
export async function sendComeBackReminders(deps: { db: Db }, now: Date): Promise<number> {
  const due = await deps.db
    .select({ booking: bookings, business: businesses })
    .from(bookings)
    .innerJoin(businesses, eq(businesses.id, bookings.businessId))
    .where(
      and(
        sql`${businesses.comeBackWeeks} is not null`,
        eq(bookings.status, 'COMPLETED'),
        inArray(bookings.source, ['ONLINE', 'QUEUE']),
        lt(
          bookings.endsAt,
          sql`${now.toISOString()}::timestamptz - make_interval(weeks => ${businesses.comeBackWeeks}::int)`,
        ),
        // Their latest visit there: no later booking of any kind.
        sql`not exists (select 1 from ${bookings} later where later.business_id = ${bookings.businessId} and later.customer_id = ${bookings.customerId} and later.starts_at > ${bookings.startsAt})`,
        sql`not exists (select 1 from ${comeBackSent} where ${comeBackSent.bookingId} = ${bookings.id})`,
        // Only recent enough to matter: never a reminder for a visit years ago.
        gt(bookings.endsAt, sql`${now.toISOString()}::timestamptz - interval '30 weeks'`),
      ),
    )
    .limit(100);
  for (const { booking, business } of due) {
    await deps.db.transaction(async (tx) => {
      const inserted = await tx
        .insert(comeBackSent)
        .values({ bookingId: booking.id, sentAt: now })
        .onConflictDoNothing()
        .returning();
      if (inserted.length === 0) return;
      await notify(
        tx,
        {
          userId: booking.customerId,
          type: 'COME_BACK',
          title: `Time for another visit?`,
          body: `It's been a while since your last visit to ${business.name}. Book your next one in a few taps.`,
          bookingId: null,
        },
        now,
      );
    });
  }
  return due.length;
}
