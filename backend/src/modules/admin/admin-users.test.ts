import { randomUUID } from 'node:crypto';
import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { adminAuditLog } from '../../db/schema.js';
import { adminUserContract, adminUsersContract } from '../../../test/contract/admin.contract.js';
import { adminUser } from '../../../test/helpers/admin.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { login, sendCode, verify } from '../../../test/helpers/auth.js';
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

const list = async (headers: Record<string, string>, query = '') => {
  const res = await t.app.inject({ method: 'GET', url: `/admin/users${query}`, headers });
  expect(res.statusCode).toBe(200);
  return adminUsersContract.parse(res.json()).users;
};
const setActive = (headers: Record<string, string>, id: string, isActive: unknown) =>
  t.app.inject({
    method: 'PATCH',
    url: `/admin/users/${id}/status`,
    headers,
    payload: { isActive },
  });
const audits = () => t.db.select().from(adminAuditLog);

describe('GET /admin/users', () => {
  test('newest first, with search, role filter and paging', async () => {
    const admin = await adminUser(t);
    t.clock.advance(1000);
    const sara = await createUser(t, { role: 'CUSTOMER', name: 'Sara Bekele' });
    t.clock.advance(1000);
    const abebe = await createUser(t, { role: 'PROVIDER', name: 'Abebe 100%' });
    t.clock.advance(1000);
    const midSignup = await createUser(t, { role: null });

    const all = await list(admin.headers);
    expect(all.map((u) => u.id).slice(0, 3)).toEqual([midSignup.id, abebe.id, sara.id]);
    expect(all.find((u) => u.id === sara.id)).toMatchObject({
      name: 'Sara Bekele',
      phone: sara.phone,
      email: '',
      role: 'CUSTOMER',
      isActive: true,
    });
    expect(all.find((u) => u.id === midSignup.id)?.role).toBe('CUSTOMER');

    expect((await list(admin.headers, '?q=sara')).map((u) => u.id)).toEqual([sara.id]);
    expect((await list(admin.headers, `?q=${abebe.phone.slice(-4)}`)).map((u) => u.id)).toEqual([
      abebe.id,
    ]);
    expect((await list(admin.headers, '?q=%25')).map((u) => u.id)).toEqual([abebe.id]);
    expect((await list(admin.headers, '?role=PROVIDER')).map((u) => u.id)).toEqual([abebe.id]);
    expect(await list(admin.headers, '?limit=1')).toHaveLength(1);

    const bad = await t.app.inject({
      method: 'GET',
      url: '/admin/users?role=OWNER',
      headers: admin.headers,
    });
    expect(bad.statusCode).toBe(400);
  });
});

describe('PATCH /admin/users/:id/status', () => {
  test('suspending ends every session at once, and is recorded', async () => {
    const admin = await adminUser(t);
    const sara = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
    const session = await login(t, sara.phone);

    const res = await setActive(admin.headers, sara.id, false);
    expect(res.statusCode).toBe(200);
    expect(adminUserContract.parse(res.json())).toMatchObject({ id: sara.id, isActive: false });

    const call = await t.app.inject({
      method: 'GET',
      url: '/me/notifications',
      headers: bearer(session.tokens.accessToken),
    });
    expect([401, 403]).toContain(call.statusCode);
    const refresh = await t.app.inject({
      method: 'POST',
      url: '/auth/refresh',
      payload: { refreshToken: session.tokens.refreshToken },
    });
    expect([401, 403]).toContain(refresh.statusCode);

    t.clock.advance(31_000); // past the 30-second wait between codes
    const again = await verify(t, sara.phone, await sendCode(t, sara.phone));
    expect(again.statusCode).toBe(403);

    expect(await audits()).toMatchObject([
      { adminId: admin.user.id, action: 'USER_SUSPENDED', entityType: 'USER', entityId: sara.id },
    ]);
  });

  test('restoring lets them sign in again, and is recorded', async () => {
    const admin = await adminUser(t);
    const sara = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
    await setActive(admin.headers, sara.id, false);
    const res = await setActive(admin.headers, sara.id, true);
    expect(res.json()).toMatchObject({ isActive: true });
    await expect(login(t, sara.phone)).resolves.toBeDefined();
    expect((await audits()).map((a) => a.action)).toEqual(['USER_SUSPENDED', 'USER_REACTIVATED']);
  });

  test('setting the status it already has changes nothing and records nothing', async () => {
    const admin = await adminUser(t);
    const sara = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
    const res = await setActive(admin.headers, sara.id, true);
    expect(res.statusCode).toBe(200);
    expect(await audits()).toHaveLength(0);
  });

  test('an admin cannot change their own status', async () => {
    const admin = await adminUser(t);
    const res = await setActive(admin.headers, admin.user.id, false);
    expect(res.statusCode).toBe(409);
    expect(res.json()).toMatchObject({ code: 'CANNOT_CHANGE_SELF' });
    expect(await audits()).toHaveLength(0);
  });

  test('unknown users and bad input', async () => {
    const admin = await adminUser(t);
    for (const id of [randomUUID(), 'nope']) {
      const res = await setActive(admin.headers, id, false);
      expect(res.statusCode).toBe(404);
      expect(res.json()).toMatchObject({ code: 'NOT_FOUND' });
    }
    const sara = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
    expect((await setActive(admin.headers, sara.id, 'no')).statusCode).toBe(400);
    const [row] = await t.db
      .select()
      .from(adminAuditLog)
      .where(eq(adminAuditLog.entityId, sara.id));
    expect(row).toBeUndefined();
  });
});
