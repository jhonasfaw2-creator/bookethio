import { randomUUID } from 'node:crypto';
import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { users } from '../../db/schema.js';
import { adminUser } from '../../../test/helpers/admin.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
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
  await resetDb(t.db);
});

const id = randomUUID();
/** All 10 admin routes the app calls, with a valid-looking body. */
const ROUTES: [method: 'GET' | 'POST' | 'PATCH', url: string, payload?: object][] = [
  ['GET', '/admin/overview'],
  ['GET', '/admin/reports'],
  ['GET', '/admin/users'],
  ['PATCH', `/admin/users/${id}/status`, { isActive: false }],
  ['GET', '/admin/businesses'],
  ['PATCH', `/admin/businesses/${id}/status`, { status: 'SUSPENDED' }],
  ['GET', '/admin/bookings'],
  ['GET', '/admin/categories'],
  ['POST', '/admin/categories', { name: 'Hacked', iconName: 'x' }],
  ['PATCH', '/admin/categories/barber', { isActive: false }],
];

const call = (method: string, url: string, headers: Record<string, string>, payload?: object) =>
  t.app.inject({ method: method as 'GET', url, headers, ...(payload ? { payload } : {}) });

describe('every admin route refuses everyone who is not an admin', () => {
  test('no token: 401', async () => {
    for (const [method, url, payload] of ROUTES) {
      expect((await call(method, url, {}, payload)).statusCode, `${method} ${url}`).toBe(401);
    }
  });

  test('customers and providers: 403', async () => {
    for (const role of ['CUSTOMER', 'PROVIDER'] as const) {
      const user = await createUser(t, { role, name: role });
      const headers = bearer(await tokenFor(t, user));
      for (const [method, url, payload] of ROUTES) {
        const res = await call(method, url, headers, payload);
        expect(res.statusCode, `${role} ${method} ${url}`).toBe(403);
      }
    }
  });

  test('a former admin with an old token: 403, because roles come from the database', async () => {
    const admin = await adminUser(t);
    await t.db.update(users).set({ role: 'CUSTOMER' }).where(eq(users.id, admin.user.id));
    for (const [method, url, payload] of ROUTES) {
      const res = await call(method, url, admin.headers, payload);
      expect(res.statusCode, `${method} ${url}`).toBe(403);
    }
  });

  test('an admin gets through', async () => {
    const admin = await adminUser(t);
    for (const [method, url] of ROUTES.filter(([m]) => m === 'GET')) {
      expect((await call(method, url, admin.headers)).statusCode, url).toBe(200);
    }
  });
});
