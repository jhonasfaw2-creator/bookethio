import { afterAll, beforeAll, beforeEach, expect, test } from 'vitest';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { testConfig } from '../../../test/helpers/config.js';
import { resetDb } from '../../../test/helpers/db.js';

const REVIEW = { phone: '+251900000777', code: '480317' };

let t: TestApp;
beforeAll(async () => {
  t = await buildTestApp({ config: { ...testConfig, storeReview: REVIEW } });
});
afterAll(async () => {
  await t.close();
});
beforeEach(async () => {
  await resetDb(t.db);
});

const send = (phone: string) =>
  t.app.inject({ method: 'POST', url: '/auth/otp/send', payload: { phone } });
const verify = (phone: string, code: string) =>
  t.app.inject({ method: 'POST', url: '/auth/otp/verify', payload: { phone, code } });

test('the store reviewers sign in with their fixed code and no SMS is sent', async () => {
  expect((await send(REVIEW.phone)).statusCode).toBe(200);
  expect(t.sms.lastCodeFor(REVIEW.phone)).toBeUndefined();
  expect((await verify(REVIEW.phone, '000000')).statusCode).toBe(400);
  expect((await verify(REVIEW.phone, REVIEW.code)).statusCode).toBe(200);
});

test('everyone else still gets a random code by SMS', async () => {
  expect((await send('+251911223344')).statusCode).toBe(200);
  const code = t.sms.lastCodeFor('+251911223344');
  expect(code).toMatch(/^\d{6}$/);
  expect((await verify('+251911223344', REVIEW.code)).statusCode).toBe(
    code === REVIEW.code ? 200 : 400,
  );
});
