import { and, eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { businesses, daysOff, users, workingHours } from '../../db/schema.js';
import {
  providerDetailContract,
  providerListContract,
} from '../../../test/contract/providers.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { resetDb } from '../../../test/helpers/db.js';
import { createBusiness } from '../../../test/helpers/providers.js';
import { bearer } from '../../../test/helpers/users.js';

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

const list = async (query = '') => {
  const res = await t.app.inject({ method: 'GET', url: `/providers${query}` });
  expect(res.statusCode).toBe(200);
  return providerListContract.parse(res.json());
};
const names = async (query = '') => (await list(query)).providers.map((p) => p.name);
const detail = (id: string) => t.app.inject({ method: 'GET', url: `/providers/${id}` });

const svc = (name: string, priceETB: number) => ({ name, durationMins: 30, priceETB });

/** Five providers, created a second apart (oldest first). */
async function seedFive() {
  const made = [];
  for (const [businessName, categoryId, location, services] of [
    ['Abebe Barber', 'barber', 'Bole, Addis Ababa', [svc('Haircut', 150), svc('Skin Fade', 250)]],
    ['Selam Beauty', 'beauty', 'Kazanchis, Addis Ababa', [svc('Braids', 400)]],
    ['Kebede Cuts', 'barber', 'Piassa, Addis Ababa', [svc('Haircut', 100)]],
    ['Bole Fitness', 'fitness', 'Bole, Addis Ababa', [svc('Personal training', 600)]],
    ["O'Neil Garage", 'auto', 'Sarbet, Addis Ababa', [svc('Oil change 100%', 900)]],
  ] as const) {
    made.push(await createBusiness(t, { businessName, categoryId, location, services }));
    t.clock.advance(1000);
  }
  return made;
}

describe('GET /providers', () => {
  test('lists every visible provider in the shape the app reads, no sign-in needed', async () => {
    await seedFive();
    const body = await list();
    expect(body.total).toBe(5);
    expect(body.providers).toHaveLength(5);
    const abebe = body.providers.find((p) => p.name === 'Abebe Barber');
    expect(abebe).toMatchObject({
      categoryId: 'barber',
      categoryName: 'Barber',
      startingPriceETB: 150,
      isVerified: false,
      rating: 0,
      reviewCount: 0,
      openTime: 8,
      closeTime: 20,
      slug: 'abebe-barber',
    });
  });

  test('pages with limit and offset; total counts every match', async () => {
    await seedFive();
    const page = await list('?sort=recent&limit=2&offset=2');
    expect(page.total).toBe(5);
    expect(page.providers.map((p) => p.name)).toEqual(['Kebede Cuts', 'Selam Beauty']);
  });

  test('filters by category and by area (the app sends "Bole")', async () => {
    await seedFive();
    expect((await names('?category=barber')).sort()).toEqual(['Abebe Barber', 'Kebede Cuts']);
    expect((await names('?location=bole')).sort()).toEqual(['Abebe Barber', 'Bole Fitness']);
    expect(await names('?category=barber&location=Bole')).toEqual(['Abebe Barber']);
  });

  test('search matches business names and service names, any case', async () => {
    await seedFive();
    expect(await names('?q=fade')).toEqual(['Abebe Barber']);
    expect(await names('?q=FADE')).toEqual(['Abebe Barber']);
    expect((await names('?q=haircut')).sort()).toEqual(['Abebe Barber', 'Kebede Cuts']);
    expect(await names('?q=selam')).toEqual(['Selam Beauty']);
  });

  test('search text is taken literally', async () => {
    await seedFive();
    expect(await names(`?q=${encodeURIComponent('%')}`)).toEqual(["O'Neil Garage"]);
    expect(await names(`?q=${encodeURIComponent('_')}`)).toEqual([]);
    expect(await names(`?q=${encodeURIComponent("O'Neil")}`)).toEqual(["O'Neil Garage"]);
    expect(await names(`?q=${encodeURIComponent('ቆንጆ')}`)).toEqual([]);
    await createBusiness(t, { businessName: 'ቆንጆ ሳሎን', categoryId: 'beauty' });
    expect(await names(`?q=${encodeURIComponent('ቆንጆ')}`)).toEqual(['ቆንጆ ሳሎን']);
  });

  test('sorts: recent puts verified first, price is cheapest first, rating and popular use reviews', async () => {
    const [abebe, , , fitness] = await seedFive();
    if (!abebe || !fitness) throw new Error('seed failed');
    await t.db
      .update(businesses)
      .set({ status: 'APPROVED' })
      .where(eq(businesses.id, abebe.business.id));
    expect((await names('?sort=recent'))[0]).toBe('Abebe Barber');
    expect((await names('?sort=recent'))[1]).toBe("O'Neil Garage");
    expect(await names('?sort=price')).toEqual([
      'Kebede Cuts',
      'Abebe Barber',
      'Selam Beauty',
      'Bole Fitness',
      "O'Neil Garage",
    ]);
    await t.db
      .update(businesses)
      .set({ ratingAvg: 4.8, ratingCount: 3 })
      .where(eq(businesses.id, fitness.business.id));
    await t.db
      .update(businesses)
      .set({ ratingAvg: 4.1, ratingCount: 40 })
      .where(eq(businesses.id, abebe.business.id));
    expect((await names('?sort=rating')).slice(0, 2)).toEqual(['Bole Fitness', 'Abebe Barber']);
    expect((await names('?sort=popular')).slice(0, 2)).toEqual(['Abebe Barber', 'Bole Fitness']);
  });

  test("shows today's opening hours from the weekly hours", async () => {
    // The test clock is Tuesday 2026-12-08 in Addis Ababa.
    const [abebe, selam, kebede] = await seedFive();
    if (!abebe || !selam || !kebede) throw new Error('seed failed');
    const setTuesday = async (id: string, openMin: number, closeMin: number) =>
      t.db
        .update(workingHours)
        .set({ openMin, closeMin })
        .where(and(eq(workingHours.businessId, id), eq(workingHours.dayOfWeek, 2)));
    await setTuesday(abebe.business.id, 10 * 60, 16 * 60 + 30);
    await t.db
      .delete(workingHours)
      .where(and(eq(workingHours.businessId, selam.business.id), eq(workingHours.dayOfWeek, 2)));
    await t.db.insert(daysOff).values({ businessId: kebede.business.id, date: '2026-12-08' });

    const hours = async (id: string) => {
      const listed = (await list()).providers.find((p) => p.id === id);
      const shown = providerDetailContract.parse((await detail(id)).json());
      expect([listed?.openTime, listed?.closeTime]).toEqual([shown.openTime, shown.closeTime]);
      return [shown.openTime, shown.closeTime];
    };
    expect(await hours(abebe.business.id)).toEqual([10, 17]);
    expect(await hours(selam.business.id)).toEqual([null, null]);
    expect(await hours(kebede.business.id)).toEqual([null, null]);
  });

  test('rating sort trusts many reviews over one: 200 at 4.8 beats 1 at 5.0', async () => {
    const [abebe, selam, kebede] = await seedFive();
    if (!abebe || !selam || !kebede) throw new Error('seed failed');
    const rate = (id: string, ratingAvg: number, ratingCount: number) =>
      t.db.update(businesses).set({ ratingAvg, ratingCount }).where(eq(businesses.id, id));
    await rate(abebe.business.id, 5, 1);
    await rate(selam.business.id, 4.8, 200);
    await rate(kebede.business.id, 3.9, 12);

    const ranked = await names('?sort=rating');
    expect(ranked.slice(0, 3)).toEqual(['Selam Beauty', 'Abebe Barber', 'Kebede Cuts']);
    // Businesses without reviews come after every reviewed one.
    expect(ranked.slice(3).sort()).toEqual(['Bole Fitness', "O'Neil Garage"]);
  });

  test.each(['?limit=51', '?limit=0', '?offset=-1', '?sort=nope'])('%s is a 400', async (q) => {
    const res = await t.app.inject({ method: 'GET', url: `/providers${q}` });
    expect(res.statusCode).toBe(400);
  });

  test('suspended, rejected and disabled-owner businesses are hidden, but their owner still sees theirs', async () => {
    const [abebe, selam, kebede] = await seedFive();
    if (!abebe || !selam || !kebede) throw new Error('seed failed');
    await t.db
      .update(businesses)
      .set({ status: 'SUSPENDED' })
      .where(eq(businesses.id, abebe.business.id));
    await t.db
      .update(businesses)
      .set({ status: 'REJECTED' })
      .where(eq(businesses.id, selam.business.id));
    await t.db.update(users).set({ isActive: false }).where(eq(users.id, kebede.owner.id));
    expect((await names()).sort()).toEqual(['Bole Fitness', "O'Neil Garage"]);
    expect((await detail(abebe.business.id)).statusCode).toBe(404);
    expect((await detail(kebede.business.id)).statusCode).toBe(404);
    const own = await t.app.inject({
      method: 'GET',
      url: '/providers/me',
      headers: bearer(abebe.token),
    });
    expect(own.statusCode).toBe(200);
  });

  test('a business with no bookable service is hidden; deleting the cheapest updates the price', async () => {
    const { token, business } = await createBusiness(t, {
      services: [svc('Cheap', 50), svc('Dear', 300)],
    });
    const mine = await t.app.inject({
      method: 'GET',
      url: '/providers/me/services',
      headers: bearer(token),
    });
    const ids = mine.json<{ services: { id: string; name: string }[] }>().services;
    const del = (id: string) =>
      t.app.inject({
        method: 'DELETE',
        url: `/providers/me/services/${id}`,
        headers: bearer(token),
      });
    await del(ids.find((s) => s.name === 'Cheap')?.id ?? '');
    expect((await list()).providers[0]?.startingPriceETB).toBe(300);
    await del(ids.find((s) => s.name === 'Dear')?.id ?? '');
    expect(await names()).toEqual([]);
    expect((await detail(business.id)).statusCode).toBe(404);
  });
});

describe('GET /providers/:id', () => {
  test('shows the provider page with its bookable services, cheapest first', async () => {
    const [abebe] = await seedFive();
    if (!abebe) throw new Error('seed failed');
    const res = await detail(abebe.business.id);
    expect(res.statusCode).toBe(200);
    const body = providerDetailContract.parse(res.json());
    expect(body).toMatchObject({
      name: 'Abebe Barber',
      phone: '+251911223344',
      startingPriceETB: 150,
      isVerified: false,
      gallery: [],
    });
    expect(body.services.map((s) => [s.name, s.durationMinutes, s.priceETB])).toEqual([
      ['Haircut', 30, 150],
      ['Skin Fade', 30, 250],
    ]);
  });

  test('an approved business shows the verified badge', async () => {
    const { business } = await createBusiness(t, {}, { status: 'APPROVED' });
    expect(providerDetailContract.parse((await detail(business.id)).json()).isVerified).toBe(true);
  });

  test('paused services are not offered', async () => {
    const { token, business } = await createBusiness(t);
    const mine = await t.app.inject({
      method: 'GET',
      url: '/providers/me/services',
      headers: bearer(token),
    });
    const [first] = mine.json<{ services: { id: string }[] }>().services;
    await t.app.inject({
      method: 'PATCH',
      url: `/providers/me/services/${first?.id ?? ''}`,
      headers: bearer(token),
      payload: { isActive: false },
    });
    const body = providerDetailContract.parse((await detail(business.id)).json());
    expect(body.services).toHaveLength(1);
  });

  test('an unknown or malformed id is a 404', async () => {
    expect((await detail('not-a-uuid')).json()).toMatchObject({ code: 'NOT_FOUND' });
    expect((await detail('00000000-0000-4000-8000-000000000000')).statusCode).toBe(404);
  });
});
