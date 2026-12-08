import { describe, expect, test } from 'vitest';
import { signAccessToken, ttlToMs, verifyAccessToken, type AccessClaims } from './jwt.js';

const SECRET = 'k'.repeat(64);
const T0 = new Date('2026-12-08T09:00:00Z');
const claims: AccessClaims = {
  userId: '6f1c1b1e-1111-4a4a-9b9b-123456789abc',
  role: 'CUSTOMER',
  tokenVersion: 2,
  scope: 'full',
  sessionId: '0b5d7a52-2222-4b4b-8c8c-abcdefabcdef',
};

describe('access tokens', () => {
  test('round-trip their claims', async () => {
    const token = await signAccessToken(SECRET, '15m', claims, T0);
    await expect(verifyAccessToken(SECRET, token, T0)).resolves.toEqual(claims);
  });

  test('allow a null role for users who have not chosen one', async () => {
    const pending = { ...claims, role: null, scope: 'onboarding' } as const;
    const token = await signAccessToken(SECRET, '15m', pending, T0);
    await expect(verifyAccessToken(SECRET, token, T0)).resolves.toEqual(pending);
  });

  test('expire after their lifetime with TOKEN_EXPIRED', async () => {
    const token = await signAccessToken(SECRET, '15m', claims, T0);
    const later = new Date(T0.getTime() + 16 * 60_000);
    await expect(verifyAccessToken(SECRET, token, later)).rejects.toMatchObject({
      statusCode: 401,
      code: 'TOKEN_EXPIRED',
    });
  });

  test('reject tampering and the wrong secret with UNAUTHORIZED', async () => {
    const token = await signAccessToken(SECRET, '15m', claims, T0);
    const [h, p, s] = token.split('.');
    const forged = `${h ?? ''}.${p ?? ''}x.${s ?? ''}`;
    for (const [secret, tok] of [
      [SECRET, forged],
      ['w'.repeat(64), token],
      [SECRET, 'not-a-jwt'],
    ] as const) {
      await expect(verifyAccessToken(secret, tok, T0)).rejects.toMatchObject({
        statusCode: 401,
        code: 'UNAUTHORIZED',
      });
    }
  });
});

describe('ttlToMs', () => {
  test.each([
    ['30d', 2_592_000_000],
    ['12h', 43_200_000],
    ['15m', 900_000],
    ['60s', 60_000],
  ])('%s', (ttl, ms) => {
    expect(ttlToMs(ttl)).toBe(ms);
  });

  test('throws on nonsense', () => {
    expect(() => ttlToMs('abc')).toThrow();
    expect(() => ttlToMs('10w')).toThrow();
  });
});
