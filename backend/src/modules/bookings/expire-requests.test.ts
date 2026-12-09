import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { bookings, notifications } from '../../db/schema.js';
import {
  customerBookingContract,
  notificationContract,
  providerAppointmentContract,
} from '../../../test/contract/bookings.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { addisTime, bookSlot, providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';
import { expireRequests, REQUEST_RESPONSE_HOURS } from './expire.js';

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

const HOUR = 3_600_000;
const deps = () => ({ db: t.db });
const rowOf = async (id: string) => {
  const [row] = await t.db.select().from(bookings).where(eq(bookings.id, id));
  if (!row) throw new Error('no booking');
  return row;
};
const notesOf = (userId: string) =>
  t.db.select().from(notifications).where(eq(notifications.userId, userId));

/** An approval-mode provider and a customer's request. The clock starts Tue Dec 8 12:00 Addis. */
async function request(scheduledAt: Date) {
  const p = await providerWithServices(t);
  const user = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
  const token = await tokenFor(t, user);
  const res = await bookSlot(t, token, {
    providerId: p.business.id,
    serviceId: p.haircutId,
    scheduledAt,
  });
  expect(res.statusCode).toBe(201);
  const booking = customerBookingContract.parse(res.json());
  await t.db.delete(notifications);
  return { p, customer: { user, token }, booking };
}
const providerSets = (token: string, id: string, status: string) =>
  t.app.inject({
    method: 'PATCH',
    url: `/providers/me/bookings/${id}`,
    headers: bearer(token),
    payload: { status },
  });
const myBooking = async (token: string, id: string) => {
  const res = await t.app.inject({ method: 'GET', url: '/me/bookings', headers: bearer(token) });
  expect(res.statusCode).toBe(200);
  const found = res
    .json<{ bookings: unknown[] }>()
    .bookings.map((b) => customerBookingContract.parse(b))
    .find((b) => b.id === id);
  if (!found) throw new Error('booking not in my list');
  return found;
};

describe('respond-by time', () => {
  test('a request must be answered within 24 hours', async () => {
    const { booking } = await request(addisTime(12, '10:00'));
    expect(REQUEST_RESPONSE_HOURS).toBe(24);
    expect((await rowOf(booking.id)).respondBy).toEqual(
      new Date(t.clock.now().getTime() + 24 * HOUR),
    );
  });

  test('or before it starts, when that comes first', async () => {
    const { booking } = await request(addisTime(8, '15:00'));
    expect((await rowOf(booking.id)).respondBy).toEqual(addisTime(8, '15:00'));
  });

  test('instant bookings need no answer', async () => {
    const p = await providerWithServices(t, {}, { instantBooking: true });
    const token = await tokenFor(t, await createUser(t, { role: 'CUSTOMER', name: 'Abel' }));
    const res = await bookSlot(t, token, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: addisTime(12, '10:00'),
    });
    const id = customerBookingContract.parse(res.json()).id;
    expect((await rowOf(id)).respondBy).toBeNull();
  });

  test('moving a request gives the provider a fresh 24 hours', async () => {
    const { booking, customer } = await request(addisTime(12, '10:00'));
    t.clock.advance(5 * HOUR);
    const res = await t.app.inject({
      method: 'PATCH',
      url: `/me/bookings/${booking.id}`,
      headers: bearer(customer.token),
      payload: { scheduledAt: addisTime(12, '11:00').toISOString() },
    });
    expect(res.statusCode).toBe(200);
    expect((await rowOf(booking.id)).respondBy).toEqual(
      new Date(t.clock.now().getTime() + 24 * HOUR),
    );
  });
});

describe('expireRequests', () => {
  test('expires an unanswered request and tells the customer', async () => {
    const { booking, customer } = await request(addisTime(12, '10:00'));
    t.clock.advance(24 * HOUR);

    expect(await expireRequests(deps(), t.clock.now())).toBe(1);

    expect((await rowOf(booking.id)).status).toBe('EXPIRED');
    expect((await myBooking(customer.token, booking.id)).status).toBe('expired');
    const notes = await notesOf(customer.user.id);
    expect(notes).toHaveLength(1);
    const note = notificationContract.parse({
      ...notes[0],
      readAt: null,
      createdAt: notes[0]?.createdAt.toISOString(),
    });
    expect(note.type).toBe('BOOKING_EXPIRED');
    expect(note.body).toContain('Haircut');
  });

  test('frees the slot for someone else', async () => {
    const { p } = await request(addisTime(12, '10:00'));
    t.clock.advance(24 * HOUR);
    await expireRequests(deps(), t.clock.now());

    const other = await tokenFor(t, await createUser(t, { role: 'CUSTOMER', name: 'Kebede' }));
    const res = await bookSlot(t, other, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: addisTime(12, '10:00'),
    });
    expect(res.statusCode).toBe(201);
  });

  test('leaves requests that still have time, and answered bookings', async () => {
    const { booking, p } = await request(addisTime(12, '10:00'));
    const answered = await request(addisTime(12, '11:00'));
    expect(
      (await providerSets(answered.p.token, answered.booking.id, 'CONFIRMED')).statusCode,
    ).toBe(200);
    t.clock.advance(23 * HOUR);

    expect(await expireRequests(deps(), t.clock.now())).toBe(0);
    expect((await rowOf(booking.id)).status).toBe('PENDING');
    expect((await rowOf(answered.booking.id)).status).toBe('CONFIRMED');
    expect(p.business.id).toBeDefined();
  });

  test('two runs at once notify the customer only once', async () => {
    const { customer } = await request(addisTime(12, '10:00'));
    t.clock.advance(24 * HOUR);

    const counts = await Promise.all([
      expireRequests(deps(), t.clock.now()),
      expireRequests(deps(), t.clock.now()),
    ]);
    expect(counts.reduce((a, b) => a + b, 0)).toBe(1);
    expect(await notesOf(customer.user.id)).toHaveLength(1);
  });
});

describe('answering a request', () => {
  test('a request past its respond-by time can no longer be accepted', async () => {
    const { booking, p } = await request(addisTime(12, '10:00'));
    t.clock.advance(24 * HOUR + 30_000);

    const res = await providerSets(p.token, booking.id, 'CONFIRMED');
    expect(res.statusCode).toBe(409);
    expect(res.json<{ code: string }>().code).toBe('REQUEST_EXPIRED');
  });

  test('declining stores DECLINED and the customer sees "declined"', async () => {
    const { booking, p, customer } = await request(addisTime(12, '10:00'));

    const res = await providerSets(p.token, booking.id, 'DECLINED');
    expect(res.statusCode).toBe(200);
    expect(providerAppointmentContract.parse(res.json()).status).toBe('DECLINED');
    expect((await rowOf(booking.id)).cancelledBy).toBeNull();
    expect((await myBooking(customer.token, booking.id)).status).toBe('declined');
  });

  test('older app builds decline with CANCELLED; it is stored as DECLINED', async () => {
    const { booking, p } = await request(addisTime(12, '10:00'));

    expect((await providerSets(p.token, booking.id, 'CANCELLED')).statusCode).toBe(200);
    expect((await rowOf(booking.id)).status).toBe('DECLINED');
  });

  test('cancelling a confirmed booking is still CANCELLED by the provider', async () => {
    const { booking, p } = await request(addisTime(12, '10:00'));
    await providerSets(p.token, booking.id, 'CONFIRMED');

    expect((await providerSets(p.token, booking.id, 'CANCELLED')).statusCode).toBe(200);
    const row = await rowOf(booking.id);
    expect(row.status).toBe('CANCELLED');
    expect(row.cancelledBy).toBe('PROVIDER');
  });
});
