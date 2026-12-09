import { afterAll, beforeAll, beforeEach, expect, test } from 'vitest';
import { eq } from 'drizzle-orm';
import { bookings, businesses, users } from '../db/schema.js';
import { customerBookingsContract } from '../../test/contract/bookings.contract.js';
import { providerAppointmentsContract } from '../../test/contract/bookings.contract.js';
import { bearer, tokenFor } from '../../test/helpers/users.js';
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
  t.clock.reset();
  await resetDb(t.db);
});

test('creates six browsable demo providers, and running it again adds nothing', async () => {
  const now = t.clock.now();
  expect(await seedDemo(t.db, { env: 'development', now })).toEqual({ created: 6, bookings: 3 });
  expect(await seedDemo(t.db, { env: 'development', now })).toEqual({ created: 0, bookings: 0 });
  expect(await t.db.select().from(businesses)).toHaveLength(6);

  const res = await t.app.inject({ method: 'GET', url: '/providers?limit=50' });
  const body = providerListContract.parse(res.json());
  expect(body.total).toBe(6);
  expect(new Set(body.providers.map((p) => p.categoryId)).size).toBeGreaterThanOrEqual(5);
  const bole = await t.app.inject({ method: 'GET', url: '/providers?location=Bole' });
  expect(providerListContract.parse(bole.json()).total).toBeGreaterThan(0);
});

test('refuses to run in production', async () => {
  await expect(seedDemo(t.db, { env: 'production', now: t.clock.now() })).rejects.toThrow(
    /production/,
  );
  expect(await t.db.select().from(businesses)).toHaveLength(0);
});

test('adds a demo customer with three upcoming bookings, one made for someone else', async () => {
  // The test clock is Tue 2026-12-08 12:00 Addis.
  await seedDemo(t.db, { env: 'development', now: t.clock.now() });
  const [customer] = await t.db.select().from(users).where(eq(users.phone, '+251911000010'));
  if (!customer) throw new Error('no demo customer');
  expect(customer).toMatchObject({ name: 'Demo Customer', role: 'CUSTOMER' });

  const res = await t.app.inject({
    method: 'GET',
    url: '/me/bookings',
    headers: bearer(await tokenFor(t, customer)),
  });
  const mine = customerBookingsContract.parse(res.json()).bookings;
  expect(mine.map((b) => b.status).sort()).toEqual(['confirmed', 'confirmed', 'pending']);
  expect(mine.filter((b) => b.guestName === 'Almaz')).toHaveLength(1);
  for (const b of mine) {
    expect(new Date(b.scheduledAt).getTime()).toBeGreaterThan(t.clock.now().getTime());
    expect(new Date(b.scheduledAt).getUTCDay()).not.toBe(0); // never on a closed Sunday
  }

  const [barber] = await t.db
    .select()
    .from(businesses)
    .where(eq(businesses.slug, 'demo-bole-barber-studio'));
  const [owner] = await t.db
    .select()
    .from(users)
    .where(eq(users.id, barber?.ownerId ?? ''));
  if (!owner) throw new Error('no demo owner');
  const dash = await t.app.inject({
    method: 'GET',
    url: '/providers/me/bookings',
    headers: bearer(await tokenFor(t, owner)),
  });
  expect(providerAppointmentsContract.parse(dash.json()).bookings).toHaveLength(1);
  expect(await t.db.select().from(bookings)).toHaveLength(3);
});
