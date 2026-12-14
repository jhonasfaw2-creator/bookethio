import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { addisTime, insertBooking, providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer, createUser } from '../../../test/helpers/users.js';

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

const get = (token: string, url: string) =>
  t.app.inject({ method: 'GET', url, headers: bearer(token) });

describe("a business's customers", () => {
  test('one entry per phone, with visits, spend, no-shows and next visit', async () => {
    const p = await providerWithServices(t);
    const sara = await createUser(t, { role: 'CUSTOMER', name: 'Sara Bekele' });
    const book = (start: Date, status: string, extra: Record<string, unknown> = {}) =>
      insertBooking(t, {
        businessId: p.business.id,
        serviceId: p.haircutId,
        start,
        status,
        customerId: sara.id,
        ...extra,
      } as never);
    await book(addisTime(1, '10:00'), 'COMPLETED');
    await book(addisTime(3, '10:00'), 'COMPLETED');
    await book(addisTime(5, '10:00'), 'NO_SHOW');
    await book(addisTime(10, '10:00'), 'CONFIRMED');

    const res = await get(p.token, '/providers/me/customers');
    expect(res.statusCode).toBe(200);
    const [c] = res.json<{ customers: Record<string, unknown>[] }>().customers;
    expect(c).toMatchObject({
      phone: sara.phone,
      name: 'Sara Bekele',
      visits: 2,
      noShows: 1,
      upcoming: 1,
      spentETB: 300,
      nextVisitAt: addisTime(10, '10:00').toISOString(),
      lastVisitAt: addisTime(3, '10:00').toISOString(),
    });
  });

  test('a private note, and the visit history, for that customer', async () => {
    const p = await providerWithServices(t);
    const sara = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
    await insertBooking(t, {
      businessId: p.business.id,
      serviceId: p.haircutId,
      start: addisTime(1, '10:00'),
      status: 'COMPLETED',
      customerId: sara.id,
    });
    const put = await t.app.inject({
      method: 'PUT',
      url: `/providers/me/customers/${encodeURIComponent(sara.phone)}/note`,
      headers: bearer(p.token),
      payload: { note: 'Likes a low fade' },
    });
    expect(put.statusCode).toBe(204);
    const detail = await get(p.token, `/providers/me/customers/${encodeURIComponent(sara.phone)}`);
    expect(detail.json()).toMatchObject({
      note: 'Likes a low fade',
      history: [{ serviceName: 'Haircut', status: 'COMPLETED', walkIn: false }],
    });
  });

  test("another business can't see them, and a stranger's number is not found", async () => {
    const p = await providerWithServices(t);
    const other = await providerWithServices(t);
    const sara = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
    await insertBooking(t, {
      businessId: p.business.id,
      serviceId: p.haircutId,
      start: addisTime(1, '10:00'),
      status: 'COMPLETED',
      customerId: sara.id,
    });
    const theirs = await get(other.token, '/providers/me/customers');
    expect(theirs.json<{ customers: unknown[] }>().customers).toHaveLength(0);
    const stranger = await get(p.token, '/providers/me/customers/+251900000001');
    expect(stranger.statusCode).toBe(404);
  });
});
