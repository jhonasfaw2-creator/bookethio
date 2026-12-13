import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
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
  await resetDb(t.db);
});

const create = async (overrides: Record<string, unknown>) => {
  const owner = await createUser(t, { role: 'PROVIDER', name: 'Owner' });
  const token = await tokenFor(t, owner);
  const res = await t.app.inject({
    method: 'POST',
    url: '/providers/me',
    headers: bearer(token),
    payload: onboardingBody(overrides),
  });
  return { res, token };
};

describe('the "other" category', () => {
  test('a business that does something else names it, and customers see that name', async () => {
    const { res } = await create({ categoryId: 'other', customCategory: 'Tailor' });
    expect(res.statusCode).toBe(201);
    const mine = res.json<{ id: string; categoryName: string; customCategory: string }>();
    expect(mine).toMatchObject({ categoryName: 'Tailor', customCategory: 'Tailor' });

    const detail = await t.app.inject({ method: 'GET', url: `/providers/${mine.id}` });
    expect(detail.json<{ categoryId: string; categoryName: string }>()).toMatchObject({
      categoryId: 'other',
      categoryName: 'Tailor',
    });
  });

  test('"other" without a name is refused', async () => {
    const { res } = await create({ categoryId: 'other' });
    expect(res.statusCode).toBe(400);
    expect(res.json<{ details: Record<string, string> }>().details.customCategory).toBeDefined();
  });

  test('a listed category drops any custom name', async () => {
    const { res, token } = await create({ categoryId: 'other', customCategory: 'Tailor' });
    expect(res.statusCode).toBe(201);
    const edited = await t.app.inject({
      method: 'PATCH',
      url: '/providers/me',
      headers: bearer(token),
      payload: { categoryId: 'barber' },
    });
    expect(edited.json()).toMatchObject({ categoryName: 'Barber', customCategory: null });
  });
});

describe('premium services', () => {
  test('a premium service keeps what it includes, in the menu and on the page', async () => {
    const { token, business } = await createBusiness(t);
    const res = await t.app.inject({
      method: 'POST',
      url: '/providers/me/services',
      headers: bearer(token),
      payload: {
        name: 'Royal shave',
        durationMins: 60,
        priceETB: 900,
        isPremium: true,
        included: ['Hot towel', 'Head massage'],
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json()).toMatchObject({ isPremium: true, included: ['Hot towel', 'Head massage'] });

    const page = await t.app.inject({ method: 'GET', url: `/providers/${business.id}` });
    const services = page.json<{
      services: { name: string; isPremium: boolean; included: string[] }[];
    }>().services;
    expect(services.find((s) => s.name === 'Royal shave')).toMatchObject({
      isPremium: true,
      included: ['Hot towel', 'Head massage'],
    });
    expect(services.find((s) => s.name === 'Haircut')).toMatchObject({
      isPremium: false,
      included: [],
    });
  });
});
