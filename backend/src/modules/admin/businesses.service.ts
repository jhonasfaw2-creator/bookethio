import { and, asc, count, desc, eq, ilike, inArray, isNull, type SQL } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import type { Executor } from '../../db/client.js';
import {
  bookings,
  businesses,
  categories,
  services,
  users,
  workingHours,
  type BusinessStatus,
  type User,
} from '../../db/schema.js';
import { minutesToHhmm } from '../../lib/clock-time.js';
import { notFound } from '../../lib/errors.js';
import { containsPattern } from '../../lib/like.js';
import { santimToEtb } from '../../lib/money.js';
import { nowFrom } from '../../lib/now.js';
import { single } from '../../lib/rows.js';
import { isUuid } from '../../lib/uuid.js';
import { recordAudit } from './audit.js';
import type { AdminBusinessResponse, BusinessesQuery } from './schemas.js';

const hhmmOrNull = (m: number | null) => (m === null ? null : minutesToHhmm(m));

/** Loads businesses with everything the admin screen shows, in four queries for the whole page. */
export async function loadBusinesses(
  exec: Executor,
  where: SQL | undefined,
  page: { limit: number; offset: number },
  order: 'newest' | 'oldest' = 'newest',
): Promise<AdminBusinessResponse[]> {
  const rows = await exec
    .select({ business: businesses, categoryName: categories.name, owner: users })
    .from(businesses)
    .innerJoin(categories, eq(categories.id, businesses.categoryId))
    .innerJoin(users, eq(users.id, businesses.ownerId))
    .where(where)
    .orderBy(
      ...(order === 'newest'
        ? [desc(businesses.createdAt), desc(businesses.id)]
        : [asc(businesses.createdAt), asc(businesses.id)]),
    )
    .limit(page.limit)
    .offset(page.offset);
  const ids = rows.map((r) => r.business.id);
  if (ids.length === 0) return [];

  const [offered, hours, counts] = await Promise.all([
    exec
      .select()
      .from(services)
      .where(and(inArray(services.businessId, ids), isNull(services.deletedAt)))
      .orderBy(asc(services.priceSantim), asc(services.name)),
    exec
      .select()
      .from(workingHours)
      .where(inArray(workingHours.businessId, ids))
      .orderBy(asc(workingHours.dayOfWeek)),
    exec
      .select({ businessId: bookings.businessId, n: count() })
      .from(bookings)
      .where(inArray(bookings.businessId, ids))
      .groupBy(bookings.businessId),
  ]);
  const bookingCount = new Map(counts.map((c) => [c.businessId, c.n]));

  return rows.map(({ business: b, categoryName, owner }) => ({
    id: b.id,
    name: b.name,
    category: categoryName,
    location: b.location,
    ownerName: owner.name ?? '',
    phone: b.phone,
    rating: b.ratingAvg,
    bookingCount: bookingCount.get(b.id) ?? 0,
    status: b.status,
    registeredAt: b.createdAt.toISOString(),
    description: b.description,
    ownerEmail: null,
    ownerPhone: owner.phone,
    services: offered
      .filter((s) => s.businessId === b.id)
      .map((s) => ({
        id: s.id,
        name: s.name,
        durationMins: s.durationMins,
        priceETB: santimToEtb(s.priceSantim),
        isActive: s.isActive,
      })),
    workingHours: hours
      .filter((h) => h.businessId === b.id)
      .map((h) => ({
        dayOfWeek: h.dayOfWeek,
        openTime: minutesToHhmm(h.openMin),
        closeTime: minutesToHhmm(h.closeMin),
        breakStart: hhmmOrNull(h.breakStartMin),
        breakEnd: hhmmOrNull(h.breakEndMin),
      })),
  }));
}

/** Reviewing businesses and changing their status (approve, reject, suspend). */
export class AdminBusinessesService {
  constructor(private readonly deps: AppDeps) {}

  list(query: BusinessesQuery): Promise<AdminBusinessResponse[]> {
    const filters: SQL[] = [];
    if (query.status) filters.push(eq(businesses.status, query.status));
    if (query.q) filters.push(ilike(businesses.name, containsPattern(query.q)));
    return loadBusinesses(this.deps.db, and(...filters), query);
  }

  async setStatus(admin: User, id: string, status: BusinessStatus): Promise<AdminBusinessResponse> {
    if (!isUuid(id)) throw notFound('Business not found');
    const now = nowFrom(this.deps);
    return this.deps.db.transaction(async (tx) => {
      const [current] = await tx
        .select()
        .from(businesses)
        .where(eq(businesses.id, id))
        .for('update');
      if (!current) throw notFound('Business not found');
      if (current.status !== status) {
        await tx.update(businesses).set({ status, updatedAt: now }).where(eq(businesses.id, id));
        await recordAudit(
          tx,
          {
            adminId: admin.id,
            action: 'BUSINESS_STATUS_CHANGED',
            entityType: 'BUSINESS',
            entityId: id,
            details: { from: current.status, to: status },
          },
          now,
        );
      }
      return single(
        await loadBusinesses(tx, eq(businesses.id, id), { limit: 1, offset: 0 }),
        notFound('Business not found'),
      );
    });
  }
}
