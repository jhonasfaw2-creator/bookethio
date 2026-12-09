import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { bookings, businesses, notifications, users } from '../../db/schema.js';
import { adminUser } from '../../../test/helpers/admin.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { login } from '../../../test/helpers/auth.js';
import { addisTime, insertBooking, providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
import { OTP_COOLDOWN_MS } from './service.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';

const PHONE = '+251911223344';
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

const deleteAccount = (accessToken: string) =>
  t.app.inject({ method: 'DELETE', url: '/auth/account', headers: bearer(accessToken) });

const userRow = async (id: string) => {
  const [row] = await t.db.select().from(users).where(eq(users.id, id));
  return row;
};

const bookingRow = async (id: string) => {
  const [row] = await t.db.select().from(bookings).where(eq(bookings.id, id));
  return row;
};

describe('DELETE /auth/account', () => {
  test('needs a signed-in user', async () => {
    const res = await t.app.inject({ method: 'DELETE', url: '/auth/account' });
    expect(res.statusCode).toBe(401);
  });

  test('erases the person: no name, no phone, signed out everywhere', async () => {
    await t.db.insert(users).values({ phone: PHONE, role: 'CUSTOMER', name: 'Selam' });
    const session = await login(t, PHONE);

    const res = await deleteAccount(session.tokens.accessToken);
    expect(res.statusCode).toBe(204);

    const row = await userRow(session.user.id);
    expect(row?.name).toBeNull();
    expect(row?.photoUrl).toBeNull();
    expect(row?.phone).not.toBe(PHONE);
    expect(row?.isActive).toBe(false);

    const again = await t.app.inject({
      method: 'POST',
      url: '/auth/refresh',
      payload: { refreshToken: session.tokens.refreshToken },
    });
    expect(again.statusCode).not.toBe(200);
    expect((await deleteAccount(session.tokens.accessToken)).statusCode).not.toBe(204);
  });

  test('the same phone number can sign up again as a new person', async () => {
    await t.db.insert(users).values({ phone: PHONE, role: 'CUSTOMER', name: 'Selam' });
    const first = await login(t, PHONE);
    await deleteAccount(first.tokens.accessToken);
    t.clock.advance(OTP_COOLDOWN_MS);

    const second = await login(t, PHONE);
    expect(second.user.id).not.toBe(first.user.id);
    expect(second.user.isNewUser).toBe(true);
  });

  test("cancels the customer's upcoming bookings and clears their notes", async () => {
    const provider = await providerWithServices(t);
    const customer = await createUser(t, { role: 'CUSTOMER', name: 'Selam' });
    const upcoming = await insertBooking(t, {
      businessId: provider.business.id,
      serviceId: provider.haircutId,
      start: addisTime(10, '10:00'),
      customerId: customer.id,
    });
    const past = await insertBooking(t, {
      businessId: provider.business.id,
      serviceId: provider.haircutId,
      start: addisTime(1, '10:00'),
      status: 'COMPLETED',
      customerId: customer.id,
    });
    await t.db
      .update(bookings)
      .set({ notes: 'gate code 1234', guestName: 'Abebe', guestPhone: '+251922000000' })
      .where(eq(bookings.id, past.id));

    expect((await deleteAccount(await tokenFor(t, customer))).statusCode).toBe(204);

    expect(await bookingRow(upcoming.id)).toMatchObject({
      status: 'CANCELLED',
      cancelledBy: 'CUSTOMER',
    });
    expect(await bookingRow(past.id)).toMatchObject({
      status: 'COMPLETED',
      notes: null,
      guestName: null,
      guestPhone: null,
    });
  });

  test('a business owner: the business is hidden and its customers are told', async () => {
    const provider = await providerWithServices(t);
    const customer = await createUser(t, { role: 'CUSTOMER', name: 'Selam' });
    const upcoming = await insertBooking(t, {
      businessId: provider.business.id,
      serviceId: provider.haircutId,
      start: addisTime(10, '10:00'),
      customerId: customer.id,
    });

    expect((await deleteAccount(provider.token)).statusCode).toBe(204);

    const [business] = await t.db
      .select()
      .from(businesses)
      .where(eq(businesses.id, provider.business.id));
    expect(business).toMatchObject({ status: 'SUSPENDED', acceptingBookings: false });
    expect(await bookingRow(upcoming.id)).toMatchObject({
      status: 'CANCELLED',
      cancelledBy: 'PROVIDER',
    });
    const told = await t.db
      .select()
      .from(notifications)
      .where(eq(notifications.userId, customer.id));
    expect(told).toHaveLength(1);
    expect(told[0]).toMatchObject({ type: 'BOOKING_CANCELLED', bookingId: upcoming.id });
  });

  test('a half-registered user (no account type yet) can delete too', async () => {
    const fresh = await createUser(t, { role: null });
    expect((await deleteAccount(await tokenFor(t, fresh))).statusCode).toBe(204);
    expect((await userRow(fresh.id))?.isActive).toBe(false);
  });

  test('an admin cannot delete themselves from the app', async () => {
    const admin = await adminUser(t);
    const res = await deleteAccount(admin.token);
    expect(res.statusCode).toBe(403);
    expect(res.json()).toMatchObject({ code: 'ADMIN_CANNOT_DELETE' });
  });
});
