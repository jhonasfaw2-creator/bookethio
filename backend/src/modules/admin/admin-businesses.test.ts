import { randomUUID } from 'node:crypto';
import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { adminAuditLog, services } from '../../db/schema.js';
import {
  adminBusinessContract,
  adminBusinessesContract,
} from '../../../test/contract/admin.contract.js';
import { adminUser } from '../../../test/helpers/admin.js';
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

const list = async (headers: Record<string, string>, query = '') => {
  const res = await t.app.inject({ method: 'GET', url: `/admin/businesses${query}`, headers });
  expect(res.statusCode).toBe(200);
  return adminBusinessesContract.parse(res.json()).businesses;
};
const setStatus = (headers: Record<string, string>, id: string, status: string) =>
  t.app.inject({
    method: 'PATCH',
    url: `/admin/businesses/${id}/status`,
    headers,
    payload: { status },
  });

describe('GET /admin/businesses', () => {
  test('every business, newest first, with owner, services, hours and booking count', async () => {
    const admin = await adminUser(t);
    const first = await providerWithServices(t);
    t.clock.advance(1000);
    const second = await providerWithServices(t, { businessName: 'Selam Beauty' });
    await t.db
      .update(services)
      .set({ deletedAt: new Date() })
      .where(eq(services.id, second.fadeId));
    const c = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
    await bookSlot(t, await tokenFor(t, c), {
      providerId: first.business.id,
      serviceId: first.haircutId,
      scheduledAt: addisTime(9, '10:00'),
    });
    await setStatus(admin.headers, second.business.id, 'SUSPENDED');

    const rows = await list(admin.headers);
    expect(rows.map((b) => b.id)).toEqual([second.business.id, first.business.id]);
    const [selam, abebe] = rows;
    expect(selam).toMatchObject({ name: 'Selam Beauty', status: 'SUSPENDED', bookingCount: 0 });
    expect(selam?.services.map((s) => s.name)).toEqual(['Haircut']);
    expect(abebe).toMatchObject({
      name: 'Abebe Barber',
      category: 'Barber',
      location: 'Bole, Addis Ababa',
      ownerName: 'Owner',
      ownerPhone: first.owner.phone,
      phone: '+251911223344',
      rating: 0,
      bookingCount: 1,
      ownerEmail: null,
    });
    expect(abebe?.workingHours[0]).toEqual({
      dayOfWeek: 1,
      openTime: '08:00',
      closeTime: '20:00',
      breakStart: '13:00',
      breakEnd: '14:00',
    });

    expect((await list(admin.headers, '?status=SUSPENDED')).map((b) => b.id)).toEqual([
      second.business.id,
    ]);
    expect((await list(admin.headers, '?q=selam')).map((b) => b.id)).toEqual([second.business.id]);
    const bad = await t.app.inject({
      method: 'GET',
      url: '/admin/businesses?status=GONE',
      headers: admin.headers,
    });
    expect(bad.statusCode).toBe(400);
  });
});

describe('PATCH /admin/businesses/:id/status', () => {
  test('approving marks it verified for customers, and is recorded', async () => {
    const admin = await adminUser(t);
    const p = await providerWithServices(t);
    const res = await setStatus(admin.headers, p.business.id, 'APPROVED');
    expect(res.statusCode).toBe(200);
    expect(adminBusinessContract.parse(res.json()).status).toBe('APPROVED');
    const page = await t.app.inject({ method: 'GET', url: `/providers/${p.business.id}` });
    expect(page.json()).toMatchObject({ isVerified: true });
    expect(await t.db.select().from(adminAuditLog)).toMatchObject([
      {
        action: 'BUSINESS_STATUS_CHANGED',
        entityType: 'BUSINESS',
        entityId: p.business.id,
        details: { from: 'PENDING', to: 'APPROVED' },
      },
    ]);
  });

  test('suspending hides it from search but keeps its bookings', async () => {
    const admin = await adminUser(t);
    const p = await providerWithServices(t);
    const c = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
    const token = await tokenFor(t, c);
    const booked = await bookSlot(t, token, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: addisTime(9, '10:00'),
    });
    const bookingId = booked.json<{ id: string }>().id;

    await setStatus(admin.headers, p.business.id, 'SUSPENDED');
    const search = await t.app.inject({ method: 'GET', url: '/providers' });
    expect(search.json()).toMatchObject({ total: 0 });

    const mine = await t.app.inject({ method: 'GET', url: '/me/bookings', headers: bearer(token) });
    expect(mine.json<{ bookings: { id: string }[] }>().bookings.map((b) => b.id)).toEqual([
      bookingId,
    ]);
    const cancel = await t.app.inject({
      method: 'PATCH',
      url: `/me/bookings/${bookingId}`,
      headers: bearer(token),
      payload: { status: 'CANCELLED' },
    });
    expect(cancel.statusCode).toBe(200);
  });

  test('the same status again records nothing; unknown ids and statuses are refused', async () => {
    const admin = await adminUser(t);
    const p = await providerWithServices(t);
    expect((await setStatus(admin.headers, p.business.id, 'PENDING')).statusCode).toBe(200);
    expect(await t.db.select().from(adminAuditLog)).toHaveLength(0);
    for (const id of [randomUUID(), 'nope']) {
      expect((await setStatus(admin.headers, id, 'APPROVED')).statusCode).toBe(404);
    }
    expect((await setStatus(admin.headers, p.business.id, 'DELETED')).statusCode).toBe(400);
  });
});
