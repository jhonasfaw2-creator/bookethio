import { describe, expect, test } from 'vitest';
import { ETHIOPIAN_E164, normalizeEthiopianPhone } from './phone.js';

describe('normalizeEthiopianPhone', () => {
  test.each([
    ['0911223344', '+251911223344'],
    ['911223344', '+251911223344'],
    ['251911223344', '+251911223344'],
    ['+251911223344', '+251911223344'],
    ['+251 91 122 3344', '+251911223344'],
    ['0711223344', '+251711223344'],
  ])('%s → %s', (raw, expected) => {
    expect(normalizeEthiopianPhone(raw)).toBe(expected);
    expect(ETHIOPIAN_E164.test(expected)).toBe(true);
  });

  test.each(['0811223344', '12345', '', '+1 555 123 4567'])('rejects %j', (raw) => {
    expect(normalizeEthiopianPhone(raw)).toBeNull();
  });
});
