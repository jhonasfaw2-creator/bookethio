import { afterEach, describe, expect, test } from 'vitest';
import { buildTestApp, testConfig, type TestApp } from '../test/helpers/app.js';

let t: TestApp | undefined;
afterEach(async () => {
  await t?.close();
  t = undefined;
});

describe('API docs', () => {
  test('are served outside production', async () => {
    t = await buildTestApp();
    const res = await t.app.inject({ method: 'GET', url: '/docs/json' });
    expect(res.statusCode).toBe(200);
    expect(res.json<{ openapi: string }>().openapi).toMatch(/^3\./);
  });

  test('are hidden in production', async () => {
    t = await buildTestApp({ config: { ...testConfig, nodeEnv: 'production' } });
    const res = await t.app.inject({ method: 'GET', url: '/docs/json' });
    expect(res.statusCode).toBe(404);
    expect(res.json()).toMatchObject({ code: 'NOT_FOUND' });
  });
});
