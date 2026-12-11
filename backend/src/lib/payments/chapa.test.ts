import { beforeEach, describe, expect, test } from 'vitest';
import { chapaSign, FakeChapa } from '../../../test/helpers/chapa.js';
import { ChapaGateway, chapaReferenceOf, chapaSignatureValid } from './chapa.js';
import { GatewayError } from './gateway.js';

const KEY = 'CHAPA_TEST_xxxxxxxx'; // fake
let fake: FakeChapa;
let chapa: ChapaGateway;
beforeEach(() => {
  fake = new FakeChapa();
  chapa = new ChapaGateway({ secretKey: KEY, fetch: fake.fetch });
});

const checkoutInput = {
  merchantReference: 'PABCDEFGHJKLMNPQRST',
  amountSantim: 5000,
  idempotencyKey: 'key-1',
  customer: { name: 'Sara Bekele Tesfaye', phone: '+251911000000' },
  title: 'Abel Barber Shop',
  description: 'Deposit for Haircut on Thu 10 Dec, 10:00 <b>',
  returnUrl: 'https://api.bota.test/payments/return?ref=PABCDEFGHJKLMNPQRST',
  callbackUrl: 'https://api.bota.test/payments/webhooks/chapa',
};

const errorWith = async (p: Promise<unknown>) => {
  const err = await p.then(
    () => null,
    (e: unknown) => e,
  );
  expect(err).toBeInstanceOf(GatewayError);
  return err as GatewayError;
};
const respond = (status: number, body: unknown) =>
  new Response(typeof body === 'string' ? body : JSON.stringify(body), { status });

describe('checkout', () => {
  test('sends cents, our reference, the idempotency key and the business split', async () => {
    const checkout = await chapa.createCheckout({
      ...checkoutInput,
      split: { subaccountReference: 'SUB_1', amountSantim: 4500 },
    });
    const req = fake.last('/v2/payments/hosted');
    expect(req?.method).toBe('POST');
    expect(req?.headers.authorization).toBe(`Bearer ${KEY}`);
    expect(req?.headers['idempotency-key']).toBe('key-1');
    expect(req?.body).toMatchObject({
      amount: 5000,
      currency: 'ETB',
      merchant_reference: 'PABCDEFGHJKLMNPQRST',
      customer: { first_name: 'Sara', last_name: 'Bekele Tesfaye' },
      return_url: checkoutInput.returnUrl,
      callback_url: checkoutInput.callbackUrl,
      subaccounts: [{ subaccount_reference: 'SUB_1', split_type: 'flat', split_value: 4500 }],
    });
    // Symbols are taken out of the text shown on Chapa's page.
    expect(req?.body?.customization).toEqual({
      title: 'Abel Barber Shop',
      description: 'Deposit for Haircut on Thu 10 Dec, 10 00 b',
    });
    // The phone is not sent: its format for v2 is not documented.
    expect(JSON.stringify(req?.body)).not.toContain('phone');
    expect(checkout.checkoutUrl).toMatch(/^https:\/\/checkout\.chapa\.global\/CH/);
    expect(checkout.gatewayReference).toBe(chapaReferenceOf(checkout.checkoutUrl));
    expect(checkout.expiresAt?.toISOString()).toBe('2026-12-09T09:00:00.000Z');
  });

  test('no split and no name: neither is sent', async () => {
    await chapa.createCheckout({ ...checkoutInput, customer: { name: null, phone: '+2519' } });
    const body = fake.last('/v2/payments/hosted')?.body ?? {};
    expect(body).not.toHaveProperty('subaccounts');
    expect(body).not.toHaveProperty('customer');
  });

  test('a retry with the same key gets the same checkout', async () => {
    const a = await chapa.createCheckout(checkoutInput);
    const b = await chapa.createCheckout(checkoutInput);
    expect(b.checkoutUrl).toBe(a.checkoutUrl);
  });

  test('outages may be retried; refusals may not', async () => {
    fake.next.push('network');
    expect((await errorWith(chapa.createCheckout(checkoutInput))).retryable).toBe(true);
    fake.next.push(respond(503, '<html>down</html>'));
    expect((await errorWith(chapa.createCheckout(checkoutInput))).retryable).toBe(true);
    fake.next.push(respond(429, { status: 'error', message: 'slow down', error: { code: 'X' } }));
    expect((await errorWith(chapa.createCheckout(checkoutInput))).retryable).toBe(true);
    fake.next.push(
      respond(409, {
        status: 'error',
        message: 'Merchant reference has been used before',
        error: { code: 'INVALID_STATE' },
      }),
    );
    const refused = await errorWith(chapa.createCheckout(checkoutInput));
    expect(refused.retryable).toBe(false);
    expect(refused.message).toContain('INVALID_STATE');
    // A key never ends up in an error message.
    expect(refused.message).not.toContain(KEY);
  });

  test('a wrong key is refused, not retried', async () => {
    const bad = new ChapaGateway({ secretKey: 'nope', fetch: fake.fetch });
    expect((await errorWith(bad.createCheckout(checkoutInput))).retryable).toBe(false);
  });

  test('an answer without a checkout address is not trusted', async () => {
    fake.next.push(respond(200, { status: 'success', data: { checkout_url: 'not a url' } }));
    expect((await errorWith(chapa.createCheckout(checkoutInput))).retryable).toBe(false);
  });
});

describe('verify', () => {
  const ours = { merchantReference: checkoutInput.merchantReference, gatewayReference: null };

  test('asks by our reference and reads cents and the fee', async () => {
    await chapa.createCheckout(checkoutInput);
    fake.set(ours.merchantReference, 'SUCCESS');
    const result = await chapa.verify(ours);
    expect(fake.last('/v2/payments/')?.path).toBe(`/v2/payments/${ours.merchantReference}/verify`);
    // What the customer paid: the deposit plus Chapa's fee on top.
    expect(result).toEqual({
      status: 'SUCCEEDED',
      amountSantim: 5150,
      feeSantim: 150,
      gatewayReference: 'CH0000000001',
    });
  });

  test.each([
    ['PENDING', 'PENDING'],
    ['INCOMPLETE', 'PENDING'],
    ['AUTH_NEEDED', 'PENDING'],
    ['SOMETHING_NEW', 'PENDING'],
    ['FAILED', 'FAILED'],
    ['CANCELLED', 'FAILED'],
    ['BLOCKED', 'FAILED'],
  ])('Chapa %s is %s', async (chapaStatus, ours_) => {
    await chapa.createCheckout(checkoutInput);
    fake.set(ours.merchantReference, chapaStatus);
    expect((await chapa.verify(ours)).status).toBe(ours_);
  });

  test('a payment Chapa does not know yet is still pending', async () => {
    expect(await chapa.verify(ours)).toEqual({ status: 'PENDING' });
  });

  test('an answer about another payment is refused', async () => {
    fake.next.push(
      respond(200, {
        status: 'success',
        data: { merchant_reference: 'POTHER', amount: 5000, currency: 'ETB', status: 'SUCCESS' },
      }),
    );
    expect((await errorWith(chapa.verify(ours))).retryable).toBe(false);
  });

  test('money in another currency is not a deposit', async () => {
    fake.next.push(
      respond(200, {
        status: 'success',
        data: { amount: 5000, currency: 'USD', status: 'SUCCESS' },
      }),
    );
    await errorWith(chapa.verify(ours));
  });

  test('amounts as strings are read as cents too', async () => {
    fake.next.push(
      respond(200, {
        status: 'success',
        data: { amount: '5000', service_fee: '150', currency: 'ETB', status: 'SUCCESS' },
      }),
    );
    expect(await chapa.verify(ours)).toMatchObject({ amountSantim: 5000, feeSantim: 150 });
  });
});

describe('refunds', () => {
  test('refunds by Chapa reference with the key, in cents; checked later', async () => {
    await chapa.createCheckout(checkoutInput);
    const result = await chapa.refund({
      idempotencyKey: 'refund-1',
      refundReference: 'R123',
      payment: {
        merchantReference: checkoutInput.merchantReference,
        gatewayReference: 'CH0000000001',
      },
      amountSantim: 4850,
      reason: 'CUSTOMER_CANCELLED_EARLY',
    });
    const req = fake.last('/v2/refunds');
    expect(req?.headers['idempotency-key']).toBe('refund-1');
    expect(req?.body).toEqual({
      payment_reference: 'CH0000000001',
      amount: 4850,
      reason: 'CUSTOMER_CANCELLED_EARLY',
      merchant_reference: 'R123',
    });
    expect(result.status).toBe('PENDING');
    const ref = result.gatewayReference ?? '';
    fake.setRefund(ref, 'SUCCESS');
    expect(await chapa.verifyRefund(ref)).toEqual({ status: 'SUCCEEDED', gatewayReference: ref });
  });
});

describe('payout accounts', () => {
  test('lists active banks, sorted, and keeps the list for an hour', async () => {
    const banks = await chapa.listBanks(0);
    expect(banks.map((b) => b.slug)).toEqual(['cbe', 'telebirr']);
    await chapa.listBanks(59 * 60_000);
    expect(fake.requests).toHaveLength(1);
    await chapa.listBanks(61 * 60_000);
    expect(fake.requests).toHaveLength(2);
  });

  test('registers an account as a subaccount', async () => {
    const ref = await chapa.createSubaccount({
      businessName: 'Abel Barber Shop',
      bankSlug: 'telebirr',
      bankName: 'Telebirr',
      accountNumber: '251911000000',
      accountName: 'Abel Tesfaye',
      defaultPercent: 90,
    });
    expect(ref).toMatch(/^SUB_/);
    expect(fake.last('/v2/subaccounts')?.body).toEqual({
      subaccount_name: 'Abel Barber Shop',
      account: {
        account_number: '251911000000',
        account_name: 'Abel Tesfaye',
        bank_slug: 'telebirr',
        bank_name: 'Telebirr',
      },
      currency: 'ETB',
      split_type: 'percentage',
      split_value: 90,
    });
  });
});

describe('webhook signature', () => {
  const body = Buffer.from('{"event":"payment.success"}');

  test('matches the HMAC of the raw body', () => {
    expect(chapaSignatureValid(body, chapaSign(body.toString(), 's3cret'), 's3cret')).toBe(true);
    expect(
      chapaSignatureValid(body, chapaSign(body.toString(), 's3cret').toUpperCase(), 's3cret'),
    ).toBe(true);
  });

  test('anything else is refused', () => {
    expect(chapaSignatureValid(body, chapaSign(body.toString(), 'other'), 's3cret')).toBe(false);
    expect(chapaSignatureValid(body, undefined, 's3cret')).toBe(false);
    expect(chapaSignatureValid(body, 'abc', 's3cret')).toBe(false);
    expect(
      chapaSignatureValid(
        Buffer.from('{"event":"payment.success" }'),
        chapaSign(body.toString(), 's3cret'),
        's3cret',
      ),
    ).toBe(false);
  });
});

test('mode follows the key', () => {
  expect(chapa.mode).toBe('test');
  expect(new ChapaGateway({ secretKey: 'CHAPA_LIVE_x' }).mode).toBe('live');
});
