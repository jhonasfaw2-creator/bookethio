import { sql } from 'drizzle-orm';
import { afterAll, beforeAll, describe, expect, test } from 'vitest';
import { createDb } from '../../db/client.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';

describe('health checks', () => {
  let t: TestApp;

  beforeAll(async () => {
    t = await buildTestApp();
    await t.app.ready();
  });
  afterAll(async () => {
    await t.close();
  });

  test('GET /health reports the process is up', async () => {
    const res = await t.app.inject({ method: 'GET', url: '/health' });
    expect(res.statusCode).toBe(200);
    expect(res.json()).toEqual({ status: 'ok' });
  });

  test('GET /health/ready reports the database is reachable', async () => {
    const res = await t.app.inject({ method: 'GET', url: '/health/ready' });
    expect(res.statusCode).toBe(200);
    expect(res.json()).toEqual({ status: 'ok', db: 'ok' });
  });

  test('btree_gist extension is installed (needed for no-double-booking constraint)', async () => {
    const rows = await t.db.execute(
      sql`select extname from pg_extension where extname = 'btree_gist'`,
    );
    expect(rows).toHaveLength(1);
  });
});

describe('health checks with the database down', () => {
  test('/health/ready returns 503 quickly while /health stays 200', async () => {
    const deadDb = createDb('postgres://x:y@127.0.0.1:1/none', { max: 1, connectTimeoutSec: 1 });
    const t = await buildTestApp({ db: deadDb });
    try {
      const started = Date.now();
      const ready = await t.app.inject({ method: 'GET', url: '/health/ready' });
      expect(Date.now() - started).toBeLessThan(3000);
      expect(ready.statusCode).toBe(503);
      expect(ready.json()).toEqual({ error: 'Database unavailable', code: 'DB_UNAVAILABLE' });

      const live = await t.app.inject({ method: 'GET', url: '/health' });
      expect(live.statusCode).toBe(200);
    } finally {
      await t.close();
    }
  });
});
