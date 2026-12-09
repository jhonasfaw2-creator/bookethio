import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, expect, test } from 'vitest';
import { users } from '../../db/schema.js';
import {
  adminBookingsContract,
  adminBusinessesContract,
  adminOverviewContract,
  adminUsersContract,
} from '../../../test/contract/admin.contract.js';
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

test('people with no name yet and hours with no break still show cleanly', async () => {
  // An admin with no name (created by `pnpm admin:create` before setting a profile).
  const admin = await createUser(t, { role: 'ADMIN' });
  const headers = bearer(await tokenFor(t, admin));
  const noBreak = (dayOfWeek: number) => ({ dayOfWeek, openTime: '09:00', closeTime: '17:00' });
  const p = await providerWithServices(t, { workingHours: [1, 2, 3, 4, 5, 6].map(noBreak) });
  await t.db.update(users).set({ name: null }).where(eq(users.id, p.owner.id));
  const nameless = await createUser(t, { role: 'CUSTOMER' });
  await insertBooking(t, {
    businessId: p.business.id,
    serviceId: p.haircutId,
    start: addisTime(9, '10:00'),
    customerId: nameless.id,
  });
  await t.app.inject({
    method: 'PATCH',
    url: `/admin/businesses/${p.business.id}/status`,
    headers,
    payload: { status: 'APPROVED' },
  });

  const get = async (url: string) =>
    (await t.app.inject({ method: 'GET', url, headers })).json<unknown>();
  const people = adminUsersContract.parse(await get('/admin/users')).users;
  expect(people.find((u) => u.id === nameless.id)?.name).toBe('');
  const [business] = adminBusinessesContract.parse(await get('/admin/businesses')).businesses;
  expect(business?.ownerName).toBe('');
  expect(business?.workingHours[0]).toMatchObject({ breakStart: null, breakEnd: null });
  const [booking] = adminBookingsContract.parse(await get('/admin/bookings')).bookings;
  expect(booking?.customerName).toBe('');
  const overview = adminOverviewContract.parse(await get('/admin/overview'));
  expect(overview.recentActivity[0]?.adminName).toBe('Admin');
});
