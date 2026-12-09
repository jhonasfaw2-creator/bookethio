import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { businesses, categories, services, workingHours } from '../../db/schema.js';
import { myBusinessContract } from '../../../test/contract/providers.contract.js';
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

async function provider() {
  const owner = await createUser(t, { role: 'PROVIDER' });
  return { owner, token: await tokenFor(t, owner) };
}

const create = (token: string, body: Record<string, unknown> = onboardingBody()) =>
  t.app.inject({ method: 'POST', url: '/providers/me', headers: bearer(token), payload: body });
const get = (token: string) =>
  t.app.inject({ method: 'GET', url: '/providers/me', headers: bearer(token) });
const patch = (token: string, body: Record<string, unknown>) =>
  t.app.inject({ method: 'PATCH', url: '/providers/me', headers: bearer(token), payload: body });

describe('POST /providers/me', () => {
  test("the app's onboarding creates a business that is live right away", async () => {
    const { token } = await provider();
    const res = await create(token);
    expect(res.statusCode).toBe(201);
    const body = myBusinessContract.parse(res.json());
    expect(body).toMatchObject({
      businessName: 'Abebe Barber',
      categoryId: 'barber',
      categoryName: 'Barber',
      categoryNameAm: 'የወንድ ፀጉር',
      location: 'Bole, Addis Ababa',
      phone: '+251911223344',
      status: 'PENDING',
      acceptingBookings: true,
      instantBooking: false,
      openTime: 8,
      closeTime: 20,
      ratingAvg: 0,
      ratingCount: 0,
      slug: 'abebe-barber',
      description: null,
      logoUrl: null,
    });
    const svc = await t.db.select().from(services).where(eq(services.businessId, body.id));
    expect(svc.map((s) => [s.name, s.durationMins, s.priceSantim]).sort()).toEqual([
      ['Haircut', 30, 15000],
      ['Skin Fade', 45, 25000],
    ]);
    const hours = await t.db
      .select()
      .from(workingHours)
      .where(eq(workingHours.businessId, body.id));
    expect(hours).toHaveLength(6);
    expect(hours[0]).toMatchObject({ openMin: 480, closeMin: 1200, breakStartMin: 780 });
  });

  test('a local phone number is stored in international form', async () => {
    const { token } = await provider();
    const body = myBusinessContract.parse(
      (await create(token, onboardingBody({ phone: '0911223344' }))).json(),
    );
    expect(body.phone).toBe('+251911223344');
  });

  test('without working hours, Monday to Saturday opens from openTime to closeTime', async () => {
    const { token } = await provider();
    const res = await create(
      token,
      onboardingBody({ workingHours: undefined, openTime: 9, closeTime: 18 }),
    );
    const body = myBusinessContract.parse(res.json());
    const hours = await t.db
      .select()
      .from(workingHours)
      .where(eq(workingHours.businessId, body.id));
    expect(hours.map((h) => h.dayOfWeek).sort()).toEqual([1, 2, 3, 4, 5, 6]);
    expect(hours[0]).toMatchObject({ openMin: 540, closeMin: 1080, breakStartMin: null });
  });

  test('running onboarding again is refused and the first business is untouched', async () => {
    const { token } = await provider();
    const first = myBusinessContract.parse((await create(token)).json());
    const again = await create(
      token,
      onboardingBody({ businessName: 'Other Name', services: [], workingHours: [] }),
    );
    expect(again.statusCode).toBe(409);
    expect(again.json()).toMatchObject({ code: 'BUSINESS_EXISTS' });
    expect(myBusinessContract.parse((await get(token)).json()).businessName).toBe('Abebe Barber');
    expect(
      await t.db.select().from(services).where(eq(services.businessId, first.id)),
    ).toHaveLength(2);
    expect(
      await t.db.select().from(workingHours).where(eq(workingHours.businessId, first.id)),
    ).toHaveLength(6);
  });

  test('a double-tapped Publish creates one business; the other tap gets BUSINESS_EXISTS', async () => {
    const { token } = await provider();
    const results = await Promise.all([create(token), create(token), create(token)]);
    expect(results.map((r) => r.statusCode).sort()).toEqual([201, 409, 409]);
    expect(await t.db.select().from(businesses)).toHaveLength(1);
  });

  test('shops with the same name signing up at the same moment all get their own link', async () => {
    const tokens = await Promise.all([1, 2, 3, 4].map(async () => (await provider()).token));
    const results = await Promise.all(tokens.map((token) => create(token)));
    expect(results.map((r) => r.statusCode)).toEqual([201, 201, 201, 201]);
    const slugs = results.map((r) => myBusinessContract.parse(r.json()).slug);
    expect(new Set(slugs).size).toBe(4);
  });

  test('two businesses with the same name get different share links', async () => {
    const a = await createBusiness(t);
    const b = await createBusiness(t);
    expect(a.business.slug).toBe('abebe-barber');
    expect(b.business.slug).toMatch(/^abebe-barber-[a-z0-9]{4}$/);
  });

  test.each(['Privacy', 'Support', 'Admin', 'Terms', 'API'])(
    'a business called "%s" never takes a link the website needs',
    async (businessName) => {
      const { business } = await createBusiness(t, { businessName });
      expect(business.slug).toMatch(new RegExp(`^${businessName.toLowerCase()}-[a-z0-9]{4}$`));
    },
  );

  test('an Amharic name still gets a share link', async () => {
    const { business } = await createBusiness(t, { businessName: 'ቆንጆ ሳሎን' });
    expect(business.businessName).toBe('ቆንጆ ሳሎን');
    expect(business.slug).toMatch(/^business(-[a-z0-9]{4})?$/);
  });

  test.each([
    ['categoryId', { categoryId: 'nope' }],
    ['closeTime', { openTime: 18, closeTime: 9 }],
    ['phone', { phone: '12345' }],
    ['businessName', { businessName: ' ' }],
    [
      'workingHours',
      {
        workingHours: [
          { dayOfWeek: 1, openTime: '08:00', closeTime: '18:00', breakStart: '12:00' },
        ],
      },
    ],
    ['workingHours', { workingHours: [{ dayOfWeek: 1, openTime: '18:00', closeTime: '08:00' }] }],
    [
      'workingHours',
      {
        workingHours: [
          { dayOfWeek: 1, openTime: '08:00', closeTime: '18:00' },
          { dayOfWeek: 1, openTime: '09:00', closeTime: '17:00' },
        ],
      },
    ],
    ['services', { services: [{ name: 'X', durationMins: 2, priceETB: 10 }] }],
  ])('bad %s is a 400 that names the field', async (field, override) => {
    const { token } = await provider();
    const res = await create(token, onboardingBody(override));
    expect(res.statusCode).toBe(400);
    const body = res.json<{ code: string; details: Record<string, string> }>();
    expect(body.code).toBe('VALIDATION_ERROR');
    expect(Object.keys(body.details).some((k) => k.startsWith(field))).toBe(true);
  });

  test('a category an admin switched off cannot be chosen', async () => {
    const { token } = await provider();
    await t.db.update(categories).set({ isActive: false }).where(eq(categories.id, 'moving'));
    const res = await create(token, onboardingBody({ categoryId: 'moving' }));
    expect(res.statusCode).toBe(400);
  });

  test('customers cannot create a business; signed-out callers get 401', async () => {
    const customer = await createUser(t, { role: 'CUSTOMER' });
    expect((await create(await tokenFor(t, customer))).statusCode).toBe(403);
    const res = await t.app.inject({
      method: 'POST',
      url: '/providers/me',
      payload: onboardingBody(),
    });
    expect(res.statusCode).toBe(401);
  });
});

describe('GET and PATCH /providers/me', () => {
  test('before onboarding there is no business yet', async () => {
    const { token } = await provider();
    const res = await get(token);
    expect(res.statusCode).toBe(404);
    expect(res.json()).toMatchObject({ code: 'BUSINESS_NOT_FOUND' });
    expect((await patch(token, { businessName: 'X Y' })).json()).toMatchObject({
      code: 'BUSINESS_NOT_FOUND',
    });
  });

  test('returns the business it created (and is not mistaken for /providers/:id)', async () => {
    const { token, business } = await createBusiness(t);
    const res = await get(token);
    expect(res.statusCode).toBe(200);
    expect(myBusinessContract.parse(res.json())).toEqual(business);
  });

  test('editing changes the fields sent and keeps the share link', async () => {
    const { token, business } = await createBusiness(t);
    const res = await patch(token, {
      businessName: 'New Name',
      acceptingBookings: false,
      instantBooking: true,
      description: 'Best fades in Bole',
      categoryId: 'beauty',
      phone: '0711223344',
    });
    expect(res.statusCode).toBe(200);
    expect(myBusinessContract.parse(res.json())).toMatchObject({
      businessName: 'New Name',
      acceptingBookings: false,
      instantBooking: true,
      description: 'Best fades in Bole',
      categoryId: 'beauty',
      categoryName: 'Beauty',
      phone: '+251711223344',
      slug: business.slug,
      location: business.location,
    });
  });

  test('an empty edit changes nothing', async () => {
    const { token, business } = await createBusiness(t);
    const res = await patch(token, {});
    expect(res.statusCode).toBe(200);
    expect(myBusinessContract.parse(res.json())).toEqual(business);
  });

  test('hours shown on the business come from the weekly hours', async () => {
    const { token } = await createBusiness(t);
    const res = await t.app.inject({
      method: 'PUT',
      url: '/providers/me/availability',
      headers: bearer(token),
      payload: {
        workingHours: [
          { dayOfWeek: 1, openTime: '09:30', closeTime: '18:00' },
          { dayOfWeek: 6, openTime: '10:00', closeTime: '20:30' },
        ],
        daysOff: [],
      },
    });
    expect(res.statusCode).toBe(200);
    const mine = myBusinessContract.parse((await get(token)).json());
    expect([mine.openTime, mine.closeTime]).toEqual([9, 21]);
  });

  test('closed every day shows no hours', async () => {
    const { token } = await createBusiness(t);
    await t.db.delete(workingHours);
    const mine = myBusinessContract.parse((await get(token)).json());
    expect([mine.openTime, mine.closeTime]).toEqual([null, null]);
  });

  test('hours are no longer edited here; the weekly hours stay the one place', async () => {
    const { token } = await createBusiness(t);
    const before = await t.db.select().from(workingHours);
    const res = await patch(token, { openTime: 6, closeTime: 22 });
    expect(res.statusCode).toBe(200);
    expect(myBusinessContract.parse(res.json()).openTime).toBe(8);
    expect(await t.db.select().from(workingHours)).toEqual(before);
  });
});
