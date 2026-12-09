import { randomUUID } from 'node:crypto';
import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { businesses, services } from '../../db/schema.js';
import { availabilityContract } from '../../../test/contract/bookings.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { insertBooking, providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';

// The test clock starts at Tue 2026-12-08 12:00 Addis (09:00Z). The fixture business opens
// Mon–Sat 08:00–20:00 with a 13:00–14:00 break.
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

const get = (providerId: string, serviceId: string, query = '') =>
  t.app.inject({
    method: 'GET',
    url: `/providers/${providerId}/availability?serviceId=${serviceId}${query}`,
  });
const days = async (providerId: string, serviceId: string, query = '') => {
  const res = await get(providerId, serviceId, query);
  expect(res.statusCode).toBe(200);
  return availabilityContract.parse(res.json()).days;
};
/** "HH:mm" Addis on 2026-12-dd as a UTC ISO string. */
const addis = (dd: number, hhmm: string) => {
  const [h = 0, m = 0] = hhmm.split(':').map(Number);
  return new Date(Date.UTC(2026, 11, dd, h - 3, m)).toISOString();
};

describe('GET /providers/:id/availability', () => {
  test('starts today, in Addis time, with the right slots free', async () => {
    const p = await providerWithServices(t);
    const result = await days(p.business.id, p.haircutId, '&days=3');
    expect(result.map((d) => d.date)).toEqual(['2026-12-08', '2026-12-09', '2026-12-10']);

    const today = result[0];
    if (!today) throw new Error('no today');
    expect(today.isOpen).toBe(true);
    const slot = (iso: string) => today.slots.find((s) => s.start === iso);
    expect(slot(addis(8, '08:00'))?.available).toBe(false); // already past
    expect(slot(addis(8, '12:30'))?.available).toBe(false); // less than an hour away
    expect(slot(addis(8, '13:00'))).toBeUndefined(); // break
    expect(slot(addis(8, '14:00'))?.available).toBe(true);
    expect(today.slots.at(-1)?.start).toBe(addis(8, '19:30'));

    for (const s of result.flatMap((d) => d.slots)) {
      expect(s.id).toBe(s.start);
      expect(s.start.endsWith('Z')).toBe(true);
    }
  });

  test('14 days by default; Sundays and days off are closed', async () => {
    const p = await providerWithServices(t, { daysOff: [{ date: '2026-12-09' }] });
    const result = await days(p.business.id, p.haircutId);
    expect(result).toHaveLength(14);
    const byDate = new Map(result.map((d) => [d.date, d]));
    expect(byDate.get('2026-12-13')).toEqual({ date: '2026-12-13', isOpen: false, slots: [] });
    expect(byDate.get('2026-12-09')).toEqual({ date: '2026-12-09', isOpen: false, slots: [] });
    expect(byDate.get('2026-12-10')?.isOpen).toBe(true);
  });

  test('a booked time is not free, for any service that would overlap it', async () => {
    const p = await providerWithServices(t);
    await insertBooking(t, {
      businessId: p.business.id,
      serviceId: p.haircutId,
      start: new Date(addis(9, '10:00')),
    });
    const [, wed] = await days(p.business.id, p.fadeId, '&days=2');
    const free = (hhmm: string) => wed?.slots.find((s) => s.start === addis(9, hhmm))?.available;
    expect(free('09:30')).toBe(false); // 45 minutes would run into 10:00
    expect(free('10:00')).toBe(false);
    expect(free('10:30')).toBe(true);
  });

  test('a cancelled booking frees its time', async () => {
    const p = await providerWithServices(t);
    await insertBooking(t, {
      businessId: p.business.id,
      serviceId: p.haircutId,
      start: new Date(addis(9, '10:00')),
      status: 'CANCELLED',
    });
    const [, wed] = await days(p.business.id, p.haircutId, '&days=2');
    expect(wed?.slots.find((s) => s.start === addis(9, '10:00'))?.available).toBe(true);
  });

  test('a paused business shows every day closed', async () => {
    const p = await providerWithServices(t);
    await t.db
      .update(businesses)
      .set({ acceptingBookings: false })
      .where(eq(businesses.id, p.business.id));
    const result = await days(p.business.id, p.haircutId, '&days=7');
    expect(result.every((d) => !d.isOpen && d.slots.length === 0)).toBe(true);
  });

  test('a suspended business, or a service that is not bookable there, is not found', async () => {
    const p = await providerWithServices(t);
    const other = await providerWithServices(t);
    expect((await get(p.business.id, other.haircutId)).statusCode).toBe(404);
    expect((await get(p.business.id, randomUUID())).statusCode).toBe(404);
    expect((await get(p.business.id, 'nope')).statusCode).toBe(404);
    expect((await get(randomUUID(), p.haircutId)).statusCode).toBe(404);

    await t.db.update(services).set({ deletedAt: new Date() }).where(eq(services.id, p.fadeId));
    expect((await get(p.business.id, p.fadeId)).statusCode).toBe(404);

    await t.db
      .update(businesses)
      .set({ status: 'SUSPENDED' })
      .where(eq(businesses.id, p.business.id));
    const res = await get(p.business.id, p.haircutId);
    expect(res.statusCode).toBe(404);
    expect(res.json()).toMatchObject({ code: 'NOT_FOUND' });
  });

  test('days must be 1 to 60, and serviceId is required', async () => {
    const p = await providerWithServices(t);
    for (const q of ['&days=0', '&days=61', '&days=abc']) {
      expect((await get(p.business.id, p.haircutId, q)).statusCode).toBe(400);
    }
    expect(await days(p.business.id, p.haircutId, '&days=60')).toHaveLength(60);
    const noService = await t.app.inject({
      method: 'GET',
      url: `/providers/${p.business.id}/availability`,
    });
    expect(noService.statusCode).toBe(400);
  });

  test("the signed-in provider's own /providers/me/availability still wins", async () => {
    const res = await t.app.inject({ method: 'GET', url: '/providers/me/availability' });
    expect(res.statusCode).toBe(401);
  });
});
