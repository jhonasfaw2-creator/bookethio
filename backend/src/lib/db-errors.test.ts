import { expect, test } from 'vitest';
import { isUniqueViolation } from './db-errors.js';

const pgError = (code: string, constraint_name?: string) => ({ cause: { code, constraint_name } });

test('recognises a unique-constraint failure, optionally a named one', () => {
  expect(isUniqueViolation(pgError('23505', 'businesses_slug_unique'))).toBe(true);
  expect(
    isUniqueViolation(pgError('23505', 'businesses_slug_unique'), 'businesses_slug_unique'),
  ).toBe(true);
  expect(
    isUniqueViolation(pgError('23505', 'businesses_slug_unique'), 'businesses_owner_id_unique'),
  ).toBe(false);
  expect(isUniqueViolation(pgError('23514'))).toBe(false);
  expect(isUniqueViolation(new Error('boom'))).toBe(false);
  expect(isUniqueViolation(null)).toBe(false);
});
