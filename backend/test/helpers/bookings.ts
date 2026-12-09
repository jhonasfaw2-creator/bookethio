import { eq } from 'drizzle-orm';
import { bookings, businesses, services, type BookingStatus } from '../../src/db/schema.js';
import type { TestApp } from './app.js';
import { createBusiness, type TestBusiness } from './providers.js';
import { createUser } from './users.js';

/** A provider (with the onboarding fixture's business) plus the ids of its two services. */
export async function providerWithServices(
  t: TestApp,
  overrides: Record<string, unknown> = {},
  opts: { instantBooking?: boolean } = {},
): Promise<TestBusiness & { haircutId: string; fadeId: string }> {
  const provider = await createBusiness(t, overrides);
  if (opts.instantBooking) {
    await t.db
      .update(businesses)
      .set({ instantBooking: true })
      .where(eq(businesses.id, provider.business.id));
  }
  const rows = await t.db
    .select()
    .from(services)
    .where(eq(services.businessId, provider.business.id));
  const id = (name: string) => {
    const row = rows.find((s) => s.name === name);
    if (!row) throw new Error(`no service ${name}`);
    return row.id;
  };
  return { ...provider, haircutId: id('Haircut'), fadeId: id('Skin Fade') };
}

let refCounter = 0;

/** Puts a booking straight into the database, skipping every rule. For setting up a scene. */
export async function insertBooking(
  t: TestApp,
  values: {
    businessId: string;
    serviceId: string;
    start: Date;
    durationMins?: number;
    status?: BookingStatus;
    customerId?: string;
  },
) {
  const customerId =
    values.customerId ?? (await createUser(t, { role: 'CUSTOMER', name: 'Walk-in' })).id;
  const durationMins = values.durationMins ?? 30;
  refCounter += 1;
  const [row] = await t.db
    .insert(bookings)
    .values({
      reference: `BE-T${String(refCounter).padStart(5, '0')}`,
      customerId,
      businessId: values.businessId,
      serviceId: values.serviceId,
      startsAt: values.start,
      endsAt: new Date(values.start.getTime() + durationMins * 60_000),
      status: values.status ?? 'CONFIRMED',
      priceSantim: 15000,
      durationMins,
    })
    .returning();
  if (!row) throw new Error('insertBooking failed');
  return row;
}

/** "HH:mm" Addis time on 2026-12-dd, as a Date. The test clock starts Tue Dec 8 12:00 Addis. */
export function addisTime(dd: number, hhmm: string, month = 11): Date {
  const [h = 0, m = 0] = hhmm.split(':').map(Number);
  return new Date(Date.UTC(2026, month, dd, h - 3, m));
}

/** `POST /bookings` the way the app sends it. */
export function bookSlot(
  t: TestApp,
  token: string,
  body: { providerId: string; serviceId: string; scheduledAt: Date } & Record<string, unknown>,
) {
  return t.app.inject({
    method: 'POST',
    url: '/bookings',
    headers: { authorization: `Bearer ${token}` },
    payload: { ...body, scheduledAt: body.scheduledAt.toISOString() },
  });
}
