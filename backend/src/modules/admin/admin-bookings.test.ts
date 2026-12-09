import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import type { BookingStatus } from '../../db/schema.js';
import { adminBookingsContract } from '../../../test/contract/admin.contract.js';
import { adminUser } from '../../../test/helpers/admin.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { addisTime, insertBooking, providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
import { createUser } from '../../../test/helpers/users.js';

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

const list = async (headers: Record<string, string>, query = '') => {
  const res = await t.app.inject({ method: 'GET', url: `/admin/bookings${query}`, headers });
  expect(res.statusCode).toBe(200);
  return adminBookingsContract.parse(res.json()).bookings;
};

async function scene() {
  const admin = await adminUser(t);
  const barber = await providerWithServices(t);
  const beauty = await providerWithServices(t, { businessName: 'Selam Beauty' });
  const sara = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
  const dawit = await createUser(t, { role: 'CUSTOMER', name: 'Dawit' });
  const at = (p: typeof barber, dd: number, status: BookingStatus, customerId: string) =>
    insertBooking(t, {
      businessId: p.business.id,
      serviceId: p.haircutId,
      start: addisTime(dd, '10:00'),
      status,
      customerId,
    });
  const rows = {
    pending: await at(barber, 9, 'PENDING', sara.id),
    started: await at(barber, 10, 'IN_PROGRESS', dawit.id),
    missed: await at(beauty, 11, 'NO_SHOW', sara.id),
    done: await at(beauty, 12, 'COMPLETED', dawit.id),
  };
  return { admin, barber, beauty, sara, rows };
}

describe('GET /admin/bookings', () => {
  test('declined and expired requests show as cancelled, and filter with them', async () => {
    const { admin, barber, sara } = await scene();
    const no = await insertBooking(t, {
      businessId: barber.business.id,
      serviceId: barber.haircutId,
      start: addisTime(14, '10:00'),
      status: 'DECLINED',
      customerId: sara.id,
    });
    const late = await insertBooking(t, {
      businessId: barber.business.id,
      serviceId: barber.haircutId,
      start: addisTime(15, '10:00'),
      status: 'EXPIRED',
      customerId: sara.id,
    });
    const cancelled = await list(admin.headers, '?status=CANCELLED');
    expect(cancelled.filter((b) => [no.id, late.id].includes(b.id)).map((b) => b.status)).toEqual([
      'CANCELLED',
      'CANCELLED',
    ]);
  });

  test('every booking, latest time first, in the four statuses the app knows', async () => {
    const { admin, barber, sara, rows } = await scene();
    const all = await list(admin.headers);
    expect(all.map((b) => [b.id, b.status])).toEqual([
      [rows.done.id, 'COMPLETED'],
      [rows.missed.id, 'CANCELLED'],
      [rows.started.id, 'CONFIRMED'],
      [rows.pending.id, 'PENDING'],
    ]);
    expect(all.at(-1)).toMatchObject({
      reference: rows.pending.reference,
      customerName: 'Sara',
      customerPhone: sara.phone,
      businessName: 'Abebe Barber',
      providerPhone: '+251911223344',
      serviceName: 'Haircut',
      amountETB: 150,
      durationMinutes: 30,
      scheduledAt: addisTime(9, '10:00').toISOString(),
      notes: null,
    });
    expect(barber.business.id).toBeDefined();
  });

  test('status filters include the statuses shown under that name', async () => {
    const { admin, rows } = await scene();
    const ids = async (q: string) => (await list(admin.headers, q)).map((b) => b.id);
    expect(await ids('?status=CONFIRMED')).toEqual([rows.started.id]);
    expect(await ids('?status=CANCELLED')).toEqual([rows.missed.id]);
    expect(await ids('?status=PENDING')).toEqual([rows.pending.id]);
    const bad = await t.app.inject({
      method: 'GET',
      url: '/admin/bookings?status=NO_SHOW',
      headers: admin.headers,
    });
    expect(bad.statusCode).toBe(400);
  });

  test('search by reference, customer name or business name', async () => {
    const { admin, rows } = await scene();
    const ids = async (q: string) =>
      (await list(admin.headers, `?q=${encodeURIComponent(q)}`)).map((b) => b.id).sort();
    expect(await ids(rows.pending.reference.toLowerCase())).toEqual([rows.pending.id]);
    expect(await ids('dawit')).toEqual([rows.started.id, rows.done.id].sort());
    expect(await ids('selam')).toEqual([rows.missed.id, rows.done.id].sort());
    expect(await list(admin.headers, '?limit=2')).toHaveLength(2);
  });
});
