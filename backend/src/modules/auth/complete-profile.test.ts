import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { refreshTokens, users, type Role } from '../../db/schema.js';
import { authResponseContract } from '../../../test/contract/auth.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { claimsOf, login } from '../../../test/helpers/auth.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer } from '../../../test/helpers/users.js';

const PHONE = '+251911223344';
let t: TestApp;

beforeAll(async () => {
  t = await buildTestApp();
  await t.app.ready();
});
afterAll(async () => {
  await t.close();
});
beforeEach(async () => {
  await resetDb(t.db);
});

function complete(token: string, body: Record<string, unknown>) {
  return t.app.inject({
    method: 'POST',
    url: '/auth/complete-profile',
    headers: bearer(token),
    payload: { phone: PHONE, name: 'Abebe Kebede', ...body },
  });
}

async function returningUser(role: Role) {
  await t.db.insert(users).values({ phone: PHONE, role, name: 'Old Name' });
  t.clock.advance(31_000);
  return login(t, PHONE);
}

describe('POST /auth/complete-profile', () => {
  test('without a token the answer is 401, before the body is even checked', async () => {
    const res = await t.app.inject({ method: 'POST', url: '/auth/complete-profile', payload: {} });
    expect(res.statusCode).toBe(401);
    expect(res.json()).toMatchObject({ code: 'UNAUTHORIZED' });
  });

  test('a session that was ended cannot be revived through complete-profile', async () => {
    const session = await login(t, PHONE);
    await t.app.inject({
      method: 'POST',
      url: '/auth/logout',
      payload: { refreshToken: session.tokens.refreshToken },
    });
    const res = await complete(session.tokens.accessToken, { accountType: 'CUSTOMER' });
    expect(res.statusCode).toBe(401);
    expect(res.json()).toMatchObject({ code: 'TOKEN_REVOKED' });
    const live = await t.db.select().from(refreshTokens);
    expect(live.filter((r) => r.revokedAt === null)).toHaveLength(0);
  });

  test('a new user chooses Provider and gets a full session', async () => {
    const session = await login(t, PHONE);
    const res = await complete(session.tokens.accessToken, {
      accountType: 'PROVIDER',
      name: '  Abebe Kebede ',
      // Ignored: photos change only through PUT /me/photo.
      photoUrl: 'mock://photo.jpg',
    });
    expect(res.statusCode).toBe(200);
    const body = authResponseContract.parse(res.json());
    expect(body.user).toMatchObject({
      role: 'PROVIDER',
      name: 'Abebe Kebede',
      photoUrl: null,
      isNewUser: false,
    });
    expect((await claimsOf(t, body.tokens.accessToken)).scope).toBe('full');

    // The onboarding refresh token is replaced, not left behind.
    const old = await t.db.select().from(refreshTokens);
    expect(old.filter((r) => r.revokedAt === null)).toHaveLength(1);
  });

  test('nobody can make themselves an admin', async () => {
    const session = await login(t, PHONE);
    const res = await complete(session.tokens.accessToken, { accountType: 'ADMIN' });
    expect(res.statusCode).toBe(403);
    expect(res.json()).toMatchObject({ code: 'ROLE_NOT_ALLOWED' });
  });

  test('the phone must belong to the signed-in user', async () => {
    const session = await login(t, PHONE);
    const res = await complete(session.tokens.accessToken, {
      accountType: 'CUSTOMER',
      phone: '+251922334455',
    });
    expect(res.statusCode).toBe(403);
    expect(res.json()).toMatchObject({ code: 'PHONE_MISMATCH' });
  });

  test('a returning customer who picks Provider becomes a provider', async () => {
    const session = await returningUser('CUSTOMER');
    const res = await complete(session.tokens.accessToken, { accountType: 'PROVIDER' });
    expect(res.json()).toMatchObject({ user: { role: 'PROVIDER', isNewUser: false } });
  });

  test.each(['PROVIDER', 'ADMIN'] as const)(
    'a returning %s who taps Customer keeps their role',
    async (role) => {
      const session = await returningUser(role);
      const res = await complete(session.tokens.accessToken, { accountType: 'CUSTOMER' });
      expect(res.statusCode).toBe(200);
      expect(res.json()).toMatchObject({ user: { role, name: 'Abebe Kebede' } });
      const [row] = await t.db.select().from(users).where(eq(users.phone, PHONE));
      expect(row?.role).toBe(role);
    },
  );

  test('name must be 2 to 60 characters', async () => {
    const session = await login(t, PHONE);
    for (const name of ['A', 'x'.repeat(61)]) {
      const res = await complete(session.tokens.accessToken, { accountType: 'CUSTOMER', name });
      expect(res.statusCode).toBe(400);
      expect(res.json()).toMatchObject({
        code: 'VALIDATION_ERROR',
        details: { name: expect.any(String) },
      });
    }
  });

  test('requires a signed-in user', async () => {
    const res = await t.app.inject({
      method: 'POST',
      url: '/auth/complete-profile',
      payload: { phone: PHONE, accountType: 'CUSTOMER', name: 'Abebe' },
    });
    expect(res.statusCode).toBe(401);
  });
});
