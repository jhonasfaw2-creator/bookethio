import { count, eq, sql, sum } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import { bookings, businesses, users } from '../../db/schema.js';
import { santimToEtb } from '../../lib/money.js';
import { nowFrom } from '../../lib/now.js';
import { single } from '../../lib/rows.js';
import { recentActivity } from './audit.js';
import { APP_STATUS, loadAdminBookings } from './bookings.service.js';
import { loadBusinesses } from './businesses.service.js';
import type { AdminStats } from './schemas.js';

const WEEK_MS = 7 * 24 * 60 * 60 * 1000;

/** The admin home screen and the reports screen. Each number is one aggregate query. */
export class AdminOverviewService {
  constructor(private readonly deps: AppDeps) {}

  async stats(): Promise<AdminStats> {
    const { db } = this.deps;
    // Raw SQL needs the time as text; postgres-js doesn't serialise a Date inside sql``.
    const weekAgo = new Date(nowFrom(this.deps).getTime() - WEEK_MS).toISOString();
    const noRow = new Error('aggregate returned no row');
    const [userRows, businessRows, bookingRows] = await Promise.all([
      db
        .select({
          total: count(),
          newThisWeek: sql<number>`count(*) filter (where ${users.createdAt} > ${weekAgo}::timestamptz)::int`,
        })
        .from(users),
      db
        .select({
          // Same rule as the public listing: new or verified, with an active owner.
          active: sql<number>`count(*) filter (where ${businesses.status} in ('PENDING', 'APPROVED') and ${users.isActive})::int`,
          pending: sql<number>`count(*) filter (where ${businesses.status} = 'PENDING')::int`,
          newThisWeek: sql<number>`count(*) filter (where ${businesses.createdAt} > ${weekAgo}::timestamptz)::int`,
        })
        .from(businesses)
        .innerJoin(users, eq(users.id, businesses.ownerId)),
      db
        .select({
          total: count(),
          revenueSantim: sql<number>`coalesce(${sum(bookings.priceSantim)} filter (where ${bookings.status} = 'COMPLETED'), 0)::int`,
        })
        .from(bookings),
    ]);
    const u = single(userRows, noRow);
    const b = single(businessRows, noRow);
    const k = single(bookingRows, noRow);
    return {
      totalUsers: u.total,
      activeBusinesses: b.active,
      totalBookings: k.total,
      pendingVerifications: b.pending,
      totalRevenueETB: santimToEtb(k.revenueSantim),
      newUsersThisWeek: u.newThisWeek,
      newBusinessesThisWeek: b.newThisWeek,
    };
  }

  async overview() {
    const { db } = this.deps;
    const [stats, recentBookings, pendingBusinesses, activity] = await Promise.all([
      this.stats(),
      loadAdminBookings(db, undefined, { limit: 10, offset: 0 }, 'created'),
      loadBusinesses(db, eq(businesses.status, 'PENDING'), { limit: 10, offset: 0 }, 'oldest'),
      recentActivity(db, 10),
    ]);
    return { stats, recentBookings, pendingBusinesses, recentActivity: activity };
  }

  async reports() {
    const { db } = this.deps;
    const [stats, byStatus, activity] = await Promise.all([
      this.stats(),
      db.select({ status: bookings.status, n: count() }).from(bookings).groupBy(bookings.status),
      recentActivity(db, 20),
    ]);
    const bookingStatuses = { pending: 0, confirmed: 0, completed: 0, cancelled: 0 };
    for (const row of byStatus) {
      const key = APP_STATUS[row.status].toLowerCase() as keyof typeof bookingStatuses;
      bookingStatuses[key] += row.n;
    }
    return { stats, bookingStatuses, recentActivity: activity };
  }
}
