import { describe, expect, test } from 'vitest';
import { generateOtp, hashOtp, hashToken, newRefreshToken, otpMatches } from './crypto.js';

const SECRET = 's'.repeat(32);
const PHONE = '+251911223344';

describe('generateOtp', () => {
  test('always six digits, and keeps leading zeros', () => {
    let sawLeadingZero = false;
    for (let i = 0; i < 10_000; i++) {
      const code = generateOtp();
      expect(code).toMatch(/^\d{6}$/);
      if (code.startsWith('0')) sawLeadingZero = true;
    }
    expect(sawLeadingZero).toBe(true);
  });
});

describe('OTP hashing', () => {
  test('matches only the same secret, phone and code', () => {
    const hash = hashOtp(SECRET, PHONE, '123456');
    expect(hash).not.toContain('123456');
    expect(otpMatches(SECRET, PHONE, '123456', hash)).toBe(true);
    expect(otpMatches(SECRET, PHONE, '123457', hash)).toBe(false);
    expect(otpMatches(SECRET, '+251911223345', '123456', hash)).toBe(false);
    expect(otpMatches('t'.repeat(32), PHONE, '123456', hash)).toBe(false);
  });

  test('a malformed stored hash never matches', () => {
    expect(otpMatches(SECRET, PHONE, '123456', 'abc')).toBe(false);
  });
});

describe('refresh tokens', () => {
  test('are 43-char base64url strings and unique', () => {
    const seen = new Set<string>();
    for (let i = 0; i < 1000; i++) {
      const token = newRefreshToken();
      expect(token).toMatch(/^[A-Za-z0-9_-]{43}$/);
      seen.add(token);
    }
    expect(seen.size).toBe(1000);
  });

  test('hashToken is deterministic SHA-256 hex', () => {
    expect(hashToken('abc')).toBe(hashToken('abc'));
    expect(hashToken('abc')).toMatch(/^[0-9a-f]{64}$/);
    expect(hashToken('abc')).not.toBe(hashToken('abd'));
  });
});
