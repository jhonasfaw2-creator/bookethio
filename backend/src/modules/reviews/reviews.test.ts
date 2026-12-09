import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { businesses } from '../../db/schema.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { addisTime, insertBooking, providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';

let t: TestApp;

beforeAll(async () => {
  t = await buildTestApp();
  await t.app.ready();
});
afterAll(async () => {
  await t.close();
});
beforeEach(async () => {
  t.clock.reset();
  await resetDb(t.db);
});

/** A business, and a customer whose visit there yesterday is completed. */
async function completedVisit(opts: { name?: string; start?: Date } = {}) {
  const provider = await providerWithServices(t);
  const customer = await createUser(t, { role: 'CUSTOMER', name: opts.name ?? 'Selam Tesfaye' });
  const booking = await insertBooking(t, {
    businessId: provider.business.id,
    serviceId: provider.haircutId,
    start: opts.start ?? addisTime(7, '10:00'),
    status: 'COMPLETED',
    customerId: customer.id,
  });
  return { provider, customer, booking, token: await tokenFor(t, customer) };
}

const review = (token: string, bookingId: string, payload: Record<string, unknown>) =>
  t.app.inject({
    method: 'POST',
    url: `/bookings/${bookingId}/review`,
    headers: bearer(token),
    payload,
  });

const publicReviews = (providerId: string) =>
  t.app.inject({ method: 'GET', url: `/providers/${providerId}/reviews` });

const reply = (token: string, reviewId: string, text: string) =>
  t.app.inject({
    method: 'POST',
    url: `/providers/me/reviews/${reviewId}/reply`,
    headers: bearer(token),
    payload: { reply: text },
  });

const rating = async (businessId: string) => {
  const [row] = await t.db.select().from(businesses).where(eq(businesses.id, businessId));
  return { avg: row?.ratingAvg, count: row?.ratingCount };
};

describe('POST /bookings/:id/review', () => {
  test('a customer rates a completed visit and the business rating updates', async () => {
    const v = await completedVisit();
    const res = await review(v.token, v.booking.id, { rating: 4, comment: '  Great fade  ' });
    expect(res.statusCode).toBe(201);
    expect(res.json()).toMatchObject({ rating: 4, comment: 'Great fade', reply: null });
    expect(await rating(v.provider.business.id)).toEqual({ avg: 4, count: 1 });
  });

  test('the average covers every review', async () => {
    const v = await completedVisit();
    await review(v.token, v.booking.id, { rating: 5 });
    const other = await createUser(t, { role: 'CUSTOMER', name: 'Abel' });
    const second = await insertBooking(t, {
      businessId: v.provider.business.id,
      serviceId: v.provider.haircutId,
      start: addisTime(6, '10:00'),
      status: 'COMPLETED',
      customerId: other.id,
    });
    await review(await tokenFor(t, other), second.id, { rating: 4 });
    expect(await rating(v.provider.business.id)).toEqual({ avg: 4.5, count: 2 });
  });

  test('a visit that has not been completed cannot be reviewed', async () => {
    const v = await completedVisit();
    for (const status of ['CONFIRMED', 'CANCELLED', 'NO_SHOW'] as const) {
      const b = await insertBooking(t, {
        businessId: v.provider.business.id,
        serviceId: v.provider.haircutId,
        start: addisTime(9, '10:00'),
        status,
        customerId: v.customer.id,
      });
      const res = await review(v.token, b.id, { rating: 5 });
      expect(res.statusCode).toBe(409);
      expect(res.json()).toMatchObject({ code: 'NOT_REVIEWABLE' });
    }
  });

  test('only within 30 days of the visit', async () => {
    const v = await completedVisit({ start: addisTime(1, '10:00') });
    t.clock.advance(30 * 24 * 60 * 60_000);
    // Sign in again: the old test token has expired by now.
    const res = await review(await tokenFor(t, v.customer), v.booking.id, { rating: 5 });
    expect(res.statusCode).toBe(409);
    expect(res.json()).toMatchObject({ code: 'NOT_REVIEWABLE' });
  });

  test('one review per booking', async () => {
    const v = await completedVisit();
    await review(v.token, v.booking.id, { rating: 5 });
    const again = await review(v.token, v.booking.id, { rating: 1 });
    expect(again.statusCode).toBe(409);
    expect(again.json()).toMatchObject({ code: 'ALREADY_REVIEWED' });
    expect(await rating(v.provider.business.id)).toEqual({ avg: 5, count: 1 });
  });

  test("someone else's booking looks like it doesn't exist", async () => {
    const v = await completedVisit();
    const stranger = await createUser(t, { role: 'CUSTOMER', name: 'Abel' });
    const res = await review(await tokenFor(t, stranger), v.booking.id, { rating: 5 });
    expect(res.statusCode).toBe(404);
    expect((await review(v.token, 'not-a-uuid', { rating: 5 })).statusCode).toBe(404);
  });

  test('stars must be a whole number from 1 to 5; comments up to 1000 characters', async () => {
    const v = await completedVisit();
    for (const payload of [
      { rating: 0 },
      { rating: 6 },
      { rating: 4.5 },
      { rating: 5, comment: 'x'.repeat(1001) },
    ]) {
      expect((await review(v.token, v.booking.id, payload)).statusCode).toBe(400);
    }
  });
});

describe('GET /providers/:id/reviews', () => {
  test('anyone can read them, newest first, with a short name only', async () => {
    const v = await completedVisit({ name: 'Selam Tesfaye' });
    await review(v.token, v.booking.id, { rating: 5, comment: 'Clean and fast' });

    const res = await publicReviews(v.provider.business.id);
    expect(res.statusCode).toBe(200);
    const body = res.json<{ total: number; reviews: Record<string, unknown>[] }>();
    expect(body.total).toBe(1);
    expect(body.reviews[0]).toMatchObject({
      authorName: 'Selam T.',
      rating: 5,
      comment: 'Clean and fast',
      reply: null,
    });
    expect(JSON.stringify(body)).not.toContain(v.customer.phone);
  });

  test('an unknown business is not found', async () => {
    const res = await publicReviews('00000000-0000-4000-8000-000000000000');
    expect(res.statusCode).toBe(404);
  });
});

describe('GET /me/bookings shows what can be reviewed', () => {
  test('a completed visit can be reviewed until it has been', async () => {
    const v = await completedVisit();
    const mine = async () =>
      (await t.app.inject({ method: 'GET', url: '/me/bookings', headers: bearer(v.token) })).json<{
        bookings: Record<string, unknown>[];
      }>().bookings[0];

    expect(await mine()).toMatchObject({ canReview: true, review: null });
    await review(v.token, v.booking.id, { rating: 4, comment: 'Good' });
    expect(await mine()).toMatchObject({
      canReview: false,
      review: { rating: 4, comment: 'Good' },
    });
  });
});

describe('POST /providers/me/reviews/:id/reply', () => {
  test('the business replies once, in public', async () => {
    const v = await completedVisit();
    const created = (await review(v.token, v.booking.id, { rating: 3 })).json<{ id: string }>();

    const res = await reply(v.provider.token, created.id, '  Thanks, see you soon  ');
    expect(res.statusCode).toBe(200);
    expect(res.json()).toMatchObject({ reply: 'Thanks, see you soon' });
    const listed = (await publicReviews(v.provider.business.id)).json<{
      reviews: Record<string, unknown>[];
    }>();
    expect(listed.reviews[0]).toMatchObject({ reply: 'Thanks, see you soon' });

    const again = await reply(v.provider.token, created.id, 'Changed my mind');
    expect(again.statusCode).toBe(409);
    expect(again.json()).toMatchObject({ code: 'ALREADY_REPLIED' });
  });

  test("another business can't reply", async () => {
    const v = await completedVisit();
    const created = (await review(v.token, v.booking.id, { rating: 3 })).json<{ id: string }>();
    const other = await providerWithServices(t);
    expect((await reply(other.token, created.id, 'Hi')).statusCode).toBe(404);
  });
});

test('deleting an account removes its reviews and corrects the rating', async () => {
  const v = await completedVisit();
  await review(v.token, v.booking.id, { rating: 1 });
  const res = await t.app.inject({
    method: 'DELETE',
    url: '/auth/account',
    headers: bearer(v.token),
  });
  expect(res.statusCode).toBe(204);
  expect(await rating(v.provider.business.id)).toEqual({ avg: 0, count: 0 });
  expect((await publicReviews(v.provider.business.id)).json()).toMatchObject({ total: 0 });
});
