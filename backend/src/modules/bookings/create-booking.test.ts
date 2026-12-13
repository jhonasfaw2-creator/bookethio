import { randomUUID } from 'node:crypto';
import { and, eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { bookings, businesses, notifications } from '../../db/schema.js';
import { customerBookingContract } from '../../../test/contract/bookings.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { addisTime, bookSlot, providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
import { createUser, tokenFor } from '../../../test/helpers/users.js';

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
const wed10 = addisTime(9, '10:00');
const notesOf = (userId: string) =>
  t.db.select().from(notifications).where(eq(notifications.userId, userId));

describe('POST /bookings', () => {
  test('instant booking confirms at once and copies price and length', async () => {
    const p = await providerWithServices(t, {}, { instantBooking: true });
    const c = await customer();
    const res = await bookSlot(t, c.token, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: wed10,
      notes: 'Short on the sides',
    });
    expect(res.statusCode).toBe(201);
    const b = customerBookingContract.parse(res.json());
    expect(b).toMatchObject({
      status: 'confirmed',
      scheduledAt: wed10.toISOString(),
      priceETB: 150,
      notes: 'Short on the sides',
      provider: { id: p.business.id, name: 'Abebe Barber', location: 'Bole, Addis Ababa' },
      service: { id: p.haircutId, name: 'Haircut', durationMinutes: 30 },
      guestName: null,
      guestPhone: null,
    });
    expect(b.reference).toMatch(/^BE-[A-HJ-NP-Z2-9]{6}$/);
    // The booking carries the business's contact number for the Call button.
    expect(b.provider.phone).toBe(p.business.phone);

    const toProvider = await notesOf(p.owner.id);
    expect(toProvider).toHaveLength(1);
    expect(toProvider[0]).toMatchObject({ type: 'BOOKING_REQUESTED', bookingId: b.id });
    expect(toProvider[0]?.body).toContain('Haircut');
    expect(toProvider[0]?.body).toContain('Wed, Dec 9, 10:00 AM');
    expect(await notesOf(c.user.id)).toHaveLength(0);
  });

  test('without instant booking it waits for the provider, and the price is kept', async () => {
    const p = await providerWithServices(t);
    const c = await customer();
    const res = await bookSlot(t, c.token, {
      providerId: p.business.id,
      serviceId: p.fadeId,
      scheduledAt: wed10,
    });
    const b = customerBookingContract.parse(res.json());
    expect(b.status).toBe('pending');
    expect(b.service.durationMinutes).toBe(45);

    await t.app.inject({
      method: 'PATCH',
      url: `/providers/me/services/${p.fadeId}`,
      headers: { authorization: `Bearer ${p.token}` },
      payload: { priceETB: 999, durationMins: 60 },
    });
    const [row] = await t.db.select().from(bookings).where(eq(bookings.id, b.id));
    expect(row).toMatchObject({ priceSantim: 25000, durationMins: 45 });
    expect(row?.endsAt.toISOString()).toBe(addisTime(9, '10:45').toISOString());
  });

  test('a taken time is refused, even when two people tap at the same moment', async () => {
    const p = await providerWithServices(t);
    const [a, b, c] = await Promise.all([customer('A'), customer('B'), customer('C')]);
    const body = { providerId: p.business.id, serviceId: p.haircutId, scheduledAt: wed10 };

    const results = await Promise.all([bookSlot(t, a.token, body), bookSlot(t, b.token, body)]);
    expect(results.map((r) => r.statusCode).sort()).toEqual([201, 409]);
    expect(results.find((r) => r.statusCode === 409)?.json()).toMatchObject({
      code: 'SLOT_TAKEN',
    });

    // A 45-minute service at 09:30 would run into the 10:00 booking.
    const overlap = await bookSlot(t, c.token, {
      ...body,
      serviceId: p.fadeId,
      scheduledAt: addisTime(9, '09:30'),
    });
    expect(overlap.statusCode).toBe(409);
    expect(overlap.json()).toMatchObject({ code: 'SLOT_TAKEN' });
  });

  test('times that are not open slots are unavailable', async () => {
    const p = await providerWithServices(t, { daysOff: [{ date: '2026-12-10' }] });
    const c = await customer();
    const tries = [
      addisTime(9, '10:15'), // off the 30-minute grid
      new Date(addisTime(9, '10:00').getTime() + 30_000), // not on the minute
      addisTime(9, '07:30'), // before opening
      addisTime(9, '13:00'), // in the break
      addisTime(9, '19:45'), // ends after closing
      addisTime(10, '10:00'), // day off
      addisTime(13, '10:00'), // Sunday
      addisTime(8, '12:30'), // only 30 minutes from now
      addisTime(8, '09:00'), // in the past
      new Date(Date.UTC(2027, 1, 6, 7, 0)), // Sat 2027-02-06 is 60 days ahead: too far
    ];
    for (const scheduledAt of tries) {
      const res = await bookSlot(t, c.token, {
        providerId: p.business.id,
        serviceId: p.haircutId,
        scheduledAt,
      });
      expect(res.statusCode, scheduledAt.toISOString()).toBe(409);
      expect(res.json()).toMatchObject({ code: 'SLOT_UNAVAILABLE' });
    }

    const lastDay = await bookSlot(t, c.token, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: new Date(Date.UTC(2027, 1, 5, 7, 0)), // Fri, 59 days ahead
    });
    expect(lastDay.statusCode).toBe(201);
  });

  test('a paused business takes no bookings', async () => {
    const p = await providerWithServices(t);
    await t.db
      .update(businesses)
      .set({ acceptingBookings: false })
      .where(eq(businesses.id, p.business.id));
    const c = await customer();
    const res = await bookSlot(t, c.token, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: wed10,
    });
    expect(res.statusCode).toBe(409);
    expect(res.json()).toMatchObject({ code: 'SLOT_UNAVAILABLE' });
  });

  test('an unknown provider, or a service from another business, is not found', async () => {
    const p = await providerWithServices(t);
    const other = await providerWithServices(t);
    const c = await customer();
    for (const [providerId, serviceId] of [
      [randomUUID(), p.haircutId],
      [p.business.id, other.haircutId],
      [p.business.id, 'nope'],
    ] as const) {
      const res = await bookSlot(t, c.token, { providerId, serviceId, scheduledAt: wed10 });
      expect(res.statusCode).toBe(404);
      expect(res.json()).toMatchObject({ code: 'NOT_FOUND' });
    }
  });

  test('a provider can book elsewhere, but not at their own business', async () => {
    const p = await providerWithServices(t);
    const other = await providerWithServices(t);
    const own = await bookSlot(t, p.token, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: wed10,
    });
    expect(own.statusCode).toBe(409);
    expect(own.json()).toMatchObject({ code: 'OWN_BUSINESS' });

    const elsewhere = await bookSlot(t, p.token, {
      providerId: other.business.id,
      serviceId: other.haircutId,
      scheduledAt: wed10,
    });
    expect(elsewhere.statusCode).toBe(201);
  });

  test('one customer can hold at most 3 upcoming bookings at one business', async () => {
    const p = await providerWithServices(t);
    const other = await providerWithServices(t);
    const c = await customer();
    const at = (hhmm: string, providerId = p.business.id, serviceId = p.haircutId) =>
      bookSlot(t, c.token, { providerId, serviceId, scheduledAt: addisTime(9, hhmm) });

    for (const hhmm of ['09:00', '10:00', '11:00']) expect((await at(hhmm)).statusCode).toBe(201);
    const fourth = await at('12:00');
    expect(fourth.statusCode).toBe(409);
    expect(fourth.json()).toMatchObject({ code: 'TOO_MANY_BOOKINGS' });
    expect((await at('12:00', other.business.id, other.haircutId)).statusCode).toBe(201);

    const [first] = await t.db
      .select()
      .from(bookings)
      .where(and(eq(bookings.customerId, c.user.id), eq(bookings.businessId, p.business.id)));
    if (!first) throw new Error('no booking');
    await t.db.update(bookings).set({ status: 'CANCELLED' }).where(eq(bookings.id, first.id));
    expect((await at('12:00')).statusCode).toBe(201);
  });

  test('booking for someone else keeps their name and phone', async () => {
    const p = await providerWithServices(t);
    const c = await customer();
    const res = await bookSlot(t, c.token, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: wed10,
      guestName: '  Almaz  ',
      guestPhone: '0911223344',
    });
    expect(res.statusCode).toBe(201);
    expect(customerBookingContract.parse(res.json())).toMatchObject({
      guestName: 'Almaz',
      guestPhone: '+251911223344',
    });
    const [note] = await notesOf(p.owner.id);
    expect(note?.body).toContain('Almaz');

    const nameOnly = await bookSlot(t, c.token, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: addisTime(9, '11:00'),
      guestName: 'Grandma',
    });
    expect(customerBookingContract.parse(nameOnly.json())).toMatchObject({
      guestName: 'Grandma',
      guestPhone: null,
    });
  });

  test('bad input is a validation error on the right field', async () => {
    const p = await providerWithServices(t);
    const c = await customer();
    const base = { providerId: p.business.id, serviceId: p.haircutId, scheduledAt: wed10 };
    const cases: [Record<string, unknown>, string][] = [
      [{ guestPhone: '0911223344' }, 'guestName'],
      [{ guestName: 'Almaz', guestPhone: '12345' }, 'guestPhone'],
      [{ guestName: '' }, 'guestName'],
      [{ notes: 'x'.repeat(501) }, 'notes'],
    ];
    for (const [extra, field] of cases) {
      const res = await bookSlot(t, c.token, { ...base, ...extra });
      expect(res.statusCode, field).toBe(400);
      expect(res.json()).toMatchObject({
        code: 'VALIDATION_ERROR',
        details: { [field]: expect.any(String) },
      });
    }
    const badTime = await t.app.inject({
      method: 'POST',
      url: '/bookings',
      headers: { authorization: `Bearer ${c.token}` },
      payload: { ...base, scheduledAt: 'tomorrow' },
    });
    expect(badTime.statusCode).toBe(400);
  });

  test('needs a signed-in customer or provider; extra fields are ignored', async () => {
    const p = await providerWithServices(t);
    const anon = await t.app.inject({ method: 'POST', url: '/bookings', payload: {} });
    expect(anon.statusCode).toBe(401);

    const c = await customer();
    const res = await bookSlot(t, c.token, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: wed10,
      priceETB: 1,
      status: 'COMPLETED',
      notes: '   ',
    });
    expect(res.statusCode).toBe(201);
    expect(res.json()).toMatchObject({ priceETB: 150, status: 'pending', notes: null });
  });
});
