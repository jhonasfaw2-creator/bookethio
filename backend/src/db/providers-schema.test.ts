import { asc } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { buildTestApp, type TestApp } from '../../test/helpers/app.js';
import { resetDb } from '../../test/helpers/db.js';
import { businesses, categories, users, workingHours } from './schema.js';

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

async function owner(phone = '+251911223344') {
  const [user] = await t.db.insert(users).values({ phone, role: 'PROVIDER' }).returning();
  if (!user) throw new Error('insert failed');
  return user;
}

async function business(ownerId: string, slug: string) {
  const [row] = await t.db
    .insert(businesses)
    .values({
      ownerId,
      slug,
      name: 'Abebe Barber',
      categoryId: 'barber',
      phone: '+251911223344',
      location: 'Bole, Addis Ababa',
      openTime: 8,
      closeTime: 20,
    })
    .returning();
  if (!row) throw new Error('insert failed');
  return row;
}

describe('provider tables', () => {
  test('the eight app categories are seeded, in order, and survive a reset', async () => {
    const rows = await t.db.select().from(categories).orderBy(asc(categories.sortOrder));
    expect(rows.map((c) => c.id)).toEqual([
      'barber',
      'beauty',
      'fitness',
      'medical',
      'auto',
      'photography',
      'cleaning',
      'moving',
    ]);
    expect(rows[0]).toMatchObject({ name: 'Barber', nameAm: 'የወንድ ፀጉር', isActive: true });
  });

  test('a new business is pending, open for bookings, not instant, unrated', async () => {
    const b = await business((await owner()).id, 'abebe-barber');
    expect(b).toMatchObject({
      status: 'PENDING',
      acceptingBookings: true,
      instantBooking: false,
      ratingCount: 0,
      gallery: [],
    });
  });

  test('one business per owner', async () => {
    const u = await owner();
    await business(u.id, 'a');
    await expect(business(u.id, 'b')).rejects.toMatchObject({ cause: { code: '23505' } });
  });

  test('slugs are unique', async () => {
    await business((await owner()).id, 'same');
    await expect(business((await owner('+251911223345')).id, 'same')).rejects.toMatchObject({
      cause: { code: '23505' },
    });
  });

  test('the database rejects impossible working hours', async () => {
    const b = await business((await owner()).id, 'x');
    const row = { businessId: b.id, dayOfWeek: 1, openMin: 480, closeMin: 1140 };
    await expect(
      t.db.insert(workingHours).values({ ...row, openMin: 1140, closeMin: 480 }),
    ).rejects.toMatchObject({ cause: { code: '23514' } });
    await expect(
      t.db.insert(workingHours).values({ ...row, breakStartMin: 780 }),
    ).rejects.toMatchObject({ cause: { code: '23514' } });
    await expect(t.db.insert(workingHours).values({ ...row, dayOfWeek: 7 })).rejects.toMatchObject({
      cause: { code: '23514' },
    });
    await expect(
      t.db.insert(workingHours).values({ ...row, breakStartMin: 400, breakEndMin: 500 }),
    ).rejects.toMatchObject({ cause: { code: '23514' } });
    await t.db.insert(workingHours).values({ ...row, breakStartMin: 780, breakEndMin: 840 });
  });
});
