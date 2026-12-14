import { and, asc, desc, eq, exists, gt, ilike, inArray, isNull, sql, type SQL } from 'drizzle-orm';
import { displayCategory } from './business.service.js';
import type { AppDeps } from '../../app.js';
import type { Executor } from '../../db/client.js';
import { businesses, categories, offers, services, users, type Business } from '../../db/schema.js';
import { notFound } from '../../lib/errors.js';
import { santimToEtb } from '../../lib/money.js';
import { containsPattern as contains } from '../../lib/like.js';
import { isUuid } from '../../lib/uuid.js';
import { todayHours, type HourSpan } from './hours.service.js';
import type { ListProvidersQuery, ProviderDetail, ProviderListItem } from './schemas.js';
import { depositFor } from '../payments/deposit.js';
import { paymentsOn } from '../payments/service.js';
import { nextFreeStarts } from '../bookings/next-free.js';

export const bookableService = and(eq(services.isActive, true), isNull(services.deletedAt));

/** Businesses customers may see: new or verified (§15), with an active owner. */
export const visibleBusiness = (extra: (SQL | undefined)[] = []) =>
  and(inArray(businesses.status, ['PENDING', 'APPROVED']), eq(users.isActive, true), ...extra);

/** A business customers can see and book, or null. A malformed id is simply not found. */
export async function findVisibleBusiness(db: Executor, id: string): Promise<Business | null> {
  if (!isUuid(id)) return null;
  const [row] = await db
    .select({ business: businesses })
    .from(businesses)
    .innerJoin(users, eq(users.id, businesses.ownerId))
    .where(visibleBusiness([eq(businesses.id, id)]));
  return row?.business ?? null;
}

/**
 * What customers can browse: new and verified businesses (§15) whose owner's account is active
 * and that offer at least one bookable service.
 */
/** How many "average" reviews every business starts with in the rating sort. */
export const RATING_PRIOR_REVIEWS = 5;

/**
 * A business's rating pulled toward the average of all reviews, strongly when it has few reviews
 * and barely when it has many (Bayesian average; Evan Miller, Algolia). One 5-star review no
 * longer outranks two hundred at 4.8.
 */
function bayesianRating(): SQL {
  const mean = sql`(select coalesce(sum(b2.rating_avg * b2.rating_count) / nullif(sum(b2.rating_count), 0), 0) from businesses b2)`;
  return sql`((${RATING_PRIOR_REVIEWS} * ${mean} + ${businesses.ratingAvg} * ${businesses.ratingCount}) / (${RATING_PRIOR_REVIEWS} + ${businesses.ratingCount}))`;
}

export class PublicProvidersService {
  constructor(private readonly deps: AppDeps) {}

  private priced() {
    return this.deps.db
      .select({
        businessId: services.businessId,
        minPrice: sql<number>`min(${services.priceSantim})::int`.as('min_price'),
        minDuration: sql<number>`min(${services.durationMins})::int`.as('min_duration'),
      })
      .from(services)
      .where(bookableService)
      .groupBy(services.businessId)
      .as('priced');
  }

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  private visible(extra: (SQL | undefined)[] = []) {
    return visibleBusiness(extra);
  }

  async list(query: ListProvidersQuery): Promise<{ providers: ProviderListItem[]; total: number }> {
    const { db } = this.deps;
    const priced = this.priced();
    const filters: (SQL | undefined)[] = [];
    if (query.category) filters.push(eq(businesses.categoryId, query.category));
    if (query.location) filters.push(ilike(businesses.location, contains(query.location)));
    if (query.atHome) {
      filters.push(
        exists(
          db
            .select({ one: sql`1` })
            .from(services)
            .where(
              and(
                eq(services.businessId, businesses.id),
                bookableService,
                eq(services.atHome, true),
              ),
            ),
        ),
      );
    }
    if (query.q) {
      const pattern = contains(query.q);
      const serviceMatch = db
        .select({ one: sql`1` })
        .from(services)
        .where(
          and(
            eq(services.businessId, businesses.id),
            bookableService,
            ilike(services.name, pattern),
          ),
        );
      filters.push(sql`(${ilike(businesses.name, pattern)} or ${exists(serviceMatch)})`);
    }
    const where = this.visible(filters);
    const near = query.near;
    // Haversine distance in km (Earth radius 6371 km); null for a business with no spot.
    const distance = near
      ? sql<number | null>`(6371 * 2 * asin(sqrt(
          power(sin(radians((${businesses.latitude} - ${near.lat}) / 2)), 2) +
          cos(radians(${near.lat})) * cos(radians(${businesses.latitude})) *
          power(sin(radians((${businesses.longitude} - ${near.lng}) / 2)), 2)
        )))`
      : sql<number | null>`null::float8`;

    const order = {
      recent: [sql`(${businesses.status} = 'APPROVED') desc`, desc(businesses.createdAt)],
      rating: [
        sql`(${businesses.ratingCount} > 0) desc`,
        desc(bayesianRating()),
        desc(businesses.ratingCount),
        desc(businesses.createdAt),
      ],
      price: [asc(priced.minPrice), desc(businesses.createdAt)],
      popular: [desc(businesses.ratingCount), desc(businesses.createdAt)],
      // Without the customer's spot, "near" falls back to the popular order.
      near: near
        ? [sql`${distance} asc nulls last`, desc(businesses.ratingCount)]
        : [desc(businesses.ratingCount), desc(businesses.createdAt)],
    }[query.sort];

    const base = () =>
      db
        .select({
          business: businesses,
          categoryName: categories.name,
          minPrice: priced.minPrice,
          minDuration: priced.minDuration,
          distanceKm: distance,
        })
        .from(businesses)
        .innerJoin(priced, eq(priced.businessId, businesses.id))
        .innerJoin(users, eq(users.id, businesses.ownerId))
        .innerJoin(categories, eq(categories.id, businesses.categoryId));

    const [rows, counted] = await Promise.all([
      base()
        .where(where)
        .orderBy(...order, asc(businesses.id))
        .limit(query.limit)
        .offset(query.offset),
      db
        .select({ total: sql<number>`count(*)::int` })
        .from(businesses)
        .innerJoin(priced, eq(priced.businessId, businesses.id))
        .innerJoin(users, eq(users.id, businesses.ownerId))
        .where(where),
    ]);
    const [hours, free] = await Promise.all([
      todayHours(
        db,
        rows.map((r) => r.business.id),
        this.now(),
      ),
      nextFreeStarts(
        db,
        rows.map((r) => ({ business: r.business, durationMins: r.minDuration })),
        this.now(),
      ),
    ]);
    return {
      providers: rows.map((r) =>
        toListItem(
          r.business,
          r.categoryName,
          r.minPrice,
          hours.get(r.business.id),
          free.get(r.business.id),
          r.distanceKm,
        ),
      ),
      total: counted[0]?.total ?? 0,
    };
  }

  /** The business behind a share link (`/b/:slug`), as `detail` shows it. */
  async detailBySlug(slug: string): Promise<ProviderDetail> {
    const [row] = await this.deps.db
      .select({ id: businesses.id })
      .from(businesses)
      .innerJoin(users, eq(users.id, businesses.ownerId))
      .where(visibleBusiness([eq(businesses.slug, slug.toLowerCase())]));
    if (!row) throw notFound('Provider not found');
    return this.detail(row.id);
  }

  async detail(id: string): Promise<ProviderDetail> {
    if (!isUuid(id)) throw notFound('Provider not found');
    const { db } = this.deps;
    const priced = this.priced();
    const [row] = await db
      .select({
        business: businesses,
        categoryName: categories.name,
        minPrice: priced.minPrice,
        minDuration: priced.minDuration,
      })
      .from(businesses)
      .innerJoin(priced, eq(priced.businessId, businesses.id))
      .innerJoin(users, eq(users.id, businesses.ownerId))
      .innerJoin(categories, eq(categories.id, businesses.categoryId))
      .where(this.visible([eq(businesses.id, id)]));
    if (!row) throw notFound('Provider not found');

    const offered = await db
      .select()
      .from(services)
      .where(and(eq(services.businessId, id), bookableService))
      .orderBy(asc(services.priceSantim), asc(services.name));
    const b = row.business;
    const paying = paymentsOn(this.deps.payments);
    return {
      ...toListItem(
        b,
        row.categoryName,
        row.minPrice,
        (await todayHours(db, [b.id], this.now())).get(b.id),
        (
          await nextFreeStarts(db, [{ business: b, durationMins: row.minDuration }], this.now())
        ).get(b.id),
      ),
      description: b.description,
      phone: b.phone,
      fullAddress: b.fullAddress,
      homeFeeETB: santimToEtb(b.homeFeeSantim),
      takesGifts: b.chapaSubaccountRef !== null && paying,
      loyalty:
        b.loyaltyEvery !== null && b.loyaltyReward !== null
          ? { every: b.loyaltyEvery, reward: b.loyaltyReward }
          : null,
      offers: (
        await db
          .select()
          .from(offers)
          .where(and(eq(offers.businessId, b.id), gt(offers.endsAt, this.now())))
          .orderBy(desc(offers.createdAt))
      ).map((o) => ({
        id: o.id,
        title: o.title,
        details: o.details,
        endsAt: o.endsAt.toISOString(),
      })),
      cancellationPolicy: b.cancellationPolicy,
      gallery: b.gallery,
      cancelWindowHours: b.cancelWindowHours,
      services: offered.map((s) => {
        const deposit = paying ? depositFor(s.priceSantim, b) : 0;
        return {
          id: s.id,
          name: s.name,
          description: s.description,
          durationMinutes: s.durationMins,
          priceETB: santimToEtb(s.priceSantim),
          depositETB: deposit > 0 ? santimToEtb(deposit) : null,
          isPremium: s.isPremium,
          included: s.isPremium ? s.included : [],
          atHome: s.atHome,
        };
      }),
    };
  }
}

/** The business's pinned spot, or null. */
export function spotOf(b: Pick<Business, 'latitude' | 'longitude'>): {
  lat: number;
  lng: number;
} | null {
  return b.latitude !== null && b.longitude !== null ? { lat: b.latitude, lng: b.longitude } : null;
}

function toListItem(
  b: Business,
  categoryName: string,
  minPriceSantim: number,
  hours: HourSpan = { openTime: null, closeTime: null },
  nextFree: Date | null = null,
  distanceKm: number | null = null,
): ProviderListItem {
  return {
    id: b.id,
    name: b.name,
    logoUrl: b.logoUrl,
    coverUrl: b.coverUrl,
    isVerified: b.status === 'APPROVED',
    rating: b.ratingAvg,
    reviewCount: b.ratingCount,
    location: b.location,
    startingPriceETB: santimToEtb(minPriceSantim),
    categoryId: b.categoryId,
    categoryName: displayCategory(b, categoryName),
    openTime: hours.openTime,
    closeTime: hours.closeTime,
    nextFreeAt: nextFree?.toISOString() ?? null,
    distanceKm: distanceKm === null ? null : Math.round(distanceKm * 10) / 10,
    coords: spotOf(b),
    slug: b.slug,
  };
}
