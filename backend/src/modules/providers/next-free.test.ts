import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { businesses, daysOff } from '../../db/schema.js';
import {
  providerDetailContract,
  providerListContract,
} from '../../../test/contract/providers.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { addisTime, insertBooking, providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';

let t: TestApp;
beforeAll(async () => {
  t = await buildTestApp();
});
afterAll(async () => {
  await t.close();
});
beforeEach(async () => {
  await resetDb(t.db);
  t.clock.reset();
});

const HOUR = 3_600_000;

async function nextFree(): Promise<string | null> {
  const res = await t.app.inject({ method: 'GET', url: '/providers' });
  expect(res.statusCode).toBe(200);
  const [first] = providerListContract.parse(res.json()).providers;
  if (!first) throw new Error('no provider listed');
  return first.nextFreeAt;
}

// The test clock starts Tue Dec 8, 12:00 Addis. The fixture business opens Mon–Sat 08:00–20:00
// with a 13:00–14:00 break, one chair, and its shortest service is a 30-minute haircut.
describe('next free time on business cards', () => {
  test('is the first slot after an hour of notice, skipping the break', async () => {
    await providerWithServices(t);
    expect(await nextFree()).toBe(addisTime(8, '14:00').toISOString());
  });

  test('moves past a booked slot when the only chair is taken', async () => {
    const p = await providerWithServices(t);
    await insertBooking(t, {
      businessId: p.business.id,
      serviceId: p.haircutId,
      start: addisTime(8, '14:00'),
    });
    expect(await nextFree()).toBe(addisTime(8, '14:30').toISOString());
  });

  test('a second chair keeps the slot free', async () => {
    const p = await providerWithServices(t);
    await t.db.update(businesses).set({ capacity: 2 }).where(eq(businesses.id, p.business.id));
    await insertBooking(t, {
      businessId: p.business.id,
      serviceId: p.haircutId,
      start: addisTime(8, '14:00'),
    });
    expect(await nextFree()).toBe(addisTime(8, '14:00').toISOString());
  });

  test('rolls to the next open day, past Sunday and days off', async () => {
    const p = await providerWithServices(t);
    // Sat Dec 12, 19:30 Addis: too late for today, Sunday is closed, Monday is a day off.
    t.clock.advance(4 * 24 * HOUR + 7.5 * HOUR);
    await t.db.insert(daysOff).values({ businessId: p.business.id, date: '2026-12-14' });
    expect(await nextFree()).toBe(addisTime(15, '08:00').toISOString());
  });

  test('is null when the business is not taking bookings', async () => {
    const p = await providerWithServices(t);
    await t.db
      .update(businesses)
      .set({ acceptingBookings: false })
      .where(eq(businesses.id, p.business.id));
    expect(await nextFree()).toBeNull();
  });

  test('is null when nothing is free in the next week', async () => {
    const p = await providerWithServices(t);
    const days = Array.from({ length: 7 }, (_, i) => `2026-12-${String(8 + i).padStart(2, '0')}`);
    await t.db.insert(daysOff).values(days.map((date) => ({ businessId: p.business.id, date })));
    expect(await nextFree()).toBeNull();
  });

  test('the business page shows the same time', async () => {
    const p = await providerWithServices(t);
    const res = await t.app.inject({ method: 'GET', url: `/providers/${p.business.id}` });
    expect(res.statusCode).toBe(200);
    expect(providerDetailContract.parse(res.json()).nextFreeAt).toBe(
      addisTime(8, '14:00').toISOString(),
    );
  });
});
