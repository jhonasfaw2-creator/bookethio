import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { bookings, notifications } from '../../db/schema.js';
import { customerBookingContract } from '../../../test/contract/bookings.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { addisTime, bookSlot, providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';
import type { SmsSender } from '../../lib/sms.js';
import { sendReminders } from './reminders.js';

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
  t.sms.texts.length = 0;
});

const HOUR = 3_600_000;
const run = () =>
  sendReminders({ db: t.db, sms: t.sms, log: { error: () => undefined } }, t.clock.now());
/** Moves the test clock to an Addis time (it only goes forward). */
const at = (when: Date) => {
  t.clock.advance(when.getTime() - t.clock.now().getTime());
};
const reminders = (userId: string) =>
  t.db
    .select()
    .from(notifications)
    .where(eq(notifications.userId, userId))
    .then((rows) => rows.filter((n) => n.type === 'BOOKING_REMINDER'));

/**
 * A customer's booking at an instant-booking shop, so it is CONFIRMED at once (or a request,
 * with `instant: false`). The test clock starts Tue Dec 8 12:00 Addis.
 */
async function booked(scheduledAt: Date, opts: { instant?: boolean; body?: object } = {}) {
  const p = await providerWithServices(t, {}, { instantBooking: opts.instant ?? true });
  const user = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
  const token = await tokenFor(t, user);
  const res = await bookSlot(t, token, {
    providerId: p.business.id,
    serviceId: p.haircutId,
    scheduledAt,
    ...opts.body,
  });
  expect(res.statusCode).toBe(201);
  return { p, user, token, booking: customerBookingContract.parse(res.json()) };
}

describe('reminders', () => {
  test('24 hours and 2 hours before, each exactly once, in the app and by SMS', async () => {
    const { user } = await booked(addisTime(10, '10:00'));

    at(addisTime(9, '09:59'));
    expect(await run()).toBe(0);

    at(addisTime(9, '10:00'));
    expect(await run()).toBe(1);
    expect(await run()).toBe(0);
    let mine = await reminders(user.id);
    expect(mine).toHaveLength(1);
    expect(mine[0]?.title).toBe('Tomorrow: Haircut');
    expect(mine[0]?.body).toContain('Thu, Dec 10, 10:00 AM');
    expect(t.sms.texts).toEqual([
      { phone: user.phone, text: expect.stringContaining('Haircut') as string },
    ]);

    at(addisTime(10, '08:00'));
    expect(await run()).toBe(1);
    expect(await run()).toBe(0);
    mine = await reminders(user.id);
    expect(mine.map((n) => n.title)).toEqual(['Tomorrow: Haircut', 'In 2 hours: Haircut']);
    expect(t.sms.texts).toHaveLength(2);
  });

  test('booked 3 hours ahead: only the 2-hour reminder', async () => {
    const { user } = await booked(addisTime(8, '15:00'));
    expect(await run()).toBe(0);
    at(addisTime(8, '13:00'));
    expect(await run()).toBe(1);
    at(addisTime(8, '14:59'));
    expect(await run()).toBe(0);
    expect((await reminders(user.id)).map((n) => n.title)).toEqual(['In 2 hours: Haircut']);
  });

  test('booked 90 minutes ahead: no reminder at all', async () => {
    at(addisTime(8, '12:30'));
    const { user } = await booked(addisTime(8, '14:00'));
    at(addisTime(8, '13:59'));
    expect(await run()).toBe(0);
    expect(await reminders(user.id)).toHaveLength(0);
    expect(t.sms.texts).toHaveLength(0);
  });

  test('after the server was down, only the reminder still worth sending goes out', async () => {
    const { user } = await booked(addisTime(10, '10:00'));
    at(addisTime(10, '09:00'));
    expect(await run()).toBe(1);
    expect((await reminders(user.id)).map((n) => n.title)).toEqual(['In 2 hours: Haircut']);
  });

  test('nothing for a booking that has started', async () => {
    const { user } = await booked(addisTime(10, '10:00'));
    at(addisTime(10, '10:00'));
    expect(await run()).toBe(0);
    expect(await reminders(user.id)).toHaveLength(0);
  });

  test('two servers running at once still send each reminder once', async () => {
    const { user } = await booked(addisTime(10, '10:00'));
    at(addisTime(9, '10:00'));
    const counts = await Promise.all([run(), run(), run()]);
    expect(counts.reduce((a, b) => a + b, 0)).toBe(1);
    expect(await reminders(user.id)).toHaveLength(1);
    expect(t.sms.texts).toHaveLength(1);
  });

  test('cancelled bookings get none', async () => {
    const { user, token, booking } = await booked(addisTime(10, '10:00'));
    const res = await t.app.inject({
      method: 'PATCH',
      url: `/me/bookings/${booking.id}`,
      headers: bearer(token),
      payload: { status: 'CANCELLED' },
    });
    expect(res.statusCode).toBe(200);
    at(addisTime(10, '08:00'));
    expect(await run()).toBe(0);
    expect(await reminders(user.id)).toHaveLength(0);
  });

  test('requests wait for an answer; one accepted late skips what is already past', async () => {
    const { p, user, booking } = await booked(addisTime(10, '10:00'), { instant: false });
    at(addisTime(9, '10:00'));
    expect(await run()).toBe(0);

    at(addisTime(9, '11:00'));
    const accept = await t.app.inject({
      method: 'PATCH',
      url: `/providers/me/bookings/${booking.id}`,
      headers: bearer(p.token),
      payload: { status: 'CONFIRMED' },
    });
    expect(accept.statusCode).toBe(200);
    expect(await run()).toBe(0);

    at(addisTime(10, '08:00'));
    expect(await run()).toBe(1);
    expect((await reminders(user.id)).map((n) => n.title)).toEqual(['In 2 hours: Haircut']);
  });

  test('a moved booking is reminded again for its new time', async () => {
    const { user, token, booking } = await booked(addisTime(10, '10:00'));
    at(addisTime(9, '10:00'));
    expect(await run()).toBe(1);

    const moved = await t.app.inject({
      method: 'PATCH',
      url: `/me/bookings/${booking.id}`,
      headers: bearer(token),
      payload: { scheduledAt: addisTime(11, '10:00').toISOString() },
    });
    expect(moved.statusCode).toBe(200);
    at(addisTime(10, '10:00'));
    expect(await run()).toBe(1);
    expect((await reminders(user.id)).map((n) => n.title)).toEqual([
      'Tomorrow: Haircut',
      'Tomorrow: Haircut',
    ]);
  });

  test('booked for someone else: the SMS goes to the person coming', async () => {
    const { user } = await booked(addisTime(10, '10:00'), {
      body: { guestName: 'Mimi', guestPhone: '0922334455' },
    });
    at(addisTime(9, '10:00'));
    expect(await run()).toBe(1);
    expect(t.sms.texts.map((s) => s.phone)).toEqual(['+251922334455']);
    expect((await reminders(user.id))[0]?.body).toContain('Mimi');
  });

  test('a failed SMS is logged and does not stop the other reminders', async () => {
    const a = await booked(addisTime(10, '10:00'));
    const b = await booked(addisTime(10, '10:30'));
    at(addisTime(9, '10:30'));
    const errors: unknown[] = [];
    const failing: SmsSender = {
      kind: t.sms.kind,
      sendOtp: t.sms.sendOtp.bind(t.sms),
      sendText: (phone: string) =>
        phone === a.user.phone ? Promise.reject(new Error('gateway down')) : Promise.resolve(),
    };
    const sent = await sendReminders(
      { db: t.db, sms: failing, log: { error: (obj) => errors.push(obj) } },
      t.clock.now(),
    );
    expect(sent).toBe(2);
    expect(errors).toHaveLength(1);
    expect(await reminders(a.user.id)).toHaveLength(1);
    expect(await reminders(b.user.id)).toHaveLength(1);
  });

  test('due times are stored with the booking', async () => {
    const { booking } = await booked(addisTime(10, '10:00'));
    const [row] = await t.db.select().from(bookings).where(eq(bookings.id, booking.id));
    expect(row?.remind24hAt).toEqual(new Date(addisTime(10, '10:00').getTime() - 24 * HOUR));
    expect(row?.remind2hAt).toEqual(new Date(addisTime(10, '10:00').getTime() - 2 * HOUR));
  });
});
