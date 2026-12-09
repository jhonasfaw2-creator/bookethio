import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { bookings, businesses, notifications } from '../../db/schema.js';
import { customerBookingContract } from '../../../test/contract/bookings.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { addisTime, providerWithServices } from '../../../test/helpers/bookings.js';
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

async function customer(name = 'Sara') {
  const user = await createUser(t, { role: 'CUSTOMER', name });
  return { user, token: await tokenFor(t, user) };
}

/** `POST /bookings` with an Idempotency-Key header, as the app sends it. */
const book = (token: string, key: string | undefined, body: Record<string, unknown>) =>
  t.app.inject({
    method: 'POST',
    url: '/bookings',
    headers: { ...bearer(token), ...(key === undefined ? {} : { 'idempotency-key': key }) },
    payload: body,
  });

async function scene() {
  const p = await providerWithServices(t);
  const c = await customer();
  const body = {
    providerId: p.business.id,
    serviceId: p.haircutId,
    scheduledAt: addisTime(9, '10:00').toISOString(),
  };
  return { p, c, body };
}

const bookingRows = () => t.db.select().from(bookings);

describe('POST /bookings with an Idempotency-Key', () => {
  test('a retry gets the same booking back, and nothing is done twice', async () => {
    const { p, c, body } = await scene();
    const first = await book(c.token, 'attempt-1', body);
    const retry = await book(c.token, 'attempt-1', body);

    expect(first.statusCode).toBe(201);
    expect(retry.statusCode).toBe(201);
    expect(first.headers['idempotent-replayed']).toBeUndefined();
    expect(retry.headers['idempotent-replayed']).toBe('true');
    const a = customerBookingContract.parse(first.json());
    const b = customerBookingContract.parse(retry.json());
    expect(b.id).toBe(a.id);
    expect(b.reference).toBe(a.reference);

    expect(await bookingRows()).toHaveLength(1);
    const notes = await t.db
      .select()
      .from(notifications)
      .where(eq(notifications.userId, p.owner.id));
    expect(notes).toHaveLength(1);
  });

  test('a double tap at the same moment gives both taps the one booking', async () => {
    const { c, body } = await scene();
    const [a, b] = await Promise.all([book(c.token, 'tap', body), book(c.token, 'tap', body)]);
    expect([a.statusCode, b.statusCode]).toEqual([201, 201]);
    expect(a.json<{ id: string }>().id).toBe(b.json<{ id: string }>().id);
    expect(await bookingRows()).toHaveLength(1);
  });

  test('a failed attempt is not remembered, so a retry gets a fresh answer', async () => {
    const { p, c, body } = await scene();
    await t.db
      .update(businesses)
      .set({ acceptingBookings: false })
      .where(eq(businesses.id, p.business.id));
    const first = await book(c.token, 'attempt-1', body);
    expect(first.json()).toMatchObject({ code: 'SLOT_UNAVAILABLE' });

    await t.db
      .update(businesses)
      .set({ acceptingBookings: true })
      .where(eq(businesses.id, p.business.id));
    const retry = await book(c.token, 'attempt-1', body);
    expect(retry.statusCode).toBe(201);
    expect(retry.headers['idempotent-replayed']).toBeUndefined();
  });

  test('a key reused for a different booking is refused', async () => {
    const { c, body } = await scene();
    const first = customerBookingContract.parse((await book(c.token, 'k', body)).json());
    const other = await book(c.token, 'k', {
      ...body,
      scheduledAt: addisTime(9, '11:00').toISOString(),
    });
    expect(other.statusCode).toBe(409);
    expect(other.json()).toMatchObject({ code: 'IDEMPOTENCY_KEY_REUSED' });
    const rows = await bookingRows();
    expect(rows).toHaveLength(1);
    expect(rows[0]?.id).toBe(first.id);
  });

  test('two customers using the same key each get their own booking', async () => {
    const { c, body } = await scene();
    const other = await customer('Other');
    const a = await book(c.token, 'same', body);
    const b = await book(other.token, 'same', {
      ...body,
      scheduledAt: addisTime(9, '11:00').toISOString(),
    });
    expect([a.statusCode, b.statusCode]).toEqual([201, 201]);
    expect(await bookingRows()).toHaveLength(2);
  });

  test('a malformed key is a validation error', async () => {
    const { c, body } = await scene();
    for (const key of ['has space', 'x'.repeat(101), '']) {
      const res = await book(c.token, key, body);
      expect(res.statusCode, JSON.stringify(key)).toBe(400);
      expect(res.json()).toMatchObject({
        code: 'VALIDATION_ERROR',
        details: { idempotencyKey: expect.any(String) },
      });
    }
    expect(await bookingRows()).toHaveLength(0);
  });

  test('without a key, nothing changes: a repeat is SLOT_TAKEN', async () => {
    const { c, body } = await scene();
    expect((await book(c.token, undefined, body)).statusCode).toBe(201);
    const again = await book(c.token, undefined, body);
    expect(again.statusCode).toBe(409);
    expect(again.json()).toMatchObject({ code: 'SLOT_TAKEN' });
  });
});
