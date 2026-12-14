import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { businesses, services } from '../../db/schema.js';
import { customerBookingContract } from '../../../test/contract/bookings.contract.js';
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

async function salon(capacity: number) {
  const p = await providerWithServices(t, {}, { instantBooking: true });
  await t.db
    .update(businesses)
    .set({ capacity, homeFeeSantim: 10_000 })
    .where(eq(businesses.id, p.business.id));
  return p;
}
const customer = async (name: string) =>
  tokenFor(t, await createUser(t, { role: 'CUSTOMER', name }));

describe('group bookings', () => {
  test('a party takes chairs side by side, priced per person', async () => {
    const p = await salon(4);
    const at = addisTime(9, '10:00');
    const res = await bookSlot(t, await customer('Hana'), {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: at,
      partySize: 3,
    });
    expect(res.statusCode).toBe(201);
    const b = customerBookingContract.parse(res.json());
    expect(b).toMatchObject({ partySize: 3, priceETB: 450 });

    // One chair is left at that time: a pair no longer fits, one person does.
    const pair = await bookSlot(t, await customer('Abel'), {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: at,
      partySize: 2,
    });
    expect(pair.statusCode).toBe(409);
    const one = await bookSlot(t, await customer('Sara'), {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: at,
    });
    expect(one.statusCode).toBe(201);

    // The free times know it: for two people, 10:00 is gone.
    const slots = await t.app.inject({
      method: 'GET',
      url: `/providers/${p.business.id}/availability?serviceId=${p.haircutId}&party=2`,
    });
    const day = slots
      .json<{ days: { date: string; slots: { start: string; available: boolean }[] }[] }>()
      .days.find((d) => d.date === '2026-12-09');
    expect(day?.slots.find((s) => s.start === at.toISOString())?.available).toBe(false);
  });

  test('a party bigger than the place is refused, and a group is not moved', async () => {
    const p = await salon(2);
    const big = await bookSlot(t, await customer('Hana'), {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: addisTime(9, '10:00'),
      partySize: 3,
    });
    expect(big.json<{ code: string }>().code).toBe('PARTY_TOO_BIG');

    const token = await customer('Bethel');
    const pair = await bookSlot(t, token, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: addisTime(9, '11:00'),
      partySize: 2,
    });
    const move = await t.app.inject({
      method: 'PATCH',
      url: `/me/bookings/${pair.json<{ id: string }>().id}`,
      headers: bearer(token),
      payload: { scheduledAt: addisTime(9, '15:00').toISOString() },
    });
    expect(move.json<{ code: string }>().code).toBe('MOVE_NOT_ALLOWED');
  });
});

describe('home visits', () => {
  test('a home visit adds the travel fee and gives the business the address', async () => {
    const p = await salon(1);
    await t.db.update(services).set({ atHome: true }).where(eq(services.id, p.haircutId));
    const res = await bookSlot(t, await customer('Hana'), {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: addisTime(9, '10:00'),
      atHome: { address: 'Bole, behind Edna Mall, blue gate', lat: 9.0, lng: 38.79 },
    });
    expect(res.statusCode).toBe(201);
    expect(customerBookingContract.parse(res.json())).toMatchObject({
      priceETB: 250,
      atHome: { address: 'Bole, behind Edna Mall, blue gate' },
    });
    const list = await t.app.inject({
      method: 'GET',
      url: '/providers/me/bookings',
      headers: bearer(p.token),
    });
    expect(list.json()).toMatchObject({
      bookings: [{ home: { address: 'Bole, behind Edna Mall, blue gate', lat: 9, lng: 38.79 } }],
    });
    const comes = await t.app.inject({ method: 'GET', url: '/providers?atHome=true' });
    expect(comes.json<{ providers: { id: string }[] }>().providers.map((x) => x.id)).toEqual([
      p.business.id,
    ]);
  });

  test("a service that isn't offered at home can't be booked as one", async () => {
    const p = await salon(1);
    const res = await bookSlot(t, await customer('Hana'), {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: addisTime(9, '10:00'),
      atHome: { address: 'Bole, behind Edna Mall' },
    });
    expect(res.json<{ code: string }>().code).toBe('NO_HOME_VISITS');
  });
});
