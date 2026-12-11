import { and, eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { bookings, notifications, payments, refunds } from '../../db/schema.js';
import { buildTestApp, testConfig, type TestApp } from '../../../test/helpers/app.js';
import { addisTime, bookSlot, providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';
import { GatewayError, type PaymentGateways } from '../../lib/payments/gateway.js';
import { MockGateway } from '../../lib/payments/mock-gateway.js';
import {
  checkPayments,
  MAX_REFUND_ATTEMPTS,
  PaymentService,
  releaseUnpaid,
  sendRefunds,
} from './service.js';

const MINUTE = 60_000;
const quiet = { error: () => undefined };
const ETB = (n: number) => n * 100;

let t: TestApp;
let mock: MockGateway;
let gateways: PaymentGateways;
beforeAll(async () => {
  mock = new MockGateway('http://bookethio.test');
  gateways = new Map([['MOCK', mock]]);
  t = await buildTestApp({ payments: gateways });
});
afterAll(async () => {
  await t.close();
});
beforeEach(async () => {
  t.clock.reset();
  mock.failRefunds = null;
  mock.refunds.length = 0;
  await resetDb(t.db);
});

const jobDeps = () => ({
  config: testConfig,
  db: t.db,
  sms: t.sms,
  payments: gateways,
  log: quiet,
  now: t.clock.now,
});
const runChecks = () => checkPayments(jobDeps(), t.clock.now());
const runRefunds = () => sendRefunds(jobDeps(), t.clock.now());
const later = (ms: number) => {
  t.clock.advance(ms);
};

/** A customer books a ETB 150 haircut (deposit ETB 50) on Thu Dec 10 10:00 Addis. */
async function held(start = addisTime(10, '10:00')) {
  const p = await providerWithServices(t);
  const customer = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
  const token = await tokenFor(t, customer);
  const res = await bookSlot(t, token, {
    providerId: p.business.id,
    serviceId: p.haircutId,
    scheduledAt: start,
  });
  expect(res.statusCode).toBe(201);
  const booking = res.json<{ id: string; status: string; deposit: Record<string, unknown> }>();
  return { p, customer, token, booking, start };
}

const pay = (token: string, id: string, method = 'mock') =>
  t.app.inject({
    method: 'POST',
    url: `/me/bookings/${id}/pay`,
    headers: bearer(token),
    payload: { method },
  });

const referenceOf = (checkoutUrl: string) => checkoutUrl.split('/').pop() ?? '';

/** The customer pays on the mock page and comes back. */
async function paid(start?: Date) {
  const scene = await held(start);
  const checkout = (await pay(scene.token, scene.booking.id)).json<{ checkoutUrl: string }>();
  const ref = referenceOf(checkout.checkoutUrl);
  const res = await t.app.inject({ method: 'POST', url: `/payments/mock/${ref}/pay` });
  expect(res.statusCode).toBe(303);
  const back = await t.app.inject({ method: 'GET', url: String(res.headers.location) });
  expect(back.body).toContain('Payment received');
  return { ...scene, ref };
}

const bookingRow = async (id: string) =>
  (await t.db.select().from(bookings).where(eq(bookings.id, id)))[0];
const noteTypes = async (userId: string) =>
  (await t.db.select().from(notifications).where(eq(notifications.userId, userId))).map(
    (n) => n.type,
  );
const refundRows = () => t.db.select().from(refunds);
const changeMine = (token: string, id: string, payload: object) =>
  t.app.inject({ method: 'PATCH', url: `/me/bookings/${id}`, headers: bearer(token), payload });
const providerSet = (token: string, id: string, status: string) =>
  t.app.inject({
    method: 'PATCH',
    url: `/providers/me/bookings/${id}`,
    headers: bearer(token),
    payload: { status },
  });

describe('booking a paid time', () => {
  test('holds the time for 15 minutes and shows what to pay now and at the business', async () => {
    const { booking, p } = await held();
    expect(booking.status).toBe('awaiting_payment');
    expect(booking.deposit).toEqual({
      amountETB: 50,
      payAtBusinessETB: 100,
      payBy: new Date(t.clock.now().getTime() + 15 * MINUTE).toISOString(),
      paid: false,
      freeCancelUntil: addisTime(9, '10:00').toISOString(),
      canMove: false,
      refund: null,
      noShow: null,
    });
    // The business hears nothing and sees nothing until it is paid.
    expect(await noteTypes(p.owner.id)).toEqual([]);
    const list = await t.app.inject({
      method: 'GET',
      url: '/providers/me/bookings',
      headers: bearer(p.token),
    });
    expect(list.json<{ bookings: unknown[] }>().bookings).toEqual([]);
  });

  test('nobody else can take a held time', async () => {
    const { p, start } = await held();
    const other = await tokenFor(t, await createUser(t, { role: 'CUSTOMER' }));
    const res = await bookSlot(t, other, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: start,
    });
    expect(res.statusCode).toBe(409);
  });

  test('the public page shows each service’s deposit and the cancel window', async () => {
    const p = await providerWithServices(t);
    const res = await t.app.inject({ method: 'GET', url: `/providers/${p.business.id}` });
    const body = res.json<{ cancelWindowHours: number; services: { depositETB: number }[] }>();
    expect(body.cancelWindowHours).toBe(24);
    expect(body.services.map((s) => s.depositETB)).toEqual([50, 50]);
  });

  test('the business’s own deposit setting is used, above BOTA’s floor', async () => {
    const p = await providerWithServices(t);
    const set = await t.app.inject({
      method: 'PATCH',
      url: '/providers/me',
      headers: bearer(p.token),
      payload: { deposit: { type: 'FULL' }, cancelWindowHours: 48 },
    });
    expect(set.json()).toMatchObject({ deposit: { type: 'FULL' }, cancelWindowHours: 48 });
    const token = await tokenFor(t, await createUser(t, { role: 'CUSTOMER' }));
    const res = await bookSlot(t, token, {
      providerId: p.business.id,
      serviceId: p.fadeId,
      scheduledAt: addisTime(10, '10:00'),
    });
    expect(res.json()).toMatchObject({
      deposit: {
        amountETB: 250,
        payAtBusinessETB: 0,
        freeCancelUntil: addisTime(8, '10:00').toISOString(),
      },
    });
  });

  test('a deposit below 10% is refused', async () => {
    const p = await providerWithServices(t);
    const res = await t.app.inject({
      method: 'PATCH',
      url: '/providers/me',
      headers: bearer(p.token),
      payload: { deposit: { type: 'PERCENT', percent: 5 } },
    });
    expect(res.statusCode).toBe(400);
  });
});

describe('paying', () => {
  test('paying confirms the booking, tells both sides and records BOTA’s share', async () => {
    const { booking, customer, p, token } = await paid();
    const row = await bookingRow(booking.id);
    expect(row).toMatchObject({ status: 'CONFIRMED', paymentDueBy: null });
    expect(row?.remind24hAt).not.toBeNull();
    const [payment] = await t.db.select().from(payments);
    expect(payment).toMatchObject({
      status: 'SUCCEEDED',
      amountSantim: ETB(50),
      platformFeeSantim: ETB(5),
      gatewayFeeSantim: 150,
    });
    expect(await noteTypes(p.owner.id)).toEqual(['BOOKING_REQUESTED']);
    expect(await noteTypes(customer.id)).toEqual(['BOOKING_CONFIRMED']);

    const mine = await t.app.inject({ method: 'GET', url: '/me/bookings', headers: bearer(token) });
    expect(mine.json<{ bookings: unknown[] }>().bookings[0]).toMatchObject({
      status: 'confirmed',
      deposit: { paid: true, canMove: true, payBy: null },
    });
    const list = await t.app.inject({
      method: 'GET',
      url: '/providers/me/bookings',
      headers: bearer(p.token),
    });
    expect(list.json<{ bookings: unknown[] }>().bookings[0]).toMatchObject({
      status: 'CONFIRMED',
      depositPaidETB: 50,
    });
  });

  test('asking for the checkout again gives the same one', async () => {
    const { booking, token } = await held();
    const a = (await pay(token, booking.id)).json<{ checkoutUrl: string }>();
    const b = (await pay(token, booking.id)).json<{ checkoutUrl: string; amountETB: number }>();
    expect(b.checkoutUrl).toBe(a.checkoutUrl);
    expect(b.amountETB).toBe(50);
    expect(await t.db.select().from(payments)).toHaveLength(1);
  });

  test('the app’s check confirms a payment even if no webhook ever comes', async () => {
    const { booking, token } = await held();
    const checkout = (await pay(token, booking.id)).json<{ checkoutUrl: string }>();
    mock.settle(referenceOf(checkout.checkoutUrl), 'SUCCEEDED');
    const res = await t.app.inject({
      method: 'POST',
      url: `/me/bookings/${booking.id}/payment/check`,
      headers: bearer(token),
    });
    expect(res.json()).toMatchObject({ status: 'confirmed', deposit: { paid: true } });
  });

  test('the job confirms a payment nobody came back from', async () => {
    const { booking, token } = await held();
    const checkout = (await pay(token, booking.id)).json<{ checkoutUrl: string }>();
    mock.settle(referenceOf(checkout.checkoutUrl), 'SUCCEEDED');
    await runChecks();
    expect((await bookingRow(booking.id))?.status).toBe('CONFIRMED');
  });

  test('confirming twice at the same moment confirms once', async () => {
    const { booking, token, p } = await held();
    const checkout = (await pay(token, booking.id)).json<{ checkoutUrl: string }>();
    mock.settle(referenceOf(checkout.checkoutUrl), 'SUCCEEDED');
    const service = new PaymentService({ ...jobDeps(), now: t.clock.now }, quiet);
    const [payment] = await t.db.select().from(payments);
    if (!payment) throw new Error('no payment');
    const result = await mock.verify(payment);
    await Promise.all([service.settle(payment.id, result), service.settle(payment.id, result)]);
    expect(await noteTypes(p.owner.id)).toEqual(['BOOKING_REQUESTED']);
  });

  test('a different amount from the company never confirms', async () => {
    const { booking, token } = await held();
    await pay(token, booking.id);
    const service = new PaymentService({ ...jobDeps(), now: t.clock.now }, quiet);
    const [payment] = await t.db.select().from(payments);
    if (!payment) throw new Error('no payment');
    await service.settle(payment.id, {
      status: 'SUCCEEDED',
      amountSantim: ETB(5),
      feeSantim: 0,
      gatewayReference: null,
    });
    expect((await bookingRow(booking.id))?.status).toBe('AWAITING_PAYMENT');
  });

  test('a failed payment leaves the time held so another way can be tried', async () => {
    const { booking, token } = await held();
    const checkout = (await pay(token, booking.id)).json<{ checkoutUrl: string }>();
    const res = await t.app.inject({
      method: 'POST',
      url: `/payments/mock/${referenceOf(checkout.checkoutUrl)}/fail`,
    });
    const back = await t.app.inject({ method: 'GET', url: String(res.headers.location) });
    expect(back.body).toContain('Payment not finished');
    expect((await bookingRow(booking.id))?.status).toBe('AWAITING_PAYMENT');
    const again = await pay(token, booking.id);
    expect(again.statusCode).toBe(200);
    expect(await t.db.select().from(payments)).toHaveLength(2);
  });

  test('a company that is down gives a clear error, and the next try works', async () => {
    const { booking, token } = await held();
    const original = mock.createCheckout.bind(mock);
    mock.createCheckout = () => Promise.reject(new GatewayError('timeout', true));
    const res = await pay(token, booking.id);
    mock.createCheckout = original;
    expect(res.statusCode).toBe(502);
    expect(res.json()).toMatchObject({ code: 'PAYMENT_UNAVAILABLE' });
    expect((await pay(token, booking.id)).statusCode).toBe(200);
    expect(await t.db.select().from(payments)).toHaveLength(1);
  });

  test('someone else’s booking can’t be paid, and an unknown method is refused', async () => {
    const { booking, token } = await held();
    const other = await tokenFor(t, await createUser(t, { role: 'CUSTOMER' }));
    expect((await pay(other, booking.id)).statusCode).toBe(404);
    expect((await pay(token, booking.id, 'chapa')).statusCode).toBe(400);
  });
});

describe('not paying in time', () => {
  test('after 15 minutes the time is released', async () => {
    const { booking, token, p, start } = await held();
    await pay(token, booking.id);
    later(16 * MINUTE);
    await runChecks();
    expect(await releaseUnpaid({ db: t.db }, t.clock.now())).toBe(1);
    expect((await bookingRow(booking.id))?.status).toBe('EXPIRED');
    expect((await pay(token, booking.id)).statusCode).toBe(409);
    const other = await tokenFor(t, await createUser(t, { role: 'CUSTOMER' }));
    const res = await bookSlot(t, other, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: start,
    });
    expect(res.statusCode).toBe(201);
  });

  test('a late payment still confirms when the time is free', async () => {
    const { booking, token } = await held();
    const checkout = (await pay(token, booking.id)).json<{ checkoutUrl: string }>();
    later(16 * MINUTE);
    await releaseUnpaid({ db: t.db }, t.clock.now());
    mock.settle(referenceOf(checkout.checkoutUrl), 'SUCCEEDED');
    await runChecks();
    expect((await bookingRow(booking.id))?.status).toBe('CONFIRMED');
    expect(await refundRows()).toEqual([]);
  });

  test('a late payment for a time someone else took is refunded in full', async () => {
    const { booking, token, customer, p, start } = await held();
    const checkout = (await pay(token, booking.id)).json<{ checkoutUrl: string }>();
    later(16 * MINUTE);
    await releaseUnpaid({ db: t.db }, t.clock.now());
    const other = await tokenFor(t, await createUser(t, { role: 'CUSTOMER' }));
    await bookSlot(t, other, {
      providerId: p.business.id,
      serviceId: p.haircutId,
      scheduledAt: start,
    });

    mock.settle(referenceOf(checkout.checkoutUrl), 'SUCCEEDED');
    await runChecks();
    expect((await bookingRow(booking.id))?.status).toBe('EXPIRED');
    expect(await refundRows()).toMatchObject([{ amountSantim: ETB(50), reason: 'LATE_PAYMENT' }]);
    expect(await noteTypes(customer.id)).toContain('PAYMENT_REFUNDED');

    expect(await runRefunds()).toBe(1);
    expect(mock.refunds).toMatchObject([{ amountSantim: ETB(50) }]);
    expect(await refundRows()).toMatchObject([{ status: 'SUCCEEDED' }]);
  });

  test('cancelling before paying tells nobody, and a payment that still lands is refunded', async () => {
    const { booking, token, p } = await held();
    const checkout = (await pay(token, booking.id)).json<{ checkoutUrl: string }>();
    expect((await changeMine(token, booking.id, { status: 'CANCELLED' })).statusCode).toBe(200);
    expect(await noteTypes(p.owner.id)).toEqual([]);
    mock.settle(referenceOf(checkout.checkoutUrl), 'SUCCEEDED');
    await runChecks();
    expect(await refundRows()).toMatchObject([{ reason: 'LATE_PAYMENT' }]);
  });
});

describe('after paying', () => {
  test('cancelling before the window: the deposit comes back, less the company’s fee', async () => {
    const { booking, token, p } = await paid();
    const res = await changeMine(token, booking.id, { status: 'CANCELLED' });
    expect(res.json()).toMatchObject({
      status: 'cancelled',
      deposit: { paid: false, refund: { amountETB: 48.5, status: 'pending' } },
    });
    expect(await refundRows()).toMatchObject([
      { amountSantim: ETB(50) - 150, reason: 'CUSTOMER_CANCELLED_EARLY' },
    ]);
    const [note] = await t.db
      .select()
      .from(notifications)
      .where(
        and(eq(notifications.userId, p.owner.id), eq(notifications.type, 'BOOKING_CANCELLED')),
      );
    expect(note?.body).toContain('Their deposit goes back to them.');
  });

  test('cancelling inside the window keeps the deposit for the business', async () => {
    const { booking, token, p } = await paid();
    later(30 * 3_600_000); // Thu 18:00 Addis: 16 hours before
    const res = await changeMine(token, booking.id, { status: 'CANCELLED' });
    expect(res.json()).toMatchObject({ deposit: { paid: true, refund: null } });
    expect(await refundRows()).toEqual([]);
    const [note] = await t.db
      .select()
      .from(notifications)
      .where(
        and(eq(notifications.userId, p.owner.id), eq(notifications.type, 'BOOKING_CANCELLED')),
      );
    expect(note?.body).toContain('You keep the ETB 50 deposit.');
  });

  test('a paid booking can be moved once, before the window, and stays confirmed', async () => {
    const { booking, token } = await paid();
    const first = await changeMine(token, booking.id, { scheduledAt: addisTime(11, '10:00') });
    expect(first.json()).toMatchObject({ status: 'confirmed', deposit: { canMove: false } });
    const second = await changeMine(token, booking.id, { scheduledAt: addisTime(11, '11:00') });
    expect(second.statusCode).toBe(409);
    expect(second.json()).toMatchObject({ code: 'MOVE_NOT_ALLOWED' });
  });

  test('a paid booking can’t be moved inside the window', async () => {
    const { booking, token } = await paid();
    later(30 * 3_600_000);
    const res = await changeMine(token, booking.id, { scheduledAt: addisTime(11, '10:00') });
    expect(res.json()).toMatchObject({ code: 'MOVE_NOT_ALLOWED' });
  });

  test('a held booking can’t be moved: pay or cancel first', async () => {
    const { booking, token } = await held();
    const res = await changeMine(token, booking.id, { scheduledAt: addisTime(11, '10:00') });
    expect(res.json()).toMatchObject({ code: 'PAY_FIRST' });
  });

  test('the business cancelling returns the whole deposit', async () => {
    const { booking, p, customer } = await paid();
    expect((await providerSet(p.token, booking.id, 'CANCELLED')).statusCode).toBe(200);
    expect(await refundRows()).toMatchObject([
      { amountSantim: ETB(50), reason: 'BUSINESS_CANCELLED' },
    ]);
    const [note] = await t.db
      .select()
      .from(notifications)
      .where(
        and(eq(notifications.userId, customer.id), eq(notifications.type, 'BOOKING_CANCELLED')),
      );
    expect(note?.body).toContain('Your ETB 50 deposit is on its way back.');
  });

  test('a no-show keeps the deposit and frees nothing to refund', async () => {
    const { booking, p, start } = await paid();
    later(start.getTime() + 15 * MINUTE - t.clock.now().getTime());
    const res = await providerSet(p.token, booking.id, 'NO_SHOW');
    expect(res.json()).toMatchObject({ status: 'NO_SHOW', depositPaidETB: 50 });
    expect(await refundRows()).toEqual([]);
  });

  test('a second payment for a paid booking is refunded', async () => {
    const { booking, customer } = await paid();
    const [first] = await t.db.select().from(payments);
    if (!first) throw new Error('no payment');
    const [second] = await t.db
      .insert(payments)
      .values({
        bookingId: booking.id,
        gateway: 'MOCK',
        merchantReference: 'PSECONDTRY0000000001',
        amountSantim: first.amountSantim,
        platformFeeSantim: first.platformFeeSantim,
        checkoutUrl: 'http://bookethio.test/payments/mock/PSECONDTRY0000000001',
      })
      .returning();
    if (!second) throw new Error('no second payment');
    later(MINUTE);
    const service = new PaymentService({ ...jobDeps(), now: t.clock.now }, quiet);
    await service.settle(second.id, {
      status: 'SUCCEEDED',
      amountSantim: second.amountSantim,
      feeSantim: 0,
      gatewayReference: null,
    });
    expect(await refundRows()).toMatchObject([{ paymentId: second.id, reason: 'DUPLICATE' }]);
    expect(await noteTypes(customer.id)).toContain('PAYMENT_REFUNDED');
    expect((await bookingRow(booking.id))?.status).toBe('CONFIRMED');
  });
});

describe('sending refunds', () => {
  test('a failed try is retried later with the same key, then given up for a person to look at', async () => {
    const { booking, p } = await paid();
    await providerSet(p.token, booking.id, 'CANCELLED');
    mock.failRefunds = new GatewayError('down', true);
    for (let i = 0; i < MAX_REFUND_ATTEMPTS; i++) {
      await runRefunds();
      later(120 * MINUTE);
    }
    const [refund] = await refundRows();
    expect(refund).toMatchObject({
      status: 'FAILED',
      attempts: MAX_REFUND_ATTEMPTS,
      lastError: 'down',
    });
  });

  test('waits between tries', async () => {
    const { booking, p } = await paid();
    await providerSet(p.token, booking.id, 'CANCELLED');
    mock.failRefunds = new GatewayError('down', true);
    await runRefunds();
    await runRefunds();
    expect((await refundRows())[0]).toMatchObject({ attempts: 1, status: 'PENDING' });
    mock.failRefunds = null;
    later(MINUTE);
    await runRefunds();
    expect((await refundRows())[0]).toMatchObject({ attempts: 2, status: 'SUCCEEDED' });
    const [refund] = await refundRows();
    expect(mock.refunds.map((r) => r.idempotencyKey)).toEqual([refund?.id]);
  });
});

describe('the mock checkout page', () => {
  test('shows the amount, and is not found for an unknown reference', async () => {
    const { booking, token } = await held();
    const checkout = (await pay(token, booking.id)).json<{ checkoutUrl: string }>();
    const page = await t.app.inject({
      method: 'GET',
      url: `/payments/mock/${referenceOf(checkout.checkoutUrl)}`,
    });
    expect(page.body).toContain('ETB 50');
    expect((await t.app.inject({ method: 'GET', url: '/payments/mock/NOPE' })).statusCode).toBe(
      404,
    );
  });

  test('lists the ways to pay', async () => {
    const res = await t.app.inject({ method: 'GET', url: '/payments/methods' });
    expect(res.json()).toEqual({ methods: ['mock'] });
  });
});
