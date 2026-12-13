import { afterEach, expect, test } from 'vitest';
import { buildTestApp, type TestApp } from '../test/helpers/app.js';
import { testConfig } from '../test/helpers/config.js';
import { bearer, createUser, tokenFor } from '../test/helpers/users.js';

let t: TestApp | undefined;
afterEach(async () => {
  await t?.close();
  t = undefined;
});

const hit = (app: TestApp, headers: Record<string, string> = {}) =>
  app.app.inject({ method: 'GET', url: '/categories', headers });

test('two signed-in people on one shared address each get their own limit', async () => {
  t = await buildTestApp({ rateLimitMax: 3, rateLimitAnonMax: 3 });
  const a = bearer(await tokenFor(t, await createUser(t, { role: 'CUSTOMER', name: 'A' })));
  const b = bearer(await tokenFor(t, await createUser(t, { role: 'CUSTOMER', name: 'B' })));
  for (let i = 0; i < 3; i++) expect((await hit(t, a)).statusCode).toBe(200);
  expect((await hit(t, a)).statusCode).toBe(429);
  // Same address, another account: not blocked by A's use.
  expect((await hit(t, b)).statusCode).toBe(200);
});

test('a made-up token is counted by address, so it cannot dodge the limit', async () => {
  t = await buildTestApp({ rateLimitMax: 100, rateLimitAnonMax: 2 });
  for (let i = 0; i < 2; i++) {
    expect((await hit(t, { authorization: `Bearer fake-${String(i)}` })).statusCode).toBe(200);
  }
  expect((await hit(t, { authorization: 'Bearer fake-new' })).statusCode).toBe(429);
});

test('behind the hosting proxy each visitor is counted by their own address', async () => {
  t = await buildTestApp({
    config: { ...testConfig, trustProxy: 1 },
    rateLimitMax: 100,
    rateLimitAnonMax: 2,
  });
  const from = (ip: string) => ({ 'x-forwarded-for': ip });
  expect((await hit(t, from('196.188.1.1'))).statusCode).toBe(200);
  expect((await hit(t, from('196.188.1.1'))).statusCode).toBe(200);
  expect((await hit(t, from('196.188.1.1'))).statusCode).toBe(429);
  expect((await hit(t, from('196.188.9.9'))).statusCode).toBe(200);
});
