import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { buildTestApp, type TestApp } from '../../test/helpers/app.js';
import { resetDb } from '../../test/helpers/db.js';
import { bookings, businesses, services, users, type BookingStatus } from './schema.js';

let t: TestApp;
beforeAll(async () => {
  t = await buildTestApp();
});
afterAll(async () => {
  await t.close();
});
beforeEach(async () => {
  await resetDb(t.db);
});

async function setup() {
  const [owner] = await t.db
    .insert(users)
    .values({ phone: '+251911000001', role: 'PROVIDER', name: 'Abebe' })
    .returning();
  const [customer] = await t.db
    .insert(users)
    .values({ phone: '+251911000002', role: 'CUSTOMER', name: 'Sara' })
    .returning();
  if (!owner || !customer) throw new Error('insert failed');
  const [biz] = await t.db
    .insert(businesses)
    .values({
      ownerId: owner.id,
      slug: 'abebe',
      name: 'Abebe Barber',
      categoryId: 'barber',
      phone: owner.phone,
      location: 'Bole',
      openTime: 8,
      closeTime: 20,
    })
    .returning();
  if (!biz) throw new Error('insert failed');
  const [svc] = await t.db
    .insert(services)
    .values({ businessId: biz.id, name: 'Haircut', durationMins: 30, priceSantim: 20000 })
    .returning();
  if (!svc) throw new Error('insert failed');
  let n = 0;
  const book = (start: string, end: string, status: BookingStatus = 'CONFIRMED') =>
    t.db.insert(bookings).values({
      reference: `BE-TEST0${String(++n)}`,
      customerId: customer.id,
      businessId: biz.id,
      serviceId: svc.id,
      startsAt: new Date(start),
      endsAt: new Date(end),
      status,
      priceSantim: 20000,
      durationMins: 30,
    });
  return { book };
}

describe('bookings table', () => {
  test('two active bookings at one business cannot overlap', async () => {
    const { book } = await setup();
    await book('2026-12-10T07:00:00Z', '2026-12-10T08:00:00Z');
    await expect(
      book('2026-12-10T07:30:00Z', '2026-12-10T08:00:00Z', 'PENDING'),
    ).rejects.toMatchObject({ cause: { code: '23P01', constraint_name: 'bookings_no_overlap' } });
  });

  test('a cancelled booking does not hold its time', async () => {
    const { book } = await setup();
    await book('2026-12-10T07:00:00Z', '2026-12-10T07:30:00Z', 'CANCELLED');
    await expect(book('2026-12-10T07:00:00Z', '2026-12-10T07:30:00Z')).resolves.toBeDefined();
  });

  test('back-to-back bookings are fine', async () => {
    const { book } = await setup();
    await book('2026-12-10T07:00:00Z', '2026-12-10T07:30:00Z');
    await expect(book('2026-12-10T07:30:00Z', '2026-12-10T08:00:00Z')).resolves.toBeDefined();
  });

  test('a booking must end after it starts', async () => {
    const { book } = await setup();
    await expect(book('2026-12-10T07:30:00Z', '2026-12-10T07:30:00Z')).rejects.toMatchObject({
      cause: { code: '23514' },
    });
  });
});
