import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { adminAuditLog, bookings, notifications, refunds } from '../../db/schema.js';
import { adminUser } from '../../../test/helpers/admin.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { addisTime, bookSlot, providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';
import { GatewayError, type PaymentGateways } from '../../lib/payments/gateway.js';
import { MockGateway } from '../../lib/payments/mock-gateway.js';
import { sendRefunds } from '../payments/service.js';

const MINUTE = 60_000;
const HOUR = 60 * MINUTE;
const quiet = { error: () => undefined };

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

const runRefunds = () => sendRefunds({ db: t.db, payments: gateways, log: quiet }, t.clock.now());
const START = addisTime(10, '10:00');
/** From the test clock's start to this many minutes after the booking starts. */
const toStartPlus = (mins: number) => {
  t.clock.advance(START.getTime() - t.clock.now().getTime() + mins * MINUTE);
};

/** A customer pays the ETB 50 deposit of a ETB 150 haircut on Thu Dec 10 10:00 Addis. */
async function paidBooking(p?: Awaited<ReturnType<typeof providerWithServices>>, start = START) {
  const provider = p ?? (await providerWithServices(t));
  const customer = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
  const token = await tokenFor(t, customer);
  const res = await bookSlot(t, token, {
    providerId: provider.business.id,
    serviceId: provider.haircutId,
    scheduledAt: start,
  });
  expect(res.statusCode).toBe(201);
  const booking = res.json<{ id: string }>();
  const pay = await t.app.inject({
    method: 'POST',
    url: `/me/bookings/${booking.id}/pay`,
    headers: bearer(token),
    payload: { method: 'mock' },
  });
  const ref = pay.json<{ checkoutUrl: string }>().checkoutUrl.split('/').pop() ?? '';
  const done = await t.app.inject({ method: 'POST', url: `/payments/mock/${ref}/pay` });
  await t.app.inject({ method: 'GET', url: String(done.headers.location) });
  return { p: provider, customer, token, booking };
}

const providerSet = (token: string, id: string, status: string) =>
  t.app.inject({
    method: 'PATCH',
    url: `/providers/me/bookings/${id}`,
    headers: bearer(token),
    payload: { status },
  });
const dispute = (token: string, id: string, reason = 'I was there at 10, they were closed') =>
  t.app.inject({
    method: 'POST',
    url: `/me/bookings/${id}/dispute`,
    headers: bearer(token),
    payload: { reason },
  });
const noteTypes = async (userId: string) =>
  (await t.db.select().from(notifications).where(eq(notifications.userId, userId))).map(
    (n) => n.type,
  );
const get = (url: string, headers: Record<string, string>) =>
  t.app.inject({ method: 'GET', url, headers });
const post = (url: string, headers: Record<string, string>, payload?: object) =>
  t.app.inject({ method: 'POST', url, headers, ...(payload ? { payload } : {}) });

/** A paid booking the business marked a no-show 16 minutes after the start. */
async function noShow() {
  const scene = await paidBooking();
  toStartPlus(16);
  const res = await providerSet(scene.p.token, scene.booking.id, 'NO_SHOW');
  expect(res.statusCode).toBe(200);
  return scene;
}

describe('no-show disputes (customer)', () => {
  test('a paid no-show tells the customer, who may dispute it once', async () => {
    const { customer, token, booking, p } = await noShow();
    expect(await noteTypes(customer.id)).toContain('BOOKING_NO_SHOW');
    const [row] = await t.db.select().from(bookings).where(eq(bookings.id, booking.id));
    expect(row?.noShowAt?.toISOString()).toBe(t.clock.now().toISOString());

    const res = await dispute(token, booking.id);
    expect(res.statusCode).toBe(200);
    expect(res.json()).toMatchObject({
      status: 'cancelled',
      deposit: { paid: true, noShow: { canDispute: false, dispute: 'open' } },
    });
    expect(await noteTypes(p.owner.id)).toContain('NO_SHOW_DISPUTED');

    const again = await dispute(token, booking.id);
    expect(again.statusCode).toBe(409);
    expect(again.json()).toMatchObject({ code: 'DISPUTE_EXISTS' });
  });

  test('the list shows the dispute window; it closes after a day', async () => {
    const { token, booking } = await noShow();
    const list = await get('/me/bookings', bearer(token));
    const mine = list.json<{ bookings: { deposit: { noShow: unknown } }[] }>().bookings[0];
    expect(mine?.deposit.noShow).toEqual({
      disputeBy: new Date(t.clock.now().getTime() + 24 * HOUR).toISOString(),
      canDispute: true,
      dispute: null,
    });

    t.clock.advance(24 * HOUR);
    const late = await dispute(token, booking.id);
    expect(late.statusCode).toBe(409);
    expect(late.json()).toMatchObject({ code: 'DISPUTE_NOT_ALLOWED' });
  });

  test('only a no-show can be disputed, and only by its customer', async () => {
    const { token, booking, p } = await paidBooking();
    expect((await dispute(token, booking.id)).statusCode).toBe(409);

    toStartPlus(16);
    expect((await providerSet(p.token, booking.id, 'NO_SHOW')).statusCode).toBe(200);
    const other = await tokenFor(t, await createUser(t, { role: 'CUSTOMER', name: 'Abel' }));
    expect((await dispute(other, booking.id)).statusCode).toBe(404);
  });

  test('a reason is required, 500 characters at most', async () => {
    const { token, booking } = await noShow();
    expect((await dispute(token, booking.id, '  ')).statusCode).toBe(400);
    expect((await dispute(token, booking.id, 'x'.repeat(501))).statusCode).toBe(400);
  });
});

describe('admin: disputes', () => {
  test('refunding returns everything paid and tells both sides', async () => {
    const { customer, token, booking, p } = await noShow();
    await dispute(token, booking.id);
    const admin = await adminUser(t);

    const open = await get('/admin/disputes', admin.headers);
    expect(open.statusCode).toBe(200);
    const [item] = open.json<{ disputes: { id: string }[] }>().disputes;
    expect(item).toMatchObject({
      bookingId: booking.id,
      depositETB: 50,
      status: 'OPEN',
      reason: 'I was there at 10, they were closed',
      customerName: 'Sara',
    });

    const decided = await post(`/admin/disputes/${item?.id ?? ''}/decide`, admin.headers, {
      refund: true,
      note: 'The shop was closed that morning.',
    });
    expect(decided.statusCode).toBe(200);
    expect(decided.json()).toMatchObject({ status: 'REFUNDED', decidedAt: expect.any(String) });

    const [refund] = await t.db.select().from(refunds);
    expect(refund).toMatchObject({ reason: 'NO_SHOW_DISPUTE', amountSantim: 5000 });
    expect(await noteTypes(customer.id)).toContain('DISPUTE_DECIDED');
    expect(await noteTypes(p.owner.id)).toContain('DISPUTE_DECIDED');
    const [audit] = await t.db.select().from(adminAuditLog);
    expect(audit).toMatchObject({ action: 'DISPUTE_DECIDED', entityType: 'DISPUTE' });

    const view = (await get('/me/bookings', bearer(token))).json<{
      bookings: { deposit: object }[];
    }>().bookings[0];
    expect(view?.deposit).toMatchObject({
      paid: false,
      refund: { amountETB: 50, status: 'pending' },
      noShow: { canDispute: false, dispute: 'refunded' },
    });

    const twice = await post(`/admin/disputes/${item?.id ?? ''}/decide`, admin.headers, {
      refund: false,
      note: 'Changed my mind',
    });
    expect(twice.statusCode).toBe(409);
    expect(twice.json()).toMatchObject({ code: 'DISPUTE_DECIDED' });
  });

  test('rejecting keeps the deposit with the business', async () => {
    const { token, booking } = await noShow();
    await dispute(token, booking.id);
    const admin = await adminUser(t);
    const [item] = (await get('/admin/disputes', admin.headers)).json<{
      disputes: { id: string }[];
    }>().disputes;
    const res = await post(`/admin/disputes/${item?.id ?? ''}/decide`, admin.headers, {
      refund: false,
      note: 'The business sent a photo of the empty chair.',
    });
    expect(res.json()).toMatchObject({ status: 'REJECTED' });
    expect(await t.db.select().from(refunds)).toHaveLength(0);
    const owed = (await get('/admin/payouts/owed', admin.headers)).json<{
      businesses: { owedETB: number }[];
    }>();
    expect(owed.businesses[0]?.owedETB).toBe(43.5);
  });

  test('only admins', async () => {
    const { token } = await noShow();
    expect((await get('/admin/disputes', bearer(token))).statusCode).toBe(403);
    expect((await get('/admin/payments', bearer(token))).statusCode).toBe(403);
    expect((await get('/admin/payouts/owed', bearer(token))).statusCode).toBe(403);
  });
});

describe('admin: refunds', () => {
  /** A business cancel whose refund the payment company refuses. */
  async function failedRefund() {
    const scene = await paidBooking();
    expect((await providerSet(scene.p.token, scene.booking.id, 'CANCELLED')).statusCode).toBe(200);
    mock.failRefunds = new GatewayError('account closed', false);
    await runRefunds();
    mock.failRefunds = null;
    const [refund] = await t.db.select().from(refunds);
    expect(refund?.status).toBe('FAILED');
    return { ...scene, refundId: refund?.id ?? '' };
  }

  test('a failed refund is listed and can be sent again', async () => {
    const { refundId } = await failedRefund();
    const admin = await adminUser(t);
    const list = await get('/admin/refunds', admin.headers);
    expect(list.json<{ refunds: object[] }>().refunds).toEqual([
      expect.objectContaining({
        id: refundId,
        status: 'FAILED',
        reason: 'BUSINESS_CANCELLED',
        lastError: 'account closed',
        customerName: 'Sara',
      }),
    ]);

    const retried = await post(`/admin/refunds/${refundId}/retry`, admin.headers);
    expect(retried.statusCode).toBe(200);
    expect(retried.json()).toMatchObject({ status: 'PENDING', attempts: 0, lastError: null });
    await runRefunds();
    const [refund] = await t.db.select().from(refunds);
    expect(refund?.status).toBe('SUCCEEDED');
    expect(mock.refunds).toHaveLength(1);
  });

  test('a failed refund can be settled by hand, once', async () => {
    const { refundId } = await failedRefund();
    const admin = await adminUser(t);
    const url = `/admin/refunds/${refundId}/resolve`;
    const res = await post(url, admin.headers, { note: 'Sent by telebirr, ref TX123' });
    expect(res.statusCode).toBe(200);
    expect(res.json()).toMatchObject({
      status: 'SUCCEEDED',
      resolvedNote: 'Sent by telebirr, ref TX123',
    });
    const [refund] = await t.db.select().from(refunds);
    expect(refund?.resolvedBy).toBe(admin.user.id);
    expect((await post(url, admin.headers, { note: 'again' })).statusCode).toBe(409);
    expect((await post(`/admin/refunds/${refundId}/retry`, admin.headers)).statusCode).toBe(409);
    const actions = (await t.db.select().from(adminAuditLog)).map((a) => a.action);
    expect(actions).toEqual(['REFUND_RESOLVED']);
  });

  test('an unknown refund is not found', async () => {
    const admin = await adminUser(t);
    expect((await post('/admin/refunds/nope/retry', admin.headers)).statusCode).toBe(404);
    expect(
      (await post('/admin/refunds/00000000-0000-4000-8000-000000000000/retry', admin.headers))
        .statusCode,
    ).toBe(404);
  });
});

describe('admin: payments and payouts', () => {
  test('lists payments with their fees and refund', async () => {
    const { booking } = await paidBooking();
    const admin = await adminUser(t);
    const res = await get('/admin/payments', admin.headers);
    expect(res.statusCode).toBe(200);
    expect(res.json<{ payments: object[] }>().payments).toEqual([
      expect.objectContaining({
        bookingId: booking.id,
        gateway: 'MOCK',
        status: 'SUCCEEDED',
        amountETB: 50,
        platformFeeETB: 5,
        splitETB: 0,
        refund: null,
      }),
    ]);
    const none = await get('/admin/payments?status=FAILED', admin.headers);
    expect(none.json<{ payments: object[] }>().payments).toHaveLength(0);
  });

  test('a deposit is held until the visit is done, then owed until paid out', async () => {
    const { p, booking } = await paidBooking();
    const admin = await adminUser(t);
    const owed = async () =>
      (await get('/admin/payouts/owed', admin.headers)).json<{ businesses: object[] }>()
        .businesses[0];

    // ETB 50 less BOTA's 10% (5) and the payment company's 3% (1.50).
    expect(await owed()).toMatchObject({ earnedETB: 0, onHoldETB: 43.5, owedETB: 0 });
    toStartPlus(30);
    expect((await providerSet(p.token, booking.id, 'COMPLETED')).statusCode).toBe(200);
    expect(await owed()).toMatchObject({
      businessId: p.business.id,
      earnedETB: 43.5,
      onHoldETB: 0,
      owedETB: 43.5,
      payoutAccount: null,
    });

    const tooMuch = await post('/admin/payouts', admin.headers, {
      businessId: p.business.id,
      amountETB: 50,
      reference: 'CBE-778',
    });
    expect(tooMuch.statusCode).toBe(400);
    expect(tooMuch.json()).toMatchObject({ code: 'PAYOUT_TOO_MUCH' });

    const sent = await post('/admin/payouts', admin.headers, {
      businessId: p.business.id,
      amountETB: 43.5,
      reference: 'CBE-778',
    });
    expect(sent.statusCode).toBe(201);
    expect(await owed()).toMatchObject({ earnedETB: 43.5, paidOutETB: 43.5, owedETB: 0 });
    expect(await noteTypes(p.owner.id)).toContain('PAYOUT_SENT');
    const [audit] = await t.db.select().from(adminAuditLog);
    expect(audit).toMatchObject({ action: 'PAYOUT_RECORDED', entityId: p.business.id });
  });

  test('a no-show is owed once its dispute day passes undisputed', async () => {
    await noShow();
    const admin = await adminUser(t);
    const owed = async () =>
      (await get('/admin/payouts/owed', admin.headers)).json<{ businesses: object[] }>()
        .businesses[0];
    expect(await owed()).toMatchObject({ owedETB: 0, onHoldETB: 43.5 });
    t.clock.advance(24 * HOUR);
    expect(await owed()).toMatchObject({ owedETB: 43.5, onHoldETB: 0 });
  });
});
