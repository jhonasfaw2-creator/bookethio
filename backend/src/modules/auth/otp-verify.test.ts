import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { otpCodes, users } from '../../db/schema.js';
import { authResponseContract } from '../../../test/contract/auth.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { claimsOf, sendCode, verify } from '../../../test/helpers/auth.js';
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

const wrong = (code: string) => (code === '000000' ? '111111' : '000000');

describe('POST /auth/otp/verify', () => {
  test('a new phone gets an onboarding session in the shape the app parses', async () => {
    const res = await verify(t, PHONE, await sendCode(t, PHONE));
    expect(res.statusCode).toBe(200);
    const body = authResponseContract.parse(res.json());
    expect(body.user).toMatchObject({
      phone: PHONE,
      role: 'CUSTOMER',
      name: null,
      isNewUser: true,
    });

    const [row] = await t.db.select().from(users).where(eq(users.phone, PHONE));
    expect(row?.role).toBeNull();
    expect((await claimsOf(t, body.tokens.accessToken)).scope).toBe('onboarding');
  });

  test('a returning provider gets a full session with their role', async () => {
    await t.db.insert(users).values({ phone: PHONE, role: 'PROVIDER', name: 'Selam' });
    const body = authResponseContract.parse(
      (await verify(t, PHONE, await sendCode(t, PHONE))).json(),
    );
    expect(body.user).toMatchObject({ role: 'PROVIDER', name: 'Selam', isNewUser: false });
    expect((await claimsOf(t, body.tokens.accessToken)).scope).toBe('full');
  });

  test('wrong code: OTP_INVALID and the attempt is counted', async () => {
    const code = await sendCode(t, PHONE);
    const res = await verify(t, PHONE, wrong(code));
    expect(res.statusCode).toBe(400);
    expect(res.json()).toMatchObject({ code: 'OTP_INVALID' });
    const [row] = await t.db.select().from(otpCodes);
    expect(row?.attempts).toBe(1);
  });

  test('after 5 wrong guesses even the right code is refused', async () => {
    const code = await sendCode(t, PHONE);
    for (let i = 0; i < 5; i++) await verify(t, PHONE, wrong(code));
    const res = await verify(t, PHONE, code);
    expect(res.json()).toMatchObject({ code: 'OTP_MAX_ATTEMPTS' });
  });

  test('codes expire after 5 minutes', async () => {
    const code = await sendCode(t, PHONE);
    t.clock.advance(5 * 60_000 + 1);
    expect((await verify(t, PHONE, code)).json()).toMatchObject({ code: 'OTP_EXPIRED' });
  });

  test('no code requested, or code already used: OTP_NONE', async () => {
    expect((await verify(t, PHONE, '123456')).json()).toMatchObject({ code: 'OTP_NONE' });
    const code = await sendCode(t, PHONE);
    expect((await verify(t, PHONE, code)).statusCode).toBe(200);
    expect((await verify(t, PHONE, code)).json()).toMatchObject({ code: 'OTP_NONE' });
  });

  test('a newer code replaces the older one', async () => {
    const first = await sendCode(t, PHONE);
    t.clock.advance(31_000);
    const second = await sendCode(t, PHONE);
    if (first !== second) {
      expect((await verify(t, PHONE, first)).json()).toMatchObject({ code: 'OTP_INVALID' });
    }
    expect((await verify(t, PHONE, second)).statusCode).toBe(200);
  });

  test('a disabled account cannot sign in', async () => {
    await t.db.insert(users).values({ phone: PHONE, role: 'CUSTOMER', isActive: false });
    const res = await verify(t, PHONE, await sendCode(t, PHONE));
    expect(res.statusCode).toBe(403);
    expect(res.json()).toMatchObject({ code: 'ACCOUNT_DISABLED' });
  });

  test('two simultaneous verifies with the right code: exactly one succeeds', async () => {
    const code = await sendCode(t, PHONE);
    const results = await Promise.all([verify(t, PHONE, code), verify(t, PHONE, code)]);
    const statuses = results.map((r) => r.statusCode).sort();
    expect(statuses).toEqual([200, 400]);
    expect(results.find((r) => r.statusCode === 400)?.json()).toMatchObject({ code: 'OTP_NONE' });
    expect(await t.db.select().from(users)).toHaveLength(1);
  });

  test('racing wrong guesses never get more than 5 real tries', async () => {
    const code = await sendCode(t, PHONE);
    const results = await Promise.all(
      Array.from({ length: 10 }, () => verify(t, PHONE, wrong(code))),
    );
    const codes = results.map((r) => r.json<{ code: string }>().code);
    expect(codes.filter((c) => c === 'OTP_INVALID')).toHaveLength(5);
    expect(codes.filter((c) => c === 'OTP_MAX_ATTEMPTS')).toHaveLength(5);
    const [row] = await t.db.select().from(otpCodes);
    expect(row?.attempts).toBe(5);
    expect((await verify(t, PHONE, code)).json()).toMatchObject({ code: 'OTP_MAX_ATTEMPTS' });
  });

  test('code must be 6 digits', async () => {
    const res = await verify(t, PHONE, '12ab');
    expect(res.statusCode).toBe(400);
    expect(res.json()).toMatchObject({
      code: 'VALIDATION_ERROR',
      details: { code: expect.any(String) },
    });
  });
});
