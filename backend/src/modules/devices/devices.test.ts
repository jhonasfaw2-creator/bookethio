import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { deviceTokens } from '../../db/schema.js';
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

const register = (token: string, body: object) =>
  t.app.inject({ method: 'POST', url: '/me/devices', headers: bearer(token), payload: body });
const unregister = (token: string, pushToken: string) =>
  t.app.inject({
    method: 'DELETE',
    url: '/me/devices',
    headers: bearer(token),
    payload: { token: pushToken },
  });
const tokensOf = (userId: string) =>
  t.db.select().from(deviceTokens).where(eq(deviceTokens.userId, userId));

async function signedIn(name = 'Sara') {
  const user = await createUser(t, { role: 'CUSTOMER', name });
  return { user, token: await tokenFor(t, user) };
}

describe('push devices', () => {
  test('a phone registers its push token', async () => {
    const me = await signedIn();
    const res = await register(me.token, { token: 'fcm-token-1', platform: 'android' });
    expect(res.statusCode).toBe(204);
    expect((await tokensOf(me.user.id)).map((d) => d.token)).toEqual(['fcm-token-1']);
  });

  test('registering again is harmless', async () => {
    const me = await signedIn();
    await register(me.token, { token: 'fcm-token-1', platform: 'android' });
    await register(me.token, { token: 'fcm-token-1', platform: 'android' });
    expect(await tokensOf(me.user.id)).toHaveLength(1);
  });

  test('one person can have several phones', async () => {
    const me = await signedIn();
    await register(me.token, { token: 'phone-a', platform: 'android' });
    await register(me.token, { token: 'phone-b', platform: 'ios' });
    expect(await tokensOf(me.user.id)).toHaveLength(2);
  });

  test('a phone that changes account moves to the new account', async () => {
    const a = await signedIn('A');
    const b = await signedIn('B');
    await register(a.token, { token: 'shared-phone', platform: 'android' });
    await register(b.token, { token: 'shared-phone', platform: 'android' });
    expect(await tokensOf(a.user.id)).toHaveLength(0);
    expect(await tokensOf(b.user.id)).toHaveLength(1);
  });

  test('signing out removes only that phone', async () => {
    const me = await signedIn();
    await register(me.token, { token: 'phone-a', platform: 'android' });
    await register(me.token, { token: 'phone-b', platform: 'android' });
    expect((await unregister(me.token, 'phone-a')).statusCode).toBe(204);
    expect((await tokensOf(me.user.id)).map((d) => d.token)).toEqual(['phone-b']);
  });

  test("nobody can remove someone else's phone", async () => {
    const a = await signedIn('A');
    const b = await signedIn('B');
    await register(a.token, { token: 'phone-a', platform: 'android' });
    expect((await unregister(b.token, 'phone-a')).statusCode).toBe(204);
    expect(await tokensOf(a.user.id)).toHaveLength(1);
  });

  test('needs an account and a sensible body', async () => {
    const res = await t.app.inject({
      method: 'POST',
      url: '/me/devices',
      payload: { token: 'x', platform: 'android' },
    });
    expect(res.statusCode).toBe(401);
    const me = await signedIn();
    expect((await register(me.token, { token: '', platform: 'android' })).statusCode).toBe(400);
    expect((await register(me.token, { token: 'x', platform: 'fax' })).statusCode).toBe(400);
  });

  test('deleting the account forgets its phones', async () => {
    const me = await signedIn();
    await register(me.token, { token: 'phone-a', platform: 'android' });
    const res = await t.app.inject({
      method: 'DELETE',
      url: '/auth/account',
      headers: bearer(me.token),
    });
    expect(res.statusCode).toBeLessThan(300);
    expect(await tokensOf(me.user.id)).toHaveLength(0);
  });
});
