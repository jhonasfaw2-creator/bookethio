import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { buildTestApp, type TestApp } from '../../test/helpers/app.js';
import { resetDb } from '../../test/helpers/db.js';
import { refreshTokens, users } from './schema.js';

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

describe('users table', () => {
  test('new users are active, version 0, with no role chosen', async () => {
    const [user] = await t.db.insert(users).values({ phone: '+251911223344' }).returning();
    expect(user).toMatchObject({ isActive: true, tokenVersion: 0, role: null, name: null });
  });

  test('phone numbers are unique', async () => {
    await t.db.insert(users).values({ phone: '+251911223344' });
    await expect(t.db.insert(users).values({ phone: '+251911223344' })).rejects.toMatchObject({
      cause: { code: '23505' },
    });
  });

  test('deleting a user deletes their refresh tokens', async () => {
    const [user] = await t.db.insert(users).values({ phone: '+251911223344' }).returning();
    if (!user) throw new Error('insert failed');
    await t.db.insert(refreshTokens).values({
      userId: user.id,
      tokenHash: 'a'.repeat(64),
      familyId: crypto.randomUUID(),
      expiresAt: new Date(Date.now() + 60_000),
    });
    await t.db.delete(users).where(eq(users.id, user.id));
    expect(await t.db.select().from(refreshTokens)).toHaveLength(0);
  });
});
