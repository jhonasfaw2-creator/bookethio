import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import type { BookingStatus } from '../../db/schema.js';
import {
  adminOverviewContract,
  adminReportsContract,
} from '../../../test/contract/admin.contract.js';
import { adminUser } from '../../../test/helpers/admin.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { addisTime, insertBooking, providerWithServices } from '../../../test/helpers/bookings.js';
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

const get = async (headers: Record<string, string>, url: string) => {
  const res = await t.app.inject({ method: 'GET', url, headers });
  expect(res.statusCode, res.body).toBe(200);
  return res.json<unknown>();
};

/** 1 admin, 2 customers, 2 providers (one approved), and bookings in every status. */
async function scene() {
  const admin = await adminUser(t);
  const approved = await providerWithServices(t);
  t.clock.advance(1000);
  const pending = await providerWithServices(t, { businessName: 'Selam Beauty' });
  await t.app.inject({
    method: 'PATCH',
    url: `/admin/businesses/${approved.business.id}/status`,
    headers: admin.headers,
    payload: { status: 'APPROVED' },
  });
  const sara = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
  await createUser(t, { role: 'CUSTOMER', name: 'Dawit' });
  const statuses: [BookingStatus, number, string][] = [
    ['PENDING', 9, 'haircut'],
    ['CONFIRMED', 10, 'haircut'],
    ['IN_PROGRESS', 11, 'haircut'],
    ['COMPLETED', 12, 'haircut'],
    ['COMPLETED', 14, 'fade'],
    ['CANCELLED', 15, 'haircut'],
    ['NO_SHOW', 16, 'haircut'],
  ];
  for (const [status, dd, which] of statuses) {
    await insertBooking(t, {
      businessId: approved.business.id,
      serviceId: which === 'fade' ? approved.fadeId : approved.haircutId,
      start: addisTime(dd, '10:00'),
      status,
      customerId: sara.id,
    });
  }
  return { admin, approved, pending };
}

describe('GET /admin/overview', () => {
  test('exact numbers, newest bookings, oldest pending businesses, recent actions', async () => {
    const { admin, approved, pending } = await scene();
    const body = adminOverviewContract.parse(await get(admin.headers, '/admin/overview'));
    expect(body.stats).toEqual({
      totalUsers: 5,
      activeBusinesses: 2,
      totalBookings: 7,
      pendingVerifications: 1,
      // insertBooking copies 150 ETB for every booking: two completed.
      totalRevenueETB: 300,
      newUsersThisWeek: 5,
      newBusinessesThisWeek: 2,
    });
    expect(body.recentBookings).toHaveLength(7);
    expect(body.pendingBusinesses.map((b) => b.id)).toEqual([pending.business.id]);
    expect(body.recentActivity).toEqual([
      expect.objectContaining({
        adminName: 'Hana Admin',
        action: 'BUSINESS_STATUS_CHANGED',
        entityId: approved.business.id,
      }),
    ]);

    await t.app.inject({
      method: 'PATCH',
      url: `/admin/businesses/${pending.business.id}/status`,
      headers: admin.headers,
      payload: { status: 'SUSPENDED' },
    });
    const after = adminOverviewContract.parse(await get(admin.headers, '/admin/overview'));
    expect(after.stats.activeBusinesses).toBe(1);
    expect(after.stats.pendingVerifications).toBe(0);
  });

  test('"this week" means the last 7 days', async () => {
    // Businesses are stamped by the test clock; users by the database clock, so only
    // businesses can be moved out of the week here.
    const { admin } = await scene();
    t.clock.advance(8 * 24 * 60 * 60 * 1000);
    const later = bearer(await tokenFor(t, admin.user)); // a token valid at the new time
    const body = adminOverviewContract.parse(await get(later, '/admin/overview'));
    expect(body.stats.newBusinessesThisWeek).toBe(0);
  });

  test('shows at most 10 recent bookings', async () => {
    const admin = await adminUser(t);
    const p = await providerWithServices(t);
    for (let i = 0; i < 12; i++) {
      await insertBooking(t, {
        businessId: p.business.id,
        serviceId: p.haircutId,
        start: addisTime(9, `${String(8 + i).padStart(2, '0')}:00`),
      });
    }
    const body = adminOverviewContract.parse(await get(admin.headers, '/admin/overview'));
    expect(body.recentBookings).toHaveLength(10);
  });
});

describe('GET /admin/reports', () => {
  test('booking counts in the four statuses the app shows, adding up to the total', async () => {
    const { admin } = await scene();
    const body = adminReportsContract.parse(await get(admin.headers, '/admin/reports'));
    expect(body.bookingStatuses).toEqual({ pending: 1, confirmed: 2, completed: 2, cancelled: 2 });
    const sum = Object.values(body.bookingStatuses).reduce((a, b) => a + b, 0);
    expect(sum).toBe(body.stats.totalBookings);
    expect(body.recentActivity).toHaveLength(1);
  });
});
