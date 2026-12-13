import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { adminAuditLog } from '../../db/schema.js';
import {
  adminCategoriesContract,
  adminCategoryContract,
} from '../../../test/contract/admin.contract.js';
import { adminUser } from '../../../test/helpers/admin.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { resetDb } from '../../../test/helpers/db.js';
import { createBusiness, onboardingBody } from '../../../test/helpers/providers.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';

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

const list = async (headers: Record<string, string>) => {
  const res = await t.app.inject({ method: 'GET', url: '/admin/categories', headers });
  expect(res.statusCode).toBe(200);
  return adminCategoriesContract.parse(res.json()).categories;
};
const create = (headers: Record<string, string>, payload: Record<string, unknown>) =>
  t.app.inject({ method: 'POST', url: '/admin/categories', headers, payload });
const edit = (headers: Record<string, string>, id: string, payload: Record<string, unknown>) =>
  t.app.inject({ method: 'PATCH', url: `/admin/categories/${id}`, headers, payload });
const publicIds = async () =>
  (await t.app.inject({ method: 'GET', url: '/categories' }))
    .json<{ categories: { id: string }[] }>()
    .categories.map((c) => c.id);

describe('admin categories', () => {
  test('lists every category in order with how many businesses use it', async () => {
    const admin = await adminUser(t);
    await createBusiness(t);
    const rows = await list(admin.headers);
    expect(rows.map((c) => c.id)).toEqual([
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
    expect(rows[0]).toMatchObject({ name: 'Barber', businessCount: 1, isActive: true });
    expect(rows[1]?.businessCount).toBe(0);
  });

  test('a new category appears last, is usable at once, and is recorded', async () => {
    const admin = await adminUser(t);
    const res = await create(admin.headers, { name: 'Tutoring', iconName: 'school' });
    expect(res.statusCode).toBe(201);
    expect(adminCategoryContract.parse(res.json())).toEqual({
      id: 'tutoring',
      name: 'Tutoring',
      iconName: 'school',
      businessCount: 0,
      isActive: true,
    });
    expect((await list(admin.headers)).at(-1)?.id).toBe('tutoring');
    expect(await publicIds()).toContain('tutoring');
    await expect(createBusiness(t, { categoryId: 'tutoring' })).resolves.toBeDefined();
    expect(await t.db.select().from(adminAuditLog)).toMatchObject([
      { action: 'CATEGORY_CREATED', entityType: 'CATEGORY', entityId: 'tutoring' },
    ]);

    const again = await create(admin.headers, { name: 'tutoring!', iconName: 'school' });
    expect(again.statusCode).toBe(409);
    expect(again.json()).toMatchObject({ code: 'CATEGORY_EXISTS' });
  });

  test('turning one off hides it from new providers but keeps existing businesses', async () => {
    const admin = await adminUser(t);
    const existing = await createBusiness(t);
    const res = await edit(admin.headers, 'barber', { isActive: false });
    expect(res.statusCode).toBe(200);
    expect(res.json()).toMatchObject({ id: 'barber', isActive: false, businessCount: 1 });

    expect(await publicIds()).not.toContain('barber');
    const owner = await createUser(t, { role: 'PROVIDER', name: 'New' });
    const onboard = await t.app.inject({
      method: 'POST',
      url: '/providers/me',
      headers: bearer(await tokenFor(t, owner)),
      payload: onboardingBody({ categoryId: 'barber' }),
    });
    expect(onboard.statusCode).toBe(400);
    expect(onboard.json()).toMatchObject({ details: { categoryId: expect.any(String) } });

    const listed = await t.app.inject({ method: 'GET', url: '/providers' });
    expect(listed.json<{ providers: { id: string }[] }>().providers.map((p) => p.id)).toEqual([
      existing.business.id,
    ]);
    expect(await t.db.select().from(adminAuditLog)).toMatchObject([
      {
        action: 'CATEGORY_UPDATED',
        entityId: 'barber',
        details: { isActive: { from: true, to: false } },
      },
    ]);
  });

  test('renaming records before and after; an unchanged edit records nothing', async () => {
    const admin = await adminUser(t);
    const res = await edit(admin.headers, 'auto', { name: 'Car care', iconName: 'car' });
    expect(res.json()).toMatchObject({ id: 'auto', name: 'Car care', iconName: 'car' });
    await edit(admin.headers, 'auto', { name: 'Car care' });
    const rows = await t.db.select().from(adminAuditLog);
    expect(rows).toHaveLength(1);
    expect(rows[0]?.details).toEqual({
      name: { from: 'Auto', to: 'Car care' },
      iconName: { from: expect.any(String), to: 'car' },
    });
  });

  test('bad input and unknown ids', async () => {
    const admin = await adminUser(t);
    expect((await edit(admin.headers, 'nope', { isActive: false })).statusCode).toBe(404);
    for (const payload of [
      { name: '', iconName: 'x' },
      { name: 'x'.repeat(41), iconName: 'x' },
      { name: 'ሞግዚት', iconName: 'x' },
      { iconName: 'x' },
    ]) {
      const res = await create(admin.headers, payload);
      expect(res.statusCode, JSON.stringify(payload)).toBe(400);
      expect(res.json()).toMatchObject({ details: { name: expect.any(String) } });
    }
    expect((await edit(admin.headers, 'auto', { name: '' })).statusCode).toBe(400);
  });
});
