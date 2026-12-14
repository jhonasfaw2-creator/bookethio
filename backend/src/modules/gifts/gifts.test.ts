import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { businesses, notifications, payments } from '../../db/schema.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';
import type { PaymentGateways } from '../../lib/payments/gateway.js';
import { MockGateway } from '../../lib/payments/mock-gateway.js';

let t: TestApp;
let mock: MockGateway;
beforeAll(async () => {
  mock = new MockGateway('http://bookethio.test');
  const gateways: PaymentGateways = new Map([['MOCK', mock]]);
  t = await buildTestApp({ payments: gateways });
});
afterAll(async () => {
  await t.close();
});
beforeEach(async () => {
  t.clock.reset();
  await resetDb(t.db);
});

const req = (method: 'GET' | 'POST', url: string, token?: string, payload?: object) =>
  t.app.inject({
    method,
    url,
    headers: token ? bearer(token) : {},
    ...(payload ? { payload } : {}),
  });

async function giftable() {
  const p = await providerWithServices(t);
  await t.db
    .update(businesses)
    .set({ chapaSubaccountRef: 'SUB_1' })
    .where(eq(businesses.id, p.business.id));
  return p;
}

async function buyAndPay(businessId: string, buyerToken: string, phone = '0911223344') {
  const bought = await req('POST', '/gifts', buyerToken, {
    businessId,
    amountETB: 500,
    recipientName: 'Selam',
    recipientPhone: phone,
    message: 'Happy birthday!',
    method: 'mock',
  });
  expect(bought.statusCode).toBe(201);
  const { giftId } = bought.json<{ giftId: string }>();
  const [payment] = await t.db.select().from(payments).where(eq(payments.giftId, giftId));
  mock.settle(payment?.merchantReference ?? '', 'SUCCEEDED');
  const checked = await req('POST', `/gifts/${giftId}/payment/check`, buyerToken);
  return checked.json<{ status: string; code: string; balanceETB: number }>();
}

describe('gifts', () => {
  test('paid gifts become spendable, the recipient is texted, and the business takes it off the bill', async () => {
    const p = await giftable();
    const buyer = await createUser(t, { role: 'CUSTOMER', name: 'Abel' });
    const recipient = await createUser(t, { role: 'CUSTOMER', name: 'Selam' });
    const gift = await buyAndPay(p.business.id, await tokenFor(t, buyer), recipient.phone);
    expect(gift).toMatchObject({ status: 'ACTIVE', balanceETB: 500 });
    expect(gift.code).toMatch(/^[A-HJ-NP-Z2-9]{8}$/);

    const [payment] = await t.db.select().from(payments);
    expect(payment).toMatchObject({ amountSantim: 50_000, platformFeeSantim: 5_000 });
    const received = await t.db
      .select()
      .from(notifications)
      .where(eq(notifications.userId, recipient.id));
    expect(received[0]).toMatchObject({ type: 'GIFT_RECEIVED' });
    const mine = await req('GET', '/me/gifts', await tokenFor(t, recipient));
    expect(mine.json()).toMatchObject({ gifts: [{ direction: 'received', code: gift.code }] });

    const look = await req('GET', `/providers/me/gifts/${gift.code}`, p.token);
    expect(look.json()).toMatchObject({ recipientName: 'Selam', balanceETB: 500 });
    const part = await req('POST', `/providers/me/gifts/${gift.code}/redeem`, p.token, {
      amountETB: 300,
    });
    expect(part.json()).toMatchObject({ balanceETB: 200, status: 'ACTIVE' });
    const tooMuch = await req('POST', `/providers/me/gifts/${gift.code}/redeem`, p.token, {
      amountETB: 300,
    });
    expect(tooMuch.json<{ code: string }>().code).toBe('GIFT_TOO_LITTLE');
    const rest = await req('POST', `/providers/me/gifts/${gift.code}/redeem`, p.token, {
      amountETB: 200,
    });
    expect(rest.json()).toMatchObject({ balanceETB: 0, status: 'USED' });
  });

  test('another business cannot see or use the code, and gifts expire after a year', async () => {
    const p = await giftable();
    const other = await giftable();
    const buyer = await tokenFor(t, await createUser(t, { role: 'CUSTOMER', name: 'Abel' }));
    const gift = await buyAndPay(p.business.id, buyer);
    expect((await req('GET', `/providers/me/gifts/${gift.code}`, other.token)).statusCode).toBe(
      404,
    );
    t.clock.advance(366 * 86_400_000);
    // A year on, the business signs in again.
    const fresh = await tokenFor(t, p.owner);
    const late = await req('POST', `/providers/me/gifts/${gift.code}/redeem`, fresh, {
      amountETB: 100,
    });
    expect(late.json<{ code: string }>().code).toBe('GIFT_NOT_ACTIVE');
  });

  test('no gifts without a payout account, for your own business, or to a bad number', async () => {
    const plain = await providerWithServices(t);
    const buyer = await tokenFor(t, await createUser(t, { role: 'CUSTOMER', name: 'Abel' }));
    const body = (businessId: string, recipientPhone = '0911223344') => ({
      businessId,
      amountETB: 500,
      recipientName: 'Selam',
      recipientPhone,
      method: 'mock',
    });
    expect(
      (await req('POST', '/gifts', buyer, body(plain.business.id))).json<{ code: string }>().code,
    ).toBe('GIFTS_UNAVAILABLE');
    const p = await giftable();
    expect(
      (await req('POST', '/gifts', p.token, body(p.business.id))).json<{ code: string }>().code,
    ).toBe('OWN_BUSINESS');
    expect(
      (await req('POST', '/gifts', buyer, body(p.business.id, '12345'))).json<{ code: string }>()
        .code,
    ).toBe('BAD_PHONE');
  });
});
