import { describe, expect, test } from 'vitest';
import { AppError, badRequest, conflict, forbidden, notFound, unauthorized } from './errors.js';

describe('error helpers', () => {
  test.each([
    [
      badRequest('BAD_PHONE', 'Phone is invalid', { phone: 'x' }),
      400,
      'BAD_PHONE',
      'Phone is invalid',
    ],
    [unauthorized(), 401, 'UNAUTHORIZED', 'Sign in required'],
    [unauthorized('TOKEN_EXPIRED', 'Session expired'), 401, 'TOKEN_EXPIRED', 'Session expired'],
    [forbidden(), 403, 'FORBIDDEN', 'Not allowed'],
    [
      forbidden('ACCOUNT_DISABLED', 'Account disabled'),
      403,
      'ACCOUNT_DISABLED',
      'Account disabled',
    ],
    [notFound(), 404, 'NOT_FOUND', 'Not found'],
    [notFound('Booking not found'), 404, 'NOT_FOUND', 'Booking not found'],
    [conflict('SLOT_TAKEN', 'Taken'), 409, 'SLOT_TAKEN', 'Taken'],
  ])('%#: builds AppError with status %i and code %s', (err, status, code, message) => {
    expect(err).toBeInstanceOf(AppError);
    expect(err.statusCode).toBe(status);
    expect(err.code).toBe(code);
    expect(err.message).toBe(message);
  });

  test('keeps details only when given', () => {
    expect(badRequest('X', 'y', { field: 'bad' }).details).toEqual({ field: 'bad' });
    expect(unauthorized().details).toBeUndefined();
  });
});
