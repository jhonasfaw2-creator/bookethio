import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { otpCodes } from '../../db/schema.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { resetDb } from '../../../test/helpers/db.js';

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
  await resetDb(t.db);
});

const send = (phone: string) =>
  t.app.inject({ method: 'POST', url: '/auth/otp/send', payload: { phone } });

describe('POST /auth/otp/send', () => {
  test('sends a 6-digit code and stores only its hash', async () => {
    const res = await send(PHONE);
    expect(res.statusCode).toBe(200);
    expect(res.json()).toEqual({ delivery: 'mock', expiresInSeconds: 300, resendInSeconds: 30 });

    const code = t.sms.lastCodeFor(PHONE);
    expect(code).toMatch(/^\d{6}$/);
    const [row] = await t.db.select().from(otpCodes).where(eq(otpCodes.phone, PHONE));
    expect(row?.codeHash).not.toContain(code);
    expect(row?.expiresAt.getTime()).toBe(t.clock.now().getTime() + 5 * 60_000);
  });

  test('stores local-format numbers in E.164', async () => {
    expect((await send('0911223344')).statusCode).toBe(200);
    const rows = await t.db.select().from(otpCodes);
    expect(rows.map((r) => r.phone)).toEqual([PHONE]);
  });

  test('rejects non-Ethiopian mobile numbers', async () => {
    const res = await send('+251811223344');
    expect(res.statusCode).toBe(400);
    expect(res.json()).toMatchObject({
      code: 'VALIDATION_ERROR',
      details: { phone: expect.any(String) },
    });
  });

  test('enforces a 30-second cooldown per phone, in any format', async () => {
    expect((await send(PHONE)).statusCode).toBe(200);
    t.clock.advance(10_000);

    for (const phone of [PHONE, '0911223344']) {
      const res = await send(phone);
      expect(res.statusCode).toBe(429);
      expect(res.json()).toMatchObject({
        code: 'OTP_COOLDOWN',
        details: { retryAfterSeconds: 20 },
      });
    }

    t.clock.advance(20_000);
    expect((await send(PHONE)).statusCode).toBe(200);
  });

  test('allows at most 5 codes per phone per hour', async () => {
    for (let i = 0; i < 5; i++) {
      expect((await send(PHONE)).statusCode).toBe(200);
      t.clock.advance(31_000);
    }
    const blocked = await send(PHONE);
    expect(blocked.statusCode).toBe(429);
    expect(blocked.json()).toMatchObject({ code: 'OTP_RATE_LIMITED' });

    t.clock.advance(60 * 60_000);
    expect((await send(PHONE)).statusCode).toBe(200);
  });
});

describe('per-IP limit on OTP routes', () => {
  test('the 31st OTP request from one IP within a minute is RATE_LIMITED', async () => {
    const limited = await buildTestApp({ otpRateLimitMax: 30 });
    try {
      await limited.app.ready();
      for (let i = 0; i < 30; i++) {
        const res = await limited.app.inject({
          method: 'POST',
          url: '/auth/otp/verify',
          payload: { phone: PHONE, code: '123456' },
        });
        expect(res.statusCode).not.toBe(429);
      }
      const res = await limited.app.inject({
        method: 'POST',
        url: '/auth/otp/verify',
        payload: { phone: PHONE, code: '123456' },
      });
      expect(res.statusCode).toBe(429);
      expect(res.json()).toMatchObject({ code: 'RATE_LIMITED' });
    } finally {
      await limited.close();
    }
  });
});
