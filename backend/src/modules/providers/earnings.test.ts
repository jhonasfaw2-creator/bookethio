import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { payments, refunds } from '../../db/schema.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { addisTime, insertBooking, providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer } from '../../../test/helpers/users.js';
import { monthSpans, weekSpans } from './earnings.service.js';
import { earningsResponse } from './schemas.js';

let t: TestApp;
beforeAll(async () => {
  t = await buildTestApp();
});
afterAll(async () => {
  await t.close();
});
beforeEach(async () => {
  await resetDb(t.db);
});

let n = 0;
/** A booking with a paid deposit of [amount] santim, BOTA's fee a tenth of it. */
async function paid(
  businessId: string,
  serviceId: string,
  paidAt: Date,
  amount = 10_000,
  status: 'SUCCEEDED' | 'FAILED' = 'SUCCEEDED',
) {
  const booking = await insertBooking(t, { businessId, serviceId, start: paidAt });
  n += 1;
  const [payment] = await t.db
    .insert(payments)
    .values({
      bookingId: booking.id,
      gateway: 'MOCK',
      merchantReference: `EARN${String(n)}`,
      status,
      amountSantim: amount,
      platformFeeSantim: amount / 10,
      paidAt,
    })
    .returning();
  if (!payment) throw new Error('payment insert failed');
  return payment;
}

const get = (token: string, range?: string) =>
  t.app.inject({
    method: 'GET',
    url: `/providers/me/earnings${range ? `?range=${range}` : ''}`,
    headers: bearer(token),
  });

describe('earnings spans', () => {
  test('a week runs Monday to Sunday around today', () => {
    const w = weekSpans('2026-12-08');
    expect(w.map((s) => s.from)).toEqual([
      '2026-12-07',
      '2026-12-08',
      '2026-12-09',
      '2026-12-10',
      '2026-12-11',
      '2026-12-12',
      '2026-12-13',
    ]);
    expect(weekSpans('2026-12-13')[0]?.from).toBe('2026-12-07');
  });

  test('a month ends on its last day', () => {
    expect(monthSpans('2026-12-08').map((s) => s.label)).toEqual(['1–7', '8–14', '15–21', '22–31']);
    expect(monthSpans('2027-02-10').at(-1)).toEqual({
      label: '22–28',
      from: '2027-02-22',
      to: '2027-03-01',
    });
  });
});

describe('GET /providers/me/earnings', () => {
  test('sums the share after the fee by paid day, leaving out refunds', async () => {
    const p = await providerWithServices(t);
    const id = p.business.id;
    await paid(id, p.haircutId, addisTime(7, '10:00')); // Monday: ETB 90
    await paid(id, p.haircutId, addisTime(8, '09:00'), 5_000); // Tuesday: ETB 45
    await paid(id, p.haircutId, addisTime(8, '10:00'), 10_000, 'FAILED'); // never paid
    const refunded = await paid(id, p.haircutId, addisTime(8, '11:00')); // given back
    await t.db
      .insert(refunds)
      .values({ paymentId: refunded.id, amountSantim: 10_000, reason: 'CUSTOMER_CANCELLED_EARLY' });
    await paid(id, p.haircutId, addisTime(2, '10:00')); // last week, this month: ETB 90

    const week = earningsResponse.parse((await get(p.token)).json());
    expect(week.range).toBe('week');
    expect(week.bars.map((b) => b.amountETB)).toEqual([90, 45, 0, 0, 0, 0, 0]);
    expect(week.totalETB).toBe(135);
    expect(week.recent.map((r) => r.shareETB)).toEqual([45, 90]);
    expect(week.recent[0]?.customerName).toBe('Walk-in');

    const month = earningsResponse.parse((await get(p.token, 'month')).json());
    expect(month.bars.map((b) => b.amountETB)).toEqual([180, 45, 0, 0]);
    expect(month.totalETB).toBe(225);
  });

  test("shows only the caller's own business", async () => {
    const mine = await providerWithServices(t);
    const other = await providerWithServices(t);
    await paid(other.business.id, other.haircutId, addisTime(8, '09:00'));
    const res = earningsResponse.parse((await get(mine.token)).json());
    expect(res.totalETB).toBe(0);
    expect(res.recent).toEqual([]);
  });

  test('refuses an unknown range', async () => {
    const p = await providerWithServices(t);
    expect((await get(p.token, 'year')).statusCode).toBe(400);
  });
});
