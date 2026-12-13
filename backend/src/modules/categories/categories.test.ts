import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, expect, test } from 'vitest';
import { categories } from '../../db/schema.js';
import { categoriesContract } from '../../../test/contract/providers.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { resetDb } from '../../../test/helpers/db.js';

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

const list = () => t.app.inject({ method: 'GET', url: '/categories' });

test('lists the active categories in order, with Amharic names, no sign-in needed', async () => {
  const res = await list();
  expect(res.statusCode).toBe(200);
  const body = categoriesContract.parse(res.json());
  expect(body.categories.map((c) => c.id)).toEqual([
    'barber',
    'beauty',
    'fitness',
    'medical',
    'auto',
    'photography',
    'cleaning',
    'moving',
    'other',
  ]);
  expect(body.categories[1]).toEqual({
    id: 'beauty',
    name: 'Beauty',
    nameAm: 'ውበት',
    iconName: 'beauty',
  });
});

test('a category an admin switched off is left out', async () => {
  await t.db.update(categories).set({ isActive: false }).where(eq(categories.id, 'moving'));
  const body = categoriesContract.parse((await list()).json());
  expect(body.categories.map((c) => c.id)).not.toContain('moving');
  expect(body.categories).toHaveLength(8);
});
