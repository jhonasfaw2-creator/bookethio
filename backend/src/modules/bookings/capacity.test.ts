import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { bookings, businesses } from '../../db/schema.js';
import {
  availabilityContract,
  customerBookingContract,
} from '../../../test/contract/bookings.contract.js';
import { myBusinessContract } from '../../../test/contract/providers.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { addisTime, bookSlot, providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';

let t: TestApp;
beforeAll(async () => {
  t = await buildTestApp();
});
afterAll(async () => {
  await t.close();
});
beforeEach(async () => {
  t.clock.reset();
  await resetDb(t.db);
});

const TEN = addisTime(10, '10:00');

/** An instant-booking shop with `chairs` chairs. */
async function shop(chairs: number) {
  const p = await providerWithServices(t, {}, { instantBooking: true });
  await t.db.update(businesses).set({ capacity: chairs }).where(eq(businesses.id, p.business.id));
  return p;
}
let n = 0;
const customer = async () => {
  n += 1;
  return tokenFor(t, await createUser(t, { role: 'CUSTOMER', name: `Customer ${String(n)}` }));
};
const book = async (p: Awaited<ReturnType<typeof shop>>, at: Date = TEN) =>
  bookSlot(t, await customer(), {
    providerId: p.business.id,
    serviceId: p.haircutId,
    scheduledAt: at,
  });
const tenIsFree = async (p: Awaited<ReturnType<typeof shop>>) => {
  const res = await t.app.inject({
    method: 'GET',
    url: `/providers/${p.business.id}/availability?serviceId=${p.haircutId}&days=3`,
  });
  expect(res.statusCode).toBe(200);
  const days = availabilityContract.parse(res.json()).days;
  return days.flatMap((d) => d.slots).find((s) => s.start === TEN.toISOString())?.available;
};

describe('a shop with two chairs', () => {
  test('takes two customers at the same time, then the time is full', async () => {
    const p = await shop(2);
    expect((await book(p)).statusCode).toBe(201);
    expect(await tenIsFree(p)).toBe(true);
    expect((await book(p)).statusCode).toBe(201);
    expect(await tenIsFree(p)).toBe(false);

    const third = await book(p);
    expect(third.statusCode).toBe(409);
    expect(third.json()).toMatchObject({ code: 'SLOT_TAKEN' });

    const seats = (await t.db.select().from(bookings)).map((b) => b.seat).sort();
    expect(seats).toEqual([1, 2]);
  });

  test('three people tapping the same time at once: exactly two get it', async () => {
    const p = await shop(2);
    const tokens = await Promise.all([customer(), customer(), customer()]);
    const results = await Promise.all(
      tokens.map((token) =>
        bookSlot(t, token, { providerId: p.business.id, serviceId: p.haircutId, scheduledAt: TEN }),
      ),
    );
    expect(results.map((r) => r.statusCode).sort()).toEqual([201, 201, 409]);
  });

  test('moving a booking finds a free chair', async () => {
    const p = await shop(2);
    await book(p, addisTime(10, '11:00'));
    const token = await customer();
    const res = await bookSlot(t, token, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: TEN,
    });
    const mine = customerBookingContract.parse(res.json());

    const moved = await t.app.inject({
      method: 'PATCH',
      url: `/me/bookings/${mine.id}`,
      headers: bearer(token),
      payload: { scheduledAt: addisTime(10, '11:00').toISOString() },
    });
    expect(moved.statusCode).toBe(200);
    const seats = (await t.db.select().from(bookings)).map((b) => b.seat).sort();
    expect(seats).toEqual([1, 2]);

    // Both chairs are now busy at 11:00: a third customer can't move there.
    expect((await book(p, addisTime(10, '11:00'))).statusCode).toBe(409);
  });

  test('going down to one chair keeps existing bookings and stops new ones', async () => {
    const p = await shop(2);
    await book(p);
    await book(p);
    await t.db.update(businesses).set({ capacity: 1 }).where(eq(businesses.id, p.business.id));
    expect(await t.db.select().from(bookings)).toHaveLength(2);
    expect((await book(p)).statusCode).toBe(409);
  });
});

describe('one chair (the default)', () => {
  test('a new business serves one customer at a time', async () => {
    const p = await providerWithServices(t, {}, { instantBooking: true });
    expect((await book(p)).statusCode).toBe(201);
    expect((await book(p)).statusCode).toBe(409);
  });
});

describe('PATCH /providers/me capacity', () => {
  test('the provider sets how many customers they serve at once', async () => {
    const p = await providerWithServices(t);
    const before = myBusinessContract.parse(
      (
        await t.app.inject({ method: 'GET', url: '/providers/me', headers: bearer(p.token) })
      ).json(),
    );
    expect(before.capacity).toBe(1);

    const res = await t.app.inject({
      method: 'PATCH',
      url: '/providers/me',
      headers: bearer(p.token),
      payload: { capacity: 3 },
    });
    expect(res.statusCode).toBe(200);
    expect(myBusinessContract.parse(res.json()).capacity).toBe(3);
  });

  test.each([0, 51, 1.5])('%s chairs is refused', async (capacity) => {
    const p = await providerWithServices(t);
    const res = await t.app.inject({
      method: 'PATCH',
      url: '/providers/me',
      headers: bearer(p.token),
      payload: { capacity },
    });
    expect(res.statusCode).toBe(400);
  });
});
