import { randomUUID } from 'node:crypto';
import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { bookings, notifications, services } from '../../db/schema.js';
import {
  customerBookingContract,
  customerBookingsContract,
} from '../../../test/contract/bookings.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import {
  addisTime,
  bookSlot,
  insertBooking,
  providerWithServices,
} from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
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

async function customer(name = 'Sara') {
  const user = await createUser(t, { role: 'CUSTOMER', name });
  return { user, token: await tokenFor(t, user) };
}
const list = async (token: string) =>
  customerBookingsContract.parse(
    (await t.app.inject({ method: 'GET', url: '/me/bookings', headers: bearer(token) })).json(),
  ).bookings;
const change = (token: string, id: string, payload: Record<string, unknown>) =>
  t.app.inject({ method: 'PATCH', url: `/me/bookings/${id}`, headers: bearer(token), payload });
const notesOf = (userId: string) =>
  t.db.select().from(notifications).where(eq(notifications.userId, userId));

/** A provider and a customer with one booking (Wed 10:00, Haircut unless said otherwise). */
async function scene(opts: { instantBooking?: boolean; service?: 'haircut' | 'fade' } = {}) {
  const p = await providerWithServices(t, {}, { instantBooking: opts.instantBooking ?? false });
  const c = await customer();
  const res = await bookSlot(t, c.token, {
    providerId: p.business.id,
    serviceId: opts.service === 'fade' ? p.fadeId : p.haircutId,
    scheduledAt: addisTime(9, '10:00'),
  });
  const booking = customerBookingContract.parse(res.json());
  await t.db.delete(notifications);
  return { p, c, booking };
}

describe('GET /me/bookings', () => {
  test('only mine, latest first, with the customer view of each status', async () => {
    const { p, c, booking } = await scene();
    const stranger = await customer('Other');
    await bookSlot(t, stranger.token, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: addisTime(9, '11:00'),
    });
    const started = await insertBooking(t, {
      businessId: p.business.id,
      serviceId: p.haircutId,
      start: addisTime(10, '10:00'),
      status: 'IN_PROGRESS',
      customerId: c.user.id,
    });
    const missed = await insertBooking(t, {
      businessId: p.business.id,
      serviceId: p.haircutId,
      start: addisTime(11, '10:00'),
      status: 'NO_SHOW',
      customerId: c.user.id,
    });

    const mine = await list(c.token);
    expect(mine.map((b) => [b.id, b.status])).toEqual([
      [missed.id, 'cancelled'],
      [started.id, 'confirmed'],
      [booking.id, 'pending'],
    ]);
  });

  test('a deleted service still shows its name', async () => {
    const { p, c } = await scene();
    await t.db.update(services).set({ deletedAt: new Date() }).where(eq(services.id, p.haircutId));
    expect((await list(c.token))[0]?.service.name).toBe('Haircut');
  });

  test('needs a sign-in', async () => {
    expect((await t.app.inject({ method: 'GET', url: '/me/bookings' })).statusCode).toBe(401);
  });
});

describe('cancelling', () => {
  test('cancels, tells the provider, and frees the time', async () => {
    const { p, c, booking } = await scene();
    const res = await change(c.token, booking.id, { status: 'CANCELLED' });
    expect(res.statusCode).toBe(200);
    expect(customerBookingContract.parse(res.json()).status).toBe('cancelled');
    const [row] = await t.db.select().from(bookings).where(eq(bookings.id, booking.id));
    expect(row?.cancelledBy).toBe('CUSTOMER');

    const [note] = await notesOf(p.owner.id);
    expect(note).toMatchObject({ type: 'BOOKING_CANCELLED', bookingId: booking.id });

    const again = await bookSlot(t, (await customer('Next')).token, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: addisTime(9, '10:00'),
    });
    expect(again.statusCode).toBe(201);
  });

  test('the reason goes to the business and both sides see who cancelled', async () => {
    const { p, c, booking } = await scene();
    const res = await change(c.token, booking.id, {
      status: 'CANCELLED',
      reason: 'Plans changed',
    });
    const b = customerBookingContract.parse(res.json());
    expect(b.cancelledBy).toBe('you');
    expect(b.cancelReason).toBe('Plans changed');
    const [note] = await notesOf(p.owner.id);
    expect(note?.body).toContain('Reason: Plans changed.');
  });

  test('a reason is kept short', async () => {
    const { c, booking } = await scene();
    const res = await change(c.token, booking.id, {
      status: 'CANCELLED',
      reason: 'x'.repeat(201),
    });
    expect(res.statusCode).toBe(400);
  });

  test('not once it has started, and not twice', async () => {
    const { c, booking } = await scene();
    const twice = await scene();
    await change(twice.c.token, twice.booking.id, { status: 'CANCELLED' });
    const res = await change(twice.c.token, twice.booking.id, { status: 'CANCELLED' });
    expect(res.statusCode).toBe(409);
    expect(res.json()).toMatchObject({ code: 'INVALID_STATUS_TRANSITION' });

    t.clock.advance(22 * 60 * 60_000); // Wed 10:00, the start time
    const late = await change(c.token, booking.id, { status: 'CANCELLED' });
    expect(late.statusCode).toBe(409);
    expect(late.json()).toMatchObject({ code: 'INVALID_STATUS_TRANSITION' });
  });
});

describe('moving to another time', () => {
  test('moves to a free slot, waits for the provider again, and tells them', async () => {
    const { p, c, booking } = await scene();
    const to = addisTime(10, '15:00');
    const res = await change(c.token, booking.id, { scheduledAt: to.toISOString() });
    expect(res.statusCode).toBe(200);
    expect(customerBookingContract.parse(res.json())).toMatchObject({
      scheduledAt: to.toISOString(),
      status: 'pending',
    });
    const [row] = await t.db.select().from(bookings).where(eq(bookings.id, booking.id));
    expect(row?.endsAt.toISOString()).toBe(addisTime(10, '15:30').toISOString());
    const [note] = await notesOf(p.owner.id);
    expect(note).toMatchObject({ type: 'BOOKING_RESCHEDULED', bookingId: booking.id });
    expect(note?.body).toContain('Thu, Dec 10, 3:00 PM');
  });

  test('with instant booking it stays confirmed', async () => {
    const { c, booking } = await scene({ instantBooking: true });
    const res = await change(c.token, booking.id, {
      scheduledAt: addisTime(10, '15:00').toISOString(),
    });
    expect(res.json()).toMatchObject({ status: 'confirmed' });
  });

  test('may overlap its own old time', async () => {
    const { c, booking } = await scene({ service: 'fade' }); // 10:00–10:45
    const res = await change(c.token, booking.id, {
      scheduledAt: addisTime(9, '10:30').toISOString(),
    });
    expect(res.statusCode).toBe(200);
  });

  test("not onto someone else's booking or a closed time", async () => {
    const { p, c, booking } = await scene();
    await insertBooking(t, {
      businessId: p.business.id,
      serviceId: p.haircutId,
      start: addisTime(9, '11:00'),
    });
    const taken = await change(c.token, booking.id, {
      scheduledAt: addisTime(9, '11:00').toISOString(),
    });
    expect(taken.statusCode).toBe(409);
    expect(taken.json()).toMatchObject({ code: 'SLOT_TAKEN' });

    const sunday = await change(c.token, booking.id, {
      scheduledAt: addisTime(13, '10:00').toISOString(),
    });
    expect(sunday.statusCode).toBe(409);
    expect(sunday.json()).toMatchObject({ code: 'SLOT_UNAVAILABLE' });

    const [row] = await t.db.select().from(bookings).where(eq(bookings.id, booking.id));
    expect(row?.startsAt.toISOString()).toBe(addisTime(9, '10:00').toISOString());
  });
});

describe('PATCH /me/bookings/:id input', () => {
  test('exactly one of cancel or a new time', async () => {
    const { c, booking } = await scene();
    for (const payload of [
      {},
      { status: 'COMPLETED' },
      { status: 'CANCELLED', scheduledAt: addisTime(10, '15:00').toISOString() },
      { scheduledAt: 'soon' },
    ]) {
      const res = await change(c.token, booking.id, payload);
      expect(res.statusCode, JSON.stringify(payload)).toBe(400);
    }
  });

  test("someone else's booking, or an unknown id, is not found", async () => {
    const { booking } = await scene();
    const other = await customer('Other');
    for (const id of [booking.id, randomUUID(), 'nope']) {
      const res = await change(other.token, id, { status: 'CANCELLED' });
      expect(res.statusCode).toBe(404);
      expect(res.json()).toMatchObject({ code: 'BOOKING_NOT_FOUND' });
    }
  });
});
