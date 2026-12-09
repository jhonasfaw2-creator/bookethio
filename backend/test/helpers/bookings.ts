import { eq } from 'drizzle-orm';
import { bookings, services, type BookingStatus } from '../../src/db/schema.js';
import type { TestApp } from './app.js';
import { createBusiness, type TestBusiness } from './providers.js';
import { createUser } from './users.js';

/** A provider (with the onboarding fixture's business) plus the ids of its two services. */
export async function providerWithServices(
  t: TestApp,
  overrides: Record<string, unknown> = {},
): Promise<TestBusiness & { haircutId: string; fadeId: string }> {
  const provider = await createBusiness(t, overrides);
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
