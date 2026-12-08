import { afterAll, beforeAll, beforeEach, expect, test } from 'vitest';
import { businesses } from '../db/schema.js';
import { providerListContract } from '../../test/contract/providers.contract.js';
import { buildTestApp, type TestApp } from '../../test/helpers/app.js';
import { resetDb } from '../../test/helpers/db.js';
import { seedDemo } from './seed-demo.js';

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

test('creates six browsable demo providers, and running it again adds nothing', async () => {
  expect(await seedDemo(t.db, { env: 'development' })).toEqual({ created: 6 });
  expect(await seedDemo(t.db, { env: 'development' })).toEqual({ created: 0 });
  expect(await t.db.select().from(businesses)).toHaveLength(6);

  const res = await t.app.inject({ method: 'GET', url: '/providers?limit=50' });
  const body = providerListContract.parse(res.json());
  expect(body.total).toBe(6);
  expect(new Set(body.providers.map((p) => p.categoryId)).size).toBeGreaterThanOrEqual(5);
  const bole = await t.app.inject({ method: 'GET', url: '/providers?location=Bole' });
  expect(providerListContract.parse(bole.json()).total).toBeGreaterThan(0);
});

test('refuses to run in production', async () => {
  await expect(seedDemo(t.db, { env: 'production' })).rejects.toThrow(/production/);
  expect(await t.db.select().from(businesses)).toHaveLength(0);
});
