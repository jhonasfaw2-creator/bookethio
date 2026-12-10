import { afterEach, describe, expect, test } from 'vitest';
import { buildTestApp, testConfig, type TestApp } from '../test/helpers/app.js';

const ORIGIN = 'https://app.example.test';

let t: TestApp | undefined;
afterEach(async () => {
  await t?.close();
  t = undefined;
});

/** What a browser sends before a non-simple request (Fetch standard, CORS preflight). */
function preflight(app: TestApp['app'], method: string, origin = ORIGIN) {
  return app.inject({
    method: 'OPTIONS',
    url: '/providers/me/bookings/x',
    headers: {
      origin,
      'access-control-request-method': method,
      'access-control-request-headers': 'authorization,content-type,idempotency-key',
    },
  });
}

describe('CORS for browser clients', () => {
  test.each(['GET', 'POST', 'PUT', 'PATCH', 'DELETE'])(
    'an allowed origin may send %s',
    async (method) => {
      t = await buildTestApp({ config: { ...testConfig, corsOrigins: [ORIGIN] } });
      const res = await preflight(t.app, method);
      expect(res.statusCode).toBe(204);
      expect(res.headers['access-control-allow-origin']).toBe(ORIGIN);
      expect(String(res.headers['access-control-allow-methods'])).toContain(method);
      expect(String(res.headers['access-control-allow-headers']).toLowerCase()).toContain(
        'idempotency-key',
      );
    },
  );

  test('any other origin gets no CORS permission', async () => {
    t = await buildTestApp({ config: { ...testConfig, corsOrigins: [ORIGIN] } });
    const res = await preflight(t.app, 'PATCH', 'https://evil.example.test');
    expect(res.headers['access-control-allow-origin']).toBeUndefined();
  });
});
