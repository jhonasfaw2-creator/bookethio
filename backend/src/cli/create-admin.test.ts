import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { users } from '../db/schema.js';
import { buildTestApp, type TestApp } from '../../test/helpers/app.js';
import { resetDb } from '../../test/helpers/db.js';
import { createAdmin } from './create-admin.js';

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

describe('createAdmin', () => {
  test('creates a new admin from a local-format phone', async () => {
    const result = await createAdmin(t.db, { phone: '0911223344', name: 'Yohannes' });
    expect(result.created).toBe(true);
    expect(result.user).toMatchObject({ phone: '+251911223344', role: 'ADMIN', name: 'Yohannes' });
  });

  test('promotes an existing customer and invalidates their old tokens', async () => {
    await t.db.insert(users).values({ phone: '+251911223344', role: 'CUSTOMER', name: 'Old' });
    const result = await createAdmin(t.db, { phone: '+251911223344', name: 'Yohannes' });
    expect(result.created).toBe(false);
    expect(result.user).toMatchObject({ role: 'ADMIN', name: 'Yohannes', tokenVersion: 1 });
  });

  test('rejects a bad phone or a too-short name', async () => {
    await expect(createAdmin(t.db, { phone: '12345', name: 'Yohannes' })).rejects.toMatchObject({
      code: 'VALIDATION_ERROR',
    });
    await expect(createAdmin(t.db, { phone: '0911223344', name: 'Y' })).rejects.toMatchObject({
      code: 'VALIDATION_ERROR',
    });
  });
});
