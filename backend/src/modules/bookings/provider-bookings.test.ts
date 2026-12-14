import { randomUUID } from 'node:crypto';
import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { bookings, notifications } from '../../db/schema.js';
import {
  customerBookingContract,
  providerAppointmentContract,
  providerAppointmentsContract,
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

const url = '/providers/me/bookings';
const list = async (token: string, query = '') => {
  const res = await t.app.inject({ method: 'GET', url: `${url}${query}`, headers: bearer(token) });
  expect(res.statusCode).toBe(200);
  return providerAppointmentsContract.parse(res.json()).bookings;
};
const setStatus = (token: string, id: string, status: string, reason?: string) =>
  t.app.inject({
    method: 'PATCH',
    url: `${url}/${id}`,
    headers: bearer(token),
    payload: { status, ...(reason ? { reason } : {}) },
  });
const notesOf = (userId: string) =>
  t.db.select().from(notifications).where(eq(notifications.userId, userId));

/** A provider (not instant) and a customer with a booking at Wed 10:00. */
async function scene(extra: Record<string, unknown> = {}) {
  const p = await providerWithServices(t);
  const user = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
  const token = await tokenFor(t, user);
  const res = await bookSlot(t, token, {
    providerId: p.business.id,
    serviceId: p.haircutId,
    scheduledAt: addisTime(9, '10:00'),
    ...extra,
  });
  const booking = customerBookingContract.parse(res.json());
  await t.db.delete(notifications);
  return { p, customer: { user, token }, booking };
}
const minutes = (n: number) => n * 60_000;
/** Moves the test clock to `offset` minutes after Wed 10:00 Addis. */
const atStartPlus = (offset: number) => {
  t.clock.advance(addisTime(9, '10:00').getTime() + minutes(offset) - t.clock.now().getTime());
};

describe('GET /providers/me/bookings', () => {
  test("shows only this provider's bookings, as the dashboard reads them", async () => {
    const { p, customer, booking } = await scene({ notes: 'Beard too' });
    const other = await providerWithServices(t);
    await bookSlot(t, customer.token, {
      providerId: other.business.id,
      serviceId: other.haircutId,
      scheduledAt: addisTime(9, '10:00'),
    });

    const rows = await list(p.token);
    expect(rows).toEqual([
      {
        id: booking.id,
        reference: booking.reference,
        customerName: 'Sara',
        customerPhone: customer.user.phone,
        serviceName: 'Haircut',
        start: addisTime(9, '10:00').toISOString(),
        durationMinutes: 30,
        priceETB: 150,
        status: 'PENDING',
        notes: 'Beard too',
        bookedBy: null,
        cancelledBy: null,
        cancelReason: null,
        source: 'online',
        partySize: 1,
        home: null,
      },
    ]);
  });

  test('filters by status and by Addis dates, both ends included', async () => {
    const p = await providerWithServices(t);
    const at = (start: Date, status: 'PENDING' | 'CONFIRMED' = 'CONFIRMED') =>
      insertBooking(t, { businessId: p.business.id, serviceId: p.haircutId, start, status });
    const late9th = await at(addisTime(9, '23:30')); // 20:30Z on the 9th
    const early10th = await at(addisTime(10, '00:30'), 'PENDING'); // 21:30Z on the 9th
    const on11th = await at(addisTime(11, '10:00'));

    const ids = (rows: { id: string }[]) => rows.map((r) => r.id);
    expect(ids(await list(p.token, '?from=2026-12-09&to=2026-12-09'))).toEqual([late9th.id]);
    expect(ids(await list(p.token, '?from=2026-12-10&to=2026-12-11'))).toEqual([
      early10th.id,
      on11th.id,
    ]);
    expect(ids(await list(p.token, '?status=PENDING'))).toEqual([early10th.id]);
    expect(ids(await list(p.token))).toEqual([late9th.id, early10th.id, on11th.id]);

    for (const q of ['?status=pending', '?from=9-12-2026', '?to=2026-13-01']) {
      const res = await t.app.inject({
        method: 'GET',
        url: `${url}${q}`,
        headers: bearer(p.token),
      });
      expect(res.statusCode, q).toBe(400);
    }
  });

  test('a booking for someone else shows who is coming and who booked', async () => {
    const withPhone = await scene({ guestName: 'Almaz', guestPhone: '0922334455' });
    const [row] = await list(withPhone.p.token);
    expect(row).toMatchObject({
      customerName: 'Almaz',
      customerPhone: '+251922334455',
      bookedBy: { name: 'Sara', phone: withPhone.customer.user.phone },
    });

    const noPhone = await scene({ guestName: 'Grandma' });
    const [row2] = await list(noPhone.p.token);
    expect(row2).toMatchObject({
      customerName: 'Grandma',
      customerPhone: noPhone.customer.user.phone,
      bookedBy: { name: 'Sara', phone: noPhone.customer.user.phone },
    });
  });

  test('a fresh provider dashboard loads without errors', async () => {
    const p = await providerWithServices(t);
    for (const path of [
      '/providers/me',
      '/providers/me/services',
      '/providers/me/bookings',
      '/me/notifications',
    ]) {
      const res = await t.app.inject({ method: 'GET', url: path, headers: bearer(p.token) });
      expect(res.statusCode, path).toBe(200);
    }
  });

  test('needs a provider with a business', async () => {
    const customer = await createUser(t, { role: 'CUSTOMER', name: 'C' });
    const asCustomer = await t.app.inject({
      method: 'GET',
      url,
      headers: bearer(await tokenFor(t, customer)),
    });
    expect(asCustomer.statusCode).toBe(403);

    const noBusiness = await createUser(t, { role: 'PROVIDER', name: 'P' });
    const res = await t.app.inject({
      method: 'GET',
      url,
      headers: bearer(await tokenFor(t, noBusiness)),
    });
    expect(res.statusCode).toBe(404);
    expect(res.json()).toMatchObject({ code: 'BUSINESS_NOT_FOUND' });
  });
});

describe('PATCH /providers/me/bookings/:id', () => {
  test('accepting confirms and tells the customer', async () => {
    const { p, customer, booking } = await scene();
    const res = await setStatus(p.token, booking.id, 'CONFIRMED');
    expect(res.statusCode).toBe(200);
    expect(providerAppointmentContract.parse(res.json()).status).toBe('CONFIRMED');
    const [note] = await notesOf(customer.user.id);
    expect(note).toMatchObject({ type: 'BOOKING_CONFIRMED', bookingId: booking.id });
    expect(note?.body).toContain('Abebe Barber');
  });

  test('declining frees the slot and tells the customer', async () => {
    const { p, customer, booking } = await scene();
    const res = await setStatus(p.token, booking.id, 'DECLINED');
    expect(res.json()).toMatchObject({ status: 'DECLINED' });
    const [row] = await t.db.select().from(bookings).where(eq(bookings.id, booking.id));
    expect(row?.status).toBe('DECLINED');
    const [note] = await notesOf(customer.user.id);
    expect(note).toMatchObject({ type: 'BOOKING_DECLINED' });
  });

  test('a decline reason reaches the customer', async () => {
    const { p, customer, booking } = await scene();
    const res = await setStatus(p.token, booking.id, 'DECLINED', 'Fully booked that day');
    const a = providerAppointmentContract.parse(res.json());
    expect(a.cancelledBy).toBe('business');
    expect(a.cancelReason).toBe('Fully booked that day');
    const [note] = await notesOf(customer.user.id);
    expect(note?.body).toContain('Reason: Fully booked that day.');
  });

  test('cancelling a confirmed booking before it starts tells the customer', async () => {
    const { p, customer, booking } = await scene();
    await setStatus(p.token, booking.id, 'CONFIRMED');
    await t.db.delete(notifications);
    const res = await setStatus(p.token, booking.id, 'CANCELLED');
    expect(res.statusCode).toBe(200);
    const [note] = await notesOf(customer.user.id);
    expect(note).toMatchObject({ type: 'BOOKING_CANCELLED' });
  });

  test('starting is allowed from 15 minutes before', async () => {
    const { p, booking } = await scene();
    await setStatus(p.token, booking.id, 'CONFIRMED');
    atStartPlus(-20);
    const early = await setStatus(p.token, booking.id, 'IN_PROGRESS');
    expect(early.statusCode).toBe(409);
    expect(early.json()).toMatchObject({ code: 'INVALID_STATUS_TRANSITION' });
    atStartPlus(-15);
    expect((await setStatus(p.token, booking.id, 'IN_PROGRESS')).statusCode).toBe(200);
    atStartPlus(0);
    expect((await setStatus(p.token, booking.id, 'COMPLETED')).json()).toMatchObject({
      status: 'COMPLETED',
    });
  });

  test('completing once it has started, no-show after 15 minutes of grace; cancelling only before', async () => {
    const a = await scene();
    await setStatus(a.p.token, a.booking.id, 'CONFIRMED');
    expect((await setStatus(a.p.token, a.booking.id, 'COMPLETED')).statusCode).toBe(409);
    expect((await setStatus(a.p.token, a.booking.id, 'NO_SHOW')).statusCode).toBe(409);

    atStartPlus(5);
    expect((await setStatus(a.p.token, a.booking.id, 'CANCELLED')).statusCode).toBe(409);
    // A late customer still has time to arrive (decision 24).
    expect((await setStatus(a.p.token, a.booking.id, 'NO_SHOW')).statusCode).toBe(409);

    atStartPlus(15);
    expect((await setStatus(a.p.token, a.booking.id, 'NO_SHOW')).json()).toMatchObject({
      status: 'NO_SHOW',
    });
  });

  test('a finished booking cannot be changed back', async () => {
    const { p, booking } = await scene();
    await setStatus(p.token, booking.id, 'CONFIRMED');
    atStartPlus(30);
    await setStatus(p.token, booking.id, 'COMPLETED');
    for (const status of ['CONFIRMED', 'IN_PROGRESS', 'CANCELLED', 'NO_SHOW']) {
      const res = await setStatus(p.token, booking.id, status);
      expect(res.statusCode, status).toBe(409);
      expect(res.json()).toMatchObject({ code: 'INVALID_STATUS_TRANSITION' });
    }
  });

  test("another provider's booking, or an unknown id, is not found; bad status is 400", async () => {
    const { p, booking } = await scene();
    const other = await providerWithServices(t);
    for (const id of [booking.id, randomUUID(), 'nope']) {
      const res = await setStatus(other.token, id, 'CONFIRMED');
      expect(res.statusCode).toBe(404);
      expect(res.json()).toMatchObject({ code: 'BOOKING_NOT_FOUND' });
    }
    for (const status of ['PENDING', 'confirmed', '']) {
      expect((await setStatus(p.token, booking.id, status)).statusCode).toBe(400);
    }
  });
});

describe('POST /providers/me/walk-ins', () => {
  const walkIn = (token: string, payload: Record<string, unknown>) =>
    t.app.inject({
      method: 'POST',
      url: '/providers/me/walk-ins',
      headers: bearer(token),
      payload,
    });

  test('someone walking in now is with you at once, and takes the seat', async () => {
    const p = await providerWithServices(t);
    const res = await walkIn(p.token, { serviceId: p.haircutId, name: 'Dawit' });
    expect(res.statusCode).toBe(201);
    const a = providerAppointmentContract.parse(res.json());
    expect(a).toMatchObject({ status: 'IN_PROGRESS', source: 'walk_in', customerName: 'Dawit' });
    expect(a.bookedBy).toBeNull();
    // One chair, already busy: a second walk-in at the same time is refused.
    const again = await walkIn(p.token, { serviceId: p.haircutId });
    expect(again.statusCode).toBe(409);
    expect(again.json<{ code: string }>().code).toBe('SLOT_TAKEN');
  });

  test('a walk-in later today blocks that time for online booking', async () => {
    const p = await providerWithServices(t);
    const at = addisTime(8, '16:00');
    const res = await walkIn(p.token, { serviceId: p.haircutId, startsAt: at.toISOString() });
    expect(providerAppointmentContract.parse(res.json()).status).toBe('CONFIRMED');
    const customer = await tokenFor(t, await createUser(t, { role: 'CUSTOMER', name: 'Sara' }));
    const online = await bookSlot(t, customer, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: at,
    });
    expect(online.statusCode).toBe(409);
  });

  test("it is not the owner's own booking, and only a given number gets reminders", async () => {
    const p = await providerWithServices(t);
    const later = addisTime(8, '18:00').toISOString();
    await walkIn(p.token, { serviceId: p.haircutId, startsAt: later });
    await walkIn(p.token, {
      serviceId: p.fadeId,
      startsAt: addisTime(8, '19:00').toISOString(),
      phone: '0911223344',
    });
    const mine = await t.app.inject({
      method: 'GET',
      url: '/me/bookings',
      headers: bearer(p.token),
    });
    expect(mine.json<{ bookings: unknown[] }>().bookings).toHaveLength(0);
    const rows = await t.db.select().from(bookings).where(eq(bookings.businessId, p.business.id));
    const noPhone = rows.find((r) => r.guestPhone === null);
    const withPhone = rows.find((r) => r.guestPhone === '+251911223344');
    expect(noPhone?.remind2hAt).toBeNull();
    expect(withPhone?.remind2hAt).not.toBeNull();
    expect((await list(p.token)).filter((a) => a.source === 'walk_in')).toHaveLength(2);
  });

  test('today only, and only your own services', async () => {
    const p = await providerWithServices(t);
    const other = await providerWithServices(t);
    const tomorrow = await walkIn(p.token, {
      serviceId: p.haircutId,
      startsAt: addisTime(9, '10:00').toISOString(),
    });
    expect(tomorrow.json<{ code: string }>().code).toBe('WALK_IN_TODAY');
    const theirs = await walkIn(p.token, { serviceId: other.haircutId });
    expect(theirs.statusCode).toBe(404);
  });
});
