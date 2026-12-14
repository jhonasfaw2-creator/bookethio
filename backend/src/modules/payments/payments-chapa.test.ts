import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { bookings, businesses, notifications, payments, refunds } from '../../db/schema.js';
import {
  buildTestApp,
  testConfig,
  type TestApp,
  workerDatabaseUrl,
} from '../../../test/helpers/app.js';
import { addisTime, bookSlot, providerWithServices } from '../../../test/helpers/bookings.js';
import { chapaSign, FakeChapa } from '../../../test/helpers/chapa.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';
import { ChapaGateway } from '../../lib/payments/chapa.js';
import type { PaymentGateways } from '../../lib/payments/gateway.js';
import { checkSentRefunds, REFUND_SETTLE_DAYS, sendRefunds } from './service.js';

const KEY = 'CHAPA_TEST_xxxxxxxx'; // fake
const SECRET = 'whsec_test';
const DAY = 86_400_000;
const quiet = { error: () => undefined };

let t: TestApp;
let fake: FakeChapa;
let gateways: PaymentGateways;
const config = {
  ...testConfig,
  databaseUrl: workerDatabaseUrl(),
  payments: {
    ...testConfig.payments,
    publicBaseUrl: 'https://api.bota.test',
    chapa: { secretKey: KEY, webhookSecret: SECRET },
  },
};
beforeAll(async () => {
  fake = new FakeChapa();
  gateways = new Map([['CHAPA', new ChapaGateway({ secretKey: KEY, fetch: fake.fetch })]]);
  t = await buildTestApp({ config, payments: gateways });
});
afterAll(async () => {
  await t.close();
});
beforeEach(async () => {
  t.clock.reset();
  fake.requests.length = 0;
  fake.payments.clear();
  fake.refunds.clear();
  fake.refundStatus = 'PENDING';
  fake.rejectAccounts = false;
  await resetDb(t.db);
});

const jobDeps = () => ({ db: t.db, payments: gateways, log: quiet });

const setPayout = (token: string, payload: object) =>
  t.app.inject({ method: 'PUT', url: '/providers/me/payout', headers: bearer(token), payload });
const telebirrAccount = {
  bankSlug: 'telebirr',
  accountNumber: '2519 1100 0000',
  accountName: 'Abel Tesfaye',
};

/** A customer holds a ETB 150 haircut (deposit ETB 50) and opens Chapa's checkout. */
async function checkout(opts: { payout?: boolean } = {}) {
  const p = await providerWithServices(t);
  if (opts.payout) expect((await setPayout(p.token, telebirrAccount)).statusCode).toBe(200);
  const customer = await createUser(t, { role: 'CUSTOMER', name: 'Sara Bekele' });
  const token = await tokenFor(t, customer);
  const res = await bookSlot(t, token, {
    providerId: p.business.id,
    serviceId: p.haircutId,
    scheduledAt: addisTime(10, '10:00'),
  });
  expect(res.statusCode).toBe(201);
  const booking = res.json<{ id: string }>();
  const pay = await t.app.inject({
    method: 'POST',
    url: `/me/bookings/${booking.id}/pay`,
    headers: bearer(token),
    payload: { method: 'chapa' },
  });
  expect(pay.statusCode).toBe(200);
  const [payment] = await t.db.select().from(payments).where(eq(payments.bookingId, booking.id));
  if (!payment) throw new Error('no payment');
  return { p, customer, token, booking, payment };
}

const webhook = (event: object, signature?: string) => {
  const body = JSON.stringify(event);
  return t.app.inject({
    method: 'POST',
    url: '/payments/webhooks/chapa',
    headers: {
      'content-type': 'application/json',
      'x-chapa-signature': signature ?? chapaSign(body, SECRET),
    },
    payload: body,
  });
};
const successEvent = (merchantReference: string) => ({
  webhook_type: 'payment',
  event: 'payment.success',
  status: 'success',
  mode: 'test',
  amount: '5000',
  merchant_reference: merchantReference,
  chapa_reference: 'CH-anything',
});
const statusOf = async (bookingId: string) =>
  (await t.db.select().from(bookings).where(eq(bookings.id, bookingId)))[0]?.status;

describe('payout account', () => {
  test('a business picks a bank or wallet, and the account is registered with Chapa', async () => {
    const p = await providerWithServices(t);
    const banks = await t.app.inject({ method: 'GET', url: '/payments/banks' });
    expect(banks.json<{ banks: { slug: string }[] }>().banks.map((b) => b.slug)).toEqual([
      'cbe',
      'telebirr',
    ]);

    const before = await t.app.inject({
      method: 'GET',
      url: '/providers/me/payout',
      headers: bearer(p.token),
    });
    expect(before.json()).toEqual({ available: true, ready: false, account: null });

    const res = await setPayout(p.token, telebirrAccount);
    expect(res.statusCode).toBe(200);
    expect(res.json()).toEqual({
      available: true,
      ready: true,
      account: {
        bankSlug: 'telebirr',
        bankName: 'Telebirr',
        accountName: 'Abel Tesfaye',
        accountNumberEnd: '0000',
      },
    });
    expect(fake.last('/v2/subaccounts')?.body).toMatchObject({
      account: { account_number: '251911000000', bank_slug: 'telebirr' },
      split_type: 'percentage',
      split_value: 90,
    });

    // Saving the same account again doesn't register it twice.
    const calls = fake.requests.length;
    expect((await setPayout(p.token, telebirrAccount)).statusCode).toBe(200);
    expect(fake.requests.filter((r) => r.path === '/v2/subaccounts')).toHaveLength(1);
    expect(fake.requests.length).toBe(calls);
  });

  test('unknown banks, refused accounts and bad numbers are refused', async () => {
    const p = await providerWithServices(t);
    const unknown = await setPayout(p.token, { ...telebirrAccount, bankSlug: 'closed' });
    expect(unknown.json<{ code: string }>().code).toBe('UNKNOWN_BANK');

    fake.rejectAccounts = true;
    const refused = await setPayout(p.token, telebirrAccount);
    expect(refused.statusCode).toBe(400);
    expect(refused.json<{ code: string }>().code).toBe('PAYOUT_ACCOUNT_REJECTED');
    expect(refused.json<{ error: string }>().error).toMatch(/isn't a valid .+ account number/);

    const letters = await setPayout(p.token, { ...telebirrAccount, accountNumber: '0911abc' });
    expect(letters.statusCode).toBe(400);

    const [row] = await t.db.select().from(businesses).where(eq(businesses.id, p.business.id));
    expect(row?.chapaSubaccountRef).toBeNull();
  });

  test('only the business itself', async () => {
    const customer = await createUser(t, { role: 'CUSTOMER' });
    const res = await setPayout(await tokenFor(t, customer), telebirrAccount);
    expect(res.statusCode).toBe(403);
  });
});

describe('checkout', () => {
  test("with a payout account, the business's 90% goes to it straight from Chapa", async () => {
    const { payment } = await checkout({ payout: true });
    expect(payment).toMatchObject({
      gateway: 'CHAPA',
      amountSantim: 5000,
      platformFeeSantim: 500,
      splitSantim: 4500,
    });
    expect(payment.gatewayReference).toMatch(/^CH/);
    const body = fake.last('/v2/payments/hosted')?.body;
    expect(body).toMatchObject({
      amount: 5000,
      merchant_reference: payment.merchantReference,
      return_url: `https://api.bota.test/payments/return?ref=${payment.merchantReference}`,
      callback_url: 'https://api.bota.test/payments/webhooks/chapa',
      subaccounts: [{ split_type: 'flat', split_value: 4500 }],
    });
    expect(fake.last('/v2/payments/hosted')?.headers['idempotency-key']).toBe(payment.id);
  });

  test('without one, BOTA receives it all and owes the business its share', async () => {
    const { payment } = await checkout();
    expect(payment.splitSantim).toBe(0);
    expect(fake.last('/v2/payments/hosted')?.body).not.toHaveProperty('subaccounts');
  });

  test('chapa is listed as a way to pay', async () => {
    const res = await t.app.inject({ method: 'GET', url: '/payments/methods' });
    expect(res.json()).toEqual({ methods: ['chapa'] });
  });
});

describe('webhook', () => {
  test('a signed success, checked with Chapa, confirms the booking once', async () => {
    const { booking, payment, p } = await checkout({ payout: true });
    fake.set(payment.merchantReference, 'SUCCESS');
    const first = await webhook(successEvent(payment.merchantReference));
    expect(first.statusCode).toBe(200);
    expect(await statusOf(booking.id)).toBe('CONFIRMED');
    // Chapa may send it again: nothing more happens.
    expect((await webhook(successEvent(payment.merchantReference))).statusCode).toBe(200);
    const toBusiness = await t.db
      .select()
      .from(notifications)
      .where(eq(notifications.userId, p.owner.id));
    expect(toBusiness).toHaveLength(1);
    const [row] = await t.db.select().from(payments).where(eq(payments.id, payment.id));
    // The customer paid Chapa's fee on top, so none of the deposit went to fees.
    expect(row).toMatchObject({ status: 'SUCCEEDED', gatewayFeeSantim: 0 });
  });

  test("when Chapa's fee comes out of the deposit, it is recorded as ours", async () => {
    fake.feeOnTop = false;
    try {
      const { booking, payment } = await checkout();
      fake.set(payment.merchantReference, 'SUCCESS');
      await webhook(successEvent(payment.merchantReference));
      expect(await statusOf(booking.id)).toBe('CONFIRMED');
      const [row] = await t.db.select().from(payments).where(eq(payments.id, payment.id));
      expect(row?.gatewayFeeSantim).toBe(150);
    } finally {
      fake.feeOnTop = true;
    }
  });

  test('any other amount is never confirmed', async () => {
    const { booking, payment } = await checkout();
    fake.set(payment.merchantReference, 'SUCCESS');
    const charged = fake.payments.get(payment.merchantReference);
    if (charged) charged.amount = 4000;
    await webhook(successEvent(payment.merchantReference));
    expect(await statusOf(booking.id)).toBe('AWAITING_PAYMENT');
  });

  test('the body alone proves nothing: Chapa is asked, and still pending means pending', async () => {
    const { booking, payment } = await checkout();
    // Signed and says success, but Chapa's API says the customer hasn't paid.
    expect((await webhook(successEvent(payment.merchantReference))).statusCode).toBe(200);
    expect(await statusOf(booking.id)).toBe('AWAITING_PAYMENT');
  });

  test('a bad or missing signature is refused and changes nothing', async () => {
    const { booking, payment } = await checkout();
    fake.set(payment.merchantReference, 'SUCCESS');
    const bad = await webhook(successEvent(payment.merchantReference), chapaSign('x', SECRET));
    expect(bad.statusCode).toBe(401);
    const none = await t.app.inject({
      method: 'POST',
      url: '/payments/webhooks/chapa',
      headers: { 'content-type': 'application/json' },
      payload: JSON.stringify(successEvent(payment.merchantReference)),
    });
    expect(none.statusCode).toBe(401);
    expect(await statusOf(booking.id)).toBe('AWAITING_PAYMENT');
  });

  test('events from the other mode are ignored', async () => {
    const { booking, payment } = await checkout();
    fake.set(payment.merchantReference, 'SUCCESS');
    await webhook({ ...successEvent(payment.merchantReference), mode: 'live' });
    expect(await statusOf(booking.id)).toBe('AWAITING_PAYMENT');
  });

  test("Chapa's callback address only nudges a check", async () => {
    const { booking, payment } = await checkout();
    fake.set(payment.merchantReference, 'SUCCESS');
    const res = await t.app.inject({
      method: 'GET',
      url: `/payments/webhooks/chapa?trx_ref=${payment.merchantReference}&status=success`,
    });
    expect(res.statusCode).toBe(200);
    expect(await statusOf(booking.id)).toBe('CONFIRMED');
  });

  test('money that arrives after a failure still confirms the booking', async () => {
    const { booking, payment } = await checkout();
    fake.set(payment.merchantReference, 'CANCELLED');
    await webhook({ ...successEvent(payment.merchantReference), event: 'payment.cancelled' });
    const [failed] = await t.db.select().from(payments).where(eq(payments.id, payment.id));
    expect(failed?.status).toBe('FAILED');

    fake.set(payment.merchantReference, 'SUCCESS');
    await webhook(successEvent(payment.merchantReference));
    expect(await statusOf(booking.id)).toBe('CONFIRMED');
  });

  test('the return page works with Chapa too', async () => {
    const { booking, payment } = await checkout();
    fake.set(payment.merchantReference, 'SUCCESS');
    const res = await t.app.inject({
      method: 'GET',
      url: `/payments/return?ref=${payment.merchantReference}`,
    });
    expect(res.body).toContain('Payment received');
    // Someone who booked on the web page has no app: the page shows the code to show.
    const [row] = await t.db
      .select({ reference: bookings.reference })
      .from(bookings)
      .where(eq(bookings.id, booking.id));
    expect(res.body).toContain(`<p class="code">${row?.reference ?? 'missing'}</p>`);
    expect(await statusOf(booking.id)).toBe('CONFIRMED');
  });
});

describe('refunds', () => {
  /** A paid booking the business then cancels: full refund through Chapa. */
  async function refunded() {
    const scene = await checkout({ payout: true });
    fake.set(scene.payment.merchantReference, 'SUCCESS');
    await webhook(successEvent(scene.payment.merchantReference));
    const cancel = await t.app.inject({
      method: 'PATCH',
      url: `/providers/me/bookings/${scene.booking.id}`,
      headers: bearer(scene.p.token),
      payload: { status: 'CANCELLED' },
    });
    expect(cancel.statusCode).toBe(200);
    await sendRefunds(jobDeps(), t.clock.now());
    const [refund] = await t.db.select().from(refunds);
    if (!refund) throw new Error('no refund');
    return { ...scene, refund };
  }

  test("are sent to Chapa by Chapa's reference and wait while Chapa works", async () => {
    const { refund, payment } = await refunded();
    // The business cancelled: the customer gets the fee they paid on top back too.
    expect(refund).toMatchObject({ status: 'PENDING', amountSantim: 5150 });
    expect(refund.sentAt).not.toBeNull();
    expect(refund.gatewayReference).toMatch(/^REF/);
    expect(fake.last('/v2/refunds')?.body).toMatchObject({
      payment_reference: (await t.db.select().from(payments).where(eq(payments.id, payment.id)))[0]
        ?.gatewayReference,
      amount: 5150,
    });

    // Not sent a second time while waiting.
    t.clock.advance(60 * 60_000);
    await sendRefunds(jobDeps(), t.clock.now());
    expect(fake.requests.filter((r) => r.path === '/v2/refunds')).toHaveLength(1);
  });

  test("the customer's own early cancel returns the deposit; the fee stays with Chapa", async () => {
    const scene = await checkout({ payout: true });
    fake.set(scene.payment.merchantReference, 'SUCCESS');
    await webhook(successEvent(scene.payment.merchantReference));
    const cancel = await t.app.inject({
      method: 'PATCH',
      url: `/me/bookings/${scene.booking.id}`,
      headers: bearer(scene.token),
      payload: { status: 'CANCELLED' },
    });
    expect(cancel.statusCode).toBe(200);
    const [refund] = await t.db.select().from(refunds);
    expect(refund?.amountSantim).toBe(5000);
  });

  test('a payment Chapa shows as refunded still counts as paid', async () => {
    const { booking, payment } = await checkout();
    fake.set(payment.merchantReference, 'PARTIALLY_REFUNDED');
    await webhook(successEvent(payment.merchantReference));
    expect(await statusOf(booking.id)).toBe('CONFIRMED');
  });

  test("Chapa's refund webhook finishes it", async () => {
    const { refund, payment } = await refunded();
    fake.setRefund(refund.gatewayReference ?? '', 'SUCCESS');
    await webhook({
      webhook_type: 'refund',
      event: 'payment.fully_refunded',
      mode: 'test',
      merchant_reference: payment.merchantReference,
    });
    const [after] = await t.db.select().from(refunds);
    expect(after?.status).toBe('SUCCEEDED');
  });

  test('or the check job does', async () => {
    const { refund } = await refunded();
    fake.setRefund(refund.gatewayReference ?? '', 'SUCCESS');
    t.clock.advance(60_000);
    expect(await checkSentRefunds(jobDeps(), t.clock.now())).toBe(1);
    const [after] = await t.db.select().from(refunds);
    expect(after?.status).toBe('SUCCEEDED');
  });

  test('a refund Chapa never finishes goes to a person', async () => {
    await refunded();
    t.clock.advance((REFUND_SETTLE_DAYS + 1) * DAY);
    await checkSentRefunds(jobDeps(), t.clock.now());
    const [after] = await t.db.select().from(refunds);
    expect(after?.status).toBe('FAILED');
    expect(after?.lastError).toContain('not finished');
  });
});
