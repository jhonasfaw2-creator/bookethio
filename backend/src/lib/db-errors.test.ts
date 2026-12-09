import { expect, test } from 'vitest';
import { isExclusionViolation, isUniqueViolation } from './db-errors.js';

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

test('recognises an exclusion-constraint failure, optionally a named one', () => {
  expect(isExclusionViolation(pgError('23P01', 'bookings_no_overlap'))).toBe(true);
  expect(isExclusionViolation(pgError('23P01', 'bookings_no_overlap'), 'bookings_no_overlap')).toBe(
    true,
  );
  expect(isExclusionViolation(pgError('23P01', 'other'), 'bookings_no_overlap')).toBe(false);
  expect(isExclusionViolation(pgError('23505'))).toBe(false);
  expect(isExclusionViolation(undefined)).toBe(false);
});
