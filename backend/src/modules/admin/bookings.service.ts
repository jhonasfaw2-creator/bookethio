import { and, desc, eq, ilike, inArray, or, type SQL } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import type { Executor } from '../../db/client.js';
import { bookings, businesses, services, users, type BookingStatus } from '../../db/schema.js';
import { containsPattern } from '../../lib/like.js';
import { santimToEtb } from '../../lib/money.js';
import type { AdminBookingResponse, BookingsQuery } from './schemas.js';

type AppStatus = AdminBookingResponse['status'];

/** The app's admin screens know four statuses: in progress shows as confirmed, no-show as cancelled. */
export const APP_STATUS: Record<BookingStatus, AppStatus> = {
  PENDING: 'PENDING',
  CONFIRMED: 'CONFIRMED',
  IN_PROGRESS: 'CONFIRMED',
  COMPLETED: 'COMPLETED',
  CANCELLED: 'CANCELLED',
  NO_SHOW: 'CANCELLED',
};

const INTERNAL: Record<AppStatus, BookingStatus[]> = {
  PENDING: ['PENDING'],
  CONFIRMED: ['CONFIRMED', 'IN_PROGRESS'],
  COMPLETED: ['COMPLETED'],
  CANCELLED: ['CANCELLED', 'NO_SHOW'],
};

/** Bookings with their customer, business and service, newest scheduled time first. */
export async function loadAdminBookings(
  exec: Executor,
  where: SQL | undefined,
  page: { limit: number; offset: number },
  order: 'scheduled' | 'created' = 'scheduled',
): Promise<AdminBookingResponse[]> {
  const rows = await exec
    .select({
      booking: bookings,
      customer: users,
      business: businesses,
      serviceName: services.name,
    })
    .from(bookings)
    .innerJoin(users, eq(users.id, bookings.customerId))
    .innerJoin(businesses, eq(businesses.id, bookings.businessId))
    .innerJoin(services, eq(services.id, bookings.serviceId))
    .where(where)
    .orderBy(
      desc(order === 'scheduled' ? bookings.startsAt : bookings.createdAt),
      desc(bookings.id),
    )
    .limit(page.limit)
    .offset(page.offset);
  return rows.map(({ booking: b, customer, business, serviceName }) => ({
    id: b.id,
    reference: b.reference,
    customerName: customer.name ?? '',
    businessName: business.name,
    serviceName,
    amountETB: santimToEtb(b.priceSantim),
    scheduledAt: b.startsAt.toISOString(),
    status: APP_STATUS[b.status],
    customerPhone: customer.phone,
    providerPhone: business.phone,
    durationMinutes: b.durationMins,
    notes: b.notes,
  }));
}

/** Every booking on the platform, for support and oversight. */
export class AdminBookingsService {
  constructor(private readonly deps: AppDeps) {}

  list(query: BookingsQuery): Promise<AdminBookingResponse[]> {
    const filters: SQL[] = [];
    if (query.status) filters.push(inArray(bookings.status, INTERNAL[query.status]));
    if (query.q) {
      const pattern = containsPattern(query.q);
      const match = or(
        ilike(bookings.reference, pattern),
        ilike(users.name, pattern),
        ilike(businesses.name, pattern),
      );
      if (match) filters.push(match);
    }
    return loadAdminBookings(this.deps.db, and(...filters), query);
  }
}
