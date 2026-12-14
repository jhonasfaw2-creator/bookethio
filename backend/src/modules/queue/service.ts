import { and, asc, eq, inArray, sql } from 'drizzle-orm';
import { z } from 'zod';
import type { AppDeps } from '../../app.js';
import {
  businesses,
  queueEntries,
  services,
  users,
  type Business,
  type QueueEntry,
  type User,
} from '../../db/schema.js';
import { AppError, conflict } from '../../lib/errors.js';
import { isUuid } from '../../lib/uuid.js';
import { insertInFreeSeat, mapSlotTaken } from '../bookings/booking.service.js';
import { notify } from '../notifications/service.js';
import { findVisibleBusiness } from '../providers/public.service.js';

/**
 * A live line for walk-in style businesses: customers join from the app, see their place and
 * an estimated wait, and are told when it's their turn. The business calls the next person,
 * seats them (a real booking in a free seat, so online bookings can't take it) or skips them.
 *
 * The wait is the service time of everyone ahead, shared across the business's seats. It is an
 * estimate, said as "about", and moves as the line does.
 */

export const MAX_IN_LINE = 30;
const ACTIVE = ['WAITING', 'CALLED'] as const;

export const queueView = z.object({
  open: z.boolean(),
  waiting: z.number().int(),
  waitMinutes: z.number().int(),
});
export const myPlace = z.object({
  entryId: z.string(),
  businessId: z.string(),
  businessName: z.string(),
  serviceName: z.string(),
  status: z.enum(['WAITING', 'CALLED']),
  /** 1 = next. */
  position: z.number().int(),
  waitMinutes: z.number().int(),
  joinedAt: z.string(),
});
export type MyPlace = z.infer<typeof myPlace>;
export const myPlacesResponse = z.object({ places: z.array(myPlace) });
export const lineEntry = z.object({
  id: z.string(),
  name: z.string(),
  phone: z.string(),
  serviceName: z.string(),
  durationMinutes: z.number().int(),
  status: z.enum(['WAITING', 'CALLED']),
  joinedAt: z.string(),
  calledAt: z.string().nullable(),
});
export const businessLineResponse = z.object({
  open: z.boolean(),
  entries: z.array(lineEntry),
});
export const joinBody = z.object({ serviceId: z.string().min(1) });
export const entryParams = z.object({ id: z.string() });
export const providerParams = z.object({ id: z.string() });
export const openBody = z.object({ open: z.boolean() });

const notFound = () => new AppError(404, 'QUEUE_ENTRY_NOT_FOUND', 'Not in this line any more');

export class QueueService {
  constructor(private readonly deps: AppDeps) {}

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  /** Everyone still in the line, first come first served, with their service length. */
  private async line(businessId: string) {
    return this.deps.db
      .select({ entry: queueEntries, minutes: services.durationMins, serviceName: services.name })
      .from(queueEntries)
      .innerJoin(services, eq(services.id, queueEntries.serviceId))
      .where(
        and(eq(queueEntries.businessId, businessId), inArray(queueEntries.status, [...ACTIVE])),
      )
      .orderBy(asc(queueEntries.joinedAt), asc(queueEntries.id));
  }

  private static wait(minutesAhead: number, seats: number): number {
    return Math.ceil(minutesAhead / Math.max(1, seats));
  }

  /** What anyone sees on the business page. */
  async publicView(businessId: string) {
    if (!isUuid(businessId)) throw new AppError(404, 'NOT_FOUND', 'Provider not found');
    const business = await findVisibleBusiness(this.deps.db, businessId);
    if (!business) throw new AppError(404, 'NOT_FOUND', 'Provider not found');
    const line = await this.line(business.id);
    const minutes = line.reduce((sum, r) => sum + r.minutes, 0);
    return {
      open: business.queueOpen,
      waiting: line.length,
      waitMinutes: QueueService.wait(minutes, business.capacity),
    };
  }

  async join(customer: User, businessId: string, serviceId: string): Promise<MyPlace> {
    if (!isUuid(businessId) || !isUuid(serviceId)) throw notFound();
    const now = this.now();
    await this.deps.db.transaction(async (tx) => {
      const [business] = await tx
        .select()
        .from(businesses)
        .where(eq(businesses.id, businessId))
        .for('update');
      if (!business) throw new AppError(404, 'NOT_FOUND', 'Provider not found');
      if (business.ownerId === customer.id) {
        throw conflict('OWN_BUSINESS', "You can't join your own line.");
      }
      if (!business.queueOpen) throw conflict('QUEUE_CLOSED', 'The line is closed right now.');
      const [service] = await tx
        .select()
        .from(services)
        .where(and(eq(services.id, serviceId), eq(services.businessId, businessId)));
      if (!service?.isActive) throw new AppError(404, 'SERVICE_NOT_FOUND', 'Service not found');
      const [n] = await tx
        .select({ n: sql<number>`count(*)::int` })
        .from(queueEntries)
        .where(
          and(eq(queueEntries.businessId, businessId), inArray(queueEntries.status, [...ACTIVE])),
        );
      if ((n?.n ?? 0) >= MAX_IN_LINE) {
        throw conflict('QUEUE_FULL', 'The line is full. Try again a little later.');
      }
      const inserted = await tx
        .insert(queueEntries)
        .values({ businessId, customerId: customer.id, serviceId, joinedAt: now })
        .onConflictDoNothing()
        .returning();
      if (inserted.length === 0) throw conflict('ALREADY_IN_LINE', "You're already in this line.");
    });
    const place = (await this.myPlaces(customer)).find((p) => p.businessId === businessId);
    if (!place) throw notFound();
    return place;
  }

  /** The lines this customer is in, with their place and wait. */
  async myPlaces(customer: User): Promise<MyPlace[]> {
    const mine = await this.deps.db
      .select({ entry: queueEntries, business: businesses, serviceName: services.name })
      .from(queueEntries)
      .innerJoin(businesses, eq(businesses.id, queueEntries.businessId))
      .innerJoin(services, eq(services.id, queueEntries.serviceId))
      .where(
        and(eq(queueEntries.customerId, customer.id), inArray(queueEntries.status, [...ACTIVE])),
      );
    const out: MyPlace[] = [];
    for (const m of mine) {
      const line = await this.line(m.business.id);
      const index = line.findIndex((r) => r.entry.id === m.entry.id);
      const ahead = line.slice(0, Math.max(0, index));
      out.push({
        entryId: m.entry.id,
        businessId: m.business.id,
        businessName: m.business.name,
        serviceName: m.serviceName,
        status: m.entry.status as 'WAITING' | 'CALLED',
        position: index + 1,
        waitMinutes:
          m.entry.status === 'CALLED'
            ? 0
            : QueueService.wait(
                ahead.reduce((s, r) => s + r.minutes, 0),
                m.business.capacity,
              ),
        joinedAt: m.entry.joinedAt.toISOString(),
      });
    }
    return out;
  }

  async leave(customer: User, entryId: string): Promise<void> {
    if (!isUuid(entryId)) throw notFound();
    const left = await this.deps.db
      .update(queueEntries)
      .set({ status: 'LEFT', endedAt: this.now() })
      .where(
        and(
          eq(queueEntries.id, entryId),
          eq(queueEntries.customerId, customer.id),
          inArray(queueEntries.status, [...ACTIVE]),
        ),
      )
      .returning();
    if (left.length === 0) throw notFound();
  }

  /** The business's own line, with names and numbers. */
  async businessLine(business: Business) {
    const rows = await this.deps.db
      .select({
        entry: queueEntries,
        minutes: services.durationMins,
        serviceName: services.name,
        name: users.name,
        phone: users.phone,
      })
      .from(queueEntries)
      .innerJoin(services, eq(services.id, queueEntries.serviceId))
      .innerJoin(users, eq(users.id, queueEntries.customerId))
      .where(
        and(eq(queueEntries.businessId, business.id), inArray(queueEntries.status, [...ACTIVE])),
      )
      .orderBy(asc(queueEntries.joinedAt), asc(queueEntries.id));
    return {
      open: business.queueOpen,
      entries: rows.map((r) => ({
        id: r.entry.id,
        name: r.name ?? 'Customer',
        phone: r.phone,
        serviceName: r.serviceName,
        durationMinutes: r.minutes,
        status: r.entry.status as 'WAITING' | 'CALLED',
        joinedAt: r.entry.joinedAt.toISOString(),
        calledAt: r.entry.calledAt?.toISOString() ?? null,
      })),
    };
  }

  async setOpen(business: Business, open: boolean) {
    await this.deps.db
      .update(businesses)
      .set({ queueOpen: open, updatedAt: this.now() })
      .where(eq(businesses.id, business.id));
    return this.businessLine({ ...business, queueOpen: open });
  }

  private async entryOf(business: Business, id: string): Promise<QueueEntry> {
    if (!isUuid(id)) throw notFound();
    const [entry] = await this.deps.db
      .select()
      .from(queueEntries)
      .where(
        and(
          eq(queueEntries.id, id),
          eq(queueEntries.businessId, business.id),
          inArray(queueEntries.status, [...ACTIVE]),
        ),
      );
    if (!entry) throw notFound();
    return entry;
  }

  /** "It's your turn": the customer is told to come in. */
  async call(business: Business, id: string) {
    const entry = await this.entryOf(business, id);
    const now = this.now();
    await this.deps.db.transaction(async (tx) => {
      await tx
        .update(queueEntries)
        .set({ status: 'CALLED', calledAt: now })
        .where(eq(queueEntries.id, entry.id));
      await notify(
        tx,
        {
          userId: entry.customerId,
          type: 'QUEUE_CALLED',
          title: "It's your turn",
          body: `${business.name} is ready for you. Please come in now.`,
          bookingId: null,
        },
        now,
      );
    });
    return this.businessLine(business);
  }

  /** They sit down: a booking starting now in a free seat, so the time isn't booked online. */
  async seat(business: Business, id: string) {
    const entry = await this.entryOf(business, id);
    const now = this.now();
    const [service] = await this.deps.db
      .select()
      .from(services)
      .where(eq(services.id, entry.serviceId));
    if (!service) throw notFound();
    await mapSlotTaken(() =>
      this.deps.db.transaction(async (tx) => {
        const booking = await insertInFreeSeat(tx, business, {
          customerId: entry.customerId,
          businessId: business.id,
          serviceId: service.id,
          source: 'QUEUE',
          startsAt: now,
          endsAt: new Date(now.getTime() + service.durationMins * 60_000),
          status: 'IN_PROGRESS',
          respondBy: null,
          depositSantim: 0,
          cancelWindowHours: business.cancelWindowHours,
          priceSantim: service.priceSantim,
          durationMins: service.durationMins,
        });
        await tx
          .update(queueEntries)
          .set({ status: 'SEATED', endedAt: now, bookingId: booking.id })
          .where(eq(queueEntries.id, entry.id));
      }),
    );
    return this.businessLine(business);
  }

  /** They didn't come when called: off the line, and told. */
  async skip(business: Business, id: string) {
    const entry = await this.entryOf(business, id);
    const now = this.now();
    await this.deps.db.transaction(async (tx) => {
      await tx
        .update(queueEntries)
        .set({ status: 'SKIPPED', endedAt: now })
        .where(eq(queueEntries.id, entry.id));
      await notify(
        tx,
        {
          userId: entry.customerId,
          type: 'QUEUE_SKIPPED',
          title: 'You missed your turn',
          body: `${business.name} moved on to the next person. You can join the line again.`,
          bookingId: null,
        },
        now,
      );
    });
    return this.businessLine(business);
  }
}
