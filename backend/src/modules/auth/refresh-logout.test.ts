import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { refreshTokens, users } from '../../db/schema.js';
import { hashToken } from '../../lib/auth/crypto.js';
import { authResponseContract } from '../../../test/contract/auth.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { claimsOf, login } from '../../../test/helpers/auth.js';
import { resetDb } from '../../../test/helpers/db.js';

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

const refresh = (refreshToken: string) =>
  t.app.inject({ method: 'POST', url: '/auth/refresh', payload: { refreshToken } });
const logout = (refreshToken: string) =>
  t.app.inject({ method: 'POST', url: '/auth/logout', payload: { refreshToken } });

async function customerSession() {
  await t.db.insert(users).values({ phone: PHONE, role: 'CUSTOMER', name: 'Selam' });
  return login(t, PHONE);
}

describe('POST /auth/refresh', () => {
  test('swaps a refresh token for a new pair and retires the old one', async () => {
    const session = await customerSession();
    const res = await refresh(session.tokens.refreshToken);
    expect(res.statusCode).toBe(200);
    const next = authResponseContract.parse(res.json());
    expect(next.tokens.refreshToken).not.toBe(session.tokens.refreshToken);
    expect(next.user).toMatchObject({ role: 'CUSTOMER', isNewUser: false });

    const [old] = await t.db
      .select()
      .from(refreshTokens)
      .where(eq(refreshTokens.tokenHash, hashToken(session.tokens.refreshToken)));
    const [fresh] = await t.db
      .select()
      .from(refreshTokens)
      .where(eq(refreshTokens.tokenHash, hashToken(next.tokens.refreshToken)));
    expect(old?.revokedAt).not.toBeNull();
    expect(old?.replacedBy).toBe(fresh?.id);
    expect(fresh?.familyId).toBe(old?.familyId);
  });

  test('reusing an old refresh token revokes the whole session', async () => {
    const session = await customerSession();
    const next = authResponseContract.parse((await refresh(session.tokens.refreshToken)).json());

    const reuse = await refresh(session.tokens.refreshToken);
    expect(reuse.statusCode).toBe(401);
    expect(reuse.json()).toMatchObject({ code: 'REFRESH_REUSED' });

    // The thief's copy and the real user's copy are both dead now.
    expect((await refresh(next.tokens.refreshToken)).json()).toMatchObject({
      code: 'REFRESH_REUSED',
    });
  });

  test('two refreshes with the same token at once: one wins, then the session is revoked', async () => {
    const session = await customerSession();
    const results = await Promise.all([
      refresh(session.tokens.refreshToken),
      refresh(session.tokens.refreshToken),
    ]);
    const winner = results.find((r) => r.statusCode === 200);
    const loser = results.find((r) => r.statusCode === 401);
    expect(winner).toBeDefined();
    expect(loser?.json()).toMatchObject({ code: 'REFRESH_REUSED' });
    const next = authResponseContract.parse(winner?.json());
    expect((await refresh(next.tokens.refreshToken)).json()).toMatchObject({
      code: 'REFRESH_REUSED',
    });
  });

  test('unknown token: REFRESH_INVALID', async () => {
    const res = await refresh('x'.repeat(43));
    expect(res.statusCode).toBe(401);
    expect(res.json()).toMatchObject({ code: 'REFRESH_INVALID' });
  });

  test('expired token: REFRESH_EXPIRED', async () => {
    const session = await customerSession();
    t.clock.advance(60 * 24 * 60 * 60_000 + 1);
    const res = await refresh(session.tokens.refreshToken);
    expect(res.statusCode).toBe(401);
    expect(res.json()).toMatchObject({ code: 'REFRESH_EXPIRED' });
  });

  test('disabled account: ACCOUNT_DISABLED', async () => {
    const session = await customerSession();
    await t.db.update(users).set({ isActive: false }).where(eq(users.phone, PHONE));
    const res = await refresh(session.tokens.refreshToken);
    expect(res.statusCode).toBe(403);
    expect(res.json()).toMatchObject({ code: 'ACCOUNT_DISABLED' });
  });

  test('a user still setting up stays in onboarding', async () => {
    const session = await login(t, PHONE);
    const next = authResponseContract.parse((await refresh(session.tokens.refreshToken)).json());
    expect(next.user.isNewUser).toBe(true);
    expect((await claimsOf(t, next.tokens.accessToken)).scope).toBe('onboarding');
  });
});

describe('POST /auth/logout', () => {
  test('ends the session so its refresh token stops working', async () => {
    const session = await customerSession();
    const res = await logout(session.tokens.refreshToken);
    expect(res.statusCode).toBe(204);
    expect((await refresh(session.tokens.refreshToken)).json()).toMatchObject({
      code: 'REFRESH_REUSED',
    });
  });

  test('is idempotent and never reveals whether a token existed', async () => {
    expect((await logout('x'.repeat(43))).statusCode).toBe(204);
    const session = await customerSession();
    expect((await logout(session.tokens.refreshToken)).statusCode).toBe(204);
    expect((await logout(session.tokens.refreshToken)).statusCode).toBe(204);
  });
});
