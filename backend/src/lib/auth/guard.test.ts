import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { users } from '../../db/schema.js';
import { buildTestApp, testConfig, type TestApp } from '../../../test/helpers/app.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';
import { requireAuth } from './guard.js';

let t: TestApp;

beforeAll(async () => {
  t = await buildTestApp();
  const deps = { db: t.db, config: testConfig, now: t.clock.now };
  t.app.get('/t/any', { preHandler: requireAuth(deps) }, (req) => ({ id: req.auth?.user.id }));
  t.app.get('/t/admin', { preHandler: requireAuth(deps, { roles: ['ADMIN'] }) }, () => ({
    ok: true,
  }));
  t.app.get('/t/onboarding', { preHandler: requireAuth(deps, { allowOnboarding: true }) }, () => ({
    ok: true,
  }));
  await t.app.ready();
});
afterAll(async () => {
  await t.close();
});
beforeEach(async () => {
  await resetDb(t.db);
});

const get = (url: string, headers: Record<string, string> = {}) =>
  t.app.inject({ method: 'GET', url, headers });

describe('requireAuth', () => {
  test('a valid token reaches the route with the user attached', async () => {
    const user = await createUser(t, { role: 'CUSTOMER' });
    const res = await get('/t/any', bearer(await tokenFor(t, user)));
    expect(res.statusCode).toBe(200);
    expect(res.json()).toEqual({ id: user.id });
  });

  test('missing or malformed token: 401 UNAUTHORIZED', async () => {
    for (const headers of [
      {},
      { authorization: 'Bearer garbage' },
      { authorization: 'Basic abc' },
    ]) {
      const res = await get('/t/any', headers);
      expect(res.statusCode).toBe(401);
      expect(res.json()).toMatchObject({ code: 'UNAUTHORIZED' });
    }
  });

  test('expired token: 401 TOKEN_EXPIRED', async () => {
    const user = await createUser(t, { role: 'CUSTOMER' });
    const token = await tokenFor(t, user, { ttl: '15m' });
    t.clock.advance(16 * 60_000);
    expect((await get('/t/any', bearer(token))).json()).toMatchObject({ code: 'TOKEN_EXPIRED' });
  });

  test('token version changed after issue: 401 TOKEN_REVOKED', async () => {
    const user = await createUser(t, { role: 'CUSTOMER' });
    const token = await tokenFor(t, user);
    await t.db.update(users).set({ tokenVersion: 1 }).where(eq(users.id, user.id));
    const res = await get('/t/any', bearer(token));
    expect(res.statusCode).toBe(401);
    expect(res.json()).toMatchObject({ code: 'TOKEN_REVOKED' });
  });

  test('account disabled after issue: 403 ACCOUNT_DISABLED', async () => {
    const user = await createUser(t, { role: 'CUSTOMER' });
    const token = await tokenFor(t, user);
    await t.db.update(users).set({ isActive: false }).where(eq(users.id, user.id));
    const res = await get('/t/any', bearer(token));
    expect(res.statusCode).toBe(403);
    expect(res.json()).toMatchObject({ code: 'ACCOUNT_DISABLED' });
  });

  test('deleted user: 401 UNAUTHORIZED', async () => {
    const user = await createUser(t, { role: 'CUSTOMER' });
    const token = await tokenFor(t, user);
    await t.db.delete(users).where(eq(users.id, user.id));
    expect((await get('/t/any', bearer(token))).json()).toMatchObject({ code: 'UNAUTHORIZED' });
  });

  test('user without a role: PROFILE_INCOMPLETE, except on onboarding routes', async () => {
    const user = await createUser(t);
    const token = await tokenFor(t, user);
    const res = await get('/t/any', bearer(token));
    expect(res.statusCode).toBe(403);
    expect(res.json()).toMatchObject({ code: 'PROFILE_INCOMPLETE' });
    expect((await get('/t/onboarding', bearer(token))).statusCode).toBe(200);
  });

  test('wrong role: 403 FORBIDDEN; right role passes', async () => {
    const customer = await createUser(t, { role: 'CUSTOMER' });
    const admin = await createUser(t, { role: 'ADMIN' });
    const denied = await get('/t/admin', bearer(await tokenFor(t, customer)));
    expect(denied.statusCode).toBe(403);
    expect(denied.json()).toMatchObject({ code: 'FORBIDDEN' });
    expect((await get('/t/admin', bearer(await tokenFor(t, admin)))).statusCode).toBe(200);
  });
});
