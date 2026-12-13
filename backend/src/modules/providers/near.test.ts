import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import {
  myBusinessContract,
  providerListContract,
} from '../../../test/contract/providers.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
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

// Real spots in Addis Ababa: Bole Medhanealem, Piassa (about 6 km north-west) and Megenagna.
const BOLE = { lat: 8.9958, lng: 38.7897 };
const PIASSA = { lat: 9.0346, lng: 38.7525 };
const MEGENAGNA = { lat: 9.0197, lng: 38.8017 };

async function placed(name: string, coords: { lat: number; lng: number } | null) {
  const p = await providerWithServices(t, { businessName: name });
  const res = await t.app.inject({
    method: 'PATCH',
    url: '/providers/me',
    headers: bearer(p.token),
    payload: { coords },
  });
  expect(res.statusCode).toBe(200);
  return p;
}

const near = async (spot: { lat: number; lng: number }, sort = 'near') => {
  const res = await t.app.inject({
    method: 'GET',
    url: `/providers?near=${String(spot.lat)},${String(spot.lng)}&sort=${sort}`,
  });
  expect(res.statusCode).toBe(200);
  return providerListContract.parse(res.json()).providers;
};

describe('businesses near the customer', () => {
  test('a business saves its spot from the phone and can clear it', async () => {
    const p = await placed('Abebe Barber', PIASSA);
    const me = await t.app.inject({
      method: 'GET',
      url: '/providers/me',
      headers: bearer(p.token),
    });
    expect(myBusinessContract.parse(me.json()).coords).toEqual(PIASSA);
    await t.app.inject({
      method: 'PATCH',
      url: '/providers/me',
      headers: bearer(p.token),
      payload: { coords: null },
    });
    const again = await t.app.inject({
      method: 'GET',
      url: '/providers/me',
      headers: bearer(p.token),
    });
    expect(myBusinessContract.parse(again.json()).coords).toBeNull();
  });

  test('nearest first, with the distance in km; places with no spot last', async () => {
    await placed('Piassa Salon', PIASSA);
    await placed('No Spot Spa', null);
    await placed('Megenagna Cuts', MEGENAGNA);
    const list = await near(BOLE);
    expect(list.map((p) => p.name)).toEqual(['Megenagna Cuts', 'Piassa Salon', 'No Spot Spa']);
    const piassa = list.find((p) => p.name === 'Piassa Salon');
    expect(piassa?.distanceKm).toBeGreaterThan(5.5);
    expect(piassa?.distanceKm).toBeLessThan(6.5);
    expect(list.find((p) => p.name === 'No Spot Spa')?.distanceKm).toBeNull();
  });

  test('without the customer spot there is no distance', async () => {
    await placed('Piassa Salon', PIASSA);
    const res = await t.app.inject({ method: 'GET', url: '/providers?sort=near' });
    expect(providerListContract.parse(res.json()).providers[0]?.distanceKm).toBeNull();
  });

  test('a spot that is not a spot is refused', async () => {
    const res = await t.app.inject({ method: 'GET', url: '/providers?near=200,38' });
    expect(res.statusCode).toBe(400);
    const p = await providerWithServices(t);
    const bad = await t.app.inject({
      method: 'PATCH',
      url: '/providers/me',
      headers: bearer(p.token),
      payload: { coords: { lat: 9, lng: 400 } },
    });
    expect(bad.statusCode).toBe(400);
  });
});
