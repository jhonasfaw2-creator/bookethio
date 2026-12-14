import { and, desc, eq, sql } from 'drizzle-orm';
import { z } from 'zod';
import type { AppDeps } from '../../app.js';
import { bookings, customerNotes, services, users, type Business } from '../../db/schema.js';
import { AppError } from '../../lib/errors.js';
import { santimToEtb } from '../../lib/money.js';
import { normalizeEthiopianPhone } from '../../lib/phone.js';
import { loyaltyFor, loyaltyView } from '../growth/service.js';

/**
 * A business's customers, made from its own bookings: one entry per phone number, because the
 * same person books online and walks in. A walk-in who left no number is not a customer
 * anyone can come back to, so it isn't listed. The business already sees these phone numbers
 * on each booking; nothing new is shared.
 */

export const customerSummary = z.object({
  phone: z.string(),
  name: z.string(),
  visits: z.number().int(),
  upcoming: z.number().int(),
  noShows: z.number().int(),
  spentETB: z.number(),
  lastVisitAt: z.string().nullable(),
  nextVisitAt: z.string().nullable(),
  note: z.string().nullable(),
});
export type CustomerSummary = z.infer<typeof customerSummary>;
export const customersResponse = z.object({ customers: z.array(customerSummary) });

export const customerVisit = z.object({
  id: z.string(),
  serviceName: z.string(),
  start: z.string(),
  status: z.string(),
  priceETB: z.number(),
  walkIn: z.boolean(),
});
export const customerDetailResponse = customerSummary.extend({
  history: z.array(customerVisit),
  /** Where they stand on the loyalty card; null when the business has none. */
  loyalty: loyaltyView.nullable(),
});
export const customerPhoneParams = z.object({ phone: z.string().max(20) });
export const customerNoteBody = z.object({ note: z.string().trim().max(1000) });

const HOLD = sql`'AWAITING_PAYMENT'`;

export class CustomerService {
  constructor(private readonly deps: AppDeps) {}

  /** The phone a booking belongs to: the guest's, else the account holder's. */
  private phoneOf() {
    return sql<string>`coalesce(${bookings.guestPhone}, ${users.phone})`;
  }

  /** Bookings that count for a customer: not a time still held for payment, not a no-number walk-in. */
  private counted(businessId: string) {
    return and(
      eq(bookings.businessId, businessId),
      sql`${bookings.status} <> ${HOLD}`,
      sql`not (${bookings.source} = 'WALK_IN' and ${bookings.guestPhone} is null)`,
    );
  }

  async list(business: Business, now: Date): Promise<CustomerSummary[]> {
    const phone = this.phoneOf();
    // Raw SQL parameters go to the driver as text; a Date there is refused.
    const at = now.toISOString();
    const rows = await this.deps.db
      .select({
        phone,
        name: sql<string>`(array_agg(coalesce(${bookings.guestName}, ${users.name}, 'Customer') order by ${bookings.startsAt} desc))[1]`,
        visits: sql<number>`count(*) filter (where ${bookings.status} = 'COMPLETED')::int`,
        upcoming: sql<number>`count(*) filter (where ${bookings.status} in ('PENDING','CONFIRMED','IN_PROGRESS') and ${bookings.endsAt} > ${at}::timestamptz)::int`,
        noShows: sql<number>`count(*) filter (where ${bookings.status} = 'NO_SHOW')::int`,
        spent: sql<number>`coalesce(sum(${bookings.priceSantim}) filter (where ${bookings.status} = 'COMPLETED'), 0)::int`,
        last: sql<Date | null>`max(${bookings.startsAt}) filter (where ${bookings.status} = 'COMPLETED')`,
        next: sql<Date | null>`min(${bookings.startsAt}) filter (where ${bookings.status} in ('PENDING','CONFIRMED') and ${bookings.startsAt} > ${at}::timestamptz)`,
      })
      .from(bookings)
      .innerJoin(users, eq(users.id, bookings.customerId))
      .where(this.counted(business.id))
      .groupBy(phone)
      .orderBy(desc(sql`max(${bookings.startsAt})`))
      .limit(500);
    const notes = new Map(
      (
        await this.deps.db
          .select({ phone: customerNotes.phone, note: customerNotes.note })
          .from(customerNotes)
          .where(eq(customerNotes.businessId, business.id))
      ).map((n) => [n.phone, n.note]),
    );
    return rows.map((r) => ({
      phone: r.phone,
      name: r.name,
      visits: r.visits,
      upcoming: r.upcoming,
      noShows: r.noShows,
      spentETB: santimToEtb(r.spent),
      lastVisitAt: r.last ? new Date(r.last).toISOString() : null,
      nextVisitAt: r.next ? new Date(r.next).toISOString() : null,
      note: notes.get(r.phone) ?? null,
    }));
  }

  async detail(business: Business, rawPhone: string, now: Date) {
    const phone = normalizeEthiopianPhone(rawPhone);
    const summary = phone
      ? (await this.list(business, now)).find((c) => c.phone === phone)
      : undefined;
    if (!phone || !summary) throw new AppError(404, 'CUSTOMER_NOT_FOUND', 'Customer not found');
    const history = await this.deps.db
      .select({ booking: bookings, serviceName: services.name })
      .from(bookings)
      .innerJoin(users, eq(users.id, bookings.customerId))
      .innerJoin(services, eq(services.id, bookings.serviceId))
      .where(and(this.counted(business.id), sql`${this.phoneOf()} = ${phone}`))
      .orderBy(desc(bookings.startsAt))
      .limit(100);
    return {
      ...summary,
      loyalty: await loyaltyFor(this.deps.db, business, phone),
      history: history.map(({ booking: b, serviceName }) => ({
        id: b.id,
        serviceName,
        start: b.startsAt.toISOString(),
        status: b.status,
        priceETB: santimToEtb(b.priceSantim),
        walkIn: b.source === 'WALK_IN',
      })),
    };
  }

  /** Saves the business's private note; an empty note removes it. */
  async setNote(business: Business, rawPhone: string, note: string, now: Date): Promise<void> {
    const phone = normalizeEthiopianPhone(rawPhone);
    if (!phone) throw new AppError(404, 'CUSTOMER_NOT_FOUND', 'Customer not found');
    if (note === '') {
      await this.deps.db
        .delete(customerNotes)
        .where(and(eq(customerNotes.businessId, business.id), eq(customerNotes.phone, phone)));
      return;
    }
    await this.deps.db
      .insert(customerNotes)
      .values({ businessId: business.id, phone, note, updatedAt: now })
      .onConflictDoUpdate({
        target: [customerNotes.businessId, customerNotes.phone],
        set: { note, updatedAt: now },
      });
  }
}
