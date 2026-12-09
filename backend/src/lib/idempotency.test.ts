import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { idempotencyKeys } from '../db/schema.js';
import { buildTestApp, type TestApp } from '../../test/helpers/app.js';
import { resetDb } from '../../test/helpers/db.js';
import { createUser } from '../../test/helpers/users.js';
import { pruneIdempotencyKeys, requestFingerprint, withIdempotency } from './idempotency.js';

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

const DAY_MS = 24 * 60 * 60 * 1000;
const fp = requestFingerprint('POST', '/bookings', { a: 1 });

function counter() {
  let n = 0;
  return {
    runs: () => n,
    work: () => {
      n += 1;
      return Promise.resolve({ code: 201, body: { n } });
    },
  };
}

describe('requestFingerprint', () => {
  test('ignores key order but not values, path or method', () => {
    const a = requestFingerprint('POST', '/bookings', { a: 1, b: { c: 2, d: 3 } });
    expect(requestFingerprint('POST', '/bookings', { b: { d: 3, c: 2 }, a: 1 })).toBe(a);
    expect(requestFingerprint('POST', '/bookings', { a: 2, b: { c: 2, d: 3 } })).not.toBe(a);
    expect(requestFingerprint('POST', '/other', { a: 1, b: { c: 2, d: 3 } })).not.toBe(a);
    expect(requestFingerprint('PUT', '/bookings', { a: 1, b: { c: 2, d: 3 } })).not.toBe(a);
    expect(a).toMatch(/^[0-9a-f]{64}$/);
  });
});

describe('withIdempotency', () => {
  test('without a key the work runs every time', async () => {
    const user = await createUser(t, { role: 'CUSTOMER' });
    const c = counter();
    const opts = { userId: user.id, key: undefined, fingerprint: fp, now: t.clock.now() };
    await withIdempotency(t.db, opts, c.work);
    const second = await withIdempotency(t.db, opts, c.work);
    expect(c.runs()).toBe(2);
    expect(second.replayed).toBe(false);
  });

  test('the same request twice runs once and replays the first answer', async () => {
    const user = await createUser(t, { role: 'CUSTOMER' });
    const c = counter();
    const opts = { userId: user.id, key: 'k1', fingerprint: fp, now: t.clock.now() };
    const first = await withIdempotency(t.db, opts, c.work);
    const second = await withIdempotency(t.db, opts, c.work);
    expect(c.runs()).toBe(1);
    expect(first).toEqual({ code: 201, body: { n: 1 }, replayed: false });
    expect(second).toEqual({ code: 201, body: { n: 1 }, replayed: true });
  });

  test('two at the same moment: the work runs once, both get the answer', async () => {
    const user = await createUser(t, { role: 'CUSTOMER' });
    const c = counter();
    const opts = { userId: user.id, key: 'k1', fingerprint: fp, now: t.clock.now() };
    const results = await Promise.all([
      withIdempotency(t.db, opts, c.work),
      withIdempotency(t.db, opts, c.work),
    ]);
    expect(c.runs()).toBe(1);
    expect(results.map((r) => r.body)).toEqual([{ n: 1 }, { n: 1 }]);
    expect(results.map((r) => r.replayed).sort()).toEqual([false, true]);
  });

  test('the same key for a different request is refused', async () => {
    const user = await createUser(t, { role: 'CUSTOMER' });
    const c = counter();
    const now = t.clock.now();
    await withIdempotency(t.db, { userId: user.id, key: 'k1', fingerprint: fp, now }, c.work);
    const other = requestFingerprint('POST', '/bookings', { a: 2 });
    await expect(
      withIdempotency(t.db, { userId: user.id, key: 'k1', fingerprint: other, now }, c.work),
    ).rejects.toMatchObject({ statusCode: 409, code: 'IDEMPOTENCY_KEY_REUSED' });
    expect(c.runs()).toBe(1);
  });

  test('keys belong to one user', async () => {
    const [a, b] = await Promise.all([
      createUser(t, { role: 'CUSTOMER' }),
      createUser(t, { role: 'CUSTOMER' }),
    ]);
    const c = counter();
    const now = t.clock.now();
    await withIdempotency(t.db, { userId: a.id, key: 'same', fingerprint: fp, now }, c.work);
    const forB = await withIdempotency(
      t.db,
      { userId: b.id, key: 'same', fingerprint: fp, now },
      c.work,
    );
    expect(c.runs()).toBe(2);
    expect(forB.replayed).toBe(false);
  });

  test('a failed attempt leaves nothing behind, so a retry runs again', async () => {
    const user = await createUser(t, { role: 'CUSTOMER' });
    const opts = { userId: user.id, key: 'k1', fingerprint: fp, now: t.clock.now() };
    await expect(
      withIdempotency(t.db, opts, () => Promise.reject(new Error('slot unavailable'))),
    ).rejects.toThrow('slot unavailable');
    expect(await t.db.select().from(idempotencyKeys)).toHaveLength(0);
    const c = counter();
    expect((await withIdempotency(t.db, opts, c.work)).replayed).toBe(false);
    expect(c.runs()).toBe(1);
  });

  test('a key older than 24 hours counts as new', async () => {
    const user = await createUser(t, { role: 'CUSTOMER' });
    const c = counter();
    const start = t.clock.now();
    const base = { userId: user.id, key: 'k1', fingerprint: fp };
    await withIdempotency(t.db, { ...base, now: start }, c.work);
    const sameDay = await withIdempotency(
      t.db,
      { ...base, now: new Date(start.getTime() + DAY_MS - 1000) },
      c.work,
    );
    expect(sameDay.replayed).toBe(true);
    const later = await withIdempotency(
      t.db,
      { ...base, now: new Date(start.getTime() + DAY_MS + 1000) },
      c.work,
    );
    expect(later).toEqual({ code: 201, body: { n: 2 }, replayed: false });
  });
});

describe('pruneIdempotencyKeys', () => {
  test('deletes only keys older than 24 hours', async () => {
    const user = await createUser(t, { role: 'CUSTOMER' });
    const c = counter();
    const start = t.clock.now();
    await withIdempotency(
      t.db,
      { userId: user.id, key: 'old', fingerprint: fp, now: start },
      c.work,
    );
    const later = new Date(start.getTime() + DAY_MS + 1000);
    await withIdempotency(
      t.db,
      { userId: user.id, key: 'new', fingerprint: fp, now: later },
      c.work,
    );
    expect(await pruneIdempotencyKeys(t.db, later)).toBe(1);
    const left = await t.db.select().from(idempotencyKeys);
    expect(left.map((r) => r.key)).toEqual(['new']);
  });
});
